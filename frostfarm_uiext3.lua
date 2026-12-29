;(function() local ok, e = pcall(function()
-- Frost Farm UI EXT3: mục cài đặt cho giao diện Liquid Glass, đòn đánh nhanh và bảo vệ v2.
-- Chạy trong phạm vi hàm UI, sau uiext2. Toàn bộ nằm trong pcall để lỗi ở đây không làm gãy menu.
local function sec3(p, text)
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(4, 14), Position = UDim2.fromOffset(2, 8), BorderSizePixel = 0, ZIndex = 34}, row), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 2), Size = UDim2.new(1, -14, 1, -2), Font = FONT_BOLD, TextSize = 12,
		TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = text, ZIndex = 34}, row)
end

local rapidBox, guardBox2, heatBar, heatFill
local themeDd, glassSlider, pillSlider

local okUi3, errUi3 = pcall(function()
	-- ===== Tab Cày Quái: đổi vũ khí siêu nhanh =====
	sec3(pFarm, "ĐỔI VŨ KHÍ SIÊU NHANH")
	toggle(pFarm, "Đổi vũ khí siêu nhanh", function() return State.RapidSwitch end, function(v) State.RapidSwitch = v end,
		"Rút/đổi vũ khí liên tục để đòn hồi ngay, tăng tốc đánh")
	dropdown(pFarm, "Kiểu đổi", function()
		return {{label = "Đổi qua lại nhiều vũ khí", value = "Đổi qua lại nhiều vũ khí"}, {label = "Rút ra rồi đánh lại 1 vũ khí", value = "Rút ra rồi đánh lại 1 vũ khí"}}
	end, function()
		return Config.RapidMode == "flip" and "Rút ra rồi đánh lại 1 vũ khí" or "Đổi qua lại nhiều vũ khí"
	end, function(v)
		Config.RapidMode = (v == "Rút ra rồi đánh lại 1 vũ khí") and "flip" or "swap"
	end)
	slider(pFarm, "Nhịp đổi vũ khí", 4, 40, 1, function() return Config.RapidRate end, function(v) Config.RapidRate = v end, "%d lần/giây")
	rapidBox = infoBox(pFarm, 30)

	-- ===== Tab Cài Đặt: giao diện =====
	sec3(pMisc, "LIQUID GLASS")
	themeDd = dropdown(pMisc, "Chủ đề màu", function()
		local arr = {}
		for _, name in ipairs(THEME_ORDER) do arr[#arr + 1] = {label = name, value = name} end
		return arr
	end, function() return Config.Theme end, function(v)
		setTheme(v)
		toast("Đã đổi chủ đề: " .. tostring(v))
	end)
	glassSlider = slider(pMisc, "Độ đặc của kính", 0.30, 0.95, 0.01, function() return Config.Glass end, function(v)
		Config.Glass = v
		applyGlass()
	end, pct)
	pillSlider = slider(pMisc, "Cỡ nút nổi", 0.80, 1.30, 0.05, function() return Config.PillScale end, function(v)
		Config.PillScale = v
		applyPillScale()
	end, "x%.2f")
	toggle(pMisc, "Chuyển động giao diện", function() return State.Motion end, function(v) State.Motion = v end, "Tắt để menu nhẹ hơn trên máy yếu")
	toggle(pMisc, "Nút nổi tự hít mép", function() return State.AutoSnap end, function(v) State.AutoSnap = v end)
	toggle(pMisc, "Hiện nút nổi", function() return State.PillVisible end, function(v)
		State.PillVisible = v
		applyPillVisible()
	end, "Tắt thì mở menu bằng phím bên dưới")
	button(pMisc, "Phím mở/thu menu: " .. tostring(Config.Keybind) .. "  (bấm để đổi)", function(b)
		if Run._capKey then return end
		Run._capKey = true
		setKeyCapture(true)
		b.Text = "Hãy nhấn phím muốn dùng..."
		local conn = UIS.InputBegan:Connect(function(i)
			if i.UserType ~= Enum.UserInputType.Keyboard then return end
			if conn then pcall(function() conn:Disconnect() end) end
			conn = nil
			Run._capKey = false
			setKeyCapture(false)
			local name = i.KeyCode and i.KeyCode.Name or nil
			if name and Enum.KeyCode[name] then
				bindToggleKey(name)
				toast("Đã đổi phím mở menu thành " .. name)
			end
			if b.Parent then b.Text = "Phím mở/thu menu: " .. tostring(Config.Keybind) .. "  (bấm để đổi)" end
		end)
	end)
	button(pMisc, "Trả giao diện về mặc định", function()
		Config.Glass, Config.PillScale, Config.Keybind = 0.62, 1, "RightShift"
		State.Motion, State.AutoSnap, State.PillVisible = true, true, true
		setTheme("Aurora")
		applyGlass()
		applyPillScale()
		applyPillVisible()
		if themeDd then themeDd.update() end   -- chưa đổi được chữ hiển thị nếu khác, vẫn áp chủ đề
		if glassSlider then glassSlider.render() end
		if pillSlider then pillSlider.render() end
		toast("Đã trả giao diện về mặc định")
	end)

	-- ===== Tab Cài Đặt: bảo vệ v2 =====
	sec3(pMisc, "BẢO VỆ V2 · ẨN THÂN")
	toggle(pMisc, "Chỉ số nghi vấn (ẩn thân)", function() return State.Stealth end, function(v) State.Stealth = v end,
		"Bị nghi ngờ thì tự giãn nhịp đánh, giảm nguy cơ bị khoá")
	toggle(pMisc, "Tạm ẩn khi nghi vấn cao", function() return State.ShadowPause end, function(v) State.ShadowPause = v end,
		"Ngưỡng 80%: dừng cày 22-40 giây rồi tự cày lại")
	toggle(pMisc, "Nghỉ tay giả người", function() return State.Humanize end, function(v) State.Humanize = v end,
		"Thỉnh thoảng nghỉ 0,35-1,25 giây sau vài chục đòn cho giống người chơi")
	guardBox2 = infoBox(pMisc, 62)
	local heatTrack = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, 0, 0, 6), BorderSizePixel = 0, LayoutOrder = pMisc:next(), ZIndex = 33}, pMisc.frame), 3)
	heatFill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 34}, heatTrack), 3)

	-- ===== Tab Cài Đặt: hiệu năng =====
	sec3(pMisc, "TỰ CANH HIỆU NĂNG")
	toggle(pMisc, "Tự giảm đồ họa khi FPS thấp", function() return State.AutoLag end, function(v) State.AutoLag = v end,
		"FPS dưới ngưỡng 3 giây liên tiếp: tắt tuyết, giảm đồ họa; ổn định lại thì trả về")
	toggle(pMisc, "Tắt 3D khi FPS rất thấp", function() return State.DeepLag end, function(v) State.DeepLag = v end,
		"FPS vẫn thấp sau khi giảm đồ họa: tạm tắt hình ảnh 3D, menu vẫn hiện")
	slider(pMisc, "Ngưỡng FPS thấp", 10, 40, 1, function() return Config.LagFps end, function(v) Config.LagFps = v end, "%d FPS")
end)
if not okUi3 then warn("[Cày Tuyết] lỗi dựng mục Liquid Glass: " .. tostring(errUi3)) end

task.spawn(function()
	while Alive do
		task.wait(0.5)
		pcall(function()
			if rapidBox and rapidBox.Parent then
				local r = Run.rapid
				rapidBox.Text = r and string.format("Vũ khí: %d  |  Đã đổi: %d  |  Đòn: %d\n%s", r.tools or 0, r.swaps or 0, r.hits or 0, tostring(r.note)) or "Thiếu phần mở rộng"
			end
			if guardBox2 and guardBox2.Parent then
				local s, g = Run.stealth, Run.guard
				local g2 = Run.guard2
				local p2 = Run.perf
				if s then
					guardBox2.Text = string.format("Nhiệt nghi vấn: %d%%  |  Chế độ: %s  |  Nghỉ tay: %d\nChặn: %d (kick %d, report %d, dịch chuyển %d)\n%s\n%s",
						math.floor(s.heat or 0), tostring(s.mode), (s.rests or 0),
						g and (g.blocked or 0) or 0, g2 and (g2.kickSeen or 0) or 0, g2 and (g2.reports or 0) or 0, g2 and (g2.tpHits or 0) or 0,
						s.last or "", p2 and p2.last or "")
				end
			end
			if heatFill and heatFill.Parent then
				local s = Run.stealth
				heatFill.Size = UDim2.fromScale(math.clamp(((s and s.heat or 0) / 100), 0, 1), 1)
				heatFill.BackgroundColor3 = (s and (s.heat or 0) >= 80) and C.red or C.accent
			end
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] uiext3 lỗi chạy: " .. tostring(e)) end end)()
