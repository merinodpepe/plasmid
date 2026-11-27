#!/usr/bin/env bash
# shellcheck shell=bash
# Preguntas interactivas mínimas (gum si existe; si no, read). Con --yes o sin TTY, devuelve el valor por defecto.
ui_interactive() { [ "${PLASMID_YES:-0}" != 1 ] && [ -t 0 ] && [ -t 1 ]; }

# ui_choose PROMPT DEFAULT OPCION...  -> imprime la elegida
ui_choose() {
  local prompt=$1 def=$2; shift 2
  if ! ui_interactive; then printf '%s\n' "$def"; return 0; fi
  if command -v gum >/dev/null 2>&1; then
    gum choose --header "$prompt" --selected "$def" "$@"; return 0
  fi
  local i=1 o ans
  printf '%s\n' "$prompt" >&2
  for o in "$@"; do printf '  %d) %s%s\n' "$i" "$o" "$([ "$o" = "$def" ] && echo ' (por defecto)')" >&2; i=$((i+1)); done
  read -r -p "> " ans
  if [[ $ans =~ ^[0-9]+$ ]] && [ "$ans" -ge 1 ] && [ "$ans" -le "$#" ]; then printf '%s\n' "${!ans}"; else printf '%s\n' "$def"; fi
}

# ui_confirm PROMPT DEFAULT(y|n) -> código 0 si sí
ui_confirm() {
  local prompt=$1 def=${2:-n} ans
  if ! ui_interactive; then [ "$def" = y ]; return; fi
  read -r -p "$prompt [y/n] ($def): " ans
  ans=${ans:-$def}
  [[ $ans =~ ^[yYsS] ]]
}
