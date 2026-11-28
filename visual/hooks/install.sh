#!/usr/bin/env bash
# Hook visual: máscara del dragón y compilación de shaders (qsb).
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "${PLASMID_ROOT:?}/lib/common.sh"
SH="$PLASMID_CONF_DIR/quickshell/plasmid/visual/shaders"

QSB=$(command -v qsb || ls /usr/lib/qt6/bin/qsb 2>/dev/null || true)
if [ -n "$QSB" ]; then
  for f in dragonascii helix; do
    run "$QSB" --qt6 -o "$SH/$f.frag.qsb" "$SH/$f.frag"
  done
else warn "qsb no encontrado (paquete qt6-shadertools-dev): sin shaders compilados, se usará el dragón de texto y fondo plano"; fi
conf_set DRAGON "${PLASMID_DRAGON:-off}"
log "visual instalado (dragón: ${PLASMID_DRAGON:-off})"
