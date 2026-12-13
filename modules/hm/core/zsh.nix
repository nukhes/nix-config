{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux system;
  inherit (config.my) locale network;
  agenixBin = lib.getExe' inputs.agenix.packages.${system}.default "agenix";
  x200Ip = network.hosts.x200.tailscaleIp or "";
  ff = type: key: { inherit type key; };

  linuxFunctions = ''
    rebuild() { sudo nixos-rebuild switch --flake "$NIX_CONFIG_DIR#''${1:-$HOST}"; }

    remote-rebuild() {
      (( $# < 2 )) && { print -u2 "usage: remote-rebuild <host> <user@target>"; return 1; }
      (cd "$NIX_CONFIG_DIR" && nixos-rebuild switch --flake ".#$1" --target-host "$2")
    }

    upgrade() {
      (
        cd "$NIX_CONFIG_DIR" || return 1
        nix flake update || return 1
        if sudo nixos-rebuild switch --flake ".#$HOST"; then
          sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +2 && sudo nix-store --gc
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

    nixfmt-run() { (cd "$NIX_CONFIG_DIR" && nix run nixpkgs#statix -- fix . && find . -name '*.nix' -exec nixfmt {} +); }

    _agenix() { (cd "$NIX_CONFIG_DIR" && AGENIX_RULES="''${AGENIX_RULES:-$NIX_CONFIG_DIR/agenix-rules.nix}" ${agenixBin} "$@"); }
    agenix-add() { _agenix --edit "$@"; }
    agenix-rekey() { _agenix --rekey; }
  '';
in
{
  home = {
    packages = [
      pkgs.eza
      pkgs.bat
      pkgs.ripgrep
      pkgs.jq
      pkgs.typst
      pkgs.dust
    ]
    ++ lib.optionals isLinux [
      pkgs.xclip
      pkgs.cargo
      pkgs.gcc
      pkgs.rustc
      pkgs.lua
      pkgs.luarocks
      pkgs.btop
      pkgs.tectonic
      pkgs.wget
      pkgs.nixfmt
      pkgs.duckdb
      pkgs.android-tools
      pkgs.nmap
      pkgs.fping
      pkgs.mosh
      pkgs.xpra
    ];

    # On Linux, ZDOTDIR is exported via NixOS /etc/zshenv so ~/.zshenv is unnecessary.
    file = lib.mkIf isLinux { ".zshenv".enable = lib.mkForce false; };

    shellAliases = {
      ls = "eza --icons --color=always --group-directories-first";
      ll = "eza -la --icons --octal-permissions --group-directories-first";
      lt = "eza --tree --level=2";
      cat = "bat --plain";
      nv = ''nvim "$NIX_CONFIG_DIR"'';
      wttr = ''curl -s "wttr.in/${locale.weatherLocation}"'';
    }
    // lib.optionalAttrs isLinux (
      {
        bye = ''DISPLAY="''${DISPLAY:-:0}" xset dpms force off'';
        noise = "play -n synth brownnoise mix synth sine amod 0.1";
        cleanup = "sudo nix-collect-garbage -d && sudo nix-store --optimise -v";
      }
      // lib.optionalAttrs (x200Ip != "") {
        remote_rebuild_x200 = "remote-rebuild x200 root@${x200Ip}";
      }
    );
  };

  programs = {
    zsh = {
      enable = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;
      autocd = true;
      defaultKeymap = "emacs";

      history = {
        path = "${config.xdg.stateHome}/zsh/history";
        size = 50000;
        extended = true;
        ignoreAllDups = true;
      };

      completionInit = ''
        mkdir -p "${config.xdg.cacheHome}/zsh"
        autoload -Uz compinit
        compinit -d "${config.xdg.cacheHome}/zsh/zcompdump"
        zstyle ':completion:*' menu select
        zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
        zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
      '';

      initContent = ''
        setopt interactive_comments hist_reduce_blanks hist_verify auto_pushd pushd_ignore_dups prompt_subst

        autoload -Uz vcs_info
        precmd() { vcs_info }
        zstyle ':vcs_info:git:*' formats ' %F{magenta}(%b)%f'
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

    fzf.enable = true;
    zoxide.enable = true;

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
          (ff "os" "os  ")
          (ff "kernel" "ker ")
          (ff "uptime" "up  ")
          (ff "packages" "pkgs")
          (ff "wm" "wm  ")
          (ff "terminal" "term")
          (ff "memory" "mem ")
          "break"
          "colors"
        ];
      };
    };
  };
}
