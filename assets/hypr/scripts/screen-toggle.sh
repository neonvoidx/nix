#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-}"
PRIMARY_MONITOR="${2:-${HYPRLAND_PRIMARY_OUT:-}}"
SECONDARY_MONITOR="${3:-${HYPRLAND_SECONDARY_OUT:-}}"
PORTRAIT_MONITOR="${4:-${HYPRLAND_PORTRAIT_OUT:-}}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
SCREEN_STATE_FILE="$STATE_DIR/screen"
LAYOUT_FILE="$STATE_DIR/monitor-layout"
APPLY_SCRIPT="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/apply-monitor-layout.sh"

if [[ "$MODE" != 0 && "$MODE" != 1 ]]; then
  echo "Usage: $0 [1|0]" >&2
  exit 1
fi
if [[ -z "$PRIMARY_MONITOR" || -z "$SECONDARY_MONITOR" ]]; then
  echo "Monitor toggle requires primary and secondary outputs" >&2
  exit 1
fi
mkdir -p "$STATE_DIR"

current_layout="default"
if [ -f "$LAYOUT_FILE" ]; then
  current_layout=$(tr -d '\n' < "$LAYOUT_FILE")
fi

set_cursor_default_monitor() {
  hyprctl keyword cursor:default_monitor "$1" >/dev/null 2>&1 || true
}

dispatch_focus_monitor() {
  hyprctl dispatch "hl.dsp.focus({ monitor = \"$1\" })" >/dev/null 2>&1 || true
}

case "$current_layout" in
  default|work) ;;
  *) current_layout="default" ;;
esac

SAVE_STATE_SCRIPT="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/save-state.sh"
RESTORE_STATE_SCRIPT="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/restore-state.sh"

if [ "$MODE" = "1" ]; then
  notify-send "Enabling ${PRIMARY_MONITOR} (Hyprland)" || true
  "$SAVE_STATE_SCRIPT"
  saved_workspace=$(tr -d '\n' < "$STATE_DIR/active-workspace")
  saved_window=$(tr -d '\n' < "$STATE_DIR/active-window" 2>/dev/null || true)
  echo "both" > "$SCREEN_STATE_FILE"
  # Enable both monitors
  case "$current_layout" in
    work) next_layout="default" ;;
    *) next_layout="$current_layout" ;;
  esac
  "$APPLY_SCRIPT" "$next_layout"

  # Let monitors settle before moving workspaces (primary may be re-enabling)
  sleep 0.5

  "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/route-workspaces.sh" "$next_layout" "$PRIMARY_MONITOR" "$SECONDARY_MONITOR" "$PORTRAIT_MONITOR"

  # Cursor default must follow the active primary monitor, never portrait.
  set_cursor_default_monitor "$PRIMARY_MONITOR"
  dispatch_focus_monitor "$PRIMARY_MONITOR"

  # Restore xrandr primary based on screen state
  "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/restore-xrandr-primary.sh" "$PRIMARY_MONITOR" "$SECONDARY_MONITOR"

  # Persist chosen layout in a single file so it can be restored after nix rebuild.
  echo "$next_layout" > "$LAYOUT_FILE"
  "$RESTORE_STATE_SCRIPT" "$saved_workspace" "$saved_window"
  exit
else
  notify-send "Disabling ${PRIMARY_MONITOR} (Hyprland)" || true
  "$SAVE_STATE_SCRIPT"
  saved_workspace=$(tr -d '\n' < "$STATE_DIR/active-workspace")
  saved_window=$(tr -d '\n' < "$STATE_DIR/active-window" 2>/dev/null || true)
  echo "external" > "$SCREEN_STATE_FILE"
  # Disable the primary monitor and keep the secondary active
  case "$current_layout" in
    default) next_layout="work" ;;
    *) next_layout="$current_layout" ;;
  esac
  "$APPLY_SCRIPT" "$next_layout"
  sleep 0.5

  "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/route-workspaces.sh" "$next_layout" "$PRIMARY_MONITOR" "$SECONDARY_MONITOR" "$PORTRAIT_MONITOR"

  # Cursor default must follow the active primary monitor, never portrait.
  set_cursor_default_monitor "$SECONDARY_MONITOR"
  dispatch_focus_monitor "$SECONDARY_MONITOR"

  # Restore xrandr primary based on screen state
  "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/restore-xrandr-primary.sh" "$PRIMARY_MONITOR" "$SECONDARY_MONITOR"

  echo "$next_layout" > "$LAYOUT_FILE"
  "$RESTORE_STATE_SCRIPT" "$saved_workspace" "$saved_window"
  exit
fi
