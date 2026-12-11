{ lib, pkgs, ... }:

let
  dpmsMouseGuard = pkgs.callPackage ../../pkgs/dpms-mouse-guard.nix { };

  displayHandler = pkgs.writeShellApplication {
    name = "display-handler";
    runtimeInputs = with pkgs; [
      gnugrep
      xrandr
      xset
    ];
    text = ''
      case "''${SRANDRD_EVENT:-}" in
        connected)
          case "''${SRANDRD_EDID:-}" in
            E41E0161*)
              # GWD ARZOPA requires CVT-RB modeline to avoid panel sync crash.
              if ! xrandr | grep -q "1920x1080_rb"; then
                xrandr --newmode "1920x1080_rb" 138.50 1920 1968 2000 2080 1080 1083 1088 1111 +hsync -vsync 2>/dev/null || true
              fi
              xrandr --addmode "$SRANDRD_OUTPUT" "1920x1080_rb" 2>/dev/null || true
              xrandr --output "$SRANDRD_OUTPUT" --mode "1920x1080_rb"
              ;;
            *)
              xrandr --output "$SRANDRD_OUTPUT" --preferred
              ;;
          esac
          xset dpms force on 2>/dev/null || true
          ;;
        disconnected)
          xrandr --output "$SRANDRD_OUTPUT" --off 2>/dev/null || true
          ;;
      esac
    '';
  };
in
{
  environment.systemPackages = [ pkgs.srandrd ];

  services.xserver.displayManager.sessionCommands = ''
    ${pkgs.xset}/bin/xset s 600
    ${pkgs.xset}/bin/xset dpms 0 0 600
  '';

  systemd.user.services = {
    srandrd = {
      description = "Simple RandR Daemon (Monitor Hotplug & Wake Handler)";
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.srandrd}/bin/srandrd -n -e ${lib.getExe displayHandler}";
        Restart = "on-failure";
        RestartSec = 1;
      };
    };

    dpms-mouse-guard = {
      description = "Disable pointer devices during DPMS screen sleep so only keyboard wakes monitor";
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = lib.getExe dpmsMouseGuard;
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
}
