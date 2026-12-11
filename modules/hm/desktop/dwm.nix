{ lib, pkgs, ... }:

let
  dwmStatus = pkgs.callPackage ../../../pkgs/dwm-status.nix { };

  screenshot = pkgs.writeShellApplication {
    name = "screenshot";
    runtimeInputs = with pkgs; [
      coreutils
      maim
      xclip
    ];
    text = ''
      tmp="$(mktemp --suffix=.png)"
      trap 'rm -f "$tmp"' EXIT
      if maim -s "$tmp" && [ -s "$tmp" ]; then
        xclip -selection clipboard -t image/png < "$tmp"
      fi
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
      dmenu
      findutils
      xdg-utils
    ];
    text = ''
      [ -d "$HOME/var" ] || exit 0
      selection="$(find "$HOME/var" -not -path '*/.*' -type f | dmenu -i -l 20 "$@" || true)"
      [ -n "$selection" ] && nohup xdg-open "$selection" >/dev/null 2>&1 &
    '';
  };
in
{
  home.packages = with pkgs; [
    brightnessctl
    xset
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
      Description = "Minimal suckless X11 status bar daemon for dwm";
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
}
