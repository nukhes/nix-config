{ config, lib, ... }:

{
  options.my.bluetooth.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "enable bluetooth, blueman, and power on boot";
  };

  config = lib.mkIf config.my.bluetooth.enable {
    hardware.bluetooth = {
      enable = lib.mkDefault true;
      powerOnBoot = lib.mkDefault true;
      settings.General = {
        Experimental = true;
        FastConnectable = true;
      };
    };

    services.blueman.enable = lib.mkDefault true;
  };
}
