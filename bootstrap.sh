#!/usr/bin/env bash
set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

info() { echo -e "${GREEN}[INFO]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; }

info "Starting NixOS configuration bootstrap..."

# --- 1. Checkups ---
info "Performing checkups..."

if [ ! -f "/etc/hostname" ]; then
    error "/etc/hostname not found. Cannot determine hostname."
    exit 1
fi
HOST=$(cat /etc/hostname)
info "Detected hostname: $HOST"

# Check for personal SSH keys
if ! ls "$HOME"/.ssh/id_* >/dev/null 2>&1; then
    warn "No SSH keys found in ~/.ssh/. You might not be able to clone via SSH."
    read -p "Press enter to continue anyway, or Ctrl+C to abort..."
fi

# Check for system SSH keys
if ! ls /etc/ssh/ssh_host_* >/dev/null 2>&1; then
    warn "No SSH host keys found in /etc/ssh/. Agenix decryption might fail."
    read -p "Press enter to continue anyway, or Ctrl+C to abort..."
fi

# Check for unwanted default XDG directories in home
for dir in Desktop Downloads Templates Public Documents Music Pictures Videos Projects; do
    if [ -d "$HOME/$dir" ]; then
        rmdir "$HOME/$dir" 2>/dev/null \
            && printf "Removed: ~/%s\n" "$dir" \
            || printf "Ignored (not empty): ~/%s\n" "$dir"
    fi
done

# --- 2. Git Clone ---
NIX_CONFIG_DIR="${NIX_CONFIG_DIR:-$HOME/src/nix-config}"
mkdir -p "$HOME/src" "$HOME/tmp" "$HOME/var"

if [ -d "$NIX_CONFIG_DIR" ]; then
    warn "$NIX_CONFIG_DIR already exists. Skipping clone step."
else
    info "Cloning repository..."
    if ! command -v git >/dev/null 2>&1; then
        info "Git is not installed. Using nix-shell to provide git..."
        nix-shell -p git --run "git clone git@github.com:nukhes/nix-config.git \"$NIX_CONFIG_DIR\""
    else
        git clone git@github.com:nukhes/nix-config.git "$NIX_CONFIG_DIR"
    fi
fi

# --- 3. NixOS Rebuild ---
info "Applying NixOS configuration for $HOST..."
cd "$NIX_CONFIG_DIR"
sudo nixos-rebuild switch --flake ".#$HOST"

# Ensure user can manage tailscale without sudo
sudo tailscale set --operator="$USER"

info "Bootstrap successfully completed!"
