{
  config,
  lib,
  pkgs,
  binPath,
  osConfig ? null,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  os = if osConfig != null then osConfig else { };
  hasNvidia = lib.any (drv: builtins.match "nvidia" drv != null) (
    os.services.xserver.videoDrivers or [ ]
  );
  hasBluetooth = os.hardware.bluetooth.enable or false;
  hasWifi = os.my.hardware.wifi or false;
  hasTailscale = os.services.tailscale.enable or false;
  deskCfg = os.my.desktop or { };

  statusPkg = pkgs.callPackage ../../pkgs/status.nix { };

  screenshot = pkgs.writeShellApplication {
    name = "screenshot";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.maim
      pkgs.xclip
    ];
    text = ''
      tmp="$(mktemp --suffix=.png)"
      trap 'rm -f "$tmp"' EXIT
      maim -s "$tmp" && [ -s "$tmp" ] && xclip -selection clipboard -t image/png < "$tmp"
    '';
  };

  lockScreen = pkgs.writeShellApplication {
    name = "lock-screen";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      if [ -n "''${XSS_SLEEP_LOCK_FD:-}" ]; then
        /run/wrappers/bin/slock &
        lock_pid=$!
        sleep 0.2
        exec {XSS_SLEEP_LOCK_FD}<&-
        wait "$lock_pid"
      else
        exec /run/wrappers/bin/slock
      fi
    '';
  };

  findFiles = pkgs.writeShellApplication {
    name = "find-files";
    runtimeInputs = [
      (os.my.suckless.packages.dmenu or pkgs.dmenu)
      pkgs.findutils
      pkgs.xdg-utils
    ];
    text = ''
      [ -d "$HOME/var" ] || exit 0
      selection="$(find "$HOME/var" -not -path '*/.*' -type f | dmenu -i -l 20 "$@" || true)"
      [ -n "$selection" ] && nohup xdg-open "$selection" >/dev/null 2>&1 &
    '';
  };

  sucklessPatch = pkgs.writeShellApplication {
    name = "suckless-patch";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.diffutils
      pkgs.findutils
      pkgs.git
      pkgs.gnused
      pkgs.jq
    ];
    text = builtins.readFile "${binPath}/scripts/suckless-patch.sh";
  };

  home = config.home.homeDirectory;

  gen = mimes: app: lib.genAttrs mimes (_: [ "${app}.desktop" ]);

  archiveMimes = [
    "multipart/x-zip"
  ]
  ++ map (t: "application/${t}") (
    lib.concatMap
      (t: [
        "x-${t}"
        "x-${t}-compressed-tar"
      ])
      [
        "bzip"
        "bzip2"
        "bzip3"
        "xz"
        "lzma"
        "lz4"
        "lzip"
        "lrzip"
        "rzip"
      ]
    ++ [
      "zip"
      "x-zip"
      "x-zip-compressed"
      "x-7z-compressed"
      "x-7z-compressed-tar"
      "x-rar"
      "x-rar-compressed"
      "vnd.rar"
      "x-tar"
      "x-compressed-tar"
      "x-gtar"
      "x-tarz"
      "gzip"
      "x-gzip"
      "zstd"
      "x-zstd-compressed-tar"
      "x-lzop"
      "x-tzo"
      "x-compress"
      "x-archive"
      "x-ar"
      "x-arj"
      "x-lha"
      "x-lhz"
      "x-cpio"
      "x-cpio-compressed"
      "x-deb"
      "vnd.debian.binary-package"
      "x-rpm"
      "x-source-rpm"
      "vnd.ms-cab-compressed"
      "x-cd-image"
      "x-iso9660-image"
      "x-java-archive"
      "java-archive"
      "x-jar"
      "x-zoo"
      "x-zpaq"
      "vnd.squashfs"
    ]
  );
in
{
  config = lib.mkMerge [

    # ---------- dwm ----------
    (lib.mkIf (deskCfg.dwm or false) {
      home.packages = [
        pkgs.brightnessctl
        pkgs.xset
        pkgs.libnotify
        screenshot
        lockScreen
        statusPkg
        findFiles
        sucklessPatch
      ];

      # autolock disabled; lock-screen is manual only (mod+shift+l in dwm)

      programs.zsh.profileExtra = lib.mkIf (os.my.hardware.x11dwm or false) ''
        if [[ -z "''${DISPLAY:-}" && "''${XDG_VTNR:-}" == "1" ]]; then
          export XAUTHORITY="''${XDG_RUNTIME_DIR:-/tmp}/Xauthority"
          exec startx
        fi
      '';

      systemd.user.services.status = {
        Unit = {
          Description = "x11 status for dwm";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = lib.getExe statusPkg;
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    })

    # ---------- picom ----------
    (lib.mkIf (deskCfg.picom or false) {
      services.picom = {
        enable = true;
        backend = "glx";
        vSync = true;
        shadow = true;
        shadowOpacity = 0.45;
        shadowOffsets = [
          (-22)
          (-22)
        ];
        fade = true;
        fadeDelta = 5;
        fadeSteps = [
          0.03
          0.03
        ];
        settings = {
          shadow-radius = 24;
          shadow-exclude = [
            "window_type = 'menu'"
            "window_type = 'dropdown_menu'"
            "window_type = 'popup_menu'"
            "window_type = 'tooltip'"
            "window_type = 'dnd'"
            "class_g = 'dwm'"
            "class_g = 'dmenu'"
            "_GTK_FRAME_EXTENTS@"
          ];
          corner-radius = 12;
          rounded-corners-exclude = [
            "window_type = 'dock'"
            "window_type = 'desktop'"
            "class_g = 'dwm'"
            "class_g = 'dmenu'"
          ];
          detect-client-opacity = true;
          detect-transient = true;
          detect-client-leader = true;
          mark-wmwin-focused = true;
          mark-ovredir-focused = true;
          use-damage = true;
          unredir-if-possible = true;
          xrender-sync-fence = hasNvidia;
        };
      };
      systemd.user.services.picom = {
        Unit = {
          StartLimitIntervalSec = 30;
          StartLimitBurst = 3;
        };
        Service.Restart = lib.mkForce "on-failure";
      };
    })

    # ---------- gtk ----------
    (lib.mkIf (deskCfg.gtk or false) {
      gtk = {
        enable = true;
        gtk3.extraConfig = {
          gtk-decoration-layout = ":";
          gtk-dialogs-use-header = 0;
        };
        gtk4.extraConfig = {
          gtk-decoration-layout = ":";
        };
      };
      home.sessionVariables.GTK_CSD = "0";
    })

    # ---------- redshift ----------
    (lib.mkIf (deskCfg.redshift or false) {
      services.redshift = {
        enable = true;
        inherit (config.my.locale) latitude longitude;
        temperature = {
          day = 3700;
          night = 3000;
        };
        settings.redshift = {
          brightness-day = "1.0";
          transition = "1";
          gamma = "1.0";
        };
      };
    })

    # ---------- tray ----------
    (lib.mkIf (deskCfg.tray or false) {
      services = {
        blueman-applet.enable = hasBluetooth;
        network-manager-applet.enable = hasWifi;
        tailscale-systray.enable = hasTailscale;
      };
      systemd.user.services = {
        blueman-applet.Service.Restart = lib.mkIf hasBluetooth "on-failure";
        network-manager-applet.Service.Restart = lib.mkIf hasWifi "on-failure";
      };
    })

    # ---------- xdg-desktop ----------
    (lib.mkIf (deskCfg.xdgDesktop or false) {
      home.sessionVariables = {
        ICEAUTHORITY = "${config.xdg.cacheHome}/ICEauthority";
        WINEPREFIX = "${config.xdg.dataHome}/wine";
        XCOMPOSECACHE = "${config.xdg.cacheHome}/X11/xcompose";
      }
      // lib.optionalAttrs hasNvidia {
        CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
        __GL_SHADER_DISK_CACHE_PATH = "${config.xdg.cacheHome}/nv";
      };

      stylix.targets = {
        xresources.enable = true;
        feh.enable = false;
        firefox.profileNames = [ "default-profile" ];
        gtk.flatpakSupport.enable = false;
      };

      xresources.path = "${config.xdg.configHome}/X11/Xresources";

      xdg = {
        userDirs = {
          enable = true;
          createDirectories = true;
          download = "${home}/tmp";
          desktop = home;
          documents = "${home}/var";
          music = home;
          pictures = home;
          projects = "${home}/src";
          publicShare = home;
          templates = home;
          videos = home;
          extraConfig.DEVELOPMENT = "${home}/src";
        };

        mimeApps = {
          enable = true;
          defaultApplications =
            gen [ "inode/directory" ] "thunar"
            // gen [
              "application/pdf"
              "application/epub+zip"
              "application/x-cbz"
              "application/postscript"
            ] "org.pwmt.zathura"
            // gen [
              "text/plain"
              "text/markdown"
              "text/x-cmake"
              "application/json"
              "application/javascript"
              "application/xml"
            ] "nvim"
            // gen [ "image/png" "image/jpeg" "image/gif" "image/webp" "image/bmp" ] "sxiv"
            // gen [
              "text/html"
              "x-scheme-handler/http"
              "x-scheme-handler/https"
              "x-scheme-handler/about"
              "x-scheme-handler/unknown"
            ] "firefox"
            // gen archiveMimes "xarchiver";
          associations.added."text/html" = [ "nvim.desktop" ];
        };
      };
    })

    # ---------- zathura ----------
    (lib.mkIf (deskCfg.zathura or false) {
      home.packages = [ pkgs.xdotool ];
      programs.zathura = {
        enable = true;
        options = {
          selection-clipboard = "clipboard";
          guioptions = "none";
          synctex = true;
          synctex-editor-command = "nvim --headless -c \\\"VimtexInverseSearch %{line} '%{input}'\\\"";
          statusbar-h-padding = 0;
          statusbar-v-padding = 0;
          page-v-padding = 2;
          page-h-padding = 2;
          database = "sqlite";
          continuous-hist-save = true;
          scroll-step = 50;
        };
        mappings = {
          "<C-l>" = "feedkeys \":blist \"";
          "<C-j>" = "feedkeys \":bjump \"";
          "<C-m>" = "feedkeys \":bmark \"";
          j = "scroll smooth-down";
          k = "scroll smooth-up";
          "<Down>" = "scroll smooth-down";
          "<Up>" = "scroll smooth-up";
          "<Space>" = "scroll smooth-down";
          "<S-Space>" = "scroll smooth-up";
        };
      };
    })

  ];
}
