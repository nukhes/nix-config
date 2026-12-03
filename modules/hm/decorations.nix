_:

{
  hm.modules.common =
    { lib, pkgs, ... }:

    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      # ":" sets empty left and right button slots ("" falls back to defaults).
      dconf.settings."org/gnome/desktop/wm/preferences" = {
        button-layout = ":";
      };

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

      # Disable optional GTK3 CSD frames (e.g. dialogs) without breaking apps
      # that embed toolbars inside an explicit HeaderBar.
      home.sessionVariables.GTK_CSD = "0";

      # dwm draws no server-side titlebar, so disabling Firefox CSD removes
      # window buttons, CSD borders, and tab-bar drag spacers cleanly.
      programs.firefox.profiles.default-profile.settings."browser.tabs.inTitlebar" = 0;

      programs.alacritty.settings.window.decorations = "None";
    };
}
