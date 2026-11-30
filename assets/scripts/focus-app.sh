#!/usr/bin/env bash
# Usage: focus-app.sh app <app_id> [excluded_title_regex] | focus-app.sh game
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/compositor.sh"

compositor="$(current_compositor)"
exec bash "$(compositor_script "$compositor" focus-app.sh)" "$@"
