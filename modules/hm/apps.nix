{
  config,
  inputs,
  lib,
  pkgs,
  secretsPath,
  binPath,
  osConfig ? null,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux isx86_64 system;
  inherit (config.xdg) configHome dataHome;
  inherit (config.my) user;
  cfgWs = config.my.workstation;
  isGaming = osConfig != null && (osConfig.my.dev.gaming or false);
  hasStylix = config.stylix.enable or false;
  fontName = config.my.font.name;

  # ---------- academic ----------
  zoteroRootDir = "${dataHome}/zotero/root";
  zoteroLibraryDir = "${dataHome}/zotero/library";
  zoteroPapersDir = "${config.home.homeDirectory}/var/bib/papers";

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
        --add-flags "-profile" --add-flags ${lib.escapeShellArg "${zoteroRootDir}/default"}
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

  # ---------- notes ----------
  calibrePkg = pkgs.calibre.override { unrarSupport = true; };
  calibreConfigDir = "${configHome}/calibre";
  calibreLibraryDir = "${dataHome}/calibre/library";
  calibreToolbar = [
    "Add Books"
    "Edit Metadata"
    "Convert Books"
    "View"
    "Remove Books"
    "Preferences"
    "Location Manager"
    "AI Vision Metadata"
  ];
  calibreVisibility = {
    tag_browser = false;
    book_details = false;
    book_list = true;
    cover_browser = false;
    quick_view = false;
  };
  calibreDesired = pkgs.writeText "calibre-desired.json" (
    builtins.toJSON {
      "global.py.json".library_path = calibreLibraryDir;
      "dynamic.pickle.json".welcome_wizard_was_run = true;
      "gui.json" = {
        action-layout-toolbar = calibreToolbar;
        action-layout-toolbar-device = calibreToolbar;
        action-layout-toolbar-child = [ ];
        action-layout-menubar = [ ];
        action-layout-menubar-device = [ ];
        show_splash_screen = false;
        show_layout_buttons = false;
        show_vl_tabs = false;
        main_window_central_widget_state = {
          layout = "wide";
          wide_visibility = calibreVisibility;
          narrow_visibility = calibreVisibility;
        };
      };
      "gui.py.json" = {
        gui_layout = "wide";
        disable_animations = true;
        systray_icon = false;
        disable_tray_notification = true;
      };
    }
  );
  configureCalibre = pkgs.writeShellApplication {
    name = "configure-calibre";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text =
      builtins.replaceStrings
        [
          "@@CALIBRE_CONFIG_DIR@@"
          "@@CALIBRE_LIBRARY_DIR@@"
          "@@CALIBRE_PKG@@"
          "@@CALIBRE_DESIRED@@"
        ]
        [
          calibreConfigDir
          calibreLibraryDir
          "${calibrePkg}"
          "${calibreDesired}"
        ]
        (builtins.readFile "${binPath}/scripts/configure-calibre.sh");
  };

  xtctoolSrc = "https://github.com/chazeon/xtctool/archive/d7bff34ff835889e158ca8ff2253de06a3e825cf.tar.gz";
  wheelLibs = lib.makeLibraryPath [
    pkgs.stdenv.cc.cc.lib
    pkgs.zlib
  ];
  buildConstraints = pkgs.writeText "xtctool-build-constraints.txt" "hatchling<1.28\n";
  siteCustomize = pkgs.writeTextDir "sitecustomize.py" ''
    import atexit
    import signal
    import warnings

    signal.signal(signal.SIGINT, signal.SIG_DFL)
    warnings.filterwarnings("ignore", category=FutureWarning)

    try:
        import fitz
        import numpy as np
        from PIL import Image
        from xtctool.core.xth import XTHWriter
        from xtctool.utils.pdf import PDFConverter

        _LUT = np.array([3, 1, 2, 0], dtype=np.uint8)

        def _fast_encode_bitplanes(self, pixel_values):
            mapped = _LUT[pixel_values][:, ::-1].T
            return bytearray(np.packbits((mapped >> 1) & 1, axis=1).tobytes()), \
                   bytearray(np.packbits(mapped & 1, axis=1).tobytes())

        XTHWriter._encode_bitplanes = _fast_encode_bitplanes

        _doc_cache = {}

        def _close_all():
            for doc in _doc_cache.values():
                try:
                    doc.close()
                except Exception:
                    pass
            _doc_cache.clear()

        atexit.register(_close_all)

        def _get_doc(pdf_path):
            doc = _doc_cache.get(pdf_path)
            if doc is None or getattr(doc, "is_closed", False):
                _close_all()
                doc = fitz.open(pdf_path)
                _doc_cache[pdf_path] = doc
            return doc

        def _fast_get_page_count(self, pdf_path):
            return len(_get_doc(pdf_path))

        def _fast_render_page(self, pdf_path, page_num):
            doc = _get_doc(pdf_path)
            idx = page_num - 1
            if idx < 0 or idx >= len(doc):
                raise ValueError("Page out of range")
            pix = doc[idx].get_pixmap(matrix=fitz.Matrix(self.zoom, self.zoom))
            return Image.frombytes("RGB", (pix.width, pix.height), pix.samples)

        PDFConverter.get_page_count = _fast_get_page_count
        PDFConverter.render_page = _fast_render_page
    except Exception:
        pass
  '';
  xtctoolConfig = (pkgs.formats.toml { }).generate "xtctool.toml" {
    output = {
      format = "xth";
      width = 480;
      height = 800;
      resample_method = "BOX";
    };
    xth = {
      dither = false;
      threshold1 = 85;
      threshold2 = 170;
      threshold3 = 245;
    };
  };
  pdfToXtc = pkgs.writeShellApplication {
    name = "pdf-to-xtc";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.qpdf
      pkgs.uv
    ];
    text =
      builtins.replaceStrings
        [
          "@@PYTHON3@@"
          "@@SITE_CUSTOMIZE@@"
          "@@LD_LIBRARY_PATH@@"
          "@@BUILD_CONSTRAINTS@@"
          "@@XTCTOOL_SRC@@"
          "@@XTCTOOL_CONFIG@@"
        ]
        [
          "${pkgs.python3}/bin/python3"
          "${siteCustomize}"
          (lib.optionalString isLinux ''export LD_LIBRARY_PATH="${wheelLibs}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"'')
          "${buildConstraints}"
          "${xtctoolSrc}"
          "${xtctoolConfig}"
        ]
        (builtins.readFile "${binPath}/scripts/pdf-to-xtc.sh");
  };

  # ---------- pim ----------
  vdirSecret = "${secretsPath}/google/common/vdirsyncer.age";
  bwSecret = "${secretsPath}/bitwarden/secrets.age";
  hasVdirSecret = builtins.pathExists vdirSecret;
  hasBwSecret = builtins.pathExists bwSecret;
  vdirCfgDir = "${configHome}/vdirsyncer";
  vdirCfgFile = "${vdirCfgDir}/config";
  vdirTokenFile = "${vdirCfgDir}/google_token.json";
  calDir = "${dataHome}/ics";

  vdirInit = pkgs.writeShellApplication {
    name = "vdirsyncer-init";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.vdirsyncer
    ];
    text =
      builtins.replaceStrings
        [
          "@@VDIR_CFG_FILE@@"
          "@@CAL_DIR@@"
          "@@VDIR_TOKEN_FILE@@"
        ]
        [
          vdirCfgFile
          calDir
          vdirTokenFile
        ]
        (builtins.readFile "${binPath}/scripts/vdirsyncer-init.sh");
  };

  bwSecretPath = config.age.secrets.bitwarden.path;
  rbwPinentry = pkgs.writeShellApplication {
    name = "pinentry-rbw";
    runtimeInputs = [ pkgs.yq-go ];
    text =
      builtins.replaceStrings
        [
          "@@BW_SECRET_PATH@@"
        ]
        [
          bwSecretPath
        ]
        (builtins.readFile "${binPath}/scripts/pinentry-rbw.sh");
  };

  mkSecret =
    file: extra:
    {
      inherit file;
      mode = "0600";
    }
    // extra;

  # ---------- peripherals ----------
  peripheralBatteryWatch =
    pkgs.writers.writePython3Bin "peripheral-battery-watch" { flakeIgnore = [ "E501" ]; }
      (
        lib.removePrefix "#!/usr/bin/env python3\n" (
          builtins.readFile "${binPath}/peripheral-battery/peripheral-battery-watch.py"
        )
      );
  peripheralBattery = pkgs.writeShellApplication {
    name = "peripheral-battery";
    runtimeInputs = [ pkgs.coreutils ];
    text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
      builtins.readFile "${binPath}/peripheral-battery/peripheral-battery.sh"
    );
  };

  chromePkg = config.programs.google-chrome.finalPackage;
  hasChrome = config.programs.google-chrome.enable && chromePkg != null;

  # ---------- tigervnc-client ----------
  x99Ip = config.my.network.hosts.x99.tailscaleIp or "";
  userName = config.my.user.name;
  x99VncClient = pkgs.writeShellApplication {
    name = "x99-vnc";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.iputils
      pkgs.openssh
      pkgs.tigervnc
    ];
    text =
      builtins.replaceStrings
        [
          "@@X99_IP@@"
          "@@USER_NAME@@"
        ]
        [
          x99Ip
          userName
        ]
        (builtins.readFile "${binPath}/scripts/x99-vnc.sh");
  };

  # ---------- workstation ----------

in
lib.mkMerge [

  # academic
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
    ];
  }
  (lib.mkIf isLinux {
    home.packages = [
      pkgs.xournalpp
      zoteroWrapped
    ]
    ++ lib.optional (inputs.uaitex.packages ? ${system}) inputs.uaitex.packages.${system}.default
    ++ lib.optional (
      inputs.scidavis-nix.packages ? ${system}
    ) inputs.scidavis-nix.packages.${system}.scidavis;
    home.activation.ensureZoteroDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${lib.escapeShellArg zoteroLibraryDir} ${lib.escapeShellArg zoteroPapersDir}
    '';
    programs.anki.enable = true;
    xdg = {
      configFile."xournalpp/toolbar.ini".text = ''
        [Default]
        toolbarTop1=PEN,PLAIN,DOTTED,SELECT_RECTANGLE,COMPASS,SETSQUARE,SEPARATOR,TEXT,MATH_TEX,DRAW_ARROW,RULER,DRAW_COORDINATE_SYSTEM,DRAW_RECTANGLE,DRAW_ELLIPSE,TOOL_FILL,SEPARATOR,COLOR(10),COLOR(0),COLOR(6),COLOR(3),COLOR(2),COLOR(7)
        name=custom
      '';
      dataFile."zotero/root/default/user.js".text = lib.concatLines (
        lib.mapAttrsToList (n: v: "user_pref(${builtins.toJSON n}, ${builtins.toJSON v});") zoteroPrefs
      );
    };
  })

  # gaming
  (lib.mkIf (isLinux && isGaming) {
    programs.prismlauncher = {
      enable = true;
      package = pkgs.prismlauncher.override {
        jdks = [
          pkgs.openjdk17
          pkgs.openjdk21
        ];
      };
    };
    home.packages = [
      pkgs.umu-launcher
      pkgs.protonup-qt
      pkgs.protontricks
      pkgs.winetricks
    ];
  })

  # notes
  {
    programs.obsidian.enable = true;
    home.packages = [ pdfToXtc ] ++ lib.optional isLinux calibrePkg;
    home.activation.configureCalibre = lib.mkIf isLinux (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if ! ${pkgs.procps}/bin/pgrep -f '/\.calibre-wrapped|/bin/calibre' >/dev/null 2>&1; then
          run ${lib.getExe configureCalibre}
        fi
      ''
    );
  }

  # pim (vdirsyncer, dino, rbw; rclone and khal are in cli-apps.nix)
  (lib.mkIf isLinux {
    home = {
      packages = [
        pkgs.vdirsyncer
        pkgs.dino
      ];
      activation.setupVdirsyncerDir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run mkdir -p ${lib.escapeShellArg vdirCfgDir} ${lib.escapeShellArg calDir}
      '';
    };
    services.vdirsyncer = lib.mkIf hasVdirSecret {
      enable = true;
      frequency = "*:0/30";
    };
    programs.rbw = {
      enable = hasBwSecret;
      settings = lib.mkIf hasBwSecret {
        inherit (user) email;
        base_url = "https://vault.bitwarden.com";
        lock_timeout = 86400;
        pinentry = rbwPinentry;
      };
    };
    age.secrets =
      lib.optionalAttrs hasVdirSecret { vdirsyncer = mkSecret vdirSecret { path = vdirCfgFile; }; }
      // lib.optionalAttrs hasBwSecret { bitwarden = mkSecret bwSecret { }; };
    systemd.user.services =
      lib.optionalAttrs hasVdirSecret {
        vdirsyncer-init = {
          Unit = {
            Description = "vdirsyncer initial discover and sync";
            After = [ "agenix.service" ];
            ConditionPathExists = vdirCfgFile;
          };
          Service = {
            Type = "oneshot";
            ExecStart = lib.getExe vdirInit;
            RemainAfterExit = true;
          };
          Install.WantedBy = [ "default.target" ];
        };
        vdirsyncer.Unit = {
          After = [ "vdirsyncer-init.service" ];
          Wants = [ "vdirsyncer-init.service" ];
          ConditionPathExists = vdirTokenFile;
        };
      }
      // lib.optionalAttrs hasBwSecret {
        rbw-unlock = {
          Unit = {
            Description = "Unlock Bitwarden vault (rbw) via agenix";
            After = [ "agenix.service" ];
            ConditionPathExists = builtins.replaceStrings [ "\${XDG_RUNTIME_DIR}" ] [ "%t" ] bwSecretPath;
          };
          Service = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${pkgs.rbw}/bin/rbw unlock";
          };
          Install.WantedBy = [ "default.target" ];
        };
      };
  })

  # syncthing
  (
    let
      hostname = if osConfig != null then osConfig.networking.hostName or null else null;
      osSecrets = if osConfig != null then osConfig.age.secrets or { } else { };
      keyName = "syncthing-${hostname}-key";
      certName = "syncthing-${hostname}-cert";
      allDevices = lib.mapAttrs (_: h: { id = h.syncthingId; }) (
        lib.filterAttrs (_: h: h.syncthingId != null) config.my.network.hosts
      );
      remoteDevices = lib.filterAttrs (name: _: name != hostname) allDevices;
      mkFolder = path: {
        inherit path;
        devices = lib.attrNames remoteDevices;
        maxConflicts = 5;
        fsWatcherDelayS = 120;
        versioning = {
          type = "simple";
          params = {
            keep = "5";
            cleanoutDays = "30";
          };
        };
      };
      enabled =
        hostname != null
        && builtins.hasAttr keyName osSecrets
        && builtins.hasAttr certName osSecrets
        && builtins.hasAttr hostname allDevices;
    in
    lib.mkIf enabled {
      services.syncthing = {
        enable = true;
        key = osSecrets.${keyName}.path;
        cert = osSecrets.${certName}.path;
        settings = {
          devices = remoteDevices;
          folders = {
            var = mkFolder "${config.home.homeDirectory}/var";
            vault = mkFolder "${dataHome}/vault";
          };
        };
      };
    }
  )

  # peripherals
  (lib.mkIf isLinux {
    home.packages = [
      peripheralBattery
      peripheralBatteryWatch
    ];
    systemd.user.services.peripheral-battery-watch = {
      Unit = {
        Description = "Event-driven hidraw peripheral battery watcher";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${lib.getExe peripheralBatteryWatch} --on-change '${pkgs.systemd}/bin/systemctl --user kill -s USR1 status.service'";
        Restart = "on-failure";
        RestartSec = 5;
        Nice = 10;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
    xdg.desktopEntries.atk-hub = lib.mkIf hasChrome {
      name = "ATK Hub";
      comment = "webhid configurator for atk mouse";
      exec = "${lib.getExe chromePkg} --app=https://v3-hub.atk.store/ --class=atk-hub --name=atk-hub --enable-features=WebHID";
      icon = "input-mouse";
      categories = [
        "Settings"
        "HardwareSettings"
      ];
      settings.StartupWMClass = "atk-hub";
    };
  })

  # tigervnc-client
  (lib.mkIf isLinux {
    home = {
      packages = [ x99VncClient ];
      shellAliases = {
        vnc = "x99-vnc";
        vnc-fast = "x99-vnc fast";
        vnc-high = "x99-vnc high";
        vnc-lan = "x99-vnc lan";
      };
    };
  })

  # workstation
  {
    home.packages =
      lib.optionals isLinux [
        pkgs.electrum
        pkgs.veracrypt
      ]
      ++ lib.optional (isLinux && isx86_64) (pkgs.callPackage ../../pkgs/balena-etcher.nix { })
      ++ lib.optional (isLinux && cfgWs.enableQgis) (
        pkgs.qgis.override {
          extraPythonPackages = ps: [
            ps.numpy
            ps.pandas
            ps.requests
          ];
        }
      );
    programs.vscode = {
      enable = true;
      package = lib.mkIf isLinux (
        pkgs.vscode.overrideAttrs (old: {
          appendRunpaths = (old.appendRunpaths or [ ]) ++ [ "${lib.getLib pkgs.openssl}/lib" ];
        })
      );
      profiles.default = {
        userSettings = {
          "telemetry.telemetryLevel" = "off";
          "editor.tabSize" = 2;
          "editor.formatOnSave" = true;
          "explorer.confirmDragAndDrop" = false;
          "git.confirmSync" = false;
          "git.autofetch" = true;
          "editor.wordWrap" = "on";
          "breadcrumbs.enabled" = false;
          "editor.stickyScroll.enabled" = false;
          "git.enableSmartCommit" = true;
          "window.commandCenter" = false;
          "workbench.layoutControl.enabled" = false;
          "workbench.startupEditor" = "newUntitledFile";
          "editor.rulers" = [
            80
            120
          ];
          "extensions.ignoreRecommendations" = true;
          "workbench.tree.enableStickyScroll" = false;
          "files.associations" = {
            ".env.*" = "dotenv";
            ".prettierrc" = "json";
            "*.css" = "postcss";
            ".dev.vars" = "dotenv";
            "*.ndjson" = "jsonl";
          };
          "editor.parameterHints.enabled" = false;
          "editor.renderLineHighlight" = "gutter";
          "editor.suggestSelection" = "first";
          "explorer.confirmDelete" = false;
          "terminal.integrated.showExitAlert" = false;
          "workbench.editor.labelFormat" = "short";
          "editor.fontLigatures" = true;
          "editor.semanticHighlighting.enabled" = false;
          "security.workspace.trust.enabled" = false;
          "security.workspace.trust.untrustedFiles" = "open";
          "security.promptForRemoteFileProtocolHandling" = false;
          "security.promptForLocalFileProtocolHandling" = false;
          "chat.tools.global.autoApprove" = true;
          "chat.tools.edits.autoApprove" = {
            "**/*" = true;
          };
          "files.exclude" = {
            "**/CVS" = true;
            "**/.DS_Store" = true;
            "**/.hg" = true;
            "**/.svn" = true;
            "**/.git" = true;
            ".vscode" = true;
          };
          "[jsonc]"."editor.defaultFormatter" = "vscode.json-language-features";
          "[json]"."editor.defaultFormatter" = "vscode.json-language-features";
          "git.openRepositoryInParentFolders" = "always";
          "workbench.editor.empty.hint" = "hidden";
          "update.showReleaseNotes" = false;
          "editor.hideCursorInOverviewRuler" = true;
          "editor.minimap.enabled" = false;
          "window.titleBarStyle" = "native";
          "editor.scrollbar.vertical" = "hidden";
          "explorer.sortOrder" = "foldersNestsFiles";
          "explorer.fileNesting.patterns" = {
            "package.json" =
              ".eslint*, eslint.config.*, prettier*, tsconfig*, vite*, pnpm-*, bun.lockb, nest*, package-lock*";
            "tailwind.config.*" = "tailwind.config*, postcss.config*";
            ".env.local" = ".env*";
            ".env" = ".env*";
          };
          "explorer.fileNesting.enabled" = true;
          "workbench.statusBar.visible" = false;
          "liveServer.settings.donotShowInfoMsg" = true;
          "window.menuBarVisibility" = "toggle";
          "files.autoSave" = "onFocusChange";
        }
        // lib.optionalAttrs (!hasStylix) {
          "editor.fontFamily" = fontName;
          "terminal.integrated.fontFamily" = fontName;
        };
        extensions = with pkgs.vscode-extensions; [
          dbaeumer.vscode-eslint
          ritwickdey.liveserver
          yzhang.markdown-all-in-one
          continue.continue
        ];
      };
    };
    programs.zed-editor = lib.mkIf cfgWs.enableZed {
      enable = true;
      extensions = [
        "nix"
        "biome"
        "toml"
        "sql"
        "php"
        "latex"
      ];
      userSettings = {
        autosave = "on_focus_change";
        inlay_hints.enabled = true;
        indent_guides.coloring = "indent_aware";
        telemetry = {
          diagnostics = false;
          metrics = false;
        };
      }
      // lib.optionalAttrs (!hasStylix) {
        buffer_font_family = fontName;
        ui_font_family = fontName;
        terminal.font_family = fontName;
      };
    };
  }
]
