{ config, ... }:

{
  services.redshift = {
    enable = true;
    inherit (config.my.locale) latitude longitude;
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
