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

  environment.systemPackages = with pkgs; [
    distrobox
    quickemu
    quickgui
    gnome-boxes
    dnsmasq
    phodav
  ];
}
