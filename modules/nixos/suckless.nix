{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.suckless;

  stylixEnable = config.stylix.enable or false;

  # Fallback palette intentionally includes leading '#' so XftColorAllocName
  # succeeds identically when stylix is disabled.
  fallbackColors = {
    base00 = "#1a1a1a";
    base02 = "#3a3a3a";
    base03 = "#2a2a2a";
    base05 = "#d0d0d0";
    base07 = "#f0f0f0";
    base08 = "#e06c75";
    base0A = "#d19a66";
    base0B = "#98c379";
    base0C = "#56b6c2";
    base0D = "#5a9e8f";
    base0E = "#c678dd";
  };

  colors = if stylixEnable then config.lib.stylix.colors.withHashtag else fallbackColors;

  fontFamily = if stylixEnable then config.stylix.fonts.monospace.name else config.my.font.name;
  terminalSize =
    if stylixEnable then toString config.stylix.fonts.sizes.terminal else toString config.my.font.size;
  desktopSize =
    if stylixEnable then toString config.stylix.fonts.sizes.desktop else toString config.my.font.size;

  theme = {
    inherit colors;
    termFont = "${fontFamily}:size=${terminalSize}:antialias=true:autohint=true";
    dwmFont = "${fontFamily}:size=${desktopSize}";
  };

  mkSuckless = pkgs.callPackage ../../pkgs/suckless/mkSuckless.nix { };

  mkTool =
    name: dir:
    pkgs.callPackage dir {
      inherit mkSuckless theme;
      extraPatches = cfg.extraPatches.${name};
    };

  patchListOpt =
    tool:
    lib.mkOption {
      type = lib.types.listOf lib.types.anything;
      default = [ ];
      description = "Extra patches or mkSuckless Patch Bundles appended to ${tool}.";
    };

  pkgOpt =
    tool:
    lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "Patched and Stylix-themed ${tool} package built by mkSuckless.";
    };
in
{
  options.my.suckless = {
    extraPatches = {
      dwm = patchListOpt "dwm";
      st = patchListOpt "st";
      dmenu = patchListOpt "dmenu";
      slock = patchListOpt "slock";
    };

    packages = {
      dwm = pkgOpt "dwm";
      st = pkgOpt "st";
      dmenu = pkgOpt "dmenu";
      slock = pkgOpt "slock";
    };
  };

  config.my.suckless.packages = {
    dwm = mkTool "dwm" ../../pkgs/suckless/dwm;
    st = mkTool "st" ../../pkgs/suckless/st;
    dmenu = mkTool "dmenu" ../../pkgs/suckless/dmenu;
    slock = mkTool "slock" ../../pkgs/suckless/slock;
  };
}
