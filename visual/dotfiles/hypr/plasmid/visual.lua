-- Atajos del plásmido visual. TODO-verificar-API (ver core/dotfiles/hypr/plasmid/api.lua)
local api = require("plasmid.api")
local d = api.d
api.bind("SUPER + P", d.exec("plasmid-progmode toggle"))
api.bind("SUPER + SHIFT + Return", d.exec("plasmid-term new"))
api.bind("SUPER + O", d.exec("kitty --class plasmid-picker plasmid-proj pick"))
api.bind("SUPER + SHIFT + O", d.exec("kitty --class plasmid-picker plasmid-term pick"))
api.rule({ match = { class = "plasmid-picker" }, float = true, center = true, size = "900 500" })
