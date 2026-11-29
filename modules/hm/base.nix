_:

{
  hm.modules.common =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      home = {
        username = lib.mkDefault "user";
        stateVersion = lib.mkDefault "26.05";
        homeDirectory = lib.mkDefault (
          if pkgs.stdenv.hostPlatform.isDarwin then
            "/Users/${config.home.username}"
          else
            "/home/${config.home.username}"
        );
        sessionVariables.NIX_CONFIG_DIR = "${config.home.homeDirectory}/src/nix-config";
      };
    };
}
