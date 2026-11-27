#!/usr/bin/env bash
# shellcheck shell=bash
# Detector de hardware. Variables resultantes:
#  HW_RAM_MB HW_CPU_CORES HW_DISK_FREE_MB HW_HAS_BATTERY HW_GPU_NAME
#  HW_GPU_VENDOR (nvidia|amd|intel|vm|none|unknown)  HW_GPU_CLASS (none|weak|ok|strong)
#  HW_HAS_NVIDIA HW_POWER_SAVE (1 => modo ahorro: fondo estático)
# Overrides para tests: PLASMID_FAKE_RAM_MB, PLASMID_FAKE_DISK_MB, PLASMID_FAKE_LSPCI (fichero),
#  PLASMID_FAKE_BATTERY (0/1).

hw_detect() {
  local meminfo=${PLASMID_FAKE_MEMINFO:-/proc/meminfo} kb
  if [ -n "${PLASMID_FAKE_RAM_MB:-}" ]; then HW_RAM_MB=$PLASMID_FAKE_RAM_MB
  else kb=$(awk '/^MemTotal:/{print $2}' "$meminfo" 2>/dev/null); HW_RAM_MB=$(( ${kb:-0} / 1024 )); fi

  HW_CPU_CORES=$(nproc 2>/dev/null || echo 1)

  if [ -n "${PLASMID_FAKE_DISK_MB:-}" ]; then HW_DISK_FREE_MB=$PLASMID_FAKE_DISK_MB
  else HW_DISK_FREE_MB=$(df -Pm "${HOME:-/}" 2>/dev/null | awk 'NR==2{print $4}'); HW_DISK_FREE_MB=${HW_DISK_FREE_MB:-0}; fi

  if [ -n "${PLASMID_FAKE_BATTERY:-}" ]; then HW_HAS_BATTERY=$PLASMID_FAKE_BATTERY
  elif compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then HW_HAS_BATTERY=1; else HW_HAS_BATTERY=0; fi

  local pci=""
  if [ -n "${PLASMID_FAKE_LSPCI:-}" ]; then pci=$(cat "$PLASMID_FAKE_LSPCI")
  elif command -v lspci >/dev/null 2>&1; then pci=$(lspci 2>/dev/null)
  fi
  pci=$(printf '%s\n' "$pci" | grep -Ei 'vga|3d controller|display controller' || true)
  HW_GPU_NAME=$(printf '%s\n' "$pci" | head -n1 | sed 's/^[^:]*:[^:]*: *//')
  [ -z "$HW_GPU_NAME" ] && HW_GPU_NAME=none

  HW_HAS_NVIDIA=0
  printf '%s' "$pci" | grep -qi nvidia && HW_HAS_NVIDIA=1

  if [ -z "$pci" ]; then HW_GPU_VENDOR=none; HW_GPU_CLASS=none
  elif printf '%s' "$pci" | grep -Eqi 'virtio|vmware|qxl|virtualbox|vbox|microsoft|llvmpipe|bochs|cirrus'; then
    HW_GPU_VENDOR=vm; HW_GPU_CLASS=none
  elif [ "$HW_HAS_NVIDIA" = 1 ]; then HW_GPU_VENDOR=nvidia; HW_GPU_CLASS=strong
  elif printf '%s' "$pci" | grep -Eqiw 'amd|ati|radeon|advanced micro devices'; then
    HW_GPU_VENDOR=amd
    if printf '%s' "$pci" | grep -Eqi 'radeon rx|navi|radeon pro|rdna'; then HW_GPU_CLASS=strong; else HW_GPU_CLASS=ok; fi
  elif printf '%s' "$pci" | grep -qi intel; then
    HW_GPU_VENDOR=intel
    if printf '%s' "$pci" | grep -Eqi 'arc|iris|xe'; then HW_GPU_CLASS=ok
    elif printf '%s' "$pci" | grep -Eqi 'uhd' && [ "$HW_RAM_MB" -ge 4096 ]; then HW_GPU_CLASS=ok
    else HW_GPU_CLASS=weak; fi
  else HW_GPU_VENDOR=unknown; HW_GPU_CLASS=weak; fi

  HW_POWER_SAVE=0
  case $HW_GPU_CLASS in none|weak) HW_POWER_SAVE=1;; esac
  [ "$HW_RAM_MB" -lt 4096 ] && HW_POWER_SAVE=1
  return 0
}

hw_print() {
  cat <<OUT
RAM:        ${HW_RAM_MB} MB
CPU:        ${HW_CPU_CORES} núcleos
Disco libre: ${HW_DISK_FREE_MB} MB
Batería:    $([ "$HW_HAS_BATTERY" = 1 ] && echo sí || echo no)
GPU:        ${HW_GPU_NAME} [${HW_GPU_VENDOR}/${HW_GPU_CLASS}]
NVIDIA/CUDA: $([ "$HW_HAS_NVIDIA" = 1 ] && echo sí || echo no)
Modo ahorro: $([ "$HW_POWER_SAVE" = 1 ] && echo "ACTIVADO (fondo estático)" || echo desactivado)
OUT
}

hw_json() {
  printf '{"ram_mb":%s,"cpu_cores":%s,"disk_free_mb":%s,"battery":%s,"gpu_name":"%s","gpu_vendor":"%s","gpu_class":"%s","nvidia":%s,"power_save":%s}\n' \
    "$HW_RAM_MB" "$HW_CPU_CORES" "$HW_DISK_FREE_MB" "$HW_HAS_BATTERY" "${HW_GPU_NAME//\"/}" "$HW_GPU_VENDOR" "$HW_GPU_CLASS" "$HW_HAS_NVIDIA" "$HW_POWER_SAVE"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  hw_detect
  if [ "${1:-}" = "--json" ]; then hw_json; else hw_print; fi
fi
