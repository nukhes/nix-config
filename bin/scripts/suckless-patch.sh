#!/usr/bin/env bash
set -euo pipefail

# suckless-patch — Surgical Git-backed patch workflow for NixOS suckless packages.
# Uses pure flake outputs (.#<tool>.upstreamSrc, .#<tool>.patchManifest, .#<tool>.patchedSrc)
# and keeps temporary worktrees in ${XDG_CACHE_HOME}/suckless-patch so the flake tree stays clean.

CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/suckless-patch"
KNOWN_TOOLS=(dwm st dmenu slock)

die() {
  printf 'suckless-patch: ERROR: %s\n' "$*" >&2
  exit 1
}

info() {
  printf 'suckless-patch: %s\n' "$*"
}

usage() {
  cat <<'EOF'
Usage: suckless-patch <command> [args...]

Commands:
  status                        Show pinned upstream versions, active patches, and worktrees
  init <tool> [--force]         Unpack pinned nixpkgs src into cache git repo & apply full patch stack
  apply <tool> <file-or-url>    Apply a diff into the worktree (falls back to --3way on conflict)
  export <tool> [--from <ref>]  Export commits above local-base (or <ref>) to pkgs/suckless/<tool>/patches/
  test <tool>                   Fast isolated Nix build (nix build .#<tool>) with --fuzz=0
  inspect <tool> [--diff]       Build .#<tool>.patchedSrc and print path (or unified diff vs upstream)
  clean [tool]                  Remove temporary worktree(s) from cache

Supported tools: dwm, st, dmenu, slock
EOF
}

find_repo_root() {
  local dir="$PWD"
  while [ "$dir" != "/" ]; do
    if [ -f "$dir/flake.nix" ] && [ -d "$dir/pkgs/suckless" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  die "run from inside nix-config (could not locate flake.nix + pkgs/suckless)"
}

validate_tool() {
  local tool="$1"
  local repo_root="$2"
  [ -d "$repo_root/pkgs/suckless/$tool" ] || die "unknown tool '$tool' (expected directory pkgs/suckless/$tool)"
}

work_dir_for() {
  printf '%s/%s\n' "$CACHE_ROOT" "$1"
}

cmd_status() {
  local repo_root
  repo_root="$(find_repo_root)"
  printf '%-8s %-10s %-10s %s\n' "TOOL" "UPSTREAM" "PATCHES" "WORKTREE"
  printf '%-8s %-10s %-10s %s\n' "----" "--------" "-------" "--------"
  for tool in "${KNOWN_TOOLS[@]}"; do
    local ver count wdir state
    ver="$(nix eval --raw "${repo_root}#${tool}.version" 2>/dev/null || printf 'unknown')"
    count="$(nix eval "${repo_root}#${tool}.sucklessMeta.enabledPatches" --apply 'builtins.length' 2>/dev/null || printf '?')"
    wdir="$(work_dir_for "$tool")"
    if [ -d "$wdir/.git" ]; then
      state="active ($wdir)"
    else
      state="none"
    fi
    printf '%-8s %-10s %-10s %s\n' "$tool" "$ver" "${count} bundle(s)" "$state"
  done
}

cmd_init() {
  local tool="${1:-}"
  local force="${2:-}"
  [ -n "$tool" ] || die "usage: suckless-patch init <tool> [--force]"

  local repo_root wdir src ver manifest
  repo_root="$(find_repo_root)"
  validate_tool "$tool" "$repo_root"

  wdir="$(work_dir_for "$tool")"
  if [ -e "$wdir" ]; then
    if [ "$force" = "--force" ]; then
      rm -rf "$wdir"
    else
      die "worktree already exists at $wdir (pass --force or run 'suckless-patch clean $tool')"
    fi
  fi

  ver="$(nix eval --raw "${repo_root}#${tool}.version")"
  info "Resolving pinned upstream src for ${tool}-${ver}..."
  src="$(nix build --no-link --print-out-paths "${repo_root}#${tool}.upstreamSrc")"

  info "Resolving ordered patch manifest for ${tool}..."
  manifest="$(nix build --no-link --print-out-paths "${repo_root}#${tool}.patchManifest")"

  mkdir -p "$CACHE_ROOT"
  cp -r "$src" "$wdir"
  chmod -R u+w "$wdir"

  git -C "$wdir" init -q
  git -C "$wdir" config user.name "suckless-patch"
  git -C "$wdir" config user.email "suckless-patch@local"
  git -C "$wdir" add -A
  git -C "$wdir" commit -q -m "upstream: ${tool}-${ver}"
  git -C "$wdir" tag upstream-base

  local total local_base_tagged=0
  total="$(jq 'length' "$manifest")"

  if [ "$total" -gt 0 ]; then
    info "Applying ${total} patch(es) in exact Nix build order..."
    while IFS=$'\t' read -r p_name p_path p_local; do
      if [ "$p_local" = "true" ] && [ "$local_base_tagged" -eq 0 ]; then
        git -C "$wdir" tag local-base
        local_base_tagged=1
      fi

      local kind="fetched"
      [ "$p_local" = "true" ] && kind="local"

      if git -C "$wdir" apply --index "$p_path" 2>/dev/null; then
        git -C "$wdir" commit -q -m "${p_name%.patch}"
        info "  [OK] (${kind}) ${p_name}"
      else
        printf '\n' >&2
        info "  [CONFLICT] (${kind}) ${p_name} did not apply cleanly!"
        info "  Worktree paused at: $wdir"
        info "  Resolve interactively:"
        info "    cd $wdir"
        info "    git apply --3way --reject $p_path"
        info "    # Test compile (dwm/dmenu/slock): nix develop ${repo_root}#suckless -c bash -c 'cp config.def.h config.h && make'"
        info "    git add -A && git commit -m '${p_name%.patch}'"
        info "  Then export updated local patches with: suckless-patch export $tool"
        exit 2
      fi
    done < <(jq -r '.[] | [.name, .path, (.isLocal | tostring)] | @tsv' "$manifest")
  else
    info "No active patches configured for ${tool} (upstream-base ready)."
  fi

  if [ "$local_base_tagged" -eq 0 ]; then
    git -C "$wdir" tag local-base
  fi

  info "Worktree ready: $wdir"
  info "Tags: upstream-base (vanilla ${tool}-${ver}), local-base (base for 'export')"
}

cmd_apply() {
  local tool="${1:-}"
  local source="${2:-}"
  [ -n "$tool" ] && [ -n "$source" ] || die "usage: suckless-patch apply <tool> <file-or-url>"

  local repo_root wdir tmp_patch="" patch_file
  repo_root="$(find_repo_root)"
  validate_tool "$tool" "$repo_root"
  wdir="$(work_dir_for "$tool")"
  [ -d "$wdir/.git" ] || die "no worktree for '$tool' — run 'suckless-patch init $tool' first"

  if [[ "$source" =~ ^https?:// ]]; then
    tmp_patch="$(mktemp --suffix=.patch)"
    # shellcheck disable=SC2064
    trap "rm -f -- $(printf '%q' "$tmp_patch")" EXIT
    info "Downloading $source..."
    curl -fsSL "$source" -o "$tmp_patch"
    patch_file="$tmp_patch"
  else
    [ -f "$source" ] || die "patch file not found: $source"
    patch_file="$(realpath "$source")"
  fi

  if git -C "$wdir" apply --check "$patch_file" 2>/dev/null; then
    git -C "$wdir" apply --index "$patch_file"
    info "Applied cleanly and staged in $wdir."
    info "Test build, then commit: git -C $wdir commit -m '<patch-slug>'"
  else
    info "Clean apply failed; attempting 3-way merge (--3way)..."
    if git -C "$wdir" apply --3way "$patch_file"; then
      info "3-way merge succeeded in $wdir. Review 'git -C $wdir diff' and commit."
    else
      info "Conflicts marked in $wdir. Resolve <<<<<<< markers, stage with 'git add -A', and commit."
      exit 2
    fi
  fi
}

cmd_export() {
  local tool="${1:-}"
  shift || true
  [ -n "$tool" ] || die "usage: suckless-patch export <tool> [--from <ref>]"

  local base_ref="local-base"
  if [ "${1:-}" = "--from" ]; then
    base_ref="${2:-}"
    [ -n "$base_ref" ] || die "missing argument for --from"
  fi

  local repo_root wdir patch_dir
  repo_root="$(find_repo_root)"
  validate_tool "$tool" "$repo_root"
  wdir="$(work_dir_for "$tool")"
  [ -d "$wdir/.git" ] || die "no worktree for '$tool' — run 'suckless-patch init $tool' first"

  if [ -n "$(git -C "$wdir" status --porcelain)" ]; then
    die "worktree $wdir has uncommitted changes; commit or clean them before exporting"
  fi

  git -C "$wdir" rev-parse --verify "${base_ref}^{commit}" >/dev/null 2>&1 \
    || die "invalid --from ref '${base_ref}' in $wdir"
  mapfile -t commits < <(git -C "$wdir" rev-list --reverse "${base_ref}..HEAD")
  [ "${#commits[@]}" -gt 0 ] || die "no commits above '${base_ref}' in $wdir"

  patch_dir="$repo_root/pkgs/suckless/$tool/patches"
  mkdir -p "$patch_dir"

  local idx=1
  for sha in "${commits[@]}"; do
    local subject slug num out_file
    subject="$(git -C "$wdir" show -s --format=%s "$sha")"
    slug="$(printf '%s' "$subject" | tr '[:upper:]' '[:lower:]' | sed -E 's/^[0-9]+-//; s/[^a-z0-9]+/-/g; s/^-+|-+$//g')"
    [ -n "$slug" ] || slug="patch"
    num="$(printf '%02d' "$idx")"
    out_file="$patch_dir/${num}-${slug}.patch"

    {
      printf '# Patch: %s\n' "$slug"
      printf '# Exported by suckless-patch from commit %s\n\n' "${sha:0:12}"
      git -C "$wdir" diff-tree -p --no-commit-id "$sha"
    } > "$out_file"
    info "Exported: $out_file"
    idx=$((idx + 1))
  done

  info "Done. Stage new files with 'git add pkgs/suckless/$tool/patches' so Nix flakes can see them."
}

cmd_test() {
  local tool="${1:-}"
  [ -n "$tool" ] || die "usage: suckless-patch test <tool>"

  local repo_root
  repo_root="$(find_repo_root)"
  validate_tool "$tool" "$repo_root"

  info "Building .#${tool} (strict --fuzz=0 + configEdits + compile)..."
  nix build --no-link "${repo_root}#${tool}"
  info "PASS: ${tool} built cleanly."
}

cmd_inspect() {
  local tool="${1:-}"
  local mode="${2:-}"
  [ -n "$tool" ] || die "usage: suckless-patch inspect <tool> [--diff]"

  local repo_root patched_src upstream_src
  repo_root="$(find_repo_root)"
  validate_tool "$tool" "$repo_root"

  patched_src="$(nix build --no-link --print-out-paths "${repo_root}#${tool}.patchedSrc")"
  if [ "$mode" = "--diff" ]; then
    upstream_src="$(nix build --no-link --print-out-paths "${repo_root}#${tool}.upstreamSrc")"
    diff -ruN "$upstream_src" "$patched_src" || true
  else
    printf '%s\n' "$patched_src"
  fi
}

cmd_clean() {
  local tool="${1:-}"
  if [ -n "$tool" ]; then
    local repo_root wdir
    repo_root="$(find_repo_root)"
    validate_tool "$tool" "$repo_root"
    wdir="$(work_dir_for "$tool")"
    rm -rf "$wdir"
    info "Removed $wdir"
  else
    rm -rf "$CACHE_ROOT"
    info "Removed all worktrees in $CACHE_ROOT"
  fi
}

case "${1:-}" in
  status)  shift; cmd_status "$@" ;;
  init)    shift; cmd_init "$@" ;;
  apply)   shift; cmd_apply "$@" ;;
  export)  shift; cmd_export "$@" ;;
  test)    shift; cmd_test "$@" ;;
  inspect) shift; cmd_inspect "$@" ;;
  clean)   shift; cmd_clean "$@" ;;
  -h|--help|"") usage ;;
  *) die "unknown command '$1' (run 'suckless-patch --help')" ;;
esac
