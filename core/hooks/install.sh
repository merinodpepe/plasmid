#!/usr/bin/env bash
# Hook del núcleo: microtrackd, awww, matugen, shell Caelestia, greetd. Todo mutante pasa por run.
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "${PLASMID_ROOT:?}/lib/common.sh"
BIN="$HOME/.local/bin"
CAELESTIA_REPO=${PLASMID_SHELL_REPO:-https://github.com/caelestia-dots/shell.git}
CAELESTIA_DIR="${PLASMID_CONF_DIR}/quickshell/caelestia"

check_nala() {
  have nala || warn "nala no está disponible en apt (debería venir instalado por defecto): instálalo a mano o revisa los repos."
}

check_versions() {
  if have Hyprland; then
    v=$(Hyprland --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+' | head -n1 || true)
    if [ -n "${v:-}" ] && [ "$(printf '%s\n0.55\n' "$v" | sort -V | head -n1)" != "0.55" ]; then
      warn "Hyprland $v < 0.55: la config Lua no funcionará. Compila 0.55+ en user space (docs/core.md)."
    fi
  else warn "Hyprland no está instalado (¿apt no lo ofrece aún?). Ver docs/core.md."; fi
  have qs || have quickshell || warn "Quickshell no instalado: necesario para Caelestia."
}

build_microtrackd() {
  log "compilando microtrackd (release)"
  run cargo build --release --manifest-path "$PLASMID_ROOT/core/daemons/microtrackd/Cargo.toml"
  run install -Dm755 "$PLASMID_ROOT/core/daemons/microtrackd/target/release/microtrackd" "$BIN/microtrackd"
}

cargo_user_install() { # crate [binario]
  if have "${2:-$1}" || [ -x "$BIN/${2:-$1}" ]; then return 0; fi
  log "cargo install $1 (user space)"
  run cargo install --root "$HOME/.local" --locked "$1" || warn "no se pudo instalar $1; instálalo a mano"
}

fetch_caelestia() {
  if [ -d "$CAELESTIA_DIR/.git" ]; then log "Caelestia ya clonado"; return 0; fi
  log "clonando Caelestia (GPL-3.0) en $CAELESTIA_DIR"
  run git clone --depth 1 "$CAELESTIA_REPO" "$CAELESTIA_DIR" || warn "no se pudo clonar Caelestia"
}

setup_greetd() {
  local sudo=; [ "$(id -u)" -ne 0 ] && sudo=sudo
  have greetd || [ "$PLASMID_DRY" = 1 ] || { warn "greetd no instalado; omito"; return 0; }
  run $sudo install -Dm644 "$PLASMID_CONF_DIR/greetd/config.toml" /etc/greetd/config.toml
  run $sudo systemctl enable greetd.service
}

ensure_user_override() {
  local f="$PLASMID_CONF_DIR/hypr/user.lua"
  if [ ! -f "$f" ] && [ "$PLASMID_DRY" != 1 ]; then printf -- '-- Tus overrides de Hyprland (Plasmid no pisa este fichero)\n' > "$f"; fi
}

check_nala
check_versions
build_microtrackd
cargo_user_install awww awww
cargo_user_install matugen matugen
fetch_caelestia
setup_greetd
ensure_user_override
run mkdir -p "$HOME/Pictures/Wallpapers"
log "core instalado"
