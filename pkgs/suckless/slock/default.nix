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
  basePkg = pkgs.slock;

  patches = extraPatches;

  configEdits = [
    {
      label = "slock-colors";
      type = "replaceBlock";
      startPattern = "^static const char \\*colorname\\[NUMCOLS\\] = \\{";
      endPattern = "^\\};";
      content = ''
        static const char *colorname[NUMCOLS] = {
        	[INIT]   = "${c.base00}", /* after initialization */
        	[INPUT]  = "${c.base0D}", /* during input */
        	[FAILED] = "${c.base08}", /* wrong password */
        };
      '';
    }
  ];
}
