{
  lib,
  pkgs,
  secretsPath,
  ...
}:

let
  eduroamSecret = "${secretsPath}/wifi/eduroam.age";
  mkDefaults = lib.mapAttrs (_: lib.mkDefault);
in
{
  my.hardware.wifi.enable = true;

  boot = {
    kernelParams = [
      "mem_sleep_default=deep"
      "quiet"
      "loglevel=3"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
      "vt.global_cursor_default=0"
    ];
    consoleLogLevel = lib.mkDefault 3;
  };

  age.secrets.eduroam = lib.mkIf (builtins.pathExists eduroamSecret) {
    file = eduroamSecret;
    path = "/etc/NetworkManager/system-connections/eduroam.nmconnection";
    mode = "0600";
    symlink = false;
  };

  powerManagement.enable = true;

  services = {
    logind.settings.Login = mkDefaults {
      HandleLidSwitch = "suspend";
      HandleLidSwitchExternalPower = "lock";
    };

    journald.settings.Journal = mkDefaults {
      Storage = "volatile";
      RuntimeMaxUse = "16M";
      RuntimeMaxFileSize = "2M";
      MaxLevelStore = "warning";
      MaxLevelSyslog = "warning";
      MaxLevelKMsg = "err";
      MaxLevelConsole = "err";
      MaxLevelWall = "crit";
      Compress = "no";
      ForwardToSyslog = "no";
      ForwardToKMsg = "no";
      ForwardToConsole = "no";
      ForwardToWall = "no";
    };

    tlp = {
      enable = lib.mkDefault true;
      settings = mkDefaults {
        CPU_SCALING_GOVERNOR_ON_AC = "performance";
        CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
        CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
      };
    };
  };

  environment.systemPackages = [ pkgs.powertop ];
}
