#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo layout: ./tests/layout.test.sh
# - hyprctl falso en PATH con JSON fijo; los dispatch se registran y no se ejecutan de verdad
# - HOME temporal: ~/.config/plasmid/layouts se crea dentro del directorio de pruebas
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FALLOS=0

ok()   { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; FALLOS=$((FALLOS + 1)); }
check() { # DESCRIPCION ORDEN...
  local desc=$1; shift
  if "$@"; then ok "$desc"; else fail "$desc"; fi
}
contiene() { [[ $1 == *"$2"* ]]; }
rc_es() { # RC_ESPERADO ORDEN...
  local esperado=$1; shift
  "$@" >/dev/null 2>&1
  [ "$?" -eq "$esperado" ]
}

PL="$ROOT/layout/bin/plasmid-layout"
FB="$TMP/fakebin"; mkdir -p "$FB"
LOG="$TMP/dispatch.log"; : > "$LOG"
FIX="$TMP/fix"; mkdir -p "$FIX"
cat > "$FIX/clients.json" <<'JSON'
[
  {"address":"0x1","class":"kitty","at":[0,0],"size":[960,1080],"workspace":{"id":1,"name":"1"},"floating":false,"mapped":true},
  {"address":"0x2","class":"firefox","at":[960,0],"size":[960,540],"workspace":{"id":1,"name":"1"},"floating":true,"mapped":true},
  {"address":"0x3","class":"code","at":[100,100],"size":[500,400],"workspace":{"id":2,"name":"2"},"floating":false,"mapped":true}
]
JSON
echo '{"id":1,"name":"1"}' > "$FIX/active.json"
# hyprctl falso: consultas devuelven JSON fijo; dispatch se registra.
cat > "$FB/hyprctl" <<EOF
#!/usr/bin/env bash
case "\$*" in
  "-j clients") cat "$FIX/clients.json";;
  "-j activeworkspace") cat "$FIX/active.json";;
  dispatch*) echo "hyprctl \$*" >> "$LOG";;
  *) exit 1;;
esac
EOF
chmod +x "$FB/hyprctl"

H="$TMP/home"; mkdir -p "$H"
LAY="$H/.config/plasmid/layouts"
# pl [VAR=valor...] ORDEN...: entorno aislado con el hyprctl falso delante en PATH
pl() { env -i HOME="$H" PATH="$FB:/usr/bin:/bin" PLASMID_LAYOUT_WAIT=1 "$@"; }

echo "== save / list / show"
check "save guarda el workspace activo" pl bash "$PL" save demo
F="$LAY/demo.json"
check "save escribe ~/.config/plasmid/layouts/demo.json" test -f "$F"
check "save genera JSON válido (python3 json.tool)" bash -c "python3 -m json.tool '$F' >/dev/null"
check "save incluye kitty y firefox" bash -c "grep -q '\"class\": \"kitty\"' '$F' && grep -q '\"class\": \"firefox\"' '$F'"
check "save omite ventanas de otro workspace (code)" bash -c "! grep -q '\"class\": \"code\"' '$F'"
check "save conserva floating" grep -q '"floating": true' "$F"
check "list muestra demo" [ "$(pl bash "$PL" list)" = demo ]
check "show devuelve el JSON del layout" contiene "$(pl bash "$PL" show demo)" '"class": "kitty"'
check "nombre inválido en save -> rc 2" rc_es 2 pl bash "$PL" save "../malo"
check "show de layout inexistente -> rc 1" rc_es 1 pl bash "$PL" show no-existe

echo "== export"
check "export genera demo.lua" pl bash "$PL" export demo
LUA="$LAY/demo.lua"
check "export: regla de kitty (teselada, solo workspace)" grep -qF 'api.rule({ match = { class = "kitty" }, workspace = "1 silent" })' "$LUA"
check "export: firefox (flotante) con move y size" grep -qF 'api.rule({ match = { class = "firefox" }, workspace = "1 silent", float = true, move = "960 0", size = "960 540" })' "$LUA"
if command -v luac5.4 >/dev/null 2>&1; then
  check "export: el Lua generado compila (luac5.4 -p)" luac5.4 -p "$LUA"
else
  ok "luac5.4 no instalado: se omite la validación del Lua generado"
fi

echo "== put"
check "put escribe un layout desde JSON" pl bash "$PL" put editado '{"windows":[{"class":"kitty","at":[10,20],"size":[300,200],"workspace":1,"floating":true}]}'
check "put genera JSON válido (python3 json.tool)" bash -c "python3 -m json.tool '$LAY/editado.json' >/dev/null"
check "put con JSON sin 'windows' -> rc 1" rc_es 1 pl bash "$PL" put malo '{"x":1}'

echo "== apply"
mkdir -p "$LAY"
cat > "$LAY/apps.map" <<'MAP'
# class=comando
obsidian=obsidian
MAP
cat > "$LAY/trabajo.json" <<'JSON'
{"name":"trabajo","workspace":1,"windows":[
 {"class":"kitty","at":[0,0],"size":[960,1080],"workspace":1,"floating":false},
 {"class":"firefox","at":[100,200],"size":[800,600],"workspace":1,"floating":true},
 {"class":"obsidian","at":[1000,0],"size":[900,1000],"workspace":1,"floating":true},
 {"class":"foot","at":[0,0],"size":[10,10],"workspace":1,"floating":true}
]}
JSON
SALIDA=$(pl PLASMID_LAYOUT_DRY=1 bash "$PL" apply trabajo 2>&1); RC=$?
check "apply dry: rc 0" [ "$RC" -eq 0 ]
check "apply dry: lanzaría obsidian (no está en el workspace)" contiene "$SALIDA" "[dry-run] hyprctl dispatch exec obsidian"
check "apply dry: avisa de foot (sin comando en apps.map)" contiene "$SALIDA" "sin comando en apps.map para 'foot'"
check "apply dry: movería firefox a 100 200" contiene "$SALIDA" "[dry-run] hyprctl dispatch movewindowpixel exact 100 200,address:0x2"
check "apply dry: redimensionaría firefox a 800x600" contiene "$SALIDA" "[dry-run] hyprctl dispatch resizewindowpixel exact 800 600,address:0x2"
check "apply dry: no ejecuta ningún dispatch" [ ! -s "$LOG" ]
check "apply de layout inexistente -> rc 1" rc_es 1 pl bash "$PL" apply no-existe
check "apply con nombre inválido -> rc 2" rc_es 2 pl bash "$PL" apply "a b"

pl bash "$PL" apply trabajo >/dev/null 2>&1; RC=$?
check "apply real: rc 0" [ "$RC" -eq 0 ]
check "apply real: lanza obsidian" grep -qF "dispatch exec obsidian" "$LOG"
check "apply real: mueve firefox" grep -qF "dispatch movewindowpixel exact 100 200,address:0x2" "$LOG"
check "apply real: no toca kitty (teselada)" bash -c "! grep -q 'address:0x1' '$LOG'"

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
