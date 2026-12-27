-- ===== Thành phần UI (phong cách Mid-Slate Winter) =====
local T = {
	snowTop = Color3.fromRGB(227, 236, 245), snowBot = Color3.fromRGB(186, 203, 221), scarf = Color3.fromRGB(207, 95, 107),
	carrot = Color3.fromRGB(222, 130, 58), eye = Color3.fromRGB(36, 48, 64), knobOff = Color3.fromRGB(207, 216, 227),
	knobOn = Color3.fromRGB(244, 247, 250), ddBg = Color3.fromRGB(34, 43, 56), pill = Color3.fromRGB(22, 33, 50),
}
local FONT, FONT_MED, FONT_BOLD = Enum.Font.Gotham, Enum.Font.GothamMedium, Enum.Font.GothamBold
local WHITE = Color3.new(1, 1, 1)
local function stroke(o, transparency, thickness, color)
	return mk("UIStroke", {Color = color or WHITE, Transparency = transparency or 0.91, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
local function tw(obj, t, props, style, dir)
	local x = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function pulse(obj, base)
	tw(obj, 0.07, {BackgroundColor3 = C.hover})
	task.delay(0.09, function()
		if obj.Parent then tw(obj, 0.2, {BackgroundColor3 = base}) end
	end)
end

-- Mũi tên "v" vẽ bằng 2 thanh (font Gotham không có ký tự ▾). pos là tâm mũi tên
local function chevron(parent, pos, color, z)
	local root = mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, ZIndex = z}, parent)
	local bars = {}
	for _, d in ipairs({{3.5, 45}, {8.5, -45}}) do
		bars[#bars + 1] = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(d[1], 5.5), Size = UDim2.fromOffset(7, 2), Rotation = d[2], BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z}, root), 1)
	end
	return {root = root, tint = function(col, anim)
		for _, b in ipairs(bars) do
			if anim then tw(b, 0.18, {BackgroundColor3 = col}) else b.BackgroundColor3 = col end
		end
	end}
end

-- scaleObj: UIScale của đối tượng kéo, chia độ dời cho khớp ngón tay khi menu được thu nhỏ
local function draggable(handle, target, onClick, scaleObj)
	local dragging, moved, startIn, startPos = false, false, nil, nil
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startIn, startPos = true, false, i.Position, target.Position
			local c
			c = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					dragging = false
					c:Disconnect()
					if not moved and onClick then onClick() end
				end
			end)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startIn
			if d.Magnitude > 5 then moved = true end
			if moved then
				local s = (scaleObj and scaleObj.Scale > 0) and scaleObj.Scale or 1
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X / s, startPos.Y.Scale, startPos.Y.Offset + d.Y / s)
			end
		end
	end)
end

local W, H
local function fitSize()
	local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
	local s = math.clamp(Config.UIScale, 0.6, 1.2)
	local width = math.min(470, math.max(180, math.floor((vp.X - 16) / s)))
	local height = math.min(312, math.max(160, math.floor((vp.Y - 92) / s)))
	return width, height
end
W, H = fitSize()
local RAIL = math.clamp(math.floor(W * 0.205), 72, 92)
local winOpen = true

local win = mk("Frame", {BackgroundColor3 = C.bg, Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 30}, gui)
round(win, 16)
stroke(win, 0.72, 1)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(37, 57, 82)),
	ColorSequenceKeypoint.new(0.52, Color3.fromRGB(24, 38, 58)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(17, 26, 42)),
}), Rotation = 128}, win)
local winScale = mk("UIScale", {Scale = Config.UIScale}, win)

-- Ray trái + thanh trượt chỉ tab đang chọn
local rail = mk("Frame", {BackgroundColor3 = C.side, Size = UDim2.new(0, RAIL, 1, 0), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 32}, win)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 40, 60)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(13, 21, 35)),
}), Rotation = 90}, rail)
mk("Frame", {Position = UDim2.new(1, -1, 0, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 0.91, BorderSizePixel = 0, ZIndex = 33}, rail)
local railInd = round(mk("Frame", {Position = UDim2.fromOffset(8, 52), Size = UDim2.new(1, -16, 0, 36), BackgroundColor3 = C.card2, BorderSizePixel = 0, ZIndex = 33}, rail), 9)
local topBar = mk("Frame", {Position = UDim2.fromOffset(RAIL, 0), Size = UDim2.new(1, -RAIL, 0, 44), BackgroundColor3 = Color3.fromRGB(31, 48, 69), BackgroundTransparency = 0.12, Active = true, ZIndex = 34}, win)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 61, 87)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 34, 53)),
}), Rotation = 0}, topBar)
mk("Frame", {Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.91, BorderSizePixel = 0, ZIndex = 34}, topBar)
local paneTitle = mk("TextLabel", {Position = UDim2.fromOffset(15, 0), Size = UDim2.new(0.6, 0, 1, 0), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "Farm", TextColor3 = C.text, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 35}, topBar)
do
local clockLbl = mk("TextLabel", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 0), Size = UDim2.fromOffset(60, 44), BackgroundTransparency = 1, Font = FONT_MED, Text = os.date("%H:%M"), TextColor3 = C.sub, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 35}, topBar)
task.spawn(function()
	while Alive do
		clockLbl.Text = os.date("%H:%M")
		task.wait(15)
	end
end)
end
draggable(topBar, win, nil, winScale)
local content = mk("Frame", {Position = UDim2.fromOffset(RAIL, 44), Size = UDim2.new(1, -RAIL, 1, -44), BackgroundTransparency = 1, ZIndex = 32}, win)

-- Pill giữa trên cùng: huy hiệu núi tuyết, trạng thái FARM/OFF, mũi tên; kéo được, chạm để mở/thu
local pill = mk("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 18), Size = UDim2.fromOffset(176, 44), BackgroundColor3 = T.pill, BorderSizePixel = 0, Active = true, ZIndex = 60}, gui)
round(pill, 22)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(35, 55, 78)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(17, 27, 43)),
}), Rotation = 0}, pill)
local pillStroke = stroke(pill, 0.45, 1, C.good)
local pillScale = mk("UIScale", {Scale = 1}, pill)
do
local ava = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 6, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Color3.fromRGB(31, 49, 70), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 61}, pill)
round(ava, 16)
stroke(ava, 0.18, 1.2, C.accent)
mk("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(65, 99, 132)), ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 31, 49))}), Rotation = 135}, ava)
local avatarImage = mk("ImageLabel", {
	Name = "ProfileAvatar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.88, 0.88), BackgroundTransparency = 1, BorderSizePixel = 0,
	Image = "", ScaleType = Enum.ScaleType.Crop, ZIndex = 63,
}, ava)
round(avatarImage, 14)
task.spawn(function()
	local ok, image = pcall(function()
		return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	end)
	if ok and avatarImage.Parent then avatarImage.Image = image end
end)
end
local avaDot = round(mk("Frame", {Position = UDim2.fromOffset(30, 28), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 65}, pill), 5)
stroke(avaDot, 0, 2, T.pill)
mk("TextLabel", {Position = UDim2.fromOffset(47, 1), Size = UDim2.fromOffset(68, 18), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "FROST FARM", TextColor3 = C.text, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, ZIndex = 62}, pill)
local pillSub = mk("TextLabel", {Position = UDim2.fromOffset(47, 19), Size = UDim2.fromOffset(68, 12), BackgroundTransparency = 1, Font = FONT_MED, Text = "@" .. lp.Name, TextColor3 = C.sub, TextSize = 7, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 62}, pill)
mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 118, 0.5, 0), Size = UDim2.fromOffset(1, 12), BackgroundColor3 = WHITE, BackgroundTransparency = 0.84, BorderSizePixel = 0, ZIndex = 62}, pill)
local pillStat = mk("TextLabel", {Position = UDim2.fromOffset(124, 0), Size = UDim2.fromOffset(34, 44), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "OFF", TextColor3 = C.sub, TextSize = 9, ZIndex = 62}, pill)
local pillChev = chevron(pill, UDim2.new(0, 163, 0.5, 0), C.accent, 62)
pillChev.root.Rotation = 180
-- thanh máu mảnh ở đáy pill
local hpFill
do
local hpTrack = round(mk("Frame", {Position = UDim2.fromOffset(47, 38), Size = UDim2.fromOffset(66, 2), BackgroundColor3 = C.off, BorderSizePixel = 0, ZIndex = 62}, pill), 1)
hpFill = round(mk("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 63}, hpTrack), 1)
end
pill.MouseEnter:Connect(function() tw(pillScale, 0.15, {Scale = 1.04}, Enum.EasingStyle.Back) end)
pill.MouseLeave:Connect(function() tw(pillScale, 0.15, {Scale = 1}) end)

local function showWin(v)
	if v == winOpen then return end
	winOpen = v
	tw(pillChev.root, 0.22, {Rotation = v and 180 or 0})
		pillChev.tint(v and C.accent or C.sub, true)
	local base = Config.UIScale
	if v then
		win.Visible = true
		winScale.Scale = base * 0.88
		tw(winScale, 0.24, {Scale = base}, Enum.EasingStyle.Back)
	else
		local t = tw(winScale, 0.16, {Scale = base * 0.86}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			if not winOpen then win.Visible = false end
		end)
	end
end
local function toggleWin() showWin(not winOpen) end
local function refreshWindowLayout()
	W, H = fitSize()
	winScale.Scale = Config.UIScale
	win.Size = UDim2.fromOffset(W, H)
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(800, 450)
	local pxW, pxH = W * winScale.Scale, H * winScale.Scale
	local current = win.AbsolutePosition
	local centerX = current.X + win.AbsoluteSize.X * 0.5
	local topY = current.Y
	local minCenterX = math.min(pxW * 0.5 + 8, vp.X * 0.5)
	local maxCenterX = math.max(minCenterX, vp.X - pxW * 0.5 - 8)
	centerX = math.clamp(centerX, minCenterX, maxCenterX)
	topY = math.clamp(topY, 62, math.max(62, vp.Y - pxH - 8))
	win.Position = UDim2.fromOffset(centerX, topY)
end
local function applyUIScale() refreshWindowLayout() end

local viewportConn
local function watchViewport()
	if viewportConn then pcall(function() viewportConn:Disconnect() end) end
	local cam = workspace.CurrentCamera
	if cam then
		viewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.defer(refreshWindowLayout)
		end)
		conns[#conns + 1] = viewportConn
	end
end
watchViewport()
bind(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	watchViewport()
	task.defer(refreshWindowLayout)
end)
draggable(pill, pill, toggleWin, pillScale)
bind(UIS.InputBegan, function(i, gp)
	if not gp and i.KeyCode == Enum.KeyCode.RightShift then toggleWin() end
end)

-- Tab: icon vẽ bằng frame (font Gotham không có ❄ ⚡ ⌖ ⚙)
local tabs, tabOrder = {}, 0
local rebuildTeleport
local function drawIcon(kind, parent)
	local root = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 11, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ZIndex = 37}, parent)
	local parts, strokes = {}, {}
	local function bar(w, h, rot, x, y, r)
		local f = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, root), r or math.min(w, h) / 2)
		parts[#parts + 1] = f
		return f
	end
	if kind == "Farm" then          -- bông tuyết: 3 thanh xoay 0, 60, 120 độ
		for _, r in ipairs({0, 60, 120}) do bar(17, 2, r, 9, 9) end
	elseif kind == "Skill" then     -- thoi
		bar(10, 10, 45, 9, 9, 2)
	elseif kind == "Tele" then      -- vòng + chấm tâm
		local ring = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(15, 15), BackgroundTransparency = 1, ZIndex = 37}, root), 8)
		strokes[#strokes + 1] = mk("UIStroke", {Color = C.sub, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, ring)
		bar(4, 4, 0, 9, 9)
	else                            -- ba chấm
		for _, x in ipairs({3, 9, 15}) do bar(4, 4, 0, x, 9) end
	end
	return function(col)
		for _, f in ipairs(parts) do tw(f, 0.15, {BackgroundColor3 = col}) end
		for _, st in ipairs(strokes) do st.Color = col end
	end
end
local function selectTab(name)
	for n, t in pairs(tabs) do
		local on = n == name
		t.lbl.TextColor3 = on and C.text or C.sub
		t.tint(on and C.accent or C.sub)
		t.page.frame.Visible = on
		if on then
			paneTitle.Text = n
			tw(railInd, 0.22, {Position = UDim2.fromOffset(8, 52 + (t.idx - 1) * 38)}, Enum.EasingStyle.Quint)
			t.page.frame.CanvasPosition = Vector2.new(0, 0)
			t.page.frame.Position = UDim2.fromOffset(18, 0)   -- trượt vào từ phải
			tw(t.page.frame, 0.24, {Position = UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quint)
		end
	end
	if name == "Tele" and rebuildTeleport then rebuildTeleport() end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable, Active = true, ClipsDescendants = true, ScrollBarThickness = 3, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.84, Visible = false, ZIndex = 32}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 30), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 14)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local idx = tabOrder
	local btn = mk("TextButton", {Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.fromOffset(8, 52 + (idx - 1) * 38), Size = UDim2.new(1, -16, 0, 36), ZIndex = 36}, rail)
	local lbl = mk("TextLabel", {Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -36, 1, 0), BackgroundTransparency = 1, Text = name, Font = FONT_BOLD, TextSize = 14, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, btn)
	local tint = drawIcon(name, btn)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	tabs[name] = {page = p, lbl = lbl, tint = tint, idx = idx}
	return p
end
do
-- Khối thương hiệu trên đầu ray
mk("TextLabel", {Position = UDim2.fromOffset(13, 9), Size = UDim2.new(1, -16, 0, 20), BackgroundTransparency = 1, Text = "Frost Farm", Font = FONT_BOLD, TextSize = 14, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
mk("TextLabel", {Position = UDim2.fromOffset(13, 28), Size = UDim2.new(1, -16, 0, 14), BackgroundTransparency = 1, Text = "Remastered", Font = FONT_MED, TextSize = 10.5, TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
-- Nút đóng "x" vẽ bằng 2 thanh, nằm ở góc phải thanh trên
local closeBtn = round(mk("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = C.red, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 36}, topBar), 16)
local xs = {}
for _, r in ipairs({45, -45}) do
	xs[#xs + 1] = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 2), Rotation = r, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, closeBtn), 1)
end
closeBtn.MouseEnter:Connect(function()
	tw(closeBtn, 0.12, {BackgroundTransparency = 0.78})
	for _, x in ipairs(xs) do tw(x, 0.12, {BackgroundColor3 = C.red}) end
end)
closeBtn.MouseLeave:Connect(function()
	tw(closeBtn, 0.15, {BackgroundTransparency = 1})
	for _, x in ipairs(xs) do tw(x, 0.15, {BackgroundColor3 = C.sub}) end
end)
closeBtn.MouseButton1Click:Connect(function() showWin(false) end)
end

-- ===== Tuyết vật lý (bản mẫu của bạn): chỉ nằm ở thanh trái, dưới chữ; nhặt tuyết ở đáy để lăn người tuyết =====
local snowLayer
do   -- khối riêng để không vượt giới hạn 200 biến local của một hàm
-- ===== Smooth Physics Snow Layer strictly inside bottom of menu =====
snowLayer = mk("Frame", {
	Name = "SnowLayer",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	ZIndex = 34,
}, rail)

local CELL = 8 -- smooth bin width (px) for 60fps in Roblox UI
local COLS = math.ceil(RAIL / CELL)
local bank = table.create(COLS, 0)
local bankFrames = {}
for i = 1, COLS do
	local f = mk("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, (i - 1) * CELL, 1, 0),
		Size = UDim2.fromOffset(math.min(CELL, RAIL - (i - 1) * CELL), 0),
		BackgroundColor3 = T.snowTop,
		BorderSizePixel = 0,
		ZIndex = 49,
	}, snowLayer)
	round(f, 3)
	mk("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, T.snowTop),
			ColorSequenceKeypoint.new(1, T.snowBot),
		}),
		Rotation = 90,
	}, f)
	bankFrames[i] = f
end

-- Two-layer falling snow
local FLAKES_COUNT = 34
local flakes = {}
local simT = 0
local function resetFlake(f, randomY)
	local far = math.random() < 0.45
	f.x = math.random() * RAIL
	f.y = randomY and (math.random() * H) or (-6 - math.random() * 14)
	f.r = far and (2 + math.random() * 1.2) or (3.2 + math.random() * 1.8)
	f.vy = far and (24 + math.random() * 16) or (42 + math.random() * 24)
	f.amp = far and (8 + math.random() * 10) or (14 + math.random() * 16)
	f.freq = 0.55 + math.random() * 0.9
	f.phase = math.random() * math.pi * 2
	f.mass = far and 0.55 or 0.95
	f.ui.Size = UDim2.fromOffset(f.r, f.r)
	f.ui.BackgroundTransparency = far and 0.52 or 0.22
end

for i = 1, FLAKES_COUNT do
	local ui = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = T.snowTop,
		BorderSizePixel = 0,
		ZIndex = 50,
	}, snowLayer)
	round(ui, 4)
	local fl = { ui = ui }
	resetFlake(fl, true)
	flakes[i] = fl
end

-- Snow particles pool
local particles = {}
local function spawnSpray(x, y, vx, count, power)
	power = power or 1
	for _ = 1, count do
		if #particles >= 48 then
			local old = table.remove(particles, 1)
			old.ui:Destroy()
		end
		local sz = 2.5 + math.random() * 2.5
		local ui = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(sz, sz),
			BackgroundColor3 = T.snowTop,
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			ZIndex = 54,
		}, snowLayer)
		round(ui, 4)
		table.insert(particles, {
			ui = ui,
			x = x + (math.random() - 0.5) * 8,
			y = y + (math.random() - 0.5) * 4,
			vx = -vx * 0.22 + (math.random() - 0.5) * 75 * power,
			vy = -40 - math.random() * 90 * power,
			age = 0,
			life = 0.4 + math.random() * 0.35,
		})
	end
end

local function heightAt(x)
	local f = math.clamp(x / CELL, 0, COLS - 1.001)
	local i = math.floor(f)
	local t = f - i
	return bank[i + 1] * (1 - t) + bank[i + 2] * t
end

local function deposit(x, amt)
	local center = x / CELL + 1
	local i0 = math.max(1, math.floor(center - 4))
	local i1 = math.min(COLS, math.ceil(center + 4))
	for i = i0, i1 do
		local d = (i - center) / 2.0
		bank[i] = math.min(28, bank[i] + amt * math.exp(-d * d) * 0.65)
	end
end

-- Angle-of-repose relaxation (natural avalanche drift smoothing)
local function relaxBank()
	local maxSlope = 1.15
	local flow = 0.34
	for i = 1, COLS - 1 do
		local diff = bank[i] - bank[i + 1]
		if diff > maxSlope then
			local move = (diff - maxSlope) * flow
			bank[i] = bank[i] - (move)
			bank[i + 1] = bank[i + 1] + (move)
		elseif diff < -maxSlope then
			local move = (-diff - maxSlope) * flow
			bank[i] = bank[i] + (move)
			bank[i + 1] = bank[i + 1] - (move)
		end
	end
	bank[1] = bank[1] * (0.996)
	bank[COLS] = bank[COLS] * (0.996)
end

local function scoopPath(x1, x2, radius)
	local mn, mx = math.min(x1, x2), math.max(x1, x2)
	local i0 = math.max(1, math.floor((mn - radius) / CELL) + 1)
	local i1 = math.min(COLS, math.ceil((mx + radius) / CELL) + 1)
	local collected = 0
	for i = i0, i1 do
		local px = (i - 1) * CELL
		local dist = px < mn and (mn - px) or (px > mx and (px - mx) or 0)
		if dist <= radius and bank[i] > 0.05 then
			local k = 1 - dist / (radius + 0.001)
			local take = bank[i] * math.min(1, 0.72 + 0.28 * k)
			bank[i] = bank[i] - (take)
			if bank[i] < 0.08 then bank[i] = 0 end
			collected = collected + (take)
		end
	end
	return collected
end

-- Snowmen storage
local snowmen = {}
local function makeBallUI(r, z)
	local f = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(r * 2, r * 2),
		BackgroundColor3 = T.snowTop,
		BorderSizePixel = 0,
		ZIndex = z,
	}, snowLayer)
	round(f, math.ceil(r))
	mk("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(240, 245, 250)),
			ColorSequenceKeypoint.new(1, T.snowBot),
		}),
		Rotation = 135,
	}, f)
	return f
end

local function buildSnowmanVisual(sm)
	if sm.ui then sm.ui:Destroy() end
	local root = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0, sm.x, 1, -2),
		Size = UDim2.fromOffset(30, 56),
		BackgroundTransparency = 1,
		ZIndex = 52,
	}, snowLayer)
	sm.ui = root

	local b1 = makeBallUI(12.5, 52)
	b1.Position = UDim2.new(0.5, 0, 1, -11)
	b1.Parent = root

	if sm.parts >= 2 then
		local b2 = makeBallUI(9.5, 52)
		b2.Position = UDim2.new(0.5, 0, 1, -26)
		b2.Parent = root
	end
	if sm.parts >= 3 then
		local scarf = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 1, -33),
			Size = UDim2.fromOffset(14, 3),
			BackgroundColor3 = T.scarf,
			BorderSizePixel = 0,
			ZIndex = 53,
		}, root)
		round(scarf, 2)
		local head = makeBallUI(7.2, 53)
		head.Position = UDim2.new(0.5, 0, 1, -40)
		head.Parent = root
		for _, ex in ipairs({ -2.4, 2.4 }) do
			local eye = mk("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, ex, 0.5, -1.2),
				Size = UDim2.fromOffset(2, 2),
				BackgroundColor3 = T.eye,
				BorderSizePixel = 0,
				ZIndex = 54,
			}, head)
			round(eye, 1)
		end
		mk("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0.8),
			Size = UDim2.fromOffset(5, 2),
			BackgroundColor3 = T.carrot,
			BorderSizePixel = 0,
			ZIndex = 54,
		}, head)
		local cap = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, 2),
			Size = UDim2.fromOffset(12, 6),
			BackgroundColor3 = T.scarf,
			BorderSizePixel = 0,
			ZIndex = 54,
		}, head)
		round(cap, 3)
	end
end

local function addToSnowman(x, vx)
	local sm
	for _, s in ipairs(snowmen) do
		if s.parts < 3 and math.abs(s.x - x) < 42 then sm = s; break end
	end
	if not sm then
		for _, s in ipairs(snowmen) do
			if s.parts < 3 then sm = s; break end
		end
	end
	if sm and math.abs(sm.x - x) < 75 then
		sm.parts = sm.parts + (1)
		sm.wobble = 14 * (vx >= 0 and 1 or -1)
		sm.wobbleV = 0
		buildSnowmanVisual(sm)
		spawnSpray(sm.x, H - 20 - sm.parts * 12, 0, 8, 0.8)
	else
		if #snowmen >= 3 then
			local old = table.remove(snowmen, 1)
			spawnSpray(old.x, H - 24, 0, 10, 0.9)
			if old.ui then old.ui:Destroy() end
		end
		local newSm = {
			x = math.clamp(x, 28, RAIL - 28),
			parts = 1,
			wobble = 12 * (vx >= 0 and 1 or -1),
			wobbleV = 0,
			ui = nil,
		}
		buildSnowmanVisual(newSm)
		table.insert(snowmen, newSm)
		spawnSpray(newSm.x, H - 12, 0, 7, 0.7)
	end
end

-- Interactive rolling ball
local activeBall = nil
local isRolling = false
local activeInput, activeInputType = nil, nil
local dragTX, dragTY, prevDX, prevDY, dragVx, dragVy = 0, 0, 0, 0, 0, 0

local function toLocalWin(pos)
	local s = math.max(0.01, winScale.Scale)
	return (pos.X - win.AbsolutePosition.X) / s, (pos.Y - win.AbsolutePosition.Y) / s
end

-- Transparent hit strip strictly at the bottom snow zone so upper UI stays 100% clickable
local snowHit = mk("TextButton", {
	Name = "SnowHitZone",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 0),
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 56,
}, snowLayer)

bind(snowHit.InputBegan, function(input)
	if not State.Snow or activeInput then return end
	local inputType = input.UserInputType
	if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then return end
	local x, y = toLocalWin(input.Position)

	-- Nhấn người tuyết để làm tan thành hạt tuyết.
	for i, sm in ipairs(snowmen) do
		if math.abs(sm.x - x) < 20 and y >= H - 58 then
			spawnSpray(sm.x, H - 26, 0, 16, 1.3)
			if sm.ui then sm.ui:Destroy() end
			table.remove(snowmen, i)
			return
		end
	end

	-- Một quả cầu duy nhất được điều khiển tại mỗi thời điểm.
	if activeBall then return end
	local m = scoopPath(x - 12, x + 12, 14)
	if m > 0.35 then
		local r = math.min(15, 5.2 + math.sqrt(m) * 0.72)
		local ballUi = makeBallUI(r, 55)
		local dimple = mk("Frame", {
			Position = UDim2.new(0.62, 0, 0.35, 0),
			Size = UDim2.fromOffset(math.max(2, r * 0.25), math.max(2, r * 0.25)),
			BackgroundColor3 = Color3.fromRGB(130, 158, 186),
			BackgroundTransparency = 0.65,
			BorderSizePixel = 0,
			ZIndex = 56,
		}, ballUi)
		round(dimple, 4)

		activeBall = {
			ui = ballUi, x = x, y = H - heightAt(x) - r,
			vx = 0, vy = 0, angle = 0, angVel = 0,
			mass = m, r = r, squash = 1, squashV = 0, grounded = true,
		}
		activeInput, activeInputType = input, inputType
		isRolling = true
		dragTX, dragTY, prevDX, prevDY, dragVx, dragVy = x, y, x, y, 0, 0
		spawnSpray(x, H - heightAt(x) - 2, 0, 5, 0.7)
	end
end)

bind(UIS.InputChanged, function(input)
	if not isRolling or not activeBall or not activeInput then return end
	if activeInputType == Enum.UserInputType.Touch and input ~= activeInput then return end
	if activeInputType == Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		local x, y = toLocalWin(input.Position)
		dragTX = math.clamp(x, activeBall.r + 2, RAIL - activeBall.r - 2)
		dragTY = math.clamp(y, activeBall.r + 8, H - activeBall.r)
	end
end)

bind(UIS.InputEnded, function(input)
	if not isRolling or not activeBall or not activeInput then return end
	local matches = (activeInputType == Enum.UserInputType.Touch and input == activeInput)
		or (activeInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)
	if not matches then return end
	isRolling = false
	activeInput, activeInputType = nil, nil
	activeBall.vx = math.clamp(dragVx * 0.85, -480, 480)
	activeBall.vy = math.clamp(dragVy * 0.7, -380, 320)
end)

bind(UIS.WindowFocusReleased, function()
	isRolling = false
	activeInput, activeInputType = nil, nil
	if activeBall then activeBall.vx, activeBall.vy = 0, 0 end
end)

-- Physics Heartbeat (paused when collapsed or snow OFF = zero idle lag)
bind(RunService.RenderStepped, function(rawDt)
	if not winOpen or not State.Snow then return end
	local dt = math.min(0.05, rawDt)
	simT = simT + (dt)
	local wind = math.sin(simT * 0.45) * 14

	-- 1. Falling flakes
	for i = 1, FLAKES_COUNT do
		local f = flakes[i]
		f.y = f.y + (f.vy * dt)
		f.x = f.x + ((wind + math.cos(simT * f.freq + f.phase) * f.amp) * dt)
		if f.x < -6 then f.x = f.x + (RAIL + 12) elseif f.x > RAIL + 6 then f.x = f.x - (RAIL + 12) end
		if f.y >= H - heightAt(f.x) then
			deposit(f.x, f.mass * 0.72)
			resetFlake(f, false)
		end
		f.ui.Position = UDim2.fromOffset(f.x, f.y)
	end

	-- 2. Granular relaxation + draw smooth bank
	relaxBank()
	relaxBank()
	for i = 1, COLS do
		local h = bank[i]
		bankFrames[i].Size = UDim2.fromOffset(math.min(CELL, RAIL - (i - 1) * CELL), math.max(0, h))
	end

	-- 3. Active snowball physics
	if activeBall then
		local b = activeBall
		local prevX = b.x
		if isRolling then
			local targetFloor = H - heightAt(dragTX) - b.r
			local clampedY = math.min(dragTY, targetFloor)
			b.vx = (dragTX - b.x) * 22
			b.vy = (clampedY - b.y) * 22
			b.x = b.x + (b.vx * dt)
			b.y = b.y + (b.vy * dt)
			dragVx = dragVx * 0.55 + ((dragTX - prevDX) / math.max(dt, 0.004)) * 0.45
			dragVy = dragVy * 0.55 + ((dragTY - prevDY) / math.max(dt, 0.004)) * 0.45
			prevDX, prevDY = dragTX, dragTY
			b.grounded = math.abs(b.y - targetFloor) < 8
			b.angVel = b.vx / math.max(b.r, 4)
		else
			b.vy = b.vy + (860 * dt)
			b.x = b.x + (b.vx * dt)
			b.y = b.y + (b.vy * dt)
			if b.x < b.r + 1 then b.x = b.r + 1; b.vx = math.abs(b.vx) * 0.55
			elseif b.x > RAIL - b.r - 1 then b.x = RAIL - b.r - 1; b.vx = -math.abs(b.vx) * 0.55 end
			local floorY = H - heightAt(b.x) - b.r
			if b.y >= floorY then
				b.y = floorY
				if b.vy > 110 then
					b.squash = math.max(0.74, 1 - math.min(0.26, b.vy / 1100))
					spawnSpray(b.x, H - heightAt(b.x), b.vx, 5, 0.7)
					b.vy = -b.vy * 0.28
				else
					b.vy = 0
				end
				b.grounded = true
				local slope = (heightAt(b.x + 4) - heightAt(b.x - 4)) / 8
				b.vx = (b.vx + slope * 90 * dt) * (0.08 ^ dt)
				b.angVel = b.vx / math.max(b.r, 4)
			else
				b.grounded = false
				b.angVel = b.angVel * ((0.65 ^ dt))
			end
			if b.grounded and math.abs(b.vx) < 18 and math.abs(b.vy) < 10 then
				if b.r >= 7.2 then addToSnowman(b.x, b.vx) else deposit(b.x, b.mass * 0.8) end
				b.ui:Destroy()
				activeBall = nil
				activeInput, activeInputType = nil, nil
			end
		end

		if activeBall then
			b.angle = b.angle + (math.deg(b.angVel * dt))
			b.squashV = (b.squashV + (1 - b.squash) * 180 * dt) * (0.004 ^ dt)
			b.squash = b.squash + (b.squashV * dt)
			if b.grounded and math.abs(b.x - prevX) > 0.4 then
				local gained = scoopPath(prevX, b.x, math.max(10, b.r * 0.95))
				if gained > 0.04 then
					b.mass = b.mass + (gained)
					b.r = math.min(15.5, 5.2 + math.sqrt(b.mass) * 0.72)
					if math.random() < 0.45 then spawnSpray(b.x, H - heightAt(b.x) - 1, b.vx, 1, 0.5) end
				end
			end
			local sx = 1 / math.sqrt(math.max(0.68, b.squash))
			b.ui.Size = UDim2.fromOffset(b.r * 2 * sx, b.r * 2 * b.squash)
			b.ui.Position = UDim2.fromOffset(b.x, b.y)
			b.ui.Rotation = b.angle
		end
	end

	-- 4. Snowman damped wobble
	for _, sm in ipairs(snowmen) do
		sm.wobbleV = (sm.wobbleV + (-sm.wobble * 90) * dt) * (0.06 ^ dt)
		sm.wobble = sm.wobble + (sm.wobbleV * dt)
		if sm.ui then sm.ui.Rotation = sm.wobble end
	end

	-- 5. Spray particles
	for i = #particles, 1, -1 do
		local p = particles[i]
		p.age = p.age + (dt)
		if p.age >= p.life then
			p.ui:Destroy()
			table.remove(particles, i)
		else
			p.vy = p.vy + (420 * dt)
			p.x = p.x + (p.vx * dt)
			p.y = p.y + (p.vy * dt)
			if p.y > H - 1 then p.y = H - 1; p.vy = p.vy * (-0.2); p.vx = p.vx * (0.6) end
			p.ui.Position = UDim2.fromOffset(p.x, p.y)
			p.ui.BackgroundTransparency = math.clamp(p.age / p.life, 0, 1)
		end
	end
end)
snowLayer.Visible = State.Snow
end

-- ===== Thành phần: thẻ tile, công tắc, thanh trượt, danh sách =====
local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(f, 10)
	stroke(f, 0.91, 1)
	f.MouseEnter:Connect(function() f.BackgroundColor3 = C.card2 end)
	f.MouseLeave:Connect(function() f.BackgroundColor3 = C.card end)
	return f
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or FONT_MED, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w, ZIndex = 34}, parent)
end
local function section(p, text)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = FONT_BOLD, TextSize = 12, TextColor3 = C.accent, TextTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
end
-- Hộp chữ tự giãn theo nội dung (h là chiều cao tối thiểu)
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), Font = FONT, TextSize = 13, LineHeight = 1.1, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 33}, p.frame)
	round(l, 10)
	stroke(l, 0.91, 1)
	mk("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingTop = UDim.new(0, 9), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 9)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 54 or 42)
	label(row, text, 14, C.text, 12, hint and 7 or 0, UDim2.new(1, -66, 0, hint and 20 or 42))
	if hint then label(row, hint, 11, C.sub, 12, 29, UDim2.new(1, -66, 0, 16), FONT) end
	local sw = round(mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(44, 24), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), ZIndex = 35}, row), 12)
	local knob = round(mk("Frame", {BackgroundColor3 = T.knobOff, Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 36}, sw), 9)
	local function refresh(anim)
		local on = get()
		local pos, col, kc = on and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3), on and C.good or C.off, on and T.knobOn or T.knobOff
		if anim then
			tw(knob, 0.18, {Position = pos, BackgroundColor3 = kc}, Enum.EasingStyle.Back)
			tw(sw, 0.16, {BackgroundColor3 = col})
		else
			knob.Position, knob.BackgroundColor3, sw.BackgroundColor3 = pos, kc, col
		end
	end
	sw.MouseButton1Click:Connect(function()
		set(not get())
		Run.rev = Run.rev + 1   -- áp dụng ngay vào vòng farm đang chạy
		refresh(true)
	end)
	refresh(false)
	return {refresh = refresh}
end

local function button(p, text, fn)
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = C.card2, TextColor3 = C.text, Font = FONT_BOLD, TextSize = 14, Size = UDim2.new(1, 0, 0, 40), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 34}, p.frame)
	round(b, 10)
	stroke(b, 0.86, 1)
	b.MouseEnter:Connect(function() tw(b, 0.1, {BackgroundColor3 = C.hover}) end)
	b.MouseLeave:Connect(function() tw(b, 0.15, {BackgroundColor3 = C.card2}) end)
	b.MouseButton1Click:Connect(function()
		pulse(b, C.card2)
		fn(b)
	end)
	return b
end

-- fmt: chuỗi string.format hoặc hàm nhận giá trị trả về chữ hiển thị
local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = card(p, 58)
	label(row, text, 14, C.text, 12, 6, UDim2.new(0.64, 0, 0, 20))
	local val = label(row, "", 13, C.accent, 0, 6, UDim2.new(0.36, -12, 0, 20), FONT_BOLD, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.64, 0, 0, 6)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -28, 0, 5), Position = UDim2.new(0, 14, 0, 43), BorderSizePixel = 0, ZIndex = 34}, row), 3)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 35}, track), 2)
	local knob = round(mk("Frame", {BackgroundColor3 = Color3.fromRGB(238, 243, 248), Size = UDim2.fromOffset(17, 17), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BorderSizePixel = 0, ZIndex = 36}, track), 9)
	stroke(knob, 0, 2, C.accent)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.new(0, 0, 0, -15), ZIndex = 37}, track)
	local function render()
		local v = get()
		local a = math.clamp((v - min) / (max - min), 0, 1)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		val.Text = type(fmt) == "function" and fmt(v) or string.format(fmt, v)
	end
	local dragging = false
	local function apply(x)
		local a = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		set(math.clamp(math.floor((min + a * (max - min)) / step + 0.5) * step, min, max))
		render()
	end
	hit.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			p.frame.ScrollingEnabled = false
			apply(i.Position.X)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then apply(i.Position.X) end
	end)
	bind(UIS.InputEnded, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			p.frame.ScrollingEnabled = true
			Run.rev = Run.rev + 1   -- thả tay: áp dụng ngay vào farm đang chạy
		end
	end)
	render()
end
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

-- Danh sách chọn: chỉ tạo mục khi mở, đóng thì huỷ
local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = round(mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, 42), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), ClipsDescendants = true, ZIndex = 34}, p.frame), 10)
	stroke(holder, 0.91, 1)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 1, ZIndex = 35}, holder)
	head.MouseEnter:Connect(function() holder.BackgroundColor3 = C.card2 end)
	head.MouseLeave:Connect(function() holder.BackgroundColor3 = C.card end)
	label(head, text, 14, C.text, 12, 0, UDim2.new(0.42, 0, 1, 0)).ZIndex = 36
	local cur = label(head, "", 13, C.accent, 0, 0, UDim2.new(0.58, -34, 1, 0), FONT_MED, Enum.TextXAlignment.Right)
	cur.Position = UDim2.new(0.42, 0, 0, 0)
	cur.ZIndex = 36
	local chev = chevron(head, UDim2.new(1, -20, 0.5, 0), C.sub, 36)
	local list = mk("ScrollingFrame", {Visible = false, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 2, BackgroundColor3 = T.ddBg, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.84, ZIndex = 35}, holder)
	mk("UIListLayout", {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder}, list)
	mk("UIPadding", {PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4)}, list)
	local function updateCur() cur.Text = tostring(getCurrent() or "-") end
	local function close()
		list.Visible = false
		tw(chev.root, 0.16, {Rotation = 0})
			chev.tint(C.sub, true)
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
	end
	head.MouseButton1Click:Connect(function()
		if list.Visible then close() return end
		list.Visible = true
		tw(chev.root, 0.16, {Rotation = 180})
			chev.tint(C.accent, true)
		for idx, opt in ipairs(getOptions()) do
			local sel = opt.value == getCurrent()
			local b = round(mk("TextButton", {Text = "  " .. opt.label, Font = sel and FONT_BOLD or FONT_MED, TextSize = 13, TextColor3 = sel and C.accent or C.sub, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.accent, BackgroundTransparency = sel and 0.84 or 1, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = idx, ZIndex = 36}, list), 7)
			b.MouseEnter:Connect(function()
				if not sel then b.BackgroundColor3, b.BackgroundTransparency, b.TextColor3 = C.card2, 0, C.text end
			end)
			b.MouseLeave:Connect(function()
				if not sel then b.BackgroundTransparency, b.TextColor3 = 1, C.sub end
			end)
			b.MouseButton1Click:Connect(function()
				onPick(opt.value)
				Run.rev = Run.rev + 1
				updateCur()
				close()
			end)
		end
	end)
	updateCur()
end

local function makeList(p)
	local holder = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	mk("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local order, api = 0, {}
	function api.clear()
		for _, c in ipairs(holder:GetChildren()) do
			if not c:IsA("UIListLayout") then c:Destroy() end
		end
		order = 0
	end
	function api.head(t)
		order = order + 1
		mk("TextLabel", {BackgroundTransparency = 1, Text = t, Font = FONT_BOLD, TextSize = 12, TextColor3 = C.accent, TextTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, ZIndex = 33}, holder)
	end
	function api.item(text, fn)
		order = order + 1
		local b = mk("TextButton", {Text = text, Font = FONT_MED, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = C.card, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = order, ZIndex = 34}, holder)
		round(b, 10)
		stroke(b, 0.91, 1)
		mk("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, b)
		b.MouseEnter:Connect(function() b.BackgroundColor3 = C.card2 end)
		b.MouseLeave:Connect(function() b.BackgroundColor3 = C.card end)
		b.MouseButton1Click:Connect(function()
			pulse(b, C.card)
			fn()
		end)
	end
	return api
end

-- ===== Tab Farm =====
local pFarm = newPage("Farm")
local farmInfo = infoBox(pFarm, 78)
toggle(pFarm, "Auto Farm", function() return State.Farm end, function(v)
	State.Farm = v
	if v then currentType = nil else setStatus("Tắt") end
end, "Tự chọn quái theo level, tự qua đảo khi đủ cấp")
dropdown(pFarm, "Chế độ", function()
	return {{label = "Auto theo level", value = "Level"}, {label = "Quanh đây", value = "Around"}, {label = "Quái chọn tay", value = "Manual"}, {label = "Boss", value = "Boss"}}
end, function() return Config.Mode end, function(v) Config.Mode = v end)
dropdown(pFarm, "Chọn quái", function()
	local arr = {}
	for name, k in pairs(Known) do
		if not k.boss then arr[#arr + 1] = {label = string.format("%s (Lv %s)", name, tostring(k.level or "?")), value = name, lv = k.level or 0} end
	end
	table.sort(arr, function(a, b) return a.lv < b.lv end)
	return arr
end, function() return Config.TargetName end, function(v) Config.TargetName, Config.Mode = v, "Manual" end)
dropdown(pFarm, "Chọn boss", function()
	local arr = {}
	for name, k in pairs(Known) do
		if k.boss then arr[#arr + 1] = {label = name, value = name} end
	end
	table.sort(arr, function(a, b) return a.label < b.label end)
	return arr
end, function() return Config.BossName end, function(v) Config.BossName, Config.Mode = v, "Boss" end)

section(pFarm, "CHIẾN ĐẤU")
slider(pFarm, "Đứng xa tối đa", 3, 18, 0.5, function() return Config.FarmDist end, function(v)
	Config.FarmDist = v
	Run.reach = v
end, "%.1f studs")
slider(pFarm, "Độ cao đứng", 0, 12, 0.5, function() return Config.FarmHeight end, function(v) Config.FarmHeight = v end, "%.1f studs")
toggle(pFarm, "Tự dò tầm đánh", function() return State.AutoReach end, function(v)
	State.AutoReach = v
	Run.reach = Config.FarmDist
end, "Thử đứng xa hơn, trượt thì lùi lại")
toggle(pFarm, "Tự chỉnh nhịp đánh", function() return State.AutoPace end, function(v)
	State.AutoPace = v
	Run.pace = 1
end, "Trúng ít thì chậm lại, trúng đều thì nhanh lên")
slider(pFarm, "Nhịp đánh (nhỏ = nhanh)", 0.5, 1.5, 0.05, function() return Config.SpeedMul end, function(v) Config.SpeedMul = v end, "x%.2f")

section(pFarm, "GOM QUÁI")
toggle(pFarm, "Gom quái", function() return State.Bring end, function(v)
	State.Bring = v
	if v and not isnetworkowner then toast("Executor thiếu isnetworkowner: gom quái sẽ không chạy") end
end, "Kéo quái cùng loại về một điểm")
toggle(pFarm, "Giành quyền quái", function() return State.Claim end, function(v) State.Claim = v end, "Nhảy sát quái chưa nghe lời rồi quay lại")
toggle(pFarm, "Quét điểm spawn", function() return State.Sweep end, function(v) State.Sweep = v end, "Ghé điểm spawn khác khi thiếu quái")
slider(pFarm, "Bán kính gom", 50, 500, 10, function() return Config.BringRadius end, function(v) Config.BringRadius = v end, "%d studs")

section(pFarm, "AN TOÀN")
toggle(pFarm, "Né khi máu thấp", function() return State.AutoDodge end, function(v) State.AutoDodge = v end)
slider(pFarm, "Né khi máu dưới", 0.20, 0.90, 0.05, function() return Config.DodgeHp end, function(v) Config.DodgeHp = v end, pct)
toggle(pFarm, "Lùi lên cao khi máu thấp", function() return State.SafeMode end, function(v) State.SafeMode = v end)
slider(pFarm, "Lùi khi máu dưới", 0.10, 0.60, 0.05, function() return Config.SafeLow end, function(v) Config.SafeLow = v end, pct)

section(pFarm, "NHIỆM VỤ VÀ PHẠM VI")
toggle(pFarm, "Auto Quest", function() return State.Quest end, function(v) State.Quest = v end, "Nhận quest bằng tay 1 lần để học")
slider(pFarm, "Bán kính Quanh đây", 50, 800, 10, function() return Config.AroundRadius end, function(v) Config.AroundRadius = v end)
slider(pFarm, "Đánh quái cao hơn level", 0, 60, 1, function() return Config.LevelMargin end, function(v) Config.LevelMargin = v end)

section(pFarm, "CHẨN ĐOÁN KHI KẸT")
local diagInfo = infoBox(pFarm, 110)
button(pFarm, "Chẩn đoán và copy", function()
	Run.diag = diagText()
	if setclipboard then pcall(setclipboard, Run.diag) end
end)

-- ===== Tab Skill =====
local pSkill = newPage("Skill")
local skillInfo = infoBox(pSkill, 100)
toggle(pSkill, "Dùng skill Z khi farm", function() return State.Skill.Z end, function(v) State.Skill.Z = v end, "Chuỗi lấy từ remote spy")
toggle(pSkill, "Dùng skill X", function() return State.Skill.X end, function(v) State.Skill.X = v end, "Đủ mastery rồi dùng tay 1 lần để học")
toggle(pSkill, "Dùng skill C", function() return State.Skill.C end, function(v) State.Skill.C = v end, "Dùng tay 1 lần để học")
toggle(pSkill, "Dùng skill V", function() return State.Skill.V end, function(v) State.Skill.V = v end, "Dùng tay 1 lần để học")
button(pSkill, "Xoá skill đã học", function()
	Recorded = {}
	toast("Đã xoá skill học được")
end)

-- ===== Tab Tele (đảo, NPC, người chơi) =====
local pTp = newPage("Tele")
button(pTp, "Làm mới danh sách", function() rebuildTeleport() end)
button(pTp, "Kiểu: tức thì (bấm để đổi sang lướt 1 giây)", function(b)
	Config.TeleportMode = (Config.TeleportMode == "instant") and "glide" or "instant"
	b.Text = Config.TeleportMode == "instant" and "Kiểu: tức thì (bấm để đổi sang lướt 1 giây)" or "Kiểu: lướt 1 giây (bấm để đổi sang tức thì)"
end)
button(pTp, "Dừng xem camera người chơi", function() spectate(nil) end)
local tpList = makeList(pTp)
local function buildZones()
	local zones = {}
	for name, k in pairs(Known) do
		for _, s in ipairs(k.spots) do
			local z
			for _, zz in ipairs(zones) do
				if (zz.center - s.pos).Magnitude < Config.ZoneRadius then z = zz break end
			end
			if not z then
				z = {sum = Vector3.zero, n = 0, center = s.pos, names = {}}
				zones[#zones + 1] = z
			end
			z.sum, z.n = z.sum + s.pos, z.n + 1
			z.center = z.sum / z.n
			z.names[name] = {lv = k.level, boss = k.boss}
		end
	end
	for _, z in ipairs(zones) do
		local mn, mx, list = math.huge, 0, {}
		for name, e in pairs(z.names) do
			list[#list + 1] = name
			if not e.boss and e.lv then mn, mx = math.min(mn, e.lv), math.max(mx, e.lv) end
		end
		table.sort(list)
		z.min = (mn == math.huge) and 0 or mn
		local shown = {}
		for i = 1, math.min(#list, 3) do shown[i] = list[i] end
		local more = #list > 3 and (" +" .. (#list - 3)) or ""
		if mn == math.huge then
			z.label = "Boss: " .. table.concat(shown, ", ") .. more
		else
			z.label = string.format("Lv %d-%d  %s%s", mn, mx, table.concat(shown, ", "), more)
			if mn <= myLevel() + Config.LevelMargin then z.label = "(đủ cấp) " .. z.label end
		end
	end
	table.sort(zones, function(a, b) return a.min < b.min end)
	return zones
end
function rebuildTeleport()
	tpList.clear()
	local function go(getDest)
		task.spawn(function()
			local d = getDest()
			if not d then toast("Không xác định được điểm đến") return end
			toast(reach(d) and "Đã dịch chuyển" or "Thất bại hoặc server kéo lại")
		end)
	end
	tpList.head("Vùng quái (điểm spawn đã thấy, xếp theo level)")
	for _, z in ipairs(buildZones()) do
		tpList.item(z.label, function() go(function() return groundPos(z.center, 40, 150) end) end)
	end
	if NPCFolder then
		tpList.head("NPC")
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
	local others = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= lp then others[#others + 1] = pl end
	end
	table.sort(others, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
	tpList.head(#others > 0 and "Người chơi: bấm để tới (giữ nút Xem để xem camera ở dưới)" or "Không có người chơi khác trong server")
	for _, pl in ipairs(others) do
		local lv = pl:FindFirstChild("Level")
		tpList.item(string.format("Tới %s (@%s)  Lv %s", pl.DisplayName, pl.Name, tostring(lv and lv.Value or "?")), function() task.spawn(tpToPlayer, pl) end)
	end
	for _, pl in ipairs(others) do
		tpList.item("Xem camera: " .. pl.DisplayName, function() spectate(pl) end)
	end
	if MapFolder then
		tpList.head("Workspace.Map (thử, điểm đáp tính bằng raycast)")
		for _, c in ipairs(MapFolder:GetChildren()) do
			if c:IsA("Model") or c:IsA("BasePart") then
				tpList.item(c.Name, function() go(function() return groundPos(c:GetPivot().Position, 300, 1500) end) end)
			end
		end
	end
end

-- ===== Tab Khác (stats, hiệu năng, tiện ích) =====
local pMisc = newPage("Khác")
toggle(pMisc, "Đi trên nước", function() return State.WalkOnWater end, function(v) State.WalkOnWater = v end, "Nền vô hình dưới chân khi ở trên mặt nước")
local statsInfoBox = infoBox(pMisc, 56)
dropdown(pMisc, "Cộng điểm vào", function()
	local arr = {}
	for _, n in ipairs({"Melee", "Defense", "Sword", "Gun", "Blox Fruit"}) do arr[#arr + 1] = {label = n, value = n} end
	return arr
end, function() return Config.StatChoice end, function(v) Config.StatChoice = v end)
toggle(pMisc, "Auto cộng điểm", function() return State.AutoStat end, function(v) State.AutoStat = v end, "RequestAddStat(tên, 1) như spy ghi lại")
toggle(pMisc, "ESP quái", function() return State.ESP end, function(v) State.ESP = v end)
toggle(pMisc, "Noclip", function() return State.Noclip end, function(v) State.Noclip = v end)
toggle(pMisc, "Tăng tốc chạy", function() return State.Speed end, function(v) State.Speed = v end)
slider(pMisc, "Tốc độ chạy", 16, 120, 1, function() return Config.WalkSpeed end, function(v) Config.WalkSpeed = v end)
toggle(pMisc, "Nhảy vô hạn", function() return State.InfJump end, function(v) State.InfJump = v end)
section(pMisc, "HIỆU NĂNG")
local perfT = {}
perfT[1] = toggle(pMisc, "Tắt render 3D", function() return State.NoRender end, function(v)
	State.NoRender = v
	applyRender(v)
end, "Nhẹ nhất khi treo máy, menu vẫn hiện")
perfT[2] = toggle(pMisc, "Giảm đồ họa", function() return State.LowGfx end, function(v)
	State.LowGfx = v
	setLowGfx(v)
end, "Tắt hạt, bóng, hậu kỳ")
perfT[3] = toggle(pMisc, "Xoá hiệu ứng đòn / số sát thương", function() return State.HideFx end, function(v)
	State.HideFx = v
	if v then sweepSpam() end
end)
slider(pMisc, "Giới hạn FPS (0 = đặt về 60)", 0, 120, 5, function() return Config.FpsCap end, function(v)
	Config.FpsCap = v
	applyFpsCap(v)
end)
button(pMisc, "Chế độ AFK siêu nhẹ (bật cả ba + 20 FPS)", function()
	State.NoRender, State.LowGfx, State.HideFx, Config.FpsCap = true, true, true, 20
	applyRender(true)
	setLowGfx(true)
	sweepSpam()
	applyFpsCap(20)
	for _, t in ipairs(perfT) do t.refresh(true) end
end)
section(pMisc, "GIAO DIỆN")
slider(pMisc, "Cỡ menu", 0.6, 1.2, 0.05, function() return Config.UIScale end, function(v)
	Config.UIScale = v
	applyUIScale()
end, "x%.2f")
toggle(pMisc, "Tuyết rơi", function() return State.Snow end, function(v)
	State.Snow = v
	snowLayer.Visible = v
end, "Chỉ ở thanh trái, chạm đáy để nhặt tuyết")
section(pMisc, "TIỆN ÍCH")
button(pMisc, "Lưu cài đặt", function() toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không có writefile") end)
button(pMisc, "Nạp cài đặt", function() toast(loadSettings() and "Đã nạp, chạy lại script để thấy công tắc" or "Chưa có file") end)
button(pMisc, "Vào lại server", function()
	local ok, err = pcall(function() TeleportService:Teleport(game.PlaceId, lp) end)
	if ok then toast("Đang yêu cầu vào lại server...") else toast("Không thể chuyển server: " .. tostring(err)) end
end)
button(pMisc, "Gỡ script", function()
	if env.FrostFarmUnload then env.FrostFarmUnload() end
end)

-- ===== Đi trên nước =====
-- GIẢ ĐỊNH CHƯA KIỂM CHỨNG: mặt nước là Terrain Water (Material == Water) hoặc Part không va chạm có tên chứa water/ocean (hoặc đúng là "sea").
-- Tia bắn từ trên cao xuống: khi đang bơi, gốc tia nằm trong nước nên không thấy mặt nước. Kết quả dò ghi vào Run.waterInfo (xem ở nút Chẩn đoán).
local waterPart
do
local waterRay = RaycastParams.new()
waterRay.FilterType = Enum.RaycastFilterType.Exclude
local nextInfo = 0
local function isWater(res)
	if res.Material == Enum.Material.Water then return true end
	local i = res.Instance
	if i and i:IsA("BasePart") and not i.CanCollide then
		local n = i.Name:lower()
		return n == "sea" or n:find("water", 1, true) ~= nil or n:find("ocean", 1, true) ~= nil
	end
	return false
end
bind(RunService.Heartbeat, function()
	local me = State.WalkOnWater and hrp()
	local surfY
	if me then
		waterRay.FilterDescendantsInstances = {lp.Character, waterPart}
		local res = workspace:Raycast(me.Position + Vector3.new(0, 8, 0), Vector3.new(0, -56, 0), waterRay)
		local water = res and isWater(res)
		if water then surfY = res.Position.Y end
		local now = os.clock()
		if now >= nextInfo then
			nextInfo = now + 0.5
			if not res then
				Run.waterInfo = "tia không trúng gì"
			else
				Run.waterInfo = string.format("%s | %s | CanCollide=%s | %s", res.Instance:GetFullName(), tostring(res.Material), tostring(res.Instance.CanCollide), water and "nhận là nước" or "không phải nước")
			end
		end
	end
	if surfY then
		if not waterPart then
			waterPart = mk("Part", {Name = "FrostWater", Anchored = true, CanCollide = true, CanQuery = false, Transparency = 1, Size = Vector3.new(16, 1, 16)})
		end
		waterPart.CFrame = CFrame.new(me.Position.X, surfY - 0.5, me.Position.Z)
		if waterPart.Parent ~= workspace then waterPart.Parent = workspace end
		-- đang chìm hoặc bơi: nâng lên đứng trên nền (gốc nhân vật cao hơn mặt nước khoảng 3 studs khi đứng)
		if me.Position.Y < surfY + 2.2 and me.Position.Y > surfY - 8 then
			me.AssemblyLinearVelocity = Vector3.zero
			me.CFrame = me.CFrame + Vector3.new(0, surfY + 3.2 - me.Position.Y, 0)
		end
	elseif waterPart and waterPart.Parent then
		waterPart.Parent = nil
	end
end)
end

-- ===== Cập nhật nhãn (0.3 giây, chỉ phần đang hiển thị) =====
local fabOn = false
task.spawn(function()
	while Alive do
		task.wait(0.3)
		if Run.pendingToast then
			toast(Run.pendingToast)
			Run.pendingToast = nil
		end
		local h = hum()
		local on = State.Farm
		pillStat.Text = on and "FARM" or "OFF"
		pillSub.Text = string.format("@%s  |  Lv %d", lp.Name, myLevel())
		pillStat.TextColor3 = on and C.good or C.sub
		avaDot.BackgroundColor3 = on and C.good or Color3.fromRGB(111, 127, 148)
		pillStroke.Color = on and C.good or WHITE
		pillStroke.Transparency = on and 0.45 or 0.84
		local ratio = (h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0
		TweenService:Create(hpFill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = ratio < Config.SafeLow and C.red or C.good}):Play()
		if win.Visible then
			local gomText = State.Bring and string.format("Gom: tụ %d/%d  |  không quyền %d  |  giành %d", Run.bring.moved + Run.bring.held, Run.bring.cand, Run.bring.notOwned, Run.claimed) or "Gom: tắt"
				farmInfo.Text = string.format("%s\nQuest: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐứng %.1f/%.1f studs  |  Trúng %d%%  |  Nhịp x%.2f\n%s", Run.status, Q.last, myLevel(), Run.kills,
					math.floor(currentDps()), math.floor(fpsAvg), Run.reach, Config.FarmDist, hitRate(), Config.SpeedMul * Run.pace, gomText)
				if Run.fired > 200 then Run.fired, Run.landed = Run.fired / 2, Run.landed / 2 end   -- tỉ lệ trúng chỉ tính theo đoạn gần đây
			diagInfo.Text = Run.diag
			statsInfoBox.Text = Run.statsText
			local t = heldTool()
			local lines = {"Đang cầm: " .. (t and t.Name or "không có")}
			if t then
				local mv = masteryOf(t)
				lines[#lines + 1] = "Mastery: " .. tostring(mv)
				for _, d in ipairs(skillDefs(t)) do
					lines[#lines + 1] = string.format("%s cần mastery %d: %s", d.key, d.req, (mv and mv >= d.req) and "mở" or "khoá")
				end
				local ids = {}
				for id in pairs(Recorded) do ids[#ids + 1] = id end
				lines[#lines + 1] = "Đã học: " .. (#ids > 0 and table.concat(ids, ", ") or "chưa có (Z có sẵn)")
			end
			skillInfo.Text = table.concat(lines, "\n")
		end
	end
end)

-- ===== Gỡ =====
env.FrostFarmUnload = function()
	Alive = false
	State.Farm = false
	pcall(restoreCharacterCollisions)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
	table.clear(charConns)
	for m in pairs(esp) do espClear(m) end
	pcall(function() targetHl:Destroy() end)
	pcall(function() if waterPart then waterPart:Destroy() end end)
	applyRender(false)
	pcall(setLowGfx, false)
	pcall(spectate, nil)
	pcall(function() gui:Destroy() end)
	env.FrostFarmUnload = nil
end

if State.NoRender then applyRender(true) end
if State.LowGfx then setLowGfx(true) end
if State.HideFx then sweepSpam() end
if Config.FpsCap > 0 then applyFpsCap(Config.FpsCap) end
selectTab("Farm")
showWin(true)
toast("Frost Farm đã sẵn sàng, Giáng sinh vui vẻ!")
