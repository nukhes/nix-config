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
        tab-s10-lite.syncthingId = "DFYNYPB-2AYM7ZA-PWVE3MQ-WR7AZDR-ZQB4OYE-L4WORQJ-VV3ZCLZ-L6KU3Q6";
        SM-A576B.syncthingId = "ELI2YQV-5JKNJPV-DHLGZKG-WIY7KO6-2Y5OGHC-4QS7T5V-YUXXQTD-LPCZ7QO";
      };
      description = "Known hosts/devices (Tailscale IPs and Syncthing IDs).";
    };
  };
}
