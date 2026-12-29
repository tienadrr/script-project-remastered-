;(function() local ok, e = pcall(function()
-- Frost Farm EXT2: định vị (ESP) nhiều loại, cửa hàng mua trực tiếp (học lệnh mua từ 1 lần mua tay), tự lưu cài đặt.
-- CHƯA CHẠY THỬ trong game. Chạy sau ext, trước UI, bọc trong pcall.
-- Không có dữ liệu remote mua hàng trong kho: Shop chỉ gọi lệnh mà chính bạn đã mua tay (học mẫu), không tự bịa tên remote.
State.AutoDodge, State.SafeMode, State.ESP, State.FruitESP = false, false, false, false
local ESP_KEYS = {"EspMob", "EspBoss", "EspPlayer", "EspNpc", "EspFruit", "EspChest", "EspHp", "EspGlow"}
for _, k in ipairs(ESP_KEYS) do
	State[k] = (k == "EspHp" or k == "EspGlow")
	SAVE_ST[#SAVE_ST + 1] = k
end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" and type(saved.st) == "table" then
		for _, k in ipairs(ESP_KEYS) do
			if type(saved.st[k]) == "boolean" then State[k] = saved.st[k] end
		end
	end
end

-- Tự lưu cài đặt mỗi 20 giây (đã bỏ nút Lưu/Nạp)
task.spawn(function()
	while Alive do
		task.wait(20)
		pcall(saveSettings)
	end
end)

-- ===== Định vị (ESP) =====
local Esp = {count = {}}
Run.esp = Esp
local espTags, espHl = {}, {}
local ESP_COL = {
	mob = Color3.fromRGB(255, 176, 96), boss = Color3.fromRGB(255, 96, 116), player = Color3.fromRGB(116, 222, 255),
	npc = Color3.fromRGB(156, 255, 176), fruit = Color3.fromRGB(255, 226, 150), chest = Color3.fromRGB(255, 190, 250),
}
local function dropTag(inst)
	local e = espTags[inst]
	if e then
		pcall(function() e.gui:Destroy() end)
		espTags[inst] = nil
	end
end
local function dropGlow(inst)
	local h = espHl[inst]
	if h then
		pcall(function() h:Destroy() end)
		espHl[inst] = nil
	end
end
local function dropAll()
	local a = {}
	for inst in pairs(espTags) do a[#a + 1] = inst end
	for _, inst in ipairs(a) do dropTag(inst) end
	a = {}
	for inst in pairs(espHl) do a[#a + 1] = inst end
	for _, inst in ipairs(a) do dropGlow(inst) end
end
local function charOfPlayer(pl)
	local cs = workspace:FindFirstChild("Characters")
	return (cs and cs:FindFirstChild(pl.Name)) or pl.Character
end

local npcCache, npcAt = {}, -math.huge
local function refreshNpcCache()
	npcAt = os.clock()
	local list = {}
	local folder = workspace:FindFirstChild("NPCs", true) or NPCFolder
	if folder then
		local function addModel(d)
			if d:IsA("Model") then
				local r = rootOf(d)
				if r and #list < 150 then list[#list + 1] = {model = d, root = r} end
			end
		end
		for _, d in ipairs(folder:GetChildren()) do
			addModel(d)
			if d:IsA("Folder") then
				for _, d2 in ipairs(d:GetChildren()) do addModel(d2) end
			end
		end
	end
	npcCache = list
end

-- Rương: khớp theo tên chứa "chest"/"rương". CHƯA KIỂM CHỨNG tên thật của game.
local chestSet, chestScanned = setmetatable({}, {__mode = "k"}), false
local function chestNode(inst)
	if not (inst:IsA("Model") or inst:IsA("BasePart")) then return nil end
	local n = string.lower(inst.Name)
	if not (string.find(n, "chest", 1, true) or string.find(n, "rương", 1, true)) then return nil end
	if inst:IsA("BasePart") then
		local m = inst:FindFirstAncestorOfClass("Model")
		if m and string.find(string.lower(m.Name), "chest", 1, true) then return m end
	end
	return inst
end
local function scanChests()
	chestScanned = true
	task.spawn(function()
		local n = 0
		for _, inst in ipairs(workspace:GetDescendants()) do
			n = n + 1
			if n % 2000 == 0 then task.wait() end
			local node = chestNode(inst)
			if node then chestSet[node] = true end
		end
	end)
end
bind(workspace.DescendantAdded, function(inst)
	if State.EspChest then
		pcall(function()
			local node = chestNode(inst)
			if node then chestSet[node] = true end
		end)
	end
end)

local function espPut(keep, inst, root, line1, line2, color)
	keep[inst] = true
	local e = espTags[inst]
	if not e or not e.gui.Parent then
		if e then pcall(function() e.gui:Destroy() end) end
		local bb = mk("BillboardGui", {Name = "DinhVi", Size = UDim2.fromOffset(190, 36), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 3.2, 0), Adornee = root, ResetOnSpawn = false}, gui)
		local lb = mk("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextColor3 = color, TextStrokeTransparency = 0.35,
			TextStrokeColor3 = Color3.new(0, 0, 0), Font = Enum.Font.GothamBold, TextSize = 12}, bb)
		e = {gui = bb, label = lb}
		espTags[inst] = e
	end
	e.gui.Adornee = root
	e.label.TextColor3 = color
	e.label.Text = line1 .. "\n" .. line2
end

local function espUpdate()
	local me = hrp()
	local want = State.EspMob or State.EspBoss or State.EspPlayer or State.EspNpc or State.EspFruit or State.EspChest
	if not (me and want) then
		dropAll()
		Esp.count = {}
		return
	end
	local pos, range = me.Position, Config.EspRange
	local keep, glow = {}, {}
	local count = {mob = 0, boss = 0, player = 0, npc = 0, fruit = 0, chest = 0}
	local function consider(kind, inst, root, line1, ratio, maxRange)
		local d = (root.Position - pos).Magnitude
		if d > maxRange then return end
		count[kind] = count[kind] + 1
		if count[kind] > Config.EspMax then return end
		local line2 = string.format("%dm", math.floor(d))
		if ratio and State.EspHp then line2 = string.format("%d%% máu  ·  %s", math.floor(ratio * 100 + 0.5), line2) end
		espPut(keep, inst, root, line1, line2, ESP_COL[kind])
		glow[#glow + 1] = {inst = inst, color = ESP_COL[kind], d = d}
	end
	if State.EspMob or State.EspBoss then
		for m in pairs(mobs) do
			if alive(m) then
				local boss = isBoss(m)
				if (boss and State.EspBoss) or (not boss and State.EspMob) then
					local h = m:FindFirstChildOfClass("Humanoid")
					local ratio = (h and h.MaxHealth > 0) and (h.Health / h.MaxHealth) or nil
					local line1 = boss and ("BOSS  " .. m.Name) or string.format("%s  Cấp %s", m.Name, tostring(mobLevel(m) or "?"))
					consider(boss and "boss" or "mob", m, rootOf(m), line1, ratio, boss and range * 2 or range)
				end
			end
		end
	end
	if State.EspPlayer then
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= lp then
				local c = charOfPlayer(pl)
				local r = c and c:FindFirstChild("HumanoidRootPart")
				if r then
					local h = c:FindFirstChildOfClass("Humanoid")
					local lvObj = pl:FindFirstChild("Level")
					local lv = (lvObj and lvObj:IsA("ValueBase")) and lvObj.Value or "?"
					local ratio = (h and h.MaxHealth > 0) and (h.Health / h.MaxHealth) or nil
					consider("player", c, r, string.format("%s  Cấp %s", pl.DisplayName, tostring(lv)), ratio, range * 1.5)
				end
			end
		end
	end
	if State.EspNpc then
		if os.clock() - npcAt > 3 then refreshNpcCache() end
		for _, n in ipairs(npcCache) do
			if n.model.Parent and n.root.Parent then consider("npc", n.model, n.root, "NPC  " .. n.model.Name, nil, range) end
		end
	end
	if State.EspFruit then
		if not fruitCacheReady then buildFruitCache() end
		for node in pairs(fruitCandidates) do
			if node and node.Parent then
				local root = fruitRoot(node)
				if root then consider("fruit", node, root, "TRÁI  " .. node.Name, nil, range * 2) end
			end
		end
	end
	if State.EspChest then
		if not chestScanned then scanChests() end
		for node in pairs(chestSet) do
			if node and node.Parent then
				local root = node:IsA("BasePart") and node or rootOf(node) or node:FindFirstChildWhichIsA("BasePart", true)
				if root then consider("chest", node, root, "RƯƠNG  " .. node.Name, nil, range) end
			end
		end
	end
	local stale = {}
	for inst in pairs(espTags) do
		if not keep[inst] then stale[#stale + 1] = inst end
	end
	for _, inst in ipairs(stale) do dropTag(inst) end
	local gkeep = {}
	if State.EspGlow then
		table.sort(glow, function(a, b) return a.d < b.d end)
		for i = 1, math.min(#glow, 20) do
			local g = glow[i]
			gkeep[g.inst] = true
			local h = espHl[g.inst]
			if not h or not h.Parent then
				if h then pcall(function() h:Destroy() end) end
				h = mk("Highlight", {FillColor = g.color, OutlineColor = g.color, FillTransparency = 0.82, OutlineTransparency = 0.1,
					DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Adornee = g.inst}, gui)
				espHl[g.inst] = h
			end
		end
	end
	local gstale = {}
	for inst in pairs(espHl) do
		if not gkeep[inst] then gstale[#gstale + 1] = inst end
	end
	for _, inst in ipairs(gstale) do dropGlow(inst) end
	Esp.count = count
end
task.spawn(function()
	while Alive do
		pcall(espUpdate)
		task.wait(0.35)
	end
end)

-- ===== Cửa hàng: danh sách hàng đọc từ dữ liệu game + lệnh mua học từ lần mua tay =====
local Shop = {catalog = {}, learning = false, rec = {}, tpl = nil, tplText = "Chưa học cách mua", last = "chưa mua lần nào", scanned = false, scanInfo = "chưa quét"}
Run.shop = Shop
local SHOP_MOD = {"shop", "store", "item", "product", "merchant", "weapon", "sword", "gun", "fruit", "accessor", "style", "stock"}
local PRICE_KEYS = {price = true, cost = true, beli = true, fragments = true, robux = true, gems = true, money = true, gold = true, coins = true, cash = true}
local BUY_WORDS = {"buy", "purchase", "shop", "store"}
local SPAM = {SkillState = true, FX = true, ShowDamageCounter = true, ShowDamage = true, ShowDamage1 = true, ShowDamageCombat = true,
	ShowDamageDark = true, GeppoEffect = true, DashEffectEvent = true, ToolEvents = true}

local function serShort(v, d)
	local t = typeof(v)
	if t == "string" then return '"' .. string.sub(v, 1, 40) .. '"' end
	if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
	if t == "Instance" then return "<" .. v.Name .. ">" end
	if t == "table" then
		if d >= 2 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 6 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. serShort(x, d + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. t .. ">"
end
local function argsText(args, n)
	local parts = {}
	for i = 1, n do parts[i] = serShort(args[i], 0) end
	return table.concat(parts, ", ")
end

function Shop.scan()
	local out, seen, n = {}, {}, 0
	local function walk(t, cat, key, depth)
		if depth > 5 or n > 600 or seen[t] then return end
		seen[t] = true
		local price, cur
		for k, v in pairs(t) do
			if type(k) == "string" and type(v) == "number" and PRICE_KEYS[string.lower(k)] then
				price, cur = v, k
				break
			end
		end
		if price then
			local name = (type(t.Name) == "string" and t.Name) or (type(t.DisplayName) == "string" and t.DisplayName) or (type(key) == "string" and key) or nil
			if name then
				n = n + 1
				out[#out + 1] = {name = name, key = (type(key) == "string") and key or name, price = price, cur = cur, cat = cat}
			end
		end
		for k, v in pairs(t) do
			if type(v) == "table" then walk(v, cat, k, depth + 1) end
		end
	end
	local modules = 0
	for _, inst in ipairs(RS:GetDescendants()) do
		if inst:IsA("ModuleScript") then
			local nm = string.lower(inst.Name)
			for _, kw in ipairs(SHOP_MOD) do
				if string.find(nm, kw, 1, true) then
					modules = modules + 1
					local ok, data = pcall(require, inst)
					if ok and type(data) == "table" then walk(data, inst.Name, inst.Name, 0) end
					break
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.cat ~= b.cat then return a.cat < b.cat end
		if a.price ~= b.price then return a.price < b.price end
		return a.name < b.name
	end)
	Shop.catalog, Shop.scanned = out, true
	Shop.scanInfo = string.format("đã đọc %d module dữ liệu, tìm được %d món có giá", modules, #out)
	return #out
end

if hookmetamethod and getnamecallmethod then
	local oldShop
	oldShop = hookmetamethod(game, "__namecall", function(self, ...)
		if Shop.learning and Alive and typeof(self) == "Instance" then
			local method = getnamecallmethod()
			if (method == "FireServer" or method == "InvokeServer") and not (checkcaller and checkcaller()) then
				local okn, nm = pcall(function() return self.Name end)
				local okp, parent = pcall(function() return self.Parent end)
				if okn and okp and not SPAM[nm] and not (parent and parent:IsA("Tool")) then
					local pk = table.pack(...)
					Shop.rec[#Shop.rec + 1] = {remote = self, method = method, args = pk, n = pk.n}
					if #Shop.rec > 40 then table.remove(Shop.rec, 1) end
				end
			end
		end
		return oldShop(self, ...)
	end)
end

function Shop.startLearn()
	Shop.rec = {}
	Shop.learning = true
	Shop.tplText = "Đang học: hãy mua 1 món bằng tay trong game, rồi tắt 'Học cách mua'"
	local mine = Shop.rec
	task.delay(120, function()
		if Shop.learning and Shop.rec == mine then Shop.finishLearn() end
	end)
end

local function collect(args, n)
	local out = {}
	local function walk(t, path, depth)
		for k, v in pairs(t) do
			local p = table.clone(path)
			p[#p + 1] = k
			if type(v) == "string" then
				out[#out + 1] = {path = p, value = v}
			elseif type(v) == "table" and depth < 3 then
				walk(v, p, depth + 1)
			end
		end
	end
	local top = {}
	for i = 1, n do top[i] = args[i] end
	walk(top, {}, 0)
	return out
end

function Shop.finishLearn()
	Shop.learning = false
	local rec = Shop.rec
	local pick
	for _, r in ipairs(rec) do
		local blob = string.lower(r.remote.Name .. " " .. argsText(r.args, r.n))
		for _, kw in ipairs(BUY_WORDS) do
			if string.find(blob, kw, 1, true) then
				pick = r
				break
			end
		end
		if pick then break end
	end
	if not pick and #rec > 0 and #rec <= 3 then pick = rec[#rec] end
	if not pick then
		Shop.tpl = nil
		Shop.tplText = (#rec == 0) and "Chưa bắt được lệnh nào: bật 'Học cách mua' rồi mua 1 món bằng tay"
			or string.format("Bắt được %d lệnh nhưng không lệnh nào giống lệnh mua, thử học lại chỉ với 1 lần mua", #rec)
		return false
	end
	local byName, byKey = {}, {}
	for _, it in ipairs(Shop.catalog) do
		byName[string.lower(it.name)] = it
		byKey[string.lower(it.key)] = it
	end
	local strings = collect(pick.args, pick.n)
	local chosen, field, matched
	for _, s in ipairs(strings) do
		local low = string.lower(s.value)
		if byKey[low] then
			chosen, field, matched = s, "key", true
			break
		end
		if byName[low] then
			chosen, field, matched = s, "name", true
			break
		end
	end
	if not chosen and #strings > 0 then chosen, field, matched = strings[#strings], "key", false end
	local copy = {}
	for i = 1, pick.n do copy[i] = deepCopy(pick.args[i]) end
	Shop.tpl = {remote = pick.remote, method = pick.method, args = copy, n = pick.n, path = chosen and chosen.path or nil, field = field}
	local head = string.format("%s:%s(%s)", pick.remote.Name, pick.method, argsText(pick.args, pick.n))
	if not chosen then
		Shop.tplText = "Đã học " .. head .. "\nLệnh này không có tên món dạng chữ để thay (có thể dùng mã số), chưa mua được món khác"
	else
		Shop.tplText = string.format("Đã học %s\nTham số món hàng: \"%s\" (%s)", head, chosen.value, matched and "khớp danh sách hàng" or "đoán theo chuỗi cuối, chưa kiểm chứng")
	end
	return true
end

function Shop.buy(item)
	local t = Shop.tpl
	if not t then return false, "Chưa học cách mua: bật 'Học cách mua' rồi mua 1 món bằng tay" end
	if not t.path then return false, "Lệnh đã học không có tên món để thay" end
	if not (t.remote and t.remote.Parent) then return false, "Remote mua không còn tồn tại" end
	local args = {}
	for i = 1, t.n do args[i] = deepCopy(t.args[i]) end
	local cur = args
	for i = 1, #t.path - 1 do
		cur = cur[t.path[i]]
		if type(cur) ~= "table" then return false, "Cấu trúc lệnh đã đổi" end
	end
	cur[t.path[#t.path]] = item[t.field] or item.key
	local ok, res = pcall(function()
		if t.method == "InvokeServer" then return t.remote:InvokeServer(table.unpack(args, 1, t.n)) end
		t.remote:FireServer(table.unpack(args, 1, t.n))
		return "đã gửi"
	end)
	Shop.last = ok and ("Mua " .. item.name .. ": phản hồi " .. serShort(res, 0)) or ("Lỗi: " .. tostring(res))
	return ok, Shop.last
end

end) if not ok then warn("[Cày Tuyết] frostfarm_ext2.lua lỗi chạy: " .. tostring(e)) end end)()
