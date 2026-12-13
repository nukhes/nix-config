{ config, pkgs, ... }:

{
  home = {
    packages = with pkgs; [
      sox
      mpv
      ani-cli
      spotify-player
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
