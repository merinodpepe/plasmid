#!/usr/bin/env bash
# Revierte el módulo brand desde el respaldo (BRAND_BACKUP). Lo del sistema pide confirmación (id "restore").
# Los dotfiles/bin del módulo los borra install.sh con el manifiesto. snapd purgado NO se reinstala.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=brand-lib.sh disable=SC1091
source "$HERE/brand-lib.sh"

# Bloque de matugen (config.toml es de core: solo se quita nuestro bloque).
mc="$PLASMID_CONF_DIR/matugen/config.toml"
if [ -f "$mc" ] && grep -q '>>> plasmid-brand' "$mc"; then
  log "[brand] quitando plantillas de $mc"
  run sed -i '/^# >>> plasmid-brand >>>$/,/^# <<< plasmid-brand <<</d' "$mc"
fi
[ -f "$BACKUP/pro-apt-news-disabled" ] && have_pro_note=1 || have_pro_note=0

log "[brand] restaurando ficheros de usuario"
restore_index user

if has_system_entries; then
  if confirm restore "Restaurar los ficheros del sistema (os-release, grub, plymouth, greetd, MOTD...) desde $BACKUP?"; then
    if [ -f "$R/etc/default/grub.d/99-plasmid.cfg" ] || grep -q 'grub.d/99-plasmid' "$IDX" 2>/dev/null; then grub_touched=1; else grub_touched=0; fi
    if grep -q 'plymouth/themes/plasmid' "$IDX" 2>/dev/null; then
      main=/usr/share/plymouth/themes/plasmid/plasmid.plymouth
      sysc update-alternatives --remove default.plymouth "$main"
      prev=$(cat "$BACKUP/plymouth-prev" 2>/dev/null || true)
      [ -n "$prev" ] && [ -e "$R$prev" ] && sysc update-alternatives --set default.plymouth "$prev"
      ply=1
    else ply=0; fi
    restore_index system
    for d in "$R/usr/share/plymouth/themes/plasmid" "$R/boot/grub/themes/plasmid" "$R/usr/local/lib/plasmid" "$R/etc/plasmid"; do
      [ -d "$d" ] && run "${SUDO[@]}" rmdir --ignore-fail-on-non-empty "$d"
    done
    if [ "$have_pro_note" = 1 ]; then sysc pro config set apt_news=true; fi
    if [ "$ply" = 1 ] && confirm initramfs "Regenerar initramfs (update-initramfs -u)?"; then sysc update-initramfs -u; fi
    if [ "$grub_touched" = 1 ] && confirm updategrub "Ejecutar update-grub?"; then sysc update-grub; fi
  else
    warn "ficheros del sistema sin restaurar; el respaldo sigue en $BACKUP"
    exit 0
  fi
fi
run rm -rf -- "$BACKUP"
log "[brand] revertido"
