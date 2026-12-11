{
  config,
  lib,
  ...
}:

let
  tailscaleKey = ../../../secrets/tailscale/nukhes/key.age;
  hasTailscaleKey = builtins.pathExists tailscaleKey;
in
{
  age.secrets.tailscale-authkey = lib.mkIf hasTailscaleKey {
    file = tailscaleKey;
    owner = "root";
    group = "root";
  };

  services.tailscale = {
    enable = true;
    authKeyFile = lib.mkIf hasTailscaleKey config.age.secrets.tailscale-authkey.path;
  };

  networking.firewall = {
    trustedInterfaces = [ "tailscale0" ];
    checkReversePath = "loose";
    allowedUDPPorts = [ 41641 ];
  };
}
