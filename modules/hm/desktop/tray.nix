{
  lib,
  osConfig ? null,
  ...
}:

let
  hasBluetooth = osConfig != null && (osConfig.hardware.bluetooth.enable or false);
  hasWifi = osConfig != null && (osConfig.networking.wifi.enable or false);
  hasTailscale = osConfig != null && (osConfig.services.tailscale.enable or false);
in
{
  services = {
    blueman-applet.enable = lib.mkIf hasBluetooth true;
    network-manager-applet.enable = lib.mkIf hasWifi true;
    tailscale-systray.enable = lib.mkIf hasTailscale true;
  };

  systemd.user.services = {
    blueman-applet.Service.Restart = lib.mkIf hasBluetooth "on-failure";
    network-manager-applet.Service.Restart = lib.mkIf hasWifi "on-failure";
  };
}
