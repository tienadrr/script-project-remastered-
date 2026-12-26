-- Frost Farm loader: nối 2 phần thành đúng 1 chunk (core + ui) rồi chạy; sau đó nạp lớp hiệu ứng giao diện (frostfarm_fx.lua) riêng, lỗi FX không ảnh hưởng farm.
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
local result = fn()
task.spawn(function()
	local okF, fx = pcall(game.HttpGet, game, BASE .. "frostfarm_fx.lua")
	if not (okF and type(fx) == "string") then return end
	local f2, e2 = loadstring(fx, "@frostfarm_fx")
	if not f2 then
		warn("[Frost Farm FX] lỗi biên dịch: " .. tostring(e2))
		return
	end
	local ok3, e3 = pcall(f2)
	if not ok3 then warn("[Frost Farm FX] " .. tostring(e3)) end
end)
return result
