{
  config,
  pkgs,
  ...
}:

let
  inherit (config.my) user;
in
{
  users = {
    users.${user.name} = {
      isNormalUser = true;
      inherit (user) group;
      shell = pkgs.zsh;
      extraGroups = [
        "networkmanager"
        "wheel"
        "video"
        "audio"
      ];
      openssh.authorizedKeys.keys = user.sshKeys;
    };

    groups.${user.group} = { };
  };

  age.identityPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
}
