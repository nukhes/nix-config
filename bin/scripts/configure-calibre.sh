#!/usr/bin/env bash
set -euo pipefail

cfg_dir="@@CALIBRE_CONFIG_DIR@@"
lib_dir="@@CALIBRE_LIBRARY_DIR@@"
mkdir -p "$cfg_dir" "$lib_dir"
if [ ! -e "$lib_dir/metadata.db" ]; then
  CALIBRE_CONFIG_DIRECTORY="$cfg_dir" "@@CALIBRE_PKG@@/bin/calibredb" --with-library "$lib_dir" list >/dev/null
fi

tmp=""
trap 'rm -f "$tmp"' EXIT

while IFS= read -r fname; do
  path="$cfg_dir/$fname"
  tmp="$(mktemp "$cfg_dir/.calibre-XXXXXX.tmp")"
  if [ -f "$path" ] && jq -e 'type == "object"' "$path" >/dev/null 2>&1; then
    jq --slurpfile d "@@CALIBRE_DESIRED@@" --arg f "$fname" '. * $d[0][$f]' "$path" > "$tmp"
  else
    jq --arg f "$fname" '.[$f]' "@@CALIBRE_DESIRED@@" > "$tmp"
  fi
  if [ -L "$path" ] || [ ! -f "$path" ] || ! jq -ne --slurpfile a "$path" --slurpfile b "$tmp" '$a[0] == $b[0]' >/dev/null 2>&1; then
    chmod 0644 "$tmp"
    mv -f "$tmp" "$path"
    tmp=""
  else
    rm -f "$tmp"
    tmp=""
  fi
done < <(jq -r 'keys[]' "@@CALIBRE_DESIRED@@")
