{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) locale user;
in
{
  config = {
    users = {
      users.${user.name} = {
        isNormalUser = true;
        inherit (user) group;
        shell = pkgs.zsh;
        extraGroups = [
          "networkmanager"
          "wheel"
          "video"
          "audio"
        ];
        openssh.authorizedKeys.keys = user.sshKeys;
      };
      groups.${user.group} = { };
    };

    boot = {
      consoleLogLevel = lib.mkDefault 3;
      kernelParams = [
        "quiet"
        "loglevel=3"
        "rd.systemd.show_status=false"
        "rd.udev.log_level=3"
        "udev.log_priority=3"
      ];
    };

    age.identityPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

    systemd.tmpfiles.rules = [
      "d '/mnt/rclone' 0750 ${user.name} ${user.group} - -"
    ];

    networking.networkmanager.enable = lib.mkDefault true;
    hardware.enableRedistributableFirmware = lib.mkDefault true;

    zramSwap = {
      enable = lib.mkDefault true;
      priority = lib.mkDefault 100;
      algorithm = lib.mkDefault "zstd";
    };

    services = {
      openssh.enable = true;
      fstrim.enable = true;
      pcscd.enable = true;
      usbmuxd.enable = true;
      gnome.gnome-keyring.enable = true;
      earlyoom = {
        enable = true;
        freeMemThreshold = 5;
        freeSwapThreshold = 5;
      };
    };

    programs = {
      zsh = {
        enable = true;
        enableGlobalCompInit = false;
      };
      nix-ld.enable = true;
      appimage = {
        enable = true;
        binfmt = true;
      };
    };

    environment = {
      sessionVariables.ZDOTDIR = "$HOME/.config/zsh";
      systemPackages = [ pkgs.usbutils ];
    };

    time.timeZone = locale.timeZone;
    i18n = {
      inherit (locale) defaultLocale;
      extraLocaleSettings = lib.genAttrs [
        "LC_ADDRESS"
        "LC_IDENTIFICATION"
        "LC_MEASUREMENT"
        "LC_MONETARY"
        "LC_NAME"
        "LC_NUMERIC"
        "LC_PAPER"
        "LC_TELEPHONE"
        "LC_TIME"
      ] (_: locale.extraLocale);
    };

    system.stateVersion = lib.mkDefault "26.05";
  };
}
