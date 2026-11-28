#!/usr/bin/env bash
# shellcheck shell=bash
# Helpers compartidos por hooks/install.sh y hooks/remove.sh del módulo brand.
#   BRAND_ROOT     prefijo de raíz para /etc, /usr, /boot (por defecto "/"; con otro valor = sandbox sin root ni sudo,
#                  y los comandos del sistema -apt, update-grub, update-initramfs...- solo se anotan en $BRAND_ROOT/.brand-cmds.log)
#   BRAND_ACCEPT   consentimientos no interactivos, separados por comas: identity,motd,snap,plymouth,initramfs,grub,updategrub,greetd,restore  o  all
#   BRAND_BACKUP   directorio de respaldo (por defecto ~/.local/share/plasmid/brand-backup)
#   BRAND_SNAP_LIST  (pruebas) fichero con la salida de `snap list`
# shellcheck source=../../lib/common.sh disable=SC1091
source "${PLASMID_ROOT:?}/lib/common.sh"
# shellcheck disable=SC2034  # lo usan install.sh/remove.sh
BRAND_DIR="$PLASMID_ROOT/brand"
BRAND_ROOT=${BRAND_ROOT:-/}
R=${BRAND_ROOT%/}
BACKUP=${BRAND_BACKUP:-$PLASMID_STATE_DIR/brand-backup}
IDX="$BACKUP/index"
SUDO=()
if [ -z "$R" ] && [ "$(id -u)" -ne 0 ]; then SUDO=(sudo); fi
# shellcheck disable=SC2034
REAPPLY_DST="$R/usr/local/lib/plasmid/brand-reapply"

# confirm ID "pregunta": 0 solo con consentimiento explícito. --dry-run solo informa y devuelve 0.
confirm() {
  local id=$1 q=$2 ans
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] pediría confirmación (%s): %s\n' "$id" "$q"; return 0; fi
  case ",${BRAND_ACCEPT:-}," in *",all,"*|*",$id,"*) return 0;; esac
  if [ "${PLASMID_YES:-0}" = 1 ]; then warn "--yes no autoriza cambios del sistema ($id); usa BRAND_ACCEPT=$id"; return 1; fi
  [ -t 0 ] || { warn "sin terminal: omito '$id' (usa BRAND_ACCEPT=$id)"; return 1; }
  read -r -p "[brand] $q [s/N] " ans || return 1
  case $ans in s|S|si|SI|sí|y|Y|yes) return 0;; *) return 1;; esac
}

# sysc CMD...: comando que afecta al sistema real; en sandbox solo se anota.
sysc() {
  if [ -n "$R" ]; then
    if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] (sandbox) %s\n' "$*"; else printf '%s\n' "$*" >> "$R/.brand-cmds.log"; fi
  else
    run "${SUDO[@]}" "$@"
  fi
}

# --- respaldo: la primera vez que se toca un fichero se guarda su estado original ---
idx_known() { [ -f "$IDX" ] && awk -F'|' -v p="$1" '$1!="M" && $2==p {f=1} END{exit !f}' "$IDX"; }
backup_file() { # RUTA_REAL
  local p=$1 b
  [ "$PLASMID_DRY" = 1 ] && return 0
  mkdir -p "$BACKUP/files"; touch "$IDX"
  idx_known "$p" && return 0
  if [ -e "$p" ] || [ -L "$p" ]; then
    b="$BACKUP/files$p"; mkdir -p "$(dirname "$b")"
    cp -a --no-dereference -- "$p" "$b"
    printf 'F|%s\n' "$p" >> "$IDX"
  else
    printf 'N|%s\n' "$p" >> "$IDX"
  fi
}
backup_mode() { # RUTA_REAL
  [ "$PLASMID_DRY" = 1 ] && return 0
  mkdir -p "$BACKUP"; touch "$IDX"
  grep -qF "M|$1|" "$IDX" && return 0
  printf 'M|%s|%s\n' "$1" "$(stat -c %a "$1")" >> "$IDX"
}
# put MODO ORIGEN DESTINO: respalda y sustituye (quita symlinks antes: install no debe escribir a través de ellos).
put() {
  backup_file "$3"
  run "${SUDO[@]}" rm -f -- "$3"
  run "${SUDO[@]}" install -Dm"$1" -- "$2" "$3"
}
# user_put MODO ORIGEN DESTINO: igual, en espacio de usuario (sin sudo).
user_put() {
  backup_file "$3"
  run rm -f -- "$3"
  run install -Dm"$1" -- "$2" "$3"
}

# restore_index SCOPE(user|system): deshace los cambios anotados, en orden inverso.
restore_index() {
  local scope=$1 kind p extra pre line
  [ -f "$IDX" ] || return 0
  while IFS= read -r line; do
    kind=${line%%|*}; p=${line#*|}; extra=""
    if [ "$kind" = M ]; then extra=${p#*|}; p=${p%%|*}; fi
    pre=("${SUDO[@]}")
    case $p in "$HOME"/*) [ "$scope" = user ] || continue; pre=();; *) [ "$scope" = system ] || continue;; esac
    case $kind in
      F) run "${pre[@]}" rm -rf -- "$p"; run "${pre[@]}" mkdir -p "$(dirname "$p")"
         run "${pre[@]}" cp -a --no-dereference -- "$BACKUP/files$p" "$p";;
      N) run "${pre[@]}" rm -f -- "$p";;
      M) [ -e "$p" ] && run "${pre[@]}" chmod "$extra" "$p";;
    esac
  done < <(tac "$IDX")
}
has_system_entries() { [ -f "$IDX" ] && grep -qvF "|$HOME/" "$IDX"; }
