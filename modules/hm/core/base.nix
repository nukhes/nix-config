{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) user;
in
{
  home = {
    username = lib.mkDefault user.name;
    homeDirectory = lib.mkDefault (
      if pkgs.stdenv.hostPlatform.isDarwin then "/Users/${user.name}" else "/home/${user.name}"
    );
    stateVersion = lib.mkDefault "26.05";
    sessionVariables.NIX_CONFIG_DIR = "${config.home.homeDirectory}/${user.configDirName}";
  };
}
