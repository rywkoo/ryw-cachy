#!/usr/bin/env bash
set -Eeuo pipefail
command -v hyprctl >/dev/null 2>&1 || exit 1
command -v jq >/dev/null 2>&1 || exit 1
command -v rofi >/dev/null 2>&1 || exit 1

choice="$(hyprctl -j clients | jq -r '
  .[] | select(.mapped != false) |
  [(.title // .class // "Untitled"), (.class // "window"), (.address // "")] | @tsv
' | rofi -dmenu -i -p 'Windows' -theme "$HOME/.config/rofi/launcher/style-5.rasi")"
[[ -n "$choice" ]] || exit 0
address="${choice##*$'\t'}"
[[ -n "$address" ]] || exit 0
hyprctl dispatch focuswindow "address:$address"
