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
      mkHost = import ./lib/mkHost.nix { inherit inputs; };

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

      hmDesktop = [
        ./modules/hm/desktop/dwm.nix
        ./modules/hm/desktop/firefox.nix
        ./modules/hm/desktop/chrome.nix
        ./modules/hm/desktop/zathura.nix
        ./modules/hm/desktop/tray.nix
        ./modules/hm/desktop/xdg-desktop.nix
        ./modules/hm/desktop/redshift.nix
        ./modules/hm/desktop/gtk.nix
      ];

      hmLinuxApps = [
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
        x99 = mkHost.mkNixosHost {
          modules = [ ./hosts/x99 ];
          hmModules =
            hmCore
            ++ hmDesktop
            ++ hmLinuxApps
            ++ [
              ./modules/hm/desktop/picom.nix
              ./modules/hm/apps/gaming.nix
              ./modules/hm/apps/llm.nix
              {
                my.workstation.enableQgis = true;
                my.pim.rcloneCacheMaxSize = "50G";
              }
            ];
        };

        hackbook = mkHost.mkNixosHost {
          modules = [
            inputs.nixos-hardware.nixosModules.apple-macbook-air-6
            ./hosts/hackbook
          ];
          hmModules =
            hmCore
            ++ hmDesktop
            ++ hmLinuxApps
            ++ [
              ./modules/hm/desktop/picom.nix
              ./modules/hm/apps/tigervnc-client.nix
            ];
        };

        x200 = mkHost.mkNixosHost {
          modules = [ ./hosts/x200 ];
          hmModules =
            hmCore
            ++ hmDesktop
            ++ hmLinuxApps
            ++ [
              ./modules/hm/apps/tigervnc-client.nix
              {
                my.workstation.enableZed = false;
                my.pim.rcloneCacheMaxSize = "10G";
                programs.firefox.profiles.default-profile.settings = {
                  "gfx.webrender.all" = false;
                  "gfx.webrender.software" = true;
                  "gfx.canvas.accelerated" = false;
                  "gfx.canvas.accelerated.cache-size" = 64;
                  "media.hardware-video-decoding.enabled" = false;
                  "media.ffmpeg.vaapi.enabled" = false;
                  "dom.ipc.processCount" = 2;
                  "media.memory_cache_max_size" = 32768;
                };
              }
            ];
        };
      };

      darwinConfigurations.darwin = mkHost.mkDarwinHost {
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
