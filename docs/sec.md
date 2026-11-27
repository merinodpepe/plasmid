# Módulo `sec` (ciberseguridad)

Entorno de pentesting en Kali Linux dentro de Distrobox. Es **opcional y está desactivado por defecto**: no entra en ningún perfil (`minimo`, `estudiante`, `completo`) y solo se añade a mano.

## Uso

- Interactivo: `./install.sh add sec` (muestra la ventana de consentimiento).
- No interactivo: `./install.sh add sec --yes --accept-sec-legal`.
- Sin `--accept-sec-legal`, con `--yes` o sin interfaz gráfica ni TTY, el módulo se omite.
- Vista previa: `./install.sh add sec --yes --dry-run`.
- Terminal: `plasmid-sec-shell` (kitty, clase `plasmid-sec`, dentro del contenedor `plasmid-kali`).
- Quitar: `./install.sh remove sec` elimina solo el contenedor `plasmid-kali` y los ficheros del módulo. No desinstala los paquetes apt (distrobox, podman, yad, zenity).

## Consentimiento

`sec/hooks/precheck.sh` muestra el texto de `sec/legal.es.txt` con una casilla desmarcada por defecto. Orden de interfaz: `yad`, `zenity` (con entorno gráfico), `gum confirm` (con TTY) y prompt de terminal (con TTY). Variables: `PLASMID_SEC_ACCEPT=1` acepta sin ventana; `PLASMID_DRY=1` solo imprime lo que mostraría.

Solo se usa en sistemas propios o con permiso explícito. El usuario es responsable de su uso.

## Qué instala

- `sec/packages.txt`: `distrobox`, `podman` (repos oficiales de Ubuntu) y `yad`, `zenity` (opcionales).
- `sec/hooks/install.sh`: crea el contenedor `plasmid-kali` desde `docker.io/kalilinux/kali-rolling`. El metapaquete `kali-tools-top10` se instala solo si se confirma.
- `sec/bin/plasmid-sec-shell`: atajo de kitty al contenedor.
- `sec/dotfiles/kitty/themes/plasmid-sec.conf`: tema "aura" para la terminal.
- `sec/dotfiles/hypr/plasmid-sec.lua`: regla de ventana con borde "aura". No se carga sola: hay que requerirla desde la configuración de Hyprland.

## Pendiente de verificar en el portátil

- La API Lua de Hyprland 0.55 (`hl.window_rule`, `border_color`): marcada como `TODO-verificar-API` en `plasmid-sec.lua`.
- Que `distrobox list --no-color` esté disponible en la versión de distrobox de Ubuntu.
- El checkbox de `zenity --forms` y la salida de `yad --form` en el entorno real.

## Tests

`bash sec/tests/sec.test.sh`: usa HOME temporal y falsifica distrobox, podman, apt-get, sudo y systemctl.
