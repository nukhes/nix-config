{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) user;
  cfg = config.my.desktop;
  hostTailscaleIp = config.my.network.hosts.${config.networking.hostName}.tailscaleIp or "";
  vncBindIp = if hostTailscaleIp != "" then hostTailscaleIp else "127.0.0.1";

  # ---------- tigervnc vars ----------
  x11Env = ''
    export DISPLAY="''${DISPLAY:-:0}"
    uid="$(id -u)"
    for f in "''${XAUTHORITY:-}" "/run/user/$uid/Xauthority" "$HOME/.Xauthority"; do
      if [ -n "$f" ] && [ -r "$f" ]; then
        export XAUTHORITY="$f"
        break
      fi
    done
  '';
  x99ResCtl = pkgs.writeShellApplication {
    name = "x99-res-ctl";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.systemd
      pkgs.xrandr
    ];
    text = ''
      ${x11Env}
      OUTPUT="$(xrandr --query 2>/dev/null | awk '/ connected/{print $1; exit}' || true)"
      OUTPUT="''${OUTPUT:-HDMI-0}"
      state_file="''${XDG_RUNTIME_DIR:-/tmp}/tigervnc-picom-was-active"
      case "$(basename "$0")" in
        x99-res-x200)
          if command -v nvidia-settings >/dev/null 2>&1; then
            nvidia-settings --assign CurrentMetaMode="$OUTPUT: 1920x1080 {ViewPortIn=1280x800, ViewPortOut=1920x1080+0+0}" >/dev/null 2>&1 || true
          else
            xrandr --output "$OUTPUT" --mode 1280x800 >/dev/null 2>&1 || true
          fi
          if systemctl --user is-active --quiet picom 2>/dev/null; then
            touch "$state_file"
            systemctl --user stop picom 2>/dev/null || true
          else
            rm -f "$state_file"
          fi
          printf 'resolution set to 1280x800 on %s.\n' "$OUTPUT"
          ;;
        x99-res-restore)
          if command -v nvidia-settings >/dev/null 2>&1; then
            nvidia-settings --assign CurrentMetaMode="$OUTPUT: 1920x1080 {ViewPortIn=1920x1080, ViewPortOut=1920x1080+0+0}" >/dev/null 2>&1 || true
          else
            xrandr --output "$OUTPUT" --preferred >/dev/null 2>&1 || true
          fi
          if [ -f "$state_file" ]; then
            rm -f "$state_file"
            systemctl --user start picom 2>/dev/null || true
          fi
          printf 'resolution restored to 1920x1080 on %s.\n' "$OUTPUT"
          ;;
      esac
    '';
  };
  x99ResTools = pkgs.runCommand "x99-res-tools" { } ''
    mkdir -p "$out/bin"
    ln -s ${lib.getExe x99ResCtl} "$out/bin/x99-res-x200"
    ln -s ${lib.getExe x99ResCtl} "$out/bin/x99-res-restore"
  '';
  x0vncserverRunner = pkgs.writeShellApplication {
    name = "x0vncserver-run";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.tigervnc
    ];
    text = ''
      ${x11Env}
      SECURITY_ARGS=("-SecurityTypes" "None")
      for pf in "''${XDG_CONFIG_HOME:-$HOME/.config}/tigervnc/passwd" "$HOME/.vnc/passwd"; do
        if [ -f "$pf" ]; then
          SECURITY_ARGS=("-PasswordFile" "$pf" "-SecurityTypes" "TLSVnc,VncAuth")
          break
        fi
      done
      exec x0vncserver \
        -display "$DISPLAY" -interface "${vncBindIp}" -rfbport 5900 -AlwaysShared \
        -FrameRate 30 -PollingCycle 30 -CompareFB 1 -MaxProcessorUsage 50 \
        "''${SECURITY_ARGS[@]}"
    '';
  };

  # ---------- sunshine vars ----------
  sunshineResolution = pkgs.writeShellApplication {
    name = "sunshine-resolution";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.xrandr
    ];
    text = ''
      ${x11Env}
      query="$(xrandr --query 2>/dev/null || true)"
      OUTPUT="$(awk '/ connected/{print $1; exit}' <<< "$query")"
      [ -n "$OUTPUT" ] || exit 0
      case "''${1:-}" in
        set)
          MODE="$(awk -v out="$OUTPUT" '$1 == out { in_out = 1; next } in_out && /^[^ ]/ { exit } in_out && /1440x900/ { print $1; exit }' <<< "$query")"
          if [ -z "$MODE" ]; then
            xrandr --newmode "1440x900_60.00" 106.50 1440 1528 1672 1904 900 903 909 934 -hsync +vsync 2>/dev/null || true
            xrandr --addmode "$OUTPUT" "1440x900_60.00" 2>/dev/null || true
            MODE="1440x900_60.00"
          fi
          xrandr --output "$OUTPUT" --mode "$MODE"
          ;;
        restore)
          if grep -q "1920x1080_rb" <<< "$query"; then
            xrandr --output "$OUTPUT" --mode "1920x1080_rb"
          else
            xrandr --output "$OUTPUT" --preferred
          fi
          ;;
      esac
    '';
  };
  prepCmd = [
    {
      do = "${lib.getExe sunshineResolution} set";
      undo = "${lib.getExe sunshineResolution} restore";
    }
  ];
in
{
  options.my.desktop = {
    thunar = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "enable thunar, udisks2, gvfs, tumbler, and xarchiver";
    };
    tigervnc = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "enable tigervnc x0vncserver and x99 resolution tools";
    };
    virtualization = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "enable docker, libvirtd, qemu, distrobox, and quickemu";
    };
    sunshine = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "enable sunshine game streaming with nvenc";
    };
    zoteroCompat = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "allow insecure zotero firefox-esr package";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.thunar {
      services = {
        udisks2.enable = true;
        gvfs.enable = true;
        tumbler.enable = true;
      };
      programs.thunar = {
        enable = true;
        plugins = [
          (pkgs.thunar-archive-plugin.overrideAttrs (old: {
            postInstall = (old.postInstall or "") + ''
              ln -sf ${pkgs.xarchiver}/libexec/thunar-archive-plugin/xarchiver.tap \
                $out/libexec/thunar-archive-plugin/xarchiver.tap
            '';
          }))
          pkgs.thunar-volman
        ];
      };
      systemd.user.units."thunar.service" = {
        overrideStrategy = "asDropin";
        wantedBy = [ "graphical-session.target" ];
        text = ''
          [Unit]
          After=graphical-session.target
          PartOf=graphical-session.target
        '';
      };
      systemd.services."home-manager-${user.name}".environment = {
        GIO_USE_VFS = "local";
        GVFS_DISABLE_FUSE = "1";
      };
      environment.systemPackages = [ pkgs.xarchiver ];
    })
    (lib.mkIf cfg.tigervnc {
      environment.systemPackages = [
        pkgs.tigervnc
        x99ResTools
      ];
      systemd.user.services.x0vncserver = {
        description = "TigerVNC X0VNCServer (Direct X11 Display Sharing)";
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = lib.getExe x0vncserverRunner;
          Restart = "on-failure";
          RestartSec = 3;
        };
      };
    })
    (lib.mkIf cfg.virtualization {
      virtualisation = {
        docker.enable = true;
        libvirtd = {
          enable = true;
          qemu.swtpm.enable = true;
        };
        spiceUSBRedirection.enable = true;
      };
      users.users.${user.name}.extraGroups = [
        "docker"
        "libvirtd"
        "kvm"
      ];
      environment.systemPackages = [
        pkgs.distrobox
        pkgs.quickemu
        pkgs.quickgui
        pkgs.gnome-boxes
        pkgs.dnsmasq
        pkgs.phodav
      ];
    })
    (lib.mkIf cfg.sunshine {
      services.sunshine = {
        enable = true;
        autoStart = true;
        capSysAdmin = true;
        openFirewall = true;
        package = pkgs.sunshine.override { cudaSupport = true; };
        settings = {
          sunshine_name = config.networking.hostName;
          encoder = "nvenc";
          min_fps_factor = 1;
          min_threads = 2;
          nv_preset = "p4";
          nv_tune = "ull";
          nv_rc = "cbr";
          audio_sink = "auto";
          channels = 2;
          min_log_level = "info";
        };
        applications = {
          env.PATH = "$(PATH):$(HOME)/.local/bin";
          apps = [
            {
              name = "Desktop";
              image-path = "desktop.png";
              auto-detach = "true";
              prep-cmd = prepCmd;
            }
          ]
          ++ lib.optional config.programs.steam.enable {
            name = "Steam Big Picture";
            detached = [ "${lib.getExe config.programs.steam.package} -bigpicture" ];
            image-path = "steam.png";
            auto-detach = "true";
            prep-cmd = prepCmd;
          };
        };
      };
      systemd.user.services.sunshine.wants = lib.mkForce [ ];
      users.users.${user.name}.extraGroups = [
        "uinput"
        "input"
      ];
    })
    (lib.mkIf cfg.zoteroCompat {
      my.permittedInsecureNames = [ "firefox-esr-140-bin-unwrapped" ];
    })
  ];
}
