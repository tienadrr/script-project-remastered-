;(function() local ok, e = pcall(function()
-- Frost Farm UI EXT4: điều khiển cho EXT9 (nhận quest từ xa, đánh xa nhiều mục tiêu, khiên v3).
-- Chạy trong phạm vi hàm UI, sau uiext3. Thiếu frostfarm_ext9.lua thì tự bỏ qua, không làm gãy menu. CHƯA CHẠY THỬ trong game.
if not (Run.aura and Run.rquest and Run.guard3) then
	warn("[Cày Tuyết] uiext4: thiếu frostfarm_ext9.lua, bỏ qua mục Đánh xa / Khiên v3")
	return
end
local function sec4(p, text)
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(4, 14), Position = UDim2.fromOffset(2, 8), BorderSizePixel = 0, ZIndex = 34}, row), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 2), Size = UDim2.new(1, -14, 1, -2), Font = FONT_BOLD, TextSize = 12,
		TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = text, ZIndex = 34}, row)
end

local rqBox, auraBox, g3Box, g3ScriptBox
local okUi, errUi = pcall(function()
	-- ===== Tab Cày Quái =====
	sec4(pFarm, "NHẬN QUEST TỪ XA & ĐÁNH XA")
	toggle(pFarm, "Nhận nhiệm vụ từ xa", function() return State.RemoteQuest end, function(v) State.RemoteQuest = v end,
		"Gửi lệnh nhận quest ngay tại chỗ; server từ chối thì tự đi bộ tới NPC như cũ")
	rqBox = infoBox(pFarm, 30)
	toggle(pFarm, "Đánh xa nhiều mục tiêu", function() return State.Aura end, function(v) State.Aura = v end,
		"Phát lại đòn đã học cho nhiều quái trong tầm; cần học đòn ở mục Đòn đánh nhanh")
	toggle(pFarm, "Chỉ đánh loại quái đang cày", function() return State.AuraOnlyType end, function(v) State.AuraOnlyType = v end,
		"Tắt thì đánh cả quái khác trong tầm, dễ kéo thêm quái")
	slider(pFarm, "Tầm đánh xa tối đa", 10, 150, 5, function() return Config.AuraRange end, function(v) Config.AuraRange = v end, "%d studs")
	slider(pFarm, "Nhịp đánh xa", 1, 15, 1, function() return Config.AuraRate end, function(v) Config.AuraRate = v end, "%d lượt/giây")
	slider(pFarm, "Mục tiêu mỗi lượt", 1, 8, 1, function() return Config.AuraMax end, function(v) Config.AuraMax = v end, "%d quái")
	auraBox = infoBox(pFarm, 54)

	-- ===== Tab Cài Đặt =====
	sec4(pMisc, "KHIÊN V3")
	toggle(pMisc, "Khiên v3", function() return State.GuardV3 end, function(v) State.GuardV3 = v end,
		"Chặn Destroy lên người chơi và các remote trong danh sách chặn (mặc định rỗng)")
	toggle(pMisc, "Thống kê remote do game gọi", function() return State.Census end, function(v) State.Census = v end,
		"Để tìm đúng remote chống gian lận bằng dữ liệu thật; không chặn gì")
	g3Box = infoBox(pMisc, 54)
	g3ScriptBox = infoBox(pMisc, 30)
end)
if not okUi then warn("[Cày Tuyết] lỗi dựng mục Đánh xa / Khiên v3: " .. tostring(errUi)) end

task.spawn(function()
	while Alive do
		task.wait(0.5)
		pcall(function()
			if rqBox and rqBox.Parent then
				local r = Run.rquest
				rqBox.Text = string.format("Gửi %d  |  Nhận được %d  |  Bị từ chối %d\n%s", r.sent, r.accepted, r.refused, r.last)
			end
			if auraBox and auraBox.Parent then auraBox.Text = Run.aura.text() end
			if g3Box and g3Box.Parent then g3Box.Text = Run.guard3.text() end
			if g3ScriptBox and g3ScriptBox.Parent then g3ScriptBox.Text = Run.guard3.scriptsText() end
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] uiext4 lỗi chạy: " .. tostring(e)) end end)()
