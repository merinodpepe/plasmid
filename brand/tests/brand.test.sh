#!/usr/bin/env bash
# shellcheck shell=bash
# Pruebas del módulo brand en sandbox (BRAND_ROOT temporal simula /etc, /usr y /boot; sin root ni sudo).
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
FALLOS=0
ok()   { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; FALLOS=$((FALLOS + 1)); }
check() { local d=$1; shift; if "$@"; then ok "$d"; else fail "$d"; fi; }

mkroot() { # DIR: raíz falsa estilo Ubuntu 24.04
  local r=$1
  mkdir -p "$r"/{usr/lib,etc/update-motd.d,etc/default/grub.d,etc/greetd,etc/apt/apt.conf.d,usr/share/plymouth/themes,boot/grub}
  cat > "$r/usr/lib/os-release" <<'EOT'
PRETTY_NAME="Ubuntu 24.04.1 LTS"
NAME="Ubuntu"
VERSION_ID="24.04"
VERSION="24.04.1 LTS (Noble Numbat)"
VERSION_CODENAME=noble
ID=ubuntu
ID_LIKE=debian
HOME_URL="https://www.ubuntu.com/"
UBUNTU_CODENAME=noble
EOT
  ln -s ../usr/lib/os-release "$r/etc/os-release"
  printf 'DISTRIB_ID=Ubuntu\nDISTRIB_RELEASE=24.04\nDISTRIB_CODENAME=noble\nDISTRIB_DESCRIPTION="Ubuntu 24.04.1 LTS"\n' > "$r/etc/lsb-release"
  printf 'Ubuntu 24.04.1 LTS \\n \\l\n\n' > "$r/etc/issue"; printf 'Ubuntu 24.04.1 LTS\n' > "$r/etc/issue.net"
  printf '#!/bin/sh\necho Ubuntu\n' > "$r/etc/update-motd.d/00-header"; cp "$r/etc/update-motd.d/00-header" "$r/etc/update-motd.d/50-motd-news"
  chmod 755 "$r"/etc/update-motd.d/*
  printf 'ENABLED=1\n' > "$r/etc/default/motd-news"
  printf 'GRUB_DISTRIBUTOR=Ubuntu\nGRUB_CMDLINE_LINUX_DEFAULT="nvidia-drm.modeset=1"\n' > "$r/etc/default/grub"
  printf '[default_session]\ncommand = "tuigreet --cmd Hyprland"\n' > "$r/etc/greetd/config.toml"
  printf 'Ubuntu comes with ABSOLUTELY NO WARRANTY\n' > "$r/etc/legal"
}
snapshot() { # DIR -> huella de ficheros (tipo, modo, destino de symlink, contenido); ignora dirs y el log del sandbox
  ( cd "$1" && find . \( -name .brand-cmds.log \) -prune -o \( -type f -o -type l \) -print | sort | while read -r f; do
      printf '%s %s %s %s\n' "$f" "$(stat -c '%F %a' "$f")" "$(readlink "$f" 2>/dev/null)" "$(md5sum < "$f" 2>/dev/null | cut -c1-32)"
    done )
}
brand_env() { # HOME ROOT ORDEN...
  local h=$1 r=$2; shift 2
  env -i PATH="$PATH" HOME="$h" XDG_CONFIG_HOME="$h/.config" XDG_DATA_HOME="$h/.local/share" XDG_STATE_HOME="$h/.local/state" \
    PLASMID_ROOT="$ROOT" BRAND_ROOT="$r" "$@"
}
mkhome() { mkdir -p "$1/.config/matugen" "$1/.config/neofetch"; cp "$ROOT/core/dotfiles/matugen/config.toml" "$1/.config/matugen/"; }
contiene() { grep -qF -- "$2" "$1"; }

R="$TMP/root"; H="$TMP/home"; mkroot "$R"; mkhome "$H"
PRE=$(snapshot "$R"); HPRE=$(snapshot "$H")
LOG="$R/.brand-cmds.log"

echo "== dry-run: no cambia nada"
OUT=$(brand_env "$H" "$R" PLASMID_DRY=1 bash "$ROOT/brand/hooks/install.sh" 2>&1)
check "dry-run imprime [dry-run]" grep -q 'dry-run' <<<"$OUT"
check "dry-run: raíz intacta" test "$(snapshot "$R")" = "$PRE"
check "dry-run: home intacto" test "$(snapshot "$H")" = "$HPRE"
check "dry-run: sin respaldo creado" test ! -e "$H/.local/share/plasmid/brand-backup"

echo "== sin consentimiento: solo espacio de usuario"
brand_env "$H" "$R" PLASMID_YES=1 bash "$ROOT/brand/hooks/install.sh" >/dev/null 2>&1 </dev/null
check "sin consentimiento: raíz intacta" test "$(snapshot "$R")" = "$PRE"
check "matugen: bloque añadido" contiene "$H/.config/matugen/config.toml" 'plasmid-brand'
brand_env "$H" "$R" PLASMID_YES=1 bash "$ROOT/brand/hooks/install.sh" >/dev/null 2>&1 </dev/null
check "matugen: bloque idempotente" test "$(grep -c '>>> plasmid-brand' "$H/.config/matugen/config.toml")" = 1
check "bienvenida desactivada" test -f "$H/.config/gnome-initial-setup-done"
check "GTK settings.ini generado" contiene "$H/.config/gtk-4.0/settings.ini" 'gtk-icon-theme-name='
check "qt6ct.conf generado" contiene "$H/.config/qt6ct/qt6ct.conf" 'custom_palette=true'
printf '[Settings]\n' > "$TMP/x"

echo "== instalación aceptada (sandbox)"
printf 'NAME  VERSION\ncore22 1\nbare 1\nsnapd 1\n' > "$TMP/snaps-vacio"
brand_env "$H" "$R" BRAND_ACCEPT=all BRAND_SNAP_LIST="$TMP/snaps-vacio" bash "$ROOT/brand/hooks/install.sh" >"$TMP/inst.log" 2>&1 </dev/null || { fail "install.sh devolvió error"; sed 's/^/   | /' "$TMP/inst.log"; }
# shellcheck disable=SC1091
. "$R/etc/os-release" 2>/dev/null
check "os-release: NAME=Plasmid" test "$NAME" = Plasmid
check "os-release: PRETTY_NAME=Plasmid" test "$PRETTY_NAME" = Plasmid
check "os-release conserva ID=ubuntu" test "$ID" = ubuntu
check "os-release conserva ID_LIKE=debian" test "$ID_LIKE" = debian
check "os-release conserva VERSION_CODENAME" test "$VERSION_CODENAME" = noble
check "os-release conserva UBUNTU_CODENAME" test "$UBUNTU_CODENAME" = noble
check "/usr/lib/os-release (base-files) intacto" contiene "$R/usr/lib/os-release" 'NAME="Ubuntu"'
check "lsb-release: DISTRIB_DESCRIPTION=Plasmid" contiene "$R/etc/lsb-release" 'DISTRIB_DESCRIPTION="Plasmid"'
check "lsb-release conserva DISTRIB_ID y CODENAME" bash -c "grep -q '^DISTRIB_ID=Ubuntu' '$R/etc/lsb-release' && grep -q '^DISTRIB_CODENAME=noble' '$R/etc/lsb-release'"
check "issue sin Ubuntu" bash -c "! grep -qi ubuntu '$R/etc/issue' '$R/etc/issue.net'"
check "apt no tocado salvo el hook" bash -c "[ \"\$(ls '$R/etc/apt/apt.conf.d')\" = 99plasmid-brand ] && [ ! -e '$R/etc/apt/sources.list' ]"
check "hook apt no hace fallar a apt" contiene "$R/etc/apt/apt.conf.d/99plasmid-brand" '|| true'
check "MOTD: scripts de Ubuntu sin permiso de ejecución" bash -c "[ ! -x '$R/etc/update-motd.d/00-header' ] && [ ! -x '$R/etc/update-motd.d/50-motd-news' ] && [ -x '$R/etc/update-motd.d/00-plasmid' ]"
check "motd-news desactivado" contiene "$R/etc/default/motd-news" 'ENABLED=0'
check "/etc/legal reemplazado" bash -c "! grep -qi ubuntu '$R/etc/legal'"
check "snapd: pin -10" contiene "$R/etc/apt/preferences.d/99-plasmid-nosnap" 'Pin-Priority: -10'
check "snapd: purga anotada" contiene "$LOG" 'apt-get purge -y snapd'
check "/etc/default/grub no se edita" test "$(cat "$R/etc/default/grub")" = "$(printf 'GRUB_DISTRIBUTOR=Ubuntu\nGRUB_CMDLINE_LINUX_DEFAULT="nvidia-drm.modeset=1"')"
check "grub.d: GRUB_DISTRIBUTOR=Plasmid" contiene "$R/etc/default/grub.d/99-plasmid.cfg" 'GRUB_DISTRIBUTOR="Plasmid"'
check "grub.d: GRUB_THEME" contiene "$R/etc/default/grub.d/99-plasmid.cfg" 'themes/plasmid/theme.txt'
GR=$(bash -c "GRUB_CMDLINE_LINUX_DEFAULT='nvidia-drm.modeset=1'; . '$R/etc/default/grub.d/99-plasmid.cfg'; echo \"\$GRUB_CMDLINE_LINUX_DEFAULT\"")
check "grub.d conserva parámetros y añade quiet splash" test "$GR" = "nvidia-drm.modeset=1 quiet splash"
check "tema GRUB instalado" test -f "$R/boot/grub/themes/plasmid/background.png"
check "tema Plymouth instalado" test -f "$R/usr/share/plymouth/themes/plasmid/plasmid.script"
check "greetd: saludo Plasmid sin Ubuntu" bash -c "grep -q -- '--greeting' '$R/etc/greetd/config.toml' && ! grep -qi ubuntu '$R/etc/greetd/config.toml'"
for c in 'update-alternatives --set default.plymouth' 'update-initramfs -u' 'update-grub' 'pro config set apt_news=false'; do
  check "orden anotada: $c" contiene "$LOG" "$c"
done
check "reaplicado idempotente (apt hook)" bash -c "A=\$(md5sum < '$R/etc/os-release'); BRAND_ROOT='$R' sh '$R/usr/local/lib/plasmid/brand-reapply' all; [ \"\$A\" = \"\$(md5sum < '$R/etc/os-release')\" ]"
rm -f "$R/etc/os-release"; ln -s ../usr/lib/os-release "$R/etc/os-release"   # base-files regenera el symlink
BRAND_ROOT="$R" sh "$R/usr/local/lib/plasmid/brand-reapply" all
check "tras actualizar base-files se reaplica" contiene "$R/etc/os-release" 'NAME="Plasmid"'

echo "== snaps presentes: no se toca snapd"
R2="$TMP/root2"; mkroot "$R2"
printf 'Name Version\nfirefox 1\ncore22 1\n' > "$TMP/snaps-firefox"
brand_env "$H" "$R2" BRAND_ACCEPT=all BRAND_SNAP_LIST="$TMP/snaps-firefox" bash "$ROOT/brand/hooks/install.sh" >"$TMP/inst2.log" 2>&1 </dev/null
check "con snaps: sin purga" bash -c "! grep -q purge '$R2/.brand-cmds.log'"
check "con snaps: aviso" grep -q 'NO toco snapd' "$TMP/inst2.log"
check "con snaps: sin pin" test ! -e "$R2/etc/apt/preferences.d/99-plasmid-nosnap"

echo "== remove restaura"
brand_env "$H" "$R" BRAND_ACCEPT=all bash "$ROOT/brand/hooks/remove.sh" >"$TMP/rem.log" 2>&1 </dev/null || { fail "remove.sh devolvió error"; sed 's/^/   | /' "$TMP/rem.log"; }
POST=$(snapshot "$R")
check "remove: raíz idéntica a la original" test "$POST" = "$PRE"
check "remove: os-release vuelve a ser symlink" test -L "$R/etc/os-release"
check "remove: modos del MOTD" test -x "$R/etc/update-motd.d/50-motd-news"
check "remove: bloque matugen quitado" bash -c "! grep -q plasmid-brand '$H/.config/matugen/config.toml'"
check "remove: respaldo borrado" test ! -e "$H/.local/share/plasmid/brand-backup"
check "remove: update-grub anotado" contiene "$LOG" 'update-alternatives --remove default.plymouth'

echo "== artefactos"
check "bash -n de hooks/bin" bash -c "for f in '$ROOT'/brand/hooks/*.sh '$ROOT'/brand/bin/* '$ROOT'/brand/system/*.sh '$ROOT'/brand/system/00-plasmid; do bash -n \"\$f\" || exit 1; done"
check "gen-assets.py compila" python3 -I -m py_compile "$ROOT/brand/tools/gen-assets.py"
check "fastfetch config.jsonc es JSON válido" python3 -I -c "import json,sys; json.load(open('$ROOT/brand/dotfiles/fastfetch/config.jsonc'))"
check "plymouth.script sin 'ubuntu'" bash -c "! grep -qi ubuntu '$ROOT'/brand/plymouth/plasmid/* 2>/dev/null"
check "grub theme sin 'ubuntu'" bash -c "! grep -qi ubuntu '$ROOT/brand/grub/plasmid/theme.txt'"
check "plantilla Qt: 21 colores por paleta" bash -c "for k in active disabled inactive; do n=\$(grep \"^\${k}_colors=\" '$ROOT/brand/dotfiles/matugen/templates/brand-qt.conf' | tr ',' '\n' | wc -l); [ \"\$n\" = 21 ] || exit 1; done"
if command -v luac5.4 >/dev/null; then check "brand.lua sintaxis" luac5.4 -p "$ROOT/brand/dotfiles/hypr/plasmid/brand.lua"; fi
if command -v shellcheck >/dev/null; then
  check "shellcheck" shellcheck -x "$ROOT"/brand/hooks/*.sh "$ROOT"/brand/bin/plasmid-theme-apply "$ROOT"/brand/system/brand-reapply.sh "$ROOT"/brand/system/00-plasmid "$ROOT/brand/tests/brand.test.sh"
else echo "  skip  shellcheck no instalado"; fi

if [ "$FALLOS" -eq 0 ]; then echo "brand: todo OK"; else echo "brand: $FALLOS fallo(s)"; exit 1; fi
