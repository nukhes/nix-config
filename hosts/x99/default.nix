_:

{
  imports = [
    ./hardware.nix
    ./kernel.nix
    ./display.nix
    ./vfio

    ../../modules/nixos/core/base.nix
    ../../modules/nixos/core/nix.nix
    ../../modules/nixos/core/user.nix
    ../../modules/nixos/core/tailscale.nix
    ../../modules/nixos/core/audio.nix
    ../../modules/nixos/core/bluetooth.nix
    ../../modules/nixos/core/stylix.nix
    ../../modules/nixos/core/gnome-keyring.nix

    ../../modules/nixos/desktop/x11-dwm.nix
    ../../modules/nixos/desktop/thunar.nix
    ../../modules/nixos/desktop/flatpak.nix
    ../../modules/nixos/desktop/portal.nix
    ../../modules/nixos/desktop/artcraft.nix
    ../../modules/nixos/desktop/gaming.nix
    ../../modules/nixos/desktop/sunshine.nix
    ../../modules/nixos/desktop/syncthing.nix
    ../../modules/nixos/desktop/tigervnc.nix
    ../../modules/nixos/desktop/zotero-compat.nix

    ../../modules/nixos/hardware/fan-pwm.nix
    ../../modules/nixos/hardware/hidraw.nix
    ../../modules/nixos/hardware/input-leap.nix
    ../../modules/nixos/hardware/nvidia-maxwell.nix
    ../../modules/nixos/hardware/ollama.nix
    ../../modules/nixos/hardware/rgb.nix
    ../../modules/nixos/hardware/virtualization.nix
  ];

  # 2-pin fan on SYSFAN3 (no tachometer): lock manual duty cycle to 50%.
  my.fanPwm.sysfan3 = {
    chip = "nct6779";
    channel = 3;
    percent = 50;
  };

  my.inputLeap = {
    role = "server";
    peerName = "x200";
    peerDirection = "up";
    oppositeDirection = "down";
  };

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

  # Prevent audio device power saving (fixes crackling/popping).
  boot.extraModprobeConfig = ''
    options snd_hda_intel power_save=0 power_save_controller=N
    options snd_usb_audio nrpacks=1
  '';

  hardware.cpu.intel.updateMicrocode = false;

  zramSwap = {
    enable = true;
    priority = 100;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16384;
      priority = 10;
    }
  ];
}
