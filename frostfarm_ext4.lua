;(function() local ok, e = pcall(function()
-- Frost Farm EXT4: bảo vệ nhiều lớp (chống văng, tự vào lại, nhật ký remote nghi vấn) + nhịp đánh tự dò và dao động.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext3, trước UI.
-- GIỚI HẠN: client không chặn được Kick do SERVER gọi và không né được kiểm tra phía server; ở đây không có dữ liệu game về cơ chế phát hiện nên không bịa "bypass".
local Guard = {blocked = 0, last = "chưa có sự kiện", log = {}, suspects = {}, suspectN = 0, disconnects = 0, rejoins = {}}
Run.guard = Guard
State.AutoRejoin, State.BlockReports, State.AutoCal = true, false, true
Config.Jitter = 0.12
local ST4, CFG4 = {"AutoRejoin", "BlockReports", "AutoCal"}, {"Jitter"}
for _, k in ipairs(ST4) do SAVE_ST[#SAVE_ST + 1] = k end
for _, k in ipairs(CFG4) do SAVE_CFG[#SAVE_CFG + 1] = k end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.st) == "table" then
			for _, k in ipairs(ST4) do
				if type(saved.st[k]) == "boolean" then State[k] = saved.st[k] end
			end
		end
		if type(saved.cfg) == "table" then
			for _, k in ipairs(CFG4) do
				if type(saved.cfg[k]) == "number" then Config[k] = saved.cfg[k] end
			end
		end
	end
end
Config.Jitter = math.clamp(Config.Jitter, 0, 0.3)

local LOG_FILE = "CayTuyet_baove.log"
local function logG(msg)
	local line = os.date("%H:%M:%S") .. "  " .. msg
	Guard.last = msg
	Guard.log[#Guard.log + 1] = line
	if #Guard.log > 60 then table.remove(Guard.log, 1) end
	if appendfile then pcall(appendfile, LOG_FILE, line .. "\n") end
end

-- ===== Lớp 1: namecall (Kick của người chơi, Shutdown, remote nghi vấn) =====
local SUSPECT = {"kick", "ban", "cheat", "exploit", "detect", "anticheat", "violation", "suspicious", "hack"}
local remoteVerdict = setmetatable({}, {__mode = "k"})
local function suspicious(remote)
	local v = remoteVerdict[remote]
	if v ~= nil then return v end
	v = false
	local ok, nm = pcall(function() return string.lower(remote.Name) end)
	if ok then
		for _, w in ipairs(SUSPECT) do
			if string.find(nm, w, 1, true) then
				v = true
				break
			end
		end
	end
	remoteVerdict[remote] = v
	return v
end
if hookmetamethod and getnamecallmethod then
	local oldG
	oldG = hookmetamethod(game, "__namecall", function(self, ...)
		if Alive and State.AntiKick then
			local method = getnamecallmethod()
			if method == "Kick" and self == lp then
				if not (checkcaller and checkcaller()) then
					local reason = ...
					Guard.blocked = Guard.blocked + 1
					if Run.guard2 then Run.guard2.kickSeen = (Run.guard2.kickSeen or 0) + 1 end
					logG("Chặn Kick từ script game, lý do: " .. tostring(reason))
					if Run.guardEvent then pcall(Run.guardEvent, "kick", reason) end
					return nil
				end
			elseif method == "Shutdown" and self == game then
				if not (checkcaller and checkcaller()) then
					Guard.blocked = Guard.blocked + 1
					logG("Chặn game:Shutdown() từ script game")
					if Run.guardEvent then pcall(Run.guardEvent, "kick", "game:Shutdown()") end
					return nil
				end
			elseif (method == "ReportAbuse" or method == "Report") and typeof(self) == "Instance" then
				if not (checkcaller and checkcaller()) then
					Guard.blocked = Guard.blocked + 1
					if Run.guard2 then Run.guard2.reports = (Run.guard2.reports or 0) + 1 end
					logG("Chặn lệnh report (" .. method .. ") từ client")
					if Run.guardEvent then pcall(Run.guardEvent, "report", method) end
					return nil
				end
			elseif (method == "Teleport" or method == "TeleportToPlaceInstance" or method == "TeleportAsync") and self == TeleportService then
				if not (checkcaller and checkcaller()) and not Run.allowTp then
					local a1 = ...
					if a1 ~= game.PlaceId then
						Guard.blocked = Guard.blocked + 1
						if Run.guard2 then Run.guard2.tpHits = (Run.guard2.tpHits or 0) + 1 end
						logG("Chặn dịch chuyển lạ tới place " .. tostring(a1))
						if Run.guardEvent then pcall(Run.guardEvent, "teleport", tostring(a1)) end
						return nil
					end
				end
			elseif (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" and suspicious(self) then
				if not (checkcaller and checkcaller()) then
					local nm = self.Name
					Guard.suspects[nm] = (Guard.suspects[nm] or 0) + 1
					Guard.suspectN = Guard.suspectN + 1
					if Guard.suspects[nm] == 1 then
						logG("Remote nghi vấn " .. nm .. " (" .. method .. ")")
						if Run.guardEvent then pcall(Run.guardEvent, "suspicious", nm) end
					end
					if State.BlockReports then
						Guard.blocked = Guard.blocked + 1
						return nil
					end
				end
			end
		end
		return oldG(self, ...)
	end)
end

-- ===== Lớp 2: hookfunction trên hàm Kick (bắt cả dạng gọi lp.Kick(lp)) =====
if hookfunction then
	local okK, kickFn = pcall(function() return lp.Kick end)
	if okK and type(kickFn) == "function" then
		local oldKick
		local okH = pcall(function()
			oldKick = hookfunction(kickFn, function(self, ...)
				if Alive and State.AntiKick and self == lp and not (checkcaller and checkcaller()) then
					local reason = ...
					Guard.blocked = Guard.blocked + 1
					if Run.guard2 then Run.guard2.kickSeen = (Run.guard2.kickSeen or 0) + 1 end
					logG("Chặn Kick (hookfunction), lý do: " .. tostring(reason))
					if Run.guardEvent then pcall(Run.guardEvent, "kick", reason) end
					return nil
				end
				return oldKick(self, ...)
			end)
		end)
		if not okH then logG("Executor không hook được hàm Kick, chỉ còn lớp namecall") end
	end
end

-- ===== Lớp 3: bị ngắt kết nối (kick từ server) => ghi lý do, tự vào lại và tự bật cày lại =====
local GS = game:GetService("GuiService")
local REJOIN_FILE = "CayTuyet_rejoin.json"
local function readRejoins()
	local list = {}
	local ok, d = pcall(function()
		if isfile and readfile and isfile(REJOIN_FILE) then return HttpService:JSONDecode(readfile(REJOIN_FILE)) end
	end)
	if ok and type(d) == "table" then
		local now = os.time()
		for _, t in ipairs(d) do
			if type(t) == "number" and now - t < 600 then list[#list + 1] = t end
		end
	end
	return list
end
Guard.rejoins = readRejoins()
local RESUME_SRC = 'getgenv().CayTuyetResume = true; loadstring(game:HttpGet("https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/frostfarm.lua"))()'
local function onDisconnected(msg)
	Guard.disconnects = Guard.disconnects + 1
	logG("Bị ngắt kết nối: " .. tostring(msg))
	if not State.AutoRejoin then return end
	local list = readRejoins()
	if #list >= 3 then
		Guard.rejoins = list
		logG("Đã tự vào lại 3 lần trong 10 phút, dừng để tránh vòng lặp (có thể đang bị cấm)")
		return
	end
	list[#list + 1] = os.time()
	Guard.rejoins = list
	if writefile then pcall(writefile, REJOIN_FILE, HttpService:JSONEncode(list)) end
	local q = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
	if q then
		if not pcall(q, RESUME_SRC) then logG("queue_on_teleport lỗi: sẽ vào lại nhưng không tự nạp script") end
	else
		logG("Executor không có queue_on_teleport: vào lại xong phải chạy lại script bằng tay")
	end
	task.wait(2)
	logG("Đang tự vào lại game")
	pcall(function() TeleportService:Teleport(game.PlaceId, lp) end)
end
bind(GS.ErrorMessageChanged, function()
	local ok, msg = pcall(function() return GS:GetErrorMessage() end)
	if ok and type(msg) == "string" and msg ~= "" then task.spawn(onDisconnected, msg) end
end)
if env.CayTuyetResume then
	env.CayTuyetResume = nil
	logG("Vừa vào lại sau khi bị ngắt kết nối, sẽ tự bật cày sau 12 giây")
	task.delay(12, function()
		if Alive and not State.Farm then
			State.Farm = true
			currentType = nil
			Run.rev = Run.rev + 1
			Run.pendingToast = "Tự bật cày sau khi vào lại server"
		end
	end)
end

-- ===== Nhịp đánh: tự dò (bắt đầu ở nhịp cố định, chỉ giãn ra khi server từ chối) + dao động ngẫu nhiên =====
local Cal = {gap = nil, fired0 = 0, landed0 = 0, good = 0, note = "chưa dò"}
Run.cal = Cal
local baseAttack = attack
attack = function()
	local before = nextHit
	baseAttack()
	if nextHit == before then return end
	local now = os.clock()
	if State.AutoCal and State.FixedRate then
		Cal.gap = Cal.gap or Config.HitGap
		if Run.fired < Cal.fired0 then Cal.fired0, Cal.landed0 = Run.fired, Run.landed end
		if Run.fired - Cal.fired0 >= 24 then
			local rate = (Run.landed - Cal.landed0) / math.max(1, Run.fired - Cal.fired0)
			if rate < 0.5 then
				Cal.gap = math.min(0.6, math.max(Cal.gap, Config.HitGap) * 1.25)
				Cal.good = 0
				Cal.note = string.format("server từ chối bớt, giãn nhịp lên %.2fs", Cal.gap)
			elseif rate >= 0.85 then
				Cal.good = Cal.good + 1
				if Cal.good >= 2 and Cal.gap > Config.HitGap then
					Cal.gap = math.max(Config.HitGap, Cal.gap * 0.92)
					Cal.good = 0
					Cal.note = string.format("trúng đều, thử nhanh lại %.2fs", Cal.gap)
				end
			end
			Cal.fired0, Cal.landed0 = Run.fired, Run.landed
		end
		Cal.gap = math.max(Cal.gap, Config.HitGap)
		Run.attackGap = math.max(0.05, Cal.gap)
	else
		Cal.gap = nil
	end
	if Config.Jitter > 0 then
		Run.attackGap = Run.attackGap * (1 + (math.random() * 2 - 1) * Config.Jitter)
	end
	nextHit = now + Run.attackGap
end

end) if not ok then warn("[Cày Tuyết] frostfarm_ext4.lua lỗi chạy: " .. tostring(e)) end end)()
