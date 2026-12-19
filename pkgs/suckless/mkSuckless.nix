{
  lib,
  pkgs,
}:

let
  # Normalize either a plain patch (path/derivation) or a structured Patch Bundle
  # into a uniform bundle attrset.
  normalizeBundle =
    idx: entry:
    if builtins.isAttrs entry && !(lib.isDerivation entry) then
      let
        name = entry.name or "patch-${toString idx}";
        singlePatch = entry.patch or null;
        multiPatches = entry.patches or [ ];
      in
      {
        inherit name;
        enable = entry.enable or true;
        patches = lib.optional (singlePatch != null) singlePatch ++ multiPatches;
        extraLibs = entry.extraLibs or [ ];
        nativeBuildInputs = entry.nativeBuildInputs or [ ];
        extraPkgConfigLibs = entry.extraPkgConfigLibs or [ ];
        extraCFlags = entry.extraCFlags or [ ];
        extraLdFlags = entry.extraLdFlags or [ ];
        extraMakeFlags = entry.extraMakeFlags or [ ];
        configEdits = entry.configEdits or [ ];
        postPatch = entry.postPatch or "";
        meta = entry.meta or { };
      }
    else
      {
        name = builtins.baseNameOf (toString entry);
        enable = true;
        patches = [ entry ];
        extraLibs = [ ];
        nativeBuildInputs = [ ];
        extraPkgConfigLibs = [ ];
        extraCFlags = [ ];
        extraLdFlags = [ ];
        extraMakeFlags = [ ];
        configEdits = [ ];
        postPatch = "";
        meta = { };
      };

  # Render a single surgical configEdit primitive into a fail-fast bash snippet.
  renderEdit =
    idx: edit:
    let
      file = edit.file or "config.def.h";
      type = edit.type or (throw "mkSuckless: configEdit #${toString idx} is missing 'type'");
      label = edit.label or "${type}#${toString idx}";
    in
    if type == "replace" then
      ''
        substituteInPlace ${lib.escapeShellArg file} \
          --replace-fail ${lib.escapeShellArg edit.old} \
                         ${lib.escapeShellArg edit.new}
      ''
    else if type == "prepend" then
      if (edit.after or null) != null then
        ''
          substituteInPlace ${lib.escapeShellArg file} \
            --replace-fail ${lib.escapeShellArg edit.after} \
                           ${lib.escapeShellArg "${edit.after}\n${edit.text}"}
        ''
      else
        let
          headerFile = pkgs.writeText "suckless-prepend-${toString idx}.h" "${edit.text}\n";
        in
        ''
          cat ${lib.escapeShellArg (toString headerFile)} ${lib.escapeShellArg file} > ${lib.escapeShellArg "${file}.tmp"}
          mv ${lib.escapeShellArg "${file}.tmp"} ${lib.escapeShellArg file}
        ''
    else if type == "replaceBlock" then
      let
        contentFile = pkgs.writeText "suckless-block-${toString idx}.h" edit.content;
        endPattern = edit.endPattern or "^\\};";
      in
      ''
        START_RE=${lib.escapeShellArg edit.startPattern} \
        END_RE=${lib.escapeShellArg endPattern} \
        CONTENT_FILE=${lib.escapeShellArg (toString contentFile)} \
        TARGET_FILE=${lib.escapeShellArg file} \
        EDIT_LABEL=${lib.escapeShellArg label} \
        awk '
          BEGIN {
            start_re = ENVIRON["START_RE"]
            end_re = ENVIRON["END_RE"]
            content_file = ENVIRON["CONTENT_FILE"]
            target_file = ENVIRON["TARGET_FILE"]
            edit_label = ENVIRON["EDIT_LABEL"]
            in_block = 0
            matched = 0
          }
          !in_block && $0 ~ start_re {
            while ((getline line < content_file) > 0) print line
            close(content_file)
            in_block = 1
            matched++
            next
          }
          in_block && $0 ~ end_re {
            in_block = 0
            next
          }
          in_block { next }
          { print }
          END {
            if (matched != 1) {
              printf "[mkSuckless] ERROR (%s): expected 1 match for replaceBlock /%s/ in %s, found %d\n", edit_label, start_re, target_file, matched > "/dev/stderr"
              exit 1
            }
            if (in_block) {
              printf "[mkSuckless] ERROR (%s): unterminated replaceBlock /%s/ (missing /%s/) in %s\n", edit_label, start_re, end_re, target_file > "/dev/stderr"
              exit 1
            }
          }
        ' ${lib.escapeShellArg file} > ${lib.escapeShellArg "${file}.tmp"}
        mv ${lib.escapeShellArg "${file}.tmp"} ${lib.escapeShellArg file}
      ''
    else if type == "appendToBlock" then
      let
        contentFile = pkgs.writeText "suckless-append-${toString idx}.h" edit.content;
        endPattern = edit.endPattern or "^\\};";
      in
      ''
        START_RE=${lib.escapeShellArg edit.startPattern} \
        END_RE=${lib.escapeShellArg endPattern} \
        CONTENT_FILE=${lib.escapeShellArg (toString contentFile)} \
        TARGET_FILE=${lib.escapeShellArg file} \
        EDIT_LABEL=${lib.escapeShellArg label} \
        awk '
          BEGIN {
            start_re = ENVIRON["START_RE"]
            end_re = ENVIRON["END_RE"]
            content_file = ENVIRON["CONTENT_FILE"]
            target_file = ENVIRON["TARGET_FILE"]
            edit_label = ENVIRON["EDIT_LABEL"]
            in_block = 0
            matched = 0
          }
          !in_block && $0 ~ start_re {
            in_block = 1
          }
          in_block && $0 ~ end_re {
            while ((getline line < content_file) > 0) print line
            close(content_file)
            in_block = 0
            matched++
          }
          { print }
          END {
            if (in_block) {
              printf "[mkSuckless] ERROR (%s): unterminated appendToBlock /%s/ (missing /%s/) in %s\n", edit_label, start_re, end_re, target_file > "/dev/stderr"
              exit 1
            }
            if (matched != 1) {
              printf "[mkSuckless] ERROR (%s): expected 1 match for appendToBlock /%s/ in %s, found %d\n", edit_label, start_re, target_file, matched > "/dev/stderr"
              exit 1
            }
          }
        ' ${lib.escapeShellArg file} > ${lib.escapeShellArg "${file}.tmp"}
        mv ${lib.escapeShellArg "${file}.tmp"} ${lib.escapeShellArg file}
      ''
    else if type == "removeLine" then
      ''
        LINE_RE=${lib.escapeShellArg edit.pattern} \
        TARGET_FILE=${lib.escapeShellArg file} \
        EDIT_LABEL=${lib.escapeShellArg label} \
        awk '
          BEGIN {
            line_re = ENVIRON["LINE_RE"]
            target_file = ENVIRON["TARGET_FILE"]
            edit_label = ENVIRON["EDIT_LABEL"]
            matched = 0
          }
          $0 ~ line_re { matched++; next }
          { print }
          END {
            if (matched != 1) {
              printf "[mkSuckless] ERROR (%s): expected 1 match for removeLine /%s/ in %s, found %d\n", edit_label, line_re, target_file, matched > "/dev/stderr"
              exit 1
            }
          }
        ' ${lib.escapeShellArg file} > ${lib.escapeShellArg "${file}.tmp"}
        mv ${lib.escapeShellArg "${file}.tmp"} ${lib.escapeShellArg file}
      ''
    else
      throw "mkSuckless: unknown configEdit type '${type}'";
in
{
  basePkg,
  strictFuzz ? true,
  patches ? [ ],
  extraLibs ? [ ],
  nativeBuildInputs ? [ ],
  extraPkgConfigLibs ? [ ],
  extraCFlags ? [ ],
  extraLdFlags ? [ ],
  extraMakeFlags ? [ ],
  configEdits ? [ ],
  extraPostPatch ? "",
}:
let
  normalizedBundles = lib.imap0 normalizeBundle patches;
  enabledBundles = builtins.filter (b: b.enable) normalizedBundles;

  allPatches = lib.concatMap (b: b.patches) enabledBundles;
  allExtraLibs = extraLibs ++ lib.concatMap (b: b.extraLibs) enabledBundles;
  allPkgConfigLibs = lib.unique (
    extraPkgConfigLibs ++ lib.concatMap (b: b.extraPkgConfigLibs) enabledBundles
  );
  allNativeBuildInputs =
    nativeBuildInputs
    ++ lib.concatMap (b: b.nativeBuildInputs) enabledBundles
    ++ lib.optional (allPkgConfigLibs != [ ]) pkgs.pkg-config;
  allCFlags = extraCFlags ++ lib.concatMap (b: b.extraCFlags) enabledBundles;
  allLdFlags = extraLdFlags ++ lib.concatMap (b: b.extraLdFlags) enabledBundles;
  allMakeFlags = extraMakeFlags ++ lib.concatMap (b: b.extraMakeFlags) enabledBundles;

  # Bundle configEdits run first, then package-level configEdits (so theme/user overrides win).
  allConfigEdits = lib.concatMap (b: b.configEdits) enabledBundles ++ configEdits;
  allBundlePostPatches = lib.concatMapStringsSep "\n" (b: b.postPatch) (
    builtins.filter (b: b.postPatch != "") enabledBundles
  );

  configEditsScript = lib.concatStringsSep "\n" (lib.imap0 renderEdit allConfigEdits);

  pkgConfigSnippet = lib.optionalString (allPkgConfigLibs != [ ]) (
    let
      pcArgs = lib.escapeShellArgs allPkgConfigLibs;
    in
    ''
      _pc_bin="${pkgs.stdenv.cc.targetPrefix}pkg-config"
      _pc_cflags="$("$_pc_bin" --cflags ${pcArgs})"
      _pc_libs="$("$_pc_bin" --libs ${pcArgs})"
      {
        printf '\n# --- mkSuckless pkg-config flags (%s) ---\n' ${lib.escapeShellArg (lib.concatStringsSep " " allPkgConfigLibs)}
        printf 'INCS += %s\n' "$_pc_cflags"
        printf 'LIBS += %s\n' "$_pc_libs"
      } >> config.mk
    ''
  );

  rawFlagsSnippet = lib.optionalString (allCFlags != [ ] || allLdFlags != [ ]) ''
    {
      printf '\n# --- mkSuckless extra flags ---\n'
      ${lib.optionalString (allCFlags != [ ]) ''
        printf 'CPPFLAGS += %s\n' ${lib.escapeShellArg (lib.concatStringsSep " " allCFlags)}
      ''}
      ${lib.optionalString (allLdFlags != [ ]) ''
        printf 'LIBS += %s\n' ${lib.escapeShellArg (lib.concatStringsSep " " allLdFlags)}
      ''}
    } >> config.mk
  '';

  sucklessMeta = {
    pname = basePkg.pname or basePkg.name;
    version = basePkg.version or "unknown";
    inherit strictFuzz;
    enabledPatches = map (b: {
      inherit (b) name meta;
      patchCount = builtins.length b.patches;
      inherit (b) extraPkgConfigLibs;
    }) enabledBundles;
    disabledPatches = map (b: b.name) (builtins.filter (b: !b.enable) normalizedBundles);
  };

  # Machine-readable ordered patch queue for suckless-patch CLI (pure flake, no --impure).
  patchManifest = pkgs.writeText "${basePkg.pname or basePkg.name}-patch-manifest.json" (
    builtins.toJSON (
      map (p: {
        path = "${p}";
        name = if lib.isDerivation p then p.name else builtins.baseNameOf (toString p);
        isLocal = !(lib.isDerivation p);
      }) allPatches
    )
  );

  finalPkg = basePkg.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ allPatches;
    patchFlags =
      if strictFuzz then
        [
          "-p1"
          "--fuzz=0"
        ]
      else
        (old.patchFlags or [ "-p1" ]);

    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ allNativeBuildInputs;
    buildInputs = (old.buildInputs or [ ]) ++ allExtraLibs;
    makeFlags = (old.makeFlags or [ ]) ++ allMakeFlags;

    postPatch =
      (old.postPatch or "")
      + "\n"
      + pkgConfigSnippet
      + "\n"
      + rawFlagsSnippet
      + "\n"
      + allBundlePostPatches
      + "\n"
      + configEditsScript
      + "\n"
      + extraPostPatch;

    passthru = (old.passthru or { }) // {
      inherit sucklessMeta patchManifest;
      upstreamSrc = basePkg.src;
      patchedSrc = finalPkg.overrideAttrs (_: {
        name = "${basePkg.pname or basePkg.name}-${basePkg.version or "src"}-patched-src";
        outputs = [ "out" ];
        dontConfigure = true;
        dontBuild = true;
        dontFixup = true;
        preInstall = "";
        installPhase = ''
          mkdir -p "$out"
          cp -a . "$out/"
        '';
      });
    };
  });
in
finalPkg
