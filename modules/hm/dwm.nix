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
        ];
        text = ''
          find ~/var -not -path '*/.*' -type f | dmenu -i -l 20 | xargs -r -d '\n' xdg-open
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
          prev_total=0
          prev_idle=0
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
          cpu_str=""
          bat_str=""

          read_cpu() {
            local _ user nice sys idle iowait irq softirq steal
            read -r _ user nice sys idle iowait irq softirq steal _ < /proc/stat
            local idle_all=$((idle + iowait))
            local total=$((user + nice + sys + idle_all + irq + softirq + steal))
            local diff_total=$((total - prev_total))
            local diff_idle=$((idle_all - prev_idle))
            prev_total=$total
            prev_idle=$idle_all
            if (( diff_total > 0 )); then
              cpu_str="󰻠 $(( (100 * (diff_total - diff_idle)) / diff_total ))%"
            else
              cpu_str="󰻠 0%"
            fi
          }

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
              mem_str="󰍛 $(( (100 * (mem_total - mem_avail)) / mem_total ))%"
            else
              mem_str="󰍛 --%"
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

          read_vol() {
            local out
            if ! out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"; then
              vol_str=""
              return 0
            fi
            if [[ "$out" == *"[MUTED]"* ]]; then
              vol_str="󰖁 muted"
              return 0
            fi
            local raw="''${out#Volume: }"
            raw="''${raw%% *}"
            if [[ "$raw" =~ ^([0-9]+)\.([0-9]{2}) ]]; then
              local pct=$(( 10#''${BASH_REMATCH[1]} * 100 + 10#''${BASH_REMATCH[2]} ))
              local icon=""
              if (( pct == 0 )); then icon=""
              elif (( pct < 50 )); then icon=""
              fi
              vol_str="$icon ''${pct}%"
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
              net_str="󰈂 offline"
              return 0
            fi

            local addr_line
            addr_line="$(ip -4 -o addr show dev "$active_iface" 2>/dev/null || true)"
            if [[ "$addr_line" =~ inet[[:space:]]+([0-9.]+) ]]; then
              net_str="󰈀 ''${BASH_REMATCH[1]}"
            else
              net_str="󰈂 offline"
            fi
          }

          cleanup() {
            [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
          }

          wake() {
            woken=1
            force_vol=1
            [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
          }

          trap 'exit 0' INT TERM
          trap cleanup EXIT
          trap wake USR1

          read_cpu
          sleep 0.1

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
              read_cpu
            fi
            if (( tick % 5 == 0 )); then
              read_bat
            fi

            printf -v date_str '󰃰 %(%Y-%m-%d %H:%M:%S)T' -1

            parts=()
            [ -n "$net_str" ] && parts+=("$net_str")
            [ -n "$vol_str" ] && parts+=("$vol_str")
            [ -n "$mem_str" ] && parts+=("$mem_str")
            [ -n "$cpu_str" ] && parts+=("$cpu_str")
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
