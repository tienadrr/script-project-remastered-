-- Project Remastered Auto Farm | single-file build
-- Original farm core + original Farm page UI; optional non-farm pages and data tools removed.
-- Excludes dump/crowd collectors, source export, skill/remote recording, ESP, fruit tracker, shop and teleport menu.
-- QuestData is read in memory at runtime solely for Auto Quest. Only farm settings are saved locally.

-- Project Remastered Auto Farm | standalone core
-- Original target selection, quest, movement, combat and mob-grouping logic.
-- QuestData is read in memory at runtime because Auto Quest needs the game's quest definitions.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer

if game.PlaceId ~= 75616037906915 then
	warn("[FrostFarm] Đây không phải Project Remastered (PlaceId 75616037906915), dừng.")
	return
end

local env = (getgenv and getgenv()) or _G
if env.FrostFarmUnload then pcall(env.FrostFarmUnload) end

local Alive = true
local conns = {}
local function bind(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local Remotes = RS:WaitForChild("Remotes", 15)
local EnemiesFolder = workspace:WaitForChild("Enemies", 15)
if not Remotes or not EnemiesFolder then
	warn("[FrostFarm] thiếu ReplicatedStorage.Remotes hoặc Workspace.Enemies, dừng.")
	return
end
local NPCFolder = workspace:FindFirstChild("NPCs")
local R = {
	QuestRequest = Remotes:FindFirstChild("QuestRequest"),
}

local isMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled
local Config = {
	TweenSpeed = 160, FarArea = 350, FastHop = true,                                        -- CHƯA TINH CHỈNH
	FarmDist = 4.5, FarmHeight = 7.5, FarmDistMin = 3, ReachStep = 1,                           -- tầm đứng cách quái: CHƯA TINH CHỈNH, tự canh khi bật "Tự canh tầm đánh"
	SpeedMul = 1.0, AttackInterval = 0.1, DefaultM1Gap = 0.3, UseComboGap = true, KillTimeout = 25, StuckTime = 5,
	LevelMargin = 0, AroundRadius = 250, YLimit = 200000,                                   -- cho phép học cả spawn ở cao độ lớn
	BringRadius = 350, BringMax = 8, BringMin = 3, SweepMaxDist = 600, SweepGap = 8,
	DodgeHp = 0.60, DodgeCooldown = 1.5,                                                    -- DodgeCooldown CHƯA BIẾT giá trị thật của game
	UIScale = isMobile and 0.85 or 1,
	SafeLow = 0.30, SafeHigh = 0.80, SafeLift = 90, SafeMax = 45,
	TeleportMode = "instant", GlideTime = 1, StreamWait = 1, ZoneRadius = 700,
	Mode = "Level", TargetName = nil, BossName = nil,
}
local State = {
	Farm = false, Quest = true, QuestWalking = false, SafeMode = false, TpNoclip = false,
	AutoDodge = false, AutoReach = true, AutoPace = true, Sweep = true, Snow = true,
	Bring = true, Highlight = true, QuietCombat = true,
}


local Run = {kills = 0, status = "Tắt", tpFails = 0, lastFail = "chưa có", attackGap = 0.1,
	dmg = {}, brought = 0, pendingToast = nil,
	reach = 0, rev = 0, pace = 1, goodReach = 0, learned = 0, paceFired = 0, paceLanded = 0,
	fired = 0, landed = 0, sweeps = 0, bring = {cand = 0, moved = 0, notOwned = 0, far = 0, held = 0}}



-- ===== Lưu / nạp =====
local SAVE_FILE = "FrostFarm.json"
local SAVE_CFG = {"TweenSpeed", "AttackInterval", "FarArea", "LevelMargin", "AroundRadius", "BringRadius", "BringMax",
	"SafeLow", "SafeHigh", "Mode", "TargetName", "BossName", "TeleportMode",
	"FarmDist", "FarmHeight", "BringMin", "DodgeHp", "DodgeCooldown", "UIScale", "DodgeKey"}


local SAVE_ST = {"Quest", "Bring", "Highlight", "AutoReach", "AutoPace", "Sweep", "Snow", "QuietCombat"}


local function saveSettings()
	if not writefile then return false end
	local d = {ver = 3, cfg = {}, st = {}}
	for _, k in ipairs(SAVE_CFG) do d.cfg[k] = Config[k] end
	for _, k in ipairs(SAVE_ST) do d.st[k] = State[k] end
	return pcall(writefile, SAVE_FILE, HttpService:JSONEncode(d))
end
local function loadSettings()
	if not (isfile and readfile and isfile(SAVE_FILE)) then return false end
	local ok, d = pcall(function() return HttpService:JSONDecode(readfile(SAVE_FILE)) end)
	if not ok or type(d) ~= "table" then return false end
	local fresh = d.ver == 3   -- file cũ: bỏ giá trị tầm đứng/gom cũ để dùng mặc định mới
	for _, k in ipairs(SAVE_CFG) do
		local v = d.cfg and d.cfg[k]
		if (k == "FarmDist" or k == "BringRadius" or k == "BringMax") and not fresh then v = nil end
		if v ~= nil and (type(v) == "number" or type(v) == "string") and (Config[k] == nil or type(Config[k]) == type(v)) then Config[k] = v end
	end
	for _, k in ipairs(SAVE_ST) do
		if d.st and type(d.st[k]) == "boolean" then State[k] = d.st[k] end
	end
	return true
end
loadSettings()
-- Các trợ lý mặc định bật; Auto Farm vẫn do người dùng tự khởi động.
State.Quest, State.Bring, State.Sweep = true, true, true
State.AutoReach, State.AutoPace, State.Snow = true, true, true
-- Không cho nhịp đánh xuống thấp hơn cooldown game báo về.
local function clampCfg()
	Config.SpeedMul = 1
	Config.AttackInterval = math.clamp(Config.AttackInterval, 0.1, 0.5)
	Config.FarmDist = math.clamp(Config.FarmDist, Config.FarmDistMin, 18)
	Config.FarmHeight = math.clamp(Config.FarmHeight, 0, 16)
	Config.BringMin = math.clamp(math.floor(Config.BringMin), 1, 8)
	Config.BringRadius = math.clamp(Config.BringRadius, 50, 500)
	Config.DodgeHp = math.clamp(Config.DodgeHp, 0.2, 0.9)
	Config.DodgeCooldown = math.clamp(Config.DodgeCooldown, 0.5, 5)
	Config.UIScale = math.clamp(Config.UIScale, 0.6, 1.2)
end
clampCfg()
Run.reach = Config.FarmDist

-- ===== Helper =====
local function char() return lp.Character end
local function hrp() local c = char(); return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char(); return c and c:FindFirstChildOfClass("Humanoid") end
local function heldTool() local c = char(); return c and c:FindFirstChildOfClass("Tool") end
local function myLevel() local v = lp:FindFirstChild("Level"); return (v and tonumber(v.Value)) or 1 end

local C = {   -- Aurora Frost: navy sâu, băng lam và ánh cực quang
	bg = Color3.fromRGB(20, 29, 45), side = Color3.fromRGB(15, 23, 37), card = Color3.fromRGB(29, 42, 61),
	card2 = Color3.fromRGB(39, 58, 82), hover = Color3.fromRGB(48, 73, 99), accent = Color3.fromRGB(112, 207, 235),
	red = Color3.fromRGB(229, 104, 121), good = Color3.fromRGB(88, 196, 158), text = Color3.fromRGB(235, 243, 250),
	sub = Color3.fromRGB(160, 179, 199), off = Color3.fromRGB(52, 70, 94), dark = Color3.fromRGB(15, 23, 37),
	line = Color3.new(1, 1, 1),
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

local gui = mk("ScreenGui", {Name = "FrostFarm", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true, DisplayOrder = 999})
if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local toastL = mk("TextLabel", {BackgroundColor3 = C.card, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 13, AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 32), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -40), Visible = false, ZIndex = 60, Text = ""}, gui)
round(toastL, 16)
mk("UIPadding", {PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16)}, toastL)
mk("UIStroke", {Color = C.accent, Thickness = 1}, toastL)
local toastState = {token = 0, text = nil, at = -math.huge}
local function toast(message)
	local now = os.clock()
	if message == toastState.text and now - toastState.at < 3 then return end
	toastState.text, toastState.at = message, now
	toastState.token = toastState.token + 1
	local mine = toastState.token
	toastL.Text, toastL.Visible = message, true
	toastL.Position = UDim2.new(0.5, 0, 0, -40)
	TweenService:Create(toastL, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = UDim2.new(0.5, 0, 0, 12)}):Play()
	task.delay(2.4, function()
		if mine ~= toastState.token then return end
		TweenService:Create(toastL, TweenInfo.new(0.2), {Position = UDim2.new(0.5, 0, 0, -40)}):Play()
		task.delay(0.22, function()
			if mine == toastState.token then toastL.Visible = false end
		end)
	end)
end

-- ===== Quái =====
local mobs = {}
for _, m in ipairs(EnemiesFolder:GetChildren()) do mobs[m] = true end
bind(EnemiesFolder.ChildAdded, function(m) mobs[m] = true end)
bind(EnemiesFolder.ChildRemoved, function(m) mobs[m] = nil end)

local function rootOf(m) return m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart end
local function alive(m)
	if not (m and m.Parent) then return false end
	local h = m:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0 and rootOf(m) ~= nil
end
local function validPos(p) return math.abs(p.Y) < Config.YLimit end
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

-- Bảng quest (LevelReq, Task = {tên quái = số lượng}) đọc từ ReplicatedStorage.QuestData và Modules.Quests của chính game, không chép tay.
local Q = {byMob = {}, active = nil, nextTry = 0, busy = false, eventReady = false, last = "chưa gửi", lastAbandon = -100, lastName = nil, loaded = 0, lastEventAt = 0}
Q.npc = {BanditQuest1 = Vector3.new(1059, 17, 1550), MarineQuest = Vector3.new(-2709, 23, 2105),
	JungleQuest = Vector3.new(-1598, 36, 153), BuggyQuest1 = Vector3.new(-1141, 4, 3832)}
Q.npcNames = {
	BanditQuest1 = "Bandit Quest Giver",
	MarineQuest = "Marine Quest Giver",
	JungleQuest = "Adventure",
	BuggyQuest1 = "Pirate Adventurer",
}

-- Tìm NPC đang có trong Workspace trước; nếu game chưa stream NPC thì dùng điểm đứng đã quan sát.
local function resolveQuestNpc(entry)
	local npcName = entry and Q.npcNames[entry.key]
	local folder = workspace:FindFirstChild("NPCs", true) or NPCFolder
	local model = folder and npcName and folder:FindFirstChild(npcName)
	if not model and folder and npcName then
		for _, child in ipairs(folder:GetDescendants()) do
			if child:IsA("Model") and child.Name == npcName then model = child break end
		end
	end
	-- NPC có thể nằm ngoài Workspace.NPCs hoặc được stream vào sau khi script khởi chạy.
	if not model and npcName then
		for _, child in ipairs(workspace:GetDescendants()) do
			if child:IsA("Model") and child.Name == npcName then model = child break end
		end
	end
	local npcRoot = model and rootOf(model)
	if npcRoot then
		local stand = npcRoot.Position + npcRoot.CFrame.LookVector * 4
		return stand, npcRoot, npcName
	end
	local fallback = entry and Q.npc[entry.key]
	if fallback then return fallback, nil, npcName or entry.key end
	return nil, nil, npcName or (entry and entry.key) or "NPC"
end

function Q.load()
	local function absorb(tbl)
		if type(tbl) ~= "table" then return end
		for key, list in pairs(tbl) do
			if type(key) == "string" and type(list) == "table" then
				for i, q in ipairs(list) do
					-- bỏ quest đặc biệt có hàm điều kiện (Swan's Raid...): cần điều kiện riêng, không tự nhận được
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
	if Alive and Q.loaded == 0 then
		Q.last = "chưa đọc được QuestData / Modules.Quests"
	end
end)

-- quest tốt nhất cho một loại quái ở cấp hiện tại: LevelReq cao nhất mà vẫn <= cấp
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
		if kind == "Start" and type(data) == "table" then
			Q.lastEventAt = os.clock()
			if type(data.Mob) == "string" then
				Q.active = {mob = data.Mob, need = data.Need, progress = data.Progress or 0}
				Q.last = string.format("%s %s/%s", tostring(data.Name or data.Mob), tostring(data.Progress or 0), tostring(data.Need or "?"))
			else
				Q.last = "server gửi QuestEvent Start nhưng thiếu tên mục tiêu"
			end
		elseif kind == "Update" and type(data) == "table" then
			Q.lastEventAt = os.clock()
			if type(data.Mob) ~= "string" then
				Q.last = "server gửi QuestEvent Update nhưng thiếu tên mục tiêu"
				return
			end
			if Q.active and Q.active.mob == data.Mob then
				Q.active.progress = data.Progress or Q.active.progress
				Q.active.need = data.Need or Q.active.need
			else
				Q.active = {mob = data.Mob, need = data.Need, progress = data.Progress or 0}
			end
			Q.last = string.format("%s %s/%s", tostring(data.Mob or "?"), tostring(data.Progress or 0), tostring(data.Need or "?"))
		elseif kind == "Complete" or kind == "Abandon" then
			Q.lastEventAt = os.clock()
			Q.active = nil
			Q.nextTry = 0
			if kind == "Complete" and Q.lastName and State.Farm and State.Quest then
				task.defer(function()
					if Q.ensure then Q.ensure(Q.lastName) end
				end)
			end
		end
	end)
end
attachQuestEvent(Remotes:FindFirstChild("QuestEvent"))
bind(Remotes.ChildAdded, function(child)
	if child.Name == "QuestEvent" then attachQuestEvent(child) end
end)

-- Bộ nhớ quái từng thấy: không phụ thuộc quái đang được stream, dùng để tự qua đảo khi đủ level
local Known, Unreach, blacklist, bringBad = {}, {}, {}, {}
local countLoaded
local function learnMob(m, fromUnloaded)
	local r = rootOf(m)
	if r and m:FindFirstChildOfClass("Humanoid") and validPos(r.Position) then
		local p, now = r.Position, os.clock()
		local k = Known[m.Name]
		if not k then
			k = {spots = {}, fromUnloaded = fromUnloaded}
			Known[m.Name] = k
			if fromUnloaded then Run.learned = Run.learned + 1 end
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
			nearestSpot.seen = (nearestSpot.seen or 0) + 1
		elseif #k.spots < 12 then
			k.spots[#k.spots + 1] = {pos = p, emptyUntil = 0, lastSeen = now, seen = 1}
		end
	end
end
-- GIẢ ĐỊNH CHƯA KIỂM CHỨNG: quái xa bị game cất vào Workspace.Unloaded dưới dạng Model có Humanoid; học tên/level/vị trí để Auto theo level biết có quái cấp cao hơn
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
		scanKnown()
	end
end)

local function markUnreachable(name, secs, why)
	Unreach[name] = os.clock() + secs
	Run.lastFail = name .. ": " .. why
	toast("Bỏ qua " .. name .. ": " .. why)
end

local function pickType()
	if Config.Mode == "Manual" then return Config.TargetName end
	if Config.Mode == "Boss" then return Config.BossName end

	local lv, now, me = myLevel() + Config.LevelMargin, os.clock(), hrp()

	-- Đang có quest thì giữ đúng loại quái của quest đó, tránh đổi mục tiêu giữa chừng.
	local activeMob = State.Quest and Q.active and Q.active.mob
	if type(activeMob) == "string" and (Unreach[activeMob] or 0) < now then
		local activeData = Known[activeMob]
		-- QuestEvent là xác nhận trực tiếp từ game; giữ mục tiêu dù vùng quái chưa stream xong.
		if not activeData or (not activeData.boss and (not activeData.level or activeData.level <= lv)) then
			return activeMob
		end
	end

	-- Đếm quái đang được stream một lần; tránh quét lại toàn bộ Enemies cho từng ứng viên.
	local loadedByName = {}
	for m in pairs(mobs) do
		if alive(m) then loadedByName[m.Name] = (loadedByName[m.Name] or 0) + 1 end
	end

	local bestName, bestScore
	for name, k in pairs(Known) do
		local quest = State.Quest and Q.pick(name) or nil
		local valid = not k.boss and k.level and k.level <= lv
			and (Unreach[name] or 0) < now
			and (not State.Quest or quest ~= nil)
		if valid then
			local nearest = math.huge
			for _, sp in ipairs(k.spots) do
				if (sp.emptyUntil or 0) < now then
					local d = me and (sp.pos - me.Position).Magnitude or 0
					if d < nearest then nearest = d end
				end
			end
			if nearest == math.huge then nearest = 1200 end

			local loaded = math.min(loadedByName[name] or 0, 6)
			local age = math.max(0, now - (k.lastSeen or now))
			local fresh = math.max(0, 18 - age / 4)
			-- Ưu tiên level cao nhưng vừa sức, điểm spawn gần, có quái đang tải và quest hợp lệ.
			local score = k.level * 1000 + loaded * 6
				- math.min(nearest, 1600) * 0.02 + fresh
			if quest then score = score + 120 end
			if not bestScore or score > bestScore then
				bestName, bestScore = name, score
			end
		end
	end

	-- Không chọn đại quái vượt cấp khi chưa có mục tiêu hợp lệ.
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

-- Đếm quái cùng loại còn sống đang nạp trong Enemies (quanh một điểm nếu có)
countLoaded = function(name, centre, radius)
	local n = 0
	for m in pairs(mobs) do
		if m.Name == name and alive(m) then
			if not centre or (rootOf(m).Position - centre).Magnitude <= radius then n = n + 1 end
		end
	end
	return n
end

-- ===== Teleport =====
local function groundPos(pos, up, down)
	local ex = {EnemiesFolder}
	if char() then ex[#ex + 1] = char() end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ex
	local res = workspace:Raycast(pos + Vector3.new(0, up, 0), Vector3.new(0, -(up + down), 0), params)
	return res and (res.Position + Vector3.new(0, 5, 0)) or (pos + Vector3.new(0, 6, 0))
end

local lastTp, tpBusy = 0, false
local function teleportTo(target)
	-- Serialize movement requests so farm, quest and UI actions cannot overlap.
	local lockDeadline = os.clock() + 4
	while tpBusy and Alive and os.clock() < lockDeadline do task.wait(0.05) end
	if tpBusy or not Alive or typeof(target) ~= "Vector3" then return false end
	tpBusy = true

	local ok, moved = pcall(function()
		local gap = os.clock() - lastTp
		if gap < 0.25 then task.wait(0.25 - gap) end
		lastTp = os.clock()

		local me = hrp()
		if not me then return false end
		if (target - me.Position).Magnitude > 1200 then
			local done = false
			task.spawn(function()
				pcall(function() lp:RequestStreamAroundAsync(target) end)
				done = true
			end)
			local t0 = os.clock()
			while not done and os.clock() - t0 < Config.StreamWait do task.wait(0.05) end
			me = hrp()
			if not me then return false end
		end

		local dest = CFrame.new(target) * me.CFrame.Rotation
		if Config.TeleportMode == "glide" then
			State.TpNoclip = true
			local tween, completedConn, finished = nil, nil, false
			local glideOk, glideErr = pcall(function()
				tween = TweenService:Create(me, TweenInfo.new(Config.GlideTime, Enum.EasingStyle.Linear), {CFrame = dest})
				completedConn = tween.Completed:Connect(function() finished = true end)
				tween:Play()
				local deadline = os.clock() + math.max(2, Config.GlideTime + 1.5)
				while Alive and not finished and os.clock() < deadline do task.wait(0.05) end
			end)
			if tween and not finished then pcall(function() tween:Cancel() end) end
			if completedConn then pcall(function() completedConn:Disconnect() end) end
			State.TpNoclip = false
			if not glideOk then error(glideErr) end
			if not finished then return false end
		else
			local cam = workspace.CurrentCamera
			local delta = dest.Position - me.Position
			local wasAnchored = me.Anchored
			local moveOk, moveErr = pcall(function()
				me.Anchored = true
				me.AssemblyLinearVelocity = Vector3.zero
				me.CFrame = dest
				if cam then cam.CFrame = cam.CFrame + delta end
				task.wait(0.05)
			end)
			pcall(function()
				if me.Parent then
					me.Anchored = wasAnchored
					me.AssemblyLinearVelocity = Vector3.zero
				end
			end)
			if not moveOk then error(moveErr) end
		end

		task.wait(0.12)
		me = hrp()
		return me ~= nil and (me.Position - target).Magnitude <= 80
	end)

	State.TpNoclip = false
	tpBusy = false
	if not ok then
		Run.lastFail = "Lỗi teleport: " .. tostring(moved)
		return false
	end
	return moved == true
end

local function reach(pos)
	if teleportTo(pos) then Run.tpFails = 0 return true end
	local prev = Config.TeleportMode
	Config.TeleportMode = "glide"
	local callOk, moved = pcall(teleportTo, pos)
	Config.TeleportMode = prev
	if callOk and moved then Run.tpFails = 0 return true end
	Run.tpFails = Run.tpFails + 1
	local me = hrp()
	Run.lastFail = string.format("TP thất bại, cách đích %d studs | zone=%s | khoá=%s", me and math.floor((me.Position - pos).Magnitude) or -1,
		tostring(lp:GetAttribute("CurrentZone")), tostring(lp:GetAttribute("ZoneLocked")))
	return false
end

-- Đi bộ theo đường tới NPC; không lấy CFrame teleport làm bằng chứng đã tới gần.
local function walkToQuestNpcImpl(position, standalone)
	local h, me = hum(), hrp()
	if not (h and me and typeof(position) == "Vector3") then return false end
	local function allowed()
		return Alive and (standalone or (State.Farm and State.Quest))
	end
	local destination = groundPos(position, 16, 120)
	local function moveStep(goal, maxWait)
		if not allowed() then return false end
		local current = hrp()
		if not current then return false end
		if (current.Position - goal).Magnitude <= 5 then return true end
		local done, reached = false, false
		local connection = h.MoveToFinished:Connect(function(ok)
			done, reached = true, ok
		end)
		local moveOk = pcall(function() h:MoveTo(goal) end)
		if not moveOk then
			pcall(function() connection:Disconnect() end)
			return false
		end
		local deadline = os.clock() + maxWait
		while allowed() and not done and os.clock() < deadline do
			current = hrp()
			if current and (current.Position - goal).Magnitude <= 5 then
				done, reached = true, true
				break
			end
			task.wait(0.1)
		end
		pcall(function() connection:Disconnect() end)
		current = hrp()
		return reached or (current ~= nil and (current.Position - goal).Magnitude <= 6)
	end
	local pathOk, path = pcall(function()
		local p = PathfindingService:CreatePath({
			AgentRadius = 2, AgentHeight = 5, AgentCanJump = true,
			AgentJumpHeight = 9, AgentMaxSlope = 35,
		})
		p:ComputeAsync(me.Position, destination)
		return p
	end)
	local arrived = false
	if pathOk and path and path.Status == Enum.PathStatus.Success then
		local waypoints = path:GetWaypoints()
		arrived = #waypoints > 0
		for i = 2, #waypoints do
			local waypoint = waypoints[i]
			if waypoint.Action == Enum.PathWaypointAction.Jump then
				pcall(function() h:ChangeState(Enum.HumanoidStateType.Jumping) end)
			end
			local current = hrp()
			local distance = current and (waypoint.Position - current.Position).Magnitude or 0
			local timeout = math.clamp(distance / math.max(h.WalkSpeed, 12) + 4, 5, 12)
			if not moveStep(waypoint.Position, timeout) then arrived = false break end
		end
	else
		arrived = false
	end
	-- Fallback đi thẳng bằng Humanoid:MoveTo nếu path không có hoặc bị chặn giữa đường.
	local current = hrp()
	if not arrived and current then
		local distance = (destination - current.Position).Magnitude
		arrived = moveStep(destination, math.clamp(distance / math.max(h.WalkSpeed, 12) + 6, 8, 30))
	end
	current = hrp()
	return allowed() and current ~= nil and (current.Position - destination).Magnitude <= 10
end

local function walkToQuestNpc(position, standalone)
	if State.QuestWalking then return false end
	State.QuestWalking = true
	local ok, arrived = pcall(walkToQuestNpcImpl, position, standalone)
	State.QuestWalking = false
	if not ok then
		Run.lastFail = "Quest path error: " .. tostring(arrived)
		return false
	end
	return arrived == true
end

-- Đến gần NPC của quest trước, chỉ gửi StartQuest sau khi đã xác nhận đứng đủ gần.
function Q.ensure(name)
	if not (State.Quest and R.QuestRequest and name) then return end
	Q.lastName = name
	local now = os.clock()
	if Q.busy or now < Q.nextTry then return end
	if Q.active then
		if Q.active.mob == name then return end
		Q.last = string.format("đang làm quest %s (%s/%s)", tostring(Q.active.mob or "?"), tostring(Q.active.progress or 0), tostring(Q.active.need or "?"))
		Q.nextTry = now + 3
		return
	end
	if Q.loaded == 0 then
		Q.last = "đang chờ dữ liệu QuestData"
		Q.nextTry = now + 2
		return
	end
	local e = Q.pick(name)
	if not e then
		Q.last = "không có quest cho " .. tostring(name) .. " ở cấp " .. myLevel()
		Q.nextTry = now + 8
		return
	end

	Q.busy, Q.nextTry = true, now + 5
	task.spawn(function()
		local tag = e.key .. "#" .. e.num
		local res, err
		local eventBefore = Q.lastEventAt
		local flowOk, flowErr = pcall(function()
			local npcPos, npcRoot, npcName = resolveQuestNpc(e)
			if not npcPos then
				Q.last = "chưa có vị trí NPC cho " .. tag
				Q.nextTry = os.clock() + 20
				return
			end
			if not (Alive and State.Farm and State.Quest) then
				Q.last = "đã huỷ bước nhận quest"
				return
			end

			local me = hrp()
			local checkPos = (npcRoot and npcRoot.Parent and npcRoot.Position) or npcPos
			local distance = me and (me.Position - checkPos).Magnitude or math.huge
			if distance > 8 then
				Q.last = "đang đến NPC: " .. tostring(npcName)
				Run.status = "Đến NPC nhận quest: " .. tostring(npcName)
				local arrived = walkToQuestNpc(npcPos, false)
				if not arrived then
					Q.last = "không tới được NPC: " .. tostring(npcName)
					Q.nextTry = os.clock() + 12
					return
				end
			end

			task.wait(0.25)
			if not (Alive and State.Farm and State.Quest) then
				Q.last = "đã huỷ bước nhận quest"
				return
			end

			me = hrp()
			checkPos = (npcRoot and npcRoot.Parent and npcRoot.Position) or npcPos
			distance = me and (me.Position - checkPos).Magnitude or math.huge
			if distance > 10 then
				Q.last = string.format("chưa đủ gần NPC %s (%.0f studs)", tostring(npcName), distance)
				Q.nextTry = os.clock() + 12
				return
			end

			local function start()
				local ok, value = pcall(function()
					return R.QuestRequest:InvokeServer("StartQuest", {Number = e.num, Table = e.key})
				end)
				if ok then return value end
				return nil, tostring(value)
			end

			-- Gửi yêu cầu đúng một lần sau khi đã ở cạnh NPC.
			res, err = start()
			-- Unknown responses are not a reason to abandon a valid quest.
			-- Keep the current state and let a later event / cooldown resolve it.
		end)

		if not flowOk then
			Q.last = "lỗi luồng quest: " .. tostring(flowErr)
			Q.nextTry = os.clock() + 15
		elseif res == "Accepted" then
			local confirmed = false
			local deadline = os.clock() + 5
			while Alive and State.Farm and os.clock() < deadline do
				if Q.lastEventAt > eventBefore and Q.active and Q.active.mob == name then
					confirmed = true
					break
				end
				task.wait(0.1)
			end
			if confirmed then
				Q.last = string.format("đã xác nhận: %s %s/%s", name, tostring(Q.active.progress or 0), tostring(Q.active.need or "?"))
				Q.nextTry = os.clock() + 3
			else
				Q.last = "server trả Accepted nhưng chưa có QuestEvent cho " .. tag .. "; chưa xác nhận nhiệm vụ"
				Q.nextTry = os.clock() + 8
			end
		elseif res == "LevelTooLow" then
			Q.last = "cấp chưa đủ cho " .. tag
			Q.nextTry = os.clock() + 30
		elseif res ~= nil then
			Q.last = "StartQuest " .. tag .. " trả về " .. tostring(res)
			Q.nextTry = os.clock() + 12
		elseif Q.last:find("đã huỷ") or Q.last:find("không tới được") or Q.last:find("chưa có vị trí") then
			-- nextTry đã được đặt tại nhánh xử lý tương ứng
		else
			Q.last = "không nhận được phản hồi từ server" .. (err and (" | " .. tostring(err)) or "")
			Q.nextTry = os.clock() + 15
		end
		Q.busy = false
	end)
end

-- ===== Chiến đấu =====
local toolCache
task.spawn(function()
	while Alive do
		toolCache = heldTool()
		task.wait(0.25)
	end
end)
local function equipCombat()
	local h, bp = hum(), lp:FindFirstChildOfClass("Backpack")
	local t = bp and bp:FindFirstChild("Combat")
	if t and h then h:EquipTool(t) end
	return heldTool()
end

-- Nhịp đòn thường lấy từ phản hồi RequestConfig (table có Cooldowns / ComboCooldown / M1Name)
local M1, cfgTool = {name = "CM1", gaps = nil, comboGap = nil, seen = false}, nil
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
						M1.seen = true
					end
				end
			end)
		end
	end
	local re = tool:FindFirstChild("RemoteEvent")
	if re then pcall(function() re:FireServer("RequestConfig") end) end
end

local combo, nextHit = 0, 0
local function attack()
	local now = os.clock()
	if now < nextHit then return end
	local tool = heldTool() or equipCombat()
	if not tool or tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return end
	hookToolConfig(tool)
	local gap = math.max(Config.AttackInterval, Config.DefaultM1Gap)
	if tool.Name == "Combat" then
		local remote = tool:FindFirstChild("RemoteEvent")
		if not remote then return end
		combo = combo % 4 + 1
		remote:FireServer(M1.name, combo)
		if M1.gaps then
			local reported = tonumber(M1.gaps[combo] or M1.gaps[1])
			if reported and reported > 0 then gap = math.max(Config.AttackInterval, reported) end
		end
		if combo == 4 and Config.UseComboGap and M1.comboGap then
			gap = math.max(Config.AttackInterval, gap + math.max(0, tonumber(M1.comboGap) or 0))
		end
	else
		pcall(function() tool:Activate() end)
	end
	Run.fired = Run.fired + 1
	if Run.fired < Run.paceFired then Run.paceFired, Run.paceLanded = Run.fired, Run.landed end
	if State.AutoPace and Run.fired - Run.paceFired >= 20 then
		local attempts = Run.fired - Run.paceFired
		local rate = (Run.landed - Run.paceLanded) / math.max(1, attempts)
		if rate < 0.65 then
			Run.pace = math.min(1.25, math.max(1, Run.pace * 1.04))
		else
			Run.pace = math.max(1, Run.pace * 0.85)
		end
		Run.paceFired, Run.paceLanded = Run.fired, Run.landed
	end
	-- 0.1s is the requested target; the server-reported cooldown remains the hard floor.
	Run.attackGap = math.max(Config.AttackInterval, gap) * math.max(1, Config.SpeedMul) * math.max(1, Run.pace)
	nextHit = now + Run.attackGap
end

-- ===== Né =====
-- (thấy trên màn hình) trong PlayerGui rồi bấm nút đó. Chưa kiểm chứng: dùng nút "Thử né" trong menu để xác nhận.
-- PC không có nút: đặt Config.DodgeKey = "Q" (tên Enum.KeyCode) cho đúng phím né của game.
local GuiService = game:GetService("GuiService")
local okVim, VIM = pcall(function() return game:GetService("VirtualInputManager") end)
if not okVim then VIM = nil end
local Dodge = {btn = nil, label = nil, how = "chưa tìm", last = 0, count = 0, fails = 0, scanning = false, nextScan = 0, method = "chưa bấm lần nào"}
local DODGE_TEXT = {["né"] = true, ["nÉ"] = true, ["dodge"] = true}

local function findDodgeButton()
	local pg = lp:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local fallbackBtn, fallbackLbl, lblOnly
	local n = 0
	for _, d in ipairs(pg:GetDescendants()) do
		n = n + 1
		if n % 400 == 0 then task.wait() end
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			local okT, t = pcall(function() return d.Text end)
			if okT and type(t) == "string" and DODGE_TEXT[string.lower((string.gsub(t, "%s", "")))] then
				local o = d
				while o and o ~= pg and not o:IsA("GuiButton") do o = o.Parent end
				if o and o ~= pg then
					if o.Visible and o.AbsoluteSize.X > 0 then return o, d end
					fallbackBtn, fallbackLbl = fallbackBtn or o, fallbackLbl or d
				else
					lblOnly = lblOnly or d
				end
			end
		end
	end
	return fallbackBtn, fallbackLbl or lblOnly
end

local function ensureDodgeButton()
	if Dodge.btn and Dodge.btn:IsDescendantOf(game) then return true end
	Dodge.btn = nil
	if not Dodge.scanning and os.clock() >= Dodge.nextScan then
		Dodge.scanning = true
		task.spawn(function()
			local ok, b, lbl = pcall(findDodgeButton)
			if ok and b then
				Dodge.btn, Dodge.label = b, lbl
				Dodge.how = "nút " .. b:GetFullName()
			elseif ok and lbl then
				Dodge.how = "thấy chữ Né nhưng không có nút bấm quanh nó: " .. lbl:GetFullName()
			else
				Dodge.how = "không thấy chữ 'Né' trong PlayerGui"
			end
			Dodge.scanning = false
			Dodge.nextScan = os.clock() + 5
		end)
	end
	return false
end

local function pressGuiButton(b)
	-- 1) bắn tín hiệu đang có người nghe (nếu executor có getconnections và firesignal)
	if getconnections and firesignal then
		for _, name in ipairs({"Activated", "MouseButton1Click", "MouseButton1Down"}) do
			local sig = b[name]
			local okc, list = pcall(getconnections, sig)
			if okc and type(list) == "table" and #list > 0 then
				if pcall(firesignal, sig) then
					Dodge.method = "tín hiệu " .. name
					return true
				end
			end
		end
	end
	-- 2) giả lập chạm / bấm đúng giữa nút (nút ContextAction của Roblox không có tín hiệu để bắn)
	if VIM then
		local p, s = b.AbsolutePosition, b.AbsoluteSize
		local sg = b:FindFirstAncestorOfClass("ScreenGui")
		local inset = (sg and not sg.IgnoreGuiInset) and GuiService:GetGuiInset() or Vector2.zero
		local x, y = p.X + s.X / 2 + inset.X, p.Y + s.Y / 2 + inset.Y
		if isMobile then
			local ok = pcall(function()
				VIM:SendTouchEvent(7, 0, x, y)
				task.wait(0.03)
				VIM:SendTouchEvent(7, 2, x, y)
			end)
			if ok then
				Dodge.method = "giả lập chạm"
				return true
			end
		end
		local ok = pcall(function()
			VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
			task.wait(0.03)
			VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
		end)
		if ok then
			Dodge.method = "giả lập chuột"
			return true
		end
	end
	return false
end

local function pressDodgeKey(name)
	local okk, kc = pcall(function() return Enum.KeyCode[name] end)
	if not (VIM and okk and kc) then return false end
	return pcall(function()
		VIM:SendKeyEvent(true, kc, false, game)
		task.wait(0.03)
		VIM:SendKeyEvent(false, kc, false, game)
	end)
end

local function doDodge(force)
	local now = os.clock()
	if not force and now - Dodge.last < Config.DodgeCooldown then return false end
	Dodge.last = now
	local sent = false
	if Dodge.btn and Dodge.btn:IsDescendantOf(game) then
		sent = pressGuiButton(Dodge.btn)
	else
		ensureDodgeButton()
	end
	if not sent and type(Config.DodgeKey) == "string" then
		sent = pressDodgeKey(Config.DodgeKey)
		if sent then Dodge.method = "phím " .. Config.DodgeKey end
	end
	if sent then Dodge.count = Dodge.count + 1 else Dodge.fails = Dodge.fails + 1 end
	return sent
end

task.spawn(function()
	while Alive do
		task.wait(2)
		if State.AutoDodge then ensureDodgeButton() end
	end
end)

-- ===== Gom quái =====
local targetHl = mk("Highlight", {FillColor = C.accent, OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.75, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop})
local function setTargetHighlight(m)
	targetHl.Adornee = (m and State.Highlight) and m or nil
	targetHl.Parent = (m and State.Highlight) and m or nil
end
-- Mỗi quái có một vị trí ổn định quanh tâm tụ.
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
	st.cand, st.moved, st.notOwned, st.far, st.held = 0, 0, 0, 0, 0
	local targetRoot = rootOf(target)
	if not targetRoot then return end
	local point, moved, now = anchor or targetRoot.Position, 0, os.clock()
	local ownerCheck = type(isnetworkowner) == "function" and isnetworkowner or nil
	local function pull(model, root, offset)
		if not (model and model.Parent and root and root.Parent and alive(model)) then return false end
		local destination = point + offset
		if (root.Position - destination).Magnitude <= 4 then
			st.held = st.held + 1
			return true
		end
		-- Chỉ dịch chuyển NPC khi client thực sự có network ownership.
		if not ownerCheck then return false end
		local checkOk, owned = pcall(ownerCheck, root)
		if not checkOk or owned ~= true then return false end
		local moveOk = pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(destination)
		end)
		if not moveOk then return false end
		moved = moved + 1
		return true
	end
	if not pull(target, targetRoot, Vector3.zero) then st.notOwned = st.notOwned + 1 end
	local list = {}
	for model in pairs(mobs) do
		if model ~= target and model.Name == name and alive(model) then
			st.cand = st.cand + 1
			local root = rootOf(model)
			if not root then
				st.notOwned = st.notOwned + 1
			else
				local distance = (root.Position - point).Magnitude
				if distance > Config.BringRadius then
					st.far = st.far + 1
				elseif (bringBad[model] or 0) >= now then
					st.notOwned = st.notOwned + 1
				else
					list[#list + 1] = {m = model, r = root, d = distance}
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for i = 1, math.min(#list, Config.BringMax) do
		local entry = list[i]
		if not pull(entry.m, entry.r, slotOffset(entry.m)) then
			st.notOwned = st.notOwned + 1
		end
	end
	st.moved = moved
	Run.brought = moved
end

local function addDamage(d) Run.dmg[#Run.dmg + 1] = {t = os.clock(), d = d} end
local function currentDps()
	local now, sum, keep = os.clock(), 0, {}
	for _, e in ipairs(Run.dmg) do
		if now - e.t <= 6 then
			keep[#keep + 1] = e
			sum = sum + e.d
		end
	end
	Run.dmg = keep
	return sum / 6
end

-- ===== Auto farm =====
local currentType
local function setStatus(s) Run.status = s end

local function safeWait()
	local h = hum()
	if not h or h.MaxHealth <= 0 or h.Health / h.MaxHealth >= Config.SafeLow then return end
	setStatus("Máu thấp, lên cao chờ hồi")
	local me = hrp()
	local hold = me and (me.CFrame + Vector3.new(0, Config.SafeLift, 0))
	local t0 = os.clock()
	while Alive and State.Farm and h.Health > 0 and h.Health / h.MaxHealth < Config.SafeHigh and os.clock() - t0 < Config.SafeMax do
		me = hrp()
		if me and hold then
			me.AssemblyLinearVelocity = Vector3.zero
			me.CFrame = hold
		end
		task.wait(0.2)
	end
end

-- giữ tên cũ vì file giao diện có thể gọi: nhận quest ngay cho loại quái đang farm (hoặc loại sẽ được chọn)
local function sendQuest()
	if not (State.Quest and R.QuestRequest) then return end
	Q.nextTry = 0
	local name = currentType or pickType()
	if name then Q.ensure(name) end
end

-- Đi tới điểm spawn đã biết của loại quái (kể cả khi quái chưa được stream), rồi đợi quái hiện ra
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
		if Config.Mode == "Level" then markUnreachable(name, 60, "mọi điểm spawn đang trống") end
		return false
	end
	if bd > 80 then
		setStatus("Đi tới khu " .. name)
		if not reach(best.pos + Vector3.new(0, 6, 0)) then
			best.emptyUntil = os.clock() + 20
			if Run.tpFails >= 3 and Config.Mode == "Level" then
				markUnreachable(name, 90, "không tới được (server kéo lại)")
				Run.tpFails = 0
			end
			return false
		end
	end
	local t0 = os.clock()
	while Alive and State.Farm and os.clock() - t0 < 4 do
		if nearestMob(function(m) return m.Name == name end) then return true end
		task.wait(0.2)
	end
	best.emptyUntil = os.clock() + 30
	return false
end

-- Chọn mục tiêu ở cụm quái đông nhất (điểm = số quái cùng loại trong PackRadius, trừ khoảng cách); không có cụm thì gần nhất
local PACK_RADIUS = 45
local function packMob(filter)
	local me = hrp()
	if not me then return end
	local candidates, grid, now = {}, {}, os.clock()
	for model in pairs(mobs) do
		if (blacklist[model] or 0) < now and alive(model) and filter(model) then
			local root = rootOf(model)
			local pos = root and root.Position
			if pos and validPos(pos) then
				local gx, gz = math.floor(pos.X / PACK_RADIUS), math.floor(pos.Z / PACK_RADIUS)
				local column = grid[gx]
				if not column then column = {}; grid[gx] = column end
				local bucket = column[gz]
				if not bucket then bucket = {}; column[gz] = bucket end
				local candidate = {m = model, p = pos, gx = gx, gz = gz}
				candidates[#candidates + 1] = candidate
				bucket[#bucket + 1] = candidate
			end
		end
	end
	local best, bestScore
	for _, candidate in ipairs(candidates) do
		local nearby = 0
		for dx = -1, 1 do
			local column = grid[candidate.gx + dx]
			if column then
				for dz = -1, 1 do
					local bucket = column[candidate.gz + dz]
					if bucket then
						for _, other in ipairs(bucket) do
							if other ~= candidate and (other.p - candidate.p).Magnitude <= PACK_RADIUS then
								nearby = nearby + 1
							end
						end
					end
				end
			end
		end
		local score = nearby * 50 - (candidate.p - me.Position).Magnitude
		if not bestScore or score > bestScore then best, bestScore = candidate.m, score end
	end
	return best
end

local function packCenter(target, name)
	local targetRoot = rootOf(target)
	if not targetRoot then return nil end
	local origin, sum, count = targetRoot.Position, targetRoot.Position, 1
	for model in pairs(mobs) do
		if model ~= target and model.Name == name and alive(model) then
			local root = rootOf(model)
			if root and (root.Position - origin).Magnitude <= PACK_RADIUS then
				sum = sum + root.Position
				count = count + 1
			end
		end
	end
	return sum / count
end

local function chooseTarget()
	if Config.Mode == "Around" then
		local lv = myLevel() + Config.LevelMargin
		local me = hrp()
		local m = nearestMob(function(x)
			local ml = mobLevel(x)
			return not isBoss(x) and (not ml or ml <= lv) and me and (rootOf(x).Position - me.Position).Magnitude <= Config.AroundRadius
		end)
		if m then return m, m.Name end
		return nil, nil, "Không có quái trong bán kính quanh đây"
	end
	local name = pickType()
	if not name then return nil, nil, "Chưa có dữ liệu quái / chưa chọn quái" end
	local m = State.Bring and packMob(function(x) return x.Name == name end) or nearestMob(function(x) return x.Name == name end)
	if m then return m, name end
	return nil, name, "Không thấy " .. name
end

-- Gom thông minh: quái nạp quanh đây ít hơn BringMin thì ghé điểm spawn khác của cùng loại để nạp thêm.
-- GIẢ ĐỊNH CHƯA KIỂM CHỨNG: quái chỉ nạp vào Workspace.Enemies khi mình đứng gần (diag cho thấy chỉ 1-2 con nạp, Unloaded=70).
local lastSweep = 0
local function sweepForMobs(name, mob)
	local k, now = Known[name], os.clock()
	if not k or #k.spots < 2 or now - lastSweep < Config.SweepGap or isBoss(mob) then return false end
	local me, tr = hrp(), rootOf(mob)
	if not me or not tr then return false end
	if countLoaded(name, tr.Position, Config.BringRadius) >= Config.BringMin then return false end
	local best, bd
	for _, s in ipairs(k.spots) do
		local d = (s.pos - me.Position).Magnitude
		if d > 60 and d <= Config.SweepMaxDist and s.emptyUntil < now then
			-- điểm lâu chưa ghé nhất trước, bằng nhau thì lấy điểm gần hơn
			if not best or (s.sweptAt or 0) < (best.sweptAt or 0) or ((s.sweptAt or 0) == (best.sweptAt or 0) and d < bd) then
				best, bd = s, d
			end
		end
	end
	if not best then return false end
	lastSweep, best.sweptAt = now, now
	setStatus("Quét điểm spawn " .. name)
	if not reach(best.pos + Vector3.new(0, 6, 0)) then
		best.emptyUntil = os.clock() + 20
		return false
	end
	local t0 = os.clock()
	while Alive and State.Farm and os.clock() - t0 < 2.5 do
		if countLoaded(name, best.pos, Config.BringRadius) >= 1 then
			Run.sweeps = Run.sweeps + 1
			return true
		end
		task.wait(0.2)
	end
	best.emptyUntil = os.clock() + 30
	return true
end

-- Farm trên đầu mục tiêu; gom chỉ tác động lên NPC khi client có network ownership.
Run.reachLock = 0   -- khoá thử tầm xa hơn tới thời điểm này
local function farmStep()
	local me, h = hrp(), hum()
	if not (me and h) or h.Health <= 0 then task.wait(1) return end
	if State.SafeMode then safeWait() end
	local mob, name, why = chooseTarget()
	if not mob then
		if not (name and travelToType(name)) then
			setStatus(why or "Không có mục tiêu")
			task.wait(0.5)
		end
		return
	end
	if name ~= currentType then currentType = name end
	if State.Quest then
		Q.ensure(name)
		if Q.busy then
			setStatus("Đang đến NPC nhận quest")
			task.wait(0.1)
			return
		end
	end
	if State.Bring and State.Sweep and sweepForMobs(name, mob) then return end   -- đã dịch chuyển: chọn lại mục tiêu ở vòng sau

	local er, eh = rootOf(mob), mob:FindFirstChildOfClass("Humanoid")
	-- Đứng phía trên mục tiêu, lệch ngang nhẹ để giảm va chạm với vùng đánh của quái.
	local look = er.CFrame.LookVector
	local standDir = Vector3.new(-look.X, 0, -look.Z)
	if standDir.Magnitude < 0.1 then
		standDir = Vector3.new(me.Position.X - er.Position.X, 0, me.Position.Z - er.Position.Z)
	end
	standDir = standDir.Magnitude > 0.1 and standDir.Unit or Vector3.new(0, 0, 1)
	local bringAnchor = packCenter(mob, name) or er.Position
	local function place()
		local base = er.Position
		return CFrame.lookAt(base + standDir * Run.reach + Vector3.new(0, Config.FarmHeight, 0), base)
	end
	local function moveToFarmPose(desired)
		local current = hrp()
		if not current then return end
		local distance = (desired.Position - current.Position).Magnitude
		if distance <= 0.15 then
			current.CFrame = desired
			return
		end
		local maxStep = math.clamp(Config.TweenSpeed * 0.02, 2, 8)
		current.CFrame = current.CFrame:Lerp(desired, math.clamp(maxStep / distance, 0, 1))
	end
	local dist = (er.Position - me.Position).Magnitude
	if dist > Config.FarArea then
		setStatus("Dịch chuyển tới " .. name)
		if not reach(er.Position + Vector3.new(0, 6, 0)) then
			blacklist[mob] = os.clock() + 20
			if Run.tpFails >= 3 and Config.Mode == "Level" then
				markUnreachable(name, 90, "không tới được (server kéo lại)")
				Run.tpFails = 0
			end
			return
		end
	elseif dist > Run.reach + 6 then
		if Config.FastHop then
			moveToFarmPose(place())   -- tiếp cận nhanh theo từng bước ngắn, không giật CFrame
		else
			local tw = TweenService:Create(me, TweenInfo.new(dist / Config.TweenSpeed, Enum.EasingStyle.Linear), {CFrame = place()})
			tw:Play()
			local t1 = os.clock()
			while Alive and State.Farm and tw.PlaybackState == Enum.PlaybackState.Playing and os.clock() - t1 < 15 do task.wait() end
			tw:Cancel()
		end
	end

	setTargetHighlight(mob)
	local rev, probing = Run.rev, false   -- Run.rev đổi (bật/tắt/chỉnh trong menu) => thoát vòng đánh, chọn lại ngay
	if Run.reach > Config.FarmDist then Run.reach = Config.FarmDist end
	local t0 = os.clock()
	local lastBring, lastHp, lastHit, lastAdj = 0, eh and eh.Health or 0, t0, t0
	local myHp, lastHurt, resumeAt = h.Health, 0, 0
	while Alive and State.Farm and Run.rev == rev and alive(mob) and os.clock() - t0 < Config.KillTimeout do
		me, h = hrp(), hum()
		if not me or not h or h.Health <= 0 then break end
		local now = os.clock()
		local ratio = h.MaxHealth > 0 and h.Health / h.MaxHealth or 1
		if State.SafeMode and ratio < Config.SafeLow then break end
		er = rootOf(mob)
		if not er then break end

		-- máu mình tụt: ghi nhận; máu thấp mà vừa bị đánh thì né (cooldown do Config.DodgeCooldown)
		if h.Health < myHp - 0.5 then lastHurt = now end
		myHp = h.Health
		if State.AutoDodge and ratio < Config.DodgeHp and (now - lastHurt < 0.8 or ratio < Config.DodgeHp * 0.5) then
			if doDodge() then resumeAt = now + 0.3 end   -- tạm ngừng ghim vị trí để cú né có hiệu lực
		end
		if now >= resumeAt then
			me.AssemblyLinearVelocity = Vector3.zero
			moveToFarmPose(place())
		end

		if State.Bring and now - lastBring > 0.35 then
			lastBring = now
			local centre = packCenter(mob, name)
			if centre and (centre - bringAnchor).Magnitude > 3 then bringAnchor = centre end
			bringMobs(mob, name, bringAnchor)
		end
		if eh then
			if eh.Health < lastHp then
				addDamage(lastHp - eh.Health)
				lastHit = now
				Run.landed = Run.landed + 1
			end
			lastHp = eh.Health
		end
		-- tự canh tầm đánh (leo dốc): thử xa hơn 1 stud, trúng đều thì giữ, trượt thì quay lại mức tốt và khoá 20s
		if State.AutoReach then
			local probe = 1.0 + (M1.comboGap or 0.5)
			local sinceAdj = now - lastAdj
			if probing then
				if lastHit > lastAdj then
					if sinceAdj > 2 then Run.goodReach, probing, lastAdj = Run.reach, false, now end
				elseif sinceAdj > probe + 0.5 then
					Run.reach = math.max(Config.FarmDistMin, Run.goodReach > 0 and Run.goodReach or Run.reach - Config.ReachStep)
					probing, Run.reachLock, lastAdj = false, now + 20, now
				end
			elseif now - math.max(lastHit, lastAdj) > probe and Run.reach > Config.FarmDistMin then
				Run.reach = math.max(Config.FarmDistMin, Run.reach - Config.ReachStep)
				Run.goodReach, lastAdj = 0, now
			elseif lastHit > lastAdj and sinceAdj > 2 and now >= Run.reachLock and Run.reach < Config.FarmDist then
				Run.goodReach = Run.reach
				Run.reach = math.min(Config.FarmDist, Run.reach + 1)
				probing, lastAdj = true, now
			end
		end
		-- máu quái không giảm quá StuckTime giây: coi là quái ảo / không đánh tới, bỏ qua
		if now - lastHit > Config.StuckTime + (State.AutoReach and 3 or 0) then
			blacklist[mob] = now + 30
			break
		end
		setStatus(string.format("Đánh %s Lv%s", name, tostring(mobLevel(mob) or "?")))
		attack()
		task.wait()
	end
	setTargetHighlight(nil)
	if probing and lastHit <= lastAdj and Run.goodReach > 0 then Run.reach = Run.goodReach end
	if not alive(mob) then
		Run.kills = Run.kills + 1
	elseif State.Farm and os.clock() - t0 >= Config.KillTimeout then
		blacklist[mob] = os.clock() + 30
	end
end

task.spawn(function()
	local errorStreak = 0
	while Alive do
		task.wait()
		if State.Farm then
			local ok, err = pcall(farmStep)
			if ok then
				errorStreak = math.max(0, errorStreak - 1)
			else
				errorStreak = math.min(errorStreak + 1, 5)
				local pause = math.min(8, 0.75 * (2 ^ (errorStreak - 1)))
				setStatus("Tạm nghỉ sau lỗi (" .. errorStreak .. "/5): " .. tostring(err))
				task.wait(pause)
			end
		else
			errorStreak = 0
			task.wait(0.2)
		end
	end
end)

-- ===== Farm collision handling / AFK =====
local charParts, charConns = {}, {}
local collisionCache = setmetatable({}, {__mode = "k"})
local function restoreCharacterCollisions()
	for part, original in pairs(collisionCache) do
		if part.Parent then pcall(function() part.CanCollide = original end) end
		collisionCache[part] = nil
	end
end
local function onChar(c)
	restoreCharacterCollisions()
	for _, conn in ipairs(charConns) do pcall(function() conn:Disconnect() end) end
	table.clear(charConns)
	table.clear(charParts)
	Run.rev = Run.rev + 1 -- huỷ vòng farm đang tham chiếu nhân vật cũ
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
	local noclipNow = not State.QuestWalking and (State.Farm or State.TpNoclip)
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
local fpsAvg = 60
bind(RunService.Heartbeat, function(dt)
	if dt > 0 then fpsAvg = fpsAvg * 0.95 + (1 / dt) * 0.05 end
end)
local lastIdleAction = 0
bind(lp.Idled, function()
	if not Alive then return end
	local now = os.clock()
	if now - lastIdleAction < 20 then return end
	lastIdleAction = now
	local ok, err = pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
	if not ok then Run.lastFail = "AFK event unavailable: " .. tostring(err) end
end)

-- ===== Âm thanh chiến đấu =====
local mutedCombatVolumes = setmetatable({}, {__mode = "k"})
local function restoreCombatVolumes()
	for sound, volume in pairs(mutedCombatVolumes) do
		if sound.Parent then pcall(function() sound.Volume = volume end) end
		mutedCombatVolumes[sound] = nil
	end
end
local function scanCombatSounds()
	if not State.QuietCombat then
		restoreCombatVolumes()
		return
	end
	local c = char()
	if not c then return end
	for _, obj in ipairs(c:GetDescendants()) do
		if obj:IsA("Sound") then
			local tool = obj:FindFirstAncestorOfClass("Tool")
			local label = (obj.Name .. " " .. (obj.Parent and obj.Parent.Name or "")):lower()
			local combatNamed = label:find("hit", 1, true) or label:find("swing", 1, true)
				or label:find("punch", 1, true) or label:find("attack", 1, true)
				or label:find("combat", 1, true) or label:find("m1", 1, true)
			if (tool and tool.Parent == c) or combatNamed then
				if mutedCombatVolumes[obj] == nil then mutedCombatVolumes[obj] = obj.Volume end
				if obj.Volume ~= 0 then obj.Volume = 0 end
			end
		end
	end
end
task.spawn(function()
	while Alive do
		pcall(scanCombatSounds)
		task.wait(0.4)
	end
end)

local function hitRate()
	if Run.fired < 1 then return 0 end
	return math.min(100, math.floor(Run.landed / Run.fired * 100 + 0.5))
end


local function __FrostFarmBuildUI()
-- ===== Thành phần UI (phong cách Mid-Slate Winter) =====
local T = {
	snowTop = Color3.fromRGB(227, 236, 245), snowBot = Color3.fromRGB(186, 203, 221), scarf = Color3.fromRGB(207, 95, 107),
	carrot = Color3.fromRGB(222, 130, 58), eye = Color3.fromRGB(36, 48, 64), knobOff = Color3.fromRGB(207, 216, 227),
	knobOn = Color3.fromRGB(244, 247, 250), ddBg = Color3.fromRGB(34, 43, 56), pill = Color3.fromRGB(22, 33, 50),
}
local FONT, FONT_MED, FONT_BOLD = Enum.Font.Gotham, Enum.Font.GothamMedium, Enum.Font.GothamBold
local WHITE = Color3.new(1, 1, 1)
local function stroke(o, transparency, thickness, color)
	return mk("UIStroke", {Color = color or WHITE, Transparency = transparency or 0.91, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
local function tw(obj, t, props, style, dir)
	local x = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function pulse(obj, base)
	tw(obj, 0.07, {BackgroundColor3 = C.hover})
	task.delay(0.09, function()
		if obj.Parent then tw(obj, 0.2, {BackgroundColor3 = base}) end
	end)
end

-- Mũi tên "v" vẽ bằng 2 thanh (font Gotham không có ký tự ▾). pos là tâm mũi tên
local function chevron(parent, pos, color, z)
	local root = mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, ZIndex = z}, parent)
	local bars = {}
	for _, d in ipairs({{3.5, 45}, {8.5, -45}}) do
		bars[#bars + 1] = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(d[1], 5.5), Size = UDim2.fromOffset(7, 2), Rotation = d[2], BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z}, root), 1)
	end
	return {root = root, tint = function(col, anim)
		for _, b in ipairs(bars) do
			if anim then tw(b, 0.18, {BackgroundColor3 = col}) else b.BackgroundColor3 = col end
		end
	end}
end

-- scaleObj: UIScale của đối tượng kéo, chia độ dời cho khớp ngón tay khi menu được thu nhỏ
local function draggable(handle, target, onClick, scaleObj)
	local dragging, moved, startIn, startPos = false, false, nil, nil
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startIn, startPos = true, false, i.Position, target.Position
			local c
			c = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					dragging = false
					c:Disconnect()
					if not moved and onClick then onClick() end
				end
			end)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startIn
			if d.Magnitude > 5 then moved = true end
			if moved then
				local s = (scaleObj and scaleObj.Scale > 0) and scaleObj.Scale or 1
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X / s, startPos.Y.Scale, startPos.Y.Offset + d.Y / s)
			end
		end
	end)
end

local W, H
local function fitSize()
	local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
	local scale = math.clamp(Config.UIScale, 0.6, 1.2)
	local width = math.min(600, math.max(280, math.floor((vp.X - 16) / scale)))
	local height = math.min(500, math.max(230, math.floor((vp.Y - 88) / scale)))
	return width, height
end
W, H = fitSize()
local RAIL = math.clamp(math.floor(W * 0.23), 104, 132)
local winOpen = true

local win = mk("Frame", {BackgroundColor3 = C.bg, Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 30}, gui)
round(win, 18)
stroke(win, 0.58, 1.25, Color3.fromRGB(116, 169, 214))
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(39, 61, 88)),
	ColorSequenceKeypoint.new(0.48, Color3.fromRGB(24, 39, 60)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 23, 39)),
}), Rotation = 132}, win)
local winScale = mk("UIScale", {Scale = Config.UIScale}, win)

-- Ray trái + thanh trượt chỉ tab đang chọn
local rail = mk("Frame", {BackgroundColor3 = C.side, Size = UDim2.new(0, RAIL, 1, 0), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 32}, win)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 40, 60)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(13, 21, 35)),
}), Rotation = 90}, rail)
mk("Frame", {Position = UDim2.new(1, -1, 0, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 0.91, BorderSizePixel = 0, ZIndex = 33}, rail)
local railInd = round(mk("Frame", {Position = UDim2.fromOffset(7, 56), Size = UDim2.new(1, -14, 0, 40), BackgroundColor3 = C.card2, BorderSizePixel = 0, ZIndex = 33}, rail), 11)
stroke(railInd, 0.76, 1, C.accent)
local topBar = mk("Frame", {Position = UDim2.fromOffset(RAIL, 0), Size = UDim2.new(1, -RAIL, 0, 48), BackgroundColor3 = Color3.fromRGB(35, 55, 79), BackgroundTransparency = 0.08, Active = true, ZIndex = 34}, win)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 61, 87)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 34, 53)),
}), Rotation = 0}, topBar)
mk("Frame", {Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.91, BorderSizePixel = 0, ZIndex = 34}, topBar)
local paneTitle = mk("TextLabel", {Position = UDim2.fromOffset(15, 0), Size = UDim2.new(0.6, 0, 1, 0), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "Farm", TextColor3 = C.text, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 35}, topBar)
do
local clockLbl = mk("TextLabel", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 0), Size = UDim2.fromOffset(60, 48), BackgroundTransparency = 1, Font = FONT_MED, Text = os.date("%H:%M"), TextColor3 = C.sub, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 35}, topBar)
task.spawn(function()
	while Alive do
		clockLbl.Text = os.date("%H:%M")
		task.wait(15)
	end
end)
end
draggable(topBar, win, nil, winScale)
local content = mk("Frame", {Position = UDim2.fromOffset(RAIL, 48), Size = UDim2.new(1, -RAIL, 1, -48), BackgroundTransparency = 1, ZIndex = 32}, win)

-- Pill giữa trên cùng: huy hiệu núi tuyết, trạng thái FARM/OFF, mũi tên; kéo được, chạm để mở/thu
local pill = mk("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 18), Size = UDim2.fromOffset(176, 44), BackgroundColor3 = T.pill, BorderSizePixel = 0, Active = true, ZIndex = 60}, gui)
round(pill, 22)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(35, 55, 78)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(17, 27, 43)),
}), Rotation = 0}, pill)
local pillStroke = stroke(pill, 0.45, 1, C.good)
local pillScale = mk("UIScale", {Scale = 1}, pill)
do
local ava = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 6, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Color3.fromRGB(31, 49, 70), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 61}, pill)
round(ava, 16)
stroke(ava, 0.18, 1.2, C.accent)
mk("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(65, 99, 132)), ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 31, 49))}), Rotation = 135}, ava)
local avatarImage = mk("ImageLabel", {
	Name = "ProfileAvatar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.88, 0.88), BackgroundTransparency = 1, BorderSizePixel = 0,
	Image = "", ScaleType = Enum.ScaleType.Crop, ZIndex = 63,
}, ava)
round(avatarImage, 14)
task.spawn(function()
	local ok, image = pcall(function()
		return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	end)
	if ok and avatarImage.Parent then avatarImage.Image = image end
end)
end
local avaDot = round(mk("Frame", {Position = UDim2.fromOffset(30, 28), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 65}, pill), 5)
stroke(avaDot, 0, 2, T.pill)
mk("TextLabel", {Position = UDim2.fromOffset(47, 1), Size = UDim2.fromOffset(68, 18), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "FROST FARM", TextColor3 = C.text, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, ZIndex = 62}, pill)
local pillSub = mk("TextLabel", {Position = UDim2.fromOffset(47, 19), Size = UDim2.fromOffset(68, 12), BackgroundTransparency = 1, Font = FONT_MED, Text = "@" .. lp.Name, TextColor3 = C.sub, TextSize = 7, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 62}, pill)
mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 118, 0.5, 0), Size = UDim2.fromOffset(1, 12), BackgroundColor3 = WHITE, BackgroundTransparency = 0.84, BorderSizePixel = 0, ZIndex = 62}, pill)
local pillStat = mk("TextLabel", {Position = UDim2.fromOffset(124, 0), Size = UDim2.fromOffset(34, 44), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "OFF", TextColor3 = C.sub, TextSize = 9, ZIndex = 62}, pill)
local pillChev = chevron(pill, UDim2.new(0, 163, 0.5, 0), C.accent, 62)
pillChev.root.Rotation = 180
-- thanh máu mảnh ở đáy pill
local hpFill
do
local hpTrack = round(mk("Frame", {Position = UDim2.fromOffset(47, 38), Size = UDim2.fromOffset(66, 2), BackgroundColor3 = C.off, BorderSizePixel = 0, ZIndex = 62}, pill), 1)
hpFill = round(mk("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 63}, hpTrack), 1)
end
pill.MouseEnter:Connect(function() tw(pillScale, 0.15, {Scale = 1.04}, Enum.EasingStyle.Back) end)
pill.MouseLeave:Connect(function() tw(pillScale, 0.15, {Scale = 1}) end)

local function showWin(v)
	if v == winOpen then return end
	winOpen = v
	tw(pillChev.root, 0.22, {Rotation = v and 180 or 0})
		pillChev.tint(v and C.accent or C.sub, true)
	local base = Config.UIScale
	if v then
		win.Visible = true
		winScale.Scale = base * 0.88
		tw(winScale, 0.24, {Scale = base}, Enum.EasingStyle.Back)
	else
		local t = tw(winScale, 0.16, {Scale = base * 0.86}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			if not winOpen then win.Visible = false end
		end)
	end
end
local function toggleWin() showWin(not winOpen) end
local function refreshWindowLayout()
	W, H = fitSize()
	winScale.Scale = Config.UIScale
	win.Size = UDim2.fromOffset(W, H)
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(800, 450)
	local pxW, pxH = W * winScale.Scale, H * winScale.Scale
	local current = win.AbsolutePosition
	local centerX = current.X + win.AbsoluteSize.X * 0.5
	local topY = current.Y
	local minCenterX = math.min(pxW * 0.5 + 8, vp.X * 0.5)
	local maxCenterX = math.max(minCenterX, vp.X - pxW * 0.5 - 8)
	centerX = math.clamp(centerX, minCenterX, maxCenterX)
	topY = math.clamp(topY, 62, math.max(62, vp.Y - pxH - 8))
	win.Position = UDim2.fromOffset(centerX, topY)
end
local function applyUIScale() refreshWindowLayout() end

local viewportConn
local function watchViewport()
	if viewportConn then pcall(function() viewportConn:Disconnect() end) end
	local cam = workspace.CurrentCamera
	if cam then
		viewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.defer(refreshWindowLayout)
		end)
		conns[#conns + 1] = viewportConn
	end
end
watchViewport()
bind(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	watchViewport()
	task.defer(refreshWindowLayout)
end)
draggable(pill, pill, toggleWin, pillScale)
bind(UIS.InputBegan, function(i, gp)
	if not gp and i.KeyCode == Enum.KeyCode.RightShift then toggleWin() end
end)

-- Tab: icon vẽ bằng frame (font Gotham không có ❄ ⚡ ⌖ ⚙)
local tabs, tabOrder = {}, 0
local function drawIcon(kind, parent)
	local root = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 11, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ZIndex = 37}, parent)
	local parts, strokes = {}, {}
	local function bar(w, h, rot, x, y, r)
		local f = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, root), r or math.min(w, h) / 2)
		parts[#parts + 1] = f
		return f
	end
	if kind == "Farm" then
		for _, r in ipairs({0, 60, 120}) do bar(17, 2, r, 9, 9) end
	end
	return function(col)
		for _, f in ipairs(parts) do tw(f, 0.15, {BackgroundColor3 = col}) end
		for _, st in ipairs(strokes) do st.Color = col end
	end
end
local function selectTab(name)
	for n, t in pairs(tabs) do
		local on = n == name
		t.lbl.TextColor3 = on and C.text or C.sub
		t.tint(on and C.accent or C.sub)
		t.page.frame.Visible = on
		if on then
			paneTitle.Text = n
			tw(railInd, 0.22, {Position = UDim2.fromOffset(7, 56 + (t.idx - 1) * 43)}, Enum.EasingStyle.Quint)
			t.page.frame.CanvasPosition = Vector2.new(0, 0)
			t.page.frame.Position = UDim2.fromOffset(18, 0)   -- trượt vào từ phải
			tw(t.page.frame, 0.24, {Position = UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quint)
		end
	end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable, Active = true, ClipsDescendants = true, ScrollBarThickness = 3, ScrollBarImageColor3 = Color3.fromRGB(154, 194, 226), ScrollBarImageTransparency = 0.58, Visible = false, ZIndex = 32}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingTop = UDim.new(0, 16), PaddingBottom = UDim.new(0, 28), PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 18)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local idx = tabOrder
	local btn = mk("TextButton", {Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.fromOffset(7, 56 + (idx - 1) * 43), Size = UDim2.new(1, -14, 0, 40), ZIndex = 36}, rail)
	local lbl = mk("TextLabel", {Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -36, 1, 0), BackgroundTransparency = 1, Text = name, Font = FONT_BOLD, TextSize = 11.5, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, btn)
	local tint = drawIcon(name, btn)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	tabs[name] = {page = p, lbl = lbl, tint = tint, idx = idx}
	return p
end
do
-- Khối thương hiệu trên đầu ray
mk("TextLabel", {Position = UDim2.fromOffset(13, 9), Size = UDim2.new(1, -16, 0, 20), BackgroundTransparency = 1, Text = "Frost Farm", Font = FONT_BOLD, TextSize = 14, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
mk("TextLabel", {Position = UDim2.fromOffset(13, 28), Size = UDim2.new(1, -16, 0, 14), BackgroundTransparency = 1, Text = "Remastered", Font = FONT_MED, TextSize = 10.5, TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
-- Nút đóng "x" vẽ bằng 2 thanh, nằm ở góc phải thanh trên
local closeBtn = round(mk("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = C.red, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 36}, topBar), 16)
local xs = {}
for _, r in ipairs({45, -45}) do
	xs[#xs + 1] = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 2), Rotation = r, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, closeBtn), 1)
end
closeBtn.MouseEnter:Connect(function()
	tw(closeBtn, 0.12, {BackgroundTransparency = 0.78})
	for _, x in ipairs(xs) do tw(x, 0.12, {BackgroundColor3 = C.red}) end
end)
closeBtn.MouseLeave:Connect(function()
	tw(closeBtn, 0.15, {BackgroundTransparency = 1})
	for _, x in ipairs(xs) do tw(x, 0.15, {BackgroundColor3 = C.sub}) end
end)
closeBtn.MouseButton1Click:Connect(function() showWin(false) end)
end

-- ===== Tuyết vật lý (bản mẫu của bạn): chỉ nằm ở thanh trái, dưới chữ; nhặt tuyết ở đáy để lăn người tuyết =====
local function buildSnowLayer()
	local snowLayer = mk("Frame", {
		Name = "SnowfallLayer",
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = false,
		ZIndex = 35,
	}, win)
	local flakes, elapsed = {}, 0
	for i = 1, 32 do
		local size = 2 + math.random() * 2
		local dot = mk("Frame", {
			Name = "Snowflake" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(math.random(), math.random()),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Color3.fromRGB(239, 247, 255),
			BackgroundTransparency = 0.28 + math.random() * 0.38,
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 35,
		}, snowLayer)
		round(dot, 3)
		flakes[i] = {
			ui = dot,
			x = math.random(),
			y = math.random(),
			speed = 0.10 + math.random() * 0.12,
			drift = 0.015 + math.random() * 0.025,
			phase = math.random() * math.pi * 2,
			frequency = 0.7 + math.random() * 1.1,
		}
	end
	bind(RunService.RenderStepped, function(rawDt)
		if not State.Snow or not winOpen or not win.Visible then return end
		local dt = math.min(0.05, rawDt)
		elapsed = elapsed + dt
		for _, flake in ipairs(flakes) do
			flake.y = flake.y + flake.speed * dt
			flake.x = flake.x + math.sin(elapsed * flake.frequency + flake.phase) * flake.drift * dt
			if flake.y > 1.04 then
				flake.y = -0.04
				flake.x = math.random()
			end
			if flake.x < -0.03 then flake.x = 1.03 elseif flake.x > 1.03 then flake.x = -0.03 end
			flake.ui.Position = UDim2.fromScale(flake.x, flake.y)
		end
	end)
end
buildSnowLayer()

-- ===== Thành phần: thẻ tile, công tắc, thanh trượt, danh sách =====
local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(f, 13)
	mk("UIGradient", {Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 56, 78)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(25, 38, 57)),
	}), Rotation = 90}, f)
	stroke(f, 0.78, 1, Color3.fromRGB(112, 166, 204))
	f.MouseEnter:Connect(function() tw(f, 0.12, {BackgroundColor3 = C.card2}) end)
	f.MouseLeave:Connect(function() tw(f, 0.16, {BackgroundColor3 = C.card}) end)
	return f
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or FONT_MED, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w, ZIndex = 34}, parent)
end
local function section(p, text)
	local head = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 25), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = FONT_BOLD, TextSize = 11, TextColor3 = C.accent, TextTransparency = 0.08, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Size = UDim2.new(1, -8, 1, 0), ZIndex = 34}, head)
	mk("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.accent, BackgroundTransparency = 0.76, BorderSizePixel = 0, ZIndex = 33}, head)
end
-- Hộp chữ tự giãn theo nội dung (h là chiều cao tối thiểu)
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), Font = FONT, TextSize = 13, LineHeight = 1.15, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 33}, p.frame)
	round(l, 13)
	stroke(l, 0.84, 1, Color3.fromRGB(105, 139, 174))
	mk("UIPadding", {PaddingLeft = UDim.new(0, 14), PaddingTop = UDim.new(0, 11), PaddingRight = UDim.new(0, 14), PaddingBottom = UDim.new(0, 11)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 58 or 46)
	label(row, text, 14, C.text, 14, hint and 7 or 0, UDim2.new(1, -78, 0, hint and 21 or 46))
	if hint then label(row, hint, 11, C.sub, 14, 32, UDim2.new(1, -78, 0, 16), FONT) end
	local sw = round(mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(48, 26), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 35}, row), 13)
	local knob = round(mk("Frame", {BackgroundColor3 = T.knobOff, Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 36}, sw), 10)
	local function refresh(anim)
		local on = get()
		local pos, col, kc = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3), on and C.good or C.off, on and T.knobOn or T.knobOff
		if anim then
			tw(knob, 0.18, {Position = pos, BackgroundColor3 = kc}, Enum.EasingStyle.Back)
			tw(sw, 0.16, {BackgroundColor3 = col})
		else
			knob.Position, knob.BackgroundColor3, sw.BackgroundColor3 = pos, kc, col
		end
	end
	sw.MouseButton1Click:Connect(function()
		set(not get())
		Run.rev = Run.rev + 1   -- áp dụng ngay vào vòng farm đang chạy
		refresh(true)
	end)
	refresh(false)
	return {refresh = refresh}
end

local function button(p, text, fn)
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = C.card2, TextColor3 = C.text, Font = FONT_BOLD, TextSize = 13, Size = UDim2.new(1, 0, 0, 44), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 34}, p.frame)
	round(b, 12)
	stroke(b, 0.80, 1, Color3.fromRGB(112, 151, 188))
	b.MouseEnter:Connect(function() tw(b, 0.1, {BackgroundColor3 = C.hover}) end)
	b.MouseLeave:Connect(function() tw(b, 0.15, {BackgroundColor3 = C.card2}) end)
	b.MouseButton1Click:Connect(function()
		pulse(b, C.card2)
		fn(b)
	end)
	return b
end

-- fmt: chuỗi string.format hoặc hàm nhận giá trị trả về chữ hiển thị
local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = card(p, 64)
	label(row, text, 14, C.text, 14, 7, UDim2.new(0.64, -4, 0, 20))
	local val = label(row, "", 13, C.accent, 0, 7, UDim2.new(0.36, -14, 0, 20), FONT_BOLD, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.64, 0, 0, 7)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -32, 0, 5), Position = UDim2.new(0, 16, 0, 48), BorderSizePixel = 0, ZIndex = 34}, row), 3)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 35}, track), 2)
	local knob = round(mk("Frame", {BackgroundColor3 = Color3.fromRGB(238, 243, 248), Size = UDim2.fromOffset(17, 17), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BorderSizePixel = 0, ZIndex = 36}, track), 9)
	stroke(knob, 0, 2, C.accent)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Position = UDim2.new(0, 0, 0, -17), ZIndex = 37}, track)
	local function render()
		local v = get()
		local a = math.clamp((v - min) / (max - min), 0, 1)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		val.Text = type(fmt) == "function" and fmt(v) or string.format(fmt, v)
	end
	local dragging = false
	local function apply(x)
		local a = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		set(math.clamp(math.floor((min + a * (max - min)) / step + 0.5) * step, min, max))
		render()
	end
	hit.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			p.frame.ScrollingEnabled = false
			apply(i.Position.X)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then apply(i.Position.X) end
	end)
	bind(UIS.InputEnded, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			p.frame.ScrollingEnabled = true
			Run.rev = Run.rev + 1   -- thả tay: áp dụng ngay vào farm đang chạy
		end
	end)
	render()
end
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

-- Danh sách chọn: chỉ tạo mục khi mở, đóng thì huỷ
local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = round(mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, 46), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), ClipsDescendants = true, ZIndex = 34}, p.frame), 12)
	stroke(holder, 0.91, 1)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 1, ZIndex = 35}, holder)
	head.MouseEnter:Connect(function() holder.BackgroundColor3 = C.card2 end)
	head.MouseLeave:Connect(function() holder.BackgroundColor3 = C.card end)
	label(head, text, 14, C.text, 12, 0, UDim2.new(0.42, 0, 1, 0)).ZIndex = 36
	local cur = label(head, "", 13, C.accent, 0, 0, UDim2.new(0.58, -34, 1, 0), FONT_MED, Enum.TextXAlignment.Right)
	cur.Position = UDim2.new(0.42, 0, 0, 0)
	cur.ZIndex = 36
	local chev = chevron(head, UDim2.new(1, -20, 0.5, 0), C.sub, 36)
	local list = mk("ScrollingFrame", {Visible = false, Size = UDim2.new(1, 0, 0, 156), LayoutOrder = 2, BackgroundColor3 = T.ddBg, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Active = true, ScrollBarThickness = 3, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.72, ZIndex = 35}, holder)
	mk("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder}, list)
	mk("UIPadding", {PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4)}, list)
	local function updateCur() cur.Text = tostring(getCurrent() or "-") end
	local function close()
		list.Visible = false
		tw(chev.root, 0.16, {Rotation = 0})
			chev.tint(C.sub, true)
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
	end
	head.MouseButton1Click:Connect(function()
		if list.Visible then close() return end
		list.Visible = true
		tw(chev.root, 0.16, {Rotation = 180})
			chev.tint(C.accent, true)
		for idx, opt in ipairs(getOptions()) do
			local sel = opt.value == getCurrent()
			local b = round(mk("TextButton", {Text = "  " .. opt.label, Font = sel and FONT_BOLD or FONT_MED, TextSize = 13, TextColor3 = sel and C.accent or C.sub, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.accent, BackgroundTransparency = sel and 0.84 or 1, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = idx, ZIndex = 36}, list), 7)
			b.MouseEnter:Connect(function()
				if not sel then b.BackgroundColor3, b.BackgroundTransparency, b.TextColor3 = C.card2, 0, C.text end
			end)
			b.MouseLeave:Connect(function()
				if not sel then b.BackgroundTransparency, b.TextColor3 = 1, C.sub end
			end)
			b.MouseButton1Click:Connect(function()
				onPick(opt.value)
				Run.rev = Run.rev + 1
				updateCur()
				close()
			end)
		end
	end)
	updateCur()
end

local function makeList(p)
	local holder = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	mk("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local order, api = 0, {}
	function api.clear()
		for _, c in ipairs(holder:GetChildren()) do
			if not c:IsA("UIListLayout") then c:Destroy() end
		end
		order = 0
	end
	function api.head(t)
		order = order + 1
		mk("TextLabel", {BackgroundTransparency = 1, Text = t, Font = FONT_BOLD, TextSize = 12, TextColor3 = C.accent, TextTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, ZIndex = 33}, holder)
	end
	function api.item(text, fn)
		order = order + 1
		local b = mk("TextButton", {Text = text, Font = FONT_MED, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = C.card, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = order, ZIndex = 34}, holder)
		round(b, 10)
		stroke(b, 0.91, 1)
		mk("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, b)
		b.MouseEnter:Connect(function() b.BackgroundColor3 = C.card2 end)
		b.MouseLeave:Connect(function() b.BackgroundColor3 = C.card end)
		b.MouseButton1Click:Connect(function()
			pulse(b, C.card)
			fn()
		end)
	end
	return api
end

-- ===== Tab Farm =====
local pFarm = newPage("Farm")
local farmInfo = infoBox(pFarm, 88)
toggle(pFarm, "Auto Farm", function() return State.Farm end, function(v)
	State.Farm = v
	if v then currentType = nil else setStatus("Tắt") end
end, "Tự chọn quái theo level, tự qua đảo khi đủ cấp")
dropdown(pFarm, "Chế độ", function()
	return {{label = "Auto theo level", value = "Level"}, {label = "Quanh đây", value = "Around"}, {label = "Quái chọn tay", value = "Manual"}, {label = "Boss", value = "Boss"}}
end, function() return Config.Mode end, function(v) Config.Mode = v end)
dropdown(pFarm, "Chọn quái", function()
	local arr = {}
	for name, k in pairs(Known) do
		if not k.boss then arr[#arr + 1] = {label = string.format("%s (Lv %s)", name, tostring(k.level or "?")), value = name, lv = k.level or 0} end
	end
	table.sort(arr, function(a, b) return a.lv < b.lv end)
	return arr
end, function() return Config.TargetName end, function(v) Config.TargetName, Config.Mode = v, "Manual" end)
dropdown(pFarm, "Chọn boss", function()
	local arr = {}
	for name, k in pairs(Known) do
		if k.boss then arr[#arr + 1] = {label = name, value = name} end
	end
	table.sort(arr, function(a, b) return a.label < b.label end)
	return arr
end, function() return Config.BossName end, function(v) Config.BossName, Config.Mode = v, "Boss" end)

section(pFarm, "CHIẾN ĐẤU")
slider(pFarm, "Lệch ngang trên đầu quái", 3, 9, 0.5, function() return Config.FarmDist end, function(v)
	Config.FarmDist = v
	Run.reach = v
end, "%.1f studs")
slider(pFarm, "Độ cao trên quái", 6, 16, 0.5, function() return Config.FarmHeight end, function(v) Config.FarmHeight = v end, "%.1f studs")
toggle(pFarm, "Tự dò tầm đánh", function() return State.AutoReach end, function(v)
	State.AutoReach = v
	Run.reach = Config.FarmDist
end, "Thử đứng xa hơn, trượt thì lùi lại")
toggle(pFarm, "Tự chỉnh nhịp đánh", function() return State.AutoPace end, function(v)
	State.AutoPace = v
	Run.pace = 1
end, "Trúng ít thì chậm lại, trúng đều thì nhanh lên")
slider(pFarm, "Khoảng cách đòn mục tiêu", 0.1, 0.5, 0.02, function() return Config.AttackInterval end, function(v) Config.AttackInterval = math.clamp(v, 0.1, 0.5) end, "%.2fs")
toggle(pFarm, "Giảm tiếng đòn đánh", function() return State.QuietCombat end, function(v) State.QuietCombat = v end, "Chỉ giảm âm thanh vũ khí/đòn đánh của nhân vật")

section(pFarm, "GOM QUÁI")
toggle(pFarm, "Gom quái", function() return State.Bring end, function(v)
	State.Bring = v
	if v and not isnetworkowner then toast("Không có API quyền mạng: dùng chọn tâm cụm, không kéo NPC") end
end, "Kéo mục tiêu có quyền; chọn tâm cụm để dụ các quái khác")
toggle(pFarm, "Quét điểm spawn", function() return State.Sweep end, function(v) State.Sweep = v end, "Ghé điểm spawn khác khi thiếu quái")
slider(pFarm, "Bán kính gom", 50, 500, 10, function() return Config.BringRadius end, function(v) Config.BringRadius = v end, "%d studs")

section(pFarm, "AN TOÀN")
toggle(pFarm, "Né khi máu thấp", function() return State.AutoDodge end, function(v) State.AutoDodge = v end)
slider(pFarm, "Né khi máu dưới", 0.20, 0.90, 0.05, function() return Config.DodgeHp end, function(v) Config.DodgeHp = v end, pct)
toggle(pFarm, "Lùi lên cao khi máu thấp", function() return State.SafeMode end, function(v) State.SafeMode = v end)
slider(pFarm, "Lùi khi máu dưới", 0.10, 0.60, 0.05, function() return Config.SafeLow end, function(v) Config.SafeLow = v end, pct)

section(pFarm, "NHIỆM VỤ VÀ PHẠM VI")
toggle(pFarm, "Auto Quest", function() return State.Quest end, function(v) State.Quest = v end, "Đi theo đường tới NPC, chỉ báo nhận khi có QuestEvent xác nhận")
slider(pFarm, "Bán kính Quanh đây", 50, 800, 10, function() return Config.AroundRadius end, function(v) Config.AroundRadius = v end)
slider(pFarm, "Đánh quái cao hơn level", 0, 60, 1, function() return Config.LevelMargin end, function(v) Config.LevelMargin = v end)

section(pFarm, "CHẨN ĐOÁN KHI KẸT")
section(pFarm, "CẤU HÌNH")
button(pFarm, "Lưu cấu hình Auto Farm", function()
	toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không hỗ trợ writefile")
end)

-- ===== Cập nhật nhãn (0.3 giây, chỉ phần đang hiển thị) =====
task.spawn(function()
	while Alive do
		task.wait(0.3)
		if Run.pendingToast then
			toast(Run.pendingToast)
			Run.pendingToast = nil
		end
		local h = hum()
		local on = State.Farm
		pillStat.Text = on and "FARM" or "OFF"
		pillSub.Text = string.format("@%s  |  Lv %d", lp.Name, myLevel())
		pillStat.TextColor3 = on and C.good or C.sub
		avaDot.BackgroundColor3 = on and C.good or Color3.fromRGB(111, 127, 148)
		pillStroke.Color = on and C.good or WHITE
		pillStroke.Transparency = on and 0.45 or 0.84
		local ratio = (h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0
		TweenService:Create(hpFill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = ratio < Config.SafeLow and C.red or C.good}):Play()
		if win.Visible then
			local gomText = State.Bring and string.format("Gom: %d/%d  |  không có quyền %d  |  ngoài tầm %d", Run.bring.moved + Run.bring.held, Run.bring.cand, Run.bring.notOwned, Run.bring.far) or "Gom: tắt"
				farmInfo.Text = string.format("%s\nQuest: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐứng %.1f/%.1f studs  |  Trúng %d%%  |  Nhịp %.2fs\n%s", Run.status, Q.last, myLevel(), Run.kills,
					math.floor(currentDps()), math.floor(fpsAvg), Run.reach, Config.FarmDist, hitRate(), Run.attackGap or Config.AttackInterval, gomText)
				if Run.fired > 200 then Run.fired, Run.landed = Run.fired / 2, Run.landed / 2 end   -- tỉ lệ trúng chỉ tính theo đoạn gần đây

		end
	end
end)

-- ===== Gỡ =====
env.FrostFarmUnload = function()
	Alive = false
	State.Farm = false
	State.QuietCombat = false
	pcall(scanCombatSounds)
	pcall(restoreCharacterCollisions)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
	table.clear(charConns)
	pcall(function() targetHl:Destroy() end)
	pcall(function() gui:Destroy() end)
	env.FrostFarmUnload = nil
end

selectTab("Farm")
showWin(true)
toast("Auto Farm đã sẵn sàng!")

end

return __FrostFarmBuildUI()