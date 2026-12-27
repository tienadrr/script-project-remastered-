-- Frost Farm loader: build có scope UI và snow tách riêng để tránh giới hạn local registers.
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local BUILD = "20261227-frostfall-overhead-shop-4"

local okA, core = pcall(game.HttpGet, game, BASE .. "frostfarm_core.lua?v=" .. BUILD)
local okB, ui = pcall(game.HttpGet, game, BASE .. "frostfarm_ui.lua?v=" .. BUILD)
if not (okA and okB and type(core) == "string" and type(ui) == "string") then
	warn("[Frost Farm] không tải được file từ GitHub")
	return
end

-- Chạy UI trong hàm con: các local của UI không cộng vào chunk core.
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
	local okF, fx = pcall(game.HttpGet, game, BASE .. "frostfarm_fx.lua?v=" .. BUILD)
	if not (okF and type(fx) == "string") then return end
	local f2, e2 = loadstring(fx, "@frostfarm_fx")
	if not f2 then
		warn("[Frost Farm FX] lỗi biên dịch: " .. tostring(e2))
		return
	end
	local ok3, e3 = pcall(f2)
	if not ok3 then warn("[Frost Farm FX] " .. tostring(e3)) end
end)

print("[Frost Farm] build " .. BUILD)
return result
