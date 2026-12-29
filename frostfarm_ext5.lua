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
