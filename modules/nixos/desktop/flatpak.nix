_:

{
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
        "~/.config:ro"
      ];
    };
  };
}
