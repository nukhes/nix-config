{
  lib,
  stdenv,
  libx11,
  libxext,
  libxi,
}:

stdenv.mkDerivation {
  pname = "dpms-mouse-guard";
  version = "1.0";

  src = lib.fileset.toSource {
    root = ../bin/dpms-mouse-guard;
    fileset = lib.fileset.unions [
      ../bin/dpms-mouse-guard/Makefile
      ../bin/dpms-mouse-guard/dpms-mouse-guard.c
    ];
  };

  strictDeps = true;

  buildInputs = [
    libx11
    libxext
    libxi
  ];

  makeFlags = [ "PREFIX=$(out)" ];

  meta = {
    description = "Event-driven X11 daemon to disable slave pointers during DPMS sleep";
    platforms = lib.platforms.linux;
    mainProgram = "dpms-mouse-guard";
  };
}
