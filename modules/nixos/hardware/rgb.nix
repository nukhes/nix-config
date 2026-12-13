{ pkgs, ... }:

let
  rgbOffSinoWealth =
    pkgs.writers.writePython3Bin "rgb-off-sino-wealth" { flakeIgnore = [ "E501" ]; }
      ''
        import fcntl
        import pathlib
        import sys


        def disable_dev(dev: str) -> None:
            try:
                with open(dev, "rb+") as d:
                    fcntl.ioctl(d, 0xC02A4806, b"\x0a" + b"\x00" * 41)
            except OSError:
                pass


        if len(sys.argv) > 1:
            for dev in sys.argv[1:]:
                disable_dev(dev)
        else:
            for path in pathlib.Path("/sys/class/hidraw").glob("hidraw*/device/uevent"):
                try:
                    if "0000258A:0000013B" in path.read_text().upper():
                        disable_dev(f"/dev/{path.parents[1].name}")
                except OSError:
                    pass
      '';
in
{
  environment.systemPackages = [ rgbOffSinoWealth ];

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="258a", ATTRS{idProduct}=="013b", GROUP="input", MODE="0660", RUN+="${rgbOffSinoWealth}/bin/rgb-off-sino-wealth $env{DEVNAME}"
  '';
}
