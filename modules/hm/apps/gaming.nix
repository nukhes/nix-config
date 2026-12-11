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

  home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux (
    with pkgs;
    [
      umu-launcher
      protonup-qt
      protontricks
      winetricks
    ]
  );
}
