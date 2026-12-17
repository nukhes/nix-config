{
  config,
  lib,
  pkgs,
  secretsPath,
  osConfig ? null,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  os = if osConfig != null then osConfig else { };
  hasNvidia = lib.elem "nvidia" (os.services.xserver.videoDrivers or [ ]);
  mkDefaults = lib.mapAttrs (_: lib.mkDefault);
  cfg = config.my.hardware or { };

  # ---------- input-leap ----------
  leapCfg = config.my.inputLeap or { };
  hostName = config.networking.hostName;
  oppositeDirection =
    if leapCfg.peerDirection == "up" then
      "down"
    else if leapCfg.peerDirection == "down" then
      "up"
    else if leapCfg.peerDirection == "left" then
      "right"
    else
      "left";
  serverConf = pkgs.writeText "input-leap.conf" ''
    section: screens
      ${hostName}:
      ${leapCfg.peerName}:
    end
    section: links
      ${hostName}:
        ${leapCfg.peerDirection} = ${leapCfg.peerName}
      ${leapCfg.peerName}:
        ${oppositeDirection} = ${hostName}
    end
    section: options
      screenSaverSync = false
    end
  '';
  inputLeapTray = pkgs.writeShellApplication {
    name = "input-leap-tray";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.systemd
      pkgs.tailscale
      pkgs.yad
    ];
    text = ''
      SELF="$0"
      PEER="${leapCfg.peerName}"
      SERVICE="input-leap-server.service"
      service_active() { systemctl --user is-active --quiet "$SERVICE"; }
      if [ "''${1:-}" = "toggle" ]; then
        if service_active; then systemctl --user stop "$SERVICE"; else systemctl --user start "$SERVICE"; fi
        [ -n "''${2:-}" ] && kill -USR1 "$2" 2>/dev/null || true
        exit 0
      fi
      yad_pid="" sleep_pid="" last_state="" woken=0
      peer_online() {
        tailscale status --json 2>/dev/null | jq -e --arg peer "$PEER" '
          .Self.Online == true and any(.Peer // {} | .[]; (.HostName == $peer or (.DNSName | split(".")[0]) == $peer) and .Online == true)
        ' >/dev/null 2>&1
      }
      stop_tray() {
        if [ -n "$yad_pid" ]; then
          printf 'quit\n' >&3 2>/dev/null || true
          exec 3>&- 2>/dev/null || true
          kill "$yad_pid" 2>/dev/null || true
          wait "$yad_pid" 2>/dev/null || true
          yad_pid=""
        fi
        last_state=""
      }
      start_tray() {
        local fifo_dir init_icon="barrier-disconnected"
        fifo_dir="$(mktemp -d "''${XDG_RUNTIME_DIR:-/tmp}/input-leap-tray.XXXXXX")"
        mkfifo -m 600 "$fifo_dir/pipe"
        exec 3<>"$fifo_dir/pipe"
        rm -rf "$fifo_dir"
        service_active && init_icon="barrier-connected"
        yad --notification --listen --no-middle --image="$init_icon" \
          --separator='|' --item-separator='!' --command="$SELF toggle $$" \
          <&3 3>&- >/dev/null 2>&1 &
        yad_pid=$!
      }
      sync_tray() {
        local state icon tooltip label menu_icon
        if service_active; then
          state=active icon=barrier-connected menu_icon=barrier-disconnected
          tooltip="Input Leap: ativo ($PEER)" label="Desligar bypass"
        else
          state=inactive icon=barrier-disconnected menu_icon=barrier-connected
          tooltip="Input Leap: desligado ($PEER)" label="Ligar bypass"
        fi
        [ "$state" = "$last_state" ] && return 0
        if printf 'icon:%s\ntooltip:%s\nmenu:%s!%s toggle %s!%s\n' \
          "$icon" "$tooltip" "$label" "$SELF" "$$" "$menu_icon" >&3 2>/dev/null; then
          last_state="$state"
        else
          stop_tray
        fi
      }
      trap 'exit 0' INT TERM
      trap 'stop_tray; [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true' EXIT
      trap 'woken=1; [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true' USR1
      while true; do
        woken=0
        if peer_online; then
          if [ -z "$yad_pid" ] || ! kill -0 "$yad_pid" 2>/dev/null; then
            stop_tray
            start_tray
          fi
          sync_tray
        else
          stop_tray
        fi
        if [ "$woken" -eq 0 ]; then
          sleep 5 &
          sleep_pid=$!
          wait "$sleep_pid" 2>/dev/null || true
          sleep_pid=""
        fi
      done
    '';
  };
  mkService = description: ExecStart: RestartSec: {
    inherit description;
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      inherit ExecStart RestartSec;
      Restart = "on-failure";
    };
  };
  isServer = leapCfg.role == "server";

  # ---------- rgb ----------
  rgbOffSinoWealth =
    pkgs.writers.writePython3Bin "rgb-off-sino-wealth" { flakeIgnore = [ "E501" ]; }
      ''
        import fcntl
        import pathlib
        import sys


        def disable_dev(dev: str) -> None:
            try:
                with open(dev, "rb+") as d:
                    fcntl.ioctl(d, 0xC02A4806, b"\x0a" + b"\x00" * 41)
            except OSError:
                pass


        if len(sys.argv) > 1:
            for dev in sys.argv[1:]:
                disable_dev(dev)
        else:
            for path in pathlib.Path("/sys/class/hidraw").glob("hidraw*/device/uevent"):
                try:
                    if "0000258A:0000013B" in path.read_text().upper():
                        disable_dev(f"/dev/{path.parents[1].name}")
                except OSError:
                    pass
      '';

  # ---------- keyboard ----------
  homeRowMods = lib.mapAttrs (k: m: "lettermod(${m}, ${k}, 150, 200)") {
    a = "meta";
    s = "alt";
    d = "shift";
    f = "control";
    j = "control";
    k = "shift";
    l = "alt";
    ";" = "meta";
  };

  # ---------- laptop ----------
  eduroamSecret = "${secretsPath}/wifi/eduroam.age";

  # ---------- x11-dwm ----------
  stylixEnable = config.stylix.enable or false;
  stylixColors =
    if stylixEnable then
      config.lib.stylix.colors.withHashtag
    else
      {
        base00 = "1a1a1a";
        base02 = "3a3a3a";
        base05 = "d0d0d0";
        base0D = "5a9e8f";
        base08 = "e06c75";
        base0B = "98c379";
        base0A = "d19a66";
        base0E = "c678dd";
        base0C = "56b6c2";
        base03 = "2a2a2a";
        base07 = "f0f0f0";
      };
  c = stylixColors;
  stylixFont = if stylixEnable then config.stylix.fonts.monospace.name else "monospace";
  stylixTerminalSize = if stylixEnable then toString config.stylix.fonts.sizes.terminal else "10";
  stylixDesktopSize = if stylixEnable then toString config.stylix.fonts.sizes.desktop else "10";
  termFont = "${stylixFont}:size=${stylixTerminalSize}:antialias=true:autohint=true";
  dwmFont = "${stylixFont}:size=${stylixDesktopSize}";
  dwmColorsHeader = pkgs.writeText "dwm-colors.h" ''
    static const char normbgcolor[]     = "${c.base00}";
    static const char normbordercolor[] = "${c.base02}";
    static const char normfgcolor[]     = "${c.base05}";
    static const char selfgcolor[]      = "${c.base0D}";
    static const char selbordercolor[]  = "${c.base0D}";
    static const char selbgcolor[]      = "${c.base02}";
    static const char *colors[][3]      = {
    	[SchemeNorm] = { normfgcolor, normbgcolor, normbordercolor },
    	[SchemeSel]  = { selfgcolor,  selbgcolor,  selbordercolor  },
    };
  '';
  dwmCommandsHeader = pkgs.writeText "dwm-commands.h" ''
    #define DMENU_ARGS "-m", dmenumon, "-fn", dmenufont, "-nb", normbgcolor, "-nf", normfgcolor, "-sb", selbgcolor, "-sf", selfgcolor, NULL
    #define CMD(...) { .v = (const char*[]){ __VA_ARGS__, NULL } }
    #define VOL(args) SHCMD("wpctl " args " && systemctl --user kill -s USR1 status.service")
    static const char *dmenucmd[] = { "dmenu_run", DMENU_ARGS };
    static const char *findcmd[]  = { "find-files", DMENU_ARGS };
    static const char *termcmd[]  = { "st", NULL };
  '';
  dwmExtraKeys = pkgs.writeText "dwm-keys.h" ''
    	{ MODKEY|ShiftMask, XK_b,                     spawn, CMD("firefox") },
    	{ MODKEY|ShiftMask, XK_f,                     spawn, CMD("thunar") },
    	{ MODKEY|ShiftMask, XK_l,                     spawn, CMD("lock-screen") },
    	{ MODKEY|ShiftMask, XK_s,                     spawn, CMD("screenshot") },
    	{ MODKEY|ShiftMask, XK_p,                     spawn, {.v = findcmd } },
    	{ 0,                XK_Print,                 spawn, CMD("screenshot") },
    	{ 0,                XF86XK_AudioRaiseVolume,  spawn, VOL("set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+") },
    	{ 0,                XF86XK_AudioLowerVolume,  spawn, VOL("set-volume @DEFAULT_AUDIO_SINK@ 10%-") },
    	{ 0,                XF86XK_AudioMute,         spawn, VOL("set-mute @DEFAULT_AUDIO_SINK@ toggle") },
    	{ 0,                XF86XK_AudioMicMute,      spawn, CMD("wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle") },
    	{ 0,                XF86XK_MonBrightnessUp,   spawn, CMD("brightnessctl", "set", "+5%") },
    	{ 0,                XF86XK_MonBrightnessDown, spawn, CMD("brightnessctl", "set", "5%-") },
  '';
  dwmPkg = pkgs.dwm.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace dwm.c \
        --replace-fail 'if (arg->v == dmenucmd)' \
                       'if (arg->v == dmenucmd || arg->v == findcmd)'
      substituteInPlace config.def.h \
        --replace-fail '/* See LICENSE file for copyright and license details. */' \
                       $'/* See LICENSE file for copyright and license details. */\n#include <X11/XF86keysym.h>' \
        --replace-fail 'static const unsigned int borderpx  = 1;' \
                       'static const unsigned int borderpx  = 2;' \
        --replace-fail 'static const char *fonts[]          = { "monospace:size=10" };' \
                       'static const char *fonts[]          = { "${dwmFont}" };' \
        --replace-fail 'static const char dmenufont[]       = "monospace:size=10";' \
                       'static const char dmenufont[]       = "${dwmFont}";'
      awk '
        /^static const char col_gray1\[\]/ {
          while ((getline line < "${dwmColorsHeader}") > 0) print line
          in_colors = 1; matched_colors = 1; next
        }
        in_colors && /^\};/ { in_colors = 0; next }
        in_colors { next }
        /^static const char \*dmenucmd\[\]/ {
          while ((getline line < "${dwmCommandsHeader}") > 0) print line
          matched_cmds = 1; next
        }
        /^static const char \*termcmd\[\]/ { next }
        /^static const Key keys\[\] = \{/ { in_keys = 1 }
        in_keys && /^\};/ {
          while ((getline line < "${dwmExtraKeys}") > 0) print line
          in_keys = 0; matched_keys = 1
        }
        { print }
        END { if (!matched_colors || !matched_cmds || !matched_keys) exit 1 }
      ' config.def.h > config.def.h.tmp && mv config.def.h.tmp config.def.h
    '';
  });
  ansiMid = [
    c.base08
    c.base0B
    c.base0A
    c.base0D
    c.base0E
    c.base0C
  ];
  stColorsHeader = pkgs.writeText "st-colors.h" ''
    static const char *colorname[] = {
    ${lib.concatMapStringsSep "\n" (hex: "\t\"${hex}\",") (
      [ c.base00 ]
      ++ ansiMid
      ++ [
        c.base05
        c.base03
      ]
      ++ ansiMid
      ++ [ c.base07 ]
    )}
    	[255] = 0,
    	"${c.base05}", "${c.base00}", "${c.base05}", "${c.base00}",
    };
  '';
  stPkg = pkgs.st.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace config.def.h \
        --replace-fail 'static char *font = "Liberation Mono:pixelsize=12:antialias=true:autohint=true";' \
                       'static char *font = "${termFont}";' \
        --replace-fail 'static int borderpx = 2;' \
                       'static int borderpx = 0;'
      awk '
        /^static const char \*colorname\[\] = \{/ {
          while ((getline line < "${stColorsHeader}") > 0) print line
          skip = 1; matched = 1; next
        }
        skip && /^\};/ { skip = 0; next }
        !skip { print }
        END { if (!matched) exit 1 }
      ' config.def.h > config.def.h.tmp && mv config.def.h.tmp config.def.h
    '';
  });
in
{
  options.my.hardware = {
    wifi = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether this host has WiFi hardware support.";
    };
    inputLeap = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa Input Leap (KVM por rede).";
    };
    nvidiaMaxwell = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa driver NVIDIA legacy Maxwell (serie 5xx).";
    };
    rgb = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa desligar RGB de periférico Sino Wealth (hidraw).";
    };
    keyboard = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa keyd (remapeamento de teclado) e repetição X11.";
    };
    laptop = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ajustes de laptop (energia, lid, journald, tlp, eduroam).";
    };
    x11dwm = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa X11, ly display manager, dwm, st, dmenu, slock.";
    };
    hidraw = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Permissão de leitura/escrita em dispositivos hidraw.";
    };
    broadcomWifi = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Driver Broadcom STA (wl) para WiFi.";
    };
  };

  options.my.inputLeap = {
    role = lib.mkOption {
      type = lib.types.enum [
        "server"
        "client"
      ];
      description = "Whether this host runs as an Input Leap server or client.";
    };
    serverHost = lib.mkOption {
      type = lib.types.str;
      default = "x99";
      description = "Server hostname for Input Leap clients.";
    };
    peerName = lib.mkOption {
      type = lib.types.str;
      default = "x200";
      description = "Client peer screen name on the server.";
    };
    peerDirection = lib.mkOption {
      type = lib.types.enum [
        "up"
        "down"
        "left"
        "right"
      ];
      default = "up";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 24800;
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.inputLeap && isServer) {
      networking.firewall.allowedTCPPorts = [ leapCfg.port ];
      systemd.user.services.input-leap-server =
        mkService "Input Leap KVM Server"
          "${pkgs.input-leap}/bin/input-leaps -f --no-tray --disable-crypto --address :${toString leapCfg.port} --name ${hostName} --config ${serverConf}"
          2;
      systemd.user.services.input-leap-tray =
        mkService "Input Leap dynamic tray toggle" (lib.getExe inputLeapTray)
          5;
    })
    (lib.mkIf (cfg.inputLeap && !isServer) {
      systemd.user.services.input-leap-client =
        mkService "Input Leap KVM Client"
          "${pkgs.input-leap}/bin/input-leapc -f --no-tray --disable-crypto --name ${hostName} ${leapCfg.serverHost}:${toString leapCfg.port}"
          2;
    })
    (lib.mkIf cfg.nvidiaMaxwell {
      services.xserver = {
        videoDrivers = [ "nvidia" ];
        deviceSection = ''Option "ModeValidation" "AllowNonEdidModes"'';
      };
      hardware = {
        graphics = {
          enable = true;
          extraPackages = [ pkgs.nvidia-vaapi-driver ];
        };
        nvidia = {
          package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
          modesetting.enable = true;
          open = false;
        };
      };
      boot = {
        kernelParams = [
          "pcie_aspm=off"
          "nvidia.NVreg_EnableGpuFirmware=0"
        ];
        extraModprobeConfig = ''options nvidia NVreg_RegistryDwords="PowerMizerEnable=0x1; PerfLevelSrc=0x2222; PowerMizerLevel=0x1; PowerMizerDefault=0x1; PowerMizerDefaultAC=0x1"'';
      };
      environment = {
        variables.__GLX_VENDOR_LIBRARY_NAME = "nvidia";
        systemPackages = [
          pkgs.nvtopPackages.nvidia
          pkgs.mesa-demos
          pkgs.vulkan-tools
        ];
      };
    })
    (lib.mkIf cfg.rgb {
      environment.systemPackages = [ rgbOffSinoWealth ];
      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="258a", ATTRS{idProduct}=="013b", GROUP="input", MODE="0660", RUN+="${rgbOffSinoWealth}/bin/rgb-off-sino-wealth $env{DEVNAME}"
      '';
    })
    (lib.mkIf cfg.keyboard {
      console.useXkbConfig = true;
      services = {
        xserver = {
          autoRepeatDelay = 200;
          autoRepeatInterval = 35;
          xkb = {
            layout = "us";
            variant = "intl";
          };
        };
        keyd = {
          enable = true;
          keyboards.default = {
            ids = [ "*" ];
            settings = {
              main = {
                capslock = "overload(control, esc)";
                space = "overload(nav, space)";
              }
              // homeRowMods;
              nav = {
                h = "left";
                j = "down";
                k = "up";
                l = "right";
                u = "pageup";
                d = "pagedown";
                "0" = "home";
                "4" = "end";
                q = "'";
                w = "~";
                e = "^";
                r = "`";
              };
            };
          };
        };
      };
    })
    (lib.mkIf cfg.laptop {
      my.hardware.wifi = true;
      boot = {
        kernelParams = [
          "mem_sleep_default=deep"
          "quiet"
          "loglevel=3"
          "rd.systemd.show_status=false"
          "rd.udev.log_level=3"
          "udev.log_priority=3"
          "vt.global_cursor_default=0"
        ];
        consoleLogLevel = lib.mkDefault 3;
      };
      age.secrets.eduroam = lib.mkIf (builtins.pathExists eduroamSecret) {
        file = eduroamSecret;
        path = "/etc/NetworkManager/system-connections/eduroam.nmconnection";
        mode = "0600";
        symlink = false;
      };
      powerManagement.enable = true;
      services.logind.settings.Login = mkDefaults {
        HandleLidSwitch = "suspend";
        HandleLidSwitchExternalPower = "lock";
      };
      services.journald.settings.Journal = mkDefaults {
        Storage = "volatile";
        RuntimeMaxUse = "16M";
        RuntimeMaxFileSize = "2M";
        MaxLevelStore = "warning";
        MaxLevelSyslog = "warning";
        MaxLevelKMsg = "err";
        MaxLevelConsole = "err";
        MaxLevelWall = "crit";
        Compress = "no";
        ForwardToSyslog = "no";
        ForwardToKMsg = "no";
        ForwardToConsole = "no";
        ForwardToWall = "no";
      };
      services.tlp = {
        enable = lib.mkDefault true;
        settings = mkDefaults {
          CPU_SCALING_GOVERNOR_ON_AC = "performance";
          CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
          CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
          CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
        };
      };
      environment.systemPackages = [ pkgs.powertop ];
    })
    (lib.mkIf cfg.x11dwm {
      services = {
        displayManager.ly = {
          enable = true;
          settings.xauthority_path = "/run/user/$USER_ID/Xauthority";
        };
        xserver = {
          enable = true;
          windowManager.dwm = {
            enable = true;
            package = dwmPkg;
          };
          displayManager.sessionCommands = ''
            ${pkgs.systemd}/bin/systemctl --user stop nixos-fake-graphical-session.target graphical-session.target 2>/dev/null || true
            ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd --all || true
            xresources="''${XDG_CONFIG_HOME:-$HOME/.config}/X11/Xresources"
            [ -r "$xresources" ] && ${pkgs.xrdb}/bin/xrdb -merge "$xresources"
            ${pkgs.xsetroot}/bin/xsetroot -cursor_name left_ptr
          '';
        };
      };
      xdg.portal = {
        enable = true;
        config.common.default = "gtk";
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      };
      programs = {
        slock.enable = true;
        dconf.enable = true;
      };
      systemd.user.services.polkit-gnome-authentication-agent-1 = {
        description = "Polkit GNOME Authentication Agent";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
          Restart = "on-failure";
          RestartSec = 1;
          TimeoutStopSec = 10;
        };
      };
      environment = {
        pathsToLink = [ "/share/icons" ];
        systemPackages = [
          pkgs.dmenu
          stPkg
          pkgs.xsetroot
          pkgs.gparted
          pkgs.hicolor-icon-theme
          pkgs.gnome-themes-extra
        ];
      };
    })
    (lib.mkIf cfg.hidraw {
      services.udev.extraRules = ''
        KERNEL=="hidraw*", SUBSYSTEM=="hidraw", MODE="0666", TAG+="uaccess"
      '';
    })
    (lib.mkIf cfg.broadcomWifi {
      my.permittedInsecureNames = [ "broadcom-sta" ];
      boot = {
        extraModulePackages = [ config.boot.kernelPackages.broadcom_sta ];
        blacklistedKernelModules = [
          "b43"
          "bcma"
          "ssb"
          "brcmsmac"
        ];
        kernelModules = [ "wl" ];
        extraModprobeConfig = "options wl use_msi=0";
      };
    })
  ];
}
