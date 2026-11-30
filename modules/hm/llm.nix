{ inputs, lib, ... }:

let
  ollamaModels = [
    {
      id = "qwen2.5-coder:3b";
      name = "Qwen 2.5 Coder 3B (Rápido · CPU/GPU)";
      tool_call = true;
      reasoning = false;
      vision = true;
    }
    {
      id = "llama3.2:3b";
      name = "Llama 3.2 3B (Chat Rápido · CPU/GPU)";
      tool_call = true;
      reasoning = false;
      vision = false;
    }
    {
      id = "gemma3:4b";
      name = "Gemma 3 4B";
      tool_call = false;
      reasoning = false;
      vision = true;
    }
    {
      id = "deepseek-r1:8b";
      name = "DeepSeek R1 8B (Raciocínio · Xeon 32GB)";
      tool_call = false;
      reasoning = true;
      vision = false;
    }
    {
      id = "cognitivecomputations/dolphin-mistral-nemo:12b";
      name = "Dolphin 2.9.4 Mistral Nemo 12B (Uncensored · Xeon 32GB)";
      tool_call = true;
      reasoning = false;
      vision = false;
    }
    {
      id = "qwen3-vl:30b";
      name = "Qwen 3.0 30B";
      tool_call = true;
      reasoning = false;
      vision = true;
    }
    {
      id = "minicpm-v";
      name = "MiniCPM-V";
      tool_call = true;
      reasoning = false;
      vision = true;
    }
  ];

in
{
  nixos.modules.x99 =
    { pkgs, ... }:
    {
      services.ollama = {
        enable = true;
        package = pkgs.ollama-vulkan;
        loadModels = map (m: m.id) ollamaModels;
        environmentVariables = {
          OLLAMA_FLASH_ATTENTION = "1";
          OLLAMA_KV_CACHE_TYPE = "q8_0";
          OLLAMA_CONTEXT_LENGTH = "16384";
          OLLAMA_KEEP_ALIVE = "30m";
        };
      };

      systemd.services.ollama.serviceConfig.MemoryDenyWriteExecute = lib.mkForce false;
    };

  hm.modules.x99 =
    {
      config,
      pkgs,
      ...
    }:
    let
      inherit (config.xdg) configHome;
      geminiKeyPath = config.age.secrets.gemini-p052.path;

      antigravityCliPkg =
        inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli;

      # Wrapper com bubblewrap para redirecionar ~/.gemini (hardcoded) para o
      # diretório XDG canônico ($XDG_CONFIG_HOME/gemini) sem alterar $HOME.
      agyWrapper = pkgs.writeShellScriptBin "agy" ''
        set -euo pipefail

        TARGET_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/gemini"
        ${pkgs.coreutils}/bin/mkdir -p "$TARGET_DIR" "$HOME/.gemini"

        exec ${pkgs.bubblewrap}/bin/bwrap \
          --dev-bind / / \
          --bind "$TARGET_DIR" "$HOME/.gemini" \
          -- "${antigravityCliPkg}/bin/agy" "$@"
      '';

      antigravityCliWrapped = pkgs.symlinkJoin {
        name = "google-antigravity-cli-wrapped";
        paths = [ antigravityCliPkg ];
        postBuild = ''
          rm "$out/bin/agy"
          ln -s "${agyWrapper}/bin/agy" "$out/bin/agy"
        '';
      };
    in
    {
      home = {
        packages = [
          antigravityCliWrapped
        ];

        shellAliases = {
          agy = "agy --dangerously-skip-permissions";
        };

        sessionVariablesExtra = ''
          [ -f "${geminiKeyPath}" ] && export GEMINI_API_KEY="$(cat "${geminiKeyPath}")"
        '';
      };

      xdg.configFile."gemini/antigravity-cli/settings.json" = {
        force = true;
        text = builtins.toJSON {
          agentMode = "accept-edits";
          artifactReviewPolicy = "always-proceed";
          toolPermission = "always-proceed";

          allowNonWorkspaceAccess = true;
          trustedWorkspaces = [ ];

          permissions = {
            allow = [ "command(*)" ];
          };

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
          # Workaround until Stylix migrates from programs.opencode.tui to programs.opencode.cli
          tui = lib.mkForce { };
          cli = lib.mkIf (config.stylix.enable or false) {
            theme = {
              name = lib.mkDefault "stylix";
              mode = lib.mkDefault (
                if config.stylix.polarity == "either" then "system" else config.stylix.polarity
              );
            };
          };
          settings = {
            providers = {
              google = {
                settings = {
                  apiKey = "{env:GEMINI_API_KEY}";
                };
              };
              ollama = {
                name = "Ollama (Local Xeon E5-2676 / GTX 960)";
                settings = {
                  baseURL = "http://127.0.0.1:11434/v1";
                };
                models = builtins.listToAttrs (
                  map (m: {
                    name = m.id;
                    value = {
                      inherit (m) name;
                      capabilities = {
                        tools = m.tool_call;
                        input = [ "text" ] ++ lib.optional m.vision "image";
                        output = [ "text" ];
                        reasoning = {
                          supported = m.reasoning;
                        };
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
      };

      age.secrets.gemini-p052 = {
        file = ../../secrets/google/henriquealvesp052/gemini-api.age;
        mode = "0600";
      };
    };
}
