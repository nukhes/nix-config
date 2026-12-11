{ config, lib, ... }:

let
  hostname = config.networking.hostName;
  inherit (config.my) user;

  # Direct path literals prevent copying the entire secrets/ tree to /nix/store.
  hostSecrets = {
    x99 = {
      key = ../../../secrets/syncthing/x99/key.age;
      cert = ../../../secrets/syncthing/x99/cert.age;
    };
    x200 = {
      key = ../../../secrets/syncthing/x200/key.age;
      cert = ../../../secrets/syncthing/x200/cert.age;
    };
    hackbook = {
      key = ../../../secrets/syncthing/hackbook/key.age;
      cert = ../../../secrets/syncthing/hackbook/cert.age;
    };
  };

  hasHost = lib.hasAttr hostname hostSecrets;
  pair = if hasHost then hostSecrets.${hostname} else null;
  enabled = hasHost && builtins.pathExists pair.key && builtins.pathExists pair.cert;
in
lib.mkIf enabled {
  networking.firewall = {
    allowedTCPPorts = [ 22000 ];
    allowedUDPPorts = [
      21027
      22000
    ];
  };

  age.secrets = {
    "syncthing-${hostname}-key" = {
      file = pair.key;
      owner = user.name;
      inherit (user) group;
      mode = "0400";
    };
    "syncthing-${hostname}-cert" = {
      file = pair.cert;
      owner = user.name;
      inherit (user) group;
      mode = "0400";
    };
  };
}
