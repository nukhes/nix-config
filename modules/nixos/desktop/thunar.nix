{ config, pkgs, ... }:

let
  userName = config.my.user.name;
in
{
  services = {
    udisks2.enable = true;
    gvfs.enable = true;
    tumbler.enable = true;
  };

  programs.thunar = {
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

  # Pre-start Thunar daemon with the graphical session so org.freedesktop.FileManager1
  # is warm for D-Bus ShowItems calls without overriding user session PATH.
  systemd.user.units."thunar.service" = {
    overrideStrategy = "asDropin";
    wantedBy = [ "graphical-session.target" ];
    text = ''
      [Unit]
      After=graphical-session.target
      PartOf=graphical-session.target
    '';
  };

  # Prevent dconf/GIO during boot HM activation (before XDG_RUNTIME_DIR) from
  # spawning gvfsd-fuse and leaving an orphaned FUSE mount at ~/.gvfs.
  systemd.services."home-manager-${userName}".environment = {
    GIO_USE_VFS = "local";
    GVFS_DISABLE_FUSE = "1";
  };

  environment.systemPackages = [ pkgs.xarchiver ];
}
