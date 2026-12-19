# Windows 11 Single-GPU Passthrough (ArcGIS Pro)

Setup, operation, and recovery for the Windows 11 VM on `x99` with dedicated passthrough of the NVIDIA GeForce GTX 960 (GM206), 1:1 CPU pinning on the Intel Xeon E5-2676 v3, emulated TPM 2.0 (`swtpm`), native emulated NVMe, USB input/audio passthrough, and UEFI/OVMF.

Everything is declared in [`hosts/x99/vfio.nix`](../../hosts/x99/vfio.nix) and [`hosts/x99/win11-template.xml`](../../hosts/x99/win11-template.xml).

---

## Storage Layout & Asset Placement

`/var/lib/win11` is declaratively symlinked via `systemd.tmpfiles.rules` to `vmStorageDir` (`/mnt/kootion512/winnt`, configured in [`hosts/x99/vfio.nix`](../../hosts/x99/vfio.nix)):

```text
/var/lib/win11/ (-> /mnt/kootion512/winnt)
├── isos/
│   ├── win11.iso          <-- Windows 11 installer ISO (unattended efisys_noprompt.bin)
│   └── virtio-win.iso     <-- Optional VirtIO drivers ISO (dumped by x99-vfio-dump)
├── win11.raw              <-- Primary RAW virtual disk (120GB+, emulated NVMe)
├── vbios.rom              <-- Clean NVIDIA GTX 960 VBIOS dump
├── win11_VARS.fd          <-- UEFI NVRAM variables (managed by Libvirt)
└── win11-template.xml     <-- Installed copy of hosts/x99/win11-template.xml (updated on cold start)
```

All management commands (`win11-start`, `win11-stop`, `win11-restart`, `win11-status`, `win11-usb-reattach`, `x99-vfio-dump`, `x99-vfio-rescue`) are installed on `$PATH` from the Nix store, and the Libvirt hook is linked at `/var/lib/libvirt/hooks/qemu`.

---

## Initial Setup

### 1. Rebuild & Reboot with IOMMU

```bash
cd ~/src/nix-config
sudo nixos-rebuild boot --flake .#x99
sudo reboot
```

Verify IOMMU groups after reboot:

```bash
dmesg | grep -i -E "dmar|iommu"
```

### 2. Dump VBIOS & Place Assets

```bash
# Extracts clean GTX 960 VBIOS to /var/lib/win11/vbios.rom (and copies virtio-win.iso)
x99-vfio-dump

# Create primary RAW disk image
qemu-img create -f raw /var/lib/win11/win11.raw 120G
```

Place your Windows 11 installer ISO at `/var/lib/win11/isos/win11.iso`. To avoid OVMF's 4-second `"Press any key to boot from CD or DVD"` timeout before HDMI syncs, patch/build the ISO with Microsoft's unattended EFI catalog (`efisys_noprompt.bin` / `cdboot_noprompt.efi`).

*(No manual `virsh define` is required — `win11-start` automatically defines the domain from [`hosts/x99/win11-template.xml`](../../hosts/x99/win11-template.xml) on every cold start. Both CDROM entries use `startupPolicy='optional'`, so ISOs can be removed after installation.)*

---

## Running & Managing the VM

> [!WARNING]
> Because this is a **Single-GPU Passthrough** setup, starting the VM stops `ollama.service` (if active), stops `getty@tty1.service`, terminates the `tty1` X11 session, and detaches the GTX 960 from NixOS until the VM stops.
>
> Always keep an SSH session open from another device before starting the VM:
> ```bash
> ssh user@x99
> ```

| Action | Primary Command | Alias | Behavior |
| :--- | :--- | :--- | :--- |
| **Start VM** | `win11-start` | `win-start` | Checks IOMMU & assets, defines domain on cold start, starts `default` network, detaches GPU, and boots VM. |
| **Stop VM** | `win11-stop` | `win-stop` | Sends ACPI shutdown, waits up to 25s, falls back to `virsh destroy`. |
| **Force Stop** | `win11-stop -f` | `win-stop -f` | Immediately runs `virsh destroy win11` and triggers host restore hook. |
| **Restart VM** | `win11-restart` | `win-restart` | Stops VM, pauses 2s, and starts it again. |
| **Status** | `win11-status` | `win-status` | Shows domain state, CPU/RAM usage, attached USB devices, and block list. |
| **Reattach USB** | `win11-usb-reattach [vid pid]` | `win-usb` | Live-reattaches configured USB peripherals (or a custom `<vendor> <product>`) into the running VM. |
| **Emergency Rescue** | `x99-vfio-rescue` | — | Kills hung QEMU, restarts `libvirtd`, rebinds GPU/audio to `nvidia`/`snd_hda_intel`, rebinds `vtcon*`, restarts `getty@tty1.service` (autologin -> `startx` -> `dwm`), and restores `ollama.service` if it was active. |

---

## Hardware & Stealth Architecture

- **GPU Passthrough (GTX 960):** `0000:03:00.0` (video) and `0000:03:00.1` (HDMI audio) on PCIe root port `0x01` (`multifunction=on`) with clean VBIOS (`/var/lib/win11/vbios.rom`).
- **Anti-Cheat / Hypervisor Stealth:** Custom `qemu-ghosted` patches KVM CPUID leaf `0x40000000` (`"KVMKVMKVM"` -> `"GenuineIntel"`), mirrors host SMBIOS (`X99-P3` / AMI `5.11`), hides `<kvm><hidden state='on'/></kvm>` + `hypervisor`/`vmx`/`svm` CPUID flags, uses `kvm.ignore_msrs=1`, `kvm_intel.nested=0`, and `pcie_acs_override=downstream,multifunction`.
- **Network & Storage (Inbox Windows 11 Drivers):**
  - **Storage:** Emulated NVMe (`bus='nvme'`, serial `S6B0NL0T812345X`) — uses native Windows `stornvme.sys` (no VirtIO driver load required during WinPE setup, avoiding stripped-ISO file-picker bugs).
  - **Network:** Intel `e1000e` NIC with Intel OUI MAC (`00:1B:21:4A:3B:2C`) — native Windows 11 inbox driver; memory ballooning is disabled (`<memballoon model='none'/>`), so `virtio-win.iso` is optional.
- **USB Input & Onboard Audio Passthrough:**
  - Sino Wealth USB Keyboard (`258a:013b`, `ua-usb-kbd`)
  - Xenta 2.4G Wireless Mouse/Keyboard (`1d57:fa60`, `ua-usb-mouse`)
  - CSCTEK/Zoran Onboard USB Audio (`0573:1573`, `ua-usb-audio` — the X99-P3's rear 3.5mm jacks are wired to an internal USB DAC)
  - All marked `startupPolicy='optional'` with `guest-reset=false` / `usbcore.autosuspend=-1` and automatic `udev` hotplug rules calling `win11-usb-reattach --udev`.

---

## Windows 11 & ArcGIS Pro Post-Install

1. Boot installer with `win-start` and install directly onto **Drive 0 Unallocated Space (120 GB)** (NVMe detected natively).
2. Install the latest NVIDIA GeForce Game Ready driver for the GTX 960 and confirm GPU acceleration in Task Manager.
3. In **ArcGIS Pro -> Settings -> Options -> Display**, select **DirectX** (or **OpenGL**) and enable **hardware antialiasing**.

---

## Troubleshooting

- **Black screen / host did not restore:** connect via SSH and run `x99-vfio-rescue` (invokes `sudo` internally).
- **NVIDIA Code 43:** confirm `/var/lib/win11/vbios.rom` exists and matches `10de:116f`, `<kvm><hidden state='on'/></kvm>` is present, and both `03:00.0` and `03:00.1` are passed through.
- **Logs:**
  ```bash
  cat /var/log/libvirt/custom_hooks.log
  journalctl -u libvirtd -f
  cat /var/log/libvirt/qemu/win11.log
  dmesg | grep -i -E "vfio|nvidia|iommu"
  ```
