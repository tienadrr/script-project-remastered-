-- Frost Farm loader: core giữ scope chính; UI chạy trong hàm riêng để tách local registers.
-- Các biến core được UI dùng sẽ trở thành upvalue, tránh vượt giới hạn 200 local registers
-- khi ghép hai file thành một chunk. FX vẫn nạp riêng để lỗi hiệu ứng không ảnh hưởng farm.
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"

local okA, core = pcall(game.HttpGet, game, BASE .. "frostfarm_core.lua")
local okB, ui = pcall(game.HttpGet, game, BASE .. "frostfarm_ui.lua")
if not (okA and okB and type(core) == "string" and type(ui) == "string") then
	warn("[Frost Farm] không tải được file từ GitHub")
	return
end

-- Không nối UI trực tiếp vào scope top-level của core: số local tích lũy sẽ chạm giới hạn Luau.
local nl = string.char(10)
local source = core
	.. nl .. "local function __FrostFarmBuildUI()" .. nl
	.. ui
	.. nl .. "end" .. nl .. "return __FrostFarmBuildUI()"

local fn, err = loadstring(source, "@frostfarm")
if not fn then
	warn("[Frost Farm] lỗi biên dịch: " .. tostring(err))
	return
end

local runOk, result = pcall(fn)
if not runOk then
	warn("[Frost Farm] lỗi khởi chạy: " .. tostring(result))
	return
end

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
