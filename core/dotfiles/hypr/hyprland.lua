-- Plasmid: punto de entrada de Hyprland (Lua). Cada submódulo se carga con pcall:
-- un error en uno NO tumba la sesión; se anota en ~/.local/state/plasmid/lua-errors.log
local home = os.getenv("HOME")
package.path = home .. "/.config/hypr/?.lua;" .. package.path

local function load(name, optional)
  local ok, err = pcall(require, name)
  if not ok and not (optional and tostring(err):find("module '" .. name .. "' not found", 1, true)) then
    os.execute("mkdir -p '" .. home .. "/.local/state/plasmid'")
    local f = io.open(home .. "/.local/state/plasmid/lua-errors.log", "a")
    if f then f:write(os.date("%F %T"), " ", name, ": ", tostring(err), "\n"); f:close() end
  end
end

for _, m in ipairs({ "env", "monitors", "input", "tablet", "look", "binds", "rules", "autostart" }) do
  load("plasmid." .. m)
end
-- Módulos opcionales (los instala cada plásmido): desk, visual, bio, docker (bio), sec, graph, layout
for _, m in ipairs({ "desk", "visual", "bio", "docker", "sec", "graph", "layout", "brand" }) do load("plasmid." .. m, true) end
-- Overrides del usuario (no se pisa al reinstalar)
load("user", true)
