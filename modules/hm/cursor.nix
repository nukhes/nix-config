_:

{
  hm.modules.common =
    { lib, pkgs, ... }:

    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      home.pointerCursor = {
        enable = true;
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Ice";
        size = 24;
        x11.enable = true;
        gtk.enable = true;
        dotIcons.enable = false;
      };

      gtk.enable = true;
    };
}
