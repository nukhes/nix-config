_:

{
  hm.modules.common =
    { lib, pkgs, ... }:
    {
      home.packages = [
        (pkgs.texliveBasic.withPackages (
          ps: with ps; [
            latexmk
            amsmath
            amsfonts
            amscls
            babel
            babel-portuges
            hyphen-portuguese
            cm-super
            geometry
            tools
            graphics
            hyperref
          ]
        ))
      ]
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        pkgs.xdotool
      ];
    };
}
