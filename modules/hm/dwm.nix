_:

{
  hm.modules.common =
    {
      lib,
      pkgs,
      ...
    }:
    let
      screenshot = pkgs.writeShellApplication {
        name = "screenshot";
        runtimeInputs = with pkgs; [
          maim
          xclip
        ];
        text = ''
          maim -s | xclip -selection clipboard -t image/png
        '';
      };

      lockScreen = pkgs.writeShellApplication {
        name = "lock-screen";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          if [ -n "''${XSS_SLEEP_LOCK_FD:-}" ]; then
            /run/wrappers/bin/slock &
            lock_pid=$!
            sleep 0.2
            exec {XSS_SLEEP_LOCK_FD}<&-
            wait "$lock_pid"
          else
            exec /run/wrappers/bin/slock
          fi
        '';
      };

      findFiles = pkgs.writeShellApplication {
        name = "find-files";
        runtimeInputs = with pkgs; [
          coreutils
          dmenu
          findutils
          xdg-utils
          xrdb
        ];
        text = ''
          declare -A xr=()
          load_xresources() {
            local line key val
            while IFS= read -r line; do
              [[ -z "$line" || "$line" =~ ^[[:space:]]*! ]] && continue
              [[ "$line" != *:* ]] && continue
              key="''${line%%:*}"
              val="''${line#*:}"
              key="''${key#"''${key%%[![:space:]]*}"}"
              key="''${key%"''${key##*[![:space:]]}"}"
              val="''${val#"''${val%%[![:space:]]*}"}"
              val="''${val%"''${val##*[![:space:]]}"}"
              [ -n "$key" ] && [ -n "$val" ] && xr["$key"]="$val"
            done
          }

          xresources_file="''${XDG_CONFIG_HOME:-$HOME/.config}/X11/Xresources"
          if [ -r "$xresources_file" ]; then
            load_xresources < "$xresources_file"
          fi
          if xrdb_out="$(xrdb -query 2>/dev/null)" && [ -n "$xrdb_out" ]; then
            load_xresources <<< "$xrdb_out"
          fi

          get_res() {
            local k
            for k in "$@"; do
              if [ -n "''${xr[$k]:-}" ]; then
                printf '%s' "''${xr[$k]}"
                return 0
              fi
            done
            return 1
          }

          nb="$(get_res dwm.normbgcolor '*.normbgcolor' '*normbgcolor' dwm.background '*.background' '*background' dwm.color0 '*.color0' '*color0' || printf '#000000')"
          nf="$(get_res dwm.normfgcolor '*.normfgcolor' '*normfgcolor' dwm.foreground '*.foreground' '*foreground' dwm.color7 '*.color7' '*color7' || printf '#bbbbbb')"
          sb="$(get_res dwm.selbgcolor '*.selbgcolor' '*selbgcolor' dwm.color19 '*.color19' '*color19' dwm.color8 '*.color8' '*color8' || printf '#121048')"
          sf="$(get_res dwm.selfgcolor '*.selfgcolor' '*selfgcolor' dwm.color4 '*.color4' '*color4' dwm.color15 '*.color15' '*color15' || printf '#eeeeee')"

          fn="$(get_res dwm.dmenufont '*.dmenufont' '*dmenufont' dmenu.font dwm.font '*.font' '*font' || true)"
          if [ -z "$fn" ]; then
            face_name="$(get_res dwm.faceName '*.faceName' '*faceName' || true)"
            face_size="$(get_res dwm.faceSize '*.faceSize' '*faceSize' || true)"
            if [ -n "$face_name" ] && [ -n "$face_size" ]; then
              fn="''${face_name}:size=''${face_size}"
            elif [ -n "$face_name" ]; then
              fn="$face_name"
            else
              fn="monospace:size=9"
            fi
          fi

          find ~/var -not -path '*/.*' -type f \
            | dmenu -i -l 20 -fn "$fn" -nb "$nb" -nf "$nf" -sb "$sb" -sf "$sf" "$@" \
            | xargs -r -d '\n' xdg-open
        '';
      };

      dwmStatus = pkgs.writeShellApplication {
        name = "dwm-status";
        runtimeInputs = with pkgs; [
          coreutils
          iproute2
          wireplumber
          xsetroot
        ];
        text = ''
          prev_status=""
          tick=0
          sleep_pid=""
          woken=0
          force_vol=1

          bat_dir=""
          for d in /sys/class/power_supply/BAT*; do
            if [ -d "$d" ]; then
              bat_dir="$d"
              break
            fi
          done

          net_str=""
          vol_str=""
          mem_str=""
          bat_str=""
          periph_bat_str=""
          force_periph=1

          read_mem() {
            local key val mem_total=0 mem_avail=0
            while read -r key val _; do
              case "$key" in
                MemTotal:) mem_total=$val ;;
                MemAvailable:) mem_avail=$val ;;
              esac
              if (( mem_total > 0 && mem_avail > 0 )); then
                break
              fi
            done < /proc/meminfo
            if (( mem_total > 0 )); then
              mem_str="MEM: $(( (100 * (mem_total - mem_avail)) / mem_total ))%"
            else
              mem_str="MEM: --%"
            fi
          }

          read_bat() {
            bat_str=""
            [ -n "$bat_dir" ] || return 0
            local cap status icon
            read -r cap < "$bat_dir/capacity" 2>/dev/null || return 0
            read -r status < "$bat_dir/status" 2>/dev/null || status=""
            case "$status" in
              Charging) icon="󰂄" ;;
              Full) icon="󰁹" ;;
              *)
                if (( cap >= 80 )); then icon="󰁿"
                elif (( cap >= 60 )); then icon="󰁾"
                elif (( cap >= 40 )); then icon="󰁽"
                elif (( cap >= 20 )); then icon="󰁼"
                else icon="󰁻"
                fi
                ;;
            esac
            bat_str="$icon ''${cap}%"
          }

          read_periph_bat() {
            periph_bat_str=""
            local entries=() now d scope cap st model icon chg f k v kind updated state_dir
            printf -v now '%(%s)T' -1

            # Fonte 1 (kernel): baterias de periféricos (Bluetooth GATT, HID++, etc.)
            for d in /sys/class/power_supply/*; do
              [ -d "$d" ] || continue
              [ -r "$d/scope" ] || continue
              read -r scope < "$d/scope" 2>/dev/null || continue
              [ "$scope" = "Device" ] || continue
              [ -r "$d/capacity" ] || continue
              read -r cap < "$d/capacity" 2>/dev/null || continue
              [[ "$cap" =~ ^[0-9]+$ ]] || continue
              read -r st < "$d/status" 2>/dev/null || st=""
              model=""
              [ -r "$d/model_name" ] && read -r model < "$d/model_name" 2>/dev/null || true
              case "''${model,,} ''${d,,}" in
                *mouse*|*pointer*) icon="󰍽" ;;
                *keyboard*|*kbd*) icon="󰌌" ;;
                *headset*|*headphone*|*audio*|*buds*) icon="󰋋" ;;
                *controller*|*gamepad*|*joystick*|*dualshock*|*dualsense*) icon="󰊴" ;;
                *) icon="󰂯" ;;
              esac
              chg=""
              [ "$st" = "Charging" ] && chg="󰂄"
              entries+=("''${icon}''${chg} ''${cap}%")
            done

            # Fonte 2 (hidraw bridge): arquivos de estado em $XDG_RUNTIME_DIR/peripheral-battery/
            state_dir="''${XDG_RUNTIME_DIR:-/tmp/peripheral-battery-$UID}/peripheral-battery"
            for f in "$state_dir"/*.state; do
              [ -r "$f" ] || continue
              kind="device" cap="" st="" updated="0"
              while IFS='=' read -r k v; do
                case "$k" in
                  kind) kind="$v" ;;
                  capacity) cap="$v" ;;
                  status) st="$v" ;;
                  updated) updated="$v" ;;
                esac
              done < "$f"
              [[ "$cap" =~ ^[0-9]+$ ]] || continue
              [[ "$updated" =~ ^[0-9]+$ ]] || continue
              if (( now - updated > 3600 )); then
                continue
              fi
              case "''${kind,,}" in
                *mouse*|*pointer*) icon="󰍽" ;;
                *keyboard*|*kbd*) icon="󰌌" ;;
                *headset*|*headphone*|*audio*|*buds*) icon="󰋋" ;;
                *controller*|*gamepad*|*joystick*) icon="󰊴" ;;
                *) icon="󰂯" ;;
              esac
              chg=""
              [ "$st" = "Charging" ] && chg="󰂄"
              entries+=("''${icon}''${chg} ''${cap}%")
            done

            if (( ''${#entries[@]} > 0 )); then
              periph_bat_str="''${entries[*]}"
            fi
          }

          read_vol() {
            local out
            if ! out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"; then
              vol_str=""
              return 0
            fi
            if [[ "$out" == *"[MUTED]"* ]]; then
              vol_str="muted"
              return 0
            fi
            local raw="''${out#Volume: }"
            raw="''${raw%% *}"
            if [[ "$raw" =~ ^([0-9]+)\.([0-9]{2}) ]]; then
              local pct=$(( 10#''${BASH_REMATCH[1]} * 100 + 10#''${BASH_REMATCH[2]} ))
              vol_str="SND: ''${pct}%"
            else
              vol_str=""
            fi
          }

          read_net() {
            local iface dest active_iface=""
            while read -r iface dest _; do
              if [ "$dest" = "00000000" ]; then
                active_iface="$iface"
                break
              fi
            done < /proc/net/route

            if [ -z "$active_iface" ]; then
              net_str="OFFLINE"
              return 0
            else
              net_str="OFFLINE"
            fi
          }

          cleanup() {
            [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
          }

          wake() {
            woken=1
            force_vol=1
            force_periph=1
            [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
          }

          trap 'exit 0' INT TERM
          trap cleanup EXIT
          trap wake USR1

          while true; do
            woken=0

            if (( tick % 3 == 0 )); then
              read_net
            fi
            if (( tick % 10 == 0 )) || (( force_vol == 1 )) || [ -z "$vol_str" ]; then
              read_vol
              force_vol=0
            fi
            if (( tick % 2 == 0 )); then
              read_mem
            fi
            if (( tick % 5 == 0 )); then
              read_bat
            fi
            if (( tick % 5 == 0 )) || (( force_periph == 1 )); then
              read_periph_bat
              force_periph=0
            fi

            printf -v date_str '󰃰 %(%Y-%m-%d %H:%M:%S)T' -1

            parts=()
            [ -n "$net_str" ] && parts+=("$net_str")
            [ -n "$vol_str" ] && parts+=("$vol_str")
            [ -n "$mem_str" ] && parts+=("$mem_str")
            [ -n "$periph_bat_str" ] && parts+=("$periph_bat_str")
            [ -n "$bat_str" ] && parts+=("$bat_str")
            parts+=("$date_str")

            status=""
            for part in "''${parts[@]}"; do
              if [ -n "$status" ]; then
                status+=" │ $part"
              else
                status="$part"
              fi
            done

            if [ "$status" != "$prev_status" ]; then
              xsetroot -name " $status " || true
              prev_status="$status"
            fi

            tick=$((tick + 1))

            sleep 1 &
            sleep_pid=$!
            if [ "$woken" -eq 1 ]; then
              kill "$sleep_pid" 2>/dev/null || true
            fi
            wait "$sleep_pid" 2>/dev/null || true
            sleep_pid=""
          done
        '';
      };
    in
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      home.packages = with pkgs; [
        brightnessctl
        maim
        xset
        feh
        libnotify
        screenshot
        lockScreen
        dwmStatus
        findFiles
      ];

      services.screen-locker = {
        enable = true;
        lockCmd = lib.getExe lockScreen;
        xautolock.enable = false;
        xss-lock.extraOptions = [ "--transfer-sleep-lock" ];
      };

      systemd.user.services.dwm-status = {
        Unit = {
          Description = "Modular suckless status bar daemon for dwm";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = lib.getExe dwmStatus;
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install = {
          WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
