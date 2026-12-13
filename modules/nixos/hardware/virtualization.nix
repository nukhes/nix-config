{ config, pkgs, ... }:

{
  virtualisation = {
    virtualbox.host.enable = true;
    docker.enable = true;
    libvirtd = {
      enable = true;
      qemu.swtpm.enable = true;
    };
    spiceUSBRedirection.enable = true;
  };

  users.users.${config.my.user.name}.extraGroups = [
    "docker"
    "libvirtd"
    "kvm"
    "vboxusers"
  ];

  environment.systemPackages = [
    pkgs.distrobox
    pkgs.quickemu
    pkgs.quickgui
    pkgs.gnome-boxes
    pkgs.dnsmasq
    pkgs.phodav
  ];
}
