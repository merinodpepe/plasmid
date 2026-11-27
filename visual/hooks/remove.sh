#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "${PLASMID_ROOT:?}/lib/common.sh"
run rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/plasmid/visual" "$PLASMID_CONF_DIR/quickshell/plasmid/visual"
