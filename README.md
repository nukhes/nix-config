# nix-config

declarative multi-host configuration for nixos, nix-darwin, and nix-on-droid.

## hosts

| host       | machine                 | arch           | role                           |
| ---------- | ----------------------- | -------------- | ------------------------------ |
| `x99`      | xeon x99 desktop        | x86_64-linux   | main workstation, build server |
| `x200`     | thinkpad x200           | x86_64-linux   | lightweight laptop             |
| `hackbook` | macbook air 6 (nixos)   | x86_64-linux   | portable workstation           |
| `darwin`   | macbook                 | aarch64-darwin | macos workstation              |
| `droid`    | android (nix-on-droid)  | aarch64-linux  | android/termux cli environment |

## bootstrap (fresh install)

### nixos & macos (`darwin`)

`bootstrap.sh` auto-detects NixOS, macOS, and Nix-on-Droid, clones the repo to `~/src/nix-config`, and runs the matching switch command (`nixos-rebuild`, `darwin-rebuild`, or `nix-on-droid`):

```bash
# for a reinstall of an existing host, restore ~/.ssh/id_ed25519 (and /etc/ssh/ssh_host_ed25519_key on nixos).
# for a brand-new host, do NOT copy /etc/ssh/ssh_host_* from another machine — re-key with agenix instead.
curl -sSL https://raw.githubusercontent.com/nukhes/nix-config/refs/heads/master/bootstrap.sh | bash
```

Pass an explicit host name if needed (`... | bash -s -- x200` or `darwin`).

### android (nix-on-droid)

1. install [Nix-on-Droid](https://f-droid.org/packages/com.termux.nix) from F-Droid and let initial bootstrap finish.
2. tap **Acquire wakelock** in the notification so Android does not suspend the build.
3. run the bootstrap script (no `curl` or `git` required):

```bash
nix --extra-experimental-features 'nix-command flakes' run nixpkgs#curl -- -sSL \
  https://raw.githubusercontent.com/nukhes/nix-config/refs/heads/master/bootstrap.sh | bash
```

4. reopen Nix-on-Droid to enter `zsh` (`BlexMono Nerd Font Mono`, `Ayu Dark`, `ZDOTDIR=~/.config/zsh`, `zellij` installed for manual launch).
5. to unlock `rclone`, `GEMINI_API_KEY`, and `NVIDIA_API_KEY` via `agenix`, place `~/.ssh/id_ed25519` (`chmod 700 ~/.ssh && chmod 600 ~/.ssh/id_ed25519`) and run `agenix-decrypt` (or `rebuild`).

## daily workflow & rebuilds

Built-in `zsh` helpers (defined in [modules/hm/base.nix](modules/hm/base.nix)):

| command | effect |
| --- | --- |
| `rebuild [host]` | switches local flake target (`nixos-rebuild`, `darwin-rebuild`, or `nix-on-droid switch --flake .#default`) |
| `upgrade [host]` | runs `nix flake update`, rebuilds, prunes old generations + GC on success, or reverts `flake.lock` on failure |
| `remote-rebuild <host> <user@target>` | builds locally and deploys remotely over SSH (`remote_rebuild_x200` targets `x200` over Tailscale) |
| `cleanup` | garbage-collects old store paths (and optimizes store on NixOS) |
| `agenix-add <file>` / `agenix-rekey` | edits or re-keys `agenix` secrets using `agenix-rules.nix` (`agenix-decrypt` on `droid`) |
| `nixfmt-run` | runs `statix fix .` and `nixfmt` across the repository (also enforced by `.githooks/pre-commit`) |

Manual commands (outside `zsh`):

```bash
cd ~/src/nix-config
sudo nixos-rebuild switch --flake .#$(hostname)   # nixos
sudo darwin-rebuild switch --flake .#darwin       # macos
nix-on-droid switch --flake .#default             # android (also exported as .#droid)
```

## architecture notes

- **x11 & dwm (`modules/nixos/hardware.nix`, `modules/hm/desktop.nix`):** `tty1` autologin (`autologinOnce = true`) launches `exec startx` from `.zprofile` (no display manager). `xorg` and `xsession` logs go to journald (`journalctl -t xorg -t xsession`). Screen lock is manual (`Mod+Shift+L` -> `lock-screen` -> `slock`), plus `xss-lock --ignore-xss` on laptops so closing the lid locks on AC power and before suspend without idle autolock.
- **x99 display & dpms (`hosts/x99/default.nix`, `bin/dpms-mouse-guard/`):** `srandrd` applies the `1920x1080_rb` CVT-RB modeline for the GWD Arzopa monitor; `dpms-mouse-guard` disables slave pointers during DPMS sleep (keyboard-only wake) and invokes `dpms-wake-handler` on wake to force HDMI TMDS re-sync.
- **xdg & zsh hygiene:** `ZDOTDIR` is set to `$HOME/.config/zsh` on NixOS and `droid`, with `~/.zshenv` suppressed.
- **suckless patching (`dwm`, `st`, `dmenu`, `slock`):** see [docs/suckless-patching.md](docs/suckless-patching.md).
- **windows 11 single-gpu vfio vm (`x99`):** see [docs/x99-gtx-960/vfio-vm.md](docs/x99-gtx-960/vfio-vm.md).

## remote build and deploy

Build a NixOS config locally (e.g. on `x99`) and deploy to a slower target (e.g. `x200`) over SSH/Tailscale.

### prerequisites

- Target reachable over LAN or Tailscale with `sshd` active (`sudo systemctl enable --now sshd`) and build host's SSH key authorized (`ssh-copy-id user@<target-ip>`).
- Target user is in `wheel` and `nix.settings.trusted-users` (configured in [lib/mkHost.nix](lib/mkHost.nix)).

### commands

```bash
cd ~/src/nix-config

# build locally, copy closure over ssh, and activate remotely
nixos-rebuild switch --flake .#x200 --target-host user@<target-ip> --elevate=sudo

# build, copy, and dry-activate without switching
nixos-rebuild dry-activate --flake .#x200 --target-host user@<target-ip> --elevate=sudo

# build, copy, and create a boot entry without switching the running system
nixos-rebuild boot --flake .#x200 --target-host user@<target-ip> --elevate=sudo

# build locally only (no remote copy)
nixos-rebuild build --flake .#x200
```

### troubleshooting

- **port 22 blocked before first switch:** `sudo iptables -I INPUT -p tcp --dport 22 -j ACCEPT` on target.
- **`lacks a signature`:** verify `nix.settings.trusted-users` in [lib/mkHost.nix](lib/mkHost.nix) includes the deploying user on the target.
- **slow/dropped transfer over wifi:** prefer wired Ethernet or add `ServerAliveInterval 15` / `ServerAliveCountMax 10` to `~/.ssh/config`.
- **`ca hash mismatch`:** run `sudo nix store verify --repair /nix/store/<hash>-<name>` on the build host.
- **`home-manager-user.service` exit-code 128:** fix SSH key permissions on target (`chmod 700 ~/.ssh && chmod 600 ~/.ssh/id_ed25519`).

## secrets management

Secrets are encrypted with [agenix](https://github.com/ryantm/agenix). Recipients are declared in [agenix-rules.nix](agenix-rules.nix); NixOS system secrets decrypt via `/etc/ssh/ssh_host_ed25519_key` (configured in [modules/nixos/base.nix](modules/nixos/base.nix)) and Home Manager user secrets decrypt via `~/.ssh/id_ed25519`.

```bash
cd ~/src/nix-config
agenix-add secrets/<name>.age     # edit/create secret (outside zsh: nix run github:ryantm/agenix -- -e ...)
agenix-rekey                      # re-key all secrets (outside zsh: nix run github:ryantm/agenix -- -r)
```

### provisioning a new host

1. Deploy the host initially (secret-dependent services will wait/fail until keyed).
2. Fetch the host's public key: `ssh root@<new-host-ip> 'cat /etc/ssh/ssh_host_ed25519_key.pub'`.
3. Add it to [agenix-rules.nix](agenix-rules.nix) and run `agenix-rekey`.
4. Redeploy so secret-dependent services start cleanly.

> **security warning:** never copy `/etc/ssh/ssh_host_*` from an existing machine to a new host; always let NixOS generate a unique host key and re-key via `agenix`.
