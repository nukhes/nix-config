#!/usr/bin/env bash
printf 'OK Pleased to meet you\n'
while IFS= read -r line; do
  case "$line" in
    GETPIN*)
      if pass="$(yq -r '.bitwarden_password' "@@BW_SECRET_PATH@@" 2>/dev/null)" && [ -n "$pass" ]; then
        printf 'D %s\nOK\n' "$pass"
      else
        printf 'ERR 83886179 failed to read password\n'
      fi
      ;;
    BYE*) printf 'OK closing connection\n'; exit 0 ;;
    *) printf 'OK\n' ;;
  esac
done
