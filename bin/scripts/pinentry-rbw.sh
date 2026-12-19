#!/usr/bin/env bash
printf 'OK Pleased to meet you\n'
prompt_ctx=""
while IFS= read -r line; do
  case "$line" in
    SETDESC\ *|SETPROMPT\ *)
      prompt_ctx="${prompt_ctx} ${line#* }"
      printf 'OK\n'
      ;;
    RESET*)
      prompt_ctx=""
      printf 'OK\n'
      ;;
    GETPIN*)
      case "${prompt_ctx,,}" in
        *two-step*|*2fa*|*totp*|*authenticator*|*verification*|*code*|*token*|*yubikey*|*duo*)
          printf 'ERR 83886179 Operation cancelled\n'
          ;;
        *)
          if pass="$(yq -e -r '.bitwarden_password' "@@BW_SECRET_PATH@@" 2>/dev/null)" && [ -n "$pass" ] && [ "$pass" != "null" ]; then
            pass="${pass//%/%25}"
            pass="${pass//$'\r'/%0D}"
            pass="${pass//$'\n'/%0A}"
            printf 'D %s\nOK\n' "$pass"
          else
            printf 'ERR 83886179 failed to read password\n'
          fi
          ;;
      esac
      prompt_ctx=""
      ;;
    BYE*) printf 'OK closing connection\n'; exit 0 ;;
    *) printf 'OK\n' ;;
  esac
done
