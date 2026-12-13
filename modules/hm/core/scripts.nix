{ lib, pkgs, ... }:

let
  mkScript =
    name: path: runtimeInputs:
    pkgs.writeShellApplication {
      inherit name runtimeInputs;
      text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
        builtins.readFile path
      );
    };
in
{
  home.packages =
    with pkgs;
    [
      (mkScript "kebabify" ../../../bin/scripts/kebabify.sh [
        coreutils
        findutils
        gnused
        libiconv
      ])
      (mkScript "normalize-pdfs" ../../../bin/scripts/normalize-pdfs.sh [
        coreutils
        findutils
        qpdf
      ])
    ]
    ++ lib.optional pkgs.stdenv.hostPlatform.isLinux (
      mkScript "mount_kindle" ../../../bin/scripts/mount-kindle.sh [
        coreutils
        sshfs
        util-linux
        xdg-utils
      ]
    );
}
