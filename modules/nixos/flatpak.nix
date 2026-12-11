_:

{
  nixos.modules.common = { pkgs, ... }: {
    xdg.portal = {
      enable = true;
      config.common.default = "gtk";
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    };

    services.flatpak = {
      enable = true;
      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
      ];
      packages = [
        "com.google.EarthPro"
        "com.usebottles.bottles"
        "dev.vencord.Vesktop"
        "org.ppsspp.PPSSPP"
      ];
      update.auto = {
        enable = true;
        onCalendar = "weekly";
      };
      overrides = {
        "com.usebottles.bottles".Context.filesystems = [
          "xdg-data/applications:create"
          "xdg-data/games"
          "xdg-run/dri:ro"
          "~/.config:ro"
        ];
      };
    };
  };
}
