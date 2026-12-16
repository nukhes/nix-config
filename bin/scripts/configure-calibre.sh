#!/usr/bin/env bash
set -euo pipefail

cfg_dir="@@CALIBRE_CONFIG_DIR@@"
lib_dir="@@CALIBRE_LIBRARY_DIR@@"
mkdir -p "$cfg_dir" "$lib_dir"
if [ ! -e "$lib_dir/metadata.db" ]; then
  CALIBRE_CONFIG_DIRECTORY="$cfg_dir" "@@CALIBRE_PKG@@/bin/calibredb" --with-library "$lib_dir" list >/dev/null
fi

while IFS= read -r fname; do
  path="$cfg_dir/$fname"
  cur="{}"
  if [ -f "$path" ] && jq -e 'type == "object"' "$path" >/dev/null 2>&1; then
    cur="$(cat "$path")"
  fi
  updated="$(jq -n --argjson cur "$cur" --slurpfile d "@@CALIBRE_DESIRED@@" --arg f "$fname" '$cur * $d[0][$f]')"
  if [ -L "$path" ] || [ ! -f "$path" ] || ! jq -ne --argjson a "$cur" --argjson b "$updated" '$a == $b' >/dev/null; then
    tmp="$(mktemp "$cfg_dir/.calibre-XXXXXX.tmp")"
    printf '%s\n' "$updated" > "$tmp"
    chmod 0644 "$tmp"
    mv -f "$tmp" "$path"
  fi
done < <(jq -r 'keys[]' "@@CALIBRE_DESIRED@@")
