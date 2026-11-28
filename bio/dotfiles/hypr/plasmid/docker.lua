-- Docker (módulo bio): atajo para abrir el gestor visual (plasmid-docker ui, lazydocker en kitty).
-- Módulo opcional cargado desde hyprland.lua, como desk.lua. TODO-verificar-API (ver core/dotfiles/hypr/plasmid/api.lua).
local api = require("plasmid.api")
local d = api.d

api.bind("SUPER + SHIFT + D", d.exec("plasmid-docker ui"))
-- Ventana flotante y centrada para la clase plasmid-docker. TODO-verificar-API: claves de window_rule.
api.rule({ match = { class = "plasmid-docker" }, float = true, center = true })
