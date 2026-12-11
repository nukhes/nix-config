{
  lib,
  stdenv,
  libx11,
  wireplumber,
}:

stdenv.mkDerivation {
  pname = "dwm-status";
  version = "1.0";

  src = lib.fileset.toSource {
    root = ../bin/dwm-status;
    fileset = lib.fileset.unions [
      ../bin/dwm-status/Makefile
      ../bin/dwm-status/dwm-status.c
    ];
  };

  strictDeps = true;

  buildInputs = [ libx11 ];

  preBuild = ''
    makeFlagsArray+=(
      "PREFIX=$out"
      "CC=$CC"
      'CPPFLAGS=-DWPCTL_BIN="\"${wireplumber}/bin/wpctl\""'
    )
  '';

  meta = {
    description = "Minimal suckless X11 status bar daemon for dwm";
    platforms = lib.platforms.linux;
    mainProgram = "dwm-status";
  };
}
