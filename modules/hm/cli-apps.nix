{
  config,
  inputs,
  lib,
  pkgs,
  secretsPath,
  binPath,
  libPath,
  osConfig ? null,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) system;
  inherit (config.xdg) configHome dataHome;
  inherit (config.my) user locale;
  isNixos = config.my.platform == "nixos";
  isDroid = config.my.platform == "droid";
  isLinuxTarget = isNixos || isDroid;
  os = if osConfig != null then osConfig else { };
  hasOllama = os.services.ollama.enable or false;

  ollamaModels = import "${libPath}/ollama-models.nix";
  cfgPim = config.my.pim;

  # ---------- llm ----------
  geminiSecret = "${secretsPath}/google/henriquealvesp052/gemini-api.age";
  nvidiaSecret = "${secretsPath}/nvidia/nv-api.age";
  hasGeminiSecret = builtins.pathExists geminiSecret;
  hasNvidiaSecret = builtins.pathExists nvidiaSecret;
  geminiKeyPath = config.age.secrets.gemini-p052.path;
  nvidiaKeyPath = config.age.secrets.nv-api.path;

  antigravityCliPkg = inputs.antigravity-nix.packages.${system}.google-antigravity-cli;
  agyWrapper = pkgs.writeShellApplication {
    name = "agy";
    runtimeInputs = [
      pkgs.bubblewrap
      pkgs.coreutils
    ];
    text =
      builtins.replaceStrings
        [
          "@@ANTIGRAVITY_CLI@@"
          "@@XDG_CONFIG_HOME@@"
        ]
        [
          "${antigravityCliPkg}"
          configHome
        ]
        (builtins.readFile "${binPath}/scripts/agy.sh");
  };
  antigravityCliWrapped = pkgs.symlinkJoin {
    name = "google-antigravity-cli-wrapped";
    paths = [ antigravityCliPkg ];
    postBuild = ''
      rm "$out/bin/agy"
      ln -s "${agyWrapper}/bin/agy" "$out/bin/agy"
    '';
  };

  # ---------- rclone / khal ----------
  rcloneSecret = "${secretsPath}/google/common/rclone.age";
  hasRcloneSecret = builtins.pathExists rcloneSecret;
  calDir = "${dataHome}/ics";

  mkMountService =
    remote:
    let
      mountPoint = "/mnt/rclone/${remote}";
    in
    lib.nameValuePair "rclone-mount-${remote}" {
      Unit = {
        Description = "Mount Rclone Remote (${remote})";
        After = [
          "network-online.target"
          "agenix.service"
        ];
        Wants = [ "network-online.target" ];
        ConditionPathExists = "${configHome}/rclone/rclone.conf";
      };
      Service = {
        ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg mountPoint}";
        ExecStart = lib.concatStringsSep " " [
          "${pkgs.rclone}/bin/rclone mount ${remote}: ${lib.escapeShellArg mountPoint}"
          "--vfs-cache-mode writes"
          "--vfs-cache-max-age 24h"
          "--vfs-cache-max-size ${cfgPim.rcloneCacheMaxSize}"
          "--vfs-read-chunk-size 32M"
          "--vfs-read-chunk-size-limit 1G"
          "--dir-cache-time 72h"
          "--buffer-size 8M"
          "--timeout 5m"
          "--contimeout 30s"
          "--low-level-retries 10"
          "--no-modtime"
        ];
        ExecStop = "-/run/wrappers/bin/fusermount3 -uz ${lib.escapeShellArg mountPoint}";
        Restart = "on-failure";
        RestartSec = "10s";
      };
      Install.WantedBy = [ "default.target" ];
    };
in
lib.mkMerge [

  # llm clis and secrets shared across nixos and nix-on-droid
  (lib.mkIf isLinuxTarget {
    home.sessionVariablesExtra = lib.concatStringsSep "\n" (
      lib.optional hasGeminiSecret ''
        [ -f "${geminiKeyPath}" ] && export GEMINI_API_KEY="$(cat "${geminiKeyPath}")"
      ''
      ++ lib.optional hasNvidiaSecret ''
        if [ -f "${nvidiaKeyPath}" ]; then
          _nv_val="$(cat "${nvidiaKeyPath}")"
          case "$_nv_val" in
            NVIDIA_API_KEY=*) export "$_nv_val" ;;
            *) export NVIDIA_API_KEY="$_nv_val" ;;
          esac
          unset _nv_val
        fi
      ''
    );

    programs = {
      claude-code = {
        enable = true;
        configDir = "${configHome}/claude";
      };
      opencode = {
        enable = true;
        enableMcpIntegration = true;
        validateFiles = {
          config = true;
          cli = true;
        };
        tui = lib.mkForce { };
        cli = lib.mkIf (config.stylix.enable or false) {
          theme = {
            name = lib.mkDefault "stylix";
            mode = lib.mkDefault (
              if config.stylix.polarity == "either" then "system" else config.stylix.polarity
            );
          };
        };
        settings.providers = {
          google.settings.apiKey = "{env:GEMINI_API_KEY}";
          nvidia = {
            package = "@ai-sdk/openai-compatible";
            name = "NVIDIA";
            settings = {
              baseURL = "https://nvidia.com";
              apiKey = "{env:NVIDIA_API_KEY}";
            };
            models = {
              "nvidia/nemotron-3.5-super-vl-120b-a12b" = {
                name = "nvidia/nemotron-3.5-super-vl-120b-a12b";
                capabilities = {
                  tools = true;
                  input = [
                    "text"
                    "image"
                  ];
                  output = [ "text" ];
                  reasoning.supported = true;
                };
              };
            };
          };
        }
        // lib.optionalAttrs hasOllama {
          ollama = {
            name = "Ollama (Local)";
            settings.baseURL = "http://127.0.0.1:11434/v1";
            models = builtins.listToAttrs (
              map (m: {
                name = m.id;
                value = {
                  inherit (m) name;
                  capabilities = {
                    tools = m.tool_call;
                    input = [ "text" ] ++ lib.optional m.vision "image";
                    output = [ "text" ];
                    reasoning.supported = m.reasoning;
                  };
                  limit = {
                    context = 16384;
                    output = 8192;
                  };
                };
              }) ollamaModels
            );
          };
        };
      };
    };

    age.secrets =
      lib.optionalAttrs hasGeminiSecret {
        gemini-p052 = {
          file = geminiSecret;
          mode = "0600";
        };
      }
      // lib.optionalAttrs hasNvidiaSecret {
        nv-api = {
          file = nvidiaSecret;
          path = "${configHome}/nvidia/agent.env";
          mode = "0600";
        };
      };
  })

  # antigravity-cli (requires bubblewrap and nixos binary)
  (lib.mkIf isNixos {
    home = {
      packages = [ antigravityCliWrapped ];
      shellAliases.agy = "agy --dangerously-skip-permissions";
    };
    xdg.configFile."gemini/antigravity-cli/settings.json" = {
      force = true;
      text = builtins.toJSON {
        agentMode = "accept-edits";
        artifactReviewPolicy = "always-proceed";
        toolPermission = "always-proceed";
        allowNonWorkspaceAccess = true;
        trustedWorkspaces = [ ];
        permissions.allow = [ "command(*)" ];
        editor = "vim";
        editorMode = "vim";
        enableTelemetry = false;
        model = "Claude Opus 4.6 (Thinking)";
        runningLightSpeed = "off";
        showFeedbackSurvey = false;
        showTips = false;
        verbosity = "low";
      };
    };
  })

  # rclone shared across nixos and nix-on-droid
  (lib.mkIf isLinuxTarget {
    home.packages = [ pkgs.rclone ];
    age.secrets = lib.optionalAttrs hasRcloneSecret {
      rclone = {
        file = rcloneSecret;
        path = "${configHome}/rclone/rclone.conf";
        mode = "0600";
      };
    };
  })

  # khal, rclone fuse mounts, and local backup alias (nixos only)
  (lib.mkIf isNixos {
    home = {
      packages = [ pkgs.khal ];
      shellAliases.bkp-acervo = "rclone copy /mnt/kootion512/var/acervo p052_obscure:acervo --progress --transfers=4 --drive-chunk-size=64M";
    };
    xdg.configFile."khal/config".text = ''
      [calendars]
      [[unicamp]]
      path = ${calDir}/*
      type = discover
      [default]
      default_calendar = ${user.academicEmail}
      [locale]
      local_timezone = ${locale.timeZone}
      default_timezone = ${locale.timeZone}
      timeformat = %H:%M
      dateformat = %d/%m/%Y
      longdateformat = %d/%m/%Y
    '';
    systemd.user.services = lib.optionalAttrs hasRcloneSecret (
      builtins.listToAttrs (map mkMountService cfgPim.rcloneRemotes)
    );
  })
]
