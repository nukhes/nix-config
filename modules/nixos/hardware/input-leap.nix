{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.inputLeap;
  hostName = config.networking.hostName;
  oppositeDirection =
    {
      up = "down";
      down = "up";
      left = "right";
      right = "left";
    }
    .${cfg.peerDirection};

  serverConf = pkgs.writeText "input-leap.conf" ''
    section: screens
      ${hostName}:
      ${cfg.peerName}:
    end
    section: links
      ${hostName}:
        ${cfg.peerDirection} = ${cfg.peerName}
      ${cfg.peerName}:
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
      PEER="${cfg.peerName}"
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

  isServer = cfg.role == "server";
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

  config = {
    environment.systemPackages = [ pkgs.input-leap ];
    networking.firewall.allowedTCPPorts = lib.mkIf isServer [ cfg.port ];

    systemd.user.services =
      if isServer then
        {
          input-leap-server =
            mkService "Input Leap KVM Server"
              "${pkgs.input-leap}/bin/input-leaps -f --no-tray --disable-crypto --address :${toString cfg.port} --name ${hostName} --config ${serverConf}"
              2;
          input-leap-tray = mkService "Input Leap dynamic tray toggle" (lib.getExe inputLeapTray) 5;
        }
      else
        {
          input-leap-client =
            mkService "Input Leap KVM Client"
              "${pkgs.input-leap}/bin/input-leapc -f --no-tray --disable-crypto --name ${hostName} ${cfg.serverHost}:${toString cfg.port}"
              2;
        };
  };
}
