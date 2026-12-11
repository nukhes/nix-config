{ config, ... }:

{
  my.permittedInsecureNames = [ "broadcom-sta" ];

  boot = {
    extraModulePackages = [ config.boot.kernelPackages.broadcom_sta ];
    blacklistedKernelModules = [
      "b43"
      "bcma"
      "ssb"
      "brcmsmac"
    ];
    kernelModules = [ "wl" ];
    extraModprobeConfig = ''
      options wl use_msi=0
    '';
  };
}
