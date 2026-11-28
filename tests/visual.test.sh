#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo visual: ./tests/visual.test.sh
# - glslangValidator sobre los shaders (qsb usa la misma gramática GLSL 440)
# - tools/mkmask.py produce un PNG RGBA válido con las dimensiones esperadas
# - progmode, proj, term, dragon-preview y cava con HOME/XDG_* temporales y binarios falsos
# Nunca toca gsettings, notify-send, kitty ni zellij reales: se sustituyen por falsos en PATH.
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
contiene()    { [[ $1 == *"$2"* ]]; }
no_contiene() { ! contiene "$@"; }

# Binarios falsos: registran cada llamada en $LOG_LLAMADAS y no hacen nada más.
FB="$TMP/fakebin"; mkdir -p "$FB"
LOG="$TMP/llamadas.log"
# shellcheck disable=SC2016  # el $LOG_LLAMADAS se expande al ejecutar el falso, no aquí
for orden in gsettings notify-send zoxide matugen; do
  printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG_LLAMADAS"\n' "$orden" > "$FB/$orden"
  chmod +x "$FB/$orden"
done
# zellij falso: list-sessions -ns devuelve una sesión ("trabajo"); el resto solo se registra
cat > "$FB/zellij" <<'EOF'
#!/usr/bin/env bash
echo "zellij $*" >> "$LOG_LLAMADAS"
[ "${1:-}" = list-sessions ] && printf 'trabajo\n'
exit 0
EOF
chmod +x "$FB/zellij"

# entorno HOME: aislado HOME ORDEN... (PATH con los falsos delante)
aislado() {
  local h=$1; shift
  env -i HOME="$h" XDG_CONFIG_HOME="$h/.config" XDG_STATE_HOME="$h/.local/state" \
      XDG_DATA_HOME="$h/.local/share" XDG_RUNTIME_DIR="$h/rt" LOG_LLAMADAS="$LOG" \
      PATH="$FB:/usr/bin:/bin" "$@"
}

echo "== shaders (glslangValidator -V)"
SH_N=0
for f in "$ROOT"/visual/qml/shaders/*.frag; do
  SH_N=$((SH_N + 1))
  out="$TMP/$(basename "$f").spv"
  if glslangValidator -V "$f" -o "$out" >"$TMP/glsl.log" 2>&1; then
    ok "glslangValidator -V $(basename "$f")"
  else
    fail "glslangValidator -V $(basename "$f")"
    sed 's/^/        /' "$TMP/glsl.log" | head -n 5
  fi
done
check "hay shaders .frag que validar ($SH_N)" [ "$SH_N" -gt 0 ]

echo "== máscara del dragón (tools/mkmask.py)"
MASK="$TMP/dragon-mask.png"
check "mkmask.py genera la máscara" python3 -I "$ROOT/tools/mkmask.py" "$ROOT/visual/share/dragon.txt" "$MASK"

cat > "$TMP/verifica_png.py" <<'PY'
import struct, sys, zlib
arte_path, png_path = sys.argv[1], sys.argv[2]
arte = open(arte_path, encoding="utf-8").read().split("\n")
if arte and arte[-1] == "":
    arte.pop()
data = open(png_path, "rb").read()
errores = []

if data[:8] != b"\x89PNG\r\n\x1a\n":
    errores.append("cabecera PNG incorrecta")
pos = 8
trozos = {}
while pos < len(data):
    n, tipo = struct.unpack(">I4s", data[pos:pos + 8])
    cuerpo = data[pos + 8:pos + 8 + n]
    crc = struct.unpack(">I", data[pos + 8 + n:pos + 12 + n])[0]
    if crc != zlib.crc32(tipo + cuerpo) & 0xFFFFFFFF:
        errores.append(f"CRC malo en {tipo!r}")
    trozos.setdefault(tipo, []).append(cuerpo)
    pos += 12 + n
if b"IHDR" not in trozos or b"IDAT" not in trozos or b"IEND" not in trozos:
    errores.append("faltan chunks IHDR/IDAT/IEND")
else:
    w, h, depth, ctype, comp, filt, inter = struct.unpack(">IIBBBBB", trozos[b"IHDR"][0])
    ancho_esperado = max(len(l) for l in arte)   # sin margen: la rejilla cubre la pantalla
    alto_esperado = len(arte)
    if (w, h) != (ancho_esperado, alto_esperado):
        errores.append(f"dimensiones {w}x{h}, esperado {ancho_esperado}x{alto_esperado}")
    if (depth, ctype) != (8, 6):
        errores.append(f"formato bits={depth} tipo={ctype}, esperado RGBA 8 bits (6)")
    raw = zlib.decompress(b"".join(trozos[b"IDAT"]))
    if len(raw) != h * (1 + 4 * w):
        errores.append(f"datos descomprimidos de {len(raw)} bytes, esperado {h * (1 + 4 * w)}")
    else:
        filas = [raw[i * (1 + 4 * w):(i + 1) * (1 + 4 * w)] for i in range(h)]
        if any(f[0] != 0 for f in filas):
            errores.append("filtro PNG distinto de 'none' (no lo genera mkmask)")
        px = [f[1:] for f in filas]
        # 8 filas de margen superior: totalmente transparentes
        # canal G = ojos ('O' o '0'); B = emisor de humo ('~')
        ojos = sum(l.count("O") + l.count("0") + l.count("o") for l in arte)
        humo = sum(l.count("~") + (l.count("\\") if l.strip() and set(l.replace(" ", "")) == {"\\"} else 0) for l in arte)
        g_ojos = sum(1 for fila in px for i in range(0, len(fila), 4) if fila[i + 1] == 255)
        b_humo = sum(1 for fila in px for i in range(0, len(fila), 4) if fila[i + 2] == 255)
        import os
        if os.path.isfile(os.path.splitext(arte_path)[0] + ".regions.json"):
            # con regiones (ojo elíptico y polígono de fuego) los canales son geométricos: solo comprobamos que existen
            if g_ojos == 0 or b_humo == 0:
                errores.append(f"regiones vacías: ojos={g_ojos} fuego={b_humo}")
        else:
            if g_ojos != ojos:
                errores.append(f"canal G (ojos) con {g_ojos} píxeles, esperados {ojos}")
            if b_humo != humo:
                errores.append(f"canal B (humo) con {b_humo} píxeles, esperados {humo}")
print("ERRORES: " + "; ".join(errores) if errores else f"OK {w}x{h}")
sys.exit(1 if errores else 0)
PY
check "PNG válido: cabecera, CRC, dimensiones, canales" python3 -I "$TMP/verifica_png.py" "$ROOT/visual/share/dragon.txt" "$MASK"

echo "== plasmid-progmode"
PM="$ROOT/visual/bin/plasmid-progmode"
H_PM="$TMP/home-pm"; mkdir -p "$H_PM"
pm() { aislado "$H_PM" bash "$PM" "$@"; }
check "status inicial -> normal" [ "$(pm status)" = normal ]
check "on -> prog" [ "$(pm on | tail -n1)" = prog ]
check "status tras on -> prog" [ "$(pm status)" = prog ]
check "on escribe el modo en XDG_RUNTIME_DIR" grep -qx prog "$H_PM/rt/plasmid/mode"
check "on pide tema oscuro a gsettings (falso)" grep -qF "gsettings set org.gnome.desktop.interface color-scheme prefer-dark" "$LOG"
check "on lanza notificación (falsa)" grep -qF "notify-send" "$LOG"
check "off -> normal" [ "$(pm off | tail -n1)" = normal ]
check "off pide tema claro a gsettings" grep -qF "color-scheme default" "$LOG"
check "toggle desde normal -> prog" [ "$(pm toggle | tail -n1)" = prog ]
check "toggle desde prog -> normal" [ "$(pm toggle | tail -n1)" = normal ]
mkdir -p "$H_PM/.local/state/plasmid"; printf '%s\n' "$H_PM/fondo.png" > "$H_PM/.local/state/plasmid/wallpaper"
: > "$LOG"; pm on >/dev/null
check "con fondo guardado, matugen --mode dark" grep -qF "matugen image $H_PM/fondo.png --mode dark" "$LOG"
pm nada >/dev/null 2>&1; RC=$?
check "argumento inválido -> rc 2" [ "$RC" -eq 2 ]

echo "== plasmid-proj"
PJ="$ROOT/visual/bin/plasmid-proj"
H_PJ="$TMP/home-pj"; mkdir -p "$H_PJ/proyectos/mi proyecto/.git" "$H_PJ/proyectos/otro/.git" "$H_PJ/fuera"
PJ_ENV=(PLASMID_PROJECT_ROOTS="$H_PJ/proyectos")
pj() { aislado "$H_PJ" "${PJ_ENV[@]}" bash "$PJ" "$@"; }
SALIDA_LIST=$(pj list)
check "list sin zoxide encuentra los proyectos con .git" contiene "$SALIDA_LIST" "$H_PJ/proyectos/mi proyecto"
check "list no incluye directorios fuera de las raíces" no_contiene "$SALIDA_LIST" "$H_PJ/fuera"

# con zoxide falso: primero sus directorios (frecency), los de fuera de las raíces se descartan
cat > "$FB/zoxide" <<EOF
#!/usr/bin/env bash
echo "zoxide \$*" >> "\$LOG_LLAMADAS"
if [ "\${1:-}" = query ]; then printf '%s\n' "$H_PJ/proyectos/otro" "$H_PJ/fuera"; fi
exit 0
EOF
chmod +x "$FB/zoxide"
SALIDA_LIST=$(pj list)
check "list con zoxide: primero el directorio más usado" [ "$(printf '%s\n' "$SALIDA_LIST" | head -n1)" = "$H_PJ/proyectos/otro" ]
check "list con zoxide: descarta lo que está fuera de las raíces" no_contiene "$SALIDA_LIST" "$H_PJ/fuera"

: > "$LOG"
SALIDA_OPEN=$(aislado "$H_PJ" PLASMID_PROJECT_ROOTS="$H_PJ/proyectos" PLASMID_PROJ_DRY=1 \
              bash "$PJ" open "$H_PJ/proyectos/mi proyecto")
check "open en modo DRY imprime la sesión Zellij (nombre saneado, layout default)" contiene "$SALIDA_OPEN" "zellij --layout default --session mi_proyecto"
check "open registra el directorio en zoxide" grep -qF "zoxide add $H_PJ/proyectos/mi proyecto" "$LOG"
pj open "$H_PJ/no-existe" >/dev/null 2>&1; RC=$?
check "open de un directorio inexistente -> rc 1" [ "$RC" -eq 1 ]
pj add "$H_PJ/fuera" >/dev/null 2>&1
check "add delega en zoxide add" grep -qF "zoxide add $H_PJ/fuera" "$LOG"
pj bogus >/dev/null 2>&1; RC=$?
check "subcomando inválido -> rc 2" [ "$RC" -eq 2 ]

echo "== plasmid-proj: autodetección y .desk.json"
# fixtures: un proyecto por tipo de marcador, más casos de poda y de profundidad
P="$H_PJ/proyectos"
mkdir -p "$P/crate/target/x" "$P/bioa" "$P/web/node_modules/pkg" "$P/n1/n2/n3/.git" \
         "$P/m1/m2/m3/m4/.git" "$P/trabajo" "$P/deskok" "$P/roto" "$P/vacio"
printf '[package]\n' > "$P/crate/Cargo.toml"
printf '[package]\n' > "$P/crate/target/x/Cargo.toml"
printf '[project]\n' > "$P/bioa/pixi.toml"
printf '{}\n' > "$P/web/package.json"
printf '{}\n' > "$P/web/node_modules/pkg/package.json"
printf 'all:\n' > "$P/trabajo/Makefile"
printf '{"name":"Mi Nombre","layout":"bio","cmd":"echo hola \\"mundo\\""}\n' > "$P/deskok/.desk.json"
printf '{"layout":"noexiste"}\n' > "$P/bioa/.desk.json"
printf '{no json\n' > "$P/roto/.desk.json"
KINDS=$(pj list --kinds)
check "list --kinds: Cargo.toml -> [cargo]" contiene "$KINDS" "[cargo] $P/crate"
check "list --kinds: pixi.toml (+ .desk.json) -> [pixi desk]" contiene "$KINDS" "[pixi desk] $P/bioa"
check "list --kinds: package.json -> [node]" contiene "$KINDS" "[node] $P/web"
check "list --kinds: .git a 3 niveles -> [git]" contiene "$KINDS" "[git] $P/n1/n2/n3"
check "list --kinds: Makefile -> [make]" contiene "$KINDS" "[make] $P/trabajo"
check "list --kinds: .desk.json -> [desk]" contiene "$KINDS" "[desk] $P/deskok"
check "list --kinds: directorio visitado con zoxide y .git -> [git]" contiene "$KINDS" "[git] $P/otro"
check "list --kinds: directorio sin marcadores no aparece" no_contiene "$KINDS" "$P/vacio"
check "list: no baja a 4 niveles (m4 ausente)" no_contiene "$KINDS" "/m4"
check "list: no entra en target/" no_contiene "$KINDS" "/target"
check "list: no entra en node_modules/" no_contiene "$KINDS" "node_modules"
check "list: sin duplicados (mi proyecto aparece una vez)" \
  [ "$(pj list | grep -c 'mi proyecto$')" -eq 1 ]
check "list (sin --kinds) muestra solo rutas" no_contiene "$(pj list)" "["

: > "$LOG"
SALIDA_RUST=$(aislado "$H_PJ" PLASMID_PROJECT_ROOTS="$P" PLASMID_PROJ_DRY=1 bash "$PJ" open "$P/crate")
check "open Cargo.toml -> layout rust" contiene "$SALIDA_RUST" "zellij --layout rust --session crate"
SALIDA_BIO=$(aislado "$H_PJ" PLASMID_PROJECT_ROOTS="$P" PLASMID_PROJ_DRY=1 bash "$PJ" open "$P/bioa")
check "open pixi.toml con layout inválido en .desk.json -> cae a bio" contiene "$SALIDA_BIO" "zellij --layout bio --session bioa"
SALIDA_DESK=$(aislado "$H_PJ" PLASMID_PROJECT_ROOTS="$P" PLASMID_PROJ_DRY=1 bash "$PJ" open "$P/deskok")
check ".desk.json válido: nombre de sesión desde name (saneado)" contiene "$SALIDA_DESK" "--session Mi_Nombre"
check ".desk.json válido: cmd genera un layout temporal con el comando escapado" \
  grep -qF 'echo hola \"mundo\"' "$H_PJ/rt/plasmid/zellij-Mi_Nombre.kdl"
SALIDA_ROTO=$(aislado "$H_PJ" PLASMID_PROJECT_ROOTS="$P" PLASMID_PROJ_DRY=1 bash "$PJ" open "$P/roto" 2>/dev/null); RC=$?
check ".desk.json malformado: open sigue con rc 0" [ "$RC" -eq 0 ]
check ".desk.json malformado: nombre por carpeta y layout automático" contiene "$SALIDA_ROTO" "--layout default --session roto"
SALIDA_ATTACH=$(aislado "$H_PJ" PLASMID_PROJECT_ROOTS="$P" PLASMID_PROJ_DRY=1 bash "$PJ" open "$P/trabajo")
check "sesión existente (zellij list-sessions) -> attach sin layout" contiene "$SALIDA_ATTACH" "zellij attach trabajo"
SALIDA_TAB=$(aislado "$H_PJ" ZELLIJ=0 PLASMID_PROJECT_ROOTS="$P" PLASMID_PROJ_DRY=1 bash "$PJ" open "$P/crate")
check "dentro de Zellij (ZELLIJ) -> nueva pestaña, no anidar" contiene "$SALIDA_TAB" "zellij action new-tab --name crate --cwd $P/crate --layout rust"
check "dentro de Zellij: no se abre kitty" no_contiene "$SALIDA_TAB" "kitty"

echo "== plasmid-term"
PT="$ROOT/visual/bin/plasmid-term"
H_PT="$TMP/home-pt"; mkdir -p "$H_PT"
pt() { aislado "$H_PT" PLASMID_TERM_DRY=1 PATH="$FB:/usr/bin:/bin" bash "$PT" "$@"; }
SALIDA_NEW=$(pt new "prueba sesion")
check "new en modo DRY imprime kitty + zellij con nombre saneado" contiene "$SALIDA_NEW" "kitty --class plasmid-term -d $H_PT zellij attach --create prueba_sesion"
check "new sin nombre genera un nombre term-HHMMSS" contiene "$(pt new)" "zellij attach --create term-"
SALIDA_LIST=$(pt list)
check "list muestra las sesiones de zellij (falso)" contiene "$SALIDA_LIST" "trabajo"
check "list llama a zellij list-sessions -ns" grep -qF "zellij list-sessions -ns" "$LOG"
pt attach >/dev/null 2>&1; RC=$?
check "attach sin nombre -> rc 2" [ "$RC" -eq 2 ]

echo "== plasmid-dragon-preview (sin TTY)"
DP="$ROOT/visual/bin/plasmid-dragon-preview"
for nivel in off save full; do
  python3 -I "$DP" "$nivel" </dev/null >"$TMP/dragon-$nivel.txt" 2>&1; RC=$?
  check "$nivel: sale con rc 0" [ "$RC" -eq 0 ]
done
check "off muestra el dragón estático" grep -qF "Apagado" "$TMP/dragon-off.txt"
check "save muestra el nivel de ahorro" grep -qF "Ahorro" "$TMP/dragon-save.txt"
check "full muestra el nivel completo" grep -qF "Completo" "$TMP/dragon-full.txt"
sed 's/\x1b\[[0-9;]*m//g' "$TMP/dragon-full.txt" > "$TMP/dragon-full-plain.txt"
check "full colorea el chorro de fuego (ANSI naranja)" grep -q $'\033\\[1;93m' "$TMP/dragon-full.txt"

echo "== plasmid-cava"
CV="$ROOT/visual/bin/plasmid-cava"
H_CV="$TMP/home-cv"; mkdir -p "$H_CV/rt"
# cava falso: copia la configuración que recibe con -p
cat > "$FB/cava" <<EOF
#!/usr/bin/env bash
cp "\$2" "$TMP/cava.conf"
EOF
chmod +x "$FB/cava"
rm -f "$TMP/cava.conf"
aislado "$H_CV" bash "$CV" </dev/null >/dev/null 2>&1
check "cava recibe una configuración generada" [ -s "$TMP/cava.conf" ]
check "config: 24 barras y salida raw ascii" grep -qx -e "bars = 24" -e "data_format = ascii" "$TMP/cava.conf"
check "config: framerate 20 sin ahorro" grep -qx "framerate = 20" "$TMP/cava.conf"
mkdir -p "$H_CV/.config/plasmid"; printf 'POWER_SAVE=1\n' > "$H_CV/.config/plasmid/config.env"
aislado "$H_CV" bash "$CV" </dev/null >/dev/null 2>&1
check "config: framerate 8 en modo ahorro" grep -qx "framerate = 8" "$TMP/cava.conf"
check "plasmid-cava no deja ficheros temporales en XDG_RUNTIME_DIR" \
  bash -c "! ls '$H_CV'/rt/plasmid-cava.* >/dev/null 2>&1"

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
