{
  config,
  lib,
  pkgs,
  ...
}:

{
  boot = {
    loader.grub = {
      enable = true;
      device = "/dev/sda";
    };

    kernelPackages = pkgs.linuxPackages_6_1;

    kernelModules = [
      "kvm-intel"
      "coretemp"
      "tp_smapi"
      "thinkpad_acpi"
      "tcp_bbr"
    ];

    extraModulePackages = [
      # Upstream nixpkgs tp_smapi skips kbuild's modules_install, omitting .ko.cer.
      (config.boot.kernelPackages.tp_smapi.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          for mod in "$out"/lib/modules/*/kernel/drivers/firmware/*.ko; do
            ${lib.getExe pkgs.kmodigest} "$mod"
          done
        '';
      }))
    ];

    blacklistedKernelModules = [
      "firewire-core"
      "firewire-ohci"
      "pcspkr"
      "snd_pcsp"
    ];

    kernelParams = [
      "processor.max_cstate=1"
      "intel_idle.max_cstate=0"
      "iomem=relaxed"
      "mitigations=off"
      "nowatchdog"
      "nmi_watchdog=0"
      "acpi_backlight=native"
      "acpi_osi=Linux"
      "audit=0"
      "transparent_hugepage=madvise"
    ];

    kernel.sysctl = {
      "vm.swappiness" = 80;
      "vm.dirty_ratio" = 10;
      "vm.dirty_background_ratio" = 3;
      "vm.vfs_cache_pressure" = 150;
      "vm.min_free_kbytes" = 16384;
      "vm.page-cluster" = 0;
      "vm.watermark_boost_factor" = 0;
      "kernel.sched_autogroup_enabled" = 1;
      "kernel.printk" = "3 3 3 3";
      "net.core.default_qdisc" = "fq_codel";
      "net.ipv4.tcp_congestion_control" = "bbr";
    };
  };
}
