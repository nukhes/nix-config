{ lib, pkgs, ... }:

{
  options.my.audio.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Ativa PipeWire, PulseAudio e pavucontrol.";
  };

  config = {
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
