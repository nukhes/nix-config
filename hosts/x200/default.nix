{
  config,
  pkgs,
  lib,
  ...
}:

let
  inherit (config.my) user;
in
{
  # ---- fileSystems (antes em hosts/x200/hardware.nix) ----
  fileSystems."/" = {
    device = "/dev/disk/by-uuid/718134aa-97de-4964-96ea-1ea66f24fe8c";
    fsType = "ext4";
  };

  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # ---- boot/kernel (antes em hosts/x200/kernel.nix) ----
  boot = {
    loader.grub = {
      enable = true;
      device = "/dev/sda";
    };
    kernelPackages = pkgs.linuxPackages_6_1;
    initrd.availableKernelModules = [
      "uhci_hcd"
      "ehci_pci"
      "ahci"
      "uas"
      "sd_mod"
    ];
    kernelModules = [
      "kvm-intel"
      "coretemp"
      "tp_smapi"
      "thinkpad_acpi"
      "tcp_bbr"
    ];
    extraModulePackages = [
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

  # ---- rede e sistema ----
  networking = {
    hostName = "x200";
    networkmanager.wifi.powersave = true;
  };

  hardware.graphics = {
    enable = true;
    extraPackages = [
      pkgs.intel-vaapi-driver
      pkgs.libvdpau-va-gl
    ];
  };

  environment.variables.LIBVA_DRIVER_NAME = "i965";

  services = {
    xserver.videoDrivers = [ "modesetting" ];

    thinkfan = {
      enable = true;
      levels = [
        [
          0
          0
          42
        ]
        [
          1
          40
          47
        ]
        [
          2
          45
          52
        ]
        [
          3
          50
          57
        ]
        [
          4
          55
          62
        ]
        [
          5
          60
          67
        ]
        [
          6
          65
          80
        ]
        [
          "level auto"
          77
          32767
        ]
      ];
    };

    journald.settings.Journal = {
      RuntimeMaxUse = "4M";
      RuntimeMaxFileSize = "256K";
      Compress = "yes";
    };
  };

  zramSwap = {
    algorithm = "lz4";
    memoryPercent = 75;
  };

  nix.settings = {
    max-jobs = 1;
    cores = 2;
  };

  # ---- flags dos módulos NixOS (x200) ----
  my.hardware.laptop = true;
  my.hardware.inputLeap = true;
  my.inputLeap.role = "client";
  my.hardware.keyboard = true;
  my.hardware.x11dwm = true;
  my.hardware.hidraw = true;
  my.desktop.thunar = true;
  my.desktop.zoteroCompat = true;
  my.dev.flatpak = true;
  my.audio.enable = true;
  my.workstation.enableZed = false;
  my.pim.rcloneCacheMaxSize = "10G";

  # ---- flags do Home Manager (x200) ----
  my.desktop.dwm = true;
  my.desktop.gtk = true;
  my.desktop.redshift = true;
  my.desktop.tray = true;
  my.desktop.xdgDesktop = true;
  my.desktop.zathura = true;
  my.desktop.autolock = false;

  home-manager.users.${config.my.user.name} = {
    programs.firefox.profiles.default-profile.settings = {
      "gfx.webrender.all" = false;
      "gfx.webrender.software" = true;
      "gfx.canvas.accelerated" = false;
      "gfx.canvas.accelerated.cache-size" = 64;
      "media.hardware-video-decoding.enabled" = false;
      "media.ffmpeg.vaapi.enabled" = false;
      "dom.ipc.processCount" = 2;
      "media.memory_cache_max_size" = 32768;
    };
  };
}
