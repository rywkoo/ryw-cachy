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

[[ -f /etc/arch-release ]] || die 'This installer is intended for Arch-based systems such as CachyOS.'
[[ "$EUID" -ne 0 ]] || die 'Run this as your normal user, not with sudo.'
command -v pacman >/dev/null 2>&1 || die 'pacman is required.'
command -v sudo >/dev/null 2>&1 || die 'sudo is required.'
[[ -d "$BUNDLE_DIR/payload/extra/.config/hypr" ]] || die 'Hyprland config is missing.'
for file in inst_apps.sh inst_wal.sh inst_shl.sh inst_defaults.sh finalize_install.sh verify_install.sh generate_wal_assets.py; do
    [[ -f "$SCRIPTS/$file" ]] || die "Installer payload is incomplete: $file"
done
[[ -f "$SCRIPTS/pac_1.lst" && -f "$SCRIPTS/pac_2.lst" && -f "$SCRIPTS/pac_2_optional.lst" ]] || die 'One or more package manifests are missing.'

# Catch malformed installer scripts before updating or changing the system.
for script in "$BUNDLE_DIR/install.sh" "$SCRIPTS"/*.sh; do
    bash -n "$script" || die "Bash syntax check failed: $script"
done
python3 - "$SCRIPTS/generate_wal_assets.py" <<'PYVALIDATE'
import pathlib, sys
source = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
compile(source, sys.argv[1], "exec")
PYVALIDATE

mkdir -p "$LOG_DIR" "$STATE/backups"
exec > >(tee -a "$LOG_FILE") 2>&1

cat <<'INTRO'
RyW CachyOS user-space setup

This installer will:
  1. Update installed packages and install the listed dependencies without yes/no prompts.
  2. Install required and optional AUR packages non-interactively (review prompts are skipped).
  3. Back up and merge the actual RyW Hyprland, Waybar, QuickShell, Rofi, Cava, Kitty and Zsh configs.
  4. Preserve unrelated CachyOS configs and Noctalia while replacing only bundled paths.
  5. Install Oh My Zsh and Zsh plugins, smoke-test interactive Zsh, then set Zsh as the login shell.
  6. Generate Pywal assets and run static configuration, executable and Zsh startup checks.

It will NOT install/configure drivers, CUDA, kernels, bootloaders, login managers,
fonts, CachyOS's app manager, or system services. It will not replace PipeWire,
NetworkManager, Bluetooth, or Mesa.

Note: AUR packages are third-party build scripts. --skipreview and --noconfirm skip
interactive review/approval. Only the required and optional curated AUR manifests in payload/scripts/pac_2*.lst are used.
INTRO
printf '\nLog: %s\n' "$LOG_FILE"

# One sudo authentication prompt at most; all later privileged commands reuse its ticket.
sudo -v || die 'sudo authentication failed.'

# Keep the Arch/CachyOS package database and installed packages synchronized first.
sudo pacman -Syu --noconfirm

# Fresh CachyOS may not include paru by default. Install the AUR helper from the
# configured CachyOS repositories together with the build and download tools.
sudo pacman -S --needed --noconfirm git base-devel curl paru
command -v paru >/dev/null 2>&1 || die 'paru could not be installed from the configured CachyOS repositories.'

bash "$SCRIPTS/inst_apps.sh"

# Smile is referenced by SUPER+PERIOD. Flatpak and Flathub are configured non-interactively.
if command -v flatpak >/dev/null 2>&1; then
    if ! flatpak remotes --system --columns=name | grep -qx flathub; then
        sudo flatpak remote-add --system --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
    fi
    if ! flatpak info --system it.mijorus.smile >/dev/null 2>&1; then
        sudo flatpak install --system --noninteractive --assumeyes flathub it.mijorus.smile
    else
        echo '[ OK ] Smile is already installed system-wide.'
    fi
else
    echo '[WARN] Flatpak is not available; Smile was skipped.'
fi

# Merge user configuration (rather than deleting unrelated CachyOS settings).
bash "$SCRIPTS/inst_wal.sh" "$BUNDLE_DIR/payload"

# Configure the Zsh startup files and account shell only after package/config deployment.
bash "$SCRIPTS/inst_shl.sh" "$SCRIPTS"

# Set default file handlers and generate Pywal/Waybar assets.
bash "$SCRIPTS/inst_defaults.sh"
bash "$SCRIPTS/finalize_install.sh"

if [[ -x "$SCRIPTS/verify_install.sh" ]]; then
    bash "$SCRIPTS/verify_install.sh"
fi

cat <<SUMMARY

RyW user-space installation finished.

The previous ~/.config tree and ~/.zshenv are backed up under:
  $STATE/backups/
Installer log:
  $LOG_FILE

No login manager, bootloader, GPU driver, kernel, system service, PipeWire,
NetworkManager, Bluetooth, or Mesa setup was modified.

Next: log out, choose the Hyprland session in your login screen, and sign in.
Keep Noctalia installed until Hyprland, Waybar and QuickShell have been tested.
SUMMARY
