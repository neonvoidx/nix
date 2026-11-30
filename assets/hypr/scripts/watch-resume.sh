#!/usr/bin/env bash
set -euo pipefail

scripts_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts"
# User sleep.target is independent of the system sleep target. Observe logind
# instead; the session target stops this listener when Hyprland exits.
dbus-monitor --system "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'" |
  while IFS= read -r line; do
    if [[ "$line" == *"boolean false"* ]]; then
      sleep 2
      if [[ -n "${HYPRLAND_SECONDARY_OUT:-}" ]]; then
        "$scripts_dir/restore-monitor-layout.sh"
      fi
      systemctl --user try-restart xdg-desktop-portal-hyprland.service xdg-desktop-portal.service
    fi
  done
