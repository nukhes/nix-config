{ pkgs, ... }:

{
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };

    kernelPackages = pkgs.linuxPackages_xanmod_stable;

    kernelModules = [
      "coretemp"
      "nct6775"
    ];

    blacklistedKernelModules = [
      "firewire-core"
      "mei_me"
      "mei"
      "lpc_ich"
    ];

    kernelParams = [
      "nowatchdog"
      "nmi_watchdog=0"
      "audit=0"
      "transparent_hugepage=always"
      "mitigations=off"
    ];

    kernel.sysctl = {
      "vm.max_map_count" = 2147483642;
      "fs.file-max" = 2097152;
    };
  };
}
