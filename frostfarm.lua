--[[
  Frost Farm | Project Remastered (PlaceId 75616037906915)
  Dữ liệu từ pr_dump.txt, pr_dump2.txt, pr_dump3.txt. CHƯA CHẠY THỬ trong game.
  RightShift hoặc bấm vào viên thuốc có avatar để mở/thu menu. Chạy lại sẽ tự gỡ bản cũ.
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

local Config = {
	TweenSpeed = 160, FarmOffset = Vector3.new(0, 3, 4), FarArea = 350, FastHop = true,   -- CHƯA TINH CHỈNH
	SpeedMul = 1.0, DefaultM1Gap = 0.5, UseComboGap = true, KillTimeout = 25, StuckTime = 5,
	LevelMargin = 0, AroundRadius = 250, YLimit = 30000,                                    -- Galley Captain trong dump ở Y=130687
	BringRadius = 200, BringMax = 8,
	SafeLow = 0.30, SafeHigh = 0.80, SafeLift = 90, SafeMax = 45,
	SkillHold = 0.05, SkillUpdates = 11, SkillInterval = 0.045, SkillCooldown = 8,          -- theo remote spy lần 3
	TeleportMode = "instant", GlideTime = 1, StreamWait = 1, ZoneRadius = 700,
	WalkSpeed = 40, EspRange = 1500, EspMax = 40, StatChoice = "Melee", FpsCap = 0,
	Mode = "Level", TargetName = nil, BossName = nil,
}
local State = {
	Farm = false, Quest = false, SafeMode = true, Noclip = false, ESP = false, Speed = false, InfJump = false,
	AutoStat = false, Bring = false, Highlight = true, HideFx = false, LowGfx = false, NoRender = false, TpNoclip = false,
	Skill = {Z = false, X = false, C = false, V = false},
}
local Run = {kills = 0, status = "Tắt", statsText = "Chưa đọc", info = nil, tpFails = 0, lastFail = "chưa có",
	dmg = {}, brought = 0, pendingToast = nil, diag = "Bấm 'Chẩn đoán' khi farm bị kẹt"}

-- ===== Lưu / nạp =====
local SAVE_FILE = "FrostFarm.json"
local SAVE_CFG = {"TweenSpeed", "SpeedMul", "FarArea", "LevelMargin", "AroundRadius", "BringRadius", "BringMax", "WalkSpeed",
	"SafeLow", "SafeHigh", "EspRange", "FpsCap", "Mode", "TargetName", "BossName", "TeleportMode", "StatChoice"}
local SAVE_ST = {"Quest", "SafeMode", "Noclip", "ESP", "Speed", "InfJump", "AutoStat", "Bring", "Highlight", "HideFx"}
local function saveSettings()
	if not writefile then return false end
	local d = {cfg = {}, st = {}, skill = {}}
	for _, k in ipairs(SAVE_CFG) do d.cfg[k] = Config[k] end
	for _, k in ipairs(SAVE_ST) do d.st[k] = State[k] end
	for k, v in pairs(State.Skill) do d.skill[k] = v end
	return pcall(writefile, SAVE_FILE, HttpService:JSONEncode(d))
end
local function loadSettings()
	if not (isfile and readfile and isfile(SAVE_FILE)) then return false end
	local ok, d = pcall(function() return HttpService:JSONDecode(readfile(SAVE_FILE)) end)
	if not ok or type(d) ~= "table" then return false end
	for _, k in ipairs(SAVE_CFG) do
		local v = d.cfg and d.cfg[k]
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

-- ===== Helper =====
local function char() return lp.Character end
local function hrp() local c = char(); return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char(); return c and c:FindFirstChildOfClass("Humanoid") end
local function heldTool() local c = char(); return c and c:FindFirstChildOfClass("Tool") end
local function myLevel() local v = lp:FindFirstChild("Level"); return (v and tonumber(v.Value)) or 1 end

local C = {
	bg = Color3.fromRGB(9, 15, 31), side = Color3.fromRGB(13, 23, 46), card = Color3.fromRGB(21, 35, 66),
	hover = Color3.fromRGB(34, 55, 96), accent = Color3.fromRGB(120, 206, 255), red = Color3.fromRGB(226, 62, 82),
	good = Color3.fromRGB(86, 214, 140), text = Color3.fromRGB(236, 245, 255), sub = Color3.fromRGB(139, 165, 203),
	off = Color3.fromRGB(46, 64, 100), dark = Color3.fromRGB(8, 14, 30),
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
local toastToken = 0
local function toast(text)
	toastToken = toastToken + 1
	local mine = toastToken
	toastL.Text, toastL.Visible = text, true
	toastL.Position = UDim2.new(0.5, 0, 0, -40)
	TweenService:Create(toastL, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = UDim2.new(0.5, 0, 0, 12)}):Play()
	task.delay(2.4, function()
		if mine ~= toastToken then return end
		TweenService:Create(toastL, TweenInfo.new(0.2), {Position = UDim2.new(0.5, 0, 0, -40)}):Play()
		task.delay(0.22, function()
			if mine == toastToken then toastL.Visible = false end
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

-- Bộ nhớ quái từng thấy: không phụ thuộc quái đang được stream, dùng để tự qua đảo khi đủ level
local Known, Unreach, blacklist, bringBad = {}, {}, {}, {}
local function scanKnown()
	for m in pairs(mobs) do
		local r = rootOf(m)
		if r and m:FindFirstChildOfClass("Humanoid") and validPos(r.Position) then
			local p = r.Position
			local k = Known[m.Name]
			if not k then
				k = {spots = {}}
				Known[m.Name] = k
			end
			k.level, k.boss = k.level or mobLevel(m), isBoss(m)
			local near = false
			for _, s in ipairs(k.spots) do
				if (s.pos - p).Magnitude < 120 then near = true break end
			end
			if not near and #k.spots < 12 then k.spots[#k.spots + 1] = {pos = p, emptyUntil = 0} end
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
	local lv, now = myLevel() + Config.LevelMargin, os.clock()
	local best, bestLv, lowest, lowestLv
	for name, k in pairs(Known) do
		if not k.boss and k.level and (Unreach[name] or 0) < now then
			if k.level <= lv and (not bestLv or k.level > bestLv) then best, bestLv = name, k.level end
			if not lowestLv or k.level < lowestLv then lowest, lowestLv = name, k.level end
		end
	end
	return best or lowest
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

local lastTp = 0
local function teleportTo(target)
	local gap = os.clock() - lastTp
	if gap < 0.15 then task.wait(0.15 - gap) end
	lastTp = os.clock()
	local me = hrp()
	if not me then return false end
	if (target - me.Position).Magnitude > 1200 then
		-- chỉ đợi map stream khi đi xa, đi gần thì không cần
		local done = false
		task.spawn(function()
			pcall(function() lp:RequestStreamAroundAsync(target) end)
			done = true
		end)
		local t0 = os.clock()
		while not done and os.clock() - t0 < Config.StreamWait do task.wait() end
		me = hrp()
		if not me then return false end
	end
	local dest = CFrame.new(target) * me.CFrame.Rotation
	if Config.TeleportMode == "glide" then
		State.TpNoclip = true
		local tw = TweenService:Create(me, TweenInfo.new(Config.GlideTime, Enum.EasingStyle.Linear), {CFrame = dest})
		tw:Play()
		tw.Completed:Wait()
		State.TpNoclip = false
	else
		local cam = workspace.CurrentCamera
		local delta = dest.Position - me.Position
		pcall(function()
			me.Anchored = true
			me.AssemblyLinearVelocity = Vector3.zero
			me.CFrame = dest
			if cam then cam.CFrame = cam.CFrame + delta end   -- dời camera cùng frame để khỏi giật
			task.wait(0.05)
		end)
		me.Anchored = false
		me.AssemblyLinearVelocity = Vector3.zero
	end
	task.wait(0.12)
	me = hrp()
	return me ~= nil and (me.Position - target).Magnitude <= 80
end

local function reach(pos)
	if teleportTo(pos) then Run.tpFails = 0 return true end
	local prev = Config.TeleportMode
	Config.TeleportMode = "glide"
	local ok = teleportTo(pos)
	Config.TeleportMode = prev
	if ok then Run.tpFails = 0 return true end
	Run.tpFails = Run.tpFails + 1
	local me = hrp()
	Run.lastFail = string.format("TP thất bại, cách đích %d studs | zone=%s | khoá=%s", me and math.floor((me.Position - pos).Magnitude) or -1,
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

-- ===== Gom quái: chỉ động vào quái mà client đang giữ quyền vật lý, tránh "quái ảo" =====
local targetHl = mk("Highlight", {FillColor = C.accent, OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.75, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop})
local function setTargetHighlight(m)
	targetHl.Adornee = (m and State.Highlight) and m or nil
	targetHl.Parent = (m and State.Highlight) and m or nil
end
if sethiddenproperty then
	pcall(sethiddenproperty, lp, "SimulationRadius", 1e9)
	pcall(sethiddenproperty, lp, "MaxSimulationRadius", 1e9)
end
local function bringMobs(target, name)
	if not isnetworkowner then return end
	local tr = rootOf(target)
	if not tr then return end
	local pt, n, now = tr.Position, 0, os.clock()
	for m in pairs(mobs) do
		if m ~= target and m.Name == name and (bringBad[m] or 0) < now and alive(m) then
			local r = rootOf(m)
			if (r.Position - pt).Magnitude <= Config.BringRadius then
				local owned = false
				pcall(function() owned = isnetworkowner(r) end)
				if owned then
					r.AssemblyLinearVelocity = Vector3.zero
					r.CFrame = CFrame.new(pt + Vector3.new(math.random(-3, 3), 0, math.random(-3, 3)))
					n = n + 1
					if n >= Config.BringMax then break end
				else
					bringBad[m] = now + 10   -- server giữ quyền: không động vào
				end
			end
		end
	end
	Run.brought = n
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

local function sendQuest()
	if not (State.Quest and Learned and R.QuestRequest) then return end
	task.spawn(function()
		local ok = pcall(function() return R.QuestRequest:InvokeServer("StartQuest", Learned) end)
		Run.pendingToast = ok and "Đã gửi lại quest" or "Gửi quest lỗi"
	end)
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
	local m = nearestMob(function(x) return x.Name == name end)
	if m then return m, name end
	return nil, name, "Không thấy " .. name
end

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
	if name ~= currentType then
		currentType = name
		sendQuest()
	end

	local er, eh = rootOf(mob), mob:FindFirstChildOfClass("Humanoid")
	local function place() return CFrame.lookAt((er.CFrame * CFrame.new(Config.FarmOffset)).Position, er.Position) end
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
	elseif dist > 12 then
		if Config.FastHop then
			me.CFrame = place()   -- nhảy thẳng tới quái kế tiếp, không tween
		else
			local tw = TweenService:Create(me, TweenInfo.new(dist / Config.TweenSpeed, Enum.EasingStyle.Linear), {CFrame = place()})
			tw:Play()
			local t1 = os.clock()
			while Alive and State.Farm and tw.PlaybackState == Enum.PlaybackState.Playing and os.clock() - t1 < 15 do task.wait() end
			tw:Cancel()
		end
	end

	setTargetHighlight(mob)
	local t0, lastBring, lastHp, lastHit = os.clock(), 0, eh and eh.Health or 0, os.clock()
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
			if eh.Health < lastHp then
				addDamage(lastHp - eh.Health)
				lastHit = os.clock()
			end
			lastHp = eh.Health
		end
		-- máu quái không giảm quá StuckTime giây: coi là quái ảo / không đánh tới, bỏ qua
		if os.clock() - lastHit > Config.StuckTime then
			blacklist[mob] = os.clock() + 30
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
	if not alive(mob) then
		Run.kills = Run.kills + 1
	elseif State.Farm and os.clock() - t0 >= Config.KillTimeout then
		blacklist[mob] = os.clock() + 30
	end
end

task.spawn(function()
	while Alive do
		task.wait()
		if State.Farm then
			local ok, err = pcall(farmStep)
			if not ok then
				setStatus("Lỗi: " .. tostring(err))
				task.wait(1)
			end
		else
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
bind(lp.Idled, function()
	VirtualUser:CaptureController()
	VirtualUser:ClickButton2(Vector2.new())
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
end
bind(workspace.ChildAdded, function(c)
	if State.HideFx and (c.Name == "SlashHit" or c.Name == "DamageCounterHolder") then
		task.defer(function() pcall(function() c:Destroy() end) end)
	end
end)
local function applyRender(on) pcall(function() RunService:Set3dRenderingEnabled(not on) end) end
local function applyFpsCap(v) if setfpscap then pcall(setfpscap, (v and v > 0) and v or 60) end end

-- ===== Người chơi =====
local function spectate(pl)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local h = pl and pl.Character and pl.Character:FindFirstChildOfClass("Humanoid") or (not pl and hum())
	if h then
		cam.CameraSubject = h
		if pl then toast("Đang xem " .. pl.DisplayName) end
	else
		toast("Chưa tải nhân vật người này")
	end
end
local function tpToPlayer(pl)
	local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
	if not r then toast("Chưa tải nhân vật người này (có thể quá xa)") return end
	toast(reach(r.Position + Vector3.new(3, 3, 3)) and ("Đã tới " .. pl.DisplayName) or "Dịch chuyển thất bại")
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
	return table.concat({
		string.format("Cấp %d | chế độ %s | chọn: %s (Lv %s)", myLevel(), Config.Mode, tostring(name), tostring(k and k.level)),
		string.format("Quái loại này: %d đang tải, %d còn sống, %d điểm spawn nhớ", loaded, aliveN, k and #k.spots or 0),
		"Đang bỏ qua: " .. (#un > 0 and table.concat(un, ", ") or "không"),
		string.format("TP thất bại liên tiếp: %d | lần cuối: %s", Run.tpFails, Run.lastFail),
		string.format("Zone=%s Lock=%s CanSet=%s Sea=%s", tostring(lp:GetAttribute("CurrentZone")), tostring(lp:GetAttribute("ZoneLocked")), tostring(lp:GetAttribute("CanSetZone")), tostring(lp:GetAttribute("SeaLoading"))),
		string.format("Streaming=%s | Unloaded=%s | isnetworkowner=%s", tostring(workspace.StreamingEnabled), tostring(unl and #unl:GetChildren() or "không có"), tostring(isnetworkowner ~= nil)),
		string.format("Config đòn: %s | gap1=%s", M1.seen and "đã đọc" or "chưa đọc, dùng 0.5s", tostring(M1.gaps and M1.gaps[1])),
	}, "\n")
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
			if moved then target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y) end
		end
	end)
end

-- Avatar thật của người chơi (ảnh đầu), dùng cho viên thuốc và thanh tiêu đề
local avatars = {}
task.spawn(function()
	local ok, img = pcall(function() return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100) end)
	if ok and img then
		for _, a in ipairs(avatars) do a.Image = img end
	end
end)

local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
local W, H = math.floor(math.min(560, vp.X - 24)), math.floor(math.min(350, vp.Y - 24))
local win = mk("Frame", {BackgroundColor3 = C.bg, Size = UDim2.fromOffset(W, H), Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2), ClipsDescendants = true}, gui)
round(win, 14)
mk("UIStroke", {Color = Color3.fromRGB(70, 110, 170), Thickness = 1.2}, win)
mk("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(14, 26, 54), Color3.fromRGB(7, 11, 24)), Rotation = 90}, win)
local winScale = mk("UIScale", {Scale = 1}, win)

-- Tuyết rơi (tween chạy bên engine, tạm dừng khi menu ẩn)
local snow = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true}, win)
local snowTweens = {}
for _ = 1, 18 do
	local s, x = math.random(3, 5), math.random(0, W)
	local f = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.25 + math.random() * 0.4, Size = UDim2.fromOffset(s, s), Position = UDim2.fromOffset(x, -8), BorderSizePixel = 0}, snow)
	round(f, s)
	local t = TweenService:Create(f, TweenInfo.new(5 + math.random() * 6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false, math.random() * 4), {Position = UDim2.fromOffset(x + math.random(-30, 30), H + 8)})
	snowTweens[#snowTweens + 1] = t
	t:Play()
end

local winToken = 0
local function showWin(v)
	winToken = winToken + 1
	local mine = winToken
	for _, t in ipairs(snowTweens) do
		if v then t:Play() else t:Pause() end
	end
	if v then
		win.Visible = true
		winScale.Scale = 0.88
		TweenService:Create(winScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
	else
		TweenService:Create(winScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.88}):Play()
		task.delay(0.15, function()
			if mine == winToken then win.Visible = false end
		end)
	end
end
local function toggleWin() showWin(not win.Visible) end

-- Thanh tiêu đề: avatar, tên script, sọc kẹo giáng sinh
local titleBar = mk("Frame", {BackgroundColor3 = C.side, BackgroundTransparency = 0.1, Size = UDim2.new(1, 0, 0, 42), BorderSizePixel = 0}, win)
local tAvatar = mk("ImageLabel", {BackgroundColor3 = C.card, Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(10, 6), Image = ""}, titleBar)
round(tAvatar, 15)
avatars[#avatars + 1] = tAvatar
mk("UIStroke", {Color = C.red, Thickness = 2}, tAvatar)
mk("TextLabel", {BackgroundTransparency = 1, Text = "Frost Farm", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(48, 4), Size = UDim2.new(1, -100, 0, 20)}, titleBar)
mk("TextLabel", {BackgroundTransparency = 1, Text = "Giáng sinh an lành  |  " .. lp.DisplayName, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(48, 23), Size = UDim2.new(1, -100, 0, 14)}, titleBar)
local stripe = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, 3), Position = UDim2.new(0, 0, 1, -3), BorderSizePixel = 0}, titleBar)
local kp = {}
for i = 0, 8 do
	local col = (i % 2 == 0) and C.red or Color3.new(1, 1, 1)
	kp[#kp + 1] = ColorSequenceKeypoint.new(i / 9, col)
	kp[#kp + 1] = ColorSequenceKeypoint.new(math.min((i + 1) / 9 - 0.001, 1), col)
end
kp[#kp] = ColorSequenceKeypoint.new(1, kp[#kp].Value)
mk("UIGradient", {Color = ColorSequence.new(kp)}, stripe)
local closeBtn = mk("TextButton", {Text = "–", Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = C.text, BackgroundColor3 = C.card, AutoButtonColor = false, Size = UDim2.fromOffset(28, 24), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0)}, titleBar)
round(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function() showWin(false) end)
draggable(titleBar, win)

-- Viên thuốc mở/thu menu: avatar + mũ ông già Noel + trạng thái farm
local pill = mk("Frame", {BackgroundColor3 = C.bg, Size = UDim2.fromOffset(184, 50), Position = UDim2.new(0, 14, 0.5, -25), ZIndex = 40}, gui)
round(pill, 25)
local pillStroke = mk("UIStroke", {Color = C.accent, Thickness = 2}, pill)
local pillScale = mk("UIScale", {Scale = 1}, pill)
local pAvatar = mk("ImageLabel", {BackgroundColor3 = C.card, Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(4, 4), ZIndex = 41, Image = ""}, pill)
round(pAvatar, 21)
avatars[#avatars + 1] = pAvatar
local hat = mk("Frame", {BackgroundColor3 = C.red, Size = UDim2.fromOffset(28, 17), Position = UDim2.fromOffset(6, -5), Rotation = -14, ZIndex = 43, BorderSizePixel = 0}, pill)
round(hat, 9)
local band = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(36, 7), Position = UDim2.fromOffset(3, 7), Rotation = -14, ZIndex = 44, BorderSizePixel = 0}, pill)
round(band, 4)
local pom = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(9, 9), Position = UDim2.fromOffset(0, -8), ZIndex = 44, BorderSizePixel = 0}, pill)
round(pom, 5)
local pillTop = mk("TextLabel", {BackgroundTransparency = 1, Text = "Frost Farm", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(54, 7), Size = UDim2.fromOffset(122, 15), ZIndex = 41}, pill)
local pillSub = mk("TextLabel", {BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(54, 23), Size = UDim2.fromOffset(122, 14), ZIndex = 41}, pill)
local hpTrack = mk("Frame", {BackgroundColor3 = C.off, Position = UDim2.fromOffset(54, 40), Size = UDim2.fromOffset(120, 4), ZIndex = 41, BorderSizePixel = 0}, pill)
round(hpTrack, 2)
local hpFill = mk("Frame", {BackgroundColor3 = C.good, Size = UDim2.fromScale(1, 1), ZIndex = 42, BorderSizePixel = 0}, hpTrack)
round(hpFill, 2)
draggable(pill, pill, toggleWin)
pill.MouseEnter:Connect(function() TweenService:Create(pillScale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1.06}):Play() end)
pill.MouseLeave:Connect(function() TweenService:Create(pillScale, TweenInfo.new(0.15), {Scale = 1}):Play() end)
bind(UIS.InputBegan, function(i, gp)
	if not gp and i.KeyCode == Enum.KeyCode.RightShift then toggleWin() end
end)

local side = mk("Frame", {BackgroundColor3 = C.side, BackgroundTransparency = 0.25, Position = UDim2.fromOffset(0, 42), Size = UDim2.new(0, 106, 1, -42), BorderSizePixel = 0}, win)
mk("UIListLayout", {Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder}, side)
mk("UIPadding", {PaddingTop = UDim.new(0, 10)}, side)
local content = mk("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(114, 48), Size = UDim2.new(1, -122, 1, -56)}, win)

local tabs, tabOrder = {}, 0
local rebuildTeleport
local function selectTab(name)
	for n, t in pairs(tabs) do
		local on, f = n == name, t.page.frame
		TweenService:Create(t.btn, TweenInfo.new(0.15), {BackgroundColor3 = on and C.accent or C.side, TextColor3 = on and C.dark or C.sub}):Play()
		if on and not f.Visible then
			f.Position = UDim2.fromOffset(14, 0)
			f.Visible = true
			TweenService:Create(f, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.fromOffset(0, 0)}):Play()
		elseif not on then
			f.Visible = false
		end
	end
	if name == "Tele" and rebuildTeleport then rebuildTeleport() end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.accent, Visible = false}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingBottom = UDim.new(0, 8), PaddingRight = UDim.new(0, 6)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local btn = mk("TextButton", {Text = name, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.sub, BackgroundColor3 = C.side, AutoButtonColor = false, Size = UDim2.new(1, -16, 0, 34), LayoutOrder = tabOrder}, side)
	round(btn, 9)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	tabs[name] = {page = p, btn = btn}
	return p
end

local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = C.card, BackgroundTransparency = 0.1, Size = UDim2.new(1, 0, 0, h), LayoutOrder = p:next()}, p.frame)
	return round(f)
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or Enum.Font.GothamMedium, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w}, parent)
end
local function section(p, text)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = p:next()}, p.frame)
end
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = C.card, BackgroundTransparency = 0.1, Size = UDim2.new(1, 0, 0, h), LayoutOrder = p:next(), Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = ""}, p.frame)
	round(l)
	mk("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingRight = UDim.new(0, 10)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 46 or 36)
	label(row, text, 13, C.text, 12, hint and 5 or 0, UDim2.new(1, -70, 0, hint and 20 or 36))
	if hint then label(row, hint, 11, C.sub, 12, 25, UDim2.new(1, -70, 0, 16), Enum.Font.Gotham) end
	local sw = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(40, 22), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0)}, row)
	round(sw, 11)
	local knob = round(mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3)}, sw), 8)
	local function refresh(anim)
		local on = get()
		local pos, col = on and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3), on and C.accent or C.off
		if anim then
			TweenService:Create(knob, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = pos}):Play()
			TweenService:Create(sw, TweenInfo.new(0.14), {BackgroundColor3 = col}):Play()
		else
			knob.Position, sw.BackgroundColor3 = pos, col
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
	b.MouseEnter:Connect(function() TweenService:Create(b, TweenInfo.new(0.1), {BackgroundColor3 = C.hover}):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(b, TweenInfo.new(0.15), {BackgroundColor3 = C.card}):Play() end)
	b.MouseButton1Click:Connect(function()
		pulse(b, C.card)
		fn(b)
	end)
	return b
end

local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = card(p, 50)
	label(row, text, 13, C.text, 12, 6, UDim2.new(0.7, 0, 0, 18))
	local val = label(row, "", 12, C.accent, 0, 6, UDim2.new(0.3, -12, 0, 18), Enum.Font.GothamBold, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.7, 0, 0, 6)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 0, 34)}, row), 3)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1)}, track), 3)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, -9)}, track)
	local function render()
		local v = get()
		fill.Size = UDim2.fromScale(math.clamp((v - min) / (max - min), 0, 1), 1)
		val.Text = string.format(fmt, v)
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
		end
	end)
	render()
end

-- Danh sách chọn: chỉ tạo mục khi mở, đóng thì huỷ
local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = round(mk("Frame", {BackgroundColor3 = C.card, BackgroundTransparency = 0.1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next(), ClipsDescendants = true}, p.frame))
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 1}, holder)
	label(head, text, 13, C.text, 12, 0, UDim2.new(0.45, 0, 1, 0))
	local cur = label(head, "", 12, C.accent, 0, 0, UDim2.new(0.55, -30, 1, 0), Enum.Font.Gotham, Enum.TextXAlignment.Right)
	cur.Position = UDim2.new(0.45, 0, 0, 0)
	local arrow = mk("TextLabel", {BackgroundTransparency = 1, Text = "v", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.sub, Position = UDim2.new(1, -26, 0, 0), Size = UDim2.fromOffset(20, 36)}, head)
	local list = mk("ScrollingFrame", {Visible = false, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 2, BackgroundColor3 = C.side, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3}, holder)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, list)
	local function updateCur() cur.Text = tostring(getCurrent() or "-") end
	local function close()
		list.Visible, arrow.Text = false, "v"
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
	end
	head.MouseButton1Click:Connect(function()
		if list.Visible then close() return end
		list.Visible, arrow.Text = true, "^"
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
end

local function makeList(p)
	local holder = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next()}, p.frame)
	mk("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local order, api = 0, {}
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

-- ===== Tab Farm =====
local pFarm = newPage("Farm")
local farmInfo = infoBox(pFarm, 98)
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
toggle(pFarm, "Gom quái", function() return State.Bring end, function(v)
	State.Bring = v
	if v and not isnetworkowner then toast("Executor thiếu isnetworkowner: gom quái sẽ không chạy") end
end, "Chỉ gom quái mà client giữ quyền vật lý")
toggle(pFarm, "Nhảy thẳng tới quái (nhanh)", function() return Config.FastHop end, function(v) Config.FastHop = v end, "Tắt thì di chuyển bằng tween")
toggle(pFarm, "Né khi máu thấp", function() return State.SafeMode end, function(v) State.SafeMode = v end)
toggle(pFarm, "Auto Quest", function() return State.Quest end, function(v) State.Quest = v end, "Nhận quest bằng tay 1 lần để script học")
slider(pFarm, "Tốc độ đánh (nhân thời gian chờ)", 0.30, 1.50, 0.05, function() return Config.SpeedMul end, function(v) Config.SpeedMul = v end, "x%.2f")
slider(pFarm, "Bán kính chế độ Quanh đây", 50, 800, 10, function() return Config.AroundRadius end, function(v) Config.AroundRadius = v end)
slider(pFarm, "Cho phép đánh cao hơn level", 0, 60, 1, function() return Config.LevelMargin end, function(v) Config.LevelMargin = v end)
section(pFarm, "Chẩn đoán khi kẹt không qua đảo")
local diagInfo = infoBox(pFarm, 128)
button(pFarm, "Chẩn đoán và copy", function()
	Run.diag = diagText()
	if setclipboard then pcall(setclipboard, Run.diag) end
end)

-- ===== Tab Skill =====
local pSkill = newPage("Skill")
local skillInfo = infoBox(pSkill, 100)
toggle(pSkill, "Dùng skill Z khi farm", function() return State.Skill.Z end, function(v) State.Skill.Z = v end, "Chuỗi lấy từ remote spy")
toggle(pSkill, "Dùng skill X", function() return State.Skill.X end, function(v) State.Skill.X = v end, "Đủ mastery rồi dùng tay 1 lần để học")
toggle(pSkill, "Dùng skill C", function() return State.Skill.C end, function(v) State.Skill.C = v end, "Dùng tay 1 lần để học")
toggle(pSkill, "Dùng skill V", function() return State.Skill.V end, function(v) State.Skill.V = v end, "Dùng tay 1 lần để học")
button(pSkill, "Xoá skill đã học", function()
	Recorded = {}
	toast("Đã xoá skill học được")
end)

-- ===== Tab Tele (đảo, NPC, người chơi) =====
local pTp = newPage("Tele")
button(pTp, "Làm mới danh sách", function() rebuildTeleport() end)
button(pTp, "Kiểu: tức thì (bấm để đổi sang lướt 1 giây)", function(b)
	Config.TeleportMode = (Config.TeleportMode == "instant") and "glide" or "instant"
	b.Text = Config.TeleportMode == "instant" and "Kiểu: tức thì (bấm để đổi sang lướt 1 giây)" or "Kiểu: lướt 1 giây (bấm để đổi sang tức thì)"
end)
button(pTp, "Dừng xem camera người chơi", function() spectate(nil) end)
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
function rebuildTeleport()
	tpList.clear()
	local function go(getDest)
		task.spawn(function()
			local d = getDest()
			if not d then toast("Không xác định được điểm đến") return end
			toast(reach(d) and "Đã dịch chuyển" or "Thất bại hoặc server kéo lại")
		end)
	end
	tpList.head("Vùng quái (điểm spawn đã thấy, xếp theo level)")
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
	local others = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= lp then others[#others + 1] = pl end
	end
	table.sort(others, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
	tpList.head(#others > 0 and "Người chơi: bấm để tới (giữ nút Xem để xem camera ở dưới)" or "Không có người chơi khác trong server")
	for _, pl in ipairs(others) do
		local lv = pl:FindFirstChild("Level")
		tpList.item(string.format("Tới %s (@%s)  Lv %s", pl.DisplayName, pl.Name, tostring(lv and lv.Value or "?")), function() task.spawn(tpToPlayer, pl) end)
	end
	for _, pl in ipairs(others) do
		tpList.item("Xem camera: " .. pl.DisplayName, function() spectate(pl) end)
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

-- ===== Tab Khác (stats, hiệu năng, tiện ích) =====
local pMisc = newPage("Khác")
local statsInfoBox = infoBox(pMisc, 56)
dropdown(pMisc, "Cộng điểm vào", function()
	local arr = {}
	for _, n in ipairs({"Melee", "Defense", "Sword", "Gun", "Blox Fruit"}) do arr[#arr + 1] = {label = n, value = n} end
	return arr
end, function() return Config.StatChoice end, function(v) Config.StatChoice = v end)
toggle(pMisc, "Auto cộng điểm", function() return State.AutoStat end, function(v) State.AutoStat = v end, "RequestAddStat(tên, 1) như spy ghi lại")
toggle(pMisc, "ESP quái", function() return State.ESP end, function(v) State.ESP = v end)
toggle(pMisc, "Noclip", function() return State.Noclip end, function(v) State.Noclip = v end)
toggle(pMisc, "Tăng tốc chạy", function() return State.Speed end, function(v) State.Speed = v end)
slider(pMisc, "Tốc độ chạy", 16, 120, 1, function() return Config.WalkSpeed end, function(v) Config.WalkSpeed = v end)
toggle(pMisc, "Nhảy vô hạn", function() return State.InfJump end, function(v) State.InfJump = v end)
section(pMisc, "Hiệu năng")
local perfT = {}
perfT[1] = toggle(pMisc, "Tắt render 3D", function() return State.NoRender end, function(v)
	State.NoRender = v
	applyRender(v)
end, "Nhẹ nhất khi treo máy, menu vẫn hiện")
perfT[2] = toggle(pMisc, "Giảm đồ họa", function() return State.LowGfx end, function(v)
	State.LowGfx = v
	setLowGfx(v)
end, "Tắt hạt, bóng, hậu kỳ")
perfT[3] = toggle(pMisc, "Xoá hiệu ứng đòn / số sát thương", function() return State.HideFx end, function(v)
	State.HideFx = v
	if v then sweepSpam() end
end)
slider(pMisc, "Giới hạn FPS (0 = đặt về 60)", 0, 120, 5, function() return Config.FpsCap end, function(v)
	Config.FpsCap = v
	applyFpsCap(v)
end)
button(pMisc, "Chế độ AFK siêu nhẹ (bật cả ba + 20 FPS)", function()
	State.NoRender, State.LowGfx, State.HideFx, Config.FpsCap = true, true, true, 20
	applyRender(true)
	setLowGfx(true)
	sweepSpam()
	applyFpsCap(20)
	for _, t in ipairs(perfT) do t.refresh(true) end
end)
section(pMisc, "Tiện ích")
button(pMisc, "Lưu cài đặt", function() toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không có writefile") end)
button(pMisc, "Nạp cài đặt", function() toast(loadSettings() and "Đã nạp, chạy lại script để thấy công tắc" or "Chưa có file") end)
button(pMisc, "Vào lại server", function() pcall(function() TeleportService:Teleport(game.PlaceId, lp) end) end)
button(pMisc, "Gỡ script", function()
	if env.FrostFarmUnload then env.FrostFarmUnload() end
end)

-- ===== Cập nhật nhãn (0.3 giây, chỉ phần đang hiển thị) =====
local fabOn = false
task.spawn(function()
	while Alive do
		task.wait(0.3)
		if Run.pendingToast then
			toast(Run.pendingToast)
			Run.pendingToast = nil
		end
		if State.Farm ~= fabOn then
			fabOn = State.Farm
			TweenService:Create(pillStroke, TweenInfo.new(0.3), {Color = fabOn and C.good or C.accent}):Play()
		end
		local h = hum()
		pillTop.Text = (State.Farm and "● " or "○ ") .. Run.status
		pillSub.Text = string.format("Lv %d  |  Giết %d  |  %d DPS", myLevel(), Run.kills, math.floor(currentDps()))
		local ratio = (h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0
		TweenService:Create(hpFill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = ratio < Config.SafeLow and C.red or C.good}):Play()
		if win.Visible then
			local modeText = ({Level = "Auto theo level", Around = "Quanh đây (" .. Config.AroundRadius .. " studs)", Manual = "Quái: " .. tostring(Config.TargetName), Boss = "Boss: " .. tostring(Config.BossName)})[Config.Mode]
			local learned = "chưa (nhận quest bằng tay 1 lần)"
			if type(Learned) == "table" then learned = tostring(Learned.Table) .. " #" .. tostring(Learned.Number) end
			farmInfo.Text = string.format("Trạng thái: %s\nChế độ: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐòn thường: %s%s\nQuest đã học: %s", Run.status, modeText, myLevel(), Run.kills,
				math.floor(currentDps()), math.floor(fpsAvg), M1.seen and "theo config game" or "mặc định 0.5s", State.Bring and ("  |  Gom: " .. Run.brought) or "", learned)
			diagInfo.Text = Run.diag
			statsInfoBox.Text = Run.statsText
			local t = heldTool()
			local lines = {"Đang cầm: " .. (t and t.Name or "không có")}
			if t then
				local mv = masteryOf(t)
				lines[#lines + 1] = "Mastery: " .. tostring(mv)
				for _, d in ipairs(skillDefs(t)) do
					lines[#lines + 1] = string.format("%s cần mastery %d: %s", d.key, d.req, (mv and mv >= d.req) and "mở" or "khoá")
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
env.FrostFarmUnload = function()
	Alive = false
	State.Farm = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	for m in pairs(esp) do espClear(m) end
	pcall(function() targetHl:Destroy() end)
	applyRender(false)
	pcall(setLowGfx, false)
	pcall(spectate, nil)
	pcall(function() gui:Destroy() end)
	env.FrostFarmUnload = nil
end

if State.NoRender then applyRender(true) end
if State.LowGfx then setLowGfx(true) end
if State.HideFx then sweepSpam() end
if Config.FpsCap > 0 then applyFpsCap(Config.FpsCap) end
selectTab("Farm")
showWin(true)
toast("Frost Farm đã sẵn sàng, Giáng sinh vui vẻ!")
