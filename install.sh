#!/usr/bin/env bash
# Plasmid — instalador modular.  ./install.sh --help
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export PLASMID_ROOT=$ROOT
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=lib/hw.sh
source "$ROOT/lib/hw.sh"
# shellcheck source=lib/ui.sh
source "$ROOT/lib/ui.sh"

usage() {
  cat <<'U'
Uso: ./install.sh [install|add|remove|list|hw] [módulos...] [opciones]

  install [mods]      instala (sin módulos: perfil interactivo o --profile)
  add MOD...          añade módulos a una instalación existente
  remove MOD...       quita módulos (core no se puede quitar si hay otros)
  list                módulos disponibles e instalados
  hw                  muestra el hardware detectado (--json disponible)

Opciones:
  --profile P         minimo | estudiante | completo
  --bio-mode M        basico | estandar | completo | custom
  --bio-packages L    lista separada por comas (con --bio-mode custom)
  --bio-manager G     pixi (por defecto) | micromamba | conda: gestor del entorno bio
  --dragon N          off | save | full   (por defecto según hardware)
  --accept-sec-legal  acepta el aviso legal del módulo sec (no interactivo)
  --dry-run           muestra lo que haría sin tocar nada
  --yes               no preguntar, usar valores por defecto
  --no-backup         no copiar ~/.config antes de instalar
  -h, --help
U
}

CMD=install; MODS=(); PROFILE=""; BIO_MODE=""; BIO_PKGS=""; BIO_MGR=""; DRAGON=""; BACKUP=1; JSON=0
PLASMID_DRY=0; PLASMID_YES=0; SEC_ACCEPT=0
while [ $# -gt 0 ]; do
  case $1 in
    install|add|remove|list|hw) CMD=$1;;
    --profile) PROFILE=$2; shift;;
    --bio-mode) BIO_MODE=$2; shift;;
    --bio-packages) BIO_PKGS=$2; shift;;
    --bio-manager) BIO_MGR=$2; shift;;
    --dragon) DRAGON=$2; shift;;
    --accept-sec-legal) SEC_ACCEPT=1;;
    --dry-run) PLASMID_DRY=1;;
    --yes|-y) PLASMID_YES=1;;
    --no-backup) BACKUP=0;;
    --json) JSON=1;;
    -h|--help) usage; exit 0;;
    -*) die "opción desconocida: $1";;
    *) MODS+=("$1");;
  esac
  shift
done
export PLASMID_DRY PLASMID_YES

available_modules() { local d; for d in "$ROOT"/*/module.toml; do basename "$(dirname "$d")"; done; }
is_installed() { grep -qx "$1" "$PLASMID_STATE_DIR/installed" 2>/dev/null; }
mark_installed() { [ "$PLASMID_DRY" = 1 ] && return 0; mkdir -p "$PLASMID_STATE_DIR"; is_installed "$1" || echo "$1" >> "$PLASMID_STATE_DIR/installed"; }
mark_removed() { [ "$PLASMID_DRY" = 1 ] && return 0; [ -f "$PLASMID_STATE_DIR/installed" ] && sed -i "/^$1\$/d" "$PLASMID_STATE_DIR/installed"; return 0; }
valid_module() { [ -f "$ROOT/$1/module.toml" ]; }

profile_modules() {
  case $1 in
    minimo) echo core;;
    estudiante) echo core desk bio brand;;
    completo) echo core desk bio visual brand;;   # sec nunca va en un perfil: se añade a mano
    *) die "perfil desconocido: $1";;
  esac
}

# Expande dependencias (requires) y ordena: core primero.
resolve() {
  local out=() m r
  add_mod() { local x; for x in "${out[@]:-}"; do [ "$x" = "$1" ] && return 0; done; out+=("$1"); }
  for m in "$@"; do
    valid_module "$m" || die "módulo desconocido: $m"
    while IFS= read -r r; do [ -n "$r" ] && { valid_module "$r" || die "$m requiere $r (no existe)"; add_mod "$r"; }; done \
      < <(toml_list "$ROOT/$m/module.toml" requires)
    add_mod "$m"
  done
  printf '%s\n' "${out[@]}"
}

do_backup() {
  [ "$BACKUP" = 1 ] || return 0
  local ts dst; ts=$(date +%Y%m%d-%H%M%S); dst="$PLASMID_STATE_DIR/backups/config-$ts.tar.gz"
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] backup %s -> %s\n' "$PLASMID_CONF_DIR" "$dst"; return 0; fi
  [ -d "$PLASMID_CONF_DIR" ] || return 0
  mkdir -p "$PLASMID_STATE_DIR/backups"
  tar -czf "$dst" -C "$(dirname "$PLASMID_CONF_DIR")" "$(basename "$PLASMID_CONF_DIR")" 2>/dev/null || warn "backup parcial"
  log "backup de $PLASMID_CONF_DIR en $dst"
}

install_module() {
  local m=$1 dir="$ROOT/$1" hook
  log "== módulo $m: $(toml_get "$dir/module.toml" description)"
  # precheck: salida distinta de 0 = el usuario declina; el módulo se omite sin tocar nada.
  if [ -f "$dir/hooks/precheck.sh" ]; then
    bash "$dir/hooks/precheck.sh" || { warn "módulo $m omitido (precheck no superado)"; return 0; }
  fi
  apt_install_list "$dir/packages.txt"
  install_tree "$m" "$dir/dotfiles" "$PLASMID_CONF_DIR"
  install_tree "$m" "$dir/qml" "$PLASMID_CONF_DIR/quickshell/plasmid/$m"
  install_tree "$m" "$dir/share" "${XDG_DATA_HOME:-$HOME/.local/share}/plasmid/$m"
  install_tree "$m" "$dir/bin" "${HOME}/.local/bin"
  systemd_user_install "$m" "$dir/systemd" 1
  hook="$dir/hooks/install.sh"
  if [ -f "$hook" ]; then
    if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] hook %s\n' "$hook"; PLASMID_DRY=1 bash "$hook" || warn "hook dry-run de $m falló"
    else bash "$hook"; fi
  fi
  mark_installed "$m"
}

remove_module() {
  local m=$1 mf f; mf=$(manifest_file "$m")
  log "== quitando $m"
  if [ -f "$ROOT/$m/hooks/remove.sh" ]; then run bash "$ROOT/$m/hooks/remove.sh"; fi
  if [ -f "$mf" ]; then
    while IFS= read -r f; do run rm -f -- "$f"; done < "$mf"
    run rm -f -- "$mf"
  fi
  mark_removed "$m"
}

choose_options() {
  local mods=$1
  hw_detect
  if [[ " $mods " == *" bio "* ]]; then
    [ -z "$BIO_MODE" ] && BIO_MODE=$(ui_choose "Modo bioinformática" estandar basico estandar completo custom)
    [ -z "$BIO_MGR" ] && BIO_MGR=$(ui_choose "Gestor del entorno bio (pixi: rápido y con lockfile; micromamba/conda: compatibles con environment.yml)" pixi pixi micromamba conda)
    if [ "$BIO_MODE" = custom ] && [ -z "$BIO_PKGS" ]; then
      if ui_interactive; then read -r -p "Paquetes (coma): " BIO_PKGS; fi
    fi
  fi
  if [[ " $mods " == *" visual "* ]]; then
    if [ -z "$DRAGON" ]; then
      local def=full; [ "$HW_POWER_SAVE" = 1 ] && def=off
      if ui_interactive; then bash "$ROOT/visual/bin/plasmid-dragon-preview" all || true; fi
      DRAGON=$(ui_choose "Dragón ASCII (off=imagen estática, save=ahorro 4FPS, full=12FPS)" "$def" off save full)
    fi
  fi
  [ -z "$BIO_MODE" ] && BIO_MODE=estandar
  [ -z "$BIO_MGR" ] && BIO_MGR=${PLASMID_BIO_MANAGER:-$(conf_get BIO_MANAGER || true)}
  [ -z "$BIO_MGR" ] && BIO_MGR=pixi
  case $BIO_MGR in pixi|micromamba|conda) ;; *) die "gestor bio desconocido: $BIO_MGR (pixi|micromamba|conda)";; esac
  [ -z "$DRAGON" ] && DRAGON=off
  export PLASMID_BIO_MANAGER=$BIO_MGR PLASMID_BIO_MODE=$BIO_MODE PLASMID_BIO_PACKAGES=$BIO_PKGS PLASMID_DRAGON=$DRAGON
  export PLASMID_POWER_SAVE=$HW_POWER_SAVE PLASMID_HAS_NVIDIA=$HW_HAS_NVIDIA PLASMID_SEC_ACCEPT=$SEC_ACCEPT
  export PLASMID_GPU_CLASS=$HW_GPU_CLASS
}

case $CMD in
  hw) hw_detect; if [ "$JSON" = 1 ]; then hw_json; else hw_print; fi; exit 0;;
  list)
    for m in $(available_modules); do
      printf '%-8s %s %s\n' "$m" "$(is_installed "$m" && echo '[instalado]' || echo '[        ]')" "$(toml_get "$ROOT/$m/module.toml" description)"
    done; exit 0;;
  remove)
    [ "${#MODS[@]}" -gt 0 ] || die "indica módulos a quitar"
    for m in "${MODS[@]}"; do valid_module "$m" || die "módulo desconocido: $m"; done
    for m in "${MODS[@]}"; do
      if [ "$m" = core ]; then
        others=$(grep -vx core "$PLASMID_STATE_DIR/installed" 2>/dev/null || true)
        [ -z "$others" ] || die "core es requerido por: $(echo "$others" | tr '\n' ' ')"
      fi
      remove_module "$m"
    done; log "hecho"; exit 0;;
esac

# install | add  (validar antes: die dentro de $(...) no aborta)
case ${PROFILE:-} in ""|minimo|estudiante|completo) ;; *) die "perfil desconocido: $PROFILE";; esac
for m in "${MODS[@]}"; do valid_module "$m" || die "módulo desconocido: $m"; done
if [ "${#MODS[@]}" -eq 0 ]; then
  [ -z "$PROFILE" ] && PROFILE=$(ui_choose "Perfil de instalación" estudiante minimo estudiante completo)
  case $PROFILE in minimo|estudiante|completo) ;; *) die "perfil desconocido: $PROFILE";; esac
  read -ra MODS <<< "$(profile_modules "$PROFILE")"
elif [ -n "$PROFILE" ]; then
  read -ra extra <<< "$(profile_modules "$PROFILE")"; MODS+=("${extra[@]}")
fi
mapfile -t PLAN < <(resolve "${MODS[@]}")
log "plan: ${PLAN[*]}$([ "$PLASMID_DRY" = 1 ] && echo '  (dry-run)')"
choose_options "${PLAN[*]}"
hw_print | sed 's/^/  /'
[ "$PLASMID_DRY" = 1 ] || mkdir -p "$PLASMID_STATE_DIR"
do_backup
conf_set POWER_SAVE "$HW_POWER_SAVE"
conf_set GPU_CLASS "$HW_GPU_CLASS"
[[ " ${PLAN[*]} " == *" bio "* ]] && { conf_set BIO_MODE "$BIO_MODE"; conf_set BIO_MANAGER "$BIO_MGR"; }
[[ " ${PLAN[*]} " == *" visual "* ]] && conf_set DRAGON "$DRAGON"
for m in "${PLAN[@]}"; do install_module "$m"; done
log "listo. Cierra sesión y entra con Hyprland (greetd) para ver los cambios."
