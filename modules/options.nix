{ lib, ... }:

{
  options = {
    nixos.modules = {
      common = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      laptop = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      desktop = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      hackbook = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      x99 = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      x200 = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      gaming = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };
    };

    hm.modules = {
      common = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      gaming = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      x99 = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };

      x200 = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
      };
    };

    darwin.modules.common = lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
    };
  };
}
