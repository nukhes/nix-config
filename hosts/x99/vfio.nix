{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) user;

  vmName = "win11";
  vmStorageDir = "/mnt/kootion512/winnt";
  vmCanonicalDir = "/var/lib/win11";
  win11Template = ./win11-template.xml;
  runDir = "/run/win11-vfio";

  gpu = {
    video = "0000:03:00.0";
    audio = "0000:03:00.1";
  };

  usbDevices = [
    {
      vendor = "258a";
      product = "013b";
      alias = "ua-usb-kbd";
      label = "sino wealth keyboard";
    }
    {
      vendor = "1d57";
      product = "fa60";
      alias = "ua-usb-mouse";
      label = "xenta 2.4g mouse/keyboard";
    }
    {
      vendor = "0573";
      product = "1573";
      alias = "ua-usb-audio";
      label = "csctek onboard usb audio";
    }
  ];

  # patch cpuid leaf 0x40000000 ("KVMKVMKVM" -> "GenuineIntel") for ring-0 anti-cheats
  qemuGhosted = pkgs.qemu_kvm.overrideAttrs (old: {
    pname = "qemu-ghosted";
    postPatch = (old.postPatch or "") + ''
      substituteInPlace target/i386/kvm/kvm.c \
        --replace-fail 'memcpy(signature, "KVMKVMKVM\0\0\0", 12);' \
                       'memcpy(signature, "GenuineIntel", 12);'
    '';
  });

  # unified libvirt qemu hook and host gpu restore helper
  vfioGpuHook = pkgs.writeShellApplication {
    name = "x99-vfio-gpu";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.kmod
      pkgs.psmisc
      pkgs.systemd
    ];
    text = ''
      set_console() {
        local vt_val="$1" fb_op="''${2:-}"
        for vt in /sys/class/vtconsole/vtcon*; do
          [ -e "$vt/bind" ] && printf '%s\n' "$vt_val" > "$vt/bind" 2>/dev/null || true
        done
        if [ -n "$fb_op" ]; then
          for fb in efi-framebuffer simple-framebuffer; do
            [ -e "/sys/bus/platform/drivers/$fb/$fb_op" ] && printf '%s.0\n' "$fb" > "/sys/bus/platform/drivers/$fb/$fb_op" 2>/dev/null || true
          done
        fi
      }

      restore_gpu() {
        for dev in ${gpu.video} ${gpu.audio}; do
          [ -e "/sys/bus/pci/drivers/vfio-pci/$dev" ] && printf '%s\n' "$dev" > /sys/bus/pci/drivers/vfio-pci/unbind 2>/dev/null || true
          printf '\n' > "/sys/bus/pci/devices/$dev/driver_override" 2>/dev/null || true
        done
        modprobe -r vfio_pci 2>/dev/null || true
        modprobe -a nvidia nvidia_modeset nvidia_uvm nvidia_drm 2>/dev/null || true
        modprobe snd_hda_intel 2>/dev/null || true
        [ ! -e "/sys/bus/pci/devices/${gpu.video}/driver" ] && [ -e /sys/bus/pci/drivers/nvidia/bind ] \
          && printf '%s\n' "${gpu.video}" > /sys/bus/pci/drivers/nvidia/bind 2>/dev/null || true
        [ ! -e "/sys/bus/pci/devices/${gpu.audio}/driver" ] && [ -e /sys/bus/pci/drivers/snd_hda_intel/bind ] \
          && printf '%s\n' "${gpu.audio}" > /sys/bus/pci/drivers/snd_hda_intel/bind 2>/dev/null || true
        # rebind vtconsole only; nvidia_drm owns display modesetting
        set_console 1
        rm -f /run/agetty.autologged
        systemctl start getty@tty1.service || true
        if [ -f "${runDir}/ollama-was-active" ]; then
          rm -f "${runDir}/ollama-was-active"
          systemctl start ollama.service 2>/dev/null || true
        fi
      }

      prepare_gpu() {
        mkdir -p /var/log/libvirt "${runDir}"
        exec >> /var/log/libvirt/custom_hooks.log 2>&1
        printf '=== [%s] prepare (single gpu passthrough) ===\n' "$(date)"

        if [ ! -d /sys/kernel/iommu_groups ] || [ -z "$(ls -A /sys/kernel/iommu_groups 2>/dev/null)" ]; then
          printf 'error: iommu is not enabled on host.\n' >&2
          exit 1
        fi
        for req in "${vmCanonicalDir}/win11.raw" "${vmCanonicalDir}/vbios.rom"; do
          [ -f "$req" ] || { printf 'error: missing required file: %s\n' "$req" >&2; exit 1; }
        done

        if systemctl is-active --quiet ollama.service 2>/dev/null; then
          touch "${runDir}/ollama-was-active"
          systemctl stop ollama.service 2>/dev/null || true
        else
          rm -f "${runDir}/ollama-was-active"
        fi

        systemctl stop getty@tty1.service 2>/dev/null || true
        while read -r sid _; do
          if [ "$(loginctl show-session "$sid" -p TTY --value 2>/dev/null || true)" = "tty1" ]; then
            loginctl terminate-session "$sid" 2>/dev/null || true
          fi
        done < <(loginctl list-sessions --no-legend 2>/dev/null || true)
        trap 'printf "error in prepare: restoring host gpu...\n" >&2; restore_gpu || true' ERR
        sleep 2
        set_console 0 unbind
        fuser -k -9 /dev/nvidia* /dev/dri/* 2>/dev/null || true
        sleep 1
        modprobe -r nvidia_drm nvidia_modeset nvidia_uvm nvidia 2>/dev/null || true
        for dev in ${gpu.video} ${gpu.audio}; do
          [ -e "/sys/bus/pci/devices/$dev/driver/unbind" ] && printf '%s\n' "$dev" > "/sys/bus/pci/devices/$dev/driver/unbind" 2>/dev/null || true
        done
        modprobe vfio-pci
        for dev in ${gpu.video} ${gpu.audio}; do
          printf 'vfio-pci\n' > "/sys/bus/pci/devices/$dev/driver_override"
          printf '%s\n' "$dev" > /sys/bus/pci/drivers/vfio-pci/bind 2>/dev/null || true
        done
        for dev in ${gpu.video} ${gpu.audio}; do
          if [ "$(basename "$(readlink -f "/sys/bus/pci/devices/$dev/driver" 2>/dev/null || true)")" != "vfio-pci" ]; then
            printf 'error: %s is not bound to vfio-pci\n' "$dev" >&2
            false
          fi
        done
        trap - ERR
        printf '=== [%s] gpu bound to vfio ===\n' "$(date)"
      }

      case "''${1:-}:''${2:-}:''${3:-}" in
        restore::) restore_gpu ;;
        ${vmName}:prepare:begin) prepare_gpu ;;
        ${vmName}:release:end)
          mkdir -p /var/log/libvirt
          exec >> /var/log/libvirt/custom_hooks.log 2>&1
          printf '=== [%s] release (host restore) ===\n' "$(date)"
          restore_gpu
          printf '=== [%s] host restored ===\n' "$(date)"
          ;;
      esac
    '';
  };

  dumpVbiosAndVirtioIso = pkgs.writeShellApplication {
    name = "x99-vfio-dump";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      rom_path="/sys/bus/pci/devices/${gpu.video}/rom"
      rom_enabled=0
      tmp_rom=""
      sudo="/run/wrappers/bin/sudo"
      cleanup() {
        [ "$rom_enabled" -eq 1 ] && printf '0\n' | "$sudo" ${pkgs.coreutils}/bin/tee "$rom_path" >/dev/null || true
        [ -n "$tmp_rom" ] && rm -f "$tmp_rom"
      }
      trap cleanup EXIT

      "$sudo" -v
      mkdir -p "${vmCanonicalDir}/isos"
      install -m 0644 "${pkgs.virtio-win.src}" "${vmCanonicalDir}/isos/virtio-win.iso"
      printf 'virtio iso copied to %s/isos/virtio-win.iso\n' "${vmCanonicalDir}"

      tmp_rom="$(mktemp "${vmCanonicalDir}/.vbios.rom.XXXXXX")"
      printf '1\n' | "$sudo" ${pkgs.coreutils}/bin/tee "$rom_path" >/dev/null
      rom_enabled=1
      "$sudo" ${pkgs.coreutils}/bin/cat "$rom_path" > "$tmp_rom"
      if [ ! -s "$tmp_rom" ]; then
        printf 'error: dumped vbios is empty; keeping existing file intact.\n' >&2
        exit 1
      fi
      mv -f "$tmp_rom" "${vmCanonicalDir}/vbios.rom"
      tmp_rom=""
      printf 'vbios saved to %s/vbios.rom\n' "${vmCanonicalDir}"
    '';
  };

  x99VfioRescue = pkgs.writeShellApplication {
    name = "x99-vfio-rescue";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      sudo="/run/wrappers/bin/sudo"
      "$sudo" ${pkgs.procps}/bin/pkill -9 -x qemu-system-x86_64 2>/dev/null || true
      "$sudo" ${pkgs.systemd}/bin/systemctl restart libvirtd 2>/dev/null || true
      sleep 1
      "$sudo" ${lib.getExe vfioGpuHook} restore
    '';
  };

  win11Ctl = pkgs.writeShellApplication {
    name = "win11-ctl";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.libvirt
      pkgs.usbutils
      pkgs.util-linux
    ];
    text = ''
      export LC_ALL=C
      export LIBVIRT_DEFAULT_URI="qemu:///system"
      vm_state() { virsh domstate ${vmName} 2>/dev/null || true; }

      cmd_start() {
        if [ ! -d /sys/kernel/iommu_groups ] || [ -z "$(ls -A /sys/kernel/iommu_groups 2>/dev/null)" ]; then
          printf 'error: iommu is not enabled.\n' >&2
          exit 1
        fi
        case "$(vm_state)" in
          running) printf 'vm %s is already running.\n' "${vmName}"; return 0 ;;
          paused)  virsh resume ${vmName}; return 0 ;;
          ""|"shut off")
            install -m 0644 "${win11Template}" "${vmCanonicalDir}/win11-template.xml" 2>/dev/null || true
            virsh define "${win11Template}"
            ;;
        esac
        for req in "${vmCanonicalDir}/win11.raw" "${vmCanonicalDir}/vbios.rom"; do
          [ -f "$req" ] || { printf 'error: %s not found.\n' "$req" >&2; exit 1; }
        done
        virsh net-info default 2>/dev/null | grep -q "Active:.*yes" || virsh net-start default 2>/dev/null || true
        virsh start ${vmName}
      }

      cmd_stop() {
        local force=0 state
        for arg in "$@"; do
          case "$arg" in
            -f|--force|force) force=1 ;;
            -h|--help) printf 'usage: %s [-f|--force]\n' "$(basename "$0")"; return 0 ;;
          esac
        done
        state="$(vm_state)"
        if [ "$state" = "shut off" ] || [ -z "$state" ]; then
          printf 'vm %s is already stopped.\n' "${vmName}"
          return 0
        fi
        [ "$force" -eq 1 ] && { virsh destroy ${vmName}; return 0; }
        virsh shutdown ${vmName} 2>/dev/null || true
        for _ in $(seq 1 25); do
          state="$(vm_state)"
          [ "$state" = "shut off" ] || [ -z "$state" ] && return 0
          sleep 1
        done
        virsh destroy ${vmName}
      }

      cmd_status() {
        local state
        state="$(vm_state)"
        printf 'vm %s: %s\n' "${vmName}" "''${state:-undefined}"
        if [ "$state" = "running" ]; then
          virsh dominfo ${vmName} 2>/dev/null | grep -E "Id:|Name:|CPU|Max memory:|Used memory:|State:" || true
          virsh qemu-monitor-command ${vmName} --hmp "info usb" 2>/dev/null || true
          virsh domblklist ${vmName} 2>/dev/null || true
        fi
      }

      reattach_device() {
        local vendor="$1" product="$2" alias="$3" label="$4" is_udev="$5"
        (
          umask 0007
          flock -w 10 9 || exit 0
          [ "$is_udev" -eq 1 ] && sleep 1
          lsusb -d "''${vendor}:''${product}" >/dev/null 2>&1 || exit 0
          local tmp_xml
          tmp_xml="$(mktemp "${runDir}/usb-''${vendor}-''${product}.XXXXXX.xml")"
          trap 'rm -f "$tmp_xml"' EXIT
          cat > "$tmp_xml" <<EOF
      <hostdev mode="subsystem" type="usb" managed="yes">
        <source startupPolicy="optional">
          <vendor id="0x''${vendor}"/>
          <product id="0x''${product}"/>
        </source>
        <alias name="''${alias}"/>
      </hostdev>
      EOF
          for attempt in 1 2; do
            virsh detach-device ${vmName} "$tmp_xml" --live >/dev/null 2>&1 || true
            sleep 0.5
            if [ "$attempt" -eq 1 ]; then
              virsh attach-device ${vmName} "$tmp_xml" --live >/dev/null 2>&1 && break
              sleep 1
            else
              virsh attach-device ${vmName} "$tmp_xml" --live
            fi
          done
          printf '[%s] [usb-hotplug] %s (%s:%s) synced.\n' "$(date)" "$label" "$vendor" "$product"
        ) 9>"${runDir}/usb-''${vendor}-''${product}.lock"
      }

      cmd_usb() {
        local is_udev=0 rc=0
        if [ "''${1:-}" = "--udev" ]; then
          is_udev=1
          shift
        fi
        [ "$(vm_state)" = "running" ] || return 0
        if [ "$is_udev" -eq 1 ]; then
          mkdir -p /var/log/libvirt 2>/dev/null || true
          exec >> /var/log/libvirt/custom_hooks.log 2>&1
        fi
        mkdir -p "${runDir}" 2>/dev/null || true
        if [ -n "''${1:-}" ] && [ -n "''${2:-}" ]; then
          case "$1:$2" in
            ${lib.concatMapStringsSep "\n" (
              d:
              ''${d.vendor}:${d.product}) reattach_device "${d.vendor}" "${d.product}" "${d.alias}" "${d.label}" "$is_udev" ;;''
            ) usbDevices}
            *) reattach_device "$1" "$2" "ua-usb-$1-$2" "usb device" "$is_udev" ;;
          esac
        else
          ${lib.concatMapStringsSep "\n" (
            d: ''reattach_device "${d.vendor}" "${d.product}" "${d.alias}" "${d.label}" "$is_udev" || rc=1''
          ) usbDevices}
          return "$rc"
        fi
      }

      case "$(basename "$0")" in
        win11-start) cmd_start ;;
        win11-stop) cmd_stop "$@" ;;
        win11-status) cmd_status ;;
        win11-restart)
          for arg in "$@"; do
            case "$arg" in
              -h|--help) printf 'usage: win11-restart [-f|--force]\n'; exit 0 ;;
            esac
          done
          cmd_stop "$@"
          sleep 2
          cmd_start
          ;;
        win11-usb-reattach) cmd_usb "$@" ;;
        *) printf 'unknown command: %s\n' "$(basename "$0")" >&2; exit 1 ;;
      esac
    '';
  };

  win11Tools = pkgs.runCommand "win11-tools" { } ''
    mkdir -p "$out/bin"
    for cmd in win11-start win11-stop win11-status win11-restart win11-usb-reattach; do
      ln -s ${lib.getExe win11Ctl} "$out/bin/$cmd"
    done
  '';
in
{
  boot = {
    kernelParams = [
      "intel_iommu=on"
      "iommu=pt"
      "pcie_acs_override=downstream,multifunction"
      "usbcore.autosuspend=-1"
      "kvm.ignore_msrs=1"
      "kvm.report_ignored_msrs=0"
      "vfio_iommu_type1.allow_unsafe_interrupts=1"
      "kvm_intel.nested=0"
    ];
    kernelModules = [
      "vfio"
      "vfio_iommu_type1"
      "vfio_pci"
    ];
  };

  virtualisation.libvirtd.qemu = {
    package = qemuGhosted;
    runAsRoot = true;
  };

  systemd.tmpfiles.rules = [
    "d ${runDir} 0770 root libvirtd - -"
    "d ${vmStorageDir} 0775 ${user.name} ${user.group} - -"
    "d ${vmStorageDir}/isos 0775 ${user.name} ${user.group} - -"
    "L+ ${vmCanonicalDir} - - - - ${vmStorageDir}"
    "d /var/lib/libvirt/hooks 0755 root root - -"
    "L+ /var/lib/libvirt/hooks/qemu 0755 root root - ${lib.getExe vfioGpuHook}"
  ];

  services.udev.extraRules = lib.concatMapStringsSep "\n" (
    d:
    ''ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${d.vendor}", ATTR{idProduct}=="${d.product}", RUN+="${pkgs.systemd}/bin/systemd-run --no-block --collect ${win11Tools}/bin/win11-usb-reattach --udev ${d.vendor} ${d.product}"''
  ) usbDevices;

  environment = {
    systemPackages = [
      pkgs.virt-manager
      pkgs.virtio-win
      pkgs.swtpm
      pkgs.pciutils
      pkgs.libguestfs
      dumpVbiosAndVirtioIso
      win11Tools
      x99VfioRescue
    ];

    sessionVariables.LIBVIRT_DEFAULT_URI = "qemu:///system";

    shellAliases = {
      win-start = "win11-start";
      win-stop = "win11-stop";
      win-status = "win11-status";
      win-restart = "win11-restart";
      win-usb = "win11-usb-reattach";
    };
  };
}
