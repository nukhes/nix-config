{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.audio.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "enable pipewire, pulseaudio, and pavucontrol";
  };

  config = lib.mkIf config.my.audio.enable {
    services.pipewire = {
      enable = true;
      alsa = {
        enable = true;
        support32Bit = true;
      };
      pulse.enable = true;
    };

    environment.systemPackages = [ pkgs.pavucontrol ];
  };
}
