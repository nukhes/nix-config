{ inputs }:

let
  inherit (inputs.nixpkgs) lib;

  mkHomeManagerSync = osConfig: {
    my = {
      user = lib.mkDefault osConfig.my.user;
      locale = lib.mkDefault osConfig.my.locale;
      network = lib.mkDefault osConfig.my.network;
    };
  };
in
{
  mkNixosHost =
    {
      system ? "x86_64-linux",
      modules ? [ ],
      hmModules ? [ ],
    }:
    lib.nixosSystem {
      inherit system;
      specialArgs = { inherit inputs; };
      modules = [
        ../modules/shared/identity.nix
        ../modules/shared/nix.nix
        inputs.agenix.nixosModules.default
        inputs.stylix.nixosModules.stylix
        inputs.nix-flatpak.nixosModules.nix-flatpak
        inputs.home-manager.nixosModules.home-manager
        (
          { config, ... }:
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "hm-bak";
              extraSpecialArgs = { inherit inputs; };
              users.${config.my.user.name} = {
                imports = [
                  ../modules/shared/identity.nix
                  (mkHomeManagerSync config)
                  inputs.agenix.homeManagerModules.default
                ]
                ++ hmModules;
              };
            };
          }
        )
      ]
      ++ modules;
    };

  mkDarwinHost =
    {
      system ? "aarch64-darwin",
      modules ? [ ],
      hmModules ? [ ],
    }:
    inputs.nix-darwin.lib.darwinSystem {
      inherit system;
      specialArgs = { inherit inputs; };
      modules = [
        ../modules/shared/identity.nix
        ../modules/shared/nix.nix
        inputs.home-manager.darwinModules.home-manager
        (
          { config, ... }:
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "hm-bak";
              extraSpecialArgs = { inherit inputs; };
              users.${config.my.user.name} = {
                imports = [
                  ../modules/shared/identity.nix
                  (mkHomeManagerSync config)
                ]
                ++ hmModules;
              };
            };
          }
        )
      ]
      ++ modules;
    };
}
