{
  config,
  lib,
  secretsPath,
  ...
}:

let
  inherit (config.my) user;

  # ---------- syncthing (system) ----------
  hostname = config.networking.hostName;
  hostSecrets = {
    x99 = {
      key = "${secretsPath}/syncthing/x99/key.age";
      cert = "${secretsPath}/syncthing/x99/cert.age";
    };
    x200 = {
      key = "${secretsPath}/syncthing/x200/key.age";
      cert = "${secretsPath}/syncthing/x200/cert.age";
    };
    hackbook = {
      key = "${secretsPath}/syncthing/hackbook/key.age";
      cert = "${secretsPath}/syncthing/hackbook/cert.age";
    };
  };
  pair = hostSecrets.${hostname} or null;
  syncthingEnabled = pair != null && builtins.pathExists pair.key && builtins.pathExists pair.cert;
  mkSecret = file: {
    inherit file;
    owner = user.name;
    inherit (user) group;
    mode = "0400";
  };

  # ---------- tailscale ----------
  tailscaleKey = "${secretsPath}/tailscale/nukhes/key.age";
  hasTailscaleKey = builtins.pathExists tailscaleKey;
in
{
  age.secrets.tailscale-authkey = lib.mkIf hasTailscaleKey {
    file = tailscaleKey;
  };

  age.secrets."syncthing-${hostname}-key" = lib.mkIf syncthingEnabled (mkSecret pair.key);
  age.secrets."syncthing-${hostname}-cert" = lib.mkIf syncthingEnabled (mkSecret pair.cert);

  services.tailscale = {
    enable = true;
    authKeyFile = lib.mkIf hasTailscaleKey config.age.secrets.tailscale-authkey.path;
  };

  networking.firewall = {
    trustedInterfaces = [ "tailscale0" ];
    checkReversePath = "loose";
    allowedUDPPorts = [
      config.services.tailscale.port
    ]
    ++ lib.optionals syncthingEnabled [
      21027
      22000
    ];
    allowedTCPPorts = lib.optionals syncthingEnabled [ 22000 ];
  };
}
