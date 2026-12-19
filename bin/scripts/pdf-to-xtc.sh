#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in -h|--help) printf 'Usage: pdf-to-xtc <PDF_DIR> [OUT_DIR]\n'; exit 0 ;; esac
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [ ! -d "$1" ]; then
  printf 'Usage: pdf-to-xtc <PDF_DIR> [OUT_DIR]\n' >&2
  exit 1
fi

src="$1"
case "$src" in */) src="${src%/}";; esac
if [ "$#" -lt 2 ]; then out="$src/xtc-out"; else out="$2"; fi

mapfile -d "" pdfs < <(find "$src" -maxdepth 1 -type f -iname '*.pdf' -print0 | sort -z)
if [ "${#pdfs[@]}" -eq 0 ]; then
  printf 'pdf-to-xtc: no PDFs found in %s\n' "$src" >&2
  exit 1
fi

mkdir -p "$out"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT TERM

export UV_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/xtctool-uv"
export UV_PYTHON="@@PYTHON3@@" UV_PYTHON_DOWNLOADS=never UV_NO_CONFIG=1 PYTHONWARNINGS=ignore
export PYTHONPATH="@@SITE_CUSTOMIZE@@${PYTHONPATH:+:$PYTHONPATH}"
@@LD_LIBRARY_PATH@@

chunk=50 total="${#pdfs[@]}" n=0 failed=0
for pdf in "${pdfs[@]}"; do
  n=$((n + 1))
  name="$(basename "$pdf")"
  dest="$out/${name%.*}.xtch"
  ln -sfn "$(realpath "$pdf")" "$work/in.pdf"
  rm -f "$work/out.xtc"

  if ! pages="$(qpdf --warning-exit-0 --show-npages "$work/in.pdf" 2>/dev/null)" || ! [[ "$pages" =~ ^[1-9][0-9]*$ ]]; then
    failed=$((failed + 1))
    printf '[%d/%d] %s FAILED (unreadable PDF)\n' "$n" "$total" "$name" >&2
    continue
  fi

  ranges=()
  for ((s = 1; s <= pages; s += chunk)); do
    e=$((s + chunk - 1 > pages ? pages : s + chunk - 1))
    ranges+=("$work/in.pdf:$s-$e")
  done

  printf '[%d/%d] %s (%d pages)\n' "$n" "$total" "$name" "$pages"
  if uvx --quiet --build-constraints "@@BUILD_CONSTRAINTS@@" \
    --from "xtctool[markdown] @ @@XTCTOOL_SRC@@" \
    xtctool convert -c "@@XTCTOOL_CONFIG@@" -o "$work/out.xtc" "${ranges[@]}" >/dev/null && [ -s "$work/out.xtc" ]; then
    if [ "$(head -c 3 "$work/out.xtc" || true)" = "XTC" ]; then
      printf 'H' | dd of="$work/out.xtc" bs=1 seek=3 count=1 conv=notrunc status=none
    fi
    mv -f "$work/out.xtc" "$dest"
    printf '  -> %s\n' "$dest"
  else
    failed=$((failed + 1))
    printf '  FAILED\n' >&2
  fi
done
[ "$failed" -eq 0 ]
