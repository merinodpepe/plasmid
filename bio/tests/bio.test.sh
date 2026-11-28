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

echo "== lazydocker (install.sh y modos)"
no_contiene_txt() { [[ $1 != *"$2"* ]]; }
check "estandar incluye lazydocker" tiene "$E" lazydocker
check "completo incluye lazydocker" tiene "$C0" lazydocker
check "basico no incluye lazydocker" no_tiene "$B" lazydocker
LD=$(env PLASMID_ROOT="$ROOT" PLASMID_DRY=1 PLASMID_BIO_MODE=custom PLASMID_BIO_PACKAGES=lazydocker \
     bash "$ROOT/bio/hooks/install.sh" 2>&1)
check "install.sh reconoce lazydocker (sin aviso de desconocido)" no_contiene_txt "$LD" "desconocido"
check "dry-run de lazydocker descarga desde GitHub releases" contiene_txt "$LD" "github.com/jesseduffield/lazydocker/releases"

echo "== plasmid-docker (docker, kitty y lazydocker falsos)"
PD="$ROOT/bio/bin/plasmid-docker"
BASH_BIN=$(command -v bash)
FD="$TMP/fakedocker"; mkdir -p "$FD" "$TMP/vacio" "$TMP/sinld"
cat > "$FD/docker" <<'SH'
#!/usr/bin/env bash
# docker falso: info según FAKE_DOCKER_INFO; listados con los números FAKE_DOCKER_*
cuenta() { local i; for ((i = 1; i <= $1; i++)); do echo "id$i"; done; }
case $1 in
  info)
    case ${FAKE_DOCKER_INFO:-ok} in
      ok) exit 0;;
      denied) echo "permission denied while trying to connect to the Docker daemon socket" >&2; exit 1;;
      *) echo "Cannot connect to the Docker daemon" >&2; exit 1;;
    esac;;
  ps) if [[ $* == *-aq* ]]; then cuenta "${FAKE_DOCKER_ALL:-0}"; else cuenta "${FAKE_DOCKER_RUNNING:-0}"; fi;;
  images) if [[ $* == *dangling* ]]; then cuenta "${FAKE_DOCKER_DANGLING:-0}"; else cuenta "${FAKE_DOCKER_IMAGES:-0}"; fi;;
esac
exit 0
SH
# shellcheck disable=SC2016  # $* y $LOG_LLAMADAS se expanden al ejecutar el falso, no aquí
printf '#!/usr/bin/env bash\necho "kitty $*" >> "$LOG_LLAMADAS"\n' > "$FD/kitty"
# shellcheck disable=SC2016
printf '#!/usr/bin/env bash\necho "lazydocker $*" >> "$LOG_LLAMADAS"\n' > "$FD/lazydocker"
chmod +x "$FD/docker" "$FD/kitty" "$FD/lazydocker"
cp "$FD/kitty" "$TMP/sinld/kitty"; chmod +x "$TMP/sinld/kitty"
DLOG="$TMP/docker-llamadas.log"
tiene_linea_re() { printf '%s\n' "$1" | grep -Eq -- "$2"; }

S1=$(FAKE_DOCKER_INFO=ok FAKE_DOCKER_RUNNING=2 FAKE_DOCKER_ALL=3 FAKE_DOCKER_IMAGES=4 FAKE_DOCKER_DANGLING=1 \
     PATH="$FD:/usr/bin:/bin" "$BASH_BIN" "$PD" status 2>"$TMP/pd1.err"); RC=$?
check "status con docker: rc 0" [ "$RC" -eq 0 ]
check "status JSON: running=2" contiene_txt "$S1" '"running":2'
check "status JSON: containers=3" contiene_txt "$S1" '"containers":3'
check "status JSON: images=4" contiene_txt "$S1" '"images":4'
check "status JSON: daemon_ok=true" contiene_txt "$S1" '"daemon_ok":true'

S2=$(FAKE_DOCKER_INFO=denied PATH="$FD:/usr/bin:/bin" "$BASH_BIN" "$PD" status 2>"$TMP/pd2.err")
check "sin permiso: ceros y daemon_ok=false" contiene_txt "$S2" '"running":0,"containers":0,"images":0,"daemon_ok":false'
check "sin permiso: aviso del grupo docker en stderr" grep -q 'grupo docker' "$TMP/pd2.err"

S3=$(PATH="$TMP/vacio" "$BASH_BIN" "$PD" status 2>"$TMP/pd3.err"); RC=$?
check "sin docker: status sale con rc 0" [ "$RC" -eq 0 ]
check "sin docker: ceros y daemon_ok=false" contiene_txt "$S3" '"running":0,"containers":0,"images":0,"daemon_ok":false'
check "sin docker: aviso de instalación en stderr" grep -q 'docker no instalado' "$TMP/pd3.err"

P=$(FAKE_DOCKER_ALL=3 FAKE_DOCKER_RUNNING=2 FAKE_DOCKER_DANGLING=1 PATH="$FD:/usr/bin:/bin" "$BASH_BIN" "$PD" prune-hint 2>&1)
check "prune-hint: 1 contenedor parado" tiene_linea_re "$P" 'Contenedores parados: +1$'
check "prune-hint: 1 imagen huérfana" tiene_linea_re "$P" 'Imágenes huérfanas: +1$'

: > "$DLOG"
LOG_LLAMADAS="$DLOG" PATH="$FD:/usr/bin:/bin" "$BASH_BIN" "$PD" ui >/dev/null 2>&1
check "ui abre kitty con clase plasmid-docker y lazydocker" grep -qF 'kitty --class plasmid-docker -e lazydocker' "$DLOG"
PATH="$TMP/sinld" "$BASH_BIN" "$PD" ui >/dev/null 2>&1; RC=$?
check "ui sin lazydocker -> rc distinto de 0" [ "$RC" -ne 0 ]

echo "== widgets y atajo Hyprland"
DK="$ROOT/bio/dotfiles/hypr/plasmid/docker.lua"
check "docker.lua: sintaxis Lua correcta" luac5.4 -p "$DK"
check "docker.lua: SUPER + SHIFT + D abre plasmid-docker ui" grep -qF 'api.bind("SUPER + SHIFT + D", d.exec("plasmid-docker ui"))' "$DK"
check "Module.qml registra Docker {}" grep -q 'Docker {}' "$ROOT/bio/qml/Module.qml"
check "Docker.qml llama a plasmid-docker ui al hacer clic" grep -qF '"plasmid-docker", "ui"' "$ROOT/bio/qml/Docker.qml"


echo "== entorno bio aislado: contenido del yml"
BY="$ROOT/bio/share/envs/bio.yml"
for t in fastp cutadapt bwa-mem2 minimap2 bowtie2 htslib picard gatk4 vcftools sra-tools ncbi-datasets-cli mafft iqtree diamond kraken2 seqkit samtools bcftools bedtools fastqc multiqc nextflow snakemake ipykernel r-irkernel openjdk=17 r-base=4.4 python=3.12; do
  check "bio.yml incluye $t" grep -qE -- "^  - $t( |$|=)" "$BY"
done
check "bio.yml: canales conda-forge y bioconda, sin defaults" bash -c "grep -q '^  - conda-forge' '$BY' && grep -q '^  - bioconda' '$BY' && ! grep -qE '^  - defaults' '$BY'"
check "bio.yml: un solo openjdk y un solo r-base" bash -c "[ \$(grep -c '^  - openjdk' '$BY') = 1 ] && [ \$(grep -c '^  - r-base' '$BY') = 1 ]"
check "bio.yml: PYTHONNOUSERSITE=1" grep -q 'PYTHONNOUSERSITE: "1"' "$BY"

echo "== mgr.sh: fusión con tu extra.yml y conversión a pixi"
printf '%s\n' 'name: pepe' 'channels:' '  - conda-forge' '  - mi-canal' 'dependencies:' '  - samtools=1.20' '  - mi-tool>=2,<3' '  - pip:' '    - foo==1.0' 'variables:' '  FOO: "bar"' > "$TMP/extra.yml"
CY="$TMP/compilado.yml"
mgr() { env -i HOME="$TMP" PATH=/usr/bin:/bin PLASMID_STATE_DIR="$TMP/st" PLASMID_RUNTIME_CONF="$TMP/config.env" \
        PLASMID_BIO_EXTRA="$TMP/extra.yml" PLASMID_BIO_SHARE="$ROOT/bio/share" "$@"; }
mgr bash -c "source '$ROOT/bio/share/mgr.sh'; mg_compile bio '$CY'"
check "extra: paquete nuevo añadido" grep -q '^  - mi-tool>=2,<3' "$CY"
check "extra: gana tu versión (samtools=1.20) y no se duplica" bash -c "[ \$(grep -c '^  - samtools' '$CY') = 1 ] && grep -q '^  - samtools=1.20' '$CY'"
check "extra: canal nuevo después de bioconda" bash -c "sed -n '/^channels:/,/^dependencies:/p' '$CY' | tr -d '\n ' | grep -q 'conda-forge-bioconda-mi-canal'"
check "extra: sección pip y variables" bash -c "grep -q '    - foo==1.0' '$CY' && grep -q 'FOO: \"bar\"' '$CY' && grep -q 'LC_ALL' '$CY'"
PT=$(mgr bash -c "source '$ROOT/bio/share/mgr.sh'; mg_to_pixi '$CY'")
check "pixi: =1.20 -> \"1.20.*\"" contiene_txt "$PT" 'samtools = "1.20.*"'
check "pixi: libblas con build openblas" contiene_txt "$PT" 'libblas = { version = "*", build = "*openblas" }'
check "pixi: rango se conserva" contiene_txt "$PT" 'mi-tool = ">=2,<3"'
check "pixi: tabla pypi" contiene_txt "$PT" '[pypi-dependencies]'
check "pixi: tabla activation.env" contiene_txt "$PT" '[activation.env]'
check "pixi: canales en orden" contiene_txt "$PT" 'channels = ["conda-forge", "bioconda", "mi-canal"]'

echo "== selector de gestor + idempotencia (gestores falsos)"
for M in pixi micromamba conda; do
  O=$("$ROOT/install.sh" install bio --dry-run --yes --bio-manager "$M" 2>&1)
  check "dry-run con --bio-manager $M" contiene_txt "$O" "gestor de entornos: $M"
  check "$M: config BIO_MANAGER=$M" contiene_txt "$O" "config BIO_MANAGER=$M"
done
check "gestor inválido falla" bash -c "! '$ROOT/install.sh' install bio --dry-run --yes --bio-manager mamba2 >/dev/null 2>&1"
O=$("$ROOT/install.sh" install bio --dry-run --yes 2>&1)
check "gestor por defecto: pixi" contiene_txt "$O" "gestor de entornos: pixi"

FB="$TMP/fb"; mkdir -p "$FB" "$TMP/st/pixi/bio/.pixi/envs/default/conda-meta"
for x in pixi micromamba conda; do
  printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG_MGR"\nif [ "$1" = shell-hook ]; then echo "export FAKE_ACTIVO=1"; fi\n' "$x" > "$FB/$x"; chmod +x "$FB/$x"
done
LM="$TMP/mgr.log"; : > "$LM"
mgrf() { env -i HOME="$TMP" PATH="$FB:/usr/bin:/bin" LOG_MGR="$LM" PLASMID_STATE_DIR="$TMP/st" PLASMID_RUNTIME_CONF="$TMP/config.env" \
         PLASMID_BIO_EXTRA="$TMP/extra.yml" PLASMID_BIO_SHARE="$ROOT/bio/share" "$@"; }
mgrf PLASMID_BIO_MANAGER=pixi bash -c "source '$ROOT/bio/share/mgr.sh'; mg_env_create bio" >/dev/null 2>&1
check "pixi: entorno existente -> no se invoca el gestor (idempotente)" bash -c "! grep -q install '$LM'"
mgrf PLASMID_BIO_MANAGER=pixi bash -c "source '$ROOT/bio/share/mgr.sh'; mg_env_create estructuras" >/dev/null 2>&1
check "pixi: entorno inexistente -> pixi install" grep -q 'pixi install --manifest-path' "$LM"
check "pixi: pixi.toml generado" [ -s "$TMP/st/pixi/estructuras/pixi.toml" ]
: > "$LM"
mgrf PLASMID_BIO_MANAGER=micromamba bash -c "source '$ROOT/bio/share/mgr.sh'; mg_env_create bio" >/dev/null 2>&1
check "micromamba: create estricto (--override-channels)" grep -q 'micromamba create -y -n plasmid-bio -f .* --override-channels' "$LM"
mkdir -p "$TMP/st/mamba/envs/plasmid-bio/conda-meta"; : > "$LM"
mgrf PLASMID_BIO_MANAGER=micromamba bash -c "source '$ROOT/bio/share/mgr.sh'; mg_env_create bio" >/dev/null 2>&1
check "micromamba: entorno existente -> no se recrea" bash -c "! grep -q create '$LM'"
: > "$LM"
mgrf PLASMID_BIO_MANAGER=conda bash -c "source '$ROOT/bio/share/mgr.sh'; mg_env_create bio" >/dev/null 2>&1
check "conda: env create desde yml" grep -q 'conda env create -y -n plasmid-bio -f' "$LM"
mgrf bash -c "source '$ROOT/bio/share/mgr.sh'; mg_write_rc"
check "condarc: prioridad estricta" grep -q 'channel_priority: strict' "$TMP/st/bio/condarc"
check "condarc: sin auto-activar base" grep -q 'auto_activate_base: false' "$TMP/st/bio/condarc"

echo "== plasmid-bio: hook, run, import y shell"
HK=$(mgrf PLASMID_BIO_MANAGER=pixi bash "$ROOT/bio/bin/plasmid-bio" hook bio bash 2>&1)
check "hook pixi: shell-hook del manifiesto de bio" contiene_txt "$HK" "shell-hook --shell bash --manifest-path"
check "hook: RSTUDIO_WHICH_R apunta al R del entorno" contiene_txt "$HK" 'RSTUDIO_WHICH_R="${CONDA_PREFIX:-}/bin/R"'
check "hook: hilos OpenMP/BLAS siguen a SLURM" contiene_txt "$HK" 'SLURM_CPUS_PER_TASK'
RO=$(mgrf PLASMID_BIO_MANAGER=pixi bash "$ROOT/bio/bin/plasmid-bio" run -e bio bash -c 'echo ${FAKE_ACTIVO:-no}' 2>&1)
check "run ejecuta dentro del entorno activado" [ "$RO" = 1 ]
: > "$LM"
mgrf PLASMID_BIO_MANAGER=pixi bash "$ROOT/bio/bin/plasmid-bio" import "$TMP/extra.yml" >/dev/null 2>&1
check "import: lanza la actualización" grep -q 'pixi install' "$LM"
echo x > "$TMP/malo.yml"
mgrf PLASMID_BIO_MANAGER=pixi bash "$ROOT/bio/bin/plasmid-bio" import "$TMP/malo.yml" >/dev/null 2>&1; RC=$?
check "import rechaza ficheros sin paquetes" [ "$RC" -ne 0 ]
SH=$(env -i HOME="$TMP" PATH="/usr/bin:/bin" bash -c ". '$ROOT/bio/share/bio.sh'; echo \"[\${PLASMID_BIO_ENV:-}] \$PATH\"; type -t bioon; type -t bioff")
check "bio.sh solo define funciones: no activa nada" contiene_txt "$SH" "[] /usr/bin:/bin"
check "bio.sh define bioon y bioff" contiene_txt "$SH" "function"

echo
if [ "$FALLOS" -eq 0 ]; then echo "OK: todas las pruebas pasan"; else echo "FALLOS: $FALLOS"; fi
[ "$FALLOS" -eq 0 ]
