#!/usr/bin/env bash
# shellcheck shell=bash
# mgr.sh: capa común sobre el gestor de entornos (pixi | micromamba | conda). Se hace `source`.
# Fuente de verdad de cada entorno: un yml de conda (share/envs/NOMBRE.yml) + tu extra.yml (solo en `bio`).
# De ese yml compilado se derivan el pixi.toml o la creación con micromamba/conda.
# Mutaciones por `run` (respeta PLASMID_DRY). Entornos: bio | estructuras | gpu  (nombre real: plasmid-<n>).

declare -F run  >/dev/null || run()  { if [ "${PLASMID_DRY:-0}" = 1 ]; then printf '  [dry-run] %s\n' "$*"; else "$@"; fi; }
declare -F log  >/dev/null || log()  { printf '[plasmid] %s\n' "$*"; }
declare -F warn >/dev/null || warn() { printf '[plasmid] AVISO: %s\n' "$*" >&2; }
declare -F die  >/dev/null || die()  { printf '[plasmid] ERROR: %s\n' "$*" >&2; exit 1; }
PLASMID_DRY=${PLASMID_DRY:-0}

MG_STATE=${PLASMID_STATE_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/plasmid}
MG_CONF_DIR=${PLASMID_CONF_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}}
MG_RUNTIME_CONF=${PLASMID_RUNTIME_CONF:-$MG_CONF_DIR/plasmid/config.env}
MG_BIN=${PLASMID_BIN_DIR:-$HOME/.local/bin}
MG_SHARE=${PLASMID_BIO_SHARE:-}            # carpeta con envs/ (repo: bio/share; instalado: $STATE/bio)
if [ -z "$MG_SHARE" ]; then
  if [ -d "$MG_STATE/bio/envs" ]; then MG_SHARE=$MG_STATE/bio
  else MG_SHARE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); fi
fi
MG_SPEC_DIR=$MG_STATE/bio/spec
MG_PIXI_DIR=$MG_STATE/pixi
MG_MAMBA_ROOT=$MG_STATE/mamba
MG_CONDA_ROOT=$MG_STATE/conda
MG_EXTRA=${PLASMID_BIO_EXTRA:-$MG_CONF_DIR/plasmid/bio/extra.yml}
MG_CONDARC=$MG_STATE/bio/condarc
MG_ENVS="bio estructuras gpu"

mg_conf() { sed -n "s/^$1=//p" "$MG_RUNTIME_CONF" 2>/dev/null | head -n1 || true; }
mg_valid_env() { case " $MG_ENVS " in *" $1 "*) return 0;; *) return 1;; esac; }
mg_envname() { printf 'plasmid-%s' "$1"; }
mg_platform() { case $(uname -m) in aarch64|arm64) echo linux-aarch64;; *) echo linux-64;; esac; }

# Gestor elegido: PLASMID_BIO_MANAGER > config.env (BIO_MANAGER) > pixi.
mg_name() {
  local m=${PLASMID_BIO_MANAGER:-$(mg_conf BIO_MANAGER)}
  m=${m:-pixi}
  case $m in pixi|micromamba|conda) printf '%s' "$m";; *) die "gestor no válido: $m (pixi|micromamba|conda)";; esac
}

# Ruta del ejecutable del gestor (aunque no esté en PATH). Vacío si no existe.
mg_exe() {
  local m=${1:-$(mg_name)} p
  case $m in
    pixi)       p=$MG_BIN/pixi ;;
    micromamba) p=$MG_BIN/micromamba ;;
    conda)      p=$MG_CONDA_ROOT/bin/conda ;;
  esac
  if [ -x "$p" ]; then printf '%s' "$p"; elif command -v "$m" >/dev/null 2>&1; then command -v "$m"
  elif [ "$PLASMID_DRY" = 1 ]; then printf '%s' "$p"; fi
}

# --- yml -> tabla TSV (tipo, nombre, especificación) --------------------------------------------
# tipos: channel | dep | pip | var
mg_yml_parse() {
  awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    function unq(s) { if (s ~ /^".*"$/ || s ~ /^\047.*\047$/) s = substr(s, 2, length(s) - 2); return s }
    { line = $0; sub(/[ \t]+#.*$/, "", line); if (line ~ /^[ \t]*#/ || line ~ /^[ \t]*$/) next }
    /^[A-Za-z_]+:/ { sec = $0; sub(/:.*/, "", sec); inpip = 0; next }
    sec == "channels" && /^[ \t]*-/ { s = line; sub(/^[ \t]*-[ \t]*/, "", s); s = unq(trim(s)); print "channel\t" s "\t" s; next }
    sec == "dependencies" && /^[ \t]*-/ {
      s = line; ind = match(line, /[^ \t]/); sub(/^[ \t]*-[ \t]*/, "", s); s = unq(trim(s))
      if (s == "pip:") { inpip = 1; pipind = ind; next }
      if (inpip && ind > pipind) { n = s; sub(/[=<>!~;\[ ].*$/, "", n); print "pip\t" n "\t" s; next }
      inpip = 0; n = s; sub(/[=<>!~ ].*$/, "", n); print "dep\t" n "\t" s; next
    }
    sec == "variables" && /^[ \t]+[A-Za-z_][A-Za-z0-9_]*:/ { k = line; sub(/^[ \t]+/, "", k); v = k; sub(/:.*/, "", k); sub(/^[^:]*:[ \t]*/, "", v); print "var\t" k "\t" unq(trim(v)); next }
  ' "$1"
}

# mg_compile ENV OUT: fusiona share/envs/ENV.yml (+ extra.yml si ENV=bio) y escribe un yml normalizado en OUT.
mg_compile() {
  local env=$1 out=$2 base="$MG_SHARE/envs/$1.yml" tsv
  [ -f "$base" ] || die "falta $base"
  tsv=$(mktemp); mg_yml_parse "$base" > "$tsv"
  if [ "$env" = bio ] && [ -f "$MG_EXTRA" ]; then mg_yml_parse "$MG_EXTRA" >> "$tsv"; fi
  awk -F'\t' -v name="$(mg_envname "$env")" '
    { key = $1 SUBSEP $2
      if (!(key in spec)) { order[++n] = key; typ[key] = $1; nm[key] = $2 }
      if ($1 == "channel") { if (!(key in spec)) spec[key] = $3 } else spec[key] = $3 }
    END {
      print "name: " name; print "channels:"
      for (i = 1; i <= n; i++) if (typ[order[i]] == "channel") print "  - " spec[order[i]]
      print "dependencies:"
      for (i = 1; i <= n; i++) if (typ[order[i]] == "dep") print "  - " spec[order[i]]
      p = 0; for (i = 1; i <= n; i++) if (typ[order[i]] == "pip") { if (!p++) print "  - pip:"; print "    - " spec[order[i]] }
      v = 0; for (i = 1; i <= n; i++) if (typ[order[i]] == "var") { if (!v++) print "variables:"; print "  " nm[order[i]] ": \"" spec[order[i]] "\"" }
    }' "$tsv" > "$out"
  rm -f "$tsv"
}

# mg_to_pixi YML: escribe un pixi.toml (stdout) equivalente al yml compilado.
mg_to_pixi() {
  local yml=$1 plat; plat=$(mg_platform)
  mg_yml_parse "$yml" | awk -F'\t' -v plat="$plat" '
    function q(s) { return "\"" s "\"" }
    function ver(spec, name,   r, p, v, b, np) {
      r = substr(spec, length(name) + 1); sub(/^[ \t]+/, "", r)
      if (r == "") return q("*")
      if (r ~ /^==/ || r ~ /^[<>!~]/) return q(r)
      if (r ~ /^=/) { r = substr(r, 2); np = split(r, p, "=")
        v = p[1]; if (v !~ /\*/) v = v ".*"
        if (np > 1) return "{ version = " q(v) ", build = " q(p[2]) " }"
        return q(v) }
      return q(r) }
    $1 == "channel" { ch = ch (ch == "" ? "" : ", ") q($2) }
    $1 == "dep" { dep[++nd] = $2 " = " ver($3, $2) }
    $1 == "pip" { if ($3 ~ /^(git\+|https?:|\.|\/)/) next; pip[++np] = q($2) " = " ver($3, $2) }
    $1 == "var" { var[++nv] = $2 " = " q($3) }
    END {
      print "# Generado por plasmid-bio a partir de share/envs/*.yml (+ extra.yml). No editar: se regenera."
      print "[workspace]"; print "name = \"plasmid\""; print "channels = [" ch "]"
      print "platforms = [\"" plat "\"]"
      print ""; print "[dependencies]"; for (i = 1; i <= nd; i++) print dep[i]
      if (np) { print ""; print "[pypi-dependencies]"; for (i = 1; i <= np; i++) print pip[i] }
      if (nv) { print ""; print "[activation.env]"; for (i = 1; i <= nv; i++) print var[i] }
    }'
}

# --- instalación del gestor (user space) ----------------------------------------------------------
mg_write_rc() { # condarc con prioridad estricta y sin canal defaults (conda y micromamba)
  [ "$PLASMID_DRY" = 1 ] && { printf '  [dry-run] escribir %s (channel_priority strict)\n' "$MG_CONDARC"; return 0; }
  mkdir -p "$(dirname "$MG_CONDARC")"
  printf '%s\n' 'channels:' '  - conda-forge' '  - bioconda' 'channel_priority: strict' 'auto_activate_base: false' \
    'auto_update_conda: false' 'show_channel_urls: true' > "$MG_CONDARC"
}

mg_install() {
  local m=${1:-$(mg_name)} arch tmp
  [ -n "$(mg_exe "$m")" ] && { log "$m ya instalado: $(mg_exe "$m")"; mg_write_rc; return 0; }
  arch=$(uname -m); [ "$arch" = arm64 ] && arch=aarch64
  case $m in
    pixi)
      run mkdir -p "$MG_BIN"
      # TODO-verificar: PIXI_BIN_DIR en el instalador de esta versión.
      run sh -c "curl -fsSL 'https://pixi.sh/install.sh' | PIXI_BIN_DIR='$MG_BIN' sh" ;;
    micromamba)
      run mkdir -p "$MG_BIN" "$MG_MAMBA_ROOT"
      local mmarch=linux-64; [ "$arch" = aarch64 ] && mmarch=linux-aarch64
      # TODO-verificar-URL: endpoint oficial de micromamba.
      run sh -c "curl -fsSL 'https://micro.mamba.pm/api/micromamba/$mmarch/latest' | tar -xj -C '$MG_BIN' --strip-components=1 bin/micromamba" ;;
    conda)
      tmp=$MG_STATE/descargas/miniforge.sh
      run mkdir -p "$MG_STATE/descargas"
      # TODO-verificar-URL: Miniforge (solo conda-forge). -b no modifica .bashrc: sin `conda init`, sin base activado.
      run curl -fL --retry 3 -o "$tmp" "https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-$arch.sh"
      run bash "$tmp" -b -p "$MG_CONDA_ROOT"
      run rm -f "$tmp" ;;
  esac
  mg_write_rc
}

# mg_cmd: ejecuta el gestor con el entorno de variables correcto (rc propio, raíz propia).
mg_cmd() {
  local m; m=$(mg_name)
  case $m in
    pixi)       "$(mg_exe pixi)" "$@" ;;
    micromamba) MAMBA_ROOT_PREFIX=$MG_MAMBA_ROOT MAMBARC=$MG_CONDARC CONDARC=$MG_CONDARC "$(mg_exe micromamba)" "$@" ;;
    conda)      CONDARC=$MG_CONDARC "$(mg_exe conda)" "$@" ;;
  esac
}

mg_manifest() { printf '%s/%s/pixi.toml' "$MG_PIXI_DIR" "$1"; }

# mg_env_exists ENV
mg_env_exists() {
  local n; n=$(mg_envname "$1")
  case $(mg_name) in
    pixi)       [ -d "$MG_PIXI_DIR/$1/.pixi/envs/default/conda-meta" ] ;;
    micromamba) [ -d "$MG_MAMBA_ROOT/envs/$n/conda-meta" ] ;;
    conda)      [ -d "$MG_CONDA_ROOT/envs/$n/conda-meta" ] || { [ -n "$(mg_exe conda)" ] && mg_cmd env list 2>/dev/null | awk '{print $1}' | grep -qx "$n"; } ;;
  esac
}

# mg_materialize ENV: compila el yml y deja listo lo que el gestor necesita. Imprime la ruta del yml.
mg_materialize() {
  local env=$1 yml
  if [ "$PLASMID_DRY" = 1 ]; then yml=$(mktemp); mg_compile "$env" "$yml"; printf '  [dry-run] compilar %s (%s líneas)\n' "$env" "$(wc -l < "$yml")" >&2
  else mkdir -p "$MG_SPEC_DIR"; yml=$MG_SPEC_DIR/$env.yml; mg_compile "$env" "$yml"
    if [ "$(mg_name)" = pixi ]; then mkdir -p "$MG_PIXI_DIR/$env"; mg_to_pixi "$yml" | sed "s/^name = .*/name = \"$(mg_envname "$env")\"/" > "$(mg_manifest "$env")"; fi
  fi
  printf '%s' "$yml"
}

# mg_env_create ENV [force]: IDEMPOTENTE. Si el entorno ya existe no hace nada (salvo force=1).
mg_env_create() {
  local env=$1 force=${2:-0} yml n; n=$(mg_envname "$env")
  mg_valid_env "$env" || die "entorno desconocido: $env"
  if [ "$PLASMID_DRY" != 1 ] && [ "$force" != 1 ] && mg_env_exists "$env"; then
    log "entorno $n ya existe ($(mg_name)); no se toca. Cambios: plasmid-bio update"; return 0
  fi
  yml=$(mg_materialize "$env")
  log "creando $n con $(mg_name) (la primera vez tarda: son muchos paquetes)"
  case $(mg_name) in
    pixi)       run "$(mg_exe pixi)" install --manifest-path "$(mg_manifest "$env")" ;;
    micromamba) run env MAMBA_ROOT_PREFIX="$MG_MAMBA_ROOT" MAMBARC="$MG_CONDARC" "$(mg_exe micromamba)" create -y -n "$n" -f "$yml" --override-channels ;;
    conda)      run env CONDARC="$MG_CONDARC" "$(mg_exe conda)" env create -y -n "$n" -f "$yml" ;;
  esac
  [ "$PLASMID_DRY" = 1 ] && rm -f "$yml"
  return 0
}

# mg_env_update ENV: aplica cambios de bio.yml/extra.yml sobre un entorno existente.
mg_env_update() {
  local env=$1 yml n; n=$(mg_envname "$env")
  mg_env_exists "$env" || { mg_env_create "$env"; return; }
  yml=$(mg_materialize "$env")
  case $(mg_name) in
    pixi)       run "$(mg_exe pixi)" install --manifest-path "$(mg_manifest "$env")" ;;
    micromamba) run env MAMBA_ROOT_PREFIX="$MG_MAMBA_ROOT" MAMBARC="$MG_CONDARC" "$(mg_exe micromamba)" install -y -n "$n" -f "$yml" --override-channels ;;
    conda)      run env CONDARC="$MG_CONDARC" "$(mg_exe conda)" env update -n "$n" -f "$yml" --prune ;;
  esac
}

mg_env_remove() {
  local env=$1 n; n=$(mg_envname "$1")
  case $(mg_name) in
    pixi)       run rm -rf -- "$MG_PIXI_DIR/$env" ;;
    micromamba) run env MAMBA_ROOT_PREFIX="$MG_MAMBA_ROOT" "$(mg_exe micromamba)" env remove -y -n "$n" ;;
    conda)      run env CONDARC="$MG_CONDARC" "$(mg_exe conda)" env remove -y -n "$n" ;;
  esac
}

# mg_envs: entornos plasmid instalados con el gestor actual (nombres cortos).
mg_envs() { local e; for e in $MG_ENVS; do mg_env_exists "$e" && echo "$e"; done; return 0; }

# mg_hook ENV [bash|zsh]: imprime código de shell para `eval` que ACTIVA el entorno.
mg_hook() {
  local env=$1 sh=${2:-bash} n; n=$(mg_envname "$1")
  mg_valid_env "$env" || die "entorno desconocido: $env"
  case $(mg_name) in
    pixi)       printf 'eval "$(%q shell-hook --shell %s --manifest-path %q)"\n' "$(mg_exe pixi)" "$sh" "$(mg_manifest "$env")" ;;
    micromamba) printf 'export MAMBA_ROOT_PREFIX=%q MAMBARC=%q\neval "$(%q shell hook -s %s)"\nmicromamba activate %q\n' \
                  "$MG_MAMBA_ROOT" "$MG_CONDARC" "$(mg_exe micromamba)" "$sh" "$n" ;;
    conda)      printf 'export CONDARC=%q\neval "$(%q shell.%s hook)"\nconda activate %q\n' "$MG_CONDARC" "$(mg_exe conda)" "$sh" "$n" ;;
  esac
  # Comunes a los tres gestores:
  #  - RStudio y R usan el R del entorno; las librerías R del usuario van aparte, por versión mayor de R.
  #  - Bajo SLURM, los hilos de OpenMP/BLAS siguen la reserva y no todos los núcleos del nodo.
  # shellcheck disable=SC2016
  printf '%s\n' \
    'export PLASMID_BIO_ENV='"$env" \
    'export RSTUDIO_WHICH_R="${CONDA_PREFIX:-}/bin/R"' \
    'export R_LIBS_USER="'"$MG_STATE"'/bio/rlib/'"$env"'"' \
    'mkdir -p "$R_LIBS_USER" 2>/dev/null || true' \
    'if [ -n "${SLURM_CPUS_PER_TASK:-}" ]; then export OMP_NUM_THREADS="${OMP_NUM_THREADS:-$SLURM_CPUS_PER_TASK}" OPENBLAS_NUM_THREADS="${OPENBLAS_NUM_THREADS:-$SLURM_CPUS_PER_TASK}"; fi'
}
