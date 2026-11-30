#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/compositor.sh"

case "$(current_compositor)" in
  hypr) exec hyprshutdown ;;
  umbriel) exec "${UMBRIEL_BIN:-umbriel}" msg session-quit skip-confirmation ;;
  *) exit 1 ;;
esac
