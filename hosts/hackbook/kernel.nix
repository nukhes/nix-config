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
    ];
  };
}
