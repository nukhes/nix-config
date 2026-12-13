{ lib, pkgs, ... }:

{
  programs.prismlauncher = {
    enable = true;
    package = pkgs.prismlauncher.override {
      jdks = [
        pkgs.openjdk17
        pkgs.openjdk21
      ];
    };
  };

  home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.umu-launcher
    pkgs.protonup-qt
    pkgs.protontricks
    pkgs.winetricks
  ];
}
