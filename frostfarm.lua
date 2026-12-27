-- Frost Farm loader (Lite). Bản đầy đủ cũ: frostfarm_classic.lua
local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local BUILD = "20261227-lite-1"

local ok, src = pcall(game.HttpGet, game, BASE .. "frostfarm_lite.lua?v=" .. BUILD)
if not (ok and type(src) == "string" and #src > 1000) then
	warn("[Frost Farm] không tải được frostfarm_lite.lua từ GitHub")
	return
end

local fn, err = loadstring(src, "@frostfarm_lite")
if not fn then
	warn("[Frost Farm] lỗi biên dịch: " .. tostring(err))
	return
end

local runOk, result = pcall(fn)
if not runOk then
	warn("[Frost Farm] lỗi khởi chạy: " .. tostring(result))
	return
end
return result
