_:

{
  nixos.modules.common =
    { pkgs, ... }:
    let
      dwmPkg = pkgs.callPackage ./dwm.pkg.nix { };
    in
    {
      services.xserver = {
        windowManager.dwm = {
          enable = true;
          package = dwmPkg;
        };

        # Runs before nixos-fake-graphical-session.target so user systemd units
        # (dwm-status, sxhkd, xss-lock, picom, redshift, etc.) inherit full session env and Xresources.
        displayManager.sessionCommands = ''
          # Tear down any stale graphical-session.target left behind by an unclean X exit
          # so nixos-fake-graphical-session.target always starts graphical user units fresh.
          systemctl --user stop nixos-fake-graphical-session.target graphical-session.target 2>/dev/null || true

          systemctl --user import-environment PATH DISPLAY XAUTHORITY DESKTOP_SESSION XDG_CONFIG_DIRS XDG_DATA_DIRS XDG_RUNTIME_DIR XDG_SESSION_ID DBUS_SESSION_BUS_ADDRESS || true
          dbus-update-activation-environment --systemd --all || true

          xresources="''${XDG_CONFIG_HOME:-$HOME/.config}/X11/Xresources"
          if [ -r "$xresources" ]; then
            ${pkgs.xrdb}/bin/xrdb -merge "$xresources"
          fi

          ${pkgs.xsetroot}/bin/xsetroot -cursor_name left_ptr
        '';
      };

      # Setuid wrapper required on NixOS so slock can authenticate against /etc/shadow
      programs.slock.enable = true;

      environment.systemPackages = with pkgs; [
        dmenu
        st
        xsetroot
      ];
    };
}
