#!/usr/bin/env bash

PRIMARY_MON="${1:-${HYPRLAND_PRIMARY_OUT:-}}"
SECONDARY_MON="${2:-${HYPRLAND_SECONDARY_OUT:-}}"

STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/hypr/screen"

if [ "$(cat "$STATE_FILE" 2>/dev/null | tr -d '\n')" = "external" ]; then
  xrandr --output "$SECONDARY_MON" --primary
else
  xrandr --output "$PRIMARY_MON" --primary
fi
