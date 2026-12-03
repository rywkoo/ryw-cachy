#!/usr/bin/env bash
set -Eeuo pipefail

WALL_DIR="$HOME/Pictures/wallpaper"
ROFI_IMAGE_DIR="$HOME/.config/rofi/image"
ROFI_BG="$ROFI_IMAGE_DIR/background.jpg"
HYPRLOCK_CONF="$HOME/.config/hypr/hyprlock.conf"
HYPRLOCK_IMAGE="$HOME/.config/hypr/hyprlock/image/image.jpg"
CAVA_CONFIG="$HOME/.config/cava/config"
WAL_COLORS="$HOME/.cache/wal/colors.json"
GENERATOR="$HOME/.config/waybar/generate-wal-assets.py"

if [[ -n "${1:-}" ]]; then
    WALLPAPER="$1"
else
    command -v rofi >/dev/null 2>&1 || { echo 'rofi is required.' >&2; exit 1; }
    mkdir -p "$WALL_DIR"
    WALLPAPER_NAME="$(find "$WALL_DIR" -maxdepth 1 -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
        -printf '%f\n' | sort | rofi -dmenu -theme "$HOME/.config/rofi/wallchange/network.rasi" -p 'Select wallpaper')"
    [[ -n "$WALLPAPER_NAME" ]] || exit 0
    WALLPAPER="$WALL_DIR/$WALLPAPER_NAME"
fi

[[ -f "$WALLPAPER" ]] || { printf 'Wallpaper not found: %s\n' "$WALLPAPER" >&2; exit 1; }
for cmd in wal jq convert awww; do
    command -v "$cmd" >/dev/null 2>&1 || { printf 'Required command is missing: %s\n' "$cmd" >&2; exit 1; }
done

# Ensure the compositor wallpaper daemon is available. It is started by Hyprland,
# but this makes the picker resilient when invoked before its daemon is ready.
if ! awww query >/dev/null 2>&1; then
    command -v awww-daemon >/dev/null 2>&1 || { echo 'awww-daemon is missing.' >&2; exit 1; }
    (awww-daemon >/dev/null 2>&1 &)
    for _ in {1..50}; do
        awww query >/dev/null 2>&1 && break
        sleep 0.1
    done
fi
awww query >/dev/null 2>&1 || { echo 'The awww daemon did not become ready.' >&2; exit 1; }
awww img "$WALLPAPER" --transition-type grow --transition-pos 0.5,0.99

mkdir -p "$ROFI_IMAGE_DIR" "$(dirname "$HYPRLOCK_IMAGE")" "$HOME/.cache/wal"
convert "$WALLPAPER" -resize '1920x1080^' -gravity center -crop '1920x700+0-100' +repage "$ROFI_BG"
convert "$WALLPAPER" -resize '1920x1080^' -gravity center -crop '1920x1080+0+0' +repage "$HYPRLOCK_IMAGE"
wal -i "$WALLPAPER" --saturate 0.8 -n
[[ -s "$WAL_COLORS" ]] || { echo 'Pywal did not generate colors.json.' >&2; exit 1; }

if [[ -x "$GENERATOR" ]]; then
    "$GENERATOR" "$WAL_COLORS"
fi

# Update the Cava terminal configuration from the current Pywal palette.
mapfile -t COLORS < <(jq -r '.colors | [.color0,.color1,.color2,.color3,.color4,.color5,.color6,.color7] | .[]' "$WAL_COLORS")
BACKGROUND="$(jq -r '.special.background' "$WAL_COLORS")"
FOREGROUND="$(jq -r '.special.foreground' "$WAL_COLORS")"
if ((${#COLORS[@]} == 8)); then
    cat > "$CAVA_CONFIG" <<EOF
[general]
framerate = 60
autosens = 1
sensitivity = 100
bars = 0
bar_width = 2
bar_spacing = 1
lower_cutoff_freq = 50
higher_cutoff_freq = 10000
sleep_timer = 0

[input]
method = pulse
source = auto

[output]
method = noncurses
channels = stereo
orientation = bottom
synchronized_sync = 1
xaxis = none
show_idle_bar_heads = 1

[color]
background = "$BACKGROUND"
foreground = "$FOREGROUND"
gradient = 1
$(for i in {0..7}; do printf 'gradient_color_%d = "%s"\n' "$((i+1))" "${COLORS[$i]}"; done)

[smoothing]
noise_reduction = 77

[eq]
1 = 1
2 = 1
3 = 1
4 = 1
5 = 1
EOF
fi

# Reload Lua settings so the generated border palette is applied; restart user UI processes.
if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hyprctl reload >/dev/null 2>&1 || true
fi
pkill -x waybar 2>/dev/null || true
(waybar >/dev/null 2>&1 &)
pkill -x swaync 2>/dev/null || true
(swaync >/dev/null 2>&1 &)
notify-send 'Wallpaper applied' "$(basename "$WALLPAPER")" 2>/dev/null || true
