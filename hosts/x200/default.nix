{ config, pkgs, ... }:

{
  imports = [
    ./hardware.nix
    ./kernel.nix
    ../../modules/nixos/profiles/laptop.nix
    ../../modules/nixos/hardware/input-leap.nix
  ];

  my.inputLeap.role = "client";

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
    algorithm = "lz4";
    memoryPercent = 75;
  };

  nix.settings = {
    max-jobs = 1;
    cores = 2;
  };

  home-manager.users.${config.my.user.name} = {
    my.workstation.enableZed = false;
    my.pim.rcloneCacheMaxSize = "10G";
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
