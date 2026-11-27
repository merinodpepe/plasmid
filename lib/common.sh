#!/usr/bin/env bash
# shellcheck shell=bash
# Helpers compartidos por install.sh y los hooks de los módulos.
PLASMID_DRY=${PLASMID_DRY:-0}
PLASMID_STATE_DIR=${PLASMID_STATE_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/plasmid}
PLASMID_CONF_DIR=${PLASMID_CONF_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}}
PLASMID_RUNTIME_CONF=${PLASMID_RUNTIME_CONF:-$PLASMID_CONF_DIR/plasmid/config.env}

log()  { printf '\033[1;32m[plasmid]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[plasmid] AVISO:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[plasmid] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# run CMD...: ejecuta, o solo imprime si --dry-run.
run() {
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] %s\n' "$*"; else "$@"; fi
}

have() { command -v "$1" >/dev/null 2>&1; }

# toml_get FILE KEY -> valor de `key = "valor"` (o sin comillas).
toml_get() {
  sed -n "s/^$2[[:space:]]*=[[:space:]]*\"\{0,1\}\([^\"]*\)\"\{0,1\}[[:space:]]*\$/\1/p" "$1" | head -n1
}
# toml_list FILE KEY -> elementos de `key = ["a","b"]`, uno por línea.
toml_list() {
  sed -n "s/^$2[[:space:]]*=[[:space:]]*\[\(.*\)\].*/\1/p" "$1" | head -n1 | tr ',' '\n' | tr -d ' "' | sed '/^$/d'
}

# Escribe/actualiza KEY=VALUE en la config de runtime.
conf_set() {
  local key=$1 val=$2
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] config %s=%s\n' "$key" "$val"; return 0; fi
  mkdir -p "$(dirname "$PLASMID_RUNTIME_CONF")"
  touch "$PLASMID_RUNTIME_CONF"
  if grep -q "^$key=" "$PLASMID_RUNTIME_CONF"; then
    sed -i "s|^$key=.*|$key=$val|" "$PLASMID_RUNTIME_CONF"
  else
    printf '%s=%s\n' "$key" "$val" >> "$PLASMID_RUNTIME_CONF"
  fi
}
conf_get() { sed -n "s/^$1=//p" "$PLASMID_RUNTIME_CONF" 2>/dev/null | head -n1; }

manifest_file() { printf '%s/manifests/%s.list' "$PLASMID_STATE_DIR" "$1"; }
manifest_add() { # MODULE PATH
  [ "$PLASMID_DRY" = 1 ] && return 0
  mkdir -p "$PLASMID_STATE_DIR/manifests"
  printf '%s\n' "$2" >> "$(manifest_file "$1")"
}

# install_tree MODULE SRC DST: copia SRC/* en DST registrando cada fichero.
install_tree() {
  local mod=$1 src=$2 dst=$3 f rel
  [ -d "$src" ] || return 0
  log "[$mod] $src -> $dst"
  while IFS= read -r -d '' f; do
    rel=${f#"$src"/}
    if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] cp %s\n' "$dst/$rel"; continue; fi
    mkdir -p "$(dirname "$dst/$rel")"
    cp -p "$f" "$dst/$rel"
    manifest_add "$mod" "$dst/$rel"
  done < <(find "$src" -type f -print0 | sort -z)
}

# apt_install_list FILE: líneas "paquete" (obligatorio) o "paquete?" (opcional).
apt_install_list() {
  local file=$1 req=() opt=() line sudo=
  [ -f "$file" ] || return 0
  while IFS= read -r line; do
    line=${line%%#*}; line=${line//[[:space:]]/}
    [ -z "$line" ] && continue
    case $line in *\?) opt+=("${line%\?}");; *) req+=("$line");; esac
  done < "$file"
  [ "$(id -u)" -ne 0 ] && sudo=sudo
  if [ "$PLASMID_DRY" = 1 ]; then
    printf '  [dry-run] apt-get install %s (obligatorios)\n' "${req[*]:-ninguno}"
    [ "${#opt[@]}" -gt 0 ] && printf '  [dry-run] apt-get install (opcionales, uno a uno) %s\n' "${opt[*]}"
    return 0
  fi
  have apt-get || { warn "sin apt-get; instala a mano: ${req[*]} ${opt[*]}"; return 0; }
  # shellcheck disable=SC2086
  [ "${#req[@]}" -gt 0 ] && $sudo apt-get install -y "${req[@]}"
  local p
  for p in "${opt[@]}"; do $sudo apt-get install -y "$p" || warn "opcional no instalado: $p"; done
  return 0
}

# systemd_user_install MODULE SRC [enable]: copia unidades y las activa.
systemd_user_install() {
  local mod=$1 src=$2 enable=${3:-0} u
  [ -d "$src" ] || return 0
  install_tree "$mod" "$src" "$PLASMID_CONF_DIR/systemd/user"
  [ "$PLASMID_DRY" = 1 ] && { printf '  [dry-run] systemctl --user daemon-reload\n'; return 0; }
  if have systemctl; then systemctl --user daemon-reload 2>/dev/null || true; fi
  if [ "$enable" = 1 ] && have systemctl; then
    for u in "$src"/*.service "$src"/*.timer; do
      [ -e "$u" ] || continue
      systemctl --user enable "$(basename "$u")" 2>/dev/null || warn "no se pudo activar $(basename "$u") (¿sin sesión systemd de usuario?)"
    done
  fi
  return 0
}
