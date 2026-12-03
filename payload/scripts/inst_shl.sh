#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

BASE_DIR="${1:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)}"
PLUGIN_LIST="$BASE_DIR/restore_zsh.lst"
TARGET_USER="$(id -un)"
TARGET_HOME="$HOME"

for cmd in zsh sudo getent grep curl git; do
    command -v "$cmd" >/dev/null 2>&1 || { printf 'Required command missing: %s\n' "$cmd" >&2; exit 1; }
done
ZSH_BIN="$(command -v zsh)"
[[ -x "$ZSH_BIN" ]] || { echo "Zsh executable is not executable: $ZSH_BIN" >&2; exit 1; }
for file in "$TARGET_HOME/.zshenv" "$TARGET_HOME/.config/zsh/.zshenv" "$TARGET_HOME/.config/zsh/.zshrc"; do
    [[ -f "$file" ]] || { printf 'Missing Zsh config file: %s\n' "$file" >&2; exit 1; }
done

validate_zsh() {
    local file
    while IFS= read -r -d '' file; do
        zsh -n "$file" || { printf '[FAIL] Zsh syntax error: %s\n' "$file" >&2; return 1; }
    done < <(find "$TARGET_HOME/.config/zsh" -type f \
        \( -name '*.zsh' -o -name '.zshrc' -o -name '.zshenv' \) -print0)
    zsh -n "$TARGET_HOME/.zshenv"
}
validate_zsh

# Install Oh My Zsh without launching another shell or rewriting the supplied .zshrc.
if [[ ! -f "$TARGET_HOME/.oh-my-zsh/oh-my-zsh.sh" ]]; then
    installer="$(mktemp)"
    trap 'rm -f -- "$installer"' EXIT
    curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o "$installer"
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh "$installer" --unattended
    rm -f -- "$installer"
    trap - EXIT
fi
[[ -f "$TARGET_HOME/.oh-my-zsh/oh-my-zsh.sh" ]] || { echo 'Oh My Zsh installation did not create oh-my-zsh.sh.' >&2; exit 1; }

ZSH_CUSTOM="$TARGET_HOME/.oh-my-zsh/custom/plugins"
mkdir -p "$ZSH_CUSTOM"
PLUGIN_FAILURES=()
install_plugin() {
    local name="$1" url="$2" target="$ZSH_CUSTOM/$1"
    if [[ -d "$target/.git" ]]; then
        printf '[ OK ] plugin already present: %s\n' "$name"
        return 0
    fi
    if [[ -e "$target" ]]; then
        printf '[FAIL] plugin path exists but is not a Git checkout: %s\n' "$target" >&2
        return 1
    fi
    git clone --depth 1 "$url" "$target"
}
try_plugin() {
    local name="$1" url="$2"
    install_plugin "$name" "$url" || PLUGIN_FAILURES+=("$name")
}

try_plugin zsh-syntax-highlighting https://github.com/zsh-users/zsh-syntax-highlighting.git
try_plugin zsh-autosuggestions https://github.com/zsh-users/zsh-autosuggestions.git
try_plugin zsh-256color https://github.com/chrissicool/zsh-256color.git
if [[ -f "$PLUGIN_LIST" ]]; then
    while IFS= read -r url || [[ -n "$url" ]]; do
        [[ -z "$url" || "$url" =~ ^[[:space:]]*# ]] && continue
        name="$(basename "$url" .git)"
        [[ "$name" == zsh-syntax-highlighting || "$name" == zsh-autosuggestions || "$name" == zsh-256color ]] && continue
        try_plugin "$name" "$url"
    done < "$PLUGIN_LIST"
fi
if ((${#PLUGIN_FAILURES[@]})); then
    printf 'Zsh plugin downloads failed: %s\n' "${PLUGIN_FAILURES[*]}" >&2
    exit 1
fi
validate_zsh

# Only change the account shell after Oh My Zsh and every configured plugin passed.
if ! grep -qxF "$ZSH_BIN" /etc/shells; then
    printf '%s\n' "$ZSH_BIN" | sudo tee -a /etc/shells >/dev/null
fi
grep -qxF "$ZSH_BIN" /etc/shells || { echo 'Could not register Zsh in /etc/shells.' >&2; exit 1; }
ACTUAL_SHELL="$(getent passwd "$TARGET_USER" | awk -F: '{print $7}')"
if [[ "$ACTUAL_SHELL" != "$ZSH_BIN" ]]; then
    echo "Setting login shell for $TARGET_USER to $ZSH_BIN..."
    sudo chsh -s "$ZSH_BIN" "$TARGET_USER"
fi
ACTUAL_SHELL="$(getent passwd "$TARGET_USER" | awk -F: '{print $7}')"
[[ "$ACTUAL_SHELL" == "$ZSH_BIN" ]] || {
    printf 'Login shell verification failed: expected %s, got %s\n' "$ZSH_BIN" "${ACTUAL_SHELL:-unknown}" >&2
    exit 1
}
printf '[ OK ] Login shell: %s\n' "$ACTUAL_SHELL"
printf 'Zsh, Oh My Zsh, and its configured plugins are installed.\n'
printf 'The new login shell becomes active after logging out and back in.\n'
