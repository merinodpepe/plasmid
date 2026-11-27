#!/usr/bin/env bash
# shellcheck shell=bash
# Quita solo el contenedor plasmid-kali del módulo sec. No toca nada más.
set -euo pipefail
PLASMID_ROOT=${PLASMID_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
# shellcheck disable=SC1091
source "$PLASMID_ROOT/lib/common.sh"

SEC_CONTAINER=plasmid-kali

if ! have distrobox; then
  warn "distrobox no está instalado; no hay contenedor que quitar"
  exit 0
fi
if [ "$PLASMID_DRY" != 1 ] && ! distrobox list --no-color 2>/dev/null | awk '{print $2}' | grep -x "$SEC_CONTAINER" >/dev/null; then
  log "no existe el contenedor $SEC_CONTAINER"
  exit 0
fi
run distrobox rm --force "$SEC_CONTAINER"
