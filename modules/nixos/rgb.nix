_:

{
  nixos.modules.common =
    { pkgs, ... }:
    let
      rgbOffSinoWealth =
        pkgs.writers.writePython3Bin "rgb-off-sino-wealth" { flakeIgnore = [ "E501" ]; }
          ''
            import fcntl
            import glob
            import os

            for path in glob.glob("/sys/class/hidraw/hidraw*/device/uevent"):
                try:
                    with open(path) as f:
                        if "0000258A:0000013B" not in f.read().upper():
                            continue
                    dev = f"/dev/{os.path.basename(os.path.dirname(os.path.dirname(path)))}"
                    with open(dev, "rb+") as d:
                        fcntl.ioctl(d, 0xC02A4806, b"\x0a" + b"\x00" * 41)
                except OSError:
                    pass
          '';
    in
    {
      environment.systemPackages = [ rgbOffSinoWealth ];

      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="258a", ATTRS{idProduct}=="013b", GROUP="input", MODE="0660", RUN+="${rgbOffSinoWealth}/bin/rgb-off-sino-wealth"
      '';
    };
}
