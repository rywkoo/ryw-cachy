#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

PAYLOAD_DIR="${1:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)}"
EXTRA_DIR="$PAYLOAD_DIR/extra"
CONFIG_SOURCE="$EXTRA_DIR/.config"
STATE="$HOME/.local/state/ryw-installer/backups"
STAMP="$(date +%Y%m%d-%H%M%S)-$$"
CONFIG_BACKUP="$STATE/config-before-$STAMP"
STAGING="$HOME/.config.ryw-staging-$STAMP"
ROLLBACK_NEEDED=0

for required in \
    "$CONFIG_SOURCE/hypr/hyprland.lua" \
    "$CONFIG_SOURCE/hypr/keybinds.lua" \
    "$CONFIG_SOURCE/waybar/config.jsonc" \
    "$CONFIG_SOURCE/waybar/style.css" \
    "$CONFIG_SOURCE/waybar/Theme/My Theme/config.jsonc" \
    "$CONFIG_SOURCE/waybar/Theme/My Theme/style.css" \
    "$CONFIG_SOURCE/quickshell/shell.qml" \
    "$CONFIG_SOURCE/rofi/config.rasi" \
    "$CONFIG_SOURCE/zsh/.zshrc" \
    "$EXTRA_DIR/.zshenv"; do
    [[ -f "$required" ]] || { printf 'Required configuration file is missing: %s\n' "$required" >&2; exit 1; }
done

mkdir -p "$STATE" "$HOME/Pictures/wallpaper" "$HOME/Pictures/Screenshots"
rm -rf -- "$STAGING"
mkdir -p -- "$STAGING"

rollback() {
    local status=$?
    if ((ROLLBACK_NEEDED)); then
        echo "Configuration merge failed. Restoring the previous ~/.config..." >&2
        rm -rf -- "$HOME/.config"
        if [[ -d "$CONFIG_BACKUP" ]]; then
            mv -- "$CONFIG_BACKUP" "$HOME/.config"
        fi
    fi
    rm -rf -- "$STAGING"
    exit "$status"
}
trap rollback ERR

# Keep all existing CachyOS application configs (including Noctalia) and overlay
# only the files supplied by this repository.
if [[ -e "$HOME/.config" ]]; then
    mv -- "$HOME/.config" "$CONFIG_BACKUP"
    ROLLBACK_NEEDED=1
    cp -a "$CONFIG_BACKUP/." "$STAGING/"
else
    ROLLBACK_NEEDED=1
fi
cp -a "$CONFIG_SOURCE/." "$STAGING/"

# The theme state file names My Theme, so make its config and stylesheet the
# real first-boot Waybar files instead of leaving the unrelated generic config active.
cp -f -- "$STAGING/waybar/Theme/My Theme/config.jsonc" "$STAGING/waybar/config.jsonc"
TEMP_STYLE="$STAGING/waybar/.style.css.ryw-tmp"
{ printf '@import "wal.css";\n'; tail -n +2 "$STAGING/waybar/Theme/My Theme/style.css"; } > "$TEMP_STYLE"
mv -f -- "$TEMP_STYLE" "$STAGING/waybar/style.css"

# Generated caches and build artifacts must not be shipped or copied as config.
find "$STAGING" -type f \( -name '.zcompdump*' -o -name '*.zwc' -o -name '*.pyc' -o -name '.compiled.cache.glsl' -o -name '.touchpad_state' \) -delete

# The Waybar include list from the old HyDE tree pointed to another user's home.
# The supplied bar config is self-contained, so the include list should be empty.
printf '{\n  "include": []\n}\n' > "$STAGING/waybar/includes/includes.json"

[[ -f "$STAGING/hypr/keybinds.lua" ]]
[[ -f "$STAGING/waybar/config.jsonc" ]]
[[ -f "$STAGING/waybar/Theme/My Theme/config.jsonc" ]]
[[ -f "$STAGING/quickshell/shell.qml" ]]
[[ -f "$STAGING/rofi/config.rasi" ]]

mv -- "$STAGING" "$HOME/.config"
ROLLBACK_NEEDED=0
trap - ERR

# Back up shell entry files individually before replacing them.
for file in .zshenv .p10k.zsh; do
    if [[ -f "$EXTRA_DIR/$file" ]]; then
        if [[ -e "$HOME/$file" ]]; then
            cp -a "$HOME/$file" "$STATE/$file-before-$STAMP"
        fi
        cp -a "$EXTRA_DIR/$file" "$HOME/$file"
    fi
done

# Create user directories and a portable GTK bookmarks file.
mkdir -p "$HOME/.config/gtk-3.0" "$HOME/Pictures/wallpaper" "$HOME/Pictures/Screenshots"
printf 'file://%s/Downloads Downloads\nfile://%s/Pictures Pictures\n' "$HOME" "$HOME" > "$HOME/.config/gtk-3.0/bookmarks"
printf '%s\n' "$HOME/.config/waybar/Theme/My Theme" > "$HOME/.config/waybar/.current-theme"
install -Dm755 "$PAYLOAD_DIR/scripts/generate_wal_assets.py" \
    "$HOME/.config/waybar/generate-wal-assets.py"

# Seed the wallpaper folder with bundled images without overwriting user images.
WALLPAPER_SOURCES=()
[[ -d "$EXTRA_DIR/wallpaper" ]] && WALLPAPER_SOURCES+=("$EXTRA_DIR/wallpaper")
[[ -d "$CONFIG_SOURCE/hypr/wallpaper" ]] && WALLPAPER_SOURCES+=("$CONFIG_SOURCE/hypr/wallpaper")
if ((${#WALLPAPER_SOURCES[@]})); then
    while IFS= read -r -d '' image; do
        target="$HOME/Pictures/wallpaper/$(basename "$image")"
        [[ -e "$target" ]] || cp -a -- "$image" "$target"
    done < <(find "${WALLPAPER_SOURCES[@]}" -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.avif' \) -print0)
fi

# Keep the original bundled Hyprlock image available at its configured path.
mkdir -p "$HOME/.config/hypr/hyprlock/image"
if [[ -s "$HOME/Pictures/wallpaper/hutao.jpg" ]]; then
    cp -f -- "$HOME/Pictures/wallpaper/hutao.jpg" "$HOME/.config/hypr/hyprlock/image/image.jpg"
fi

find "$HOME/.config" -type f -name '*.sh' -exec chmod u+x {} +
chmod u+x "$HOME/.config/waybar/theme-switch.sh" 2>/dev/null || true
printf 'RyW configuration merged. Existing ~/.config backup: %s\n' "${CONFIG_BACKUP:-none}"
printf 'Existing CachyOS configs not included in the bundle were retained.\n'
