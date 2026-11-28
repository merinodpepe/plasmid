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
14. **`nala` viene instalado** (lectura: frontend apt, paquete `nala?` del núcleo; el hook avisa si apt no lo ofrece). Alternativa: que además `install.sh` use nala para instalar; no se hizo para no depender de él.
15. **Módulo nuevo `desk`** (default=true; en perfiles Estudiante y Completo, no en Mínimo, que sigue siendo solo núcleo). Pepe pidió todo instalado salvo seguimiento de mirada/manos. Alternativa: meterlo en `core`.
16. **Barra propia de Plasmid** (segunda instancia Quickshell, como el resto) en vez de modificar Caelestia; hay que apagar la barra de Caelestia. Alternativa: forkear Caelestia y editar su `Bar.qml`.
17. **Tiempo de pantalla en microtrackd** (SQLite con `rusqlite` bundled, cuenta 1 s a la clase activa, sin detección de inactividad). Alternativa: ActivityWatch (más pesado). Mejora pendiente: detener la cuenta si no hay input (idle).
18. **Ecualizador = EasyEffects** (preset generado `plasmid-eq`), no filter-chain propio. Alternativa: `libpipewire-module-filter-chain` con `pw-cli` (más ligero, sin GUI de terceros).
19. **Letras: LRCLIB** (por línea; el resaltado por palabra se reparte por longitud, es estimado). **"Cola" = Recientes**: MPRIS no expone la cola de Spotify; la cola real exige Web API con OAuth.
20. **Bloqueo propio** (`WlSessionLock` + PAM) con `plasmid-lock` que cae a Caelestia si `desk` no está. Riesgo de bloqueo permanente si PAM falla: probar con TTY abierta.
21. **Zellij vs tmux**: se mantiene tmux (decisión de Pepe pendiente en otro hilo); no se reescribió nada.
22. **Radial de red**: `plasmid-net` propio (nmcli/bluetoothctl). El módulo `graph` no se reutiliza (es un grafo de conectividad, otro propósito).
23. **Mocks**: `tools/preview/desk_mock.html` es HTML estático, aproximación de diseño; no refleja el render real de Quickshell.

