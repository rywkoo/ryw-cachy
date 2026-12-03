#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
WALLPAPER="$HOME/Pictures/wallpaper/hutao.jpg"
CONFIG_DIR="$HOME/.config"
mkdir -p "$HOME/Pictures/wallpaper" "$HOME/Pictures/Screenshots" "$HOME/.cache/wal"

if [[ ! -s "$WALLPAPER" && -s "$CONFIG_DIR/hypr/wallpaper/hutao.jpg" ]]; then
    cp -n -- "$CONFIG_DIR/hypr/wallpaper/hutao.jpg" "$WALLPAPER"
fi

if [[ -s "$WALLPAPER" ]] && command -v wal >/dev/null 2>&1; then
    wal -i "$WALLPAPER" -n
    python3 "$SCRIPT_DIR/generate_wal_assets.py" "$HOME/.cache/wal/colors.json"
else
    echo "[WARN] Wallpaper/Pywal initialization deferred: missing $WALLPAPER or wal."
fi

if command -v lua >/dev/null 2>&1; then
    while IFS= read -r -d '' file; do
        lua -e 'assert(loadfile(arg[1]))' "$file"
    done < <(find "$CONFIG_DIR/hypr" -maxdepth 1 -type f -name '*.lua' -print0)
else
    echo '[WARN] Lua interpreter unavailable; Lua syntax check skipped.' >&2
fi

if command -v zsh >/dev/null 2>&1; then
    while IFS= read -r -d '' file; do zsh -n "$file"; done < <(
        find "$CONFIG_DIR/zsh" -type f \( -name '*.zsh' -o -name '.zshrc' -o -name '.zshenv' \) -print0
    )
    zsh -n "$HOME/.zshenv"
else
    echo '[WARN] Zsh unavailable; Zsh syntax check skipped.' >&2
fi

# Do not start a second compositor to verify a Lua config. The live config can be
# checked after logging into the Hyprland session with: hyprctl repl configerrors
if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    echo 'Hyprland session detected; current config errors:'
    hyprctl configerrors || true
else
    echo 'Static Lua checks passed. Runtime Hyprland checks will be available after logging into Hyprland.'
fi

printf '\nConfiguration deployment checks:\n'
for file in \
    "$CONFIG_DIR/hypr/hyprland.lua" \
    "$CONFIG_DIR/waybar/config.jsonc" \
    "$CONFIG_DIR/waybar/wal.css" \
    "$CONFIG_DIR/waybar/Theme/My Theme/config.jsonc" \
    "$CONFIG_DIR/quickshell/shell.qml" \
    "$CONFIG_DIR/rofi/config.rasi" \
    "$HOME/.zshenv" \
    "$CONFIG_DIR/zsh/.zshrc"; do
    [[ -s "$file" ]] || { printf '[FAIL] %s\n' "$file" >&2; exit 1; }
    printf '[ OK ] %s\n' "$file"
done
