{ inputs }:

let
  inherit (inputs.nixpkgs) lib;

  # Caminhos-raiz expostos a todos os módulos via specialArgs.
  binPath = ../bin;
  configPath = ../config;
  secretsPath = ../secrets;
  libPath = ./.;

  # Módulos comuns a NixOS e Darwin (declarações de opções my + nix settings).
  commonModules = [
    ../modules/nixos/shared.nix

    # nixpkgs.config + nix.settings (NixOS e nix-darwin têm essas opções;
    # o HM não recebe este módulo — só shared.nix vai para o HM via imports).
    (
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        nixpkgs.config = {
          allowUnfree = true;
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
          extra-substituters = [ "https://nix-community.cachix.org" ];
          extra-trusted-public-keys = [
            "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          ];
          allow-import-from-derivation = false;
          use-xdg-base-directories = true;
          auto-optimise-store = lib.mkIf pkgs.stdenv.hostPlatform.isLinux true;
          trusted-users = [
            "root"
            config.my.user.name
          ];
          experimental-features = [
            "nix-command"
            "flakes"
          ];
        };
      }
    )
  ];

  # Módulos específicos do NixOS (apenas mkNixosHost).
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

  mkSystem =
    {
      builder,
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
                users.${config.my.user.name} = {
                  imports = [
                    ../modules/nixos/shared.nix
                    {
                      my = {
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
              };
            }
          )
        ];
    };
in
{
  mkNixosHost = mkSystem {
    builder = lib.nixosSystem;
    defaultSystem = "x86_64-linux";
    baseModules = nixosExtraModules;
    extraHmModules = [ inputs.agenix.homeManagerModules.default ];
  };

  mkDarwinHost = mkSystem {
    builder = inputs.nix-darwin.lib.darwinSystem;
    defaultSystem = "aarch64-darwin";
    baseModules = [ inputs.home-manager.darwinModules.home-manager ];
    extraHmModules = [ inputs.agenix.homeManagerModules.default ];
  };
}
