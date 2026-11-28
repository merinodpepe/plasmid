# Módulo bio

Herramientas de bioinformática en user space. No añade repositorios de terceros:
apt solo usa repos oficiales de Ubuntu (`packages.txt`, con `?` los opcionales).

## Modos

| Modo | Contenido |
|------|-----------|
| `basico` | gestor, python, R, samtools, bcftools, bedtools |
| `estandar` | básico + RStudio, Jupyter, Docker (lazydocker incluido), Apptainer, Nextflow, Snakemake, IGV, fastqc, multiqc |
| `completo` | estándar + PyMOL, ChimeraX, BLAST (bases locales), CUDA (solo con NVIDIA) |
| `custom` | lista propia con `--bio-packages a,b,c` (o `PLASMID_BIO_PACKAGES`) |

Los componentes de cada modo están en `modes/*.txt`.

## Entorno bioinformático (separado del base)

El entorno base de tu shell **no** es el bio: nada se activa solo. Existe un entorno aparte, `plasmid-bio`, ya construido y compatible (un solo Python 3.12, R 4.4, OpenJDK 17, un solo BLAS OpenBLAS, canales `conda-forge` > `bioconda` con prioridad estricta y sin `defaults`).
Se crea **solo si no existe** (idempotente): reinstalar no lo toca. Definición canónica: `share/envs/bio.yml` (yml de conda; para pixi se genera el `pixi.toml`).
Entornos aparte, por aislar Qt y CUDA: `estructuras` (PyMOL) y `gpu` (solo con NVIDIA).

Incluye (resumen): QC y recorte (fastqc, multiqc, fastp, cutadapt, trimmomatic), alineamiento (bwa, bwa-mem2, bowtie2, minimap2, hisat2, STAR), variantes (GATK4, picard, freebayes, vcftools, snpEff, bcftools), ensamblado (SPAdes, MEGAHIT, Flye, QUAST), RNA-seq (salmon, kallisto, subread, stringtie), filogenia (MAFFT, MUSCLE, trimAl, IQ-TREE, RAxML-NG, FastTree), homología (BLAST, DIAMOND, HMMER, Kraken2), datos (sra-tools, ncbi-datasets, seqkit, htslib), Nextflow, Snakemake, Python científico + JupyterLab y R/Bioconductor (DESeq2, edgeR, limma, tximport, clusterProfiler...).

## Gestor: pixi, micromamba o conda

`./install.sh install bio --bio-manager pixi|micromamba|conda` (o la pregunta del instalador). Se guarda en `BIO_MANAGER` de `config.env`.
- **pixi** (por defecto): rápido, lockfile reproducible (`pixi.lock`).
- **micromamba**: binario único, 100% compatible con `environment.yml` y comandos `conda`; raíz propia en `~/.local/share/plasmid/mamba`.
- **conda** (Miniforge): para quien ya trabaja con conda; no hace `conda init` ni activa `base`.
Todo en user space y con un `condarc` propio (`channel_priority: strict`, sin `defaults`).

## Activar el entorno

```
bioon [bio|estructuras|gpu]   # activa en esta shell (alias: bio)
bioff                         # desactiva
plasmid-bio env               # shell nueva con el entorno
plasmid-bio run -e bio CMD    # una orden dentro del entorno
```
El widget de shell "entorno activo" lee el mismo fichero (`bioon` y `plasmid-bio env` lo escriben). El bloque `bioon/bioff` se añade a `~/.bashrc`/`~/.zshrc` con marcas y se quita con `remove`.
Al activar: `RSTUDIO_WHICH_R` apunta al R del entorno, `R_LIBS_USER` es propio, `PYTHONNOUSERSITE=1`, `LC_ALL=C.UTF-8`, y bajo SLURM los hilos OpenMP/BLAS siguen `SLURM_CPUS_PER_TASK`. Kernels Jupyter registrados: "Plasmid bio (Python)" y "(R)".

## Tu propio environment (gancho)

Copia `~/.config/plasmid/bio/extra.example.yml` a `extra.yml`, o `plasmid-bio import tu_environment.yml`, y luego `plasmid-bio update`.
Se fusiona con `bio.yml` (si repites paquete, gana el tuyo; `channels`, `dependencies`, `- pip:` y `variables:`). `plasmid-bio rebuild` recrea desde cero. Con pixi, los pip de git (`git+https`) no se traducen: instálalos a mano.

## Apptainer y AppArmor

Ubuntu 24.04+ restringe los user namespaces sin privilegios (`kernel.apparmor_restrict_unprivileged_userns=1`): Apptainer sin root puede fallar. El instalador solo avisa; la solución (perfil AppArmor para `~/.local/opt/apptainer/...` o el sysctl) requiere root. Sin duplicados: no instales por apt samtools/R/Java; dentro de `bioon` mandan los del entorno.

## Herramientas descargadas

RStudio, IGV, ChimeraX y Apptainer se descargan en `~/.local/opt`. Las URL están al
principio de `hooks/install.sh` y están marcadas `TODO-verificar-URL`.
Docker necesita el paquete `docker.io` y, aparte, `sudo usermod -aG docker $USER` (requiere root).

## Gestor visual de Docker

- `lazydocker` (modos `estandar` y `completo`) se instala en `~/.local/bin` desde GitHub releases, sin root. Si la descarga falla y hay Go, se compila con `go install`. La URL y la versión (`LAZYDOCKER_VER`) están en `hooks/install.sh` marcadas `TODO-verificar-URL`. `./install.sh remove bio` lo borra.
- `plasmid-docker ui`: abre lazydocker en kitty con clase `plasmid-docker`. El atajo `Super + Shift + D` (`dotfiles/hypr/plasmid/docker.lua`) la abre como ventana flotante centrada.
- `plasmid-docker status`: JSON `{"running","containers","images","daemon_ok"}`. Si falta docker o no hay permiso, sale con ceros y avisa por stderr; siempre sale con 0.
- `plasmid-docker prune-hint`: cuenta contenedores parados e imágenes huérfanas y muestra los comandos de limpieza. No borra nada.
- Widget `qml/Docker.qml`: contenedores en marcha, actualizado cada 15 s. Un clic abre la UI.
- Requisitos: paquete `docker.io` (apt, opcional) y, una sola vez, `sudo usermod -aG docker $USER` seguido de reiniciar la sesión. No se hace automáticamente, porque requiere root.

## CLI `plasmid-bio`

```
plasmid-bio env <nombre>          # shell con el entorno (bio|estructuras|gpu)
plasmid-bio active                # entorno activo (fichero $XDG_RUNTIME_DIR/plasmid/bio-env)
plasmid-bio envs                  # entornos instalados
plasmid-bio blastdb <nombre> [-y] # swissprot|pdbaa|nt|nr, comprueba espacio y pide confirmación
plasmid-bio status                # resumen; funciona aunque no haya gestor
```

## Vigilancia SLURM

`plasmid-slurm-watch` (unidad de usuario `plasmid-slurm-watch.service`) cada 10 s escribe
`$XDG_RUNTIME_DIR/plasmid/slurm.json` y avisa con `notify-send` cuando un job desaparece
de la cola. Si no hay `squeue`, escribe `"disponible":false` y reintenta con backoff.

## Widgets Quickshell

`qml/BioEnv.qml` (entorno activo) y `qml/Slurm.qml` (contador y lista de jobs) leen los
ficheros anteriores. Estilo provisional.

## Desinstalar

`./install.sh remove bio` borra los ficheros registrados, las herramientas de `~/.local/opt`
y, si hay terminal y confirmas, los entornos. Sin terminal los conserva y avisa.

## Pruebas

`./bio/tests/bio.test.sh` (usa `--dry-run` y un `squeue` falso; no instala nada).
