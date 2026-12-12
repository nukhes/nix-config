{
  config,
  pkgs,
  ...
}:

let
  c = config.lib.stylix.colors.withHashtag;
  termFont = "${config.stylix.fonts.monospace.name}:size=${toString config.stylix.fonts.sizes.terminal}:antialias=true:autohint=true";
  dwmFont = "${config.stylix.fonts.monospace.name}:size=${toString config.stylix.fonts.sizes.desktop}";

  dwmColorsHeader = pkgs.writeText "dwm-colors.h" ''
    static const char normbgcolor[]     = "${c.base00}";
    static const char normbordercolor[] = "${c.base02}";
    static const char normfgcolor[]     = "${c.base05}";
    static const char selfgcolor[]      = "${c.base0D}";
    static const char selbordercolor[]  = "${c.base0D}";
    static const char selbgcolor[]      = "${c.base02}";
    static const char *colors[][3]      = {
    	/*               fg           bg           border   */
    	[SchemeNorm] = { normfgcolor, normbgcolor, normbordercolor },
    	[SchemeSel]  = { selfgcolor,  selbgcolor,  selbordercolor  },
    };
  '';

  dwmCommandsHeader = pkgs.writeText "dwm-commands.h" ''
    #define DMENU_ARGS \
    	"-m", dmenumon, \
    	"-fn", dmenufont, \
    	"-nb", normbgcolor, \
    	"-nf", normfgcolor, \
    	"-sb", selbgcolor, \
    	"-sf", selfgcolor, \
    	NULL
    static const char *dmenucmd[] = { "dmenu_run", DMENU_ARGS };
    static const char *findcmd[] = { "find-files", DMENU_ARGS };
    static const char *screenshotcmd[] = { "screenshot", NULL };
    static const char *lockcmd[] = { "lock-screen", NULL };

    static const char *termcmd[] = { "st", NULL };
    static const char *browsercmd[] = { "firefox", NULL };
    static const char *filescmd[] = { "thunar", NULL };

    static const char *volupcmd[] = {
    	"/bin/sh", "-c",
    	"wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+ && systemctl --user kill -s USR1 dwm-status.service",
    	NULL
    };
    static const char *voldowncmd[] = {
    	"/bin/sh", "-c",
    	"wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%- && systemctl --user kill -s USR1 dwm-status.service",
    	NULL
    };
    static const char *volmutecmd[] = {
    	"/bin/sh", "-c",
    	"wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && systemctl --user kill -s USR1 dwm-status.service",
    	NULL
    };
    static const char *micmutecmd[] = { "wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle", NULL };
    static const char *briupcmd[] = { "brightnessctl", "set", "+5%", NULL };
    static const char *bridowncmd[] = { "brightnessctl", "set", "5%-", NULL };
  '';

  dwmExtraKeys = pkgs.writeText "dwm-keys.h" ''
    	{ MODKEY|ShiftMask,             XK_b,                     spawn,          {.v = browsercmd } },
    	{ MODKEY|ShiftMask,             XK_f,                     spawn,          {.v = filescmd } },
    	{ MODKEY|ShiftMask,             XK_l,                     spawn,          {.v = lockcmd } },
    	{ MODKEY|ShiftMask,             XK_s,                     spawn,          {.v = screenshotcmd } },
    	{ MODKEY|ShiftMask,             XK_p,                     spawn,          {.v = findcmd } },
    	{ 0,                            XK_Print,                 spawn,          {.v = screenshotcmd } },
    	{ 0,                            XF86XK_AudioRaiseVolume,  spawn,          {.v = volupcmd } },
    	{ 0,                            XF86XK_AudioLowerVolume,  spawn,          {.v = voldowncmd } },
    	{ 0,                            XF86XK_AudioMute,         spawn,          {.v = volmutecmd } },
    	{ 0,                            XF86XK_AudioMicMute,      spawn,          {.v = micmutecmd } },
    	{ 0,                            XF86XK_MonBrightnessUp,   spawn,          {.v = briupcmd } },
    	{ 0,                            XF86XK_MonBrightnessDown, spawn,          {.v = bridowncmd } },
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
          in_colors = 1
          matched_colors = 1
          next
        }
        in_colors && /^\};/ { in_colors = 0; next }
        in_colors { next }

        /^static const char \*dmenucmd\[\]/ {
          while ((getline line < "${dwmCommandsHeader}") > 0) print line
          matched_cmds = 1
          next
        }
        /^static const char \*termcmd\[\]/ { next }

        /^static const Key keys\[\] = \{/ { in_keys = 1 }
        in_keys && /^\};/ {
          while ((getline line < "${dwmExtraKeys}") > 0) print line
          in_keys = 0
          matched_keys = 1
        }

        { print }

        END {
          if (!matched_colors || !matched_cmds || !matched_keys) exit 1
        }
      ' config.def.h > config.def.h.tmp && mv config.def.h.tmp config.def.h
    '';
  });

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
