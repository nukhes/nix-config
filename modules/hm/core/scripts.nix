{
  lib,
  pkgs,
  binPath,
  ...
}:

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
  home.packages = [
    (mkScript "kebabify" "${binPath}/scripts/kebabify.sh" [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnused
      pkgs.libiconv
    ])
    (mkScript "normalize-pdfs" "${binPath}/scripts/normalize-pdfs.sh" [
      pkgs.coreutils
      pkgs.findutils
      pkgs.qpdf
    ])
  ]
  ++ lib.optional pkgs.stdenv.hostPlatform.isLinux (
    mkScript "mount_kindle" "${binPath}/scripts/mount-kindle.sh" [
      pkgs.coreutils
      pkgs.sshfs
      pkgs.util-linux
      pkgs.xdg-utils
    ]
  );
}
