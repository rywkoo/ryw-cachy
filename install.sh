#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

BUNDLE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SCRIPTS="$BUNDLE_DIR/payload/scripts"
STATE="$HOME/.local/state/ryw-installer"
STAMP="$(date +%Y%m%d-%H%M%S)"
LOG_DIR="$STATE/logs"
LOG_FILE="$LOG_DIR/install-$STAMP.log"

die() { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }

[[ -f /etc/arch-release ]] || die "This installer is intended for Arch-based systems such as CachyOS."
[[ "$EUID" -ne 0 ]] || die "Run this as your normal user, not with sudo."
command -v pacman >/dev/null 2>&1 || die "pacman is required."
command -v sudo >/dev/null 2>&1 || die "sudo is required."
command -v paru >/dev/null 2>&1 || die "paru is required for AUR packages. Install it first: sudo pacman -S paru"
[[ -d "$BUNDLE_DIR/payload/extra/.config/hypr" ]] || die "Hyprland config is missing."
[[ -f "$SCRIPTS/inst_apps.sh" && -f "$SCRIPTS/inst_wal.sh" ]] || die "Installer payload is incomplete."

mkdir -p "$LOG_DIR" "$STATE/backups"
exec > >(tee -a "$LOG_FILE") 2>&1

cat <<'INTRO'
RyW CachyOS user-space setup

This installer intentionally does NOT:
  - install, replace, or configure GPU drivers, CUDA, kernels, or bootloaders
  - install or configure SDDM, greetd, or any other login manager
  - enable/disable system services or change the system default target
  - install fonts
  - install Bazaar or replace the CachyOS application manager
  - modify /etc/pacman.conf
  - replace CachyOS's existing PipeWire, NetworkManager, Bluetooth, or Mesa setup

It installs applications and dependencies used by the supplied RyW dotfiles,
then backs up and deploys the bundled user configuration.
INTRO

printf '\nLog: %s\n' "$LOG_FILE"
read -r -p "Continue? [y/N] " answer
[[ "$answer" =~ ^[Yy]$ ]] || exit 0

sudo -v

# Full upgrade first, avoiding partial-upgrade package installation.
sudo pacman -Syu

# Install user-space packages and configuration dependencies.
bash "$SCRIPTS/inst_apps.sh"

# Smile is referenced by a keybind. Install it only if Flatpak is available.
if command -v flatpak >/dev/null 2>&1; then
    if ! flatpak remotes --columns=name | grep -qx flathub; then
        sudo flatpak remote-add --system flathub https://flathub.org/repo/flathub.flatpakrepo
    fi
    flatpak install --system --noninteractive flathub it.mijorus.smile
else
    echo "[WARN] Flatpak is not installed; Smile emoji picker was skipped."
fi

# Deploy configuration with a timestamped backup. This is a user operation, not root.
bash "$SCRIPTS/inst_wal.sh" "$BUNDLE_DIR/payload"

# Configure Zsh only after its files and packages have been installed.
bash "$SCRIPTS/inst_shl.sh" "$SCRIPTS"

# Restore user-level default apps and generate wallpaper colors.
bash "$SCRIPTS/inst_defaults.sh"
bash "$SCRIPTS/finalize_install.sh"

cat <<SUMMARY

RyW user-space installation finished.

No driver, kernel, bootloader, display-manager, font, CachyOS app-manager,
NetworkManager, Bluetooth, or PipeWire system configuration was changed.

Configuration backup: $STATE/backups/
Installer log: $LOG_FILE

Review warnings and test Hyprland before removing Noctalia or changing your
login session. This installer does not change your current login manager.
SUMMARY
