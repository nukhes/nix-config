{ config, pkgs, ... }:

let
  userName = "pedro";
in
{
  my.user = {
    name = userName;
    group = "staff";
  };

  time.timeZone = config.my.locale.timeZone;

  fonts.packages = [ pkgs.nerd-fonts.${config.my.font.nerdFont} ];

  system = {
    primaryUser = userName;
    stateVersion = 5;
    defaults = {
      dock.autohide = true;
      finder.AppleShowAllExtensions = true;
    };
  };

  networking = {
    hostName = "darwin";
    computerName = "darwin";
  };

  users.users.${userName}.home = "/Users/${userName}";

  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = true;
      cleanup = "uninstall";
    };
    casks = [
      "spotify"
      "discord"
    ];
  };
}
