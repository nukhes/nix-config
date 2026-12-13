{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Stylix é opcional: quando desabilitado, usamos uma paleta/fonte de fallback
  # para que dwm e st continuem compilando sem depender de config.stylix.*.
  stylixEnable = config.stylix.enable or false;
  stylixColors =
    if stylixEnable then
      config.lib.stylix.colors.withHashtag
    else
      {
        base00 = "1a1a1a";
        base02 = "3a3a3a";
        base05 = "d0d0d0";
        base0D = "5a9e8f";
        base08 = "e06c75";
        base0B = "98c379";
        base0A = "d19a66";
        base0E = "c678dd";
        base0C = "56b6c2";
        base03 = "2a2a2a";
        base07 = "f0f0f0";
      };
  c = stylixColors;
  stylixFont = if stylixEnable then config.stylix.fonts.monospace.name else "monospace";
  stylixTerminalSize = if stylixEnable then toString config.stylix.fonts.sizes.terminal else "10";
  stylixDesktopSize = if stylixEnable then toString config.stylix.fonts.sizes.desktop else "10";
  termFont = "${stylixFont}:size=${stylixTerminalSize}:antialias=true:autohint=true";
  dwmFont = "${stylixFont}:size=${stylixDesktopSize}";

  dwmColorsHeader = pkgs.writeText "dwm-colors.h" ''
    static const char normbgcolor[]     = "${c.base00}";
    static const char normbordercolor[] = "${c.base02}";
    static const char normfgcolor[]     = "${c.base05}";
    static const char selfgcolor[]      = "${c.base0D}";
    static const char selbordercolor[]  = "${c.base0D}";
    static const char selbgcolor[]      = "${c.base02}";
    static const char *colors[][3]      = {
    	[SchemeNorm] = { normfgcolor, normbgcolor, normbordercolor },
    	[SchemeSel]  = { selfgcolor,  selbgcolor,  selbordercolor  },
    };
  '';

  dwmCommandsHeader = pkgs.writeText "dwm-commands.h" ''
    #define DMENU_ARGS "-m", dmenumon, "-fn", dmenufont, "-nb", normbgcolor, "-nf", normfgcolor, "-sb", selbgcolor, "-sf", selfgcolor, NULL
    #define CMD(...) { .v = (const char*[]){ __VA_ARGS__, NULL } }
    #define VOL(args) SHCMD("wpctl " args " && systemctl --user kill -s USR1 status.service")
    static const char *dmenucmd[] = { "dmenu_run", DMENU_ARGS };
    static const char *findcmd[]  = { "find-files", DMENU_ARGS };
    static const char *termcmd[]  = { "st", NULL };
  '';

  dwmExtraKeys = pkgs.writeText "dwm-keys.h" ''
    	{ MODKEY|ShiftMask, XK_b,                     spawn, CMD("firefox") },
    	{ MODKEY|ShiftMask, XK_f,                     spawn, CMD("thunar") },
    	{ MODKEY|ShiftMask, XK_l,                     spawn, CMD("lock-screen") },
    	{ MODKEY|ShiftMask, XK_s,                     spawn, CMD("screenshot") },
    	{ MODKEY|ShiftMask, XK_p,                     spawn, {.v = findcmd } },
    	{ 0,                XK_Print,                 spawn, CMD("screenshot") },
    	{ 0,                XF86XK_AudioRaiseVolume,  spawn, VOL("set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+") },
    	{ 0,                XF86XK_AudioLowerVolume,  spawn, VOL("set-volume @DEFAULT_AUDIO_SINK@ 10%-") },
    	{ 0,                XF86XK_AudioMute,         spawn, VOL("set-mute @DEFAULT_AUDIO_SINK@ toggle") },
    	{ 0,                XF86XK_AudioMicMute,      spawn, CMD("wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle") },
    	{ 0,                XF86XK_MonBrightnessUp,   spawn, CMD("brightnessctl", "set", "+5%") },
    	{ 0,                XF86XK_MonBrightnessDown, spawn, CMD("brightnessctl", "set", "5%-") },
  '';

  dwmPkg = pkgs.dwm.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace dwm.c \
        --replace-fail 'if (arg->v == dmenucmd)' \
                       'if (arg->v == dmenucmd || arg->v == findcmd)'

      substituteInPlace config.def.h \
        --replace-fail '/* See LICENSE file for copyright and license details. */' \
                       $'/* See LICENSE file for copyright and license details. */\n#include <X11/XF86keysym.h>' \
        --replace-fail 'static const unsigned int borderpx  = 1;' \
                       'static const unsigned int borderpx  = 2;' \
        --replace-fail 'static const char *fonts[]          = { "monospace:size=10" };' \
                       'static const char *fonts[]          = { "${dwmFont}" };' \
        --replace-fail 'static const char dmenufont[]       = "monospace:size=10";' \
                       'static const char dmenufont[]       = "${dwmFont}";'

      awk '
        /^static const char col_gray1\[\]/ {
          while ((getline line < "${dwmColorsHeader}") > 0) print line
          in_colors = 1; matched_colors = 1; next
        }
        in_colors && /^\};/ { in_colors = 0; next }
        in_colors { next }

        /^static const char \*dmenucmd\[\]/ {
          while ((getline line < "${dwmCommandsHeader}") > 0) print line
          matched_cmds = 1; next
        }
        /^static const char \*termcmd\[\]/ { next }

        /^static const Key keys\[\] = \{/ { in_keys = 1 }
        in_keys && /^\};/ {
          while ((getline line < "${dwmExtraKeys}") > 0) print line
          in_keys = 0; matched_keys = 1
        }

        { print }
        END { if (!matched_colors || !matched_cmds || !matched_keys) exit 1 }
      ' config.def.h > config.def.h.tmp && mv config.def.h.tmp config.def.h
    '';
  });

  ansiMid = [
    c.base08
    c.base0B
    c.base0A
    c.base0D
    c.base0E
    c.base0C
  ];
  stColorsHeader = pkgs.writeText "st-colors.h" ''
    static const char *colorname[] = {
    ${lib.concatMapStringsSep "\n" (hex: "\t\"${hex}\",") (
      [ c.base00 ]
      ++ ansiMid
      ++ [
        c.base05
        c.base03
      ]
      ++ ansiMid
      ++ [ c.base07 ]
    )}
    	[255] = 0,
    	"${c.base05}", "${c.base00}", "${c.base05}", "${c.base00}",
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
          skip = 1; matched = 1; next
        }
        skip && /^\};/ { skip = 0; next }
        !skip { print }
        END { if (!matched) exit 1 }
      ' config.def.h > config.def.h.tmp && mv config.def.h.tmp config.def.h
    '';
  });
in
{
  services = {
    displayManager.ly = {
      enable = true;
      settings.xauthority_path = "/run/user/$USER_ID/Xauthority";
    };

    xserver = {
      enable = true;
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
        [ -r "$xresources" ] && ${pkgs.xrdb}/bin/xrdb -merge "$xresources"
        ${pkgs.xsetroot}/bin/xsetroot -cursor_name left_ptr
      '';
    };
  };

  xdg.portal = {
    enable = true;
    config.common.default = "gtk";
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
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
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
      TimeoutStopSec = 10;
    };
  };

  environment = {
    pathsToLink = [ "/share/icons" ];
    systemPackages = [
      pkgs.dmenu
      stPkg
      pkgs.xsetroot
      pkgs.gparted
      pkgs.hicolor-icon-theme
      pkgs.gnome-themes-extra
    ];
  };
}
