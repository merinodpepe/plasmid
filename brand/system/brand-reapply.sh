#!/bin/sh
# Reaplica la identidad Plasmid sobre ficheros que base-files (u otros paquetes) pueden regenerar.
# Instalado en /usr/local/lib/plasmid/brand-reapply (propiedad de root: el hook de apt lo ejecuta como root).
# Uso: brand-reapply [all|identity|motd]      BRAND_ROOT=/prefijo para pruebas
# Config: $BRAND_ROOT/etc/plasmid/brand.conf  (IDENTITY=1, MOTD=1)
# NO toca: ID=ubuntu, ID_LIKE=debian, VERSION*, UBUNTU_CODENAME, DISTRIB_ID, DISTRIB_CODENAME ni /etc/apt.
R=${BRAND_ROOT:-/}; R=${R%/}
IDENTITY=0; MOTD=0
# shellcheck disable=SC1090,SC1091
[ -r "$R/etc/plasmid/brand.conf" ] && . "$R/etc/plasmid/brand.conf"
what=${1:-all}

tmp=$(mktemp) || exit 0
trap 'rm -f "$tmp"' EXIT

# put_if_diff DESTINO: instala $tmp (0644) solo si cambia; sustituye symlinks por fichero real.
put_if_diff() {
  if [ -f "$1" ] && [ ! -L "$1" ] && cmp -s "$tmp" "$1"; then return 0; fi
  rm -f "$1"
  cat "$tmp" > "$1" && chmod 0644 "$1"
}

do_identity() {
  src="$R/usr/lib/os-release"
  [ -r "$src" ] || src="$R/etc/os-release"
  if [ -r "$src" ]; then
    sed -e 's/^NAME=.*/NAME="Plasmid"/' -e 's/^PRETTY_NAME=.*/PRETTY_NAME="Plasmid"/' \
        -e '/^ANSI_COLOR=/d' "$src" > "$tmp"
    grep -q '^ID_LIKE=' "$tmp" || echo 'ID_LIKE=debian' >> "$tmp"
    echo 'ANSI_COLOR="38;2;125;207;255"' >> "$tmp"
    put_if_diff "$R/etc/os-release"
  fi
  if [ -f "$R/etc/lsb-release" ]; then
    sed 's/^DISTRIB_DESCRIPTION=.*/DISTRIB_DESCRIPTION="Plasmid"/' "$R/etc/lsb-release" > "$tmp"
    put_if_diff "$R/etc/lsb-release"
  fi
  printf 'Plasmid \\n \\l\n\n' > "$tmp"; put_if_diff "$R/etc/issue"
  printf 'Plasmid\n' > "$tmp"; put_if_diff "$R/etc/issue.net"
}

do_motd() {
  for f in "$R"/etc/update-motd.d/*; do
    [ -f "$f" ] || continue
    [ "$(basename "$f")" = 00-plasmid ] && continue
    chmod -x "$f"
  done
  if [ -f "$R/etc/default/motd-news" ]; then
    sed 's/^ENABLED=.*/ENABLED=0/' "$R/etc/default/motd-news" > "$tmp"
    cmp -s "$tmp" "$R/etc/default/motd-news" || cat "$tmp" > "$R/etc/default/motd-news"
  fi
}

case $what in all|identity) [ "$IDENTITY" = 1 ] && do_identity;; esac
case $what in all|motd) [ "$MOTD" = 1 ] && do_motd;; esac
exit 0
