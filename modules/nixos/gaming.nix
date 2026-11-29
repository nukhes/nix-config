{ config, ... }:

let
  flakeConfig = config;
in
{
  nixos.modules.gaming =
    { pkgs, ... }:
    let
      lsfg-vk = pkgs.callPackage ./lsfg-vk.pkg.nix { };
    in
    {
      home-manager.users.user.imports = [
        flakeConfig.hm.modules.gaming
      ];

      environment.systemPackages = [ lsfg-vk ];

      programs = {
        steam = {
          enable = true;
          remotePlay.openFirewall = true;
          dedicatedServer.openFirewall = true;
          localNetworkGameTransfers.openFirewall = true;
        };
        gamemode.enable = true;
      };

      hardware.graphics = {
        enable = true;
        enable32Bit = true;
        extraPackages32 = with pkgs.pkgsi686Linux; [
          gst_all_1.gstreamer
          gst_all_1.gst-plugins-base
          gst_all_1.gst-plugins-good
          gst_all_1.gst-plugins-bad
          gst_all_1.gst-plugins-ugly
          gst_all_1.gst-libav
        ];
      };
    };
}
