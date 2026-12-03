# RyW CachyOS User-Space Installer

This installer adapts the supplied RyW Hyprland configuration for an existing CachyOS installation.

## Run

Extract the archive, open a terminal in `arch-ryw`, then run:

```bash
chmod +x install.sh
./install.sh
```

Run as your normal user, never with `sudo`. The installer uses `pacman` for official repository packages and the already-installed `paru` for AUR packages. AUR PKGBUILDs are shown for review.

## Explicitly excluded

The installer does not install or modify:
- NVIDIA, Intel, or AMD drivers; CUDA; kernel packages or headers
- EFI, GRUB, or any bootloader
- SDDM, greetd, or any login manager
- system services or the system default target
- fonts or font configuration
- Bazaar or the CachyOS application manager
- CachyOS's existing PipeWire, NetworkManager, Bluetooth, or Mesa setup
- `/etc/pacman.conf`

## Included

- Hyprland configuration dependencies: Hyprland, QuickShell, Waybar, Kitty, Rofi, SwayNC, Hyprlock, Hypridle, portals, screenshot/clipboard tools
- Utilities referenced by the configuration: Awww, Hyprshot, Pywal, Cava, playerctl, pamixer, brightnessctl, udiskie, Fastfetch, Zsh, Starship, eza, duf, fzf, Neovim, jq, ImageMagick, FFmpeg
- Applications: Firefox, Nemo, MPV (video and audio playback), imv (image viewer), Telegram Desktop, Steam, Visual Studio Code
- Smile emoji picker (Flatpak; Flathub is added only if missing)
- Existing Zsh setup and user configuration files

## Safety

The installer backs up the existing `~/.config` before deploying the bundled configuration. It does not run as root. It leaves the current login manager and CachyOS shell untouched, so you can test the restored Hyprland setup before changing your login session.

Package availability can vary with enabled CachyOS repositories and multilib configuration. Review any package manager prompts. AUR packages are community-maintained.
