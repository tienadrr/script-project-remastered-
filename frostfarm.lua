-- Frost Farm loader: core + ext + ext2 + ext3 + ext4 + UI + uiext. Mỗi mảnh mở rộng được biên dịch riêng trước; mảnh lỗi cú pháp bị bỏ và in rõ tên file + dòng lỗi; lỗi lúc chạy của từng mảnh cũng được in ra.
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local BUILD = "20261227-aurora-4"

local function get(file)
	local ok, body = pcall(game.HttpGet, game, BASE .. file .. "?v=" .. BUILD)
	return (ok and type(body) == "string" and #body > 0) and body or nil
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
local ext, ext2, ext3, ext4 = piece("frostfarm_ext.lua"), piece("frostfarm_ext2.lua"), piece("frostfarm_ext3.lua"), piece("frostfarm_ext4.lua")
local uiext = piece("frostfarm_uiext.lua")

local nl = string.char(10)
-- Mảnh mở rộng chạy trong pcall; lỗi lúc chạy in ra với tên mảnh. Dấu ; ngay đầu để không dính với câu lệnh trước.
local function wrap(label, src)
	return ";(function() local ok, e = pcall(function()" .. nl .. src .. nl .. "end) if not ok then warn(\"[Cày Tuyết] " .. label .. " lỗi chạy: \" .. tostring(e)) end end)()"
end
-- UI chạy trong hàm con để không cộng local vào chunk core.
local function compose(withExt)
	local parts = {core}
	if withExt and ext then parts[#parts + 1] = wrap("ext", ext) end
	if withExt and ext2 then parts[#parts + 1] = wrap("ext2", ext2) end
	if withExt and ext3 then parts[#parts + 1] = wrap("ext3", ext3) end
	if withExt and ext4 then parts[#parts + 1] = wrap("ext4", ext4) end
	parts[#parts + 1] = "local function __FrostFarmBuildUI()"
	parts[#parts + 1] = ui
	if withExt and uiext then parts[#parts + 1] = wrap("uiext", uiext) end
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
