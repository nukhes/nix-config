{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.inputLeap;
  hostName = config.networking.hostName;

  serverConf = pkgs.writeText "input-leap.conf" ''
    section: screens
      ${hostName}:
      ${cfg.peerName}:
    end
    section: links
      ${hostName}:
        ${cfg.peerDirection} = ${cfg.peerName}
      ${cfg.peerName}:
        ${cfg.oppositeDirection} = ${hostName}
    end
    section: options
      screenSaverSync = false
    end
  '';

  inputLeapTray = pkgs.writeShellApplication {
    name = "input-leap-tray";
    runtimeInputs = with pkgs; [
      bash
      coreutils
      jq
      systemd
      tailscale
      yad
    ];
    text = ''
      SELF="$0"
      PEER="${cfg.peerName}"
      SERVICE="input-leap-server.service"
      POLL_INTERVAL=5

      if [ "''${1:-}" = "toggle" ]; then
        if systemctl --user is-active --quiet "$SERVICE"; then
          systemctl --user stop "$SERVICE"
        else
          systemctl --user start "$SERVICE"
        fi
        if [ -n "''${2:-}" ]; then
          kill -USR1 "$2" 2>/dev/null || true
        fi
        exit 0
      fi

      yad_pid=""
      sleep_pid=""
      last_state=""
      woken=0
      fifo_dir=""

      peer_online() {
        tailscale status --json 2>/dev/null \
          | jq -e --arg peer "$PEER" '
              .Self.Online == true and any(
                .Peer // {} | .[];
                (.HostName == $peer or (.DNSName | split(".")[0]) == $peer) and .Online == true
              )
            ' >/dev/null 2>&1
      }

      service_active() {
        systemctl --user is-active --quiet "$SERVICE"
      }

      stop_tray() {
        if [ -n "$yad_pid" ]; then
          printf 'quit\n' >&3 2>/dev/null || true
          exec 3>&- 2>/dev/null || true
          kill "$yad_pid" 2>/dev/null || true
          wait "$yad_pid" 2>/dev/null || true
          yad_pid=""
        fi
        if [ -n "$fifo_dir" ]; then
          rm -rf "$fifo_dir"
          fifo_dir=""
        fi
        last_state=""
      }

      start_tray() {
        local fifo init_icon
        fifo_dir="$(mktemp -d "''${XDG_RUNTIME_DIR:-/tmp}/input-leap-tray.XXXXXX")"
        fifo="$fifo_dir/pipe"
        mkfifo -m 600 "$fifo"
        exec 3<>"$fifo"
        rm -rf "$fifo_dir"
        fifo_dir=""

        if service_active; then
          init_icon="barrier-connected"
        else
          init_icon="barrier-disconnected"
        fi

        yad --notification \
          --listen \
          --no-middle \
          --image="$init_icon" \
          --separator='|' \
          --item-separator='!' \
          --command="$SELF toggle $$" \
          <&3 3>&- >/dev/null 2>&1 &
        yad_pid=$!
        last_state=""
      }

      sync_tray() {
        local state icon tooltip label menu_icon
        if service_active; then
          state="active"
          icon="barrier-connected"
          tooltip="Input Leap: ativo ($PEER)"
          label="Desligar bypass"
          menu_icon="barrier-disconnected"
        else
          state="inactive"
          icon="barrier-disconnected"
          tooltip="Input Leap: desligado ($PEER)"
          label="Ligar bypass"
          menu_icon="barrier-connected"
        fi

        [ "$state" = "$last_state" ] && return 0

        if ! {
          printf 'icon:%s\n' "$icon"
          printf 'tooltip:%s\n' "$tooltip"
          printf 'menu:%s!%s toggle %s!%s\n' "$label" "$SELF" "$$" "$menu_icon"
        } >&3 2>/dev/null; then
          stop_tray
          return 0
        fi

        last_state="$state"
      }

      cleanup() {
        stop_tray
        [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
      }

      wake() {
        woken=1
        [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
      }

      trap 'exit 0' INT TERM
      trap cleanup EXIT
      trap wake USR1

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
          sleep "$POLL_INTERVAL" &
          sleep_pid=$!
          wait "$sleep_pid" 2>/dev/null || true
          sleep_pid=""
        fi
      done
    '';
  };
in
{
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
      type = lib.types.str;
      default = "up";
    };

    oppositeDirection = lib.mkOption {
      type = lib.types.str;
      default = "down";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 24800;
    };
  };

  config = lib.mkMerge [
    {
      environment.systemPackages = [ pkgs.input-leap ];
    }

    (lib.mkIf (cfg.role == "server") {
      networking.firewall.allowedTCPPorts = [ cfg.port ];

      systemd.user.services = {
        input-leap-server = {
          description = "Input Leap KVM Server";
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          wantedBy = [ "graphical-session.target" ];
          serviceConfig = {
            ExecStart = "${pkgs.input-leap}/bin/input-leaps -f --no-tray --disable-crypto --name ${hostName} --config ${serverConf}";
            Restart = "on-failure";
            RestartSec = 2;
          };
        };

        input-leap-tray = {
          description = "Input Leap dynamic tray toggle";
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          wantedBy = [ "graphical-session.target" ];
          serviceConfig = {
            ExecStart = lib.getExe inputLeapTray;
            Restart = "on-failure";
            RestartSec = 5;
          };
        };
      };
    })

    (lib.mkIf (cfg.role == "client") {
      systemd.user.services.input-leap-client = {
        description = "Input Leap KVM Client";
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "${pkgs.input-leap}/bin/input-leapc -f --no-tray --disable-crypto --name ${hostName} ${cfg.serverHost}";
          Restart = "on-failure";
          RestartSec = 2;
        };
      };
    })
  ];
}
