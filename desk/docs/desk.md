# Módulo `desk`

Escritorio de Plasmid: barra superior de píldoras, paneles flotantes de cristal, carrusel de fondos, bloqueo y vista general de workspaces. Requiere `core`. Entra por defecto en los perfiles Estudiante y Completo (no en Mínimo). Fuente: `desk/` (`module.toml`, `packages.txt`, `qml/`, `bin/`, `dotfiles/`).

## Paneles

| Panel | Qué muestra | Cómo se abre |
|-------|-------------|--------------|
| Barra | espacios de trabajo, mini-reproductor, hora y tiempo, bandeja, red, volumen, batería | siempre visible |
| Centro (`center`) | reloj, calendario mensual, tiempo con arco de 24 h, medidores CPU/RAM/disco/temperatura | clic en hora o tiempo, `SUPER + C` |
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

## Límites conocidos

- **Cola de reproducción**: MPRIS no expone la cola de Spotify. La tarjeta "Recientes" guarda las últimas canciones vistas en la sesión. La cola real exige la Web API con OAuth.
- **Letras**: LRCLIB da tiempos por línea. El resaltado por palabra reparte el tiempo según la longitud de cada palabra: es una estimación.
- **Resolución**: el modo activo no se resalta en el panel de energía. `plasmid-display` devuelve `60Hz` y los modos llevan `60.00Hz`. Hay que normalizar el formato.
- **Wi-Fi y Bluetooth**: sin probar con hardware real.
- **Nada visual probado**: solo hay mocks HTML en `tools/preview/desk_mock.html`. Las APIs de Quickshell (`Hyprland.toplevels`, `ScreencopyView`, `PamContext`) y de Hyprland (`hl.layer_rule`) están marcadas `TODO-verificar-API`.
- **Barra duplicada**: la barra de Plasmid se solapa con la de Caelestia. Hay que desactivar la de Caelestia.
- **Tiempo de pantalla**: cuenta 1 s a la ventana activa sin detectar inactividad.

## Probar en el portátil

1. `./install.sh hw` y `./install.sh install --profile estudiante --dry-run` para ver el plan.
2. Instalar con `./install.sh install --profile estudiante`, cerrar sesión y entrar en Hyprland.
3. Revisar `~/.local/state/plasmid/lua-errors.log` y los mensajes de `qs` al arrancar.
4. Abrir cada panel con su atajo y comprobar que cierra con clic fuera.
5. Backends: `plasmid-net status`, `plasmid-eq get`, `plasmid-screentime day` y `plasmid-lyrics ARTISTA TÍTULO` deben devolver JSON válido.
6. Bloqueo (`SUPER + L`): probarlo con una TTY abierta (Ctrl+Alt+F3) por si PAM falla.
7. Probar también con batería, con `POWER_SAVE=1` y con `REDUCE_MOTION=1` en `~/.config/plasmid/config.env`.
