{ lib, pkgs, ... }:

let
  dpmsMouseGuard = pkgs.callPackage ../../pkgs/dpms-mouse-guard.nix { };

  displayHandler = pkgs.writeShellApplication {
    name = "display-handler";
    runtimeInputs = with pkgs; [
      xrandr
      xset
    ];
    text = ''
      case "''${SRANDRD_EVENT:-}" in
        connected)
          case "''${SRANDRD_EDID:-}" in
            E41E0161*)
              # GWD ARZOPA requires CVT-RB modeline to avoid panel sync crash.
              xrandr --newmode "1920x1080_rb" 138.50 1920 1968 2000 2080 1080 1083 1088 1111 +hsync -vsync 2>/dev/null || true
              xrandr --addmode "$SRANDRD_OUTPUT" "1920x1080_rb" 2>/dev/null || true
              xrandr --output "$SRANDRD_OUTPUT" --mode "1920x1080_rb"
              ;;
            *) xrandr --output "$SRANDRD_OUTPUT" --preferred ;;
          esac
          xset dpms force on 2>/dev/null || true
          ;;
        disconnected) xrandr --output "$SRANDRD_OUTPUT" --off 2>/dev/null || true ;;
      esac
    '';
  };

  mkGuiService = description: ExecStart: RestartSec: {
    inherit description;
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      inherit ExecStart RestartSec;
      Restart = "on-failure";
    };
  };
in
{
  services.xserver.displayManager.sessionCommands = ''
    ${pkgs.xset}/bin/xset s 600
    ${pkgs.xset}/bin/xset dpms 0 0 600
  '';

  systemd.user.services = {
    srandrd =
      mkGuiService "Simple RandR Daemon (Monitor Hotplug & Wake Handler)"
        "${pkgs.srandrd}/bin/srandrd -n -e ${lib.getExe displayHandler}"
        1;
    dpms-mouse-guard =
      mkGuiService "Disable pointer devices during DPMS screen sleep so only keyboard wakes monitor"
        (lib.getExe dpmsMouseGuard)
        2;
  };
}
