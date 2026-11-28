#!/usr/bin/env bash
# shellcheck shell=bash
# Deshace hooks/install.sh. install.sh ya borra los ficheros registrados en el manifiesto
# (manifiestos pixi, lanzadores, enlaces); aquí se quitan las herramientas de ~/.local/opt
# y, solo si se confirma, los entornos pixi. No interactivo: los conserva y avisa.
set -euo pipefail
# shellcheck source=lib/common.sh
source "$PLASMID_ROOT/lib/common.sh"

OPT_DIR="$HOME/.local/opt"
PIXI_DIR="$PLASMID_STATE_DIR/pixi"

for d in rstudio igv chimerax apptainer; do
  if [ -e "$OPT_DIR/$d" ]; then run rm -rf -- "$OPT_DIR/$d"; fi
done

if [ -d "$PIXI_DIR" ]; then
  mapfile -t entornos < <(find "$PIXI_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
  if [ "${#entornos[@]}" -gt 0 ]; then
    if [ -t 0 ] && [ "${PLASMID_YES:-0}" != 1 ] && [ "$PLASMID_DRY" != 1 ]; then
      resp=""
      read -r -p "¿Borrar los entornos pixi de bio (${entornos[*]})? [s/N] " resp || true
      if [[ $resp =~ ^[sSyY]$ ]]; then
        for e in "${entornos[@]}"; do run rm -rf -- "$PIXI_DIR/$e"; done
      else
        warn "entornos pixi conservados en $PIXI_DIR"
      fi
    else
      warn "entornos pixi conservados en $PIXI_DIR (no interactivo). Bórralos a mano si ya no los necesitas"
    fi
  fi
fi
if [ -e "$HOME/.local/bin/lazydocker" ]; then run rm -f -- "$HOME/.local/bin/lazydocker"; fi
warn "pixi (~/.local/bin/pixi) y las bases BLAST descargadas no se tocan"
