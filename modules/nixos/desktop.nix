_:

{
  nixos.modules.common = { pkgs, ... }: {
    programs = {
      nix-ld.enable = true;
      dconf.enable = true;
      appimage = {
        enable = true;
        binfmt = true;
      };
      thunar = {
        enable = true;
        plugins = with pkgs; [
          (thunar-archive-plugin.overrideAttrs (old: {
            postInstall = (old.postInstall or "") + ''
              ln -s ${pkgs.xarchiver}/libexec/thunar-archive-plugin/xarchiver.tap \
                $out/libexec/thunar-archive-plugin/xarchiver.tap
            '';
          }))
          thunar-volman
        ];
      };
    };

    # Pre-start Thunar daemon with the graphical session so org.freedesktop.FileManager1
    # is already warm for D-Bus ShowItems calls (e.g. Firefox "Open Containing Folder")
    # and terminates cleanly with the X session.
    # Uses systemd.user.units directly (not systemd.user.services) so NixOS does not
    # inject a minimal Environment="PATH=..." override that would shadow the user session PATH.
    systemd.user.units."thunar.service" = {
      overrideStrategy = "asDropin";
      wantedBy = [ "graphical-session.target" ];
      text = ''
        [Unit]
        After=graphical-session.target
        PartOf=graphical-session.target

        [Install]
        WantedBy=graphical-session.target
      '';
    };

    environment = {
      pathsToLink = [ "/share/icons" ];
      systemPackages = with pkgs; [
        xarchiver
        usbutils
        distrobox
        gparted
        pavucontrol
        libappindicator
        hicolor-icon-theme
        gnome-themes-extra
        polkit_gnome
        quickemu
        quickgui
      ];
    };
  };
}
