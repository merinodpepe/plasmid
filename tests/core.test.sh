#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo core: ./tests/core.test.sh
# - cargo test de microtrackd y demonio real sobre socket Unix (XDG_RUNTIME_DIR temporal)
# - luac5.4 -p sobre todos los .lua de core y visual
# - configuración Lua de Hyprland con un `hl` falso (no hay compositor)
# - plasmid-reduce-motion y plasmid-wallpaper con HOME temporal y awww/matugen falsos
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
DEMONIO_PID=""
cleanup() { [ -n "$DEMONIO_PID" ] && kill "$DEMONIO_PID" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT
FALLOS=0

ok()   { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; FALLOS=$((FALLOS + 1)); }
check() { # DESCRIPCION ORDEN...
  local desc=$1; shift
  if "$@"; then ok "$desc"; else fail "$desc"; fi
}
contiene()    { [[ $1 == *"$2"* ]]; }
no_contiene() { ! contiene "$@"; }
# aislado HOME ORDEN...: ejecuta ORDEN con entorno mínimo; HOME y XDG_* dentro de HOME
aislado() {
  local h=$1; shift
  env -i HOME="$h" XDG_CONFIG_HOME="$h/.config" XDG_STATE_HOME="$h/.local/state" \
      XDG_DATA_HOME="$h/.local/share" PATH=/usr/bin:/bin "$@"
}

MD="$ROOT/core/daemons/microtrackd"
CARGO_DIR="$TMP/cargo"

echo "== microtrackd: cargo test"
check "cargo test (unitarias de state.rs)" bash -c \
  "CARGO_TARGET_DIR='$CARGO_DIR' cargo test --quiet --manifest-path '$MD/Cargo.toml' >'$TMP/cargo-test.log' 2>&1"

echo "== microtrackd: demonio y socket"
check "compilar microtrackd (debug)" bash -c \
  "CARGO_TARGET_DIR='$CARGO_DIR' cargo build --quiet --manifest-path '$MD/Cargo.toml' >'$TMP/cargo-build.log' 2>&1"
BIN="$CARGO_DIR/debug/microtrackd"

RT="$TMP/rt"; H_D="$TMP/home-demonio"
mkdir -p "$RT" "$H_D"
# env ejecuta el binario sin subshell: $! es el PID real del demonio
env -i HOME="$H_D" XDG_RUNTIME_DIR="$RT" XDG_DATA_HOME="$TMP/data" PATH=/usr/bin:/bin "$BIN" >"$TMP/demonio.log" 2>&1 &
DEMONIO_PID=$!

cat > "$TMP/cliente.py" <<'PY'
import json, os, socket, sys, time
sock_path = sys.argv[1]
for _ in range(100):                       # hasta 5 s a que el demonio cree el socket
    if os.path.exists(sock_path):
        break
    time.sleep(0.05)
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(3)
s.connect(sock_path)
f = s.makefile("r", encoding="utf-8")

def linea():
    return f.readline().strip()

def envia(obj):
    s.sendall((json.dumps(obj) + "\n").encode())

errores = 0
def marca(nombre, cond):
    global errores
    print(f"{nombre}={'ok' if cond else 'FALLO'}")
    if not cond:
        errores += 1

inicial = json.loads(linea())
marca("inicial", inicial.get("ev") == "state" and "freeze" in inicial and "battery" in inicial)

envia({"cmd": "ping"})
pong = json.loads(linea())
marca("ping", pong == {"ev": "pong"})

envia({"cmd": "get"})
estado = json.loads(linea())
campos = {"ev", "class", "title", "workspace", "fullscreen", "coverage", "covered",
          "battery", "reduce_motion", "freeze"}
marca("get", estado.get("ev") == "state" and campos <= set(estado.keys()))

envia({"cmd": "no_existe"})
err = json.loads(linea())
marca("comando_desconocido", err.get("ev") == "error")

envia({"cmd": "usage", "day": "2000-01-01"})
uso = json.loads(linea())
marca("usage", uso.get("ev") == "usage" and uso.get("total") == 0)

s.close()
sys.exit(1 if errores else 0)
PY
SAL=$(python3 -I "$TMP/cliente.py" "$RT/plasmid/microtrackd.sock" 2>&1); RC=$?
check "cliente python conecta y recibe respuestas" [ "$RC" -eq 0 ]
check "línea JSON inicial al conectar (ev=state)" contiene "$SAL" "inicial=ok"
check "{\"cmd\":\"ping\"} responde pong" contiene "$SAL" "ping=ok"
check "{\"cmd\":\"get\"} devuelve el estado completo" contiene "$SAL" "get=ok"
check "comando desconocido responde error" contiene "$SAL" "comando_desconocido=ok"
check "usage 2000-01-01 responde ev=usage con total 0 (SQLite en XDG_DATA_HOME)" contiene "$SAL" "usage=ok"
[ "$RC" -ne 0 ] && printf '%s\n' "$SAL" | sed 's/^/        /'
check "el demonio sigue vivo tras las peticiones" kill -0 "$DEMONIO_PID"

echo "== paquetes del núcleo"
check "core/packages.txt pide nala (opcional: nala?)" grep -qx 'nala?' "$ROOT/core/packages.txt"

echo "== Lua: sintaxis (luac5.4 -p)"
N_LUA=$(find "$ROOT/core" "$ROOT/visual" -name '*.lua' | wc -l)
check "hay ficheros .lua que comprobar ($N_LUA)" [ "$N_LUA" -gt 0 ]
LUA_MAL=0
while IFS= read -r -d '' f; do
  if ! luac5.4 -p "$f" 2>"$TMP/luac.err"; then
    printf '        %s: %s\n' "${f#"$ROOT"/}" "$(head -n1 "$TMP/luac.err")"
    LUA_MAL=$((LUA_MAL + 1))
  fi
done < <(find "$ROOT/core" "$ROOT/visual" -name '*.lua' -print0)
check "luac5.4 -p sin errores en todos los .lua de core y visual" [ "$LUA_MAL" -eq 0 ]

echo "== Lua: Hyprland con hl falso"
H_L="$TMP/home-lua"
mkdir -p "$H_L/.config/hypr/plasmid"
cp "$ROOT/core/dotfiles/hypr/hyprland.lua" "$H_L/.config/hypr/"
cp "$ROOT/core/dotfiles/hypr/plasmid/"*.lua "$H_L/.config/hypr/plasmid/"
cp "$ROOT/visual/dotfiles/hypr/plasmid/visual.lua" "$H_L/.config/hypr/plasmid/"

# hl falso: cada índice y cada llamada devuelven otro proxy; las llamadas se registran.
cat > "$TMP/driver.lua" <<'LUA'
local out = {}
local function proxy(path)
  return setmetatable({}, {
    __index = function(_, k) return proxy(path .. "." .. tostring(k)) end,
    __call = function(_, ...)
      local a = select(1, ...)
      out[#out + 1] = path .. (type(a) == "string" and (" " .. a) or "")
      return proxy(path .. "()")
    end,
  })
end
hl = proxy("hl")
local ok, err = pcall(dofile, arg[1] .. "/hyprland.lua")
for _, l in ipairs(out) do print("LLAMADA " .. l) end
print("RESULTADO " .. tostring(ok) .. " " .. tostring(err))
LUA
SAL_LUA=$(aislado "$H_L" lua5.4 "$TMP/driver.lua" "$H_L/.config/hypr" 2>&1); RC_LUA=$?
check "hyprland.lua se ejecuta con hl falso (rc 0)" [ "$RC_LUA" -eq 0 ]
check "hl.bind de core cargado (SUPER + Return)" contiene "$SAL_LUA" "LLAMADA hl.bind SUPER + Return"
check "hl.bind de visual cargado (SUPER + P)" contiene "$SAL_LUA" "LLAMADA hl.bind SUPER + P"
check "hl.bind de visual cargado (SUPER + SHIFT + O)" contiene "$SAL_LUA" "LLAMADA hl.bind SUPER + SHIFT + O"
check "no se escribe lua-errors.log" [ ! -e "$H_L/.local/state/plasmid/lua-errors.log" ]

# Control negativo: un submódulo roto SÍ debe dejar rastro en lua-errors.log (valida el test anterior).
H_N="$TMP/home-lua-roto"
mkdir -p "$H_N/.config/hypr/plasmid"
cp -r "$H_L/.config/hypr/." "$H_N/.config/hypr/"
printf 'error("fallo deliberado")\n' >> "$H_N/.config/hypr/plasmid/visual.lua"
aislado "$H_N" lua5.4 "$TMP/driver.lua" "$H_N/.config/hypr" >/dev/null 2>&1
check "control: un módulo roto sí genera lua-errors.log" grep -q "fallo deliberado" "$H_N/.local/state/plasmid/lua-errors.log"

echo "== plasmid-reduce-motion"
RM="$ROOT/core/bin/plasmid-reduce-motion"
H_RM="$TMP/home-rm"; mkdir -p "$H_RM"
rm_() { aislado "$H_RM" bash "$RM" "$@"; }
check "status inicial -> 0" [ "$(rm_ status)" = 0 ]
check "on -> REDUCE_MOTION=1" contiene "$(rm_ on)" "REDUCE_MOTION=1"
check "status tras on -> 1" [ "$(rm_ status)" = 1 ]
rm_ on >/dev/null
check "on repetido no duplica la clave" [ "$(grep -c '^REDUCE_MOTION=' "$H_RM/.config/plasmid/config.env")" -eq 1 ]
check "off -> REDUCE_MOTION=0" contiene "$(rm_ off)" "REDUCE_MOTION=0"
check "toggle desde 0 -> 1" [ "$(rm_ toggle | tail -n1)" = "REDUCE_MOTION=1" ]
check "toggle desde 1 -> 0" [ "$(rm_ toggle | tail -n1)" = "REDUCE_MOTION=0" ]
rm_ bogus >/dev/null 2>&1; RC=$?
check "argumento inválido -> rc 2" [ "$RC" -eq 2 ]

echo "== plasmid-wallpaper (awww y matugen falsos)"
WP="$ROOT/core/bin/plasmid-wallpaper"
H_WP="$TMP/home-wp"; FB="$TMP/fakebin"; LOG="$TMP/llamadas.log"
mkdir -p "$H_WP/Pictures/Wallpapers" "$FB"
# shellcheck disable=SC2016  # el $LOG_LLAMADAS se expande al ejecutar el falso, no aquí
for orden in awww matugen; do
  printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG_LLAMADAS"\n' "$orden" > "$FB/$orden"
  chmod +x "$FB/$orden"
done
wp() {
  env -i HOME="$H_WP" XDG_CONFIG_HOME="$H_WP/.config" XDG_STATE_HOME="$H_WP/.local/state" \
      PLASMID_WALLPAPERS="$H_WP/Pictures/Wallpapers" LOG_LLAMADAS="$LOG" \
      PATH="$FB:/usr/bin:/bin" bash "$WP" "$@"
}
IMG="$H_WP/Pictures/Wallpapers/a.png"; : > "$IMG"

wp set "$IMG"; RC=$?
check "set FICHERO -> rc 0" [ "$RC" -eq 0 ]
check "set llama a awww con fade" grep -qF "awww img --transition-type fade --transition-duration 1 $IMG" "$LOG"
check "set llama a matugen image" grep -qF "matugen image $IMG" "$LOG"
check "set guarda la última imagen en el estado" grep -qxF "$IMG" "$H_WP/.local/state/plasmid/wallpaper"

: > "$LOG"; wp set "$H_WP/no-existe.png" 2>/dev/null; RC=$?
check "set con fichero inexistente -> rc 2" [ "$RC" -eq 2 ]
check "set inexistente no llama a awww" [ ! -s "$LOG" ]

mkdir -p "$H_WP/.config/plasmid"
printf 'POWER_SAVE=1\n' > "$H_WP/.config/plasmid/config.env"
: > "$LOG"; wp set "$IMG"
check "modo ahorro: awww sin transiciones" grep -qF "awww img --transition-type none $IMG" "$LOG"

: > "$LOG"; wp restore
check "restore reaplica la última imagen" grep -qF "awww img --transition-type none $IMG" "$LOG"

cp "$IMG" "$H_WP/Pictures/Wallpapers/b.jpg"; cp "$IMG" "$H_WP/Pictures/Wallpapers/c.webp"
: > "$LOG"; wp next
check "next elige una imagen del directorio" grep -Eq "awww img .*(a|b|c)\.(png|jpg|webp)" "$LOG"

H_VACIO="$TMP/home-vacio"; mkdir -p "$H_VACIO/Pictures/Wallpapers" "$H_VACIO/.config/plasmid"
env -i HOME="$H_VACIO" XDG_CONFIG_HOME="$H_VACIO/.config" PLASMID_WALLPAPERS="$H_VACIO/Pictures/Wallpapers" \
    LOG_LLAMADAS="$LOG" PATH="$FB:/usr/bin:/bin" bash "$WP" next >/dev/null 2>&1; RC=$?
check "next sin imágenes -> rc 1" [ "$RC" -eq 1 ]

echo "== plasmid-tablet (fixtures: sin tableta, una Wacom, varias pantallas)"
PT="$ROOT/core/bin/plasmid-tablet"
TB="$TMP/tablet"; mkdir -p "$TB/home"
: > "$TB/proc-vacio"; : > "$TB/libwacom-vacio"
echo '{"tablets":[]}' > "$TB/dev-vacio.json"
echo '[{"name":"DP-1"}]' > "$TB/mon-una.json"
printf 'N: Name="Wacom Intuos BT S Pen"\n' > "$TB/proc-wacom"
echo '[{"name":"eDP-1"}]' > "$TB/mon-edp.json"
echo '{"tablets":[{"name":"Wacom One"}]}' > "$TB/dev-una.json"
echo '[{"name":"DP-1"},{"name":"HDMI-A-1"}]' > "$TB/mon-dos.json"
PROC=""; DEV=""; MON=""; DRY=0
# pt ORDEN...: usa los fixtures PROC, DEV y MON; DRY=1 activa PLASMID_DRY. Sin hyprctl (NOLIVE).
pt() {
  env -i HOME="$TB/home" PATH=/usr/bin:/bin PLASMID_DRY="$DRY" PLASMID_TABLET_NOLIVE=1 \
      PLASMID_TABLET_CONF="$TB/tablet.env" PLASMID_TABLET_PROC="$PROC" \
      PLASMID_TABLET_LIBWACOM="$TB/libwacom-vacio" PLASMID_TABLET_DEVICES_JSON="$DEV" \
      PLASMID_TABLET_MONITORS_JSON="$MON" bash "$PT" "$@"
}

PROC="$TB/proc-vacio"; DEV="$TB/dev-vacio.json"; MON="$TB/mon-una.json"
S=$(pt status)
check "sin tableta: status la indica" contiene "$S" "ninguna detectada"
pt map DP-1 >/dev/null 2>&1; RC=$?
check "sin tableta: map falla con rc 1" [ "$RC" -eq 1 ]
check "sin tableta: no escribe tablet.env" [ ! -e "$TB/tablet.env" ]

PROC="$TB/proc-wacom"; DEV="$TB/dev-vacio.json"; MON="$TB/mon-edp.json"
S=$(pt status)
check "una Wacom: status la lista" contiene "$S" "Wacom Intuos BT S Pen"
check "una Wacom: status lista la pantalla" contiene "$S" "eDP-1"
pt map >/dev/null 2>&1; RC=$?
check "map sin argumento con una pantalla -> rc 0" [ "$RC" -eq 0 ]
check "map guarda TABLET_OUTPUT=eDP-1" grep -qx 'TABLET_OUTPUT=eDP-1' "$TB/tablet.env"
check "map guarda el nombre de la tableta" grep -q '^TABLET_NAME=Wacom Intuos' "$TB/tablet.env"
pt rotate 90 >/dev/null 2>&1
check "rotate 90 guarda TABLET_TRANSFORM=1" grep -qx 'TABLET_TRANSFORM=1' "$TB/tablet.env"
pt rotate 45 >/dev/null 2>&1; RC=$?
check "rotate 45 -> rc 2" [ "$RC" -eq 2 ]
pt area 1920 1080 0 0 >/dev/null 2>&1
check "area guarda TABLET_REGION_SIZE=1920x1080" grep -qx 'TABLET_REGION_SIZE=1920x1080' "$TB/tablet.env"
check "area guarda TABLET_REGION_POS=0,0" grep -qx 'TABLET_REGION_POS=0,0' "$TB/tablet.env"
pt area full >/dev/null 2>&1
check "area full quita la región" [ "$(grep -c '^TABLET_REGION_' "$TB/tablet.env")" -eq 0 ]
pt area 0 0 0 0 >/dev/null 2>&1; RC=$?
check "area con tamaño cero -> rc 2" [ "$RC" -eq 2 ]
pt pressure soft >/dev/null 2>&1
check "pressure soft guarda TABLET_PRESSURE" grep -qx 'TABLET_PRESSURE=soft' "$TB/tablet.env"
pt pressure bogus >/dev/null 2>&1; RC=$?
check "pressure inválida -> rc 2" [ "$RC" -eq 2 ]
DRY=1 pt rotate 180 > "$TB/dry.out" 2>&1
check "DRY: rotate solo imprime [dry-run]" grep -q '\[dry-run\]' "$TB/dry.out"
check "DRY: no cambia la preferencia" grep -qx 'TABLET_TRANSFORM=1' "$TB/tablet.env"
DRY=0

PROC="$TB/proc-wacom"; DEV="$TB/dev-una.json"; MON="$TB/mon-dos.json"; rm -f "$TB/tablet.env"
S=$(pt status)
check "varias pantallas: status lista ambas" contiene "$S" "DP-1 HDMI-A-1"
check "tableta de hyprctl (Wacom One) se detecta" contiene "$S" "Wacom One"
pt map >/dev/null 2>&1; RC=$?
check "varias pantallas: map sin monitor -> rc 2" [ "$RC" -eq 2 ]
pt map BOGUS >/dev/null 2>&1; RC=$?
check "monitor desconocido -> rc 2" [ "$RC" -eq 2 ]
pt map HDMI-A-1 >/dev/null 2>&1
check "map HDMI-A-1 guarda TABLET_OUTPUT" grep -qx 'TABLET_OUTPUT=HDMI-A-1' "$TB/tablet.env"

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
