#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo desk: ./desk/tests/desk.test.sh
# - binarios falsos en PATH (easyeffects, nmcli, bluetoothctl, hyprctl, brightnessctl, socat, curl,
#   awww, matugen): registran cada llamada en $LOG_LLAMADAS y devuelven salidas fijas
# - HOME y XDG_* temporales; nada toca el sistema real
# - QML: qmldir, Module.qml, paneles de plasmid-panel, binarios invocados; qmllint de PySide6 si existe
# - Lua: desk.lua y core/hyprland.lua con luac/lua si existen
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FALLOS=0

ok()    { printf '  ok    %s\n' "$1"; }
fail()  { printf '  FAIL  %s\n' "$1"; FALLOS=$((FALLOS + 1)); }
omite() { printf '  ok    %s (omitido: %s)\n' "$1" "$2"; }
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
jqs() { jq -e "$1" <<<"$2" >/dev/null 2>&1; }   # jqs FILTRO TEXTO
jqf() { jq -e "$1" "$2" >/dev/null 2>&1; }      # jqf FILTRO FICHERO
llamado() { grep -qF -- "$1" "$LOG"; }          # llamado TEXTO: algún falso lo registró

# shellcheck source=../../lib/common.sh
source "$ROOT/lib/common.sh"   # toml_get / toml_list / have: el mismo parser que usa install.sh

DESK="$ROOT/desk"; BIN="$DESK/bin"; QML="$DESK/qml"
FB="$TMP/fakebin"; FIX="$TMP/fix"; LOG="$TMP/llamadas.log"
mkdir -p "$FB" "$FIX"; : > "$LOG"
H="$TMP/home"; RT="$TMP/rt-vacio"; mkdir -p "$H"

# falso NOMBRE < cuerpo: instala un binario falso en $FB
falso() { cat > "$FB/$1"; chmod +x "$FB/$1"; }

# dx [VAR=valor...] ORDEN...: entorno aislado (HOME=$H), falsos delante en PATH
dx() {
  env -i HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
    XDG_DATA_HOME="$H/.local/share" XDG_CACHE_HOME="$H/.cache" XDG_RUNTIME_DIR="$RT" \
    LOG_LLAMADAS="$LOG" FIXTURES="$FIX" PATH="$FB:/usr/bin:/bin" "$@"
}

# mk_socket RUTA: socket Unix real (para que plasmid-screentime lo vea como -S)
mk_socket() {
  mkdir -p "$(dirname "$1")"
  python3 -I -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.close()' "$1"
}

# ── fixtures ──────────────────────────────────────────────────────────────
cat > "$FIX/monitors.json" <<'JSON'
[{"name":"eDP-1","focused":true,"width":1920,"height":1080,"refreshRate":59.998,"scale":1,"availableModes":["1920x1080@60.00Hz","1280x720@60.00Hz"]},
 {"name":"HDMI-A-1","focused":false,"width":2560,"height":1440,"refreshRate":60,"scale":1,"availableModes":["2560x1440@60.00Hz"]}]
JSON
cat > "$FIX/lrclib.json" <<'JSON'
{"id":1,"trackName":"Hola","artistName":"Tester","syncedLyrics":"[00:12.50] hola mundo\n[00:15.00] adiós","plainLyrics":"hola mundo\nadiós"}
JSON
cat > "$FIX/plano.json" <<'JSON'
{"id":2,"trackName":"Plano","syncedLyrics":null,"plainLyrics":"solo texto"}
JSON

# ── binarios falsos ───────────────────────────────────────────────────────
falso easyeffects <<'EOF'
#!/usr/bin/env bash
echo "easyeffects $*" >> "$LOG_LLAMADAS"
EOF

falso nmcli <<'EOF'
#!/usr/bin/env bash
echo "nmcli $*" >> "$LOG_LLAMADAS"
case "$*" in
  "-t -f WIFI g") echo enabled;;
  "-t -f ACTIVE,SSID,SIGNAL dev wifi") printf 'no:Vecino:40\nyes:Casa:80\n';;
  "-t -f SSID,SIGNAL,SECURITY,ACTIVE dev wifi list"*) printf 'Casa:80:WPA2:yes\nCasa:70:WPA2:no\nBar:55::no\nVecino:40:WPA1 WPA2:no\n';;
  "dev wifi connect"*|"radio wifi"*) ;;
  *) exit 1;;
esac
EOF

falso bluetoothctl <<'EOF'
#!/usr/bin/env bash
echo "bluetoothctl $*" >> "$LOG_LLAMADAS"
case "$1" in
  show)
    if [ "${BT_SIN_CONTROLADORA:-0}" = 1 ]; then echo "No default controller available"; exit 1; fi
    printf 'Controller AA:BB:CC:DD:EE:FF (public)\n\tPowered: yes\n';;
  devices) printf 'Device 11:22:33:44:55:66 Auriculares\nDevice 66:55:44:33:22:11 Raton\n';;
  info) if [ "$2" = 11:22:33:44:55:66 ]; then printf '\tConnected: yes\n'; else printf '\tConnected: no\n'; fi;;
  connect|disconnect|power) ;;
  *) exit 1;;
esac
EOF

falso hyprctl <<'EOF'
#!/usr/bin/env bash
echo "hyprctl $*" >> "$LOG_LLAMADAS"
case "$*" in
  "-j monitors") cat "$FIXTURES/monitors.json";;
  "keyword monitor"*) ;;
  *) exit 1;;
esac
EOF

# el brillo se recuerda en $FIXTURES/brillo para que `brightness` devuelva lo fijado
falso brightnessctl <<'EOF'
#!/usr/bin/env bash
echo "brightnessctl $*" >> "$LOG_LLAMADAS"
case "$1" in
  -q) echo "${3%\%}" > "$FIXTURES/brillo";;
  -m) printf 'intel_backlight,backlight,480,%s%%,1200\n' "$(cat "$FIXTURES/brillo" 2>/dev/null || echo 40)";;
esac
EOF

# socat -t1 - UNIX-CONNECT:RUTA: responde según el cmd de la petición (JSON por stdin)
falso socat <<'EOF'
#!/usr/bin/env bash
peticion=$(cat)
echo "socat $* $peticion" >> "$LOG_LLAMADAS"
[ "${SOCAT_FALLA:-0}" = 1 ] && exit 1
case "$peticion" in
  *'"cmd":"usage_range"'*) printf '{"ev":"usage_range","from":"2026-11-22","to":"2026-11-28","days":[{"day":"2026-11-28","secs":3600}],"cells":[]}\n';;
  *'"cmd":"usage"'*)
    dia=$(jq -r .day <<<"$peticion")
    printf '{"ev":"usage","day":"%s","total":120,"apps":[{"app":"kitty","secs":120}],"hours":[0,0,0,0,0,0,0,0,0,120,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}\n' "$dia";;
  *'"cmd":"input_stats"'*) printf '{"ev":"input_stats","range":"week","enabled":true,"status":"on","ppm":40,"wpm":8,"wpm_peak":31,"keys":900,"clicks":50,"scroll":120,"mouse_px":5000,"hours":[],"days":[]}\n';;
  *'"cmd":"heatmap"'*) printf '{"ev":"heatmap","kind":"mouse","range":"today","gx":48,"gy":27,"max":3,"cells":[[1,2,3]]}\n';;
  *'"cmd":"purge"'*) printf '{"ev":"purged"}\n';;
  *) printf '{"ev":"error","msg":"cmd desconocido"}\n';;
esac
EOF

# curl: devuelve el JSON de LRCLIB de $LRC_JSON (por defecto lrclib.json); CURL_FALLA=1 simula error de red
falso curl <<'EOF'
#!/usr/bin/env bash
echo "curl $*" >> "$LOG_LLAMADAS"
[ "${CURL_FALLA:-0}" = 1 ] && exit 22
cat "${LRC_JSON:-$FIXTURES/lrclib.json}"
EOF

for orden in awww matugen; do
  printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG_LLAMADAS"\n' "$orden" | falso "$orden"
done

# ── módulo: module.toml e instalador ──────────────────────────────────────
echo "== módulo desk: module.toml e instalador"
MT="$DESK/module.toml"
check "module.toml: name coincide con el directorio" [ "$(toml_get "$MT" name)" = desk ]
check "module.toml: description no vacía" [ -n "$(toml_get "$MT" description)" ]
check "module.toml: requires = [core]" [ "$(toml_list "$MT" requires)" = core ]
check "module.toml: default es true o false" grep -Eq '^default[[:space:]]*=[[:space:]]*(true|false)[[:space:]]*$' "$MT"

PCI="$TMP/pci.txt"; printf '%s\n' "00:02.0 VGA compatible controller: Intel Corporation UHD Graphics 620 (rev 07)" > "$PCI"
mkdir -p "$TMP/home-install"
plan() { # plan PERFIL: salida del dry-run del instalador con hardware falso
  env -i HOME="$TMP/home-install" XDG_CONFIG_HOME="$TMP/home-install/.config" \
    XDG_DATA_HOME="$TMP/home-install/.local/share" XDG_STATE_HOME="$TMP/home-install/.local/state" \
    PATH=/usr/bin:/bin PLASMID_FAKE_RAM_MB=16384 PLASMID_FAKE_DISK_MB=50000 PLASMID_FAKE_BATTERY=0 \
    PLASMID_FAKE_LSPCI="$PCI" bash "$ROOT/install.sh" install --profile "$1" --dry-run --yes 2>&1
}
PLAN_E=$(plan estudiante)
PLAN_C=$(plan completo)
check "perfil estudiante instala desk (plan: core desk bio)" contiene "$PLAN_E" "plan: core desk bio brand  (dry-run)"
check "perfil completo instala desk (plan: core desk bio visual)" contiene "$PLAN_C" "plan: core desk bio visual brand  (dry-run)"

# ── scripts: sintaxis, permisos, shellcheck ───────────────────────────────
echo "== desk/bin: sintaxis y permisos"
for f in "$BIN"/*; do
  check "bash -n $(basename "$f")" bash -n "$f"
  check "$(basename "$f") es ejecutable" [ -x "$f" ]
done
if have shellcheck; then
  check "shellcheck desk/bin/* sin avisos" shellcheck "$BIN"/*
else
  omite "shellcheck desk/bin/*" "shellcheck no instalado"
fi

# ── plasmid-eq ────────────────────────────────────────────────────────────
echo "== plasmid-eq (EasyEffects falso)"
EQ="$BIN/plasmid-eq"
H="$TMP/home-eq"; mkdir -p "$H"
OUTEQ="$H/.local/share/easyeffects/output/plasmid-eq.json"
check "presets: 8 nombres e incluye pop" jqs 'length==8 and contains(["pop"])' "$(dx bash "$EQ" presets)"
check "get sin estado: 10 bandas a 0" [ "$(dx bash "$EQ" get)" = '[0,0,0,0,0,0,0,0,0,0]' ]
check "preset pop: rc 0" rc_es 0 dx bash "$EQ" preset pop
check "preset pop: get devuelve sus 10 ganancias" [ "$(dx bash "$EQ" get)" = '[-1,1,3,4,2,0,-1,-1,1,2]' ]
check "preset pop: el preset de EasyEffects es JSON válido (jq)" jqf '.' "$OUTEQ"
check "preset pop: 10 bandas en left y en right" jqf '.output["equalizer#0"] | (.left|length)==10 and (.right|length)==10' "$OUTEQ"
check "preset pop: band0 31 Hz/-1 dB y band9 16 kHz/2 dB" \
  jqf '.output["equalizer#0"].left | .band0.frequency==31 and .band0.gain==-1 and .band9.frequency==16000 and .band9.gain==2' "$OUTEQ"
check "preset pop: carga el preset con easyeffects -l plasmid-eq" llamado "easyeffects -l plasmid-eq"
check "set con 10 valores: rc 0" rc_es 0 dx bash "$EQ" set 0 0 0 0 0 0 0 0 0 5
check "set con 10 valores: get lo refleja" [ "$(dx bash "$EQ" get)" = '[0,0,0,0,0,0,0,0,0,5]' ]
check "set con 9 valores -> rc 2" rc_es 2 dx bash "$EQ" set 0 0 0 0 0 0 0 0 0
check "preset desconocido -> rc 2" rc_es 2 dx bash "$EQ" preset nope
check "comando desconocido -> rc 2" rc_es 2 dx bash "$EQ" nope
dx bash "$EQ" off
check "off: easyeffects -b 2" llamado "easyeffects -b 2"

# ── plasmid-net ───────────────────────────────────────────────────────────
echo "== plasmid-net (nmcli y bluetoothctl falsos)"
NET="$BIN/plasmid-net"
H="$TMP/home-net"; mkdir -p "$H"
ST=$(dx bash "$NET" status)
check "status: Wi-Fi on, SSID activa, señal y Bluetooth on" jqs '.wifi_on==true and .ssid=="Casa" and .signal==80 and .bt_on==true' "$ST"
SIN=$(dx BT_SIN_CONTROLADORA=1 bash "$NET" status); RC=$?
check "status sin controladora Bluetooth: rc 0" [ "$RC" -eq 0 ]
check "status sin controladora Bluetooth: bt_on false" jqs '.bt_on==false and .ssid=="Casa"' "$SIN"
SCAN=$(dx bash "$NET" wifi-scan)
check "wifi-scan: sin duplicados, ordenado por señal, con seguridad y activa" \
  jqs 'length==3 and .[0].ssid=="Casa" and .[0].active==true and .[0].secure==true and .[1].secure==false and .[2].ssid=="Vecino" and .[2].secure==true' "$SCAN"
check "wifi-connect: {\"ok\":true}" [ "$(dx bash "$NET" wifi-connect Casa)" = '{"ok":true}' ]
BTL=$(dx bash "$NET" bt-list)
check "bt-list: dispositivos con su estado de conexión" \
  jqs 'length==2 and .[0].name=="Auriculares" and .[0].connected==true and .[1].connected==false' "$BTL"
check "bt-connect: {\"ok\":true}" [ "$(dx bash "$NET" bt-connect 11:22:33:44:55:66)" = '{"ok":true}' ]
dx bash "$NET" wifi-toggle
check "wifi-toggle con Wi-Fi activo apaga la radio" llamado "radio wifi off"
check "comando desconocido -> rc 2" rc_es 2 dx bash "$NET" nope

# ── plasmid-display ───────────────────────────────────────────────────────
echo "== plasmid-display (hyprctl y brightnessctl falsos)"
DSP="$BIN/plasmid-display"
H="$TMP/home-disp"; mkdir -p "$H"
check "list: monitor enfocado con modo actual y modos" \
  jqs '.name=="eDP-1" and .current=="1920x1080@60Hz" and (.modes|length)==2' "$(dx bash "$DSP" list)"
check "set 1280x720@60.00Hz: rc 0" rc_es 0 dx bash "$DSP" set 1280x720@60.00Hz
check "set: hyprctl keyword monitor con el modo pedido" llamado "keyword monitor eDP-1,1280x720@60.00Hz,auto,auto"
dx bash "$DSP" brightness 60% >/dev/null
check "brightness: lo fijado se lee de vuelta (60)" [ "$(dx bash "$DSP" brightness)" = 60 ]
check "brightness 60%: brightnessctl -q set 60%" llamado "brightnessctl -q set 60%"
check "modo desconocido -> rc 2" rc_es 2 dx bash "$DSP" nope

# ── plasmid-screentime ────────────────────────────────────────────────────
echo "== plasmid-screentime (socket real vacío + socat falso)"
ST_BIN="$BIN/plasmid-screentime"
H="$TMP/home-st"; mkdir -p "$H"
RTS="$TMP/rt-ok"; mk_socket "$RTS/plasmid/microtrackd.sock"
check "socket de prueba creado (tipo socket)" [ -S "$RTS/plasmid/microtrackd.sock" ]
DAY=$(dx XDG_RUNTIME_DIR="$RTS" bash "$ST_BIN" day 2026-11-28)
check "day: respuesta usage con el día pedido" jqs '.ev=="usage" and .day=="2026-11-28" and .total==120 and .apps[0].app=="kitty"' "$DAY"
check "day: envía {\"cmd\":\"usage\"} al socket" llamado '"cmd":"usage","day":"2026-11-28"'
RANGO=$(dx XDG_RUNTIME_DIR="$RTS" bash "$ST_BIN" range 2026-11-22 2026-11-28)
check "range: respuesta usage_range con días" jqs '.ev=="usage_range" and (.days|length)==1' "$RANGO"
check "range: envía from y to" llamado '"from":"2026-11-22","to":"2026-11-28"'
dx XDG_RUNTIME_DIR="$RTS" bash "$ST_BIN" week >/dev/null
check "week: pide usage_range hasta hoy" llamado "\"to\":\"$(date +%F)\""
OUT=$(dx SOCAT_FALLA=1 XDG_RUNTIME_DIR="$RTS" bash "$ST_BIN" day 2026-11-28); RC=$?
check "socket huérfano (socat falla): rc 0" [ "$RC" -eq 0 ]
check "socket huérfano (socat falla): JSON de error" jqs '.ev=="error"' "$OUT"
OUT=$(dx XDG_RUNTIME_DIR="$TMP/rt-vacio" bash "$ST_BIN" day); RC=$?
check "sin microtrackd: rc 0" [ "$RC" -eq 0 ]
check "sin microtrackd: JSON de error" jqs '.ev=="error"' "$OUT"
check "argumento desconocido -> rc 2" rc_es 2 dx XDG_RUNTIME_DIR="$RTS" bash "$ST_BIN" nope

# ── plasmid-input ─────────────────────────────────────────────────────────
echo "== plasmid-input (socat falso y fixtures)"
IN_BIN="$BIN/plasmid-input"
H="$TMP/home-in"; mkdir -p "$H"
OUT=$(dx XDG_RUNTIME_DIR="$RTS" bash "$IN_BIN" stats week)
check "stats week: respuesta input_stats" jqs '.ev=="input_stats" and .wpm_peak==31' "$OUT"
check "stats week: envía cmd input_stats con range week" llamado '"cmd":"input_stats","range":"week"'
OUT=$(dx XDG_RUNTIME_DIR="$RTS" bash "$IN_BIN" heatmap keys today)
check "heatmap: respuesta heatmap" jqs '.ev=="heatmap"' "$OUT"
check "heatmap: envía kind y range" llamado '"cmd":"heatmap","kind":"keys","range":"today"'
OUT=$(dx XDG_RUNTIME_DIR="$RTS" bash "$IN_BIN" purge)
check "purge: respuesta purged" jqs '.ev=="purged"' "$OUT"
OUT=$(dx XDG_RUNTIME_DIR="$TMP/rt-vacio" bash "$IN_BIN" stats); RC=$?
check "sin microtrackd: rc 0" [ "$RC" -eq 0 ]
check "sin microtrackd: JSON de error" jqs '.ev=="error"' "$OUT"
OUT=$(dx SOCAT_FALLA=1 XDG_RUNTIME_DIR="$RTS" bash "$IN_BIN" stats)
check "socket huérfano: JSON de error" jqs '.ev=="error"' "$OUT"
mkdir -p "$TMP/in-fix"
echo '{"ev":"input_stats","ppm":7,"wpm":1}' > "$TMP/in-fix/stats-today.json"
echo '{"ev":"heatmap","kind":"mouse","cells":[]}' > "$TMP/in-fix/heatmap-mouse-week.json"
OUT=$(dx PLASMID_INPUT_FIXTURES="$TMP/in-fix" bash "$IN_BIN" stats)
check "fixtures: stats today sin socket" jqs '.ppm==7' "$OUT"
OUT=$(dx PLASMID_INPUT_FIXTURES="$TMP/in-fix" bash "$IN_BIN" heatmap mouse week)
check "fixtures: heatmap mouse week sin socket" jqs '.kind=="mouse"' "$OUT"
check "rango inválido -> rc 2" rc_es 2 dx XDG_RUNTIME_DIR="$RTS" bash "$IN_BIN" stats ayer
check "tipo de mapa inválido -> rc 2" rc_es 2 dx XDG_RUNTIME_DIR="$RTS" bash "$IN_BIN" heatmap teclas
privacidad_ok() { # test de esquema presente y opciones de privacidad documentadas
  grep -q 'schema_has_no_keycodes_or_text' "$ROOT/core/daemons/microtrackd/src/input.rs" \
    && grep -q 'METRICS=off' "$DESK/docs/desk.md" && grep -q 'purge' "$DESK/docs/desk.md"
}
check "privacidad: test de esquema en input.rs y METRICS=off/purge documentados" privacidad_ok

# ── plasmid-sysstat ───────────────────────────────────────────────────────
echo "== plasmid-sysstat (/proc real)"
CW="$TMP/cwd"; mkdir -p "$CW"
SS=$(cd "$CW" && dx bash "$BIN/plasmid-sysstat"); RC=$?
check "sysstat: rc 0" [ "$RC" -eq 0 ]
check "sysstat: JSON con cpu, ram, disk y temp numéricos" \
  jqs '(.cpu|type)=="number" and (.ram|type)=="number" and (.disk|type)=="number" and (.temp|type)=="number"' "$SS"
check "sysstat: ram entre 1 y 100 (awk sin escribir a fichero)" jqs '.ram>0 and .ram<=100' "$SS"
check "sysstat no deja ficheros en el directorio de trabajo" [ -z "$(ls -A "$CW")" ]

# ── plasmid-lyrics ────────────────────────────────────────────────────────
echo "== plasmid-lyrics (curl falso con LRCLIB)"
LY="$BIN/plasmid-lyrics"
H="$TMP/home-ly"; mkdir -p "$H"
LYR=$(dx bash "$LY" Tester Hola 200)
check "letras sincronizadas: synced=true" jqs '.synced==true' "$LYR"
check "letras: t=12.5 'hola mundo' y t=15 'adiós'" \
  jqs '.lines[0].t==12.5 and .lines[0].text=="hola mundo" and .lines[1].t==15 and .lines[1].text=="adiós"' "$LYR"
check "letras: consulta LRCLIB con artista" llamado "artist_name=Tester"
check "letras: consulta LRCLIB con la duración" llamado "duration=200"
LYR2=$(dx CURL_FALLA=1 bash "$LY" Tester Hola 200)
check "letras: segunda petición sale de la caché local" [ "$LYR2" = "$LYR" ]
PLN=$(dx LRC_JSON="$FIX/plano.json" bash "$LY" Tester Plano)
check "sin letras sincronizadas: synced=false con el texto plano" jqs '.synced==false and .plain=="solo texto"' "$PLN"
NOC=$(dx CURL_FALLA=1 bash "$LY" Otro Tema); RC=$?
check "sin red y sin caché: rc 0" [ "$RC" -eq 0 ]
check "sin red y sin caché: synced=false y plain vacío" jqs '.synced==false and .plain==""' "$NOC"

# ── plasmid-wallpaper: scheme y list (core/bin, awww y matugen falsos) ────
echo "== plasmid-wallpaper: scheme y list"
WP="$ROOT/core/bin/plasmid-wallpaper"
H="$TMP/home-wp"; mkdir -p "$H/Pictures/Wallpapers"
IMG="$H/Pictures/Wallpapers/a.png"; : > "$IMG"
lista_ok() { local n; n=$(printf '%s\n' "$1" | grep -c .); [ "$n" -eq 3 ] && ! contiene "$1" c.txt; }
check "scheme sin esquema guardado: tonal-spot por defecto" [ "$(dx bash "$WP" scheme)" = scheme-tonal-spot ]
check "scheme con nombre desconocido -> rc 2" rc_es 2 dx bash "$WP" scheme nope
check "scheme válido sin fondo previo: rc 0" rc_es 0 dx bash "$WP" scheme scheme-vibrant
check "scheme guardado se lee de vuelta" [ "$(dx bash "$WP" scheme)" = scheme-vibrant ]
mkdir -p "$H/.local/state/plasmid"; printf '%s\n' "$IMG" > "$H/.local/state/plasmid/wallpaper"
dx bash "$WP" scheme scheme-fruit-salad
check "scheme con fondo previo: reaplica matugen con el nuevo esquema" llamado "matugen image $IMG -t scheme-fruit-salad"
: > "$H/Pictures/Wallpapers/b.jpg"; : > "$H/Pictures/Wallpapers/D.WEBP"; : > "$H/Pictures/Wallpapers/c.txt"
LST=$(dx bash "$WP" list)
check "list: solo jpg/png/webp (sin distinguir mayúsculas)" lista_ok "$LST"

# ── QML: singletons, paneles, binarios invocados ──────────────────────────
echo "== QML: singletons, paneles y consistencia"
n_sing=0; mal_sing=""
while read -r tipo nombre _ fich; do
  [ "$tipo" = singleton ] || continue
  n_sing=$((n_sing + 1))
  if [ ! -f "$QML/$fich" ] || ! grep -q '^pragma Singleton' "$QML/$fich"; then mal_sing="$mal_sing $nombre"; fi
done < "$QML/qmldir"
check "qmldir: hay singletons ($n_sing)" [ "$n_sing" -gt 0 ]
check "qmldir: cada singleton existe y tiene pragma Singleton${mal_sing:+ (malos:$mal_sing)}" [ -z "$mal_sing" ]

PANELES=$(grep -E '^ +[A-Z][A-Za-z]+ \{\}$' "$QML/Module.qml" | tr -d ' {}')
n_pan=0; mal_pan=""
for p in $PANELES; do n_pan=$((n_pan + 1)); [ -f "$QML/$p.qml" ] || mal_pan="$mal_pan $p"; done
check "Module.qml: hay paneles ($n_pan)" [ "$n_pan" -ge 9 ]
check "Module.qml: cada panel tiene su .qml${mal_pan:+ (faltan:$mal_pan)}" [ -z "$mal_pan" ]

ipc_ok() {
  grep -q 'target: "desk"' "$QML/Module.qml" && grep -q 'function toggle(' "$QML/Module.qml" \
    && grep -q 'function closeAll(' "$QML/Module.qml" && grep -q 'function lock(' "$QML/Module.qml"
}
check "IpcHandler 'desk' expone toggle, closeAll y lock (plasmid-panel)" ipc_ok

NOMBRES=$(grep -E '^ +center\|' "$BIN/plasmid-panel" | sed -e 's/).*//' -e 's/^ *//' | tr '|' ' ')
mal_nom=""
for n in $NOMBRES; do
  grep -qE "name: \"$n\"|Panels\.current === \"$n\"" "$QML"/*.qml || mal_nom="$mal_nom $n"
done
check "plasmid-panel: cada panel tiene name: o Panels.current en los QML${mal_nom:+ (faltan:$mal_nom)}" [ -z "$mal_nom" ]

mal_nom=""
for n in $(grep -oE 'plasmid-panel [a-z]+' "$DESK/dotfiles/hypr/plasmid/desk.lua" | awk '{print $2}' | sort -u); do
  case " $NOMBRES close " in *" $n "*) ;; *) mal_nom="$mal_nom $n";; esac
done
check "desk.lua: cada atajo llama a un panel válido${mal_nom:+ (desconocidos:$mal_nom)}" [ -z "$mal_nom" ]

mal_bin=""
# solo los arrays de comando (["plasmid-x", ...]); los namespace de Wayland no son binarios
for b in $(grep -ohE '\["plasmid-[a-z-]+"' "$QML"/*.qml | tr -d '["' | sort -u); do
  [ -x "$BIN/$b" ] || [ -x "$ROOT/core/bin/$b" ] || mal_bin="$mal_bin $b"
done
check "QML: todos los plasmid-* que invoca existen en desk/bin o core/bin${mal_bin:+ (faltan:$mal_bin)}" [ -z "$mal_bin" ]

QMLLINT=/usr/local/lib/python3.13/dist-packages/PySide6/qmllint
if [ -x "$QMLLINT" ]; then
  mal_ql=0
  for f in "$QML"/*.qml; do
    salida=$(LC_ALL=C.UTF-8 "$QMLLINT" "$f" 2>&1 || true)
    if printf '%s\n' "$salida" | grep -qE 'Syntax error|Expected'; then
      fail "qmllint: error de sintaxis en $(basename "$f")"
      printf '%s\n' "$salida" | grep -E 'Syntax error|Expected' | head -n 3 | sed 's/^/        /'
      mal_ql=$((mal_ql + 1))
    fi
  done
  [ "$mal_ql" -eq 0 ] && ok "qmllint (PySide6): ningún error de sintaxis en desk/qml (avisos de Quickshell ignorados)"
else
  omite "qmllint (PySide6)" "no está en $QMLLINT"
fi

# ── Lua ───────────────────────────────────────────────────────────────────
echo "== Lua: sintaxis"
lua_sintaxis() { # FICHERO: 0 si compila
  if have luac5.4; then luac5.4 -p "$1"
  elif have luac; then luac -p "$1"
  elif have lua5.4; then lua5.4 -e "assert(loadfile('$1'))"
  else lua -e "assert(loadfile('$1'))"; fi
}
if have luac5.4 || have luac || have lua5.4 || have lua; then
  check "desk.lua: sintaxis Lua" lua_sintaxis "$DESK/dotfiles/hypr/plasmid/desk.lua"
  check "core/hyprland.lua: sintaxis Lua" lua_sintaxis "$ROOT/core/dotfiles/hypr/hyprland.lua"
else
  omite "sintaxis Lua de desk.lua y core/hyprland.lua" "ni luac ni lua instalados"
fi

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
