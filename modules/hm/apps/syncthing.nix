{
  config,
  lib,
  osConfig ? null,
  ...
}:

let
  hostname = if osConfig != null then osConfig.networking.hostName or null else null;
  hasOsSecrets =
    hostname != null
    && (osConfig.age.secrets or { }) ? "syncthing-${hostname}-key"
    && (osConfig.age.secrets or { }) ? "syncthing-${hostname}-cert";

  allDevices = lib.mapAttrs (_: h: { id = h.syncthingId; }) (
    lib.filterAttrs (_: h: h.syncthingId != null) config.my.network.hosts
  );
  remoteDevices = lib.filterAttrs (name: _: name != hostname) allDevices;
  remoteNames = lib.attrNames remoteDevices;

  simpleVersioning = {
    type = "simple";
    params = {
      keep = "5";
      cleanoutDays = "30";
    };
  };
in
lib.mkIf (hasOsSecrets && lib.hasAttr hostname allDevices) {
  services.syncthing = {
    enable = true;
    key = osConfig.age.secrets."syncthing-${hostname}-key".path;
    cert = osConfig.age.secrets."syncthing-${hostname}-cert".path;

    settings = {
      devices = remoteDevices;
      folders = {
        var = {
          path = "${config.home.homeDirectory}/var";
          devices = remoteNames;
          maxConflicts = 5;
          fsWatcherDelayS = 120;
          versioning = simpleVersioning;
        };

        vault = {
          path = "${config.xdg.dataHome}/vault";
          devices = remoteNames;
          maxConflicts = 5;
          fsWatcherDelayS = 120;
          versioning = simpleVersioning;
        };
      };
    };
  };
}
