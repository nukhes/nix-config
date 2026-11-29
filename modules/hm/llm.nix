{ inputs, lib, ... }:

let
  # ============================================================================
  # Catálogo Único de Modelos (Single Source of Truth · exclusivo do host x99)
  # Alterar aqui sincroniza automaticamente:
  #   1. O serviço NixOS do Ollama (download automático via loadModels)
  #   2. A config declarativa do ai-repl (~/.config/ai-repl/config.toml)
  #   3. O OpenCode (~/.config/opencode/opencode.json · providers ollama & google)
  # ============================================================================
  defaultGeminiModel = "gemini-3.8-flash";

  ollamaModels = [
    {
      id = "qwen2.5-coder:3b";
      name = "Qwen 2.5 Coder 3B (Rápido · CPU/GPU)";
      desc = "multimodal";
      tool_call = true;
      reasoning = false;
      vision = true;
    }
    {
      id = "llama3.2:3b";
      name = "Llama 3.2 3B (Chat Rápido · CPU/GPU)";
      desc = "chat ultra-rápido";
      tool_call = true;
      reasoning = false;
      vision = false;
    }
    {
      id = "gemma3:4b";
      name = "Gemma 3 4B";
      desc = "visao e ocr";
      tool_call = false;
      reasoning = false;
      vision = true;
    }
    {
      id = "deepseek-r1:8b";
      name = "DeepSeek R1 8B (Raciocínio · Xeon 32GB)";
      desc = "thinking";
      tool_call = false;
      reasoning = true;
      vision = false;
    }
    {
      id = "cognitivecomputations/dolphin-mistral-nemo:12b";
      name = "Dolphin 2.9.4 Mistral Nemo 12B (Uncensored · Xeon 32GB)";
      desc = "uncensored";
      tool_call = true;
      reasoning = false;
      vision = false;
    }
    {
      id = "qwen3-vl:30b";
      name = "Qwen 3.0 30B";
      desc = "multimodal";
      tool_call = true;
      reasoning = false;
      vision = true;
    }
    {
      id = "minicpm-v";
      name = "MiniCPM-V";
      desc = "alta eficiência, multimodal";
      tool_call = true;
      reasoning = false;
      vision = true;
    }
  ];

  geminiModels = [
    {
      id = "gemini-3.8-flash";
      name = "Gemini 3.8 Flash (Thinking)";
      desc = "cloud · thinking";
    }
  ];
in
{
  # 1. Serviço NixOS (x99): Ollama sincronizado com a lista única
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

  # 2. Home Manager (exclusivo x99): ai-repl, ai-rofi, agy, claude-code & OpenCode
  hm.modules.x99 =
    {
      config,
      pkgs,
      ...
    }:
    let
      inherit (config.xdg) configHome;
      geminiKeyPath = config.age.secrets.gemini-p052.path;
      tomlFormat = pkgs.formats.toml { };

      ai-repl = pkgs.writeShellApplication {
        name = "ai-repl";
        runtimeInputs = with pkgs; [
          fzf
          maim
          xclip
        ];
        text = ''
          exec ${pkgs.python3}/bin/python3 ${./ai-repl/ai-repl.py} "$@"
        '';
      };

      ai-rofi = pkgs.writeShellApplication {
        name = "ai-rofi";
        runtimeInputs = with pkgs; [
          rofi
          alacritty
        ];
        text = ''
          prompt="$(rofi -dmenu -p "ai:" -lines 0)" || exit 0
          if [ -n "$prompt" ]; then
            exec alacritty --class ai-repl -T "ai-repl" -e ${lib.getExe ai-repl} -- "$prompt"
          else
            exec alacritty --class ai-repl -T "ai-repl" -e ${lib.getExe ai-repl}
          fi
        '';
      };

      aiReplConfig = tomlFormat.generate "ai-repl-config.toml" {
        default_model = "google/${defaultGeminiModel}";
        show_thinking = false;

        providers = {
          ollama = {
            api = "ollama";
            base_url = "http://127.0.0.1:11434";
            base_url_env = "OLLAMA_HOST";
            default_profile = "cpu";
            timeout = 600;
            fallback_models = map (m: {
              inherit (m) id desc;
            }) ollamaModels;
            profiles = {
              cpu = {
                label = "cpu (Xeon E5-2676 v3 · 12t, 32GB)";
                extra_body.options = {
                  num_gpu = 0;
                  num_thread = 12;
                };
              };
              gpu = {
                label = "gpu (GTX 960 Vulkan + Xeon)";
                extra_body.options = {
                  num_gpu = -1;
                  num_thread = 12;
                };
              };
            };
          };

          google = {
            api = "openai";
            base_url = "https://generativelanguage.googleapis.com/v1beta/openai";
            api_key_env = "GEMINI_API_KEY";
            api_key_file = geminiKeyPath;
            strip_prefix = "models/";
            model_filter = "^gemini-(?!.*(embedding|tts|image|live|audio|transcribe|robotics|computer-use))";
            timeout = 180;
            fallback_models = map (m: {
              inherit (m) id desc;
            }) geminiModels;
            profiles = {
              low = {
                label = "thinking: low";
                extra_body.reasoning_effort = "low";
              };
              medium = {
                label = "thinking: medium";
                extra_body.reasoning_effort = "medium";
              };
              high = {
                label = "thinking: high";
                extra_body.reasoning_effort = "high";
              };
            };
          };
        };
      };
    in
    {
      home = {
        packages = [
          inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
          ai-repl
        ];

        file.".gemini/antigravity-cli/settings.json" = {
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

        shellAliases = {
          agy = "agy --dangerously-skip-permissions";
        };

        sessionVariablesExtra = ''
          [ -f "${geminiKeyPath}" ] && export GEMINI_API_KEY="$(cat "${geminiKeyPath}")"
        '';
      };

      xdg.configFile."ai-repl/config.toml".source = aiReplConfig;

      xsession.windowManager.i3.config = {
        window.commands = [
          {
            criteria = {
              class = "^ai-repl$";
            };
            command = "floating enable, resize set 960 640, move position center";
          }
        ];

        keybindings = lib.mkOptionDefault {
          "Mod4+Shift+g" = "exec --no-startup-id ${lib.getExe ai-rofi}";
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
            model = "google/${defaultGeminiModel}";
            agents.title.model = "google/${defaultGeminiModel}";
            providers = {
              google = {
                settings = {
                  apiKey = "{env:GEMINI_API_KEY}";
                };
                models = builtins.listToAttrs (
                  map (m: {
                    name = m.id;
                    value = {
                      inherit (m) name;
                    };
                  }) geminiModels
                );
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
