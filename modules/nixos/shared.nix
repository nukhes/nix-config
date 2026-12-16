{ lib, ... }:

let
  strOpt =
    default: description:
    lib.mkOption {
      type = lib.types.str;
      inherit default description;
    };
in
{
  options.my = {
    platform = lib.mkOption {
      type = lib.types.enum [
        "nixos"
        "darwin"
        "droid"
      ];
      default = "nixos";
      description = "Target host platform (set automatically by lib/mkHost.nix).";
    };

    font = {
      nerdFont = strOpt "blex-mono" "Attribute name under pkgs.nerd-fonts for the unified font package.";
      name = strOpt "BlexMono Nerd Font Mono" "Unified font family name (IBM Plex Mono Nerd Font) for UI, terminal, and editors.";
      size = lib.mkOption {
        type = lib.types.int;
        default = 10;
        description = "Base font size (pt) used across UI and terminal.";
      };
    };

    user = {
      name = strOpt "user" "Primary user account name.";
      group = strOpt "user" "Primary user group name.";
      fullName = strOpt "Pedro Henrique" "User full name (used by Git, etc.).";
      email = strOpt "nukhes@protonmail.com" "Primary personal email.";
      gitEmail = strOpt "79018158+nukhes@users.noreply.github.com" "Email used for Git commits.";
      academicEmail = strOpt "p322814@dac.unicamp.br" "Academic email (calendar/sync).";
      configDirName = strOpt "src/nix-config" "Path to nix-config relative to $HOME.";
      sshKeys = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFow+cxbnFZR24093m8AhvL3ZZks5Wnzvm1/ftbq64aM nukhes@protonmail.com"
        ];
        description = "SSH public keys authorized for the primary user.";
      };
    };

    locale = {
      timeZone = strOpt "America/Sao_Paulo" "System timezone.";
      defaultLocale = strOpt "en_US.UTF-8" "Primary UI locale.";
      extraLocale = strOpt "pt_BR.UTF-8" "Regional formatting locale (time, currency, numeric, etc.).";
      weatherLocation = strOpt "Barao_Geraldo" "Location slug for wttr.in.";
      latitude = strOpt "-22.90" "Latitude for Redshift.";
      longitude = strOpt "-47.06" "Longitude for Redshift.";
    };

    network.hosts = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            tailscaleIp = lib.mkOption {
              type = lib.types.str;
              default = "";
            };
            syncthingId = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
            };
          };
        }
      );
      default = {
        x99 = {
          tailscaleIp = "100.85.133.21";
          syncthingId = "6XKO7MN-7XE4EDE-BVNJZO4-JGN4TJG-CCLSEBJ-3JNVY2B-MTTQCAC";
        };
        x200 = {
          tailscaleIp = "100.121.63.42";
          syncthingId = "VEAB4XA-YDBDHEL-QPG2YBJ-2V63DVX-HJXYGQ4-JPLUWG6-7JSFMLF-SWKCPA5";
        };
        hackbook = {
          tailscaleIp = "hackbook";
          syncthingId = "5MBTINO-KGSNPN4-RHH4CSA-7VNAOLF-RIIEYEF-5L3OFGP-AYBJVDF-EYNG2QX";
        };
        tab-s10-lite.syncthingId = "DFYNYPB-2AYM7ZA-PWVE3MQ-WR7AZDR-ZQB4OYE-L4WORQJ-VV3ZCLZ-L6KU3Q6";
        SM-A576B.syncthingId = "ELI2YQV-5JKNJPV-DHLGZKG-WIY7KO6-2Y5OGHC-4QS7T5V-YUXXQTD-LPCZ7QO";
      };
      description = "Known hosts/devices (Tailscale IPs and Syncthing IDs).";
    };

    permittedInsecurePackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Composable list of exact insecure package names (name-version).";
    };

    permittedInsecureNames = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Composable list of unversioned insecure package names.";
    };

    desktop = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Ativa módulos de desktop Linux (dwm, picom, gtk, etc.).";
      };
      dwm = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa dwm, status bar, screenshot, lock-screen, find-files.";
      };
      picom = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa compositor picom.";
      };
      gtk = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ajusta GTK3/GTK4 para WM tiling (sem CSD).";
      };
      redshift = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa redshift (ajuste de temperatura de cor).";
      };
      tray = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa applets de bandeja (blueman, nm-applet, tailscale-systray).";
      };
      xdgDesktop = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa XDG user dirs, mime apps, session variables.";
      };
      zathura = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa zathura com config VimTeX/SyncTeX.";
      };
      autolock = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Ativa autolock da sessão gráfica (xautolock/slock).";
      };
    };

    pim = {
      rcloneRemotes = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "p052"
          "p322814"
        ];
        description = "rclone remotes to mount under /mnt/rclone/<remote>.";
      };
      rcloneCacheMaxSize = lib.mkOption {
        type = lib.types.str;
        default = "20G";
        description = "Maximum VFS cache size per rclone remote.";
      };
    };

    workstation = {
      enableZed = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install Zed editor (requires Vulkan on Linux; disable on legacy GPUs like X200).";
      };
      enableQgis = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Install QGIS with Python data science extras.";
      };
    };
  };
}
