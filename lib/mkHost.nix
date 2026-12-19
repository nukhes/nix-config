{ inputs }:

let
  inherit (inputs.nixpkgs) lib;

  # root paths exposed to modules via specialArgs
  binPath = ../bin;
  configPath = ../config;
  secretsPath = ../secrets;
  libPath = ./.;

  # shared nix settings for nixos, nix-darwin, and nix-on-droid
  extraSubstituters = [ "https://nix-community.cachix.org" ];
  extraTrustedPublicKeys = [
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];
  experimentalFeatures = [
    "nix-command"
    "flakes"
  ];
  baseNixpkgsConfig = {
    allowUnfree = true;
  };

  # common modules for nixos and darwin
  commonModules = [
    ../modules/nixos/shared.nix

    # nixpkgs and nix settings for nixos and darwin only (not home manager)
    (
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        nixpkgs.config = baseNixpkgsConfig // {
          allowInsecurePredicate =
            pkg:
            let
              name = lib.getName pkg;
              version = lib.getVersion pkg;
              fullName = if version == "" then name else "${name}-${version}";
            in
            builtins.elem name config.my.permittedInsecureNames
            || builtins.elem fullName config.my.permittedInsecurePackages;
        };

        nix.settings = {
          extra-substituters = extraSubstituters;
          extra-trusted-public-keys = extraTrustedPublicKeys;
          allow-import-from-derivation = false;
          use-xdg-base-directories = true;
          auto-optimise-store = lib.mkIf pkgs.stdenv.hostPlatform.isLinux true;
          trusted-users = [
            "root"
            config.my.user.name
          ];
          experimental-features = experimentalFeatures;
        };
      }
    )
  ];

  # nixos-only modules
  nixosExtraModules = [
    inputs.agenix.nixosModules.default
    inputs.stylix.nixosModules.stylix
    inputs.nix-flatpak.nixosModules.nix-flatpak
    inputs.home-manager.nixosModules.home-manager

    ../modules/nixos/base.nix
    ../modules/nixos/hardware.nix
    ../modules/nixos/audio.nix
    ../modules/nixos/bluetooth.nix
    ../modules/nixos/networking.nix
    ../modules/nixos/desktop.nix
    ../modules/nixos/suckless.nix
    ../modules/nixos/dev.nix
    ../modules/nixos/stylix.nix
  ];

  commonSpecialArgs = {
    inherit
      inputs
      binPath
      configPath
      secretsPath
      libPath
      ;
  };

  # shared home manager user config for nixos, darwin, and nix-on-droid
  mkHmUserConfig =
    {
      config,
      extraHmModules,
      hmModules,
    }:
    {
      imports = [
        ../modules/nixos/shared.nix
        {
          my = {
            platform = lib.mkDefault config.my.platform;
            font = lib.mkDefault config.my.font;
            user = lib.mkDefault config.my.user;
            locale = lib.mkDefault config.my.locale;
            network = lib.mkDefault config.my.network;
            desktop = lib.mkDefault (
              lib.filterAttrs (
                n: _:
                builtins.elem n [
                  "enable"
                  "dwm"
                  "picom"
                  "gtk"
                  "redshift"
                  "tray"
                  "xdgDesktop"
                  "zathura"
                  "autolock"
                ]
              ) config.my.desktop
            );
            pim = lib.mkDefault config.my.pim;
            workstation = lib.mkDefault config.my.workstation;
          };
        }
      ]
      ++ extraHmModules
      ++ hmModules;
      home.stateVersion = "26.05";
    };

  mkSystem =
    {
      builder,
      platform,
      defaultSystem,
      baseModules,
      extraHmModules ? [ ],
    }:
    {
      system ? defaultSystem,
      modules ? [ ],
      hmModules ? [ ],
    }:
    builder {
      inherit system;
      specialArgs = commonSpecialArgs;
      modules =
        commonModules
        ++ baseModules
        ++ [ { my.platform = platform; } ]
        ++ modules
        ++ [
          (
            { config, ... }:
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "hm-bak";
                extraSpecialArgs = commonSpecialArgs;
                users.${config.my.user.name} = mkHmUserConfig {
                  inherit config extraHmModules hmModules;
                };
              };
            }
          )
        ];
    };
in
{
  mkNixosHost = mkSystem {
    builder = lib.nixosSystem;
    platform = "nixos";
    defaultSystem = "x86_64-linux";
    baseModules = nixosExtraModules;
    extraHmModules = [ inputs.agenix.homeManagerModules.default ];
  };

  mkDarwinHost = mkSystem {
    builder = inputs.nix-darwin.lib.darwinSystem;
    platform = "darwin";
    defaultSystem = "aarch64-darwin";
    baseModules = [ inputs.home-manager.darwinModules.home-manager ];
    extraHmModules = [ inputs.agenix.homeManagerModules.default ];
  };

  mkDroidHost =
    {
      system ? "aarch64-linux",
      modules ? [ ],
      hmModules ? [ ],
    }:
    inputs.nix-on-droid.lib.nixOnDroidConfiguration {
      pkgs = import inputs.nixpkgs {
        inherit system;
        config = baseNixpkgsConfig;
        overlays = [ inputs.nix-on-droid.overlays.default ];
      };
      extraSpecialArgs = commonSpecialArgs;
      home-manager-path = inputs.home-manager.outPath;
      modules = [
        ../modules/nixos/shared.nix
        (
          { config, ... }:
          {
            my.platform = "droid";

            # nix-on-droid needs ifd in modules/user.nix to detect uid and gid
            nix = {
              substituters = extraSubstituters;
              trustedPublicKeys = extraTrustedPublicKeys;
              extraOptions = ''
                experimental-features = ${lib.concatStringsSep " " experimentalFeatures}
                use-xdg-base-directories = true
              '';
            };

            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "hm-bak";
              extraSpecialArgs = commonSpecialArgs;
              config = mkHmUserConfig {
                inherit config hmModules;
                extraHmModules = [ inputs.agenix.homeManagerModules.default ];
              };
            };
          }
        )
      ]
      ++ modules;
    };
}
