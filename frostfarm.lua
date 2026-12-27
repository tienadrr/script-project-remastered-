-- Frost Farm loader: core + ext (bay, farm, gom, ồn) + UI + uiext (giao diện sáng, avatar). Ext lỗi biên dịch thì tự về bản cũ.
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local BUILD = "20261227-aurora-1"

local function get(file)
	local ok, body = pcall(game.HttpGet, game, BASE .. file .. "?v=" .. BUILD)
	return (ok and type(body) == "string" and #body > 0) and body or nil
end

local core, ui = get("frostfarm_core.lua"), get("frostfarm_ui.lua")
if not (core and ui) then
	warn("[Frost Farm] không tải được file từ GitHub")
	return
end
local ext, uiext = get("frostfarm_ext.lua"), get("frostfarm_uiext.lua")

local nl = string.char(10)
-- UI chạy trong hàm con để không cộng local vào chunk core; ext/uiext bọc pcall nên lỗi lúc chạy không phá bản gốc.
local function compose(withExt)
	local parts = {core}
	if withExt and ext then parts[#parts + 1] = "pcall(function()" .. nl .. ext .. nl .. "end)" end
	parts[#parts + 1] = "local function __FrostFarmBuildUI()"
	parts[#parts + 1] = ui
	if withExt and uiext then parts[#parts + 1] = "pcall(function()" .. nl .. uiext .. nl .. "end)" end
	parts[#parts + 1] = "end"
	parts[#parts + 1] = "return __FrostFarmBuildUI()"
	return table.concat(parts, nl)
end

local fn, err = loadstring(compose(true), "@frostfarm")
if not fn then
	warn("[Frost Farm] bản mở rộng lỗi biên dịch, dùng bản cũ: " .. tostring(err))
	fn, err = loadstring(compose(false), "@frostfarm")
end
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
	local fx = get("frostfarm_fx.lua")
	if not fx then return end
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
