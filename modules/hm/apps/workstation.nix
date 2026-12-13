{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux isx86_64;
  cfg = config.my.workstation;
in
{
  options.my.workstation = {
    enableZed = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install Zed editor (requires Vulkan on Linux; disable on legacy GPUs like X200).";
    };
    enableQgis = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install QGIS with Python data science extras.";
    };
  };

  config = {
    home.packages =
      lib.optionals isLinux [
        pkgs.electrum
        pkgs.veracrypt
      ]
      ++ lib.optional (isLinux && isx86_64) (pkgs.callPackage ../../../pkgs/balena-etcher.nix { })
      ++ lib.optional (isLinux && cfg.enableQgis) (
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
      # Bundled Copilot SDK runtime (runtime.node) dlopen()s libssl.so.3/libcrypto.so.3
      # at runtime, which autoPatchelfHook cannot discover from DT_NEEDED alone.
      package = lib.mkIf isLinux (
        pkgs.vscode.overrideAttrs (old: {
          appendRunpaths = (old.appendRunpaths or [ ]) ++ [
            "${lib.getLib pkgs.openssl}/lib"
          ];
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
          "[jsonc]".editor.defaultFormatter = "vscode.json-language-features";
          "[json]".editor.defaultFormatter = "vscode.json-language-features";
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
        };
        extensions = with pkgs.vscode-extensions; [
          dbaeumer.vscode-eslint
          ritwickdey.liveserver
          yzhang.markdown-all-in-one
          continue.continue
        ];
      };
    };

    programs.zed-editor = lib.mkIf cfg.enableZed {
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
      };
    };
  };
}
