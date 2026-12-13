{ pkgs, configPath, ... }:

{
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;

    plugins = [
      pkgs.vimPlugins.lualine-nvim
      pkgs.vimPlugins.nvim-web-devicons
      pkgs.vimPlugins.nvim-lspconfig
      pkgs.vimPlugins.nvim-tree-lua
      pkgs.vimPlugins.vim-lastplace
      pkgs.vimPlugins.mini-pairs
      pkgs.vimPlugins.vimwiki
      pkgs.vimPlugins.vimtex
    ];

    extraPackages = [
      pkgs.lua-language-server
      pkgs.pyright
      pkgs.typescript-language-server
      pkgs.nil
    ];

    initLua = builtins.readFile "${configPath}/nvim/init.lua";
  };

  xdg.configFile."nvim/after/ftplugin/tex.lua".source = "${configPath}/nvim/after/ftplugin/tex.lua";
}
