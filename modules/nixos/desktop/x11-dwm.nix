{
  config,
  pkgs,
  ...
}:

let
  dwmPkg = pkgs.callPackage ../../../pkgs/dwm.nix { };

  c = config.lib.stylix.colors.withHashtag;
  termFont = "${config.stylix.fonts.monospace.name}:size=${toString config.stylix.fonts.sizes.terminal}:antialias=true:autohint=true";

  stColorsHeader = pkgs.writeText "st-colors.h" ''
    static const char *colorname[] = {
    	"${c.base00}",
    	"${c.base08}",
    	"${c.base0B}",
    	"${c.base0A}",
    	"${c.base0D}",
    	"${c.base0E}",
    	"${c.base0C}",
    	"${c.base05}",

    	"${c.base03}",
    	"${c.base08}",
    	"${c.base0B}",
    	"${c.base0A}",
    	"${c.base0D}",
    	"${c.base0E}",
    	"${c.base0C}",
    	"${c.base07}",

    	[255] = 0,

    	"${c.base05}",
    	"${c.base00}",
    	"${c.base05}",
    	"${c.base00}",
    };
  '';

  stPkg = pkgs.st.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace config.def.h \
        --replace-fail 'static char *font = "Liberation Mono:pixelsize=12:antialias=true:autohint=true";' \
                       'static char *font = "${termFont}";' \
        --replace-fail 'static int borderpx = 2;' \
                       'static int borderpx = 0;'
      awk '
        /^static const char \*colorname\[\] = \{/ {
          while ((getline line < "${stColorsHeader}") > 0) print line
          skip = 1
          next
        }
        skip && /^\};/ { skip = 0; next }
        !skip { print }
      ' config.def.h > config.def.h.tmp && mv config.def.h.tmp config.def.h
    '';
  });
in
{
  services = {
    displayManager.ly = {
      enable = true;
      settings = {
        xauthority_path = "/run/user/$USER_ID/Xauthority";
      };
    };

    xserver = {
      enable = true;
      autoRepeatDelay = 200;
      autoRepeatInterval = 35;
      xkb = {
        layout = "us";
        variant = "intl";
      };

      windowManager.dwm = {
        enable = true;
        package = dwmPkg;
      };

      # Runs before nixos-fake-graphical-session.target so user systemd units
      # inherit full session env and Xresources.
      displayManager.sessionCommands = ''
        ${pkgs.systemd}/bin/systemctl --user stop nixos-fake-graphical-session.target graphical-session.target 2>/dev/null || true
        ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd --all || true

        xresources="''${XDG_CONFIG_HOME:-$HOME/.config}/X11/Xresources"
        if [ -r "$xresources" ]; then
          ${pkgs.xrdb}/bin/xrdb -merge "$xresources"
        fi

        ${pkgs.xsetroot}/bin/xsetroot -cursor_name left_ptr
      '';
    };
  };

  programs = {
    slock.enable = true;
    dconf.enable = true;
  };

  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    description = "Polkit GNOME Authentication Agent";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
      TimeoutStopSec = 10;
    };
  };

  environment = {
    pathsToLink = [ "/share/icons" ];
    systemPackages = with pkgs; [
      dmenu
      stPkg
      xsetroot
      gparted
      hicolor-icon-theme
      gnome-themes-extra
    ];
  };
}
