{
  lib,
  pkgs,
  mkSuckless,
  theme,
  extraPatches ? [ ],
}:

let
  c = theme.colors;

  ansiMid = [
    c.base08
    c.base0B
    c.base0A
    c.base0D
    c.base0E
    c.base0C
  ];
in
mkSuckless {
  basePkg = pkgs.st;

  patches = [
    # 1. Scrollback (keyboard + mouse wheel + altscreen guard) — pure upstream diffs
    {
      name = "scrollback";
      patches = [
        (pkgs.fetchurl {
          url = "https://st.suckless.org/patches/scrollback/st-scrollback-0.9.2.diff";
          hash = "sha256-jbY7+D3wbLoSzbAuV4y0mvx4nHJrTIX2bpWzclYrrHo=";
        })
        (pkgs.fetchurl {
          url = "https://st.suckless.org/patches/scrollback/st-scrollback-mouse-0.9.2.diff";
          hash = "sha256-Xh5X4SghwCKAezO0qVDxckvC7+69RDI8OUHwvWUuGhk=";
        })
        (pkgs.fetchurl {
          url = "https://st.suckless.org/patches/scrollback/st-scrollback-mouse-altscreen-20220127-2c5edf2.diff";
          hash = "sha256-jy8XaD8S1XscgEYSR/4VI09fWm/FLN9IF2yDWOaZEB0=";
        })
      ];
      meta = {
        url = "https://st.suckless.org/patches/scrollback/";
        upstreamVersion = "0.9.2";
        notes = "Scrollback history (Shift+PgUp/PgDn + mouse wheel outside altscreen).";
      };
    }

    # 2. Boxdraw v2 — gapless lines, blocks, and Braille (rebased to st-0.9.3)
    {
      name = "boxdraw";
      patch = ./patches/01-boxdraw.patch;
      configEdits = [
        {
          label = "st-enable-boxdraw";
          type = "replace";
          old = "const int boxdraw = 0;";
          new = "const int boxdraw = 1;";
        }
        {
          label = "st-enable-boxdraw-bold";
          type = "replace";
          old = "const int boxdraw_bold = 0;";
          new = "const int boxdraw_bold = 1;";
        }
        {
          label = "st-enable-boxdraw-braille";
          type = "replace";
          old = "const int boxdraw_braille = 0;";
          new = "const int boxdraw_braille = 1;";
        }
      ];
      meta = {
        url = "https://st.suckless.org/patches/boxdraw/";
        upstreamVersion = "0.8.5 -> 0.9.3";
        notes = "Custom gapless rendering of U+2500-U+259F and U+2800-U+28FF.";
      };
    }

    # 3. Glyph wide support — boxdraw-compatible 2-pass rendering + 20230701 cursor redraw fix
    {
      name = "glyph-wide-support";
      patch = ./patches/02-glyph-wide-support.patch;
      meta = {
        url = "https://st.suckless.org/patches/glyph_wide_support/";
        upstreamVersion = "20220411 + 20230701 -> 0.9.3";
        notes = "Prevents truncation of Nerd Font icons, emojis, and CJK wide glyphs.";
      };
    }

    # 4. Sixel graphics — mintty decoder + imlib2 scaling + scrollback image scrolling
    {
      name = "sixel";
      patch = ./patches/03-sixel.patch;
      extraLibs = [ pkgs.imlib2 ];
      extraPkgConfigLibs = [ "imlib2" ];
      meta = {
        url = "https://github.com/bakkeby/st-flexipatch";
        upstreamVersion = "0.9.3";
        notes = "Inline SIXEL graphics with imlib2 scaling and scrollback support (libs injected cleanly without patching config.mk).";
      };
    }
  ]
  ++ extraPatches;

  configEdits = [
    {
      label = "st-font";
      type = "replace";
      old = ''static char *font = "Liberation Mono:pixelsize=12:antialias=true:autohint=true";'';
      new = ''static char *font = "${theme.termFont}";'';
    }
    {
      label = "st-borderpx";
      type = "replace";
      old = "static int borderpx = 2;";
      new = "static int borderpx = 0;";
    }
    {
      label = "st-allowwindowops";
      type = "replace";
      old = "int allowwindowops = 0;";
      new = "int allowwindowops = 1;";
    }
    {
      label = "st-colors";
      type = "replaceBlock";
      startPattern = "^static const char \\*colorname\\[\\] = \\{";
      endPattern = "^\\};";
      content = ''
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
    }
  ];
}
