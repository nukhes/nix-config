{ pkgs, ... }:

let
  disableProchot = pkgs.writeShellApplication {
    name = "disable-prochot";
    runtimeInputs = [ pkgs.msr-tools ];
    text = ''
      cur="$(rdmsr -d 0x1FC)"
      val=$(( cur & ~1 ))
      wrmsr -a 0x1FC "$val"
    '';
  };
in
{
  imports = [
    ./hardware.nix
    ./kernel.nix

    ../../modules/nixos/core/base.nix
    ../../modules/nixos/core/nix.nix
    ../../modules/nixos/core/user.nix
    ../../modules/nixos/core/tailscale.nix
    ../../modules/nixos/core/audio.nix
    ../../modules/nixos/core/bluetooth.nix
    ../../modules/nixos/core/stylix.nix

    ../../modules/nixos/desktop/x11-dwm.nix
    ../../modules/nixos/desktop/thunar.nix
    ../../modules/nixos/desktop/chrome.nix
    ../../modules/nixos/desktop/flatpak.nix
    ../../modules/nixos/desktop/portal.nix

    ../../modules/nixos/profiles/laptop.nix

    ../../modules/nixos/hardware/broadcom-wifi.nix
    ../../modules/nixos/hardware/hidraw.nix
    ../../modules/nixos/hardware/syncthing.nix
    ../../modules/nixos/hardware/zotero-compat.nix
    ../../modules/nixos/hardware/gnome-keyring.nix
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
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${disableProchot}/bin/disable-prochot";
    };
  };

  zramSwap = {
    enable = true;
    priority = 100;
    algorithm = "zstd";
    memoryPercent = 80;
  };

  nix.settings = {
    max-jobs = 1;
    cores = 1;
  };
}
