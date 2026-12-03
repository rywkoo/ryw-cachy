#!/usr/bin/env bash
set -Eeuo pipefail

# Render CAVA's raw ASCII output as glyphs for Waybar's custom module.
BARS=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
CONFIG_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-cava-${UID}.conf"
cat > "$CONFIG_FILE" <<'EOF'
[general]
bars = 18
framerate = 24
autosens = 1

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
EOF
trap 'rm -f -- "$CONFIG_FILE"' EXIT

cava -p "$CONFIG_FILE" 2>/dev/null | while IFS= read -r line; do
    output=''
    IFS=';' read -r -a values <<< "$line"
    for value in "${values[@]}"; do
        [[ "$value" =~ ^[0-7]$ ]] || value=0
        output+="${BARS[$value]}"
    done
    printf '%s\n' "$output"
done
