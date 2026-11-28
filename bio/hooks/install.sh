#!/usr/bin/env bash
# shellcheck shell=bash
# Hook de instalación del módulo bio (install.sh lo ejecuta con bash).
# Todo en user space. El entorno bio es SEPARADO del base (nada se activa solo): gestor elegido con
# PLASMID_BIO_MANAGER (pixi|micromamba|conda); entorno `plasmid-bio` creado solo si no existe (idempotente).
# Binarios sueltos en ~/.local/opt.
# Todo lo mutante va por `run` (respeta --dry-run / PLASMID_DRY).
set -euo pipefail
# shellcheck source=lib/common.sh
source "$PLASMID_ROOT/lib/common.sh"
export PLASMID_BIO_SHARE="$PLASMID_ROOT/bio/share"
# shellcheck source=bio/share/mgr.sh
source "$PLASMID_ROOT/bio/share/mgr.sh"

MOD=bio
MOD_DIR="$PLASMID_ROOT/$MOD"
OPT_DIR="$HOME/.local/opt"
BIN_DIR="$HOME/.local/bin"
DESC_DIR="$PLASMID_STATE_DIR/descargas"
BLASTDB_DIR="$PLASMID_STATE_DIR/blastdb"
MODE=${PLASMID_BIO_MODE:-estandar}
HAS_NVIDIA=${PLASMID_HAS_NVIDIA:-0}
KNOWN="pixi python R samtools bcftools bedtools rstudio jupyter docker lazydocker apptainer nextflow snakemake igv fastqc multiqc pymol chimerax blast cuda"

# URLs de descarga en user space. TODO-verificar-URL: comprobar versión y enlace antes de publicar.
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

# entorno_de COMPONENTE: entorno que necesita (vacío si ninguno). Todo lo de bioinformática va al entorno
# único `bio`; PyMOL (Qt) y CUDA van aparte para no ensuciarlo.
entorno_de() {
  case $1 in
    python|R|samtools|bcftools|bedtools|fastqc|multiqc|nextflow|snakemake|jupyter|blast|igv|rstudio) echo bio ;;
    pymol) echo estructuras ;;
    cuda) echo gpu ;;
    *) ;;
  esac
}

contiene() { local x; for x in "${COMPS[@]}"; do [ "$x" = "$1" ] && return 0; done; return 1; }

# crear_lanzador NOMBRE ENTORNO|- COMANDO: ~/.local/bin/NOMBRE ejecuta COMANDO dentro del entorno (vale para los 3 gestores).
crear_lanzador() {
  local nombre=$1 env=$2 cmd=$3 f="$BIN_DIR/$1"
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] lanzador %s (%s)\n' "$f" "$cmd"; return 0; fi
  mkdir -p "$BIN_DIR"
  {
    printf '#!/usr/bin/env bash\n# Lanzador generado por plasmid (módulo bio). No editar.\n'
    if [ "$env" = - ]; then printf 'exec %s "$@"\n' "$cmd"
    else printf 'exec plasmid-bio run -e %s %s "$@"\n' "$env" "$cmd"; fi
  } > "$f"
  chmod +x "$f"
  manifest_add "$MOD" "$f"
}

# Bloque de shell (bioon/bioff). Solo define funciones: NO activa ningún entorno ni toca el base.
integrar_shell() {
  local rc marca='# >>> plasmid-bio >>>'
  for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
    [ -f "$rc" ] || continue
    if grep -qF "$marca" "$rc"; then continue; fi
    if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] bloque bioon/bioff en %s\n' "$rc"; continue; fi
    printf '\n%s\n[ -f "%s/bio/bio.sh" ] && . "%s/bio/bio.sh"\n# <<< plasmid-bio <<<\n' "$marca" "$PLASMID_STATE_DIR" "$PLASMID_STATE_DIR" >> "$rc"
    log "bioon/bioff añadidos a $rc"
  done
}

# Hueco para tu environment: plantilla en ~/.config/plasmid/bio/ (no se pisa si ya hay extra.yml).
preparar_extra() {
  local d="$PLASMID_CONF_DIR/plasmid/bio"
  run mkdir -p "$d"
  [ -f "$d/extra.example.yml" ] || run cp "$MOD_DIR/share/envs/extra.example.yml" "$d/extra.example.yml"
  manifest_add "$MOD" "$d/extra.example.yml"
}

# Herramientas de apt que se pisarían con las del entorno: versiones mezcladas = resultados difíciles de reproducir.
avisar_duplicados() {
  local t
  for t in samtools bcftools bedtools blastn fastqc bwa minimap2 R java; do
    case $(command -v "$t" 2>/dev/null) in /usr/bin/*|/bin/*) warn "$t de apt en el sistema: dentro de bioon se usa el del entorno; evita instalarlo también con apt";; esac
  done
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
  crear_lanzador rstudio bio "$OPT_DIR/rstudio/bin/rstudio"
}

instalar_igv() {
  descargar_y_extraer "$IGV_URL" igv zip
  # shellcheck disable=SC2016
  crear_lanzador igv bio '"$(find "$HOME/.local/opt/igv" -maxdepth 2 -name igv.sh | head -n1)"'
}

instalar_chimerax() {
  descargar_y_extraer "$CHIMERAX_URL" chimerax
  crear_lanzador chimerax - "$OPT_DIR/chimerax/bin/ChimeraX"
}

# TODO-verificar: ruta interna del binario apptainer dentro del tarball.
instalar_apptainer() {
  # Ubuntu 24.04+ restringe los user namespaces sin privilegios (AppArmor): Apptainer sin root falla con "permission denied".
  if [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)" = 1 ]; then
    warn "AppArmor restringe userns: Apptainer sin root necesitará un perfil AppArmor para ~/.local/opt/apptainer (o sysctl kernel.apparmor_restrict_unprivileged_userns=0). Requiere root; no se hace aquí. Ver docs/bio.md"
  fi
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

MGR_NAME=$(mg_name)
log "[bio] gestor de entornos: $MGR_NAME (entorno base del sistema intacto)"
if [ "${#ENVS[@]}" -gt 0 ] || contiene pixi; then mg_install "$MGR_NAME"; fi
preparar_extra
for e in "${ENVS[@]}"; do mg_env_create "$e"; done
if printf '%s\n' "${ENVS[@]:-}" | grep -qx bio && [ "$PLASMID_DRY" != 1 ]; then bash "$MOD_DIR/bin/plasmid-bio" kernels || warn "kernels Jupyter no registrados"; fi
integrar_shell
avisar_duplicados

for c in "${COMPS[@]}"; do
  case $c in
    jupyter)   crear_lanzador jupyter-lab bio "jupyter lab" ;;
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

log "[bio] listo. Entornos ($MGR_NAME): ${ENVS[*]:-ninguno}. Actívalo con: bioon  (o: plasmid-bio env)"
