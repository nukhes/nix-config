_:

{
  hm.modules.common =
    {
      lib,
      pkgs,
      ...
    }:
    {
      home = {
        username = lib.mkDefault "user";
        stateVersion = lib.mkDefault "26.05";
        homeDirectory = lib.mkDefault (
          if pkgs.stdenv.hostPlatform.isDarwin then "/Users/user" else "/home/user"
        );
      };
    };
}
