#!/usr/bin/env bash
set -Eeuo pipefail

missing=0
warn() { printf '[WARN] %s\n' "$*"; }
require_cmd() {
    if command -v "$1" >/dev/null 2>&1; then
        printf '[ OK ] command: %s\n' "$1"
    else
        printf '[MISSING] command: %s\n' "$1"
        missing=1
    fi
}
require_file() {
    if [[ -s "$1" ]]; then
        printf '[ OK ] file: %s\n' "$1"
    else
        printf '[MISSING] file: %s\n' "$1"
        missing=1
    fi
}

for cmd in Hyprland hyprctl qs waybar kitty rofi swaync firefox nemo zsh paru wal awww awww-daemon hyprlock hypridle hyprshot cava pamixer playerctl brightnessctl udiskie fastfetch starship eza duf fzf nvim jq convert ffmpeg mpv imv git curl flatpak wmctrl bluetoothctl nmcli wpctl notify-send pavucontrol telegram-desktop discord steam; do
    require_cmd "$cmd"
done

for file in \
    "$HOME/.config/hypr/hyprland.lua" \
    "$HOME/.config/hypr/plugins.lua" \
    "$HOME/.config/hypr/keybinds.lua" \
    "$HOME/.config/waybar/config.jsonc" \
    "$HOME/.config/waybar/style.css" \
    "$HOME/.config/waybar/Theme/My Theme/config.jsonc" \
    "$HOME/.config/waybar/Theme/My Theme/style.css" \
    "$HOME/.config/waybar/wal.css" \
    "$HOME/.config/waybar/theme-switch.sh" \
    "$HOME/.config/waybar/cava.sh" \
    "$HOME/.config/waybar/battery-status.sh" \
    "$HOME/.config/waybar/generate-wal-assets.py" \
    "$HOME/.config/quickshell/shell.qml" \
    "$HOME/.config/rofi/config.rasi" \
    "$HOME/.config/rofi/network/network.sh" \
    "$HOME/.config/rofi/power/powermenu.sh" \
    "$HOME/.config/rofi/wallchange/rofiwall.sh" \
    "$HOME/.zshenv" \
    "$HOME/.config/zsh/.zshenv" \
    "$HOME/.config/zsh/.zshrc" \
    "$HOME/.config/zsh/conf.d/00-hyde.zsh" \
    "$HOME/.config/zsh/conf.d/hyde/terminal.zsh" \
    "$HOME/.oh-my-zsh/oh-my-zsh.sh"; do
    require_file "$file"
done

if [[ "$(<"$HOME/.config/waybar/.current-theme")" == "$HOME/.config/waybar/Theme/My Theme" ]] && \
   cmp -s "$HOME/.config/waybar/config.jsonc" "$HOME/.config/waybar/Theme/My Theme/config.jsonc"; then
    printf '[ OK ] Waybar starts with My Theme\n'
else
    printf '[MISSING] Waybar default config does not match the My Theme state\n'
    missing=1
fi

for plugin in zsh-syntax-highlighting zsh-autosuggestions zsh-256color; do
    require_file "$HOME/.oh-my-zsh/custom/plugins/$plugin/$plugin.plugin.zsh"
done

if [[ -e /usr/lib/gloview.so ]]; then
    printf '[ OK ] GloView plugin binary present\n'
else
    warn 'GloView is optional; SUPER+TAB should use the configured fallback.'
fi

if command -v getent >/dev/null 2>&1; then
    current_shell="$(getent passwd "$(id -un)" | awk -F: '{print $7}')"
    if [[ "$current_shell" == "$(command -v zsh)" ]]; then
        printf '[ OK ] Zsh is the account login shell\n'
    else
        warn "Login shell is $current_shell; expected $(command -v zsh). Log out and rerun the Zsh step if needed."
        missing=1
    fi
fi

if command -v zsh >/dev/null 2>&1 && [[ -f "$HOME/.zshenv" ]]; then
    startup_log="$(mktemp)"
    if zsh -i -c '[[ -o interactive ]]' >"$startup_log" 2>&1; then
        printf '[ OK ] Zsh interactive startup smoke test\n'
    else
        printf '[FAIL] Zsh interactive startup failed; output follows:\n' >&2
        cat "$startup_log" >&2
        missing=1
    fi
    rm -f -- "$startup_log"
fi

exit "$missing"
