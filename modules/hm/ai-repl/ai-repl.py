#!/usr/bin/env python3
"""ai-repl: provider-agnostic, streaming, suckless AI REPL & CLI (stdlib-only)."""

from __future__ import annotations

import argparse
import atexit
import base64
import concurrent.futures
import copy
import json
import mimetypes
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import tomllib
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterator

# ---------------------------------------------------------------------------
# ANSI helpers
# ---------------------------------------------------------------------------

IS_TTY_OUT = sys.stdout.isatty()
IS_TTY_IN = sys.stdin.isatty()


def _ansi(code: str, text: str) -> str:
    return f"\033[{code}m{text}\033[0m" if IS_TTY_OUT else text


def dim(s: str) -> str:
    return _ansi("2", s)


def bold_blue(s: str) -> str:
    return _ansi("1;34", s)


def bold_green(s: str) -> str:
    return _ansi("1;32", s)


def bold_yellow(s: str) -> str:
    return _ansi("1;33", s)


def bold_red(s: str) -> str:
    return _ansi("1;31", s)


def rl_wrap(code: str, text: str) -> str:
    """Wrap ANSI escapes with readline non-printing markers (\\001 / \\002)."""
    if not IS_TTY_OUT:
        return text
    return f"\001\033[{code}m\002{text}\001\033[0m\002"


def status_write(msg: str) -> None:
    if IS_TTY_OUT:
        sys.stdout.write(msg)
        sys.stdout.flush()


def status_clear() -> None:
    if IS_TTY_OUT:
        sys.stdout.write("\r\033[K")
        sys.stdout.flush()


# ---------------------------------------------------------------------------
# Data models
# ---------------------------------------------------------------------------


class APIError(Exception):
    pass


@dataclass
class Profile:
    name: str
    label: str
    extra_body: dict[str, Any] = field(default_factory=dict)


@dataclass
class Provider:
    name: str
    api: str = "openai"  # "openai" | "ollama"
    base_url: str = ""
    api_key: str | None = None
    api_key_env: str | None = None
    api_key_file: str | None = None
    headers: dict[str, str] = field(default_factory=dict)
    strip_prefix: str = ""
    model_filter: str | None = None
    fallback_models: list[tuple[str, str]] = field(default_factory=list)
    profiles: dict[str, Profile] = field(default_factory=dict)
    default_profile: str | None = None
    timeout: int = 180

    def resolve_key(self) -> str | None:
        if self.api_key:
            return self.api_key.strip()
        if self.api_key_env:
            val = os.environ.get(self.api_key_env, "").strip()
            if val:
                return val
        if self.api_key_file:
            p = Path(os.path.expandvars(self.api_key_file)).expanduser()
            try:
                val = p.read_text(encoding="utf-8").strip()
                if val:
                    return val
            except OSError:
                pass
        return None

    def is_local(self) -> bool:
        return any(h in self.base_url for h in ("127.0.0.1", "localhost", "[::1]"))


@dataclass
class ModelEntry:
    provider: str
    model_id: str
    info: str = ""

    @property
    def full_id(self) -> str:
        return f"{self.provider}/{self.model_id}"


@dataclass
class Message:
    role: str  # "user" | "assistant"
    text: str
    images: list[tuple[str, str]] = field(default_factory=list)  # (mime, b64)


# ---------------------------------------------------------------------------
# Helpers: deep merge, images, HTTP errors
# ---------------------------------------------------------------------------


def deep_merge(base: dict[str, Any], extra: dict[str, Any]) -> dict[str, Any]:
    out = copy.deepcopy(base)
    for k, v in extra.items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = deep_merge(out[k], v)
        else:
            out[k] = copy.deepcopy(v)
    return out


def detect_image_mime(data: bytes, path: str) -> str:
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return "image/gif"
    guessed, _ = mimetypes.guess_type(path)
    if guessed and guessed.startswith("image/"):
        return guessed
    return "image/png"


def encode_image(path: str) -> tuple[str, str]:
    raw = Path(path).read_bytes()
    mime = detect_image_mime(raw, path)
    return mime, base64.b64encode(raw).decode("ascii")


def parse_http_error(err: urllib.error.HTTPError) -> str:
    try:
        body = err.read().decode("utf-8", errors="replace").strip()
    except Exception:
        body = ""
    if body:
        try:
            obj = json.loads(body)
            if isinstance(obj, list) and obj:
                obj = obj[0]
            if isinstance(obj, dict):
                e = obj.get("error")
                if isinstance(e, dict) and e.get("message"):
                    return f"HTTP {err.code}: {e['message']}"
                if isinstance(e, str) and e:
                    return f"HTTP {err.code}: {e}"
                if isinstance(obj.get("message"), str):
                    return f"HTTP {err.code}: {obj['message']}"
        except json.JSONDecodeError:
            pass
        snippet = body.replace("\n", " ")[:200]
        return f"HTTP {err.code}: {snippet}"
    return f"HTTP {err.code}: {err.reason}"


# ---------------------------------------------------------------------------
# Provider adapters: openai (universal) & ollama (native)
# ---------------------------------------------------------------------------


def discover_openai(provider: Provider) -> list[ModelEntry]:
    key = provider.resolve_key()
    needs_key = bool(provider.api_key_env or provider.api_key_file)
    if needs_key and not key:
        return [
            ModelEntry(provider.name, mid, f"{desc} (sem chave)".strip())
            for mid, desc in provider.fallback_models
        ]

    url = f"{provider.base_url}/models"
    headers = {"Accept": "application/json", "User-Agent": "ai-repl/1.0", **provider.headers}
    if key:
        headers["Authorization"] = f"Bearer {key}"

    timeout = 1.5 if provider.is_local() else 5.0
    req = urllib.request.Request(url, headers=headers, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            payload = json.loads(resp.read().decode("utf-8", errors="replace"))
    except Exception:
        return [
            ModelEntry(provider.name, mid, f"{desc} (offline)".strip())
            for mid, desc in provider.fallback_models
        ]

    raw_items = payload.get("data", []) if isinstance(payload, dict) else []
    pat = re.compile(provider.model_filter) if provider.model_filter else None
    fallback_desc = dict(provider.fallback_models)

    entries: list[ModelEntry] = []
    seen: set[str] = set()
    for item in raw_items:
        mid = item.get("id") if isinstance(item, dict) else None
        if not isinstance(mid, str) or not mid:
            continue
        if provider.strip_prefix and mid.startswith(provider.strip_prefix):
            mid = mid[len(provider.strip_prefix) :]
        if pat and not pat.search(mid):
            continue
        if mid in seen:
            continue
        seen.add(mid)
        info = fallback_desc.get(mid) or ("local" if provider.is_local() else provider.name)
        entries.append(ModelEntry(provider.name, mid, info))

    entries.sort(key=lambda m: m.model_id)
    if not entries and provider.fallback_models:
        return [
            ModelEntry(provider.name, mid, desc or provider.name)
            for mid, desc in provider.fallback_models
        ]
    return entries


def discover_ollama(provider: Provider) -> list[ModelEntry]:
    url = f"{provider.base_url}/api/tags"
    timeout = 1.5 if provider.is_local() else 4.0
    req = urllib.request.Request(
        url,
        headers={"Accept": "application/json", "User-Agent": "ai-repl/1.0", **provider.headers},
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            payload = json.loads(resp.read().decode("utf-8", errors="replace"))
    except Exception:
        return [
            ModelEntry(provider.name, mid, f"{desc} (offline)".strip())
            for mid, desc in provider.fallback_models
        ]

    entries: list[ModelEntry] = []
    seen: set[str] = set()
    for m in payload.get("models") or []:
        name = m.get("name")
        if not name:
            continue
        seen.add(name)
        size_gb = (m.get("size") or 0) / 1073741824.0
        quant = (m.get("details") or {}).get("quantization_level") or "gguf"
        entries.append(ModelEntry(provider.name, name, f"local · {size_gb:.1f}GB ({quant})"))

    for mid, desc in provider.fallback_models:
        if mid not in seen and f"{mid}:latest" not in seen:
            label = f"{desc} (pendente)" if desc else "pendente"
            entries.append(ModelEntry(provider.name, mid, label))
    return entries


def discover_provider(provider: Provider) -> list[ModelEntry]:
    if provider.api == "ollama":
        return discover_ollama(provider)
    return discover_openai(provider)


def stream_openai(
    provider: Provider,
    model_id: str,
    messages: list[Message],
    system_prompt: str,
    extra_body: dict[str, Any],
) -> Iterator[tuple[str, str]]:
    key = provider.resolve_key()
    needs_key = bool(provider.api_key_env or provider.api_key_file)
    if needs_key and not key:
        src = provider.api_key_env or provider.api_key_file
        raise APIError(f"API key ausente para '{provider.name}' ({src})")

    oai_msgs: list[dict[str, Any]] = []
    if system_prompt:
        oai_msgs.append({"role": "system", "content": system_prompt})
    for m in messages:
        if m.role == "user" and m.images:
            parts: list[dict[str, Any]] = [
                {
                    "type": "image_url",
                    "image_url": {"url": f"data:{mime};base64,{b64}"},
                }
                for mime, b64 in m.images
            ]
            if m.text:
                parts.append({"type": "text", "text": m.text})
            oai_msgs.append({"role": "user", "content": parts})
        else:
            oai_msgs.append({"role": m.role, "content": m.text})

    body: dict[str, Any] = {
        "model": model_id,
        "messages": oai_msgs,
        "stream": True,
    }
    if extra_body:
        body = deep_merge(body, extra_body)

    headers = {
        "Content-Type": "application/json",
        "Accept": "text/event-stream",
        "User-Agent": "ai-repl/1.0",
        **provider.headers,
    }
    if key:
        headers["Authorization"] = f"Bearer {key}"

    url = f"{provider.base_url}/chat/completions"
    req = urllib.request.Request(
        url,
        data=json.dumps(body).encode("utf-8"),
        headers=headers,
        method="POST",
    )

    try:
        resp = urllib.request.urlopen(req, timeout=provider.timeout)
    except urllib.error.HTTPError as e:
        raise APIError(parse_http_error(e)) from None
    except urllib.error.URLError as e:
        raise APIError(f"falha de conexão em {provider.base_url}: {e.reason}") from None

    with resp:
        while True:
            raw_line = resp.readline()
            if not raw_line:
                break
            line = raw_line.decode("utf-8", errors="replace").strip()
            if not line or line.startswith(":"):
                continue
            if line.startswith("data:"):
                data = line[5:].strip()
            else:
                continue
            if data == "[DONE]":
                break
            try:
                chunk = json.loads(data)
            except json.JSONDecodeError:
                continue
            if not isinstance(chunk, dict):
                continue
            if "error" in chunk and chunk["error"]:
                err = chunk["error"]
                msg = err.get("message", str(err)) if isinstance(err, dict) else str(err)
                raise APIError(msg)
            choices = chunk.get("choices") or []
            if not choices:
                continue
            delta = choices[0].get("delta") or {}
            if not isinstance(delta, dict):
                continue
            for rkey in ("reasoning_content", "reasoning"):
                rval = delta.get(rkey)
                if isinstance(rval, str) and rval:
                    yield ("think", rval)
                    break
            cval = delta.get("content")
            if isinstance(cval, str) and cval:
                yield ("text", cval)


def stream_ollama(
    provider: Provider,
    model_id: str,
    messages: list[Message],
    system_prompt: str,
    extra_body: dict[str, Any],
) -> Iterator[tuple[str, str]]:
    ollama_msgs: list[dict[str, Any]] = []
    if system_prompt:
        ollama_msgs.append({"role": "system", "content": system_prompt})
    for m in messages:
        entry: dict[str, Any] = {"role": m.role, "content": m.text}
        if m.role == "user" and m.images:
            entry["images"] = [b64 for _, b64 in m.images]
        ollama_msgs.append(entry)

    body: dict[str, Any] = {
        "model": model_id,
        "messages": ollama_msgs,
        "stream": True,
    }
    if extra_body:
        body = deep_merge(body, extra_body)

    headers = {
        "Content-Type": "application/json",
        "User-Agent": "ai-repl/1.0",
        **provider.headers,
    }
    url = f"{provider.base_url}/api/chat"
    req = urllib.request.Request(
        url,
        data=json.dumps(body).encode("utf-8"),
        headers=headers,
        method="POST",
    )

    try:
        resp = urllib.request.urlopen(req, timeout=provider.timeout)
    except urllib.error.HTTPError as e:
        raise APIError(parse_http_error(e)) from None
    except urllib.error.URLError as e:
        raise APIError(f"erro ao conectar em {provider.base_url} ({e.reason})") from None

    with resp:
        while True:
            raw_line = resp.readline()
            if not raw_line:
                break
            line = raw_line.decode("utf-8", errors="replace").strip()
            if not line:
                continue
            try:
                chunk = json.loads(line)
            except json.JSONDecodeError:
                continue
            if not isinstance(chunk, dict):
                continue
            if chunk.get("error"):
                raise APIError(str(chunk["error"]))
            msg = chunk.get("message") or {}
            if isinstance(msg, dict):
                think = msg.get("thinking")
                if isinstance(think, str) and think:
                    yield ("think", think)
                content = msg.get("content")
                if isinstance(content, str) and content:
                    yield ("text", content)
            if chunk.get("done"):
                break


def stream_chat(
    provider: Provider,
    model_id: str,
    messages: list[Message],
    system_prompt: str,
    extra_body: dict[str, Any],
) -> Iterator[tuple[str, str]]:
    if provider.api == "ollama":
        return stream_ollama(provider, model_id, messages, system_prompt, extra_body)
    return stream_openai(provider, model_id, messages, system_prompt, extra_body)


# ---------------------------------------------------------------------------
# OS integration: clipboard & screenshots (Wayland / X11 / macOS)
# ---------------------------------------------------------------------------


def copy_to_clipboard(text: str) -> bool:
    candidates: list[list[str]] = []
    if os.environ.get("WAYLAND_DISPLAY"):
        candidates.append(["wl-copy"])
    candidates.extend([
        ["xclip", "-selection", "clipboard"],
        ["xsel", "--clipboard", "--input"],
        ["pbcopy"],
    ])
    for cmd in candidates:
        if shutil.which(cmd[0]):
            try:
                subprocess.run(cmd, input=text.encode("utf-8"), check=True)
                return True
            except subprocess.SubprocessError:
                continue
    return False


def paste_image_from_clipboard(dest: Path) -> bool:
    candidates: list[list[str]] = []
    if os.environ.get("WAYLAND_DISPLAY"):
        candidates.append(["wl-paste", "--type", "image/png"])
    candidates.extend([
        ["xclip", "-selection", "clipboard", "-t", "image/png", "-o"],
        ["pngpaste", "-"],
    ])
    for cmd in candidates:
        if shutil.which(cmd[0]):
            try:
                res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
                if res.returncode == 0 and res.stdout:
                    dest.write_bytes(res.stdout)
                    return True
            except subprocess.SubprocessError:
                continue
    return False


def capture_screenshot(dest: Path) -> bool:
    if os.environ.get("WAYLAND_DISPLAY") and shutil.which("grim") and shutil.which("slurp"):
        try:
            geom = subprocess.run(
                ["slurp"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True
            )
            if geom.returncode == 0 and geom.stdout.strip():
                subprocess.run(
                    ["grim", "-g", geom.stdout.strip(), str(dest)],
                    stderr=subprocess.DEVNULL,
                    check=True,
                )
                return dest.is_file() and dest.stat().st_size > 0
            return False
        except subprocess.SubprocessError:
            return False

    if shutil.which("maim"):
        res = subprocess.run(["maim", "-s", str(dest)], stderr=subprocess.DEVNULL)
        return res.returncode == 0 and dest.is_file() and dest.stat().st_size > 0

    if shutil.which("screencapture"):
        res = subprocess.run(["screencapture", "-i", str(dest)], stderr=subprocess.DEVNULL)
        return res.returncode == 0 and dest.is_file() and dest.stat().st_size > 0

    return False


# ---------------------------------------------------------------------------
# Config loader
# ---------------------------------------------------------------------------


def default_config_path() -> Path:
    if env_cfg := os.environ.get("AI_REPL_CONFIG"):
        return Path(os.path.expandvars(env_cfg)).expanduser()
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(os.path.expandvars(xdg)).expanduser() if xdg else Path.home() / ".config"
    return base / "ai-repl" / "config.toml"


def _parse_fallback_models(raw: Any) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    if not isinstance(raw, list):
        return out
    for item in raw:
        if isinstance(item, str):
            out.append((item, ""))
        elif isinstance(item, dict) and item.get("id"):
            out.append((str(item["id"]), str(item.get("desc", ""))))
    return out


def load_config(args: argparse.Namespace) -> tuple[dict[str, Provider], dict[str, Any]]:
    cfg_path = Path(args.config).expanduser() if args.config else default_config_path()
    raw: dict[str, Any] = {}
    if cfg_path.is_file():
        with cfg_path.open("rb") as f:
            raw = tomllib.load(f)

    providers: dict[str, Provider] = {}
    for pname, pcfg in (raw.get("providers") or {}).items():
        if not isinstance(pcfg, dict):
            continue
        profiles: dict[str, Profile] = {}
        for prof_name, prof_cfg in (pcfg.get("profiles") or {}).items():
            if not isinstance(prof_cfg, dict):
                continue
            profiles[prof_name] = Profile(
                name=prof_name,
                label=str(prof_cfg.get("label") or prof_name),
                extra_body=dict(prof_cfg.get("extra_body") or {}),
            )
        base_url = str(pcfg.get("base_url") or "").rstrip("/")
        if pcfg.get("base_url_env"):
            env_url = os.environ.get(str(pcfg["base_url_env"]), "").strip().rstrip("/")
            if env_url:
                base_url = env_url
        providers[pname] = Provider(
            name=pname,
            api=str(pcfg.get("api") or "openai"),
            base_url=base_url,
            api_key=pcfg.get("api_key"),
            api_key_env=pcfg.get("api_key_env"),
            api_key_file=pcfg.get("api_key_file"),
            headers=dict(pcfg.get("headers") or {}),
            strip_prefix=str(pcfg.get("strip_prefix") or ""),
            model_filter=pcfg.get("model_filter"),
            fallback_models=_parse_fallback_models(pcfg.get("fallback_models")),
            profiles=profiles,
            default_profile=pcfg.get("default_profile"),
            timeout=int(pcfg.get("timeout") or 180),
        )

    # Ad-hoc CLI/env OpenAI-compatible endpoint
    adhoc_url = (
        args.base_url
        or os.environ.get("AI_BASE_URL")
        or os.environ.get("OPENAI_BASE_URL")
        or ""
    ).strip().rstrip("/")
    if adhoc_url:
        adhoc_provider = Provider(
            name="custom",
            api="openai",
            base_url=adhoc_url,
            api_key=args.api_key or os.environ.get("AI_API_KEY") or os.environ.get("OPENAI_API_KEY"),
        )
        if args.base_url:
            providers = {"custom": adhoc_provider}
        else:
            providers = {"custom": adhoc_provider, **providers}

    # Zero-config fallback if no providers are defined at all
    if not providers:
        ollama_host = os.environ.get("OLLAMA_HOST", "http://127.0.0.1:11434").rstrip("/")
        providers["ollama"] = Provider(name="ollama", api="ollama", base_url=ollama_host)

    cfg_default = "" if args.base_url else (raw.get("default_model") or "")
    settings = {
        "default_model": (
            args.model
            or os.environ.get("AI_MODEL")
            or os.environ.get("GEMINI_MODEL")
            or cfg_default
        ),
        "system_prompt": (
            args.system if args.system is not None else str(raw.get("system_prompt") or "")
        ),
        "show_thinking": bool(args.think or raw.get("show_thinking", False)),
    }
    return providers, settings


# ---------------------------------------------------------------------------
# REPL Session
# ---------------------------------------------------------------------------


class Session:
    COMMANDS = [
        "/list",
        "/ls",
        "/refresh",
        "/model",
        "/profile",
        "/hw",
        "/think",
        "/system",
        "/img",
        "/clip",
        "/attach",
        "/drop",
        "/copy",
        "/clear",
        "/help",
        "/q",
    ]

    def __init__(
        self,
        providers: dict[str, Provider],
        settings: dict[str, Any],
        session_dir: Path,
        initial_profile: str | None = None,
    ) -> None:
        self.providers = providers
        self.session_dir = session_dir
        self.system_prompt: str = settings["system_prompt"]
        self.show_thinking: bool = settings["show_thinking"]
        self.messages: list[Message] = []
        self.pending_images: list[str] = []
        self.last_reply: str = ""
        self.img_counter: int = 0
        self._catalog: list[ModelEntry] | None = None

        # Active profile per provider
        self.active_profiles: dict[str, str | None] = {
            name: prov.default_profile for name, prov in providers.items()
        }

        self.provider_name, self.model_id = self._resolve_initial_model(settings["default_model"])
        if initial_profile:
            self.set_profile(initial_profile, quiet=True)

    @property
    def provider(self) -> Provider:
        return self.providers[self.provider_name]

    @property
    def active_profile(self) -> Profile | None:
        pname = self.active_profiles.get(self.provider_name)
        if pname and pname in self.provider.profiles:
            return self.provider.profiles[pname]
        return None

    @property
    def full_model(self) -> str:
        return f"{self.provider_name}/{self.model_id}"

    def _split_spec(self, spec: str) -> tuple[str | None, str]:
        spec = spec.strip()
        if "/" in spec:
            left, right = spec.split("/", 1)
            if left in self.providers and right:
                return left, right
        if ":" in spec:
            left, right = spec.split(":", 1)
            if left in self.providers and right:
                return left, right
        return None, spec

    def _resolve_initial_model(self, spec: str) -> tuple[str, str]:
        if "custom" in self.providers and spec and "/" not in spec:
            return "custom", spec
        if spec:
            prov, mid = self._split_spec(spec)
            if prov:
                return prov, mid
            # Try matching against catalog
            catalog = self.get_catalog()
            for entry in catalog:
                if entry.model_id == spec or entry.full_id == spec:
                    return entry.provider, entry.model_id
            low = spec.lower()
            for entry in catalog:
                if low in entry.full_id.lower():
                    return entry.provider, entry.model_id
            # Fall back to first provider with raw spec
            first = next(iter(self.providers))
            return first, spec

        catalog = self.get_catalog()
        if catalog:
            return catalog[0].provider, catalog[0].model_id
        first = next(iter(self.providers))
        return first, ""

    def get_catalog(self, refresh: bool = False) -> list[ModelEntry]:
        if self._catalog is not None and not refresh:
            return self._catalog
        ordered = list(self.providers.values())
        results: dict[str, list[ModelEntry]] = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, len(ordered))) as pool:
            futs = {pool.submit(discover_provider, p): p.name for p in ordered}
            for fut in concurrent.futures.as_completed(futs):
                pname = futs[fut]
                try:
                    results[pname] = fut.result()
                except Exception:
                    results[pname] = []
        merged: list[ModelEntry] = []
        for p in ordered:
            merged.extend(results.get(p.name, []))
        self._catalog = merged
        return merged

    def list_models(self, refresh: bool = False) -> None:
        catalog = self.get_catalog(refresh=refresh)
        if not catalog:
            print(bold_yellow("nenhum modelo encontrado nos providers configurados"))
            return
        prof = self.active_profile
        header = f"── modelos disponíveis ({len(catalog)})"
        if prof:
            header += f" · perfil {self.provider_name}: {prof.label}"
        header += " ──"
        print(bold_blue(header))
        for idx, m in enumerate(catalog, 1):
            marker = "*" if (m.provider == self.provider_name and m.model_id == self.model_id) else " "
            line = f"  {marker} [{idx:2d}] {m.full_id:<48}"
            if marker == "*":
                print(f"{bold_green(line)} {dim(m.info)}")
            else:
                print(f"{line} {dim(m.info)}")
        print(dim('dica: "/model" (fzf), "/model <n>" ou "/model <filtro>" · "/refresh" para atualizar'))

    def pick_model_interactive(self, refresh: bool = False) -> bool:
        catalog = self.get_catalog(refresh=refresh)
        if not catalog:
            print(bold_yellow("nenhum modelo disponível"), file=sys.stderr)
            return False

        if shutil.which("fzf"):
            lines = "\n".join(f"{m.full_id}\t{m.info}" for m in catalog)
            prompt = f"model ({self.full_model}) > " if self.model_id else "model > "
            res = subprocess.run(
                [
                    "fzf",
                    "--height=45%",
                    "--reverse",
                    f"--prompt={prompt}",
                    "--with-nth=1,2",
                    "--delimiter=\t",
                ],
                input=lines,
                stdout=subprocess.PIPE,
                text=True,
            )
            if res.returncode != 0 or not res.stdout.strip():
                return False
            picked = res.stdout.strip().split("\t", 1)[0]
            prov, mid = self._split_spec(picked)
            if prov:
                self.provider_name, self.model_id = prov, mid
                return True
            return False

        # Fallback without fzf: numbered prompt
        self.list_models(refresh=False)
        try:
            choice = input("número ou nome do modelo (vazio cancela): ").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            return False
        if not choice:
            return False
        return self.switch_model(choice)

    def switch_model(self, query: str) -> bool:
        query = query.strip()
        if not query:
            if self.pick_model_interactive():
                print(f"{bold_green('✓')} {dim('modelo ativo:')} {self.full_model}")
                return True
            return False

        catalog = self.get_catalog()
        if query.isdigit():
            idx = int(query)
            if 1 <= idx <= len(catalog):
                m = catalog[idx - 1]
                self.provider_name, self.model_id = m.provider, m.model_id
                print(f"{bold_green('✓')} {dim('modelo ativo:')} {self.full_model}")
                return True
            print(bold_yellow(f"índice {idx} inválido (use /list para ver os números)"))
            return False

        prov, mid = self._split_spec(query)
        if prov:
            # Exact or fuzzy within that provider
            low = mid.lower()
            exact = [m for m in catalog if m.provider == prov and m.model_id == mid]
            if exact:
                self.provider_name, self.model_id = prov, mid
            else:
                fuzzy = [m for m in catalog if m.provider == prov and low in m.model_id.lower()]
                if fuzzy:
                    self.provider_name, self.model_id = prov, fuzzy[0].model_id
                else:
                    self.provider_name, self.model_id = prov, mid
            print(f"{bold_green('✓')} {dim('modelo ativo:')} {self.full_model}")
            return True

        low = query.lower()
        for m in catalog:
            if low in m.full_id.lower():
                self.provider_name, self.model_id = m.provider, m.model_id
                print(f"{bold_green('✓')} {dim('modelo ativo:')} {self.full_model}")
                return True

        # Unlisted model on active provider
        self.model_id = query
        print(f"{bold_green('✓')} {dim('modelo ativo:')} {self.full_model}")
        return True

    def set_profile(self, arg: str = "", quiet: bool = False) -> None:
        profs = self.provider.profiles
        if not profs:
            if not quiet:
                print(dim(f"provider '{self.provider_name}' não possui perfis configurados"))
            return

        names = list(profs.keys())
        arg = arg.strip().lower()
        if not arg:
            # Cycle through configured profiles
            cur = self.active_profiles.get(self.provider_name)
            nxt = names[(names.index(cur) + 1) % len(names)] if cur in names else names[0]
            self.active_profiles[self.provider_name] = nxt
        elif arg in ("off", "none", "default"):
            self.active_profiles[self.provider_name] = None
        elif arg in profs:
            self.active_profiles[self.provider_name] = arg
        else:
            matches = [n for n in names if n.startswith(arg)]
            if len(matches) == 1:
                self.active_profiles[self.provider_name] = matches[0]
            else:
                if not quiet:
                    opts = "|".join(names)
                    print(dim(f"uso: /profile [{opts}|off]"))
                return

        if not quiet:
            p = self.active_profile
            label = p.label if p else "padrão"
            print(dim(f"perfil {self.provider_name}: {label}"))

    def send_turn(self, user_text: str, oneshot: bool = False) -> bool:
        if not self.model_id:
            print(bold_red("erro: nenhum modelo selecionado (use /model)"), file=sys.stderr)
            return False

        encoded_imgs: list[tuple[str, str]] = []
        for path in self.pending_images:
            try:
                encoded_imgs.append(encode_image(path))
            except OSError as e:
                print(bold_yellow(f"aviso: não foi possível ler imagem '{path}': {e}"), file=sys.stderr)

        user_msg = Message(role="user", text=user_text, images=encoded_imgs)
        convo = [*self.messages, user_msg]
        extra_body = self.active_profile.extra_body if self.active_profile else {}

        has_status = False
        if not oneshot:
            tag = self.model_id
            if self.active_profile:
                tag += f" · {self.active_profile.name}"
            status_write(dim(f"... {tag}"))
            has_status = True

        reply_chunks: list[str] = []
        in_thinking = False
        started_output = False
        shown_thinking_status = False
        interrupted = False

        def clear_status() -> None:
            nonlocal has_status
            if has_status:
                status_clear()
                has_status = False

        try:
            for kind, chunk in stream_chat(
                self.provider, self.model_id, convo, self.system_prompt, extra_body
            ):
                if kind == "think":
                    if self.show_thinking and not oneshot:
                        if not started_output:
                            clear_status()
                            started_output = True
                        if not in_thinking:
                            in_thinking = True
                        sys.stdout.write(dim(chunk))
                        sys.stdout.flush()
                    elif not started_output and not oneshot and not shown_thinking_status:
                        clear_status()
                        status_write(dim("... pensando"))
                        has_status = True
                        shown_thinking_status = True
                else:
                    if not started_output:
                        clear_status()
                        started_output = True
                    elif in_thinking:
                        sys.stdout.write("\n\n")
                        in_thinking = False
                    reply_chunks.append(chunk)
                    sys.stdout.write(chunk)
                    sys.stdout.flush()
        except KeyboardInterrupt:
            interrupted = True
            clear_status()
            if IS_TTY_OUT:
                sys.stdout.write(f"\n{dim('^C (interrompido)')}\n")
                sys.stdout.flush()
        except APIError as e:
            if not started_output:
                clear_status()
            else:
                sys.stdout.write("\n")
            print(f"{bold_red(f'erro ({self.full_model}):')} {e}", file=sys.stderr)
            return False
        except Exception as e:
            if not started_output:
                clear_status()
            else:
                sys.stdout.write("\n")
            print(f"{bold_red('erro inesperado:')} {e}", file=sys.stderr)
            return False

        clear_status()

        reply_text = "".join(reply_chunks)
        if not oneshot and started_output and not interrupted:
            if not reply_text.endswith("\n"):
                sys.stdout.write("\n")
            sys.stdout.write("\n")
            sys.stdout.flush()
        elif oneshot and reply_text and not reply_text.endswith("\n"):
            sys.stdout.write("\n")
            sys.stdout.flush()

        if not reply_text:
            if not interrupted:
                print(bold_yellow("(resposta vazia)"), file=sys.stderr)
            return False

        self.messages.append(user_msg)
        self.messages.append(Message(role="assistant", text=reply_text))
        self.pending_images.clear()
        self.last_reply = reply_text
        return True

    def print_banner(self) -> None:
        tag = self.full_model
        if self.active_profile:
            tag += f" [{self.active_profile.name}]"
        print(dim(f"ai-repl ({tag}) · /list /model /profile /think /img /clip /copy /clear /q"))

    def prompt_str(self) -> str:
        tag = self.full_model
        if self.active_profile:
            tag += f"·{self.active_profile.name}"
        parts = [rl_wrap("2", f"({tag}) ")]
        if self.pending_images:
            parts.append(rl_wrap("1;33", f"[{len(self.pending_images)} img]") + " ")
        parts.append(rl_wrap("1;34", ">") + " ")
        return "".join(parts)

    def handle_command(self, line: str) -> bool:
        """Returns False to quit REPL, True to continue."""
        cmd, _, rest = line.partition(" ")
        rest = rest.strip()

        if (cmd in ("/q", "/quit")) or (cmd == "exit" and not rest):
            return False
        if cmd in ("/clear", "/c"):
            self.messages.clear()
            self.pending_images.clear()
            if IS_TTY_OUT:
                sys.stdout.write("\033[2J\033[H")
                sys.stdout.flush()
            self.print_banner()
        elif cmd in ("/list", "/ls", "/models") or (cmd in ("list", "models") and not rest):
            self.list_models(refresh=rest in ("-r", "--refresh", "refresh"))
        elif cmd == "/refresh":
            self.list_models(refresh=True)
        elif cmd == "/model" or (cmd == "model" and not rest):
            self.switch_model(rest)
        elif cmd in ("/profile", "/hw", "/device"):
            self.set_profile(rest)
        elif cmd == "/think":
            self.show_thinking = not self.show_thinking
            print(dim(f"exibir raciocínio: {'on' if self.show_thinking else 'off'}"))
        elif cmd == "/system":
            if not rest:
                cur = self.system_prompt or "(vazio)"
                print(dim(f"system prompt: {cur}"))
            elif rest in ("clear", "off", "none"):
                self.system_prompt = ""
                print(dim("system prompt limpo"))
            else:
                self.system_prompt = rest
                print(dim("✓ system prompt atualizado"))
        elif cmd in ("/copy", "/y"):
            if not self.last_reply:
                print(dim("nenhuma resposta para copiar"))
            elif copy_to_clipboard(self.last_reply):
                print(dim("✓ resposta copiada para o clipboard"))
            else:
                print(bold_yellow("nenhum utilitário de clipboard disponível"))
        elif cmd in ("/img", "/s"):
            self.img_counter += 1
            shot = self.session_dir / f"shot-{self.img_counter}.png"
            if capture_screenshot(shot):
                self.pending_images.append(str(shot))
                print(dim(f"+ screenshot anexado ({len(self.pending_images)} no total)"))
            else:
                shot.unlink(missing_ok=True)
                print(dim("captura cancelada"))
        elif cmd == "/clip":
            self.img_counter += 1
            shot = self.session_dir / f"clip-{self.img_counter}.png"
            if paste_image_from_clipboard(shot):
                self.pending_images.append(str(shot))
                print(dim(f"+ imagem do clipboard anexada ({len(self.pending_images)} no total)"))
            else:
                shot.unlink(missing_ok=True)
                print(dim("nenhuma imagem PNG no clipboard"))
        elif cmd == "/attach":
            if not rest:
                print(dim("uso: /attach <caminho_da_imagem>"))
            else:
                p = Path(rest).expanduser()
                if p.is_file():
                    self.pending_images.append(str(p))
                    print(dim(f"+ {p.name} anexado ({len(self.pending_images)} no total)"))
                else:
                    print(bold_yellow(f"arquivo não encontrado: {rest}"))
        elif cmd == "/drop":
            self.pending_images.clear()
            print(dim("anexos pendentes removidos"))
        elif cmd in ("/help", "?") or (cmd == "help" and not rest):
            print(
                dim(
                    "comandos:\n"
                    "  /list (/ls) [-r]    listar modelos descobertos de todos os providers\n"
                    "  /refresh            atualizar catálogo de modelos ao vivo\n"
                    "  /model [n|nome]     seletor fzf, índice (/model 1) ou filtro (/model flash)\n"
                    "  /profile (/hw) [p]  alternar perfil do provider ativo (ex: cpu, gpu)\n"
                    "  /think              alternar exibição de raciocínio/thinking\n"
                    "  /system [txt|clear] ver ou definir system prompt da sessão\n"
                    "  /img (/s)           capturar área da tela e anexar\n"
                    "  /clip               anexar imagem do clipboard\n"
                    "  /attach <arquivo>   anexar imagem do disco\n"
                    "  /drop               remover imagens pendentes\n"
                    "  /copy (/y)          copiar última resposta para o clipboard\n"
                    "  /clear (/c)         limpar histórico da conversa\n"
                    "  /q (Ctrl+D)         sair"
                )
            )
        else:
            self.send_turn(line, oneshot=False)
        return True

    def setup_readline(self) -> None:
        try:
            import readline
        except ImportError:
            return

        def completer(text: str, state: int) -> str | None:
            buf = readline.get_line_buffer()
            if buf.startswith("/model ") and self._catalog:
                options = [m.full_id for m in self._catalog if text.lower() in m.full_id.lower()]
            elif buf.startswith(("/profile ", "/hw ")):
                options = [p for p in self.provider.profiles if p.startswith(text)]
            elif buf.startswith("/"):
                options = [c for c in self.COMMANDS if c.startswith(text)]
            else:
                options = []
            return options[state] if state < len(options) else None

        readline.set_completer_delims(" \t\n")
        readline.set_completer(completer)
        readline.parse_and_bind("tab: complete")


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="ai-repl",
        description="Provider-agnostic, streaming, suckless AI REPL & CLI.",
    )
    p.add_argument("-m", "--model", help="Modelo inicial (provider/model ou filtro)")
    p.add_argument("-i", "--image", action="append", default=[], help="Anexar imagem (repetível)")
    p.add_argument("-s", "--system", default=None, help="System prompt da sessão")
    p.add_argument("-p", "--profile", "--hw", dest="profile", help="Perfil inicial do provider")
    p.add_argument("--pick", action="store_true", help="Abrir seletor de modelo antes de iniciar")
    p.add_argument("-1", "--oneshot", action="store_true", help="Enviar uma única vez e sair")
    p.add_argument("-t", "--think", action="store_true", help="Exibir tokens de raciocínio")
    p.add_argument("-l", "--list-models", action="store_true", help="Listar modelos e sair")
    p.add_argument("-d", "--cleanup-dir", help="Diretório temporário a remover ao sair")
    p.add_argument("-c", "--config", help="Caminho para config.toml")
    p.add_argument("-u", "--base-url", help="Base URL OpenAI-compatível ad-hoc")
    p.add_argument("--api-key", help="API key para --base-url ad-hoc")
    p.add_argument("prompt", nargs="*", help="Prompt inicial opcional")
    return p


def main(argv: list[str] | None = None) -> int:
    args = build_arg_parser().parse_args(argv)

    session_dir = Path(tempfile.mkdtemp(prefix="ai-repl."))
    cleanup_dir = Path(args.cleanup_dir) if args.cleanup_dir else None

    def cleanup() -> None:
        shutil.rmtree(session_dir, ignore_errors=True)
        if cleanup_dir and cleanup_dir.is_dir():
            shutil.rmtree(cleanup_dir, ignore_errors=True)

    atexit.register(cleanup)
    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda _s, _f: sys.exit(128 + _s))

    providers, settings = load_config(args)
    session = Session(providers, settings, session_dir, initial_profile=args.profile)

    if args.list_models:
        for m in session.get_catalog(refresh=True):
            print(f"{m.full_id}\t{m.info}")
        return 0

    for img in args.image:
        if Path(img).is_file():
            session.pending_images.append(img)
        else:
            print(bold_yellow(f"aviso: imagem não encontrada: {img}"), file=sys.stderr)

    # Read piped stdin if present
    stdin_text = ""
    if not IS_TTY_IN:
        stdin_text = sys.stdin.read().strip()

    prompt_text = " ".join(args.prompt).strip()
    if stdin_text and prompt_text:
        initial_prompt = f"{prompt_text}\n\n{stdin_text}"
    else:
        initial_prompt = prompt_text or stdin_text

    oneshot = args.oneshot or (not IS_TTY_IN) or (not IS_TTY_OUT)

    if args.pick and IS_TTY_IN and IS_TTY_OUT:
        if not session.pick_model_interactive():
            return 0

    if oneshot:
        if not initial_prompt and not session.pending_images:
            print(bold_red("erro: nenhum prompt fornecido no modo oneshot"), file=sys.stderr)
            return 1
        ok = session.send_turn(initial_prompt, oneshot=True)
        return 0 if ok else 1

    # Interactive REPL
    session.setup_readline()
    session.print_banner()

    if initial_prompt:
        prefix = f"{bold_yellow(f'[{len(session.pending_images)} img]')} " if session.pending_images else ""
        print(f"{prefix}{bold_blue('>')} {initial_prompt}")
        session.send_turn(initial_prompt, oneshot=False)

    while True:
        try:
            line = input(session.prompt_str())
        except EOFError:
            print()
            break
        except KeyboardInterrupt:
            print()
            continue

        stripped = line.strip()
        if not stripped:
            continue
        if not session.handle_command(stripped):
            break

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
