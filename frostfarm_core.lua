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

