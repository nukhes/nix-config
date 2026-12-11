{ config, pkgs, ... }:

let
  userName = config.my.user.name;
in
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

  users.users.${userName}.extraGroups = [
    "docker"
    "libvirtd"
    "kvm"
    "vboxusers"
  ];

  environment.systemPackages = with pkgs; [
    distrobox
    quickemu
    quickgui
    gnome-boxes
    dnsmasq
    phodav
  ];
}
