{
  description = "Suckless multi-host NixOS, nix-darwin & nix-on-droid configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak";

    artcraft = {
      url = "github:ipeglin/artcraft-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    uaitex = {
      url = "github:nukhes/uaitex-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    scidavis-nix = {
      url = "github:LyCecilion/scidavis-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-on-droid = {
      url = "github:nix-community/nix-on-droid";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    inputs:
    let
      inherit (import ./lib/mkHost.nix { inherit inputs; })
        mkNixosHost
        mkDarwinHost
        mkDroidHost
        ;

      hmCli = [
        ./modules/hm/base.nix
        ./modules/hm/cli-apps.nix
      ];
      hmLinux = hmCli ++ [
        ./modules/hm/desktop.nix
        ./modules/hm/browsers.nix
        ./modules/hm/apps.nix
      ];
      hmDarwin = hmCli ++ [
        ./modules/hm/browsers.nix
        ./modules/hm/apps.nix
      ];
    in
    {
      nixosConfigurations = {
        x99 = mkNixosHost {
          modules = [ ./hosts/x99 ];
          hmModules = hmLinux;
        };

        hackbook = mkNixosHost {
          modules = [ ./hosts/hackbook ];
          hmModules = hmLinux;
        };

        x200 = mkNixosHost {
          modules = [ ./hosts/x200 ];
          hmModules = hmLinux;
        };
      };

      darwinConfigurations.darwin = mkDarwinHost {
        modules = [ ./hosts/darwin ];
        hmModules = hmDarwin;
      };

      nixOnDroidConfigurations =
        let
          droid = mkDroidHost {
            modules = [ ./hosts/droid ];
            hmModules = hmCli;
          };
        in
        {
          default = droid;
          inherit droid;
        };
    };
}
