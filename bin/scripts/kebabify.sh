#!/usr/bin/env bash
set -euo pipefail

yolo=0
target_dir=""

for arg in "$@"; do
  if [ "$arg" = "--yolo" ]; then
    yolo=1
  elif [ -z "$target_dir" ]; then
    target_dir="$arg"
  else
    printf 'Usage: %s <directory> [--yolo]\n' "$(basename "$0")" >&2
    exit 1
  fi
done

if [ -z "$target_dir" ] || [ ! -d "$target_dir" ]; then
  printf 'Usage: %s <directory> [--yolo]\n' "$(basename "$0")" >&2
  exit 1
fi

target_dir="$(realpath "$target_dir")"
if [ "$target_dir" = "/" ]; then
  printf 'kebabify: refusing to operate on /\n' >&2
  exit 1
fi

if [ "$yolo" -eq 0 ]; then
  backup_dir="${target_dir}-old"
  if [ -e "$backup_dir" ]; then
    printf 'kebabify: backup already exists: %s (remove it or pass --yolo)\n' "$backup_dir" >&2
    exit 1
  fi
  cp -a "$target_dir" "$backup_dir"
fi

while IFS= read -r -d '' file; do
  dir_name="$(dirname "$file")"
  file_name="$(basename "$file")"
  base_name="${file_name%.*}"

  translit="$(printf '%s' "$base_name" | iconv -f UTF-8 -t ASCII//TRANSLIT 2>/dev/null || printf '%s' "$base_name")"
  kebab_name="$(printf '%s' "$translit" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')"

  if [ -z "$kebab_name" ]; then
    printf 'kebabify: skipping (empty normalized name): %s\n' "$file" >&2
    continue
  fi

  new_file="$dir_name/$kebab_name.pdf"
  if [ "$file" != "$new_file" ]; then
    if [ "${file,,}" = "${new_file,,}" ]; then
      # Handle case-insensitive filesystems (APFS) cleanly via unique intermediate name.
      tmp_file="$(mktemp "$dir_name/.kebabify-tmp-XXXXXX.pdf")"
      rm -f "$tmp_file"
      mv -n "$file" "$tmp_file" && mv -n "$tmp_file" "$new_file"
    elif [ -e "$new_file" ]; then
      printf 'kebabify: skipping collision: %s -> %s\n' "$file" "$new_file" >&2
    else
      mv -n "$file" "$new_file"
    fi
  fi
done < <(find "$target_dir" -type f -iname "*.pdf" -print0)
