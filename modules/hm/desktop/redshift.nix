{ config, ... }:

let
  inherit (config.my) locale;
in
{
  services.redshift = {
    enable = true;
    provider = "manual";
    inherit (locale) latitude;
    inherit (locale) longitude;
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
}
