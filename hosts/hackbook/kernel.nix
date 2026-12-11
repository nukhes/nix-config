{ lib, pkgs, ... }:

{
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };

    kernelPackages = lib.mkForce pkgs.linuxPackages_6_18;

    kernelModules = [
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
      "mem_sleep_default=deep"
      "quiet"
      "loglevel=3"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
      "vt.global_cursor_default=0"
    ];

    consoleLogLevel = 3;
  };
}
