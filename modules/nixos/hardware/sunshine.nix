{
  config,
  lib,
  pkgs,
  ...
}:

let
  setStreamResolution = pkgs.writeShellApplication {
    name = "sunshine-set-resolution";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      gnugrep
      gnused
      xrandr
    ];
    text = ''
      OUTPUT="$(xrandr --query | awk '/ connected/{print $1; exit}')"
      [ -n "$OUTPUT" ] || exit 0

      MODE="$(xrandr --query | sed -n "/^$OUTPUT /,/^\S/p" | awk '/1440x900/{print $1; exit}')"
      if [ -z "$MODE" ]; then
        xrandr --newmode "1440x900_60.00" 106.50 1440 1528 1672 1904 900 903 909 934 -hsync +vsync 2>/dev/null || true
        xrandr --addmode "$OUTPUT" "1440x900_60.00" 2>/dev/null || true
        MODE="1440x900_60.00"
      fi

      xrandr --output "$OUTPUT" --mode "$MODE"
    '';
  };

  restoreResolution = pkgs.writeShellApplication {
    name = "sunshine-restore-resolution";
    runtimeInputs = with pkgs; [
      gawk
      gnugrep
      xrandr
    ];
    text = ''
      OUTPUT="$(xrandr --query | awk '/ connected/{print $1; exit}')"
      [ -n "$OUTPUT" ] || exit 0
      if xrandr --query | grep -q "1920x1080_rb"; then
        xrandr --output "$OUTPUT" --mode "1920x1080_rb"
      else
        xrandr --output "$OUTPUT" --preferred
      fi
    '';
  };
in
{
  services.sunshine = {
    enable = true;
    autoStart = true;
    capSysAdmin = true;
    openFirewall = true;

    package = pkgs.sunshine.override {
      cudaSupport = true;
    };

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
      env = {
        PATH = "$(PATH):$(HOME)/.local/bin";
      };
      apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
          auto-detach = "true";
          prep-cmd = [
            {
              do = lib.getExe setStreamResolution;
              undo = lib.getExe restoreResolution;
            }
          ];
        }
        {
          name = "Steam Big Picture";
          detached = [ "${lib.getExe pkgs.steam} -bigpicture" ];
          image-path = "steam.png";
          auto-detach = "true";
          prep-cmd = [
            {
              do = lib.getExe setStreamResolution;
              undo = lib.getExe restoreResolution;
            }
          ];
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
