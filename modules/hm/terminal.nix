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
      inherit (config.home) homeDirectory;
      inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;

      nixAliases = {
        remote_rebuild_x200 = "cd ~/.nix-config && nixos-rebuild switch --flake .#x200 --target-host root@100.121.63.42";
        noise = "play -n synth brownnoise mix synth sine amod 0.1";
        rebuild = "sudo nixos-rebuild switch --flake ${homeDirectory}/.nix-config#$(hostname)";
        cleanup = "sudo nix-collect-garbage -d && sudo nix-store --optimise -v";
        upgrade = lib.concatStringsSep " " [
          "cd ${homeDirectory}/.nix-config"
          "&& nix flake update"
          "&& if sudo nixos-rebuild switch --flake .#$(hostname); then"
          "sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +2"
          "&& sudo nix-store --gc;"
          "else"
          "if git checkout -- flake.lock; then"
          ''printf '\n\033[1;31m[upgrade] Erro no rebuild! flake.lock foi revertido (git checkout -- flake.lock).\033[0m\n' >&2;''
          "else"
          ''printf '\n\033[1;31m[upgrade] Erro no rebuild e falha ao reverter flake.lock!\033[0m\n' >&2;''
          "fi;"
          "false;"
          "fi"
        ];
        agenix-add = "nix run github:ryantm/agenix -- --edit";
        agenix-rekey = "nix run github:ryantm/agenix -- --rekey";
        nixfmt-run = "cd ~/.nix-config && nix run nixpkgs#statix -- fix . && nix run nixpkgs#nixfmt-tree -- .";
      };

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

      aliases = {
        ls = "eza --icons --color=always --group-directories-first";
        ll = "eza -la --icons --octal-permissions --group-directories-first";
        lt = "eza --tree --level=2";
        cat = "bat --plain";
        hl = "hledger";
        hln = "hledger balance assets --forecast=thismonth -e tomorrow";
        nv = "vim ~/.nix-config";
        bye = "DISPLAY=:0 xset dpms force off";
        wttr = "curl -s \"wttr.in/Barao_Geraldo\"";
      };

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
      home.packages =
        with pkgs;
        [
          fzf
          eza
          zoxide
          bat
          ripgrep
          jq
          xclip
          typst
        ]
        ++ lib.optionals isLinux [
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

      home.shellAliases = aliases // gitAliases // (lib.optionalAttrs isLinux nixAliases);

      programs = {
        zsh.enable = lib.mkIf isDarwin true;

        bash = {
          enable = lib.mkIf isLinux true;
          historyFile = "${config.xdg.stateHome}/bash/history";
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
              condition = "gitdir:${homeDirectory}/.nix-config/";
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
