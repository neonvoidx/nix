#!/usr/bin/env bash
# Keep each new Discord/Spotify pair arranged on the reserved portrait workspace.
# Ignore focus/geometry events so our own IPC cannot trigger a feedback loop.
set -euo pipefail

hyprctl_bin="${HYPRCTL_BIN:-hyprctl}"
portrait_output="${HYPRLAND_PORTRAIT_OUT:-}"
[[ -n "$portrait_output" ]] || exit 0
socket="${XDG_RUNTIME_DIR:?}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:?}/.socket2.sock"
[[ -S "$socket" ]] || exit 1
last_pair=""

layout_pair() {
  local monitor clients pair discord spotify discord_y spotify_y width height restore_address selector
  monitor="$("$hyprctl_bin" -j monitors | jq -r --arg name "$portrait_output" '.[] | select(.name == $name) | .id')"
  if [[ -z "$monitor" ]]; then
    last_pair=""
    return 0
  fi
  clients="$("$hyprctl_bin" -j clients)" || return 1
  pair="$(jq -r --argjson monitor "$monitor" '
    def main_window($app):
      [.[] | select(.workspace.id == 13 and .monitor == $monitor
        and (if $app == "discord" then
          (.class == "discord" or .class == "com.discord.libdiscord")
        else .class == $app end)
        and (.mapped != false) and ((.hidden // false) | not) and ((.floating // false) | not)
        and (.title // "") != "Discord Popout")]
      | max_by(.size[0] * .size[1]) | .address // empty;
    [main_window("discord"), main_window("spotify")] | @tsv
  ' <<< "$clients")" || return 1
  IFS=$'\t' read -r discord spotify <<< "$pair"
  if [[ -z "$discord" || -z "$spotify" ]]; then
    last_pair=""
    return 0
  fi
  [[ "$pair" != "$last_pair" ]] || return 0

  read -r discord_y spotify_y width height < <(jq -r --arg discord "$discord" --arg spotify "$spotify" '
    (.[] | select(.address == $discord)) as $d |
    (.[] | select(.address == $spotify)) as $s |
    [$d.at[1], $s.at[1], $d.size[0], (($d.size[1] + $s.size[1]) * 0.75 | floor)] | @tsv
  ' <<< "$clients")
  selector="$(jq -nr --arg address "address:$discord" '$address | @json')"
  restore_address=""
  if (( discord_y > spotify_y )); then
    restore_address="$("$hyprctl_bin" -j activewindow | jq -r '.address // empty')"
    "$hyprctl_bin" dispatch "hl.dsp.window.move({ direction = \"up\", window = $selector })" >/dev/null || return 1
  fi
  "$hyprctl_bin" dispatch "hl.dsp.window.resize({ x = $width, y = $height, relative = false, window = $selector })" >/dev/null || return 1
  if [[ -n "$restore_address" ]]; then
    selector="$(jq -nr --arg address "address:$restore_address" '$address | @json')"
    "$hyprctl_bin" dispatch "hl.dsp.focus({ window = $selector })" >/dev/null || true
  fi
  last_pair="$pair"
}

while IFS= read -r event; do
  case "$event" in
    initial|openwindow\>\>*|closewindow\>\>*|movewindowv2\>\>*|monitoraddedv2\>\>*|configreloaded\>\>*)
      layout_pair || exit 1 ;;
  esac
done < <(printf 'initial\n'; exec socat -u "UNIX-CONNECT:$socket" -)
# Let the session-bound service reconnect if the IPC stream unexpectedly closes.
exit 1
