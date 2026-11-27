#!/usr/bin/env bash
# shellcheck shell=bash
# Consentimiento previo del módulo sec (ciberseguridad).
# Sale 0 solo si el usuario acepta; 1 en cualquier otro caso (el instalador omite el módulo).
# Entorno:
#   PLASMID_SEC_ACCEPT=1  acepta sin mostrar ventana (uso no interactivo, --accept-sec-legal).
#   PLASMID_DRY=1         no pregunta: imprime lo que mostraría y sale 0.
#   PLASMID_YES=1         sin --accept-sec-legal se declina (la casilla va desmarcada por defecto).
# Interfaz, en orden: yad, zenity (con entorno gráfico), gum confirm (con TTY), prompt de terminal (con TTY).
set -u

SEC_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LEGAL="$SEC_DIR/legal.es.txt"
PLASMID_DRY=${PLASMID_DRY:-0}
PLASMID_SEC_ACCEPT=${PLASMID_SEC_ACCEPT:-0}
PLASMID_YES=${PLASMID_YES:-0}

warn() { printf '\033[1;33m[plasmid] AVISO:\033[0m %s\n' "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }
gui_ok() { [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; }

# Elige la interfaz de consentimiento, sin mostrarla.
elegir_ui() {
  if gui_ok && have yad; then echo yad
  elif gui_ok && have zenity; then echo zenity
  elif have gum && [ -t 0 ] && [ -t 1 ]; then echo gum
  elif [ -t 0 ]; then echo terminal
  else echo ninguna
  fi
}

# Cada pregunta devuelve 0 solo si el usuario acepta. La casilla va desmarcada.
preguntar_yad() {
  local out
  out=$(yad --form --title="Plasmid: módulo sec" --width=640 \
    --text="$TEXTO" --field="Acepto el aviso legal y la instalación:CHK" FALSE \
    --button="Cancelar:1" --button="Aceptar:0" 2>/dev/null) || return 1
  [[ $out == TRUE* ]]
}

preguntar_zenity() {
  local out
  out=$(zenity --forms --title="Plasmid: módulo sec" --width=640 \
    --text="$TEXTO" --add-checkbox="Acepto el aviso legal y la instalación" 2>/dev/null) || return 1
  [[ $out == TRUE* ]]
}

preguntar_gum() {
  printf '\n%s\n\n' "$TEXTO" >&2
  gum confirm --default=false --affirmative="Acepto" --negative="No acepto" \
    "¿Aceptas el aviso legal y la instalación?"
}

preguntar_terminal() {
  local ans
  printf '\n%s\n\n' "$TEXTO" >&2
  read -r -p "Escribe 'acepto' para continuar (cualquier otra cosa = no): " ans || return 1
  [ "$ans" = acepto ]
}

[ -f "$LEGAL" ] || { warn "falta el texto legal: $LEGAL"; exit 1; }
TEXTO=$(cat "$LEGAL")
UI=$(elegir_ui)

if [ "$PLASMID_DRY" = 1 ]; then
  printf '  [dry-run] consentimiento sec (interfaz: %s). Mostraría:\n' "$UI"
  sed 's/^/    | /' "$LEGAL"
  printf '  [dry-run] casilla de aceptación desmarcada por defecto\n'
  exit 0
fi
if [ "$PLASMID_SEC_ACCEPT" = 1 ]; then exit 0; fi
if [ "$PLASMID_YES" = 1 ]; then
  warn "--yes no acepta el aviso legal de sec (la casilla va desmarcada); usa --accept-sec-legal"
  exit 1
fi

rc=1
case $UI in
  yad)      preguntar_yad && rc=0 ;;
  zenity)   preguntar_zenity && rc=0 ;;
  gum)      preguntar_gum && rc=0 ;;
  terminal) preguntar_terminal && rc=0 ;;
  *) warn "sin interfaz de consentimiento (ni TTY ni herramienta gráfica); usa --accept-sec-legal" ;;
esac
exit "$rc"
