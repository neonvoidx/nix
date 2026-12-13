#!/usr/bin/env bash
# Focus the first open window matching an application, using Umbriel's IPC.
# usage: focus-app.sh app <app_id> [<excluded_title_regex>]
#        focus-app.sh game
set -euo pipefail

umbriel_bin="${UMBRIEL_BIN:-umbriel}"

mode="${1:-}"
case "$mode" in
  app) app="${2:?usage: focus-app.sh app <app_id> [excluded_title_regex]}" ;;
  game) app="" ;;
  *) echo "Usage: focus-app.sh app <app_id> [excluded_title_regex] | focus-app.sh game" >&2; exit 1 ;;
esac

socket="${UMBRIEL_SOCKET:-}"
if [[ -z "$socket" ]]; then
  runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$UID}"
  display="${WAYLAND_DISPLAY:-wayland-0}"
  socket="$runtime_dir/umbriel-${display}.sock"
fi
[[ -S "$socket" ]] || exit 0
export UMBRIEL_SOCKET="$socket"

excluded_title="${3:-}"

windows="$("$umbriel_bin" windows --json)" || exit 1

id="$(
  jq -r --arg mode "$mode" --arg app "$app" --arg excl "$excluded_title" '
    # The proton-game tag can cover both Battle.net and the actual game.
    # Exclude the launcher by its own identity/title, never by steam_app_*.
    def is_battlenet:
      ((.app_id // "") | test("^battle[.]net"; "i"))
      or ((.title // "") | test("^battle[.]net"; "i"));
    def is_game:
      (.content_type == "game") or (.xdg_tag == "proton-game");
    # Electron Discord and Discord Phoenix (com.discord.libdiscord) share the
    # same keybind, so "discord" matches either Wayland app_id.
    def wanted:
      if $mode == "game" then
        is_game and (is_battlenet | not)
      else
        (
          if $app == "discord" then
            (.app_id == "discord" or .app_id == "com.discord.libdiscord")
          else
            .app_id == $app
          end
        )
        and ($excl == "" or (((.title // "") | test($excl)) | not))
      end;
    [.[] | select(wanted and ((.scratchpad // "") == ""))]
      | if $mode == "game" then sort_by(-(.w * .h)) else . end
      | .[0].id // empty
  ' <<<"$windows"
)" || exit 1

[[ -n "$id" ]] || exit 0
"$umbriel_bin" msg window-focus-warp "$id" >/dev/null
