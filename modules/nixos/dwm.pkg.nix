{
  lib,
  stdenv,
  libx11,
  libxinerama,
  libxft,
}:

stdenv.mkDerivation {
  pname = "dwm";
  version = "6.8";

  src = lib.cleanSourceWith {
    src = ../../bin/dwm;
    filter =
      path: _type:
      let
        base = baseNameOf path;
      in
      base != "dwm"
      && base != "config.h"
      && !(lib.hasSuffix ".o" base)
      && !(lib.hasSuffix ".tar.gz" base);
  };

  buildInputs = [
    libx11
    libxinerama
    libxft
  ];

  preBuild = ''
    makeFlagsArray+=(
      "PREFIX=$out"
      "CC=$CC"
    )
  '';

  meta = {
    description = "Dynamic window manager for X (local suckless build)";
    homepage = "https://dwm.suckless.org/";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "dwm";
  };
}
