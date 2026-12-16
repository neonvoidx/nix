#!/usr/bin/env bash
# Sourced by shared desktop commands. Prefer the declared desktop over stale
# environment inherited from a previous compositor session.

current_compositor() {
  local desktop
  desktop="$(printf '%s' "${XDG_CURRENT_DESKTOP:-}" | tr '[:upper:]' '[:lower:]')"
  case ":$desktop:" in
    *:umbriel:*) printf '%s\n' umbriel ;;
    ::)
      local runtime="${XDG_RUNTIME_DIR:-/run/user/$UID}" umbriel_socket
      umbriel_socket="${UMBRIEL_SOCKET:-$runtime/umbriel-${WAYLAND_DISPLAY:-wayland-0}.sock}"
      if [[ -S "$umbriel_socket" ]]; then
        printf '%s\n' umbriel
      else
        echo "Cannot determine the active compositor" >&2
        return 1
      fi
      ;;
    *) printf 'Unsupported desktop: %s\n' "$XDG_CURRENT_DESKTOP" >&2; return 1 ;;
  esac
}

compositor_script() {
  local compositor="$1" helper="$2" candidate
  candidate="${XDG_CONFIG_HOME:-$HOME/.config}/$compositor/scripts/$helper"
  if [[ ! -f "$candidate" ]]; then
    candidate="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/$compositor/scripts/$helper"
  fi
  if [[ ! -f "$candidate" ]]; then
    printf 'Compositor helper is missing: %s/%s\n' "$compositor" "$helper" >&2
    return 1
  fi
  printf '%s\n' "$candidate"
}
