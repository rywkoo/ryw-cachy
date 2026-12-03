#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

WALLPAPER="$HOME/Pictures/wallpaper/hutao.jpg"
CONFIG_DIR="$HOME/.config"

mkdir -p "$HOME/Pictures/wallpaper" "$HOME/Pictures/Screenshots"
if [[ ! -s "$WALLPAPER" && -s "$CONFIG_DIR/hypr/wallpaper/hutao.jpg" ]]; then
    cp -n "$CONFIG_DIR/hypr/wallpaper/hutao.jpg" "$WALLPAPER"
fi

if [[ -s "$WALLPAPER" ]] && command -v wal >/dev/null 2>&1; then
    wal -i "$WALLPAPER"
else
    echo "Wallpaper/Pywal initialization deferred: check $WALLPAPER and the wal command."
fi

if command -v hyprland >/dev/null 2>&1; then
    hyprland --verify-config
else
    echo "Hyprland is not installed; install it before using this configuration." >&2
    exit 1
fi

for cmd in qs waybar kitty rofi swaync awww awww-daemon hyprlock hypridle hyprshot grim slurp wal; do
    command -v "$cmd" >/dev/null 2>&1 || echo "[WARN] Missing command: $cmd"
done
