#!/usr/bin/env bash
# Control the combined Quickshell configuration.
# Usage: main.sh start | audio|notifications|wallchange|bluetooth|connectivity|screenshot [toggle|open|close]
set -euo pipefail

CONFIG_DIR="${QS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/quickshell}"
ACTION="${1:-help}"
MODE="${2:-toggle}"

case "$ACTION" in
  start)
    exec qs -p "$CONFIG_DIR/shell.qml"
    ;;
  audio|notifications|wallchange|bluetooth|connectivity|screenshot|launcher)
    IPC_TARGET="$ACTION"
    if [[ "$ACTION" == "audio" ]]; then
      IPC_TARGET="audiomixer"
    fi
    case "$MODE" in
      toggle|open|close) exec qs ipc call "$IPC_TARGET" "$MODE" ;;
      *) echo "Unknown mode: $MODE (use toggle, open, or close)" >&2; exit 2 ;;
    esac
    ;;
  help|-h|--help)
    cat <<'HELP'
Quickshell control helper

  main.sh start                         Start the combined shell
  main.sh audio [toggle|open|close]      Control the PipeWire mixer
  main.sh notifications [toggle|open|close]
  main.sh wallchange [toggle|open|close]
  main.sh bluetooth [toggle|open|close]
  main.sh connectivity [toggle|open|close]
  main.sh screenshot [toggle|open|close]
  main.sh launcher [toggle|open|close]   Requires a separate launcher IPC target

Run start from Hyprland autostart once. Other commands use IPC and require the
combined shell to be running. The launcher target is external to this bundle.
HELP
    ;;
  *) echo "Unknown target: $ACTION" >&2; exit 2 ;;
esac
