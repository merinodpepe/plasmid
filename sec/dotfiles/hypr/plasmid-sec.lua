-- Regla de ventana para la clase "plasmid-sec" (terminal Kali de Distrobox).
-- Borde con el degradado "aura" (magenta a cian).
-- No se carga sola: debe requerirse desde la configuración de Hyprland.
-- TODO-verificar-API: la API Lua de Hyprland 0.55 (hl.window_rule, los nombres de campo
-- como border_color y el formato de color) debe confirmarse en el portátil antes de darla por buena.

local function apply()
  hl.window_rule({
    match = { class = "plasmid-sec" },
    border_size = 2,
    border_color = "rgb(ff4fd8) rgb(4fe3ff) 45deg",
  })
end

return apply
