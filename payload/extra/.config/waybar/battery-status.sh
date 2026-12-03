#!/usr/bin/env bash
set -u
found=0
for battery in /sys/class/power_supply/BAT*; do
    [[ -d "$battery" ]] || continue
    found=1
    name="$(basename "$battery")"
    capacity="$(cat "$battery/capacity" 2>/dev/null || printf '?')"
    status="$(cat "$battery/status" 2>/dev/null || printf 'Unknown')"
    printf '%s: %s%% (%s)\n' "$name" "$capacity" "$status"
done
(( found )) || printf 'No battery detected\n'
