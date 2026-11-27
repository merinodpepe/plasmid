local api = require("plasmid.api")
-- Modo ahorro (hardware flojo): sin blur ni sombras ni animaciones.
local function power_save()
  local f = io.open(os.getenv("HOME") .. "/.config/plasmid/config.env", "r")
  if not f then return false end
  local t = f:read("*a"); f:close()
  return t:find("POWER_SAVE=1", 1, true) ~= nil
end
local ps = power_save()
api.config({
  general = { gaps_in = 5, gaps_out = 12, border_size = 2, layout = "dwindle", allow_tearing = false },
  decoration = {
    rounding = 10,
    blur = { enabled = not ps, size = 6, passes = 2 },
    shadow = { enabled = not ps },
  },
  animations = { enabled = not ps },
  misc = { disable_hyprland_logo = true, force_default_wallpaper = 0 },
  xwayland = { force_zero_scaling = true },
})
