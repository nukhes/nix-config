{
  lib,
  osConfig ? null,
  ...
}:

let
  os = if osConfig != null then osConfig else { };
  hasBluetooth = os.hardware.bluetooth.enable or false;
  hasWifi = os.my.hardware.wifi.enable or false;
  hasTailscale = os.services.tailscale.enable or false;
in
{
  services = {
    blueman-applet.enable = hasBluetooth;
    network-manager-applet.enable = hasWifi;
    tailscale-systray.enable = hasTailscale;
  };

  systemd.user.services = {
    blueman-applet.Service.Restart = lib.mkIf hasBluetooth "on-failure";
    network-manager-applet.Service.Restart = lib.mkIf hasWifi "on-failure";
  };
}
