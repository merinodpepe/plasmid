#!/usr/bin/env bash
# shellcheck shell=bash
# Hook de instalación del módulo sec: crea el contenedor plasmid-kali con Distrobox.
# Solo se ejecuta si hooks/precheck.sh ha dado el consentimiento. Respeta PLASMID_DRY.
set -euo pipefail
PLASMID_ROOT=${PLASMID_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
# shellcheck disable=SC1091
source "$PLASMID_ROOT/lib/common.sh"
# shellcheck disable=SC1091
source "$PLASMID_ROOT/lib/ui.sh"

SEC_CONTAINER=plasmid-kali
SEC_IMAGE=docker.io/kalilinux/kali-rolling

# Devuelve 0 si ya existe un contenedor con ese nombre exacto.
container_exists() {
  distrobox list --no-color 2>/dev/null | awk '{print $2}' | grep -x "$SEC_CONTAINER" >/dev/null
}

log "módulo sec: contenedor $SEC_CONTAINER ($SEC_IMAGE)"
if [ "$PLASMID_DRY" != 1 ]; then
  have distrobox || die "falta distrobox (paquete 'distrobox' de packages.txt)"
  have podman || die "falta podman (paquete 'podman' de packages.txt)"
fi

if [ "$PLASMID_DRY" != 1 ] && container_exists; then
  log "el contenedor $SEC_CONTAINER ya existe; no se recrea"
else
  run distrobox create --yes --name "$SEC_CONTAINER" --image "$SEC_IMAGE"
fi

# Metapaquete de herramientas: opcional y confirmado (en --yes o sin TTY, no se instala).
if [ "$PLASMID_DRY" = 1 ] || ui_confirm "¿Instalar también kali-tools-top10 dentro de $SEC_CONTAINER? (descarga grande)" n; then
  run distrobox enter -n "$SEC_CONTAINER" -- sudo apt-get update
  run distrobox enter -n "$SEC_CONTAINER" -- sudo apt-get install -y kali-tools-top10
else
  log "kali-tools-top10 omitido; puedes instalarlo luego dentro del contenedor"
fi

log "sec preparado. Abre la terminal con: plasmid-sec-shell"
