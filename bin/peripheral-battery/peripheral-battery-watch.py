#!/usr/bin/env python3
"""Event-driven hidraw peripheral battery watcher."""

import argparse
import errno
import glob
import os
import select
import shlex
import signal
import socket
import subprocess
import sys
import time

NETLINK_KOBJECT_UEVENT = 15
UDEV_MCAST_GROUP = 2


def parse_xenta_telemetry(packet: bytes):
    """Decode 5-byte telemetry frames from Xenta/Compx/Beken mice (1d57:fa60 / 1d57:215a)."""
    if len(packet) < 5 or packet[0] != 0x03 or packet[2] != 0x40:
        return None
    state, level = packet[3], packet[4]
    if level > 100:
        return None
    if state == 0x03:
        return (level, "Full" if level == 100 else "Charging")
    if state == 0x01:
        return (level, "Discharging")
    return None

# ==============================================================================
# HOW TO ADD NEW HIDRAW PERIPHERALS (MICE, KEYBOARDS, HEADSETS, CONTROLLERS)
# ==============================================================================
#
# 1. IDENTIFY THE DEVICE (VID, PID, AND INTERFACE)
#    Plug in the device/dongle and inspect sysfs to find which hidraw node
#    exposes the vendor/telemetry interface (usually not the standard mouse/kbd one):
#
#      grep -H . /sys/class/hidraw/hidraw*/device/uevent
#      grep -H . /sys/class/hidraw/hidraw*/device/../bInterfaceNumber
#
#    Extract the 4-char lowercase hex values from HID_ID=0003:0000<VID>:0000<PID>
#    and the 2-char interface number (e.g., "02", or None to match any interface).
#
# 2. REVERSE-ENGINEER THE BATTERY PACKET
#    Read raw HID reports from the target node while plugging/unplugging the
#    charging cable or waiting for telemetry bursts:
#
#      sudo hexdump -C /dev/hidrawX
#
#    Look for repeating frames where one byte represents battery capacity (0-100)
#    and another indicates charging state (e.g., discharging, charging, full).
#
#    * NOTE ON ACTIVE POLLING DEVICES (e.g., Logitech HID++, Corsair):
#      Some peripherals do not emit telemetry spontaneously and require the host
#      to send a query report first. To support those, extend the protocol dict
#      with a "probe" payload and send it via os.write(fd, probe) on open and
#      periodically inside the select() timeout loop.
#
# 3. IMPLEMENT PARSER & REGISTER IN PROTOCOLS
#    Write a stateless parser function with the signature:
#
#      def parse_<vendor>_telemetry(packet: bytes) -> tuple[int, str] | None:
#          # Return (capacity_0_to_100, status_str) on valid battery frame,
#          # or None to ignore unrelated HID traffic on the same interface.
#          # Standard status strings: "Discharging", "Charging", "Full"
#
#    Then append a new dict entry to PROTOCOLS below. Hotplug detection, atomic
#    state file updates ($XDG_RUNTIME_DIR/peripheral-battery/<id>.state), and
#    --on-change hooks will automatically work for the new entry.
# ==============================================================================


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
    content = (
        f"name={name}\n"
        f"kind={kind}\n"
        f"capacity={capacity}\n"
        f"status={status}\n"
        f"updated={int(time.time())}\n"
    )
    try:
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(content)
        os.replace(tmp, target)
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass


def remove_state(slug: str) -> bool:
    try:
        os.unlink(state_file_path(slug))
        return True
    except FileNotFoundError:
        return False


def run_hook(cmd: list[str] | None, debug: bool) -> None:
    if not cmd:
        return
    try:
        subprocess.run(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=1,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        if debug:
            print(f"[peripheral-battery-watch] hook failed: {exc}", file=sys.stderr, flush=True)


def inspect_hidraw_sysfs(sys_path: str):
    vid = pid = None
    try:
        with open(os.path.join(sys_path, "device", "uevent"), encoding="utf-8") as fh:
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
    try:
        with open(os.path.join(sys_path, "device", "..", "bInterfaceNumber"), encoding="utf-8") as fh:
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
            if proto["vid"] == vid and proto["pid"] == pid:
                if proto["interface"] is None or proto["interface"] == iface:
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
    parser = argparse.ArgumentParser(description="Event-driven hidraw peripheral battery watcher.")
    parser.add_argument("--on-change", default="", help="Command to invoke when battery state changes.")
    parser.add_argument("--debug", action="store_true", help="Print debug logs to stderr.")
    args = parser.parse_args()

    hook_cmd = shlex.split(args.on_change) if args.on_change else None

    class _StopSignal(Exception):
        pass

    def handle_stop(_signum, _frame):
        raise _StopSignal()

    signal.signal(signal.SIGTERM, handle_stop)
    signal.signal(signal.SIGINT, handle_stop)

    nl_sock = open_netlink_udev()
    open_devs = {}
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
                run_hook(hook_cmd, args.debug)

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
            except OSError:
                continue
            open_devs[devnode] = {"fd": fd, "proto": proto, "last": None, "last_write": 0.0}

    reconcile()

    try:
        while True:
            read_list = [entry["fd"] for entry in open_devs.values()]
            if nl_sock is not None:
                read_list.append(nl_sock)
            timeout = 30.0 if nl_sock is not None else 5.0
            readable, _, _ = select.select(read_list, [], [], timeout)
            if not readable:
                reconcile()
                continue

            need_reconcile = False
            if nl_sock is not None and nl_sock in readable:
                while True:
                    try:
                        raw = nl_sock.recv(8192)
                    except OSError as exc:
                        if exc.errno == errno.ENOBUFS:
                            need_reconcile = True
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
                    packet = os.read(item, 4096)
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
                    write_state(slug, entry["proto"]["name"], entry["proto"]["kind"], cap, status)
                if changed:
                    run_hook(hook_cmd, args.debug)

            if need_reconcile:
                reconcile()
    except _StopSignal:
        pass
    finally:
        for devnode in list(open_devs.keys()):
            close_device(devnode)
        if nl_sock is not None:
            nl_sock.close()

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
