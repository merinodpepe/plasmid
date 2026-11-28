#!/usr/bin/env bash
# shellcheck shell=bash
# Ejecuta todas las suites: tests/*.test.sh, bio/tests, graph/tests y sec/tests (si existen).
# Imprime una línea PASS/FAIL por suite. Con VERBOSE=1 muestra también la salida completa de cada una.
# Sale con 1 si alguna suite falla.
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SALIDA=$(mktemp)
trap 'rm -f "$SALIDA"' EXIT

total=0; fallos=0
for suite in "$ROOT"/tests/*.test.sh "$ROOT"/bio/tests/*.test.sh "$ROOT"/sec/tests/*.test.sh "$ROOT"/graph/tests/*.test.sh "$ROOT"/desk/tests/*.test.sh "$ROOT"/brand/tests/*.test.sh; do
  [ -f "$suite" ] || continue
  rel=${suite#"$ROOT"/}
  if bash "$suite" >"$SALIDA" 2>&1; then
    estado=PASS
  else
    estado=FAIL; fallos=$((fallos + 1))
  fi
  total=$((total + 1))
  printf '%-4s %s\n' "$estado" "$rel"
  [ "${VERBOSE:-0}" = 1 ] && sed 's/^/     | /' "$SALIDA"
done

[ "$total" -gt 0 ] || { echo "no se encontraron suites" >&2; exit 1; }
echo "Total: $total suites, $((total - fallos)) PASS, $fallos FAIL"
[ "$fallos" -eq 0 ]
