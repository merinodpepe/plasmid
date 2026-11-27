-- Atajo del editor de layouts (módulo layout). TODO-verificar-API (ver core/dotfiles/hypr/plasmid/api.lua).
local api = require("plasmid.api")
local d = api.d
local shell = (os.getenv("HOME") or "") .. "/.config/quickshell/plasmid/core/shell.qml"
api.bind("SUPER + SHIFT + L", d.exec("qs -p " .. shell .. " ipc call layout toggle"))
