--[[
  Frost Farm | Project Remastered (PlaceId 75616037906915)
  Dữ liệu từ pr_dump.txt, pr_dump2.txt, pr_dump3.txt và dump_1798330795_live.txt. CHƯA CHẠY THỬ trong game (chỉ mới kiểm cú pháp và chạy thử logic trong môi trường giả).
  Bản này: đứng xa quái + tự canh tầm đánh, tự né khi máu thấp (tìm nút "Né" trên màn hình), gom quái có số liệu + quét điểm spawn, menu mới.
  Quest: tự nhận đúng quest theo quái đang farm (đọc bảng QuestData của game, gửi StartQuest {Number, Table} đúng như dump), tự nhận lại khi QuestEvent báo Complete.
  RightShift hoặc bấm vào viên thuốc có avatar để mở/thu menu. Chạy lại sẽ tự gỡ bản cũ.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local lp = Players.LocalPlayer

if game.PlaceId ~= 75616037906915 then
	warn("[FrostFarm] PlaceId khác dump (75616037906915), dừng.")
	return
end

local env = (getgenv and getgenv()) or _G
if env.PRHubUnload then pcall(env.PRHubUnload) end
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
local MapFolder = workspace:FindFirstChild("Map")
local R = {
	SkillState = Remotes:FindFirstChild("SkillState"),
	CommF_ = Remotes:FindFirstChild("CommF_"),
	AddStat = Remotes:FindFirstChild("RequestAddStat"),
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
	SkillHold = 0.05, SkillUpdates = 11, SkillInterval = 0.045, SkillCooldown = 8,          -- theo remote spy lần 3
	TeleportMode = "instant", GlideTime = 1, StreamWait = 1, ZoneRadius = 700,
	WalkSpeed = 40, EspRange = 1500, EspMax = 40, StatChoice = "Melee", FpsCap = 0,
	Mode = "Level", TargetName = nil, BossName = nil,
}
local State = {
	Farm = false, Quest = true, QuestWalking = false, SafeMode = false, Noclip = false, ESP = false, Speed = false, InfJump = false,
	AutoStat = false, Bring = true, Highlight = true, HideFx = true, LowGfx = false, NoRender = false, TpNoclip = false,
	AutoDodge = false, AutoReach = true, AutoPace = true, Sweep = true, Snow = true,
	FruitESP = false, QuietCombat = true,
	Skill = {Z = false, X = false, C = false, V = false},
}
local Run = {kills = 0, status = "Tắt", statsText = "Chưa đọc", info = nil, tpFails = 0, lastFail = "chưa có", attackGap = 0.1,
	dmg = {}, brought = 0, pendingToast = nil, diag = "Bấm 'Chẩn đoán' khi farm bị kẹt", fruitCount = 0,
	reach = 0, rev = 0, pace = 1, goodReach = 0, learned = 0, paceFired = 0, paceLanded = 0, fired = 0, landed = 0, sweeps = 0, bring = {cand = 0, moved = 0, notOwned = 0, far = 0, held = 0}}

-- ===== Lưu / nạp =====
local SAVE_FILE = "FrostFarm.json"
local SAVE_CFG = {"TweenSpeed", "AttackInterval", "FarArea", "LevelMargin", "AroundRadius", "BringRadius", "BringMax", "WalkSpeed",
	"SafeLow", "SafeHigh", "EspRange", "FpsCap", "Mode", "TargetName", "BossName", "TeleportMode", "StatChoice",
	"FarmDist", "FarmHeight", "BringMin", "DodgeHp", "DodgeCooldown", "UIScale", "DodgeKey"}
local SAVE_ST = {"Quest", "Noclip", "ESP", "Speed", "InfJump", "AutoStat", "Bring", "Highlight",
	"AutoReach", "AutoPace", "Sweep", "Snow", "FruitESP", "QuietCombat"}
local function saveSettings()
	if not writefile then return false end
	local d = {ver = 3, cfg = {}, st = {}, skill = {}}
	for _, k in ipairs(SAVE_CFG) do d.cfg[k] = Config[k] end
	for _, k in ipairs(SAVE_ST) do d.st[k] = State[k] end
	for k, v in pairs(State.Skill) do d.skill[k] = v end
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
	for k in pairs(State.Skill) do
		if d.skill and type(d.skill[k]) == "boolean" then State.Skill[k] = d.skill[k] end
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

-- ===== Quest (dữ liệu thật từ dump) =====
-- Dump: QuestRequest:InvokeServer("StartQuest", {Number = số thứ tự trong danh sách quest, Table = tên bảng quest}) trả "Accepted" hoặc "LevelTooLow".
-- QuestEvent gửi "Start" / "Update" / "Complete" / "Abandon"; "Complete" tự đến khi đủ số quái (dump không có lệnh trả quest riêng).
-- Bảng quest (LevelReq, Task = {tên quái = số lượng}) đọc từ ReplicatedStorage.QuestData và Modules.Quests của chính game, không chép tay.
local Q = {byMob = {}, active = nil, nextTry = 0, busy = false, eventReady = false, last = "chưa gửi", lastAbandon = -100, lastName = nil, loaded = 0, lastEventAt = 0}
-- Toạ độ NPC có trong dump (ctx npc=...@3m lúc StartQuest). Chỉ dùng để thử lại khi server không trả "Accepted"; CHƯA BIẾT server có kiểm tra khoảng cách hay không.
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

-- Skill: Z có sẵn chuỗi từ remote spy; skill khác học bằng cách bạn dùng tay 1 lần rồi script phát lại
local Recorded, rec, Learned, skillCd, skillRunning = {}, nil, nil, {}, {}
local function deepCopy(t)
	if type(t) ~= "table" then return t end
	local o = {}
	for k, v in pairs(t) do o[k] = deepCopy(v) end
	return o
end
if hookmetamethod and getnamecallmethod then
	local old
	old = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if Alive and (method == "FireServer" or method == "InvokeServer") and not (checkcaller and checkcaller()) then
			if self == R.QuestRequest and method == "InvokeServer" then
				local a, b = ...
				if a == "StartQuest" and type(b) == "table" then Learned = deepCopy(b) end
			elseif self == R.SkillState or (toolCache and self.Parent == toolCache and self.Name == "Remote") then
				local pk = table.pack(...)
				if rec and os.clock() - rec.t0 > 6 then rec = nil end
				if not rec and self == R.SkillState and (pk[1] == "HoldStart" or pk[1] == "ActionStart") and type(pk[2]) == "string" then
					rec = {key = pk[2], tool = toolCache and toolCache.Name or "?", steps = {}, t0 = os.clock()}
				end
				if rec then
					rec.steps[#rec.steps + 1] = {r = (self == R.SkillState) and "SkillState" or self.Name, n = pk.n, a = pk, t = os.clock() - rec.t0}
					if self == R.SkillState and pk[1] == "ActionEnd" then
						Recorded[rec.tool .. "/" .. rec.key] = rec.steps
						Run.pendingToast = "Đã học skill " .. rec.tool .. "/" .. rec.key
						rec = nil
					end
				end
			end
		end
		return old(self, ...)
	end)
end

local function replay(tool, steps, dir)
	local last = 0
	for _, st in ipairs(steps) do
		if st.t > last then task.wait(math.min(st.t - last, 1.5)) end
		last = st.t
		local r = (st.r == "SkillState") and R.SkillState or tool:FindFirstChild(st.r)
		if r then
			local args = {}
			for i = 1, st.n do
				local v = st.a[i]
				if typeof(v) == "Vector3" and math.abs(v.Magnitude - 1) < 0.25 then v = dir end
				args[i] = v
			end
			pcall(function() r:FireServer(table.unpack(args, 1, st.n)) end)
		end
	end
end
local function defaultZ(tool, dir)
	local r = tool:FindFirstChild("Remote")
	if not (r and R.SkillState) then return end
	R.SkillState:FireServer("HoldStart", "Z", 0)
	-- gói mở đầu theo dump (Flame-Flame): "Z", true, hướng, vị trí nhân vật; rồi mới tới các gói "update"
	local me = hrp()
	if me then r:FireServer("Z", true, dir, me.Position) end
	r:FireServer("Z", "update", dir)
	task.wait(Config.SkillHold)
	R.SkillState:FireServer("ActionStart", "Z", 0.5)
	r:FireServer("CancelHold", dir)
	R.SkillState:FireServer("HoldEnd", "Z", 0)
	for _ = 1, Config.SkillUpdates do
		r:FireServer("Z", "update", dir)
		task.wait(Config.SkillInterval)
	end
	R.SkillState:FireServer("ActionEnd", "Z", 0)
end
local function skillReady(key)
	local tool = heldTool()
	if not tool then return false end
	local id = tool.Name .. "/" .. key
	if skillRunning[id] or tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return false end
	return (Recorded[id] ~= nil or id == "Combat/Z") and os.clock() >= (skillCd[id] or 0)
end
local function playSkill(key, dir)
	local tool = heldTool()
	if not tool then return end
	local id = tool.Name .. "/" .. key
	skillRunning[id] = true
	skillCd[id] = os.clock() + (tonumber(tool:GetAttribute("CooldownDuration_" .. key)) or Config.SkillCooldown)
	pcall(function()
		if Recorded[id] then replay(tool, Recorded[id], dir) else defaultZ(tool, dir) end
	end)
	skillRunning[id] = false
end

-- Yêu cầu mastery từng skill: đọc từ ModuleScript SkillSetup của tool đang cầm
local defsCache, defsAt, defsTool = {}, 0, nil
local function skillDefs(tool)
	if defsTool == tool and os.clock() - defsAt < 10 then return defsCache end
	defsTool, defsAt, defsCache = tool, os.clock(), {}
	local m = tool and tool:FindFirstChild("SkillSetup")
	local ok, data = false, nil
	if m and m:IsA("ModuleScript") then ok, data = pcall(require, m) end
	if not ok or type(data) ~= "table" then return defsCache end
	local function walk(t, name, depth)
		if depth > 3 then return end
		if type(t.RequiredMastery) == "number" then
			defsCache[#defsCache + 1] = {key = tostring(typeof(t.KeyCode) == "EnumItem" and t.KeyCode.Name or name), req = t.RequiredMastery}
		end
		for k, v in pairs(t) do
			if type(v) == "table" then walk(v, tostring(k), depth + 1) end
		end
	end
	walk(data, "?", 0)
	table.sort(defsCache, function(a, b) return a.req < b.req end)
	return defsCache
end
local function masteryOf(tool)
	local v = tool and tool:FindFirstChild("Mastery")
	if v and v:IsA("ValueBase") then return v.Value end
	return tool and lp:GetAttribute("Mastery_" .. tool.Name)
end

-- ===== Né =====
-- Tên remote / phím né CHƯA có trong dump nên KHÔNG gọi remote tự đặt. Script tìm nút GUI có chữ "Né"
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
		local v = er.Position - me.Position
		if v.Magnitude > 0.1 then
			for key, on in pairs(State.Skill) do
				if on and skillReady(key) then task.spawn(playSkill, key, v.Unit) end
			end
		end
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

-- ===== Stats =====
local function getStats()
	if not R.CommF_ then return nil end
	local ok, res = pcall(function() return R.CommF_:InvokeServer("RequestStats") end)
	return (ok and type(res) == "table") and res or nil
end
local function statsText(info)
	local s = info.Stats or {}
	return string.format("Cấp %s/%s  |  Điểm còn: %s\nMelee %s  Defense %s  Sword %s  Gun %s  Fruit %s", tostring(info.Level), tostring(info.MaxLevel),
		tostring(info.AvailablePoints), tostring(s.Melee), tostring(s.Defense), tostring(s.Sword), tostring(s.Gun), tostring(s["Blox Fruit"]))
end
task.spawn(function()
	local tick = 0
	while Alive do
		task.wait(1.5)
		tick = tick + 1
		if State.AutoStat or tick % 4 == 0 then
			local info = getStats()
			if info then
				Run.info, Run.statsText = info, statsText(info)
				if State.AutoStat and R.AddStat and (info.AvailablePoints or 0) > 0 then
					local s = Config.StatChoice
					local cur, max = info.Stats and info.Stats[s], info.MaxStatPoints and info.MaxStatPoints[s]
					if cur and max and cur < max then
						for _ = 1, math.min(info.AvailablePoints, 10, max - cur) do
							R.AddStat:FireServer(s, 1)
							task.wait(0.15)
						end
					end
				end
			end
		end
	end
end)

-- ===== Noclip / Speed / Jump / AFK =====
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
	local noclipNow = not State.QuestWalking and (State.Noclip or State.Farm or State.TpNoclip)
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
	if State.Speed then
		local h = hum()
		if h and h.WalkSpeed ~= Config.WalkSpeed then h.WalkSpeed = Config.WalkSpeed end
	end
end)
bind(UIS.JumpRequest, function()
	if State.InfJump then
		local h = hum()
		if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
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

-- ===== ESP =====
local esp = {}
local function espClear(m)
	local e = esp[m]
	if e then
		pcall(function() e.gui:Destroy() end)
		esp[m] = nil
	end
end
task.spawn(function()
	while Alive do
		task.wait(0.5)
		local me = State.ESP and hrp()
		if me then
			local list = {}
			for m in pairs(mobs) do
				local r = rootOf(m)
				if r and alive(m) then
					local d = (r.Position - me.Position).Magnitude
					if d <= Config.EspRange then list[#list + 1] = {m = m, d = d, r = r} end
				end
			end
			table.sort(list, function(a, b) return a.d < b.d end)
			local keep = {}
			for i = 1, math.min(#list, Config.EspMax) do
				local it = list[i]
				keep[it.m] = true
				local e = esp[it.m]
				if not e then
					local bb = mk("BillboardGui", {Size = UDim2.fromOffset(150, 28), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 3.5, 0), Adornee = it.r}, it.m)
					e = {gui = bb, label = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.5, Font = Enum.Font.GothamMedium, TextSize = 12}, bb)}
					esp[it.m] = e
				end
				local h = it.m:FindFirstChildOfClass("Humanoid")
				e.label.Text = string.format("%s Lv%s | %d HP | %dm", it.m.Name, tostring(mobLevel(it.m) or "?"), h and math.floor(h.Health) or 0, math.floor(it.d))
			end
			for m in pairs(esp) do
				if not keep[m] then espClear(m) end
			end
		elseif not State.ESP then
			for m in pairs(esp) do espClear(m) end
		end
	end
end)

-- ===== Fruit ESP =====
local fruitEsp = {}
local fruitCandidates = setmetatable({}, {__mode = "k"})
local fruitCacheReady = false
local function fruitSignal(obj)
	local n = obj.Name:lower()
	return obj:GetAttribute("IsFruit") == true or obj:GetAttribute("FruitName") ~= nil or n:find("fruit", 1, true) ~= nil
end
local function inFruitFolder(obj)
	local parent = obj.Parent
	while parent and parent ~= workspace do
		if parent.Name:lower():find("fruit", 1, true) then return true end
		parent = parent.Parent
	end
	return false
end
local function fruitObject(inst)
	if not (inst:IsA("Model") or inst:IsA("Tool") or inst:IsA("BasePart")) then return nil end
	if not (fruitSignal(inst) or inFruitFolder(inst)) then return nil end
	if inst:IsA("BasePart") then
		local model = inst:FindFirstAncestorOfClass("Model")
		if model and (fruitSignal(model) or inFruitFolder(model)) then return model end
	end
	return inst
end
local function fruitRoot(inst)
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then return rootOf(inst) end
	if inst:IsA("Tool") then
		return inst:FindFirstChild("Handle", true) or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end
local function clearFruitESP(inst)
	local entry = fruitEsp[inst]
	if entry then
		pcall(function() entry.gui:Destroy() end)
		fruitEsp[inst] = nil
	end
end
local function rememberFruit(inst)
	local node = fruitObject(inst)
	if node then fruitCandidates[node] = true end
end
local function buildFruitCache()
	for _, inst in ipairs(workspace:GetDescendants()) do rememberFruit(inst) end
	fruitCacheReady = true
end
bind(workspace.DescendantAdded, function(inst)
	task.defer(function()
		if Alive then pcall(rememberFruit, inst) end
	end)
end)
bind(workspace.DescendantRemoving, function(inst)
	if fruitCandidates[inst] then
		clearFruitESP(inst)
		fruitCandidates[inst] = nil
	end
end)
local function refreshFruitESP()
	if not fruitCacheReady then buildFruitCache() end
	local keep, count = {}, 0
	local me = State.FruitESP and hrp()
	if me then
		for node in pairs(fruitCandidates) do
			if node and node.Parent then
				local root = fruitRoot(node)
				if root then
					local distance = (root.Position - me.Position).Magnitude
					if distance <= Config.EspRange then
						keep[node] = true
						count = count + 1
						local entry = fruitEsp[node]
						if not entry then
							local gui = mk("BillboardGui", {Name = "FrostFruitESP", Size = UDim2.fromOffset(170, 30), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 2.8, 0), Adornee = root}, node)
							local label = mk("TextLabel", {BackgroundColor3 = C.dark, BackgroundTransparency = 0.18, Size = UDim2.fromScale(1, 1), TextColor3 = Color3.fromRGB(255, 224, 147), TextStrokeTransparency = 0.65, Font = Enum.Font.GothamBold, TextSize = 12, TextWrapped = false}, gui)
							round(label, 7)
							entry = {gui = gui, label = label}
							fruitEsp[node] = entry
						end
						entry.gui.Adornee = root
						entry.label.Text = string.format("FRUIT  %s  •  %dm", node.Name, math.floor(distance))
					end
				end
			end
		end
	end
	for inst in pairs(fruitEsp) do
		if not keep[inst] then clearFruitESP(inst) end
	end
	Run.fruitCount = count
end
task.spawn(function()
	while Alive do
		if State.FruitESP then
			pcall(refreshFruitESP)
		else
			for inst in pairs(fruitEsp) do clearFruitESP(inst) end
			Run.fruitCount = 0
		end
		task.wait(1)
	end
end)

-- ===== Hiệu năng =====
local fxClasses = {ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true}
local disabledFx, gfxOrig, gfxToken = {}, nil, 0
local function setLowGfx(on)
	gfxToken = gfxToken + 1
	local my = gfxToken
	if not gfxOrig then
		gfxOrig = {shadows = Lighting.GlobalShadows}
		pcall(function() gfxOrig.deco = workspace.Terrain.Decoration end)
		pcall(function() gfxOrig.quality = settings().Rendering.QualityLevel end)
	end
	pcall(function() Lighting.GlobalShadows = (not on) and gfxOrig.shadows end)
	pcall(function() if gfxOrig.deco ~= nil then workspace.Terrain.Decoration = (not on) and gfxOrig.deco end end)
	pcall(function()
		if on then settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		elseif gfxOrig.quality then settings().Rendering.QualityLevel = gfxOrig.quality end
	end)
	for _, e in ipairs(Lighting:GetChildren()) do
		if e:IsA("PostEffect") then
			pcall(function()
				if on and e.Enabled then
					e.Enabled = false
					disabledFx[e] = true
				end
			end)
		end
	end
	if not on then
		for d in pairs(disabledFx) do
			pcall(function() d.Enabled = true end)
			disabledFx[d] = nil
		end
		return
	end
	task.spawn(function()
		while Alive and my == gfxToken do
			for i, d in ipairs(workspace:GetDescendants()) do
				if my ~= gfxToken or not Alive then return end
				if fxClasses[d.ClassName] then
					pcall(function()
						if d.Enabled then
							d.Enabled = false
							disabledFx[d] = true
						end
					end)
				end
				if i % 400 == 0 then task.wait() end
			end
			for _ = 1, 30 do
				if my ~= gfxToken or not Alive then return end
				task.wait(0.5)
			end
		end
	end)
end
local function sweepSpam()
	for _, c in ipairs(workspace:GetChildren()) do
		if c.Name == "SlashHit" or c.Name == "DamageCounterHolder" then pcall(function() c:Destroy() end) end
	end
	task.spawn(function()   -- tắt luôn hiệu ứng đã có sẵn (chỉ tắt, không xoá)
		for i, d in ipairs(workspace:GetDescendants()) do
			if not Alive or not State.HideFx then return end
			if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then pcall(function() d.Enabled = false end) end
			if i % 500 == 0 then task.wait() end
		end
	end)
end
bind(workspace.ChildAdded, function(c)
	if State.HideFx and (c.Name == "SlashHit" or c.Name == "DamageCounterHolder") then
		task.defer(function() pcall(function() c:Destroy() end) end)
	end
end)
bind(workspace.DescendantAdded, function(d)
	if State.HideFx and (d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Explosion")) then
		task.defer(function() pcall(function() d:Destroy() end) end)   -- kể cả hiệu ứng di chuyển / vệt của chính mình
	end
end)
local function applyRender(on) pcall(function() RunService:Set3dRenderingEnabled(not on) end) end
local function applyFpsCap(v) if setfpscap then pcall(setfpscap, (v and v > 0) and v or 60) end end

-- ===== Người chơi =====
local function spectate(pl)
	local cam = workspace.CurrentCamera
	if not cam then return end
	Run.specTok = (Run.specTok or 0) + 1
	local tok = Run.specTok
	local h = pl and pl.Character and pl.Character:FindFirstChildOfClass("Humanoid") or (not pl and hum())
	if not h then
		toast("Chưa tải nhân vật người này")
		return
	end
	cam.CameraSubject = h
	if not pl then return end
	toast("Đang xem " .. pl.DisplayName)
	task.spawn(function()   -- người kia thoát / chết / hồi sinh: tự theo nhân vật mới hoặc trả camera về mình, không để camera kẹt vào Humanoid đã bị huỷ
		while Alive and Run.specTok == tok do
			task.wait(0.4)
			if not pl.Parent then
				spectate(nil)
				return
			end
			local cur = pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
			local c2 = workspace.CurrentCamera
			if cur and c2 and c2.CameraSubject ~= cur then c2.CameraSubject = cur end
		end
	end)
end
local function tpToPlayer(pl)
	local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
	if not r then toast("Chưa tải nhân vật người này (có thể quá xa)") return end
	toast(reach(r.Position + Vector3.new(3, 3, 3)) and ("Đã tới " .. pl.DisplayName) or "Dịch chuyển thất bại")
end

-- Tóm tắt thư mục Unloaded theo tên[loại]xSố lượng, để biết quái có bị game cất vào đó khi ở xa hay không
local function unloadedSummary()
	local unl = workspace:FindFirstChild("Unloaded")
	if not unl then return "không có thư mục Unloaded" end
	local kids = unl:GetChildren()
	local cnt, order = {}, {}
	for _, c in ipairs(kids) do
		local key = c.Name .. "[" .. c.ClassName .. "]"
		if not cnt[key] then
			cnt[key] = 0
			order[#order + 1] = key
		end
		cnt[key] = cnt[key] + 1
	end
	table.sort(order, function(a, b) return cnt[a] > cnt[b] end)
	local parts = {}
	for i = 1, math.min(#order, 6) do parts[i] = order[i] .. "x" .. cnt[order[i]] end
	return string.format("%d mục: %s", #kids, #parts > 0 and table.concat(parts, ", ") or "rỗng")
end

local function hitRate()
	if Run.fired < 1 then return 0 end
	return math.min(100, math.floor(Run.landed / Run.fired * 100 + 0.5))
end

local function diagText()
	local name = pickType()
	local k = name and Known[name]
	local loaded, aliveN = 0, 0
	for m in pairs(mobs) do
		if name and m.Name == name then
			loaded = loaded + 1
			if alive(m) then aliveN = aliveN + 1 end
		end
	end
	local un = {}
	for n, t in pairs(Unreach) do
		if t > os.clock() then un[#un + 1] = n end
	end
	local unl = workspace:FindFirstChild("Unloaded")
	local b = Run.bring
	local qa = Q.active and string.format("%s %s/%s", tostring(Q.active.mob), tostring(Q.active.progress), tostring(Q.active.need)) or "không"
	local gameGap = tonumber(M1.gaps and (M1.gaps[1] or M1.gaps[2])) or Config.DefaultM1Gap
	local actualGap = math.max(Config.AttackInterval, gameGap) * math.max(1, Config.SpeedMul) * math.max(1, Run.pace)
	return table.concat({
		string.format("Cấp %d | chế độ %s | chọn: %s (Lv %s)", myLevel(), Config.Mode, tostring(name), tostring(k and k.level)),
		string.format("Quái loại này: %d đang tải, %d còn sống, %d điểm spawn nhớ", loaded, aliveN, k and #k.spots or 0),
		"Đang bỏ qua: " .. (#un > 0 and table.concat(un, ", ") or "không"),
		string.format("Quest: %s | đang làm: %s | bảng quest nạp %d loại quái", Q.last, qa, Q.loaded),
		string.format("QuestEvent: %s | listener=%s", Q.lastEventAt > 0 and (string.format("%.1fs trước", os.clock() - Q.lastEventAt)) or "chưa nhận được", Q.eventReady and "sẵn sàng" or "chưa nạp"),
		string.format("TP thất bại liên tiếp: %d | lần cuối: %s", Run.tpFails, Run.lastFail),
		string.format("Zone=%s Lock=%s CanSet=%s Sea=%s", tostring(lp:GetAttribute("CurrentZone")), tostring(lp:GetAttribute("ZoneLocked")), tostring(lp:GetAttribute("CanSetZone")), tostring(lp:GetAttribute("SeaLoading"))),
		string.format("Streaming=%s | Unloaded=%s | isnetworkowner=%s", tostring(workspace.StreamingEnabled), tostring(unl and #unl:GetChildren() or "không có"), tostring(isnetworkowner ~= nil)),
		"Unloaded gồm: " .. unloadedSummary(),
		string.format("Đòn: mục tiêu %.2fs | game %.2fs | thực tế %.2fs", Config.AttackInterval, gameGap, actualGap),
		string.format("Tầm đánh: đang %.1f / cấu hình %.1f studs | cao %.1f | trúng thật %d%% (%d/%d)", Run.reach, Config.FarmDist, Config.FarmHeight, hitRate(), Run.landed, Run.fired),
		string.format("Gom lần cuối: ứng viên %d, vừa kéo %d, đã tụ sẵn %d, không có quyền %d, quá bán kính %d | quét spawn %d lần", b.cand, b.moved, b.held, b.notOwned, b.far, Run.sweeps),
		string.format("Né: %s | cách bấm gần nhất: %s | đã bấm %d, lỗi %d", Dodge.how, Dodge.method, Dodge.count, Dodge.fails),
		string.format("Nhịp tự chỉnh x%.2f | gom %d/%d | không có quyền %d | học từ Unloaded %d loại", Run.pace, b.moved + b.held, b.cand, b.notOwned, Run.learned),
	}, "\n")
end

;(function() local ok, e = pcall(function()
-- Frost Farm EXT (Aurora): bay siêu tốc, vòng farm mượt, gom quái, giảm ồn, bảng màu sáng.
-- CHƯA CHẠY THỬ trong game (chưa có môi trường Luau để biên dịch). Chạy sau core, trước UI, bọc trong pcall.
-- Ghi đè các hàm local của core bằng phép gán: reach, walkToQuestNpc, resolveQuestNpc, farmStep, attack.
local Fly = {scale = 1, pulls = 0, lastPull = 0, farmCo = nil, last = nil}
Run.fly = Fly
Config.FlySpeed = 1000      -- mặc định 1000 studs/s; thanh trượt trong tab Farm chỉnh 100-1000
Config.TurboFloor = 0.8     -- CHƯA TINH CHỈNH: nhịp đòn tối thiểu = 80% cooldown game báo, tự lùi nếu trượt
State.Turbo, State.AntiKick = true, true
SAVE_CFG[#SAVE_CFG + 1] = "FlySpeed"
SAVE_ST[#SAVE_ST + 1] = "Turbo"
SAVE_ST[#SAVE_ST + 1] = "AntiKick"
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.cfg) == "table" and type(saved.cfg.FlySpeed) == "number" then Config.FlySpeed = saved.cfg.FlySpeed end
		if type(saved.st) == "table" then
			if type(saved.st.Turbo) == "boolean" then State.Turbo = saved.st.Turbo end
			if type(saved.st.AntiKick) == "boolean" then State.AntiKick = saved.st.AntiKick end
		end
	end
end
Config.FlySpeed = math.clamp(Config.FlySpeed, 100, 1000)

-- ===== Bảng màu Aurora: xanh lam trung tính, không đen =====
C.bg = Color3.fromRGB(66, 96, 164)
C.side = Color3.fromRGB(50, 72, 140)
C.card = Color3.fromRGB(78, 110, 182)
C.card2 = Color3.fromRGB(96, 130, 204)
C.hover = Color3.fromRGB(112, 148, 220)
C.accent = Color3.fromRGB(150, 236, 255)
C.red = Color3.fromRGB(255, 124, 144)
C.good = Color3.fromRGB(104, 232, 176)
C.text = Color3.fromRGB(246, 250, 255)
C.sub = Color3.fromRGB(208, 221, 247)
C.off = Color3.fromRGB(108, 128, 176)
C.dark = Color3.fromRGB(44, 62, 122)

-- ===== Bay siêu tốc =====
local function flySpeed() return math.clamp(Config.FlySpeed * Fly.scale, 120, 1000) end
local function notePull()
	local now = os.clock()
	if now - Fly.lastPull > 6 then Fly.pulls = 0 end
	Fly.lastPull = now
	Fly.pulls = Fly.pulls + 1
	if Fly.pulls >= 3 then
		Fly.pulls = 0
		Fly.scale = math.max(0.3, Fly.scale * 0.75)
		Run.pendingToast = "Server kéo lại, giảm tốc bay còn " .. math.floor(flySpeed()) .. " studs/s"
	end
end
task.spawn(function()   -- không bị kéo lại 20 giây thì tăng dần tốc độ về mức bạn đặt
	while Alive do
		task.wait(5)
		if Fly.scale < 1 and os.clock() - Fly.lastPull > 20 then Fly.scale = math.min(1, Fly.scale + 0.05) end
	end
end)

-- Một bước bay theo thời gian thực (studs/s * dt). Vị trí thực lệch xa chỗ vừa đặt => coi là server kéo lại.
local function stepFlight(me, goal, dt)
	local pos = me.Position
	if Fly.last and (pos - Fly.last).Magnitude > 40 then notePull() end
	local delta = goal.Position - pos
	local dist = delta.Magnitude
	local step = flySpeed() * math.clamp(dt, 0.001, 0.05)
	local nextPos = (dist <= step or dist < 0.05) and goal.Position or (pos + delta / dist * step)
	me.AssemblyLinearVelocity = Vector3.zero
	me.CFrame = CFrame.new(nextPos) * goal.Rotation
	Fly.last = nextPos
	return dist
end

local function streamAround(pos)
	task.spawn(function() pcall(function() lp:RequestStreamAroundAsync(pos) end) end)
end

-- Bay thẳng tới pos (noclip bật); trả true khi tới nơi trong 6 studs.
local function flyTravel(pos, abort)
	local me = hrp()
	if not me or typeof(pos) ~= "Vector3" then return false end
	local goal = CFrame.new(pos) * me.CFrame.Rotation
	local t0, last, lastStream, arrived = os.clock(), os.clock(), -math.huge, false
	Fly.last = nil
	State.TpNoclip = true
	while Alive and not (abort and abort()) do
		me = hrp()
		if not me then break end
		local now = os.clock()
		local dt = now - last
		last = now
		if (me.Position - pos).Magnitude <= 6 then arrived = true break end
		if now - t0 > 40 then break end
		if now - lastStream > 2 then
			lastStream = now
			streamAround(pos)
		end
		stepFlight(me, goal, dt)
		RunService.Heartbeat:Wait()
	end
	State.TpNoclip = false
	Fly.last = nil
	return arrived
end

-- Trong vòng farm: bay siêu tốc, hỏng thì quay về teleport cũ. Tab Tele (luồng khác) vẫn dùng teleport tức thì.
local origReach = reach
reach = function(pos)
	if coroutine.running() ~= Fly.farmCo then return origReach(pos) end
	if flyTravel(pos, function() return not State.Farm end) then
		Run.tpFails = 0
		return true
	end
	if not State.Farm then return false end
	return origReach(pos)
end

-- Tới NPC quest: bay tới gần trước (qua đảo được), rồi đi bộ đoạn cuối bằng code cũ.
local origWalk = walkToQuestNpc
walkToQuestNpc = function(position, standalone)
	if State.QuestWalking then return false end
	local me = hrp()
	if me and typeof(position) == "Vector3" then
		local function allowed() return Alive and (standalone or (State.Farm and State.Quest)) end
		local dest = groundPos(position, 16, 120)
		if (dest - me.Position).Magnitude > 12 and allowed() then
			flyTravel(dest, function() return not allowed() end)
		end
	end
	return origWalk(position, standalone)
end

-- Quest không có trong bảng NPC đã biết: đoán NPC theo tên (tên quest bỏ số có trong tên NPC). CHƯA KIỂM CHỨNG.
local origResolve = resolveQuestNpc
resolveQuestNpc = function(entry)
	local p, r, n = origResolve(entry)
	if p or not entry then return p, r, n end
	local key = string.lower(tostring(entry.key))
	key = string.gsub(key, "%d+$", "")
	if #key < 4 then return p, r, n end
	local folder = workspace:FindFirstChild("NPCs", true) or NPCFolder
	if folder then
		for _, model in ipairs(folder:GetDescendants()) do
			if model:IsA("Model") then
				local norm = string.gsub(string.lower(model.Name), "[^%w]", "")
				if string.find(norm, key, 1, true) then
					local root = rootOf(model)
					if root then return root.Position + root.CFrame.LookVector * 4, root, model.Name end
				end
			end
		end
	end
	return p, r, n
end

-- ===== Đòn đánh: bám cooldown game, thử nhanh hơn tới TurboFloor khi trúng đều =====
attack = function()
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
		local rate = (Run.landed - Run.paceLanded) / math.max(1, Run.fired - Run.paceFired)
		if rate < 0.65 then
			Run.pace = math.min(1.25, math.max(1, Run.pace) * 1.06)
		elseif rate >= 0.9 and State.Turbo then
			Run.pace = math.max(Config.TurboFloor, Run.pace * 0.96)
		elseif Run.pace > 1 then
			Run.pace = math.max(1, Run.pace * 0.9)
		elseif Run.pace < 1 and rate < 0.8 then
			Run.pace = math.min(1, Run.pace * 1.04)
		end
		Run.paceFired, Run.paceLanded = Run.fired, Run.landed
	end
	local floorPace = State.Turbo and Config.TurboFloor or 1
	Run.attackGap = math.max(0.08, gap * math.max(floorPace, Run.pace))
	nextHit = now + Run.attackGap
end

-- ===== Vòng farm: bay mượt theo dt, chỉ đánh khi đã tới gần, gom quái có phương án dự phòng =====
farmStep = function()
	Fly.farmCo = coroutine.running()
	Fly.last = nil
	local me, h = hrp(), hum()
	if not (me and h) or h.Health <= 0 then task.wait(1) return end
	if State.SafeMode then safeWait() end
	local mob, name, why = chooseTarget()
	if not mob then
		if not (name and travelToType(name)) then
			setStatus(why or "Không có mục tiêu")
			task.wait(0.3)
		end
		return
	end
	if name ~= currentType then currentType = name end
	if State.Quest then
		Q.ensure(name)
		if Q.busy then
			setStatus("Đang nhận quest")
			task.wait(0.1)
			return
		end
	end
	if State.Bring and State.Sweep and sweepForMobs(name, mob) then return end

	local er, eh = rootOf(mob), mob:FindFirstChildOfClass("Humanoid")
	if not er then return end
	local look = er.CFrame.LookVector
	local standDir = Vector3.new(-look.X, 0, -look.Z)
	if standDir.Magnitude < 0.1 then
		standDir = Vector3.new(me.Position.X - er.Position.X, 0, me.Position.Z - er.Position.Z)
	end
	standDir = standDir.Magnitude > 0.1 and standDir.Unit or Vector3.new(0, 0, 1)
	local bringAnchor = packCenter(mob, name) or er.Position
	local function place()
		local base = er.Position
		-- không kéo được quái (không có network ownership): lệch về tâm cụm tối đa 6 studs để đòn trúng nhiều con
		if State.Bring and Run.bring.moved == 0 then
			local off = Vector3.new(bringAnchor.X - base.X, 0, bringAnchor.Z - base.Z)
			if off.Magnitude > 6 then off = off.Unit * 6 end
			base = base + off
		end
		return CFrame.lookAt(base + standDir * Run.reach + Vector3.new(0, Config.FarmHeight, 0), er.Position)
	end
	local lastStepT = os.clock()
	local function moveToFarmPose(desired)
		local current = hrp()
		if not current then return end
		local t = os.clock()
		local dt = t - lastStepT
		lastStepT = t
		stepFlight(current, desired, dt)
	end

	local dist = (er.Position - me.Position).Magnitude
	if dist > Config.FarArea then
		setStatus("Bay tới " .. name)
		if not reach(er.Position + Vector3.new(0, Config.FarmHeight, 0)) then
			if not State.Farm then return end
			blacklist[mob] = os.clock() + 20
			if Run.tpFails >= 3 and Config.Mode == "Level" then
				markUnreachable(name, 90, "không tới được (server kéo lại)")
				Run.tpFails = 0
			end
			return
		end
		lastStepT = os.clock()
	end

	setTargetHighlight(mob)
	local rev, probing = Run.rev, false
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

		if h.Health < myHp - 0.5 then lastHurt = now end
		myHp = h.Health
		if State.AutoDodge and ratio < Config.DodgeHp and (now - lastHurt < 0.8 or ratio < Config.DodgeHp * 0.5) then
			if doDodge() then resumeAt = now + 0.3 end
		end
		if now >= resumeAt then moveToFarmPose(place()) else lastStepT = now end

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

		local gap = (er.Position - me.Position).Magnitude
		local near = gap <= Run.reach + Config.FarmHeight + 8
		if not near then
			lastHit = now   -- đang bay tới: chưa tính là trượt
			setStatus("Bay tới " .. name)
		else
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
			if now - lastHit > Config.StuckTime + (State.AutoReach and 3 or 0) then
				blacklist[mob] = now + 30
				break
			end
			setStatus(string.format("Đánh %s Lv%s", name, tostring(mobLevel(mob) or "?")))
			attack()
			local v = er.Position - me.Position
			if v.Magnitude > 0.1 then
				for key, on in pairs(State.Skill) do
					if on and skillReady(key) then task.spawn(playSkill, key, v.Unit) end
				end
			end
		end
		task.wait()
	end
	Fly.last = nil
	setTargetHighlight(nil)
	if probing and lastHit <= lastAdj and Run.goodReach > 0 then Run.reach = Run.goodReach end
	if not alive(mob) then
		Run.kills = Run.kills + 1
	elseif State.Farm and os.clock() - t0 >= Config.KillTimeout then
		blacklist[mob] = os.clock() + 30
	end
end

-- ===== Gom quái: xin quyền vật lý (nếu executor có), KHÔNG đổi kích thước quái =====
local function claimPhysics()
	pcall(function()
		if sethiddenproperty then
			sethiddenproperty(lp, "SimulationRadius", 1e9)
			sethiddenproperty(lp, "MaximumSimulationRadius", 1e9)
		end
	end)
	pcall(function()
		if setsimulationradius then setsimulationradius(1e9, 1e9) end
	end)
end
task.spawn(function()
	while Alive do
		if State.Farm and State.Bring then claimPhysics() end
		task.wait(5)
	end
end)

-- ===== Giảm tiếng ồn khi đánh: tắt tiếng ngay khi âm thanh đòn/va chạm xuất hiện =====
local quietKeys = {"hit", "slash", "swing", "punch", "attack", "combat", "m1", "damage", "impact", "whoosh", "kick", "crit", "slam", "strike", "sword"}
local function muteSound(s)
	if mutedCombatVolumes[s] == nil then mutedCombatVolumes[s] = s.Volume end
	if s.Volume ~= 0 then s.Volume = 0 end
end
local function isCombatSound(s)
	if s.Looped then return false end   -- nhạc nền thường lặp
	if s:IsDescendantOf(EnemiesFolder) then return true end
	local c = char()
	if c then
		local tool = s:FindFirstAncestorOfClass("Tool")
		if tool and tool.Parent == c then return true end
	end
	local label = string.lower(s.Name .. " " .. (s.Parent and s.Parent.Name or ""))
	for _, k in ipairs(quietKeys) do
		if string.find(label, k, 1, true) then return true end
	end
	return false
end
local function onSoundAdded(d)
	if Alive and State.QuietCombat and d:IsA("Sound") then
		pcall(function()
			if isCombatSound(d) then muteSound(d) end
		end)
	end
end
bind(workspace.DescendantAdded, onSoundAdded)
pcall(function() bind(game:GetService("SoundService").DescendantAdded, onSoundAdded) end)
pcall(function()
	local pg = lp:FindFirstChildOfClass("PlayerGui")
	if pg then bind(pg.DescendantAdded, onSoundAdded) end
end)
task.spawn(function()   -- quét định kỳ âm thanh có sẵn trên quái
	while Alive do
		task.wait(1.5)
		if State.QuietCombat then
			pcall(function()
				local n = 0
				for _, d in ipairs(EnemiesFolder:GetDescendants()) do
					n = n + 1
					if n % 300 == 0 then task.wait() end
					if d:IsA("Sound") and mutedCombatVolumes[d] == nil and not d.Looped then muteSound(d) end
				end
			end)
		end
	end
end)

-- ===== Chặn Kick gọi từ client (server kick thì không chặn được) =====
if hookmetamethod and getnamecallmethod then
	local oldNC
	oldNC = hookmetamethod(game, "__namecall", function(self, ...)
		if Alive and State.AntiKick and self == lp and not (checkcaller and checkcaller()) then
			local method = getnamecallmethod()
			if type(method) == "string" and string.lower(method) == "kick" then return nil end
		end
		return oldNC(self, ...)
	end)
end

end) if not ok then warn("[Cày Tuyết] frostfarm_ext.lua lỗi chạy: " .. tostring(e)) end end)()
;(function() local ok, e = pcall(function()
-- Frost Farm EXT2: định vị (ESP) nhiều loại, cửa hàng mua trực tiếp (học lệnh mua từ 1 lần mua tay), tự lưu cài đặt.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext, trước UI, bọc trong pcall.
-- Không có dữ liệu remote mua hàng trong kho: Shop chỉ gọi lệnh mà chính bạn đã mua tay (học mẫu), không tự bịa tên remote.
State.AutoDodge, State.SafeMode, State.ESP, State.FruitESP = false, false, false, false
local ESP_KEYS = {"EspMob", "EspBoss", "EspPlayer", "EspNpc", "EspFruit", "EspChest", "EspHp", "EspGlow"}
for _, k in ipairs(ESP_KEYS) do
	State[k] = (k == "EspHp" or k == "EspGlow")
	SAVE_ST[#SAVE_ST + 1] = k
end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" and type(saved.st) == "table" then
		for _, k in ipairs(ESP_KEYS) do
			if type(saved.st[k]) == "boolean" then State[k] = saved.st[k] end
		end
	end
end

-- Tự lưu cài đặt mỗi 20 giây (đã bỏ nút Lưu/Nạp)
task.spawn(function()
	while Alive do
		task.wait(20)
		pcall(saveSettings)
	end
end)

-- ===== Định vị (ESP) =====
local Esp = {count = {}}
Run.esp = Esp
local espTags, espHl = {}, {}
local ESP_COL = {
	mob = Color3.fromRGB(255, 176, 96), boss = Color3.fromRGB(255, 96, 116), player = Color3.fromRGB(116, 222, 255),
	npc = Color3.fromRGB(156, 255, 176), fruit = Color3.fromRGB(255, 226, 150), chest = Color3.fromRGB(255, 190, 250),
}
local function dropTag(inst)
	local e = espTags[inst]
	if e then
		pcall(function() e.gui:Destroy() end)
		espTags[inst] = nil
	end
end
local function dropGlow(inst)
	local h = espHl[inst]
	if h then
		pcall(function() h:Destroy() end)
		espHl[inst] = nil
	end
end
local function dropAll()
	local a = {}
	for inst in pairs(espTags) do a[#a + 1] = inst end
	for _, inst in ipairs(a) do dropTag(inst) end
	a = {}
	for inst in pairs(espHl) do a[#a + 1] = inst end
	for _, inst in ipairs(a) do dropGlow(inst) end
end
local function charOfPlayer(pl)
	local cs = workspace:FindFirstChild("Characters")
	return (cs and cs:FindFirstChild(pl.Name)) or pl.Character
end

local npcCache, npcAt = {}, -math.huge
local function refreshNpcCache()
	npcAt = os.clock()
	local list = {}
	local folder = workspace:FindFirstChild("NPCs", true) or NPCFolder
	if folder then
		local function addModel(d)
			if d:IsA("Model") then
				local r = rootOf(d)
				if r and #list < 150 then list[#list + 1] = {model = d, root = r} end
			end
		end
		for _, d in ipairs(folder:GetChildren()) do
			addModel(d)
			if d:IsA("Folder") then
				for _, d2 in ipairs(d:GetChildren()) do addModel(d2) end
			end
		end
	end
	npcCache = list
end

-- Rương: khớp theo tên chứa "chest"/"rương". CHƯA KIỂM CHỨNG tên thật của game.
local chestSet, chestScanned = setmetatable({}, {__mode = "k"}), false
local function chestNode(inst)
	if not (inst:IsA("Model") or inst:IsA("BasePart")) then return nil end
	local n = string.lower(inst.Name)
	if not (string.find(n, "chest", 1, true) or string.find(n, "rương", 1, true)) then return nil end
	if inst:IsA("BasePart") then
		local m = inst:FindFirstAncestorOfClass("Model")
		if m and string.find(string.lower(m.Name), "chest", 1, true) then return m end
	end
	return inst
end
local function scanChests()
	chestScanned = true
	task.spawn(function()
		local n = 0
		for _, inst in ipairs(workspace:GetDescendants()) do
			n = n + 1
			if n % 2000 == 0 then task.wait() end
			local node = chestNode(inst)
			if node then chestSet[node] = true end
		end
	end)
end
bind(workspace.DescendantAdded, function(inst)
	if State.EspChest then
		pcall(function()
			local node = chestNode(inst)
			if node then chestSet[node] = true end
		end)
	end
end)

local function espPut(keep, inst, root, line1, line2, color)
	keep[inst] = true
	local e = espTags[inst]
	if not e or not e.gui.Parent then
		if e then pcall(function() e.gui:Destroy() end) end
		local bb = mk("BillboardGui", {Name = "DinhVi", Size = UDim2.fromOffset(190, 36), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 3.2, 0), Adornee = root, ResetOnSpawn = false}, gui)
		local lb = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextColor3 = color, TextStrokeTransparency = 0.35,
			TextStrokeColor3 = Color3.new(0, 0, 0), Font = Enum.Font.GothamBold, TextSize = 12}, bb)
		e = {gui = bb, label = lb}
		espTags[inst] = e
	end
	e.gui.Adornee = root
	e.label.TextColor3 = color
	e.label.Text = line1 .. "\n" .. line2
end

local function espUpdate()
	local me = hrp()
	local want = State.EspMob or State.EspBoss or State.EspPlayer or State.EspNpc or State.EspFruit or State.EspChest
	if not (me and want) then
		dropAll()
		Esp.count = {}
		return
	end
	local pos, range = me.Position, Config.EspRange
	local keep, glow = {}, {}
	local count = {mob = 0, boss = 0, player = 0, npc = 0, fruit = 0, chest = 0}
	local function consider(kind, inst, root, line1, ratio, maxRange)
		local d = (root.Position - pos).Magnitude
		if d > maxRange then return end
		count[kind] = count[kind] + 1
		if count[kind] > Config.EspMax then return end
		local line2 = string.format("%dm", math.floor(d))
		if ratio and State.EspHp then line2 = string.format("%d%% máu  ·  %s", math.floor(ratio * 100 + 0.5), line2) end
		espPut(keep, inst, root, line1, line2, ESP_COL[kind])
		glow[#glow + 1] = {inst = inst, color = ESP_COL[kind], d = d}
	end
	if State.EspMob or State.EspBoss then
		for m in pairs(mobs) do
			if alive(m) then
				local boss = isBoss(m)
				if (boss and State.EspBoss) or (not boss and State.EspMob) then
					local h = m:FindFirstChildOfClass("Humanoid")
					local ratio = (h and h.MaxHealth > 0) and (h.Health / h.MaxHealth) or nil
					local line1 = boss and ("BOSS  " .. m.Name) or string.format("%s  Cấp %s", m.Name, tostring(mobLevel(m) or "?"))
					consider(boss and "boss" or "mob", m, rootOf(m), line1, ratio, boss and range * 2 or range)
				end
			end
		end
	end
	if State.EspPlayer then
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= lp then
				local c = charOfPlayer(pl)
				local r = c and c:FindFirstChild("HumanoidRootPart")
				if r then
					local h = c:FindFirstChildOfClass("Humanoid")
					local lvObj = pl:FindFirstChild("Level")
					local lv = (lvObj and lvObj:IsA("ValueBase")) and lvObj.Value or "?"
					local ratio = (h and h.MaxHealth > 0) and (h.Health / h.MaxHealth) or nil
					consider("player", c, r, string.format("%s  Cấp %s", pl.DisplayName, tostring(lv)), ratio, range * 1.5)
				end
			end
		end
	end
	if State.EspNpc then
		if os.clock() - npcAt > 3 then refreshNpcCache() end
		for _, n in ipairs(npcCache) do
			if n.model.Parent and n.root.Parent then consider("npc", n.model, n.root, "NPC  " .. n.model.Name, nil, range) end
		end
	end
	if State.EspFruit then
		if not fruitCacheReady then buildFruitCache() end
		for node in pairs(fruitCandidates) do
			if node and node.Parent then
				local root = fruitRoot(node)
				if root then consider("fruit", node, root, "TRÁI  " .. node.Name, nil, range * 2) end
			end
		end
	end
	if State.EspChest then
		if not chestScanned then scanChests() end
		for node in pairs(chestSet) do
			if node and node.Parent then
				local root = node:IsA("BasePart") and node or rootOf(node) or node:FindFirstChildWhichIsA("BasePart", true)
				if root then consider("chest", node, root, "RƯƠNG  " .. node.Name, nil, range) end
			end
		end
	end
	local stale = {}
	for inst in pairs(espTags) do
		if not keep[inst] then stale[#stale + 1] = inst end
	end
	for _, inst in ipairs(stale) do dropTag(inst) end
	local gkeep = {}
	if State.EspGlow then
		table.sort(glow, function(a, b) return a.d < b.d end)
		for i = 1, math.min(#glow, 20) do
			local g = glow[i]
			gkeep[g.inst] = true
			local h = espHl[g.inst]
			if not h or not h.Parent then
				if h then pcall(function() h:Destroy() end) end
				h = mk("Highlight", {FillColor = g.color, OutlineColor = g.color, FillTransparency = 0.82, OutlineTransparency = 0.1,
					DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Adornee = g.inst}, gui)
				espHl[g.inst] = h
			end
		end
	end
	local gstale = {}
	for inst in pairs(espHl) do
		if not gkeep[inst] then gstale[#gstale + 1] = inst end
	end
	for _, inst in ipairs(gstale) do dropGlow(inst) end
	Esp.count = count
end
task.spawn(function()
	while Alive do
		pcall(espUpdate)
		task.wait(0.35)
	end
end)

-- ===== Cửa hàng: danh sách hàng đọc từ dữ liệu game + lệnh mua học từ lần mua tay =====
local Shop = {catalog = {}, learning = false, rec = {}, tpl = nil, tplText = "Chưa học cách mua", last = "chưa mua lần nào", scanned = false, scanInfo = "chưa quét"}
Run.shop = Shop
local SHOP_MOD = {"shop", "store", "item", "product", "merchant", "weapon", "sword", "gun", "fruit", "accessor", "style", "stock"}
local PRICE_KEYS = {price = true, cost = true, beli = true, fragments = true, robux = true, gems = true, money = true, gold = true, coins = true, cash = true}
local BUY_WORDS = {"buy", "purchase", "shop", "store"}
local SPAM = {SkillState = true, FX = true, ShowDamageCounter = true, ShowDamage = true, ShowDamage1 = true, ShowDamageCombat = true,
	ShowDamageDark = true, GeppoEffect = true, DashEffectEvent = true, ToolEvents = true}

local function serShort(v, d)
	local t = typeof(v)
	if t == "string" then return '"' .. string.sub(v, 1, 40) .. '"' end
	if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
	if t == "Instance" then return "<" .. v.Name .. ">" end
	if t == "table" then
		if d >= 2 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 6 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. serShort(x, d + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. t .. ">"
end
local function argsText(args, n)
	local parts = {}
	for i = 1, n do parts[i] = serShort(args[i], 0) end
	return table.concat(parts, ", ")
end

function Shop.scan()
	local out, seen, n = {}, {}, 0
	local function walk(t, cat, key, depth)
		if depth > 5 or n > 600 or seen[t] then return end
		seen[t] = true
		local price, cur
		for k, v in pairs(t) do
			if type(k) == "string" and type(v) == "number" and PRICE_KEYS[string.lower(k)] then
				price, cur = v, k
				break
			end
		end
		if price then
			local name = (type(t.Name) == "string" and t.Name) or (type(t.DisplayName) == "string" and t.DisplayName) or (type(key) == "string" and key) or nil
			if name then
				n = n + 1
				out[#out + 1] = {name = name, key = (type(key) == "string") and key or name, price = price, cur = cur, cat = cat}
			end
		end
		for k, v in pairs(t) do
			if type(v) == "table" then walk(v, cat, k, depth + 1) end
		end
	end
	local modules = 0
	for _, inst in ipairs(RS:GetDescendants()) do
		if inst:IsA("ModuleScript") then
			local nm = string.lower(inst.Name)
			for _, kw in ipairs(SHOP_MOD) do
				if string.find(nm, kw, 1, true) then
					modules = modules + 1
					local ok, data = pcall(require, inst)
					if ok and type(data) == "table" then walk(data, inst.Name, inst.Name, 0) end
					break
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.cat ~= b.cat then return a.cat < b.cat end
		if a.price ~= b.price then return a.price < b.price end
		return a.name < b.name
	end)
	Shop.catalog, Shop.scanned = out, true
	Shop.scanInfo = string.format("đã đọc %d module dữ liệu, tìm được %d món có giá", modules, #out)
	return #out
end

if hookmetamethod and getnamecallmethod then
	local oldShop
	oldShop = hookmetamethod(game, "__namecall", function(self, ...)
		if Shop.learning and Alive and typeof(self) == "Instance" then
			local method = getnamecallmethod()
			if (method == "FireServer" or method == "InvokeServer") and not (checkcaller and checkcaller()) then
				local okn, nm = pcall(function() return self.Name end)
				local okp, parent = pcall(function() return self.Parent end)
				if okn and okp and not SPAM[nm] and not (parent and parent:IsA("Tool")) then
					local pk = table.pack(...)
					Shop.rec[#Shop.rec + 1] = {remote = self, method = method, args = pk, n = pk.n}
					if #Shop.rec > 40 then table.remove(Shop.rec, 1) end
				end
			end
		end
		return oldShop(self, ...)
	end)
end

function Shop.startLearn()
	Shop.rec = {}
	Shop.learning = true
	Shop.tplText = "Đang học: hãy mua 1 món bằng tay trong game, rồi tắt 'Học cách mua'"
	local mine = Shop.rec
	task.delay(120, function()
		if Shop.learning and Shop.rec == mine then Shop.finishLearn() end
	end)
end

local function collect(args, n)
	local out = {}
	local function walk(t, path, depth)
		for k, v in pairs(t) do
			local p = table.clone(path)
			p[#p + 1] = k
			if type(v) == "string" then
				out[#out + 1] = {path = p, value = v}
			elseif type(v) == "table" and depth < 3 then
				walk(v, p, depth + 1)
			end
		end
	end
	local top = {}
	for i = 1, n do top[i] = args[i] end
	walk(top, {}, 0)
	return out
end

function Shop.finishLearn()
	Shop.learning = false
	local rec = Shop.rec
	local pick
	for _, r in ipairs(rec) do
		local blob = string.lower(r.remote.Name .. " " .. argsText(r.args, r.n))
		for _, kw in ipairs(BUY_WORDS) do
			if string.find(blob, kw, 1, true) then
				pick = r
				break
			end
		end
		if pick then break end
	end
	if not pick and #rec > 0 and #rec <= 3 then pick = rec[#rec] end
	if not pick then
		Shop.tpl = nil
		Shop.tplText = (#rec == 0) and "Chưa bắt được lệnh nào: bật 'Học cách mua' rồi mua 1 món bằng tay"
			or string.format("Bắt được %d lệnh nhưng không lệnh nào giống lệnh mua, thử học lại chỉ với 1 lần mua", #rec)
		return false
	end
	local byName, byKey = {}, {}
	for _, it in ipairs(Shop.catalog) do
		byName[string.lower(it.name)] = it
		byKey[string.lower(it.key)] = it
	end
	local strings = collect(pick.args, pick.n)
	local chosen, field, matched
	for _, s in ipairs(strings) do
		local low = string.lower(s.value)
		if byKey[low] then
			chosen, field, matched = s, "key", true
			break
		end
		if byName[low] then
			chosen, field, matched = s, "name", true
			break
		end
	end
	if not chosen and #strings > 0 then chosen, field, matched = strings[#strings], "key", false end
	local copy = {}
	for i = 1, pick.n do copy[i] = deepCopy(pick.args[i]) end
	Shop.tpl = {remote = pick.remote, method = pick.method, args = copy, n = pick.n, path = chosen and chosen.path or nil, field = field}
	local head = string.format("%s:%s(%s)", pick.remote.Name, pick.method, argsText(pick.args, pick.n))
	if not chosen then
		Shop.tplText = "Đã học " .. head .. "\nLệnh này không có tên món dạng chữ để thay (có thể dùng mã số), chưa mua được món khác"
	else
		Shop.tplText = string.format("Đã học %s\nTham số món hàng: \"%s\" (%s)", head, chosen.value, matched and "khớp danh sách hàng" or "đoán theo chuỗi cuối, chưa kiểm chứng")
	end
	return true
end

function Shop.buy(item)
	local t = Shop.tpl
	if not t then return false, "Chưa học cách mua: bật 'Học cách mua' rồi mua 1 món bằng tay" end
	if not t.path then return false, "Lệnh đã học không có tên món để thay" end
	if not (t.remote and t.remote.Parent) then return false, "Remote mua không còn tồn tại" end
	local args = {}
	for i = 1, t.n do args[i] = deepCopy(t.args[i]) end
	local cur = args
	for i = 1, #t.path - 1 do
		cur = cur[t.path[i]]
		if type(cur) ~= "table" then return false, "Cấu trúc lệnh đã đổi" end
	end
	cur[t.path[#t.path]] = item[t.field] or item.key
	local ok, res = pcall(function()
		if t.method == "InvokeServer" then return t.remote:InvokeServer(table.unpack(args, 1, t.n)) end
		t.remote:FireServer(table.unpack(args, 1, t.n))
		return "đã gửi"
	end)
	Shop.last = ok and ("Mua " .. item.name .. ": phản hồi " .. serShort(res, 0)) or ("Lỗi: " .. tostring(res))
	return ok, Shop.last
end

end) if not ok then warn("[Cày Tuyết] frostfarm_ext2.lua lỗi chạy: " .. tostring(e)) end end)()
;(function() local ok, e = pcall(function()
-- Frost Farm EXT3: nhịp đòn cố định 0,10s, vòng farm gom quái nhanh hơn, học NPC quest, tự thoát kẹt, tự nhặt trái.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext2, trước UI. Ghi đè attack và farmStep của ext (bản trong ext trở thành dự phòng khi ext3 lỗi).
local Fly = Run.fly
if not Fly then error("thiếu frostfarm_ext (Run.fly)") end

Config.HitGap = 0.10     -- nhịp đòn cố định, giây
State.FixedRate, State.PaceAdapt, State.AutoFruit = true, false, false
SAVE_CFG[#SAVE_CFG + 1] = "HitGap"
for _, k in ipairs({"FixedRate", "PaceAdapt", "AutoFruit"}) do SAVE_ST[#SAVE_ST + 1] = k end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.cfg) == "table" and type(saved.cfg.HitGap) == "number" then Config.HitGap = saved.cfg.HitGap end
		if type(saved.st) == "table" then
			for _, k in ipairs({"FixedRate", "PaceAdapt", "AutoFruit"}) do
				if type(saved.st[k]) == "boolean" then State[k] = saved.st[k] end
			end
		end
	end
end
Config.HitGap = math.clamp(Config.HitGap, 0.05, 0.5)
Run.t0, Run.farmSecs, Run.questDone, Run.fruitTaken = os.clock(), 0, 0, 0

-- ===== Bay (bản sao nhỏ dùng chung trạng thái Run.fly với ext) =====
local function flySpeed() return math.clamp(Config.FlySpeed * Fly.scale, 120, 1000) end
local function notePull()
	local now = os.clock()
	if now - Fly.lastPull > 6 then Fly.pulls = 0 end
	Fly.lastPull = now
	Fly.pulls = Fly.pulls + 1
	if Fly.pulls >= 3 then
		Fly.pulls = 0
		Fly.scale = math.max(0.3, Fly.scale * 0.75)
		Run.pendingToast = "Server kéo lại, giảm tốc bay còn " .. math.floor(flySpeed()) .. " studs/giây"
	end
end
local function stepFlight(me, goal, dt)
	local pos = me.Position
	if Fly.last and (pos - Fly.last).Magnitude > 40 then notePull() end
	local delta = goal.Position - pos
	local dist = delta.Magnitude
	local step = flySpeed() * math.clamp(dt, 0.001, 0.05)
	local nextPos = (dist <= step or dist < 0.05) and goal.Position or (pos + delta / dist * step)
	me.AssemblyLinearVelocity = Vector3.zero
	me.CFrame = CFrame.new(nextPos) * goal.Rotation
	Fly.last = nextPos
	return dist
end

-- ===== Đòn đánh: nhịp cố định (mặc định 0,10s, bỏ qua thời gian hồi game báo) hoặc chế độ thích ứng =====
attack = function()
	local now = os.clock()
	if now < nextHit then return end
	local tool = heldTool() or equipCombat()
	if not tool or tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return end
	hookToolConfig(tool)
	local fixed = State.FixedRate
	local gap = math.max(Config.AttackInterval, Config.DefaultM1Gap)
	if tool.Name == "Combat" then
		local remote = tool:FindFirstChild("RemoteEvent")
		if not remote then return end
		combo = combo % 4 + 1
		remote:FireServer(M1.name, combo)
		if not fixed then
			if M1.gaps then
				local reported = tonumber(M1.gaps[combo] or M1.gaps[1])
				if reported and reported > 0 then gap = math.max(Config.AttackInterval, reported) end
			end
			if combo == 4 and Config.UseComboGap and M1.comboGap then
				gap = math.max(Config.AttackInterval, gap + math.max(0, tonumber(M1.comboGap) or 0))
			end
		end
	else
		pcall(function() tool:Activate() end)
	end
	Run.fired = Run.fired + 1
	if Run.fired < Run.paceFired then Run.paceFired, Run.paceLanded = Run.fired, Run.landed end
	if State.PaceAdapt and Run.fired - Run.paceFired >= 20 then
		local rate = (Run.landed - Run.paceLanded) / math.max(1, Run.fired - Run.paceFired)
		local lowRate, maxPace = fixed and 0.35 or 0.65, fixed and 3 or 1.25
		if rate < lowRate then
			Run.pace = math.min(maxPace, math.max(1, Run.pace) * 1.08)
		elseif (not fixed) and rate >= 0.9 and State.Turbo then
			Run.pace = math.max(Config.TurboFloor, Run.pace * 0.96)
		elseif Run.pace > 1 then
			Run.pace = math.max(1, Run.pace * 0.9)
		elseif Run.pace < 1 and rate < 0.8 then
			Run.pace = math.min(1, Run.pace * 1.04)
		end
		Run.paceFired, Run.paceLanded = Run.fired, Run.landed
	end
	if fixed then
		Run.attackGap = math.max(0.05, Config.HitGap * (State.PaceAdapt and Run.pace or 1))
	else
		local floorPace = State.Turbo and Config.TurboFloor or 1
		Run.attackGap = math.max(0.08, gap * math.max(floorPace, State.PaceAdapt and Run.pace or 1))
	end
	nextHit = now + Run.attackGap
end

-- ===== Vòng farm: gom lại quái mỗi 0,12s, chỉ đánh khi đã tới gần =====
farmStep = function()
	Fly.farmCo = coroutine.running()
	Fly.last = nil
	local me, h = hrp(), hum()
	if not (me and h) or h.Health <= 0 then task.wait(1) return end
	local mob, name, why = chooseTarget()
	if not mob then
		if not (name and travelToType(name)) then
			setStatus(why or "Không có mục tiêu")
			task.wait(0.3)
		end
		return
	end
	if name ~= currentType then currentType = name end
	if State.Quest then
		Q.ensure(name)
		if Q.busy then
			setStatus("Đang nhận nhiệm vụ")
			task.wait(0.1)
			return
		end
	end
	if State.Bring and State.Sweep and sweepForMobs(name, mob) then return end

	local er, eh = rootOf(mob), mob:FindFirstChildOfClass("Humanoid")
	if not er then return end
	local look = er.CFrame.LookVector
	local standDir = Vector3.new(-look.X, 0, -look.Z)
	if standDir.Magnitude < 0.1 then
		standDir = Vector3.new(me.Position.X - er.Position.X, 0, me.Position.Z - er.Position.Z)
	end
	standDir = standDir.Magnitude > 0.1 and standDir.Unit or Vector3.new(0, 0, 1)
	local bringAnchor = packCenter(mob, name) or er.Position
	local function place()
		local base = er.Position
		if State.Bring and Run.bring.moved == 0 then
			local off = Vector3.new(bringAnchor.X - base.X, 0, bringAnchor.Z - base.Z)
			if off.Magnitude > 6 then off = off.Unit * 6 end
			base = base + off
		end
		return CFrame.lookAt(base + standDir * Run.reach + Vector3.new(0, Config.FarmHeight, 0), er.Position)
	end
	local lastStepT = os.clock()
	local function moveToFarmPose(desired)
		local current = hrp()
		if not current then return end
		local t = os.clock()
		local dt = t - lastStepT
		lastStepT = t
		stepFlight(current, desired, dt)
	end

	local dist = (er.Position - me.Position).Magnitude
	if dist > Config.FarArea then
		setStatus("Bay tới " .. name)
		if not reach(er.Position + Vector3.new(0, Config.FarmHeight, 0)) then
			if not State.Farm then return end
			blacklist[mob] = os.clock() + 20
			if Run.tpFails >= 3 and Config.Mode == "Level" then
				markUnreachable(name, 90, "không tới được (server kéo lại)")
				Run.tpFails = 0
			end
			return
		end
		lastStepT = os.clock()
	end

	setTargetHighlight(mob)
	local rev, probing = Run.rev, false
	if Run.reach > Config.FarmDist then Run.reach = Config.FarmDist end
	local t0 = os.clock()
	local lastBring, lastHp, lastHit, lastAdj = 0, eh and eh.Health or 0, t0, t0
	while Alive and State.Farm and Run.rev == rev and alive(mob) and os.clock() - t0 < Config.KillTimeout do
		me, h = hrp(), hum()
		if not me or not h or h.Health <= 0 then break end
		local now = os.clock()
		er = rootOf(mob)
		if not er then break end
		moveToFarmPose(place())

		if State.Bring and now - lastBring > 0.12 then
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

		local gap = (er.Position - me.Position).Magnitude
		local near = gap <= Run.reach + Config.FarmHeight + 8
		if not near then
			lastHit = now
			setStatus("Bay tới " .. name)
		else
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
			if now - lastHit > Config.StuckTime + (State.AutoReach and 3 or 0) then
				blacklist[mob] = now + 30
				break
			end
			setStatus(string.format("Đánh %s (cấp %s)", name, tostring(mobLevel(mob) or "?")))
			attack()
			local v = er.Position - me.Position
			if v.Magnitude > 0.1 then
				for key, on in pairs(State.Skill) do
					if on and skillReady(key) then task.spawn(playSkill, key, v.Unit) end
				end
			end
		end
		task.wait()
	end
	Fly.last = nil
	setTargetHighlight(nil)
	if probing and lastHit <= lastAdj and Run.goodReach > 0 then Run.reach = Run.goodReach end
	if not alive(mob) then
		Run.kills = Run.kills + 1
	elseif State.Farm and os.clock() - t0 >= Config.KillTimeout then
		blacklist[mob] = os.clock() + 30
	end
end

-- Xin quyền vật lý thường xuyên hơn khi đang gom (2 giây/lần); không đổi kích thước quái
task.spawn(function()
	while Alive do
		if State.Farm and State.Bring then
			pcall(function()
				if sethiddenproperty then
					sethiddenproperty(lp, "SimulationRadius", 1e9)
					sethiddenproperty(lp, "MaximumSimulationRadius", 1e9)
				end
				if setsimulationradius then setsimulationradius(1e9, 1e9) end
			end)
		end
		task.wait(2)
	end
end)

-- ===== Thống kê phiên, nhiệm vụ xong, tự thoát kẹt =====
task.spawn(function()
	local lastKills, lastT = Run.kills, os.clock()
	while Alive do
		task.wait(1)
		if State.Farm then
			Run.farmSecs = Run.farmSecs + 1
			if Run.kills ~= lastKills then
				lastKills, lastT = Run.kills, os.clock()
			elseif os.clock() - lastT > 60 then
				if currentType then Unreach[currentType] = os.clock() + 45 end
				currentType = nil
				Run.rev = Run.rev + 1
				Q.nextTry = 0
				Run.pendingToast = "Kẹt 60 giây không hạ được quái: đổi mục tiêu"
				lastT = os.clock()
			end
		else
			lastKills, lastT = Run.kills, os.clock()
		end
	end
end)
do
	local qe = Remotes:FindFirstChild("QuestEvent")
	if qe and qe:IsA("RemoteEvent") then
		bind(qe.OnClientEvent, function(kind)
			if kind == "Complete" then Run.questDone = Run.questDone + 1 end
		end)
	end
end

-- ===== Học vị trí NPC quest từ lần bạn nhận quest bằng tay (lưu CayTuyet_npc.json) =====
local NPC_FILE = "CayTuyet_npc.json"
local function saveNpc()
	if not writefile then return end
	local d = {}
	for k, p in pairs(Q.npc) do d[k] = {p.X, p.Y, p.Z} end
	pcall(writefile, NPC_FILE, HttpService:JSONEncode(d))
end
do
	local okN, d = pcall(function()
		if isfile and readfile and isfile(NPC_FILE) then return HttpService:JSONDecode(readfile(NPC_FILE)) end
	end)
	if okN and type(d) == "table" then
		for k, a in pairs(d) do
			if type(k) == "string" and type(a) == "table" and type(a[1]) == "number" and type(a[2]) == "number" and type(a[3]) == "number" and Q.npc[k] == nil then
				Q.npc[k] = Vector3.new(a[1], a[2], a[3])
			end
		end
	end
end
if hookmetamethod and getnamecallmethod then
	local oldQ
	oldQ = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if Alive and R.QuestRequest and self == R.QuestRequest and method == "InvokeServer" and not (checkcaller and checkcaller()) then
			local a, b = ...
			if a == "StartQuest" and type(b) == "table" and type(b.Table) == "string" and Q.npc[b.Table] == nil then
				local me = hrp()   -- hrp() gọi FindFirstChild (namecall) nên phải đặt lại phương thức gốc trước khi gọi hàm gốc
				if me then
					Q.npc[b.Table] = me.Position
					Run.pendingToast = "Đã học vị trí NPC quest " .. b.Table
					task.defer(saveNpc)
				end
				if setnamecallmethod then pcall(setnamecallmethod, method) end
			end
		end
		return oldQ(self, ...)
	end)
end

-- ===== Tự nhặt trái cây (THỬ NGHIỆM, chưa kiểm chứng cách game cho nhặt): dịch tới, bấm ProximityPrompt hoặc chạm =====
local fruitTried = setmetatable({}, {__mode = "k"})
task.spawn(function()
	while Alive do
		task.wait(1.5)
		if State.AutoFruit and hrp() then
			pcall(function()
				if not fruitCacheReady then buildFruitCache() end
				local me = hrp()
				local best, bd, broot
				for node in pairs(fruitCandidates) do
					if node and node.Parent and (fruitTried[node] or 0) < os.clock() then
						local root = fruitRoot(node)
						if root then
							local d = (root.Position - me.Position).Magnitude
							if d <= Config.EspRange * 2 and (not bd or d < bd) then best, bd, broot = node, d, root end
						end
					end
				end
				if best then
					fruitTried[best] = os.clock() + 15
					Run.pendingToast = "Đang nhặt trái: " .. best.Name
					if reach(broot.Position + Vector3.new(0, 3, 0)) then
						task.wait(0.2)
						local prompt = best:FindFirstChildWhichIsA("ProximityPrompt", true)
						if prompt and fireproximityprompt then
							pcall(fireproximityprompt, prompt)
						elseif firetouchinterest and hrp() then
							pcall(function()
								firetouchinterest(hrp(), broot, 0)
								task.wait(0.1)
								firetouchinterest(hrp(), broot, 1)
							end)
						end
						Run.fruitTaken = Run.fruitTaken + 1
					end
				end
			end)
		end
	end
end)

end) if not ok then warn("[Cày Tuyết] frostfarm_ext3.lua lỗi chạy: " .. tostring(e)) end end)()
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
;(function() local ok, e = pcall(function()
-- Frost Farm EXT5: học và phát lại đòn RegisterAttack/RegisterHit của chính game, chống chết, nhịp đánh mặc định 0,50s, ghi nhật ký remote lạ.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext4, trước UI.
-- Dữ liệu ProjectRemastered_Data.json chỉ có TÊN remote/module, KHÔNG có tham số gọi hay mã nguồn: nên đòn đánh được HỌC từ lần đánh tay, không tự bịa tham số.
local Guard = Run.guard
local function glog(msg)
	local line = os.date("%H:%M:%S") .. "  " .. msg
	if Guard then
		Guard.last = msg
		Guard.log[#Guard.log + 1] = line
		if #Guard.log > 60 then table.remove(Guard.log, 1) end
	end
	if appendfile then pcall(appendfile, "CayTuyet_baove.log", line .. "\n") end
end
local function short(v, d)
	local t = typeof(v)
	if t == "string" then return '"' .. string.sub(v, 1, 40) .. '"' end
	if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
	if t == "Instance" then return "<" .. v.ClassName .. " " .. v.Name .. ">" end
	if t == "table" then
		if d >= 3 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 8 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. short(x, d + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. t .. ">"
end
local function packText(pk)
	local parts = {}
	for i = 1, pk.n do parts[i] = short(pk[i], 0) end
	return table.concat(parts, ", ")
end

-- ===== Cấu hình: nhịp đánh mặc định 0,50s =====
Config.GapSet = 0.50
State.AntiDeath, State.UseLearned = true, false
SAVE_CFG[#SAVE_CFG + 1] = "GapSet"
SAVE_ST[#SAVE_ST + 1] = "AntiDeath"
SAVE_ST[#SAVE_ST + 1] = "UseLearned"
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.cfg) == "table" and type(saved.cfg.GapSet) == "number" then Config.GapSet = saved.cfg.GapSet end
		if type(saved.st) == "table" then
			if type(saved.st.AntiDeath) == "boolean" then State.AntiDeath = saved.st.AntiDeath end
			if type(saved.st.UseLearned) == "boolean" then State.UseLearned = saved.st.UseLearned end
		end
	end
end
Config.GapSet = math.clamp(Config.GapSet, 0.05, 0.5)
Config.HitGap = Config.GapSet

-- ===== Học đòn đánh: bắt RegisterAttack + RegisterHit khi bạn tự đánh 1 con quái; theo dõi remote lạ =====
local Learn = {learning = false, atk = nil, hit = nil, note = "Chưa học đòn đánh"}
Run.learn = Learn
local WATCH = {Checker_ = true, Debug = true, Debug1 = true, TestingEvent = true, AdminCommand = true, KickPlayer = true,
	ShutdownVIPServer = true, TeleportAdmin = true, RaidsChecker_ = true}
local watchCount = {}
if hookmetamethod and getnamecallmethod then
	local oldL
	oldL = hookmetamethod(game, "__namecall", function(self, ...)
		if Alive then
			local method = getnamecallmethod()
			if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
				local nm = self.Name
				if Learn.learning and (nm == "RegisterAttack" or nm == "RegisterHit") and not (checkcaller and checkcaller()) then
					local pk = table.pack(...)
					if nm == "RegisterAttack" then
						Learn.atk, Learn.hit = {remote = self, args = pk}, nil
						Learn.note = "Mới bắt được RegisterAttack, hãy đánh trúng quái"
					elseif Learn.atk and not Learn.hit then
						Learn.hit = {remote = self, args = pk}
						Learn.note = "Đã học RegisterAttack + RegisterHit, tắt học rồi bật dùng đòn đã học"
						glog("Học đòn: RegisterAttack(" .. packText(Learn.atk.args) .. ") | RegisterHit(" .. packText(pk) .. ")")
					end
				elseif WATCH[nm] and not (checkcaller and checkcaller()) then
					watchCount[nm] = (watchCount[nm] or 0) + 1
					if watchCount[nm] <= 3 then glog("Game gọi " .. nm .. ":" .. method .. "(" .. packText(table.pack(...)) .. ")") end
				end
			end
		end
		return oldL(self, ...)
	end)
end
-- Sự kiện server gửi xuống client có tên liên quan kick/tắt server: chỉ ghi nhật ký, không can thiệp
for _, nm in ipairs({"KickPlayer", "ShutdownVIPServer", "StartShutdownCountdown"}) do
	local r = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net") and RS.Modules.Net:FindFirstChild("RE") and RS.Modules.Net.RE:FindFirstChild(nm)
	if r and r:IsA("RemoteEvent") then
		bind(r.OnClientEvent, function(...) glog("Server gửi sự kiện " .. nm .. "(" .. packText(table.pack(...)) .. ")") end)
	end
end

-- Thay các Instance thuộc quái cũ trong tham số đã học bằng bộ phận cùng tên của quái mục tiêu hiện tại
local function subst(v, mob, depth)
	if typeof(v) == "Instance" then
		if v:IsDescendantOf(EnemiesFolder) then
			if v:IsA("Model") then return mob end
			return mob:FindFirstChild(v.Name, true) or rootOf(mob) or v
		end
		return v
	elseif type(v) == "table" and depth < 4 then
		local out = {}
		for k, x in pairs(v) do out[k] = subst(x, mob, depth + 1) end
		return out
	end
	return v
end
local function replay(rec, mob)
	local args = {}
	for i = 1, rec.args.n do args[i] = subst(rec.args[i], mob, 0) end
	return pcall(function() rec.remote:FireServer(table.unpack(args, 1, rec.args.n)) end)
end

local origHL = setTargetHighlight
setTargetHighlight = function(m)
	Run.curTarget = m
	return origHL(m)
end

local prevAttack = attack
attack = function()
	if not (State.UseLearned and Learn.atk and Learn.hit and Learn.atk.remote.Parent and Learn.hit.remote.Parent) then return prevAttack() end
	local now = os.clock()
	if now < nextHit then return end
	local mob = Run.curTarget
	if not mob or not alive(mob) then return end
	if not (heldTool() or equipCombat()) then return end
	replay(Learn.atk, mob)
	replay(Learn.hit, mob)
	Run.fired = Run.fired + 1
	Run.attackGap = math.max(0.05, Config.HitGap * (1 + (math.random() * 2 - 1) * (Config.Jitter or 0)))
	nextHit = now + Run.attackGap
end

-- ===== Chống chết: máu dưới 35% thì bay lên cao 300 studs, đứng yên chờ hồi đến 80% (tối đa 60 giây) rồi cày tiếp =====
task.spawn(function()
	local holding, resumeFarm = false, false
	while Alive do
		task.wait(0.15)
		local h, me = hum(), hrp()
		if h and me and h.MaxHealth > 0 then
			local ratio = h.Health / h.MaxHealth
			if not holding and State.AntiDeath and State.Farm and h.Health > 0 and ratio < 0.35 then
				holding, resumeFarm = true, true
				Run.holdUntil = os.clock() + 60
				State.Farm = false
				Run.rev = Run.rev + 1
				me.CFrame = me.CFrame + Vector3.new(0, 300, 0)
				me.AssemblyLinearVelocity = Vector3.zero
				me.Anchored = true
				setStatus("Máu thấp, chờ hồi máu trên cao")
				Run.pendingToast = "Máu thấp: lên cao chờ hồi máu"
			elseif holding and (h.Health <= 0 or ratio >= 0.8 or os.clock() > Run.holdUntil) then
				holding = false
				me.Anchored = false
				if resumeFarm and h.Health > 0 and not State.Farm then
					State.Farm = true
					currentType = nil
					Run.rev = Run.rev + 1
				end
				resumeFarm = false
			end
		end
	end
end)

end) if not ok then warn("[Cày Tuyết] frostfarm_ext5.lua lỗi chạy: " .. tostring(e)) end end)()
;(function() local ok, e = pcall(function()
-- Frost Farm EXT6: gom quái bám giữ mỗi khung hình, luân phiên vũ khí, tốc độ đánh theo đòn/giây, siêu giảm lag.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext5, trước UI.
-- Ghi chú: "Nhịp đánh 0,5" trước đây là 0,5 GIÂY mỗi đòn (chậm). Bản này đổi sang đòn/giây: số càng lớn càng nhanh.
Config.HitRate = 10
State.SwapWeapon, State.UltraLite = true, false
State.AutoCal = false   -- tự dò nhịp có thể tự giãn nhịp lên tới 0,6s nên tắt mặc định
SAVE_CFG[#SAVE_CFG + 1] = "HitRate"
SAVE_ST[#SAVE_ST + 1] = "SwapWeapon"
SAVE_ST[#SAVE_ST + 1] = "UltraLite"
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.cfg) == "table" and type(saved.cfg.HitRate) == "number" then Config.HitRate = saved.cfg.HitRate end
		if type(saved.st) == "table" then
			if type(saved.st.SwapWeapon) == "boolean" then State.SwapWeapon = saved.st.SwapWeapon end
			if type(saved.st.UltraLite) == "boolean" then State.UltraLite = saved.st.UltraLite end
		end
	end
end
Config.HitRate = math.clamp(Config.HitRate, 1, 20)
Config.HitGap = 1 / Config.HitRate
Config.GapSet = Config.HitGap
Config.BringRadius = 500
Config.BringMax = 12

-- ===== Gom quái: giữ quái tại điểm tụ MỖI KHUNG HÌNH (không để quái đi bộ ngược về chỗ cũ giữa hai lần kéo) =====
-- Chỉ tác động quái mà client có network ownership. Không đổi kích thước quái. Dữ liệu game: quái có walkSpeed 17 và thuộc tính AI_Started nên AI của server sẽ cho quái đi lại.
local ownerCheck = type(isnetworkowner) == "function" and isnetworkowner or nil
local Pin, pinPoint = {}, nil
local function unpin(m, e)
	Pin[m] = nil
	if m and m.Parent and e and e.ws then
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then pcall(function() h.WalkSpeed = e.ws; h.AutoRotate = e.rot ~= false end) end
	end
end
local function pinOne(m, r, off)
	local e = Pin[m]
	if not e then
		e = {off = off}
		Pin[m] = e
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then
			pcall(function()
				e.ws, e.rot = h.WalkSpeed, h.AutoRotate
				h.WalkSpeed = 0
				h.AutoRotate = false
			end)
		end
		pcall(function() r.CanCollide = false end)
	end
	e.off = off
	e.t = os.clock()
end
bringMobs = function(target, name, anchor)
	local st = Run.bring
	st.cand, st.moved, st.notOwned, st.far, st.held = 0, 0, 0, 0, 0
	local tr = rootOf(target)
	if not tr then return end
	pinPoint = anchor or tr.Position
	local now = os.clock()
	local function owned(r)
		if not ownerCheck then return false end
		local ok, o = pcall(ownerCheck, r)
		return ok and o == true
	end
	local function consider(m, r, off)
		if owned(r) then
			pinOne(m, r, off)
			if (r.Position - (pinPoint + off)).Magnitude <= 4 then st.held = st.held + 1 else st.moved = st.moved + 1 end
		else
			st.notOwned = st.notOwned + 1
		end
	end
	consider(target, tr, Vector3.zero)
	local list = {}
	for model in pairs(mobs) do
		if model ~= target and model.Name == name and alive(model) then
			st.cand = st.cand + 1
			local r = rootOf(model)
			if not r then
				st.notOwned = st.notOwned + 1
			else
				local d = (r.Position - pinPoint).Magnitude
				if d > Config.BringRadius then
					st.far = st.far + 1
				elseif (bringBad[model] or 0) >= now then
					st.notOwned = st.notOwned + 1
				else
					list[#list + 1] = {m = model, r = r, d = d}
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for i = 1, math.min(#list, Config.BringMax) do
		consider(list[i].m, list[i].r, slotOffset(list[i].m))
	end
	Run.brought = st.moved + st.held
end
bind(RunService.Heartbeat, function()
	if not pinPoint then return end
	local active = State.Farm and State.Bring
	local now = os.clock()
	for m, e in pairs(Pin) do
		local r = m.Parent and alive(m) and rootOf(m)
		if not r or not active or now - e.t > 1 then
			unpin(m, e)
		elseif ownerCheck then
			local ok, o = pcall(ownerCheck, r)
			if ok and o == true then
				r.AssemblyLinearVelocity = Vector3.zero
				r.CFrame = CFrame.new(pinPoint + e.off)
			end
		end
	end
end)

-- ===== Luân phiên vũ khí (Melee và Sword): mỗi vũ khí có thời gian hồi riêng nên đổi qua lại để đánh dày hơn. Cơ chế CHƯA KIỂM CHỨNG =====
local toolsAt, toolsList = -math.huge, {}
local function getTools()
	if os.clock() - toolsAt < 1 then return toolsList end
	toolsAt = os.clock()
	local list = {}
	local function scan(container)
		if not container then return end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") then
				local cat = t:GetAttribute("ToolCategory")
				if cat == "Melee" or cat == "Sword" then list[#list + 1] = t end
			end
		end
	end
	scan(char())
	scan(lp:FindFirstChildOfClass("Backpack"))
	table.sort(list, function(a, b) return a.Name < b.Name end)
	toolsList = list
	Run.swapTools = #list
	return list
end
local toolNext = setmetatable({}, {__mode = "k"})
local prevAttack6 = attack
attack = function()
	if not State.SwapWeapon or (State.UseLearned and Run.learn and Run.learn.atk and Run.learn.hit) then return prevAttack6() end
	local now = os.clock()
	if now < nextHit then return end
	local tools = getTools()
	if #tools < 2 then return prevAttack6() end
	for _, t in ipairs(tools) do
		if (toolNext[t] or 0) <= now and t.Parent then
			local h = hum()
			if not h then return end
			if heldTool() ~= t then h:EquipTool(t) end
			if heldTool() == t then
				nextHit = 0
				prevAttack6()
				if nextHit == 0 then
					nextHit = now + 0.1
				else
					toolNext[t] = nextHit
					nextHit = now + 0.04
				end
				return
			end
		end
	end
end

-- ===== Siêu giảm lag: hạ đồ họa tối đa, tắt bóng/phản chiếu/decal trên toàn bản đồ (vật liệu khôi phục cần vào lại server) =====
local ultraToken = 0
local function ultra(on)
	State.UltraLite = on
	State.LowGfx = on
	ultraToken = ultraToken + 1
	local my = ultraToken
	setLowGfx(on)
	if not on then return end
	State.HideFx = true
	sweepSpam()
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
	pcall(function()
		local t = workspace.Terrain
		t.WaterWaveSize, t.WaterWaveSpeed, t.WaterReflectance, t.WaterTransparency = 0, 0, 0, 1
	end)
	pcall(function()
		Lighting.FogEnd = 9e9
		Lighting.GlobalShadows = false
	end)
	task.spawn(function()
		local n = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if my ~= ultraToken or not Alive then return end
			n = n + 1
			if n % 1500 == 0 then task.wait() end
			pcall(function()
				if d:IsA("Terrain") then return end
				if d:IsA("BasePart") then
					d.CastShadow = false
					d.Reflectance = 0
					d.Material = Enum.Material.SmoothPlastic
				elseif d:IsA("Decal") then
					d.Transparency = 1
				end
			end)
		end
	end)
end
Run.ultra = ultra
if State.UltraLite then task.delay(4, function() if Alive then ultra(true) end end) end

end) if not ok then warn("[Cày Tuyết] frostfarm_ext6.lua lỗi chạy: " .. tostring(e)) end end)()
;(function() local ok, e = pcall(function()
-- Frost Farm EXT7: nhịp đánh theo thanh "đòn/giây" cho cả đòn thường, gom quái về đúng điểm spawn, tự bật Haki vũ khí bằng lệnh học từ lần bạn bật tay.
-- CHƯA CHẠY THỬ trong game và CHƯA biên dịch (sandbox không có Luau). Chạy sau ext6, trước UI.
-- Dữ liệu CHƯA CÓ: tên remote và tham số của Haki. Script học chúng từ lần bạn bật tay, không đoán.
State.BringAtSpawn, State.AutoHaki = true, true
SAVE_ST[#SAVE_ST + 1] = "BringAtSpawn"
SAVE_ST[#SAVE_ST + 1] = "AutoHaki"
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" and type(saved.st) == "table" then
		if type(saved.st.BringAtSpawn) == "boolean" then State.BringAtSpawn = saved.st.BringAtSpawn end
		if type(saved.st.AutoHaki) == "boolean" then State.AutoHaki = saved.st.AutoHaki end
	end
end

-- ===== 1. Nhịp đánh =====
-- Lỗi cũ: thanh "đòn/giây" (Config.HitGap) chỉ được đọc ở nhánh "dùng đòn đã học". Đòn thường vẫn đi theo Config.AttackInterval
-- (file lưu cũ có thể giữ 0,5s) và bị chặn dưới bởi DefaultM1Gap 0,3s. Nay đồng bộ AttackInterval theo thanh trượt.
-- Cooldown mà game báo về cho tool Combat (M1.gaps) vẫn là mức sàn: script không bắn nhanh hơn cooldown của game.
Config.DefaultM1Gap = 0
local function syncAttackGap()
	local gap = tonumber(Config.HitGap) or 0.1
	Config.AttackInterval = math.clamp(gap, 0.05, 1)
end
syncAttackGap()
task.spawn(function()
	while Alive do
		syncAttackGap()
		task.wait(0.25)
	end
end)

-- ===== 2. Gom quái về đúng điểm spawn =====
-- Quái có thuộc tính SpawnPartName (core dùng nó để đọc level). GIẢ ĐỊNH CHƯA KIỂM CHỨNG: tồn tại một Part/Model tên đó trong Workspace.
-- Không tìm thấy thì dùng điểm spawn đã nhớ gần nhất (Known[tên].spots), không có nữa thì giữ cách cũ (giữa cụm).
-- Gom vẫn chỉ tác động quái mà client có network ownership (isnetworkowner).
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundYAt(x, y, z)
	local ex = {EnemiesFolder}
	local c = char()
	if c then ex[2] = c end
	rayParams.FilterDescendantsInstances = ex
	local res = workspace:Raycast(Vector3.new(x, y + 40, z), Vector3.new(0, -160, 0), rayParams)
	return res and res.Position.Y or nil
end
local spawnCache, anchorCache = {}, {}
local function spawnPartPos(mob)
	local key = mob:GetAttribute("SpawnPartName")
	if type(key) ~= "string" or key == "" then return nil end
	local now = os.clock()
	local c = spawnCache[key]
	if c and now - c.t < 60 then return c.pos or nil end
	local pos = false
	local ok, inst = pcall(function() return workspace:FindFirstChild(key, true) end)
	if ok and inst and not inst:IsDescendantOf(EnemiesFolder) then
		if inst:IsA("BasePart") then
			pos = inst.Position
		elseif inst:IsA("Model") then
			local okp, cf = pcall(function() return inst:GetPivot() end)
			if okp and cf then pos = cf.Position end
		end
	end
	spawnCache[key] = {pos = pos, t = now}
	return pos or nil
end
local function spawnAnchor(target, name)
	local tr = rootOf(target)
	if not tr then return nil end
	local key = target:GetAttribute("SpawnPartName")
	local ck = tostring(key or name)
	local now = os.clock()
	local cached = anchorCache[ck]
	if cached and now - cached.t < 3 and (cached.pos - tr.Position).Magnitude <= Config.BringRadius then return cached.pos, cached.src end
	local base, src = spawnPartPos(target), "spawn part"
	if not base then
		src = "điểm spawn đã nhớ"
		local k = Known[name]
		if k then
			local bd = 150
			for _, sp in ipairs(k.spots) do
				local d = (sp.pos - tr.Position).Magnitude
				if d < bd then base, bd = sp.pos, d end
			end
		end
	end
	if not base or not validPos(base) or (base - tr.Position).Magnitude > Config.BringRadius then return nil end
	local here = groundYAt(tr.Position.X, tr.Position.Y, tr.Position.Z)
	local there = groundYAt(base.X, tr.Position.Y, base.Z)
	local lift = here and math.clamp(tr.Position.Y - here, 1, 8) or 3
	local pos = Vector3.new(base.X, there and (there + lift) or tr.Position.Y, base.Z)
	anchorCache[ck] = {pos = pos, src = src, t = now}
	return pos, src
end
local prevBring7 = bringMobs
bringMobs = function(target, name, anchor)
	local a, src = anchor, "giữa cụm"
	if State.BringAtSpawn then
		local ok, s, why = pcall(spawnAnchor, target, name)
		if ok and s then a, src = s, why end
	end
	prevBring7(target, name, a)
	local b = Run.bring
	Run.spawnText = string.format("Điểm tụ: %s | quái %d, đã tụ %d, không có quyền %d, quá xa %d", src, b.cand + 1, b.held + b.moved, b.notOwned, b.far)
end

-- ===== 3. Tự bật Haki vũ khí =====
-- Tên remote và tham số Haki KHÔNG có trong dữ liệu đã có, nên học từ lần bạn bật tay: tắt Haki, bật "Học Haki", đợi 2 giây, bấm Haki 1 lần.
-- 2 giây đầu ghi lại các remote game tự gọi định kỳ để loại ra. Dấu hiệu "đang bật" lấy từ thay đổi thuộc tính (boolean hoặc tên giống Haki)
-- của người chơi / nhân vật, hoặc vật thể mới trong nhân vật có tên giống Haki. Không có dấu hiệu thì chỉ bật 1 lần cho mỗi nhân vật, vì bật lại sẽ làm TẮT Haki.
local Haki = {learning = false, token = 0, rec = nil, ind = nil, tries = 0, nextTry = 0, hooked = false, bg = {}, cands = {},
	note = "Chưa học Haki: tắt Haki, bật 'Học Haki', đợi 2 giây rồi bấm Haki 1 lần"}
Run.haki = Haki
local HAKI_WORDS = {"haki", "armament", "buso", "aura", "coat"}
local function nameLooksHaki(n)
	n = string.lower(tostring(n))
	for _, w in ipairs(HAKI_WORDS) do
		if string.find(n, w, 1, true) then return true end
	end
	return false
end
local function snapshot()
	local s = {}
	local function addAttrs(prefix, inst)
		if not inst then return end
		for k, v in pairs(inst:GetAttributes()) do
			local t = type(v)
			if t == "boolean" or t == "number" or t == "string" then s[prefix .. ":A:" .. k] = v end
		end
	end
	addAttrs("P", lp)
	local c = char()
	addAttrs("C", c)
	if c then
		for _, ch in ipairs(c:GetChildren()) do s["C:child:" .. ch.Name] = true end
	end
	return s
end
local function finalizeLearn(my)
	if Haki.token ~= my or not Haki.learning then return end
	Haki.learning = false
	local pick
	for _, c in ipairs(Haki.cands) do
		if nameLooksHaki(c.remote.Name) then
			pick = c
			break
		end
	end
	pick = pick or Haki.cands[1]
	if not pick then
		Haki.note = "Không bắt được lệnh nào, thử lại"
		return
	end
	local names = {}
	for i, c in ipairs(Haki.cands) do names[i] = c.remote.Name end
	print("[Cày Tuyết] Haki: ứng viên remote = " .. table.concat(names, ", ") .. " | chọn " .. pick.remote.Name)
	local after, best, bestScore = snapshot(), nil, 0
	for key, v in pairs(after) do
		if Haki.before[key] ~= v then
			local scope, kind, name = string.match(key, "^(%a):(%a+):(.+)$")
			if scope then
				local score = 0
				if kind == "A" and nameLooksHaki(name) then score = 3
				elseif kind == "child" and nameLooksHaki(name) then score = 2
				elseif kind == "A" and type(v) == "boolean" then score = 1 end
				if score > bestScore then
					bestScore = score
					best = {scope = scope, kind = (kind == "A") and "attr" or "child", key = name, on = v}
				end
			end
		end
	end
	Haki.rec, Haki.ind, Haki.tries = pick, best, 0
	if best then
		Haki.note = "Đã học Haki, dấu hiệu bật: " .. best.key
	else
		Haki.note = "Đã học lệnh Haki nhưng chưa thấy dấu hiệu bật/tắt: chỉ bật 1 lần cho mỗi nhân vật"
	end
end
local function hakiSeen(remote, method, pk, t)
	if not Haki.learning then return end
	local nm = remote.Name
	if t - Haki.t0 < 2 then
		Haki.bg[nm] = true
		return
	end
	if Haki.bg[nm] then return end
	if not Haki.win then
		Haki.win = t
		local my = Haki.token
		task.delay(1.6, function() finalizeLearn(my) end)
	end
	if t - Haki.win <= 1.5 and #Haki.cands < 12 then
		Haki.cands[#Haki.cands + 1] = {remote = remote, method = method, args = pk, char = char()}
	end
end
local function installHakiHook()
	if Haki.hooked then return true end
	if not (hookmetamethod and getnamecallmethod) then return false end
	Haki.hooked = true
	local old
	old = hookmetamethod(game, "__namecall", function(self, ...)
		if Alive and Haki.learning then
			local method = getnamecallmethod()
			if (method == "FireServer" or method == "InvokeServer") and not (checkcaller and checkcaller()) and typeof(self) == "Instance" then
				local pk, t = table.pack(...), os.clock()
				task.defer(function() pcall(hakiSeen, self, method, pk, t) end)
			end
		end
		return old(self, ...)
	end)
	return true
end
function Haki.start()
	if not installHakiHook() then
		Haki.note = "Executor thiếu hookmetamethod: không học được lệnh Haki"
		return
	end
	Haki.token = Haki.token + 1
	local my = Haki.token
	Haki.learning, Haki.t0, Haki.win, Haki.bg, Haki.cands = true, os.clock(), nil, {}, {}
	Haki.before = snapshot()
	Haki.note = "Đang học: đợi 2 giây rồi bấm Haki 1 lần trong game (lúc Haki đang tắt)"
	task.delay(45, function()
		if Haki.learning and Haki.token == my then
			Haki.learning = false
			Haki.note = "Hết giờ học, chưa bắt được lệnh Haki"
		end
	end)
end
function Haki.cancel()
	Haki.token = Haki.token + 1
	Haki.learning = false
	Haki.note = Haki.rec and Haki.note or "Đã dừng học"
end
function Haki.text()
	local lines = {Haki.note}
	if Haki.rec then
		local sign = Haki.ind and ("dấu hiệu bật: " .. Haki.ind.key) or "chưa có dấu hiệu nhận biết"
		lines[#lines + 1] = "Lệnh: " .. Haki.rec.remote.Name .. " | " .. sign
	end
	return table.concat(lines, "\n")
end
local function hakiActive()
	local ind = Haki.ind
	if not ind then return nil end
	local c = char()
	if ind.kind == "attr" then
		local inst = (ind.scope == "P") and lp or c
		if not inst then return nil end
		return inst:GetAttribute(ind.key) == ind.on
	end
	return c ~= nil and c:FindFirstChild(ind.key) ~= nil
end
local function fireHaki()
	local rec = Haki.rec
	if not (rec and rec.remote and rec.remote.Parent) then return false end
	local c = char()
	local args, n = {}, rec.args.n
	for i = 1, n do
		local v = rec.args[i]
		if typeof(v) == "Instance" and v == rec.char and c then v = c end
		args[i] = v
	end
	local remote, method = rec.remote, rec.method
	task.spawn(function()
		pcall(function()
			if method == "InvokeServer" then
				remote:InvokeServer(table.unpack(args, 1, n))
			else
				remote:FireServer(table.unpack(args, 1, n))
			end
		end)
	end)
	return true
end
task.spawn(function()
	while Alive do
		task.wait(1)
		pcall(function()
			if not (State.AutoHaki and State.Farm and Haki.rec and not Haki.learning) then return end
			local h = hum()
			if not h or h.Health <= 0 then return end
			local now = os.clock()
			if now < Haki.nextTry then return end
			local active = hakiActive()
			if active == true then
				Haki.tries = 0
				return
			end
			if active == nil then
				if Haki.onceFor == char() then return end
				Haki.onceFor = char()
			else
				if Haki.tries >= 4 then
					Haki.tries, Haki.nextTry = 0, now + 30
					return
				end
				Haki.tries = Haki.tries + 1
			end
			Haki.nextTry = now + 3
			fireHaki()
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] frostfarm_ext7.lua lỗi chạy: " .. tostring(e)) end end)()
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
local function __FrostFarmBuildUI__()
-- ===== Giao diện Liquid Glass (iOS 27) =====
-- Giữ đúng bộ API của bản UI cũ (mk/round/stroke/toggle/slider/dropdown/button/infoBox/makeList/tabs/pill...)
-- để uiext / uiext2 / fx dùng lại bình thường.
-- Kính lỏng: nền trong, đốm sáng cực quang trôi phía sau, viền specular xoay, vệt sáng lướt qua mặt kính,
-- chuyển cảnh lò xo, công tắc kiểu iOS, nút nổi kéo được + tự hít mép màn hình.
local FONT, FONT_MED, FONT_BOLD = Enum.Font.Gotham, Enum.Font.GothamMedium, Enum.Font.GothamBold
local WHITE = Color3.new(1, 1, 1)

-- ============ Chủ đề ============
local Themes = {
	Aurora = {accent = Color3.fromRGB(120, 214, 255), good = Color3.fromRGB(92, 226, 176), orb1 = Color3.fromRGB(64, 196, 255), orb2 = Color3.fromRGB(140, 110, 255), orb3 = Color3.fromRGB(70, 226, 200)},
	Sunset = {accent = Color3.fromRGB(255, 160, 128), good = Color3.fromRGB(255, 208, 120), orb1 = Color3.fromRGB(255, 122, 92), orb2 = Color3.fromRGB(255, 186, 96), orb3 = Color3.fromRGB(196, 104, 255)},
	Mint = {accent = Color3.fromRGB(124, 240, 202), good = Color3.fromRGB(128, 232, 148), orb1 = Color3.fromRGB(72, 220, 190), orb2 = Color3.fromRGB(120, 240, 140), orb3 = Color3.fromRGB(90, 190, 255)},
	Candy = {accent = Color3.fromRGB(255, 150, 214), good = Color3.fromRGB(184, 172, 255), orb1 = Color3.fromRGB(255, 130, 200), orb2 = Color3.fromRGB(150, 140, 255), orb3 = Color3.fromRGB(120, 220, 255)},
	Mono = {accent = Color3.fromRGB(236, 242, 250), good = Color3.fromRGB(204, 218, 232), orb1 = Color3.fromRGB(190, 205, 225), orb2 = Color3.fromRGB(150, 170, 200), orb3 = Color3.fromRGB(220, 230, 245)},
}
local THEME_ORDER = {"Aurora", "Sunset", "Mint", "Candy", "Mono"}

-- ============ Cấu hình riêng của giao diện ============
if State.Motion == nil then State.Motion = true end
if State.AutoSnap == nil then State.AutoSnap = true end
if State.PillVisible == nil then State.PillVisible = true end
local UI_CFG = {"Glass", "PillScale", "Theme", "Keybind"}
local UI_ST = {"Motion", "AutoSnap", "PillVisible"}
for _, k in ipairs(UI_CFG) do SAVE_CFG[#SAVE_CFG + 1] = k end
for _, k in ipairs(UI_ST) do SAVE_ST[#SAVE_ST + 1] = k end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		local c = saved.cfg
		if type(c) == "table" then
			if type(c.Glass) == "number" then Config.Glass = c.Glass end
			if type(c.PillScale) == "number" then Config.PillScale = c.PillScale end
			if type(c.Theme) == "string" and Themes[c.Theme] then Config.Theme = c.Theme end
			if type(c.Keybind) == "string" and Enum.KeyCode[c.Keybind] then Config.Keybind = c.Keybind end
		end
		local st = saved.st
		if type(st) == "table" then
			for _, k in ipairs(UI_ST) do
				if type(st[k]) == "boolean" then State[k] = st[k] end
			end
		end
	end
end
Config.Glass = math.clamp(tonumber(Config.Glass) or 0.62, 0.30, 0.95)
Config.PillScale = math.clamp(tonumber(Config.PillScale) or 1, 0.8, 1.3)
if not (type(Config.Theme) == "string" and Themes[Config.Theme]) then Config.Theme = "Aurora" end
if not (type(Config.Keybind) == "string" and Enum.KeyCode[Config.Keybind]) then Config.Keybind = "RightShift" end

local T = {ddBg = Color3.fromRGB(18, 28, 46), pill = Color3.fromRGB(14, 22, 36), knobOff = Color3.fromRGB(206, 218, 232), knobOn = WHITE}

-- ============ Tiện ích ============
local function mtime(t) if State.Motion == false then return 0.001 end return t end
local function tw(obj, t, props, style, dir)
	local x = TweenService:Create(obj, TweenInfo.new(mtime(t), style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function pulse(obj, base)
	tw(obj, 0.07, {BackgroundColor3 = C.hover})
	task.delay(0.09, function()
		if obj.Parent then tw(obj, 0.2, {BackgroundColor3 = base}) end
	end)
end
local function stroke(o, transparency, thickness, color)
	return mk("UIStroke", {Color = color or WHITE, Transparency = transparency or 0.91, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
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

-- ============ Lớp kính: đăng ký độ mờ để chỉnh chung ============
local glassList = {}
local function glass(obj, factor, minT)
	glassList[#glassList + 1] = {o = obj, f = factor or 0.6, m = minT or 0.05}
	return obj
end
local function applyGlass()
	local alpha = math.clamp(Config.Glass, 0.30, 0.95)
	for _, g in ipairs(glassList) do
		local o = g.o
		if o and o.Parent then
			o.BackgroundTransparency = math.clamp(1 - alpha * g.f, g.m, 0.97)
		end
	end
end

-- ============ Đổi chủ đề ============
local orbs = {}
local function nearCol(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.09
end
local function swapCol(col, from, to)
	if not col then return col end
	for i = 1, #from do
		if nearCol(col, from[i]) then return to[i] end
	end
	return col
end
local function recolorAll(fromA, fromG, toA, toG)
	local from, to = {fromA, fromG}, {toA, toG}
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiObject") then
			d.BackgroundColor3 = swapCol(d.BackgroundColor3, from, to)
			if d:IsA("ImageLabel") or d:IsA("ImageButton") then d.ImageColor3 = swapCol(d.ImageColor3, from, to) end
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then d.TextColor3 = swapCol(d.TextColor3, from, to) end
		elseif d:IsA("UIStroke") then
			d.Color = swapCol(d.Color, from, to)
		elseif d:IsA("UIGradient") then
			local kp = d.Color.Keypoints
			local nk, changed = {}, false
			for i = 1, #kp do
				local c = swapCol(kp[i].Value, from, to)
				if c ~= kp[i].Value then changed = true end
				nk[i] = ColorSequenceKeypoint.new(kp[i].Time, c)
			end
			if changed then d.Color = ColorSequence.new(nk) end
		end
	end
end
local function applyThemeColors()
	local th = Themes[Config.Theme] or Themes.Aurora
	C.accent, C.good = th.accent, th.good
end
local function setTheme(name)
	if not Themes[name] or name == Config.Theme then return end
	local prev = Themes[Config.Theme] or Themes.Aurora
	Config.Theme = name
	local th = Themes[name]
	applyThemeColors()
	recolorAll(prev.accent, prev.good, th.accent, th.good)
	for _, o in ipairs(orbs) do
		if o.obj and o.obj.Parent and o.key then o.obj.BackgroundColor3 = th[o.key] or th.accent end
	end
end
applyThemeColors()

-- ============ Cỡ cửa sổ ============
local W, H
local function fitSize()
	local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
	local scale = math.clamp(Config.UIScale, 0.6, 1.2)
	local width = math.min(620, math.max(280, math.floor((vp.X - 16) / scale)))
	local height = math.min(520, math.max(230, math.floor((vp.Y - 96) / scale)))
	return width, height
end
W, H = fitSize()
local RAIL = math.clamp(math.floor(W * 0.24), 112, 138)
local winOpen = true

-- ============ Cửa sổ kính ============
local win = mk("Frame", {Name = "FFWin", BackgroundColor3 = Color3.fromRGB(11, 17, 28), Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74), ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 30}, gui)
round(win, 30)
glass(win, 1.02, 0.08)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 60, 94)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(17, 27, 46)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 13, 24)),
}), Rotation = 126}, win)
local winStroke = stroke(win, 0.62, 1.25, WHITE)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.32, C.accent),
	ColorSequenceKeypoint.new(0.6, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(1, C.accent),
}), Rotation = 0}, winStroke)
local winScale = mk("UIScale", {Scale = Config.UIScale}, win)

-- Đốm sáng cực quang phía sau lớp kính
local orbLayer = mk("Frame", {Name = "FFOrbs", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 30}, win)
local function newOrb(key, x, y, size, alpha)
	local col = (Themes[Config.Theme] or Themes.Aurora)[key] or C.accent
	local o = round(mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = col, BackgroundTransparency = alpha, BorderSizePixel = 0, ZIndex = 30,
	}, orbLayer), math.floor(size * 0.5))
	return o
end
do
	local defs = {
		{key = "orb1", x = 0.14, y = 0.12, size = 250, alpha = 0.72, ax = 0.09, ay = 0.06, sp = 0.11, ph = 0},
		{key = "orb2", x = 0.86, y = 0.86, size = 280, alpha = 0.76, ax = 0.08, ay = 0.09, sp = 0.085, ph = 2.1},
		{key = "orb3", x = 0.78, y = 0.10, size = 190, alpha = 0.78, ax = 0.11, ay = 0.06, sp = 0.14, ph = 4.2},
	}
	for _, d in ipairs(defs) do
		orbs[#orbs + 1] = {obj = newOrb(d.key, d.x, d.y, d.size, d.alpha), key = d.key, x = d.x, y = d.y, ax = d.ax, ay = d.ay, sp = d.sp, ph = d.ph}
	end
end

-- Vệt sáng lướt qua mặt kính
local sweep = mk("Frame", {Size = UDim2.fromOffset(110, H * 2.2), Position = UDim2.fromOffset(-260, -H * 0.6), Rotation = 18, BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, BorderSizePixel = 0, ZIndex = 30}, win)
mk("UIGradient", {Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.45, 0.72), NumberSequenceKeypoint.new(0.55, 0.72), NumberSequenceKeypoint.new(1, 1),
}), Rotation = 0}, sweep)

-- Viền sáng trên/dưới (rim light)
local rim = mk("Frame", {Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -52, 0, 2), BackgroundColor3 = WHITE, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 40}, win)
mk("UIGradient", {Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.1), NumberSequenceKeypoint.new(0.65, 0.1), NumberSequenceKeypoint.new(1, 1),
}), Rotation = 0}, rim)
mk("Frame", {Position = UDim2.fromOffset(26, H - 1), Size = UDim2.new(1, -52, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, BorderSizePixel = 0, ZIndex = 40}, win)

-- ============ Ray trái ============
local rail = mk("Frame", {Position = UDim2.fromOffset(10, 64), Size = UDim2.fromOffset(RAIL - 12, H - 74), BackgroundColor3 = Color3.fromRGB(20, 31, 50), BackgroundTransparency = 0.55, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 33}, win)
round(rail, 22)
glass(rail, 0.95, 0.12)
stroke(rail, 0.88, 1, WHITE)
mk("TextLabel", {Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -18, 0, 20), BackgroundTransparency = 1, Text = "Frost Farm", Font = FONT_BOLD, TextSize = 14, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
mk("TextLabel", {Position = UDim2.fromOffset(14, 26), Size = UDim2.new(1, -18, 0, 14), BackgroundTransparency = 1, Text = "LIQUID GLASS", Font = FONT_MED, TextSize = 8.5, TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
local TAB_Y0, TAB_STEP, TAB_H = 52, 42, 38
local railGlow = round(mk("Frame", {Position = UDim2.fromOffset(2, TAB_Y0 - 2), Size = UDim2.new(1, -4, 0, TAB_H + 4), BackgroundColor3 = C.accent, BackgroundTransparency = 0.84, BorderSizePixel = 0, ZIndex = 33}, rail), 20)
local railInd = round(mk("Frame", {Position = UDim2.fromOffset(5, TAB_Y0), Size = UDim2.new(1, -10, 0, TAB_H), BackgroundColor3 = C.card2, BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 34}, rail), 17)
stroke(railInd, 0.62, 1, C.accent)

-- ============ Thanh trên ============
local topBar = mk("Frame", {Position = UDim2.fromOffset(RAIL, 0), Size = UDim2.new(1, -RAIL, 0, 56), BackgroundTransparency = 1, Active = true, ZIndex = 38}, win)
local paneTitle = mk("TextLabel", {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.55, 0, 1, 0), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "Farm", TextColor3 = C.text, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 39}, topBar)
do
	local clockLbl = mk("TextLabel", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -54, 0.5, 0), Size = UDim2.fromOffset(64, 20), BackgroundTransparency = 1, Font = FONT_MED, Text = os.date("%H:%M"), TextColor3 = C.sub, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 39}, topBar)
	task.spawn(function()
		while Alive do
			if clockLbl.Parent then clockLbl.Text = os.date("%H:%M") end
			task.wait(15)
		end
	end)
end
draggable(topBar, win, nil, winScale)
local content = mk("Frame", {Position = UDim2.fromOffset(RAIL - 2, 56), Size = UDim2.new(1, -(RAIL - 2), 1, -56), BackgroundTransparency = 1, ZIndex = 32}, win)

-- Nút đóng kiểu kính
local showWin, toggleWin
do
	local closeBtn = round(mk("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = C.red, BackgroundTransparency = 0.86, Text = "", AutoButtonColor = false, ZIndex = 39}, topBar), 16)
	stroke(closeBtn, 0.82, 1, WHITE)
	local xs = {}
	for _, r in ipairs({45, -45}) do
		xs[#xs + 1] = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(13, 2), Rotation = r, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 40}, closeBtn), 1)
	end
	closeBtn.MouseEnter:Connect(function()
		tw(closeBtn, 0.12, {BackgroundTransparency = 0.72})
		for _, x in ipairs(xs) do tw(x, 0.12, {BackgroundColor3 = WHITE}) end
	end)
	closeBtn.MouseLeave:Connect(function()
		tw(closeBtn, 0.15, {BackgroundTransparency = 0.86})
		for _, x in ipairs(xs) do tw(x, 0.15, {BackgroundColor3 = C.sub}) end
	end)
	closeBtn.MouseButton1Click:Connect(function()
		showWin(false)
	end)
end

-- ============ Nút nổi (pill) ============
local pill = mk("Frame", {Name = "FFPill", Position = UDim2.new(0.5, -108, 0, 16), Size = UDim2.fromOffset(216, 52), BackgroundColor3 = Color3.fromRGB(14, 22, 36), BackgroundTransparency = 0.2, BorderSizePixel = 0, Active = true, ZIndex = 60}, gui)
round(pill, 26)
glass(pill, 1.08, 0.1)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(46, 70, 108)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 20, 34)),
}), Rotation = 20}, pill)
local pillStroke = stroke(pill, 0.5, 1.2, C.good)
local pillScale = mk("UIScale", {Scale = Config.PillScale}, pill)
do
	local ava = round(mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Color3.fromRGB(31, 49, 70), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 61}, pill), 16)
	stroke(ava, 0.16, 1.3, C.accent)
	local avatarImage = mk("ImageLabel", {
		Name = "ProfileAvatar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.9), BackgroundTransparency = 1, BorderSizePixel = 0,
		Image = "", ScaleType = Enum.ScaleType.Crop, ZIndex = 63,
	}, ava)
	round(avatarImage, 15)
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)
		if ok and avatarImage.Parent then avatarImage.Image = image end
	end)
end
local avaDot = round(mk("Frame", {Position = UDim2.fromOffset(30, 30), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 65}, pill), 5)
stroke(avaDot, 0, 2, T.pill)
mk("TextLabel", {Position = UDim2.fromOffset(46, 6), Size = UDim2.fromOffset(96, 16), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "CÀY TUYẾT", TextColor3 = C.text, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 62}, pill)
local pillSub = mk("TextLabel", {Position = UDim2.fromOffset(46, 22), Size = UDim2.fromOffset(96, 12), BackgroundTransparency = 1, Font = FONT_MED, Text = "@" .. lp.Name, TextColor3 = C.sub, TextSize = 7.5, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 62}, pill)
local hpFill
do
	local hpTrack = round(mk("Frame", {Position = UDim2.fromOffset(46, 40), Size = UDim2.fromOffset(96, 3), BackgroundColor3 = C.off, BorderSizePixel = 0, ZIndex = 62}, pill), 2)
	hpFill = round(mk("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 63}, hpTrack), 2)
end
mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 148, 0.5, 0), Size = UDim2.fromOffset(1, 16), BackgroundColor3 = WHITE, BackgroundTransparency = 0.82, BorderSizePixel = 0, ZIndex = 62}, pill)
local pillStat = mk("TextLabel", {Position = UDim2.fromOffset(152, 0), Size = UDim2.fromOffset(28, 52), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "OFF", TextColor3 = C.sub, TextSize = 9, ZIndex = 62}, pill)
local farmBtn = round(mk("TextButton", {Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(178, 11), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = Color3.fromRGB(42, 62, 90), BackgroundTransparency = 0.15, ZIndex = 63}, pill), 15)
local farmBtnStroke = stroke(farmBtn, 0.7, 1.2, WHITE)
local farmGlyph = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 64}, farmBtn), 5)
local farmTapAt = -10
farmBtn.MouseButton1Click:Connect(function()
	farmTapAt = os.clock()
	State.Farm = not State.Farm
	if not State.Farm then setStatus("Tắt") end
	Run.rev = Run.rev + 1
	pulse(farmBtn, Color3.fromRGB(42, 62, 90))
end)
local pillChev = chevron(pill, UDim2.new(0, 205, 0.5, 0), C.accent, 62)
pillChev.root.Rotation = 180
pill.MouseEnter:Connect(function() tw(pillScale, 0.16, {Scale = Config.PillScale * 1.04}, Enum.EasingStyle.Back) end)
pill.MouseLeave:Connect(function() tw(pillScale, 0.16, {Scale = Config.PillScale}) end)

-- Kéo pill: thả ra thì hít vào mép gần nhất
local function snapPill()
	if not State.AutoSnap or not pill.Visible then return end
	local cam = workspace.CurrentCamera
	local vp = (cam and cam.ViewportSize) or Vector2.new(800, 450)
	local s = pillScale.Scale > 0 and pillScale.Scale or 1
	local abs = pill.AbsolutePosition
	local size = pill.AbsoluteSize
	local cx, cy = abs.X + size.X * 0.5, abs.Y + size.Y * 0.5
	local dl, dr, dt, db = cx, vp.X - cx, cy, vp.Y - cy
	local m = math.min(dl, dr, dt, db)
	local tx, ty
	if m == dl then
		tx, ty = 8, math.clamp(abs.Y, 8, math.max(8, vp.Y - size.Y - 8))
	elseif m == dr then
		tx, ty = vp.X - size.X - 8, math.clamp(abs.Y, 8, math.max(8, vp.Y - size.Y - 8))
	elseif m == dt then
		tx, ty = math.clamp(abs.X, 8, math.max(8, vp.X - size.X - 8)), 8
	else
		tx, ty = math.clamp(abs.X, 8, math.max(8, vp.X - size.X - 8)), vp.Y - size.Y - 8
	end
	tw(pill, 0.34, {Position = UDim2.fromOffset(tx / s, ty / s)}, Enum.EasingStyle.Back)
end
do
	local dragging, moved, startIn, startPos = false, false, nil, nil
	pill.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startIn, startPos = true, false, i.Position, pill.Position
			local c
			c = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					dragging = false
					c:Disconnect()
					if moved then
						snapPill()
					elseif os.clock() - farmTapAt > 0.35 then
						toggleWin()
					end
				end
			end)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startIn
			if d.Magnitude > 6 then moved = true end
			if moved then
				local s = (pillScale.Scale > 0) and pillScale.Scale or 1
				pill.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X / s, startPos.Y.Scale, startPos.Y.Offset + d.Y / s)
			end
		end
	end)
end

-- ============ Mở / thu cửa sổ ============
showWin = function(v)
	if v == winOpen then return end
	winOpen = v
	tw(pillChev.root, 0.22, {Rotation = v and 180 or 0})
	pillChev.tint(v and C.accent or C.sub, true)
	local base = Config.UIScale
	if v then
		win.Visible = true
		winScale.Scale = base * 0.88
		tw(winScale, 0.26, {Scale = base}, Enum.EasingStyle.Back)
	else
		local t = tw(winScale, 0.16, {Scale = base * 0.86}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			if not winOpen then win.Visible = false end
		end)
	end
end
toggleWin = function() showWin(not winOpen) end
local function refreshWindowLayout()
	W, H = fitSize()
	winScale.Scale = Config.UIScale
	win.Size = UDim2.fromOffset(W, H)
	rail.Size = UDim2.fromOffset(RAIL - 12, H - 74)
	content.Size = UDim2.new(1, -(RAIL - 2), 1, -56)
	sweep.Size = UDim2.fromOffset(110, H * 2.2)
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
local function applyPillScale()
	Config.PillScale = math.clamp(Config.PillScale, 0.8, 1.3)
	pillScale.Scale = Config.PillScale
end
local function applyPillVisible() pill.Visible = State.PillVisible ~= false end
local function bindToggleKey(codeName)
	if type(codeName) == "string" and Enum.KeyCode[codeName] then Config.Keybind = codeName end
end
local captureKey = false
local function setKeyCapture(v) captureKey = (v == true) end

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
bind(UIS.InputBegan, function(i, gp)
	if gp then return end
	if captureKey then return end
	local kc = Enum.KeyCode[Config.Keybind]
	if kc and i.KeyCode == kc then toggleWin() end
end)

-- ============ Tab ============
local tabs, tabOrder = {}, 0
local rebuildTeleport, rebuildShop
local function drawIcon(kind, parent)
	local root = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ZIndex = 37}, parent)
	local parts, strokes = {}, {}
	local function bar(w, h, rot, x, y, r)
		local f = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, root), r or math.min(w, h) / 2)
		parts[#parts + 1] = f
		return f
	end
	if kind == "Farm" then
		for _, r in ipairs({0, 60, 120}) do bar(17, 2, r, 9, 9) end
	elseif kind == "Skill" then
		bar(10, 10, 45, 9, 9, 2)
	elseif kind == "Tele" then
		local ring = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(15, 15), BackgroundTransparency = 1, ZIndex = 37}, root), 8)
		strokes[#strokes + 1] = mk("UIStroke", {Color = C.sub, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, ring)
		bar(4, 4, 0, 9, 9)
	elseif kind == "Shop" then
		bar(12, 2, 0, 9, 4)
		bar(12, 2, 0, 9, 9)
		bar(12, 2, 0, 9, 14)
	elseif kind == "Fruit/ESP" then
		local ring = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(8, 10), Size = UDim2.fromOffset(10, 13), Rotation = -32, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, root), 7)
		parts[#parts + 1] = ring
		bar(7, 2, -35, 12, 5)
	else
		for _, x in ipairs({3, 9, 15}) do bar(4, 4, 0, x, 9) end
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
			tw(railInd, 0.26, {Position = UDim2.fromOffset(5, TAB_Y0 + (t.idx - 1) * TAB_STEP)}, Enum.EasingStyle.Back)
			tw(railGlow, 0.26, {Position = UDim2.fromOffset(2, TAB_Y0 - 2 + (t.idx - 1) * TAB_STEP)}, Enum.EasingStyle.Back)
			t.page.frame.CanvasPosition = Vector2.new(0, 0)
			t.page.frame.Position = UDim2.fromOffset(16, 0)
			tw(t.page.frame, 0.26, {Position = UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quint)
		end
	end
	if name == "Tele" and rebuildTeleport then rebuildTeleport() end
	if name == "Shop" and rebuildShop then rebuildShop() end
	if name == "Fruit/ESP" and refreshFruitESP then refreshFruitESP() end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable, Active = true, ClipsDescendants = true, ScrollBarThickness = 3, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.7, Visible = false, ZIndex = 32}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 30), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 18)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local idx = tabOrder
	local btn = round(mk("TextButton", {Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.fromOffset(5, TAB_Y0 + (idx - 1) * TAB_STEP), Size = UDim2.new(1, -10, 0, TAB_H), ZIndex = 36}, rail), 17)
	local lbl = mk("TextLabel", {Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -38, 1, 0), BackgroundTransparency = 1, Text = name, Font = FONT_BOLD, TextSize = 11.5, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, btn)
	local tint = drawIcon(name, btn)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	btn.MouseEnter:Connect(function() if tabs[name] and paneTitle.Text ~= name then lbl.TextColor3 = C.text end end)
	btn.MouseLeave:Connect(function() if paneTitle.Text ~= name then lbl.TextColor3 = C.sub end end)
	tabs[name] = {page = p, lbl = lbl, tint = tint, idx = idx}
	return p
end

-- ============ Tuyết trên mặt kính ============
local snowLayer = mk("Frame", {Name = "SnowfallLayer", Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true, Active = false, ZIndex = 31}, win)
local flakes = {}
do
	for i = 1, 26 do
		local size = 2 + math.random() * 2.2
		local dot = mk("Frame", {
			Name = "Snowflake" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(math.random(), math.random()),
			Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.fromRGB(240, 248, 255), BackgroundTransparency = 0.25 + math.random() * 0.4,
			BorderSizePixel = 0, Active = false, ZIndex = 31,
		}, snowLayer)
		round(dot, 3)
		flakes[i] = {ui = dot, x = math.random(), y = math.random(), speed = 0.08 + math.random() * 0.12, drift = 0.015 + math.random() * 0.022, phase = math.random() * math.pi * 2, freq = 0.7 + math.random() * 1.1}
	end
end

-- ============ Vòng hoạt ảnh (30 khung/giây, chỉ khi cửa sổ mở) ============
do
	local acc = 0
	local t0 = os.clock()
	bind(RunService.RenderStepped, function(dt)
		if not win.Visible then return end
		if Run.perf and (Run.perf.level or 0) >= 1 then return end   -- máy đang lag: đứng yên, đỡ tốn khung hình
		acc = acc + math.min(dt or 0.016, 0.05)
		if acc < 0.033 then return end
		acc = 0
		local t = os.clock() - t0
		if State.Motion ~= false then
			for _, o in ipairs(orbs) do
				if o.obj and o.obj.Parent then
					o.obj.Position = UDim2.fromScale(o.x + math.sin(t * o.sp + o.ph) * o.ax, o.y + math.cos(t * o.sp * 0.83 + o.ph) * o.ay)
				end
			end
		end
		if State.Snow and winOpen then
			local sdt = 1 / 30
			for _, f in ipairs(flakes) do
				f.y = f.y + f.speed * sdt
				f.x = f.x + math.sin(t * f.freq + f.phase) * f.drift * sdt
				if f.y > 1.04 then f.y = -0.04; f.x = math.random() end
				if f.x < -0.03 then f.x = 1.03 elseif f.x > 1.03 then f.x = -0.03 end
				f.ui.Position = UDim2.fromScale(f.x, f.y)
			end
		elseif State.Snow == false then
			for _, f in ipairs(flakes) do f.ui.Visible = false end
		end
		if State.Snow then
			for _, f in ipairs(flakes) do if not f.ui.Visible then f.ui.Visible = true end end
		end
	end)
	-- vệt sáng lướt qua mặt kính mỗi ~6.5 giây
	task.spawn(function()
		while Alive do
			task.wait(6.5)
			if win.Visible and State.Motion ~= false then
				sweep.Position = UDim2.fromOffset(-220, -H * 0.6)
				tw(sweep, 1.5, {Position = UDim2.fromOffset(W + 160, -H * 0.6)}, Enum.EasingStyle.Linear)
			end
		end
	end)
end

-- ============ Thành phần: thẻ, công tắc, nút, thanh trượt, danh sách ============
local CARD_BG = Color3.fromRGB(32, 48, 74)
local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = CARD_BG, Size = UDim2.new(1, 0, 0, h), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(f, 18)
	glass(f, 0.8, 0.1)
	stroke(f, 0.86, 1, Color3.fromRGB(172, 204, 236))
	f.MouseEnter:Connect(function() tw(f, 0.12, {BackgroundColor3 = C.hover}) end)
	f.MouseLeave:Connect(function() tw(f, 0.16, {BackgroundColor3 = CARD_BG}) end)
	return f
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or FONT_MED, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w, ZIndex = 34}, parent)
end
local function section(p, text)
	local head = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(3, 12), Position = UDim2.fromOffset(2, 6), BorderSizePixel = 0, ZIndex = 34}, head), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = FONT_BOLD, TextSize = 11, TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -12, 1, 0), ZIndex = 34}, head)
end
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = Color3.fromRGB(22, 34, 54), Size = UDim2.new(1, 0, 0, h), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), Font = FONT, TextSize = 12.5, LineHeight = 1.15, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 33}, p.frame)
	round(l, 16)
	glass(l, 0.72, 0.1)
	stroke(l, 0.88, 1, Color3.fromRGB(140, 176, 212))
	mk("UIPadding", {PaddingLeft = UDim.new(0, 14), PaddingTop = UDim.new(0, 10), PaddingRight = UDim.new(0, 14), PaddingBottom = UDim.new(0, 10)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 58 or 46)
	label(row, text, 14, C.text, 14, hint and 7 or 0, UDim2.new(1, -88, 0, hint and 21 or 46))
	if hint then label(row, hint, 10.5, C.sub, 14, 31, UDim2.new(1, -88, 0, 18), FONT) end
	local sw = round(mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(50, 30), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 35}, row), 15)
	local swStroke = stroke(sw, 0.84, 1, WHITE)
	local knob = round(mk("Frame", {BackgroundColor3 = T.knobOff, Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 36}, sw), 12)
	local function refresh(anim)
		local on = get()
		local pos = on and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3)
		local col = on and C.good or C.off
		local kc = on and T.knobOn or T.knobOff
		local strokeCol = on and C.good or WHITE
		if anim then
			tw(knob, 0.22, {Position = pos, BackgroundColor3 = kc}, Enum.EasingStyle.Back)
			tw(sw, 0.18, {BackgroundColor3 = col})
			tw(swStroke, 0.18, {Color = strokeCol, Transparency = on and 0.2 or 0.84})
		else
			knob.Position, knob.BackgroundColor3, sw.BackgroundColor3 = pos, kc, col
			swStroke.Color, swStroke.Transparency = strokeCol, on and 0.2 or 0.84
		end
	end
	sw.MouseButton1Click:Connect(function()
		set(not get())
		Run.rev = Run.rev + 1
		refresh(true)
	end)
	refresh(false)
	return {refresh = refresh, sw = sw}
end

local function button(p, text, fn)
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(40, 60, 92), TextColor3 = C.text, Font = FONT_BOLD, TextSize = 13, Size = UDim2.new(1, 0, 0, 44), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 34}, p.frame)
	round(b, 18)
	glass(b, 0.75, 0.1)
	stroke(b, 0.82, 1, Color3.fromRGB(160, 196, 230))
	b.MouseEnter:Connect(function() tw(b, 0.1, {BackgroundColor3 = C.hover}) end)
	b.MouseLeave:Connect(function() tw(b, 0.15, {BackgroundColor3 = Color3.fromRGB(40, 60, 92)}) end)
	b.MouseButton1Click:Connect(function()
		pulse(b, Color3.fromRGB(40, 60, 92))
		fn(b)
	end)
	return b
end

local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = card(p, 64)
	label(row, text, 14, C.text, 14, 7, UDim2.new(0.64, -4, 0, 20))
	local val = label(row, "", 13, C.accent, 0, 7, UDim2.new(0.36, -14, 0, 20), FONT_BOLD, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.64, 0, 0, 7)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -32, 0, 6), Position = UDim2.new(0, 16, 0, 48), BorderSizePixel = 0, ZIndex = 34}, row), 3)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 35}, track), 3)
	local knob = round(mk("Frame", {BackgroundColor3 = WHITE, Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BorderSizePixel = 0, ZIndex = 36}, track), 9)
	stroke(knob, 0.1, 2, C.accent)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Position = UDim2.new(0, 0, 0, -16), ZIndex = 37}, track)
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
			tw(knob, 0.12, {Size = UDim2.fromOffset(22, 22)}, Enum.EasingStyle.Back)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then apply(i.Position.X) end
	end)
	bind(UIS.InputEnded, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			p.frame.ScrollingEnabled = true
			tw(knob, 0.16, {Size = UDim2.fromOffset(18, 18)}, Enum.EasingStyle.Back)
			Run.rev = Run.rev + 1
		end
	end)
	render()
	return {render = render}
end
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = round(mk("Frame", {BackgroundColor3 = CARD_BG, Size = UDim2.new(1, 0, 0, 46), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), ClipsDescendants = true, ZIndex = 34}, p.frame), 18)
	glass(holder, 0.8, 0.1)
	stroke(holder, 0.86, 1, Color3.fromRGB(172, 204, 236))
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 1, ZIndex = 35}, holder)
	head.MouseEnter:Connect(function() holder.BackgroundColor3 = C.hover end)
	head.MouseLeave:Connect(function() holder.BackgroundColor3 = CARD_BG end)
	label(head, text, 14, C.text, 14, 0, UDim2.new(0.42, 0, 1, 0)).ZIndex = 36
	local cur = label(head, "", 13, C.accent, 0, 0, UDim2.new(0.58, -36, 1, 0), FONT_MED, Enum.TextXAlignment.Right)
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
		tw(chev.root, 0.18, {Rotation = 180}, Enum.EasingStyle.Back)
		chev.tint(C.accent, true)
		for idx, opt in ipairs(getOptions()) do
			local sel = opt.value == getCurrent()
			local b = round(mk("TextButton", {Text = "  " .. opt.label, Font = sel and FONT_BOLD or FONT_MED, TextSize = 13, TextColor3 = sel and C.accent or C.sub, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.accent, BackgroundTransparency = sel and 0.84 or 1, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = idx, ZIndex = 36}, list), 12)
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
	return {update = updateCur}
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
		mk("TextLabel", {BackgroundTransparency = 1, Text = t, Font = FONT_BOLD, TextSize = 12, TextColor3 = C.accent, TextTransparency = 0.15, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, ZIndex = 33}, holder)
	end
	function api.item(text, fn)
		order = order + 1
		local b = mk("TextButton", {Text = text, Font = FONT_MED, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = CARD_BG, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = order, ZIndex = 34}, holder)
		round(b, 14)
		glass(b, 0.7, 0.1)
		stroke(b, 0.88, 1, Color3.fromRGB(160, 196, 230))
		mk("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, b)
		b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
		b.MouseLeave:Connect(function() b.BackgroundColor3 = CARD_BG end)
		b.MouseButton1Click:Connect(function()
			pulse(b, CARD_BG)
			fn()
		end)
	end
	return api
end

-- ============ Các tab ============
local pFarm = newPage("Farm")
local pShop = newPage("Shop")
local pFruit = newPage("Fruit/ESP")
local pTp = newPage("Tele")
local pMisc = newPage("Cài đặt")

-- Nội dung dự phòng (uiext sẽ xoá và dựng lại bản đầy đủ; nếu uiext lỗi thì vẫn dùng được)
local farmInfo = infoBox(pFarm, 88)
toggle(pFarm, "Tự động cày quái", function() return State.Farm end, function(v)
	State.Farm = v
	if not v then setStatus("Tắt") else currentType = nil end
end, "Tự chọn quái theo cấp, đủ cấp thì tự qua đảo")
toggle(pFarm, "Tự nhận nhiệm vụ", function() return State.Quest end, function(v) State.Quest = v end)
slider(pFarm, "Tốc độ đánh", 1, 20, 1, function() return Config.HitRate or 10 end, function(v)
	Config.HitRate = v
	Config.HitGap = 1 / v
	Config.GapSet = Config.HitGap
end, "%d đòn/giây")
local diagInfo = infoBox(pFarm, 90)
button(pFarm, "Chẩn đoán và copy", function()
	Run.diag = diagText()
	if setclipboard then pcall(setclipboard, Run.diag) end
end)

local shopInfo = infoBox(pShop, 60)
shopInfo.Text = "Tab Cửa Hàng sẽ được dựng đầy đủ khi phần mở rộng cửa hàng nạp xong."

local fruitInfo = infoBox(pFruit, 60)
toggle(pFruit, "ESP quái", function() return State.ESP end, function(v) State.ESP = v end, "Tên, cấp, máu và khoảng cách")
slider(pFruit, "Tầm ESP", 100, 3000, 50, function() return Config.EspRange end, function(v) Config.EspRange = v end, "%d studs")

local teleInfo = infoBox(pTp, 60)
teleInfo.Text = "Danh sách dịch chuyển sẽ hiện khi phần mở rộng giao diện nạp xong."

slider(pMisc, "Cỡ menu", 0.6, 1.2, 0.05, function() return Config.UIScale end, function(v)
	Config.UIScale = v
	applyUIScale()
end, "x%.2f")
toggle(pMisc, "Tuyết rơi trên menu", function() return State.Snow end, function(v) State.Snow = v end)
section(pMisc, "CÔNG CỤ")
button(pMisc, "Lưu cài đặt", function() toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không có writefile") end)
button(pMisc, "Gỡ script", function()
	if env.FrostFarmUnload then env.FrostFarmUnload() end
end)

-- ============ Vùng quái (dùng cho tab Di Chuyển) ============
local function buildZones()
	local zones = {}
	for name, k in pairs(Known) do
		for _, s in ipairs(k.spots or {}) do
			local z
			for _, zz in ipairs(zones) do
				if (zz.center - s.pos).Magnitude < Config.ZoneRadius then z = zz break end
			end
			if not z then
				z = {sum = Vector3.zero, n = 0, center = s.pos, names = {}}
				zones[#zones + 1] = z
			end
			z.sum, z.n = z.sum + s.pos, z.n + 1
			z.center = z.sum / z.n
			z.names[name] = {lv = k.level, boss = k.boss}
		end
	end
	for _, z in ipairs(zones) do
		local mn, mx, list = math.huge, 0, {}
		for name, e in pairs(z.names) do
			list[#list + 1] = name
			if not e.boss and e.lv then mn, mx = math.min(mn, e.lv), math.max(mx, e.lv) end
		end
		table.sort(list)
		z.min = (mn == math.huge) and 0 or mn
		local shown = {}
		for i = 1, math.min(#list, 3) do shown[i] = list[i] end
		local more = #list > 3 and (" +" .. (#list - 3)) or ""
		if mn == math.huge then
			z.label = "Boss: " .. table.concat(shown, ", ") .. more
		else
			z.label = string.format("Lv %d-%d  %s%s", mn, mx, table.concat(shown, ", "), more)
			if mn <= myLevel() + Config.LevelMargin then z.label = "(đủ cấp) " .. z.label end
		end
	end
	table.sort(zones, function(a, b) return a.min < b.min end)
	return zones
end

-- ============ Cập nhật nhãn (0.3 giây) ============
task.spawn(function()
	while Alive do
		task.wait(0.3)
		pcall(function()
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
			farmGlyph.BackgroundColor3 = on and C.good or C.sub
			farmBtnStroke.Color = on and C.good or WHITE
			farmBtnStroke.Transparency = on and 0.35 or 0.72
			pillStroke.Color = on and C.good or WHITE
			pillStroke.Transparency = on and 0.45 or 0.84
			pill.Visible = State.PillVisible ~= false
			local ratio = (h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0
			TweenService:Create(hpFill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = ratio < Config.SafeLow and C.red or C.good}):Play()
			if win.Visible then
				local gomText = State.Bring and string.format("Gom: %d/%d  |  không có quyền %d  |  ngoài tầm %d", Run.bring.moved + Run.bring.held, Run.bring.cand, Run.bring.notOwned, Run.bring.far) or "Gom: tắt"
				if farmInfo and farmInfo.Parent then
					farmInfo.Text = string.format("%s\nQuest: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐứng %.1f/%.1f studs  |  Trúng %d%%  |  Nhịp %.2fs\n%s", Run.status, Q.last, myLevel(), Run.kills,
						math.floor(currentDps()), math.floor(fpsAvg), Run.reach, Config.FarmDist, hitRate(), Run.attackGap or Config.AttackInterval, gomText)
				end
				if Run.fired > 200 then Run.fired, Run.landed = Run.fired / 2, Run.landed / 2 end
				if diagInfo and diagInfo.Parent then diagInfo.Text = Run.diag end
				if fruitInfo and fruitInfo.Parent then
					fruitInfo.Text = string.format("Fruit trong tầm: %d  |  ESP quái: %s  |  ESP fruit: %s", Run.fruitCount or 0, State.ESP and "BẬT" or "TẮT", State.FruitESP and "BẬT" or "TẮT")
				end
			end
		end)
	end
end)

-- ============ Gỡ script ============
env.FrostFarmUnload = function()
	Alive = false
	State.Farm = false
	State.QuietCombat = false
	State.FruitESP = false
	pcall(scanCombatSounds)
	if refreshFruitESP then pcall(refreshFruitESP) end
	pcall(restoreCharacterCollisions)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
	table.clear(charConns)
	for m in pairs(esp) do espClear(m) end
	pcall(function() targetHl:Destroy() end)
	applyRender(false)
	pcall(setLowGfx, false)
	pcall(spectate, nil)
	pcall(function() gui:Destroy() end)
	env.FrostFarmUnload = nil
end

applyGlass()
applyPillScale()
applyPillVisible()
if State.NoRender then applyRender(true) end
if State.LowGfx then setLowGfx(true) end
if State.HideFx then sweepSpam() end
if Config.FpsCap > 0 then applyFpsCap(Config.FpsCap) end
selectTab("Farm")
showWin(true)
toast("Cày Tuyết · Liquid Glass đã sẵn sàng")

;(function() local ok, e = pcall(function()
-- Frost Farm UI EXT v6 (Aurora): thẻ tổng quan có thanh tiến độ nhiệm vụ, tiêu đề mục có dải màu, gọn gàng, Việt hoá.
-- Chạy trong phạm vi hàm UI. CHƯA CHẠY THỬ trong game. Mỗi tab dựng trong pcall riêng: lỗi tab nào in cảnh báo tab đó.
local function safe(label, fn)
	local ok, err = pcall(fn)
	if not ok then warn("[Cày Tuyết] lỗi dựng " .. label .. ": " .. tostring(err)) end
end
local function wipe(p)
	for _, c in ipairs(p.frame:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	p.order = 0
end
local function fmtNum(n)
	local s = tostring(math.floor(n))
	local out = string.gsub(string.reverse(s), "(%d%d%d)", "%1,")
	out = string.reverse(out)
	if string.sub(out, 1, 1) == "," then out = string.sub(out, 2) end
	return out
end
-- Tiêu đề mục: dải màu nhấn + chữ đậm
local function sec(p, text)
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(4, 14), Position = UDim2.fromOffset(2, 8), BorderSizePixel = 0, ZIndex = 34}, row), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 2), Size = UDim2.new(1, -14, 1, -2), Font = FONT_BOLD, TextSize = 12,
		TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = text, ZIndex = 34}, row)
	return row
end
-- Thẻ tổng quan: chấm trạng thái, dòng trạng thái, thanh tiến độ nhiệm vụ, dòng số liệu nhỏ
local function hero(p)
	local card = round(mk("Frame", {BackgroundColor3 = C.card2, Size = UDim2.new(1, 0, 0, 96), LayoutOrder = p:next(), BorderSizePixel = 0, ZIndex = 33}, p.frame), 14)
	stroke(card, 0.6, 1, C.accent)
	mk("UIGradient", {Color = ColorSequence.new(C.hover, C.card), Rotation = 90}, card)
	local dot = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(14, 15), BorderSizePixel = 0, ZIndex = 34}, card), 5)
	local title = mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(32, 8), Size = UDim2.new(1, -44, 0, 24), Font = FONT_BOLD, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.text, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Đang tắt", ZIndex = 34}, card)
	local sub = mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 18), Font = FONT_MED, TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.sub, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Nhiệm vụ: -", ZIndex = 34}, card)
	local barBg = round(mk("Frame", {BackgroundColor3 = C.dark, Position = UDim2.new(0, 14, 0, 58), Size = UDim2.new(1, -28, 0, 8), BorderSizePixel = 0, ZIndex = 34}, card), 4)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 35}, barBg), 4)
	local info = mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.new(0, 14, 0, 72), Size = UDim2.new(1, -28, 0, 16), Font = FONT_MED, TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.sub, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", ZIndex = 34}, card)
	return {dot = dot, title = title, sub = sub, fill = fill, info = info}
end
local function statRow(p, caps)
	local n = #caps
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	mk("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, row)
	local vals = {}
	local tints = {C.accent, C.good, Color3.fromRGB(255, 214, 140)}
	for i, cap in ipairs(caps) do
		local cell = round(mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1 / n, -(6 * (n - 1) / n), 1, 0), BorderSizePixel = 0, LayoutOrder = i, ZIndex = 33}, row), 12)
		stroke(cell, 0.8, 1, tints[i] or C.accent)
		round(mk("Frame", {BackgroundColor3 = tints[i] or C.accent, Size = UDim2.new(0, 22, 0, 3), Position = UDim2.new(0.5, -11, 0, 0), BorderSizePixel = 0, ZIndex = 34}, cell), 2)
		vals[i] = mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 9), Size = UDim2.new(1, 0, 0, 24), Font = FONT_BOLD, TextSize = 19, TextColor3 = tints[i] or C.accent, Text = "0", ZIndex = 34}, cell)
		mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 16), Font = FONT_MED, TextSize = 11, TextColor3 = C.sub, Text = cap, ZIndex = 34}, cell)
	end
	return vals
end

local heroUi, learnBox, shopBox, guardBox, rowA, farmToggle
local lastFarmUi = nil

-- ===== Tab Cày Quái =====
safe("tab Cày Quái", function()
	if Config.Mode == "Around" then Config.Mode = "Level" end
	wipe(pFarm)
	heroUi = hero(pFarm)
	rowA = statRow(pFarm, {"Cấp", "Đã hạ", "Hạ mỗi giờ"})
	sec(pFarm, "CÀY QUÁI")
	farmToggle = toggle(pFarm, "Tự động cày quái", function() return State.Farm end, function(v)
		State.Farm = v
		if v then currentType = nil else setStatus("Tắt") end
	end, "Tự chọn quái theo cấp, đủ cấp thì tự qua đảo")
	toggle(pFarm, "Tự nhận nhiệm vụ", function() return State.Quest end, function(v) State.Quest = v end, "Bay tới NPC, nhận xong mới đi đánh")
	local targetMap = {}
	local AUTO_LABEL = "Tự động theo cấp"
	dropdown(pFarm, "Mục tiêu", function()
		targetMap = {[AUTO_LABEL] = {mode = "Level"}}
		local arr = {{label = AUTO_LABEL, value = AUTO_LABEL}}
		local list, bosses = {}, {}
		for name, k in pairs(Known) do
			if k.boss then bosses[#bosses + 1] = name else list[#list + 1] = {name = name, lv = k.level or 0} end
		end
		table.sort(list, function(a, b) return a.lv < b.lv end)
		table.sort(bosses)
		for _, m in ipairs(list) do
			local label = string.format("%s (Cấp %s)", m.name, tostring(m.lv))
			targetMap[label] = {mode = "Manual", name = m.name}
			arr[#arr + 1] = {label = label, value = label}
		end
		for _, b in ipairs(bosses) do
			local label = "Boss: " .. b
			targetMap[label] = {mode = "Boss", name = b}
			arr[#arr + 1] = {label = label, value = label}
		end
		return arr
	end, function()
		if Config.Mode == "Manual" and Config.TargetName then
			local k = Known[Config.TargetName]
			return string.format("%s (Cấp %s)", Config.TargetName, tostring(k and k.level or 0))
		elseif Config.Mode == "Boss" and Config.BossName then
			return "Boss: " .. Config.BossName
		end
		return AUTO_LABEL
	end, function(v)
		local e = targetMap[v]
		if not e then return end
		Config.Mode = e.mode
		if e.mode == "Manual" then Config.TargetName = e.name elseif e.mode == "Boss" then Config.BossName = e.name end
		currentType = nil
	end)
	sec(pFarm, "CHIẾN ĐẤU")
	toggle(pFarm, "Gom quái thành cụm", function() return State.Bring end, function(v)
		State.Bring = v
		if v and not isnetworkowner then toast("Executor không có isnetworkowner: không kéo được quái, chỉ đứng giữa cụm") end
	end, "Giữ quái dưới chân mỗi khung hình, không cho đi lại")
	slider(pFarm, "Tốc độ đánh", 1, 20, 1, function() return Config.HitRate end, function(v)
		Config.HitRate = v
		Config.HitGap = 1 / v
		Config.GapSet = Config.HitGap
	end, "%d đòn/giây")
	toggle(pFarm, "Luân phiên vũ khí", function() return State.SwapWeapon end, function(v) State.SwapWeapon = v end, "Đổi qua lại cận chiến và kiếm để đánh dày hơn, cần từ 2 vũ khí")
	slider(pFarm, "Tốc độ bay", 100, 1000, 50, function() return Config.FlySpeed end, function(v)
		Config.FlySpeed = v
		if Run.fly then Run.fly.scale = 1 end
	end, "%d studs/giây")
	toggle(pFarm, "Dùng kỹ năng", function() return State.Skill.Z end, function(v)
		for k in pairs(State.Skill) do State.Skill[k] = v end
	end, "Z có sẵn; X, C, V cần dùng tay 1 lần để script học")
	toggle(pFarm, "Giảm tiếng đánh", function() return State.QuietCombat end, function(v) State.QuietCombat = v end)
	toggle(pFarm, "Chống chết", function() return State.AntiDeath end, function(v) State.AntiDeath = v end, "Máu dưới 35% thì lên cao chờ hồi đến 80% rồi cày tiếp")
	sec(pFarm, "ĐÒN ĐÁNH NHANH")
	learnBox = infoBox(pFarm, 40)
	toggle(pFarm, "Học đòn đánh", function() return Run.learn and Run.learn.learning end, function(v)
		if Run.learn then
			Run.learn.learning = v
			if v then Run.learn.atk, Run.learn.hit, Run.learn.note = nil, nil, "Đang học: hãy tự đánh trúng 1 con quái" end
		else
			toast("Thiếu phần mở rộng học đòn")
		end
	end, "Bật, tự đánh 1 con quái bằng tay, rồi tắt")
	toggle(pFarm, "Dùng đòn đã học", function() return State.UseLearned end, function(v) State.UseLearned = v end, "Đánh bằng đúng lệnh game vừa học, theo tốc độ đánh ở trên")
	sec(pFarm, "CỘNG ĐIỂM")
	toggle(pFarm, "Tự cộng điểm chỉ số", function() return State.AutoStat end, function(v) State.AutoStat = v end)
	local STAT_VN = {{"Cận chiến", "Melee"}, {"Phòng thủ", "Defense"}, {"Kiếm", "Sword"}, {"Súng", "Gun"}, {"Trái", "Blox Fruit"}}
	dropdown(pFarm, "Cộng vào", function()
		local arr = {}
		for _, s in ipairs(STAT_VN) do arr[#arr + 1] = {label = s[1], value = s[1]} end
		return arr
	end, function()
		for _, s in ipairs(STAT_VN) do
			if s[2] == Config.StatChoice then return s[1] end
		end
		return STAT_VN[1][1]
	end, function(v)
		for _, s in ipairs(STAT_VN) do
			if s[1] == v then Config.StatChoice = s[2] end
		end
	end)
end)

-- ===== Tab Định Vị (ESP) =====
safe("tab Định Vị", function()
	wipe(pFruit)
	sec(pFruit, "HIỆN THỊ")
	toggle(pFruit, "Quái thường", function() return State.EspMob end, function(v) State.EspMob = v end)
	toggle(pFruit, "Boss", function() return State.EspBoss end, function(v) State.EspBoss = v end)
	toggle(pFruit, "Người chơi", function() return State.EspPlayer end, function(v) State.EspPlayer = v end)
	toggle(pFruit, "NPC", function() return State.EspNpc end, function(v) State.EspNpc = v end)
	toggle(pFruit, "Trái cây", function() return State.EspFruit end, function(v) State.EspFruit = v end)
	toggle(pFruit, "Rương", function() return State.EspChest end, function(v) State.EspChest = v end)
	slider(pFruit, "Tầm nhìn", 100, 3000, 50, function() return Config.EspRange end, function(v) Config.EspRange = v end, "%d studs")
end)

-- ===== Tab Di Chuyển =====
safe("tab Di Chuyển", function()
	wipe(pTp)
	local teleCat = "Vùng quái"
	dropdown(pTp, "Điểm đến", function()
		return {{label = "Vùng quái", value = "Vùng quái"}, {label = "NPC", value = "NPC"}, {label = "Người chơi", value = "Người chơi"},
			{label = "Bản đồ", value = "Bản đồ"}, {label = "Xem camera", value = "Xem camera"}}
	end, function() return teleCat end, function(v)
		teleCat = v
		rebuildTeleport()
	end)
	local tpList = makeList(pTp)
	function rebuildTeleport()
		tpList.clear()
		local function go(getDest)
			task.spawn(function()
				local d = getDest()
				if not d then toast("Không xác định được điểm đến") return end
				toast(reach(d) and "Đã tới nơi" or "Thất bại hoặc server kéo lại")
			end)
		end
		if teleCat == "Vùng quái" then
			for _, z in ipairs(buildZones()) do
				local label = string.gsub(z.label, "Lv ", "Cấp ")
				tpList.item(label, function() go(function() return groundPos(z.center, 40, 150) end) end)
			end
		elseif teleCat == "NPC" then
			if NPCFolder then
				for _, n in ipairs(NPCFolder:GetChildren()) do
					if rootOf(n) then
						tpList.item(n.Name, function()
							go(function()
								local rr = rootOf(n)
								return rr and (rr.Position + rr.CFrame.LookVector * 6 + Vector3.new(0, 3, 0))
							end)
						end)
					end
				end
			end
		elseif teleCat == "Bản đồ" then
			if MapFolder then
				for _, c in ipairs(MapFolder:GetChildren()) do
					if c:IsA("Model") or c:IsA("BasePart") then
						tpList.item(c.Name, function() go(function() return groundPos(c:GetPivot().Position, 300, 1500) end) end)
					end
				end
			end
		else
			local others = {}
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= lp then others[#others + 1] = pl end
			end
			table.sort(others, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
			if teleCat == "Xem camera" then tpList.item("Dừng xem, trả camera về mình", function() spectate(nil) end) end
			for _, pl in ipairs(others) do
				local lv = pl:FindFirstChild("Level")
				local text = string.format("%s (@%s)  Cấp %s", pl.DisplayName, pl.Name, tostring(lv and lv.Value or "?"))
				if teleCat == "Xem camera" then
					tpList.item("Xem: " .. text, function() spectate(pl) end)
				else
					tpList.item(text, function() task.spawn(tpToPlayer, pl) end)
				end
			end
			if #others == 0 then tpList.item("Không có người chơi khác trong server", function() end) end
		end
	end
	rebuildTeleport()
end)

-- ===== Tab Cửa Hàng: mua trực tiếp bằng lệnh đã học, bấm 2 lần để xác nhận =====
safe("tab Cửa Hàng", function()
	wipe(pShop)
	local Shop = Run.shop
	if not Shop then error("thiếu phần mở rộng cửa hàng (frostfarm_ext2)") end
	local shopCat, pending = "Tất cả", nil
	shopBox = infoBox(pShop, 58)
	toggle(pShop, "Học cách mua", function() return Shop.learning end, function(v)
		if v then Shop.startLearn() else Shop.finishLearn() end
	end, "Bật, tự mua 1 món bằng tay trong game, rồi tắt")
	local shopList
	dropdown(pShop, "Nhóm hàng", function()
		local arr, seen = {{label = "Tất cả", value = "Tất cả"}}, {}
		for _, it in ipairs(Shop.catalog) do
			if not seen[it.cat] then
				seen[it.cat] = true
				arr[#arr + 1] = {label = it.cat, value = it.cat}
			end
		end
		return arr
	end, function() return shopCat end, function(v)
		shopCat = v
		rebuildShop()
	end)
	shopList = makeList(pShop)
	function rebuildShop()
		shopList.clear()
		pending = nil
		if not Shop.scanned then
			task.spawn(function()
				pcall(Shop.scan)
				rebuildShop()
			end)
			shopList.item("Đang đọc danh sách hàng...", function() end)
			return
		end
		local shown = 0
		for _, it in ipairs(Shop.catalog) do
			if (shopCat == "Tất cả" or it.cat == shopCat) and shown < 120 then
				shown = shown + 1
				shopList.item(string.format("%s  •  %s %s", it.name, fmtNum(it.price), it.cur), function()
					local now = os.clock()
					if pending and pending.item == it and now - pending.t < 3 then
						pending = nil
						task.spawn(function()
							local _, msg = Shop.buy(it)
							toast(msg)
						end)
					else
						pending = {item = it, t = now}
						toast("Bấm lần nữa trong 3 giây để mua " .. it.name)
					end
				end)
			end
		end
		if shown == 0 then shopList.item("Chưa tìm thấy hàng có giá trong dữ liệu game", function() end) end
	end
	rebuildShop()
end)

-- ===== Tab Cài Đặt =====
safe("tab Cài Đặt", function()
	wipe(pMisc)
	sec(pMisc, "HIỆU NĂNG")
	toggle(pMisc, "Siêu giảm lag", function() return State.UltraLite end, function(v)
		if Run.ultra then Run.ultra(v) else toast("Thiếu phần mở rộng giảm lag") end
	end, "Hạ đồ họa tối đa, tắt bóng, hiệu ứng và đổi vật liệu bản đồ; khôi phục vật liệu cần vào lại server")
	toggle(pMisc, "Tắt hình ảnh 3D", function() return State.NoRender end, function(v)
		State.NoRender = v
		applyRender(v)
	end, "Màn hình game đen, menu vẫn hiện, FPS cao nhất")
	slider(pMisc, "Giới hạn khung hình (0 = mặc định)", 0, 120, 5, function() return Config.FpsCap end, function(v)
		Config.FpsCap = v
		applyFpsCap(v)
	end)
	sec(pMisc, "GIAO DIỆN")
	slider(pMisc, "Cỡ menu", 0.6, 1.2, 0.05, function() return Config.UIScale end, function(v)
		Config.UIScale = v
		applyUIScale()
	end, "x%.2f")
	toggle(pMisc, "Tuyết rơi trên menu", function() return State.Snow end, function(v) State.Snow = v end)
	sec(pMisc, "BẢO VỆ")
	guardBox = infoBox(pMisc, 40)
	toggle(pMisc, "Chống văng", function() return State.AntiKick end, function(v) State.AntiKick = v end, "Chặn Kick do script game gọi; Kick từ server thì không chặn được")
	toggle(pMisc, "Tự vào lại khi bị ngắt kết nối", function() return State.AutoRejoin end, function(v) State.AutoRejoin = v end, "Vào lại, nạp lại script, tự bật cày")
	toggle(pMisc, "Chặn remote nghi vấn", function() return State.BlockReports end, function(v) State.BlockReports = v end, "Đoán theo tên, có thể chặn nhầm; mặc định tắt")
	sec(pMisc, "CÔNG CỤ")
	button(pMisc, "Gỡ script", function()
		if env.FrostFarmUnload then env.FrostFarmUnload() end
	end)
end)

-- ===== Nhãn tab, tiêu đề, nút bật/tắt bằng tiếng Việt =====
local TAB_VN = {Farm = "Cày Quái", Shop = "Cửa Hàng", ["Fruit/ESP"] = "Định Vị", Tele = "Di Chuyển", ["Cài đặt"] = "Cài Đặt"}
for key, vn in pairs(TAB_VN) do
	local t = tabs[key]
	if t then
		t.lbl.Text = vn
		t.lbl.TextTruncate = Enum.TextTruncate.AtEnd
	end
end
paneTitle:GetPropertyChangedSignal("Text"):Connect(function()
	local vn = TAB_VN[paneTitle.Text]
	if vn then paneTitle.Text = vn end
end)
paneTitle.Text = TAB_VN[paneTitle.Text] or paneTitle.Text
pillStat:GetPropertyChangedSignal("Text"):Connect(function()
	if pillStat.Text == "FARM" then pillStat.Text = "CÀY" elseif pillStat.Text == "OFF" then pillStat.Text = "TẮT" end
end)
pillSub:GetPropertyChangedSignal("Text"):Connect(function()
	if string.find(pillSub.Text, "Lv ", 1, true) then pillSub.Text = string.gsub(pillSub.Text, "Lv ", "Cấp ") end
end)
local VIET = {["Frost Farm"] = "Cày Tuyết", ["FROST FARM"] = "CÀY TUYẾT"}
for _, d in ipairs(gui:GetDescendants()) do
	if d:IsA("TextLabel") or d:IsA("TextButton") then
		local vn = VIET[d.Text]
		if vn then d.Text = vn end
	end
end

-- (bản Liquid Glass: bỏ đoạn làm sáng gradient cũ để không phá lớp kính; màu do chủ đề quản lý)
-- Avatar người chơi trên nút bật/tắt: thử lại bằng rbxthumb nếu GetUserThumbnailAsync không trả ảnh
local av = gui:FindFirstChild("ProfileAvatar", true)
if av and av:IsA("ImageLabel") then
	task.spawn(function()
		task.wait(2)
		if av.Parent and av.Image == "" then
			av.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", lp.UserId)
		end
	end)
end

-- ===== Vòng cập nhật chữ (0.3 giây, chỉ khi menu đang mở) =====
task.spawn(function()
	while Alive do
		task.wait(0.3)
		pcall(function()
			if farmToggle and lastFarmUi ~= State.Farm then   -- đồng bộ công tắc khi trạng thái đổi từ bên ngoài (chống chết, tự bật sau khi vào lại)
				lastFarmUi = State.Farm
				farmToggle.refresh(true)
			end
			if not win.Visible then return end
			if rowA then
				local perHour = (Run.farmSecs or 0) > 0 and math.floor(Run.kills / Run.farmSecs * 3600) or 0
				rowA[1].Text = tostring(myLevel())
				rowA[2].Text = tostring(Run.kills)
				rowA[3].Text = tostring(perHour)
			end
			if heroUi and heroUi.title.Parent then
				local b, f = Run.bring, Run.fly
				local status = (string.gsub(Run.status, "Lv", "Cấp"))
				heroUi.title.Text = State.Farm and status or "Đang tắt"
				heroUi.dot.BackgroundColor3 = State.Farm and C.good or C.off
				local qa = Q.active
				if qa and tonumber(qa.need) and tonumber(qa.need) > 0 then
					local ratio = math.clamp((tonumber(qa.progress) or 0) / tonumber(qa.need), 0, 1)
					heroUi.sub.Text = string.format("Nhiệm vụ: %s  %s/%s", tostring(qa.mob), tostring(qa.progress or 0), tostring(qa.need))
					heroUi.fill.Size = UDim2.fromScale(ratio, 1)
				else
					heroUi.sub.Text = "Nhiệm vụ: " .. tostring(Q.last)
					heroUi.fill.Size = UDim2.fromScale(0, 1)
				end
				heroUi.info.Text = string.format("Bay %d  |  %.1f đòn/giây  |  Trúng %d%%  |  Gom %d/%d  |  Vũ khí %d",
					math.floor(math.clamp(Config.FlySpeed * (f and f.scale or 1), 120, 1000)), 1 / math.max(0.05, Run.attackGap or Config.HitGap), hitRate(),
					b.moved + b.held, b.cand + 1, Run.swapTools or 0)
			end
			if learnBox and learnBox.Parent and Run.learn then learnBox.Text = Run.learn.note end
			if guardBox and guardBox.Parent and Run.guard then
				local g = Run.guard
				guardBox.Text = string.format("Đã chặn %d lệnh  |  Ngắt kết nối %d lần\n%s", g.blocked, g.disconnects, g.last)
			end
			if shopBox and shopBox.Parent and Run.shop then
				local s = Run.shop
				shopBox.Text = string.format("%s\n%s", s.tplText, s.last)
			end
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] uiext lỗi chạy: " .. tostring(e)) end end)()
;(function() local ok, e = pcall(function()
-- Frost Farm UI EXT2: mục TỰ ĐỘNG ở cuối tab Cày Quái (gom về điểm spawn, Haki). CHƯA CHẠY THỬ trong game.
-- Chạy trong phạm vi hàm UI, sau uiext.
local function sec2(p, text)
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(4, 14), Position = UDim2.fromOffset(2, 8), BorderSizePixel = 0, ZIndex = 34}, row), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 2), Size = UDim2.new(1, -14, 1, -2), Font = FONT_BOLD, TextSize = 12,
		TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = text, ZIndex = 34}, row)
end
local spawnBox, hakiBox
local okUi, errUi = pcall(function()
	pcall(sec2, pFarm, "TỰ ĐỘNG")
	toggle(pFarm, "Gom quái về điểm spawn", function() return State.BringAtSpawn end, function(v) State.BringAtSpawn = v end,
		"Kéo quái cùng loại về đúng điểm spawn thay vì giữa cụm; chỉ kéo được quái mà bạn có quyền network")
	spawnBox = infoBox(pFarm, 30)
	toggle(pFarm, "Tự bật Haki vũ khí", function() return State.AutoHaki end, function(v) State.AutoHaki = v end,
		"Bật lại Haki khi đang tắt; cần học lệnh 1 lần ở mục dưới")
	hakiBox = infoBox(pFarm, 40)
	toggle(pFarm, "Học Haki", function() return Run.haki and Run.haki.learning end, function(v)
		if not Run.haki then
			toast("Thiếu phần mở rộng Haki")
		elseif v then
			Run.haki.start()
		else
			Run.haki.cancel()
		end
	end, "Tắt Haki, bật mục này, đợi 2 giây, bấm Haki 1 lần trong game")
end)
if not okUi then warn("[Cày Tuyết] lỗi dựng mục Tự động: " .. tostring(errUi)) end
task.spawn(function()
	while Alive do
		task.wait(0.5)
		pcall(function()
			if spawnBox and spawnBox.Parent then spawnBox.Text = Run.spawnText or "Điểm tụ: chưa gom lần nào" end
			if hakiBox and hakiBox.Parent and Run.haki then hakiBox.Text = Run.haki.text() end
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] uiext2 lỗi chạy: " .. tostring(e)) end end)()
;(function() local ok, e = pcall(function()
-- Frost Farm UI EXT3: mục cài đặt cho giao diện Liquid Glass, đòn đánh nhanh và bảo vệ v2.
-- Chạy trong phạm vi hàm UI, sau uiext2. Toàn bộ nằm trong pcall để lỗi ở đây không làm gãy menu.
local function sec3(p, text)
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(4, 14), Position = UDim2.fromOffset(2, 8), BorderSizePixel = 0, ZIndex = 34}, row), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 2), Size = UDim2.new(1, -14, 1, -2), Font = FONT_BOLD, TextSize = 12,
		TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = text, ZIndex = 34}, row)
end

local rapidBox, guardBox2, heatBar, heatFill
local themeDd, glassSlider, pillSlider

local okUi3, errUi3 = pcall(function()
	-- ===== Tab Cày Quái: đổi vũ khí siêu nhanh =====
	sec3(pFarm, "ĐỔI VŨ KHÍ SIÊU NHANH")
	toggle(pFarm, "Đổi vũ khí siêu nhanh", function() return State.RapidSwitch end, function(v) State.RapidSwitch = v end,
		"Rút/đổi vũ khí liên tục để đòn hồi ngay, tăng tốc đánh")
	dropdown(pFarm, "Kiểu đổi", function()
		return {{label = "Đổi qua lại nhiều vũ khí", value = "Đổi qua lại nhiều vũ khí"}, {label = "Rút ra rồi đánh lại 1 vũ khí", value = "Rút ra rồi đánh lại 1 vũ khí"}}
	end, function()
		return Config.RapidMode == "flip" and "Rút ra rồi đánh lại 1 vũ khí" or "Đổi qua lại nhiều vũ khí"
	end, function(v)
		Config.RapidMode = (v == "Rút ra rồi đánh lại 1 vũ khí") and "flip" or "swap"
	end)
	slider(pFarm, "Nhịp đổi vũ khí", 4, 40, 1, function() return Config.RapidRate end, function(v) Config.RapidRate = v end, "%d lần/giây")
	rapidBox = infoBox(pFarm, 30)

	-- ===== Tab Cài Đặt: giao diện =====
	sec3(pMisc, "LIQUID GLASS")
	themeDd = dropdown(pMisc, "Chủ đề màu", function()
		local arr = {}
		for _, name in ipairs(THEME_ORDER) do arr[#arr + 1] = {label = name, value = name} end
		return arr
	end, function() return Config.Theme end, function(v)
		setTheme(v)
		toast("Đã đổi chủ đề: " .. tostring(v))
	end)
	glassSlider = slider(pMisc, "Độ đặc của kính", 0.30, 0.95, 0.01, function() return Config.Glass end, function(v)
		Config.Glass = v
		applyGlass()
	end, pct)
	pillSlider = slider(pMisc, "Cỡ nút nổi", 0.80, 1.30, 0.05, function() return Config.PillScale end, function(v)
		Config.PillScale = v
		applyPillScale()
	end, "x%.2f")
	toggle(pMisc, "Chuyển động giao diện", function() return State.Motion end, function(v) State.Motion = v end, "Tắt để menu nhẹ hơn trên máy yếu")
	toggle(pMisc, "Nút nổi tự hít mép", function() return State.AutoSnap end, function(v) State.AutoSnap = v end)
	toggle(pMisc, "Hiện nút nổi", function() return State.PillVisible end, function(v)
		State.PillVisible = v
		applyPillVisible()
	end, "Tắt thì mở menu bằng phím bên dưới")
	button(pMisc, "Phím mở/thu menu: " .. tostring(Config.Keybind) .. "  (bấm để đổi)", function(b)
		if Run._capKey then return end
		Run._capKey = true
		setKeyCapture(true)
		b.Text = "Hãy nhấn phím muốn dùng..."
		local conn = UIS.InputBegan:Connect(function(i)
			if i.UserType ~= Enum.UserInputType.Keyboard then return end
			if conn then pcall(function() conn:Disconnect() end) end
			conn = nil
			Run._capKey = false
			setKeyCapture(false)
			local name = i.KeyCode and i.KeyCode.Name or nil
			if name and Enum.KeyCode[name] then
				bindToggleKey(name)
				toast("Đã đổi phím mở menu thành " .. name)
			end
			if b.Parent then b.Text = "Phím mở/thu menu: " .. tostring(Config.Keybind) .. "  (bấm để đổi)" end
		end)
	end)
	button(pMisc, "Trả giao diện về mặc định", function()
		Config.Glass, Config.PillScale, Config.Keybind = 0.62, 1, "RightShift"
		State.Motion, State.AutoSnap, State.PillVisible = true, true, true
		setTheme("Aurora")
		applyGlass()
		applyPillScale()
		applyPillVisible()
		if themeDd then themeDd.update() end   -- chưa đổi được chữ hiển thị nếu khác, vẫn áp chủ đề
		if glassSlider then glassSlider.render() end
		if pillSlider then pillSlider.render() end
		toast("Đã trả giao diện về mặc định")
	end)

	-- ===== Tab Cài Đặt: bảo vệ v2 =====
	sec3(pMisc, "BẢO VỆ V2 · ẨN THÂN")
	toggle(pMisc, "Chỉ số nghi vấn (ẩn thân)", function() return State.Stealth end, function(v) State.Stealth = v end,
		"Bị nghi ngờ thì tự giãn nhịp đánh, giảm nguy cơ bị khoá")
	toggle(pMisc, "Tạm ẩn khi nghi vấn cao", function() return State.ShadowPause end, function(v) State.ShadowPause = v end,
		"Ngưỡng 80%: dừng cày 22-40 giây rồi tự cày lại")
	toggle(pMisc, "Nghỉ tay giả người", function() return State.Humanize end, function(v) State.Humanize = v end,
		"Thỉnh thoảng nghỉ 0,35-1,25 giây sau vài chục đòn cho giống người chơi")
	guardBox2 = infoBox(pMisc, 62)
	local heatTrack = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, 0, 0, 6), BorderSizePixel = 0, LayoutOrder = pMisc:next(), ZIndex = 33}, pMisc.frame), 3)
	heatFill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 34}, heatTrack), 3)

	-- ===== Tab Cài Đặt: hiệu năng =====
	sec3(pMisc, "TỰ CANH HIỆU NĂNG")
	toggle(pMisc, "Tự giảm đồ họa khi FPS thấp", function() return State.AutoLag end, function(v) State.AutoLag = v end,
		"FPS dưới ngưỡng 3 giây liên tiếp: tắt tuyết, giảm đồ họa; ổn định lại thì trả về")
	toggle(pMisc, "Tắt 3D khi FPS rất thấp", function() return State.DeepLag end, function(v) State.DeepLag = v end,
		"FPS vẫn thấp sau khi giảm đồ họa: tạm tắt hình ảnh 3D, menu vẫn hiện")
	slider(pMisc, "Ngưỡng FPS thấp", 10, 40, 1, function() return Config.LagFps end, function(v) Config.LagFps = v end, "%d FPS")
end)
if not okUi3 then warn("[Cày Tuyết] lỗi dựng mục Liquid Glass: " .. tostring(errUi3)) end

task.spawn(function()
	while Alive do
		task.wait(0.5)
		pcall(function()
			if rapidBox and rapidBox.Parent then
				local r = Run.rapid
				rapidBox.Text = r and string.format("Vũ khí: %d  |  Đã đổi: %d  |  Đòn: %d\n%s", r.tools or 0, r.swaps or 0, r.hits or 0, tostring(r.note)) or "Thiếu phần mở rộng"
			end
			if guardBox2 and guardBox2.Parent then
				local s, g = Run.stealth, Run.guard
				local g2 = Run.guard2
				local p2 = Run.perf
				if s then
					guardBox2.Text = string.format("Nhiệt nghi vấn: %d%%  |  Chế độ: %s  |  Nghỉ tay: %d\nChặn: %d (kick %d, report %d, dịch chuyển %d)\n%s\n%s",
						math.floor(s.heat or 0), tostring(s.mode), (s.rests or 0),
						g and (g.blocked or 0) or 0, g2 and (g2.kickSeen or 0) or 0, g2 and (g2.reports or 0) or 0, g2 and (g2.tpHits or 0) or 0,
						s.last or "", p2 and p2.last or "")
				end
			end
			if heatFill and heatFill.Parent then
				local s = Run.stealth
				heatFill.Size = UDim2.fromScale(math.clamp(((s and s.heat or 0) / 100), 0, 1), 1)
				heatFill.BackgroundColor3 = (s and (s.heat or 0) >= 80) and C.red or C.accent
			end
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] uiext3 lỗi chạy: " .. tostring(e)) end end)()
end
local __ffResult = __FrostFarmBuildUI__()
task.spawn(function()
--[[
  Frost Farm FX | lớp hiệu ứng chạy RIÊNG sau khi menu đã dựng xong.
  Bản Liquid Glass: tìm cửa sổ theo tên FFWin / nút nổi FFPill (do frostfarm_ui.lua đặt).
  Thêm: viền kính xoay màu chậm, gợn sóng khi bấm nút, vòng sáng lan quanh nút nổi khi đang cày.
  Lỗi ở file này không ảnh hưởng menu và vòng farm.
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local host = (gethui and gethui()) or game:GetService("CoreGui")
local gui = host:FindFirstChild("FrostFarm") or host:WaitForChild("FrostFarm", 10)
if not gui then
	warn("[FrostFarmFX] không thấy giao diện FrostFarm, bỏ qua")
	return
end

local alive, conns = true, {}
local function bind(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end
gui.Destroying:Connect(function()
	alive = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end)

local function tw(o, t, props, style, dir)
	local x = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
local function safe(name, fn)
	local ok, err = pcall(fn)
	if not ok then warn("[FrostFarmFX] " .. name .. ": " .. tostring(err)) end
end

local win = gui:FindFirstChild("FFWin")
local pill = gui:FindFirstChild("FFPill")

-- ===== Nút: co nhẹ khi nhấn + gợn sóng =====
local handledBtn = setmetatable({}, {__mode = "k"})
local function scaleAbove(o)
	local s, cur = 1, o.Parent
	while cur and cur ~= gui do
		local u = cur:FindFirstChildOfClass("UIScale")
		if u then s = s * u.Scale end
		cur = cur.Parent
	end
	return s
end
local function setupButton(b)
	if handledBtn[b] then return end
	handledBtn[b] = true
	local par = b.Parent
	if par and par:IsA("GuiObject") and par.Size.Y.Offset == 6 then return end   -- vùng chạm của thanh trượt
	local us = Instance.new("UIScale")
	us.Parent = b
	bind(b.InputBegan, function(i)
		if not isPress(i) then return end
		tw(us, 0.07, {Scale = 0.965})
		task.delay(0.12, function()
			if us.Parent then tw(us, 0.2, {Scale = 1}, Enum.EasingStyle.Back) end
		end)
		local sz = b.AbsoluteSize
		if sz.X < 90 or sz.Y < 30 then return end
		local s = scaleAbove(b) + (us.Scale > 0 and us.Scale or 1) - 1
		if s <= 0 then s = 1 end
		local lx = (i.Position.X - b.AbsolutePosition.X) / s
		local ly = (i.Position.Y - b.AbsolutePosition.Y) / s
		b.ClipsDescendants = true
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromOffset(lx, ly)
		r.Size = UDim2.fromOffset(0, 0)
		r.BackgroundColor3 = Color3.new(1, 1, 1)
		r.BackgroundTransparency = 0.84
		r.BorderSizePixel = 0
		r.ZIndex = b.ZIndex + 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = r
		r.Parent = b
		local d = math.max(sz.X, sz.Y) / s * 1.7
		tw(r, 0.45, {Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1})
		task.delay(0.5, function() if r.Parent then r:Destroy() end end)
	end)
end
local function consider(d)
	if not alive then return end
	if d:IsA("GuiButton") then safe("nút", function() setupButton(d) end) end
end
for _, d in ipairs(gui:GetDescendants()) do consider(d) end
bind(gui.DescendantAdded, function(d)
	if d:IsA("GuiButton") then task.defer(consider, d) end
end)

-- ===== Viền kính xoay màu chậm =====
safe("viền xoay", function()
	if not win then return end
	local st = win:FindFirstChildOfClass("UIStroke")
	if not st then return end
	local g = st:FindFirstChildOfClass("UIGradient")
	if not g then
		g = Instance.new("UIGradient")
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(120, 214, 255)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		})
		g.Parent = st
	end
	local t0 = os.clock()
	bind(RunService.RenderStepped, function()
		if win.Visible then g.Rotation = ((os.clock() - t0) * 26) % 360 end
	end)
end)

-- ===== Vòng sáng lan quanh nút nổi khi đang cày =====
safe("sóng nút nổi", function()
	if not pill then return end
	local statL
	for _, d in ipairs(pill:GetDescendants()) do
		if d:IsA("TextLabel") and (d.Text == "FARM" or d.Text == "CÀY" or d.Text == "OFF" or d.Text == "TẮT") then
			statL = d
			break
		end
	end
	if not statL then return end
	local function ping()
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromScale(0.5, 0.5)
		r.Size = UDim2.fromScale(1, 1)
		r.BackgroundTransparency = 1
		r.BorderSizePixel = 0
		r.ZIndex = 59
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = r
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(120, 220, 190)
		s.Thickness = 2
		s.Transparency = 0.4
		s.Parent = r
		r.Parent = pill
		tw(r, 1.2, {Size = UDim2.new(1, 24, 1, 24)})
		tw(s, 1.2, {Transparency = 1})
		task.delay(1.3, function() if r.Parent then r:Destroy() end end)
	end
	task.spawn(function()
		while alive do
			if statL.Text == "FARM" or statL.Text == "CÀY" then
				ping()
				task.wait(1.6)
			else
				task.wait(0.4)
			end
		end
	end)
end)

print("[FrostFarmFX] đã nạp hiệu ứng Liquid Glass")

end)
return __ffResult