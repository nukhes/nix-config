{
  lib,
  pkgs,
  ...
}:

let
  statusPkg = pkgs.callPackage ../../../pkgs/status.nix { };

  screenshot = pkgs.writeShellApplication {
    name = "screenshot";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.maim
      pkgs.xclip
    ];
    text = ''
      tmp="$(mktemp --suffix=.png)"
      trap 'rm -f "$tmp"' EXIT
      maim -s "$tmp" && [ -s "$tmp" ] && xclip -selection clipboard -t image/png < "$tmp"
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
    runtimeInputs = [
      pkgs.dmenu
      pkgs.findutils
      pkgs.xdg-utils
    ];
    text = ''
      [ -d "$HOME/var" ] || exit 0
      selection="$(find "$HOME/var" -not -path '*/.*' -type f | dmenu -i -l 20 "$@" || true)"
      [ -n "$selection" ] && nohup xdg-open "$selection" >/dev/null 2>&1 &
    '';
  };
in
{
  home.packages = [
    pkgs.brightnessctl
    pkgs.xset
    pkgs.libnotify
    screenshot
    lockScreen
    statusPkg
    findFiles
  ];

  services.screen-locker = {
    enable = true;
    lockCmd = lib.getExe lockScreen;
    xautolock.enable = false;
    xss-lock.extraOptions = [ "--transfer-sleep-lock" ];
  };

  systemd.user.services.status = {
    Unit = {
      Description = "x11 status for dwm";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe statusPkg;
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
