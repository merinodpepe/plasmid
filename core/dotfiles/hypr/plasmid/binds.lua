local api = require("plasmid.api")
local d = api.d
local M = "SUPER"
api.bind(M .. " + Return", d.exec("kitty"))
api.bind(M .. " + Q", d.close())
api.bind(M .. " + F", d.fullscreen())
api.bind(M .. " + V", d.float())
api.bind(M .. " + Space", d.exec("qs -c caelestia ipc call drawers toggle launcher"))
api.bind(M .. " + L", d.exec("qs -c caelestia ipc call lock lock"))
api.bind(M .. " + W", d.exec("plasmid-wallpaper next"))
api.bind(M .. " + SHIFT + M", d.exec("plasmid-reduce-motion toggle"))
for key, dir in pairs({ left = "l", right = "r", up = "u", down = "d" }) do
  api.bind(M .. " + " .. key, d.focus(dir))
end
for i = 1, 9 do
  api.bind(M .. " + " .. i, d.workspace(i))
  api.bind(M .. " + SHIFT + " .. i, d.move_to_workspace(i))
end
