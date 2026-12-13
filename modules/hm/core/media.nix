{ config, pkgs, ... }:

{
  home = {
    packages = [
      pkgs.sox
      pkgs.mpv
      pkgs.ani-cli
      pkgs.spotify-player
    ];

    shellAliases = {
      splay = "spotify_player --cache-folder ${config.xdg.cacheHome}/spotify-player";
      snext = "spotify_player playback next";
      sprev = "spotify_player playback previous";
      spause = "spotify_player playback play-pause";
    };
  };

  services.playerctld.enable = pkgs.stdenv.hostPlatform.isLinux;
}
