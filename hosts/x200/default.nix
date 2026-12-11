{ pkgs, ... }:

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

    ../../modules/nixos/hardware/hidraw.nix
    ../../modules/nixos/hardware/input-leap.nix
    ../../modules/nixos/hardware/syncthing.nix
    ../../modules/nixos/hardware/zotero-compat.nix
    ../../modules/nixos/hardware/gnome-keyring.nix
  ];

  my.inputLeap = {
    role = "client";
    serverHost = "x99";
  };

  networking = {
    hostName = "x200";
    networkmanager.wifi.powersave = true;
  };

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-vaapi-driver
      libvdpau-va-gl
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
          7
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
    enable = true;
    priority = 100;
    algorithm = "lz4";
    memoryPercent = 75;
  };

  nix.settings = {
    max-jobs = 1;
    cores = 2;
  };
}
