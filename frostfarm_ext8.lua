;(function() local ok, e = pcall(function()
-- Frost Farm EXT8: khiên bảo vệ v2 (chỉ số nghi vấn + tự ẩn thân), đổi vũ khí siêu nhanh,
-- tự canh hiệu năng khi FPS tụt, người hoá nhịp đánh (nghỉ tay ngẫu nhiên), theo dõi thông điệp ngắt kết nối.
-- Chạy sau ext7, trước UI. CHƯA CHẠY THỬ trong game (môi trường này không có Roblox/Luau runtime);
-- mọi thứ đều đi qua API có sẵn và đều được pcall che khi executor thiếu hàm.
local Guard = Run.guard
local G2 = {layers = 0, kickSeen = 0, reports = 0, tpHits = 0, notes = {}}
Run.guard2 = G2

local LOG8 = "CayTuyet_baove.log"
local function log8(msg)
	local line = os.date("%H:%M:%S") .. "  " .. msg
	if Guard then
		Guard.last = msg
		Guard.log = Guard.log or {}
		Guard.log[#Guard.log + 1] = line
		if #Guard.log > 80 then table.remove(Guard.log, 1) end
	end
	G2.notes[#G2.notes + 1] = line
	if #G2.notes > 40 then table.remove(G2.notes, 1) end
	if appendfile then pcall(appendfile, LOG8, line .. "\n") end
end

-- ===== Cấu hình =====
if State.Stealth == nil then State.Stealth = true end
if State.ShadowPause == nil then State.ShadowPause = true end
if State.RapidSwitch == nil then State.RapidSwitch = true end
if State.AutoLag == nil then State.AutoLag = true end
if State.DeepLag == nil then State.DeepLag = false end
if State.Humanize == nil then State.Humanize = true end
Config.RapidRate = tonumber(Config.RapidRate) or 12
Config.RapidMode = (Config.RapidMode == "flip") and "flip" or "swap"
Config.LagFps = tonumber(Config.LagFps) or 22
Config.HeatDecay = tonumber(Config.HeatDecay) or 5
local ST8 = {"Stealth", "ShadowPause", "RapidSwitch", "AutoLag", "DeepLag", "Humanize"}
local CFG8 = {"RapidRate", "RapidMode", "LagFps", "HeatDecay"}
for _, k in ipairs(ST8) do SAVE_ST[#SAVE_ST + 1] = k end
for _, k in ipairs(CFG8) do SAVE_CFG[#SAVE_CFG + 1] = k end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.st) == "table" then
			for _, k in ipairs(ST8) do
				if type(saved.st[k]) == "boolean" then State[k] = saved.st[k] end
			end
		end
		if type(saved.cfg) == "table" then
			for _, k in ipairs(CFG8) do
				if type(saved.cfg[k]) == type(Config[k]) then Config[k] = saved.cfg[k] end
			end
		end
	end
end
Config.RapidRate = math.clamp(Config.RapidRate, 4, 40)
Config.LagFps = math.clamp(Config.LagFps, 10, 45)
Config.HeatDecay = math.clamp(Config.HeatDecay, 1, 20)

-- ===== 1. Bộ điều tốc "ẩn thân" theo nhiệt nghi vấn =====
-- Nguồn nhiệt: Kick bị chặn, remote nghi vấn, thông điệp kick/ban, server từ chối đòn (tỉ lệ trúng tụt).
-- Nhiệt càng cao -> nhịp đánh càng giãn, tới ngưỡng 80 thì tạm ẩn (dừng cày) một lúc rồi tự cày lại.
local Stealth = {heat = 0, mode = "Bình thường", last = "chưa có", events = 0, shadowUntil = 0, forced = false, rests = 0}
Run.stealth = Stealth

local function heatAdd(v, why)
	if not State.Stealth then return end
	Stealth.heat = math.clamp((Stealth.heat or 0) + v, 0, 100)
	Stealth.events = Stealth.events + 1
	Stealth.last = why
	if Stealth.heat >= 80 and State.ShadowPause and os.clock() >= (Stealth.shadowUntil or 0) then
		Stealth.shadowUntil = os.clock() + 22 + math.random() * 18
		Stealth.mode = "Ẩn"
		if State.Farm then
			State.Farm = false
			Stealth.forced = true
			Run.pendingToast = "Nghi vấn cao: tạm ẩn một lúc rồi tự cày lại"
		else
			Stealth.forced = false
		end
		log8("Nhiệt nghi vấn >= 80: vào chế độ ẩn")
	end
end

Run.guardEvent = function(kind, detail)
	if not State.Stealth then return end
	if kind == "kick" then heatAdd(40, "Kick bị chặn: " .. tostring(detail))
	elseif kind == "suspicious" then heatAdd(6, "Remote nghi vấn: " .. tostring(detail))
	elseif kind == "report" then heatAdd(12, "Chặn lệnh report: " .. tostring(detail))
	elseif kind == "teleport" then heatAdd(10, "Chặn dịch chuyển lạ: " .. tostring(detail))
	elseif kind == "reject" then heatAdd(8, tostring(detail)) end
end

local function stealthPace()
	if not State.Stealth then return 1 end
	local h = Stealth.heat or 0
	if h < 30 then return 1 end
	return 1 + ((h - 30) / 70) * 1.8
end

-- ===== 2. Đổi vũ khí siêu nhanh =====
-- Mỗi vũ khí có thời gian hồi đòn riêng; rút/đổi vũ khí làm hồi lại đòn ngay.
--   swap: luân phiên nhiều vũ khí (cần từ 2 vũ khí)
--   flip: rút ra rồi đánh lại cùng một vũ khí (chỉ cần 1 vũ khí)
local Rapid = {idx = 0, hits = 0, swaps = 0, tools = 0, note = "chưa đổi lần nào"}
Run.rapid = Rapid
local tCache, tCacheAt = {}, -math.huge
local function normalTools()
	local now = os.clock()
	if now - tCacheAt < 1.2 then return tCache end
	tCacheAt = now
	local list, seen = {}, {}
	local function scan(cont)
		if not cont then return end
		for _, t in ipairs(cont:GetChildren()) do
			if t:IsA("Tool") and not seen[t] then
				local cat = t:GetAttribute("ToolCategory")
				local nm = t.Name
				if nm == "Combat" or cat == "Melee" or cat == "Sword" then
					seen[t] = true
					list[#list + 1] = t
				end
			end
		end
	end
	scan(char())
	scan(lp:FindFirstChildOfClass("Backpack"))
	table.sort(list, function(a, b) return a.Name < b.Name end)
	tCache = list
	Rapid.tools = #list
	return list
end
local cfgTouched = setmetatable({}, {__mode = "k"})
local function fireM1(tool)
	if tool.Name == "Combat" then
		if not cfgTouched[tool] then
			cfgTouched[tool] = true
			pcall(hookToolConfig, tool)
		end
		local re = tool:FindFirstChild("RemoteEvent")
		if not (re and re:IsA("RemoteEvent")) then return false end
		combo = combo % 4 + 1
		return (pcall(function() re:FireServer(M1.name, combo) end))
	end
	return (pcall(function() tool:Activate() end))
end
local function rapidStep(now)
	if now < nextHit then return true end
	local h = hum()
	if not h or h.Health <= 0 then return false end
	local tools = normalTools()
	if #tools < 1 then return false end
	local rate = math.clamp(Config.RapidRate or 12, 4, 40)
	if Config.RapidMode == "flip" then
		local t = tools[1]
		if heldTool() == t then
			pcall(function() h:UnequipTools() end)
			Rapid.swaps = Rapid.swaps + 1
			nextHit = now + math.max(0.02, 0.5 / rate)
			return true
		end
		pcall(function() h:EquipTool(t) end)
		if heldTool() == t and not (t:GetAttribute("SkillBusy") or t:GetAttribute("UsingSkill")) then
			if fireM1(t) then
				Rapid.hits = Rapid.hits + 1
				Run.fired = (Run.fired or 0) + 1
			end
		end
		Rapid.swaps = Rapid.swaps + 1
		Rapid.note = "rút/đánh lại"
		Run.attackGap = 1 / rate
		nextHit = now + 1 / rate
		return true
	end
	local n = #tools
	Rapid.idx = (Rapid.idx % n) + 1
	local t = tools[Rapid.idx]
	if heldTool() ~= t then pcall(function() h:EquipTool(t) end) end
	if heldTool() == t and not (t:GetAttribute("SkillBusy") or t:GetAttribute("UsingSkill")) then
		if fireM1(t) then
			Rapid.hits = Rapid.hits + 1
			Run.fired = (Run.fired or 0) + 1
		end
	end
	Rapid.swaps = Rapid.swaps + 1
	Rapid.note = "đổi vũ khí: " .. t.Name
	Run.attackGap = 1 / rate
	nextHit = now + 1 / rate
	return true
end

-- ===== 3. Người hoá nhịp đánh (nghỉ tay ngẫu nhiên như người chơi thật) =====
local H = {hits = 0, restAt = 45 + math.floor(math.random() * 30), restUntil = 0}
Run.human = H

-- ===== 4. Bọc lại attack: người hoá + đổi vũ khí + giãn nhịp theo nhiệt =====
local prevAttack8 = attack
attack = function()
	if not Alive then return end
	local now = os.clock()
	if State.Humanize and now < H.restUntil then return end
	local handled = false
	if State.RapidSwitch then
		local ok, did = pcall(rapidStep, now)
		if ok and did then handled = true end
	end
	local before = nextHit
	if not handled then prevAttack8() end
	-- chỉ giãn nhịp khi đòn vừa rồi thực sự chạy (tránh nhân dồn mỗi khung hình)
	if nextHit ~= before and nextHit > now then
		local mul = stealthPace()
		if mul > 1 then nextHit = now + (nextHit - now) * mul end
	end
	H.hits = H.hits + 1
	if H.hits >= H.restAt then
		H.hits = 0
		H.restAt = 40 + math.floor(math.random() * 55)
		H.restUntil = now + 0.35 + math.random() * 0.9
		nextHit = math.max(nextHit, H.restUntil)
		Stealth.rests = (Stealth.rests or 0) + 1
	end
end

-- ===== 5. Tự canh hiệu năng khi FPS tụt =====
local Perf = {level = 0, lowT = 0, last = "chưa có"}
Run.perf = Perf
local perfSaved = {snow = nil}
local function perfRestore()
	if Perf.level >= 1 then pcall(setLowGfx, false) end
	if Perf.level >= 2 then pcall(applyRender, false) end
	if perfSaved.snow ~= nil then State.Snow = perfSaved.snow end
	Perf.level = 0
	Perf.lowT = 0
end
task.spawn(function()
	while Alive do
		task.wait(1)
		local fps = tonumber(fpsAvg) or 60
		if State.AutoLag and State.Farm then
			local low = Config.LagFps or 22
			if fps < low then Perf.lowT = Perf.lowT + 1 else Perf.lowT = 0 end
			if Perf.lowT >= 3 and Perf.level == 0 then
				Perf.level = 1
				perfSaved.snow = State.Snow
				State.Snow = false
				State.HideFx = true
				pcall(sweepSpam)
				pcall(setLowGfx, true)
				Perf.last = "FPS thấp: tắt tuyết + giảm đồ họa"
				Run.pendingToast = "FPS thấp, tự giảm đồ họa để giữ mượt"
			elseif Perf.lowT >= 8 and Perf.level == 1 and State.DeepLag then
				Perf.level = 2
				pcall(applyRender, true)
				Perf.last = "FPS rất thấp: tắt hình ảnh 3D"
				Run.pendingToast = "FPS rất thấp, tạm tắt hình ảnh 3D"
			elseif Perf.level > 0 and fps > low + 16 then
				perfRestore()
				Perf.last = "FPS ổn định lại: trả đồ họa về như cũ"
			end
		elseif Perf.level > 0 then
			perfRestore()
		end
	end
end)

-- ===== 6. Theo dõi thông điệp ngắt kết nối + lưu cấu hình trước khi bị ngắt =====
do
	local GS = game:GetService("GuiService")
	bind(GS.ErrorMessageChanged, function()
		local ok, msg = pcall(function() return GS:GetErrorMessage() end)
		if ok and type(msg) == "string" and msg ~= "" then
			local low = string.lower(msg)
			local hot = false
			for _, w in ipairs({"kick", "ban", "cheat", "exploit", "detect", "violation", "suspend", "block"}) do
				if string.find(low, w, 1, true) then hot = true break end
			end
			log8("Thông điệp ngắt kết nối: " .. msg)
			pcall(saveSettings)
			if hot then heatAdd(35, "Thông điệp kick/ban từ server: " .. msg) end
		end
	end)
end

-- ===== 7. Vòng giám sát: giảm nhiệt, kết thúc chế độ ẩn, phát hiện server từ chối đòn =====
task.spawn(function()
	local lastFired, lastLanded = Run.fired or 0, Run.landed or 0
	while Alive do
		task.wait(1)
		if State.Stealth then
			if Stealth.heat > 0 then
				Stealth.heat = math.max(0, Stealth.heat - (Config.HeatDecay or 5))
				if Stealth.heat == 0 and Stealth.mode ~= "Ẩn" then Stealth.last = "đã nguội" end
			end
			local now = os.clock()
			if Stealth.mode == "Ẩn" and now >= (Stealth.shadowUntil or 0) then
				Stealth.mode = "Bình thường"
				if Stealth.forced and not State.Farm then
					State.Farm = true
					currentType = nil
					Run.rev = (Run.rev or 0) + 1
					Run.pendingToast = "Hết thời gian ẩn, tự cày lại"
				end
				Stealth.forced = false
			end
			local f, l = Run.fired or 0, Run.landed or 0
			if f - lastFired >= 25 then
				local rate = (l - lastLanded) / math.max(1, f - lastFired)
				if rate < 0.25 then
					heatAdd(9, string.format("Server từ chối đòn (trúng %d%%)", math.floor(rate * 100)))
				end
				lastFired, lastLanded = f, l
			end
		end
	end
end)

G2.layers = (G2.layers or 0) + 2
log8("EXT8 sẵn sàng: chỉ số nghi vấn + đổi vũ khí nhanh + tự canh hiệu năng")

end) if not ok then warn("[Cày Tuyết] frostfarm_ext8.lua lỗi chạy: " .. tostring(e)) end end)()
