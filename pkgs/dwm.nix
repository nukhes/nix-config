{
  lib,
  stdenv,
  libx11,
  libxinerama,
  libxft,
  fontconfig,
  freetype,
}:

stdenv.mkDerivation {
  pname = "dwm";
  version = "6.8";

  src = lib.fileset.toSource {
    root = ../bin/dwm;
    fileset = lib.fileset.unions [
      ../bin/dwm/Makefile
      ../bin/dwm/config.mk
      ../bin/dwm/config.def.h
      ../bin/dwm/dwm.1
      (lib.fileset.fileFilter (f: f.hasExt "c" || f.hasExt "h") ../bin/dwm)
    ];
  };

  strictDeps = true;

  buildInputs = [
    libx11
    libxinerama
    libxft
    fontconfig
    freetype
  ];

  makeFlags = [
    "PREFIX=$(out)"
    "CC=${stdenv.cc.targetPrefix}cc"
    "X11INC=${libx11.dev}/include"
    "X11LIB=${libx11}/lib"
    "FREETYPEINC=${freetype.dev}/include/freetype2"
  ];

  meta = {
    description = "Dynamic window manager for X (local suckless build)";
    homepage = "https://dwm.suckless.org/";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "dwm";
  };
}
