#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "${PLASMID_ROOT:?}/lib/common.sh"
if have systemctl; then run systemctl --user disable --now microtrackd.service awww-daemon.service || true; fi
run rm -f "$HOME/.local/bin/microtrackd"
log "core quitado (Caelestia clonado, awww, matugen y greetd se conservan; bórralos a mano si quieres)"
