# Módulo `core`

Base de Plasmid: Hyprland (configuración en Lua), la shell Caelestia, dotfiles y el demonio `microtrackd`. Es obligatorio: todos los demás módulos lo requieren, y `./install.sh remove core` falla mientras haya otros módulos instalados.

## Qué instala

Fuente: `core/` (ver `core/module.toml`, `core/packages.txt`, `core/hooks/install.sh`).

| Elemento | Destino | Notas |
|----------|---------|-------|
| Paquetes (apt, solo repos oficiales de Ubuntu) | sistema | `greetd`, `kitty`, `fzf`, `zoxide`, `git`, `curl`, `jq`, `socat`, `libnotify-bin`, `pipewire`, `wireplumber`, `xwayland`, `polkitd`, `pciutils`, `build-essential`, `pkg-config`, `cargo`. Opcionales (`?`): `hyprland`, `quickshell`, `tuigreet`, `libwacom-bin`, `xdg-desktop-portal-hyprland`, `qt6-base-dev`, `qt6-declarative-dev`, `qt6-shadertools-dev` |
| `dotfiles/hypr/` | `~/.config/hypr/` | `hyprland.lua` carga los submódulos `plasmid.*` con `pcall` |
| `dotfiles/kitty`, `dotfiles/zellij`, `dotfiles/matugen` | `~/.config/` | colores de matugen para kitty y el tema `plasmid` de Zellij (`zellij/themes/plasmid.kdl`, lo escribe matugen) |
| `zellij` (binario) | `~/.local/bin/zellij` | `hooks/install.sh`: descarga el binario oficial de GitHub Releases (URL `TODO-verificar-URL` en el hook, sobrescribible con `PLASMID_ZELLIJ_URL`); si falla, `cargo install --locked zellij` |
| `dotfiles/greetd/config.toml` | `/etc/greetd/config.toml` | solo en el hook, con `sudo`; `greetd.service` se activa |
| `qml/` | `~/.config/quickshell/plasmid/core/` | `shell.qml` y el singleton `Microtrack.qml` |
| `bin/plasmid-reduce-motion`, `bin/plasmid-wallpaper` | `~/.local/bin/` | |
| `systemd/` | `~/.config/systemd/user/` | `microtrackd.service` y `awww-daemon.service` (se activan) |
| Demonio `microtrackd` | `~/.local/bin/microtrackd` | compilado en release con `cargo build` |
| `awww`, `matugen` | `~/.local/bin/` | `cargo install --root ~/.local --locked`, solo si no existen |
| Caelestia (GPL-3.0) | `~/.config/quickshell/caelestia/` | `git clone --depth 1`, solo si no existe |
| `~/.config/hypr/user.lua` | | fichero de overrides del usuario; no se sobrescribe |
| `~/Pictures/Wallpapers/` | | carpeta de fondos para `plasmid-wallpaper next` |

`nala` viene instalado por defecto (paquete `nala?` del núcleo, frontend de apt). Si apt no lo ofrece, el hook avisa (`check_nala`) y hay que instalarlo a mano.

El hook avisa (sin fallar) si Hyprland es anterior a 0.55 o si Quickshell no está instalado. Antes de copiar nada se hace copia de seguridad de `~/.config` en `~/.local/share/plasmid/backups/` (desactivable con `--no-backup`).

Ficheros de configuración de runtime: `~/.config/plasmid/config.env` (`POWER_SAVE`, `GPU_CLASS`, `REDUCE_MOTION`, `DRAGON`, `BIO_MODE`). Lo escribe el instalador y lo leen los scripts. La preferencia de la tableta va en `~/.config/plasmid/tablet.env` (ver «Tableta Wacom»).

## Atajos de teclado (`hypr/plasmid/binds.lua`)

| Atajo | Acción |
|-------|--------|
| `Super + Return` | kitty |
| `Super + Q` / `Super + F` / `Super + V` | cerrar / pantalla completa / flotante |
| `Super + Space` | lanzador de Caelestia |
| `Super + L` | bloqueo |
| `Super + W` | siguiente fondo (`plasmid-wallpaper next`) |
| `Super + Shift + M` | alternar reducir movimiento |
| `Super + flechas` | foco |
| `Super + 1..9` / `Super + Shift + 1..9` | ir a escritorio / mover ventana |

## Modo ahorro y reducir movimiento

- `POWER_SAVE=1` (detectado al instalar: GPU `weak`/`none` o menos de 4 GB de RAM) desactiva blur, sombras y animaciones (`look.lua`) y deja el fondo estático de awww.
- `plasmid-reduce-motion on|off|toggle|status` escribe `REDUCE_MOTION` en `config.env`. `microtrackd` lo lee cada 10 s y congela los fondos animados.

## Compilar Hyprland 0.55+ y Quickshell en user space

Ubuntu no siempre ofrece versiones recientes en apt. Si `apt-get install hyprland` da una versión anterior a 0.55, compila en `~/.local` (no necesita root para el prefijo; sí las dependencias de build de apt).

Las URLs, etiquetas y opciones de CMake/Meson cambian con frecuencia: sigue el README del proyecto para la versión concreta. Los pasos son el esquema general.

```bash
# Dependencias de compilación (repos oficiales de Ubuntu)
sudo apt-get install -y build-essential cmake ninja-build meson pkg-config git \
     qt6-base-dev qt6-declarative-dev qt6-shadertools-dev   # TODO-verificar lista exacta por versión

# Hyprland >= 0.55 (TODO-verificar: etiqueta v0.55.x y pasos del README del tag)
git clone --recursive https://github.com/hyprwm/Hyprland ~/src/Hyprland
cd ~/src/Hyprland && git checkout "$(git tag -l 'v0.55*' | sort -V | tail -n1)"   # TODO-verificar
# compilar e instalar con prefijo ~/.local según el README del tag

# Quickshell (TODO-verificar URL oficial y opciones de CMake)
git clone https://git.outfoxxed.me/outfoxxed/quickshell ~/src/quickshell
cmake -S ~/src/quickshell -B ~/src/quickshell/build -G Ninja \
      -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build ~/src/quickshell/build
cmake --install ~/src/quickshell/build
```

Después: asegúrate de que `~/.local/bin` está en el `PATH` de la sesión, vuelve a ejecutar `./install.sh install core` (o el perfil) y comprueba `Hyprland --version` (debe ser 0.55 o superior) y `qs --version`. Si el hook sigue avisando, el binario que se usa no es el compilado: revisa el `PATH`.

Desde Hyprland 0.55 la configuración es Lua (`hl.bind`, `hl.dsp.*`, `hl.config`, `hl.window_rule`). Si la API cambia, se ajusta solo en `core/dotfiles/hypr/plasmid/api.lua`.

## Tableta Wacom

Fuente: `core/bin/plasmid-tablet` y `hypr/plasmid/tablet.lua` (cargado con `pcall` desde `hyprland.lua`; sin `tablet.env` no hace nada).

Detección: `libwacom-list-local-devices` (paquete opcional `libwacom-bin`), `/proc/bus/input/devices` y `hyprctl devices -j` (necesita `jq`, que ya está en el núcleo).

Órdenes:

- `plasmid-tablet status`: tabletas, monitores y configuración guardada.
- `plasmid-tablet map [MONITOR]`: mapea la tableta a un monitor. Sin argumento solo funciona si hay una pantalla; con varias hay que indicar cuál.
- `plasmid-tablet area [full | W H X Y]`: región activa de la tableta. Sin argumento, la muestra.
- `plasmid-tablet rotate [0|90|180|270]`: orientación. Sin argumento, la muestra.
- `plasmid-tablet pressure [default|soft|firm|linear]`: curva de presión guardada. Es solo informativa (ver aviso de Krita y Xournal++).

La preferencia se guarda en `~/.config/plasmid/tablet.env` con las claves `TABLET_NAME`, `TABLET_OUTPUT`, `TABLET_REGION_POS` (`X,Y`), `TABLET_REGION_SIZE` (`WxH`), `TABLET_TRANSFORM` (0 a 3, es decir 0/90/180/270 grados) y `TABLET_PRESSURE`. `tablet.lua` la aplica al arrancar con `input.tablet`. El cambio en vivo usa `hyprctl keyword input:tablet:*`.

- TODO-verificar-API: la clave `input.tablet` y la sintaxis de `region_position`/`region_size` en Hyprland 0.55 Lua. Si el mapeo debe ser por dispositivo, se cambia en `tablet.lua`.
- Pruebas: `PLASMID_DRY=1` solo imprime lo que haría; `PLASMID_TABLET_NOLIVE=1` guarda la preferencia sin llamar a Hyprland.

Aviso de Krita y Xournal++: ambas tienen su propia configuración de tableta y de curva de presión. `plasmid-tablet pressure` no cambia nada en ellas. En Wayland, comprueba en sus preferencias que la tableta aparece (TODO-verificar en el portátil).

Regla udev opcional (no se instala; requiere root). Solo hace falta si el dispositivo no llega a la sesión con permisos:

```
# /etc/udev/rules.d/70-plasmid-wacom.rules
SUBSYSTEM=="input", ATTRS{idVendor}=="056a", TAG+="uaccess"
```

Después: `sudo udevadm control --reload && sudo udevadm trigger`. TODO-verificar en el portátil.

## microtrackd: protocolo

`microtrackd` publica el estado del escritorio (ventana activa, cobertura del monitor, batería, reducir movimiento) para los widgets y fondos de Plasmid.

- **Socket**: `$XDG_RUNTIME_DIR/plasmid/microtrackd.sock` (Unix, stream).
- **Formato**: JSON por líneas. Cada mensaje termina en `\n`.
- **Al conectar**: el demonio envía inmediatamente una línea `{"ev":"state",...}` con el estado actual.
- **Push**: cada vez que cambia el estado, se envía una nueva línea `state` a todos los clientes conectados. Sin cambios, no se envía nada.
- **Comandos** (una línea JSON por petición):

| Petición | Respuesta |
|----------|-----------|
| `{"cmd":"ping"}` | `{"ev":"pong"}` |
| `{"cmd":"get"}` | una línea `{"ev":"state",...}` |
| cualquier otra cosa | `{"ev":"error","msg":"cmd desconocido"}` |

### Campos del estado

| Campo | Tipo | Significado |
|-------|------|-------------|
| `ev` | string | siempre `"state"` en estado |
| `class`, `title` | string | clase y título de la ventana activa (vía `hyprctl -j activewindow`) |
| `workspace` | int | id del escritorio activo |
| `fullscreen` | bool | el escritorio activo tiene una ventana a pantalla completa |
| `coverage` | float 0..1 | fracción del monitor activo cubierta por ventanas visibles del escritorio activo |
| `covered` | bool | `fullscreen` o `coverage >= 0.90` |
| `battery` | objeto | `present`, `percent` (0..100), `charging`, `low` (≤ 20 % y no cargando) |
| `reduce_motion` | bool | `REDUCE_MOTION=1` en `config.env` |
| `freeze` | bool | `true` si el fondo animado debe congelarse: `covered`, batería baja o `reduce_motion` |

Fuentes de actualización: eventos de `socket2` de Hyprland (con debounce de 60 ms), sondeo de batería y de `reduce_motion` cada 10 s, y `hyprctl` para la ventana y los monitores.

### Ejemplo de sesión

```python
import json, socket, os
s = socket.socket(socket.AF_UNIX); s.connect(os.environ["XDG_RUNTIME_DIR"] + "/plasmid/microtrackd.sock")
f = s.makefile("r")
print(json.loads(f.readline()))                 # estado inicial
s.sendall(b'{"cmd":"ping"}\n'); print(f.readline().strip())   # {"ev":"pong"}
```

Línea de ejemplo (formato real, valores ilustrativos):

```json
{"ev":"state","class":"kitty","title":"~","workspace":2,"fullscreen":false,"coverage":0.42,"covered":false,"battery":{"present":false,"percent":0,"charging":false,"low":false},"reduce_motion":false,"freeze":false}
```

Un cliente debe tolerar líneas que no reconozca y reconectar si el socket se cierra (el servicio se reinicia con `Restart=on-failure`). Los widgets de Quickshell lo hacen en `core/qml/Microtrack.qml`.

## Errores de Lua

`hyprland.lua` carga cada submódulo con `pcall`: un error en uno no tumba la sesión. El error se anota en `~/.local/state/plasmid/lua-errors.log`. Los submódulos opcionales (`plasmid.visual`, `plasmid.bio`, `plasmid.sec`) no son error si no están instalados.

## Pruebas

```bash
./tests/core.test.sh   # cargo test, demonio y socket, luac, Lua con hl falso, reduce-motion, wallpaper
```

### Métricas del sistema en microtrackd
Campos extra del estado: `cpu_temp` (°C), `cpu_load`, `ram` (0..1), `heat` (0..1 derivado de la temperatura). `Microtrack.qml` los expone como `cpuTemp`, `cpuLoad`, `ram`, `heat`; el dragón los usa (ver docs/visual.md).
