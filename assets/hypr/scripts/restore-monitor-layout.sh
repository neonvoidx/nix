#!/usr/bin/env bash

set -euo pipefail

PRIMARY_MON="${1:-${HYPRLAND_PRIMARY_OUT:-}}"
SECONDARY_MON="${2:-${HYPRLAND_SECONDARY_OUT:-}}"
PORTRAIT_MON="${3:-${HYPRLAND_PORTRAIT_OUT:-}}"

LOCK_FILE="${XDG_RUNTIME_DIR:?}/hypr-restore-monitor-layout.lock"

# Prevent concurrent restores (e.g. daemon + rebuild triggering at the same time).
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  exit 0
fi

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
LAYOUT_FILE="$STATE_DIR/monitor-layout"

APPLY_SCRIPT="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/apply-monitor-layout.sh"

mkdir -p "$STATE_DIR"

# If Hyprland isn't running, don't error.
if ! hyprctl -j monitors >/dev/null 2>&1; then
  exit 0
fi

# Snapshot current workspace + window before moving anything, so the
# restore at the end reflects the user's pre-reload state, not whatever
# Hyprland shuffles during layout application.
SAVE_STATE="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/save-state.sh"
if [ -x "$SAVE_STATE" ]; then
  "$SAVE_STATE"
fi

# Capture workspace ID immediately after save, in case save-workspace.sh
# daemon (running concurrently) overwrites the state file during our
# workspace creation loop below.
restore_ws=$(hyprctl -j activeworkspace 2>/dev/null | jq -r '.id' 2>/dev/null || echo "")
restore_window=$(hyprctl -j activewindow 2>/dev/null | jq -r '.address // empty' || true)

layout="default"
if [ -f "$LAYOUT_FILE" ]; then
  layout=$(tr -d '\n' < "$LAYOUT_FILE")
fi

case "$layout" in
  default|work) ;;
  *) layout="default" ;;
esac

# Determine which monitor is active based on layout.
if [[ "$layout" == work* ]]; then
  ACTIVE_MON="$SECONDARY_MON"
else
  ACTIVE_MON="$PRIMARY_MON"
fi

# ── Helper dispatchers ─────────────────────────────────────────────────────

dispatch_move_workspace() {
  hyprctl dispatch "hl.dsp.workspace.move({ workspace = \"$1\", monitor = \"$2\", follow = false })" >/dev/null 2>&1 || true
}

dispatch_focus_monitor() {
  hyprctl dispatch "hl.dsp.focus({ monitor = \"$1\" })" >/dev/null 2>&1 || true
}

# ── Monitor layout ─────────────────────────────────────────────────────────

if [ -x "$APPLY_SCRIPT" ] && [[ "$layout" != "default" ]]; then
  "$APPLY_SCRIPT" "$layout" || true
  sleep 0.5
fi

# ── Enforce workspace-to-monitor bindings ──────────────────────────────────

if [[ "$layout" == work* ]]; then
  for ws in 1 2 3 4 5 6 7 8 9 10 11 12; do
    dispatch_move_workspace "$ws" "$ACTIVE_MON"
  done
  dispatch_move_workspace 13  "$PORTRAIT_MON"
else
  for ws in 1 3 4 5 6 7 8 9 10 11; do
    dispatch_move_workspace "$ws" "$PRIMARY_MON"
  done
  dispatch_move_workspace 2  "$SECONDARY_MON"
  dispatch_move_workspace 12 "$SECONDARY_MON"
  dispatch_move_workspace 13  "$PORTRAIT_MON"
fi

"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/restore-xrandr-primary.sh" "$PRIMARY_MON" "$SECONDARY_MON"

# Cursor default must follow the active primary monitor, never portrait.
hyprctl keyword cursor:default_monitor "$ACTIVE_MON" >/dev/null 2>&1 || true

# Focus the primary monitor so workspace 1 lands in the right place
dispatch_focus_monitor "$ACTIVE_MON"

# Restore focused workspace
if [ -n "$restore_ws" ]; then
  hyprctl dispatch "hl.dsp.focus({ workspace = \"$restore_ws\" })" >/dev/null 2>&1 || true
  sleep 0.1
fi

# Restore the original window, even if the event listener wrote newer state
# while the monitor/workspace moves were in progress.
if [[ -n "$restore_window" ]] && hyprctl -j clients | jq -e --arg addr "$restore_window" 'any(.address == $addr)' >/dev/null; then
  hyprctl dispatch "hl.dsp.focus({ window = \"address:$restore_window\" })" >/dev/null 2>&1 || true
fi
