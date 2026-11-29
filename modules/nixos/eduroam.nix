_:
let
  secrets = ../../secrets;
in
{
  nixos.modules.laptop = _: {
    age.secrets.eduroam = {
      file = "${secrets}/wifi/eduroam.age";
      path = "/etc/NetworkManager/system-connections/eduroam.nmconnection";
      mode = "0600";
      owner = "root";
      group = "root";
      symlink = false;
    };
  };
}
