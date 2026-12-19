#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then
  printf 'Usage: %s <directory>\n' "$(basename "$0")" >&2
  exit 1
fi

failed=0
while IFS= read -r -d '' pdf_file; do
  if ! qpdf \
    --warning-exit-0 \
    --replace-input \
    --linearize \
    --compress-streams=y \
    --recompress-flate \
    --compression-level=9 \
    --object-streams=generate \
    --optimize-images \
    --remove-unreferenced-resources=yes \
    "$pdf_file"; then
    printf 'normalize-pdfs: failed: %s\n' "$pdf_file" >&2
    failed=$((failed + 1))
  fi
done < <(find "$1" -type f -iname "*.pdf" -print0)

[ "$failed" -eq 0 ]
