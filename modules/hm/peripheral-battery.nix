_:

{
  hm.modules.common =
    {
      lib,
      pkgs,
      ...
    }:
    let
      peripheralBatteryWatch =
        pkgs.writers.writePython3Bin "peripheral-battery-watch"
          {
            flakeIgnore = [ "E501" ];
          }
          ''
            import argparse
            import errno
            import glob
            import os
            import select
            import signal
            import socket
            import subprocess
            import sys
            import time

            NETLINK_KOBJECT_UEVENT = 15
            UDEV_MCAST_GROUP = 2  # Eventos pós-aplicação de regras udev (inclui ACLs uaccess)


            def parse_xenta_telemetry(packet: bytes):
                """
                Decodifica frame de telemetria de 5 bytes da família OEM Xenta/Compx/Beken
                (receptor 2.4GHz 1d57:fa60 e cabo USB 1d57:215a — Attack Shark V3/X3/X6/X11, Delux, etc.):
                  03 [MOD] 40 [ST] [NN]
                    MOD: sub-ID do modelo (ex.: 0xe5 em X3/X6/X11, 0xea no V3)
                    40:  opcode de telemetria válida (filtra quedas de link como 03 xx 01 00 00)
                    ST:  0x01 = bateria (Discharging), 0x03 = carregando (Charging)
                    NN:  0x00..0x64 (0%..100%)
                """
                if len(packet) < 5:
                    return None
                if packet[0] != 0x03 or packet[2] != 0x40:
                    return None
                state = packet[3]
                level = packet[4]
                if level > 100:
                    return None
                if state == 0x03:
                    status = "Full" if level == 100 else "Charging"
                elif state == 0x01:
                    status = "Discharging"
                else:
                    return None
                return (level, status)


            # Registro extensível de protocolos hidraw proprietários.
            # Periféricos padrão (Bluetooth GATT, Logitech HID++, etc.) já são expostos
            # nativamente pelo kernel em /sys/class/power_supply/* (scope == Device).
            # Modos wireless e wired do mesmo periférico compartilham o mesmo "id" lógico
            # para evitar entradas duplicadas na barra.
            PROTOCOLS = [
                {
                    "id": "xenta-mouse",
                    "name": "mouse",
                    "kind": "mouse",
                    "vid": "1d57",
                    "pid": "fa60",
                    "interface": "02",
                    "parser": parse_xenta_telemetry,
                },
                {
                    "id": "xenta-mouse",
                    "name": "mouse",
                    "kind": "mouse",
                    "vid": "1d57",
                    "pid": "215a",
                    "interface": "02",
                    "parser": parse_xenta_telemetry,
                },
            ]


            def runtime_dir() -> str:
                base = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/peripheral-battery-{os.getuid()}"
                path = os.path.join(base, "peripheral-battery")
                os.makedirs(path, mode=0o700, exist_ok=True)
                return path


            def state_file_path(slug: str) -> str:
                return os.path.join(runtime_dir(), f"{slug}.state")


            def write_state(slug: str, name: str, kind: str, capacity: int, status: str) -> None:
                target = state_file_path(slug)
                tmp = f"{target}.tmp.{os.getpid()}"
                now = int(time.time())
                content = (
                    f"name={name}\n"
                    f"kind={kind}\n"
                    f"capacity={capacity}\n"
                    f"status={status}\n"
                    f"updated={now}\n"
                )
                with open(tmp, "w", encoding="utf-8") as fh:
                    fh.write(content)
                os.replace(tmp, target)


            def remove_state(slug: str) -> bool:
                target = state_file_path(slug)
                try:
                    os.unlink(target)
                    return True
                except FileNotFoundError:
                    return False


            def notify_status_bar() -> None:
                try:
                    subprocess.run(
                        ["${pkgs.systemd}/bin/systemctl", "--user", "kill", "-s", "USR1", "dwm-status.service"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        check=False,
                        timeout=1,
                    )
                except Exception:
                    pass


            def inspect_hidraw_sysfs(sys_path: str):
                uevent_path = os.path.join(sys_path, "device", "uevent")
                vid = pid = None
                try:
                    with open(uevent_path, encoding="utf-8") as fh:
                        for line in fh:
                            if line.startswith("HID_ID="):
                                parts = line.strip().split("=", 1)[1].split(":")
                                if len(parts) == 3:
                                    vid = parts[1][-4:].lower()
                                    pid = parts[2][-4:].lower()
                                break
                except OSError:
                    return None

                if not vid or not pid:
                    return None

                iface = None
                iface_path = os.path.join(sys_path, "device", "..", "bInterfaceNumber")
                try:
                    with open(iface_path, encoding="utf-8") as fh:
                        iface = fh.read().strip().lower()
                except OSError:
                    pass

                return (vid, pid, iface)


            def discover_devices():
                found = {}
                for sys_path in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
                    info = inspect_hidraw_sysfs(sys_path)
                    if not info:
                        continue
                    vid, pid, iface = info
                    devnode = f"/dev/{os.path.basename(sys_path)}"
                    for proto in PROTOCOLS:
                        if proto["vid"] != vid or proto["pid"] != pid:
                            continue
                        if proto["interface"] is not None and proto["interface"] != iface:
                            continue
                        found[devnode] = proto
                        break
                return found


            def open_netlink_udev():
                try:
                    sock = socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM, NETLINK_KOBJECT_UEVENT)
                    sock.bind((0, UDEV_MCAST_GROUP))
                    sock.setblocking(False)
                    return sock
                except OSError:
                    return None


            def main() -> int:
                parser = argparse.ArgumentParser(
                    description="Daemon leve e agnóstico para telemetria de bateria de periféricos hidraw."
                )
                parser.add_argument(
                    "--debug",
                    action="store_true",
                    help="Imprime dispositivos detectados e pacotes brutos em stderr.",
                )
                args = parser.parse_args()

                running = True

                def handle_stop(_signum, _frame):
                    nonlocal running
                    running = False

                signal.signal(signal.SIGTERM, handle_stop)
                signal.signal(signal.SIGINT, handle_stop)

                nl_sock = open_netlink_udev()
                if args.debug:
                    mode = "netlink-udev" if nl_sock is not None else "polling"
                    print(f"[peripheral-battery-watch] iniciado ({mode})", file=sys.stderr, flush=True)

                # devnode -> {"fd": int, "proto": dict, "last": (cap, status) | None, "last_write": float}
                open_devs = {}
                # slug -> último devnode que escreveu o arquivo de estado
                last_writer = {}

                def close_device(devnode: str):
                    entry = open_devs.pop(devnode, None)
                    if entry is None:
                        return
                    try:
                        os.close(entry["fd"])
                    except OSError:
                        pass
                    slug = entry["proto"]["id"]
                    if last_writer.get(slug) == devnode:
                        last_writer.pop(slug, None)
                        if remove_state(slug):
                            notify_status_bar()
                    if args.debug:
                        print(f"[peripheral-battery-watch] desconectado: {devnode}", file=sys.stderr, flush=True)

                def reconcile():
                    desired = discover_devices()
                    for devnode in list(open_devs.keys()):
                        if devnode not in desired:
                            close_device(devnode)
                    for devnode, proto in desired.items():
                        if devnode in open_devs:
                            continue
                        try:
                            fd = os.open(devnode, os.O_RDONLY | os.O_NONBLOCK)
                        except OSError as exc:
                            if args.debug:
                                print(
                                    f"[peripheral-battery-watch] falha ao abrir {devnode}: {exc}",
                                    file=sys.stderr,
                                    flush=True,
                                )
                            continue
                        open_devs[devnode] = {
                            "fd": fd,
                            "proto": proto,
                            "last": None,
                            "last_write": 0.0,
                        }
                        if args.debug:
                            print(
                                f"[peripheral-battery-watch] monitorando {devnode} ({proto['id']})",
                                file=sys.stderr,
                                flush=True,
                            )

                reconcile()

                try:
                    while running:
                        read_list = [entry["fd"] for entry in open_devs.values()]
                        if nl_sock is not None:
                            read_list.append(nl_sock)
                        timeout = 30.0 if nl_sock is not None else 5.0

                        try:
                            readable, _, _ = select.select(read_list, [], [], timeout)
                        except InterruptedError:
                            continue

                        if not readable:
                            reconcile()
                            continue

                        need_reconcile = False

                        if nl_sock is not None and nl_sock in readable:
                            while True:
                                try:
                                    raw = nl_sock.recv(8192)
                                except BlockingIOError:
                                    break
                                except OSError:
                                    break
                                if b"SUBSYSTEM=hidraw" in raw or b"/hidraw/" in raw:
                                    need_reconcile = True

                        fd_to_dev = {entry["fd"]: devnode for devnode, entry in open_devs.items()}
                        for item in readable:
                            if item == nl_sock:
                                continue
                            devnode = fd_to_dev.get(item)
                            if devnode is None:
                                continue
                            entry = open_devs[devnode]
                            try:
                                packet = os.read(item, 64)
                            except BlockingIOError:
                                continue
                            except OSError as exc:
                                if exc.errno in (errno.ENODEV, errno.EIO, errno.EBADF):
                                    close_device(devnode)
                                    need_reconcile = True
                                continue

                            if not packet:
                                close_device(devnode)
                                need_reconcile = True
                                continue

                            if args.debug:
                                print(
                                    f"[{entry['proto']['id']}] {packet.hex(' ')}",
                                    file=sys.stderr,
                                    flush=True,
                                )

                            parsed = entry["proto"]["parser"](packet)
                            if parsed is None:
                                continue

                            cap, status = parsed
                            now_mono = time.monotonic()
                            slug = entry["proto"]["id"]
                            changed = entry["last"] != (cap, status) or last_writer.get(slug) != devnode
                            if changed or (now_mono - entry["last_write"] >= 60.0):
                                entry["last"] = (cap, status)
                                entry["last_write"] = now_mono
                                last_writer[slug] = devnode
                                write_state(
                                    slug,
                                    entry["proto"]["name"],
                                    entry["proto"]["kind"],
                                    cap,
                                    status,
                                )
                            if changed:
                                notify_status_bar()
                                if args.debug:
                                    print(
                                        f"[{entry['proto']['id']}] bateria={cap}% status={status}",
                                        file=sys.stderr,
                                        flush=True,
                                    )

                        if need_reconcile:
                            reconcile()
                finally:
                    for devnode in list(open_devs.keys()):
                        close_device(devnode)
                    if nl_sock is not None:
                        nl_sock.close()

                return 0


            if __name__ == "__main__":
                raise SystemExit(main())
          '';

      peripheralBattery = pkgs.writeShellApplication {
        name = "peripheral-battery";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          mode="text"
          if [ "''${1:-}" = "--status" ]; then
            mode="status"
          elif [ "''${1:-}" = "-h" ] || [ "''${1:-}" = "--help" ]; then
            printf 'Usage: peripheral-battery [--status]\n'
            exit 0
          fi

          max_age="''${PERIPHERAL_BATTERY_MAX_AGE:-3600}"
          printf -v now '%(%s)T' -1
          found=0
          status_parts=()

          icon_for_kind() {
            case "''${1,,}" in
              *mouse*|*pointer*) printf '󰍽' ;;
              *keyboard*|*kbd*) printf '󰌌' ;;
              *headset*|*headphone*|*audio*|*buds*) printf '󰋋' ;;
              *controller*|*gamepad*|*joystick*|*dualshock*|*dualsense*) printf '󰊴' ;;
              *) printf '󰂯' ;;
            esac
          }

          emit_entry() {
            local name="$1" kind="$2" cap="$3" st="$4"
            found=1
            if [ "$mode" = "status" ]; then
              local icon chg=""
              icon="$(icon_for_kind "$kind")"
              [ "$st" = "Charging" ] && chg="󰂄"
              status_parts+=("''${icon}''${chg} ''${cap}%")
            else
              printf '%s: %s%% (%s)\n' "$name" "$cap" "$st"
            fi
          }

          # Fonte 1 (padrão Linux/kernel): baterias de periféricos (scope == Device)
          for d in /sys/class/power_supply/*; do
            [ -d "$d" ] || continue
            [ -r "$d/scope" ] || continue
            read -r scope < "$d/scope" 2>/dev/null || continue
            [ "$scope" = "Device" ] || continue
            [ -r "$d/capacity" ] || continue
            read -r cap < "$d/capacity" 2>/dev/null || continue
            [[ "$cap" =~ ^[0-9]+$ ]] || continue
            read -r st < "$d/status" 2>/dev/null || st="Unknown"
            if [ -r "$d/model_name" ]; then
              read -r name < "$d/model_name" 2>/dev/null || name="$(basename "$d")"
            else
              name="$(basename "$d")"
            fi
            emit_entry "$name" "$name" "$cap" "$st"
          done

          # Fonte 2 (fallback hidraw): arquivos de estado em $XDG_RUNTIME_DIR/peripheral-battery/
          state_dir="''${XDG_RUNTIME_DIR:-/tmp/peripheral-battery-$(id -u)}/peripheral-battery"
          for f in "$state_dir"/*.state; do
            [ -r "$f" ] || continue
            name="" kind="device" cap="" st="Unknown" updated="0"
            while IFS='=' read -r k v; do
              case "$k" in
                name) name="$v" ;;
                kind) kind="$v" ;;
                capacity) cap="$v" ;;
                status) st="$v" ;;
                updated) updated="$v" ;;
              esac
            done < "$f"
            [[ "$cap" =~ ^[0-9]+$ ]] || continue
            [[ "$updated" =~ ^[0-9]+$ ]] || continue
            if (( max_age > 0 && now - updated > max_age )); then
              continue
            fi
            [ -n "$name" ] || name="$(basename "$f" .state)"
            emit_entry "$name" "$kind" "$cap" "$st"
          done

          if [ "$found" -eq 0 ]; then
            exit 1
          fi

          if [ "$mode" = "status" ]; then
            printf '%s\n' "''${status_parts[*]}"
          fi
        '';
      };
    in
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      home.packages = [
        peripheralBattery
        peripheralBatteryWatch
      ];

      systemd.user.services.peripheral-battery-watch = {
        Unit = {
          Description = "Event-driven hidraw peripheral battery watcher";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = lib.getExe peripheralBatteryWatch;
          Restart = "on-failure";
          RestartSec = 5;
          Nice = 10;
        };
        Install = {
          WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
