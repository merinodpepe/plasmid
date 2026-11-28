# Módulo bio

Herramientas de bioinformática en user space. No añade repositorios de terceros:
apt solo usa repos oficiales de Ubuntu (`packages.txt`, con `?` los opcionales).

## Modos

| Modo | Contenido |
|------|-----------|
| `basico` | pixi, python, R, samtools, bcftools, bedtools |
| `estandar` | básico + RStudio, Jupyter, Docker (lazydocker incluido), Apptainer, Nextflow, Snakemake, IGV, fastqc, multiqc |
| `completo` | estándar + PyMOL, ChimeraX, BLAST (bases locales), CUDA (solo con NVIDIA) |
| `custom` | lista propia con `--bio-packages a,b,c` (o `PLASMID_BIO_PACKAGES`) |

Los componentes de cada modo están en `modes/*.txt`.

## Entornos pixi

Los manifiestos están en `pixi/` y se instalan en `~/.local/share/plasmid/pixi/<entorno>/`:

- `genomica`: samtools, bcftools, bedtools, fastqc, multiqc, nextflow, snakemake, jupyterlab, blast, python.
- `transcriptomica`: R, Bioconductor (DESeq2, edgeR, limma, tximport), salmon, STAR, HISAT2.
- `estructuras`: PyMOL open source, Biopython.
- `gpu`: toolkit CUDA de conda-forge (solo con `PLASMID_HAS_NVIDIA=1`; el driver lo pone el sistema).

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
plasmid-bio env <nombre>          # shell pixi en genomica|transcriptomica|estructuras|gpu
plasmid-bio active                # entorno activo (fichero $XDG_RUNTIME_DIR/plasmid/bio-env)
plasmid-bio envs                  # entornos instalados
plasmid-bio blastdb <nombre> [-y] # swissprot|pdbaa|nt|nr, comprueba espacio y pide confirmación
plasmid-bio status                # resumen; funciona aunque no haya pixi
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
y, si hay terminal y confirmas, los entornos pixi. Sin terminal los conserva y avisa.

## Pruebas

`./bio/tests/bio.test.sh` (usa `--dry-run` y un `squeue` falso; no instala nada).
