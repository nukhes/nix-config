#!/usr/bin/env bash
set -euo pipefail

[ -f "@@VDIR_CFG_FILE@@" ] || { printf 'vdirsyncer config missing: %s\n' "@@VDIR_CFG_FILE@@" >&2; exit 1; }
mkdir -p "@@CAL_DIR@@"
if [ ! -f "@@VDIR_TOKEN_FILE@@" ]; then
  printf 'OAuth token missing at %s; run: vdirsyncer discover unicamp_sync\n' "@@VDIR_TOKEN_FILE@@" >&2
  exit 0
fi
printf 'y\ny\ny\ny\ny\n' | vdirsyncer discover unicamp_sync
vdirsyncer sync
