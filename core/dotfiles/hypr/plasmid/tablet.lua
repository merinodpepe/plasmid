-- Tableta Wacom (módulo core). Lee ~/.config/plasmid/tablet.env (lo escribe plasmid-tablet)
-- y aplica el mapeo a monitor, la región y la orientación. Sin fichero no hace nada.
-- Se carga con pcall desde hyprland.lua: un error aquí no tumba la sesión.
-- TODO-verificar-API (Hyprland 0.55 Lua): que `input.tablet` admita output, transform,
-- region_position y region_size como tabla de config. Si el mapeo debe ser por dispositivo
-- (hl.device), cambiar apply() aquí y no en otro sitio.
local api = require("plasmid.api")
local M = {}

-- parse(txt) -> { CLAVE = valor }. Ignora comentarios y líneas sin "=".
function M.parse(txt)
  local t = {}
  for linea in (txt or ""):gmatch("[^\n]+") do
    local k, v = linea:match("^%s*([A-Z_]+)%s*=%s*(.-)%s*$")
    if k then t[k] = v end
  end
  return t
end

-- config(env) -> tabla input.tablet con solo las claves presentes y válidas.
function M.config(env)
  local tab = {}
  if env.TABLET_OUTPUT and env.TABLET_OUTPUT ~= "" then tab.output = env.TABLET_OUTPUT end
  local t = tonumber(env.TABLET_TRANSFORM or "")
  if t and t >= 0 and t <= 3 then tab.transform = math.floor(t) end
  local x, y = (env.TABLET_REGION_POS or ""):match("^(%d+),(%d+)$")
  local w, h = (env.TABLET_REGION_SIZE or ""):match("^(%d+)x(%d+)$")
  if x and w then
    tab.region_position = { tonumber(x), tonumber(y) }
    tab.region_size = { tonumber(w), tonumber(h) }
  end
  return tab
end

-- apply(env) -> true si había algo que aplicar.
function M.apply(env)
  local tab = M.config(env)
  if next(tab) == nil then return false end
  api.config({ input = { tablet = tab } }) -- TODO-verificar-API: clave `tablet` dentro de `input`
  return true
end

local home = os.getenv("HOME") or ""
local f = io.open(home .. "/.config/plasmid/tablet.env", "r")
if f then
  local txt = f:read("*a")
  f:close()
  M.apply(M.parse(txt))
end

return M
