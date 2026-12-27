--[[
  Frost Farm Lite | Project Remastered (PlaceId 75616037906915)
  Bản gọn: chỉ Auto Farm + Auto Quest, bay nhanh có thanh trượt, gom quái, ESP quái / trái, giảm lag, anti-kick, anti-AFK.
  CHƯA CHẠY THỬ trong game. Remote và tên NPC lấy từ frostfarm_core.lua (dump của bạn); mọi thứ không có trong dump đều ghi rõ "CHƯA KIỂM CHỨNG".
  RightShift hoặc nút tròn "FF" để mở/thu menu. Chạy lại sẽ tự gỡ bản cũ.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local lp = Players.LocalPlayer

if game.PlaceId ~= 75616037906915 then
	warn("[FrostFarm] PlaceId khác dump (75616037906915), dừng.")
	return
end

local env = (getgenv and getgenv()) or _G
if env.FrostFarmUnload then pcall(env.FrostFarmUnload) end
if env.PRHubUnload then pcall(env.PRHubUnload) end

local Alive, conns = true, {}
local function bind(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local Remotes = RS:WaitForChild("Remotes", 15)
local EnemiesFolder = workspace:WaitForChild("Enemies", 15)
if not (Remotes and EnemiesFolder) then
	warn("[FrostFarm] thiếu ReplicatedStorage.Remotes hoặc Workspace.Enemies, dừng.")
	return
end
local QuestRemote = Remotes:FindFirstChild("QuestRequest")
local NPCFolder = workspace:FindFirstChild("NPCs")
local isMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled

-- ===== Cấu hình (giá trị CHƯA TINH CHỈNH được ghi chú) =====
local Cfg = {
	FlySpeed = 350, FlyMin = 80, FlyMax = 1000,          -- studs/giây; ngưỡng server kéo lại CHƯA BIẾT, script tự hạ tốc khi bị kéo
	ReachMax = 8, ReachMin = 3, Height = 8,              -- tầm đứng cách quái: CHƯA TINH CHỈNH, tự canh theo đòn trúng thật
	MinGap = 0.1, DefaultM1Gap = 0.3, KillTimeout = 25, StuckTime = 5,
	BringRadius = 350, BringMax = 8, BringMin = 3, SweepMaxDist = 600, SweepGap = 8, PackRadius = 45,
	SafeLow = 0.30, SafeHigh = 0.80, SafeLift = 90, SafeMax = 45,
	EspRange = 1500, EspMax = 40, YLimit = 200000, StreamWait = 1,
}
local St = {Farm = false, Quest = true, Bring = true, ESP = false, FruitESP = true, LowLag = true, Flying = false}
local Run = {status = "Tắt", kills = 0, fired = 0, landed = 0, paceFired = 0, paceLanded = 0, pace = 1, rollbacks = 0,
	fps = 60, fruits = 0, nearFruit = nil, rev = 0, reach = Cfg.ReachMax, goodReach = 0, reachLock = 0, lastFail = "chưa có",
	bring = {cand = 0, moved = 0}}
local function setStatus(s) Run.status = s end
local toast = function(_) end   -- được gán lại khi dựng giao diện

local C = {
	bg = Color3.fromRGB(20, 29, 45), card = Color3.fromRGB(29, 42, 61), card2 = Color3.fromRGB(39, 58, 82),
	accent = Color3.fromRGB(112, 207, 235), good = Color3.fromRGB(88, 196, 158), text = Color3.fromRGB(235, 243, 250),
	sub = Color3.fromRGB(160, 179, 199), off = Color3.fromRGB(52, 70, 94), dark = Color3.fromRGB(15, 23, 37),
	red = Color3.fromRGB(229, 104, 121),
}
local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local function round(o, r)
	mk("UICorner", {CornerRadius = UDim.new(0, r or 8)}, o)
	return o
end

-- ===== Helper nhân vật / quái =====
local function hrp() local c = lp.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = lp.Character; return c and c:FindFirstChildOfClass("Humanoid") end
local function heldTool() local c = lp.Character; return c and c:FindFirstChildOfClass("Tool") end
local function myLevel() local v = lp:FindFirstChild("Level"); return (v and tonumber(v.Value)) or 1 end
local function rootOf(m) return m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart end
local function alive(m)
	if not (m and m.Parent) then return false end
	local h = m:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0 and rootOf(m) ~= nil
end
local function validPos(p) return math.abs(p.Y) < Cfg.YLimit end
local function isBoss(m) return m:GetAttribute("IsBoss") == true end
local function mobLevel(m)
	local s = m:GetAttribute("SpawnPartName")
	if type(s) == "string" then
		local lv = tonumber(string.match(s, "Lv%.%s*(%d+)"))
		if lv then return lv end
	end
	local a = m:GetAttribute("Level")
	if type(a) == "number" and a > 1 then return a end
	local v = m:FindFirstChild("Level")
	if v and v:IsA("ValueBase") and type(v.Value) == "number" and v.Value > 1 then return v.Value end
	return nil
end

local mobs = {}
for _, m in ipairs(EnemiesFolder:GetChildren()) do mobs[m] = true end
bind(EnemiesFolder.ChildAdded, function(m) mobs[m] = true end)
bind(EnemiesFolder.ChildRemoved, function(m) mobs[m] = nil end)

-- ===== Lưu / nạp (chỉ những gì cần nhớ) =====
local learnedNpc = {}   -- key quest -> {name, x, y, z}, tự học khi bạn nhận quest bằng tay
local SAVE_FILE = "FrostFarmLite.json"
local SAVE_KEYS = {"ESP", "FruitESP", "LowLag"}
local saveToken = 0
local function saveNow()
	if not writefile then return end
	local d = {ver = 1, flySpeed = Cfg.FlySpeed, st = {}, npc = learnedNpc}
	for _, k in ipairs(SAVE_KEYS) do d.st[k] = St[k] end
	pcall(function() writefile(SAVE_FILE, HttpService:JSONEncode(d)) end)
end
local function saveSoon()
	saveToken = saveToken + 1
	local mine = saveToken
	task.delay(1, function()
		if mine == saveToken then saveNow() end
	end)
end
do
	if isfile and readfile and isfile(SAVE_FILE) then
		local ok, d = pcall(function() return HttpService:JSONDecode(readfile(SAVE_FILE)) end)
		if ok and type(d) == "table" then
			if type(d.flySpeed) == "number" then Cfg.FlySpeed = math.clamp(d.flySpeed, Cfg.FlyMin, Cfg.FlyMax) end
			for _, k in ipairs(SAVE_KEYS) do
				if type(d.st) == "table" and type(d.st[k]) == "boolean" then St[k] = d.st[k] end
			end
			if type(d.npc) == "table" then
				for key, v in pairs(d.npc) do
					if type(key) == "string" and type(v) == "table" and type(v.name) == "string"
						and type(v.x) == "number" and type(v.y) == "number" and type(v.z) == "number" then
						learnedNpc[key] = {name = v.name, x = v.x, y = v.y, z = v.z}
					end
				end
			end
		end
	end
end

-- ===== Giao diện gốc (tạo sớm để ESP / gỡ có chỗ tham chiếu) =====
local gui = mk("ScreenGui", {Name = "FrostFarmLite", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	IgnoreGuiInset = true, DisplayOrder = 999})
if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
local guiParent = (gethui and gethui()) or game:GetService("CoreGui")
gui.Parent = guiParent
local espHolder = mk("Folder", {Name = "FrostFarmLiteEsp"}, guiParent)

-- ===== Bay nhanh =====
local Fly = {speed = Cfg.FlySpeed, rb = 0, lastRb = 0}

function Fly.rollback()
	local now = os.clock()
	if now - Fly.lastRb > 3 then Fly.rb = 0 end
	Fly.rb, Fly.lastRb = Fly.rb + 1, now
	Run.rollbacks = Run.rollbacks + 1
	if Fly.rb >= 3 then
		Fly.rb = 0
		local old = Fly.speed
		Fly.speed = math.max(Cfg.FlyMin, Fly.speed * 0.75)
		if Fly.speed < old then
			toast(string.format("Server kéo lại vị trí: hạ tốc bay còn %d", math.floor(Fly.speed)))
		end
	end
end

-- Bay thẳng tới target bằng bước CFrame mỗi khung hình (xuyên vật cản nhờ noclip). Trả true khi tới trong phạm vi tol.
function Fly.to(target, tol, keepGoing)
	tol = tol or 4
	keepGoing = keepGoing or function() return St.Farm end
	if typeof(target) ~= "Vector3" or not validPos(target) then return false end
	local me = hrp()
	if not me then return false end
	local total = (target - me.Position).Magnitude
	if total > 1200 then
		local done = false
		task.spawn(function()
			pcall(function() lp:RequestStreamAroundAsync(target) end)
			done = true
		end)
		local t0 = os.clock()
		while not done and os.clock() - t0 < Cfg.StreamWait do task.wait(0.05) end
	end
	St.Flying = true
	local ok, arrived = pcall(function()
		local expected
		local deadline = os.clock() + math.max(4, total / math.max(Fly.speed * 0.5, 40) + 3)
		while Alive and os.clock() < deadline do
			local dt = RunService.Heartbeat:Wait()
			if not keepGoing() then return false end
			me = hrp()
			if not me then return false end
			local pos = me.Position
			if expected and (pos - expected).Magnitude > math.max(12, Fly.speed * math.min(dt, 0.1) * 4) then
				Fly.rollback()
			end
			local delta = target - pos
			local dist = delta.Magnitude
			if dist <= tol then return true end
			local step = math.min(dist, Fly.speed * math.min(dt, 0.1))
			local np = pos + delta.Unit * step
			me.AssemblyLinearVelocity = Vector3.zero
			me.CFrame = CFrame.new(np) * me.CFrame.Rotation
			expected = np
		end
		return false
	end)
	St.Flying = false
	if not ok then
		Run.lastFail = "Lỗi bay: " .. tostring(arrived)
		return false
	end
	return arrived == true
end

-- ===== Quest (dữ liệu thật từ dump trong frostfarm_core.lua) =====
-- QuestRequest:InvokeServer("StartQuest", {Number = số thứ tự, Table = tên bảng quest}) trả "Accepted" / "LevelTooLow".
-- QuestEvent: "Start" / "Update" / "Complete" / "Abandon". Bảng quest đọc từ RS.QuestData và RS.Modules.Quests.
local Known, Unreach, blacklist = {}, {}, {}
local Q = {byMob = {}, active = nil, nextTry = 0, loaded = 0, eventReady = false, lastEventAt = 0, status = "chưa gửi",
	provisional = nil, npcCache = {}, npcScanAt = {}}
-- Chỉ 4 NPC này có trong dump; quest khác phải tự học (nhận tay 1 lần) nếu không script bỏ qua loại quái đó.
Q.npcSeed = {
	BanditQuest1 = {name = "Bandit Quest Giver", pos = Vector3.new(1059, 17, 1550)},
	MarineQuest = {name = "Marine Quest Giver", pos = Vector3.new(-2709, 23, 2105)},
	JungleQuest = {name = "Adventure", pos = Vector3.new(-1598, 36, 153)},
	BuggyQuest1 = {name = "Pirate Adventurer", pos = Vector3.new(-1141, 4, 3832)},
}

function Q.load()
	local function absorb(tbl)
		if type(tbl) ~= "table" then return end
		for key, list in pairs(tbl) do
			if type(key) == "string" and type(list) == "table" then
				for i, q in ipairs(list) do
					if type(q) == "table" and type(q.Task) == "table" and type(q.LevelReq) == "number" and not q.MeetsRequirements and not q.OnComplete then
						for mob, need in pairs(q.Task) do
							if type(mob) == "string" and type(need) == "number" then
								local l = Q.byMob[mob]
								if not l then
									l = {}
									Q.byMob[mob] = l
								end
								local dup = false
								for _, e in ipairs(l) do
									if e.key == key and e.num == i then dup = true end
								end
								if not dup then l[#l + 1] = {key = key, num = i, req = q.LevelReq, need = need, name = q.Name} end
							end
						end
					end
				end
			end
		end
	end
	local function take(inst)
		if inst and inst:IsA("ModuleScript") then
			local ok, v = pcall(require, inst)
			if ok then absorb(v) end
		end
	end
	take(RS:FindFirstChild("QuestData"))
	local mods = RS:FindFirstChild("Modules")
	take(mods and mods:FindFirstChild("Quests"))
	local n = 0
	for _ in pairs(Q.byMob) do n = n + 1 end
	Q.loaded = n
end
pcall(Q.load)
task.spawn(function()
	local attempts = 0
	while Alive and Q.loaded == 0 and attempts < 20 do
		task.wait(1)
		attempts = attempts + 1
		pcall(Q.load)
	end
	if Alive and Q.loaded == 0 then Q.status = "chưa đọc được QuestData / Modules.Quests" end
end)

function Q.pick(mob)
	local l = Q.byMob[mob]
	if not l then return nil end
	local lv, best = myLevel(), nil
	for _, e in ipairs(l) do
		if e.req <= lv and (not best or e.req > best.req) then best = e end
	end
	return best
end

local function attachQuestEvent(qEvent)
	if Q.eventReady or not (qEvent and qEvent:IsA("RemoteEvent")) then return end
	Q.eventReady = true
	bind(qEvent.OnClientEvent, function(kind, data)
		if (kind == "Start" or kind == "Update") and type(data) == "table" then
			Q.lastEventAt = os.clock()
			if type(data.Mob) == "string" then
				if Q.active and Q.active.mob == data.Mob then
					Q.active.progress = data.Progress or Q.active.progress
					Q.active.need = data.Need or Q.active.need
				else
					Q.active = {mob = data.Mob, need = data.Need, progress = data.Progress or 0}
				end
			end
		elseif kind == "Complete" or kind == "Abandon" then
			Q.lastEventAt = os.clock()
			Q.active, Q.provisional, Q.nextTry = nil, nil, 0
		end
	end)
end
attachQuestEvent(Remotes:FindFirstChild("QuestEvent"))
bind(Remotes.ChildAdded, function(child)
	if child.Name == "QuestEvent" then attachQuestEvent(child) end
end)

function Q.npcInfo(key)
	local l = learnedNpc[key]
	if l then return l.name, Vector3.new(l.x, l.y, l.z) end
	local s = Q.npcSeed[key]
	if s then return s.name, s.pos end
	return nil, nil
end

function Q.findModel(name)
	local cached = Q.npcCache[name]
	if cached and cached.Parent then return cached end
	local now = os.clock()
	if now < (Q.npcScanAt[name] or 0) then return nil end
	Q.npcScanAt[name] = now + 15
	local folder = NPCFolder or workspace:FindFirstChild("NPCs")
	local scope = folder or workspace
	for _, d in ipairs(scope:GetDescendants()) do
		if d:IsA("Model") and d.Name == name then
			Q.npcCache[name] = d
			return d
		end
	end
	return nil
end

-- Vị trí đứng nhận quest: ưu tiên NPC đang có trong Workspace, nếu chưa stream thì dùng toạ độ đã biết.
function Q.stand(key)
	local npcName, fallback = Q.npcInfo(key)
	if not npcName then return nil end
	local model = Q.findModel(npcName)
	local r = model and rootOf(model)
	if r then return r.Position + r.CFrame.LookVector * 4 + Vector3.new(0, 2, 0), r, npcName end
	return fallback + Vector3.new(0, 2, 0), nil, npcName
end

-- Gọi (hoãn) khi game tự gửi StartQuest: ghi lại NPC gần nhất để lần sau tự bay tới.
function Q.learn(key)
	local me = hrp()
	local folder = NPCFolder or workspace:FindFirstChild("NPCs")
	if not (me and folder) then return end
	local best, bd
	local function scan(container, depth)
		for _, c in ipairs(container:GetChildren()) do
			if c:IsA("Model") then
				local r = rootOf(c)
				if r then
					local d = (r.Position - me.Position).Magnitude
					if d <= 30 and (not bd or d < bd) then best, bd = c, d end
				end
			elseif c:IsA("Folder") and depth < 2 then
				scan(c, depth + 1)
			end
		end
	end
	scan(folder, 0)
	local r = best and rootOf(best)
	if r then
		learnedNpc[key] = {name = best.Name, x = r.Position.X, y = r.Position.Y, z = r.Position.Z}
		saveSoon()
		toast("Đã học NPC quest: " .. best.Name)
	end
end

-- Chỉ trả true khi quest cho `name` đã được xác nhận (server trả "Accepted" hoặc QuestEvent), hoặc đang trong cửa sổ chờ do server trả lời lạ.
function Q.ensure(name)
	local now = os.clock()
	if Q.active and Q.active.mob == name then return true end
	if Q.provisional and Q.provisional.mob == name and now < Q.provisional.untilT then return true end
	if Q.active then
		Q.status = "đang làm quest " .. tostring(Q.active.mob)
		return false
	end
	if now < Q.nextTry then return false end
	if not QuestRemote then
		Q.status = "thiếu remote QuestRequest"
		Q.nextTry = now + 10
		return false
	end
	if Q.loaded == 0 then
		Q.status = "đang chờ dữ liệu QuestData"
		Q.nextTry = now + 2
		return false
	end
	local e = Q.pick(name)
	if not e then
		Q.status = "không có quest cho " .. name
		Unreach[name] = now + 60
		Q.nextTry = now + 3
		return false
	end
	local standPos, npcRoot, npcName = Q.stand(e.key)
	if not standPos then
		Q.status = "chưa biết NPC của " .. e.key .. " (nhận tay 1 lần để script tự học)"
		Unreach[name] = now + 45
		Q.nextTry = now + 3
		return false
	end

	local me = hrp()
	if not me then return false end
	local checkPos = (npcRoot and npcRoot.Parent and npcRoot.Position) or standPos
	if (me.Position - checkPos).Magnitude > 8 then
		Q.status = "đang bay tới " .. tostring(npcName)
		setStatus("Bay tới NPC " .. tostring(npcName))
		if not Fly.to(standPos, 4) then
			Q.status = "không tới được " .. tostring(npcName)
			Q.nextTry = os.clock() + 6
			if St.Farm then Unreach[name] = os.clock() + 45 end
			return false
		end
	end
	task.wait(0.25)
	if not (Alive and St.Farm) then return false end
	me = hrp()
	checkPos = (npcRoot and npcRoot.Parent and npcRoot.Position) or standPos
	if not me or (me.Position - checkPos).Magnitude > 12 then
		Q.status = "chưa đủ gần " .. tostring(npcName)
		Q.nextTry = os.clock() + 6
		return false
	end

	local tag = e.key .. "#" .. e.num
	local ok, res = pcall(function()
		return QuestRemote:InvokeServer("StartQuest", {Number = e.num, Table = e.key})
	end)
	if not ok then
		Q.status = "lỗi StartQuest " .. tag .. ": " .. tostring(res)
		Q.nextTry = os.clock() + 12
		return false
	end
	if res == "Accepted" then
		local deadline = os.clock() + 3
		while Alive and St.Farm and os.clock() < deadline do
			if Q.active and Q.active.mob == name then break end
			task.wait(0.1)
		end
		if not (Q.active and Q.active.mob == name) then
			Q.active = {mob = name, need = e.need, progress = 0}   -- server đã trả Accepted; QuestEvent có thể khác định dạng
		end
		Q.status = string.format("đã nhận %s (%s)", name, tag)
		Q.nextTry = 0
		return true
	elseif res == "LevelTooLow" then
		Q.status = "cấp chưa đủ cho " .. tag
		Unreach[name] = os.clock() + 60
		Q.nextTry = os.clock() + 5
		return false
	end
	-- Phản hồi lạ (ví dụ đang giữ quest từ trước): chỉ đánh trong 60s chờ QuestEvent xác nhận, không lặp lại việc bay về NPC liên tục.
	Q.provisional = {mob = name, untilT = os.clock() + 60}
	Q.status = string.format("server trả %s cho %s (chưa rõ); đánh thử 60s chờ QuestEvent", tostring(res), tag)
	Q.nextTry = os.clock() + 70
	return true
end

-- ===== Bộ nhớ quái & chọn loại quái =====
local function markUnreachable(name, secs, why)
	if Q.active and Q.active.mob == name then return end
	Unreach[name] = os.clock() + secs
	Run.lastFail = name .. ": " .. why
	toast("Bỏ qua " .. name .. ": " .. why)
end

local function learnMob(m, fromUnloaded)
	local r = rootOf(m)
	if r and m:FindFirstChildOfClass("Humanoid") and validPos(r.Position) then
		local p, now = r.Position, os.clock()
		local k = Known[m.Name]
		if not k then
			k = {spots = {}, fromUnloaded = fromUnloaded}
			Known[m.Name] = k
		end
		k.level, k.boss, k.lastSeen = mobLevel(m) or k.level, isBoss(m), now
		local near, nearestSpot, nearestDist = false, nil, math.huge
		for _, sp in ipairs(k.spots) do
			local d = (sp.pos - p).Magnitude
			if d < nearestDist then nearestSpot, nearestDist = sp, d end
			if d < 120 then near = true end
		end
		if near and nearestSpot then
			nearestSpot.lastSeen = now
		elseif #k.spots < 12 then
			k.spots[#k.spots + 1] = {pos = p, emptyUntil = 0, lastSeen = now}
		end
	end
end
-- GIẢ ĐỊNH CHƯA KIỂM CHỨNG (từ core cũ): quái xa được game cất vào Workspace.Unloaded dưới dạng Model có Humanoid.
local function scanKnown()
	for m in pairs(mobs) do learnMob(m, false) end
	local unl = workspace:FindFirstChild("Unloaded")
	if unl then
		for _, m in ipairs(unl:GetChildren()) do
			if m:IsA("Model") then learnMob(m, true) end
		end
	end
end
scanKnown()
task.spawn(function()
	while Alive do
		task.wait(2)
		pcall(scanKnown)
	end
end)

local function pickType()
	local lv, now, me = myLevel(), os.clock(), hrp()
	local activeMob = St.Quest and Q.active and Q.active.mob
	if type(activeMob) == "string" and (Unreach[activeMob] or 0) < now then return activeMob end
	if St.Quest and Q.provisional and now < Q.provisional.untilT and (Unreach[Q.provisional.mob] or 0) < now then
		return Q.provisional.mob
	end
	local loadedByName = {}
	for m in pairs(mobs) do
		if alive(m) then loadedByName[m.Name] = (loadedByName[m.Name] or 0) + 1 end
	end
	local bestName, bestScore
	for name, k in pairs(Known) do
		local quest = St.Quest and Q.pick(name) or nil
		local valid = not k.boss and k.level and k.level <= lv and (Unreach[name] or 0) < now and (not St.Quest or quest ~= nil)
		if valid then
			local nearest = math.huge
			for _, sp in ipairs(k.spots) do
				if sp.emptyUntil < now then
					local d = me and (sp.pos - me.Position).Magnitude or 0
					if d < nearest then nearest = d end
				end
			end
			if nearest == math.huge then nearest = 1200 end
			local loaded = math.min(loadedByName[name] or 0, 6)
			local fresh = math.max(0, 18 - math.max(0, now - (k.lastSeen or now)) / 4)
			local score = k.level * 1000 + loaded * 6 - math.min(nearest, 1600) * 0.02 + fresh
			if quest then score = score + 120 end
			if not bestScore or score > bestScore then bestName, bestScore = name, score end
		end
	end
	return bestName
end

local function nearestMob(filter)
	local me = hrp()
	if not me then return end
	local best, bd, now = nil, math.huge, os.clock()
	for m in pairs(mobs) do
		if (blacklist[m] or 0) < now and alive(m) and filter(m) then
			local p = rootOf(m).Position
			local d = (p - me.Position).Magnitude
			if validPos(p) and d < bd then best, bd = m, d end
		end
	end
	return best
end

local function countLoaded(name, centre, radius)
	local n = 0
	for m in pairs(mobs) do
		if m.Name == name and alive(m) then
			if not centre or (rootOf(m).Position - centre).Magnitude <= radius then n = n + 1 end
		end
	end
	return n
end

-- Chọn mục tiêu ở cụm quái đông nhất; không có cụm thì gần nhất.
local function packMob(filter)
	local me = hrp()
	if not me then return end
	local R = Cfg.PackRadius
	local candidates, grid, now = {}, {}, os.clock()
	for model in pairs(mobs) do
		if (blacklist[model] or 0) < now and alive(model) and filter(model) then
			local pos = rootOf(model).Position
			if validPos(pos) then
				local gx, gz = math.floor(pos.X / R), math.floor(pos.Z / R)
				local column = grid[gx]
				if not column then column = {}; grid[gx] = column end
				local bucket = column[gz]
				if not bucket then bucket = {}; column[gz] = bucket end
				local cand = {m = model, p = pos, gx = gx, gz = gz}
				candidates[#candidates + 1] = cand
				bucket[#bucket + 1] = cand
			end
		end
	end
	local best, bestScore
	for _, cand in ipairs(candidates) do
		local nearby = 0
		for dx = -1, 1 do
			local column = grid[cand.gx + dx]
			if column then
				for dz = -1, 1 do
					local bucket = column[cand.gz + dz]
					if bucket then
						for _, other in ipairs(bucket) do
							if other ~= cand and (other.p - cand.p).Magnitude <= R then nearby = nearby + 1 end
						end
					end
				end
			end
		end
		local score = nearby * 50 - (cand.p - me.Position).Magnitude
		if not bestScore or score > bestScore then best, bestScore = cand.m, score end
	end
	return best
end

local function packCenter(target, name)
	local tr = rootOf(target)
	if not tr then return nil end
	local origin, sum, count = tr.Position, tr.Position, 1
	for model in pairs(mobs) do
		if model ~= target and model.Name == name and alive(model) then
			local root = rootOf(model)
			if root and (root.Position - origin).Magnitude <= Cfg.PackRadius then
				sum = sum + root.Position
				count = count + 1
			end
		end
	end
	return sum / count
end

-- ===== Chiến đấu =====
local M1 = {name = "CM1", gaps = nil, comboGap = nil}
local cfgTool
local function hookToolConfig(tool)
	if cfgTool == tool then return end
	cfgTool = tool
	for _, n in ipairs({"RemoteEvent", "Remote"}) do
		local re = tool:FindFirstChild(n)
		if re and re:IsA("RemoteEvent") then
			bind(re.OnClientEvent, function(...)
				for i = 1, select("#", ...) do
					local v = select(i, ...)
					if type(v) == "table" and (v.Cooldowns or v.ComboCooldown or v.M1Name) then
						if type(v.Cooldowns) == "table" then M1.gaps = v.Cooldowns end
						if tonumber(v.ComboCooldown) then M1.comboGap = tonumber(v.ComboCooldown) end
						if type(v.M1Name) == "string" then M1.name = v.M1Name end
					end
				end
			end)
		end
	end
	local re = tool:FindFirstChild("RemoteEvent")
	if re then pcall(function() re:FireServer("RequestConfig") end) end
end

local function equipCombat()
	local h, bp = hum(), lp:FindFirstChildOfClass("Backpack")
	local t = bp and bp:FindFirstChild("Combat")
	if t and h then h:EquipTool(t) end
	return heldTool()
end

-- Nhịp đánh = đúng cooldown server báo (Cooldowns / ComboCooldown) rồi tự giãn nếu tỉ lệ trúng tụt, tự co lại khi trúng đều.
-- Không đánh nhanh hơn cooldown server vì đòn bị bỏ qua không gây sát thương thật.
local combo, nextHit = 0, 0
local function attack()
	local now = os.clock()
	if now < nextHit then return end
	local tool = heldTool() or equipCombat()
	if not tool or tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return end
	hookToolConfig(tool)
	local gap = math.max(Cfg.MinGap, Cfg.DefaultM1Gap)
	if tool.Name == "Combat" then
		local remote = tool:FindFirstChild("RemoteEvent")
		if not remote then return end
		combo = combo % 4 + 1
		remote:FireServer(M1.name, combo)
		if M1.gaps then
			local reported = tonumber(M1.gaps[combo] or M1.gaps[1])
			if reported and reported > 0 then gap = math.max(Cfg.MinGap, reported) end
		end
		if combo == 4 and M1.comboGap then
			gap = math.max(Cfg.MinGap, gap + math.max(0, tonumber(M1.comboGap) or 0))
		end
	else
		pcall(function() tool:Activate() end)
	end
	Run.fired = Run.fired + 1
	if Run.fired < Run.paceFired then Run.paceFired, Run.paceLanded = Run.fired, Run.landed end
	if Run.fired - Run.paceFired >= 20 then
		local rate = (Run.landed - Run.paceLanded) / math.max(1, Run.fired - Run.paceFired)
		if rate < 0.65 then
			Run.pace = math.min(1.25, math.max(1, Run.pace * 1.04))
		else
			Run.pace = math.max(1, Run.pace * 0.85)
		end
		Run.paceFired, Run.paceLanded = Run.fired, Run.landed
	end
	nextHit = now + gap * Run.pace
end

local function safeWait()
	local h = hum()
	if not h or h.MaxHealth <= 0 or h.Health / h.MaxHealth >= Cfg.SafeLow then return end
	setStatus("Máu thấp, lên cao chờ hồi")
	local me = hrp()
	local hold = me and (me.CFrame + Vector3.new(0, Cfg.SafeLift, 0))
	local t0 = os.clock()
	while Alive and St.Farm and h.Health > 0 and h.Health / h.MaxHealth < Cfg.SafeHigh and os.clock() - t0 < Cfg.SafeMax do
		me = hrp()
		if me and hold then
			me.AssemblyLinearVelocity = Vector3.zero
			me.CFrame = hold
		end
		task.wait(0.2)
	end
end

-- ===== Gom quái (chỉ dịch chuyển quái khi client có network ownership) =====
local targetHl = mk("Highlight", {FillColor = C.accent, OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.75,
	DepthMode = Enum.HighlightDepthMode.AlwaysOnTop})
local function setTargetHighlight(m)
	targetHl.Adornee = m
	targetHl.Parent = m and m or nil
end

local slotOf, slotN = setmetatable({}, {__mode = "k"}), 0
local function slotOffset(m)
	local i = slotOf[m]
	if not i then
		slotN = slotN % 12 + 1
		i = slotN
		slotOf[m] = i
	end
	local ang, rad = i * 2.4, 1.5 + (i % 3) * 1.2
	return Vector3.new(math.cos(ang) * rad, 0, math.sin(ang) * rad)
end

local function bringMobs(target, name, anchor)
	local st = Run.bring
	st.cand, st.moved = 0, 0
	local targetRoot = rootOf(target)
	if not targetRoot then return end
	local ownerCheck = type(isnetworkowner) == "function" and isnetworkowner or nil
	if not ownerCheck then return end   -- không có isnetworkowner thì không gom được (executor thiếu hàm)
	local point, moved = anchor or targetRoot.Position, 0
	local function pull(model, root, offset)
		if not (model and model.Parent and root and root.Parent and alive(model)) then return end
		local destination = point + offset
		if (root.Position - destination).Magnitude <= 4 then return end
		local okOwner, owned = pcall(ownerCheck, root)
		if not okOwner or owned ~= true then return end
		local okMove = pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(destination)
		end)
		if okMove then moved = moved + 1 end
	end
	pull(target, targetRoot, Vector3.zero)
	local list = {}
	for model in pairs(mobs) do
		if model ~= target and model.Name == name and alive(model) then
			local root = rootOf(model)
			if root then
				st.cand = st.cand + 1
				local d = (root.Position - point).Magnitude
				if d <= Cfg.BringRadius then list[#list + 1] = {m = model, r = root, d = d} end
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for i = 1, math.min(#list, Cfg.BringMax) do pull(list[i].m, list[i].r, slotOffset(list[i].m)) end
	st.moved = moved
end

-- ===== Auto farm =====
local function travelToType(name)
	local k, me = Known[name], hrp()
	if not k or not me or #k.spots == 0 then return false end
	local best, bd, now = nil, nil, os.clock()
	for _, s in ipairs(k.spots) do
		if s.emptyUntil < now then
			local d = (s.pos - me.Position).Magnitude
			if not bd or d < bd then best, bd = s, d end
		end
	end
	if not best then
		markUnreachable(name, 60, "mọi điểm spawn đang trống")
		return false
	end
	if bd > 80 then
		setStatus("Bay tới khu " .. name)
		if not Fly.to(best.pos + Vector3.new(0, 6, 0), 5) then
			best.emptyUntil = os.clock() + 20
			return false
		end
	end
	local t0 = os.clock()
	while Alive and St.Farm and os.clock() - t0 < 4 do
		if nearestMob(function(m) return m.Name == name end) then return true end
		task.wait(0.2)
	end
	best.emptyUntil = os.clock() + 30
	return false
end

-- Quái nạp quanh đây ít hơn BringMin thì ghé điểm spawn khác của cùng loại để nạp thêm (GIẢ ĐỊNH CHƯA KIỂM CHỨNG: quái chỉ nạp khi đứng gần).
local lastSweep = 0
local function sweepForMobs(name, mob)
	local k, now = Known[name], os.clock()
	if not k or #k.spots < 2 or now - lastSweep < Cfg.SweepGap or isBoss(mob) then return false end
	local me, tr = hrp(), rootOf(mob)
	if not me or not tr then return false end
	if countLoaded(name, tr.Position, Cfg.BringRadius) >= Cfg.BringMin then return false end
	local best, bd
	for _, s in ipairs(k.spots) do
		local d = (s.pos - me.Position).Magnitude
		if d > 60 and d <= Cfg.SweepMaxDist and s.emptyUntil < now then
			if not best or (s.sweptAt or 0) < (best.sweptAt or 0) or ((s.sweptAt or 0) == (best.sweptAt or 0) and d < bd) then
				best, bd = s, d
			end
		end
	end
	if not best then return false end
	lastSweep, best.sweptAt = now, now
	setStatus("Quét điểm spawn " .. name)
	if not Fly.to(best.pos + Vector3.new(0, 6, 0), 5) then
		best.emptyUntil = os.clock() + 20
		return false
	end
	local t0 = os.clock()
	while Alive and St.Farm and os.clock() - t0 < 2.5 do
		if countLoaded(name, best.pos, Cfg.BringRadius) >= 1 then return true end
		task.wait(0.2)
	end
	best.emptyUntil = os.clock() + 30
	return true
end

local function farmStep()
	local me, h = hrp(), hum()
	if not (me and h) or h.Health <= 0 then task.wait(1) return end
	safeWait()

	local name = pickType()
	if not name then
		setStatus(St.Quest and "Chưa có quái hợp lệ (đợi dữ liệu quest / quái)" or "Chưa có dữ liệu quái")
		task.wait(0.5)
		return
	end

	-- Bắt buộc xác nhận quest xong mới bay tới quái.
	if St.Quest and not Q.ensure(name) then
		setStatus("Quest: " .. Q.status)
		task.wait(0.2)
		return
	end
	if not (Alive and St.Farm) then return end

	local mob
	if St.Bring then
		mob = packMob(function(x) return x.Name == name end)
	else
		mob = nearestMob(function(x) return x.Name == name end)
	end
	if not mob then
		if not travelToType(name) then
			setStatus("Không thấy " .. name)
			task.wait(0.5)
		end
		return
	end
	if St.Bring and sweepForMobs(name, mob) then return end

	local er, eh = rootOf(mob), mob:FindFirstChildOfClass("Humanoid")
	me = hrp()
	if not (er and me) then return end
	local look = er.CFrame.LookVector
	local standDir = Vector3.new(-look.X, 0, -look.Z)
	if standDir.Magnitude < 0.1 then
		standDir = Vector3.new(me.Position.X - er.Position.X, 0, me.Position.Z - er.Position.Z)
	end
	standDir = standDir.Magnitude > 0.1 and standDir.Unit or Vector3.new(0, 0, 1)
	local bringAnchor = packCenter(mob, name) or er.Position
	local function place()
		local base = er.Position
		return CFrame.lookAt(base + standDir * Run.reach + Vector3.new(0, Cfg.Height, 0), base)
	end

	local rev = Run.rev
	if (er.Position - me.Position).Magnitude > Run.reach + 8 then
		setStatus("Bay tới " .. name)
		if not Fly.to(place().Position, 3, function() return St.Farm and Run.rev == rev end) then
			if St.Farm and Run.rev == rev then blacklist[mob] = os.clock() + 20 end
			return
		end
	end

	setTargetHighlight(mob)
	local probing = false
	local t0 = os.clock()
	local lastBring, lastHp, lastHit, lastAdj = 0, eh and eh.Health or 0, t0, t0
	while Alive and St.Farm and Run.rev == rev and alive(mob) and os.clock() - t0 < Cfg.KillTimeout do
		me, h = hrp(), hum()
		if not me or not h or h.Health <= 0 then break end
		local now = os.clock()
		if h.MaxHealth > 0 and h.Health / h.MaxHealth < Cfg.SafeLow then break end
		er = rootOf(mob)
		if not er then break end

		me.AssemblyLinearVelocity = Vector3.zero
		me.CFrame = place()

		if St.Bring and now - lastBring > 0.35 then
			lastBring = now
			local centre = packCenter(mob, name)
			if centre and (centre - bringAnchor).Magnitude > 3 then bringAnchor = centre end
			bringMobs(mob, name, bringAnchor)
		end
		if eh then
			if eh.Health < lastHp then
				lastHit = now
				Run.landed = Run.landed + 1
			end
			lastHp = eh.Health
		end
		-- tự canh tầm đánh: không trúng thì áp sát 1 stud, trúng đều thì thử xa hơn (khoá 20s sau khi thử xa thất bại)
		local probe = 1.0 + (M1.comboGap or 0.5)
		if now - math.max(lastHit, lastAdj) > probe and Run.reach > Cfg.ReachMin then
			Run.reach = math.max(Cfg.ReachMin, Run.reach - 1)
			if probing then Run.reachLock, probing = now + 20, false end
			lastAdj = now
		elseif lastHit > lastAdj and now - lastAdj > 2.5 and Run.reach < Cfg.ReachMax and now >= Run.reachLock then
			Run.reach, probing, lastAdj = Run.reach + 1, true, now
		end
		-- máu quái không giảm: coi là quái ảo / không đánh tới
		if now - lastHit > Cfg.StuckTime + 3 then
			blacklist[mob] = now + 30
			break
		end
		setStatus(string.format("Đánh %s Lv%s", name, tostring(mobLevel(mob) or "?")))
		attack()
		RunService.Heartbeat:Wait()
	end
	setTargetHighlight(nil)
	if not alive(mob) then
		Run.kills = Run.kills + 1
	elseif St.Farm and os.clock() - t0 >= Cfg.KillTimeout then
		blacklist[mob] = os.clock() + 30
	end
end

task.spawn(function()
	local errorStreak = 0
	while Alive do
		task.wait()
		if St.Farm then
			local ok, err = pcall(farmStep)
			if ok then
				errorStreak = math.max(0, errorStreak - 1)
			else
				errorStreak = math.min(errorStreak + 1, 5)
				Run.lastFail = tostring(err)
				setStatus("Tạm nghỉ sau lỗi (" .. errorStreak .. "/5): " .. tostring(err))
				task.wait(math.min(8, 0.75 * (2 ^ (errorStreak - 1))))
			end
		else
			errorStreak = 0
			task.wait(0.2)
		end
	end
end)

-- ===== Bảo vệ: anti-kick, anti-AFK =====
-- Anti-kick chỉ chặn lệnh Kick do script phía client của game gọi. Server tự đá người chơi thì client không chặn được.
env.FFLiteKicks = env.FFLiteKicks or 0
local Guard = {hook = "chưa cài", kickFn = "chưa cài"}
local function onNamecall(self, method, ...)
	-- Không gọi phương thức Roblox nào ở đây (sẽ làm hỏng getnamecallmethod của lệnh đang chạy).
	if self == lp and string.lower(method) == "kick" then
		env.FFLiteKicks = env.FFLiteKicks + 1
		return true
	end
	if self == QuestRemote and method == "InvokeServer" and not (checkcaller and checkcaller()) then
		local a, b = ...
		if a == "StartQuest" and type(b) == "table" and type(b.Table) == "string" then
			task.defer(Q.learn, b.Table)
		end
	end
	return false
end
if hookmetamethod and getnamecallmethod then
	if not env.FFLiteHooked then
		local okH, errH = pcall(function()
			local old
			local fn = function(self, ...)
				local method = getnamecallmethod()
				local h = env.FFLiteNamecall
				if h and type(method) == "string" and h(self, method, ...) then return end
				return old(self, ...)
			end
			old = hookmetamethod(game, "__namecall", newcclosure and newcclosure(fn) or fn)
		end)
		if okH then
			env.FFLiteHooked = true
			Guard.hook = "OK"
		else
			Guard.hook = "LỖI hook: " .. tostring(errH)
		end
	else
		Guard.hook = "OK (dùng lại hook cũ)"
	end
	env.FFLiteNamecall = onNamecall
else
	Guard.hook = "thiếu hookmetamethod/getnamecallmethod"
end
if hookfunction and not env.FFLiteKickHooked then
	local okK, errK = pcall(function()
		local oldKick
		local fn = function(self, ...)
			if self == lp and env.FFLiteNamecall then
				env.FFLiteKicks = env.FFLiteKicks + 1
				return
			end
			return oldKick(self, ...)
		end
		oldKick = hookfunction(lp.Kick, newcclosure and newcclosure(fn) or fn)
	end)
	if okK then
		env.FFLiteKickHooked = true
		Guard.kickFn = "OK"
	else
		Guard.kickFn = "LỖI: " .. tostring(errK)
	end
elseif env.FFLiteKickHooked then
	Guard.kickFn = "OK (dùng lại hook cũ)"
else
	Guard.kickFn = "thiếu hookfunction"
end

local lastIdle = 0
bind(lp.Idled, function()
	local now = os.clock()
	if not Alive or now - lastIdle < 20 then return end
	lastIdle = now
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end)

-- ===== Noclip khi farm / bay =====
local charParts, charConns = {}, {}
local collisionCache = setmetatable({}, {__mode = "k"})
local function restoreCollisions()
	for part, original in pairs(collisionCache) do
		if part.Parent then pcall(function() part.CanCollide = original end) end
		collisionCache[part] = nil
	end
end
local function onChar(c)
	restoreCollisions()
	for _, conn in ipairs(charConns) do pcall(function() conn:Disconnect() end) end
	table.clear(charConns)
	table.clear(charParts)
	Run.rev = Run.rev + 1
	if not c then return end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then charParts[#charParts + 1] = d end
	end
	charConns[#charConns + 1] = c.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then charParts[#charParts + 1] = d end
	end)
end
if lp.Character then onChar(lp.Character) end
bind(lp.CharacterAdded, onChar)
bind(RunService.Stepped, function()
	local noclipNow = St.Farm or St.Flying
	for i = #charParts, 1, -1 do
		local p = charParts[i]
		if p.Parent then
			if noclipNow then
				if collisionCache[p] == nil then collisionCache[p] = p.CanCollide end
				if p.CanCollide then p.CanCollide = false end
			else
				local original = collisionCache[p]
				if original ~= nil then
					p.CanCollide = original
					collisionCache[p] = nil
				end
			end
		else
			collisionCache[p] = nil
			table.remove(charParts, i)
		end
	end
end)
bind(RunService.Heartbeat, function(dt)
	if dt > 0 then Run.fps = Run.fps * 0.95 + (1 / dt) * 0.05 end
end)

-- ===== ESP quái =====
local espMob, espFruit = {}, {}
local function clearEsp(t)
	for k, e in pairs(t) do
		pcall(function() e.gui:Destroy() end)
		t[k] = nil
	end
end
task.spawn(function()
	while Alive do
		task.wait(0.5)
		local me = St.ESP and hrp()
		if me then
			local list = {}
			for m in pairs(mobs) do
				local r = rootOf(m)
				if r and alive(m) then
					local d = (r.Position - me.Position).Magnitude
					if d <= Cfg.EspRange then list[#list + 1] = {m = m, d = d, r = r} end
				end
			end
			table.sort(list, function(a, b) return a.d < b.d end)
			local keep = {}
			for i = 1, math.min(#list, Cfg.EspMax) do
				local it = list[i]
				keep[it.m] = true
				local e = espMob[it.m]
				if not e then
					local bb = mk("BillboardGui", {Size = UDim2.fromOffset(150, 28), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 3.5, 0), Adornee = it.r}, espHolder)
					e = {gui = bb, label = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextColor3 = Color3.new(1, 1, 1),
						TextStrokeTransparency = 0.5, Font = Enum.Font.GothamMedium, TextSize = 12}, bb)}
					espMob[it.m] = e
				end
				local hm = it.m:FindFirstChildOfClass("Humanoid")
				e.label.Text = string.format("%s Lv%s | %d HP | %dm", it.m.Name, tostring(mobLevel(it.m) or "?"), hm and math.floor(hm.Health) or 0, math.floor(it.d))
			end
			for m, e in pairs(espMob) do
				if not keep[m] then
					pcall(function() e.gui:Destroy() end)
					espMob[m] = nil
				end
			end
		elseif not St.ESP then
			clearEsp(espMob)
		end
	end
end)

-- ===== Theo dõi trái cây =====
-- GIẢ ĐỊNH CHƯA KIỂM CHỨNG: tên vật thể trái trong Workspace chứa "fruit" hoặc có attribute IsFruit / FruitName (suy từ code cũ, dump không có mẫu).
local fruitNodes = setmetatable({}, {__mode = "k"})
local fruitReady = false
local function fruitSignal(obj)
	return obj:GetAttribute("IsFruit") == true or obj:GetAttribute("FruitName") ~= nil or string.find(string.lower(obj.Name), "fruit", 1, true) ~= nil
end
local function inFruitFolder(obj)
	local parent = obj.Parent
	while parent and parent ~= workspace do
		if string.find(string.lower(parent.Name), "fruit", 1, true) then return true end
		parent = parent.Parent
	end
	return false
end
local function excluded(inst)
	if inst:IsDescendantOf(EnemiesFolder) then return true end
	local npcs = NPCFolder or workspace:FindFirstChild("NPCs")
	if npcs and inst:IsDescendantOf(npcs) then return true end
	if inst:FindFirstChildOfClass("Humanoid") then return true end
	local model = inst:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then return true end
	return false
end
local function fruitRoot(inst)
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then return rootOf(inst) end
	if inst:IsA("Tool") then return inst:FindFirstChild("Handle", true) or inst:FindFirstChildWhichIsA("BasePart", true) end
	return nil
end
local function rememberFruit(inst)
	if not (inst:IsA("Model") or inst:IsA("Tool") or inst:IsA("BasePart")) then return end
	if not (fruitSignal(inst) or inFruitFolder(inst)) then return end
	local node = inst
	if inst:IsA("BasePart") then
		local model = inst:FindFirstAncestorOfClass("Model")
		if model and (fruitSignal(model) or inFruitFolder(model)) then node = model end
	end
	if fruitNodes[node] or excluded(node) then return end
	fruitNodes[node] = true
	if fruitReady and St.FruitESP then toast("Trái mới xuất hiện: " .. node.Name) end
end
local function buildFruitCache()
	local n = 0
	for _, inst in ipairs(workspace:GetDescendants()) do
		pcall(rememberFruit, inst)
		n = n + 1
		if n % 1500 == 0 then task.wait() end
	end
	fruitReady = true
end
bind(workspace.DescendantRemoving, function(inst)
	if fruitNodes[inst] then fruitNodes[inst] = nil end
end)
task.spawn(function()
	local built = false
	while Alive do
		if St.FruitESP then
			if not built then
				fruitReady = false
				buildFruitCache()
				built = true
			end
			local me = hrp()
			local keep, count, nearName, nearD = {}, 0, nil, math.huge
			if me then
				for node in pairs(fruitNodes) do
					if node.Parent then
						local root = fruitRoot(node)
						if root then
							local d = (root.Position - me.Position).Magnitude
							if d < nearD then nearName, nearD = node.Name, d end
							if d <= Cfg.EspRange then
								keep[node] = true
								count = count + 1
								local e = espFruit[node]
								if not e then
									local gb = mk("BillboardGui", {Size = UDim2.fromOffset(170, 30), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 2.8, 0), Adornee = root}, espHolder)
									local lb = mk("TextLabel", {BackgroundColor3 = C.dark, BackgroundTransparency = 0.18, Size = UDim2.fromScale(1, 1),
										TextColor3 = Color3.fromRGB(255, 224, 147), TextStrokeTransparency = 0.65, Font = Enum.Font.GothamBold, TextSize = 12}, gb)
									round(lb, 7)
									e = {gui = gb, label = lb}
									espFruit[node] = e
								end
								e.gui.Adornee = root
								e.label.Text = string.format("FRUIT  %s  •  %dm", node.Name, math.floor(d))
							end
						end
					end
				end
			end
			for node, e in pairs(espFruit) do
				if not keep[node] then
					pcall(function() e.gui:Destroy() end)
					espFruit[node] = nil
				end
			end
			Run.fruits = count
			Run.nearFruit = nearName and string.format("%s %dm", nearName, math.floor(nearD)) or nil
		else
			built = false
			clearEsp(espFruit)
			Run.fruits, Run.nearFruit = 0, nil
		end
		task.wait(1)
	end
end)

-- ===== Giảm lag =====
-- Tắt hiệu ứng hạt, hạ chất lượng, tắt bóng, đơn giản hoá vật liệu / decal của Workspace.Map, huỷ số sát thương và vệt chém.
-- Mức tăng FPS CHƯA ĐO: xem số FPS trong bảng trạng thái trước / sau khi bật.
local fxClass = {ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true}
local Gfx = {token = 0, orig = nil, fx = setmetatable({}, {__mode = "k"}), mat = setmetatable({}, {__mode = "k"}), decal = setmetatable({}, {__mode = "k"}), post = {}}
local function simplifyMap(token)
	local map = workspace:FindFirstChild("Map")
	if not map then return end
	local n = 0
	for _, d in ipairs(map:GetDescendants()) do
		if Gfx.token ~= token or not Alive then return end
		if d:IsA("BasePart") then
			if Gfx.mat[d] == nil then Gfx.mat[d] = {d.Material, d.Reflectance, d.CastShadow} end
			d.Material, d.Reflectance, d.CastShadow = Enum.Material.SmoothPlastic, 0, false
		elseif d:IsA("Decal") or d:IsA("Texture") then
			if Gfx.decal[d] == nil then Gfx.decal[d] = d.Transparency end
			d.Transparency = 1
		end
		n = n + 1
		if n % 300 == 0 then task.wait() end
	end
end
local function applyLowGfx(on)
	Gfx.token = Gfx.token + 1
	local my = Gfx.token
	if not Gfx.orig then
		Gfx.orig = {shadows = Lighting.GlobalShadows}
		pcall(function() Gfx.orig.deco = workspace.Terrain.Decoration end)
		pcall(function() Gfx.orig.quality = settings().Rendering.QualityLevel end)
	end
	pcall(function() Lighting.GlobalShadows = (not on) and Gfx.orig.shadows end)
	pcall(function() if Gfx.orig.deco ~= nil then workspace.Terrain.Decoration = (not on) and Gfx.orig.deco end end)
	pcall(function()
		if on then settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		elseif Gfx.orig.quality then settings().Rendering.QualityLevel = Gfx.orig.quality end
	end)
	for _, e in ipairs(Lighting:GetChildren()) do
		if e:IsA("PostEffect") then
			pcall(function()
				if on and e.Enabled then
					e.Enabled = false
					Gfx.post[e] = true
				end
			end)
		end
	end
	if not on then
		for d in pairs(Gfx.post) do
			pcall(function() d.Enabled = true end)
			Gfx.post[d] = nil
		end
		for d in pairs(Gfx.fx) do
			pcall(function() d.Enabled = true end)
			Gfx.fx[d] = nil
		end
		for part, o in pairs(Gfx.mat) do
			if part.Parent then pcall(function() part.Material, part.Reflectance, part.CastShadow = o[1], o[2], o[3] end) end
			Gfx.mat[part] = nil
		end
		for d, t in pairs(Gfx.decal) do
			if d.Parent then pcall(function() d.Transparency = t end) end
			Gfx.decal[d] = nil
		end
		return
	end
	task.spawn(function()
		while Alive and Gfx.token == my do
			local n = 0
			for _, d in ipairs(workspace:GetDescendants()) do
				if Gfx.token ~= my or not Alive then return end
				if fxClass[d.ClassName] then
					pcall(function()
						if d.Enabled then
							d.Enabled = false
							Gfx.fx[d] = true
						end
					end)
				end
				n = n + 1
				if n % 400 == 0 then task.wait() end
			end
			simplifyMap(my)
			for _ = 1, 90 do
				if Gfx.token ~= my or not Alive then return end
				task.wait(0.5)
			end
		end
	end)
end
bind(workspace.DescendantAdded, function(d)
	if St.LowLag then
		local cn = d.ClassName
		if cn == "ParticleEmitter" or cn == "Beam" or cn == "Trail" then
			pcall(function() d.Enabled = false end)
		elseif cn == "Explosion" then
			task.defer(function() pcall(function() d:Destroy() end) end)
		end
	end
	if St.FruitESP and fruitReady then pcall(rememberFruit, d) end
end)
bind(workspace.ChildAdded, function(c)
	if St.LowLag and (c.Name == "SlashHit" or c.Name == "DamageCounterHolder") then
		task.defer(function() pcall(function() c:Destroy() end) end)
	end
end)

-- ===== Gỡ =====
local function unload()
	Alive = false
	St.Farm, St.Flying = false, false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
	for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
	if env.FFLiteNamecall == onNamecall then env.FFLiteNamecall = nil end
	pcall(restoreCollisions)
	pcall(clearEsp, espMob)
	pcall(clearEsp, espFruit)
	pcall(applyLowGfx, false)
	pcall(function() targetHl:Destroy() end)
	pcall(function() espHolder:Destroy() end)
	pcall(function() gui:Destroy() end)
	if env.FrostFarmUnload == unload then env.FrostFarmUnload = nil end
end
env.FrostFarmUnload = unload

-- ===== Giao diện =====
local function buildUI()
	local function tw(obj, t, props, style)
		local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
		tween:Play()
		return tween
	end

	-- thông báo nhỏ
	local toastL = mk("TextLabel", {BackgroundColor3 = C.card, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 13,
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -40), Visible = false, ZIndex = 60, Text = ""}, gui)
	round(toastL, 16)
	mk("UIPadding", {PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16)}, toastL)
	mk("UIStroke", {Color = C.accent, Thickness = 1}, toastL)
	local toastTok, toastText, toastAt = 0, nil, -math.huge
	toast = function(message)
		local now = os.clock()
		if message == toastText and now - toastAt < 3 then return end
		toastText, toastAt = message, now
		toastTok = toastTok + 1
		local mine = toastTok
		toastL.Text, toastL.Visible = message, true
		toastL.Position = UDim2.new(0.5, 0, 0, -40)
		tw(toastL, 0.3, {Position = UDim2.new(0.5, 0, 0, 12)}, Enum.EasingStyle.Back)
		task.delay(2.4, function()
			if mine ~= toastTok then return end
			tw(toastL, 0.2, {Position = UDim2.new(0.5, 0, 0, -40)})
			task.delay(0.22, function()
				if mine == toastTok then toastL.Visible = false end
			end)
		end)
	end

	local W = isMobile and 272 or 300
	local main = mk("CanvasGroup", {Name = "Main", Size = UDim2.fromOffset(W, 0), AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(0, 24, 0, 70), BackgroundColor3 = C.bg, BorderSizePixel = 0, GroupTransparency = 1}, gui)
	round(main, 14)
	mk("UIStroke", {Color = C.accent, Thickness = 1, Transparency = 0.55}, main)
	mk("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, main)
	mk("UIPadding", {PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, main)

	-- kéo thả
	local function makeDraggable(handle, target, onTap)
		local dragging, moved, startIn, startPos = false, false, nil, nil
		bind(handle.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, moved = true, false
				startIn, startPos = input.Position, target.Position
				local cn
				cn = input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then
						dragging = false
						cn:Disconnect()
						if not moved and onTap then onTap() end
					end
				end)
			end
		end)
		bind(UIS.InputChanged, function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local d = input.Position - startIn
				if d.Magnitude > 5 then moved = true end
				if moved then
					target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
				end
			end
		end)
	end

	-- tiêu đề
	local header = mk("Frame", {LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1}, main)
	local titleL = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.new(1, -64, 1, 0), Text = "Frost Farm", TextColor3 = C.text,
		Font = Enum.Font.GothamBold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left}, header)
	mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.new(1, -64, 0, 12), Position = UDim2.new(0, 0, 1, -12), Text = "Project Remastered • Lite",
		TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, header)
	titleL.Size = UDim2.new(1, -64, 0, 22)
	local function headBtn(text, xOff, color, fn)
		local b = mk("TextButton", {Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, xOff, 0.5, -14), BackgroundColor3 = C.card, Text = text,
			TextColor3 = color, Font = Enum.Font.GothamBold, TextSize = 16, AutoButtonColor = false}, header)
		round(b, 8)
		bind(b.MouseEnter, function() tw(b, 0.12, {BackgroundColor3 = C.card2}) end)
		bind(b.MouseLeave, function() tw(b, 0.12, {BackgroundColor3 = C.card}) end)
		bind(b.Activated, fn)
		return b
	end
	headBtn("×", -28, C.red, function() unload() end)
	local open = true
	local pill
	local function setOpen(v)
		if v == open then return end
		open = v
		local p = main.Position
		if v then
			main.Visible = true
			main.Position = p + UDim2.fromOffset(0, 14)
			tw(main, 0.24, {GroupTransparency = 0, Position = p})
		else
			tw(main, 0.18, {GroupTransparency = 1, Position = p + UDim2.fromOffset(0, 14)})
			task.delay(0.2, function()
				if not open then
					main.Visible = false
					main.Position = p
				end
			end)
		end
	end
	headBtn("–", -62, C.sub, function() setOpen(false) end)
	makeDraggable(titleL, main)

	local function sectionLabel(order, text)
		mk("TextLabel", {LayoutOrder = order, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), Text = string.upper(text),
			TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, main)
	end

	-- công tắc có animation
	local function toggleRow(order, text, sub, initial, onChange)
		local row = mk("Frame", {LayoutOrder = order, Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = C.card}, main)
		round(row, 10)
		mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -72, 0, 18), Text = text,
			TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left}, row)
		mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 24), Size = UDim2.new(1, -72, 0, 14), Text = sub,
			TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, row)
		local track = mk("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(42, 24),
			BackgroundColor3 = C.off}, row)
		round(track, 12)
		local knob = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = Color3.new(1, 1, 1)}, track)
		round(knob, 9)
		local state = false
		local function set(v, silent)
			state = v and true or false
			tw(track, 0.2, {BackgroundColor3 = state and C.accent or C.off})
			tw(knob, 0.2, {Position = state and UDim2.new(0, 21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)})
			if not silent then onChange(state) end
		end
		local hit = mk("TextButton", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 5}, row)
		bind(hit.Activated, function() set(not state) end)
		bind(hit.MouseEnter, function() tw(row, 0.12, {BackgroundColor3 = C.card2}) end)
		bind(hit.MouseLeave, function() tw(row, 0.12, {BackgroundColor3 = C.card}) end)
		set(initial, true)
		return set
	end

	-- thanh trượt
	local function sliderRow(order, text, minV, maxV, step, initial, fmt, onChange, onCommit)
		local box = mk("Frame", {LayoutOrder = order, Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = C.card}, main)
		round(box, 10)
		mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -90, 0, 18), Text = text,
			TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left}, box)
		local valL = mk("TextLabel", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8), Size = UDim2.fromOffset(80, 18),
			Text = "", TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right}, box)
		local track = mk("Frame", {Position = UDim2.new(0, 12, 0, 40), Size = UDim2.new(1, -24, 0, 6), BackgroundColor3 = C.off}, box)
		round(track, 3)
		local fill = mk("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.accent}, track)
		round(fill, 3)
		local knob = mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3}, track)
		round(knob, 9)
		local value = initial
		local function render(v)
			local a = math.clamp((v - minV) / (maxV - minV), 0, 1)
			fill.Size = UDim2.fromScale(a, 1)
			knob.Position = UDim2.new(a, 0, 0.5, 0)
			valL.Text = fmt(v)
		end
		local function setValue(v)
			value = math.clamp(math.floor(v / step + 0.5) * step, minV, maxV)
			render(value)
			onChange(value)
		end
		local hit = mk("TextButton", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 34), Text = "", ZIndex = 5}, box)
		local dragging = false
		local function fromX(x)
			local a = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			setValue(minV + (maxV - minV) * a)
		end
		bind(hit.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				tw(knob, 0.1, {Size = UDim2.fromOffset(22, 22)})
				fromX(input.Position.X)
			end
		end)
		bind(UIS.InputChanged, function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				fromX(input.Position.X)
			end
		end)
		bind(UIS.InputEnded, function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				tw(knob, 0.1, {Size = UDim2.fromOffset(18, 18)})
				if onCommit then onCommit(value) end
			end
		end)
		render(value)
	end

	sectionLabel(2, "Farm")
	local setFarm
	setFarm = toggleRow(3, "Auto Farm", "Tự chọn quái theo cấp, farm liên tục", false, function(v)
		St.Farm = v
		Run.rev = Run.rev + 1
		if v then
			Q.nextTry = 0
			setStatus("Đang khởi động")
		else
			setStatus("Tắt")
		end
	end)
	toggleRow(4, "Tự nhận quest", "Xác nhận đã nhận quest rồi mới bay tới quái", St.Quest, function(v)
		St.Quest = v
		Q.nextTry = 0
	end)
	toggleRow(5, "Gom quái", "Kéo quái cùng loại về một điểm để đánh dồn", St.Bring, function(v) St.Bring = v end)

	sectionLabel(6, "Di chuyển")
	sliderRow(7, "Tốc độ bay", Cfg.FlyMin, Cfg.FlyMax, 10, Cfg.FlySpeed, function(v) return v .. " stud/s" end, function(v)
		Cfg.FlySpeed, Fly.speed = v, v
	end, function() saveSoon() end)

	sectionLabel(8, "Hiển thị & hiệu năng")
	toggleRow(9, "ESP quái", "Tên, cấp, máu, khoảng cách", St.ESP, function(v) St.ESP = v; saveSoon() end)
	toggleRow(10, "Theo dõi trái cây", "ESP trái và báo khi có trái mới", St.FruitESP, function(v) St.FruitESP = v; saveSoon() end)
	toggleRow(11, "Giảm lag", "Tắt hiệu ứng, bóng, đơn giản hoá bản đồ", St.LowLag, function(v)
		St.LowLag = v
		applyLowGfx(v)
		saveSoon()
	end)

	sectionLabel(12, "Trạng thái")
	local statusCard = mk("TextLabel", {LayoutOrder = 13, Size = UDim2.new(1, 0, 0, 104), BackgroundColor3 = C.card, TextColor3 = C.text, Font = Enum.Font.Gotham,
		TextSize = 12, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = ""}, main)
	round(statusCard, 10)
	mk("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 8)}, statusCard)

	task.spawn(function()
		while Alive do
			local qline
			if Q.active then
				qline = string.format("Quest: %s %s/%s", tostring(Q.active.mob), tostring(Q.active.progress or 0), tostring(Q.active.need or "?"))
			else
				qline = "Quest: " .. Q.status
			end
			statusCard.Text = table.concat({
				Run.status,
				qline,
				string.format("Hạ: %d  •  Bay: %d stud/s  •  FPS: %d", Run.kills, math.floor(Fly.speed), math.floor(Run.fps + 0.5)),
				string.format("Trái: %d%s  •  Gom: %d/%d", Run.fruits, Run.nearFruit and (" (gần nhất " .. Run.nearFruit .. ")") or "", Run.bring.moved, Run.bring.cand),
				string.format("Anti-kick: %s / %s  •  chặn %d lần", Guard.hook, Guard.kickFn, env.FFLiteKicks or 0),
			}, "\n")
			task.wait(0.4)
		end
	end)

	-- nút tròn mở/thu
	pill = mk("TextButton", {Name = "Pill", Size = UDim2.fromOffset(46, 46), Position = UDim2.new(1, -66, 0, 90), BackgroundColor3 = C.bg, Text = "FF",
		TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 15, AutoButtonColor = false}, gui)
	round(pill, 23)
	mk("UIStroke", {Color = C.accent, Thickness = 1.5}, pill)
	makeDraggable(pill, pill, function() setOpen(not open) end)
	bind(UIS.InputBegan, function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.RightShift then setOpen(not open) end
	end)

	tw(main, 0.35, {GroupTransparency = 0})
	setFarm(false, true)
end

if St.LowLag then applyLowGfx(true) end
buildUI()
print("[FrostFarm Lite] đã chạy. Hook: " .. Guard.hook .. " | Kick: " .. Guard.kickFn)
