#!/usr/bin/env bash
set -euo pipefail

REPO_SSH="git@github.com:nukhes/nix-config.git"
REPO_HTTPS="https://github.com/nukhes/nix-config.git"
NIX_CONFIG_DIR="${NIX_CONFIG_DIR:-$HOME/src/nix-config}"

log()  { printf '[bootstrap] %s\n' "$*"; }
warn() { printf '[bootstrap] WARN: %s\n' "$*" >&2; }
die()  { printf '[bootstrap] ERROR: %s\n' "$*" >&2; exit 1; }

OS="$(uname -s)"
HOST="${1:-$(hostname -s 2>/dev/null || cat /etc/hostname 2>/dev/null || true)}"
[ -n "$HOST" ] || die "Could not determine hostname (pass it as first argument)."

log "Target: $HOST ($OS)"

has_ssh_key=0
for k in "$HOME"/.ssh/id_ed25519 "$HOME"/.ssh/id_rsa; do
  if [ -f "$k" ]; then
    has_ssh_key=1
    break
  fi
done

if [ "$OS" = "Linux" ] && [ ! -f /etc/ssh/ssh_host_ed25519_key ]; then
  warn "/etc/ssh/ssh_host_ed25519_key not found; agenix decryption will fail until host key exists."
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
  if command -v git >/dev/null 2>&1; then
    git clone "$repo_url" "$NIX_CONFIG_DIR"
  else
    nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#git -c \
      git clone "$repo_url" "$NIX_CONFIG_DIR"
  fi
fi

cd "$NIX_CONFIG_DIR"

case "$OS" in
  Linux)
    log "Applying NixOS configuration (.#$HOST)..."
    sudo nixos-rebuild switch \
      --option extra-experimental-features 'nix-command flakes' \
      --flake ".#$HOST"
    if command -v tailscale >/dev/null 2>&1; then
      sudo tailscale set --operator="${USER:-$(id -un)}" || warn "tailscale operator setup skipped (daemon not ready?)"
    fi
    ;;
  Darwin)
    log "Applying nix-darwin configuration (.#$HOST)..."
    if command -v darwin-rebuild >/dev/null 2>&1; then
      sudo darwin-rebuild switch --flake ".#$HOST"
    else
      sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin -- switch --flake ".#$HOST"
    fi
    ;;
  *)
    die "Unsupported OS: $OS"
    ;;
esac

log "Bootstrap completed."
