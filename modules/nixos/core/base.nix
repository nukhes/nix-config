{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) locale;
in
{
  options.networking.wifi.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Whether this host has WiFi hardware support.";
  };

  config = {
    networking.networkmanager.enable = lib.mkDefault true;
    hardware.enableRedistributableFirmware = lib.mkDefault true;

    services = {
      openssh.enable = true;
      fstrim.enable = true;
      pcscd.enable = true;
      usbmuxd.enable = true;
      speechd.enable = false;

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
      sessionVariables = {
        ZDOTDIR = "$HOME/.config/zsh";
      };
      systemPackages = [ pkgs.usbutils ];
    };

    security.audit.enable = lib.mkDefault false;
    security.auditd.enable = lib.mkDefault false;

    time.timeZone = locale.timeZone;
    i18n = {
      inherit (locale) defaultLocale;
      extraLocaleSettings = {
        LC_ADDRESS = locale.extraLocale;
        LC_IDENTIFICATION = locale.extraLocale;
        LC_MEASUREMENT = locale.extraLocale;
        LC_MONETARY = locale.extraLocale;
        LC_NAME = locale.extraLocale;
        LC_NUMERIC = locale.extraLocale;
        LC_PAPER = locale.extraLocale;
        LC_TELEPHONE = locale.extraLocale;
        LC_TIME = locale.extraLocale;
      };
    };

    system.stateVersion = lib.mkDefault "26.05";
  };
}
