{ lib, ... }:

let
  secrets = ../../secrets;

  allDevices = {
    x99.id = "6XKO7MN-7XE4EDE-BVNJZO4-JGN4TJG-CCLSEBJ-3JNVY2B-PD3ZX6B-MTTQCAC";
    x200.id = "VEAB4XA-YDBDHEL-QPG2YBJ-2V63DVX-HJXYGQ4-JPLUWG6-7JSFMLF-SWKCPA5";
    hackbook.id = "5MBTINO-KGSNPN4-RHH4CSA-7VNAOLF-RIIEYEF-5L3OFGP-AYBJVDF-EYNG2QX";
    tab-s10-lite.id = "DFYNYPB-2AYM7ZA-PWVE3MQ-WR7AZDR-ZQB4OYE-L4WORQJ-VV3ZCLZ-L6KU3Q6";
    SM-A576B.id = "ELI2YQV-5JKNJPV-DHLGZKG-WIY7KO6-2Y5OGHC-4QS7T5V-YUXXQTD-LPCZ7QO";
  };

  isEnabledHost =
    hostname:
    hostname != null
    && lib.hasAttr hostname allDevices
    && builtins.pathExists "${secrets}/syncthing/${hostname}/key.age"
    && builtins.pathExists "${secrets}/syncthing/${hostname}/cert.age";

  simpleVersioning = {
    type = "simple";
    params = {
      keep = "5";
      cleanoutDays = "30";
    };
  };
in
{
  nixos.modules.common =
    { config, ... }:
    let
      hostname = config.networking.hostName;
    in
    lib.mkIf (isEnabledHost hostname) {
      networking.firewall = {
        allowedTCPPorts = [ 22000 ];
        allowedUDPPorts = [
          21027
          22000
        ];
      };

      age.secrets = {
        "syncthing-${hostname}-key" = {
          file = "${secrets}/syncthing/${hostname}/key.age";
          owner = "user";
          group = "user";
          mode = "0400";
        };
        "syncthing-${hostname}-cert" = {
          file = "${secrets}/syncthing/${hostname}/cert.age";
          owner = "user";
          group = "user";
          mode = "0400";
        };
      };
    };

  hm.modules.common =
    {
      config,
      osConfig ? null,
      ...
    }:
    let
      hostname = if osConfig != null then osConfig.networking.hostName or null else null;
      hasOsSecrets =
        osConfig != null
        && (osConfig.age.secrets or { }) ? "syncthing-${hostname}-key"
        && (osConfig.age.secrets or { }) ? "syncthing-${hostname}-cert";
      enabled = isEnabledHost hostname && hasOsSecrets;

      remoteDevices = lib.filterAttrs (name: _: name != hostname) allDevices;
      remoteDeviceNames = lib.attrNames remoteDevices;
    in
    lib.mkIf enabled {
      services.syncthing = {
        enable = true;
        key = osConfig.age.secrets."syncthing-${hostname}-key".path;
        cert = osConfig.age.secrets."syncthing-${hostname}-cert".path;

        settings = {
          devices = remoteDevices;
          folders = {
            var = {
              path = "${config.home.homeDirectory}/var";
              devices = remoteDeviceNames;
              maxConflicts = 5;
              fsWatcherDelayS = 120;
              versioning = simpleVersioning;
            };

            vault = {
              path = "${config.xdg.dataHome}/vault";
              devices = remoteDeviceNames;
              maxConflicts = 0;
              fsWatcherDelayS = 120;
              ignorePatterns = [
                ".obsidian/cache"
                ".trash/**"
              ];
              versioning = simpleVersioning;
            };
          };
        };
      };
    };
}
