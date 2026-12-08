_:

{
  hm.modules.common =
    { lib, pkgs, ... }:
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      services.redshift = {
        enable = true;
        provider = "manual";
        latitude = "-22.90";
        longitude = "-47.06";
        temperature = {
          day = 3700;
          night = 3000;
        };
        settings.redshift = {
          brightness-day = "1.0";
          transition = "1";
          gamma = "1.0";
        };
      };
    };
}
