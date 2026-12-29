--[[
  Frost Farm | Project Remastered - LOADER
  File này KHÔNG chứa code farm. Nó tải các file con từ GitHub, ghép lại theo đúng thứ tự thành MỘT đoạn mã rồi chạy.
  Phải ghép thành một đoạn (không chạy từng file riêng) vì các file con dùng chung biến local của frostfarm_core.lua.
  Lệnh nạp giữ nguyên:
    loadstring(game:HttpGet("https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/frostfarm.lua"))()
  Thứ tự nạp = thứ tự trong bảng PARTS bên dưới. Cột thứ hai: true = bắt buộc, false = tuỳ chọn (thiếu thì bỏ qua và báo).
  CHƯA CHẠY THỬ trong game.
]]

local BASE = "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/"
local PARTS = {
	{"frostfarm_core.lua", true},
	{"frostfarm_ext.lua", true},
	{"frostfarm_ext2.lua", true},
	{"frostfarm_ext3.lua", true},
	{"frostfarm_ext4.lua", true},
	{"frostfarm_ext5.lua", true},
	{"frostfarm_ext6.lua", true},
	{"frostfarm_ext7.lua", true},
	{"frostfarm_ext8.lua", true},
	{"frostfarm_ext9.lua", false},     -- khai thác mới: nhận quest từ xa, đánh xa, khiên v3
	{"frostfarm_ui.lua", true},        -- mở hàm dựng giao diện
	{"frostfarm_uiext.lua", true},
	{"frostfarm_uiext2.lua", true},
	{"frostfarm_uiext3.lua", true},
	{"frostfarm_uiext4.lua", false},   -- điều khiển cho ext9
	{"frostfarm_uiend.lua", true},     -- đóng hàm dựng giao diện và gọi nó
	{"frostfarm_fx.lua", true},        -- hiệu ứng, kết thúc bằng return
}
local FETCH_TRIES, FETCH_TIMEOUT = 3, 45

local function fetch(name)
	for attempt = 1, FETCH_TRIES do
		local ok, body = pcall(function() return game:HttpGet(BASE .. name .. "?t=" .. os.time()) end)
		if ok and type(body) == "string" and #body > 0 then return body end
		task.wait(0.5 * attempt)
	end
	return nil
end

-- Tải song song để nhanh hơn, nhưng ghép theo đúng thứ tự.
local results, remaining = {}, #PARTS
for i, part in ipairs(PARTS) do
	task.spawn(function()
		results[i] = fetch(part[1]) or false
		remaining = remaining - 1
	end)
end
local deadline = os.clock() + FETCH_TIMEOUT
while remaining > 0 and os.clock() < deadline do task.wait(0.05) end
if remaining > 0 then
	warn("[FrostFarm] tải file quá " .. FETCH_TIMEOUT .. " giây, dừng. Thử chạy lại.")
	return
end

local chunks, starts, line = {}, {}, 1
for i, part in ipairs(PARTS) do
	local body = results[i]
	if not body then
		if part[2] then
			warn("[FrostFarm] không tải được file bắt buộc " .. part[1] .. ", dừng (không chạy bản thiếu file).")
			return
		end
		warn("[FrostFarm] bỏ qua file tuỳ chọn " .. part[1] .. " (không tải được).")
	else
		if string.sub(body, 1, 3) == "\239\187\191" then body = string.sub(body, 4) end   -- bỏ BOM nếu có
		if string.sub(body, -1) ~= "\n" then body = body .. "\n" end
		starts[#starts + 1] = {line = line, name = part[1]}
		chunks[#chunks + 1] = body
		local _, newlines = string.gsub(body, "\n", "\n")
		line = line + newlines
	end
end

-- Đổi số dòng trong thông báo lỗi của đoạn đã ghép thành "file:dòng".
local function where(msg)
	msg = tostring(msg)
	local n = tonumber(string.match(msg, "FrostFarm[^:]*:(%d+):"))
	if not n then return msg end
	for i = #starts, 1, -1 do
		if n >= starts[i].line then
			return string.format("%s (file %s, dòng %d)", msg, starts[i].name, n - starts[i].line + 1)
		end
	end
	return msg
end

local fn, compileErr = loadstring(table.concat(chunks), "=FrostFarm")
if not fn then
	warn("[FrostFarm] lỗi cú pháp khi ghép file: " .. where(compileErr))
	return
end
local ran, result = pcall(fn)
if not ran then
	warn("[FrostFarm] lỗi khi chạy: " .. where(result))
	return
end
return result
