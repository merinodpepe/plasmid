#!/usr/bin/env bash
# Hook del módulo brand. Lo de espacio de usuario va directo; lo que toca /etc, /usr o /boot pide sudo
# SOLO tras confirmación explícita (BRAND_ACCEPT=... para no interactivo). Respeta --dry-run vía `run`.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=brand-lib.sh disable=SC1091
source "$HERE/brand-lib.sh"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
USER_CONF="$PLASMID_CONF_DIR"

# ---------- espacio de usuario ----------
user_side() {
  local f
  # Rutas que matugen / plasmid-theme-apply regeneran: se respalda lo previo para poder revertir.
  for f in gtk-3.0/gtk.css gtk-4.0/gtk.css gtk-3.0/settings.ini gtk-4.0/settings.ini \
           qt5ct/qt5ct.conf qt6ct/qt6ct.conf qt5ct/colors/plasmid.conf qt6ct/colors/plasmid.conf; do
    backup_file "$USER_CONF/$f"
  done
  # Entradas de matugen (bloque con marcas; idempotente y reversible).
  local mc="$USER_CONF/matugen/config.toml"
  if [ -f "$mc" ] && ! grep -q '>>> plasmid-brand' "$mc"; then
    log "[brand] añadiendo plantillas GTK/Qt a $mc"
    if [ "$PLASMID_DRY" != 1 ]; then
      cat >> "$mc" <<'EOT'

# >>> plasmid-brand >>>
[templates.brand_gtk3]
input_path = '~/.config/matugen/templates/brand-gtk.css'
output_path = '~/.config/gtk-3.0/gtk.css'

[templates.brand_gtk4]
input_path = '~/.config/matugen/templates/brand-gtk.css'
output_path = '~/.config/gtk-4.0/gtk.css'

[templates.brand_qt5ct]
input_path = '~/.config/matugen/templates/brand-qt.conf'
output_path = '~/.config/qt5ct/colors/plasmid.conf'

[templates.brand_qt6ct]
input_path = '~/.config/matugen/templates/brand-qt.conf'
output_path = '~/.config/qt6ct/colors/plasmid.conf'
# <<< plasmid-brand <<<
EOT
    else printf '  [dry-run] añadir bloque plasmid-brand a %s\n' "$mc"; fi
  elif [ ! -f "$mc" ]; then warn "no existe $mc (¿core instalado?): sin plantillas matugen"; fi
  # neofetch con estilo Ubuntu: se aparta (respaldo) si existe.
  local nf="$USER_CONF/neofetch/config.conf"
  if [ -f "$nf" ] && grep -qi ubuntu "$nf"; then
    log "[brand] apartando $nf (logo Ubuntu); copia en el respaldo"
    backup_file "$nf"; run rm -f -- "$nf"
  fi
  # Sin asistente de bienvenida de primer arranque.
  local w="$USER_CONF/gnome-initial-setup-done"
  if [ ! -e "$w" ]; then backup_file "$w"; run bash -c "printf 'yes\n' > '$w'"; fi
  # Colores + iconos + cursor una vez.
  local ap="$HOME/.local/bin/plasmid-theme-apply"; [ -x "$ap" ] || ap="$BRAND_DIR/bin/plasmid-theme-apply"
  if [ "$PLASMID_DRY" = 1 ]; then printf '  [dry-run] %s --quiet\n' "$ap"; else bash "$ap" --quiet || warn "plasmid-theme-apply falló"; fi
  if have fastfetch || [ "$PLASMID_DRY" = 1 ]; then :; else warn "fastfetch no instalado (paquete opcional)"; fi
}

# ---------- identidad (os-release, lsb-release, issue) + hook de apt ----------
setup_reapply() { # IDENTIDAD MOTD: instala el script de reaplicado (propiedad de root), el hook de apt y la config
  put 755 "$BRAND_DIR/system/brand-reapply.sh" "$REAPPLY_DST"
  put 644 "$BRAND_DIR/system/99plasmid-brand" "$R/etc/apt/apt.conf.d/99plasmid-brand"
  printf 'IDENTITY=%s\nMOTD=%s\n' "$1" "$2" > "$TMP/brand.conf"
  put 644 "$TMP/brand.conf" "$R/etc/plasmid/brand.conf"
}
reapply() { run "${SUDO[@]}" env BRAND_ROOT="${R:-/}" sh "$REAPPLY_DST" "$1"; }
step_identity() {
  local f
  for f in os-release lsb-release issue issue.net; do backup_file "$R/etc/$f"; done
  reapply identity
}

# ---------- MOTD, noticias, legal ----------
step_motd() {
  local f
  for f in "$R"/etc/update-motd.d/*; do [ -f "$f" ] && backup_mode "$f"; done
  backup_file "$R/etc/default/motd-news"
  put 755 "$BRAND_DIR/system/00-plasmid" "$R/etc/update-motd.d/00-plasmid"
  put 644 "$BRAND_DIR/system/legal.txt" "$R/etc/legal"
  reapply motd
  if have pro || [ -n "$R" ]; then
    [ "$PLASMID_DRY" = 1 ] || { mkdir -p "$BACKUP"; : > "$BACKUP/pro-apt-news-disabled"; }
    sysc pro config set apt_news=false
  fi
}

# ---------- snapd ----------
snap_apps() { # snaps que no son bases/librerías
  local out
  if [ -n "${BRAND_SNAP_LIST:-}" ]; then out=$(cat "$BRAND_SNAP_LIST"); else have snap && out=$(snap list 2>/dev/null) || return 0; fi
  printf '%s\n' "$out" | awk 'NR>1 {print $1}' | grep -Ev '^(snapd|bare|core[0-9]*|gnome-.*|gtk-common-themes|mesa-.*|kf[0-9]-.*|snapd-desktop-integration|firmware-updater-.*)$' || true
}
step_snap() {
  if [ -z "$R" ] && ! have snap && ! have snapd; then return 0; fi
  local apps; apps=$(snap_apps)
  if [ -n "$apps" ]; then
    warn "hay snaps instalados ($(echo "$apps" | tr '\n' ' ')): NO toco snapd. Migra esas apps antes de quitarlo."
    return 0
  fi
  confirm snap "snapd no tiene aplicaciones: ¿purgar snapd y fijar apt pin (-10) para que no vuelva? (no se deshace al quitar brand)" || { warn "snapd conservado"; return 0; }
  printf 'Package: snapd\nPin: release a=*\nPin-Priority: -10\n' > "$TMP/snapd.pref"
  put 644 "$TMP/snapd.pref" "$R/etc/apt/preferences.d/99-plasmid-nosnap"
  sysc apt-get purge -y snapd
}

# ---------- Plymouth ----------
step_plymouth() {
  if [ -z "$R" ] && [ "$PLASMID_DRY" != 1 ] && ! have update-alternatives; then warn "sin update-alternatives; omito Plymouth"; return 0; fi
  confirm plymouth "Instalar el tema Plymouth 'plasmid' en /usr/share/plymouth/themes y activarlo?" || { warn "Plymouth omitido"; return 0; }
  local d="$R/usr/share/plymouth/themes/plasmid" f
  for f in "$BRAND_DIR"/plymouth/plasmid/*; do put 644 "$f" "$d/$(basename "$f")"; done
  local main=/usr/share/plymouth/themes/plasmid/plasmid.plymouth
  if [ -z "$R" ] && [ "$PLASMID_DRY" != 1 ]; then
    mkdir -p "$BACKUP"
    update-alternatives --query default.plymouth 2>/dev/null | sed -n 's/^Value: //p' > "$BACKUP/plymouth-prev" || true
  fi
  sysc update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth "$main" 200
  sysc update-alternatives --set default.plymouth "$main"
  if confirm initramfs "Regenerar initramfs (update-initramfs -u) para que Plymouth use el tema?"; then sysc update-initramfs -u
  else warn "initramfs sin regenerar: ejecútalo tú (sudo update-initramfs -u) para ver el tema"; fi
}

# ---------- GRUB ----------
step_grub() {
  if [ ! -f "$R/etc/default/grub" ] && [ "$PLASMID_DRY" != 1 ]; then warn "sin /etc/default/grub (¿no usas GRUB?); omito"; return 0; fi
  confirm grub "Instalar el tema GRUB 'plasmid' (/boot/grub/themes) y /etc/default/grub.d/99-plasmid.cfg (GRUB_DISTRIBUTOR=Plasmid, quiet splash, timeout 3)?" || { warn "GRUB omitido"; return 0; }
  put 644 "$BRAND_DIR/grub/plasmid/theme.txt" "$R/boot/grub/themes/plasmid/theme.txt"
  put 644 "$BRAND_DIR/grub/plasmid/background.png" "$R/boot/grub/themes/plasmid/background.png"
  cat > "$TMP/99-plasmid.cfg" <<'EOT'
# Plasmid brand (módulo brand). No edites /etc/default/grub: esto va aparte y se quita con `install.sh remove brand`.
GRUB_DISTRIBUTOR="Plasmid"
GRUB_THEME="/boot/grub/themes/plasmid/theme.txt"
GRUB_TIMEOUT=3
# Se añaden quiet/splash sin pisar parámetros que ya tuvieras (p. ej. nvidia-drm.modeset=1).
for _p in quiet splash; do
  case " $GRUB_CMDLINE_LINUX_DEFAULT " in *" $_p "*) ;; *) GRUB_CMDLINE_LINUX_DEFAULT="${GRUB_CMDLINE_LINUX_DEFAULT:+$GRUB_CMDLINE_LINUX_DEFAULT }$_p";; esac
done
unset _p
EOT
  put 644 "$TMP/99-plasmid.cfg" "$R/etc/default/grub.d/99-plasmid.cfg"
  if confirm updategrub "Ejecutar update-grub ahora?"; then sysc update-grub
  else warn "update-grub pendiente: ejecútalo tú (sudo update-grub)"; fi
}

# ---------- greetd / tuigreet ----------
step_greetd() {
  if [ ! -d "$R/etc/greetd" ] && [ "$PLASMID_DRY" != 1 ]; then warn "greetd no está configurado en /etc/greetd; omito"; return 0; fi
  confirm greetd "Reescribir /etc/greetd/config.toml con el saludo y colores Plasmid de tuigreet?" || { warn "greetd omitido"; return 0; }
  cat > "$TMP/greetd.toml" <<'EOT'
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --asterisks --remember --remember-session --greeting 'plasmid' --theme 'border=magenta;text=white;prompt=cyan;time=cyan;action=cyan;button=magenta;container=black;input=white' --cmd Hyprland"
user = "greeter"
EOT
  put 644 "$TMP/greetd.toml" "$R/etc/greetd/config.toml"
}

main() {
  log "[brand] identidad Plasmid (los cambios en /etc, /usr y /boot piden confirmación; respaldo en $BACKUP)"
  user_side
  local id=0 motd=0
  confirm identity "Cambiar el nombre a Plasmid en /etc/os-release, lsb-release e issue (conserva ID=ubuntu e ID_LIKE=debian) y añadir un hook de apt que lo reaplique?" && id=1
  confirm motd "Desactivar MOTD/noticias de Ubuntu (update-motd.d, motd-news, pro apt_news, /etc/legal) y poner un MOTD mínimo de Plasmid?" && motd=1
  [ "$id" = 1 ] || warn "identidad omitida"
  [ "$motd" = 1 ] || warn "MOTD omitido"
  if [ "$id" = 1 ] || [ "$motd" = 1 ]; then setup_reapply "$id" "$motd"; fi
  [ "$id" = 1 ] && step_identity
  [ "$motd" = 1 ] && step_motd
  step_snap
  step_plymouth
  step_grub
  step_greetd
  log "[brand] listo. Revertir: ./install.sh remove brand"
}
main
