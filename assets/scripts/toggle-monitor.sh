#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/compositor.sh"

if [[ $# -ne 1 || ! "$1" =~ ^[01]$ ]]; then
  echo "Usage: $0 [1|0]" >&2
  exit 1
fi

compositor="$(current_compositor)"
exec bash "$(compositor_script "$compositor" screen-toggle.sh)" "$1"
