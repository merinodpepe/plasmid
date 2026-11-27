# Módulo graph: grafo de conectividad

Muestra en una ventana flotante cómo está conectado el equipo: interfaces, gateway, DNS,
redes Wi-Fi/Ethernet, dispositivos Bluetooth y conexiones TCP establecidas agrupadas por proceso.
Es estático (una foto cada 10 s), no hace tráfico propio y no necesita privilegios.

## Instalación

`graph` es opcional (`default = false`) y requiere `core`. Se instala con el instalador como cualquier módulo.

El instalador copia:

| Fichero | Destino |
|---------|---------|
| `bin/plasmid-graph-collect` | `~/.local/bin/` |
| `systemd/plasmid-graph.service` | `~/.config/systemd/user/` (se activa solo) |
| `qml/*.qml` | `~/.config/quickshell/plasmid/graph/` |
| `dotfiles/hypr/plasmid/graph.lua` | `~/.config/hypr/plasmid/graph.lua` |

## Uso

- El servicio `plasmid-graph.service` escribe cada 10 s `$XDG_RUNTIME_DIR/plasmid/graph.json`.
- La ventana se alterna con **SUPER+SHIFT+G** (llama a `qs -p ~/.config/quickshell/plasmid/core/shell.qml ipc call graph toggle`).
- Desde terminal: `plasmid-graph-collect` imprime el grafo en JSON.

Formato de salida:

```json
{"nodes":[{"id":"host","kind":"host","label":"mihost"}],
 "edges":[{"from":"host","to":"if:wlp3s0","kind":"iface"}]}
```

Tipos (`kind`) de nodo: `host`, `interface`, `gateway`, `dns`, `wifi`, `ethernet`, `bluetooth`, `process`, `remote`.

## Fuentes

| Dato | Comando | Si falta |
|------|---------|----------|
| Interfaces, IPv4 | `ip -j addr` | sin nodos de interfaz |
| Gateway | `ip -j route` (ruta `default`) | sin gateway |
| DNS | `resolvectl dns`, si no `/etc/resolv.conf` | sin nodos DNS |
| Wi-Fi / Ethernet | `nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status` | sin dispositivos |
| Bluetooth | `bluetoothctl devices` | sin dispositivos |
| TCP establecido | `ss -tnp -H` (solo `ESTAB`, agrupado por proceso) | sin conexiones |

Toda herramienta ausente se omite sin error.

## Pruebas y fixtures

`PLASMID_GRAPH_FIXTURES=DIR` hace que el colector lea ficheros de `DIR` en lugar de ejecutar comandos:
`ip-addr.json`, `ip-route.json`, `resolvectl-dns.txt`, `resolv.conf`, `nmcli-device.txt`,
`bluetoothctl-devices.txt`, `ss-tnp.txt`, `uname.txt`. Un fichero ausente equivale a herramienta ausente.

```sh
./graph/tests/graph.test.sh
```

## Pendiente de verificar en el portátil

- Ruta de la instancia Quickshell (`qs -p`) y target IPC `graph`: `graph/dotfiles/hypr/plasmid/graph.lua`.
- Que `FileView` con `watchChanges` siga al fichero tras el `mv` atómico del servicio (`graph/qml/Graph.qml`).
- Ventana flotante: la regla de Hyprland matchea el título `Plasmid - grafo`.
