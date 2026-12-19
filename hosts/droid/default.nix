{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) font;

  # read base16 palette from modules/nixos/ayu-dark.yaml
  ayuLines = lib.splitString "\n" (builtins.readFile ../../modules/nixos/ayu-dark.yaml);
  palette = builtins.listToAttrs (
    lib.concatMap (
      line:
      let
        m = builtins.match ''[[:space:]]*(base0[0-9A-F]):[[:space:]]*"(#[0-9a-fA-F]{6})"[[:space:]]*'' line;
      in
      lib.optional (m != null) (lib.nameValuePair (builtins.elemAt m 0) (builtins.elemAt m 1))
    ) ayuLines
  );
in
{
  user = {
    userName = "nix-on-droid";
    group = "nix-on-droid";
    shell = lib.getExe pkgs.zsh;
  };

  my.user = {
    name = config.user.userName;
    group = config.user.group;
  };

  time.timeZone = config.my.locale.timeZone;

  environment = {
    etcBackupExtension = ".bak";
    sessionVariables.ZDOTDIR = "${config.user.home}/.config/zsh";
    # basic posix tools missing from nix-on-droid
    packages = with pkgs; [
      bzip2
      curl
      diffutils
      file
      findutils
      gnugrep
      gnused
      gnutar
      gzip
      hostname
      ncurses
      openssh
      procps
      unzip
      util-linux
      which
      xz
      zip
    ];
  };

  android-integration = {
    termux-open.enable = true;
    termux-open-url.enable = true;
    termux-reload-settings.enable = true;
    termux-setup-storage.enable = true;
    termux-wake-lock.enable = true;
    termux-wake-unlock.enable = true;
    xdg-open.enable = true;
  };

  terminal = {
    font = "${
      pkgs.nerd-fonts.${font.nerdFont}
    }/share/fonts/truetype/NerdFonts/BlexMono/BlexMonoNerdFontMono-Regular.ttf";
    colors = {
      background = palette.base00;
      foreground = palette.base05;
      cursor = palette.base05;
      color0 = palette.base00;
      color1 = palette.base08;
      color2 = palette.base0B;
      color3 = palette.base0A;
      color4 = palette.base0D;
      color5 = palette.base0E;
      color6 = palette.base0C;
      color7 = palette.base05;
      color8 = palette.base03;
      color9 = palette.base08;
      color10 = palette.base0B;
      color11 = palette.base0A;
      color12 = palette.base0D;
      color13 = palette.base0E;
      color14 = palette.base0C;
      color15 = palette.base07;
    };
  };

  system.stateVersion = "24.05";
}
