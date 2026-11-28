#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del instalador y del detector de hardware: ./tests/install.test.sh
# Nada toca el sistema real: HOME y XDG_* apuntan a directorios temporales, se usa --dry-run
# y, para el caso real de `add sec`, una copia del repo con el hook de core sustituido por un stub.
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
contiene()    { [[ $1 == *"$2"* ]]; }   # contiene TEXTO FRAGMENTO (literal)
no_contiene() { ! contiene "$@"; }
# error_esperado RC SALIDA FRAGMENTO: el comando falló y su salida menciona FRAGMENTO
error_esperado() { [ "$1" -ne 0 ] && contiene "$2" "$3"; }

nuevo_home() { mktemp -d "$TMP/home.XXXXXX"; }
# sin_registro_sec HOME: el fichero installed no lista sec
sin_registro_sec() { ! grep -qx sec "$1/.local/share/plasmid/installed" 2>/dev/null; }

# instala HOME ORDEN...: ejecuta ORDEN con entorno limpio, HOME y XDG_* en HOME,
# y el hardware de un equipo con NVIDIA y 16 GB (determinista).
NV_PCI="$TMP/pci-nvidia.txt"
printf '%s\n' "01:00.0 3D controller: NVIDIA Corporation GA106M [GeForce RTX 3060] (rev a1)" > "$NV_PCI"
instala() {
  local h=$1; shift
  env -i HOME="$h" XDG_CONFIG_HOME="$h/.config" XDG_DATA_HOME="$h/.local/share" \
      XDG_STATE_HOME="$h/.local/state" PATH=/usr/bin:/bin \
      PLASMID_FAKE_RAM_MB=16384 PLASMID_FAKE_DISK_MB=50000 PLASMID_FAKE_BATTERY=0 \
      PLASMID_FAKE_LSPCI="$NV_PCI" "$@"
}

# hwjson RAM_MB LINEA_PCI: salida de `install.sh hw --json` con ese hardware falso.
hwjson() {
  local f="$TMP/pci.$RANDOM.txt"
  printf '%s\n' "$2" > "$f"
  env -i HOME="$(nuevo_home)" PATH=/usr/bin:/bin PLASMID_FAKE_RAM_MB="$1" PLASMID_FAKE_DISK_MB=50000 \
      PLASMID_FAKE_BATTERY=0 PLASMID_FAKE_LSPCI="$f" bash "$ROOT/install.sh" hw --json
}

echo "== detector de hardware (lib/hw.sh)"
J=$(hwjson 16384 "01:00.0 3D controller: NVIDIA Corporation GA106M [GeForce RTX 3060] (rev a1)")
check "NVIDIA -> vendor nvidia, clase strong" contiene "$J" '"gpu_vendor":"nvidia","gpu_class":"strong"'
check "NVIDIA con 16 GB -> sin modo ahorro" contiene "$J" '"power_save":0'

J=$(hwjson 8192 "00:02.0 VGA compatible controller: Intel Corporation HD Graphics 620 (rev 07)")
check "Intel HD -> vendor intel, clase weak" contiene "$J" '"gpu_vendor":"intel","gpu_class":"weak"'
check "Intel HD -> POWER_SAVE=1" contiene "$J" '"power_save":1'

J=$(hwjson 8192 "00:02.0 VGA compatible controller: Red Hat, Inc. Virtio GPU")
check "VM (virtio) -> vendor vm, clase none" contiene "$J" '"gpu_vendor":"vm","gpu_class":"none"'
check "VM -> POWER_SAVE=1" contiene "$J" '"power_save":1'

J=$(hwjson 2048 "01:00.0 3D controller: NVIDIA Corporation GA106M [GeForce RTX 3060] (rev a1)")
check "RAM < 4096 MB -> POWER_SAVE=1 aunque la GPU sea strong" contiene "$J" '"power_save":1'

J=$(hwjson 8192 "00:02.0 VGA compatible controller: Intel Corporation UHD Graphics 620 (rev 07)")
check "UHD con 8 GB -> clase ok" contiene "$J" '"gpu_class":"ok"'
check "UHD con 8 GB -> sin modo ahorro" contiene "$J" '"power_save":0'

INTEL_PCI="$TMP/pci-intel.txt"
printf '%s\n' "00:02.0 VGA compatible controller: Intel Corporation HD Graphics 620 (rev 07)" > "$INTEL_PCI"
TXT=$(env -i HOME="$(nuevo_home)" PATH=/usr/bin:/bin PLASMID_FAKE_RAM_MB=8192 PLASMID_FAKE_DISK_MB=50000 \
      PLASMID_FAKE_BATTERY=0 PLASMID_FAKE_LSPCI="$INTEL_PCI" bash "$ROOT/install.sh" hw 2>&1)
check "hw (texto) avisa de modo ahorro con Intel HD" contiene "$TXT" "Modo ahorro: ACTIVADO"

echo "== install --dry-run: planes por perfil"
H=$(nuevo_home)
OUT=$(instala "$H" bash "$ROOT/install.sh" install --profile minimo --dry-run --yes 2>&1)
check "minimo -> plan: core" contiene "$OUT" "plan: core  (dry-run)"

OUT=$(instala "$H" bash "$ROOT/install.sh" install --profile estudiante --dry-run --yes 2>&1)
check "estudiante -> plan: core desk bio" contiene "$OUT" "plan: core desk bio brand  (dry-run)"

OUT_C=$(instala "$H" bash "$ROOT/install.sh" install --profile completo --dry-run --yes 2>&1)
check "completo -> plan: core desk bio visual" contiene "$OUT_C" "plan: core desk bio visual brand  (dry-run)"
check "completo con NVIDIA -> dragón full por defecto" contiene "$OUT_C" "config DRAGON=full"

for p in minimo estudiante completo; do
  O=$(instala "$H" bash "$ROOT/install.sh" install --profile "$p" --dry-run --yes 2>&1)
  L=$(printf '%s\n' "$O" | grep -F 'plan:')
  check "perfil $p no incluye sec" no_contiene "$L" " sec"
  check "perfil $p no ejecuta sec" no_contiene "$O" "== módulo sec"
done

OUT=$(instala "$H" bash "$ROOT/install.sh" install --profile completo --dry-run --yes --dragon off 2>&1)
check "--dragon off se respeta" contiene "$OUT" "config DRAGON=off"

check "dry-run no crea nada en el HOME falso" [ -z "$(find "$H" -mindepth 1 -print -quit)" ]

echo "== list"
H_L=$(nuevo_home)
OUT=$(instala "$H_L" bash "$ROOT/install.sh" list 2>&1)
for m in core bio visual sec; do
  check "list muestra $m" grep -Eq "^$m +\[" <<< "$OUT"
done
check "list sin estado: nada marcado [instalado]" no_contiene "$OUT" "[instalado]"
mkdir -p "$H_L/.local/share/plasmid"
echo core > "$H_L/.local/share/plasmid/installed"
OUT=$(instala "$H_L" bash "$ROOT/install.sh" list 2>&1)
check "list marca core como [instalado]" grep -Eq '^core +\[instalado\]' <<< "$OUT"
check "list no marca bio" grep -Eq '^bio +\[ +\]' <<< "$OUT"

echo "== add sec (precheck)"
OUT=$(instala "$H" bash "$ROOT/install.sh" add sec --dry-run --yes 2>&1)
check "add sec --dry-run: el precheck se ejecuta y muestra el aviso" contiene "$OUT" "consentimiento sec"
check "add sec --dry-run: plan core sec" contiene "$OUT" "plan: core sec  (dry-run)"

PC="$ROOT/sec/hooks/precheck.sh"
env -i PATH=/usr/bin:/bin PLASMID_YES=1 bash "$PC" </dev/null >/dev/null 2>&1
check "precheck sec con --yes sin aceptar -> sale != 0" [ $? -ne 0 ]
env -i PATH=/usr/bin:/bin PLASMID_SEC_ACCEPT=1 bash "$PC" </dev/null >/dev/null 2>&1
check "precheck sec con --accept-sec-legal -> sale 0" [ $? -eq 0 ]
env -i PATH=/usr/bin:/bin bash "$PC" </dev/null >/dev/null 2>&1
check "precheck sec sin TTY ni aceptación -> sale != 0" [ $? -ne 0 ]

# Caso real en una copia: core sustituido por un stub (sin apt ni cargo), sec tal cual.
COPIA="$TMP/copia"
mkdir -p "$COPIA/core/hooks" "$COPIA/lib"
cp "$ROOT/install.sh" "$COPIA/"
cp -r "$ROOT/lib/." "$COPIA/lib/"
cp "$ROOT/core/module.toml" "$COPIA/core/"
: > "$COPIA/core/packages.txt"
printf '#!/usr/bin/env bash\necho "stub core"\n' > "$COPIA/core/hooks/install.sh"
cp -r "$ROOT/sec" "$COPIA/sec"
H_S=$(nuevo_home)
OUT=$(instala "$H_S" bash "$COPIA/install.sh" add sec --yes --no-backup 2>&1)
check "add sec --yes sin aceptar: el módulo se omite" contiene "$OUT" "módulo sec omitido (precheck no superado)"
check "add sec --yes sin aceptar: el hook de sec no se ejecuta" no_contiene "$OUT" "contenedor plasmid-kali"
check "add sec --yes sin aceptar: sec no queda registrado" sin_registro_sec "$H_S"

echo "== remove y módulos desconocidos"
H_R=$(nuevo_home)
mkdir -p "$H_R/.local/share/plasmid"
printf 'core\nbio\n' > "$H_R/.local/share/plasmid/installed"
OUT=$(instala "$H_R" bash "$ROOT/install.sh" remove core 2>&1); RC=$?
check "remove core falla si bio está instalado" [ "$RC" -ne 0 ]
check "el error indica quién requiere core" contiene "$OUT" "core es requerido por: bio"
check "installed no se modifica al fallar" grep -qx bio "$H_R/.local/share/plasmid/installed"

OUT=$(instala "$H_R" bash "$ROOT/install.sh" add modulo_inexistente --dry-run --yes 2>&1); RC=$?
check "add módulo desconocido -> error" error_esperado "$RC" "$OUT" "módulo desconocido: modulo_inexistente"
OUT=$(instala "$H_R" bash "$ROOT/install.sh" remove modulo_inexistente 2>&1); RC=$?
check "remove módulo desconocido -> error" error_esperado "$RC" "$OUT" "módulo desconocido"
OUT=$(instala "$H_R" bash "$ROOT/install.sh" install --profile nope --dry-run --yes 2>&1); RC=$?
check "perfil desconocido -> error" error_esperado "$RC" "$OUT" "perfil desconocido: nope"

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
