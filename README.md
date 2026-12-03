# RyW CachyOS User-Space Setup

This bundle restores the supplied RyW desktop configuration on an existing CachyOS installation. It deploys the actual configuration files; it is not just a dependency installer.

## Run

Extract the archive, open a terminal in `arch-ryw`, then run:

```bash
chmod +x install.sh
./install.sh
```

Run as your normal user, never with `sudo`. The installer requests sudo authentication once, then runs package operations non-interactively. It uses `pacman` for official repository packages (including `awww`) and `paru` for the curated AUR packages (`hyprshot`, `python-pywal16`, and VS Code). GloView is an optional extra because its plugin binary must match the installed Hyprland ABI. The installer checks/installs `paru` from the enabled CachyOS repositories if needed.

**AUR warning:** the installer uses `paru --skipreview --noconfirm` so it will not stop for each review/approval prompt. AUR PKGBUILDs are third-party build scripts. This is convenient but means the installer does not pause for manual review; inspect the package recipes yourself before running the installer if you do not trust the selected packages.

## What it restores

- Hyprland Lua configuration, keybinds, window rules, autostart, lock and idle configuration
- Waybar configuration, CSS, `wal.css`, all archived theme assets, theme switching, and portable helper scripts
- QuickShell shell and modules, including screenshot, audio, connectivity, notification, power, music and wallpaper components
- Rofi launcher, network, Bluetooth, power and wallpaper scripts/themes
- Kitty, Cava, Fastfetch, Zsh and the Zsh startup files
- User wallpaper assets and GTK file-manager bookmarks
- Default handlers for Firefox, Nemo, imv and MPV

The initial Waybar configuration is set to `Theme/My Theme`. Imported themes that require Omarchy-only commands or uninstalled applications remain in the archive but are excluded from the theme switcher so they cannot be selected into a broken setup.

Zsh setup installs Oh My Zsh and the configured plugins, validates the bundled Zsh files, adds Zsh to `/etc/shells` if required, and changes the current user's login shell to Zsh. Log out and back in for the login-shell change to take effect.

The installer backs up the previous `~/.config` tree and shell entry files under `~/.local/state/ryw-installer/backups/`. It merges the bundle into the existing configuration instead of deleting unrelated CachyOS configs, including Noctalia. Re-running the installer is supported and creates another backup.

## Packages and exclusions

It installs the user-space packages required by the included configuration, including Hyprland, Waybar, QuickShell, Kitty, Rofi, SwayNC, Hyprlock, Hypridle, portal and screenshot tools, audio utilities, media players and common desktop applications. The official repository Waybar package is used; the Cava display used by custom themes runs through a Waybar custom module and the `cava` CLI.

The installer does **not** install or modify:

- NVIDIA, Intel or AMD drivers; CUDA; kernel packages or headers
- EFI, GRUB or any bootloader
- SDDM, greetd or any login manager
- system services, service enablement, or the system default target
- fonts or font configuration
- Bazaar or the CachyOS application manager
- existing PipeWire, NetworkManager, Bluetooth daemon or Mesa configuration
- `/etc/pacman.conf`

It installs `bluez-utils` only for the `bluetoothctl` command used by the included Bluetooth menu; it does not enable or reconfigure Bluetooth services. It uses existing NetworkManager (`nmcli`) and PipeWire (`wpctl`) facilities without reconfiguring them.

## Validation

The installer runs Bash syntax checks, Python compilation checks, Lua and Zsh syntax checks, checks required configuration files, verifies key executables, and starts a non-interactive interactive-Zsh smoke test. GloView is optional because its plugin binary must match the installed Hyprland ABI. It cannot validate live compositor behavior before you start the Hyprland session. After login, check `hyprctl configerrors`, then test QuickShell, Waybar, audio, network, Bluetooth, wallpapers and screenshots. Keep the CachyOS/Noctalia session available until those checks pass.
