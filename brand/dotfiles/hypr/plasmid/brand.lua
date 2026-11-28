-- Plasmid brand: variables de tema para Qt/cursor. Se carga con pcall desde hyprland.lua (módulo opcional "brand").
local api = require("plasmid.api")

local function conf(key)
  local f = io.open((os.getenv("HOME") or "") .. "/.config/plasmid/config.env", "r")
  if not f then return nil end
  local v
  for line in f:lines() do
    local k, val = line:match("^([%w_]+)=(.*)$")
    if k == key then v = val end
  end
  f:close()
  return v
end

local cursor = conf("BRAND_CURSOR") or "Adwaita"
api.config({ env = {
  QT_QPA_PLATFORMTHEME = "qt6ct",
  XCURSOR_THEME = cursor,
  HYPRCURSOR_THEME = cursor,
  XCURSOR_SIZE = "24",
  HYPRCURSOR_SIZE = "24",
} })
api.once("hyprctl setcursor " .. cursor .. " 24")
