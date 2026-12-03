# Kinatsu QuickShell

A combined Quickshell configuration with separate feature modules and a shared Pywal theme.

## Structure

```text
quickshell/
├── shell.qml
├── theme/
│   ├── Theme.qml
│   └── qmldir
├── modules/
│   ├── audio/                # PipeWire mixer
│   ├── bar/                  # Optional bar module; not loaded by shell.qml
│   ├── bluetooth/            # Bluetooth controls
│   ├── connectivity/         # Wi-Fi, Ethernet, and DNS controls
│   ├── notifications/        # Notification center
│   ├── screenshot/           # Hyprshot picker
│   └── wallchange/           # Wallpaper drawer
└── scripts/
    └── main.sh               # Startup and IPC helper
```

`shell.qml` loads notifications, audio, wallchange, Bluetooth, connectivity, and screenshot. The optional `modules/bar/Bar.qml` is kept in the bundle but is not instantiated by `shell.qml`, avoiding an unintended second bar. A separate launcher configuration is not included in this archive.

The shared theme reads Pywal colors from `~/.cache/wal/colors.json`. The P3 font property uses a `Sans` fallback because the separate launcher font asset is not included here.

## Start

Install this folder at `~/.config/quickshell`, then run:

```sh
~/.config/quickshell/scripts/main.sh start
```

For Hyprland autostart, use this once:

```ini
exec-once = qs -p ~/.config/quickshell/shell.qml
```

Do not autostart the same combined shell more than once.

## Trigger modules

```sh
~/.config/quickshell/scripts/main.sh audio toggle
~/.config/quickshell/scripts/main.sh notifications toggle
~/.config/quickshell/scripts/main.sh wallchange toggle
~/.config/quickshell/scripts/main.sh bluetooth toggle
~/.config/quickshell/scripts/main.sh connectivity toggle
~/.config/quickshell/scripts/main.sh screenshot toggle
```

Each bundled module accepts `toggle`, `open`, or `close`. These commands use `qs ipc call` and require the combined shell to be running. Audio is routed to the IPC target `audiomixer`; the other commands use their module names as targets.

The `launcher` command is retained as a compatibility helper for a separately installed launcher IPC target; no launcher module is included in this archive.

## Notes

- The wallpaper drawer retains its existing system paths and apply workflow.
- The screenshot picker requires `hyprshot` and `hyprpicker`.
- The connectivity panel uses `nmcli` / NetworkManager.
- The notification center registers `org.freedesktop.Notifications`. Stop another notification daemon (for example, SwayNC) before using this Quickshell notification server; only one process can own that D-Bus name at a time.
- The optional bar module may be enabled separately after checking whether another bar is already running.
- Back up `~/.config/quickshell` before replacing it, then test each overlay in your Hyprland session.
