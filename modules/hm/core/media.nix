{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
in
{
  home = {
    packages =
      with pkgs;
      [
        sox
        mpv
        ani-cli
        spotify-player
      ]
      ++ lib.optionals isLinux [ playerctl ];

    shellAliases = {
      splay = "spotify_player --cache-folder ${config.xdg.cacheHome}/spotify-player";
      snext = "spotify_player playback next";
      sprev = "spotify_player playback previous";
      spause = "spotify_player playback play-pause";
    };
  };

  services.playerctld.enable = isLinux;
}
