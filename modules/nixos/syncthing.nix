_:
let
  secrets = ../../secrets;
in
{
  nixos.modules.common =
    {
      config,
      lib,
      ...
    }:

    let
      hostname = config.networking.hostName;
      userHome = config.users.users.user.home;

      allDevices = {
        x99.id = "6XKO7MN-7XE4EDE-BVNJZO4-JGN4TJG-CCLSEBJ-3JNVY2B-PD3ZX6B-MTTQCAC";
        x200.id = "VEAB4XA-YDBDHEL-QPG2YBJ-2V63DVX-HJXYGQ4-JPLUWG6-7JSFMLF-SWKCPA5";
        hackbook.id = "5MBTINO-KGSNPN4-RHH4CSA-7VNAOLF-RIIEYEF-5L3OFGP-AYBJVDF-EYNG2QX";
        tab-s10-lite.id = "DFYNYPB-2AYM7ZA-PWVE3MQ-WR7AZDR-ZQB4OYE-L4WORQJ-VV3ZCLZ-L6KU3Q6";
        SM-A576B.id = "ELI2YQV-5JKNJPV-DHLGZKG-WIY7KO6-2Y5OGHC-4QS7T5V-YUXXQTD-LPCZ7QO";
      };

      isValidDevice = lib.hasAttr hostname allDevices;
      hasSecrets =
        builtins.pathExists "${secrets}/syncthing/${hostname}/key.age"
        && builtins.pathExists "${secrets}/syncthing/${hostname}/cert.age";
      enableSyncthing = isValidDevice && hasSecrets;

      remoteDevices = lib.filterAttrs (name: _: name != hostname) allDevices;
      remoteDeviceNames = lib.attrNames remoteDevices;
    in
    lib.mkIf enableSyncthing {
      services.syncthing = {
        enable = true;
        openDefaultPorts = true;
        user = "user";
        group = "user";
        dataDir = "${userHome}/var";
        configDir = "${userHome}/.config/syncthing";
        key = config.age.secrets."syncthing-${hostname}-key".path;
        cert = config.age.secrets."syncthing-${hostname}-cert".path;

        settings = {
          devices = remoteDevices;
          folders.var = {
            path = "${userHome}/var";
            devices = remoteDeviceNames;
            maxConflicts = 5;
            fsWatcherDelayS = 120;
            ignorePatterns = [
              "vault/.obsidian/workspace*"
              "vault/.obsidian/cache"
              "vault/.trash/**"
              "gdrive"
              "geo"
            ];
            versioning = {
              type = "simple";
              params = {
                keep = "5";
                cleanoutDays = "30";
              };
            };
          };
        };
      };

      age.secrets = {
        "syncthing-${hostname}-key" = {
          file = "${secrets}/syncthing/${hostname}/key.age";
          mode = "0600";
        };
        "syncthing-${hostname}-cert" = {
          file = "${secrets}/syncthing/${hostname}/cert.age";
          mode = "0600";
        };
      };
    };
}
