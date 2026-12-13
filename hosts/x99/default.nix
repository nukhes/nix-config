{ config, ... }:

{
  imports = [
    ./hardware.nix
    ./kernel.nix
    ./display.nix
    ./vfio

    ../../modules/nixos/desktop/keyboard.nix
    ../../modules/nixos/desktop/artcraft.nix
    ../../modules/nixos/desktop/gaming.nix
    ../../modules/nixos/desktop/sunshine.nix
    ../../modules/nixos/desktop/tigervnc.nix

    ../../modules/nixos/hardware/input-leap.nix
    ../../modules/nixos/hardware/nvidia-maxwell.nix
    ../../modules/nixos/hardware/ollama.nix
    ../../modules/nixos/hardware/rgb.nix
    ../../modules/nixos/hardware/virtualization.nix
  ];

  my.inputLeap.role = "server";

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

  zramSwap.memoryPercent = 50;

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16384;
      priority = 10;
    }
  ];

  home-manager.users.${config.my.user.name} = {
    my.workstation.enableQgis = true;
    my.pim.rcloneCacheMaxSize = "50G";
  };
}
