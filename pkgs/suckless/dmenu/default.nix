{
  pkgs,
  mkSuckless,
  theme,
  extraPatches ? [ ],
}:

let
  c = theme.colors;
in
mkSuckless {
  basePkg = pkgs.dmenu;

  patches = extraPatches;

  configEdits = [
    {
      label = "dmenu-fonts";
      type = "replace";
      old = ''	"monospace:size=10"'';
      new = ''	"${theme.dwmFont}"'';
    }
    {
      label = "dmenu-colors";
      type = "replaceBlock";
      startPattern = "^static const char \\*colors\\[SchemeLast\\]\\[2\\] = \\{";
      endPattern = "^\\};";
      content = ''
        static const char *colors[SchemeLast][2] = {
        	/*     fg         bg       */
        	[SchemeNorm] = { "${c.base05}", "${c.base00}" },
        	[SchemeSel]  = { "${c.base0D}", "${c.base02}" },
        	[SchemeOut]  = { "${c.base00}", "${c.base0C}" },
        };
      '';
    }
  ];
}
