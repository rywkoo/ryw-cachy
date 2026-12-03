#!/usr/bin/env bash
set -Eeuo pipefail

command -v flatpak >/dev/null 2>&1 || { echo 'Flatpak is not installed.' >&2; exit 1; }
sudo -v
if ! flatpak remotes --system --columns=name | grep -qx flathub; then
    sudo flatpak remote-add --system --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
fi
if ! flatpak info --system it.mijorus.smile >/dev/null 2>&1; then
    sudo flatpak install --system --noninteractive --assumeyes flathub it.mijorus.smile
fi
