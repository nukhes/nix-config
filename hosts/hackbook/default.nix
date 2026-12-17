{
  config,
  inputs,
  pkgs,
  lib,
  ...
}:

let
  inherit (config.my) user;
in
{
  imports = [ inputs.nixos-hardware.nixosModules.apple-macbook-air-6 ];

  # ---- fileSystems (antes em hosts/hackbook/hardware.nix) ----
  fileSystems = {
    "/" = {
      device = "/dev/disk/by-uuid/8b2cbbf9-bdd4-44d7-93eb-e28beff5f55d";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/disk/by-uuid/1859-0A46";
      fsType = "vfat";
      options = [
        "fmask=0077"
        "dmask=0077"
      ];
    };
  };

  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # ---- boot/kernel (antes em hosts/hackbook/kernel.nix) ----
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    kernelPackages = lib.mkForce pkgs.linuxPackages_6_18;
    initrd.availableKernelModules = [
      "xhci_pci"
      "ahci"
      "usb_storage"
      "usbhid"
      "sd_mod"
    ];
    kernelModules = [
      "kvm-intel"
      "msr"
      "applesmc"
      "coretemp"
    ];
    blacklistedKernelModules = [
      "intel_pch_thermal"
      "intel_rapl_msr"
      "intel_rapl_common"
      "intel_powerclamp"
      "thunderbolt"
    ];
    kernelParams = [
      "pci=noaer"
      "pcie_aspm=off"
      "acpi_osi=!Darwin"
    ];
  };

  # ---- rede e sistema ----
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

  # ---- flags dos módulos NixOS (hackbook) ----
  my.hardware.broadcomWifi = true;
  my.hardware.laptop = true;
  my.hardware.x11dwm = true;
  my.hardware.hidraw = true;
  my.desktop.thunar = true;
  my.desktop.zoteroCompat = true;
  my.dev.flatpak = true;
  my.audio.enable = true;
  my.bluetooth.enable = true;

  # ---- flags do Home Manager (hackbook) ----
  my.desktop.dwm = true;
  my.desktop.picom = true;
  my.desktop.gtk = true;
  my.desktop.redshift = true;
  my.desktop.tray = true;
  my.desktop.xdgDesktop = true;
  my.desktop.zathura = true;
  my.desktop.autolock = false;
}
