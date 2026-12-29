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
