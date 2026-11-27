# Módulo layout

Layouts de ventanas para Hyprland: guardar la disposición del workspace activo,
volver a aplicarla (lanzando las apps que falten) y exportarla como reglas Lua.
Fase 2, estática: no hay seguimiento continuo ni cambios automáticos.

## Comandos

```
plasmid-layout save NOMBRE       guarda las ventanas del workspace activo
plasmid-layout list              lista los layouts guardados
plasmid-layout show NOMBRE       imprime el JSON de un layout
plasmid-layout put NOMBRE JSON   escribe un layout (lo usa el editor)
plasmid-layout apply NOMBRE      lanza las apps que faltan y coloca las ventanas flotantes
plasmid-layout export NOMBRE     genera NOMBRE.lua con reglas de ventana
```

Ficheros en `~/.config/plasmid/layouts/` (`PLASMID_LAYOUT_DIR` lo cambia):

- `NOMBRE.json`: `{"name", "saved", "workspace", "windows": [{"class", "at", "size", "workspace", "floating"}]}`.
- `NOMBRE.lua`: generado por `export`.
- `apps.map`: lo escribe el usuario, una línea `clase=comando`. Las líneas `#` se ignoran.

```
# clase=comando
obsidian=obsidian
kitty=kitty --class kitty
```

## apply

1. Lanza, con `hyprctl dispatch exec`, una instancia por cada ventana pedida que no exista
   ahora. Si la clase no está en `apps.map`, avisa y sigue.
2. Espera hasta 10 s (`PLASMID_LAYOUT_WAIT` intentos de 0.5 s) a que aparezcan.
3. Coloca solo las ventanas que el layout marca como flotantes (`setfloating`,
   `resizewindowpixel`, `movewindowpixel`). Usa el `address` de cada cliente.
   Las teseladas no tienen geometría fija y no se tocan.

No cambia de workspace: todo se coloca en el workspace activo.

## Modo dry-run

`PLASMID_LAYOUT_DRY=1 plasmid-layout apply NOMBRE` no lanza nada ni envía dispatchers;
imprime `[dry-run] hyprctl dispatch ...`. `save`, `put` y `export` siguen escribiendo ficheros.

## export

Genera reglas `api.rule({...})` (ver `core/dotfiles/hypr/plasmid/api.lua`). Las ventanas
teseladas solo fijan workspace; las flotantes fijan también posición y tamaño.
Para usarlas: copiar `NOMBRE.lua` a `~/.config/hypr/` y cargarlo con `require("NOMBRE")`
desde `~/.config/hypr/user.lua`. Una regla afecta a todas las ventanas de esa clase.

## Editor visual

`layout/qml/LayoutEditor.qml` muestra un lienzo con una caja por ventana:

- Arrastrar mueve; la esquina inferior derecha redimensiona; un toque alterna flotante/teselada.
- Capturar: `save` con el estado vivo del workspace y carga el resultado.
- Guardar: `put` con lo que hay en el lienzo. Aplicar y Exportar usan el fichero guardado.
- Esc o Cerrar lo oculta.

Se abre con `SUPER + SHIFT + L` (`dotfiles/hypr/plasmid/layout.lua`), que llama a
`qs -p ~/.config/quickshell/plasmid/core/shell.qml ipc call layout toggle`.
`IpcHandler` admite `toggle`, `show` y `hide`.

## Pruebas

`tests/layout.test.sh` usa un `hyprctl` falso en PATH y un HOME temporal. Comprueba
save, list, show, put, export (y `luac5.4 -p` si está instalado) y apply en dry-run y real.

## Limitaciones y pendientes

- TODO-verificar-API: nombres de dispatchers (`setfloating`, `movewindowpixel`,
  `resizewindowpixel`, `exec`) y sintaxis de reglas Lua en Hyprland 0.55. Sin Hyprland aquí, no probado.
- TODO-verificar-API: `qs -p ... ipc call` y los atributos de `PanelWindow`/`WlrLayershell`
  en Quickshell. El QML no se ha cargado en este entorno.
- `apply` no reproduce teselado ni workspace; solo posición y tamaño de flotantes.
- Dos ventanas de la misma clase se distinguen por `address`, no por orden de creación.
