{
  config,
  inputs,
  lib,
  pkgs,
  binPath,
  configPath,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) system;
  inherit (config.my) locale network user;
  isNixos = config.my.platform == "nixos";
  isDarwin = config.my.platform == "darwin";
  isDroid = config.my.platform == "droid";
  agenixBin = lib.getExe' inputs.agenix.packages.${system}.default "agenix";
  x200Ip = network.hosts.x200.tailscaleIp or "";

  feed = url: title: tags: { inherit url title tags; };

  mkUpgradeFn =
    {
      rebuildCmd,
      postCmd,
    }:
    ''
      upgrade() {
        (
          cd "$NIX_CONFIG_DIR" || return 1
          nix flake update || return 1
          if ${rebuildCmd}; then
            ${postCmd}
          else
            if git checkout -- flake.lock; then
              print -u2 -P '%F{red}[upgrade] rebuild failed; reverted flake.lock.%f'
            else
              print -u2 -P '%F{red}[upgrade] rebuild failed and could not revert flake.lock.%f'
            fi
            return 1
          fi
        )
      }
    '';

  commonNixFunctions = ''
    nixfmt-run() { (cd "$NIX_CONFIG_DIR" && nix run nixpkgs#statix -- fix . && find . -name '*.nix' -exec nixfmt {} +); }
  '';

  nixosFunctions = ''
    rebuild() { sudo nixos-rebuild switch --flake "$NIX_CONFIG_DIR#''${1:-$HOST}"; }

    remote-rebuild() {
      (( $# < 2 )) && { print -u2 "usage: remote-rebuild <host> <user@target>"; return 1; }
      (cd "$NIX_CONFIG_DIR" && nixos-rebuild switch --flake ".#$1" --target-host "$2")
    }

    ${mkUpgradeFn {
      rebuildCmd = ''sudo nixos-rebuild switch --flake ".#$HOST"'';
      postCmd = "sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +2 && sudo nix-store --gc";
    }}

    _agenix() { (cd "$NIX_CONFIG_DIR" && AGENIX_RULES="''${AGENIX_RULES:-$NIX_CONFIG_DIR/agenix-rules.nix}" ${agenixBin} "$@"); }
    agenix-add() { _agenix --edit "$@"; }
    agenix-rekey() { _agenix --rekey; }
  '';

  agenixMountScript = lib.head (lib.toList config.systemd.user.services.agenix.Service.ExecStart);

  droidFunctions = ''
    rebuild() { nix-on-droid switch --flake "$NIX_CONFIG_DIR#''${1:-default}"; }

    ${mkUpgradeFn {
      rebuildCmd = ''nix-on-droid switch --flake ".#''${1:-default}"'';
      postCmd = "nix-collect-garbage -d";
    }}
  ''
  + lib.optionalString config.age.enable ''
    agenix-decrypt() { ${agenixMountScript}; }
  '';

  rule = mime: use: { inherit mime use; };
in
lib.mkMerge [
  {
    home.username = lib.mkDefault user.name;
    home.homeDirectory = lib.mkDefault (
      if isDarwin then "/Users/${user.name}" else "/home/${user.name}"
    );
    home.sessionVariables = {
      NIX_CONFIG_DIR = "${config.home.homeDirectory}/${user.configDirName}";
      LESSHISTFILE = "-";
      CARGO_HOME = "${config.xdg.dataHome}/cargo";
      GOPATH = "${config.xdg.dataHome}/go";
      RUSTUP_HOME = "${config.xdg.dataHome}/rustup";
      NPM_CONFIG_CACHE = "${config.xdg.cacheHome}/npm";
      NPM_CONFIG_USERCONFIG = "${config.xdg.configHome}/npm/npmrc";
      ANDROID_USER_HOME = "${config.xdg.dataHome}/android";
      WGETRC = "${config.xdg.configHome}/wgetrc";
      PYTHON_HISTORY = "${config.xdg.stateHome}/python_history";
      NODE_REPL_HISTORY = "${config.xdg.stateHome}/node_repl_history";
      SQLITE_HISTORY = "${config.xdg.stateHome}/sqlite_history";
      DOCKER_CONFIG = "${config.xdg.configHome}/docker";
      ELECTRUMDIR = "${config.xdg.dataHome}/electrum";
      CONTINUE_GLOBAL_DIR = "${config.xdg.configHome}/continue";
      COPILOT_HOME = "${config.xdg.configHome}/copilot";
    };
    xdg.enable = true;
    home.preferXdgDirectories = true;
    home.packages = [
      pkgs.eza
      pkgs.bat
      pkgs.ripgrep
      pkgs.jq
      pkgs.typst
      pkgs.dust
      pkgs.rustc
      pkgs.lua
      pkgs.luarocks
      pkgs.tectonic
      pkgs.wget
      pkgs.nixfmt
      pkgs.duckdb
      pkgs.nmap
      pkgs.fping
      pkgs.mosh
      pkgs.ouch
      pkgs.unrar

    ]
    ++ lib.optionals (!isDroid) [
      pkgs.sox
      pkgs.mpv
      pkgs.ani-cli
      pkgs.android-tools
    ]
    ++ lib.optionals (isNixos || isDroid) [
      pkgs.cargo
      pkgs.gcc
      pkgs.btop
    ]
    ++ lib.optionals isNixos [
      pkgs.xclip
      pkgs.xpra
      pkgs.sxiv
    ]
    ++ [
      (pkgs.writeShellApplication {
        name = "kebabify";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnused
          pkgs.iconv
        ];
        text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
          builtins.readFile "${binPath}/scripts/kebabify.sh"
        );
      })
      (pkgs.writeShellApplication {
        name = "normalize-pdfs";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.qpdf
        ];
        text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
          builtins.readFile "${binPath}/scripts/normalize-pdfs.sh"
        );
      })
    ]
    ++ lib.optional isNixos (
      pkgs.writeShellApplication {
        name = "mount_kindle";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.openssh
          pkgs.sshfs
          pkgs.util-linux
          pkgs.xdg-utils
        ];
        text = builtins.replaceStrings [ "#!/usr/bin/env bash\nset -euo pipefail\n" ] [ "" ] (
          builtins.readFile "${binPath}/scripts/mount-kindle.sh"
        );
      }
    );
    home.file = lib.mkIf (isNixos || isDroid) { ".zshenv".enable = lib.mkForce false; };
    home.shellAliases = {
      ls = "eza --icons=auto --color=auto --group-directories-first";
      ll = "eza -la --icons=auto --octal-permissions --group-directories-first";
      lt = "eza --tree --level=2";
      cat = "bat --plain";
      nv = ''nvim "$NIX_CONFIG_DIR"'';
      wttr = ''curl -s "wttr.in/${locale.weatherLocation}"'';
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
    }
    // lib.optionalAttrs isNixos {
      bye = ''DISPLAY="''${DISPLAY:-:0}" xset dpms force off'';
      noise = "play -n synth brownnoise mix synth sine amod 0.1";
      cleanup = "sudo nix-collect-garbage -d && sudo nix-store --optimise -v";
    }
    // lib.optionalAttrs isDroid {
      cleanup = "nix-collect-garbage -d";
    }
    // lib.optionalAttrs (isNixos && x200Ip != "") {
      remote_rebuild_x200 = "remote-rebuild x200 root@${x200Ip}";
    };

    programs.zsh = {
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
        autoload -Uz add-zsh-hook vcs_info
        add-zsh-hook precmd vcs_info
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
      + lib.optionalString (isNixos || isDroid) commonNixFunctions
      + lib.optionalString isNixos nixosFunctions
      + lib.optionalString isDroid droidFunctions;
    };
    programs.qalculate = {
      enable = true;
      settings = {
        General = {
          colorize = 1;
          precision = 10;
          save_definitions_on_exit = 0;
          save_mode_on_exit = 0;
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
    programs.git = {
      enable = true;
      lfs.enable = true;
      settings = {
        user = {
          name = user.fullName;
          email = user.gitEmail;
          signingkey = "~/.ssh/id_ed25519.pub";
        };
        init.defaultBranch = "main";
        pull.rebase = false;
        rebase.autoStash = true;
        gpg.format = "ssh";
        commit.gpgsign = true;
        credential = lib.mkIf (!isDroid) {
          helper = lib.getExe pkgs.git-credential-manager;
          credentialStore = if isDarwin then "keychain" else "secretservice";
        };
      };
      includes = [
        {
          condition = "gitdir:${config.home.sessionVariables.NIX_CONFIG_DIR}/";
          contents.core.hooksPath = ".githooks";
        }
      ];
    };
    programs.neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
      plugins = [
        pkgs.vimPlugins.lualine-nvim
        pkgs.vimPlugins.nvim-web-devicons
        pkgs.vimPlugins.nvim-lspconfig
        pkgs.vimPlugins.nvim-tree-lua
        pkgs.vimPlugins.vim-lastplace
        pkgs.vimPlugins.mini-pairs
        pkgs.vimPlugins.vimwiki
        pkgs.vimPlugins.vimtex
      ];
      extraPackages = [
        pkgs.lua-language-server
        pkgs.pyright
        pkgs.typescript-language-server
        pkgs.nil
      ];
      initLua = builtins.readFile "${configPath}/nvim/init.lua";
    };
    programs.zellij = {
      enable = true;
      enableZshIntegration = !isDroid;
      attachExistingSession = !isDroid;
      settings = {
        mouse_mode = true;
        copy_on_select = true;
        pane_frames = false;
        show_startup_tips = false;
      };
    };
    programs.newsboat = {
      enable = true;
      autoReload = true;
      browser = lib.mkIf (!isNixos) (if isDarwin then "open" else "termux-open-url");
      urls = [
        (feed "https://www.theguardian.com/world/rss" "The Guardian - World" [
          "world"
          "en"
        ])
        (feed "https://feeds.npr.org/1001/rss.xml" "NPR News" [
          "world"
          "en"
        ])
        (feed "https://rss.dw.com/rdf/rdf-en-all" "DW World News" [
          "world"
          "en"
        ])
        (feed "https://www.aljazeera.com/xml/rss/all.xml" "Al Jazeera English" [
          "world"
          "en"
        ])
        (feed "https://feeds.propublica.org/propublica/main" "ProPublica" [
          "investigative"
          "en"
        ])
        (feed "https://agenciabrasil.ebc.com.br/rss/ultimasnoticias/feed.xml" "Agência Brasil" [
          "brasil"
          "pt"
        ])
        (feed "https://apublica.org/feed/" "Agência Pública" [
          "brasil"
          "investigative"
          "pt"
        ])
        (feed "https://news.ycombinator.com/rss" "Hacker News" [
          "tech"
          "news"
        ])
        (feed "https://lobste.rs/rss" "Lobsters" [
          "tech"
          "dev"
        ])
        (feed "https://github.com/trending.atom" "GitHub Trending" [
          "dev"
          "code"
        ])
      ];
      extraConfig = ''
        html-renderer "${pkgs.html2text}/bin/html2text -utf8 -width 80"
        color listnormal default default
        color listfocus black yellow bold
        bind-key j down
        bind-key k up
      '';
    };
    programs.gpg = {
      enable = true;
      homedir = "${config.xdg.dataHome}/gnupg";
    };
    programs.fzf.enable = true;
    programs.zoxide.enable = true;
    programs.fastfetch.enable = true;
    programs.gh.enable = true;
    programs.nix-search-tv.enable = true;
    programs.yazi = {
      enable = true;
      settings = {
        mgr = {
          show_hidden = true;
          sort_by = "alphabetical";
          sort_sensitive = false;
          sort_reverse = false;
          sort_dir_first = true;
        };
        opener = {
          open = [
            {
              run = if isDarwin then "open %s1" else "xdg-open %s1";
              orphan = true;
              desc = "Open";
            }
          ];
          image = [
            {
              run =
                if isNixos then
                  "sxiv -a %s"
                else if isDarwin then
                  "open %s"
                else
                  "xdg-open %s";
              orphan = true;
              desc = if isNixos then "sxiv" else "Open";
            }
          ];
          extract = [
            {
              run = "ouch decompress --yes %s";
              desc = "Extract here with ouch";
            }
          ];
          editor = [
            {
              run = "\${EDITOR:-nvim} %s";
              block = true;
              desc = "$EDITOR";
            }
          ];
        };
        open.prepend_rules = [
          (rule "text/html" [
            "open"
            "editor"
          ])
          (rule "image/*" "image")
          (rule "application/pdf" "open")
          (rule "application/{zip,rar,7z*,tar,gzip,xz,zstd,bzip*,lzma,compress,archive,cpio,arj,xar,ms-cab*}" "extract")
          (rule "text/*" "editor")
        ];
      };
      keymap.mgr.prepend_keymap = [
        {
          on = [ "E" ];
          run = "shell -- ouch decompress --yes %s";
          desc = "Extract archive with ouch";
        }
      ];
    };

    xdg.configFile."nvim/after/ftplugin/tex.lua".source = "${configPath}/nvim/after/ftplugin/tex.lua";
  }

  # agenix without systemd on nix-on-droid:
  # disable user units, store secrets in $XDG_STATE_HOME/agenix, and decrypt on activation
  (lib.mkIf isDroid {
    systemd.user.enable = false;

    age = {
      secretsDir = "${config.xdg.stateHome}/agenix";
      secretsMountPoint = "${config.xdg.stateHome}/agenix.d";
    };

    home.activation.activateAgenix = lib.mkIf config.age.enable (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        _agenix_has_id=0
        for _id in ${lib.escapeShellArgs (map toString config.age.identityPaths)}; do
          if [ -r "$_id" ]; then
            _agenix_has_id=1
            break
          fi
        done
        if [ "$_agenix_has_id" -eq 1 ]; then
          run ${agenixMountScript} || warnEcho "[agenix] decryption failed; run agenix-decrypt manually."
        else
          warnEcho "[agenix] no ssh key found in ${lib.concatStringsSep ", " (map toString config.age.identityPaths)}; copy ~/.ssh/id_ed25519 and run agenix-decrypt."
        fi
        unset _agenix_has_id _id
      ''
    );
  })
]
