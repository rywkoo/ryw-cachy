#!/usr/bin/env bash
set -u
for cmd in hyprland qs waybar kitty rofi swaync firefox nemo zsh paru wal awww awww-daemon hyprlock hypridle hyprshot cava pamixer playerctl brightnessctl udiskie fastfetch starship eza duf fzf nvim jq convert ffmpeg mpv imv; do
    if command -v "$cmd" >/dev/null 2>&1; then
        printf '[ OK ] %s\n' "$cmd"
    else
        printf '[MISSING] %s\n' "$cmd"
    fi
done
