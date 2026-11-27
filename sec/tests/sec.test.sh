#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo sec. Nunca tocan el HOME real: usan HOME temporal y falsifican
# distrobox, podman, apt-get, sudo y systemctl con scripts en PATH.
set -u

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SEC="$ROOT/sec"
P="$SEC/hooks/precheck.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export PLASMID_TEST_TMP="$TMP"

PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf 'ok     %s\n' "$1"; }
ko() { FAIL=$((FAIL+1)); printf 'FALLO  %s\n' "$1"; }
comprobar() { local nombre=$1; shift; if "$@"; then ok "$nombre"; else ko "$nombre"; fi; }

# rc CMD... -> imprime el código de salida (stdin cerrado, sin TTY)
rc() { "$@" </dev/null >"$TMP/last.log" 2>&1; echo $?; }
# sin_gui CMD... -> ejecuta sin variables gráficas ni de consentimiento
sin_gui() { env -u DISPLAY -u WAYLAND_DISPLAY -u PLASMID_SEC_ACCEPT -u PLASMID_YES -u PLASMID_DRY "$@"; }

# Stubs: distrobox guarda estado (box = contenedor existe); el resto solo registra la llamada.
STUBS="$TMP/stubs"; mkdir -p "$STUBS"
cat > "$STUBS/distrobox" <<'EOS'
#!/usr/bin/env bash
T="$PLASMID_TEST_TMP"
echo "distrobox $*" >> "$T/calls.log"
case $1 in
  list) [ -e "$T/box" ] && echo "abc123 plasmid-kali Up docker.io/kalilinux/kali-rolling" ;;
  create) touch "$T/box" ;;
  rm) rm -f "$T/box" ;;
esac
exit 0
EOS
# Resto de herramientas: solo registran la llamada y salen con 0 (cargo incluido, para no compilar nada).
for c in podman apt-get sudo systemctl cargo rustup; do
  cat > "$STUBS/$c" <<'EOS'
#!/usr/bin/env bash
echo "$(basename "$0") $*" >> "$PLASMID_TEST_TMP/calls.log"
exit 0
EOS
done
chmod +x "$STUBS"/*

# instala_test ARGS... -> ejecuta install.sh con HOME temporal; salida en $TMP/inst.log
instala_test() {
  local h="$TMP/home"
  rm -rf "$h" "$TMP/calls.log" "$TMP/box"; mkdir -p "$h"
  HOME="$h" XDG_CONFIG_HOME="$h/.config" XDG_DATA_HOME="$h/.local/share" \
    PATH="$STUBS:$PATH" timeout 120 bash "$ROOT/install.sh" "$@" </dev/null >"$TMP/inst.log" 2>&1
}

echo "== precheck"
comprobar "precheck con PLASMID_DRY=1 sale 0" [ "$(rc env PLASMID_DRY=1 bash "$P")" = 0 ]
comprobar "precheck sin aceptación, sin TTY ni GUI sale 1" [ "$(rc sin_gui bash "$P")" = 1 ]
comprobar "precheck con PLASMID_SEC_ACCEPT=1 sale 0" [ "$(rc sin_gui env PLASMID_SEC_ACCEPT=1 bash "$P")" = 0 ]

echo "== install.sh"
instala_test add sec --yes --dry-run; rc_dry=$?
comprobar "add sec --yes --dry-run termina bien" [ "$rc_dry" = 0 ]
comprobar "el plan incluye core y sec" grep -q 'plan: core sec' "$TMP/inst.log"
comprobar "dry-run no crea nada en el HOME temporal" [ -z "$(find "$TMP/home" -mindepth 1 2>/dev/null)" ]
comprobar "dry-run no ejecuta distrobox ni podman" [ ! -s "$TMP/calls.log" ]

instala_test add sec --yes; rc_real=$?
comprobar "add sec --yes sin --accept-sec-legal termina bien" [ "$rc_real" = 0 ]
comprobar "sec se omite sin aceptación" grep -q 'módulo sec omitido' "$TMP/inst.log"
comprobar "sec no queda marcado como instalado" sh -c "! grep -qx sec '$TMP/home/.local/share/plasmid/installed' 2>/dev/null"
comprobar "sin aceptación no se llama a distrobox ni podman" sh -c "! grep -qE '^(distrobox|podman) ' '$TMP/calls.log' 2>/dev/null"

instala_test add sec --yes --accept-sec-legal; rc_acc=$?
comprobar "con --accept-sec-legal sec termina bien" [ "$rc_acc" = 0 ]
comprobar "con aceptación se crea plasmid-kali" grep -q 'distrobox create.*--name plasmid-kali' "$TMP/calls.log"
comprobar "con aceptación sec queda instalado" grep -qx sec "$TMP/home/.local/share/plasmid/installed"

instala_test remove sec; rc_rm=$?
comprobar "remove sec termina bien" [ "$rc_rm" = 0 ]
comprobar "remove sec hace distrobox rm solo de plasmid-kali" grep -q 'distrobox rm --force plasmid-kali' "$TMP/calls.log"

echo
echo "Resultado: $PASS correctas, $FAIL fallos"
[ "$FAIL" -eq 0 ]
