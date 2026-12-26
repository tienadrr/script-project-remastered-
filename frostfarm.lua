-- Frost Farm loader: nối 2 phần thành đúng 1 chunk (core + ui) rồi chạy.
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local okA, core = pcall(game.HttpGet, game, BASE .. "frostfarm_core.lua")
local okB, ui = pcall(game.HttpGet, game, BASE .. "frostfarm_ui.lua")
if not (okA and okB and type(core) == "string" and type(ui) == "string") then
	warn("[Frost Farm] không tải được file từ GitHub")
	return
end
local fn, err = loadstring(core .. "\n" .. ui, "@frostfarm")
if not fn then
	warn("[Frost Farm] lỗi biên dịch: " .. tostring(err))
	return
end
return fn()
