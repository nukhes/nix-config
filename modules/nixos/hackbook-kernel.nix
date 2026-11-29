_:

{
  nixos.modules.hackbook =
    {
      pkgs,
      lib,
      ...
    }:
    {
      boot = {
        loader = {
          systemd-boot.enable = true;
          efi.canTouchEfiVariables = true;
        };

        kernelPackages = lib.mkForce pkgs.linuxPackages_6_18;
        kernelModules = [ "msr" ];
        kernelParams = [
          "pci=noaer"
          "pcie_aspm=off"
          "acpi_osi=!Darwin"
          "mem_sleep_default=deep"
          "quiet"
          "loglevel=0"
          "rd.systemd.show_status=false"
          "rd.udev.log_level=0"
          "udev.log_priority=0"
          "vt.global_cursor_default=0"
        ];
        consoleLogLevel = 0;
        extraModprobeConfig = ''
          options wl use_msi=0
        '';
      };
    };
}
