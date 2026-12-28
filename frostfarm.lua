-- Frost Farm loader: core + ext..ext7 + UI + uiext + uiext2. Mỗi mảnh mở rộng được biên dịch riêng trước; mảnh lỗi cú pháp bị bỏ và in rõ tên file + dòng lỗi; lỗi lúc chạy của từng mảnh cũng được in ra.
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local BUILD = "20261228-aurora-8"

-- Mỗi file thử tối đa 2 lần: một lần HttpGet lỗi thoáng qua không làm rớt cả mảnh mở rộng.
local function get(file)
	for attempt = 1, 2 do
		local ok, body = pcall(game.HttpGet, game, BASE .. file .. "?v=" .. BUILD)
		if ok and type(body) == "string" and #body > 0 then return body end
		if attempt == 1 then task.wait(0.5) end
	end
	return nil
end

local core, ui = get("frostfarm_core.lua"), get("frostfarm_ui.lua")
if not (core and ui) then
	warn("[Cày Tuyết] không tải được file từ GitHub")
	return
end

local function piece(file)
	local src = get(file)
	if not src then
		warn("[Cày Tuyết] không tải được " .. file)
		return nil
	end
	local f, e = loadstring(src, "@" .. file)
	if not f then
		warn("[Cày Tuyết] " .. file .. " lỗi cú pháp, bỏ qua: " .. tostring(e))
		return nil
	end
	return src
end
local exts = {}
for _, name in ipairs({"frostfarm_ext.lua", "frostfarm_ext2.lua", "frostfarm_ext3.lua", "frostfarm_ext4.lua", "frostfarm_ext5.lua", "frostfarm_ext6.lua", "frostfarm_ext7.lua"}) do
	exts[#exts + 1] = {label = name, src = piece(name)}
end
local uiext = piece("frostfarm_uiext.lua")
local uiext2 = piece("frostfarm_uiext2.lua")

local nl = string.char(10)
-- Mảnh mở rộng chạy trong pcall; lỗi lúc chạy in ra với tên mảnh. Dấu ; ngay đầu để không dính với câu lệnh trước.
local function wrap(label, src)
	return ";(function() local ok, e = pcall(function()" .. nl .. src .. nl .. "end) if not ok then warn(\"[Cày Tuyết] " .. label .. " lỗi chạy: \" .. tostring(e)) end end)()"
end
-- UI chạy trong hàm con để không cộng local vào chunk core.
local function compose(withExt)
	local parts = {core}
	if withExt then
		for _, e in ipairs(exts) do
			if e.src then parts[#parts + 1] = wrap(e.label, e.src) end
		end
	end
	parts[#parts + 1] = "local function __FrostFarmBuildUI()"
	parts[#parts + 1] = ui
	if withExt and uiext then parts[#parts + 1] = wrap("uiext", uiext) end
	if withExt and uiext2 then parts[#parts + 1] = wrap("uiext2", uiext2) end
	parts[#parts + 1] = "end"
	parts[#parts + 1] = "return __FrostFarmBuildUI()"
	return table.concat(parts, nl)
end

local fn, err = loadstring(compose(true), "@frostfarm")
if not fn then
	warn("[Cày Tuyết] bản mở rộng lỗi biên dịch, dùng bản cũ: " .. tostring(err))
	fn, err = loadstring(compose(false), "@frostfarm")
end
if not fn then
	warn("[Cày Tuyết] lỗi biên dịch: " .. tostring(err))
	return
end

local runOk, result = pcall(fn)
if not runOk then
	warn("[Cày Tuyết] lỗi khởi chạy: " .. tostring(result))
	return
end

task.spawn(function()
	local fx = get("frostfarm_fx.lua")
	if not fx then return end
	local f2, e2 = loadstring(fx, "@frostfarm_fx")
	if not f2 then
		warn("[Cày Tuyết FX] lỗi biên dịch: " .. tostring(e2))
		return
	end
	local ok3, e3 = pcall(f2)
	if not ok3 then warn("[Cày Tuyết FX] " .. tostring(e3)) end
end)

print("[Cày Tuyết] build " .. BUILD)
return result
