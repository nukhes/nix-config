{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux system;

  zoteroRootDir = "${config.xdg.dataHome}/zotero/root";
  zoteroLibraryDir = "${config.xdg.dataHome}/zotero/library";
  zoteroPapersDir = "${config.home.homeDirectory}/var/bib/papers";

  # Workaround while nixpkgs Zotero bundles EOL firefox-esr-140 whose onecrl fetch times out.
  zoteroPkg =
    (pkgs.zotero.override {
      fetchurl =
        args:
        if (args.name or "") == "firefox-onecrl" then
          pkgs.writeText "firefox-onecrl-unused" ""
        else
          pkgs.fetchurl args;
    }).overrideAttrs
      (old: {
        postPatch = (old.postPatch or "") + ''
          if [ -f app/scripts/fetch_onecrl ]; then
            cat > app/scripts/fetch_onecrl <<'EOF'
          #!${pkgs.runtimeShell}
          exit 0
          EOF
            chmod +x app/scripts/fetch_onecrl
          fi
        '';
      });

  zoteroWrapped = pkgs.symlinkJoin {
    name = "zotero-wrapped";
    paths = [ zoteroPkg ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      rm "$out/bin/zotero"
      makeWrapper "${zoteroPkg}/bin/zotero" "$out/bin/zotero" \
        --add-flags "-profile" \
        --add-flags ${lib.escapeShellArg "${zoteroRootDir}/default"}
    '';
  };

  zoteroPrefs = {
    "extensions.zotero.useDataDir" = true;
    "extensions.zotero.dataDir" = zoteroLibraryDir;
    "extensions.zotero.baseAttachmentPath" = zoteroPapersDir;
    "extensions.zotero.useBaseAttachmentPath" = true;
    "extensions.zotero.firstRun2" = false;
    "extensions.zotero.firstRun.skipFirefoxProfileCheck" = true;
    "extensions.zotero.firstRunGuidance" = false;
    "extensions.zotero.changelogViewed" = "99.0";
    "extensions.zotero.sync.reminder.setUp.enabled" = false;
    "toolkit.telemetry.enabled" = false;
    "toolkit.telemetry.unified" = false;
    "datareporting.healthreport.uploadEnabled" = false;
    "app.shield.optoutstudies.enabled" = false;
    "toolkit.cosmeticAnimations.enabled" = false;
    "ui.prefersReducedMotion" = 1;
    "app.update.enabled" = false;
    "app.update.auto" = false;
    "extensions.update.enabled" = false;
    "extensions.zotero.openReaderInNewWindow" = false;
  };

  renderPref = name: val: "user_pref(${builtins.toJSON name}, ${builtins.toJSON val});";
in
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
  ++ lib.optionals isLinux (
    [
      pkgs.xournalpp
      zoteroWrapped
    ]
    ++ lib.optional (inputs.uaitex.packages ? ${system}) inputs.uaitex.packages.${system}.default
    ++ lib.optional (
      inputs.scidavis-nix.packages ? ${system}
    ) inputs.scidavis-nix.packages.${system}.scidavis
  );

  programs.anki.enable = lib.mkIf isLinux true;

  xdg.configFile."xournalpp/toolbar.ini" = lib.mkIf isLinux {
    text = ''
      [Default]
      toolbarTop1=PEN,PLAIN,DOTTED,SELECT_RECTANGLE,COMPASS,SETSQUARE,SEPARATOR,TEXT,MATH_TEX,DRAW_ARROW,RULER,DRAW_COORDINATE_SYSTEM,DRAW_RECTANGLE,DRAW_ELLIPSE,TOOL_FILL,SEPARATOR,COLOR(10),COLOR(0),COLOR(6),COLOR(3),COLOR(2),COLOR(7)
      name=custom
    '';
  };

  xdg.dataFile = lib.mkIf isLinux {
    "zotero/root/default/user.js".text =
      lib.concatStringsSep "\n" (lib.mapAttrsToList renderPref zoteroPrefs) + "\n";
  };

  home.activation.ensureZoteroDirs = lib.mkIf isLinux (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${lib.escapeShellArg zoteroLibraryDir} ${lib.escapeShellArg zoteroPapersDir}
    ''
  );
}
