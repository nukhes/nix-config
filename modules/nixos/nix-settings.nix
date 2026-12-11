{ inputs, lib, ... }:

let
  secrets = ../../secrets;
  githubTokenSecret = "${secrets}/github/nukhes/nix-access-tokens.age";
  hasGithubTokenSecret = builtins.pathExists githubTokenSecret;
in
{
  nixos.modules.common =
    { config, ... }:
    {
      age.secrets.nix-access-tokens = lib.mkIf hasGithubTokenSecret {
        file = githubTokenSecret;
        owner = "root";
        group = "user";
        mode = "0440";
      };

      nixpkgs = {
        config.allowUnfree = true;
        overlays = [
          inputs.nur.overlays.default

          # Disable voice bullshit
          (_final: prev: {
            espeak-ng = prev.espeak-ng.override {
              mbrolaSupport = false;
            };
          })
        ];
      };

      nix = {
        extraOptions = lib.mkIf hasGithubTokenSecret ''
          !include ${config.age.secrets.nix-access-tokens.path}
        '';

        settings = {
          substituters = [
            "https://cache.nixos.org/"
            "https://nix-community.cachix.org"
          ];

          trusted-public-keys = [
            "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
            "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          ];

          fallback = false;
          allow-import-from-derivation = false;
          auto-optimise-store = true;
          use-xdg-base-directories = true;
          trusted-users = [
            "root"
            "user"
          ];

          experimental-features = [
            "nix-command"
            "flakes"
          ];
        };

        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 14d";
        };
      };
    };
}
