{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.x99.vfio;
  inherit (config.my) user;

  vmName = "win11";
  vmStorageDir = cfg.storageDir;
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
      label = "Teclado Sino Wealth";
    }
    {
      vendor = "1d57";
      product = "fa60";
      alias = "ua-usb-mouse";
      label = "Mouse/Teclado Xenta 2.4G";
    }
    {
      vendor = "0573";
      product = "1573";
      alias = "ua-usb-audio";
      label = "Áudio USB Onboard CSCTEK";
    }
  ];

  # Patch CPUID leaf 0x40000000 ("KVMKVMKVM" -> "GenuineIntel") for Ring-0 anti-cheats.
  qemuGhosted = pkgs.qemu_kvm.overrideAttrs (old: {
    pname = "qemu-ghosted";
    postPatch = (old.postPatch or "") + ''
      substituteInPlace target/i386/kvm/kvm.c \
        --replace-fail 'memcpy(signature, "KVMKVMKVM\0\0\0", 12);' \
                       'memcpy(signature, "GenuineIntel", 12);'
    '';
  });

  # Shared GPU/host restore script used by both libvirt release hook and emergency rescue.
  restoreHostGpu = pkgs.writeShellApplication {
    name = "x99-vfio-restore-gpu";
    runtimeInputs = with pkgs; [
      coreutils
      kmod
      systemd
    ];
    text = ''
      for dev in ${gpu.video} ${gpu.audio}; do
        [ -e "/sys/bus/pci/drivers/vfio-pci/$dev" ] && printf '%s\n' "$dev" > /sys/bus/pci/drivers/vfio-pci/unbind 2>/dev/null || true
        printf '\n' > "/sys/bus/pci/devices/$dev/driver_override" 2>/dev/null || true
      done

      modprobe -r vfio_pci 2>/dev/null || true
      modprobe nvidia
      modprobe nvidia_modeset
      modprobe nvidia_uvm
      modprobe nvidia_drm

      if [ ! -e "/sys/bus/pci/devices/${gpu.video}/driver" ] && [ -e /sys/bus/pci/drivers/nvidia/bind ]; then
        printf '%s\n' "${gpu.video}" > /sys/bus/pci/drivers/nvidia/bind 2>/dev/null || true
      fi
      if [ -e /sys/bus/pci/drivers/snd_hda_intel/bind ]; then
        printf '%s\n' "${gpu.audio}" > /sys/bus/pci/drivers/snd_hda_intel/bind 2>/dev/null || true
      fi

      for vt in /sys/class/vtconsole/vtcon*; do
        [ -e "$vt/bind" ] && printf '1\n' > "$vt/bind" 2>/dev/null || true
      done
      for fb in efi-framebuffer simple-framebuffer; do
        [ -e "/sys/bus/platform/drivers/$fb/bind" ] && printf '%s.0\n' "$fb" > "/sys/bus/platform/drivers/$fb/bind" 2>/dev/null || true
      done

      systemctl start display-manager.service || true
      if [ -f "${runDir}/ollama-was-active" ]; then
        rm -f "${runDir}/ollama-was-active"
        systemctl start ollama.service 2>/dev/null || true
      fi
    '';
  };

  qemuHookPrepare = pkgs.writeShellApplication {
    name = "qemu-hook-prepare-${vmName}";
    runtimeInputs = with pkgs; [
      coreutils
      kmod
      psmisc
      systemd
    ];
    text = ''
      mkdir -p /var/log/libvirt "${runDir}"
      chmod 700 "${runDir}"
      exec >> /var/log/libvirt/custom_hooks.log 2>&1

      printf '=== [%s] PREPARE (Single GPU Passthrough) ===\n' "$(date)"

      if [ ! -d /sys/kernel/iommu_groups ] || [ -z "$(ls -A /sys/kernel/iommu_groups 2>/dev/null)" ]; then
        printf 'ERRO: IOMMU não está ativo no host.\n' >&2
        exit 1
      fi
      for req in "${vmCanonicalDir}/win11.raw" "${vmCanonicalDir}/vbios.rom"; do
        [ -f "$req" ] || { printf 'ERRO: arquivo obrigatório ausente: %s\n' "$req" >&2; exit 1; }
      done

      rollback() {
        printf 'ERRO no PREPARE: restaurando GPU do host...\n' >&2
        ${lib.getExe restoreHostGpu} || true
      }

      if systemctl is-active --quiet ollama.service 2>/dev/null; then
        touch "${runDir}/ollama-was-active"
        systemctl stop ollama.service 2>/dev/null || true
      else
        rm -f "${runDir}/ollama-was-active"
      fi

      systemctl stop display-manager.service || true
      trap rollback ERR
      sleep 2

      for vt in /sys/class/vtconsole/vtcon*; do
        [ -e "$vt/bind" ] && printf '0\n' > "$vt/bind" 2>/dev/null || true
      done
      for fb in efi-framebuffer simple-framebuffer; do
        [ -e "/sys/bus/platform/drivers/$fb/unbind" ] && printf '%s.0\n' "$fb" > "/sys/bus/platform/drivers/$fb/unbind" 2>/dev/null || true
      done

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

      trap - ERR
      printf '=== [%s] GPU transferida para VFIO ===\n' "$(date)"
    '';
  };

  qemuHookRelease = pkgs.writeShellApplication {
    name = "qemu-hook-release-${vmName}";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      mkdir -p /var/log/libvirt
      exec >> /var/log/libvirt/custom_hooks.log 2>&1
      printf '=== [%s] RELEASE (Restauração do Host) ===\n' "$(date)"
      ${lib.getExe restoreHostGpu}
      printf '=== [%s] Host restaurado ===\n' "$(date)"
    '';
  };

  qemuHookDispatcher = pkgs.writeShellScript "libvirt-qemu-hook" ''
    guest="''${1:-}" op="''${2:-}" sub="''${3:-}"
    if [ "$guest" = "${vmName}" ]; then
      if [ "$op" = "prepare" ] && [ "$sub" = "begin" ]; then
        exec ${lib.getExe qemuHookPrepare}
      elif [ "$op" = "release" ] && [ "$sub" = "end" ]; then
        exec ${lib.getExe qemuHookRelease}
      fi
    fi
  '';

  dumpVbiosAndVirtioIso = pkgs.writeShellApplication {
    name = "x99-vfio-dump";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      output_dir="${vmCanonicalDir}"
      iso_dir="$output_dir/isos"
      rom_path="/sys/bus/pci/devices/${gpu.video}/rom"
      rom_enabled=0
      sudo="/run/wrappers/bin/sudo"

      cleanup_rom() {
        [ "$rom_enabled" -eq 1 ] && printf '0\n' | "$sudo" tee "$rom_path" >/dev/null || true
      }
      trap cleanup_rom EXIT

      "$sudo" -v
      mkdir -p "$iso_dir"
      install -m 0644 "${pkgs.virtio-win.src}" "$iso_dir/virtio-win.iso"
      printf 'ISO VirtIO copiada para %s/virtio-win.iso\n' "$iso_dir"

      printf '1\n' | "$sudo" tee "$rom_path" >/dev/null
      rom_enabled=1
      "$sudo" cat "$rom_path" > "$output_dir/vbios.rom"
      printf 'VBIOS salvo em %s/vbios.rom\n' "$output_dir"
    '';
  };

  win11Start = pkgs.writeShellApplication {
    name = "win11-start";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      libvirt
    ];
    text = ''
      virsh_cmd=(virsh -c qemu:///system)
      if [ ! -d /sys/kernel/iommu_groups ] || [ -z "$(ls -A /sys/kernel/iommu_groups 2>/dev/null)" ]; then
        printf 'ERRO: IOMMU não está ativo.\n' >&2
        exit 1
      fi

      state="$("''${virsh_cmd[@]}" domstate ${vmName} 2>/dev/null || true)"
      case "$state" in
        running) printf 'VM %s já está em execução.\n' "${vmName}"; exit 0 ;;
        paused)  "''${virsh_cmd[@]}" resume ${vmName}; exit 0 ;;
        ""|"shut off")
          install -m 0644 "${win11Template}" "${vmCanonicalDir}/win11-template.xml" 2>/dev/null || true
          "''${virsh_cmd[@]}" define "${win11Template}"
          ;;
      esac

      for req in "${vmCanonicalDir}/win11.raw" "${vmCanonicalDir}/vbios.rom"; do
        [ -f "$req" ] || { printf 'ERRO: %s não encontrado.\n' "$req" >&2; exit 1; }
      done

      if ! "''${virsh_cmd[@]}" net-info default 2>/dev/null | grep -q "Active:.*yes"; then
        "''${virsh_cmd[@]}" net-start default 2>/dev/null || true
      fi

      "''${virsh_cmd[@]}" start ${vmName}
    '';
  };

  win11Stop = pkgs.writeShellApplication {
    name = "win11-stop";
    runtimeInputs = with pkgs; [
      coreutils
      libvirt
    ];
    text = ''
      virsh_cmd=(virsh -c qemu:///system)
      force=0
      for arg in "$@"; do
        case "$arg" in
          -f|--force|force) force=1 ;;
          -h|--help) printf 'Uso: win11-stop [-f|--force]\n'; exit 0 ;;
        esac
      done

      state="$("''${virsh_cmd[@]}" domstate ${vmName} 2>/dev/null || true)"
      if [ "$state" = "shut off" ] || [ -z "$state" ]; then
        printf 'VM %s já está desligada.\n' "${vmName}"
        exit 0
      fi

      if [ "$force" -eq 1 ]; then
        "''${virsh_cmd[@]}" destroy ${vmName}
        exit 0
      fi

      "''${virsh_cmd[@]}" shutdown ${vmName} 2>/dev/null || true
      for _ in $(seq 1 25); do
        state="$("''${virsh_cmd[@]}" domstate ${vmName} 2>/dev/null || true)"
        [ "$state" = "shut off" ] || [ -z "$state" ] && exit 0
        sleep 1
      done
      "''${virsh_cmd[@]}" destroy ${vmName}
    '';
  };

  win11Status = pkgs.writeShellApplication {
    name = "win11-status";
    runtimeInputs = with pkgs; [
      gnugrep
      libvirt
    ];
    text = ''
      virsh_cmd=(virsh -c qemu:///system)
      state="$("''${virsh_cmd[@]}" domstate ${vmName} 2>/dev/null || printf 'não definida')"
      printf 'VM %s: %s\n' "${vmName}" "$state"
      if [ "$state" = "running" ]; then
        "''${virsh_cmd[@]}" dominfo ${vmName} 2>/dev/null | grep -E "Id:|Name:|Nome:|CPU|Max memory:|Used memory:|State:|Estado:" || true
        "''${virsh_cmd[@]}" qemu-monitor-command ${vmName} --hmp "info usb" 2>/dev/null || true
        "''${virsh_cmd[@]}" domblklist ${vmName} 2>/dev/null || true
      fi
    '';
  };

  win11Restart = pkgs.writeShellApplication {
    name = "win11-restart";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      ${lib.getExe win11Stop} "$@"
      sleep 2
      ${lib.getExe win11Start}
    '';
  };

  usbCaseArms = lib.concatMapStringsSep "\n" (d: ''
    ${d.vendor}:${d.product}) reattach_device "${d.vendor}" "${d.product}" "${d.alias}" "${d.label}" ;;
  '') usbDevices;

  usbAllCalls = lib.concatMapStringsSep "\n" (d: ''
    reattach_device "${d.vendor}" "${d.product}" "${d.alias}" "${d.label}"
  '') usbDevices;

  win11UsbReattach = pkgs.writeShellApplication {
    name = "win11-usb-reattach";
    runtimeInputs = with pkgs; [
      coreutils
      libvirt
      usbutils
      util-linux
    ];
    text = ''
      virsh_cmd=(virsh -c qemu:///system)
      is_udev=0
      if [ "''${1:-}" = "--udev" ]; then
        is_udev=1
        shift
        mkdir -p /var/log/libvirt 2>/dev/null || true
        exec >> /var/log/libvirt/custom_hooks.log 2>&1
      fi

      state="$("''${virsh_cmd[@]}" domstate ${vmName} 2>/dev/null || true)"
      [ "$state" = "running" ] || exit 0

      mkdir -p "${runDir}"
      chmod 700 "${runDir}" 2>/dev/null || true

      reattach_device() {
        local vendor="$1" product="$2" alias="$3" label="$4"
        local lockfile="${runDir}/usb-''${vendor}-''${product}.lock"
        (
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
          "''${virsh_cmd[@]}" detach-device ${vmName} "$tmp_xml" --live >/dev/null 2>&1 || true
          sleep 0.5
          if ! "''${virsh_cmd[@]}" attach-device ${vmName} "$tmp_xml" --live >/dev/null 2>&1; then
            sleep 1
            "''${virsh_cmd[@]}" detach-device ${vmName} "$tmp_xml" --live >/dev/null 2>&1 || true
            sleep 0.5
            "''${virsh_cmd[@]}" attach-device ${vmName} "$tmp_xml" --live
          fi
          printf '[%s] [USB-Hotplug] %s (%s:%s) sincronizado.\n' "$(date)" "$label" "$vendor" "$product"
        ) 9>"$lockfile"
      }

      if [ -n "''${1:-}" ] && [ -n "''${2:-}" ]; then
        case "$1:$2" in
          ${usbCaseArms}
          *) reattach_device "$1" "$2" "ua-usb-custom" "Dispositivo USB" ;;
        esac
      else
        ${usbAllCalls}
      fi
    '';
  };

  x99VfioRescue = pkgs.writeShellApplication {
    name = "x99-vfio-rescue";
    runtimeInputs = with pkgs; [
      coreutils
      procps
      systemd
    ];
    text = ''
      sudo="/run/wrappers/bin/sudo"
      "$sudo" pkill -9 -x qemu-system-x86_64 2>/dev/null || true
      "$sudo" systemctl restart libvirtd 2>/dev/null || true
      sleep 1
      "$sudo" ${lib.getExe restoreHostGpu}
    '';
  };

  usbUdevRules = lib.concatMapStringsSep "\n" (
    d:
    ''ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${d.vendor}", ATTR{idProduct}=="${d.product}", RUN+="${pkgs.systemd}/bin/systemd-run --no-block --collect ${lib.getExe win11UsbReattach} --udev ${d.vendor} ${d.product}"''
  ) usbDevices;
in
{
  options.my.x99.vfio.storageDir = lib.mkOption {
    type = lib.types.str;
    default = "/mnt/kootion512/winnt";
    description = "Physical storage directory for Windows 11 VFIO VM files.";
  };

  config = {
    boot = {
      kernelParams = [
        "intel_iommu=on"
        "iommu=pt"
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
      "d ${vmStorageDir} 0775 ${user.name} ${user.group} - -"
      "d ${vmStorageDir}/isos 0775 ${user.name} ${user.group} - -"
      "L+ ${vmCanonicalDir} - - - - ${vmStorageDir}"
      "d /var/lib/libvirt/hooks 0755 root root - -"
      "L+ /var/lib/libvirt/hooks/qemu 0755 root root - ${qemuHookDispatcher}"
    ];

    services.udev.extraRules = usbUdevRules;

    environment = {
      systemPackages = with pkgs; [
        virt-manager
        virtio-win
        swtpm
        pciutils
        libguestfs
        dumpVbiosAndVirtioIso
        win11Start
        win11Stop
        win11Status
        win11Restart
        win11UsbReattach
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
  };
}
