{
  lib,
  stdenv,
  libx11,
  wireplumber,
}:

stdenv.mkDerivation {
  pname = "status";
  version = "1.0";

  src = lib.fileset.toSource {
    root = ../bin/status;
    fileset = lib.fileset.unions [
      ../bin/status/Makefile
      ../bin/status/status.c
    ];
  };

  strictDeps = true;

  buildInputs = [ libx11 ];

  preBuild = ''
    makeFlagsArray+=(
      "PREFIX=$out"
      'CPPFLAGS=-DWPCTL_BIN="\"${wireplumber}/bin/wpctl\""'
    )
  '';

  meta = {
    description = "x11 status";
    platforms = lib.platforms.linux;
    mainProgram = "status";
  };
}
