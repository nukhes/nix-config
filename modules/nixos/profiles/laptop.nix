{ lib, pkgs, ... }:

let
  eduroamSecret = ../../../secrets/wifi/eduroam.age;
  hasEduroam = builtins.pathExists eduroamSecret;
in
{
  networking.wifi.enable = true;

  age.secrets.eduroam = lib.mkIf hasEduroam {
    file = eduroamSecret;
    path = "/etc/NetworkManager/system-connections/eduroam.nmconnection";
    mode = "0600";
    owner = "root";
    group = "root";
    symlink = false;
  };

  powerManagement.enable = true;

  services = {
    logind.settings.Login = {
      HandleLidSwitch = lib.mkDefault "suspend";
      HandleLidSwitchExternalPower = lib.mkDefault "lock";
    };

    journald.settings.Journal = {
      Storage = lib.mkDefault "volatile";
      RuntimeMaxUse = lib.mkDefault "16M";
      RuntimeMaxFileSize = lib.mkDefault "2M";
      MaxLevelStore = lib.mkDefault "warning";
      MaxLevelSyslog = lib.mkDefault "warning";
      MaxLevelKMsg = lib.mkDefault "err";
      MaxLevelConsole = lib.mkDefault "err";
      MaxLevelWall = lib.mkDefault "crit";
      Compress = lib.mkDefault "no";
      ForwardToSyslog = lib.mkDefault "no";
      ForwardToKMsg = lib.mkDefault "no";
      ForwardToConsole = lib.mkDefault "no";
      ForwardToWall = lib.mkDefault "no";
    };

    tlp = {
      enable = lib.mkDefault true;
      settings = {
        CPU_SCALING_GOVERNOR_ON_AC = lib.mkDefault "performance";
        CPU_SCALING_GOVERNOR_ON_BAT = lib.mkDefault "powersave";
        CPU_ENERGY_PERF_POLICY_ON_AC = lib.mkDefault "performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = lib.mkDefault "power";
      };
    };
  };

  environment.systemPackages = [ pkgs.powertop ];
}
