{ lib, ... }:

{
  options.my = {
    user = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "user";
        description = "Primary user account name.";
      };

      group = lib.mkOption {
        type = lib.types.str;
        default = "user";
        description = "Primary user group name.";
      };

      fullName = lib.mkOption {
        type = lib.types.str;
        default = "Pedro Henrique";
        description = "User full name (used by Git, etc.).";
      };

      handle = lib.mkOption {
        type = lib.types.str;
        default = "nukhes";
        description = "Primary online handle.";
      };

      email = lib.mkOption {
        type = lib.types.str;
        default = "nukhes@protonmail.com";
        description = "Primary personal email.";
      };

      gitEmail = lib.mkOption {
        type = lib.types.str;
        default = "79018158+nukhes@users.noreply.github.com";
        description = "Email used for Git commits.";
      };

      academicEmail = lib.mkOption {
        type = lib.types.str;
        default = "p322814@dac.unicamp.br";
        description = "Academic email (calendar/sync).";
      };

      sshKeys = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFow+cxbnFZR24093m8AhvL3ZZks5Wnzvm1/ftbq64aM nukhes@protonmail.com"
        ];
        description = "SSH public keys authorized for the primary user.";
      };

      configDirName = lib.mkOption {
        type = lib.types.str;
        default = "src/nix-config";
        description = "Path to nix-config relative to $HOME.";
      };

      notesRepo = lib.mkOption {
        type = lib.types.str;
        default = "git@github.com:nukhes/notes.git";
        description = "Git repository URL for notes/vault.";
      };
    };

    locale = {
      timeZone = lib.mkOption {
        type = lib.types.str;
        default = "America/Sao_Paulo";
        description = "System timezone.";
      };

      defaultLocale = lib.mkOption {
        type = lib.types.str;
        default = "en_US.UTF-8";
        description = "Primary UI locale.";
      };

      extraLocale = lib.mkOption {
        type = lib.types.str;
        default = "pt_BR.UTF-8";
        description = "Regional formatting locale (time, currency, numeric, etc.).";
      };

      weatherLocation = lib.mkOption {
        type = lib.types.str;
        default = "Barao_Geraldo";
        description = "Location slug for wttr.in.";
      };

      latitude = lib.mkOption {
        type = lib.types.str;
        default = "-22.90";
        description = "Latitude for Redshift.";
      };

      longitude = lib.mkOption {
        type = lib.types.str;
        default = "-47.06";
        description = "Longitude for Redshift.";
      };
    };

    network = {
      hosts = lib.mkOption {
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
            syncthingId = "6XKO7MN-7XE4EDE-BVNJZO4-JGN4TJG-CCLSEBJ-3JNVY2B-PD3ZX6B-MTTQCAC";
          };
          x200 = {
            tailscaleIp = "100.121.63.42";
            syncthingId = "VEAB4XA-YDBDHEL-QPG2YBJ-2V63DVX-HJXYGQ4-JPLUWG6-7JSFMLF-SWKCPA5";
          };
          hackbook = {
            tailscaleIp = "hackbook";
            syncthingId = "5MBTINO-KGSNPN4-RHH4CSA-7VNAOLF-RIIEYEF-5L3OFGP-AYBJVDF-EYNG2QX";
          };
          tab-s10-lite = {
            syncthingId = "DFYNYPB-2AYM7ZA-PWVE3MQ-WR7AZDR-ZQB4OYE-L4WORQJ-VV3ZCLZ-L6KU3Q6";
          };
          SM-A576B = {
            syncthingId = "ELI2YQV-5JKNJPV-DHLGZKG-WIY7KO6-2Y5OGHC-4QS7T5V-YUXXQTD-LPCZ7QO";
          };
        };
        description = "Known hosts/devices (Tailscale IPs and Syncthing IDs).";
      };
    };
  };
}
