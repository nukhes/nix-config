_:

{
  nixos.modules.x99 = { pkgs, ... }: {
    boot = {
      loader = {
        systemd-boot.enable = true;
        efi.canTouchEfiVariables = true;
      };

      kernelPackages = pkgs.linuxPackages_xanmod_stable;

      kernelModules = [
        "coretemp"
        "nct6775"
      ];

      blacklistedKernelModules = [
        "firewire-core"
        "mei_me"
        "mei"
        "lpc_ich"
        "ieee1394"
        "sbp2"
      ];

      # Parâmetros genéricos do host. Os relativos a VFIO/KVM/anti-detecção
      # ficam em x99-vfio.nix.
      kernelParams = [
        "nowatchdog"
        "nmi_watchdog=0"
        "audit=0"
        "transparent_hugepage=always"
        # ─── Nota: mitigations=off já está otimizado. NÃO remover ──────
        # XanMod + mitigations=off dá ~5-15% de performance no ArcGIS.
        # Anti-Cheats NÃO verificam presença de mitigations (é hardware-side).
        "mitigations=off"
      ];

      kernel.sysctl = {
        "vm.max_map_count" = 2147483642;
        "fs.file-max" = 2097152;
      };
    };
  };
}
