{ inputs, ... }:

{
  hm.modules.common =
    { lib, pkgs, ... }:
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      home.packages = [
        inputs.uaitex.packages.${pkgs.stdenv.hostPlatform.system}.default
      ];
    };
}
