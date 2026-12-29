;(function() local ok, e = pcall(function()
-- Frost Farm UI EXT2: mục TỰ ĐỘNG ở cuối tab Cày Quái (gom về điểm spawn, Haki). CHƯA CHẠY THỬ trong game.
-- Chạy trong phạm vi hàm UI, sau uiext.
local function sec2(p, text)
	local row = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(4, 14), Position = UDim2.fromOffset(2, 8), BorderSizePixel = 0, ZIndex = 34}, row), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 2), Size = UDim2.new(1, -14, 1, -2), Font = FONT_BOLD, TextSize = 12,
		TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = text, ZIndex = 34}, row)
end
local spawnBox, hakiBox
local okUi, errUi = pcall(function()
	pcall(sec2, pFarm, "TỰ ĐỘNG")
	toggle(pFarm, "Gom quái về điểm spawn", function() return State.BringAtSpawn end, function(v) State.BringAtSpawn = v end,
		"Kéo quái cùng loại về đúng điểm spawn thay vì giữa cụm; chỉ kéo được quái mà bạn có quyền network")
	spawnBox = infoBox(pFarm, 30)
	toggle(pFarm, "Tự bật Haki vũ khí", function() return State.AutoHaki end, function(v) State.AutoHaki = v end,
		"Bật lại Haki khi đang tắt; cần học lệnh 1 lần ở mục dưới")
	hakiBox = infoBox(pFarm, 40)
	toggle(pFarm, "Học Haki", function() return Run.haki and Run.haki.learning end, function(v)
		if not Run.haki then
			toast("Thiếu phần mở rộng Haki")
		elseif v then
			Run.haki.start()
		else
			Run.haki.cancel()
		end
	end, "Tắt Haki, bật mục này, đợi 2 giây, bấm Haki 1 lần trong game")
end)
if not okUi then warn("[Cày Tuyết] lỗi dựng mục Tự động: " .. tostring(errUi)) end
task.spawn(function()
	while Alive do
		task.wait(0.5)
		pcall(function()
			if spawnBox and spawnBox.Parent then spawnBox.Text = Run.spawnText or "Điểm tụ: chưa gom lần nào" end
			if hakiBox and hakiBox.Parent and Run.haki then hakiBox.Text = Run.haki.text() end
		end)
	end
end)

end) if not ok then warn("[Cày Tuyết] uiext2 lỗi chạy: " .. tostring(e)) end end)()
