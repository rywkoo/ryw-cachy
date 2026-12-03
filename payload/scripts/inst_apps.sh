#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PACMAN_LIST="$SCRIPT_DIR/pac_1.lst"
AUR_LIST="$SCRIPT_DIR/pac_2.lst"
AUR_OPTIONAL_LIST="$SCRIPT_DIR/pac_2_optional.lst"
for manifest in "$PACMAN_LIST" "$AUR_LIST" "$AUR_OPTIONAL_LIST"; do
    [[ -f "$manifest" ]] || { printf 'Package manifest missing: %s\n' "$manifest" >&2; exit 1; }
done

read_manifest() {
    sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' "$1" | awk '!seen[$0]++'
}
mapfile -t PACMAN_PACKAGES < <(read_manifest "$PACMAN_LIST")
mapfile -t AUR_PACKAGES < <(read_manifest "$AUR_LIST")
mapfile -t AUR_OPTIONAL_PACKAGES < <(read_manifest "$AUR_OPTIONAL_LIST")

command -v sudo >/dev/null 2>&1 || { echo 'sudo is required.' >&2; exit 1; }
command -v paru >/dev/null 2>&1 || { echo 'paru bootstrap failed; cannot install AUR packages.' >&2; exit 1; }

failures=()
if ((${#PACMAN_PACKAGES[@]})); then
    echo "Installing ${#PACMAN_PACKAGES[@]} official repository packages (non-interactive)..."
    if ! sudo pacman -S --needed --noconfirm "${PACMAN_PACKAGES[@]}"; then
        echo 'Grouped repository install failed; retrying one package at a time to identify unavailable names.' >&2
        for package in "${PACMAN_PACKAGES[@]}"; do
            sudo pacman -S --needed --noconfirm "$package" || failures+=("repo:$package")
        done
    fi
fi

install_aur_group() {
    local manifest_label="$1"; shift
    (($#)) || return 0
    echo "Installing $manifest_label AUR packages non-interactively: $*"
    echo 'AUR PKGBUILDs are third-party code; review them separately if you do not trust these packages.' >&2
    paru -S --needed --noconfirm --skipreview --noupgrademenu --removemake --sudoloop "$@"
}

if ! install_aur_group 'required' "${AUR_PACKAGES[@]}"; then
    echo 'Grouped required AUR install failed; retrying packages individually.' >&2
    for package in "${AUR_PACKAGES[@]}"; do
        paru -S --needed --noconfirm --skipreview --noupgrademenu --removemake --sudoloop "$package" || failures+=("AUR:$package")
    done
fi

if ((${#AUR_OPTIONAL_PACKAGES[@]})); then
    echo 'Installing optional AUR extras; failures here will not stop the core setup.'
    for package in "${AUR_OPTIONAL_PACKAGES[@]}"; do
        if paru -S --needed --noconfirm --skipreview --noupgrademenu --removemake --sudoloop "$package"; then
            printf '[ OK ] Optional AUR package: %s\n' "$package"
        else
            printf '[WARN] Optional AUR package could not be installed: %s\n' "$package" >&2
        fi
    done
fi

if ((${#failures[@]})); then
    printf '\nRequired packages not installed:\n' >&2
    printf '  - %s\n' "${failures[@]}" >&2
    exit 1
fi
printf 'All required repository and AUR packages are installed.\n'
