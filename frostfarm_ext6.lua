;(function() local ok, e = pcall(function()
-- Frost Farm EXT6: gom quái bám giữ mỗi khung hình, luân phiên vũ khí, tốc độ đánh theo đòn/giây, siêu giảm lag.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext5, trước UI.
-- Ghi chú: "Nhịp đánh 0,5" trước đây là 0,5 GIÂY mỗi đòn (chậm). Bản này đổi sang đòn/giây: số càng lớn càng nhanh.
Config.HitRate = 10
State.SwapWeapon, State.UltraLite = true, false
State.AutoCal = false   -- tự dò nhịp có thể tự giãn nhịp lên tới 0,6s nên tắt mặc định
SAVE_CFG[#SAVE_CFG + 1] = "HitRate"
SAVE_ST[#SAVE_ST + 1] = "SwapWeapon"
SAVE_ST[#SAVE_ST + 1] = "UltraLite"
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		if type(saved.cfg) == "table" and type(saved.cfg.HitRate) == "number" then Config.HitRate = saved.cfg.HitRate end
		if type(saved.st) == "table" then
			if type(saved.st.SwapWeapon) == "boolean" then State.SwapWeapon = saved.st.SwapWeapon end
			if type(saved.st.UltraLite) == "boolean" then State.UltraLite = saved.st.UltraLite end
		end
	end
end
Config.HitRate = math.clamp(Config.HitRate, 1, 20)
Config.HitGap = 1 / Config.HitRate
Config.GapSet = Config.HitGap
Config.BringRadius = 500
Config.BringMax = 12

-- ===== Gom quái: giữ quái tại điểm tụ MỖI KHUNG HÌNH (không để quái đi bộ ngược về chỗ cũ giữa hai lần kéo) =====
-- Chỉ tác động quái mà client có network ownership. Không đổi kích thước quái. Dữ liệu game: quái có walkSpeed 17 và thuộc tính AI_Started nên AI của server sẽ cho quái đi lại.
local ownerCheck = type(isnetworkowner) == "function" and isnetworkowner or nil
local Pin, pinPoint = {}, nil
local function unpin(m, e)
	Pin[m] = nil
	if m and m.Parent and e and e.ws then
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then pcall(function() h.WalkSpeed = e.ws; h.AutoRotate = e.rot ~= false end) end
	end
end
local function pinOne(m, r, off)
	local e = Pin[m]
	if not e then
		e = {off = off}
		Pin[m] = e
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then
			pcall(function()
				e.ws, e.rot = h.WalkSpeed, h.AutoRotate
				h.WalkSpeed = 0
				h.AutoRotate = false
			end)
		end
		pcall(function() r.CanCollide = false end)
	end
	e.off = off
	e.t = os.clock()
end
bringMobs = function(target, name, anchor)
	local st = Run.bring
	st.cand, st.moved, st.notOwned, st.far, st.held = 0, 0, 0, 0, 0
	local tr = rootOf(target)
	if not tr then return end
	pinPoint = anchor or tr.Position
	local now = os.clock()
	local function owned(r)
		if not ownerCheck then return false end
		local ok, o = pcall(ownerCheck, r)
		return ok and o == true
	end
	local function consider(m, r, off)
		if owned(r) then
			pinOne(m, r, off)
			if (r.Position - (pinPoint + off)).Magnitude <= 4 then st.held = st.held + 1 else st.moved = st.moved + 1 end
		else
			st.notOwned = st.notOwned + 1
		end
	end
	consider(target, tr, Vector3.zero)
	local list = {}
	for model in pairs(mobs) do
		if model ~= target and model.Name == name and alive(model) then
			st.cand = st.cand + 1
			local r = rootOf(model)
			if not r then
				st.notOwned = st.notOwned + 1
			else
				local d = (r.Position - pinPoint).Magnitude
				if d > Config.BringRadius then
					st.far = st.far + 1
				elseif (bringBad[model] or 0) >= now then
					st.notOwned = st.notOwned + 1
				else
					list[#list + 1] = {m = model, r = r, d = d}
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for i = 1, math.min(#list, Config.BringMax) do
		consider(list[i].m, list[i].r, slotOffset(list[i].m))
	end
	Run.brought = st.moved + st.held
end
bind(RunService.Heartbeat, function()
	if not pinPoint then return end
	local active = State.Farm and State.Bring
	local now = os.clock()
	for m, e in pairs(Pin) do
		local r = m.Parent and alive(m) and rootOf(m)
		if not r or not active or now - e.t > 1 then
			unpin(m, e)
		elseif ownerCheck then
			local ok, o = pcall(ownerCheck, r)
			if ok and o == true then
				r.AssemblyLinearVelocity = Vector3.zero
				r.CFrame = CFrame.new(pinPoint + e.off)
			end
		end
	end
end)

-- ===== Luân phiên vũ khí (Melee và Sword): mỗi vũ khí có thời gian hồi riêng nên đổi qua lại để đánh dày hơn. Cơ chế CHƯA KIỂM CHỨNG =====
local toolsAt, toolsList = -math.huge, {}
local function getTools()
	if os.clock() - toolsAt < 1 then return toolsList end
	toolsAt = os.clock()
	local list = {}
	local function scan(container)
		if not container then return end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") then
				local cat = t:GetAttribute("ToolCategory")
				if cat == "Melee" or cat == "Sword" then list[#list + 1] = t end
			end
		end
	end
	scan(char())
	scan(lp:FindFirstChildOfClass("Backpack"))
	table.sort(list, function(a, b) return a.Name < b.Name end)
	toolsList = list
	Run.swapTools = #list
	return list
end
local toolNext = setmetatable({}, {__mode = "k"})
local prevAttack6 = attack
attack = function()
	if not State.SwapWeapon or (State.UseLearned and Run.learn and Run.learn.atk and Run.learn.hit) then return prevAttack6() end
	local now = os.clock()
	if now < nextHit then return end
	local tools = getTools()
	if #tools < 2 then return prevAttack6() end
	for _, t in ipairs(tools) do
		if (toolNext[t] or 0) <= now and t.Parent then
			local h = hum()
			if not h then return end
			if heldTool() ~= t then h:EquipTool(t) end
			if heldTool() == t then
				nextHit = 0
				prevAttack6()
				if nextHit == 0 then
					nextHit = now + 0.1
				else
					toolNext[t] = nextHit
					nextHit = now + 0.04
				end
				return
			end
		end
	end
end

-- ===== Siêu giảm lag: hạ đồ họa tối đa, tắt bóng/phản chiếu/decal trên toàn bản đồ (vật liệu khôi phục cần vào lại server) =====
local ultraToken = 0
local function ultra(on)
	State.UltraLite = on
	State.LowGfx = on
	ultraToken = ultraToken + 1
	local my = ultraToken
	setLowGfx(on)
	if not on then return end
	State.HideFx = true
	sweepSpam()
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
	pcall(function()
		local t = workspace.Terrain
		t.WaterWaveSize, t.WaterWaveSpeed, t.WaterReflectance, t.WaterTransparency = 0, 0, 0, 1
	end)
	pcall(function()
		Lighting.FogEnd = 9e9
		Lighting.GlobalShadows = false
	end)
	task.spawn(function()
		local n = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if my ~= ultraToken or not Alive then return end
			n = n + 1
			if n % 1500 == 0 then task.wait() end
			pcall(function()
				if d:IsA("Terrain") then return end
				if d:IsA("BasePart") then
					d.CastShadow = false
					d.Reflectance = 0
					d.Material = Enum.Material.SmoothPlastic
				elseif d:IsA("Decal") then
					d.Transparency = 1
				end
			end)
		end
	end)
end
Run.ultra = ultra
if State.UltraLite then task.delay(4, function() if Alive then ultra(true) end end) end

end) if not ok then warn("[Cày Tuyết] frostfarm_ext6.lua lỗi chạy: " .. tostring(e)) end end)()
