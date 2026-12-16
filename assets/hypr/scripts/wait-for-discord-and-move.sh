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
  local monitor clients pair discord spotify discord_selector spotify_selector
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
        and (.title // "") != "Discord Popout" and (.initialTitle // "") != "Discord Popout")]
      | max_by(.size[0] * .size[1]) | .address // empty;
    [main_window("discord"), main_window("spotify")] | @tsv
  ' <<< "$clients")" || return 1
  IFS=$'\t' read -r discord spotify <<< "$pair"
  if [[ -z "$discord" || -z "$spotify" ]]; then
    last_pair=""
    return 0
  fi
  [[ "$pair" != "$last_pair" ]] || return 0

  # scrolling_width sets each row's height when it maps. A directional
  # move would merge rows. Swap whole columns (l = previous, even when
  # scrolling down), using the live goal positions in one compositor call.
  discord_selector="$(jq -nr --arg address "address:$discord" '$address | @json')"
  spotify_selector="$(jq -nr --arg address "address:$spotify" '$address | @json')"
  "$hyprctl_bin" eval "
    local discord = hl.get_window($discord_selector)
    local spotify = hl.get_window($spotify_selector)
    if not discord or not spotify or discord.at.y <= spotify.at.y then return end
    local ws = discord.workspace
    if not ws or ws.id ~= 13 or not spotify.workspace or spotify.workspace.id ~= 13 then return end
    local previous = hl.get_active_window()
    local monitor = hl.get_active_monitor()
    hl.dispatch(hl.dsp.focus({ window = discord }))
    local focused = hl.get_active_window()
    if focused and focused.address == discord.address then
      hl.dispatch(hl.dsp.layout('swapcol l'))
    end
    if previous then
      hl.dispatch(hl.dsp.focus({ window = previous }))
    elseif monitor then
      hl.dispatch(hl.dsp.focus({ monitor = monitor }))
    end
  " >/dev/null || return 1
  last_pair="$pair"
}

while IFS= read -r event; do
  case "$event" in
    initial|openwindow\>\>*|closewindow\>\>*|movewindowv2\>\>*|monitoraddedv2\>\>*|moveworkspacev2\>\>*|configreloaded\>\>*)
      layout_pair || exit 1 ;;
  esac
done < <(printf 'initial\n'; exec socat -u "UNIX-CONNECT:$socket" -)
# Let the session-bound service reconnect if the IPC stream unexpectedly closes.
exit 1
