#!/usr/bin/env bash
# Move existing workspaces only; creating empty slots here bloats the overview.
# Restore only monitor-bound slots. Leave dynamic slots and special workspaces alone.
set -euo pipefail

layout="${1:-default}"
primary="${2:-${HYPRLAND_PRIMARY_OUT:-}}"
secondary="${3:-${HYPRLAND_SECONDARY_OUT:-}}"
portrait="${4:-${HYPRLAND_PORTRAIT_OUT:-}}"

if [[ "$layout" != default && "$layout" != work ]]; then
  echo "Usage: $0 <default|work> [primary secondary portrait]" >&2
  exit 1
fi
if [[ -z "$primary" || -z "$secondary" ]]; then
  echo "Workspace routing requires primary and secondary outputs" >&2
  exit 1
fi

hyprctl -j workspaces | jq -r '.[] | select(.id > 0 and .id <= 13) | .id' |
  while IFS= read -r workspace; do
    if [[ "$workspace" == 13 && -n "$portrait" ]]; then
      monitor="$portrait"
    elif [[ "$layout" == work || "$workspace" == 2 ]]; then
      monitor="$secondary"
    else
      monitor="$primary"
    fi
    hyprctl dispatch "hl.dsp.workspace.move({ workspace = \"$workspace\", monitor = \"$monitor\", follow = false })" >/dev/null
  done
