_:
let
  secrets = ../../secrets;
in
{
  nixos.modules.common = { pkgs, config, ... }: {
    age.secrets.tailscale-authkey = {
      file = "${secrets}/tailscale/nukhes/key.age";
      owner = "root";
      group = "root";
    };

    services = {
      udev.packages = [
        (pkgs.writeTextFile {
          name = "70-attack-shark-v3.rules";
          text = ''
            SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1d57", ATTRS{idProduct}=="fa60", MODE="0660", TAG+="uaccess"
            SUBSYSTEM=="usb", ATTRS{idVendor}=="1d57", ATTRS{idProduct}=="fa60", MODE="0660", TAG+="uaccess"
          '';
          destination = "/etc/udev/rules.d/70-attack-shark-v3.rules";
        })
      ];

      pcscd.enable = true;
      openssh.enable = true;
      fstrim.enable = true;
      udisks2.enable = true;
      gvfs.enable = true;
      tumbler.enable = true;
      displayManager.ly = {
        enable = true;
        settings = {
          xauthority_path = "/run/user/$USER_ID/Xauthority";
        };
      };
      speechd.enable = false;
      tailscale = {
        enable = true;
        authKeyFile = config.age.secrets.tailscale-authkey.path;
      };
      usbmuxd.enable = true;
      pipewire = {
        enable = true;
        alsa = {
          enable = true;
          support32Bit = true;
        };
        pulse.enable = true;
        wireplumber.enable = true;
      };
      xserver = {
        enable = true;
        autoRepeatDelay = 200;
        autoRepeatInterval = 35;
        xkb = {
          layout = "us";
          variant = "intl";
        };
      };
      earlyoom = {
        enable = true;
        freeMemThreshold = 5;
        freeSwapThreshold = 5;
      };
    };

    programs.zsh = {
      enable = true;
      enableGlobalCompInit = false;
    };

    environment.sessionVariables = {
      ZDOTDIR = "$HOME/.config/zsh";
      GNUPGHOME = "$HOME/.local/share/gnupg";
    };

    systemd.user.services.polkit-gnome-authentication-agent-1 = {
      description = "Polkit GNOME Authentication Agent";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
        Restart = "on-failure";
        RestartSec = 1;
        TimeoutStopSec = 10;
      };
    };

    security.pam.loginLimits = [
      {
        domain = "*";
        type = "soft";
        item = "nofile";
        value = "524288";
      }
      {
        domain = "*";
        type = "hard";
        item = "nofile";
        value = "1048576";
      }
    ];

    time.timeZone = "America/Sao_Paulo";
    i18n = {
      defaultLocale = "en_US.UTF-8";
      extraLocaleSettings = {
        LC_ADDRESS = "pt_BR.UTF-8";
        LC_IDENTIFICATION = "pt_BR.UTF-8";
        LC_MEASUREMENT = "pt_BR.UTF-8";
        LC_MONETARY = "pt_BR.UTF-8";
        LC_NAME = "pt_BR.UTF-8";
        LC_NUMERIC = "pt_BR.UTF-8";
        LC_PAPER = "pt_BR.UTF-8";
        LC_TELEPHONE = "pt_BR.UTF-8";
        LC_TIME = "pt_BR.UTF-8";
      };
    };
  };
}
