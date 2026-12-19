#!/usr/bin/env bash
set -euo pipefail

mode="text"
if [ "${1:-}" = "--status" ]; then
  mode="status"
elif [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  printf 'Usage: peripheral-battery [--status]\n'
  exit 0
fi

max_age="${PERIPHERAL_BATTERY_MAX_AGE:-3600}"
[[ "$max_age" =~ ^[0-9]+$ ]] || max_age=3600
printf -v now '%(%s)T' -1
found=0
status_parts=()

icon_for_kind() {
  case "${1,,}" in
    *mouse*|*pointer*) printf '󰍽' ;;
    *keyboard*|*kbd*) printf '󰌌' ;;
    *headset*|*headphone*|*audio*|*buds*) printf '󰋋' ;;
    *controller*|*gamepad*|*joystick*|*dualshock*|*dualsense*) printf '󰊴' ;;
    *) printf '󰂯' ;;
  esac
}

emit_entry() {
  local name="$1" kind="$2" cap="$3" st="$4"
  found=1
  if [ "$mode" = "status" ]; then
    local icon chg=""
    icon="$(icon_for_kind "$kind")"
    [ "$st" = "Charging" ] && chg="󰂄"
    status_parts+=("${icon}${chg} ${cap}%")
  else
    printf '%s: %s%% (%s)\n' "$name" "$cap" "$st"
  fi
}

for d in /sys/class/power_supply/*; do
  [ -d "$d" ] || continue
  [ -r "$d/scope" ] || continue
  read -r scope < "$d/scope" 2>/dev/null || continue
  [ "$scope" = "Device" ] || continue
  [ -r "$d/capacity" ] || continue
  read -r cap < "$d/capacity" 2>/dev/null || continue
  [[ "$cap" =~ ^[0-9]+$ ]] || continue
  read -r st < "$d/status" 2>/dev/null || st="Unknown"
  if [ -r "$d/model_name" ]; then
    read -r name < "$d/model_name" 2>/dev/null || name="$(basename "$d")"
  else
    name="$(basename "$d")"
  fi
  emit_entry "$name" "$name $(basename "$d")" "$cap" "$st"
done

state_dir="${XDG_RUNTIME_DIR:-/tmp/peripheral-battery-$(id -u)}/peripheral-battery"
for f in "$state_dir"/*.state; do
  [ -r "$f" ] || continue
  name="" kind="device" cap="" st="Unknown" updated="0"
  while IFS='=' read -r k v || [ -n "$k" ]; do
    case "$k" in
      name) name="$v" ;;
      kind) kind="$v" ;;
      capacity) cap="$v" ;;
      status) st="$v" ;;
      updated) updated="$v" ;;
    esac
  done < "$f"
  [[ "$cap" =~ ^[0-9]+$ ]] || continue
  [[ "$updated" =~ ^[0-9]+$ ]] || continue
  if (( 10#$max_age > 0 && now - 10#$updated > 10#$max_age )); then
    continue
  fi
  [ -n "$name" ] || name="$(basename "$f" .state)"
  emit_entry "$name" "$kind" "$cap" "$st"
done

[ "$found" -eq 0 ] && exit 1

if [ "$mode" = "status" ]; then
  printf '%s\n' "${status_parts[*]}"
fi
