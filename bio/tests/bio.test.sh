#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo bio, en bash plano: ./bio/tests/bio.test.sh
# No instala nada: usa --dry-run y directorios temporales.
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FALLOS=0

ok()   { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; FALLOS=$((FALLOS + 1)); }
check() { # DESCRIPCION ORDEN...
  local desc=$1; shift
  if "$@"; then ok "$desc"; else fail "$desc"; fi
}
tiene()    { printf '%s\n' "$1" | grep -qx -- "$2"; }
no_tiene() { ! tiene "$@"; }

# componentes del hook directamente (fija PLASMID_HAS_NVIDIA, que install.sh detecta del hardware)
componentes_hook() { # MODO NVIDIA [PAQUETES]
  env PLASMID_ROOT="$ROOT" PLASMID_DRY=1 PLASMID_BIO_MODE="$1" PLASMID_HAS_NVIDIA="$2" \
      PLASMID_BIO_PACKAGES="${3:-}" bash "$ROOT/bio/hooks/install.sh" 2>&1 \
    | sed -n 's/.*\[bio\] modo=[^ ]* componentes: //p' | tr ' ' '\n' | sed '/^$/d'
}
# componentes a través de install.sh --dry-run
componentes_install() {
  "$ROOT/install.sh" install bio --dry-run --yes "$@" 2>&1 \
    | sed -n 's/.*\[bio\] modo=[^ ]* componentes: //p' | tr ' ' '\n' | sed '/^$/d'
}

echo "== modos (install.sh --dry-run)"
B=$(componentes_install --bio-mode basico)
for c in pixi python R samtools bcftools bedtools; do check "basico incluye $c" tiene "$B" "$c"; done
for c in igv rstudio cuda pymol; do check "basico no incluye $c" no_tiene "$B" "$c"; done

E=$(componentes_install --bio-mode estandar)
for c in rstudio jupyter docker apptainer nextflow snakemake igv fastqc multiqc; do check "estandar incluye $c" tiene "$E" "$c"; done
check "estandar no incluye pymol" no_tiene "$E" pymol

echo "== completo y CUDA (hook directo)"
C0=$(componentes_hook completo 0)
for c in pymol chimerax blast igv; do check "completo (sin NVIDIA) incluye $c" tiene "$C0" "$c"; done
check "completo con PLASMID_HAS_NVIDIA=0 no cuenta cuda" no_tiene "$C0" cuda
C1=$(componentes_hook completo 1)
check "completo con PLASMID_HAS_NVIDIA=1 incluye cuda" tiene "$C1" cuda

echo "== personalizado"
CU=$(componentes_install --bio-mode custom --bio-packages samtools,fastqc)
check "custom: exactamente samtools y fastqc" [ "$CU" = "$(printf 'samtools\nfastqc')" ]

echo "== plasmid-bio"
mkdir -p "$TMP/rt"
PB=$(env -i HOME="$TMP" PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$TMP/rt" \
     PLASMID_STATE_DIR="$TMP/st" PLASMID_RUNTIME_CONF="$TMP/config.env" \
     bash "$ROOT/bio/bin/plasmid-bio" status 2>&1)
RC=$?
check "plasmid-bio status responde (sin pixi en PATH)" [ "$RC" -eq 0 ]
contiene_txt() { [[ $1 == *"$2"* ]]; }
check "plasmid-bio status imprime cabecera" contiene_txt "$PB" "plasmid-bio status"

echo "== plasmid-slurm-watch"
mkdir -p "$TMP/bin"
printf '%s\n' '#!/usr/bin/env bash' 'echo "4242|prueba|RUNNING"' 'echo "4243|otra|PENDING"' > "$TMP/bin/squeue"
chmod +x "$TMP/bin/squeue"
env PATH="$TMP/bin:/usr/bin:/bin" XDG_RUNTIME_DIR="$TMP/rt" USER=tester \
    bash "$ROOT/bio/bin/plasmid-slurm-watch" --una-vez
check "slurm.json generado con squeue falso" grep -q '"id":"4242"' "$TMP/rt/plasmid/slurm.json"
check "slurm.json marca disponible true" grep -q '"disponible":true' "$TMP/rt/plasmid/slurm.json"

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
