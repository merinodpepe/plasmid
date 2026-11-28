-- Capa fina sobre la API Lua de Hyprland (>=0.55). Si la API cambia, se arregla SOLO aquí.
-- TODO-verificar-API en el portátil: nombres hl.bind / hl.dsp.* / hl.config / hl.window_rule / hl.on.
local M = {}

function M.config(tbl) hl.config(tbl) end

-- Dispatchers
M.d = {}
function M.d.exec(cmd) return hl.dsp.exec_cmd(cmd) end
function M.d.close() return hl.dsp.window.close() end
function M.d.fullscreen() return hl.dsp.window.fullscreen() end
function M.d.float() return hl.dsp.window.float({ action = "toggle" }) end
function M.d.focus(dir) return hl.dsp.focus({ direction = dir }) end
function M.d.workspace(n) return hl.dsp.focus({ workspace = n }) end
function M.d.move_to_workspace(n) return hl.dsp.window.move({ workspace = n }) end

function M.bind(keys, action, opts) hl.bind(keys, action, opts) end
function M.rule(spec) hl.window_rule(spec) end
function M.layer_rule(spec) hl.layer_rule(spec) end

-- Ejecuta una vez al arrancar Hyprland.
local started = {}
function M.once(cmd)
  started[#started + 1] = cmd
end
function M.flush_autostart()
  local function go() for _, c in ipairs(started) do hl.exec_cmd(c) end end
  local ok = pcall(hl.on, "hyprland.start", go)
  if not ok then go() end
end

return M
