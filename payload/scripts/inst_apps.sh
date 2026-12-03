#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PACMAN_LIST="$SCRIPT_DIR/pac_1.lst"
AUR_LIST="$SCRIPT_DIR/pac_2.lst"

for manifest in "$PACMAN_LIST" "$AUR_LIST"; do
    [[ -f "$manifest" ]] || { printf 'Package manifest missing: %s\n' "$manifest" >&2; exit 1; }
done

mapfile -t PACMAN_PACKAGES < <(sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' "$PACMAN_LIST" | awk '!seen[$0]++')
mapfile -t AUR_PACKAGES < <(sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' "$AUR_LIST" | awk '!seen[$0]++')

failures=()
if ((${#PACMAN_PACKAGES[@]})); then
    echo "Installing ${#PACMAN_PACKAGES[@]} official repository packages..."
    if ! sudo pacman -S --needed "${PACMAN_PACKAGES[@]}"; then
        echo "Grouped install failed; retrying official packages individually."
        for package in "${PACMAN_PACKAGES[@]}"; do
            sudo pacman -S --needed "$package" || failures+=("repo:$package")
        done
    fi
fi

if ((${#AUR_PACKAGES[@]})); then
    command -v paru >/dev/null 2>&1 || {
        echo "paru is required but was not found. Install it first with: sudo pacman -S paru" >&2
        exit 1
    }
    echo "Installing ${#AUR_PACKAGES[@]} AUR packages with paru."
    echo "Paru will show PKGBUILDs and ask for confirmation; review them before proceeding."
    for package in "${AUR_PACKAGES[@]}"; do
        paru -S --needed "$package" || failures+=("AUR:$package")
    done
fi

if ((${#failures[@]})); then
    printf '\nPackages not installed:\n' >&2
    printf '  - %s\n' "${failures[@]}" >&2
    exit 1
fi
echo "All requested packages are installed."
