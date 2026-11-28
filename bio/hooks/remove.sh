#!/usr/bin/env bash
# shellcheck shell=bash
# Deshace hooks/install.sh. install.sh ya borra los ficheros registrados en el manifiesto
# (manifiestos pixi, lanzadores, enlaces); aquí se quitan las herramientas de ~/.local/opt
# y, solo si se confirma, los entornos (pixi/micromamba/conda). No interactivo: los conserva y avisa.
set -euo pipefail
# shellcheck source=lib/common.sh
source "$PLASMID_ROOT/lib/common.sh"

OPT_DIR="$HOME/.local/opt"
PIXI_DIR="$PLASMID_STATE_DIR/pixi"
MAMBA_DIR="$PLASMID_STATE_DIR/mamba"
CONDA_DIR="$PLASMID_STATE_DIR/conda"

# quita el bloque bioon/bioff de las shells
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
  [ -f "$rc" ] && grep -qF "# >>> plasmid-bio >>>" "$rc" && run sed -i "/# >>> plasmid-bio >>>/,/# <<< plasmid-bio <<</d" "$rc"
done
for d in rstudio igv chimerax apptainer; do
  if [ -e "$OPT_DIR/$d" ]; then run rm -rf -- "$OPT_DIR/$d"; fi
done

entornos=()
for base in "$PIXI_DIR" "$MAMBA_DIR/envs" "$CONDA_DIR/envs"; do
  [ -d "$base" ] && while IFS= read -r x; do entornos+=("$base/$x"); done < <(find "$base" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
done
if [ "${#entornos[@]}" -gt 0 ]; then
  if [ "${#entornos[@]}" -gt 0 ]; then
    if [ -t 0 ] && [ "${PLASMID_YES:-0}" != 1 ] && [ "$PLASMID_DRY" != 1 ]; then
      resp=""
      read -r -p "¿Borrar los entornos de bio (${entornos[*]})? [s/N] " resp || true
      if [[ $resp =~ ^[sSyY]$ ]]; then
        for e in "${entornos[@]}"; do run rm -rf -- "$e"; done
      else
        warn "entornos conservados (${entornos[*]})"
      fi
    else
      warn "entornos conservados (${entornos[*]}) (no interactivo). Bórralos a mano si ya no los necesitas"
    fi
  fi
fi
if [ -e "$HOME/.local/bin/lazydocker" ]; then run rm -f -- "$HOME/.local/bin/lazydocker"; fi
warn "pixi (~/.local/bin/pixi) y las bases BLAST descargadas no se tocan"
