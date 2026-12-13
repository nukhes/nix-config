{
  config,
  inputs,
  lib,
  pkgs,
  secretsPath,
  libPath,
  ...
}:

let
  inherit (config.xdg) configHome;
  ollamaModels = import "${libPath}/ollama-models.nix";
  geminiSecret = "${secretsPath}/google/henriquealvesp052/gemini-api.age";
  nvidiaSecret = "${secretsPath}/nvidia/nv-api.age";
  hasGeminiSecret = builtins.pathExists geminiSecret;
  hasNvidiaSecret = builtins.pathExists nvidiaSecret;
  geminiKeyPath = config.age.secrets.gemini-p052.path;
  nvidiaKeyPath = config.age.secrets.nv-api.path;

  antigravityCliPkg =
    inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli;

  agyWrapper = pkgs.writeShellApplication {
    name = "agy";
    runtimeInputs = [
      pkgs.bubblewrap
      pkgs.coreutils
    ];
    text = ''
      target_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/gemini"
      mkdir -p "$target_dir" "$HOME/.gemini"
      exec bwrap \
        --die-with-parent \
        --dev-bind / / \
        --bind "$target_dir" "$HOME/.gemini" \
        -- "${antigravityCliPkg}/bin/agy" "$@"
    '';
  };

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
    packages = [ antigravityCliWrapped ];

    shellAliases.agy = "agy --dangerously-skip-permissions";

    sessionVariablesExtra = lib.concatStringsSep "\n" (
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

  age.secrets.gemini-p052 = lib.mkIf hasGeminiSecret {
    file = geminiSecret;
    mode = "0600";
  };

  age.secrets.nv-api = lib.mkIf hasNvidiaSecret {
    file = nvidiaSecret;
    path = "${configHome}/nvidia/agent.env";
    mode = "0600";
  };
}
