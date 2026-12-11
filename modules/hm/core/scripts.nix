{ lib, pkgs, ... }:

let
  readScript =
    path:
    builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
      builtins.readFile path
    );

  kebabify = pkgs.writeShellApplication {
    name = "kebabify";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      gnused
      libiconv
    ];
    text = readScript ../../../bin/scripts/kebabify.sh;
  };

  normalizePdfs = pkgs.writeShellApplication {
    name = "normalize-pdfs";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      qpdf
    ];
    text = readScript ../../../bin/scripts/normalize-pdfs.sh;
  };

  mountKindle = pkgs.writeShellApplication {
    name = "mount_kindle";
    runtimeInputs = with pkgs; [
      coreutils
      sshfs
      util-linux
      xdg-utils
    ];
    text = readScript ../../../bin/scripts/mount-kindle.sh;
  };
in
{
  home.packages = [
    kebabify
    normalizePdfs
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    mountKindle
  ];
}
