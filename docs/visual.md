# Módulo `visual`

Capa visual de Plasmid sobre `core`: reproductor de Spotify con espectro, gestor de terminales y proyectos, Modo Programación con dragón ASCII y fondo de hélice de ADN. Requiere `core`. No está en ningún perfil salvo `completo`.

## Paquetes

`cava`, `fzf`, `python3`, `libnotify-bin` (obligatorios); `playerctl`, `qt6-shadertools-dev` (opcionales: `qsb` para compilar shaders). Fuente: `visual/packages.txt`.

## Spotify (`qml/Spotify.qml`)

- Detecta el reproductor MPRIS cuyo `identity` contiene "spotify". Si no hay ninguno, el panel está oculto.
- Panel de 380 × 130 px anclado abajo a la izquierda, capa `Bottom`: carátula, título, artista, controles anterior / reproducir-pausa / siguiente.
- Espectro: el proceso `plasmid-cava` solo corre mientras el reproductor está sonando y `Microtrack.freeze` es falso. Emite una línea por frame con 24 valores separados por `;` en el rango 0..100.
- `plasmid-cava` genera su propia configuración de cava (`method = raw`, `data_format = ascii`, `bars = 24`). Frecuencia: 20 FPS; 8 FPS con `POWER_SAVE=1`.

## Terminales y proyectos

**`plasmid-term`** gestiona sesiones tmux dentro de kitty (clase `plasmid-term`):

```bash
plasmid-term new [nombre]   # nueva sesión (por defecto term-HHMMSS)
plasmid-term list           # sesiones de tmux con su estado
plasmid-term attach NOMBRE  # abre kitty enganchado a la sesión
plasmid-term pick           # selector fzf
```

**`plasmid-proj`** es el gestor de proyectos. Los candidatos son los directorios que zoxide conoce dentro de las raíces (en orden de frecuencia) más los que contienen `.git` hasta 3 niveles por debajo de cada raíz. Las raíces están en `PLASMID_PROJECT_ROOTS` (por defecto `~/proyectos`, `~/projects`, `~/Projects`, `~/dev`, `~/code`, `~/src`, separadas por `:`).

```bash
plasmid-proj list | pick | add DIR | open DIR
```

`open` registra el directorio en zoxide y abre (o une, si ya estás en tmux) una sesión tmux con el nombre del directorio saneado (`[A-Za-z0-9_-]`).

Atajos: `Super + Shift + Return` nueva terminal; `Super + O` selector de proyecto (kitty flotante, clase `plasmid-picker`); `Super + Shift + O` selector de sesiones tmux.

Para probar sin abrir nada: `PLASMID_PROJ_DRY=1 plasmid-proj open DIR` y `PLASMID_TERM_DRY=1 plasmid-term new NOMBRE` imprimen el comando que ejecutarían.

## Modo Programación (`plasmid-progmode`)

`Super + P` alterna entre el modo normal y el Modo Programación. También se puede usar `plasmid-progmode on|off|toggle|status`.

- El estado vive en `$XDG_RUNTIME_DIR/plasmid/mode` (`normal` o `prog`) y `Background.qml` lo vigila con `FileView`.
- Al activarlo: `gsettings` pone `prefer-dark`; si hay fondo guardado por `plasmid-wallpaper` y `matugen` está instalado, regenera la paleta con `matugen image FONDO --mode dark`. Al desactivarlo, vuelve a `default` y `--mode light`. Se muestra una notificación.
- Modo `prog`: fondo sólido `cSurface` con el dragón ASCII a la derecha. Modo `normal`: hélice de ADN (o el fondo estático de awww si hay ahorro).

## Dragón ASCII: tres niveles

El dragón es `visual/share/dragon.txt` (arte ASCII, instalado en `~/.local/share/plasmid/visual/`). Hay tres niveles, en `DRAGON=` de `config.env`:

| Nivel | Qué hace | Carga |
|-------|----------|-------|
| `off` | imagen estática en texto (`Text`, opacidad 0.55); 0 FPS | mínima |
| `save` | quieto, los ojos parpadean; 4 FPS | baja |
| `full` | respiración (escala ±1.2 %), humo desde el hocico y ojos; 12 FPS | media |

El instalador elige por defecto `full` y `off` si el equipo tiene ahorro de energía (`--dragon` lo fuerza). Vista previa en terminal, sin tocar la configuración:

```bash
plasmid-dragon-preview off|save|full|all
```

En el shader (`qml/shaders/dragon.frag`) cada celda de la máscara elige un glifo procedural de una rampa de 10 niveles; `level` (1 = ahorro, 2 = completo) activa la respiración y el humo. El color sale de la paleta de matugen (`cPrimary`, `cSecondary`, `cTertiary`, `cSurface`).

## Hélice de ADN (`qml/shaders/helix.frag`)

Fondo del modo normal: hélice 3D de 34 pares de bases que gira y se desplaza, con partículas. Usa `time` y `resolution` y la paleta de matugen. A 30 FPS en normal; con `POWER_SAVE=1` no se anima. Se congela cuando `microtrackd` marca `freeze` (ventana a pantalla completa o cubriendo el 90 % del monitor, batería baja o reducir movimiento).

## Compilar shaders con qsb

Quickshell carga `shaders/*.frag.qsb`, no el GLSL fuente. El hook de visual (`visual/hooks/install.sh`) compila los dos shaders con `qsb` tras copiar los ficheros:

```bash
qsb --qt6 -o helix.frag.qsb helix.frag    # la misma orden para dragon.frag
```

`qsb` viene de `qt6-shadertools-dev` (en `/usr/lib/qt6/bin/qsb` en Ubuntu). Si no está, el hook avisa y Plasmid usa el dragón de texto y el fondo plano. Antes de compilar, `glslangValidator -V visual/qml/shaders/*.frag` detecta errores de sintaxis; `tests/visual.test.sh` lo hace automáticamente. Los shaders usan `#version 440` con bloque uniforme `std140` y `binding` explícito, que es la forma que espera `qsb`.

## Formato de la máscara del dragón

`tools/mkmask.py visual/share/dragon.txt salida.png` genera un PNG RGBA de 8 bits, sin dependencias, con **1 píxel por celda** del arte. El hook la deja en `~/.local/share/plasmid/visual/dragon-mask.png`.

| Canal | Contenido |
|-------|-----------|
| R | densidad del carácter: rampa `" .:-=+*#%@"` mapeada a 0..255; `O` y `0` = 200; `~` = 90; cualquier otro trazo de línea (`/`, `\`, `_`, paréntesis, comillas, guion, etc.) = 190 |
| G | 255 en los ojos (`O`, `0`), 0 en el resto |
| B | 255 en el emisor de humo (`~`), 0 en el resto |
| A | 255 en cualquier carácter distinto de espacio, 0 en espacios |

Dimensiones: ancho = columna más larga del arte + 3 (margen derecho para el aliento); alto = filas del arte + 8 (margen superior para el humo). Las filas de margen son transparentes. Ejemplo con el arte actual: 82 × 30.

La vista previa de texto (`plasmid-dragon-preview`) dibuja `~` como espacio: en la máscara `~` es solo un emisor de humo.

## Pruebas

```bash
./tests/visual.test.sh   # glslang, PNG de la máscara, progmode, proj, term, dragon-preview, cava
```

### Dragón reactivo
`heat` tiñe el fuego (frío: amarillo pálido; caliente: rojo intenso), `load` intensifica la llama y `ram` acelera el latido del ojo. Solo en nivel Completo.
