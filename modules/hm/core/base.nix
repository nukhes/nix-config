{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) user;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
in
{
  home = {
    username = lib.mkDefault user.name;
    homeDirectory = lib.mkDefault (if isDarwin then "/Users/${user.name}" else "/home/${user.name}");
    stateVersion = lib.mkDefault "26.05";

    sessionVariables = {
      NIX_CONFIG_DIR = "${config.home.homeDirectory}/${user.configDirName}";
    };
  };
}
