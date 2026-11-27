#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo graph: ./graph/tests/graph.test.sh
# Usa fixtures falsos en un directorio temporal (PLASMID_GRAPH_FIXTURES) y valida la salida con jq.
# Además: sin fixtures y con PATH mínimo el colector debe devolver JSON válido (herramientas ausentes toleradas).
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
COL="$ROOT/graph/bin/plasmid-graph-collect"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FALLOS=0

ok()   { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; FALLOS=$((FALLOS + 1)); }
check() { # DESCRIPCION ORDEN...
  local desc=$1; shift
  if "$@"; then ok "$desc"; else fail "$desc"; fi
}
# colector FIXTURES SALIDA: ejecuta el colector con entorno mínimo
colector() { env -i PATH=/usr/bin:/bin PLASMID_GRAPH_FIXTURES="$1" bash "$COL" >"$2" 2>"$2.err"; }
# jqok FILTRO FICHERO: el filtro jq da true
jqok() { jq -e "$1" "$2" >/dev/null 2>&1; }

FX="$TMP/fixtures"; mkdir -p "$FX"
cat > "$FX/ip-addr.json" <<'JSON'
[
 {"ifname":"lo","operstate":"UNKNOWN","addr_info":[{"family":"inet","local":"127.0.0.1"}]},
 {"ifname":"wlp3s0","operstate":"UP","addr_info":[{"family":"inet","local":"192.168.1.20"}]},
 {"ifname":"enp2s0","operstate":"DOWN","addr_info":[]}
]
JSON
cat > "$FX/ip-route.json" <<'JSON'
[
 {"dst":"default","gateway":"192.168.1.1","dev":"wlp3s0","protocol":"dhcp"},
 {"dst":"192.168.1.0/24","dev":"wlp3s0","prefsrc":"192.168.1.20"}
]
JSON
printf 'Link 3 (wlp3s0): 192.168.1.1 2001:db8::1\nLink 2 (enp2s0):\nGlobal:\n' > "$FX/resolvectl-dns.txt"
printf 'wlp3s0:wifi:connected:MiRed\nenp2s0:ethernet:unavailable:\nlo:loopback:unmanaged:\n' > "$FX/nmcli-device.txt"
printf 'Device AA:BB:CC:DD:EE:FF Auriculares XM4\nDevice 11:22:33:44:55:66 Raton\n' > "$FX/bluetoothctl-devices.txt"
cat > "$FX/ss-tnp.txt" <<'SS'
ESTAB 0 0 192.168.1.20:51234 142.250.184.14:443 users:(("firefox",pid=4242,fd=88))
ESTAB 0 0 192.168.1.20:51240 142.250.184.14:443 users:(("firefox",pid=4242,fd=90))
ESTAB 0 0 192.168.1.20:40022 10.0.0.5:22 users:(("ssh",pid=5000,fd=3))
ESTAB 0 0 [2001:db8::2]:50000 [2606:4700::1111]:443 users:(("curl",pid=6000,fd=5))
LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=1,fd=3))
SS
printf 'mihost\n' > "$FX/uname.txt"

OUT="$TMP/grafo.json"
echo "== colector con fixtures completos"
check "el colector termina con 0" colector "$FX" "$OUT"
check "la salida es JSON válido" jqok '.' "$OUT"
check "hay arrays nodes y edges" jqok '(.nodes | type == "array") and (.edges | type == "array")' "$OUT"
# shellcheck disable=SC2016
check "ids de nodo únicos" jqok '(.nodes | map(.id)) as $ids | ($ids | unique | length) == ($ids | length)' "$OUT"
# shellcheck disable=SC2016
check "toda arista referencia nodos existentes" \
  jqok '(.nodes | map(.id)) as $ids | all(.edges[]; (.from | IN($ids[])) and (.to | IN($ids[])))' "$OUT"
check "nodo del equipo (host)" jqok 'any(.nodes[]; .id == "host" and .kind == "host" and .label == "mihost")' "$OUT"
check "interfaz wlp3s0 con su IPv4" jqok 'any(.nodes[]; .id == "if:wlp3s0" and .kind == "interface" and (.label | contains("192.168.1.20")))' "$OUT"
check "el loopback no aparece" jqok '(any(.nodes[]; .id == "if:lo" or .id == "dev:lo") | not)' "$OUT"
check "gateway 192.168.1.1 unido a wlp3s0" \
  jqok 'any(.nodes[]; .id == "gw:192.168.1.1" and .kind == "gateway") and any(.edges[]; .from == "if:wlp3s0" and .to == "gw:192.168.1.1" and .kind == "route")' "$OUT"
check "DNS por enlace (resolvectl)" \
  jqok 'any(.edges[]; .from == "if:wlp3s0" and .to == "dns:192.168.1.1" and .kind == "dns") and any(.nodes[]; .id == "dns:2001:db8::1")' "$OUT"
check "Wi-Fi y Ethernet según nmcli" \
  jqok 'any(.nodes[]; .id == "dev:wlp3s0" and .kind == "wifi") and any(.nodes[]; .id == "dev:enp2s0" and .kind == "ethernet")' "$OUT"
check "dispositivos Bluetooth" jqok 'any(.nodes[]; .id == "bt:AA:BB:CC:DD:EE:FF" and .kind == "bluetooth" and .label == "Auriculares XM4")' "$OUT"
check "conexiones agrupadas por proceso (firefox x2)" \
  jqok 'any(.nodes[]; .id == "proc:firefox" and .label == "firefox (2)") and any(.edges[]; .from == "proc:firefox" and .to == "peer:142.250.184.14" and .kind == "tcp")' "$OUT"
check "IPv6 entre corchetes sin corchetes en el peer" jqok 'any(.nodes[]; .id == "peer:2606:4700::1111" and .kind == "remote")' "$OUT"
check "solo ESTAB (sshd LISTEN excluido)" jqok '(any(.nodes[]; .id == "proc:sshd") | not)' "$OUT"

echo "== sin fixtures de red (herramientas ausentes)"
VACIO="$TMP/vacio"; mkdir -p "$VACIO"
OUT2="$TMP/vacio.json"
check "fixtures vacíos: sale con 0" colector "$VACIO" "$OUT2"
check "fixtures vacíos: solo el nodo host" jqok '(.nodes | length) == 1 and (.edges | length) == 0' "$OUT2"

echo "== DNS desde /etc/resolv.conf (sin resolvectl)"
RC="$TMP/rc"; mkdir -p "$RC"
printf 'nameserver 9.9.9.9\nnameserver 10.0.0.1\n' > "$RC/resolv.conf"
OUT3="$TMP/rc.json"
check "resolv.conf: sale con 0" colector "$RC" "$OUT3"
check "resolv.conf: dns:9.9.9.9 unido al host" \
  jqok 'any(.edges[]; .from == "host" and .to == "dns:9.9.9.9" and .kind == "dns")' "$OUT3"

echo "== modo real con PATH mínimo"
REAL="$TMP/real.json"
check "sin fixtures termina con 0 y JSON válido" bash -c \
  "env -i PATH=/usr/bin:/bin bash '$COL' >'$REAL' 2>/dev/null && jq -e '.nodes and .edges' '$REAL' >/dev/null"

echo
if [ "$FALLOS" -eq 0 ]; then echo "graph: todo correcto"; else echo "graph: $FALLOS fallo(s)"; fi
[ "$FALLOS" -eq 0 ]
