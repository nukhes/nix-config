#!/usr/bin/env bash
set -euo pipefail

ip="${1:-${KINDLE_IP:-}}"
mount_dir="${XDG_RUNTIME_DIR:-/tmp/kindle-$(id -u)}/kindle"

if ! ls "$mount_dir" >/dev/null 2>&1; then
  /run/wrappers/bin/fusermount3 -uz "$mount_dir" 2>/dev/null || true
fi
mkdir -p "$mount_dir"

if ! mountpoint -q "$mount_dir"; then
  if [ -z "$ip" ]; then
    printf 'usage: %s <ip>\n' "$(basename "$0")" >&2
    exit 1
  fi
  sshfs -o reconnect,ServerAliveInterval=15,ServerAliveCountMax=3 \
    -p "${KINDLE_PORT:-2222}" "root@${ip}:/mnt/us/" "$mount_dir"
fi

if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && command -v xdg-open >/dev/null 2>&1; then
  nohup xdg-open "$mount_dir" </dev/null >/dev/null 2>&1 &
else
  printf '%s\n' "$mount_dir"
fi
