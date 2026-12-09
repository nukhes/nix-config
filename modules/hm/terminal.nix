_:

{
  hm.modules.common =
    {
      config,
      pkgs,
      lib,
      ...
    }:

    let
      inherit (pkgs.stdenv.hostPlatform) isLinux;
      nixConfigDir = config.home.sessionVariables.NIX_CONFIG_DIR;

      gitAliases = {
        gs = "git status";
        gss = "git status -s";
        ga = "git add";
        gaa = "git add --all";
        gc = "git commit";
        gcm = "git commit -m";
        gca = "git commit --amend";
        gp = "git push";
        gpl = "git pull";
        gpo = "git push origin HEAD";
        gl = "git log --oneline --graph --decorate --all";
        gd = "git diff";
        gds = "git diff --staged";
        gb = "git branch";
        gba = "git branch -a";
        gco = "git checkout";
        gcb = "git checkout -b";
        gcp = "git cherry-pick";
        gr = "git restore";
      };

      commonAliases = {
        ls = "eza --icons --color=always --group-directories-first";
        ll = "eza -la --icons --octal-permissions --group-directories-first";
        lt = "eza --tree --level=2";
        cat = "bat --plain";
        hl = "hledger";
        hln = "hledger balance assets --forecast=thismonth -e tomorrow";
        nv = ''nvim "$NIX_CONFIG_DIR"'';
        wttr = ''curl -s "wttr.in/Barao_Geraldo"'';
      };

      linuxAliases = {
        bye = "DISPLAY=:0 xset dpms force off";
        noise = "play -n synth brownnoise mix synth sine amod 0.1";
        cleanup = "sudo nix-collect-garbage -d && sudo nix-store --optimise -v";
        remote_rebuild_x200 = "remote-rebuild x200 root@100.121.63.42";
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
              nix run nixpkgs#nixfmt-tree -- .
          )
        }

        agenix-add() {
          (
            cd "$NIX_CONFIG_DIR" || return 1
            nix run github:ryantm/agenix -- --edit "$@"
          )
        }

        agenix-rekey() {
          (
            cd "$NIX_CONFIG_DIR" || return 1
            nix run github:ryantm/agenix -- --rekey
          )
        }
      '';

      mountKindle = pkgs.writeShellApplication {
        name = "mount_kindle";

        runtimeInputs = [
          pkgs.coreutils
          pkgs.sshfs
          pkgs.thunar
          pkgs.util-linux
        ];

        text = ''
          ip="''${1:-''${KINDLE_IP:-}}"
          mount_dir="''${XDG_RUNTIME_DIR:-/tmp}/kindle"

          mkdir -p "$mount_dir"

          if ! mountpoint -q "$mount_dir"; then
            if [ -z "$ip" ]; then
              echo "usage: mount_kindle <ip>" >&2
              exit 1
            fi
            sshfs -p 2222 "root@$ip:/mnt/us/" "$mount_dir"
          fi

          nohup thunar "$mount_dir" >/dev/null 2>&1 &
        '';
      };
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
            ncdu
          ]
          ++ lib.optionals isLinux [
            xclip
            mountKindle
            cargo
            gcc
            rustc
            lua
            luarocks
            btop
            tectonic
            dust
            wget
            nixfmt
            duckdb
            tailscale
            android-tools
            nmap
            fping
            mosh
            xpra
          ];

        # On Linux, ZDOTDIR is exported globally via NixOS /etc/zshenv so ~/.zshenv is unnecessary.
        file = lib.mkIf isLinux {
          ".zshenv".enable = lib.mkForce false;
        };

        shellAliases = commonAliases // gitAliases // lib.optionalAttrs isLinux linuxAliases;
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

        git = {
          enable = true;
          lfs.enable = true;
          settings = {
            user.name = "Pedro Henrique";
            user.email = "79018158+nukhes@users.noreply.github.com";
            init.defaultBranch = "main";
            pull.rebase = false;
            rebase.autoStash = true;
          };
          includes = [
            {
              condition = "gitdir:${nixConfigDir}/";
              contents = {
                core = {
                  hooksPath = ".githooks";
                };
              };
            }
          ];
        };

        gh.enable = true;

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
    };
}
