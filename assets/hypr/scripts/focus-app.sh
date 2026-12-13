#!/usr/bin/env bash
# Same interface as Umbriel's helper. Only focus existing, visible applications.
set -euo pipefail

mode="${1:-}"
case "$mode" in
  app) app="${2:?usage: focus-app.sh app <app_id> [excluded_title_regex]}" ;;
  game) app="" ;;
  *) echo "Usage: focus-app.sh app <app_id> [excluded_title_regex] | focus-app.sh game" >&2; exit 1 ;;
esac
excluded_title="${3:-}"
hyprctl_bin="${HYPRCTL_BIN:-hyprctl}"
windows="$("$hyprctl_bin" -j clients)"
address="$(jq -r --arg mode "$mode" --arg app "$app" --arg excl "$excluded_title" '
  # The proton-game tag can cover both Battle.net and the actual game.
  # Exclude the launcher by its own identity/title, never by steam_app_*.
  def is_battlenet:
    ((.class // "") | test("^battle[.]net"; "i"))
    or ((.title // "") | test("^battle[.]net"; "i"));
  def is_game:
    (.contentType == "game") or (.xdgTag == "proton-game");
  def wanted:
    if $mode == "game" then is_game and (is_battlenet | not)
    else
      (
        if $app == "discord" then
          (.class == "discord" or .class == "com.discord.libdiscord")
        else
          .class == $app
        end
      )
      and ($excl == "" or (((.title // "") | test($excl)) | not))
    end;
  [.[] | select(wanted and (.mapped != false) and ((.hidden // false) | not)
    and (.workspace.type != "special") and ((.workspace.id // 0) >= 0)
    and (((.workspace.name // "") | startswith("special:")) | not))]
  | if $mode == "game" then sort_by(-(.size[0] * .size[1])) else . end
  | .[0].address // empty
' <<< "$windows")"
[[ -n "$address" ]] || exit 0
selector="$(jq -nr --arg address "address:$address" '$address | @json')"
"$hyprctl_bin" dispatch "hl.dsp.focus({ window = $selector })" >/dev/null
