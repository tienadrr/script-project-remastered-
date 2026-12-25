--[[
  Project Remastered Hub
  PlaceId 75616037906915. Dữ liệu từ pr_dump.txt, pr_dump2.txt, pr_dump3.txt của bạn.
  CHƯA CHẠY THỬ trong game. Giá trị ghi "CHƯA TINH CHỈNH" là ước lượng.
  RightShift hoặc nút tròn "PR" để ẩn/hiện menu. Chạy lại script sẽ tự gỡ bản cũ.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local StatsService = game:GetService("Stats")
local lp = Players.LocalPlayer

if game.PlaceId ~= 75616037906915 then
	warn("[PRHub] PlaceId khác dump (75616037906915), dừng.")
	return
end

local env = (getgenv and getgenv()) or _G
if env.PRHubUnload then pcall(env.PRHubUnload) end

local Alive = true
local conns = {}
local function bind(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

-- ===== Dữ liệu game (từ dump) =====
local Remotes = RS:WaitForChild("Remotes", 15)
local EnemiesFolder = workspace:WaitForChild("Enemies", 15)
if not Remotes or not EnemiesFolder then
	warn("[PRHub] thiếu ReplicatedStorage.Remotes hoặc Workspace.Enemies, dừng.")
	return
end
local NPCFolder = workspace:FindFirstChild("NPCs")
local MapFolder = workspace:FindFirstChild("Map")
local R = {
	SkillState = Remotes:FindFirstChild("SkillState"),
	CommE = Remotes:FindFirstChild("CommE"),
	CommF_ = Remotes:FindFirstChild("CommF_"),
	AddStat = Remotes:FindFirstChild("RequestAddStat"),
	QuestRequest = Remotes:FindFirstChild("QuestRequest"),
	SetHome = Remotes:FindFirstChild("SetHomePointRequest"),
}

local Config = {
	-- Di chuyển
	TweenSpeed = 140,                    -- CHƯA TINH CHỈNH
	FarmOffset = Vector3.new(0, 3, 4),   -- CHƯA TINH CHỈNH: vị trí so với quái
	FarArea = 350,                       -- xa hơn thì teleport thay vì tween
	-- Đánh: nhịp lấy từ config game (RequestConfig), mặc định 0.5s như code ClientWeapon
	SpeedMul = 1.0,                      -- nhân thời gian chờ giữa 2 đòn, 1 = đúng config game
	DefaultM1Gap = 0.5,
	UseComboGap = true,                  -- cộng ComboCooldown sau đòn thứ 4 (ý nghĩa chưa xác nhận)
	KillTimeout = 25,
	-- Chọn quái
	LevelMargin = 0,
	AroundRadius = 250,
	YLimit = 30000,                      -- bỏ quái có |Y| vượt mức (dump có Galley Captain ở Y=130687)
	-- Gom quái (thử nghiệm)
	BringRadius = 200, BringMax = 8,
	-- Né khi máu thấp
	SafeLow = 0.30, SafeHigh = 0.80, SafeLift = 90, SafeMax = 45,
	-- Skill Z mặc định, theo thời gian trong remote spy lần 3
	SkillHold = 0.05, SkillUpdates = 11, SkillInterval = 0.045, SkillCooldownDefault = 8,
	-- Teleport
	TeleportMode = "instant",            -- "instant" hoặc "glide"
	GlideTime = 1, StreamWait = 1, ZoneRadius = 700,
	-- Khác
	WalkSpeed = 40, EspRange = 1500, EspMax = 40,
	StatChoice = "Melee", FpsCap = 0,
	Mode = "Level", TargetName = nil, BossName = nil,
}
local State = {
	Farm = false, Quest = false, SafeMode = true, Noclip = false, ESP = false,
	Speed = false, InfJump = false, AutoStat = false, Bring = false, Highlight = true,
	HUD = true, HideFx = false, LowGfx = false, NoRender = false, TpNoclip = false,
	Snow = true,
	Skill = {Z = false, X = false, C = false, V = false},
}
local Run = {
	kills = 0, status = "Tắt", statsText = "Chưa đọc (bấm Làm mới)", info = nil,
	tpFails = 0, lastFail = "chưa có", dmg = {}, fps = 60, pendingToast = nil,
	diag = "Bấm 'Chẩn đoán' khi farm bị kẹt",
}

-- ===== Lưu / nạp cài đặt =====
local SAVE_FILE = "PRHub.json"
local LEGACY_SAVE_FILE = "PRHub_v4.json"
local SAVE_CFG = {"TweenSpeed", "SpeedMul", "FarArea", "LevelMargin", "AroundRadius", "BringRadius", "BringMax",
	"WalkSpeed", "SafeLow", "SafeHigh", "EspRange", "FpsCap", "Mode", "TargetName", "BossName", "TeleportMode", "StatChoice"}
local SAVE_ST = {"Quest", "SafeMode", "Noclip", "ESP", "Speed", "InfJump", "AutoStat", "Bring", "Highlight", "HUD", "HideFx", "Snow"}
local function saveSettings()
	if not writefile then return false end
	local data = {cfg = {}, st = {}, skill = {}}
	for _, k in ipairs(SAVE_CFG) do data.cfg[k] = Config[k] end
	for _, k in ipairs(SAVE_ST) do data.st[k] = State[k] end
	for k, v in pairs(State.Skill) do data.skill[k] = v end
	return pcall(writefile, SAVE_FILE, HttpService:JSONEncode(data))
end
local function loadSettings()
	if not (isfile and readfile) then return false end
	local function exists(path)
		local ok, result = pcall(isfile, path)
		return ok and result == true
	end
	local sourceFile = exists(SAVE_FILE) and SAVE_FILE or (exists(LEGACY_SAVE_FILE) and LEGACY_SAVE_FILE or nil)
	if not sourceFile then return false end
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(sourceFile)) end)
	if not ok or type(data) ~= "table" then return false end
	for _, k in ipairs(SAVE_CFG) do
		local v = data.cfg and data.cfg[k]
		if v ~= nil and (type(v) == "number" or type(v) == "string") and (Config[k] == nil or type(Config[k]) == type(v)) then Config[k] = v end
	end
	for _, k in ipairs(SAVE_ST) do
		local v = data.st and data.st[k]
		if type(v) == "boolean" then State[k] = v end
	end
	for k in pairs(State.Skill) do
		local v = data.skill and data.skill[k]
		if type(v) == "boolean" then State.Skill[k] = v end
	end
	if sourceFile == LEGACY_SAVE_FILE and type(writefile) == "function" then
		pcall(writefile, SAVE_FILE, HttpService:JSONEncode(data))
	end
	return true
end
loadSettings()

-- ===== Helper nhân vật =====
local function char() return lp.Character end
local function hrp() local c = char(); return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char(); return c and c:FindFirstChildOfClass("Humanoid") end
local function heldTool() local c = char(); return c and c:FindFirstChildOfClass("Tool") end
local function myLevel() local v = lp:FindFirstChild("Level"); return (v and tonumber(v.Value)) or 1 end

-- ===== UI cơ bản + toast =====
local C = {
	-- Winter palette: midnight navy, glacier blue, cranberry and evergreen.
	bg = Color3.fromRGB(8, 18, 30), side = Color3.fromRGB(13, 30, 44), card = Color3.fromRGB(20, 41, 57),
	hover = Color3.fromRGB(31, 59, 77), accent = Color3.fromRGB(137, 218, 241), accent2 = Color3.fromRGB(238, 112, 132),
	good = Color3.fromRGB(91, 216, 160), bad = Color3.fromRGB(239, 105, 117),
	text = Color3.fromRGB(239, 248, 252), sub = Color3.fromRGB(153, 184, 199), off = Color3.fromRGB(51, 77, 93),
	snow = Color3.fromRGB(226, 245, 252), pine = Color3.fromRGB(35, 101, 82),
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

local gui = mk("ScreenGui", {Name = "PRHub", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true, DisplayOrder = 999})
if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
local function tryParent(parent)
	if not parent then return false end
	return pcall(function() gui.Parent = parent end)
end
local mounted = false
if type(gethui) == "function" then
	local ok, result = pcall(gethui)
	if ok and result then mounted = tryParent(result) end
end
if not mounted then
	local ok, result = pcall(function() return game:GetService("CoreGui") end)
	if ok then mounted = tryParent(result) end
end
if not mounted then
	local ok, result = pcall(function() return lp:WaitForChild("PlayerGui", 10) end)
	if ok then mounted = tryParent(result) end
end
if not mounted then
	warn("[PRHub] Không thể gắn giao diện; kiểm tra quyền GUI của executor.")
	pcall(function() gui:Destroy() end)
	return
end

local toastL = mk("TextLabel", {
	BackgroundColor3 = C.card, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 13,
	AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, -40), Visible = false, ZIndex = 50, Text = "",
}, gui)
round(toastL, 16)
mk("UIPadding", {PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16)}, toastL)
mk("UIStroke", {Color = C.accent, Thickness = 1}, toastL)
local toastToken = 0
local function toast(text)
	toastToken = toastToken + 1
	local mine = toastToken
	toastL.Text = text
	toastL.Visible = true
	toastL.Position = UDim2.new(0.5, 0, 0, -40)
	TweenService:Create(toastL, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = UDim2.new(0.5, 0, 0, 12)}):Play()
	task.delay(2.4, function()
		if mine == toastToken then
			TweenService:Create(toastL, TweenInfo.new(0.2), {Position = UDim2.new(0.5, 0, 0, -40)}):Play()
			task.delay(0.22, function()
				if mine == toastToken then toastL.Visible = false end
			end)
		end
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

-- Level: ưu tiên "[Lv. N]" trong SpawnPartName (attr Level của boss trong dump hay bằng 1)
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

-- Bộ nhớ quái từng thấy: tên -> level, boss, các điểm spawn (không phụ thuộc quái đang được stream)
local Known = {}
local function scanKnown()
	for m in pairs(mobs) do
		local r = rootOf(m)
		if r and m:FindFirstChildOfClass("Humanoid") then
			local p = r.Position
			if validPos(p) then
				local k = Known[m.Name]
				if not k then
					k = {spots = {}, boss = isBoss(m)}
					Known[m.Name] = k
				end
				k.level = k.level or mobLevel(m)
				k.boss = isBoss(m)
				local near = false
				for _, s in ipairs(k.spots) do
					if (s.pos - p).Magnitude < 120 then near = true break end
				end
				if not near and #k.spots < 12 then k.spots[#k.spots + 1] = {pos = p, emptyUntil = 0} end
			end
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

local Unreach = {}
local blacklist = {}
local function markUnreachable(name, secs, why)
	Unreach[name] = os.clock() + secs
	Run.lastFail = name .. ": " .. why
	toast("Bỏ qua " .. name .. ": " .. why)
end

local function pickType()
	if Config.Mode == "Manual" then return Config.TargetName end
	if Config.Mode == "Boss" then return Config.BossName end
	local lv = myLevel() + Config.LevelMargin
	local now = os.clock()
	local best, bestLv, lowest, lowestLv
	for name, k in pairs(Known) do
		if not k.boss and k.level and (Unreach[name] or 0) < now then
			if k.level <= lv and (not bestLv or k.level > bestLv) then best, bestLv = name, k.level end
			if not lowestLv or k.level < lowestLv then lowest, lowestLv = name, k.level end
		end
	end
	return best or lowest
end

local function nearestMob(name)
	local me = hrp()
	if not me then return end
	local best, bd = nil, math.huge
	local now = os.clock()
	for m in pairs(mobs) do
		if m.Name == name and (blacklist[m] or 0) < now and alive(m) then
			local p = rootOf(m).Position
			if validPos(p) then
				local d = (p - me.Position).Magnitude
				if d < bd then best, bd = m, d end
			end
		end
	end
	return best, bd
end

local function nearestAround()
	local me = hrp()
	if not me then return end
	local lv = myLevel() + Config.LevelMargin
	local best, bd = nil, math.huge
	local now = os.clock()
	for m in pairs(mobs) do
		if (blacklist[m] or 0) < now and not isBoss(m) and alive(m) then
			local ml = mobLevel(m)
			if not ml or ml <= lv then
				local p = rootOf(m).Position
				local d = (p - me.Position).Magnitude
				if validPos(p) and d <= Config.AroundRadius and d < bd then best, bd = m, d end
			end
		end
	end
	return best
end

-- ===== Teleport =====
local function groundPos(pos, up, down)
	local ex = {EnemiesFolder}
	local c = char()
	if c then ex[#ex + 1] = c end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ex
	local res = workspace:Raycast(pos + Vector3.new(0, up, 0), Vector3.new(0, -(up + down), 0), params)
	if res then return res.Position + Vector3.new(0, 5, 0) end
	return pos + Vector3.new(0, 6, 0)
end

local lastTp = 0
local function teleportTo(target)
	if os.clock() - lastTp < 0.4 then task.wait(0.4) end
	lastTp = os.clock()
	local me = hrp()
	if not me then return false end
	local cam = workspace.CurrentCamera

	-- đợi map stream quanh điểm đến (tránh rơi xuyên đất), tối đa StreamWait giây
	local done = false
	task.spawn(function()
		pcall(function() lp:RequestStreamAroundAsync(target) end)
		done = true
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < Config.StreamWait do task.wait() end

	me = hrp()
	if not me then return false end
	local dest = CFrame.new(target) * me.CFrame.Rotation
	if Config.TeleportMode == "glide" then
		State.TpNoclip = true
		local tw = TweenService:Create(me, TweenInfo.new(Config.GlideTime, Enum.EasingStyle.Linear), {CFrame = dest})
		tw:Play()
		tw.Completed:Wait()
		State.TpNoclip = false
	else
		local delta = dest.Position - me.Position
		pcall(function()
			me.Anchored = true
			me.AssemblyLinearVelocity = Vector3.zero
			me.CFrame = dest
			if cam then cam.CFrame = cam.CFrame + delta end   -- dời camera cùng frame để khỏi giật
			task.wait(0.12)
		end)
		me.Anchored = false
		me.AssemblyLinearVelocity = Vector3.zero
	end

	task.wait(0.35)
	me = hrp()
	return me ~= nil and (me.Position - target).Magnitude <= 80
end

-- Thử teleport; nếu server kéo lại thì thử lướt 1 giây; ghi lý do khi thất bại
local function reach(pos)
	if teleportTo(pos) then Run.tpFails = 0 return true end
	local prev = Config.TeleportMode
	Config.TeleportMode = "glide"
	local ok = teleportTo(pos)
	Config.TeleportMode = prev
	if ok then Run.tpFails = 0 return true end
	Run.tpFails = Run.tpFails + 1
	local me = hrp()
	Run.lastFail = string.format("TP thất bại, cách đích %d studs | zone=%s | khoá=%s",
		me and math.floor((me.Position - pos).Magnitude) or -1,
		tostring(lp:GetAttribute("CurrentZone")), tostring(lp:GetAttribute("ZoneLocked")))
	return false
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
	local h = hum()
	local bp = lp:FindFirstChildOfClass("Backpack")
	local t = bp and bp:FindFirstChild("Combat")
	if t and h then h:EquipTool(t) end
	return heldTool()
end

-- Config đòn thường: lấy từ phản hồi của RequestConfig (table có Cooldowns / ComboCooldown / M1Name)
local M1 = {name = "CM1", gaps = nil, comboGap = nil, seen = false}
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
	if not tool then return end
	if tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return end
	hookToolConfig(tool)
	local gap = Config.DefaultM1Gap
	if tool.Name == "Combat" then
		local r = tool:FindFirstChild("RemoteEvent")
		if not r then return end
		combo = combo % 4 + 1
		r:FireServer(M1.name, combo)
		if M1.gaps then gap = tonumber(M1.gaps[combo] or M1.gaps[1]) or gap end
		if combo == 4 and Config.UseComboGap and M1.comboGap then gap = gap + M1.comboGap end
	else
		pcall(function() tool:Activate() end)
	end
	nextHit = now + gap * Config.SpeedMul
end

-- Skill: Z có sẵn chuỗi từ remote spy; skill khác học bằng cách bạn dùng tay 1 lần
local Recorded = {}       -- ["Combat/X"] = {steps}
local rec = nil
local Learned = nil
local skillCd, skillRunning = {}, {}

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
				local a1, a2 = pk[1], pk[2]
				if rec and os.clock() - rec.t0 > 6 then rec = nil end
				if not rec and self == R.SkillState and (a1 == "HoldStart" or a1 == "ActionStart") and type(a2) == "string" then
					rec = {key = a2, tool = toolCache and toolCache.Name or "?", steps = {}, t0 = os.clock()}
				end
				if rec then
					rec.steps[#rec.steps + 1] = {r = (self == R.SkillState) and "SkillState" or self.Name, n = pk.n, a = pk, t = os.clock() - rec.t0}
					if self == R.SkillState and a1 == "ActionEnd" then
						local id = rec.tool .. "/" .. rec.key
						Recorded[id] = rec.steps
						Run.pendingToast = "Đã học skill " .. id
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
		local gap = st.t - last
		if gap > 0 then task.wait(math.min(gap, 1.5)) end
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

local function skillId(tool, key) return tool.Name .. "/" .. key end
local function skillReady(key)
	local tool = heldTool()
	if not tool then return false end
	local id = skillId(tool, key)
	if skillRunning[id] or tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return false end
	if not (Recorded[id] or id == "Combat/Z") then return false end
	return os.clock() >= (skillCd[id] or 0)
end
local function playSkill(key, dir)
	local tool = heldTool()
	if not tool then return end
	local id = skillId(tool, key)
	skillRunning[id] = true
	local cd = tonumber(tool:GetAttribute("CooldownDuration_" .. key)) or Config.SkillCooldownDefault
	skillCd[id] = os.clock() + cd
	pcall(function()
		if Recorded[id] then replay(tool, Recorded[id], dir) else defaultZ(tool, dir) end
	end)
	skillRunning[id] = false
end

-- Đọc yêu cầu mastery của từng skill từ ModuleScript SkillSetup của tool đang cầm
local defsCache, defsAt, defsTool = {}, 0, nil
local function skillDefs(tool)
	if not tool then return {} end
	if defsTool == tool and os.clock() - defsAt < 10 then return defsCache end
	defsTool, defsAt, defsCache = tool, os.clock(), {}
	local m = tool:FindFirstChild("SkillSetup")
	if not (m and m:IsA("ModuleScript")) then return defsCache end
	local ok, data = pcall(require, m)
	if not ok or type(data) ~= "table" then return defsCache end
	local function walk(t, name, depth)
		if depth > 3 then return end
		if type(t.RequiredMastery) == "number" then
			local key = (typeof(t.KeyCode) == "EnumItem") and t.KeyCode.Name or name
			defsCache[#defsCache + 1] = {key = tostring(key), req = t.RequiredMastery, cd = t.Cooldown}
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
	if not tool then return nil end
	local v = tool:FindFirstChild("Mastery")
	if v and v:IsA("ValueBase") then return v.Value end
	return lp:GetAttribute("Mastery_" .. tool.Name)
end

-- ===== Quest =====
local currentType
local function sendQuest()
	if not (State.Quest and Learned and R.QuestRequest) then return end
	task.spawn(function()
		local ok = pcall(function() return R.QuestRequest:InvokeServer("StartQuest", Learned) end)
		Run.pendingToast = ok and "Đã gửi lại quest" or "Gửi quest lỗi"
	end)
end

-- ===== Highlight mục tiêu, gom quái, DPS =====
local targetHl = mk("Highlight", {FillColor = C.accent, OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.75, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop})
local function setTargetHighlight(m)
	if m and State.Highlight then
		targetHl.Adornee = m
		targetHl.Parent = m
	else
		targetHl.Adornee = nil
		targetHl.Parent = nil
	end
end

if sethiddenproperty then
	pcall(sethiddenproperty, lp, "SimulationRadius", 1e9)
	pcall(sethiddenproperty, lp, "MaxSimulationRadius", 1e9)
end
-- Chỉ có tác dụng nếu client đang giữ quyền vật lý của quái. Chưa kiểm chứng trên game này.
local function bringMobs(target, name)
	local tr = rootOf(target)
	if not tr then return end
	local pt = tr.Position
	local n = 0
	for m in pairs(mobs) do
		if m ~= target and m.Name == name and alive(m) then
			local r = rootOf(m)
			if (r.Position - pt).Magnitude <= Config.BringRadius then
				r.AssemblyLinearVelocity = Vector3.zero
				r.CFrame = CFrame.new(pt + Vector3.new(math.random(-3, 3), 0, math.random(-3, 3)))
				n = n + 1
				if n >= Config.BringMax then break end
			end
		end
	end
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
local function setStatus(s) Run.status = s end

local function safeWait()
	local h = hum()
	if not h or h.MaxHealth <= 0 or h.Health / h.MaxHealth >= Config.SafeLow then return end
	setStatus("Máu thấp, lánh lên cao chờ hồi")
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

-- Đi tới điểm spawn đã biết của loại quái (kể cả khi quái đang không được stream), đợi quái hiện ra
local function travelToType(name)
	local k = Known[name]
	local me = hrp()
	if not k or not me or #k.spots == 0 then return false end
	local best, bd
	local now = os.clock()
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
		if nearestMob(name) then return true end
		task.wait(0.25)
	end
	best.emptyUntil = os.clock() + 30
	return false
end

local function chooseTarget()
	if Config.Mode == "Around" then
		local m = nearestAround()
		if m then return m, m.Name end
		return nil, nil, "Không có quái trong bán kính quanh đây"
	end
	local name = pickType()
	if not name then return nil, nil, "Chưa có dữ liệu quái / chưa chọn quái" end
	local m = nearestMob(name)
	if m then return m, name end
	return nil, name, "Không thấy " .. name
end

local function farmStep()
	local me, h = hrp(), hum()
	if not (me and h) or h.Health <= 0 then task.wait(1) return end
	if State.SafeMode then safeWait() end

	local mob, name, why = chooseTarget()
	if not mob then
		if name then
			if not travelToType(name) then
				setStatus(why or ("Không thấy " .. name))
				task.wait(0.5)
			end
		else
			setStatus(why or "Không có mục tiêu")
			task.wait(0.7)
		end
		return
	end
	if name ~= currentType then
		currentType = name
		sendQuest()
	end

	local er = rootOf(mob)
	local eh = mob:FindFirstChildOfClass("Humanoid")
	local function place()
		return CFrame.lookAt((er.CFrame * CFrame.new(Config.FarmOffset)).Position, er.Position)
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
	elseif dist > 15 then
		setStatus("Di chuyển tới " .. name)
		local tw = TweenService:Create(me, TweenInfo.new(dist / Config.TweenSpeed, Enum.EasingStyle.Linear), {CFrame = place()})
		tw:Play()
		local t1 = os.clock()
		while Alive and State.Farm and tw.PlaybackState == Enum.PlaybackState.Playing and os.clock() - t1 < 15 do task.wait() end
		tw:Cancel()
	end

	setTargetHighlight(mob)
	local t0, lastBring, lastHp = os.clock(), 0, eh and eh.Health or 0
	while Alive and State.Farm and alive(mob) and os.clock() - t0 < Config.KillTimeout do
		me, h = hrp(), hum()
		if not me or not h or h.Health <= 0 then break end
		if State.SafeMode and h.MaxHealth > 0 and h.Health / h.MaxHealth < Config.SafeLow then break end
		er = rootOf(mob)
		if not er then break end
		me.AssemblyLinearVelocity = Vector3.zero
		me.CFrame = place()
		if State.Bring and os.clock() - lastBring > 0.3 then
			lastBring = os.clock()
			bringMobs(mob, name)
		end
		if eh then
			local hp = eh.Health
			if hp < lastHp then addDamage(lastHp - hp) end
			lastHp = hp
		end
		setStatus(string.format("Đánh %s Lv%s", name, tostring(mobLevel(mob) or "?")))
		attack()
		local v = er.Position - me.Position
		if v.Magnitude > 0.1 then
			local dir = v.Unit
			for key, on in pairs(State.Skill) do
				if on and skillReady(key) then task.spawn(playSkill, key, dir) end
			end
		end
		task.wait(0.05)
	end
	setTargetHighlight(nil)
	if not alive(mob) then
		Run.kills = Run.kills + 1
	elseif State.Farm and os.clock() - t0 >= Config.KillTimeout then
		blacklist[mob] = os.clock() + 30
	end
end

task.spawn(function()
	while Alive do
		task.wait(0.1)
		if State.Farm then
			local ok, err = pcall(farmStep)
			if not ok then
				setStatus("Lỗi: " .. tostring(err))
				task.wait(1)
			end
		end
	end
end)

-- ===== Stats =====
local function getStats()
	if not R.CommF_ then return nil end
	local ok, res = pcall(function() return R.CommF_:InvokeServer("RequestStats") end)
	if ok and type(res) == "table" then return res end
	return nil
end
local function statsText(info)
	local s = info.Stats or {}
	return string.format("Cấp %s/%s  |  Điểm còn: %s\nMelee %s  Defense %s  Sword %s  Gun %s  Fruit %s",
		tostring(info.Level), tostring(info.MaxLevel), tostring(info.AvailablePoints),
		tostring(s.Melee), tostring(s.Defense), tostring(s.Sword), tostring(s.Gun), tostring(s["Blox Fruit"]))
end
task.spawn(function()
	while Alive do
		task.wait(1.5)
		if State.AutoStat and R.AddStat then
			local info = getStats()
			if info then
				Run.info = info
				Run.statsText = statsText(info)
				if (info.AvailablePoints or 0) > 0 then
					local s = Config.StatChoice
					local cur = info.Stats and info.Stats[s]
					local max = info.MaxStatPoints and info.MaxStatPoints[s]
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
task.spawn(function()
	while Alive do
		task.wait(6)
		if State.HUD and not State.AutoStat then
			local info = getStats()
			if info then
				Run.info = info
				Run.statsText = statsText(info)
			end
		end
	end
end)

-- ===== Noclip / Speed / Jump / AFK / FPS =====
local charParts = {}
local function onChar(c)
	charParts = {}
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then charParts[#charParts + 1] = d end
	end
	bind(c.DescendantAdded, function(d)
		if d:IsA("BasePart") then charParts[#charParts + 1] = d end
	end)
end
if lp.Character then onChar(lp.Character) end
bind(lp.CharacterAdded, onChar)
bind(RunService.Stepped, function()
	if State.Noclip or State.Farm or State.TpNoclip then
		for i = #charParts, 1, -1 do
			local p = charParts[i]
			if p.Parent then
				if p.CanCollide then p.CanCollide = false end
			else
				table.remove(charParts, i)
			end
		end
	end
end)
bind(RunService.Heartbeat, function(dt)
	if dt > 0 then Run.fps = Run.fps * 0.95 + (1 / dt) * 0.05 end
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
bind(lp.Idled, function()
	VirtualUser:CaptureController()
	VirtualUser:ClickButton2(Vector2.new())
end)

-- ===== ESP quái (BillboardGui, giới hạn số lượng) =====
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
		if State.ESP then
			local me = hrp()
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
						local tl = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.5, Font = Enum.Font.GothamMedium, TextSize = 12}, bb)
						e = {gui = bb, label = tl}
						esp[it.m] = e
					end
					local h = it.m:FindFirstChildOfClass("Humanoid")
					e.label.Text = string.format("%s Lv%s | %d HP | %dm", it.m.Name, tostring(mobLevel(it.m) or "?"), h and math.floor(h.Health) or 0, math.floor(it.d))
				end
				for m in pairs(esp) do
					if not keep[m] then espClear(m) end
				end
			end
		else
			for m in pairs(esp) do espClear(m) end
		end
	end
end)

-- ===== Hiệu năng =====
local fxClasses = {ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true}
local disabledFx = {}
local gfxOrig
local gfxToken = 0
local function setLowGfx(on)
	gfxToken = gfxToken + 1
	local my = gfxToken
	if not gfxOrig then
		gfxOrig = {shadows = Lighting.GlobalShadows}
		pcall(function() gfxOrig.deco = workspace.Terrain.Decoration end)
		pcall(function() gfxOrig.quality = settings().Rendering.QualityLevel end)
	end
	pcall(function() Lighting.GlobalShadows = not on and gfxOrig.shadows or false end)
	pcall(function()
		if gfxOrig.deco ~= nil then workspace.Terrain.Decoration = (not on) and gfxOrig.deco or false end
	end)
	pcall(function()
		if on then settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		elseif gfxOrig.quality then settings().Rendering.QualityLevel = gfxOrig.quality end
	end)
	for _, e in ipairs(Lighting:GetChildren()) do
		if e:IsA("PostEffect") then
			pcall(function()
				if on then
					if e.Enabled then
						e.Enabled = false
						disabledFx[e] = true
					end
				elseif disabledFx[e] then
					e.Enabled = true
					disabledFx[e] = nil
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
			local list = workspace:GetDescendants()
			for i, d in ipairs(list) do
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

local function sweepSpamParts()
	for _, c in ipairs(workspace:GetChildren()) do
		if c.Name == "SlashHit" or c.Name == "DamageCounterHolder" then pcall(function() c:Destroy() end) end
	end
end
bind(workspace.ChildAdded, function(c)
	if State.HideFx and (c.Name == "SlashHit" or c.Name == "DamageCounterHolder") then
		task.defer(function() pcall(function() c:Destroy() end) end)
	end
end)

local function applyRender(on)
	pcall(function() RunService:Set3dRenderingEnabled(not on) end)
end
local function applyFpsCap(v)
	if not setfpscap then return end
	if v and v > 0 then pcall(setfpscap, v) else pcall(setfpscap, 60) end
end

-- ===== Người chơi =====
local spectating
local function spectate(pl)
	local cam = workspace.CurrentCamera
	if not cam then return end
	if pl then
		local h = pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
		if h then
			cam.CameraSubject = h
			spectating = pl
			toast("Đang xem " .. pl.DisplayName)
		else
			toast("Chưa tải nhân vật người này")
		end
	else
		local h = hum()
		if h then cam.CameraSubject = h end
		spectating = nil
	end
end
local function tpToPlayer(pl)
	local c = pl.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not r then toast("Chưa tải nhân vật người này (có thể quá xa)") return end
	local ok = reach(r.Position + Vector3.new(3, 3, 3))
	toast(ok and ("Đã tới " .. pl.DisplayName) or "Dịch chuyển thất bại")
end

-- ===== Chẩn đoán =====
local function diagText()
	local lines = {}
	local lv = myLevel()
	local name = pickType()
	local k = name and Known[name]
	local loaded, aliveN = 0, 0
	for m in pairs(mobs) do
		if name and m.Name == name then
			loaded = loaded + 1
			if alive(m) then aliveN = aliveN + 1 end
		end
	end
	lines[#lines + 1] = string.format("Cấp %d | chế độ %s | chọn: %s (Lv %s)", lv, Config.Mode, tostring(name), tostring(k and k.level))
	lines[#lines + 1] = string.format("Quái loại này: %d đang tải, %d còn sống, %d điểm spawn nhớ", loaded, aliveN, k and #k.spots or 0)
	local un = {}
	for n, t in pairs(Unreach) do
		if t > os.clock() then un[#un + 1] = n end
	end
	lines[#lines + 1] = "Đang bỏ qua: " .. (#un > 0 and table.concat(un, ", ") or "không")
	lines[#lines + 1] = string.format("TP thất bại liên tiếp: %d | lần cuối: %s", Run.tpFails, Run.lastFail)
	lines[#lines + 1] = string.format("Zone=%s Lock=%s CanSet=%s Sea=%s", tostring(lp:GetAttribute("CurrentZone")), tostring(lp:GetAttribute("ZoneLocked")), tostring(lp:GetAttribute("CanSetZone")), tostring(lp:GetAttribute("SeaLoading")))
	lines[#lines + 1] = string.format("Streaming=%s | Workspace.Unloaded=%s", tostring(workspace.StreamingEnabled), tostring(workspace:FindFirstChild("Unloaded") and #workspace.Unloaded:GetChildren() or "không có"))
	lines[#lines + 1] = string.format("Config đòn: %s | M1=%s | gap1=%s", M1.seen and "đã đọc" or "chưa đọc, dùng 0.5s", M1.name, tostring(M1.gaps and M1.gaps[1]))
	return table.concat(lines, "\n")
end

-- ===== Thành phần UI =====
local function pulse(obj, base)
	TweenService:Create(obj, TweenInfo.new(0.08), {BackgroundColor3 = C.accent}):Play()
	task.delay(0.1, function()
		if obj.Parent then TweenService:Create(obj, TweenInfo.new(0.2), {BackgroundColor3 = base}):Play() end
	end)
end

local function draggable(handle, target, onClick)
	local dragging, moved, startIn, startPos = false, false, nil, nil
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved = true, false
			startIn = i.Position
			startPos = target.Position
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
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end
	end)
end

local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
local W, H = math.clamp(vp.X - 24, 260, 560), math.clamp(vp.Y - 24, 240, 350)
local win = mk("Frame", {
	Name = "Window", BackgroundColor3 = C.bg, BackgroundTransparency = 0.03,
	Size = UDim2.fromOffset(W, H), Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2),
	ClipsDescendants = true, Visible = false,
}, gui)
round(win, 14)
mk("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(11, 27, 42)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 16, 27)),
	}), Rotation = 90,
}, win)
mk("UIStroke", {Color = C.accent, Transparency = 0.24, Thickness = 1.35}, win)
local winScale = mk("UIScale", {Scale = 0.88}, win)

local function fitWindow()
	local camera = workspace.CurrentCamera
	local size = camera and camera.ViewportSize or Vector2.new(800, 450)
	local width = math.clamp(size.X - 24, 260, 560)
	local height = math.clamp(size.Y - 24, 240, 350)
	win.Size = UDim2.fromOffset(width, height)
	win.Position = UDim2.new(0.5, -width / 2, 0.5, -height / 2)
end
fitWindow()
if workspace.CurrentCamera then
	bind(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), fitWindow)
end
bind(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	local camera = workspace.CurrentCamera
	if camera then
		bind(camera:GetPropertyChangedSignal("ViewportSize"), fitWindow)
		fitWindow()
	end
end)

-- Snow particles remain behind the controls and can be disabled in Misc.
for i = 1, 9 do
	local flake = mk("TextLabel", {
		Name = "Snowflake" .. i, BackgroundTransparency = 1,
		Text = (i % 3 == 0) and "✧" or "❄",
		Font = Enum.Font.Gotham, TextSize = math.random(10, 16),
		TextColor3 = C.snow, TextTransparency = 0.48,
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.new(math.random(), 0, -0.1, 0),
		ZIndex = 1, Visible = State.Snow,
	}, win)
	task.spawn(function()
		while Alive and flake.Parent do
			if State.Snow and win.Visible then
				flake.Visible = true
				flake.Position = UDim2.new(math.random(), 0, -0.08, 0)
				flake.TextTransparency = 0.28 + math.random() * 0.35
				local drift = math.clamp(flake.Position.X.Scale + (math.random() - 0.5) * 0.14, 0.02, 0.98)
				local tw = TweenService:Create(flake, TweenInfo.new(math.random(5, 9), Enum.EasingStyle.Linear), {
					Position = UDim2.new(drift, 0, 1.08, 0), TextTransparency = 0.9,
				})
				tw:Play()
				tw.Completed:Wait()
			else
				flake.Visible = false
				task.wait(0.25)
			end
		end
	end)
end

local winToken, winTween, windowOpen = 0, nil, false
local function showWin(visible)
	visible = visible == true
	if windowOpen == visible and ((visible and win.Visible) or (not visible and not win.Visible)) then return end
	windowOpen = visible
	winToken = winToken + 1
	local token = winToken
	if winTween then pcall(function() winTween:Cancel() end) end
	if visible then
		win.Visible = true
		winScale.Scale = 0.88
	else
		winScale.Scale = math.max(winScale.Scale, 0.88)
	end
	local tween = TweenService:Create(
		winScale,
		TweenInfo.new(visible and 0.3 or 0.18,
			visible and Enum.EasingStyle.Back or Enum.EasingStyle.Quad,
			visible and Enum.EasingDirection.Out or Enum.EasingDirection.In),
		{Scale = visible and 1 or 0.88}
	)
	winTween = tween
	if not visible then
		local completedConnection
		completedConnection = tween.Completed:Connect(function(playbackState)
			if completedConnection then completedConnection:Disconnect() end
			if token == winToken and playbackState == Enum.PlaybackState.Completed and not windowOpen then
				win.Visible = false
			end
		end)
	end
	tween:Play()
end
local function toggleWin()
	showWin(not windowOpen)
end

local titleBar = mk("Frame", {
	BackgroundColor3 = C.side, BackgroundTransparency = 0.02,
	Size = UDim2.new(1, 0, 0, 38), ZIndex = 2,
}, win)
mk("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 43, 58)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 25, 40)),
	}), Rotation = 0,
}, titleBar)
local accentBar = mk("Frame", {
	BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, 2),
	Position = UDim2.new(0, 0, 1, -2), BorderSizePixel = 0, ZIndex = 3,
}, titleBar)
local grad = mk("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.accent),
		ColorSequenceKeypoint.new(0.48, C.text),
		ColorSequenceKeypoint.new(1, C.accent2),
	}), Offset = Vector2.new(-0.5, 0),
}, accentBar)
TweenService:Create(grad, TweenInfo.new(3.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
	Offset = Vector2.new(0.5, 0),
}):Play()

mk("TextLabel", {
	BackgroundTransparency = 1, Text = "❄  PROJECT REMASTERED HUB",
	Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.text,
	TextXAlignment = Enum.TextXAlignment.Left,
	Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -145, 1, 0), ZIndex = 3,
}, titleBar)
mk("TextLabel", {
	BackgroundTransparency = 1, Text = "✦  ❄  ✦",
	Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.accent2,
	TextTransparency = 0.12, Position = UDim2.new(1, -126, 0, 0),
	Size = UDim2.fromOffset(78, 38), ZIndex = 3,
}, titleBar)

local closeBtn = mk("TextButton", {
	Text = "×", Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = C.text,
	BackgroundColor3 = C.card, AutoButtonColor = false,
	Size = UDim2.fromOffset(28, 24), AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0), ZIndex = 4,
}, titleBar)
round(closeBtn, 7)
mk("UIStroke", {Color = C.accent2, Transparency = 0.4, Thickness = 1}, closeBtn)
closeBtn.MouseButton1Click:Connect(function() showWin(false) end)
draggable(titleBar, win)

local fab = mk("TextButton", {
	Text = "PR", Font = Enum.Font.GothamBold, TextSize = 15,
	TextColor3 = Color3.fromRGB(8, 25, 38), BackgroundColor3 = C.accent,
	AutoButtonColor = false, Size = UDim2.fromOffset(46, 46),
	Position = UDim2.new(0, 16, 0.5, -23), ZIndex = 40,
}, gui)
round(fab, 23)
local fabStroke = mk("UIStroke", {Color = C.accent2, Transparency = 0.12, Thickness = 2}, fab)
draggable(fab, fab, toggleWin)
bind(UIS.InputBegan, function(i, gp)
	if not gp and i.KeyCode == Enum.KeyCode.RightShift then toggleWin() end
end)

local side = mk("Frame", {BackgroundColor3 = C.side, Position = UDim2.fromOffset(0, 38), Size = UDim2.new(0, 112, 1, -38), BorderSizePixel = 0}, win)
mk("UIListLayout", {Padding = UDim.new(0, 3), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder}, side)
mk("UIPadding", {PaddingTop = UDim.new(0, 8)}, side)
local content = mk("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(120, 44), Size = UDim2.new(1, -128, 1, -52)}, win)

local tabs = {}
local rebuildTeleport, rebuildPlayers
local function selectTab(name)
	for n, t in pairs(tabs) do
		local on = n == name
		TweenService:Create(t.btn, TweenInfo.new(0.15), {
				BackgroundColor3 = on and C.accent or C.side,
				TextColor3 = on and Color3.fromRGB(8, 25, 38) or C.sub,
			}):Play()
		local f = t.page.frame
		if on then
			if not f.Visible then
				f.Position = UDim2.fromOffset(14, 0)
				f.Visible = true
				TweenService:Create(f, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.fromOffset(0, 0)}):Play()
			end
		else
			f.Visible = false
		end
	end
	if name == "Teleport" and rebuildTeleport then rebuildTeleport() end
	if name == "Người chơi" and rebuildPlayers then rebuildPlayers() end
end
local tabOrder = 0
local function newPage(name)
	local sf = mk("ScrollingFrame", {Name = name, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.accent, Visible = false}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingBottom = UDim.new(0, 8), PaddingRight = UDim.new(0, 6)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local btn = mk("TextButton", {Text = name, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.sub, BackgroundColor3 = C.side, AutoButtonColor = false, Size = UDim2.new(1, -16, 0, 32), LayoutOrder = tabOrder}, side)
	round(btn, 8)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	tabs[name] = {page = p, btn = btn}
	return p
end

local function section(p, text)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = p:next()}, p.frame)
end

local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = C.card, BackgroundTransparency = 0.04, Size = UDim2.new(1, 0, 0, h), LayoutOrder = p:next(), Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = ""}, p.frame)
	round(l)
	mk("UIStroke", {Color = C.accent, Transparency = 0.82, Thickness = 1}, l)
	mk("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingRight = UDim.new(0, 10)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = mk("Frame", {BackgroundColor3 = C.card, BackgroundTransparency = 0.035, Size = UDim2.new(1, 0, 0, hint and 46 or 36), LayoutOrder = p:next()}, p.frame)
	round(row)
	mk("UIStroke", {Color = C.accent, Transparency = 0.9, Thickness = 1}, row)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(12, hint and 5 or 0), Size = UDim2.new(1, -70, 0, hint and 20 or 36)}, row)
	if hint then
		mk("TextLabel", {BackgroundTransparency = 1, Text = hint, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(12, 25), Size = UDim2.new(1, -70, 0, 16)}, row)
	end
	local sw = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(40, 22), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0)}, row)
	round(sw, 11)
	mk("UIStroke", {Color = C.accent2, Transparency = 0.48, Thickness = 1}, sw)
	local knob = mk("Frame", {BackgroundColor3 = C.text, Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3)}, sw)
	round(knob, 8)
	local function refresh(anim)
		local on = get()
		local pos = on and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3)
		local col = on and C.accent or C.off
		local knobColor = on and Color3.fromRGB(8, 25, 38) or C.text
		if anim then
			TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Position = pos, BackgroundColor3 = knobColor,
			}):Play()
			TweenService:Create(sw, TweenInfo.new(0.16), {BackgroundColor3 = col}):Play()
		else
			knob.Position = pos
			knob.BackgroundColor3 = knobColor
			sw.BackgroundColor3 = col
		end
	end
	sw.MouseButton1Click:Connect(function()
		set(not get())
		refresh(true)
	end)
	refresh(false)
	return {refresh = refresh}
end

local function button(p, text, fn)
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = C.card, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 13, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = p:next()}, p.frame)
	round(b)
	local border = mk("UIStroke", {Color = C.accent, Transparency = 0.82, Thickness = 1}, b)
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), {BackgroundColor3 = C.hover}):Play()
		TweenService:Create(border, TweenInfo.new(0.12), {Transparency = 0.25, Color = C.accent2}):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), {BackgroundColor3 = C.card}):Play()
		TweenService:Create(border, TweenInfo.new(0.15), {Transparency = 0.82, Color = C.accent}):Play()
	end)
	b.MouseButton1Click:Connect(function()
		pulse(b, C.card)
		fn(b)
	end)
	return b
end

local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = p:next()}, p.frame)
	round(row)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(0.7, 0, 0, 18)}, row)
	local val = mk("TextLabel", {BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.accent2, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.7, 0, 0, 6), Size = UDim2.new(0.3, -12, 0, 18)}, row)
	local track = mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 0, 34)}, row)
	round(track, 3)
	local fill = mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1)}, track)
	round(fill, 3)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, -9)}, track)
	local function render()
		local v = get()
		fill.Size = UDim2.fromScale(math.clamp((v - min) / (max - min), 0, 1), 1)
		val.Text = string.format(fmt, v)
	end
	local dragging = false
	local function apply(x)
		local a = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local v = min + a * (max - min)
		v = math.floor(v / step + 0.5) * step
		set(math.clamp(v, min, max))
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
		end
	end)
	render()
end

-- Danh sách chọn: chỉ tạo mục khi mở, đóng thì huỷ (nhẹ)
local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next(), ClipsDescendants = true}, p.frame)
	round(holder)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 1}, holder)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0.45, 0, 1, 0)}, head)
	local cur = mk("TextLabel", {BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.accent2, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0.45, 0, 0, 0), Size = UDim2.new(0.55, -30, 1, 0)}, head)
	local arrow = mk("TextLabel", {BackgroundTransparency = 1, Text = "▾", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = C.sub, Position = UDim2.new(1, -26, 0, 0), Size = UDim2.fromOffset(20, 36)}, head)
	local list = mk("ScrollingFrame", {Visible = false, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 2, BackgroundColor3 = C.side, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3}, holder)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, list)
	local function updateCur() cur.Text = tostring(getCurrent() or "—") end
	local function close()
		list.Visible = false
		arrow.Text = "▾"
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
	end
	head.MouseButton1Click:Connect(function()
		if list.Visible then close() return end
		list.Visible = true
		arrow.Text = "▴"
		for idx, opt in ipairs(getOptions()) do
			local b = mk("TextButton", {Text = "  " .. opt.label, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.side, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = idx}, list)
			b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
			b.MouseLeave:Connect(function() b.BackgroundColor3 = C.side end)
			b.MouseButton1Click:Connect(function()
				onPick(opt.value)
				updateCur()
				close()
			end)
		end
	end)
	updateCur()
	return {refresh = updateCur}
end

-- Danh sách nút động (Teleport, Người chơi)
local function makeList(p)
	local holder = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next()}, p.frame)
	mk("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local order = 0
	local api = {}
	function api.clear()
		for _, c in ipairs(holder:GetChildren()) do
			if not c:IsA("UIListLayout") then c:Destroy() end
		end
		order = 0
	end
	function api.head(t)
		order = order + 1
		mk("TextLabel", {BackgroundTransparency = 1, Text = t, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = order}, holder)
	end
	function api.item(text, fn)
		order = order + 1
		local b = mk("TextButton", {Text = text, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = C.card, AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order}, holder)
		round(b)
		mk("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10)}, b)
		b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
		b.MouseLeave:Connect(function() b.BackgroundColor3 = C.card end)
		b.MouseButton1Click:Connect(function()
			pulse(b, C.card)
			fn()
		end)
	end
	return api
end

-- ===== Trang: Farm =====
local pFarm = newPage("Farm")
section(pFarm, "Trạng thái")
local farmInfo = infoBox(pFarm, 98)
section(pFarm, "Auto farm")
toggle(pFarm, "Auto Farm", function() return State.Farm end, function(v)
	State.Farm = v
	if v then currentType = nil else setStatus("Tắt") end
end, "Chọn quái theo level, tự qua đảo, đánh")
button(pFarm, "Chế độ: Auto theo level", function()
	Config.Mode = "Level"
	toast("Auto theo level")
end)
button(pFarm, "Chế độ: Farm quanh đây (không dịch chuyển xa)", function()
	Config.Mode = "Around"
	toast("Farm quanh đây, bán kính " .. Config.AroundRadius)
end)
dropdown(pFarm, "Chọn quái", function()
	local arr = {}
	for name, k in pairs(Known) do
		if not k.boss then arr[#arr + 1] = {label = string.format("%s (Lv %s)", name, tostring(k.level or "?")), value = name, lv = k.level or 0} end
	end
	table.sort(arr, function(a, b) return a.lv < b.lv end)
	return arr
end, function() return Config.TargetName end, function(v)
	Config.TargetName = v
	Config.Mode = "Manual"
end)
dropdown(pFarm, "Chọn boss", function()
	local arr = {}
	for name, k in pairs(Known) do
		if k.boss then arr[#arr + 1] = {label = name, value = name} end
	end
	table.sort(arr, function(a, b) return a.label < b.label end)
	return arr
end, function() return Config.BossName end, function(v)
	Config.BossName = v
	Config.Mode = "Boss"
end)
toggle(pFarm, "Gom quái (thử nghiệm)", function() return State.Bring end, function(v) State.Bring = v end, "Chỉ hiệu quả nếu client giữ quyền vật lý quái")
toggle(pFarm, "Né khi máu thấp", function() return State.SafeMode end, function(v) State.SafeMode = v end, "Lên cao chờ hồi máu rồi quay lại")
toggle(pFarm, "Auto Quest", function() return State.Quest end, function(v) State.Quest = v end, "Nhận quest bằng tay 1 lần để script học")
toggle(pFarm, "Highlight mục tiêu", function() return State.Highlight end, function(v) State.Highlight = v end)
slider(pFarm, "Tốc độ đánh (nhân thời gian chờ)", 0.30, 1.50, 0.05, function() return Config.SpeedMul end, function(v) Config.SpeedMul = v end, "x%.2f")
slider(pFarm, "Bán kính farm quanh đây", 50, 800, 10, function() return Config.AroundRadius end, function(v) Config.AroundRadius = v end)
slider(pFarm, "Tốc độ di chuyển", 60, 300, 10, function() return Config.TweenSpeed end, function(v) Config.TweenSpeed = v end)
slider(pFarm, "Cho phép đánh cao hơn level", 0, 60, 1, function() return Config.LevelMargin end, function(v) Config.LevelMargin = v end)
section(pFarm, "Chẩn đoán (khi kẹt không qua đảo)")
local diagInfo = infoBox(pFarm, 128)
button(pFarm, "Chẩn đoán + copy", function()
	Run.diag = diagText()
	if setclipboard then pcall(setclipboard, Run.diag) end
end)

-- ===== Trang: Skill =====
local pSkill = newPage("Skill")
section(pSkill, "Vũ khí đang cầm")
local skillInfo = infoBox(pSkill, 96)
toggle(pSkill, "Dùng skill Z khi farm", function() return State.Skill.Z end, function(v) State.Skill.Z = v end, "Chuỗi lấy từ remote spy")
toggle(pSkill, "Dùng skill X", function() return State.Skill.X end, function(v) State.Skill.X = v end, "Cần mastery đủ, dùng tay 1 lần để học")
toggle(pSkill, "Dùng skill C", function() return State.Skill.C end, function(v) State.Skill.C = v end, "Dùng tay 1 lần để học")
toggle(pSkill, "Dùng skill V", function() return State.Skill.V end, function(v) State.Skill.V = v end, "Dùng tay 1 lần để học")
button(pSkill, "Xoá skill đã học", function()
	Recorded = {}
	toast("Đã xoá skill học được")
end)

-- ===== Trang: Teleport =====
local pTp = newPage("Teleport")
button(pTp, "Làm mới danh sách", function() rebuildTeleport() end)
local tpList = makeList(pTp)
local function buildZones()
	local zones = {}
	for name, k in pairs(Known) do
		for _, s in ipairs(k.spots) do
			local z
			for _, zz in ipairs(zones) do
				if (zz.center - s.pos).Magnitude < Config.ZoneRadius then z = zz break end
			end
			if not z then
				z = {sum = Vector3.zero, n = 0, center = s.pos, names = {}}
				zones[#zones + 1] = z
			end
			z.sum = z.sum + s.pos
			z.n = z.n + 1
			z.center = z.sum / z.n
			z.names[name] = {lv = k.level, boss = k.boss}
		end
	end
	for _, z in ipairs(zones) do
		local mn, mx, list = math.huge, 0, {}
		for name, e in pairs(z.names) do
			list[#list + 1] = name
			if not e.boss and e.lv then
				mn = math.min(mn, e.lv)
				mx = math.max(mx, e.lv)
			end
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
function rebuildTeleport()
	tpList.clear()
	local function go(getDest)
		task.spawn(function()
			local d = getDest()
			if not d then toast("Không xác định được điểm đến") return end
			toast(reach(d) and "Đã dịch chuyển" or "Thất bại hoặc server kéo lại")
		end)
	end
	tpList.head("Vùng quái (theo điểm spawn đã thấy, xếp theo level)")
	for _, z in ipairs(buildZones()) do
		tpList.item(z.label, function() go(function() return groundPos(z.center, 40, 150) end) end)
	end
	if NPCFolder then
		tpList.head("NPC")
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
	if MapFolder then
		tpList.head("Workspace.Map (thử, điểm đáp tính bằng raycast)")
		for _, c in ipairs(MapFolder:GetChildren()) do
			if c:IsA("Model") or c:IsA("BasePart") then
				tpList.item(c.Name, function() go(function() return groundPos(c:GetPivot().Position, 300, 1500) end) end)
			end
		end
	end
end

-- ===== Trang: Người chơi =====
local pPl = newPage("Người chơi")
button(pPl, "Làm mới danh sách", function() rebuildPlayers() end)
button(pPl, "Dừng xem (về nhân vật của mình)", function() spectate(nil) end)
local plList = makeList(pPl)
function rebuildPlayers()
	plList.clear()
	local others = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= lp then others[#others + 1] = pl end
	end
	table.sort(others, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
	if #others == 0 then
		plList.head("Không có người chơi khác trong server")
		return
	end
	local function label(pl)
		local lv = pl:FindFirstChild("Level")
		return string.format("%s (@%s)  Lv %s", pl.DisplayName, pl.Name, tostring(lv and lv.Value or "?"))
	end
	plList.head("Dịch chuyển tới người chơi")
	for _, pl in ipairs(others) do
		plList.item(label(pl), function() task.spawn(tpToPlayer, pl) end)
	end
	plList.head("Xem camera người chơi")
	for _, pl in ipairs(others) do
		plList.item(label(pl), function() spectate(pl) end)
	end
end

-- ===== Trang: Stats =====
local pStats = newPage("Stats")
local statsInfoBox = infoBox(pStats, 56)
button(pStats, "Làm mới thông tin", function()
	task.spawn(function()
		local info = getStats()
		if info then
			Run.info = info
			Run.statsText = statsText(info)
		else
			Run.statsText = "Không đọc được RequestStats"
		end
	end)
end)
dropdown(pStats, "Cộng vào", function()
	local arr = {}
	for _, n in ipairs({"Melee", "Defense", "Sword", "Gun", "Blox Fruit"}) do arr[#arr + 1] = {label = n, value = n} end
	return arr
end, function() return Config.StatChoice end, function(v) Config.StatChoice = v end)
toggle(pStats, "Auto cộng điểm", function() return State.AutoStat end, function(v) State.AutoStat = v end, "RequestAddStat(tên, 1) như spy ghi lại")

-- ===== Trang: Hiệu năng =====
local pPerf = newPage("Hiệu năng")
local perfToggles = {}
perfToggles.norender = toggle(pPerf, "Tắt render 3D", function() return State.NoRender end, function(v)
	State.NoRender = v
	applyRender(v)
end, "Nhẹ nhất khi treo máy, menu và HUD vẫn hiện")
perfToggles.lowgfx = toggle(pPerf, "Giảm đồ họa", function() return State.LowGfx end, function(v)
	State.LowGfx = v
	setLowGfx(v)
end, "Tắt hiệu ứng hạt, bóng, hậu kỳ")
perfToggles.hidefx = toggle(pPerf, "Xoá hiệu ứng đòn / số sát thương", function() return State.HideFx end, function(v)
	State.HideFx = v
	if v then sweepSpamParts() end
end, "Xoá SlashHit, DamageCounterHolder ngay khi xuất hiện")
slider(pPerf, "Giới hạn FPS (0 = đặt về 60)", 0, 120, 5, function() return Config.FpsCap end, function(v)
	Config.FpsCap = v
	applyFpsCap(v)
end)
button(pPerf, "Chế độ AFK siêu nhẹ (bật cả ba + 20 FPS)", function()
	State.NoRender, State.LowGfx, State.HideFx = true, true, true
	Config.FpsCap = 20
	applyRender(true)
	setLowGfx(true)
	sweepSpamParts()
	applyFpsCap(20)
	for _, t in pairs(perfToggles) do t.refresh(true) end
	toast("Đã bật chế độ AFK siêu nhẹ")
end)
button(pPerf, "Tắt chế độ AFK", function()
	State.NoRender, State.LowGfx, State.HideFx = false, false, false
	Config.FpsCap = 0
	applyRender(false)
	setLowGfx(false)
	applyFpsCap(0)
	for _, t in pairs(perfToggles) do t.refresh(true) end
	toast("Đã tắt chế độ AFK")
end)

-- ===== Trang: Misc =====
local pMisc = newPage("Misc")
toggle(pMisc, "Tuyết rơi giao diện", function() return State.Snow end, function(v) State.Snow = v end, "Bật/tắt hiệu ứng tuyết trong menu mùa đông")
toggle(pMisc, "HUD trạng thái", function() return State.HUD end, function(v) State.HUD = v end, "Cửa sổ nhỏ kéo được: máu, XP, DPS")
toggle(pMisc, "ESP quái", function() return State.ESP end, function(v) State.ESP = v end, "Tên, level, máu, khoảng cách")
toggle(pMisc, "Noclip", function() return State.Noclip end, function(v) State.Noclip = v end)
toggle(pMisc, "Tăng tốc chạy", function() return State.Speed end, function(v) State.Speed = v end)
slider(pMisc, "Tốc độ chạy", 16, 120, 1, function() return Config.WalkSpeed end, function(v) Config.WalkSpeed = v end)
toggle(pMisc, "Nhảy vô hạn", function() return State.InfJump end, function(v) State.InfJump = v end)
button(pMisc, "Kiểu teleport: tức thì (bấm để đổi sang lướt 1 giây)", function(b)
	if Config.TeleportMode == "instant" then
		Config.TeleportMode = "glide"
		b.Text = "Kiểu teleport: lướt 1 giây (bấm để đổi sang tức thì)"
	else
		Config.TeleportMode = "instant"
		b.Text = "Kiểu teleport: tức thì (bấm để đổi sang lướt 1 giây)"
	end
end)
button(pMisc, "Né (Dodge)", function()
	if R.CommE then R.CommE:FireServer("Dodge") end
end)
button(pMisc, "Đặt điểm hồi sinh (SetHomePointRequest)", function()
	if not R.SetHome then toast("Không thấy remote") return end
	task.spawn(function()
		local ok, res = pcall(function() return R.SetHome:InvokeServer() end)
		toast(ok and ("Phản hồi: " .. tostring(res)) or "Gọi lỗi")
	end)
end)
button(pMisc, "Lưu cài đặt", function()
	toast(saveSettings() and "Đã lưu PRHub.json" or "Executor không có writefile")
end)
button(pMisc, "Nạp cài đặt", function()
	toast(loadSettings() and "Đã nạp, mở lại menu để thấy công tắc" or "Chưa có file hoặc không đọc được")
end)
button(pMisc, "Vào lại server (rejoin)", function()
	pcall(function() TeleportService:Teleport(game.PlaceId, lp) end)
end)
button(pMisc, "Gỡ script", function()
	if env.PRHubUnload then env.PRHubUnload() end
end)

-- ===== HUD =====
local hud = mk("Frame", {BackgroundColor3 = C.bg, BackgroundTransparency = 0.08, Size = UDim2.fromOffset(236, 118), Position = UDim2.fromOffset(72, 12), Visible = State.HUD}, gui)
round(hud, 10)
mk("UIStroke", {Color = C.accent, Transparency = 0.34, Thickness = 1.1}, hud)
local hudStatus = mk("TextLabel", {BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(216, 16)}, hud)
local function makeBar(parent, y, color)
	local track = mk("Frame", {BackgroundColor3 = C.off, Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(216, 14)}, parent)
	round(track, 7)
	local fill = mk("Frame", {BackgroundColor3 = color, Size = UDim2.fromScale(0, 1)}, track)
	round(fill, 7)
	local lab = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Color3.new(1, 1, 1), Text = ""}, track)
	return function(ratio, text)
		TweenService:Create(fill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)}):Play()
		lab.Text = text
	end
end
local setHp = makeBar(hud, 28, C.bad)
local setXp = makeBar(hud, 48, C.accent)
local hudStats = mk("TextLabel", {BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.sub, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(10, 68), Size = UDim2.fromOffset(216, 44)}, hud)
draggable(hud, hud)

-- ===== Cập nhật nhãn (0.3 giây, chỉ phần đang hiển thị) =====
local fabOn = false
task.spawn(function()
	while Alive do
		task.wait(0.3)
		if Run.pendingToast then
			toast(Run.pendingToast)
			Run.pendingToast = nil
		end
		-- nút tròn đổi màu khi đang farm
		if State.Farm ~= fabOn then
			fabOn = State.Farm
			TweenService:Create(fabStroke, TweenInfo.new(0.3), {Color = fabOn and C.good or C.accent2}):Play()
			TweenService:Create(fab, TweenInfo.new(0.3), {BackgroundColor3 = fabOn and Color3.fromRGB(40, 150, 95) or C.accent}):Play()
		end
		hud.Visible = State.HUD
		if State.HUD then
			local h = hum()
			hudStatus.Text = (State.Farm and "● " or "○ ") .. Run.status
			setHp((h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0, h and string.format("HP %d/%d", math.floor(h.Health), math.floor(h.MaxHealth)) or "HP -")
			local info = Run.info
			if info and info.RequiredXp and info.RequiredXp > 0 then
				setXp((info.CurrentXp or 0) / info.RequiredXp, string.format("Lv %d   XP %d/%d", myLevel(), info.CurrentXp or 0, info.RequiredXp))
			else
				setXp(0, "Lv " .. myLevel())
			end
			local ping = "?"
			pcall(function() ping = tostring(math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue())) end)
			hudStats.Text = string.format("Giết %d  |  DPS %d\nFPS %d  |  Ping %s ms", Run.kills, math.floor(currentDps()), math.floor(Run.fps), ping)
		end
		if win.Visible then
			local modeText
			if Config.Mode == "Level" then modeText = "Auto theo level"
			elseif Config.Mode == "Around" then modeText = "Quanh đây (" .. Config.AroundRadius .. " studs)"
			elseif Config.Mode == "Manual" then modeText = "Quái: " .. tostring(Config.TargetName)
			else modeText = "Boss: " .. tostring(Config.BossName) end
			local learned = "chưa (nhận quest bằng tay 1 lần)"
			if type(Learned) == "table" then learned = tostring(Learned.Table) .. " #" .. tostring(Learned.Number) end
			farmInfo.Text = string.format("Trạng thái: %s\nChế độ: %s\nCấp %d  |  Giết: %d  |  DPS: %d\nĐòn thường: %s\nQuest đã học: %s",
				Run.status, modeText, myLevel(), Run.kills, math.floor(currentDps()),
				M1.seen and "theo config game" or "mặc định 0.5s (chưa đọc config)", learned)
			diagInfo.Text = Run.diag
			statsInfoBox.Text = Run.statsText

			local t = heldTool()
			local lines = {"Đang cầm: " .. (t and t.Name or "không có")}
			if t then
				local mv = masteryOf(t)
				lines[#lines + 1] = "Mastery: " .. tostring(mv)
				for _, d in ipairs(skillDefs(t)) do
					local ok = mv and mv >= d.req
					lines[#lines + 1] = string.format("%s cần mastery %d: %s", d.key, d.req, ok and "mở" or "khoá")
				end
				local ids = {}
				for id in pairs(Recorded) do ids[#ids + 1] = id end
				lines[#lines + 1] = "Đã học: " .. (#ids > 0 and table.concat(ids, ", ") or "chưa có (Z có sẵn)")
			end
			skillInfo.Text = table.concat(lines, "\n")
		end
	end
end)

-- ===== Gỡ =====
env.PRHubUnload = function()
	Alive = false
	State.Farm = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	for m in pairs(esp) do espClear(m) end
	pcall(function() targetHl:Destroy() end)
	applyRender(false)
	pcall(function() setLowGfx(false) end)
	pcall(function() spectate(nil) end)
	pcall(function() gui:Destroy() end)
	env.PRHubUnload = nil
end

-- áp dụng cài đặt đã nạp
if State.NoRender then applyRender(true) end
if State.LowGfx then setLowGfx(true) end
if State.HideFx then sweepSpamParts() end
if Config.FpsCap > 0 then applyFpsCap(Config.FpsCap) end

selectTab("Farm")
showWin(true)
toast("Project Remastered Hub • Winter đã sẵn sàng")
