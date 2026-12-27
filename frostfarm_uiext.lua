-- Frost Farm UI EXT v2 (Aurora): dựng lại các tab gọn gàng, Việt hoá, avatar, bảng màu sáng.
-- Chạy trong phạm vi hàm UI. CHƯA CHẠY THỬ trong game. Mỗi tab dựng trong pcall riêng: lỗi ở tab nào in cảnh báo tab đó.
local function safe(label, fn)
	local ok, err = pcall(fn)
	if not ok then warn("[Cày Tuyết] lỗi dựng " .. label .. ": " .. tostring(err)) end
end
local function wipe(p)
	for _, c in ipairs(p.frame:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	p.order = 0
end
local function fmtNum(n)
	local s = tostring(math.floor(n))
	local out = string.gsub(string.reverse(s), "(%d%d%d)", "%1,")
	out = string.reverse(out)
	if string.sub(out, 1, 1) == "," then out = string.sub(out, 2) end
	return out
end

local farmBox, espBox, shopBox

-- ===== Tab Cày Quái =====
safe("tab Cày Quái", function()
	if Config.Mode == "Around" then Config.Mode = "Level" end
	wipe(pFarm)
	farmBox = infoBox(pFarm, 96)
	section(pFarm, "TỰ ĐỘNG CÀY")
	toggle(pFarm, "Tự động cày quái", function() return State.Farm end, function(v)
		State.Farm = v
		if v then currentType = nil else setStatus("Tắt") end
	end, "Tự chọn quái theo cấp, đủ cấp thì tự qua đảo")
	toggle(pFarm, "Tự nhận nhiệm vụ", function() return State.Quest end, function(v) State.Quest = v end, "Bay tới NPC, nhận xong mới đi đánh")
	local targetMap = {}
	local AUTO_LABEL = "Tự động theo cấp"
	dropdown(pFarm, "Mục tiêu", function()
		targetMap = {[AUTO_LABEL] = {mode = "Level"}}
		local arr = {{label = AUTO_LABEL, value = AUTO_LABEL}}
		local list, bosses = {}, {}
		for name, k in pairs(Known) do
			if k.boss then bosses[#bosses + 1] = name else list[#list + 1] = {name = name, lv = k.level or 0} end
		end
		table.sort(list, function(a, b) return a.lv < b.lv end)
		table.sort(bosses)
		for _, m in ipairs(list) do
			local label = string.format("%s (Cấp %s)", m.name, tostring(m.lv))
			targetMap[label] = {mode = "Manual", name = m.name}
			arr[#arr + 1] = {label = label, value = label}
		end
		for _, b in ipairs(bosses) do
			local label = "Boss: " .. b
			targetMap[label] = {mode = "Boss", name = b}
			arr[#arr + 1] = {label = label, value = label}
		end
		return arr
	end, function()
		if Config.Mode == "Manual" and Config.TargetName then
			local k = Known[Config.TargetName]
			return string.format("%s (Cấp %s)", Config.TargetName, tostring(k and k.level or 0))
		elseif Config.Mode == "Boss" and Config.BossName then
			return "Boss: " .. Config.BossName
		end
		return AUTO_LABEL
	end, function(v)
		local e = targetMap[v]
		if not e then return end
		Config.Mode = e.mode
		if e.mode == "Manual" then Config.TargetName = e.name elseif e.mode == "Boss" then Config.BossName = e.name end
		currentType = nil
	end)
	section(pFarm, "GOM QUÁI")
	toggle(pFarm, "Gom quái thành cụm", function() return State.Bring end, function(v)
		State.Bring = v
		if v and not isnetworkowner then toast("Executor không có isnetworkowner: chỉ đứng lệch về tâm cụm, không kéo được quái") end
	end, "Kéo quái về một chỗ để đánh cả cụm cùng lúc")
	section(pFarm, "DI CHUYỂN")
	slider(pFarm, "Tốc độ bay", 100, 1000, 50, function() return Config.FlySpeed end, function(v)
		Config.FlySpeed = v
		if Run.fly then Run.fly.scale = 1 end
	end, "%d studs/giây")
	slider(pFarm, "Độ cao đứng trên quái", 6, 16, 0.5, function() return Config.FarmHeight end, function(v) Config.FarmHeight = v end, "%.1f studs")
	section(pFarm, "CHIẾN ĐẤU")
	toggle(pFarm, "Đòn siêu nhanh", function() return State.Turbo end, function(v)
		State.Turbo = v
		Run.pace = 1
	end, "Thử nhanh hơn thời gian hồi, tự lùi khi trượt")
	toggle(pFarm, "Giảm tiếng đánh", function() return State.QuietCombat end, function(v) State.QuietCombat = v end, "Tắt âm thanh đòn đánh, va chạm và tiếng quái")
end)

-- ===== Tab Định Vị (ESP) =====
safe("tab Định Vị", function()
	wipe(pFruit)
	espBox = infoBox(pFruit, 56)
	section(pFruit, "ĐỐI TƯỢNG HIỆN THỊ")
	toggle(pFruit, "Quái thường", function() return State.EspMob end, function(v) State.EspMob = v end, "Tên, cấp, máu, khoảng cách")
	toggle(pFruit, "Boss", function() return State.EspBoss end, function(v) State.EspBoss = v end, "Thấy từ xa gấp đôi tầm nhìn")
	toggle(pFruit, "Người chơi", function() return State.EspPlayer end, function(v) State.EspPlayer = v end, "Tên, cấp, máu, khoảng cách")
	toggle(pFruit, "NPC", function() return State.EspNpc end, function(v) State.EspNpc = v end, "Đánh dấu NPC đang được tải")
	toggle(pFruit, "Trái cây", function() return State.EspFruit end, function(v) State.EspFruit = v end, "Vật có tên hoặc thuộc tính Fruit")
	toggle(pFruit, "Rương", function() return State.EspChest end, function(v) State.EspChest = v end, "Nhận theo tên chứa chest/rương, chưa kiểm chứng")
	section(pFruit, "KIỂU HIỂN THỊ")
	toggle(pFruit, "Hiện phần trăm máu", function() return State.EspHp end, function(v) State.EspHp = v end)
	toggle(pFruit, "Viền sáng mục tiêu gần", function() return State.EspGlow end, function(v) State.EspGlow = v end, "Tối đa 20 mục tiêu gần nhất")
	slider(pFruit, "Tầm nhìn", 100, 3000, 50, function() return Config.EspRange end, function(v) Config.EspRange = v end, "%d studs")
end)

-- ===== Tab Di Chuyển (gọn: chọn nhóm rồi chỉ hiện danh sách nhóm đó) =====
safe("tab Di Chuyển", function()
	wipe(pTp)
	local teleCat = "Vùng quái"
	dropdown(pTp, "Điểm đến", function()
		return {{label = "Vùng quái", value = "Vùng quái"}, {label = "NPC", value = "NPC"}, {label = "Người chơi", value = "Người chơi"},
			{label = "Bản đồ", value = "Bản đồ"}, {label = "Xem camera", value = "Xem camera"}}
	end, function() return teleCat end, function(v)
		teleCat = v
		rebuildTeleport()
	end)
	toggle(pTp, "Lướt 1 giây thay vì tức thì", function() return Config.TeleportMode == "glide" end, function(v)
		Config.TeleportMode = v and "glide" or "instant"
	end, "Ít bị server kéo lại hơn")
	local tpList = makeList(pTp)
	function rebuildTeleport()
		tpList.clear()
		local function go(getDest)
			task.spawn(function()
				local d = getDest()
				if not d then toast("Không xác định được điểm đến") return end
				toast(reach(d) and "Đã tới nơi" or "Thất bại hoặc server kéo lại")
			end)
		end
		if teleCat == "Vùng quái" then
			for _, z in ipairs(buildZones()) do
				local label = string.gsub(z.label, "Lv ", "Cấp ")
				tpList.item(label, function() go(function() return groundPos(z.center, 40, 150) end) end)
			end
		elseif teleCat == "NPC" then
			if NPCFolder then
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
		elseif teleCat == "Bản đồ" then
			if MapFolder then
				for _, c in ipairs(MapFolder:GetChildren()) do
					if c:IsA("Model") or c:IsA("BasePart") then
						tpList.item(c.Name, function() go(function() return groundPos(c:GetPivot().Position, 300, 1500) end) end)
					end
				end
			end
		else
			local others = {}
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= lp then others[#others + 1] = pl end
			end
			table.sort(others, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
			if teleCat == "Xem camera" then tpList.item("Dừng xem, trả camera về mình", function() spectate(nil) end) end
			for _, pl in ipairs(others) do
				local lv = pl:FindFirstChild("Level")
				local text = string.format("%s (@%s)  Cấp %s", pl.DisplayName, pl.Name, tostring(lv and lv.Value or "?"))
				if teleCat == "Xem camera" then
					tpList.item("Xem: " .. text, function() spectate(pl) end)
				else
					tpList.item(text, function() task.spawn(tpToPlayer, pl) end)
				end
			end
			if #others == 0 then tpList.item("Không có người chơi khác trong server", function() end) end
		end
	end
	rebuildTeleport()
end)

-- ===== Tab Cửa Hàng: mua trực tiếp bằng lệnh đã học, bấm 2 lần để xác nhận =====
safe("tab Cửa Hàng", function()
	wipe(pShop)
	local Shop = Run.shop
	if not Shop then error("thiếu phần mở rộng cửa hàng (frostfarm_ext2)") end
	local shopCat, pending = "Tất cả", nil
	shopBox = infoBox(pShop, 72)
	section(pShop, "HỌC CÁCH MUA")
	toggle(pShop, "Học cách mua", function() return Shop.learning end, function(v)
		if v then Shop.startLearn() else Shop.finishLearn() end
	end, "Bật, tự mua 1 món bằng tay trong game, rồi tắt")
	section(pShop, "HÀNG HÓA")
	local shopList
	dropdown(pShop, "Nhóm hàng", function()
		local arr, seen = {{label = "Tất cả", value = "Tất cả"}}, {}
		for _, it in ipairs(Shop.catalog) do
			if not seen[it.cat] then
				seen[it.cat] = true
				arr[#arr + 1] = {label = it.cat, value = it.cat}
			end
		end
		return arr
	end, function() return shopCat end, function(v)
		shopCat = v
		rebuildShop()
	end)
	button(pShop, "Quét lại danh sách hàng", function()
		task.spawn(function()
			Shop.scan()
			rebuildShop()
		end)
	end)
	shopList = makeList(pShop)
	function rebuildShop()
		shopList.clear()
		pending = nil
		if not Shop.scanned then
			task.spawn(function()
				pcall(Shop.scan)
				rebuildShop()
			end)
			shopList.item("Đang đọc danh sách hàng...", function() end)
			return
		end
		local shown = 0
		for _, it in ipairs(Shop.catalog) do
			if (shopCat == "Tất cả" or it.cat == shopCat) and shown < 120 then
				shown = shown + 1
				shopList.item(string.format("%s  •  %s %s", it.name, fmtNum(it.price), it.cur), function()
					local now = os.clock()
					if pending and pending.item == it and now - pending.t < 3 then
						pending = nil
						task.spawn(function()
							local _, msg = Shop.buy(it)
							toast(msg)
						end)
					else
						pending = {item = it, t = now}
						toast("Bấm lần nữa trong 3 giây để mua " .. it.name)
					end
				end)
			end
		end
		if shown == 0 then shopList.item("Chưa tìm thấy hàng có giá trong dữ liệu game", function() end) end
	end
	rebuildShop()
end)

-- ===== Tab Cài Đặt (đã bỏ Lưu/Nạp cấu hình và Vào lại server) =====
safe("tab Cài Đặt", function()
	wipe(pMisc)
	section(pMisc, "HIỆU NĂNG")
	toggle(pMisc, "Tắt hình ảnh 3D", function() return State.NoRender end, function(v)
		State.NoRender = v
		applyRender(v)
	end, "Ẩn thế giới 3D, menu vẫn hiện")
	toggle(pMisc, "Giảm đồ họa", function() return State.LowGfx end, function(v)
		State.LowGfx = v
		setLowGfx(v)
	end, "Giảm hạt, bóng và hiệu ứng hậu kỳ")
	toggle(pMisc, "Ẩn hiệu ứng đòn và số sát thương", function() return State.HideFx end, function(v)
		State.HideFx = v
		if v then sweepSpam() end
	end)
	slider(pMisc, "Giới hạn khung hình (0 = mặc định)", 0, 120, 5, function() return Config.FpsCap end, function(v)
		Config.FpsCap = v
		applyFpsCap(v)
	end)
	section(pMisc, "GIAO DIỆN")
	slider(pMisc, "Cỡ menu", 0.6, 1.2, 0.05, function() return Config.UIScale end, function(v)
		Config.UIScale = v
		applyUIScale()
	end, "x%.2f")
	toggle(pMisc, "Tuyết rơi trên menu", function() return State.Snow end, function(v) State.Snow = v end)
	section(pMisc, "BẢO VỆ")
	toggle(pMisc, "Chặn lệnh Kick từ client", function() return State.AntiKick end, function(v) State.AntiKick = v end, "Server kick thì không chặn được")
	section(pMisc, "CÔNG CỤ")
	button(pMisc, "Chẩn đoán và sao chép", function()
		Run.diag = diagText()
		if setclipboard then
			pcall(setclipboard, Run.diag)
			toast("Đã sao chép chẩn đoán")
		else
			toast("Executor không có setclipboard")
		end
	end)
	button(pMisc, "Gỡ script", function()
		if env.FrostFarmUnload then env.FrostFarmUnload() end
	end)
end)

-- ===== Nhãn tab, tiêu đề, nút bật/tắt bằng tiếng Việt =====
local TAB_VN = {Farm = "Cày Quái", Shop = "Cửa Hàng", ["Fruit/ESP"] = "Định Vị", Tele = "Di Chuyển", ["Cài đặt"] = "Cài Đặt"}
for key, vn in pairs(TAB_VN) do
	local t = tabs[key]
	if t then
		t.lbl.Text = vn
		t.lbl.TextTruncate = Enum.TextTruncate.AtEnd
	end
end
paneTitle:GetPropertyChangedSignal("Text"):Connect(function()
	local vn = TAB_VN[paneTitle.Text]
	if vn then paneTitle.Text = vn end
end)
paneTitle.Text = TAB_VN[paneTitle.Text] or paneTitle.Text
pillStat:GetPropertyChangedSignal("Text"):Connect(function()
	if pillStat.Text == "FARM" then pillStat.Text = "CÀY" elseif pillStat.Text == "OFF" then pillStat.Text = "TẮT" end
end)
pillSub:GetPropertyChangedSignal("Text"):Connect(function()
	if string.find(pillSub.Text, "Lv ", 1, true) then pillSub.Text = string.gsub(pillSub.Text, "Lv ", "Cấp ") end
end)
local VIET = {["Frost Farm"] = "Cày Tuyết", ["FROST FARM"] = "CÀY TUYẾT"}
for _, d in ipairs(gui:GetDescendants()) do
	if d:IsA("TextLabel") or d:IsA("TextButton") then
		local vn = VIET[d.Text]
		if vn then d.Text = vn end
	end
end

-- ===== Làm sáng các gradient cứng màu tối (chạy SAU khi dựng tab mới) =====
local function lift(c) return c:Lerp(Color3.fromRGB(112, 152, 232), 0.55) end
for _, g in ipairs(gui:GetDescendants()) do
	if g:IsA("UIGradient") then
		local nk = {}
		for i, k in ipairs(g.Color.Keypoints) do nk[i] = ColorSequenceKeypoint.new(k.Time, lift(k.Value)) end
		g.Color = ColorSequence.new(nk)
	end
end
T.ddBg = lift(T.ddBg)
T.pill = lift(T.pill)
pill.BackgroundColor3 = T.pill

-- Avatar người chơi trên nút bật/tắt: thử lại bằng rbxthumb nếu GetUserThumbnailAsync không trả ảnh
local av = gui:FindFirstChild("ProfileAvatar", true)
if av and av:IsA("ImageLabel") then
	task.spawn(function()
		task.wait(2)
		if av.Parent and av.Image == "" then
			av.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", lp.UserId)
		end
	end)
end

-- ===== Vòng cập nhật chữ (0.3 giây, chỉ khi menu đang mở) =====
task.spawn(function()
	while Alive do
		task.wait(0.3)
		pcall(function()
			if not win.Visible then return end
			if farmBox and farmBox.Parent then
				local b = Run.bring
				local f = Run.fly
				local status = (string.gsub(Run.status, "Lv", "Cấp"))
				farmBox.Text = string.format("%s\nNhiệm vụ: %s\nCấp %d  |  Đã hạ %d  |  Sát thương/giây %d  |  Khung hình/giây %d\nBay %d studs/giây  |  Trúng %d%%  |  Nhịp đòn %.2fs\nGom quái: %d/%d con  |  không có quyền: %d",
					status, Q.last, myLevel(), Run.kills, math.floor(currentDps()), math.floor(fpsAvg),
					math.floor(math.clamp(Config.FlySpeed * (f and f.scale or 1), 120, 1000)), hitRate(), Run.attackGap or Config.AttackInterval,
					b.moved + b.held, b.cand, b.notOwned)
			end
			if espBox and espBox.Parent and Run.esp then
				local c = Run.esp.count
				espBox.Text = string.format("Trong tầm nhìn:\nQuái %d  |  Boss %d  |  Người chơi %d\nNPC %d  |  Trái cây %d  |  Rương %d",
					c.mob or 0, c.boss or 0, c.player or 0, c.npc or 0, c.fruit or 0, c.chest or 0)
			end
			if shopBox and shopBox.Parent and Run.shop then
				local s = Run.shop
				shopBox.Text = string.format("%s\nDanh sách hàng: %s\nLần mua gần nhất: %s", s.tplText, s.scanInfo, s.last)
			end
		end)
	end
end)
