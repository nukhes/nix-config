{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) font;
  primaryFont = {
    package = pkgs.nerd-fonts.${font.nerdFont};
    inherit (font) name;
  };
in
{
  stylix = {
    enable = lib.mkDefault true;
    polarity = "dark";
    base16Scheme = ./ayu-dark.yaml;

    image = pkgs.runCommand "solid-wallpaper.png" { } ''
      printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgZ2cHAAAuABaSeXmLAAAAAElFTkSuQmCC' \
        | base64 -d > "$out"
    '';

    icons = {
      enable = true;
      package = pkgs.papirus-icon-theme;
      dark = "Papirus-Dark";
      light = "Papirus-Light";
    };

    fonts = {
      monospace = primaryFont;
      sansSerif = primaryFont;
      serif = primaryFont;
      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
      sizes = {
        terminal = font.size;
        applications = font.size;
        desktop = font.size;
        popups = font.size;
      };
    };
  };
}
