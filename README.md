# Plasmid

> Entorno Linux modular sobre Ubuntu 26.04 Minimal: un **núcleo** pequeño (Hyprland + Quickshell) al que se le añaden o quitan **plásmidos** (módulos) sin tocar lo demás. Pensado para estudiar y trabajar en bioinformática con un escritorio con identidad propia.

⚠️ **Estado: fase 1, en desarrollo.** Todo está validado de forma estática (shellcheck, tests, `cargo test`, sintaxis Lua/QML/GLSL), pero **casi nada se ha probado aún en hardware real**. No lo instales en tu equipo principal: usa una VM. Detalle en [STATUS.md](STATUS.md).

<p align="center">
  <img src="docs/img/dragon_v8.gif" width="49%" alt="Dragón ASCII animado del Modo Programación">
  <img src="docs/img/helix_v2.gif" width="49%" alt="Fondo de hélice de ADN">
</p>

## Por qué "Plasmid"
En bacterias, un plásmido es un trozo de ADN independiente del cromosoma que se puede ganar o perder sin afectar al resto. Aquí cada módulo funciona igual: se instala con `add`, se quita con `remove`, y el núcleo sigue intacto.

## Qué incluye

| Módulo | Qué hace |
|---|---|
| `core` | Hyprland ≥0.55 con config en **Lua**, shell Caelestia (Quickshell), greetd + tuigreet, awww + matugen, kitty, `microtrackd` (demonio en Rust: ventana activa, temperatura de CPU, batería; IPC JSON por socket Unix) |
| `desk` | Escritorio: barra de píldoras, panel central (reloj, calendario, tiempo), tiempo de pantalla, métricas de teclado/ratón, red y Bluetooth radial, ecualizador, reproductor con letras, carrusel de fondos, bloqueo de pantalla, overview |
| `bio` | Bioinformática en *user space*, en un entorno aislado (`plasmid-bio`) con **pixi, micromamba o conda** a elegir. Modos: básico, estándar, completo y personalizado. Widgets de entorno activo y SLURM |
| `visual` | Reproductor Spotify (MPRIS + cava), gestor de terminales y proyectos (Zellij + zoxide), **Modo Programación** (Super+P) con dragón ASCII en shader, fondo de hélice de ADN |
| `brand` | Identidad propia: os-release, Plymouth, GRUB, MOTD, fastfetch y tema coherente (que no parezca Ubuntu) |
| `layout` | Guardar y aplicar layouts de ventanas |
| `graph` | Grafo de conectividad del equipo |
| `sec` | Ciberseguridad (Kali en Distrobox). **Desactivado por defecto**; exige aceptar un aviso: solo sistemas propios o con permiso |

### El dragón
Dibujo ASCII real generado desde una imagen, renderizado en un shader GLSL. Tiene tres niveles: **apagado** (imagen fija), **ahorro** (4 FPS, brillo en los ojos) y **completo** (12 FPS, humo y respiración). Se congela si una ventana lo tapa, con batería baja o con "reducir movimiento". El fuego se enrojece con la temperatura de la CPU:

![Dragón según la temperatura de la CPU](docs/img/dragon_v9_calor_frio_medio_max.png)

### Escritorio (maquetas)
Las imágenes de `desk` son **maquetas HTML**, no capturas reales: todavía no se ha visto en pantalla.

<p align="center">
  <img src="docs/img/mock_centro.png" width="49%" alt="Panel central">
  <img src="docs/img/mock_reproductor.png" width="49%" alt="Reproductor">
  <img src="docs/img/mock_fondos.png" width="49%" alt="Carrusel de fondos">
  <img src="docs/img/mock_tiempo_pantalla.png" width="49%" alt="Tiempo de pantalla">
  <img src="docs/img/mock_bloqueo.png" width="49%" alt="Pantalla de bloqueo">
  <img src="docs/img/prog_mode_mock.png" width="49%" alt="Modo Programación">
</p>

## Instalación

Requisitos: Ubuntu 26.04 Minimal, conexión a internet y, de momento, **una VM o equipo de pruebas**.

```bash
git clone https://github.com/merinodpepe/plasmid.git
cd plasmid
./install.sh hw                                   # qué hardware detecta (RAM, GPU, disco, batería)
./install.sh install --profile estudiante --dry-run   # ver qué haría, sin tocar nada
./install.sh install --profile estudiante             # instalar de verdad
```

Antes de tocar nada hace **copia de seguridad de `~/.config`**. Si la GPU es floja, activa el modo ahorro (fondo estático).

**Perfiles**

| Perfil | Módulos |
|---|---|
| `minimo` | core |
| `estudiante` | core, desk, bio, brand |
| `completo` | core, desk, bio, visual, brand |

`sec` nunca entra en un perfil: se añade a mano.

**Comandos útiles**

```bash
./install.sh add visual            # añadir un módulo
./install.sh remove brand          # quitarlo (revierte sus cambios)
./install.sh list                  # ver módulos instalados
./install.sh install bio --bio-mode estandar --bio-manager micromamba
./install.sh install --dragon save # off | save | full
./install.sh --help
```

## Estructura del repositorio

```
install.sh       instalador (install / add / remove / list / hw, --dry-run)
lib/             funciones comunes, detector de hardware y UI (gum/yad/zenity)
core/ desk/ bio/ visual/ brand/ layout/ graph/ sec/   módulos
  ├─ module.toml   metadatos y dependencias
  ├─ packages.txt  paquetes apt
  ├─ dotfiles/     configuración que se enlaza en ~/.config
  ├─ hooks/        install.sh / remove.sh del módulo
  ├─ qml/          widgets de Quickshell
  └─ systemd/      servicios de usuario
iso/build.sh     generador de ISO con live-build (sin probar)
tools/           generadores del dragón ASCII, máscaras y vistas previas
tests/           tests (bash tests/run-all.sh)
docs/            documentación por módulo y API de módulos
```

Para crear un módulo nuevo, lee [docs/MODULE_API.md](docs/MODULE_API.md). Documentación de cada módulo en [docs/](docs/README.md).

## Principios
- Todo en *user space*; nada de repos de terceros en el apt del sistema.
- Demonios en Rust; IPC con JSON por líneas sobre sockets Unix en `/run/user/$UID/`.
- Se mantiene XWayland (IGV, RStudio, Java).
- Decisiones de diseño y alternativas descartadas: [DECISIONS.md](DECISIONS.md).

## Estado y qué falta
- ✅ Instalador, módulos y tests estáticos.
- 🔲 Probar en portátil real: API Lua de Hyprland 0.55, shaders con `qsb`, QML de Quickshell, bloqueo con PAM, URLs marcadas `TODO-verificar-URL`.
- 🔲 ISO propia (script listo, no construida).
- 🔲 Fondo de ADN en 3D con Blender + Molecular Nodes.
- 🔲 Fases posteriores: seguimiento de mirada y manos (`gazehandd`).

Lista completa en [STATUS.md](STATUS.md). Issues y sugerencias bienvenidos.

## Licencia
[GPL-3.0-or-later](LICENSE). Créditos y proyectos de referencia en [CREDITS.md](CREDITS.md).
