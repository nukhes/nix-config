{ pkgs, ... }:

{
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;

    plugins = with pkgs.vimPlugins; [
      lualine-nvim
      nvim-web-devicons
      nvim-lspconfig
      nvim-tree-lua
      vim-lastplace
      mini-pairs
      vimwiki
      vimtex
    ];

    extraPackages = with pkgs; [
      lua-language-server
      pyright
      typescript-language-server
      nil
    ];

    initLua = builtins.readFile ../../../config/nvim/init.lua;
  };

  xdg.configFile."nvim/after/ftplugin/tex.lua".source = ../../../config/nvim/after/ftplugin/tex.lua;
}
