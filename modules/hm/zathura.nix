_:

{
  hm.modules.common =
    { lib, pkgs, ... }:
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      programs.zathura = {
        enable = true;
        options = {
          selection-clipboard = "clipboard";
          guioptions = "none";
          synctex = true;
          synctex-editor-command = "nvim --headless -c \\\"VimtexInverseSearch %{line} '%{input}'\\\"";
          statusbar-h-padding = 0;
          statusbar-v-padding = 0;
          page-v-padding = 2;
          page-h-padding = 2;
          database = "sqlite";
          continuous-hist-save = true;
        };
        mappings = {
          "<C-l>" = "feedkeys \":blist \"";
          "<C-j>" = "feedkeys \":bjump \"";
          "<C-m>" = "feedkeys \":bmark \"";
        };
      };
    };
}
