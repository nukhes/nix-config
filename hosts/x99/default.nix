{
  config,
  pkgs,
  lib,
  ...
}:

let
  inherit (config.my) user;

  dpmsMouseGuard = pkgs.callPackage ../../pkgs/dpms-mouse-guard.nix { };

  displayHandler = pkgs.writeShellApplication {
    name = "display-handler";
    runtimeInputs = [
      pkgs.xrandr
      pkgs.xset
    ];
    text = ''
      case "''${SRANDRD_EVENT:-}" in
        connected)
          case "''${SRANDRD_EDID:-}" in
            E41E0161*)
              # gwd arzopa needs a cvt-rb modeline to avoid panel sync crash
              xrandr --newmode "1920x1080_rb" 138.50 1920 1968 2000 2080 1080 1083 1088 1111 +hsync -vsync 2>/dev/null || true
              xrandr --addmode "$SRANDRD_OUTPUT" "1920x1080_rb" 2>/dev/null || true
              xrandr --output "$SRANDRD_OUTPUT" --mode "1920x1080_rb"
              ;;
            *) xrandr --output "$SRANDRD_OUTPUT" --preferred ;;
          esac
          xset dpms force on 2>/dev/null || true
          ;;
        disconnected) xrandr --output "$SRANDRD_OUTPUT" --off 2>/dev/null || true ;;
      esac
    '';
  };

  dpmsWakeHandler = pkgs.writeShellApplication {
    name = "dpms-wake-handler";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.xrandr
      pkgs.xset
    ];
    text = ''
      xset dpms force on 2>/dev/null || true
      query="$(xrandr --query 2>/dev/null || true)"
      if printf '%s\n' "$query" | grep -q "^HDMI-0 connected"; then
        if printf '%s\n' "$query" | grep -qE "1920x1080(_rb)?[[:space:]].*\*"; then
          # force hdmi tmds clock re-sync so gwd arzopa recovers after long dpms sleep
          xrandr --newmode "1920x1080_rb" 138.50 1920 1968 2000 2080 1080 1083 1088 1111 +hsync -vsync 2>/dev/null || true
          xrandr --addmode HDMI-0 "1920x1080_rb" 2>/dev/null || true
          xrandr --output HDMI-0 --mode 1280x720 2>/dev/null || true
          sleep 0.3
          xrandr --output HDMI-0 --mode "1920x1080_rb" 2>/dev/null || true
        fi
      fi
    '';
  };

  mkGuiService = description: ExecStart: RestartSec: {
    inherit description;
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      inherit ExecStart RestartSec;
      Restart = "on-failure";
    };
  };
in
{
  imports = [ ./vfio.nix ];

  # filesystems
  fileSystems = {
    "/" = {
      device = "/dev/disk/by-uuid/08b7b247-64fa-4cb8-8413-08d584ac25f6";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/disk/by-uuid/58DD-F000";
      fsType = "vfat";
      options = [
        "fmask=0077"
        "dmask=0077"
      ];
    };
    "/mnt/kootion512" = {
      device = "/dev/disk/by-uuid/c4095e1b-f404-4007-bdf6-90b739f09d8e";
      fsType = "ext4";
      options = [ "nofail" ];
    };
    "/mnt/toshiba300" = {
      device = "/dev/disk/by-uuid/850f918f-0e1e-4a21-b0a3-da64a2728943";
      fsType = "ext4";
      options = [ "nofail" ];
    };
  };

  systemd.tmpfiles.rules = [
    "d '/mnt/kootion512' 0750 ${user.name} ${user.group} - -"
    "d '/mnt/toshiba300' 0750 ${user.name} ${user.group} - -"
  ];

  # boot and kernel
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    kernelPackages = pkgs.linuxPackages_xanmod_stable;
    initrd.availableKernelModules = [
      "xhci_pci"
      "ehci_pci"
      "ahci"
      "nvme"
      "usbhid"
      "usb_storage"
      "sd_mod"
    ];
    kernelModules = [
      "kvm-intel"
      "coretemp"
      "nct6775"
    ];
    blacklistedKernelModules = [
      "firewire-core"
      "mei_me"
      "mei"
      "lpc_ich"
      "sb_edac"
      "kvm_amd"
    ];
    consoleLogLevel = 3;
    kernelParams = [
      "nowatchdog"
      "nmi_watchdog=0"
      "audit=0"
      "transparent_hugepage=always"
      "mitigations=off"
      "quiet"
      "loglevel=3"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
    ];
    kernel.sysctl = {
      "vm.max_map_count" = 2147483642;
      "fs.file-max" = 2097152;
    };
  };

  # display
  services.xserver.displayManager.sessionCommands = ''
    ${pkgs.xset}/bin/xset s 600
    ${pkgs.xset}/bin/xset dpms 600 0 0
  '';

  systemd.user.services = {
    srandrd =
      mkGuiService "Simple RandR Daemon (Monitor Hotplug & Wake Handler)"
        "${pkgs.srandrd}/bin/srandrd -n -e ${lib.getExe displayHandler}"
        1;
    dpms-mouse-guard =
      mkGuiService "Disable pointer devices during DPMS screen sleep so only keyboard wakes monitor"
        "${lib.getExe dpmsMouseGuard} ${lib.getExe dpmsWakeHandler}"
        2;
  };

  # network and system
  networking = {
    hostName = "x99";
    networkmanager.insertNameservers = [
      "1.1.1.1"
      "8.8.8.8"
    ];
  };

  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  services.libinput = {
    enable = true;
    mouse.accelProfile = "flat";
    touchpad.accelProfile = "flat";
  };

  powerManagement.cpuFreqGovernor = "performance";

  boot.extraModprobeConfig = ''
    options snd_hda_intel power_save=0 power_save_controller=N
  '';

  hardware.cpu.intel.updateMicrocode = false;

  zramSwap.memoryPercent = 50;

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16384;
      priority = 10;
    }
  ];

  # nixos module flags
  my.hardware.hidraw = true;
  my.hardware.inputLeap = true;
  my.inputLeap.role = "server";
  my.hardware.nvidiaMaxwell = true;
  my.hardware.rgb = true;
  my.hardware.keyboard = true;
  my.hardware.x11dwm = true;
  my.audio.enable = true;
  my.bluetooth.enable = true;
  my.desktop.thunar = true;
  my.desktop.tigervnc = true;
  my.desktop.sunshine = true;
  my.dev.ollama = true;
  my.dev.gaming = true;
  my.dev.artcraft = true;
  my.dev.flatpak = true;
  my.desktop.virtualization = true;
  my.desktop.zoteroCompat = true;
  my.workstation.enableQgis = true;
  my.pim.rcloneCacheMaxSize = "50G";
  my.desktop.dwm = true;
  my.desktop.picom = true;
  my.desktop.gtk = true;
  my.desktop.redshift = true;
  my.desktop.tray = true;
  my.desktop.xdgDesktop = true;
  my.desktop.zathura = true;
  my.desktop.autolock = false;
}
