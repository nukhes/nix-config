{
  lib,
  pkgs,
  mkSuckless,
  theme,
  extraPatches ? [ ],
}:

let
  c = theme.colors;

  # WM_CLASS (second string reported by `xprop | grep WM_CLASS`) of windows
  # that should always open floating instead of tiled.
  floatingClasses = [
    "mpv"
    "Sxiv"
    "Pavucontrol"
    "Blueman-manager"
    "Nm-connection-editor"
    "Xarchiver"
  ];
in
mkSuckless {
  basePkg = pkgs.dwm;

  patches = [
    # 1. Systray — XEmbed system tray in the dwm status bar (rebased from 20260516 to dwm-6.8)
    {
      name = "systray";
      patch = ./patches/01-systray.patch;
      meta = {
        url = "https://dwm.suckless.org/patches/systray/";
        upstreamVersion = "20260516-44dbc68 -> 6.8";
        notes = "Native XEmbed system tray on the dwm bar.";
      };
    }

    # 2. Vanitygaps + Smartgaps — inner/outer gaps (6px) with smartgaps enabled
    {
      name = "vanitygaps";
      patch = ./patches/02-vanitygaps.patch;
      configEdits = [
        {
          label = "dwm-gappih";
          type = "replace";
          old = "static const unsigned int gappih    = 10;";
          new = "static const unsigned int gappih    = 6;";
        }
        {
          label = "dwm-gappiv";
          type = "replace";
          old = "static const unsigned int gappiv    = 10;";
          new = "static const unsigned int gappiv    = 6;";
        }
        {
          label = "dwm-gappoh";
          type = "replace";
          old = "static const unsigned int gappoh    = 10;";
          new = "static const unsigned int gappoh    = 6;";
        }
        {
          label = "dwm-gappov";
          type = "replace";
          old = "static const unsigned int gappov    = 10;";
          new = "static const unsigned int gappov    = 6;";
        }
        {
          label = "dwm-smartgaps";
          type = "replace";
          old = "static const int smartgaps          = 0;";
          new = "static const int smartgaps          = 1;";
        }
        {
          label = "dwm-vanitygaps-alt-mod";
          type = "replace";
          old = "MODKEY|Mod4Mask";
          new = "MODKEY|Mod1Mask";
        }
      ];
      meta = {
        url = "https://dwm.suckless.org/patches/vanitygaps/";
        upstreamVersion = "20200610-f09418b -> 6.8";
        notes = "Inner/outer window gaps (6px) with smartgaps enabled (no outer gap with 1 window).";
      };
    }

    # 3. findcmd-dmenumon — pass active monitor index when spawning findcmd
    {
      name = "findcmd-dmenumon";
      patch = ./patches/03-findcmd-dmenumon.patch;
      meta = {
        upstreamVersion = "6.8";
        notes = "Inject active monitor index (dmenumon) when spawning findcmd.";
      };
    }
  ]
  ++ extraPatches;

  configEdits = [
    {
      label = "dwm-xf86-header";
      type = "prepend";
      after = "/* See LICENSE file for copyright and license details. */";
      text = "#include <X11/XF86keysym.h>";
    }
    {
      label = "dwm-borderpx";
      type = "replace";
      old = "static const unsigned int borderpx  = 1;";
      new = "static const unsigned int borderpx  = 1;";
    }
    {
      label = "dwm-modkey-super";
      type = "replace";
      old = "#define MODKEY Mod1Mask";
      new = "#define MODKEY Mod4Mask";
    }
    {
      label = "dwm-fonts";
      type = "replace";
      old = ''static const char *fonts[]          = { "monospace:size=10" };'';
      new = ''static const char *fonts[]          = { "${theme.dwmFont}" };'';
    }
    {
      label = "dwm-dmenufont";
      type = "replace";
      old = ''static const char dmenufont[]       = "monospace:size=10";'';
      new = ''static const char dmenufont[]       = "${theme.dwmFont}";'';
    }
    {
      label = "dwm-colors";
      type = "replaceBlock";
      startPattern = "^static const char col_gray1\\[\\]";
      endPattern = "^\\};";
      content = ''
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
    }
    {
      label = "dwm-floating-rules";
      type = "appendToBlock";
      startPattern = "^static const Rule rules\\[\\] = \\{";
      endPattern = "^\\};";
      content = lib.concatMapStringsSep "\n" (
        cls: ''	{ "${cls}", NULL, NULL, 0, 1, -1 },''
      ) floatingClasses;
    }
    {
      label = "dwm-commands";
      type = "replaceBlock";
      startPattern = "^static const char \\*dmenucmd\\[\\]";
      endPattern = "^static const char \\*termcmd\\[\\]";
      content = ''
        #define DMENU_ARGS "-m", dmenumon, "-fn", dmenufont, "-nb", normbgcolor, "-nf", normfgcolor, "-sb", selbgcolor, "-sf", selfgcolor, NULL
        #define CMD(...) { .v = (const char*[]){ __VA_ARGS__, NULL } }
        #define VOL(args) SHCMD("wpctl " args " && systemctl --user kill -s USR1 status.service")
        static const char *dmenucmd[] = { "dmenu_run", DMENU_ARGS };
        static const char *findcmd[]  = { "find-files", DMENU_ARGS };
        static const char *termcmd[]  = { "st", NULL };
      '';
    }
    {
      label = "dwm-extra-keys";
      type = "appendToBlock";
      startPattern = "^static const Key keys\\[\\] = \\{";
      endPattern = "^\\};";
      content = ''
        	{ MODKEY|ShiftMask, XK_b,                     spawn, CMD("firefox") },
        	{ MODKEY|ShiftMask, XK_f,                     spawn, CMD("thunar") },
        	{ MODKEY|ShiftMask, XK_l,                     spawn, CMD("lock-screen") },
        	{ MODKEY|ShiftMask, XK_s,                     spawn, CMD("screenshot") },
        	{ MODKEY|ShiftMask, XK_v,                     spawn, CMD("pavucontrol") },
        	{ MODKEY|ShiftMask, XK_p,                     spawn, {.v = findcmd } },
        	{ 0,                XK_Print,                 spawn, CMD("screenshot") },
        	{ 0,                XF86XK_AudioRaiseVolume,  spawn, VOL("set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+") },
        	{ 0,                XF86XK_AudioLowerVolume,  spawn, VOL("set-volume @DEFAULT_AUDIO_SINK@ 10%-") },
        	{ 0,                XF86XK_AudioMute,         spawn, VOL("set-mute @DEFAULT_AUDIO_SINK@ toggle") },
        	{ 0,                XF86XK_AudioMicMute,      spawn, CMD("wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle") },
        	{ 0,                XF86XK_MonBrightnessUp,   spawn, CMD("brightnessctl", "set", "+5%") },
        	{ 0,                XF86XK_MonBrightnessDown, spawn, CMD("brightnessctl", "set", "5%-") },
      '';
    }
  ];
}
