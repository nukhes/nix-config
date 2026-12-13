{ inputs, pkgs, ... }:

{
  imports = [
    inputs.nixos-hardware.nixosModules.apple-macbook-air-6
    ./hardware.nix
    ./kernel.nix
    ../../modules/nixos/profiles/laptop.nix
    ../../modules/nixos/hardware/broadcom-wifi.nix
  ];

  networking = {
    hostName = "hackbook";
    networkmanager.wifi.powersave = false;
  };

  environment.systemPackages = [ pkgs.moonlight-qt ];

  services.mbpfan = {
    enable = true;
    settings = {
      general.polling_interval = 5;
      info = {
        min_fan_speed = 2000;
        max_fan_speed = 6200;
        low_temp = 55;
        high_temp = 65;
        max_temp = 75;
      };
    };
  };

  systemd.services.disable-prochot = {
    description = "Clear BD_PROCHOT bit in MSR 0x1FC (boot and post-resume)";
    after = [
      "systemd-modules-load.service"
      "post-resume.target"
    ];
    wantedBy = [
      "multi-user.target"
      "post-resume.target"
    ];
    path = [ pkgs.msr-tools ];
    serviceConfig.Type = "oneshot";
    script = ''
      set -euo pipefail
      cur="$(rdmsr -d 0x1FC)"
      wrmsr -a 0x1FC "$((cur & ~1))"
    '';
  };

  zramSwap.memoryPercent = 80;

  nix.settings = {
    max-jobs = 1;
    cores = 1;
  };
}
