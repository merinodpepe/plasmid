# Documentación de Plasmid

| Documento | Contenido |
|-----------|-----------|
| [MODULE_API.md](MODULE_API.md) | contrato de módulo: `module.toml`, hooks, variables de entorno |
| [core.md](core.md) | módulo `core`: qué instala, atajos, compilar Hyprland 0.55+ y Quickshell, protocolo de microtrackd |
| [visual.md](visual.md) | módulo `visual`: Spotify, terminales y proyectos, Modo Programación, dragón, hélice, shaders y máscara |
| [sec.md](sec.md) | módulo `sec` (ciberseguridad, opcional) |
| [../desk/docs/desk.md](../desk/docs/desk.md) | módulo `desk` (escritorio: barra, paneles, atajos, límites, pruebas en el portátil) |
| [../bio/docs/bio.md](../bio/docs/bio.md) | módulo `bio` (bioinformática) |

## Pruebas

```bash
./tests/run-all.sh             # todas las suites: tests/, bio/tests/ y sec/tests/
VERBOSE=1 ./tests/run-all.sh   # con la salida completa de cada suite
```
