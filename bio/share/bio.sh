# shellcheck shell=bash
# Integración de shell de Plasmid bio (bash/zsh). Se carga desde ~/.bashrc / ~/.zshrc con un bloque marcado.
# NO activa nada por defecto: el entorno base de la shell sigue siendo el del sistema.
#   bioon [bio|estructuras|gpu]   activa el entorno en ESTA shell (por defecto: bio)
#   bioff                         lo desactiva
# Alias: bio = bioon
__plasmid_sh() { if [ -n "${ZSH_VERSION:-}" ]; then echo zsh; else echo bash; fi; }
bioon() {
  local e=${1:-bio}
  [ -n "${PLASMID_BIO_ENV:-}" ] && bioff
  __PLASMID_OLD_PATH=$PATH
  eval "$(plasmid-bio hook "$e" "$(__plasmid_sh)")" || return 1
  local d="${XDG_RUNTIME_DIR:-/tmp}/plasmid"; mkdir -p "$d" 2>/dev/null && printf '%s\n' "$e" > "$d/bio-env"
  echo "entorno bio '$e' activo (bioff para salir)"
}
bioff() {
  [ -n "${PLASMID_BIO_ENV:-}" ] || { echo "ningún entorno bio activo"; return 0; }
  if command -v micromamba >/dev/null 2>&1 && [ "$(type -t micromamba)" = function ]; then micromamba deactivate
  elif [ "$(type -t conda)" = function ]; then conda deactivate
  elif [ -n "${__PLASMID_OLD_PATH:-}" ]; then PATH=$__PLASMID_OLD_PATH; unset CONDA_PREFIX CONDA_DEFAULT_ENV PIXI_ENVIRONMENT_NAME PIXI_PROJECT_ROOT; fi
  unset PLASMID_BIO_ENV RSTUDIO_WHICH_R R_LIBS_USER __PLASMID_OLD_PATH
  rm -f "${XDG_RUNTIME_DIR:-/tmp}/plasmid/bio-env"
}
alias bio=bioon
