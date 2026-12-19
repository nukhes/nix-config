#!/usr/bin/env bash
set -euo pipefail

REPO_SSH="git@github.com:nukhes/nix-config.git"
REPO_HTTPS="https://github.com/nukhes/nix-config.git"
NIX_CONFIG_DIR="${NIX_CONFIG_DIR:-$HOME/src/nix-config}"
NIX_COMMUNITY_CACHE="https://nix-community.cachix.org"
NIX_COMMUNITY_KEY="nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="

log()  { printf '[bootstrap] %s\n' "$*"; }
warn() { printf '[bootstrap] WARN: %s\n' "$*" >&2; }
die()  { printf '[bootstrap] ERROR: %s\n' "$*" >&2; exit 1; }

OS="$(uname -s)"
if [ -d /data/data/com.termux.nix ] || command -v nix-on-droid >/dev/null 2>&1; then
  PLATFORM="droid"
elif [ "$OS" = "Linux" ]; then
  PLATFORM="nixos"
elif [ "$OS" = "Darwin" ]; then
  PLATFORM="darwin"
else
  die "Unsupported OS: $OS"
fi

if [ "$PLATFORM" = "droid" ]; then
  HOST="${1:-default}"
elif [ "$PLATFORM" = "darwin" ]; then
  HOST="${1:-darwin}"
else
  HOST="${1:-$(hostname -s 2>/dev/null || cat /etc/hostname 2>/dev/null || true)}"
fi
[ -n "$HOST" ] || die "Could not determine hostname (pass it as first argument)."

log "Target: $HOST ($PLATFORM / $OS)"

has_ssh_key=0
for k in "$HOME"/.ssh/id_ed25519 "$HOME"/.ssh/id_rsa; do
  if [ -f "$k" ]; then
    has_ssh_key=1
    break
  fi
done

if [ "$PLATFORM" = "nixos" ] && [ ! -f /etc/ssh/ssh_host_ed25519_key ]; then
  warn "/etc/ssh/ssh_host_ed25519_key not found; agenix decryption will fail until host key exists."
fi

if [ "$PLATFORM" = "droid" ]; then
  if command -v termux-wake-lock >/dev/null 2>&1; then
    termux-wake-lock || true
  else
    log "Tip: tap 'Acquire wakelock' in the Nix-on-Droid notification so Android doesn't suspend the build."
  fi
fi

mkdir -p "$(dirname "$NIX_CONFIG_DIR")" "$HOME/tmp" "$HOME/var"

if [ -d "$NIX_CONFIG_DIR" ]; then
  log "$NIX_CONFIG_DIR already exists; skipping clone."
else
  repo_url="$REPO_HTTPS"
  if [ "$has_ssh_key" -eq 1 ]; then
    repo_url="$REPO_SSH"
  else
    warn "No personal SSH private key found; cloning over HTTPS ($REPO_HTTPS)."
  fi

  log "Cloning $repo_url -> $NIX_CONFIG_DIR"
  if command -v git >/dev/null 2>&1 && { [ "$repo_url" = "$REPO_HTTPS" ] || command -v ssh >/dev/null 2>&1; }; then
    git clone "$repo_url" "$NIX_CONFIG_DIR"
  else
    shell_pkgs=(nixpkgs#git)
    if [ "$repo_url" = "$REPO_SSH" ] && ! command -v ssh >/dev/null 2>&1; then
      shell_pkgs+=(nixpkgs#openssh)
    fi
    nix --extra-experimental-features 'nix-command flakes' shell "${shell_pkgs[@]}" -c \
      git clone "$repo_url" "$NIX_CONFIG_DIR"
  fi
fi

cd "$NIX_CONFIG_DIR"

case "$PLATFORM" in
  nixos)
    log "Applying NixOS configuration (.#$HOST)..."
    sudo nixos-rebuild switch \
      --option extra-experimental-features 'nix-command flakes' \
      --flake ".#$HOST"
    if command -v tailscale >/dev/null 2>&1; then
      sudo tailscale set --operator="${USER:-$(id -un)}" || warn "tailscale operator setup skipped (daemon not ready?)"
    fi
    ;;
  darwin)
    log "Applying nix-darwin configuration (.#$HOST)..."
    if command -v darwin-rebuild >/dev/null 2>&1; then
      sudo darwin-rebuild switch --flake ".#$HOST"
    else
      sudo nix --extra-experimental-features 'nix-command flakes' run github:nix-darwin/nix-darwin -- switch --flake ".#$HOST"
    fi
    ;;
  droid)
    log "Applying nix-on-droid configuration (.#$HOST)..."
    switch_args=(
      switch
      --flake ".#$HOST"
      --option extra-substituters "$NIX_COMMUNITY_CACHE"
      --option extra-trusted-public-keys "$NIX_COMMUNITY_KEY"
    )
    if command -v nix-on-droid >/dev/null 2>&1; then
      nix-on-droid "${switch_args[@]}"
    else
      nix --extra-experimental-features 'nix-command flakes' \
        run github:nix-community/nix-on-droid -- "${switch_args[@]}"
    fi

    export PATH="$HOME/.nix-profile/bin:$PATH"
    if command -v termux-reload-settings >/dev/null 2>&1; then
      termux-reload-settings || warn "termux-reload-settings failed; restart the app to apply font/colors."
    fi
    if [ ! -d "$HOME/storage" ] && command -v termux-setup-storage >/dev/null 2>&1; then
      log "Requesting Android storage access (~/storage)..."
      termux-setup-storage || warn "termux-setup-storage skipped; run it manually after granting storage permission."
    fi

    log "Next steps on Android:"
    log "  1. Close and reopen the Nix-on-Droid app to start zsh with the new environment."
    if [ "$has_ssh_key" -eq 0 ]; then
      log "  2. Copy your private SSH key to ~/.ssh/id_ed25519 (chmod 700 ~/.ssh && chmod 600 ~/.ssh/id_ed25519) and run: agenix-decrypt"
    fi
    ;;
esac

log "Bootstrap completed."
