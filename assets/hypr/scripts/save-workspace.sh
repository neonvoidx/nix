#!/usr/bin/env bash
# Daemon: listens to Hyprland's event socket and:
# - persists the active workspace on workspace change events
# - re-applies saved monitor layout + workspace after config reloads
# Managed by hyprland-session.target (single instance, stops on logout).

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
WORKSPACE_FILE="$STATE_DIR/active-workspace"
WINDOW_FILE="$STATE_DIR/active-window"

mkdir -p "$STATE_DIR"

SOCK="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"

# Reconnect loop: socat exits if the pipe breaks; restart it automatically.
while true; do
  # Wait for socket to exist (handles brief unavailability at startup)
  while [ ! -S "$SOCK" ]; do
    sleep 0.5
  done

  socat -u UNIX-CONNECT:"$SOCK" - 2>/dev/null | while IFS= read -r line; do
    case "$line" in
      "workspacev2>>"*)
        # Names such as Steam/Gaming/Email are labels; persist the stable ID.
        workspace_info="${line#workspacev2>>}"
        printf '%s' "${workspace_info%%,*}" > "$WORKSPACE_FILE"
        ;;
      "activewindowv2>>"*)
        window_info="${line#activewindowv2>>}"
        window_addr="$window_info"
        if [ -n "$window_addr" ]; then
          printf 'address:0x%s' "${window_addr#0x}" > "$WINDOW_FILE"
        else
          rm -f "$WINDOW_FILE"
        fi
        ;;
      "configreloaded>>"*)
        # Snapshot the current workspace + window NOW, before Hyprland's own
        # post-reload workspace shuffling overwrites the state file.
        SAVE_STATE="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/save-state.sh"
        if [ -x "$SAVE_STATE" ]; then
          "$SAVE_STATE"
        fi
        # Give Hyprland time to finish applying the new config before restoring state.
        sleep 0.5
        "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/restore-monitor-layout.sh" &
        ;;
    esac
  done

  sleep 1
done
