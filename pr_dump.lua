--[[
  PR Dump | Project Remastered (PlaceId 75616037906915)
  CHƯA CHẠY THỬ trong game (chưa có môi trường để biên dịch/chạy ở bước viết). Nếu báo lỗi, gửi dòng lỗi lại để sửa.

  Mục đích: ghi lại ĐÚNG những gì game làm khi bạn thao tác bằng tay, để script farm không phải đoán:
    1. Mọi lệnh gửi lên server (FireServer / InvokeServer) kèm tham số đầy đủ (table lồng nhau, Instance, Vector3, CFrame...),
       giá trị server trả về (InvokeServer), script nào gọi, NPC nào đang đứng gần, cấp, zone, vị trí lúc gọi.
    2. Mọi sự kiện server gửi xuống (OnClientEvent), trừ các remote hiệu ứng spam (chỉ đếm).
    3. Bảng "COMMAND CATALOG": nhóm theo remote + lệnh đầu (CommF_ "RequestStats", CommF__ "ProQuestProgress"...).
    4. QUEST TRACE / TRAVEL TRACE: toàn bộ lệnh liên quan quest / dịch chuyển theo thứ tự thời gian.
    5. NPC (tên, vị trí, ProximityPrompt, attribute), quái (máu, level, điểm spawn, zone), zone (toạ độ thật), skill (SkillSetup),
       ModuleScript dữ liệu, GUI (nút nhận quest / né...), danh sách remote.

  Cách dùng:
    - Chạy script, đợi bảng PR Dump hiện ra (tự quét thế giới sau khi dữ liệu người chơi sẵn sàng).
    - Gõ tên hành động vào ô, bấm "Đánh dấu" TRƯỚC khi làm (ví dụ: "nhan quest Bandit"), rồi làm đúng hành động đó bằng tay.
    - Làm lần lượt: nhận quest ở nhiều NPC khác nhau, huỷ quest, đánh thường, dùng từng skill của từng vũ khí, cộng stat,
      đổi đảo / zone, dùng tele pad, mua đồ, mở hộp thoại NPC.
    - Bấm "Lưu file" -> file dump_<thời gian>_final.txt trong thư mục workspace của executor. Tự lưu bản _live mỗi 60 giây.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local PPS = game:GetService("ProximityPromptService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

if env.PRDumpUnload then pcall(env.PRDumpUnload) end
if game.PlaceId ~= 75616037906915 then
	warn("[PRDump] PlaceId khác 75616037906915: vẫn chạy, nhưng dữ liệu có thể thuộc game khác")
end

-- ===== Tuỳ chọn =====
local Opt = {
	SerDepth = 6, SerMaxItems = 60, SerMaxStr = 300,
	SampleCap = 25, SpamSampleCap = 3, QuestCap = 800, TravelCap = 400, PromptCap = 300,
	MaxLog = 30000, TailLines = 6000,
	LogOwnCalls = false,     -- true: ghi cả lệnh do executor tự gửi (mặc định bỏ qua, chỉ ghi lệnh do game gửi)
	CaptureReturns = true,   -- ghi giá trị trả về của InvokeServer
	RequireModules = true,   -- require các ModuleScript dữ liệu (tên chứa quest/npc/skill/...) để đọc bảng dữ liệu
	MaxModules = 80,
	AutoSave = true, AutoSaveSec = 60,
}

-- Remote hiệu ứng spam: chỉ đếm, giữ vài mẫu
local SPAM = {}
for _, n in ipairs({"delayedrequestfunction", "serverdatasss", "fx", "showdamagecounter", "timesyncevent", "showdamage", "showdamage1",
	"showdamagecombat", "showdamagedark", "damagecounter", "bodymover", "syncanimations", "effectsmovement", "dasheffectevent",
	"dashspiralevent", "jumpeffectevent", "geppoeffect", "hidegeppoeffect", "sound", "tweenevent", "toolevents", "explosionevent",
	"bangexplosionfx", "playlevelfx", "transformationfx", "createice", "icewalkvisual", "icewalkstate"}) do
	SPAM[n] = true
end
local QUEST_PAT = {"quest", "dialog", "npc", "accept", "abandon", "claim", "reward", "mission", "story", "bounty"}
local TRAVEL_PAT = {"teleport", "zone", "island", "travel", "portal", "homepoint", "boat", "warp", "spawn"}
local REMOTE_CLASS = {RemoteEvent = true, RemoteFunction = true, UnreliableRemoteEvent = true}

-- ===== Trạng thái chung =====
local Alive = true
local T0 = os.clock()
local STAMP = os.time()
local LIVE_FILE = "dump_" .. STAMP .. "_live.txt"
local FINAL_FILE = "dump_" .. STAMP .. "_final.txt"
local conns = {}
local function bind(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end
local function now() return os.clock() - T0 end
local Sections = {}
local Sig, PathCmdCount = {}, {}
local QuestTrace, TravelTrace, Prompts = {}, {}, {}
local Log = {}
local NPCDB, NPCList = {}, {}
local EnemyDB, EnemyOrder = {}, {}
local ZoneDB = {}
local meName = lp.Name
local hookStatus = "chưa cài"
local lastSaveInfo = "chưa lưu"
local scanInfo = "chưa quét"

-- ===== Chuỗi hoá giá trị =====
local function num(n)
	if n ~= n then return "nan" end
	if n == math.huge then return "inf" end
	if n == -math.huge then return "-inf" end
	if n == math.floor(n) and math.abs(n) < 1e15 then return string.format("%d", n) end
	local s = string.format("%.5f", n)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	return s
end

local function rawPath(inst)
	local parts, cur, n = {}, inst, 0
	while cur and cur ~= game and n < 60 do
		parts[#parts + 1] = cur.Name
		cur = cur.Parent
		n = n + 1
	end
	local out = {}
	for i = #parts, 1, -1 do out[#out + 1] = parts[i] end
	local s = table.concat(out, ".")
	if cur ~= game then s = "<nil>." .. s end
	return s
end

local function norm(s)   -- thay tên người chơi bằng <ME> để file không phụ thuộc tài khoản
	local out, pos = {}, 1
	while true do
		local i, j = string.find(s, meName, pos, true)
		if not i then break end
		out[#out + 1] = string.sub(s, pos, i - 1)
		out[#out + 1] = "<ME>"
		pos = j + 1
	end
	out[#out + 1] = string.sub(s, pos)
	return table.concat(out)
end

local function ser(v, depth, seen)
	local t = typeof(v)
	if t == "nil" then return "nil" end
	if t == "boolean" then return tostring(v) end
	if t == "number" then return num(v) end
	if t == "string" then
		local s, extra = v, ""
		if #s > Opt.SerMaxStr then
			extra = "...(+" .. (#s - Opt.SerMaxStr) .. ")"
			s = string.sub(s, 1, Opt.SerMaxStr)
		end
		s = string.gsub(s, "%c", "?")
		return '"' .. s .. '"' .. extra
	end
	if t == "Instance" then return "Instance<" .. v.ClassName .. ">(" .. norm(rawPath(v)) .. ")" end
	if t == "Vector3" then return "V3(" .. num(v.X) .. "," .. num(v.Y) .. "," .. num(v.Z) .. ")" end
	if t == "Vector2" then return "V2(" .. num(v.X) .. "," .. num(v.Y) .. ")" end
	if t == "CFrame" then
		local p, l = v.Position, v.LookVector
		return "CF(" .. num(p.X) .. "," .. num(p.Y) .. "," .. num(p.Z) .. "; look=" .. num(l.X) .. "," .. num(l.Y) .. "," .. num(l.Z) .. ")"
	end
	if t == "Color3" then return "C3(" .. num(v.R) .. "," .. num(v.G) .. "," .. num(v.B) .. ")" end
	if t == "UDim2" then return "UD2(" .. num(v.X.Scale) .. "," .. num(v.X.Offset) .. "," .. num(v.Y.Scale) .. "," .. num(v.Y.Offset) .. ")" end
	if t == "UDim" then return "UD(" .. num(v.Scale) .. "," .. num(v.Offset) .. ")" end
	if t == "EnumItem" then return tostring(v) end
	if t == "function" then return "<function>" end
	if t == "thread" then return "<thread>" end
	if t == "table" then
		if seen[v] then return "<cycle>" end
		if depth >= Opt.SerDepth then return "{...}" end
		seen[v] = true
		local parts, n = {}, 0
		local len = #v
		for i = 1, len do
			n = n + 1
			if n > Opt.SerMaxItems then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = ser(v[i], depth + 1, seen)
		end
		if n <= Opt.SerMaxItems then
			local keys = {}
			for k in pairs(v) do
				if not (type(k) == "number" and k >= 1 and k <= len and k == math.floor(k)) then keys[#keys + 1] = k end
			end
			table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
			for _, k in ipairs(keys) do
				n = n + 1
				if n > Opt.SerMaxItems then
					parts[#parts + 1] = "..."
					break
				end
				local ks
				if type(k) == "string" and string.match(k, "^[%a_][%w_]*$") then ks = k else ks = "[" .. ser(k, depth + 1, seen) .. "]" end
				parts[#parts + 1] = ks .. "=" .. ser(v[k], depth + 1, seen)
			end
		end
		seen[v] = nil
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	local ok, s = pcall(tostring, v)
	return t .. "(" .. (ok and s or "?") .. ")"
end

local function S(v)
	local ok, r = pcall(ser, v, 0, {})
	return ok and r or ("<lỗi chuỗi hoá: " .. tostring(r) .. ">")
end
local function serArgs(pk)
	local parts = {}
	for i = 1, pk.n do parts[i] = S(pk[i]) end
	return table.concat(parts, ", ")
end
local function serBig(v)   -- cho bảng dữ liệu lớn (SkillSetup, module): nới giới hạn tạm thời
	local d, i, s = Opt.SerDepth, Opt.SerMaxItems, Opt.SerMaxStr
	Opt.SerDepth, Opt.SerMaxItems, Opt.SerMaxStr = 8, 250, 400
	local r = S(v)
	Opt.SerDepth, Opt.SerMaxItems, Opt.SerMaxStr = d, i, s
	return r
end

local function lastSeg(path) return string.lower(string.match(path, "[^%.]+$") or path) end
local function matchAny(s, list)
	for _, p in ipairs(list) do
		if string.find(s, p, 1, true) then return true end
	end
	return false
end
local function fmtPos(p)
	if not p then return "?" end
	return string.format("(%d,%d,%d)", math.floor(p.X + 0.5), math.floor(p.Y + 0.5), math.floor(p.Z + 0.5))
end
local function pivotPos(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then
		local ok, cf = pcall(inst.GetPivot, inst)
		if ok and cf then return cf.Position end
	end
	return nil
end
local function addSpot(list, pos, minDist, cap)
	if not pos or #list >= cap then return end
	for _, p in ipairs(list) do
		if (p - pos).Magnitude < minDist then return end
	end
	list[#list + 1] = pos
end

-- ===== Nhật ký =====
local function log(tag, text)
	Log[#Log + 1] = string.format("[%8.2f][%s] %s", now(), tag, text)
	if #Log > Opt.MaxLog then
		local keep = {}
		for i = #Log - math.floor(Opt.MaxLog * 0.8) + 1, #Log do keep[#keep + 1] = Log[i] end
		Log = keep
	end
end

-- ===== Thông tin ngữ cảnh =====
local function zoneNow() return tostring(lp:GetAttribute("CurrentZone")) end
local function ctxString()
	local ok, s = pcall(function()
		local c = lp.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		local lv = lp:FindFirstChild("Level")
		local tool = c and c:FindFirstChildOfClass("Tool")
		local p = r and r.Position
		local lvs = "?"
		if lv then
			local okv, val = pcall(function() return lv.Value end)
			if okv then lvs = tostring(val) end
		end
		local ctx = string.format("lv=%s zone=%s pos=%s tool=%s", lvs, zoneNow(), fmtPos(p), tool and tool.Name or "-")
		if p then
			local best, bd = nil, 1e9
			for _, n in ipairs(NPCList) do
				if n.pos then
					local d = (n.pos - p).Magnitude
					if d < bd then best, bd = n, d end
				end
			end
			if best and bd <= 120 then ctx = ctx .. string.format(" npc=%s@%dm", best.name, math.floor(bd)) end
		end
		return ctx
	end)
	return ok and s or "ctx?"
end

-- ===== Danh mục lệnh =====
local function sigKey(dir, path, method, pk)
	local cmd
	local first = pk[1]
	if type(first) == "string" and #first <= 40 then
		local ck = dir .. path
		local pc = PathCmdCount[ck]
		if not pc then
			pc = {n = 0, set = {}}
			PathCmdCount[ck] = pc
		end
		if pc.set[first] then
			cmd = first
		elseif pc.n < 60 then
			pc.n = pc.n + 1
			pc.set[first] = true
			cmd = first
		end
	end
	return dir .. " " .. path .. " " .. method .. (cmd and (" :: " .. cmd) or ""), cmd
end

local function record(dir, path, method, pk, extra)
	local key, cmd = sigKey(dir, path, method, pk)
	local s = Sig[key]
	local t = now()
	if not s then
		s = {dir = dir, path = path, method = method, cmd = cmd, count = 0, firstT = t, samples = {}, seen = {}, spam = SPAM[lastSeg(path)] == true}
		Sig[key] = s
	end
	s.count = s.count + 1
	s.lastT = t
	if not s.spam and s.count > 60 and (t - s.firstT) < 20 then s.spam = true end
	local cap = s.spam and Opt.SpamSampleCap or Opt.SampleCap
	local wantSample = #s.samples < cap
	local isQ, isT = false, false
	if not s.spam then
		local low = string.lower(path .. " " .. (cmd or ""))
		isQ = matchAny(low, QUEST_PAT)
		isT = (not isQ) and matchAny(low, TRAVEL_PAT)
	end
	local wantTrace = (isQ and #QuestTrace < Opt.QuestCap) or (isT and #TravelTrace < Opt.TravelCap)
	if not wantSample and not wantTrace then return s end
	local args = serArgs(pk)
	local dup = s.seen[args]
	if dup and not wantTrace then return s end
	local entry = {t = t, args = args, dir = dir, label = dir .. " " .. path .. " " .. method .. (cmd and (" :: " .. cmd) or "")}
	if extra then
		if extra.ctx then entry.ctx = extra.ctx() end
		entry.caller = extra.caller
	end
	if wantSample and not dup then
		s.seen[args] = true
		s.samples[#s.samples + 1] = entry
	end
	if wantTrace then
		local list = isQ and QuestTrace or TravelTrace
		list[#list + 1] = entry
	end
	log(dir, entry.label .. " | " .. string.sub(args, 1, 1200) .. (entry.ctx and (" | " .. entry.ctx) or ""))
	return s, entry
end

-- ===== Hook lệnh gửi lên server =====
local function onCall(old, self, method, ...)
	local entry
	if Alive then
		local pk = table.pack(...)
		pcall(function()
			if typeof(self) ~= "Instance" then return end
			if not REMOTE_CLASS[self.ClassName] then return end
			if (not Opt.LogOwnCalls) and checkcaller and checkcaller() then return end
			local path = norm(rawPath(self))
			local caller
			if getcallingscript then
				local sc = getcallingscript()
				if sc then caller = norm(rawPath(sc)) end
			end
			local _, e = record("OUT", path, method, pk, {ctx = ctxString, caller = caller})
			entry = e
		end)
	end
	if setnamecallmethod then pcall(setnamecallmethod, method) end   -- hàm phụ ở trên có thể đã đổi namecall
	if entry and method == "InvokeServer" and Opt.CaptureReturns then
		local res = table.pack(pcall(old, self, ...))
		pcall(function()
			if res[1] then
				local parts = {}
				for i = 2, res.n do parts[#parts + 1] = S(res[i]) end
				entry.ret = table.concat(parts, ", ")
			else
				entry.ret = "LỖI " .. tostring(res[2])
			end
			log("RET", entry.label .. " -> " .. string.sub(entry.ret, 1, 1200))
		end)
		if not res[1] then error(res[2], 0) end
		return table.unpack(res, 2, res.n)
	end
	return old(self, ...)
end

if hookmetamethod and getnamecallmethod then
	if not env.PRDumpHookInstalled then
		local okH, errH = pcall(function()
			local old
			local fn = function(self, ...)
				local method = getnamecallmethod()
				local h = env.PRDumpOnCall
				if h and (method == "FireServer" or method == "InvokeServer") then
					return h(old, self, method, ...)
				end
				return old(self, ...)
			end
			old = hookmetamethod(game, "__namecall", newcclosure and newcclosure(fn) or fn)
		end)
		if okH then
			env.PRDumpHookInstalled = true
			hookStatus = "OK (đã hook __namecall)"
		else
			hookStatus = "LỖI hook: " .. tostring(errH)
		end
	else
		hookStatus = "OK (dùng lại hook cũ)"
	end
	env.PRDumpOnCall = onCall
else
	hookStatus = "KHÔNG CÓ hookmetamethod/getnamecallmethod: chỉ ghi được lệnh server gửi xuống, không ghi được lệnh gửi lên"
end

-- ===== Sự kiện server gửi xuống =====
local hooked = setmetatable({}, {__mode = "k"})
local function hookRemote(r)
	if hooked[r] then return end
	if not (r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent")) then return end
	hooked[r] = true
	local path = norm(rawPath(r))
	bind(r.OnClientEvent, function(...)
		if not Alive then return end
		local pk = table.pack(...)
		pcall(record, "IN", path, "OnClientEvent", pk, {ctx = ctxString})
	end)
end
local function hookTree(root)
	if not root then return end
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do
		hookRemote(d)
		n = n + 1
		if n % 1500 == 0 then task.wait() end
	end
	bind(root.DescendantAdded, hookRemote)
end

-- ===== DB học thụ động: NPC / quái / zone =====
local function attrString(inst, prefix)
	local ok, t = pcall(function() return inst:GetAttributes() end)
	if not ok or type(t) ~= "table" then return "" end
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys)
	local parts = {}
	for i, k in ipairs(keys) do
		if i > 40 then
			parts[#parts + 1] = "..."
			break
		end
		parts[#parts + 1] = (prefix or "") .. k .. "=" .. S(t[k])
	end
	return table.concat(parts, ", ")
end

local function valueString(inst, maxN)
	local parts = {}
	pcall(function()
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("ValueBase") then
				local names, cur, n = {}, d, 0
				while cur and cur ~= inst and n < 8 do
					names[#names + 1] = cur.Name
					cur = cur.Parent
					n = n + 1
				end
				local rev = {}
				for i = #names, 1, -1 do rev[#rev + 1] = names[i] end
				local okv, val = pcall(function() return d.Value end)
				parts[#parts + 1] = table.concat(rev, ".") .. "=" .. S(okv and val or nil)
				if #parts >= (maxN or 12) then break end
			end
		end
	end)
	return table.concat(parts, ", ")
end

local NPC_FOLDERS = {"NPCs", "NPC", "Npcs", "QuestGivers", "Quests"}
local function describeNpc(m, pos)
	local info = {name = m.Name, class = m.ClassName, pos = pos}
	info.attrs = attrString(m)
	info.values = valueString(m, 12)
	local h = m:FindFirstChildOfClass("Humanoid")
	if h then
		info.display = h.DisplayName
		info.hattrs = attrString(h, "Humanoid.")
	end
	local prompts, click = {}, false
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			if #prompts < 4 then
				prompts[#prompts + 1] = string.format("prompt[%s] action=%s object=%s dist=%s hold=%s", d.Name, d.ActionText, d.ObjectText, tostring(d.MaxActivationDistance), tostring(d.HoldDuration))
			end
		elseif d:IsA("ClickDetector") then
			click = true
		end
	end
	info.prompts, info.click = prompts, click
	local kids = {}
	for i, c in ipairs(m:GetChildren()) do
		if i > 15 then
			kids[#kids + 1] = "..."
			break
		end
		kids[#kids + 1] = c.Name .. "[" .. c.ClassName .. "]"
	end
	info.kids = table.concat(kids, ", ")
	return info
end

local function learnNpcIn(container, depth)
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("Model") or c:IsA("BasePart") then
			local pos = pivotPos(c)
			local cell = pos and string.format("%d,%d,%d", math.floor(pos.X / 50), math.floor(pos.Y / 50), math.floor(pos.Z / 50)) or "?"
			local key = c.Name .. "@" .. cell
			if not NPCDB[key] and #NPCList < 600 then
				local info = describeNpc(c, pos)
				NPCDB[key] = info
				NPCList[#NPCList + 1] = info
			end
		elseif c:IsA("Folder") and depth < 2 then
			learnNpcIn(c, depth + 1)
		end
	end
end
local function learnNPCs()
	for _, fn in ipairs(NPC_FOLDERS) do
		local f = workspace:FindFirstChild(fn)
		if f then learnNpcIn(f, 0) end
	end
end

local function learnFolder(folder, src, zone)
	if not folder then return end
	local counts = {}
	for _, m in ipairs(folder:GetChildren()) do
		local nm = m.Name
		local key = src .. "|" .. nm
		local g = EnemyDB[key]
		if not g then
			g = {name = nm, src = src, class = m.ClassName, maxhp = 0, peak = 0, spots = {}, zones = {}}
			EnemyDB[key] = g
			EnemyOrder[#EnemyOrder + 1] = g
			g.attrs = attrString(m)
			local h0 = m:FindFirstChildOfClass("Humanoid")
			if h0 then
				local ha = attrString(h0, "Humanoid.")
				if ha ~= "" then g.attrs = g.attrs .. (g.attrs ~= "" and ", " or "") .. ha end
			end
			g.values = valueString(m, 12)
		end
		counts[g] = (counts[g] or 0) + 1
		local h = m:FindFirstChildOfClass("Humanoid")
		if h and h.MaxHealth > g.maxhp then g.maxhp = h.MaxHealth end
		addSpot(g.spots, pivotPos(m), 100, 12)
		g.zones[zone] = true
	end
	for g, n in pairs(counts) do
		if n > g.peak then g.peak = n end
	end
end
local function learnEnemies(withUnloaded)
	local zone = zoneNow()
	learnFolder(workspace:FindFirstChild("Enemies"), "Enemies", zone)
	if withUnloaded then learnFolder(workspace:FindFirstChild("Unloaded"), "Unloaded", zone) end
end

local function learnZone()
	local zone = lp:GetAttribute("CurrentZone")
	if type(zone) ~= "string" or zone == "" then return end
	local c = lp.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not r then return end
	local z = ZoneDB[zone]
	if not z then
		z = {}
		ZoneDB[zone] = z
	end
	addSpot(z, r.Position, 250, 8)
end

-- ===== Theo dõi thay đổi của người chơi =====
local attrRate = {}
local function rateOk(key, limit)
	local r = attrRate[key]
	local t = now()
	if not r then
		r = {n = 0, t = t}
		attrRate[key] = r
	end
	if t - r.t > 60 then
		r.n, r.t = 0, t
	end
	r.n = r.n + 1
	return r.n <= limit
end
local function watchAttrs(inst, label)
	bind(inst.AttributeChanged, function(name)
		if not Alive then return end
		local ok, v = pcall(function() return inst:GetAttribute(name) end)
		if rateOk(label .. "." .. name, 15) then
			local extra = ""
			if name == "CurrentZone" or name == "LastZone" or name == "CurrentSpawn" then
				local r = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
				extra = " | pos=" .. fmtPos(r and r.Position)
			end
			log("CHG", label .. "." .. name .. " = " .. S(ok and v or nil) .. extra)
		end
	end)
end
local function watchValue(v)
	bind(v.Changed, function(val)
		if not Alive then return end
		local p = norm(rawPath(v))
		if rateOk(p, 15) then log("CHG", p .. " = " .. S(val)) end
	end)
end
local function watchValuesIn(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("ValueBase") then watchValue(d) end
	end
	bind(root.DescendantAdded, function(d)
		if d:IsA("ValueBase") then watchValue(d) end
	end)
end

-- ===== Quét có chủ đích =====
local function tryRequire(m)
	local done, ok, res = false, nil, nil
	task.spawn(function()
		ok, res = pcall(require, m)
		done = true
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < 3 do task.wait(0.05) end
	if not done then return false, "timeout" end
	return ok, res
end

local gui   -- khai báo trước để quét GUI bỏ qua bảng của chính mình

local function treeDump(root, maxDepth, cap, lines, label)
	lines[#lines + 1] = "-- " .. label
	local n = 0
	local function walk(inst, depth)
		for _, c in ipairs(inst:GetChildren()) do
			n = n + 1
			if n > cap then return end
			if n % 200 == 0 then task.wait() end
			local extra = ""
			if c:IsA("BasePart") then
				extra = " pos=" .. fmtPos(c.Position) .. " size=" .. fmtPos(c.Size)
			elseif c:IsA("Model") then
				extra = " pos=" .. fmtPos(pivotPos(c))
			elseif c:IsA("ValueBase") then
				local okv, v = pcall(function() return c.Value end)
				extra = " value=" .. S(okv and v or nil)
			end
			local nk = #c:GetChildren()
			lines[#lines + 1] = string.rep("  ", depth) .. c.Name .. " [" .. c.ClassName .. "]" .. extra .. (nk > 0 and (" (" .. nk .. ")") or "")
			if depth < maxDepth and nk > 0 then walk(c, depth + 1) end
			if n > cap then return end
		end
	end
	walk(root, 0)
	if n > cap then lines[#lines + 1] = "  ... (cắt ở " .. cap .. " mục)" end
end

local ZONE_PAT = {"spawn", "location", "zone", "island", "region", "teleport", "portal", "area"}
local function scanWorld()
	local L = {}
	L[#L + 1] = "-- workspace top-level"
	for i, c in ipairs(workspace:GetChildren()) do
		if i > 250 then
			L[#L + 1] = "..."
			break
		end
		L[#L + 1] = string.format("%s [%s] (%d)", c.Name, c.ClassName, #c:GetChildren())
	end
	local wo = workspace:FindFirstChild("_WorldOrigin")
	if wo then treeDump(wo, 3, 1200, L, "workspace._WorldOrigin") end
	local map = workspace:FindFirstChild("Map")
	if map then treeDump(map, 1, 300, L, "workspace.Map (1 cấp)") end
	for _, c in ipairs(workspace:GetChildren()) do
		local ln = string.lower(c.Name)
		if c ~= wo and c ~= map and c.Name ~= "Enemies" and c.Name ~= "Characters" and c.Name ~= "Unloaded" and c.Name ~= "NPCs"
			and (c:IsA("Folder") or c:IsA("Model")) and matchAny(ln, ZONE_PAT) then
			treeDump(c, 3, 600, L, "workspace." .. c.Name)
		end
	end
	local sp, n = {}, 0
	for _, d in ipairs(workspace:GetDescendants()) do
		n = n + 1
		if n % 3000 == 0 then task.wait() end
		if d:IsA("SpawnLocation") then
			sp[#sp + 1] = norm(rawPath(d)) .. " pos=" .. fmtPos(d.Position)
			if #sp >= 200 then break end
		end
	end
	L[#L + 1] = "-- SpawnLocation: " .. #sp
	for _, s in ipairs(sp) do L[#L + 1] = s end
	Sections.WORLD = L
end

local function toolLines(tool, L)
	L[#L + 1] = string.format("tool %s [%s] attrs{%s}", tool.Name, tool.ClassName, attrString(tool))
	local kids = {}
	for _, c in ipairs(tool:GetChildren()) do kids[#kids + 1] = c.Name .. "[" .. c.ClassName .. "]" end
	L[#L + 1] = "  children: " .. table.concat(kids, ", ")
	local vs = valueString(tool, 12)
	if vs ~= "" then L[#L + 1] = "  values: " .. vs end
	local nm = 0
	for _, c in ipairs(tool:GetChildren()) do
		if c:IsA("ModuleScript") and nm < 4 then
			nm = nm + 1
			local ok, res = tryRequire(c)
			local txt = ok and serBig(res) or ("require lỗi: " .. tostring(res))
			L[#L + 1] = "  " .. c.Name .. " = " .. string.sub(txt, 1, 20000)
		end
	end
end

local function scanPlayer()
	local L = {}
	local ok, t = pcall(function() return lp:GetAttributes() end)
	if ok and type(t) == "table" then
		local keys = {}
		for k in pairs(t) do keys[#keys + 1] = k end
		table.sort(keys)
		for _, k in ipairs(keys) do L[#L + 1] = "attr:" .. k .. "=" .. S(t[k]) end
	end
	local bp = lp:FindFirstChildOfClass("Backpack")
	for _, d in ipairs(lp:GetDescendants()) do
		if d:IsA("ValueBase") and not (bp and d:IsDescendantOf(bp)) then
			local okv, v = pcall(function() return d.Value end)
			L[#L + 1] = "value:" .. norm(rawPath(d)) .. "=" .. S(okv and v or nil)
		end
	end
	local c = lp.Character
	if c then L[#L + 1] = "char_attrs: " .. attrString(c) end
	if bp then
		for _, tool in ipairs(bp:GetChildren()) do
			if tool:IsA("Tool") then toolLines(tool, L) end
		end
	end
	if c then
		for _, tool in ipairs(c:GetChildren()) do
			if tool:IsA("Tool") then toolLines(tool, L) end
		end
	end
	Sections.PLAYER = L
end

local MOD_INC = {"quest", "npc", "island", "zone", "level", "skill", "setup", "config", "data", "stat", "fruit", "sword", "gun",
	"weapon", "mastery", "shop", "teleport", "location", "map", "boss", "enemy", "mob", "raid", "title", "race", "haki", "ken",
	"buso", "dialog", "story", "reward", "combat", "attack", "damage", "cooldown", "item", "drop"}
local MOD_EXC = {"signal", "promise", "janitor", "maid", "tween", "vfx", "effect", "sound", "anim", "camera", "fastcast", "roact", "react", "fusion", "trove"}
local function scanModules()
	local L, list = {}, {}
	local roots = {RS, game:GetService("ReplicatedFirst"), game:GetService("StarterPlayer")}
	local ps = lp:FindFirstChild("PlayerScripts")
	if ps then roots[#roots + 1] = ps end
	for _, r in ipairs(roots) do
		local n = 0
		for _, d in ipairs(r:GetDescendants()) do
			n = n + 1
			if n % 1500 == 0 then task.wait() end
			if d:IsA("ModuleScript") then list[#list + 1] = d end
		end
	end
	L[#L + 1] = "-- ModuleScript tìm thấy: " .. #list
	local req = {}
	for i, m in ipairs(list) do
		if i > 800 then
			L[#L + 1] = "..."
			break
		end
		local low = string.lower(m.Name)
		local pick = Opt.RequireModules and #req < Opt.MaxModules and matchAny(low, MOD_INC) and not matchAny(low, MOD_EXC)
		L[#L + 1] = (pick and "[require] " or "[liệt kê] ") .. norm(rawPath(m))
		if pick then req[#req + 1] = m end
	end
	for _, m in ipairs(req) do
		L[#L + 1] = "--- " .. norm(rawPath(m))
		local ok, res = tryRequire(m)
		local txt = ok and serBig(res) or ("require lỗi: " .. tostring(res))
		L[#L + 1] = string.sub(txt, 1, 12000)
		task.wait()
	end
	Sections.MODULES = L
end

local function scanGui()
	local L = {}
	local pg = lp:FindFirstChildOfClass("PlayerGui")
	if not pg then
		Sections.GUI = {"không có PlayerGui"}
		return
	end
	L[#L + 1] = "-- ScreenGui"
	for _, g in ipairs(pg:GetChildren()) do
		if g ~= gui then
			local en = g:IsA("ScreenGui") and tostring(g.Enabled) or "-"
			L[#L + 1] = string.format("%s [%s] enabled=%s desc=%d", g.Name, g.ClassName, en, #g:GetDescendants())
		end
	end
	L[#L + 1] = "-- Nút có chữ đang hiện"
	local n, cnt = 0, 0
	for _, d in ipairs(pg:GetDescendants()) do
		n = n + 1
		if n % 500 == 0 then task.wait() end
		if d:IsA("TextButton") and d.Visible and not (gui and d:IsDescendantOf(gui)) then
			local okT, t = pcall(function() return d.Text end)
			if okT and type(t) == "string" and t ~= "" then
				cnt = cnt + 1
				if cnt > 400 then break end
				L[#L + 1] = norm(rawPath(d)) .. " | " .. S(t)
			end
		end
	end
	L[#L + 1] = "-- Chữ trong ScreenGui tên chứa quest/mission/dialog"
	local lc = 0
	for _, g in ipairs(pg:GetChildren()) do
		local low = string.lower(g.Name)
		if g ~= gui and (string.find(low, "quest", 1, true) or string.find(low, "mission", 1, true) or string.find(low, "dialog", 1, true)) then
			for _, d in ipairs(g:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local okT, t = pcall(function() return d.Text end)
					if okT and type(t) == "string" and t ~= "" then
						lc = lc + 1
						if lc > 200 then break end
						L[#L + 1] = norm(rawPath(d)) .. " | " .. S(t)
					end
				end
			end
		end
	end
	Sections.GUI = L
end

local function scanRemotes()
	local L, n = {}, 0
	for _, d in ipairs(RS:GetDescendants()) do
		n = n + 1
		if n % 1500 == 0 then task.wait() end
		if REMOTE_CLASS[d.ClassName] then L[#L + 1] = d.ClassName .. " " .. norm(rawPath(d)) end
	end
	Sections.REMOTES = L
end

-- Chỉ gọi các lệnh ĐỌC mà chính game đã tự gọi trong dump cũ (RequestStats, ProQuestProgress, DressrosaQuestProgress, GetPlayerZone)
local QUERIES = {{"CommF_", "RequestStats"}, {"CommF__", "ProQuestProgress"}, {"CommF__2", "DressrosaQuestProgress"}, {"GetPlayerZone"}}
local function scanQueries()
	local L = {}
	local rem = RS:FindFirstChild("Remotes")
	if not rem then
		Sections.QUERIES = {"không có ReplicatedStorage.Remotes"}
		return
	end
	for _, q in ipairs(QUERIES) do
		local r = rem:FindFirstChild(q[1])
		if r and r:IsA("RemoteFunction") then
			local done, ok, res = false, nil, nil
			task.spawn(function()
				ok, res = pcall(function() return r:InvokeServer(table.unpack(q, 2)) end)
				done = true
			end)
			local t0 = os.clock()
			while not done and os.clock() - t0 < 6 do task.wait(0.1) end
			local argTxt = serArgs(table.pack(table.unpack(q, 2)))
			L[#L + 1] = string.format("%s(%s) -> %s", q[1], argTxt, done and (ok and serBig(res) or ("lỗi: " .. tostring(res))) or "không phản hồi sau 6s")
		else
			L[#L + 1] = q[1] .. ": không có hoặc không phải RemoteFunction"
		end
	end
	Sections.QUERIES = L
end

local scanning = false
local function runScan()
	if scanning then return end
	scanning = true
	scanInfo = "đang quét..."
	local steps = {
		{"người chơi", scanPlayer}, {"NPC", function() learnNPCs() end}, {"quái", function() learnEnemies(true) end},
		{"thế giới", scanWorld}, {"module", scanModules}, {"GUI", scanGui}, {"remote", scanRemotes}, {"truy vấn đọc", scanQueries},
	}
	local fails = {}
	for _, st in ipairs(steps) do
		scanInfo = "đang quét " .. st[1]
		local ok, err = pcall(st[2])
		if not ok then
			fails[#fails + 1] = st[1] .. ": " .. tostring(err)
			log("SCAN", "lỗi " .. st[1] .. ": " .. tostring(err))
		end
		task.wait()
	end
	scanInfo = #fails == 0 and ("quét xong lúc " .. string.format("%.0fs", now())) or ("quét xong, lỗi: " .. table.concat(fails, " | "))
	scanning = false
end

-- ===== Báo cáo =====
local CAPS = {"hookmetamethod", "getnamecallmethod", "setnamecallmethod", "checkcaller", "getcallingscript", "newcclosure", "hookfunction",
	"writefile", "appendfile", "readfile", "isfile", "setclipboard", "getconnections", "firesignal", "fireproximityprompt",
	"isnetworkowner", "gethui", "sethiddenproperty", "setfpscap", "request"}

local function buildReport()
	local o = {}
	local function add(s) o[#o + 1] = s end
	local function addAll(list)
		for _, s in ipairs(list or {}) do o[#o + 1] = s end
	end
	add("=== PROJECT REMASTERED DUMP ===")
	add("Session start: " .. os.date("%Y-%m-%d %H:%M:%S", STAMP))
	add("Dump time:     " .. os.date("%Y-%m-%d %H:%M:%S"))
	add(string.format("Elapsed:       %.1fs", now()))
	add("PlaceId:       " .. tostring(game.PlaceId))
	add("JobId:         " .. tostring(game.JobId))
	add("Executor:      " .. tostring((identifyexecutor and select(1, identifyexecutor())) or "?"))
	add("Players:       " .. #Players:GetPlayers())
	add("Hook:          " .. hookStatus)
	add("Scan:          " .. scanInfo)
	add("Log entries:   " .. #Log)
	add("")
	add("=== CAPABILITIES (hàm executor có sẵn) ===")
	local have, miss = {}, {}
	for _, n in ipairs(CAPS) do
		if env[n] ~= nil then have[#have + 1] = n else miss[#miss + 1] = n end
	end
	local okV = pcall(function() return game:GetService("VirtualInputManager") end)
	add("có: " .. table.concat(have, ", ") .. (okV and ", VirtualInputManager" or ""))
	add("thiếu: " .. (#miss > 0 and table.concat(miss, ", ") or "không") .. (okV and "" or ", VirtualInputManager"))

	add("")
	add("=== COMMAND CATALOG ===")
	add("(mỗi lệnh: hướng, remote, phương thức, lệnh đầu nếu là chuỗi, số lần; bên dưới là các mẫu tham số khác nhau)")
	local keys = {}
	for k in pairs(Sig) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local s = Sig[k]
		add(string.format("[%s] %s %s%s | n=%d | t=%.1f..%.1f%s", s.dir, s.path, s.method, s.cmd and (" :: " .. s.cmd) or "", s.count, s.firstT, s.lastT or s.firstT, s.spam and " | SPAM (chỉ giữ vài mẫu)" or ""))
		for i, e in ipairs(s.samples) do
			add(string.format("    #%d t=%.1f args: %s", i, e.t, e.args))
			if e.ret then add("       ret: " .. e.ret) end
			if e.ctx then add("       ctx: " .. e.ctx) end
			if e.caller then add("       caller: " .. e.caller) end
		end
	end

	local function trace(title, list)
		add("")
		add("=== " .. title .. " (" .. #list .. ") ===")
		for _, e in ipairs(list) do
			add(string.format("[%8.2f] %s", e.t, e.label))
			add("    args: " .. e.args)
			if e.ret then add("    ret:  " .. e.ret) end
			if e.ctx then add("    ctx:  " .. e.ctx) end
			if e.caller then add("    caller: " .. e.caller) end
		end
	end
	trace("QUEST TRACE", QuestTrace)
	trace("TRAVEL TRACE", TravelTrace)

	add("")
	add("=== PROXIMITY PROMPTS ĐÃ KÍCH HOẠT (" .. #Prompts .. ") ===")
	addAll(Prompts)

	add("")
	add("=== NPC (" .. #NPCList .. ") ===")
	local npcs = {}
	for _, n in ipairs(NPCList) do npcs[#npcs + 1] = n end
	table.sort(npcs, function(a, b) return a.name < b.name end)
	for _, n in ipairs(npcs) do
		add(string.format("%s [%s] pos=%s display=%s click=%s", n.name, n.class, fmtPos(n.pos), tostring(n.display), tostring(n.click)))
		for _, p in ipairs(n.prompts) do add("    " .. p) end
		if n.attrs ~= "" then add("    attrs{" .. n.attrs .. "}") end
		if n.hattrs and n.hattrs ~= "" then add("    " .. n.hattrs) end
		if n.values ~= "" then add("    values{" .. n.values .. "}") end
		add("    children: " .. n.kids)
	end

	add("")
	add("=== QUÁI (Enemies đã thấy khi đi qua; Unloaded nếu có) ===")
	local en = {}
	for _, g in ipairs(EnemyOrder) do en[#en + 1] = g end
	table.sort(en, function(a, b)
		if a.src ~= b.src then return a.src < b.src end
		return a.name < b.name
	end)
	for _, g in ipairs(en) do
		local zs, sp = {}, {}
		for z in pairs(g.zones) do zs[#zs + 1] = z end
		table.sort(zs)
		for _, p in ipairs(g.spots) do sp[#sp + 1] = fmtPos(p) end
		add(string.format("[%s] %s | maxhp=%s | peak=%d | zones=%s | spots=%s", g.src, g.name, num(g.maxhp), g.peak, table.concat(zs, "/"), table.concat(sp, " ")))
		if g.attrs ~= "" then add("    attrs{" .. g.attrs .. "}") end
		if g.values ~= "" then add("    values{" .. g.values .. "}") end
	end

	add("")
	add("=== ZONES (vị trí thật khi CurrentZone = tên) ===")
	local zk = {}
	for z in pairs(ZoneDB) do zk[#zk + 1] = z end
	table.sort(zk)
	for _, z in ipairs(zk) do
		local sp = {}
		for _, p in ipairs(ZoneDB[z]) do sp[#sp + 1] = fmtPos(p) end
		add(z .. ": " .. table.concat(sp, " "))
	end

	local function sect(title, key)
		add("")
		add("=== " .. title .. " ===")
		if Sections[key] then addAll(Sections[key]) else add("(chưa quét)") end
	end
	sect("PLAYER SNAPSHOT", "PLAYER")
	sect("WORLD", "WORLD")
	sect("MODULES", "MODULES")
	sect("GUI", "GUI")
	sect("QUERIES (lệnh đọc đã thấy trong dump cũ)", "QUERIES")
	sect("REMOTES IN REPLICATEDSTORAGE", "REMOTES")

	add("")
	add("=== ACTIVITY LOG (đuôi " .. Opt.TailLines .. " dòng; MARK = điểm đánh dấu của bạn) ===")
	for i = math.max(1, #Log - Opt.TailLines + 1), #Log do add(Log[i]) end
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

-- ===== Bắt sự kiện người dùng =====
bind(PPS.PromptTriggered, function(prompt, player)
	if not Alive or player ~= lp then return end
	pcall(function()
		local line = string.format("[%8.2f] %s | action=%s object=%s hold=%s | %s", now(), norm(rawPath(prompt)), S(prompt.ActionText), S(prompt.ObjectText), tostring(prompt.HoldDuration), ctxString())
		if #Prompts < Opt.PromptCap then Prompts[#Prompts + 1] = line end
		log("PROMPT", line)
	end)
end)

bind(UIS.InputBegan, function(input)
	if not Alive then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
	pcall(function()
		local pg = lp:FindFirstChildOfClass("PlayerGui")
		if not pg then return end
		local pos = input.Position
		local inset = GuiService:GetGuiInset()
		local found, seenO = {}, {}
		for _, p in ipairs({Vector2.new(pos.X, pos.Y), Vector2.new(pos.X - inset.X, pos.Y - inset.Y)}) do
			for _, o in ipairs(pg:GetGuiObjectsAtPosition(p.X, p.Y)) do
				if not seenO[o] and not (gui and o:IsDescendantOf(gui)) then
					seenO[o] = true
					local txt
					if o:IsA("TextButton") or o:IsA("TextLabel") then txt = o.Text end
					if o:IsA("GuiButton") or (txt and txt ~= "") then
						found[#found + 1] = norm(rawPath(o)) .. (txt and txt ~= "" and (" (" .. S(txt) .. ")") or "")
						if #found >= 4 then break end
					end
				end
			end
			if #found >= 4 then break end
		end
		if #found > 0 then log("CLICK", table.concat(found, " || ")) end
	end)
end)

local function startWatchers()
	watchAttrs(lp, "Player")
	watchValuesIn(lp)
	local function onChar(c)
		watchAttrs(c, "Char")
		hookTree(c)
	end
	if lp.Character then onChar(lp.Character) end
	bind(lp.CharacterAdded, onChar)
	local bp = lp:FindFirstChildOfClass("Backpack") or lp:WaitForChild("Backpack", 10)
	if bp then
		hookTree(bp)
		bind(bp.ChildAdded, function(c) log("ITEM", "+" .. c.Name .. " [" .. c.ClassName .. "]") end)
		bind(bp.ChildRemoved, function(c) log("ITEM", "-" .. c.Name .. " [" .. c.ClassName .. "]") end)
	end
end

-- ===== Bảng điều khiển =====
local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

local function unload()
	Alive = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	conns = {}
	if env.PRDumpOnCall == onCall then env.PRDumpOnCall = nil end
	if gui then pcall(function() gui:Destroy() end) end
	env.PRDumpUnload = nil
end
env.PRDumpUnload = unload

local ACCENT, BG, CARD, TEXT = Color3.fromRGB(120, 178, 218), Color3.fromRGB(32, 41, 54), Color3.fromRGB(53, 67, 87), Color3.fromRGB(229, 235, 242)
gui = mk("ScreenGui", {Name = "PRDump", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, nil)
if syn and syn.protect_gui then pcall(syn.protect_gui, gui) end
gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local frame = mk("Frame", {Size = UDim2.fromOffset(250, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -262, 0, 60), BackgroundColor3 = BG, BorderSizePixel = 0}, gui)
mk("UICorner", {CornerRadius = UDim.new(0, 10)}, frame)
mk("UIStroke", {Color = ACCENT, Thickness = 1}, frame)
mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, frame)
mk("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, frame)

local title = mk("TextLabel", {LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = CARD, Text = "PR Dump (kéo để di chuyển, chạm để thu gọn)", TextColor3 = TEXT,
	Font = Enum.Font.GothamBold, TextSize = 12, TextWrapped = true}, frame)
mk("UICorner", {CornerRadius = UDim.new(0, 8)}, title)

local body = mk("Frame", {LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1}, frame)
mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, body)

local statusL = mk("TextLabel", {LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 96), BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 12,
	TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "..."}, body)
local noteBox = mk("TextBox", {LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = CARD, TextColor3 = TEXT, PlaceholderText = "Tên hành động (vd: nhan quest Bandit)",
	PlaceholderColor3 = Color3.fromRGB(154, 168, 186), Text = "", ClearTextOnFocus = false, Font = Enum.Font.Gotham, TextSize = 12, TextWrapped = true}, body)
mk("UICorner", {CornerRadius = UDim.new(0, 8)}, noteBox)
local grid = mk("Frame", {LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 76), BackgroundTransparency = 1}, body)
mk("UIGridLayout", {CellSize = UDim2.new(0.5, -3, 0, 34), CellPadding = UDim2.fromOffset(6, 8), SortOrder = Enum.SortOrder.LayoutOrder}, grid)
local function button(text, order, fn)
	local b = mk("TextButton", {LayoutOrder = order, BackgroundColor3 = CARD, TextColor3 = TEXT, Text = text, Font = Enum.Font.GothamMedium, TextSize = 12, AutoButtonColor = true}, grid)
	mk("UICorner", {CornerRadius = UDim.new(0, 8)}, b)
	b.Activated:Connect(fn)
	return b
end
button("Đánh dấu", 1, function()
	local t = noteBox.Text
	if t == "" then t = "(không tên)" end
	log("MARK", t)
	noteBox.Text = ""
end)
button("Quét thế giới", 2, function() task.spawn(runScan) end)
button("Lưu file", 3, function() task.spawn(function() save(true) end) end)
button("Gỡ", 4, function() unload() end)

-- kéo thả + thu gọn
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
	pcall(hookTree, RS)
	pcall(startWatchers)
end)

task.spawn(function()   -- học thụ động khi bạn đi lại trong game
	local tick = 0
	while Alive do
		tick = tick + 1
		pcall(learnEnemies, tick % 5 == 0)
		pcall(learnNPCs)
		pcall(learnZone)
		task.wait(3)
	end
end)

task.spawn(function()   -- cập nhật trạng thái + tự lưu
	local lastSave = os.clock()
	while Alive do
		task.wait(1)
		local nk = 0
		for _ in pairs(Sig) do nk = nk + 1 end
		statusL.Text = string.format("Hook: %s\nLệnh khác nhau: %d | Quest: %d | Travel: %d\nNPC: %d | Quái: %d loại | Log: %d\nQuét: %s\nLưu: %s",
			hookStatus, nk, #QuestTrace, #TravelTrace, #NPCList, #EnemyOrder, #Log, scanInfo, lastSaveInfo)
		if Opt.AutoSave and os.clock() - lastSave >= Opt.AutoSaveSec then
			lastSave = os.clock()
			save(false)
		end
	end
end)

task.spawn(function()   -- quét thế giới lần đầu khi dữ liệu người chơi đã sẵn sàng
	for _ = 1, 40 do
		if lp:GetAttribute("AllDataReady") == true then break end
		task.wait(0.5)
	end
	task.wait(1)
	runScan()
end)

print("[PRDump] đã chạy. Hook: " .. hookStatus .. " | file cuối: " .. FINAL_FILE)
