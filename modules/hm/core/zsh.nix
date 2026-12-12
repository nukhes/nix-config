{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  inherit (config.my) locale network;
  agenixBin = lib.getExe' inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default "agenix";
  x200Ip = network.hosts.x200.tailscaleIp or "";

  commonAliases = {
    ls = "eza --icons --color=always --group-directories-first";
    ll = "eza -la --icons --octal-permissions --group-directories-first";
    lt = "eza --tree --level=2";
    cat = "bat --plain";
    nv = ''nvim "$NIX_CONFIG_DIR"'';
    wttr = ''curl -s "wttr.in/${locale.weatherLocation}"'';
  };

  linuxAliases = {
    bye = ''DISPLAY="''${DISPLAY:-:0}" xset dpms force off'';
    noise = "play -n synth brownnoise mix synth sine amod 0.1";
    cleanup = "sudo nix-collect-garbage -d && sudo nix-store --optimise -v";
  }
  // lib.optionalAttrs (x200Ip != "") {
    remote_rebuild_x200 = "remote-rebuild x200 root@${x200Ip}";
  };

  linuxFunctions = ''
    rebuild() {
      local host="''${1:-$HOST}"
      sudo nixos-rebuild switch --flake "$NIX_CONFIG_DIR#$host"
    }

    remote-rebuild() {
      if (( $# < 2 )); then
        print -u2 "usage: remote-rebuild <host> <user@target>"
        return 1
      fi
      (
        cd "$NIX_CONFIG_DIR" || return 1
        nixos-rebuild switch --flake ".#$1" --target-host "$2"
      )
    }

    upgrade() {
      (
        cd "$NIX_CONFIG_DIR" || return 1
        nix flake update || return 1
        if sudo nixos-rebuild switch --flake ".#$HOST"; then
          sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +2 &&
            sudo nix-store --gc
        else
          if git checkout -- flake.lock; then
            print -u2 -P '%F{red}[upgrade] Erro no rebuild! flake.lock foi revertido (git checkout -- flake.lock).%f'
          else
            print -u2 -P '%F{red}[upgrade] Erro no rebuild e falha ao reverter flake.lock!%f'
          fi
          return 1
        fi
      )
    }

    nixfmt-run() {
      (
        cd "$NIX_CONFIG_DIR" || return 1
        nix run nixpkgs#statix -- fix . &&
          find . -name '*.nix' -exec nixfmt {} +
      )
    }

    agenix-add() {
      (
        cd "$NIX_CONFIG_DIR" || return 1
        AGENIX_RULES="''${AGENIX_RULES:-$NIX_CONFIG_DIR/agenix-rules.nix}" ${agenixBin} --edit "$@"
      )
    }

    agenix-rekey() {
      (
        cd "$NIX_CONFIG_DIR" || return 1
        AGENIX_RULES="''${AGENIX_RULES:-$NIX_CONFIG_DIR/agenix-rules.nix}" ${agenixBin} --rekey
      )
    }
  '';
in
{
  home = {
    packages =
      with pkgs;
      [
        eza
        bat
        ripgrep
        jq
        typst
        dust
      ]
      ++ lib.optionals isLinux [
        xclip
        cargo
        gcc
        rustc
        lua
        luarocks
        btop
        tectonic
        wget
        nixfmt
        duckdb
        android-tools
        nmap
        fping
        mosh
        xpra
      ];

    # On Linux, ZDOTDIR is exported via NixOS /etc/zshenv so ~/.zshenv is unnecessary.
    file = lib.mkIf isLinux {
      ".zshenv".enable = lib.mkForce false;
    };

    shellAliases = commonAliases // lib.optionalAttrs isLinux linuxAliases;
  };

  programs = {
    zsh = {
      enable = true;
      dotDir = "${config.xdg.configHome}/zsh";
      enableCompletion = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;
      autocd = true;
      defaultKeymap = "emacs";

      history = {
        path = "${config.xdg.stateHome}/zsh/history";
        size = 50000;
        save = 50000;
        extended = true;
        ignoreDups = true;
        ignoreAllDups = true;
        ignoreSpace = true;
        share = true;
      };

      completionInit = ''
        mkdir -p "${config.xdg.cacheHome}/zsh" "${config.xdg.stateHome}/zsh"
        autoload -Uz compinit
        compinit -d "${config.xdg.cacheHome}/zsh/zcompdump"
        zstyle ':completion:*' menu select
        zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
        zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
      '';

      initContent = ''
        setopt interactive_comments
        setopt hist_reduce_blanks
        setopt hist_verify
        setopt auto_pushd
        setopt pushd_ignore_dups

        autoload -Uz vcs_info
        precmd() { vcs_info }
        zstyle ':vcs_info:git:*' formats ' %F{magenta}(%b)%f'
        setopt prompt_subst
        PROMPT='%F{blue}%~%f''${vcs_info_msg_0_} %(?.%F{green}.%F{red})❯%f '

        zmodload zsh/terminfo 2>/dev/null || true
        [[ -n "''${terminfo[khome]:-}" ]] && bindkey "''${terminfo[khome]}" beginning-of-line
        [[ -n "''${terminfo[kend]:-}"  ]] && bindkey "''${terminfo[kend]}"  end-of-line
        [[ -n "''${terminfo[kdch1]:-}" ]] && bindkey "''${terminfo[kdch1]}" delete-char
        bindkey '^[[H' beginning-of-line
        bindkey '^[[F' end-of-line
        bindkey '^[[3~' delete-char
        bindkey '^[[1;5C' forward-word
        bindkey '^[[1;5D' backward-word
        bindkey '^[[A' history-beginning-search-backward
        bindkey '^[[B' history-beginning-search-forward
      ''
      + lib.optionalString isLinux linuxFunctions;
    };

    fzf = {
      enable = true;
      enableZshIntegration = true;
    };

    zoxide = {
      enable = true;
      enableZshIntegration = true;
    };

    qalculate = {
      enable = true;
      settings = {
        General = {
          colorize = 1;
          precision = 10;
          save_definitions_on_exit = 0;
          save_mode_on_exit = 1;
        };
        Mode = {
          angle_unit = 1;
          calculate_as_you_type = 1;
          max_deci = -1;
          min_deci = 0;
          number_base = 10;
        };
      };
    };

    fastfetch = {
      enable = true;
      settings = {
        display = {
          separator = " ";
          color = {
            keys = "blue";
            title = "magenta";
          };
        };
        modules = [
          "title"
          {
            type = "os";
            key = "os  ";
          }
          {
            type = "kernel";
            key = "ker ";
          }
          {
            type = "uptime";
            key = "up  ";
          }
          {
            type = "packages";
            key = "pkgs";
          }
          {
            type = "wm";
            key = "wm  ";
          }
          {
            type = "terminal";
            key = "term";
          }
          {
            type = "memory";
            key = "mem ";
          }
          "break"
          "colors"
        ];
      };
    };
  };
}
