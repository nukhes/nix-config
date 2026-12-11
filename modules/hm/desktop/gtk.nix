_:

{
  gtk = {
    enable = true;
    gtk3.extraConfig = {
      gtk-decoration-layout = ":";
      gtk-dialogs-use-header = 0;
    };
    gtk4.extraConfig = {
      gtk-decoration-layout = ":";
    };
  };

  # Disable optional GTK3 CSD frames (e.g. dialogs) under tiling WMs.
  home.sessionVariables.GTK_CSD = "0";
}
