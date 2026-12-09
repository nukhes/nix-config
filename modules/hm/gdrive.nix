_:

{
  hm.modules.common =
    {
      config,
      lib,
      pkgs,
      ...
    }:

    let
      inherit (config.home) homeDirectory;
      inherit (pkgs.stdenv.hostPlatform) isLinux;

      remotes = [
        "p052"
        "p322814"
      ];

      mkMountService =
        remote:
        let
          mountPoint = "${homeDirectory}/var/gdrive/${remote}";
        in
        {
          Unit = {
            Description = "Mount Google Drive (${remote})";
            After = [
              "network-online.target"
              "agenix.service"
            ];
            Wants = [ "network-online.target" ];
            Before = [ "sleep.target" ];
          };

          Service = {
            Type = "simple";
            ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${mountPoint}";
            ExecStart = lib.concatStringsSep " " [
              "${pkgs.rclone}/bin/rclone mount ${remote}: ${mountPoint}"
              "--vfs-cache-mode writes"
              "--vfs-cache-max-age 24h"
              "--vfs-cache-max-size 50G"
              "--vfs-read-chunk-size 32M"
              "--vfs-read-chunk-size-limit 1G"
              "--dir-cache-time 72h"
              "--buffer-size 8M"
              "--timeout 5m"
              "--contimeout 30s"
              "--low-level-retries 10"
              "--no-modtime"
              "--allow-non-empty"
            ];
            ExecStop = "-/run/wrappers/bin/fusermount3 -uz ${mountPoint}";
            Restart = "on-failure";
            RestartSec = "10s";
          };

          Install.WantedBy = [ "default.target" ];
        };
    in
    {
      home.packages = [ pkgs.rclone ];

      systemd.user.services = lib.mkIf isLinux (
        builtins.listToAttrs (
          map (remote: {
            name = "rclone-mount-${remote}";
            value = mkMountService remote;
          }) remotes
        )
      );

      age.secrets.rclone = {
        file = ../../secrets/google/common/rclone.age;
        path = "${config.xdg.configHome}/rclone/rclone.conf";
        mode = "0600";
      };
    };
}
