# Contrato de módulo

Cada módulo es un directorio de primer nivel con `module.toml`:

```toml
name = "bio"
description = "Una línea"
requires = ["core"]
default = false
```

Contenido opcional (el instalador lo procesa en este orden):

| Ruta | Destino |
|------|---------|
| `packages.txt` | `apt-get install` (una línea por paquete; `paquete?` = opcional; `#` comentario). Solo repos oficiales de Ubuntu. |
| `dotfiles/` | espejo de `~/.config/` |
| `qml/` | `~/.config/quickshell/plasmid/<módulo>/` |
| `bin/` | `~/.local/bin/` |
| `systemd/` | `~/.config/systemd/user/` (se activan con `enable`) |
| `hooks/precheck.sh` | se ejecuta antes de copiar nada; salida != 0 omite el módulo (p. ej. consentimiento) |
| `hooks/install.sh` | se ejecuta con `bash`; `source "$PLASMID_ROOT/lib/common.sh"` da `log run have conf_set install_tree ...` |
| `hooks/remove.sh` | idem al quitar |

Variables de entorno para los hooks: `PLASMID_ROOT PLASMID_DRY(0/1) PLASMID_BIO_MODE PLASMID_BIO_PACKAGES PLASMID_DRAGON PLASMID_POWER_SAVE PLASMID_HAS_NVIDIA PLASMID_GPU_CLASS PLASMID_SEC_ACCEPT`.

Reglas: todo mutante pasa por `run`/helpers (respeta `--dry-run`); nada de repos de terceros en apt; todo en user space; los hooks deben pasar shellcheck.
Config de runtime: `~/.config/plasmid/config.env` (`KEY=VALUE`).
