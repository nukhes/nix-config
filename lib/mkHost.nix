{ inputs }:

let
  inherit (inputs.nixpkgs) lib;

  # Caminhos-raiz expostos a todos os módulos via specialArgs, evitando
  # imports relativos profundos (../../../...) para arquivos de fonte
  # (readFile/import/secrets). Não use para `callPackage` de derivações com
  # `fileset.toSource { root = ../... }` — prefira caminhos relativos ao
  # arquivo chamador nesses casos.
  binPath = ../bin;
  configPath = ../config;
  secretsPath = ../secrets;
  libPath = ./.;

  nixosCommonModules = [
    inputs.agenix.nixosModules.default
    inputs.stylix.nixosModules.stylix
    inputs.nix-flatpak.nixosModules.nix-flatpak
    inputs.home-manager.nixosModules.home-manager

    ../modules/nixos/core/base.nix
    ../modules/nixos/core/nix.nix
    ../modules/nixos/core/user.nix
    ../modules/nixos/core/tailscale.nix
    ../modules/nixos/core/audio.nix
    ../modules/nixos/core/bluetooth.nix
    ../modules/nixos/core/stylix.nix

    ../modules/nixos/desktop/x11-dwm.nix
    ../modules/nixos/desktop/thunar.nix
    ../modules/nixos/desktop/flatpak.nix
    ../modules/nixos/desktop/syncthing.nix
    ../modules/nixos/desktop/zotero-compat.nix

    ../modules/nixos/hardware/hidraw.nix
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
      modules = [
        ../modules/shared/identity.nix
        ../modules/shared/nix.nix
        (
          { config, ... }:
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "hm-bak";
              extraSpecialArgs = commonSpecialArgs;
              users.${config.my.user.name}.imports = [
                ../modules/shared/identity.nix
                {
                  my = {
                    user = lib.mkDefault config.my.user;
                    locale = lib.mkDefault config.my.locale;
                    network = lib.mkDefault config.my.network;
                  };
                }
              ]
              ++ extraHmModules
              ++ hmModules;
            };
          }
        )
      ]
      ++ baseModules
      ++ modules;
    };
in
{
  mkNixosHost = mkSystem {
    builder = lib.nixosSystem;
    defaultSystem = "x86_64-linux";
    baseModules = nixosCommonModules;
    extraHmModules = [ inputs.agenix.homeManagerModules.default ];
  };

  mkDarwinHost = mkSystem {
    builder = inputs.nix-darwin.lib.darwinSystem;
    defaultSystem = "aarch64-darwin";
    baseModules = [ inputs.home-manager.darwinModules.home-manager ];
  };
}
