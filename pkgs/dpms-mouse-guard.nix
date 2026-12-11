{
  lib,
  stdenv,
  libx11,
  libxext,
  libxscrnsaver,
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
    libxscrnsaver
    libxi
  ];

  makeFlags = [
    "PREFIX=$(out)"
    "CC=${stdenv.cc.targetPrefix}cc"
  ];

  meta = {
    description = "Event-driven X11 daemon to disable slave pointers during DPMS/ScreenSaver";
    platforms = lib.platforms.linux;
    mainProgram = "dpms-mouse-guard";
  };
}
