# DECISIONS (para revisar al volver)

Formato: decisión — motivo — alternativa.

1. **microtrackd = demonio de estado del escritorio** (ventana activa, cobertura del fondo, batería, "reducir movimiento"; socket JSON-líneas en `$XDG_RUNTIME_DIR/plasmid/microtrackd.sock`). El contexto no lo definía; es lo que necesita el dragón para congelarse. Alternativa: que sea un tracker de actividad tipo ActivityWatch (fase posterior).
2. **"Cubierto" = fullscreen o ≥90 % del monitor tapado** (suma de áreas de ventanas del workspace activo). Alternativa: cualquier ventana presente.
3. **API Lua de Hyprland 0.55 no verificada** (sin Hyprland aquí). Todo pasa por `core/dotfiles/hypr/plasmid/api.lua` y cada submódulo se carga con `pcall` (errores a `~/.local/state/plasmid/lua-errors.log`). Buscar `TODO-verificar-API`.
4. **Caelestia sin fork todavía**: el hook clona upstream (`PLASMID_SHELL_REPO` para apuntar al fork propio) y Plasmid añade una **segunda instancia Quickshell** (`~/.config/quickshell/plasmid/core/shell.qml`) que carga `Module.qml` de cada plásmido. Evita parchear Caelestia (GPL-3.0). Alternativa: integrar los widgets dentro de los módulos de Caelestia.
5. **Fondos animados en capa `Bottom`** de wlr-layer-shell (encima de awww, bajo ventanas) con `ShaderEffect` de Quickshell (shaders `.qsb` compilados con `qsb`), no un demonio wgpu propio. Alternativa: demonio Rust con wgpu (más control, mucho más trabajo sin poder probar).
6. **Dragón**: glifos procedurales en el shader (no atlas de fuente) a partir de una máscara PNG 1 px = 1 celda (R densidad, G ojos, B emisor de humo) generada desde `visual/share/dragon.txt` con `tools/mkmask.py` (sin dependencias). El arte ASCII es un borrador mío: conviene que lo repases/redibujes. Nivel Apagado = texto estático (sin GPU).
7. **FPS**: el reloj de QML se actualiza a 4/12 FPS (dragón) y 30 (hélice); ShaderEffect solo repinta cuando cambia el uniform. Modo ahorro (hardware flojo): hélice desactivada, queda awww estático.
8. **Perfiles**: minimo=core; estudiante=core+bio (modo estándar); completo=core+bio+visual. `sec` nunca entra en un perfil. El módulo `visual` no está en Estudiante (el contexto solo lo pide en Completo).
9. **Hyprland/Quickshell en apt**: se instalan como paquetes opcionales (`?`); si Ubuntu 26.04 no trae 0.55+, el hook avisa y `docs/core.md` explica la compilación en user space. Alternativa: compilar siempre desde fuente. `awww` y `matugen` van por `cargo install --root ~/.local` (user space).
10. **Proyectos/terminales**: selector con `fzf` en un kitty flotante (clase `plasmid-picker`), no un widget QML. Alternativa: picker QML en Quickshell.
11. **Paquetes bio**: Apptainer, RStudio, IGV, ChimeraX por descarga a `~/.local/opt` (URLs marcadas `TODO-verificar-URL`); `docker.io` desde apt de Ubuntu; añadir al grupo docker es manual. Entorno `gpu.toml` extra para CUDA (conda-forge).
12. **Repo solo local** (sin remoto): ver STATUS.md para publicarlo. Comprobar colisión del nombre "Plasmid" antes de publicar.
13. **Dragón regenerado** con `tools/gen_dragon.py` (silueta rellena rasterizada); el borrador a mano no se leía como dragón. **GitHub**: la sesión no puede crear repos; pendiente que Pepe cree `plasmid` (privado recomendado) y haga push.
14. **Dragón = generador HTML de Pepe** (`tools/dragon_terror/`, canvas 232x103 -> ASCII con rampa+dither, versión espejo: cuello a la derecha, fuego a la izquierda). La máscara usa la rampa para la densidad y `visual/share/dragon.regions.json` (elipse del ojo, polígono del chorro) para los canales G/B; el shader anima el chorro. Regenerar: `NODE_PATH=$(npm root -g) node tools/dragon_terror/extract.js derecha visual/share/dragon.txt` (o `izquierda`). La rejilla 232x103 se estira a 16:9 (celdas casi cuadradas).
15. **Dragón v6 = imagen de referencia de Pepe** convertida con `tools/img2ascii.py` (240x108, rampa+Bayer, ganancia para que la tinta ≈50% cuente como blanco). Cabeza a la izquierda, chorro a la derecha (`fireDir=1`); regiones del ojo/chorro en `dragon.regions.json`. Sustituye al generador HTML (que sigue en `tools/dragon_terror/`).
16. **Dragón v7 = la imagen de referencia tal cual** (`visual/share/dragon-ref.png`, recorte 1920x1084 de la captura): Apagado la muestra estática; Ahorro/Completo la usan como textura (`dragonref.frag`) y solo animan ojo y chorro (polígono `JET` en el shader, fluye a la derecha). Sustituye a la conversión a rejilla de glifos (v6). `dragon.txt`/máscara quedan solo como arte de texto para la vista previa del instalador.
17. **Dragón v8 = ASCII real** (`tools/img2ascii_real.py`): reconstruye 233x94 caracteres de la captura (celda medida 11.42x16.04 px; elige por celda el glifo de la rampa con tinta/forma más cercana, no hay coincidencia exacta porque la fuente original es otra). El shader `dragonascii.frag` dibuja cada carácter desde un atlas de glifos (`dragon-atlas.png`) y un mapa de índices (`dragon-charmap.png`); respiración (desplazamiento suave de cabeza/cuello), ojo pulsante y chorro cuyos caracteres cambian con el flujo (solo Completo). Apagado = el mismo ASCII como texto estático. Sustituye a v7 (imagen como textura).

## 18. Dragón reactivo al sistema (calor/carga/RAM)
- microtrackd publica `cpu_temp` (máx. de hwmon/thermal, °C), `cpu_load`, `ram` (0..1, de /proc) y `heat` (45 °C=0 … 85 °C=1), sondeo cada 4 s, cuantizados para no saturar eventos.
- Shader: `heat` vira el fuego de amarillo pálido → naranja → rojo; `load` intensifica la llama; `ram` acelera el latido del ojo. Solo nivel Completo (el fuego no existe en Ahorro). Se congela igual que antes (freeze).
- Alternativa descartada: umbrales de temperatura configurables (se pueden añadir en config.env si hace falta).
14. **`nala` viene instalado** (lectura: frontend apt, paquete `nala?` del núcleo; el hook avisa si apt no lo ofrece). Alternativa: que además `install.sh` use nala para instalar; no se hizo para no depender de él.
15. **Módulo nuevo `desk`** (default=true; en perfiles Estudiante y Completo, no en Mínimo, que sigue siendo solo núcleo). Pepe pidió todo instalado salvo seguimiento de mirada/manos. Alternativa: meterlo en `core`.
16. **Barra propia de Plasmid** (segunda instancia Quickshell, como el resto) en vez de modificar Caelestia; hay que apagar la barra de Caelestia. Alternativa: forkear Caelestia y editar su `Bar.qml`.
17. **Tiempo de pantalla en microtrackd** (SQLite con `rusqlite` bundled, cuenta 1 s a la clase activa, sin detección de inactividad). Alternativa: ActivityWatch (más pesado). Mejora pendiente: detener la cuenta si no hay input (idle).
18. **Ecualizador = EasyEffects** (preset generado `plasmid-eq`), no filter-chain propio. Alternativa: `libpipewire-module-filter-chain` con `pw-cli` (más ligero, sin GUI de terceros).
19. **Letras: LRCLIB** (por línea; el resaltado por palabra se reparte por longitud, es estimado). **"Cola" = Recientes**: MPRIS no expone la cola de Spotify; la cola real exige Web API con OAuth.
20. **Bloqueo propio** (`WlSessionLock` + PAM) con `plasmid-lock` que cae a Caelestia si `desk` no está. Riesgo de bloqueo permanente si PAM falla: probar con TTY abierta.
21. **Zellij sustituye a tmux (CERRADA, decisión de Pepe 2026-11-28)**: `plasmid-term`/`plasmid-proj` sobre Zellij, layouts default/rust/bio, tema por matugen, resurrección de sesiones integrada (session_serialization). Binario en user space (TODO-verificar-URL, respaldo cargo).
22. **Radial de red**: `plasmid-net` propio (nmcli/bluetoothctl). El módulo `graph` no se reutiliza (es un grafo de conectividad, otro propósito).
23. **Mocks**: `tools/preview/desk_mock.html` es HTML estático, aproximación de diseño; no refleja el render real de Quickshell.


## 24. Métricas de entrada (solo contadores)
- microtrackd lee evdev (grupo `input`, sin sudo automático) y guarda contadores por minuto, mapa de calor de ratón (rejilla 48x27) y 14 zonas fijas de teclado; nunca códigos de tecla ni texto. `METRICS=off` y `purge`. La posición del ratón sale de `hyprctl cursorpos` (evdev solo da movimiento relativo). El tiempo de pantalla se detiene en idle (120 s).
## 25. Proyectos
- `plasmid-proj` autodetecta Git/Cargo/pixi/pyproject/package.json/Makefile; `.desk.json` opcional (name, layout, cmd). Riesgo: `cmd` se ejecuta al abrir un repo ajeno (documentado).
## 26. Wacom y Docker
- `plasmid-tablet` + `tablet.lua` (map_to_output, API Lua 0.55 sin verificar). lazydocker en user space con `bio` (estándar/completo), widget y SUPER+SHIFT+D.
## 27. Identidad Plasmid (módulo `brand`, en perfiles estudiante y completo)
- Toca /etc, /usr/share y /boot SOLO con confirmación explícita (sudo), reversible, con copia de respaldo y `BRAND_ROOT` para probar. Detalle en docs/brand.md.
- `os-release`: NAME/PRETTY_NAME=Plasmid pero se mantiene `ID=ubuntu`/`ID_LIKE=debian` para no romper apt ni do-release-upgrade; un hook `DPkg::Post-Invoke` (`/etc/apt/apt.conf.d/99plasmid-brand`) lo reaplica tras actualizar base-files.
- También: /etc/issue*, MOTD y noticias, snapd (solo si no hay snaps), Plymouth, GRUB (`/etc/default/grub.d/99-plasmid.cfg`, nunca /etc/default/grub), greetd. Riesgo: `GRUB_DISTRIBUTOR=Plasmid` puede crear otra entrada EFI en un grub-install posterior.
- Tema GTK/Qt/iconos/cursor por matugen (`plasmid-theme-apply`); fastfetch con logo propio. Probar primero en una VM.
## 28. Merge
- El módulo `desk` solo existía en el tar; se fusionó con los commits del dragón (v8) en un único historial.
## 29. Entorno bio separado del base + gestor elegible
- El entorno base (shell/sistema) NO es el bio. Un único entorno `plasmid-bio` (antes 3 por tema) con todo lo compatible; `estructuras` (Qt/PyMOL) y `gpu` aparte. Creación idempotente; nada se activa solo (`bioon`/`bioff`).
- Gestor por instalador (`--bio-manager`): **pixi por defecto** (rápido, `pixi.lock`), **micromamba** como alternativa (compatibilidad total con `environment.yml`/CLI conda, binario único), **conda** (Miniforge) para quien ya lo usa. Una sola fuente yml (`bio/share/envs/*.yml`); el `pixi.toml` se genera. Razón de no elegir uno solo: pixi no replica todo el flujo `conda env`, y micromamba sin lockfile es menos reproducible.
- Prioridad de canales estricta conda-forge > bioconda, sin `defaults` (condarc propio).
- Gancho para el environment de Pepe: `~/.config/plasmid/bio/extra.yml` / `plasmid-bio import`, se fusiona (gana el usuario). Riesgo: mezclar canales/versiones del yml del usuario puede romper el solver; `plasmid-bio rebuild` y `extra.yml.bak` ayudan.
- Alternativas descartadas: un entorno por tema (más solver, más disco, herramientas duplicadas); activar bio en `base` (rompe `apt`/Python del sistema).

