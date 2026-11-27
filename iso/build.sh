#!/usr/bin/env bash
# Construye una ISO de prueba de Plasmid con live-build (Ubuntu minimal + paquetes de los módulos).
#   iso/build.sh [--suite resolute] [--modules "core bio visual"] [--out DIR] [--config-only] [--dry-run]
# Requiere root, ~15 GB libres y live-build (apt install live-build). Reproducible: todo sale del repo.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=../lib/common.sh
source "$ROOT/lib/common.sh"

SUITE=${PLASMID_ISO_SUITE:-resolute}     # TODO-verificar: nombre en clave de Ubuntu 26.04
MIRROR=${PLASMID_ISO_MIRROR:-http://archive.ubuntu.com/ubuntu}
MODULES="core bio visual"
OUT="$ROOT/iso/out"; CONFIG_ONLY=0; PLASMID_DRY=0
while [ $# -gt 0 ]; do
  case $1 in
    --suite) SUITE=$2; shift;; --modules) MODULES=$2; shift;; --out) OUT=$2; shift;;
    --config-only) CONFIG_ONLY=1;; --dry-run) PLASMID_DRY=1;;
    -h|--help) sed -n '2,5p' "$0"; exit 0;;
    *) die "opción desconocida: $1";;
  esac; shift
done
export PLASMID_DRY
[[ " $MODULES " == *" sec "* ]] && die "sec nunca se incluye en una ISO (requiere consentimiento interactivo)"

WORK="$OUT/lb"
gen_config() {
  mkdir -p "$WORK/config/package-lists" "$WORK/config/includes.chroot/opt" "$WORK/config/includes.chroot/etc/skel" \
           "$WORK/config/includes.chroot/etc/systemd/system" "$WORK/config/hooks/normal"
  # Lista de paquetes = packages.txt de cada módulo (sin comentarios ni sufijo ?) + base live
  {
    printf '%s\n' ubuntu-minimal casper network-manager sudo openssh-client git curl
    for m in $MODULES; do
      [ -f "$ROOT/$m/packages.txt" ] && sed -e 's/#.*//' -e 's/?$//' -e 's/[[:space:]]//g' "$ROOT/$m/packages.txt"
    done
  } | sed '/^$/d' | sort -u > "$WORK/config/package-lists/plasmid.list.chroot"
  # Copia del repo (sin target/ ni out/) en /opt/plasmid
  mkdir -p "$WORK/config/includes.chroot/opt/plasmid"
  tar -C "$ROOT" --exclude='target' --exclude='iso/out' --exclude='.git' -cf - . | tar -C "$WORK/config/includes.chroot/opt/plasmid" -xf -
  cat > "$WORK/config/includes.chroot/etc/systemd/system/plasmid-firstboot.service" <<UNIT
[Unit]
Description=Plasmid: instalación de usuario en el primer arranque live
ConditionPathExists=!/var/lib/plasmid-firstboot
After=network-online.target
[Service]
Type=oneshot
User=ubuntu
ExecStart=/opt/plasmid/install.sh install $MODULES --yes --no-backup
ExecStartPost=/usr/bin/touch /var/lib/plasmid-firstboot
[Install]
WantedBy=multi-user.target
UNIT
  cat > "$WORK/config/hooks/normal/9000-plasmid.hook.chroot" <<'HOOK'
#!/bin/sh
set -e
id ubuntu >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo ubuntu
echo 'ubuntu:plasmid' | chpasswd
systemctl enable plasmid-firstboot.service || true
HOOK
  chmod +x "$WORK/config/hooks/normal/9000-plasmid.hook.chroot"
  cat > "$WORK/auto-config.sh" <<CFG
#!/bin/sh
lb config noauto --mode ubuntu --distribution $SUITE --parent-distribution $SUITE \\
  --mirror-bootstrap $MIRROR --mirror-chroot $MIRROR --mirror-binary $MIRROR \\
  --archive-areas "main universe" --binary-images iso-hybrid --bootloaders grub-efi \\
  --iso-application Plasmid --iso-volume Plasmid-test --apt-recommends false
CFG
  log "configuración generada en $WORK ($(wc -l < "$WORK/config/package-lists/plasmid.list.chroot") paquetes)"
}

if [ "$PLASMID_DRY" = 1 ]; then
  log "[dry-run] suite=$SUITE módulos=$MODULES out=$OUT"
  OUT=$(mktemp -d); WORK="$OUT/lb"; PLASMID_DRY=0; gen_config; rm -rf "$OUT"; exit 0
fi
gen_config
[ "$CONFIG_ONLY" = 1 ] && exit 0
[ "$(id -u)" -eq 0 ] || die "ejecuta como root (live-build lo necesita)"
have lb || die "falta live-build: apt install live-build"
avail=$(df -Pm "$OUT" | awk 'NR==2{print $4}'); [ "$avail" -ge 15000 ] || die "se necesitan ~15 GB libres (hay ${avail} MB)"
( cd "$WORK" && sh ./auto-config.sh && lb build )
log "ISO en $WORK/*.iso"
