{
  config,
  pkgs,
  ...
}:

let
  x99Ip = config.my.network.hosts.x99.tailscaleIp;
  userName = config.my.user.name;

  x99VncClient = pkgs.writeShellApplication {
    name = "x99-vnc";
    runtimeInputs = with pkgs; [
      coreutils
      iputils
      openssh
      tigervnc
    ];
    text = ''
      HOST="''${X99_VNC_HOST:-${x99Ip}}"
      PORT="''${X99_VNC_PORT:-5900}"
      USER_SSH="''${X99_VNC_USER:-${userName}}"
      QUALITY="''${1:-fast}"

      case "$QUALITY" in
        fast)
          COMPRESS="6"
          JPEG="5"
          ;;
        high)
          COMPRESS="2"
          JPEG="8"
          ;;
        lan)
          COMPRESS="1"
          JPEG="9"
          ;;
        -h|--help)
          printf 'Uso: x99-vnc [fast|high|lan]\n'
          exit 0
          ;;
        *)
          printf 'Qualidade desconhecida: %s (use fast|high|lan)\n' "$QUALITY" >&2
          exit 1
          ;;
      esac

      if ! ping -c 1 -W 2 "$HOST" >/dev/null 2>&1; then
        printf 'x99 (%s) inacessível via Tailscale.\n' "$HOST" >&2
        exit 1
      fi

      cleaned=0
      cleanup() {
        [ "$cleaned" -eq 0 ] || return 0
        cleaned=1
        ssh -o ConnectTimeout=3 -o BatchMode=yes "$USER_SSH@$HOST" \
          'x99-res-restore 2>/dev/null || true' >/dev/null 2>&1 || true
      }

      trap cleanup EXIT
      trap 'exit 130' INT TERM

      ssh -o ConnectTimeout=5 -o BatchMode=yes "$USER_SSH@$HOST" \
        'x99-res-x200 2>/dev/null || true; systemctl --user is-active --quiet x0vncserver || systemctl --user start x0vncserver' \
        || true

      PASSWD_ARGS=()
      for pf in "''${XDG_CONFIG_HOME:-$HOME/.config}/tigervnc/passwd" "$HOME/.vnc/passwd"; do
        if [ -f "$pf" ]; then
          PASSWD_ARGS=("-PasswordFile" "$pf")
          break
        fi
      done

      vncviewer \
        -FullScreen=1 \
        -FullScreenAllMonitors=0 \
        -DotWhenNoCursor=1 \
        -AutoSelect=0 \
        -PreferredEncoding=Tight \
        -CompressLevel="$COMPRESS" \
        -QualityLevel="$JPEG" \
        -FullColor=1 \
        -Shared=1 \
        -ReconnectOnError=off \
        "''${PASSWD_ARGS[@]}" \
        "$HOST:$PORT"
    '';
  };
in
{
  home = {
    packages = [ x99VncClient ];
    shellAliases = {
      vnc = "x99-vnc";
      vnc-fast = "x99-vnc fast";
      vnc-high = "x99-vnc high";
      vnc-lan = "x99-vnc lan";
    };
  };
}
