-- Escritorio Plasmid (desk): estilo de ventanas y atajos de paneles. TODO-verificar-API (ver api.lua).
local api = require("plasmid.api")
local d = api.d

local function power_save()
  local f = io.open(os.getenv("HOME") .. "/.config/plasmid/config.env", "r")
  if not f then return false end
  local t = f:read("*a"); f:close()
  return t:find("POWER_SAVE=1", 1, true) ~= nil
end
local ps = power_save()

-- Ventanas: sombras suaves, borde con degradado, desenfoque y esquinas redondeadas.
api.config({
  general = {
    gaps_in = 6, gaps_out = { top = 52, right = 14, bottom = 14, left = 14 }, -- hueco para la barra
    border_size = 2,
    col = { active_border = { colors = { "rgba(a6c8ffee)", "rgba(dabce2ee)" }, angle = 45 },
            inactive_border = "rgba(44495566)" },
  },
  decoration = {
    rounding = 14,
    active_opacity = 1.0, inactive_opacity = ps and 1.0 or 0.94,
    shadow = { enabled = not ps, range = 28, render_power = 3, color = "rgba(00000066)", offset = "0 8" },
    blur = { enabled = not ps, size = 8, passes = 3, noise = 0.02, brightness = 0.9, vibrancy = 0.2 },
  },
})
-- Capas de Quickshell con desenfoque (paneles de cristal).
if not ps then
  for _, ns in ipairs({ "plasmid-.*" }) do
    pcall(function() api.layer_rule({ match = { namespace = ns }, blur = true, ignore_alpha = 0.2 }) end)
  end
end

-- Atajos de paneles
api.bind("SUPER + C", d.exec("plasmid-panel center"))
api.bind("SUPER + T", d.exec("plasmid-panel screentime"))
api.bind("SUPER + I", d.exec("plasmid-panel input"))
api.bind("SUPER + N", d.exec("plasmid-panel net"))
api.bind("SUPER + E", d.exec("plasmid-panel eq"))
api.bind("SUPER + M", d.exec("plasmid-panel player"))
api.bind("SUPER + SHIFT + W", d.exec("plasmid-panel wallpapers"))
api.bind("SUPER + X", d.exec("plasmid-panel power"))
api.bind("SUPER + Tab", d.exec("plasmid-panel overview"))
api.bind("SUPER + Escape", d.exec("plasmid-panel close"))
