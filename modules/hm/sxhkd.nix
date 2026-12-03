_:

{
  hm.modules.common =
    {
      lib,
      pkgs,
      ...
    }:
    let
      wpctl = "${pkgs.wireplumber}/bin/wpctl";
      brightnessctl = "${pkgs.brightnessctl}/bin/brightnessctl";
      systemctl = "${pkgs.systemd}/bin/systemctl";
      refreshStatus = "${systemctl} --user kill -s USR1 dwm-status.service";

      # Strictly hardware/system keys — zero overlap with dwm keybindings.
      sxhkdrc = ''
        XF86AudioRaiseVolume
          ${wpctl} set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+ && ${refreshStatus}

        XF86AudioLowerVolume
          ${wpctl} set-volume @DEFAULT_AUDIO_SINK@ 10%- && ${refreshStatus}

        XF86AudioMute
          ${wpctl} set-mute @DEFAULT_AUDIO_SINK@ toggle && ${refreshStatus}

        XF86AudioMicMute
          ${wpctl} set-mute @DEFAULT_AUDIO_SOURCE@ toggle

        XF86MonBrightnessUp
          ${brightnessctl} set +5%

        XF86MonBrightnessDown
          ${brightnessctl} set 5%-

        Print
          screenshot
      '';
    in
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      home.packages = [ pkgs.sxhkd ];

      xdg.configFile."sxhkd/sxhkdrc".text = sxhkdrc;

      systemd.user.services.sxhkd = {
        Unit = {
          Description = "Simple X Hotkey Daemon (hardware keys only)";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          Environment = "SXHKD_SHELL=${pkgs.dash}/bin/dash";
          ExecStart = "${pkgs.sxhkd}/bin/sxhkd";
          ExecReload = "${pkgs.coreutils}/bin/kill -SIGUSR1 $MAINPID";
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install = {
          WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
