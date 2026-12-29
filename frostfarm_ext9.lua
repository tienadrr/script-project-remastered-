;(function() local ok, e = pcall(function()
-- Frost Farm EXT9: nhận quest từ xa, đánh xa nhiều mục tiêu (phát lại đòn đã học), khiên v3 (thống kê remote, danh sách chặn, chặn Destroy người chơi).
-- CHƯA BIÊN DỊCH, CHƯA CHẠY THỬ trong game (sandbox không có Luau). Chạy sau ext8, trước UI. File này tự chứa, không sửa file khác.
-- Dữ liệu THẬT dùng ở đây (đều có sẵn trong core/ext5 từ dump của bạn):
--   QuestRequest:InvokeServer("StartQuest", {Number = số thứ tự, Table = tên bảng}) trả "Accepted" / "LevelTooLow"; QuestEvent Start/Update/Complete.
--   Remote RegisterAttack và RegisterHit (tên có trong dump); THAM SỐ của chúng được HỌC từ lần bạn đánh tay (Run.learn của ext5), không bịa.
-- Dữ liệu CHƯA CÓ (script không đoán, mà đo trong game):
--   server có kiểm tra khoảng cách khi nhận quest hay không  -> thử gửi từ xa, bị từ chối thì tự đi bộ tới NPC như cũ.
--   server có kiểm tra tầm khi nhận RegisterHit hay không    -> tầm đánh xa được dò từng bậc 10 studs theo việc máu quái có thật sự giảm.
--   tham số vị trí trong RegisterHit (nếu có)                -> đổi theo vị trí quái mới bằng phép tịnh tiến; đây là phỏng đoán, kết quả hiện ở ô trạng thái.
-- GIỚI HẠN: client không chặn được Kick do SERVER gọi và không né được kiểm tra phía server. Không có "bypass" bịa ở đây;
-- thay vào đó có thống kê remote mà script game gọi (để tìm đúng remote chống gian lận bằng dữ liệu thật) và danh sách chặn do bạn tự đặt (mặc định rỗng).

-- ===== Cấu hình =====
if State.RemoteQuest == nil then State.RemoteQuest = true end
if State.Aura == nil then State.Aura = true end
if State.AuraOnlyType == nil then State.AuraOnlyType = true end
if State.Census == nil then State.Census = true end
if State.GuardV3 == nil then State.GuardV3 = true end
Config.AuraRange = tonumber(Config.AuraRange) or 60
Config.AuraRate = tonumber(Config.AuraRate) or 5
Config.AuraMax = tonumber(Config.AuraMax) or 4
if type(Config.BlockRemotes) ~= "string" then Config.BlockRemotes = "" end
local ST9 = {"RemoteQuest", "Aura", "AuraOnlyType", "Census", "GuardV3"}
local CFG9 = {"AuraRange", "AuraRate", "AuraMax"}
for _, k in ipairs(ST9) do SAVE_ST[#SAVE_ST + 1] = k end
for _, k in ipairs(CFG9) do SAVE_CFG[#SAVE_CFG + 1] = k end
SAVE_CFG[#SAVE_CFG + 1] = "BlockRemotes"
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.st) == "table" then
			for _, k in ipairs(ST9) do
				if type(saved.st[k]) == "boolean" then State[k] = saved.st[k] end
			end
		end
		if type(saved.cfg) == "table" then
			for _, k in ipairs(CFG9) do
				if type(saved.cfg[k]) == "number" then Config[k] = saved.cfg[k] end
			end
			if type(saved.cfg.BlockRemotes) == "string" then Config.BlockRemotes = saved.cfg.BlockRemotes end
		end
	end
end
local function clamp9()
	Config.AuraRange = math.clamp(tonumber(Config.AuraRange) or 60, 10, 150)
	Config.AuraRate = math.clamp(tonumber(Config.AuraRate) or 5, 1, 15)
	Config.AuraMax = math.clamp(math.floor(tonumber(Config.AuraMax) or 4), 1, 8)
end
clamp9()

local LOG9 = "CayTuyet_baove.log"
local function log9(msg)
	local line = os.date("%H:%M:%S") .. "  " .. msg
	local g = Run.guard
	if g then
		g.last = msg
		g.log = g.log or {}
		g.log[#g.log + 1] = line
		if #g.log > 80 then table.remove(g.log, 1) end
	end
	if appendfile then pcall(appendfile, LOG9, line .. "\n") end
end

-- ===== 1. Nhận quest từ xa =====
-- Bọc Q.ensure của core: thử gửi StartQuest ngay tại chỗ. Server trả "Accepted" thì chờ QuestEvent xác nhận như core.
-- Trả gì khác (nil, lỗi, chuỗi lạ) => nhớ 120 giây rằng quest này phải nhận gần NPC và giao lại cho Q.ensure gốc (đi bộ tới NPC).
local RQ = {sent = 0, accepted = 0, refused = 0, walkUntil = {}, last = "chưa gửi lần nào"}
Run.rquest = RQ
local baseEnsure = Q.ensure
Q.ensure = function(name)
	if not (State.RemoteQuest and State.Quest and R.QuestRequest and name) then return baseEnsure(name) end
	Q.lastName = name
	local now = os.clock()
	if Q.busy or now < Q.nextTry then return end
	if Q.active or Q.loaded == 0 then return baseEnsure(name) end
	local entry = Q.pick(name)
	if not entry then return baseEnsure(name) end
	local tag = entry.key .. "#" .. entry.num
	if (RQ.walkUntil[tag] or 0) > now then return baseEnsure(name) end

	Q.busy, Q.nextTry = true, now + 5
	task.spawn(function()
		local fallback = false
		local flowOk, flowErr = pcall(function()
			local before = Q.lastEventAt
			RQ.sent = RQ.sent + 1
			local callOk, res = pcall(function()
				return R.QuestRequest:InvokeServer("StartQuest", {Number = entry.num, Table = entry.key})
			end)
			if not callOk then
				RQ.refused = RQ.refused + 1
				RQ.walkUntil[tag] = os.clock() + 120
				RQ.last = "gọi từ xa lỗi (" .. tostring(res) .. "), đi bộ tới NPC cho " .. tag
				fallback = true
			elseif res == "Accepted" then
				local confirmed = false
				local deadline = os.clock() + 5
				while Alive and os.clock() < deadline do
					if Q.lastEventAt > before and Q.active and Q.active.mob == name then
						confirmed = true
						break
					end
					task.wait(0.1)
				end
				if confirmed then
					RQ.accepted = RQ.accepted + 1
					RQ.last = "đã nhận từ xa: " .. tag
					Q.last = string.format("đã xác nhận (từ xa): %s %s/%s", name, tostring(Q.active.progress or 0), tostring(Q.active.need or "?"))
					Q.nextTry = os.clock() + 3
				else
					RQ.last = "server trả Accepted nhưng chưa có QuestEvent cho " .. tag
					Q.last = "server trả Accepted nhưng chưa có QuestEvent cho " .. tag .. "; chưa xác nhận nhiệm vụ"
					Q.nextTry = os.clock() + 8
				end
			elseif res == "LevelTooLow" then
				RQ.last = "cấp chưa đủ cho " .. tag
				Q.last = "cấp chưa đủ cho " .. tag
				Q.nextTry = os.clock() + 30
			else
				RQ.refused = RQ.refused + 1
				RQ.walkUntil[tag] = os.clock() + 120
				RQ.last = "server trả " .. tostring(res) .. " khi nhận từ xa " .. tag .. "; đi bộ tới NPC 2 phút"
				fallback = true
			end
		end)
		Q.busy = false
		if not flowOk then
			RQ.last = "lỗi luồng nhận từ xa: " .. tostring(flowErr)
			RQ.walkUntil[tag] = os.clock() + 120
			fallback = true
		end
		if fallback and Alive then
			Q.nextTry = 0
			pcall(baseEnsure, name)
		end
	end)
end

-- ===== 2. Đánh xa nhiều mục tiêu (phát lại đòn đã học) =====
-- Cần Run.learn.atk và Run.learn.hit (mục "Học đòn đánh"). Mỗi lượt: với từng quái trong tầm, phát RegisterAttack rồi RegisterHit.
-- Tầm được dò theo bậc BAND studs: chỉ mở rộng bậc kế tiếp khi >= 50% lượt bắn vào bậc đó làm máu quái giảm thật (ước lượng,
-- vì máu quái cũng giảm do đòn thường của chính bạn). Bậc tốt mà tụt dưới 20% thì lùi một bậc và khoá không dò lại 90 giây.
local BAND = 10
local Aura = {volleys = 0, fired = 0, settled = 0, landed = 0, good = 1, capUntil = 0, calGap = 1, limit = 0, targets = 0,
	errors = 0, ready = false, bands = {}, winS = 0, winL = 0, goodWin = 0, note = "chưa chạy"}
Run.aura = Aura
local pending, pendingBy = {}, setmetatable({}, {__mode = "k"})
local function bandOf(i)
	local b = Aura.bands[i]
	if not b then
		b = {s = 0, l = 0}
		Aura.bands[i] = b
	end
	return b
end

local function isMobInst(v)
	if not (v:IsA("BasePart") or v:IsA("Model")) then return false end
	if v:IsDescendantOf(EnemiesFolder) then return true end
	return v.Parent == nil   -- quái cũ đã bị huỷ khi học đòn: phần của nó không còn ở đâu cả
end
local oldPosCache = setmetatable({}, {__mode = "k"})
local function oldPosOf(rec)
	local c = oldPosCache[rec]
	if c ~= nil then return c or nil end
	local pos = false
	for i = 1, (rec.args.n or 0) do
		local v = rec.args[i]
		if typeof(v) == "Instance" then
			local okP, isMob = pcall(isMobInst, v)
			if okP and isMob then
				local okQ, p = pcall(function()
					if v:IsA("BasePart") then return v.Position end
					return v:GetPivot().Position
				end)
				if okQ and typeof(p) == "Vector3" then
					pos = p
					break
				end
			end
		end
	end
	oldPosCache[rec] = pos
	return pos or nil
end
local function adapt(v, mob, oldPos, newPos, depth)
	local t = typeof(v)
	if t == "Instance" then
		local okP, isMob = pcall(isMobInst, v)
		if okP and isMob then
			if v:IsA("Model") then return mob end
			return mob:FindFirstChild(v.Name, true) or rootOf(mob)
		end
		return v
	elseif t == "Vector3" then
		if oldPos and (v - oldPos).Magnitude <= 40 then return newPos + (v - oldPos) end
		return v
	elseif t == "CFrame" then
		if oldPos and (v.Position - oldPos).Magnitude <= 40 then return v + (newPos - oldPos) end
		return v
	elseif t == "table" and depth < 4 then
		local out = {}
		for k, x in pairs(v) do out[k] = adapt(x, mob, oldPos, newPos, depth + 1) end
		return out
	end
	return v
end
local function fireRec(rec, mob, newPos)
	local n = rec.args.n or 0
	local oldPos = oldPosOf(rec)
	local args = {}
	for i = 1, n do args[i] = adapt(rec.args[i], mob, oldPos, newPos, 0) end
	local remote = rec.remote
	if remote:IsA("RemoteFunction") then
		task.spawn(function() pcall(function() remote:InvokeServer(table.unpack(args, 1, n)) end) end)
		return true
	end
	return (pcall(function() remote:FireServer(table.unpack(args, 1, n)) end))
end

local function calibrate(now)
	local maxBand = math.max(1, math.ceil(Config.AuraRange / BAND))
	if Aura.good > maxBand then Aura.good = maxBand end
	local g = bandOf(Aura.good)
	if Aura.good > 1 and g.s >= 12 and g.l / g.s < 0.2 then
		g.s, g.l = 0, 0
		Aura.good = Aura.good - 1
		Aura.capUntil = now + 90
		Aura.note = string.format("bậc %d studs bị từ chối, lùi về %d studs", (Aura.good + 1) * BAND, Aura.good * BAND)
	end
	local p = Aura.good + 1
	if p <= maxBand and now >= Aura.capUntil then
		local b = bandOf(p)
		if b.s >= 10 then
			if b.l / b.s >= 0.5 then
				Aura.good = p
				Aura.note = string.format("tầm %d studs vẫn trúng (%d/%d)", p * BAND, b.l, b.s)
			else
				Aura.capUntil = now + 90
				Aura.note = string.format("tầm %d studs không trúng (%d/%d), giữ %d studs", p * BAND, b.l, b.s, Aura.good * BAND)
				b.s, b.l = 0, 0
			end
		end
	end
	for _, b in pairs(Aura.bands) do
		if b.s >= 40 then b.s, b.l = b.s / 2, b.l / 2 end
	end
	if Aura.winS >= 30 then
		local rate = Aura.winL / Aura.winS
		if rate < 0.25 then
			Aura.calGap = math.min(4, Aura.calGap * 1.3)
			Aura.goodWin = 0
			Aura.note = string.format("đòn xa ít trúng (%d%%), giãn nhịp x%.2f", math.floor(rate * 100), Aura.calGap)
			if Run.guardEvent then pcall(Run.guardEvent, "reject", "Đánh xa bị từ chối (trúng " .. math.floor(rate * 100) .. "%)") end
		elseif rate >= 0.8 then
			Aura.goodWin = Aura.goodWin + 1
			if Aura.goodWin >= 2 and Aura.calGap > 1 then
				Aura.calGap = math.max(1, Aura.calGap * 0.9)
				Aura.goodWin = 0
			end
		end
		Aura.winS, Aura.winL = 0, 0
	end
end
local function settle(now)
	local keep, changed = {}, false
	for _, p in ipairs(pending) do
		if now - p.t >= 0.3 then
			changed = true
			pendingBy[p.m] = nil
			local m, landed = p.m, false
			if not (m and m.Parent) then
				landed = true
			else
				local h = m:FindFirstChildOfClass("Humanoid")
				if h then landed = h.Health <= 0 or h.Health < p.hp - 0.01 end
			end
			local b = bandOf(p.band)
			b.s = b.s + 1
			Aura.settled, Aura.winS = Aura.settled + 1, Aura.winS + 1
			if landed then
				b.l = b.l + 1
				Aura.landed, Aura.winL = Aura.landed + 1, Aura.winL + 1
			end
		else
			keep[#keep + 1] = p
		end
	end
	if changed then
		table.clear(pending)
		for i, p in ipairs(keep) do pending[i] = p end
		calibrate(now)
	end
end

local function volley(now)
	local learn = Run.learn
	local atk, hit = learn and learn.atk, learn and learn.hit
	if not (atk and hit and atk.remote and hit.remote and atk.remote.Parent and hit.remote.Parent) then
		Aura.ready = false
		Aura.note = "Cần học đòn: bật 'Học đòn đánh', tự đánh trúng 1 con quái rồi tắt"
		return
	end
	Aura.ready = true
	local me, h = hrp(), hum()
	if not me or not h or h.Health <= 0 then return end
	local tool = heldTool()
	if not tool or tool:GetAttribute("SkillBusy") or tool:GetAttribute("UsingSkill") then return end
	local want = nil
	if State.AuraOnlyType then
		want = currentType
		if not want then
			Aura.note = "chưa có loại quái đang cày"
			return
		end
	end
	local limit = math.min(Config.AuraRange, (Aura.good + ((now >= Aura.capUntil) and 1 or 0)) * BAND)
	Aura.limit = limit
	local list = {}
	for m in pairs(mobs) do
		if (blacklist[m] or 0) < now and alive(m) and (not want or m.Name == want) then
			local r = rootOf(m)
			if r then
				local pos = r.Position
				local d = (pos - me.Position).Magnitude
				if d <= limit and validPos(pos) then list[#list + 1] = {m = m, d = d, p = pos} end
			end
		end
	end
	if #list == 0 then
		Aura.targets = 0
		return
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	local n = math.min(#list, Config.AuraMax)
	local sent = 0
	for i = 1, n do
		local t = list[i]
		if alive(t.m) then
			local okA = fireRec(atk, t.m, t.p)
			local okH = okA and fireRec(hit, t.m, t.p)
			if okA and okH then
				sent = sent + 1
				Aura.fired = Aura.fired + 1
				if not pendingBy[t.m] and #pending < 64 then
					local eh = t.m:FindFirstChildOfClass("Humanoid")
					if eh then
						pendingBy[t.m] = true
						pending[#pending + 1] = {m = t.m, hp = eh.Health, band = math.max(1, math.ceil(t.d / BAND)), t = now}
					end
				end
			else
				Aura.errors = Aura.errors + 1
			end
		end
		if i % 4 == 0 then task.wait() end
	end
	Aura.volleys = Aura.volleys + 1
	Aura.targets = sent
end

local function auraPace()
	local s = Run.stealth
	if State.Stealth and s then
		local heat = s.heat or 0
		if heat >= 30 then return 1 + ((heat - 30) / 70) * 1.8 end
	end
	return 1
end
task.spawn(function()
	local nextAt = 0
	while Alive do
		task.wait()
		clamp9()
		local now = os.clock()
		if State.Aura and State.Farm then
			if #pending > 0 then pcall(settle, now) end
			if now >= nextAt then
				local rest = State.Humanize and Run.human and now < (Run.human.restUntil or 0)
				if not rest then
					local okV, err = pcall(volley, now)
					if not okV then
						Aura.errors = Aura.errors + 1
						Aura.note = "lỗi lượt đánh xa: " .. tostring(err)
					end
				end
				local gap = (1 / Config.AuraRate) * Aura.calGap * auraPace()
				gap = gap * (1 + (math.random() * 2 - 1) * (tonumber(Config.Jitter) or 0.1))
				nextAt = now + math.max(0.05, gap)
			end
		elseif #pending > 0 then
			table.clear(pending)
			table.clear(pendingBy)
		end
	end
end)
function Aura.text()
	local rate = Aura.settled > 0 and math.floor(Aura.landed / Aura.settled * 100 + 0.5) or 0
	local state = (State.Aura and State.Farm) and (Aura.ready and "đang chạy" or "chờ học đòn") or "tắt"
	return string.format("Đánh xa: %s  |  Lượt %d, đã bắn %d, trúng ước tính %d%%\nTầm đã kiểm chứng %d studs (đang bắn tới %d, tối đa %d)  |  Mục tiêu lượt trước: %d\n%s",
		state, Aura.volleys, Aura.fired, rate, Aura.good * BAND, math.floor(Aura.limit), math.floor(Config.AuraRange), Aura.targets, Aura.note)
end

-- ===== 3. Khiên v3 =====
-- (a) Chặn Destroy/Remove/ClearAllChildren do script game gọi lên chính LocalPlayer.
-- (b) Thống kê remote mà script game gọi (FireServer/InvokeServer, không tính lệnh của script này) để tìm remote chống gian lận bằng dữ liệu thật.
-- (c) Danh sách chặn do BẠN đặt (mặc định rỗng): remote nằm trong danh sách mà script game gọi sẽ bị bỏ. Remote của chính script này không bị chặn.
-- LƯU Ý: chặn một remote mà server chờ nhận định kỳ có thể khiến server kick; chỉ thêm tên sau khi bạn đã xem thống kê và hiểu remote đó.
local G3 = {census = {}, censusN = 0, blocked = 0, destroyBlocked = 0, blockNames = {}, scripts = {}, scanNote = "chưa quét", note = "sẵn sàng"}
Run.guard3 = G3
local PROTECTED = {QuestRequest = true, QuestEvent = true, SkillState = true, CommF_ = true, RequestAddStat = true,
	RegisterAttack = true, RegisterHit = true, RemoteEvent = true, Remote = true}
local blockSet = {}
local function parseBlock(str)
	blockSet = {}
	local names, skipped = {}, {}
	for nm in string.gmatch(str or "", "[^,;%s]+") do
		if PROTECTED[nm] then
			skipped[#skipped + 1] = nm
		elseif not blockSet[nm] then
			blockSet[nm] = true
			names[#names + 1] = nm
		end
	end
	G3.blockNames = names
	if #skipped > 0 then G3.note = "bỏ qua remote cần cho farm: " .. table.concat(skipped, ", ") end
	return names
end
parseBlock(Config.BlockRemotes)

local function short9(v, d)
	local t = typeof(v)
	if t == "string" then return '"' .. string.sub(v, 1, 24) .. '"' end
	if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
	if t == "Instance" then return "<" .. v.ClassName .. " " .. v.Name .. ">" end
	if t == "Vector3" or t == "CFrame" then return "<" .. t .. ">" end
	if t == "table" then
		if d >= 2 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 5 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. short9(x, d + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. t .. ">"
end
local function newCensus(nm, method, pk)
	if G3.censusN >= 120 or G3.census[nm] then return end
	local parts = {}
	for i = 1, math.min(pk.n, 6) do parts[i] = short9(pk[i], 0) end
	G3.census[nm] = {n = 1, method = method, sample = table.concat(parts, ", "), first = os.clock(), last = os.clock()}
	G3.censusN = G3.censusN + 1
end
function G3.top(k)
	local list = {}
	for nm, c in pairs(G3.census) do list[#list + 1] = {name = nm, c = c} end
	table.sort(list, function(a, b) return a.c.n > b.c.n end)
	local out = {}
	for i = 1, math.min(k or 8, #list) do out[i] = list[i] end
	return out
end
function G3.text()
	local lines = {string.format("Chặn: %d remote, %d Destroy người chơi  |  Đang theo dõi %d tên remote", G3.blocked, G3.destroyBlocked, G3.censusN)}
	local top = G3.top(6)
	for _, it in ipairs(top) do
		local age = math.max(1, os.clock() - it.c.first)
		lines[#lines + 1] = string.format("%s x%d (%.1f/giây) %s", it.name, it.c.n, it.c.n / age, it.c.method)
	end
	if #top == 0 then lines[#lines + 1] = State.Census and "chưa thấy script game gọi remote nào" or "thống kê đang tắt" end
	if #G3.blockNames > 0 then lines[#lines + 1] = "Đang chặn: " .. table.concat(G3.blockNames, ", ") end
	lines[#lines + 1] = G3.note
	return table.concat(lines, "\n")
end
function G3.scriptsText()
	if #G3.scripts == 0 then return G3.scanNote end
	return G3.scanNote .. "\n" .. table.concat(G3.scripts, "\n")
end

if hookmetamethod and getnamecallmethod then
	local old9
	old9 = hookmetamethod(game, "__namecall", function(self, ...)
		if Alive then
			local method = getnamecallmethod()
			if method == "FireServer" or method == "InvokeServer" then
				if typeof(self) == "Instance" and not (checkcaller and checkcaller()) then
					local nm = self.Name
					if State.GuardV3 and blockSet[nm] then
						G3.blocked = G3.blocked + 1
						return nil
					end
					if State.Census then
						local c = G3.census[nm]
						if c then
							c.n = c.n + 1
							c.last = os.clock()
						else
							local pk = table.pack(...)
							task.defer(function() pcall(newCensus, nm, method, pk) end)
						end
					end
				end
			elseif method == "Destroy" or method == "Remove" or method == "ClearAllChildren" then
				if State.GuardV3 and self == lp and not (checkcaller and checkcaller()) then
					G3.destroyBlocked = G3.destroyBlocked + 1
					task.defer(function()
						log9("Chặn " .. method .. " lên LocalPlayer từ script game")
						if Run.guardEvent then pcall(Run.guardEvent, "kick", method .. " lên LocalPlayer") end
					end)
					return nil
				end
			end
		end
		return old9(self, ...)
	end)
else
	G3.note = "Executor thiếu hookmetamethod: không có thống kê remote và khiên v3"
end

-- Quét một lần tên script nghi vấn (chỉ liệt kê, KHÔNG tắt hay sửa gì).
local SUSP9 = {"kick", "cheat", "exploit", "detect", "anticheat", "violation", "hack", "checker"}
task.spawn(function()
	task.wait(3)
	local roots = {lp:FindFirstChild("PlayerScripts"), lp:FindFirstChildOfClass("PlayerGui"), game:GetService("ReplicatedFirst"), RS}
	local n, found = 0, {}
	for _, root in ipairs(roots) do
		local okD, desc = pcall(function() return root:GetDescendants() end)
		if okD then
			for _, d in ipairs(desc) do
				n = n + 1
				if n % 400 == 0 then task.wait() end
				if not Alive then return end
				if d:IsA("LuaSourceContainer") then
					local low = string.lower(d.Name)
					for _, w in ipairs(SUSP9) do
						if string.find(low, w, 1, true) then
							if #found < 12 then
								local okN, full = pcall(function() return d:GetFullName() end)
								found[#found + 1] = (okN and full or d.Name) .. " [" .. d.ClassName .. "]"
							end
							break
						end
					end
				end
			end
		end
	end
	G3.scripts = found
	G3.scanNote = string.format("Quét %d đối tượng: %d script có tên nghi vấn (chỉ liệt kê)", n, #found)
	log9(G3.scanNote)
end)

env.FrostFarmBlock = function(list)
	if not Alive then return {} end
	Config.BlockRemotes = tostring(list or "")
	local names = parseBlock(Config.BlockRemotes)
	pcall(saveSettings)
	return names
end
env.FrostFarmCensus = function(k)
	if not Alive then return end
	for _, it in ipairs(G3.top(tonumber(k) or 20)) do
		print(string.format("[FrostFarm census] %s x%d %s (%s)", it.name, it.c.n, it.c.method, it.c.sample))
	end
end

log9("EXT9 sẵn sàng: nhận quest từ xa + đánh xa nhiều mục tiêu + khiên v3")

end) if not ok then warn("[Cày Tuyết] frostfarm_ext9.lua lỗi chạy: " .. tostring(e)) end end)()
