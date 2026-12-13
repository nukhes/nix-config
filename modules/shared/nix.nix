{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my = {
    permittedInsecurePackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Composable list of exact insecure package names (name-version).";
    };

    permittedInsecureNames = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Composable list of unversioned insecure package names.";
    };
  };

  config = {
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
  };
}
