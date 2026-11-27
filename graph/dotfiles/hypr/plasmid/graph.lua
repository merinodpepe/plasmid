-- Atajo del plásmido graph: alterna la ventana del grafo de conectividad. TODO-verificar-API (ver api.lua)
-- TODO-verificar: ruta de la instancia Quickshell de Plasmid (-p) y el target IPC "graph" en el portátil.
local api = require("plasmid.api")
local d = api.d
local home = os.getenv("HOME") or ""
local qs = "qs -p " .. home .. "/.config/quickshell/plasmid/core/shell.qml"
api.bind("SUPER + SHIFT + G", d.exec(qs .. " ipc call graph toggle"))
api.rule({ match = { title = "Plasmid - grafo" }, float = true, center = true, size = "720 520" })
