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
