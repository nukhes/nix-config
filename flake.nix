{
  description = "Suckless multi-host NixOS & nix-darwin configuration";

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
  };

  outputs =
    inputs:
    let
      inherit (import ./lib/mkHost.nix { inherit inputs; }) mkNixosHost mkDarwinHost;

      hmCore = [
        ./modules/hm/core/base.nix
        ./modules/hm/core/zsh.nix
        ./modules/hm/core/git.nix
        ./modules/hm/core/neovim.nix
        ./modules/hm/core/zellij.nix
        ./modules/hm/core/yazi.nix
        ./modules/hm/core/rss.nix
        ./modules/hm/core/media.nix
        ./modules/hm/core/xdg-cli.nix
        ./modules/hm/core/gpg.nix
        ./modules/hm/core/scripts.nix
      ];

      hmNixos = hmCore ++ [
        ./modules/hm/desktop/dwm.nix
        ./modules/hm/desktop/firefox.nix
        ./modules/hm/desktop/chrome.nix
        ./modules/hm/desktop/zathura.nix
        ./modules/hm/desktop/tray.nix
        ./modules/hm/desktop/xdg-desktop.nix
        ./modules/hm/desktop/redshift.nix
        ./modules/hm/desktop/gtk.nix
        ./modules/hm/apps/academic.nix
        ./modules/hm/apps/notes.nix
        ./modules/hm/apps/workstation.nix
        ./modules/hm/apps/pim.nix
        ./modules/hm/apps/syncthing.nix
        ./modules/hm/apps/peripherals.nix
      ];
    in
    {
      nixosConfigurations = {
        x99 = mkNixosHost {
          modules = [ ./hosts/x99 ];
          hmModules = hmNixos ++ [
            ./modules/hm/desktop/picom.nix
            ./modules/hm/apps/gaming.nix
            ./modules/hm/apps/llm.nix
          ];
        };

        hackbook = mkNixosHost {
          modules = [ ./hosts/hackbook ];
          hmModules = hmNixos ++ [
            ./modules/hm/desktop/picom.nix
            ./modules/hm/apps/tigervnc-client.nix
          ];
        };

        x200 = mkNixosHost {
          modules = [ ./hosts/x200 ];
          hmModules = hmNixos ++ [ ./modules/hm/apps/tigervnc-client.nix ];
        };
      };

      darwinConfigurations.darwin = mkDarwinHost {
        modules = [ ./hosts/darwin ];
        hmModules = hmCore ++ [
          ./modules/hm/desktop/firefox.nix
          ./modules/hm/desktop/chrome.nix
          ./modules/hm/apps/notes.nix
          ./modules/hm/apps/workstation.nix
        ];
      };
    };
}
