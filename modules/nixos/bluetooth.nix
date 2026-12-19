{ config, lib, ... }:

{
  options.my.bluetooth.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "enable bluetooth, blueman, and power on boot";
  };

  config = lib.mkIf config.my.bluetooth.enable {
    hardware.bluetooth = {
      enable = lib.mkDefault true;
      powerOnBoot = lib.mkDefault true;
      settings.General = {
        Experimental = true;
        FastConnectable = lib.mkDefault (!config.my.hardware.laptop);
      };
    };

    services.blueman.enable = lib.mkDefault true;
  };
}
