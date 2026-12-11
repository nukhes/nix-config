{
  config,
  lib,
  pkgs,
  ...
}:

let
  peripheralBatteryWatch =
    pkgs.writers.writePython3Bin "peripheral-battery-watch"
      {
        flakeIgnore = [ "E501" ];
      }
      (
        lib.removePrefix "#!/usr/bin/env python3\n" (
          builtins.readFile ../../../bin/peripheral-battery/peripheral-battery-watch.py
        )
      );

  peripheralBattery = pkgs.writeShellApplication {
    name = "peripheral-battery";
    runtimeInputs = [ pkgs.coreutils ];
    text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
      builtins.readFile ../../../bin/peripheral-battery/peripheral-battery.sh
    );
  };

  chromeBin =
    if config.programs.google-chrome.enable && config.programs.google-chrome.finalPackage != null then
      lib.getExe config.programs.google-chrome.finalPackage
    else
      null;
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
      ExecStart = "${lib.getExe peripheralBatteryWatch} --on-change '${pkgs.systemd}/bin/systemctl --user kill -s USR1 dwm-status.service'";
      Restart = "on-failure";
      RestartSec = 5;
      Nice = 10;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  xdg.desktopEntries.atk-hub = lib.mkIf (chromeBin != null) {
    name = "ATK Hub";
    comment = "Configurador WebHID do mouse ATK";
    exec = "${chromeBin} --app=https://v3-hub.atk.store/ --class=atk-hub --name=atk-hub --enable-features=WebHID";
    icon = "input-mouse";
    terminal = false;
    type = "Application";
    categories = [
      "Settings"
      "HardwareSettings"
    ];
    settings.StartupWMClass = "atk-hub";
  };
}
