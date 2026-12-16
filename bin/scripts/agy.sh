#!/usr/bin/env bash
set -euo pipefail

target_dir="${XDG_CONFIG_HOME:-$HOME/.config}/gemini"
mkdir -p "$target_dir" "$HOME/.gemini"
exec bwrap \
  --die-with-parent \
  --dev-bind / / \
  --bind "$target_dir" "$HOME/.gemini" \
  -- "@@ANTIGRAVITY_CLI@@/bin/agy" "$@"
