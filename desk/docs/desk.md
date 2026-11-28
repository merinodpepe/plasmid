# Módulo `desk`

Escritorio de Plasmid: barra superior de píldoras, paneles flotantes de cristal, carrusel de fondos, bloqueo y vista general de workspaces. Requiere `core`. Entra por defecto en los perfiles Estudiante y Completo (no en Mínimo). Fuente: `desk/` (`module.toml`, `packages.txt`, `qml/`, `bin/`, `dotfiles/`).

## Paneles

| Panel | Qué muestra | Cómo se abre |
|-------|-------------|--------------|
| Barra | espacios de trabajo, mini-reproductor, hora y tiempo, bandeja, red, volumen, batería | siempre visible |
| Centro (`center`) | reloj, calendario mensual, tiempo con arco de 24 h, medidores CPU/RAM/disco/temperatura | clic en hora o tiempo, `SUPER + C` |
| Métricas de entrada (`input`) | PPM actual, WPM pico, teclas/clics/scroll, actividad por horas, mapa de calor del ratón y zonas del teclado (solo contadores) | `SUPER + I` |
| Tiempo de pantalla (`screentime`) | barras de 7 días, mapa de calor de 4 semanas, uso por hora, ranking de apps | `SUPER + T` |
| Red (`net`) | radial con la conexión activa y las redes Wi-Fi o dispositivos Bluetooth cercanos; clic para conectar | `SUPER + N` |
| Ecualizador (`eq`) | 10 bandas (31 Hz a 16 kHz, ±12 dB) y presets | `SUPER + E`, o clic en el volumen |
| Reproductor (`player`) | carátula, controles, letras sincronizadas, ecualizador y "Recientes" | `SUPER + M`, o clic en la pastilla de música |
| Fondos (`wallpapers`) | carrusel de fondos y esquema de color de matugen | `SUPER + SHIFT + W` |
| Energía (`power`) | batería, brillo, volumen, perfil de energía, resolución, bloquear/suspender/reiniciar/apagar | `SUPER + X`, o clic en la batería |
| Overview (`overview`) | workspaces 3×3 con miniaturas de ventanas | `SUPER + Tab` |
| Bloqueo | pantalla de bloqueo (ext-session-lock + PAM) | `SUPER + L` (módulo core) |

## Atajos

| Tecla | Acción |
|-------|--------|
| `SUPER + C` | panel central |
| `SUPER + T` | tiempo de pantalla |
| `SUPER + I` | métricas de teclado y ratón |
| `SUPER + N` | red (Wi-Fi / Bluetooth) |
| `SUPER + E` | ecualizador |
| `SUPER + M` | reproductor expandido |
| `SUPER + SHIFT + W` | carrusel de fondos |
| `SUPER + X` | energía y pantalla |
| `SUPER + Tab` | overview de workspaces |
| `SUPER + L` | bloqueo |
| `Esc` | cierra el overview |
| `SUPER + Escape` | cierra el panel abierto |

Los paneles también se cierran al hacer clic fuera. Esc solo cierra el overview: los demás paneles no capturan Esc.

## Backends y dependencias

- **microtrackd** (core): ventana activa, batería y tiempo de pantalla. `plasmid-screentime` habla con su socket con `socat`.
- **NetworkManager** (`nmcli`) para Wi-Fi y **BlueZ** (`bluetoothctl`) para Bluetooth: `plasmid-net`.
- **EasyEffects** sobre PipeWire: `plasmid-eq` genera el preset `plasmid-eq` y lo carga.
- **hyprctl** (resolución y overview) y **brightnessctl** (brillo): `plasmid-display`.
- **power-profiles-daemon** (`powerprofilesctl`) para el perfil de energía; `systemctl` para suspender, reiniciar y apagar.
- **curl**: letras de LRCLIB (`plasmid-lyrics`), tiempo de Open-Meteo (`plasmid-weather`; sin `WEATHER_LAT`/`WEATHER_LON` usa la IP vía ipapi.co) y carátulas remotas.
- **ImageMagick**: color dominante de la carátula (`plasmid-cover-color`).
- **awww** y **matugen** (core): fondos y paleta de colores.
- Paquetes: `desk/packages.txt`. Opcionales: `easyeffects`, `power-profiles-daemon`. Listados pero sin uso en los scripts actuales: `playerctl`, `lm-sensors`.

## Métricas de teclado y ratón (microtrackd)

**Privacidad: solo contadores.** Nunca se guardan teclas, texto, códigos de tecla individuales ni secuencias. Qué hay en `~/.local/share/plasmid/input.db`:

- `input_minute(day, hour, minute, keys, clicks, scroll, mouse_px)`: totales por minuto.
- `heat_mouse(day, gx, gy, n)`: posición del puntero agregada en una rejilla gruesa de 48x27 (solo si se movió, ~2 muestras/s).
- `heat_keys(day, zone, n)`: pulsaciones por una de 14 zonas fijas (4 filas x 3 tercios, espacio y otras). Cada zona agrupa varias teclas, no se puede recuperar cuál.

El código de tecla se convierte en zona en el acto y se descarta. Un test de `cargo test` (`schema_has_no_keycodes_or_text`) comprueba que el esquema no tiene columnas de tecla ni texto. No se agarra el dispositivo (sin EVIOCGRAB): no se intercepta ni altera nada.

- **Desactivar**: `METRICS=off` en `~/.config/plasmid/config.env` (se aplica en pocos segundos; el estado pasa a `input:"off"`).
- **Borrar todo**: `plasmid-input purge` (comando de socket `{"cmd":"purge"}`; también vacía lo pendiente en memoria).
- **PPM/WPM**: PPM = pulsaciones de los últimos 60 s (media móvil); WPM = PPM/5; el pico es el mejor minuto del rango / 5.
- **Socket**: `{"cmd":"input_stats","range":"today|week"}`, `{"cmd":"heatmap","kind":"mouse|keys","range":"today|week"}`, `{"cmd":"purge"}`. El estado (`get`/eventos) incluye `ppm` (redondeado a 5), `idle` e `input` (`on|off|sin-permiso|sin-dispositivos`). Consulta: `plasmid-input stats [today|week]`, `plasmid-input heatmap mouse|keys [today|week]` (`PLASMID_INPUT_FIXTURES=DIR` lee JSON de DIR en pruebas).
- **Permisos**: la fuente es `evdev` sobre `/dev/input/event*`, que exige el grupo `input`. El instalador no usa sudo: ejecútalo tú, `sudo usermod -aG input "$USER"`, y cierra sesión. Sin permiso, microtrackd sigue funcionando, avisa por stderr y publica `input:"sin-permiso"` (el panel muestra la instrucción). Alternativa sin grupo `input`: `libinput debug-events` (también requiere el grupo `input` o root, así que no la usa el demonio; sirve para comprobar que el hardware emite eventos).
- **Mapa del ratón**: la posición viene de `hyprctl cursorpos` normalizada al monitor bajo el puntero.

## Límites conocidos

- **Cola de reproducción**: MPRIS no expone la cola de Spotify. La tarjeta "Recientes" guarda las últimas canciones vistas en la sesión. La cola real exige la Web API con OAuth.
- **Letras**: LRCLIB da tiempos por línea. El resaltado por palabra reparte el tiempo según la longitud de cada palabra: es una estimación.
- **Resolución**: el modo activo no se resalta en el panel de energía. `plasmid-display` devuelve `60Hz` y los modos llevan `60.00Hz`. Hay que normalizar el formato.
- **Wi-Fi y Bluetooth**: sin probar con hardware real.
- **Nada visual probado**: solo hay mocks HTML en `tools/preview/desk_mock.html`. Las APIs de Quickshell (`Hyprland.toplevels`, `ScreencopyView`, `PamContext`) y de Hyprland (`hl.layer_rule`) están marcadas `TODO-verificar-API`.
- **Barra duplicada**: la barra de Plasmid se solapa con la de Caelestia. Hay que desactivar la de Caelestia.
- **Tiempo de pantalla**: cuenta 1 s a la ventana activa. Si hay métricas de entrada activas y no hay teclado ni ratón durante `IDLE_SECS` (120 s por defecto, `IDLE_SECS=` en `config.env`), el estado trae `idle=true` y el contador se detiene. Sin permiso a `/dev/input` o con `METRICS=off` no se puede detectar inactividad y cuenta como antes.

## Probar en el portátil

1. `./install.sh hw` y `./install.sh install --profile estudiante --dry-run` para ver el plan.
2. Instalar con `./install.sh install --profile estudiante`, cerrar sesión y entrar en Hyprland.
3. Revisar `~/.local/state/plasmid/lua-errors.log` y los mensajes de `qs` al arrancar.
4. Abrir cada panel con su atajo y comprobar que cierra con clic fuera.
5. Backends: `plasmid-net status`, `plasmid-eq get`, `plasmid-screentime day`, `plasmid-input stats` y `plasmid-lyrics ARTISTA TÍTULO` deben devolver JSON válido.
6. Bloqueo (`SUPER + L`): probarlo con una TTY abierta (Ctrl+Alt+F3) por si PAM falla.
7. Probar también con batería, con `POWER_SAVE=1` y con `REDUCE_MOTION=1` en `~/.config/plasmid/config.env`.
