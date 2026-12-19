# Suckless Patching Architecture & Playbook

This document describes the technical architecture, rules, and workflows used in `nix-config` to build and patch suckless tools (`dwm`, `st`, `dmenu`, `slock`, and any future tool such as `tabbed` or `sent`) in a **surgical, zero-fuzz, update-resilient** manner.

---

## 1. Three-Layer Architecture

Suckless setups usually rot across upgrades because upstream source, C behavioral patches, build flags, and personal theme/keybinding configuration get tangled into a single monolithic fork or opaque `awk` script.

This repository enforces a strict **3-layer separation**:

```mermaid
flowchart TD
    L1["Layer 1: Upstream Source (nixpkgs)<br/>pkgs.dwm · pkgs.st · pkgs.dmenu · pkgs.slock"]
    L2["Layer 2: Behavioral Patches (patchPhase)<br/>• Pure upstream diffs (fetchurl + SRI hash)<br/>• Curated local diffs (pkgs/suckless/<tool>/patches/*.patch)<br/>• Strict precision: patch -p1 --fuzz=0<br/>• Patch Bundles: extraLibs + extraPkgConfigLibs + flags"]
    L3["Layer 3: Declarative Surgical Config (postPatch)<br/>• Fail-fast configEdits (replace / prepend / replaceBlock / appendToBlock / removeLine)<br/>• Stylix base16 palette (driven by config.my.font) + commands + keybindings<br/>• Extra compiler/linker flags appended cleanly to config.mk EOF"]
    OUT["Outputs & Verification<br/>• Compiled binary (dwm / st / dmenu / slock)<br/>• passthru.patchedSrc (exact final C tree for audit)<br/>• passthru.patchManifest + passthru.upstreamSrc<br/>• nix flake check (suckless-*)"]

    L1 --> L2 --> L3 --> OUT
```

### Repository Layout

```text
pkgs/suckless/
├── mkSuckless.nix              # Generic surgical builder engine
├── dwm/
│   ├── default.nix             # Declarative dwm stack (systray + vanitygaps/smartgaps + findcmd)
│   └── patches/
│       ├── 01-systray.patch
│       ├── 02-vanitygaps.patch
│       └── 03-findcmd-dmenumon.patch
├── st/
│   ├── default.nix             # Declarative st stack (scrollback + boxdraw + glyph-wide + sixel)
│   └── patches/
│       ├── 01-boxdraw.patch
│       ├── 02-glyph-wide-support.patch
│       └── 03-sixel.patch
├── dmenu/
│   └── default.nix             # Stylix-themed dmenu defaults (patches/ created on demand)
└── slock/
    └── default.nix             # Stylix-themed slock defaults (patches/ created on demand)

modules/nixos/suckless.nix      # Centralized Stylix theme & my.suckless.{extraPatches,packages}
bin/scripts/suckless-patch.sh   # Git-backed CLI for authoring, 3-way merge, export, and testing
```

---

## 2. The `mkSuckless` Engine

All suckless tools are built through [`pkgs/suckless/mkSuckless.nix`](../pkgs/suckless/mkSuckless.nix).

### Top-Level Contract

```nix
mkSuckless {
  basePkg = pkgs.st;            # Upstream nixpkgs derivation
  strictFuzz = true;            # Default: enforces patchFlags = [ "-p1" "--fuzz=0" ]
  patches = [ ... ];            # Plain paths/derivations OR structured Patch Bundles
  extraLibs = [ ];              # Extra buildInputs (C libraries)
  nativeBuildInputs = [ ];      # Extra build-time tools
  extraPkgConfigLibs = [ ];     # Resolved via pkg-config --cflags / --libs into config.mk
  extraCFlags = [ ];            # Appended as CPPFLAGS += ... in config.mk
  extraLdFlags = [ ];           # Appended as LIBS += ... in config.mk
  extraMakeFlags = [ ];         # Appended to makeFlags
  configEdits = [ ... ];        # Fail-fast surgical edits (Layer 3)
  extraPostPatch = "";          # Escape hatch for rare ad-hoc shell hooks
}
```

### Patch Bundles (for Advanced Patches)

An advanced suckless patch is rarely just a `.diff` file — it often needs C libraries, `pkg-config` flags, and default knob overrides in `config.def.h`. A **Patch Bundle** encapsulates all of those atomically:

```nix
{
  name = "sixel";                       # Required human-readable identifier
  enable = true;                        # Instant on/off toggle without deleting code
  patch = ./patches/03-sixel.patch;     # Or `patches = [ ... ];` for a multi-diff group
  extraLibs = [ pkgs.imlib2 ];          # Added to buildInputs
  extraPkgConfigLibs = [ "imlib2" ];    # Injected into config.mk EOF via pkg-config
  extraCFlags = [ ];                    # Optional CPPFLAGS
  extraLdFlags = [ ];                   # Optional LIBS
  configEdits = [ ];                    # Patch-specific config.def.h tweaks
  postPatch = "";                       # Optional post-patch hook
  meta = {
    url = "https://github.com/bakkeby/st-flexipatch";
    upstreamVersion = "0.9.3";
    notes = "Inline SIXEL graphics with imlib2 scaling and scrollback support.";
  };
}
```

### Surgical `configEdits` Primitives

Every primitive defaults to `file = "config.def.h"` and is **fail-fast**: `replace` and `prepend` (with `after`) use `substituteInPlace --replace-fail` (aborting if 0 matches are found), while the `awk`-backed block/line primitives (`replaceBlock`, `appendToBlock`, `removeLine`) strictly enforce `matched == 1` and abort with a `[mkSuckless] ERROR` message identifying the exact label, regex, and file:

| `type` | Required Fields | Behavior |
| --- | --- | --- |
| `replace` | `old`, `new` | Exact string replacement via `substituteInPlace --replace-fail`. |
| `prepend` | `text` (optional `after`) | Inserts `text` at the top of `file` or immediately after the exact `after` line (ideal for `#include <...>`). |
| `replaceBlock` | `startPattern`, `content` (optional `endPattern`, default `^\};`) | Replaces an entire C declaration block; asserts `matched == 1` and block closure. |
| `appendToBlock` | `startPattern`, `content` (optional `endPattern`, default `^\};`) | Appends entries right before `endPattern` (ideal for `keys[]`, `rules[]`, `buttons[]`) while preserving upstream defaults. |
| `removeLine` | `pattern` | Removes a single line matching regex `pattern`; asserts `matched == 1`. |

### Built-in Inspection Outputs (`passthru`)

Every derivation returned by `mkSuckless` exposes:

- `.patchedSrc`: lightweight derivation containing the exact post-patch source tree (`config.def.h`, `config.mk`, `.c`/`.h` files) compiled into the binary.
- `.upstreamSrc`: the unmodified upstream `src` from pinned `nixpkgs`.
- `.patchManifest`: JSON manifest of all enabled patches in exact application order (used by `suckless-patch` in pure flake mode).
- `.sucklessMeta`: structured metadata listing `pname`, `version`, `strictFuzz`, enabled/disabled bundles, and `pkg-config` deps.

---

## 3. Golden Rules for Surgical, Update-Resilient Patching

1. **Never vendor upstream source trees.** Always build on top of `pkgs.<tool>` from `nixpkgs` so `flake.lock` tracks upstream bugfixes and security updates automatically.
2. **Keep patches atomic and independently compilable.** Each `.patch` implements one logical feature and includes minimal upstream-style defaults in `config.def.h` so `make` succeeds at every commit in the patch stack.
3. **Zero personal config inside `.patch` files.** Colors, fonts, personal keybindings, and host commands belong exclusively in Layer 3 (`configEdits`) driven by `modules/nixos/suckless.nix` (Stylix, configured via `config.my.font`).
4. **Never disable `--fuzz=0` permanently.** GNU `patch --fuzz=0` still permits **line offsets** (resilience when upstream adds lines elsewhere in the file), while rejecting **context fuzz** that could silently misplace C statements.
5. **Never patch `config.mk` to add C libraries.** Always declare `extraLibs` and `extraPkgConfigLibs` (or `extraCFlags`/`extraLdFlags`) in the Patch Bundle. `mkSuckless` appends them to `config.mk` **after** `nixpkgs`' own `postPatch`, completely avoiding collisions with upstream hooks like `st`'s `substituteInPlace config.mk --replace-fail "-lX11 -lutil -lXft" ...`.
6. **Respect canonical patch ordering.** When stacking multiple advanced patches, order from lowest-level infrastructure to highest-level presentation:
   - `dwm`: core/IPC/xrdb → bar/systray → layouts/gaps → window rules/swallow → visuals/alpha
   - `st`: history/scrollback → glyph/boxdraw rendering → graphics (sixel) → visual polish (alpha/padding)
7. **Prefer pure upstream `fetchurl` diffs whenever they apply with `--fuzz=0`.** Only store a local `.patch` in `pkgs/suckless/<tool>/patches/` when an upstream diff targets an older release or needs conflict resolution against another patch in your stack.

---

## 4. Practical Playbooks

All fast verification and development commands are exposed directly in `flake.nix`:

- `nix build .#dwm .#st .#dmenu .#slock --no-link`
- `nix flake check` (runs `suckless-dwm`, `suckless-st`, `suckless-dmenu`, `suckless-slock`, `suckless-patch-cli`)
- `nix develop .#suckless` (provides `gcc`, `make`, `pkg-config`, X11/Xft/Xinerama/Xrender/Xrandr/imlib2 headers, `git`, and `suckless-patch`)

### Playbook A: Applying a Clean Upstream Patch (`fetchurl`)

Use this when a community `.diff` applies verbatim with `--fuzz=0` (example: `st`'s `scrollback` stack in `pkgs/suckless/st/default.nix`).

1. Prefetch the SRI hash:
   ```bash
   nix store prefetch-file --json https://st.suckless.org/patches/scrollback/st-scrollback-0.9.2.diff
   ```
2. Add a Patch Bundle in `pkgs/suckless/<tool>/default.nix`:
   ```nix
   {
     name = "my-feature";
     patch = pkgs.fetchurl {
       url = "https://...";
       hash = "sha256-...";
     };
     meta = {
       url = "https://...";
       upstreamVersion = "0.9.3";
     };
   }
   ```
3. Build and verify in ~2 seconds:
   ```bash
   suckless-patch test st
   ```

### Playbook B: Porting an Advanced or Conflicting Patch

Use the Git-backed `suckless-patch` CLI whenever an upstream diff targets an older release or collides with existing patches. All temporary worktrees live in `${XDG_CACHE_HOME:-$HOME/.cache}/suckless-patch/<tool>`, keeping the flake repo spotless.

1. Initialize the worktree with the exact pinned upstream source and existing patch stack:
   ```bash
   suckless-patch init st
   ```
   This creates two git tags in the cache worktree:
   - `upstream-base`: vanilla pinned upstream source
   - `local-base`: point immediately after any `fetchurl` patches (export baseline)
2. Apply the new diff (automatically falls back to `git apply --3way` on conflict):
   ```bash
   suckless-patch apply st https://st.suckless.org/patches/.../some.diff
   ```
3. If conflicts occurred, resolve the `<<<<<<<` markers in the worktree and compile-test directly inside the devShell:
   ```bash
   cd "${XDG_CACHE_HOME:-$HOME/.cache}/suckless-patch/st"
   nix develop ~/src/nix-config#suckless --command bash -c '
     cp config.def.h config.h
     make CC=gcc \
       "INCS=$(pkg-config --cflags x11 xft fontconfig freetype2 imlib2)" \
       "LIBS=-lm -lrt -lutil $(pkg-config --libs x11 xft fontconfig freetype2 imlib2)"
   '
   rm -f st *.o config.h
   git add -A && git commit -m "my-advanced-patch"
   ```
4. Export clean numbered local patches back into `pkgs/suckless/<tool>/patches/`:
   ```bash
   cd ~/src/nix-config
   suckless-patch export st
   git add pkgs/suckless/st/patches
   ```
5. Wire the new Patch Bundle in `pkgs/suckless/st/default.nix`, test, and clean up:
   ```bash
   suckless-patch test st
   suckless-patch clean st
   ```

### Playbook C: Adding Patches Requiring Extra C Libraries

Never edit `config.mk` inside a `.patch` file. Declare the dependencies on the Patch Bundle instead:

| Feature / Patch | `extraLibs` | `extraPkgConfigLibs` |
| --- | --- | --- |
| `st` Sixel (`imlib2`) | `[ pkgs.imlib2 ]` | `[ "imlib2" ]` |
| `st` / `dwm` Alpha | `[ pkgs.libxrender ]` | `[ "xrender" ]` |
| `st` Ligatures (`hb.c`) | `[ pkgs.harfbuzz ]` | `[ "harfbuzz" ]` |
| `dwm` Swallow | `[ pkgs.libxcb ]` | `[ "xcb" "xcb-res" ]` |

Example (already live in [`pkgs/suckless/st/default.nix`](../pkgs/suckless/st/default.nix)):
```nix
{
  name = "sixel";
  patch = ./patches/03-sixel.patch;
  extraLibs = [ pkgs.imlib2 ];
  extraPkgConfigLibs = [ "imlib2" ];
}
```

### Playbook D: Handling `nix flake update` Safely

1. After running `nix flake update`, validate all suckless packages before rebuilding the full OS:
   ```bash
   nix build .#dwm .#st .#dmenu .#slock --no-link
   ```
2. If all 4 pass, every patch applied with `--fuzz=0`, every `configEdits` anchor matched uniquely, and every binary compiled cleanly.
3. If a tool fails:
   - **Patch hunk failed (`--fuzz=0`)**: run `suckless-patch init <tool> --force`. It applies patches in exact Nix order and pauses on the exact failing patch with ready-to-run `git apply --3way --reject` instructions. Resolve, commit, `suckless-patch export <tool>`, and re-run `suckless-patch test <tool>`.
   - **`[mkSuckless] ERROR` (`configEdits` anchor moved)**: run `suckless-patch inspect <tool>` or inspect the upstream `config.def.h` via `nix build .#<tool>.upstreamSrc --no-link --print-out-paths`, update the anchor in `pkgs/suckless/<tool>/default.nix`, and re-test.

### Playbook E: Auditing Final C Output & Adding a New Tool

- **Audit the exact C source compiled into a binary**:
  ```bash
  suckless-patch inspect st --diff | less
  # Or get the Nix store directory containing final config.def.h, config.mk, and .c files:
  suckless-patch inspect dwm
  ```
- **Add per-host experimental patches** without modifying shared definitions:
  ```nix
  # Inside hosts/<host>/default.nix:
  my.suckless.extraPatches.dwm = [
    {
      name = "host-only-experiment";
      patch = ../../pkgs/suckless/dwm/patches/99-experiment.patch;
    }
  ];
  ```
- **Onboard a new suckless tool (e.g. `tabbed`, `sent`, `surf`)**:
  1. Create `pkgs/suckless/<tool>/default.nix` calling `mkSuckless { basePkg = pkgs.<tool>; ... }` and an empty `patches/` directory.
  2. Register it in `modules/nixos/suckless.nix` (`extraPatches.<tool>` and `packages.<tool>`).
  3. Expose it in `flake.nix` (`packages` + `checks`) and add it to `KNOWN_TOOLS` in `bin/scripts/suckless-patch.sh`.

---

## 5. Active Advanced Patch Stacks Reference

### `dwm-6.8` ([`pkgs/suckless/dwm/default.nix`](../pkgs/suckless/dwm/default.nix))

1. **`systray`** (`01-systray.patch`) — native XEmbed system tray in the dwm status bar (rebased from `dwm-systray-20260516-44dbc68.diff` to `dwm-6.8`).
2. **`vanitygaps` + `smartgaps`** (`02-vanitygaps.patch` + `configEdits` setting `gappih`/`gappiv`/`gappoh`/`gappov = 6`, `smartgaps = 1`, `borderpx = 1`) — 6px inner/outer gaps that automatically collapse outer gaps when only a single window is tiled.
3. **`findcmd-dmenumon`** (`03-findcmd-dmenumon.patch`) — injects the active monitor index (`dmenumon`) when spawning `findcmd`.

### `st-0.9.3` ([`pkgs/suckless/st/default.nix`](../pkgs/suckless/st/default.nix))

1. **`scrollback`** (`fetchurl` × 3: `scrollback-0.9.2`, `scrollback-mouse-0.9.2`, `scrollback-mouse-altscreen-20220127`) — `Shift+PageUp`/`Shift+PageDown` and mouse wheel history scrolling guarded against altscreen apps (`nvim`, `less`, `zellij`).
2. **`boxdraw`** (`01-boxdraw.patch` + `configEdits` enabling `boxdraw`, `boxdraw_bold`, `boxdraw_braille`) — gapless rendering of box-drawing, block elements, and Braille (`U+2500–U+259F`, `U+2800–U+28FF`).
3. **`glyph-wide-support`** (`02-glyph-wide-support.patch`) — two-pass BG/FG line rendering compatible with `boxdraw`, plus the `20230701` `xdrawcursor()` full-line redraw fix so Nerd Font icons and wide glyphs are never sliced by cursor movement.
4. **`sixel`** (`03-sixel.patch` + `extraLibs = [ pkgs.imlib2 ]`, `extraPkgConfigLibs = [ "imlib2" ]`) — inline SIXEL graphics (`vtiden = "\033[?62;4c"`) with `imlib2` scaling, `scrollback` image scrolling (`scroll_images`), and 16-bit-safe `ATTR_SIXEL = 1 << 12`.

---

## 6. Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Hunk #N FAILED` during `patchPhase` | Strict `--fuzz=0` rejected ambiguous context after upstream update or patch interaction | Run `suckless-patch init <tool> --force` to pinpoint and resolve via 3-way merge |
| `[mkSuckless] ERROR (...): expected 1 match ... found 0` | Upstream or a new patch changed an anchor in `config.def.h` | Inspect `nix build .#<tool>.upstreamSrc --no-link --print-out-paths` and update the `configEdits` anchor |
| `st` fails with `substituteInPlace config.mk: --replace-fail ... didn't match` | A `.patch` file modified `config.mk` | Remove `config.mk` hunks from the `.patch` and declare `extraLibs` / `extraPkgConfigLibs` in the Patch Bundle instead |
| `dmenu` fails evaluating `patchFlags` | `nixpkgs`' `dmenu` uses `__structuredAttrs = true` | Always pass `patchFlags` and `makeFlags` as lists (handled automatically by `mkSuckless`) |
| `nix build .#<tool>` says new `.patch` file not found | Flakes ignore untracked files in git repositories | Run `git add pkgs/suckless/<tool>/patches` |
| `slock` changes don't take effect | Setuid wrapper at `/run/wrappers/bin/slock` comes from `programs.slock.package` | Verify `programs.slock.package = config.my.suckless.packages.slock;` in `modules/nixos/hardware.nix` and run `nixos-rebuild switch` |
