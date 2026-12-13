{
  config,
  lib,
  osConfig ? null,
  ...
}:

let
  hostname = if osConfig != null then osConfig.networking.hostName or null else null;
  osSecrets = if osConfig != null then osConfig.age.secrets or { } else { };
  keyName = "syncthing-${hostname}-key";
  certName = "syncthing-${hostname}-cert";

  allDevices = lib.mapAttrs (_: h: { id = h.syncthingId; }) (
    lib.filterAttrs (_: h: h.syncthingId != null) config.my.network.hosts
  );
  remoteDevices = lib.filterAttrs (name: _: name != hostname) allDevices;

  mkFolder = path: {
    inherit path;
    devices = lib.attrNames remoteDevices;
    maxConflicts = 5;
    fsWatcherDelayS = 120;
    versioning = {
      type = "simple";
      params = {
        keep = "5";
        cleanoutDays = "30";
      };
    };
  };
in
lib.mkIf
  (hostname != null && osSecrets ? ${keyName} && osSecrets ? ${certName} && allDevices ? ${hostname})
  {
    services.syncthing = {
      enable = true;
      key = osSecrets.${keyName}.path;
      cert = osSecrets.${certName}.path;
      settings = {
        devices = remoteDevices;
        folders = {
          var = mkFolder "${config.home.homeDirectory}/var";
          vault = mkFolder "${config.xdg.dataHome}/vault";
        };
      };
    };
  }
