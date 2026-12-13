{
  config,
  lib,
  pkgs,
  ...
}:

let
  sunshineResolution = pkgs.writeShellApplication {
    name = "sunshine-resolution";
    runtimeInputs = [
      pkgs.gawk
      pkgs.gnugrep
      pkgs.xrandr
    ];
    text = ''
      OUTPUT="$(xrandr --query | awk '/ connected/{print $1; exit}')"
      [ -n "$OUTPUT" ] || exit 0
      case "''${1:-}" in
        set)
          MODE="$(xrandr --query | awk -v out="$OUTPUT" '$1 == out { in_out = 1; next } in_out && /^[^ ]/ { exit } in_out && /1440x900/ { print $1; exit }')"
          if [ -z "$MODE" ]; then
            xrandr --newmode "1440x900_60.00" 106.50 1440 1528 1672 1904 900 903 909 934 -hsync +vsync 2>/dev/null || true
            xrandr --addmode "$OUTPUT" "1440x900_60.00" 2>/dev/null || true
            MODE="1440x900_60.00"
          fi
          xrandr --output "$OUTPUT" --mode "$MODE"
          ;;
        restore)
          if xrandr --query | grep -q "1920x1080_rb"; then
            xrandr --output "$OUTPUT" --mode "1920x1080_rb"
          else
            xrandr --output "$OUTPUT" --preferred
          fi
          ;;
      esac
    '';
  };

  prepCmd = [
    {
      do = "${lib.getExe sunshineResolution} set";
      undo = "${lib.getExe sunshineResolution} restore";
    }
  ];
in
{
  services.sunshine = {
    enable = true;
    autoStart = true;
    capSysAdmin = true;
    openFirewall = true;
    package = pkgs.sunshine.override { cudaSupport = true; };

    settings = {
      sunshine_name = config.networking.hostName;
      encoder = "nvenc";
      min_fps_factor = 1;
      min_threads = 2;
      nv_preset = "p4";
      nv_tune = "ull";
      nv_rc = "cbr";
      audio_sink = "auto";
      channels = 2;
      min_log_level = "info";
    };

    applications = {
      env.PATH = "$(PATH):$(HOME)/.local/bin";
      apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
          auto-detach = "true";
          prep-cmd = prepCmd;
        }
        {
          name = "Steam Big Picture";
          detached = [ "${lib.getExe pkgs.steam} -bigpicture" ];
          image-path = "steam.png";
          auto-detach = "true";
          prep-cmd = prepCmd;
        }
      ];
    };
  };

  # Break keep-alive cycle with PartOf=graphical-session.target so X restarts cleanly.
  systemd.user.services.sunshine.wants = lib.mkForce [ ];

  users.users.${config.my.user.name}.extraGroups = [
    "uinput"
    "input"
  ];
}
