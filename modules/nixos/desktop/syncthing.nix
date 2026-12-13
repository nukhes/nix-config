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

  pair = hostSecrets.${hostname} or null;
  enabled = pair != null && builtins.pathExists pair.key && builtins.pathExists pair.cert;
  mkSecret = file: {
    inherit file;
    owner = user.name;
    inherit (user) group;
    mode = "0400";
  };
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
    "syncthing-${hostname}-key" = mkSecret pair.key;
    "syncthing-${hostname}-cert" = mkSecret pair.cert;
  };
}
