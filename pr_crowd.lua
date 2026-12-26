--[[
  PR Crowd | Project Remastered (PlaceId 75616037906915)
  CHƯA CHẠY THỬ trong game. Nếu báo lỗi, gửi dòng lỗi lại để sửa.

  Quan sát người chơi khác trong server (và chính bạn, nhãn ME) để tự thu dữ liệu, không phải làm tay từng việc:
    - Cấp độ người chơi đang farm ở từng zone (ZONE LEVELS).
    - Mỗi loại quái: máu, ai đang đánh, cấp người đánh (min / trung vị / max), zone, vật phẩm rơi (RewardTool).
    - NPC mà người chơi đứng lại rồi đi đánh quái nào (suy luận cặp NPC quest <-> quái).
    - Hoạt ảnh (animation id) của từng vũ khí khi đang dùng skill so với đánh thường, độ dài, mastery thấp nhất thấy được lúc dùng.
    - FX DIGEST: các remote hiệu ứng (FX, ShowDamageCounter...) gom theo tham số đầu, kèm 1 mẫu tham số.
  Người chơi khác được ẩn danh thành P1, P2...; file không ghi tên tài khoản của họ.

  GIỚI HẠN (quan trọng): client KHÔNG thấy remote mà người khác gửi lên server, nên script này không lấy được tham số StartQuest
  của người khác. Nó chỉ cho biết NPC nào, quái nào, cấp nào, skill nào. Tham số StartQuest thật vẫn cần lấy từ lệnh game gửi
  khi chính bạn nhận quest (pr_dump.lua bắt phần đó). Các mục ghi "suy luận" là phỏng đoán theo khoảng cách/thời gian, không phải số liệu server.

  Chạy: loadstring(game:HttpGet("https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/pr_crowd.lua"))()
  Mặc định tự nạp luôn pr_dump.lua nếu chưa chạy (Opt.AutoLoadDump). File ra: crowd_<thời gian>_final.txt trong workspace; tự lưu bản _live mỗi 60 giây.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

if env.PRCrowdUnload then pcall(env.PRCrowdUnload) end

local Opt = {
	AutoLoadDump = true, Tick = 0.5, AnimPoll = 0.2,
	HitRange = 40, ActRecent = 2.5,            -- đòn đánh gán cho người ở gần quái trong HitRange studs, ưu tiên người vừa có hành động trong ActRecent giây
	NpcRange = 14, NpcDwell = 1.0, NpcPairWindow = 120,   -- đứng cạnh NPC >= NpcDwell giây rồi đánh quái trong NpcPairWindow giây thì ghép cặp
	AutoSaveSec = 60, MaxAnimKeys = 600, MaxDigest = 500,
}

local Alive = true
local T0, STAMP = os.clock(), os.time()
local LIVE_FILE, FINAL_FILE = "crowd_" .. STAMP .. "_live.txt", "crowd_" .. STAMP .. "_final.txt"
local conns = {}
local function bind(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end
local lastSaveInfo = "chưa lưu"

if Opt.AutoLoadDump and not env.PRDumpUnload then
	task.spawn(function()
		local ok, src = pcall(game.HttpGet, game, "https://raw.githubusercontent.com/tienadrr/script-project-remastered-/main/pr_dump.lua")
		if ok and type(src) == "string" then
			local f, e = loadstring(src, "@pr_dump")
			if f then pcall(f) else warn("[PRCrowd] pr_dump lỗi biên dịch: " .. tostring(e)) end
		end
	end)
end

-- ===== Dữ liệu =====
local Pstate, idN = {}, 0
local ZoneDB, EnemyDB, PairDB, ToolDB, Digest = {}, {}, {}, {}, {}
local Ev = {hits = 0, hitsFallback = 0, anims = 0, defaultAnims = 0, fx = 0, pairs = 0}
local NPCs = {}
local NPC_FOLDERS = {"NPCs", "NPC", "Npcs", "QuestGivers", "Quests"}

local function pstate(pl)
	local ps = Pstate[pl.UserId]
	if not ps then
		local id
		if pl == lp then
			id = "ME"
		else
			idN = idN + 1
			id = "P" .. idN
		end
		ps = {id = id, lastActT = -100, lastNpcT = -1000}
		Pstate[pl.UserId] = ps
	end
	return ps
end

local function levelOf(pl)
	local v = pl:FindFirstChild("Level")
	if v and v:IsA("ValueBase") then
		local ok, val = pcall(function() return v.Value end)
		if ok and type(val) == "number" then return val end
	end
	local a = pl:GetAttribute("Level")
	if type(a) == "number" then return a end
	return nil
end
local function charOf(pl)
	local cs = workspace:FindFirstChild("Characters")
	return (cs and cs:FindFirstChild(pl.Name)) or pl.Character
end
local function rootOf(c) return c and c:FindFirstChild("HumanoidRootPart") end
local function masteryOf(pl, tool)
	local v = tool:FindFirstChild("Mastery")
	if v and v:IsA("ValueBase") then
		local ok, val = pcall(function() return v.Value end)
		if ok and type(val) == "number" then return val end
	end
	local key = "Mastery_" .. (string.gsub(tool.Name, "[^%w]", "_"))
	local a = pl:GetAttribute(key)
	if type(a) == "number" then return a end
	return nil
end

local function histAdd(h, level)
	if level then h[level] = (h[level] or 0) + 1 end
end
local function histStats(h)
	local keys, total = {}, 0
	for k, c in pairs(h) do
		keys[#keys + 1] = k
		total = total + c
	end
	if total == 0 then return nil end
	table.sort(keys)
	local acc, med = 0, keys[1]
	for _, k in ipairs(keys) do
		acc = acc + h[k]
		if acc >= total / 2 then
			med = k
			break
		end
	end
	return total, keys[1], med, keys[#keys]
end
local function histText(h)
	local n, mn, med, mx = histStats(h)
	if not n then return "level ?" end
	return string.format("level %s..%s..%s (mẫu %d)", tostring(mn), tostring(med), tostring(mx), n)
end

local function ser(v, d)
	local t = typeof(v)
	if t == "string" then
		local s = string.gsub(string.sub(v, 1, 120), "%c", "?")
		return '"' .. s .. '"'
	end
	if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
	if t == "Instance" then return "<" .. v.ClassName .. ":" .. v.Name .. ">" end
	if t == "Vector3" then return string.format("V3(%.1f,%.1f,%.1f)", v.X, v.Y, v.Z) end
	if t == "CFrame" then
		local p = v.Position
		return string.format("CF(%.1f,%.1f,%.1f)", p.X, p.Y, p.Z)
	end
	if t == "table" then
		if d >= 3 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 12 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. ser(x, d + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. t .. ">"
end
local function pathOf(o)
	local parts, cur, n = {}, o, 0
	while cur and cur ~= game and n < 30 do
		parts[#parts + 1] = cur.Name
		cur = cur.Parent
		n = n + 1
	end
	local out = {}
	for i = #parts, 1, -1 do out[#out + 1] = parts[i] end
	return table.concat(out, ".")
end

-- ===== NPC =====
local function refreshNPCs()
	local list = {}
	local function walk(container, depth)
		for _, c in ipairs(container:GetChildren()) do
			if c:IsA("Model") or c:IsA("BasePart") then
				local pos
				if c:IsA("BasePart") then
					pos = c.Position
				else
					local ok, cf = pcall(c.GetPivot, c)
					if ok and cf then pos = cf.Position end
				end
				if pos and #list < 600 then list[#list + 1] = {name = c.Name, pos = pos} end
			elseif c:IsA("Folder") and depth < 2 then
				walk(c, depth + 1)
			end
		end
	end
	for _, fn in ipairs(NPC_FOLDERS) do
		local f = workspace:FindFirstChild(fn)
		if f then walk(f, 0) end
	end
	NPCs = list
end

-- ===== Quái và đòn đánh =====
local function enemyRec(name)
	local e = EnemyDB[name]
	if not e then
		e = {maxhp = 0, hits = 0, dmg = 0, hist = {}, players = {}, zones = {}, rewards = {}}
		EnemyDB[name] = e
	end
	return e
end

local function onHit(m, e, dmg)
	local er = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
	if not er then return end
	local now = os.clock()
	local bestAct, bdAct, bestAny, bdAny
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = rootOf(charOf(pl))
		if r then
			local d = (r.Position - er.Position).Magnitude
			if d <= Opt.HitRange then
				if not bdAny or d < bdAny then bestAny, bdAny = pl, d end
				local ps = Pstate[pl.UserId]
				if ps and now - ps.lastActT <= Opt.ActRecent and (not bdAct or d < bdAct) then bestAct, bdAct = pl, d end
			end
		end
	end
	local pl = bestAct or bestAny
	if not pl then return end
	if not bestAct then Ev.hitsFallback = Ev.hitsFallback + 1 end
	local ps = pstate(pl)
	local lv = levelOf(pl)
	Ev.hits = Ev.hits + 1
	e.hits = e.hits + 1
	e.dmg = e.dmg + dmg
	e.players[ps.id] = true
	histAdd(e.hist, lv)
	local z = pl:GetAttribute("CurrentZone")
	if type(z) == "string" then e.zones[z] = true end
	if ps.armed and now - ps.lastNpcT <= Opt.NpcPairWindow then
		local key = ps.lastNpc .. "  ->  " .. m.Name
		local pr = PairDB[key]
		if not pr then
			pr = {n = 0, hist = {}, players = {}}
			PairDB[key] = pr
		end
		pr.n = pr.n + 1
		pr.players[ps.id] = true
		histAdd(pr.hist, lv)
		Ev.pairs = Ev.pairs + 1
		ps.armed = false
	end
end

local watched = setmetatable({}, {__mode = "k"})
local function watchEnemy(m)
	if watched[m] or not m:IsA("Model") then return end
	watched[m] = true
	task.spawn(function()
		local hum = m:FindFirstChildOfClass("Humanoid") or m:WaitForChild("Humanoid", 4)
		if not hum or not Alive then return end
		local e = enemyRec(m.Name)
		if hum.MaxHealth > e.maxhp then e.maxhp = hum.MaxHealth end
		local function noteReward(v)
			if v ~= nil and tostring(v) ~= "" then
				local k = tostring(v)
				e.rewards[k] = (e.rewards[k] or 0) + 1
			end
		end
		local rt = hum:FindFirstChild("RewardTool")
		if rt and rt:IsA("ValueBase") then
			local okv, v = pcall(function() return rt.Value end)
			if okv then noteReward(v) end
			bind(rt.Changed, noteReward)
		end
		local last = hum.Health
		bind(hum.HealthChanged, function(hp)
			local d = last - hp
			last = hp
			if d > 0.5 and Alive then
				if hum.MaxHealth > e.maxhp then e.maxhp = hum.MaxHealth end
				pcall(onHit, m, e, d)
			end
		end)
	end)
end

-- ===== Hoạt ảnh và vũ khí =====
local hookedAn = setmetatable({}, {__mode = "k"})
local seenTrack = setmetatable({}, {__mode = "k"})
local animKeys = 0

local function toolRec(name)
	local td = ToolDB[name]
	if not td then
		td = {cat = "?", players = {}, maxM = nil, anims = {}}
		ToolDB[name] = td
	end
	return td
end

local function onTrack(pl, track)
	if seenTrack[track] then return end
	seenTrack[track] = true
	local ok, id = pcall(function() return track.Animation and track.Animation.AnimationId or "?" end)
	if not ok then return end
	local ps = pstate(pl)
	local c = charOf(pl)
	local tool = c and c:FindFirstChildOfClass("Tool")
	if not tool then
		Ev.defaultAnims = Ev.defaultAnims + 1
		return
	end
	local state = "basic"
	if tool:GetAttribute("UsingSkill") or tool:GetAttribute("SkillBusy") or tool:GetAttribute("HoldingSkill") then state = "skill" end
	local looped, len = false, 0
	pcall(function()
		looped = track.Looped
		len = track.Length
	end)
	if not looped then ps.lastActT = os.clock() end
	Ev.anims = Ev.anims + 1
	local td = toolRec(tool.Name)
	local cat = tool:GetAttribute("ToolCategory")
	if type(cat) == "string" then td.cat = cat end
	td.players[ps.id] = true
	local m = masteryOf(pl, tool)
	if m and (not td.maxM or m > td.maxM) then td.maxM = m end
	local key = state .. "|" .. tostring(id)
	local a = td.anims[key]
	if not a then
		if animKeys >= Opt.MaxAnimKeys then return end
		animKeys = animKeys + 1
		a = {state = state, id = tostring(id), n = 0, looped = looped, len = len}
		td.anims[key] = a
	end
	a.n = a.n + 1
	if (not a.len or a.len == 0) and len and len > 0 then a.len = len end
	if m then
		if not a.minM or m < a.minM then a.minM = m end
		if not a.maxM or m > a.maxM then a.maxM = m end
	end
end

local function ensureAnimator(pl)
	local c = charOf(pl)
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local an = h and h:FindFirstChildOfClass("Animator")
	if an and not hookedAn[an] then
		hookedAn[an] = true
		bind(an.AnimationPlayed, function(track) pcall(onTrack, pl, track) end)
	end
	return an
end

-- ===== Remote hiệu ứng: gom theo tham số đầu =====
local DIGEST = {FX = true, ShowDamageCounter = true, ShowDamage = true, ShowDamage1 = true, ShowDamageCombat = true, ShowDamageDark = true,
	SkillState = true, GeppoEffect = true, DashEffectEvent = true, ToolEvents = true}
local digestN = 0
local hookedRemote = setmetatable({}, {__mode = "k"})
local function hookDigest(r)
	if hookedRemote[r] then return end
	hookedRemote[r] = true
	local path = pathOf(r)
	bind(r.OnClientEvent, function(...)
		if not Alive then return end
		Ev.fx = Ev.fx + 1
		local first = (...)
		local key
		if type(first) == "string" then key = string.sub(first, 1, 40) else key = "<" .. typeof(first) .. ">" end
		local k = path .. " :: " .. key
		local d = Digest[k]
		if not d then
			if digestN >= Opt.MaxDigest then return end
			digestN = digestN + 1
			local pk = table.pack(...)
			local parts = {}
			for i = 1, math.min(pk.n, 8) do parts[i] = ser(pk[i], 0) end
			d = {n = 0, sample = string.sub(table.concat(parts, ", "), 1, 400)}
			Digest[k] = d
		end
		d.n = d.n + 1
	end)
end
local function hookDigestTree()
	local n = 0
	for _, d in ipairs(RS:GetDescendants()) do
		n = n + 1
		if n % 1500 == 0 then task.wait() end
		if (d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent")) and DIGEST[d.Name] then hookDigest(d) end
	end
	bind(RS.DescendantAdded, function(d)
		if (d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent")) and DIGEST[d.Name] then hookDigest(d) end
	end)
end

-- ===== Vòng quan sát =====
local function tickPlayers()
	local now = os.clock()
	for _, pl in ipairs(Players:GetPlayers()) do
		local ps = pstate(pl)
		local lv = levelOf(pl)
		ps.level = lv
		local zone = pl:GetAttribute("CurrentZone")
		if type(zone) == "string" and zone ~= "" then
			local z = ZoneDB[zone]
			if not z then
				z = {hist = {}, players = {}, n = 0}
				ZoneDB[zone] = z
			end
			z.n = z.n + 1
			z.players[ps.id] = true
			histAdd(z.hist, lv)
		end
		local c = charOf(pl)
		local r = rootOf(c)
		if c then
			for _, t in ipairs(c:GetChildren()) do
				if t:IsA("Tool") then
					local td = toolRec(t.Name)
					td.players[ps.id] = true
					local cat = t:GetAttribute("ToolCategory")
					if type(cat) == "string" then td.cat = cat end
					local m = masteryOf(pl, t)
					if m and (not td.maxM or m > td.maxM) then td.maxM = m end
				end
			end
		end
		local bp = pl:FindFirstChildOfClass("Backpack")
		if bp then
			for _, t in ipairs(bp:GetChildren()) do
				if t:IsA("Tool") then
					local td = toolRec(t.Name)
					td.players[ps.id] = true
					local cat = t:GetAttribute("ToolCategory")
					if type(cat) == "string" then td.cat = cat end
				end
			end
		end
		if r then
			local best, bd
			for _, n in ipairs(NPCs) do
				local d = (n.pos - r.Position).Magnitude
				if d <= Opt.NpcRange and (not bd or d < bd) then best, bd = n, d end
			end
			if best then
				if ps.nearNpc == best.name then
					if not ps.dwelled and now - ps.nearSince >= Opt.NpcDwell then
						ps.dwelled = true
						ps.lastNpc, ps.lastNpcT, ps.armed = best.name, now, true
					end
				else
					ps.nearNpc, ps.nearSince, ps.dwelled = best.name, now, false
				end
			else
				ps.nearNpc, ps.dwelled = nil, false
			end
		end
	end
end

-- ===== Báo cáo =====
local function buildReport()
	local o = {}
	local function add(s) o[#o + 1] = s end
	local np = 0
	for _ in pairs(Pstate) do np = np + 1 end
	add("=== PROJECT REMASTERED CROWD ===")
	add("Session start: " .. os.date("%Y-%m-%d %H:%M:%S", STAMP))
	add("Dump time:     " .. os.date("%Y-%m-%d %H:%M:%S"))
	add(string.format("Elapsed:       %.1fs", os.clock() - T0))
	add("PlaceId:       " .. tostring(game.PlaceId))
	add("JobId:         " .. tostring(game.JobId))
	add("Người quan sát: " .. np .. " (ẩn danh P1, P2...; ME = bạn)")
	add(string.format("Sự kiện: đòn=%d (không có hành động gần đây=%d) | hoạt ảnh có vũ khí=%d | hoạt ảnh mặc định=%d | FX=%d | cặp NPC-quái=%d", Ev.hits, Ev.hitsFallback, Ev.anims, Ev.defaultAnims, Ev.fx, Ev.pairs))
	add("LƯU Ý: đòn đánh được GÁN cho người ở gần quái (suy luận theo khoảng cách), không phải số liệu server. Level lấy từ Players.<tên>.Level.")

	add("")
	add("=== ZONE LEVELS (level người chơi khi đang ở zone, theo thời gian) ===")
	local zk = {}
	for z in pairs(ZoneDB) do zk[#zk + 1] = z end
	table.sort(zk)
	for _, z in ipairs(zk) do
		local d = ZoneDB[z]
		local cnt = 0
		for _ in pairs(d.players) do cnt = cnt + 1 end
		add(string.format("%s | người=%d | %s", z, cnt, histText(d.hist)))
	end

	add("")
	add("=== QUÁI (xếp theo level trung vị của người đang đánh; suy luận) ===")
	local en = {}
	for name, e in pairs(EnemyDB) do
		local _, _, med = histStats(e.hist)
		en[#en + 1] = {name = name, e = e, med = med or 1e9}
	end
	table.sort(en, function(a, b)
		if a.med ~= b.med then return a.med < b.med end
		return a.name < b.name
	end)
	for _, x in ipairs(en) do
		local e = x.e
		local pc, zs, rs = 0, {}, {}
		for _ in pairs(e.players) do pc = pc + 1 end
		for z in pairs(e.zones) do zs[#zs + 1] = z end
		table.sort(zs)
		for k, n in pairs(e.rewards) do rs[#rs + 1] = k .. "x" .. n end
		table.sort(rs)
		add(string.format("%s | maxhp=%s | đòn=%d | sát thương=%d | người=%d | %s | zones=%s | rơi=%s", x.name, tostring(e.maxhp), e.hits, math.floor(e.dmg), pc,
			histText(e.hist), table.concat(zs, "/"), table.concat(rs, ",")))
	end

	add("")
	add("=== NPC -> QUÁI (người chơi đứng cạnh NPC rồi đánh quái; SUY LUẬN, nhiều lần mới đáng tin) ===")
	local pk = {}
	for k, p in pairs(PairDB) do pk[#pk + 1] = {k = k, p = p} end
	table.sort(pk, function(a, b)
		if a.p.n ~= b.p.n then return a.p.n > b.p.n end
		return a.k < b.k
	end)
	for _, x in ipairs(pk) do
		local pc = 0
		for _ in pairs(x.p.players) do pc = pc + 1 end
		add(string.format("%s | lần=%d | người=%d | %s", x.k, x.p.n, pc, histText(x.p.hist)))
	end

	add("")
	add("=== VŨ KHÍ VÀ HOẠT ẢNH ===")
	add("(state=skill: lúc đó tool có UsingSkill/SkillBusy/HoldingSkill; minM = mastery thấp nhất thấy được khi dùng, tức cận trên của mastery cần để mở skill đó)")
	local tk = {}
	for name in pairs(ToolDB) do tk[#tk + 1] = name end
	table.sort(tk)
	for _, name in ipairs(tk) do
		local td = ToolDB[name]
		local pc = 0
		for _ in pairs(td.players) do pc = pc + 1 end
		add(string.format("%s | loại=%s | người=%d | mastery cao nhất thấy=%s", name, td.cat, pc, tostring(td.maxM)))
		local al = {}
		for _, a in pairs(td.anims) do al[#al + 1] = a end
		table.sort(al, function(a, b)
			if a.state ~= b.state then return a.state > b.state end   -- skill trước basic
			return a.n > b.n
		end)
		for _, a in ipairs(al) do
			add(string.format("    %s %s n=%d len=%.2f loop=%s minM=%s maxM=%s", a.state, a.id, a.n, a.len or 0, tostring(a.looped), tostring(a.minM), tostring(a.maxM)))
		end
	end

	add("")
	add("=== FX DIGEST (remote hiệu ứng theo tham số đầu) ===")
	local dk = {}
	for k in pairs(Digest) do dk[#dk + 1] = k end
	table.sort(dk)
	for _, k in ipairs(dk) do
		local d = Digest[k]
		add(string.format("%s | n=%d | mẫu: %s", k, d.n, d.sample))
	end
	add("=== END ===")
	return table.concat(o, "\n")
end

local function save(final)
	local ok, text = pcall(buildReport)
	if not ok then
		lastSaveInfo = "lỗi tạo báo cáo: " .. tostring(text)
		return false
	end
	local name = final and FINAL_FILE or LIVE_FILE
	if writefile then
		local okw, err = pcall(writefile, name, text)
		if okw then
			lastSaveInfo = string.format("đã lưu %s (%d KB)", name, math.floor(#text / 1024))
			return true
		end
		lastSaveInfo = "writefile lỗi: " .. tostring(err)
	end
	if final and setclipboard then
		pcall(setclipboard, text)
		lastSaveInfo = "không ghi được file, đã chép vào clipboard"
		return true
	end
	return false
end

-- ===== Bảng nhỏ =====
local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local ACCENT, BG, CARD, TEXT = Color3.fromRGB(120, 178, 218), Color3.fromRGB(32, 41, 54), Color3.fromRGB(53, 67, 87), Color3.fromRGB(229, 235, 242)
local gui = mk("ScreenGui", {Name = "PRCrowd", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, nil)
if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
local frame = mk("Frame", {Size = UDim2.fromOffset(240, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(0, 12, 0, 60), BackgroundColor3 = BG, BorderSizePixel = 0}, gui)
mk("UICorner", {CornerRadius = UDim.new(0, 10)}, frame)
mk("UIStroke", {Color = ACCENT, Thickness = 1, Transparency = 0.4}, frame)
mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, frame)
mk("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, frame)
local fScale = mk("UIScale", {Scale = 0.9}, frame)
TweenService:Create(fScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
local title = mk("TextLabel", {LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = CARD, Text = "PR Crowd (kéo để di chuyển, chạm để thu gọn)", TextColor3 = TEXT, Font = Enum.Font.GothamBold, TextSize = 12, TextWrapped = true}, frame)
mk("UICorner", {CornerRadius = UDim.new(0, 8)}, title)
local body = mk("Frame", {LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1}, frame)
mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, body)
local statusL = mk("TextLabel", {LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 92), BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 12,
	TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "..."}, body)
local grid = mk("Frame", {LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1}, body)
mk("UIGridLayout", {CellSize = UDim2.new(0.5, -3, 0, 34), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder}, grid)
local function button(text, order, fn)
	local b = mk("TextButton", {LayoutOrder = order, BackgroundColor3 = CARD, TextColor3 = TEXT, Text = text, Font = Enum.Font.GothamMedium, TextSize = 12, AutoButtonColor = true}, grid)
	mk("UICorner", {CornerRadius = UDim.new(0, 8)}, b)
	b.Activated:Connect(fn)
end

local function unload()
	Alive = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	conns = {}
	pcall(function() gui:Destroy() end)
	env.PRCrowdUnload = nil
end
env.PRCrowdUnload = unload
button("Lưu file", 1, function() task.spawn(function() save(true) end) end)
button("Gỡ", 2, function() unload() end)

do
	local dragging, moved, dragStart, startPos = false, false, nil, nil
	bind(title.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved = true, false
			dragStart, startPos = input.Position, frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					if not moved then body.Visible = not body.Visible end
				end
			end)
		end
	end)
	bind(UIS.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			if d.Magnitude > 4 then moved = true end
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
end

-- ===== Khởi động =====
task.spawn(function()
	pcall(refreshNPCs)
	local ef = workspace:FindFirstChild("Enemies") or workspace:WaitForChild("Enemies", 15)
	if ef then
		for _, m in ipairs(ef:GetChildren()) do watchEnemy(m) end
		bind(ef.ChildAdded, watchEnemy)
	end
	pcall(hookDigestTree)
end)

task.spawn(function()   -- NPC thay đổi khi stream
	while Alive do
		task.wait(5)
		pcall(refreshNPCs)
	end
end)

task.spawn(function()   -- người chơi: level, zone, vũ khí, đứng cạnh NPC
	while Alive do
		pcall(tickPlayers)
		task.wait(Opt.Tick)
	end
end)

task.spawn(function()   -- hoạt ảnh: AnimationPlayed + quét lại track đang chạy
	while Alive do
		for _, pl in ipairs(Players:GetPlayers()) do
			local an = ensureAnimator(pl)
			if an then
				local ok, tracks = pcall(function() return an:GetPlayingAnimationTracks() end)
				if ok then
					for _, tr in ipairs(tracks) do pcall(onTrack, pl, tr) end
				end
			end
		end
		task.wait(Opt.AnimPoll)
	end
end)

task.spawn(function()   -- trạng thái + tự lưu
	local lastSave = os.clock()
	while Alive do
		task.wait(1)
		local np, ne, nt = 0, 0, 0
		for _ in pairs(Pstate) do np = np + 1 end
		for _ in pairs(EnemyDB) do ne = ne + 1 end
		for _ in pairs(ToolDB) do nt = nt + 1 end
		statusL.Text = string.format("Người: %d | Quái: %d loại | Vũ khí: %d\nĐòn gán: %d | Hoạt ảnh: %d | FX: %d\nCặp NPC-quái: %d | NPC nhớ: %d\nLưu: %s", np, ne, nt, Ev.hits, Ev.anims, Ev.fx, Ev.pairs, #NPCs, lastSaveInfo)
		if os.clock() - lastSave >= Opt.AutoSaveSec then
			lastSave = os.clock()
			save(false)
		end
	end
end)

print("[PRCrowd] đã chạy. File cuối: " .. FINAL_FILE)
