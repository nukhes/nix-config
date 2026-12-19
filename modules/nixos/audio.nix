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
    description = "enable pipewire (with alsa and pulseaudio compatibility), rtkit, and pavucontrol";
  };

  config = lib.mkIf config.my.audio.enable {
    security.rtkit.enable = true;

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
