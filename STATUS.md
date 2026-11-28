# STATUS (fase 1 + extras)

## Hecho (validado estáticamente; `bash tests/run-all.sh` → 7/7 PASS)
- `install.sh` (install/add/remove/list/hw, --dry-run, backup, perfiles, detector RAM/GPU/disco/batería, modo ahorro).
- `core`: dotfiles Hyprland en Lua (con capa `api.lua`), kitty, tmux, matugen, greetd, awww, microtrackd (Rust, cargo test 5/5 + prueba de socket).
- `bio`: 4 modos, entorno `plasmid-bio` único y aislado (+estructuras, gpu) con gestor pixi/micromamba/conda, CLI `plasmid-bio`, SLURM watcher, widgets QML.
- `visual`: Spotify (MPRIS+cava), `plasmid-term`, `plasmid-proj`, Modo Programación (Super+P), dragón (3 niveles + preview en terminal), hélice de ADN (shaders validados con glslangValidator).
- `sec`: consentimiento (yad/zenity/gum), Kali en Distrobox, desactivado por defecto.
- Fase 2 estática: `layout` (editor de layout) y `graph` (grafo de conectividad).
- `iso/build.sh` (live-build): config generada y validada con --dry-run/--config-only; **ISO NO construida** (necesita root, ~15 GB y mirror 26.04; nombre de suite `resolute` sin verificar).
- **Fase diseño (módulo `desk`, instalado por defecto en Estudiante y Completo)**: barra superior de píldoras, panel central (reloj, calendario, tiempo con arco horario, medidores), tiempo de pantalla (microtrackd + SQLite), radial Wi-Fi/Bluetooth, ecualizador 10 bandas (EasyEffects), reproductor expandido (carátula, brillo del color dominante, letras LRCLIB, "Recientes"), carrusel de fondos + esquemas matugen, bloqueo (ext-session-lock + PAM), panel de energía/pantalla, overview de workspaces, estilo de ventanas (sombras, borde degradado, blur). `nala` instalado por el núcleo. Sintaxis QML validada con qmllint de PySide6 (sin módulos Quickshell); **nada visual visto** (solo mocks HTML en `tools/preview/desk_mock.html`).
- **Fase 3**: Zellij (sustituye tmux), proyectos Git/Cargo/.desk.json, métricas de teclado/ratón (panel InputStats, SUPER+I), Wacom (`plasmid-tablet`), lazydocker + widget, módulo `brand` (identidad Plasmid: os-release, Plymouth, GRUB, MOTD, tuigreet, fastfetch, tema matugen). `run-all`: 7/9 PASS; visual falla solo por falta de glslangValidator aquí y sec ya fallaba antes (6 casos, a revisar).
- Pendiente a propósito: gazehandd (seguimiento de mirada/manos).

- Probar: dragón rojo con CPU caliente (`stress-ng --cpu 0`) y ver cpu_temp en `echo "{\"cmd\":\"get\"}" | socat - UNIX:$XDG_RUNTIME_DIR/plasmid/microtrackd.sock`
## Probar en el portátil (nada visual se ha visto)
1. `./install.sh hw` y `./install.sh install --profile completo --dry-run` y luego real.
2. API Lua de Hyprland 0.55 (`TODO-verificar-API`; errores en `~/.local/state/plasmid/lua-errors.log`).
3. Que apt ofrezca Hyprland ≥0.55 y Quickshell; si no, docs/core.md (pasos sin verificar).
4. Compilación de shaders con `qsb` (qt6-shadertools) y render de dragón/hélice: aspecto, rendimiento, colores matugen, sintaxis de plantillas matugen.
5. QML sin `qmllint`: Spotify/cava, Background, widgets bio/slurm, layout, graph, IPC de Quickshell.
6. Arte del dragón (borrador) y vista previa del instalador.
7. URLs de RStudio/IGV/ChimeraX/Apptainer (`TODO-verificar-URL`), pixi envs, SLURM real.
8. `sec`: ventana de consentimiento y Kali en Distrobox.
9. Congelado por microtrackd con Hyprland real (cobertura, batería, reducir movimiento).

10. `desk`: atajos SUPER+C/T/N/E/M/X/Tab/Shift+W, bloqueo SUPER+L (PAM `password.conf`; ¡prueba con una TTY abierta por si falla!), APIs Quickshell (`Hyprland.toplevels`, `ScreencopyView`, `PamContext`, `IpcHandler`), `hl.layer_rule`, desactivar la barra de Caelestia para que no se duplique (clave de config sin verificar), `plasmid-eq` con EasyEffects, `plasmid-net` con nmcli/bluetoothctl, tiempo de pantalla tras unas horas de uso, `nala` instalado.

## Probar además (fase 3)
10. Zellij: flags de CLI, layouts y resurrección; URL del binario (`TODO-verificar-URL`).
11. Métricas: grupo `input` (`sudo usermod -aG input $USER`), `hyprctl cursorpos`, panel y píldora WPM.
12. Wacom: `plasmid-tablet map`, API Lua de tableta en Hyprland 0.55.
13. lazydocker: URL/versión, widget Docker.qml, grupo docker.
14. **brand en una VM primero**: Plymouth, GRUB, os-release tras `apt upgrade`, snapd, tuigreet. Revertir con `./install.sh remove brand`.
15. `sec` test: 6 fallos preexistentes; `glslangValidator` para visual.

## Publicar el repo
Repo git local en `plasmid/` (rama main). Crear el repo en GitHub (comprobar colisión del nombre) y: `git remote add origin <url> && git push -u origin main`.
Ver DECISIONS.md para decisiones con alternativa.

## Entorno bio (esta fase)
- Hecho: `bio/share/{mgr.sh,bio.sh,envs/*.yml}`, `--bio-manager`, `plasmid-bio run|hook|update|import|rebuild|kernels`, gancho `extra.yml`, tests con gestores falsos (118 ok).
- Probar en la VM/portátil: `./install.sh install bio --bio-manager X` para los 3 gestores (solver real, tiempos, espacio ~10-15 GB), `bioon`, RStudio con el R del entorno, kernels Jupyter, IGV/GATK con Java 17, Apptainer con AppArmor, URLs `TODO-verificar-URL`.
- Pendiente: el environment de Pepe (se pone en `extra.yml`); versiones pinneadas (`python=3.12`, `r-base=4.4`) por revisar con el solver real.

