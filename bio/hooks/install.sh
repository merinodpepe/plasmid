#!/usr/bin/env bash
# shellcheck shell=bash
# Hook de instalación del módulo bio (install.sh lo ejecuta con bash).
# Todo en user space: pixi y entornos en ~/.local/share/plasmid/pixi, binarios en ~/.local/opt.
# Todo lo mutante va por `run` (respeta --dry-run / PLASMID_DRY).
set -euo pipefail
# shellcheck source=lib/common.sh
source "$PLASMID_ROOT/lib/common.sh"

MOD=bio
MOD_DIR="$PLASMID_ROOT/$MOD"
PIXI_DIR="$PLASMID_STATE_DIR/pixi"
OPT_DIR="$HOME/.local/opt"
BIN_DIR="$HOME/.local/bin"
DESC_DIR="$PLASMID_STATE_DIR/descargas"
BLASTDB_DIR="$PLASMID_STATE_DIR/blastdb"
MODE=${PLASMID_BIO_MODE:-estandar}
HAS_NVIDIA=${PLASMID_HAS_NVIDIA:-0}
KNOWN="pixi python R samtools bcftools bedtools rstudio jupyter docker lazydocker apptainer nextflow snakemake igv fastqc multiqc pymol chimerax blast cuda"

# URLs de descarga en user space. TODO-verificar-URL: comprobar versión y enlace antes de publicar.
PIXI_INSTALL_URL="https://pixi.sh/install.sh"
RSTUDIO_URL="https://download1.rstudio.org/electron/jammy/amd64/rstudio-2025.05.0-496-amd64.tar.gz" # TODO-verificar-URL
IGV_URL="https://data.broadinstitute.org/igv/projects/downloads/2.19/IGV_Linux_2.19.7.zip" # TODO-verificar-URL
CHIMERAX_URL="https://www.cgl.ucsf.edu/chimerax/cgi-bin/secure/chimerax-get.py?file=linux" # TODO-verificar-URL
APPTAINER_URL="https://github.com/apptainer/apptainer/releases/download/v1.4.1/apptainer-1.4.1-linux-amd64.tar.gz" # TODO-verificar-URL

# lazydocker: TUI de Docker. Binario de GitHub releases; respaldo `go install`. TODO-verificar-URL: versión y tarball.
LAZYDOCKER_VER="0.24.1"

# componentes: lista de componentes del modo, una por línea (a stdout; los avisos van a stderr).
componentes() {
  local raw c
  case $MODE in
    basico|estandar|completo) raw=$(grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$MOD_DIR/modes/$MODE.txt" || true) ;;
    custom) raw=$(printf '%s\n' "${PLASMID_BIO_PACKAGES:-}" | tr ',' '\n') ;;
  esac
  while IFS= read -r c; do
    c=${c//[[:space:]]/}
    [ -z "$c" ] && continue
    [ "$c" = r ] && c=R
    case " $KNOWN " in *" $c "*) ;; *) warn "componente desconocido ignorado: $c"; continue;; esac
    if [ "$c" = cuda ] && [ "$HAS_NVIDIA" != 1 ]; then warn "cuda omitido (PLASMID_HAS_NVIDIA!=1)"; continue; fi
    printf '%s\n' "$c"
  done <<< "$raw" | awk '!seen[$0]++'
}

# entorno_de COMPONENTE: entorno pixi que necesita (vacío si ninguno).
entorno_de() {
  case $1 in
    python|samtools|bcftools|bedtools|fastqc|multiqc|nextflow|snakemake|jupyter|blast|igv) echo genomica ;;
    R|rstudio) echo transcriptomica ;;
    pymol) echo estructuras ;;
    cuda) echo gpu ;;
    *) ;;
  esac
}

contiene() { local x; for x in "${COMPS[@]}"; do [ "$x" = "$1" ] && return 0; done; return 1; }

instalar_pixi() {
  export PATH="$BIN_DIR:$PATH"
  if have pixi; then log "pixi ya instalado: $(command -v pixi)"; return 0; fi
  log "instalando pixi con el script oficial en $BIN_DIR"
  run mkdir -p "$BIN_DIR"
  # TODO-verificar: que el instalador de esta versión de pixi respeta PIXI_BIN_DIR.
  run sh -c "curl -fsSL '$PIXI_INSTALL_URL' | PIXI_BIN_DIR='$BIN_DIR' sh"
}

# preparar_entorno NOMBRE: copia el manifiesto del entorno y lo instala con pixi.
preparar_entorno() {
  local env=$1 dir="$PIXI_DIR/$1"
  run mkdir -p "$dir"
  run cp "$MOD_DIR/pixi/$env.toml" "$dir/pixi.toml"
  manifest_add "$MOD" "$dir/pixi.toml"
  run pixi install --manifest-path "$dir/pixi.toml"
}

# crear_lanzador NOMBRE ENTORNO|- COMANDO: genera ~/.local/bin/NOMBRE (activa el entorno pixi si procede).
crear_lanzador() {
  local nombre=$1 env=$2 cmd=$3 f="$BIN_DIR/$1"
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] lanzador %s (%s)\n' "$f" "$cmd"; return 0; fi
  mkdir -p "$BIN_DIR"
  {
    printf '#!/usr/bin/env bash\n# Lanzador generado por plasmid (módulo bio). No editar.\n'
    if [ "$env" != - ]; then
      # shellcheck disable=SC2016
      printf 'eval "$(pixi shell-hook --manifest-path %q)"\n' "$PIXI_DIR/$env/pixi.toml"
    fi
    printf 'exec %s "$@"\n' "$cmd"
  } > "$f"
  chmod +x "$f"
  manifest_add "$MOD" "$f"
}

# descargar_y_extraer URL NOMBRE [zip]: descarga y extrae en ~/.local/opt/NOMBRE (quita el directorio raíz del tar).
descargar_y_extraer() {
  local url=$1 nombre=$2 tipo=${3:-tgz} dest fichero
  dest="$OPT_DIR/$nombre"
  if [ "$tipo" = zip ]; then fichero="$DESC_DIR/$nombre.zip"; else fichero="$DESC_DIR/$nombre.tar.gz"; fi
  if [ "$PLASMID_DRY" != 1 ] && [ -d "$dest" ]; then log "$nombre ya presente en $dest"; return 0; fi
  run mkdir -p "$DESC_DIR" "$dest"
  run curl -fL --retry 3 -o "$fichero" "$url"
  if [ "$tipo" = zip ]; then
    run unzip -q -o "$fichero" -d "$dest"
  else
    run tar -xzf "$fichero" -C "$dest" --strip-components=1
  fi
  run rm -f "$fichero"
}

instalar_rstudio() {
  descargar_y_extraer "$RSTUDIO_URL" rstudio
  crear_lanzador rstudio transcriptomica "$OPT_DIR/rstudio/bin/rstudio"
}

instalar_igv() {
  descargar_y_extraer "$IGV_URL" igv zip
  # shellcheck disable=SC2016
  crear_lanzador igv genomica '"$(find "$HOME/.local/opt/igv" -maxdepth 2 -name igv.sh | head -n1)"'
}

instalar_chimerax() {
  descargar_y_extraer "$CHIMERAX_URL" chimerax
  crear_lanzador chimerax - "$OPT_DIR/chimerax/bin/ChimeraX"
}

# TODO-verificar: ruta interna del binario apptainer dentro del tarball.
instalar_apptainer() {
  descargar_y_extraer "$APPTAINER_URL" apptainer
  run ln -sfn "$OPT_DIR/apptainer/bin/apptainer" "$BIN_DIR/apptainer"
  manifest_add "$MOD" "$BIN_DIR/apptainer"
}

comprobar_docker() {
  if have docker; then log "docker presente"; else
    warn "docker no instalado: requiere el paquete docker.io (apt, opcional). Después: sudo usermod -aG docker \$USER (requiere root, no se hace aquí)"
  fi
}

# lazydocker en ~/.local/bin (sin root). Descarga el binario; si falla y hay Go, compila con go install.
# Todo pasa por run. El manifiesto registra el fichero, así que `remove` lo borra.
instalar_lazydocker() {
  local arch url f="$DESC_DIR/lazydocker.tgz"
  if have lazydocker || [ -x "$BIN_DIR/lazydocker" ]; then log "lazydocker ya presente"; return 0; fi
  case $(uname -m) in
    x86_64) arch=x86_64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) arch="" ;;
  esac
  run mkdir -p "$BIN_DIR" "$DESC_DIR"
  if [ -n "$arch" ]; then
    url="https://github.com/jesseduffield/lazydocker/releases/download/v$LAZYDOCKER_VER/lazydocker_${LAZYDOCKER_VER}_Linux_${arch}.tar.gz"
    if run curl -fL --retry 3 -o "$f" "$url" && run tar -xzf "$f" -C "$BIN_DIR" lazydocker; then
      run rm -f -- "$f"
      manifest_add "$MOD" "$BIN_DIR/lazydocker"
      log "lazydocker $LAZYDOCKER_VER instalado en $BIN_DIR"
      return 0
    fi
    warn "descarga de lazydocker fallida ($url)"
    run rm -f -- "$f"
  else
    warn "arquitectura $(uname -m) sin binario de lazydocker"
  fi
  if have go; then
    log "compilando lazydocker con go install"
    if run env GOBIN="$BIN_DIR" go install "github.com/jesseduffield/lazydocker@v$LAZYDOCKER_VER"; then
      manifest_add "$MOD" "$BIN_DIR/lazydocker"
      return 0
    fi
  fi
  warn "lazydocker no instalado: descárgalo a mano en $BIN_DIR"
}

# --- flujo principal ---------------------------------------------------------
case $MODE in basico|estandar|completo|custom) ;; *) die "modo bio desconocido: $MODE (basico|estandar|completo|custom)";; esac
mapfile -t COMPS < <(componentes)
[ "${#COMPS[@]}" -gt 0 ] || die "lista de componentes vacía (con --bio-mode custom indica --bio-packages)"
log "[bio] modo=$MODE componentes: ${COMPS[*]}"

ENVS=()
for c in "${COMPS[@]}"; do
  e=$(entorno_de "$c")
  if [ -n "$e" ] && ! printf '%s\n' "${ENVS[@]}" | grep -qx "$e"; then ENVS+=("$e"); fi
done

if [ "${#ENVS[@]}" -gt 0 ] || contiene pixi; then instalar_pixi; fi
for e in "${ENVS[@]}"; do preparar_entorno "$e"; done

for c in "${COMPS[@]}"; do
  case $c in
    jupyter)   crear_lanzador jupyter-lab genomica "jupyter lab" ;;
    pymol)     crear_lanzador pymol estructuras pymol ;;
    docker)    comprobar_docker ;;
    lazydocker) instalar_lazydocker ;;
    apptainer) instalar_apptainer ;;
    rstudio)   instalar_rstudio ;;
    igv)       instalar_igv ;;
    chimerax)  instalar_chimerax ;;
    cuda)      have nvidia-smi || warn "no se encuentra nvidia-smi: el driver NVIDIA debe estar instalado en el sistema" ;;
    blast)     run mkdir -p "$BLASTDB_DIR"; conf_set BIO_BLASTDB "$BLASTDB_DIR" ;;
    *) ;;
  esac
done

log "[bio] listo. Entornos pixi: ${ENVS[*]:-ninguno}. Usa: plasmid-bio envs"
