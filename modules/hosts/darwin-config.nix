{ config, inputs, ... }:

{
  darwin.modules.common = _: {
    nixpkgs.config.allowUnfree = true;

    nix = {
      enable = true;
      settings.experimental-features = "nix-command flakes";
    };

    system = {
      primaryUser = "pedro";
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

    users.users.pedro = {
      name = "pedro";
      home = "/Users/pedro";
    };

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      users.pedro = {
        imports = [
          inputs.agenix.homeManagerModules.default
          config.hm.modules.common
        ];
        home = {
          username = "pedro";
          homeDirectory = "/Users/pedro";
          stateVersion = "26.05";
        };
      };
    };

    homebrew = {
      enable = true;
      onActivation = {
        autoUpdate = true;
        cleanup = "zap";
      };
      casks = [
        "spotify"
        "discord"
      ];
    };
  };
}
