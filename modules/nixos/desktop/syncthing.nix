{
  config,
  lib,
  secretsPath,
  ...
}:

let
  hostname = config.networking.hostName;
  inherit (config.my) user;

  # Caminhos absolutos do repositório (via specialArgs) evitam copiar a árvore
  # secrets/ inteira para o /nix/store.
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
