{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  inherit (config.home) homeDirectory;
  inherit (config.xdg) configHome dataHome;
  inherit (config.my) user locale;

  vdirSecret = ../../../secrets/google/common/vdirsyncer.age;
  rcloneSecret = ../../../secrets/google/common/rclone.age;
  bwSecret = ../../../secrets/bitwarden/secrets.age;

  hasVdirSecret = builtins.pathExists vdirSecret;
  hasRcloneSecret = builtins.pathExists rcloneSecret;
  hasBwSecret = builtins.pathExists bwSecret;

  # --- Khal / vdirsyncer ---
  vdirCfgDir = "${configHome}/vdirsyncer";
  vdirCfgFile = "${vdirCfgDir}/config";
  vdirTokenFile = "${vdirCfgDir}/google_token.json";
  calDir = "${dataHome}/ics";

  vdirInit = pkgs.writeShellApplication {
    name = "vdirsyncer-init";
    runtimeInputs = with pkgs; [
      coreutils
      vdirsyncer
    ];
    text = ''
      [ -f "${vdirCfgFile}" ] || { printf 'vdirsyncer config missing: %s\n' "${vdirCfgFile}" >&2; exit 1; }
      mkdir -p "${calDir}"
      if [ ! -f "${vdirTokenFile}" ]; then
        printf 'OAuth token missing at %s; run: vdirsyncer discover unicamp_sync\n' "${vdirTokenFile}" >&2
        exit 0
      fi
      yes | vdirsyncer discover unicamp_sync || true
      vdirsyncer sync
    '';
  };

  # --- rclone Google Drive mounts ---
  cfg = config.my.pim;
  mkMountService =
    remote:
    let
      mountPoint = "/mnt/rclone/${remote}";
    in
    {
      Unit = {
        Description = "Mount Rclone Remote (${remote})";
        After = [
          "network-online.target"
          "agenix.service"
        ];
        Wants = [ "network-online.target" ];
        ConditionPathExists = "${configHome}/rclone/rclone.conf";
      };
      Service = {
        Type = "simple";
        ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg mountPoint}";
        ExecStart = lib.concatStringsSep " " [
          "${pkgs.rclone}/bin/rclone mount ${remote}: ${lib.escapeShellArg mountPoint}"
          "--vfs-cache-mode writes"
          "--vfs-cache-max-age 24h"
          "--vfs-cache-max-size ${cfg.rcloneCacheMaxSize}"
          "--vfs-read-chunk-size 32M"
          "--vfs-read-chunk-size-limit 1G"
          "--dir-cache-time 72h"
          "--buffer-size 8M"
          "--timeout 5m"
          "--contimeout 30s"
          "--low-level-retries 10"
          "--no-modtime"
        ];
        ExecStop = "-/run/wrappers/bin/fusermount3 -uz ${lib.escapeShellArg mountPoint}";
        Restart = "on-failure";
        RestartSec = "10s";
      };
      Install.WantedBy = [ "default.target" ];
    };

  environment.shellAliases = {
    bkp-acervo = "rclone copy /mnt/kootion512/var/acervo p052_obscure:acervo --progress --transfers=4 --drive-chunk-size=64M";
  };

  # --- Bitwarden (rbw) ---
  bwSecretPath = config.age.secrets.bitwarden.path;
  rbwPinentry = pkgs.writeShellApplication {
    name = "pinentry-rbw";
    runtimeInputs = [ pkgs.yq-go ];
    text = ''
      printf 'OK Pleased to meet you\n'
      while IFS= read -r line; do
        case "$line" in
          GETPIN*)
            if pass="$(yq -r '.bitwarden_password' "${bwSecretPath}" 2>/dev/null)" && [ -n "$pass" ]; then
              printf 'D %s\nOK\n' "$pass"
            else
              printf 'ERR 83886179 failed to read password\n'
            fi
            ;;
          BYE*)
            printf 'OK closing connection\n'
            exit 0
            ;;
          *)
            printf 'OK\n'
            ;;
        esac
      done
    '';
  };
in
{
  options.my.pim = {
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

  config = lib.mkIf isLinux {
    home.packages = with pkgs; [
      khal
      vdirsyncer
      rclone
      dino
    ];

    # --- Khal ---
    xdg.configFile."khal/config".text = ''
      [calendars]

      [[unicamp]]
      path = ${calDir}/*
      type = discover

      [default]
      default_calendar = ${user.academicEmail}

      [locale]
      local_timezone = ${locale.timeZone}
      default_timezone = ${locale.timeZone}
      timeformat = %H:%M
      dateformat = %d/%m/%Y
      longdateformat = %d/%m/%Y
    '';

    home.activation.setupVdirsyncerDir = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
      run mkdir -p ${lib.escapeShellArg vdirCfgDir} ${lib.escapeShellArg calDir}
    '';

    services.vdirsyncer = lib.mkIf hasVdirSecret {
      enable = true;
      frequency = "*:0/30";
    };

    # --- Bitwarden ---
    programs.rbw = {
      enable = true;
      settings = {
        inherit (user) email;
        base_url = "https://vault.bitwarden.com";
        lock_timeout = 86400;
        pinentry = rbwPinentry;
      };
    };

    # --- Secrets (direct path literals) ---
    age.secrets =
      lib.optionalAttrs hasVdirSecret {
        vdirsyncer = {
          file = vdirSecret;
          path = vdirCfgFile;
          mode = "0600";
        };
      }
      // lib.optionalAttrs hasRcloneSecret {
        rclone = {
          file = rcloneSecret;
          path = "${configHome}/rclone/rclone.conf";
          mode = "0600";
        };
      }
      // lib.optionalAttrs hasBwSecret {
        bitwarden = {
          file = bwSecret;
          mode = "0600";
        };
      };

    # --- Systemd User Units ---
    systemd.user.services =
      lib.optionalAttrs hasVdirSecret {
        vdirsyncer-init = {
          Unit = {
            Description = "vdirsyncer initial discover and sync";
            After = [
              "agenix.service"
              "network-online.target"
            ];
            Wants = [ "network-online.target" ];
            ConditionPathExists = vdirCfgFile;
          };
          Service = {
            Type = "oneshot";
            ExecStart = lib.getExe vdirInit;
            RemainAfterExit = true;
          };
          Install.WantedBy = [ "default.target" ];
        };

        vdirsyncer = {
          Unit = {
            After = [ "vdirsyncer-init.service" ];
            Wants = [ "vdirsyncer-init.service" ];
          };
        };
      }
      // lib.optionalAttrs hasBwSecret {
        rbw-unlock = {
          Unit = {
            Description = "Unlock Bitwarden vault (rbw) via agenix";
            After = [ "agenix.service" ];
            ConditionPathExists = bwSecretPath;
          };
          Service = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${pkgs.rbw}/bin/rbw unlock";
          };
          Install.WantedBy = [ "default.target" ];
        };
      }
      // lib.optionalAttrs hasRcloneSecret (
        builtins.listToAttrs (
          map (remote: {
            name = "rclone-mount-${remote}";
            value = mkMountService remote;
          }) cfg.rcloneRemotes
        )
      );
  };
}
