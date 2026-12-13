{
  config,
  lib,
  pkgs,
  binPath,
  ...
}:

let
  peripheralBatteryWatch =
    pkgs.writers.writePython3Bin "peripheral-battery-watch" { flakeIgnore = [ "E501" ]; }
      (
        lib.removePrefix "#!/usr/bin/env python3\n" (
          builtins.readFile "${binPath}/peripheral-battery/peripheral-battery-watch.py"
        )
      );

  peripheralBattery = pkgs.writeShellApplication {
    name = "peripheral-battery";
    runtimeInputs = [ pkgs.coreutils ];
    text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
      builtins.readFile "${binPath}/peripheral-battery/peripheral-battery.sh"
    );
  };

  chromePkg = config.programs.google-chrome.finalPackage;
  hasChrome = config.programs.google-chrome.enable && chromePkg != null;
in
{
  home.packages = [
    peripheralBattery
    peripheralBatteryWatch
  ];

  systemd.user.services.peripheral-battery-watch = {
    Unit = {
      Description = "Event-driven hidraw peripheral battery watcher";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${lib.getExe peripheralBatteryWatch} --on-change '${pkgs.systemd}/bin/systemctl --user kill -s USR1 status.service'";
      Restart = "on-failure";
      RestartSec = 5;
      Nice = 10;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  xdg.desktopEntries.atk-hub = lib.mkIf hasChrome {
    name = "ATK Hub";
    comment = "Configurador WebHID do mouse ATK";
    exec = "${lib.getExe chromePkg} --app=https://v3-hub.atk.store/ --class=atk-hub --name=atk-hub --enable-features=WebHID";
    icon = "input-mouse";
    categories = [
      "Settings"
      "HardwareSettings"
    ];
    settings.StartupWMClass = "atk-hub";
  };
}
