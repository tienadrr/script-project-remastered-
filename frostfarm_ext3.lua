-- Frost Farm EXT3: nhịp đòn cố định 0,10s, vòng farm gom quái nhanh hơn, học NPC quest, tự thoát kẹt, tự nhặt trái, xuất dữ liệu/mã game.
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
		if Alive and R.QuestRequest and self == R.QuestRequest and not (checkcaller and checkcaller()) then
			if getnamecallmethod() == "InvokeServer" then
				local a, b = ...
				if a == "StartQuest" and type(b) == "table" and type(b.Table) == "string" then
					local me = hrp()
					if me and Q.npc[b.Table] == nil then
						Q.npc[b.Table] = me.Position
						Run.pendingToast = "Đã học vị trí NPC quest " .. b.Table
						task.defer(saveNpc)
					end
				end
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

-- ===== Xuất dữ liệu / mã nguồn game ra file để đọc và chốt số liệu thật =====
local Export = {last = "chưa xuất"}
Run.export = Export
local function putBuf(buf, s)
	buf[#buf + 1] = s
	buf.n = buf.n + #s
end
local function dumpValue(buf, v, d, seen)
	local t = typeof(v)
	if t == "table" then
		if seen[v] then putBuf(buf, "<vòng lặp>") return end
		if d > 6 then putBuf(buf, "{...}") return end
		seen[v] = true
		putBuf(buf, "{\n")
		local n = 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 400 or buf.n > 14000000 then
				putBuf(buf, string.rep("  ", d + 1) .. "...\n")
				break
			end
			putBuf(buf, string.rep("  ", d + 1) .. "[" .. tostring(k) .. "] = ")
			dumpValue(buf, x, d + 1, seen)
			putBuf(buf, "\n")
		end
		putBuf(buf, string.rep("  ", d) .. "}")
		seen[v] = nil
	elseif t == "string" then
		putBuf(buf, string.format("%q", string.sub(v, 1, 300)))
	elseif t == "Instance" then
		putBuf(buf, "<" .. v.ClassName .. " " .. v:GetFullName() .. ">")
	elseif t == "Vector3" then
		putBuf(buf, string.format("Vector3(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z))
	elseif t == "CFrame" then
		local p = v.Position
		putBuf(buf, string.format("CFrame(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z))
	else
		putBuf(buf, tostring(v))
	end
end

function Export.data()
	if not writefile then
		Export.last = "Executor không có writefile"
		return false
	end
	Export.last = "Đang thu thập dữ liệu..."
	local buf = {n = 0}
	putBuf(buf, "=== CÀY TUYẾT: DỮ LIỆU GAME ===\nPlaceId " .. tostring(game.PlaceId) .. "\nThời gian " .. os.date("%Y-%m-%d %H:%M:%S") .. "\n\n=== REMOTE ===\n")
	for _, inst in ipairs(RS:GetDescendants()) do
		if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") or inst:IsA("UnreliableRemoteEvent") then
			putBuf(buf, inst.ClassName .. " " .. inst:GetFullName() .. "\n")
		end
	end
	putBuf(buf, "\n=== NPC (vị trí) ===\n")
	local nf = workspace:FindFirstChild("NPCs", true) or NPCFolder
	if nf then
		for _, d in ipairs(nf:GetDescendants()) do
			if d:IsA("Model") then
				local r = rootOf(d)
				if r then putBuf(buf, string.format("%s | %.0f, %.0f, %.0f\n", d.Name, r.Position.X, r.Position.Y, r.Position.Z)) end
			end
		end
	end
	putBuf(buf, "\n=== QUÁI ĐÃ BIẾT (tên | cấp | boss | điểm spawn) ===\n")
	for name, k in pairs(Known) do
		local spots = {}
		for _, s in ipairs(k.spots) do spots[#spots + 1] = string.format("(%.0f,%.0f,%.0f)", s.pos.X, s.pos.Y, s.pos.Z) end
		putBuf(buf, string.format("%s | %s | %s | %s\n", name, tostring(k.level), tostring(k.boss), table.concat(spots, " ")))
	end
	putBuf(buf, "\n=== THUỘC TÍNH NGƯỜI CHƠI ===\n")
	for k, v in pairs(lp:GetAttributes()) do putBuf(buf, tostring(k) .. " = " .. tostring(v) .. "\n") end
	putBuf(buf, "\n=== MODULE (giá trị trả về khi require) ===\n")
	local n = 0
	for _, root in ipairs({RS, game:GetService("ReplicatedFirst")}) do
		for _, inst in ipairs(root:GetDescendants()) do
			if inst:IsA("ModuleScript") then
				n = n + 1
				if n % 5 == 0 then task.wait() end
				Export.last = string.format("Đang đọc module %d...", n)
				putBuf(buf, "\n--- " .. inst:GetFullName() .. " ---\n")
				local ok, val = pcall(require, inst)
				if ok then dumpValue(buf, val, 0, {}) else putBuf(buf, "<không require được>") end
				putBuf(buf, "\n")
			end
		end
	end
	local name = "CayTuyet_DuLieuGame_" .. os.time() .. ".txt"
	local ok, err = pcall(writefile, name, table.concat(buf))
	Export.last = ok and string.format("Đã ghi %s (%d KB, %d module)", name, math.floor(buf.n / 1024), n) or ("Lỗi ghi file: " .. tostring(err))
	return ok
end

function Export.code()
	if not (writefile and decompile) then
		Export.last = "Executor thiếu writefile hoặc decompile"
		return false
	end
	local list = {}
	local function add(root)
		if not root then return end
		for _, inst in ipairs(root:GetDescendants()) do
			if inst:IsA("LocalScript") or inst:IsA("ModuleScript") then list[#list + 1] = inst end
		end
	end
	add(RS)
	add(game:GetService("ReplicatedFirst"))
	add(lp:FindFirstChild("PlayerScripts"))
	add(lp:FindFirstChildOfClass("PlayerGui"))
	add(lp.Character)
	local buf = {n = 0}
	for i, inst in ipairs(list) do
		if i > 700 then break end
		Export.last = string.format("Đang giải mã %d/%d", i, #list)
		local ok, src = pcall(decompile, inst)
		putBuf(buf, "\n\n-- ===== " .. inst:GetFullName() .. " =====\n")
		putBuf(buf, ok and tostring(src) or "-- không giải mã được")
		if i % 3 == 0 then task.wait() end
	end
	local name = "CayTuyet_MaNguonGame_" .. os.time() .. ".txt"
	local ok, err = pcall(writefile, name, table.concat(buf))
	Export.last = ok and string.format("Đã ghi %s (%d KB, %d script)", name, math.floor(buf.n / 1024), math.min(#list, 700)) or ("Lỗi ghi file: " .. tostring(err))
	return ok
end
