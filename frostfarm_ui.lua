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
	local scale = math.clamp(Config.UIScale, 0.6, 1.2)
	local width = math.min(600, math.max(280, math.floor((vp.X - 16) / scale)))
	local height = math.min(500, math.max(230, math.floor((vp.Y - 88) / scale)))
	return width, height
end
W, H = fitSize()
local RAIL = math.clamp(math.floor(W * 0.23), 104, 132)
local winOpen = true

local win = mk("Frame", {BackgroundColor3 = C.bg, Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 30}, gui)
round(win, 18)
stroke(win, 0.58, 1.25, Color3.fromRGB(116, 169, 214))
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(39, 61, 88)),
	ColorSequenceKeypoint.new(0.48, Color3.fromRGB(24, 39, 60)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 23, 39)),
}), Rotation = 132}, win)
local winScale = mk("UIScale", {Scale = Config.UIScale}, win)

-- Ray trái + thanh trượt chỉ tab đang chọn
local rail = mk("Frame", {BackgroundColor3 = C.side, Size = UDim2.new(0, RAIL, 1, 0), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 32}, win)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 40, 60)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(13, 21, 35)),
}), Rotation = 90}, rail)
mk("Frame", {Position = UDim2.new(1, -1, 0, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 0.91, BorderSizePixel = 0, ZIndex = 33}, rail)
local railInd = round(mk("Frame", {Position = UDim2.fromOffset(7, 56), Size = UDim2.new(1, -14, 0, 40), BackgroundColor3 = C.card2, BorderSizePixel = 0, ZIndex = 33}, rail), 11)
stroke(railInd, 0.76, 1, C.accent)
local topBar = mk("Frame", {Position = UDim2.fromOffset(RAIL, 0), Size = UDim2.new(1, -RAIL, 0, 48), BackgroundColor3 = Color3.fromRGB(35, 55, 79), BackgroundTransparency = 0.08, Active = true, ZIndex = 34}, win)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 61, 87)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 34, 53)),
}), Rotation = 0}, topBar)
mk("Frame", {Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.91, BorderSizePixel = 0, ZIndex = 34}, topBar)
local paneTitle = mk("TextLabel", {Position = UDim2.fromOffset(15, 0), Size = UDim2.new(0.6, 0, 1, 0), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "Farm", TextColor3 = C.text, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 35}, topBar)
do
local clockLbl = mk("TextLabel", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 0), Size = UDim2.fromOffset(60, 48), BackgroundTransparency = 1, Font = FONT_MED, Text = os.date("%H:%M"), TextColor3 = C.sub, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 35}, topBar)
task.spawn(function()
	while Alive do
		clockLbl.Text = os.date("%H:%M")
		task.wait(15)
	end
end)
end
draggable(topBar, win, nil, winScale)
local content = mk("Frame", {Position = UDim2.fromOffset(RAIL, 48), Size = UDim2.new(1, -RAIL, 1, -48), BackgroundTransparency = 1, ZIndex = 32}, win)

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
local rebuildTeleport, rebuildShop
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
	elseif kind == "Shop" then
		bar(12, 2, 0, 9, 4)
		bar(12, 2, 0, 9, 9)
		bar(12, 2, 0, 9, 14)
	elseif kind == "Fruit/ESP" then
		local ring = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(8, 10), Size = UDim2.fromOffset(10, 13), Rotation = -32, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, root), 7)
		parts[#parts + 1] = ring
		bar(7, 2, -35, 12, 5)
	else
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
			tw(railInd, 0.22, {Position = UDim2.fromOffset(7, 56 + (t.idx - 1) * 43)}, Enum.EasingStyle.Quint)
			t.page.frame.CanvasPosition = Vector2.new(0, 0)
			t.page.frame.Position = UDim2.fromOffset(18, 0)   -- trượt vào từ phải
			tw(t.page.frame, 0.24, {Position = UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quint)
		end
	end
	if name == "Tele" and rebuildTeleport then rebuildTeleport() end
	if name == "Shop" and rebuildShop then rebuildShop() end
	if name == "Fruit/ESP" and refreshFruitESP then refreshFruitESP() end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable, Active = true, ClipsDescendants = true, ScrollBarThickness = 3, ScrollBarImageColor3 = Color3.fromRGB(154, 194, 226), ScrollBarImageTransparency = 0.58, Visible = false, ZIndex = 32}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingTop = UDim.new(0, 16), PaddingBottom = UDim.new(0, 28), PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 18)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local idx = tabOrder
	local btn = mk("TextButton", {Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.fromOffset(7, 56 + (idx - 1) * 43), Size = UDim2.new(1, -14, 0, 40), ZIndex = 36}, rail)
	local lbl = mk("TextLabel", {Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -36, 1, 0), BackgroundTransparency = 1, Text = name, Font = FONT_BOLD, TextSize = 11.5, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, btn)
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
local function buildSnowLayer()
	local snowLayer = mk("Frame", {
		Name = "SnowfallLayer",
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = false,
		ZIndex = 35,
	}, win)
	local flakes, elapsed = {}, 0
	for i = 1, 32 do
		local size = 2 + math.random() * 2
		local dot = mk("Frame", {
			Name = "Snowflake" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(math.random(), math.random()),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Color3.fromRGB(239, 247, 255),
			BackgroundTransparency = 0.28 + math.random() * 0.38,
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 35,
		}, snowLayer)
		round(dot, 3)
		flakes[i] = {
			ui = dot,
			x = math.random(),
			y = math.random(),
			speed = 0.10 + math.random() * 0.12,
			drift = 0.015 + math.random() * 0.025,
			phase = math.random() * math.pi * 2,
			frequency = 0.7 + math.random() * 1.1,
		}
	end
	bind(RunService.RenderStepped, function(rawDt)
		if not State.Snow or not winOpen or not win.Visible then return end
		local dt = math.min(0.05, rawDt)
		elapsed = elapsed + dt
		for _, flake in ipairs(flakes) do
			flake.y = flake.y + flake.speed * dt
			flake.x = flake.x + math.sin(elapsed * flake.frequency + flake.phase) * flake.drift * dt
			if flake.y > 1.04 then
				flake.y = -0.04
				flake.x = math.random()
			end
			if flake.x < -0.03 then flake.x = 1.03 elseif flake.x > 1.03 then flake.x = -0.03 end
			flake.ui.Position = UDim2.fromScale(flake.x, flake.y)
		end
	end)
end
buildSnowLayer()

-- ===== Thành phần: thẻ tile, công tắc, thanh trượt, danh sách =====
local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(f, 13)
	mk("UIGradient", {Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(38, 56, 78)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(25, 38, 57)),
	}), Rotation = 90}, f)
	stroke(f, 0.78, 1, Color3.fromRGB(112, 166, 204))
	f.MouseEnter:Connect(function() tw(f, 0.12, {BackgroundColor3 = C.card2}) end)
	f.MouseLeave:Connect(function() tw(f, 0.16, {BackgroundColor3 = C.card}) end)
	return f
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or FONT_MED, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w, ZIndex = 34}, parent)
end
local function section(p, text)
	local head = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 25), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = FONT_BOLD, TextSize = 11, TextColor3 = C.accent, TextTransparency = 0.08, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Size = UDim2.new(1, -8, 1, 0), ZIndex = 34}, head)
	mk("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.accent, BackgroundTransparency = 0.76, BorderSizePixel = 0, ZIndex = 33}, head)
end
-- Hộp chữ tự giãn theo nội dung (h là chiều cao tối thiểu)
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), Font = FONT, TextSize = 13, LineHeight = 1.15, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 33}, p.frame)
	round(l, 13)
	stroke(l, 0.84, 1, Color3.fromRGB(105, 139, 174))
	mk("UIPadding", {PaddingLeft = UDim.new(0, 14), PaddingTop = UDim.new(0, 11), PaddingRight = UDim.new(0, 14), PaddingBottom = UDim.new(0, 11)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 58 or 46)
	label(row, text, 14, C.text, 14, hint and 7 or 0, UDim2.new(1, -78, 0, hint and 21 or 46))
	if hint then label(row, hint, 11, C.sub, 14, 32, UDim2.new(1, -78, 0, 16), FONT) end
	local sw = round(mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(48, 26), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 35}, row), 13)
	local knob = round(mk("Frame", {BackgroundColor3 = T.knobOff, Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 36}, sw), 10)
	local function refresh(anim)
		local on = get()
		local pos, col, kc = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3), on and C.good or C.off, on and T.knobOn or T.knobOff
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
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = C.card2, TextColor3 = C.text, Font = FONT_BOLD, TextSize = 13, Size = UDim2.new(1, 0, 0, 44), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 34}, p.frame)
	round(b, 12)
	stroke(b, 0.80, 1, Color3.fromRGB(112, 151, 188))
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
	local row = card(p, 64)
	label(row, text, 14, C.text, 14, 7, UDim2.new(0.64, -4, 0, 20))
	local val = label(row, "", 13, C.accent, 0, 7, UDim2.new(0.36, -14, 0, 20), FONT_BOLD, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.64, 0, 0, 7)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -32, 0, 5), Position = UDim2.new(0, 16, 0, 48), BorderSizePixel = 0, ZIndex = 34}, row), 3)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 35}, track), 2)
	local knob = round(mk("Frame", {BackgroundColor3 = Color3.fromRGB(238, 243, 248), Size = UDim2.fromOffset(17, 17), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BorderSizePixel = 0, ZIndex = 36}, track), 9)
	stroke(knob, 0, 2, C.accent)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Position = UDim2.new(0, 0, 0, -17), ZIndex = 37}, track)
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
	local holder = round(mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, 46), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), ClipsDescendants = true, ZIndex = 34}, p.frame), 12)
	stroke(holder, 0.91, 1)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 1, ZIndex = 35}, holder)
	head.MouseEnter:Connect(function() holder.BackgroundColor3 = C.card2 end)
	head.MouseLeave:Connect(function() holder.BackgroundColor3 = C.card end)
	label(head, text, 14, C.text, 12, 0, UDim2.new(0.42, 0, 1, 0)).ZIndex = 36
	local cur = label(head, "", 13, C.accent, 0, 0, UDim2.new(0.58, -34, 1, 0), FONT_MED, Enum.TextXAlignment.Right)
	cur.Position = UDim2.new(0.42, 0, 0, 0)
	cur.ZIndex = 36
	local chev = chevron(head, UDim2.new(1, -20, 0.5, 0), C.sub, 36)
	local list = mk("ScrollingFrame", {Visible = false, Size = UDim2.new(1, 0, 0, 156), LayoutOrder = 2, BackgroundColor3 = T.ddBg, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Active = true, ScrollBarThickness = 3, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.72, ZIndex = 35}, holder)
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
			local b = round(mk("TextButton", {Text = "  " .. opt.label, Font = sel and FONT_BOLD or FONT_MED, TextSize = 13, TextColor3 = sel and C.accent or C.sub, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.accent, BackgroundTransparency = sel and 0.84 or 1, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = idx, ZIndex = 36}, list), 7)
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
local farmInfo = infoBox(pFarm, 88)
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
slider(pFarm, "Lệch ngang trên đầu quái", 3, 9, 0.5, function() return Config.FarmDist end, function(v)
	Config.FarmDist = v
	Run.reach = v
end, "%.1f studs")
slider(pFarm, "Độ cao trên quái", 6, 16, 0.5, function() return Config.FarmHeight end, function(v) Config.FarmHeight = v end, "%.1f studs")
toggle(pFarm, "Tự dò tầm đánh", function() return State.AutoReach end, function(v)
	State.AutoReach = v
	Run.reach = Config.FarmDist
end, "Thử đứng xa hơn, trượt thì lùi lại")
toggle(pFarm, "Tự chỉnh nhịp đánh", function() return State.AutoPace end, function(v)
	State.AutoPace = v
	Run.pace = 1
end, "Trúng ít thì chậm lại, trúng đều thì nhanh lên")
slider(pFarm, "Khoảng cách đòn mục tiêu", 0.1, 0.5, 0.02, function() return Config.AttackInterval end, function(v) Config.AttackInterval = math.clamp(v, 0.1, 0.5) end, "%.2fs")
toggle(pFarm, "Giảm tiếng đòn đánh", function() return State.QuietCombat end, function(v) State.QuietCombat = v end, "Chỉ giảm âm thanh vũ khí/đòn đánh của nhân vật")

section(pFarm, "GOM QUÁI")
toggle(pFarm, "Gom quái", function() return State.Bring end, function(v)
	State.Bring = v
	if v and not isnetworkowner then toast("Không có API quyền mạng: dùng chọn tâm cụm, không kéo NPC") end
end, "Kéo mục tiêu có quyền; chọn tâm cụm để dụ các quái khác")
toggle(pFarm, "Quét điểm spawn", function() return State.Sweep end, function(v) State.Sweep = v end, "Ghé điểm spawn khác khi thiếu quái")
slider(pFarm, "Bán kính gom", 50, 500, 10, function() return Config.BringRadius end, function(v) Config.BringRadius = v end, "%d studs")

section(pFarm, "AN TOÀN")
toggle(pFarm, "Né khi máu thấp", function() return State.AutoDodge end, function(v) State.AutoDodge = v end)
slider(pFarm, "Né khi máu dưới", 0.20, 0.90, 0.05, function() return Config.DodgeHp end, function(v) Config.DodgeHp = v end, pct)
toggle(pFarm, "Lùi lên cao khi máu thấp", function() return State.SafeMode end, function(v) State.SafeMode = v end)
slider(pFarm, "Lùi khi máu dưới", 0.10, 0.60, 0.05, function() return Config.SafeLow end, function(v) Config.SafeLow = v end, pct)

section(pFarm, "NHIỆM VỤ VÀ PHẠM VI")
toggle(pFarm, "Auto Quest", function() return State.Quest end, function(v) State.Quest = v end, "Đi theo đường tới NPC, chỉ báo nhận khi có QuestEvent xác nhận")
slider(pFarm, "Bán kính Quanh đây", 50, 800, 10, function() return Config.AroundRadius end, function(v) Config.AroundRadius = v end)
slider(pFarm, "Đánh quái cao hơn level", 0, 60, 1, function() return Config.LevelMargin end, function(v) Config.LevelMargin = v end)

section(pFarm, "CHẨN ĐOÁN KHI KẸT")
local diagInfo = infoBox(pFarm, 110)
button(pFarm, "Chẩn đoán và copy", function()
	Run.diag = diagText()
	if setclipboard then pcall(setclipboard, Run.diag) end
end)

-- ===== Tab Shop =====
local pShop = newPage("Shop")
local shopInfo = infoBox(pShop, 64)
local shopList = makeList(pShop)
local function isShopNpcName(name)
	local n = tostring(name or ""):lower()
	for _, word in ipairs({"shop", "dealer", "merchant", "seller", "blacksmith", "weapon", "fruit", "sword", "gun", "accessory", "style"}) do
		if n:find(word, 1, true) then return true end
	end
	return false
end
rebuildShop = function()
	shopList.clear()
	local source = workspace:FindFirstChild("NPCs", true) or NPCFolder
	local found, seen = {}, {}
	local function addNpc(obj)
		if obj:IsA("Model") and not seen[obj] and isShopNpcName(obj.Name) then
			local root = rootOf(obj)
			if root then
				seen[obj] = true
				found[#found + 1] = {model = obj, root = root, name = obj.Name}
			end
		end
	end
	if source then
		for _, obj in ipairs(source:GetDescendants()) do addNpc(obj) end
	end
	if #found == 0 then
		for _, obj in ipairs(workspace:GetDescendants()) do addNpc(obj) end
	end
	table.sort(found, function(a, b) return a.name:lower() < b.name:lower() end)
	shopInfo.Text = #found > 0
		and string.format("Đã tìm thấy %d NPC/cửa hàng đang được tải. Chọn một mục để đi bộ tới gần; thao tác mua vẫn thực hiện trong giao diện game.", #found)
		or "Chưa tìm thấy NPC cửa hàng trong vùng đã tải. Hãy đứng gần khu vực shop rồi quét lại."
	shopList.head("CỬA HÀNG ĐANG CÓ")
	for _, entry in ipairs(found) do
		local distance = hrp() and math.floor((entry.root.Position - hrp().Position).Magnitude) or -1
		shopList.item(string.format("%s  •  %s studs", entry.name, distance >= 0 and tostring(distance) or "?"), function()
			task.spawn(function()
				local root = entry.model.Parent and rootOf(entry.model)
				if not root then toast("NPC không còn được tải") return end
				local destination = root.Position + root.CFrame.LookVector * 5
				toast(walkToQuestNpc(destination, true) and ("Đã tới gần " .. entry.name) or ("Không tìm được đường tới " .. entry.name))
			end)
		end)
	end
	if #found == 0 then shopList.item("Không tìm thấy shop đã nạp", function() end) end
end
button(pShop, "Quét lại cửa hàng", function() rebuildShop() end)
section(pShop, "GHI CHÚ")
infoBox(pShop, 62).Text = "Tab Shop tự dò NPC cửa hàng đang hiện diện. Không tự mua vật phẩm và không gửi lệnh shop chưa được xác minh."

-- ===== Tab Fruit / ESP =====
local pFruit = newPage("Fruit/ESP")
local fruitInfo = infoBox(pFruit, 68)
section(pFruit, "ĐÁNH DẤU MỤC TIÊU")
toggle(pFruit, "ESP quái", function() return State.ESP end, function(v) State.ESP = v end, "Tên, level, HP và khoảng cách")
toggle(pFruit, "ESP trái cây", function() return State.FruitESP end, function(v)
	State.FruitESP = v
	if refreshFruitESP then refreshFruitESP() end
end, "Tìm đối tượng có tên/thuộc tính Fruit trong Workspace")
slider(pFruit, "Tầm ESP", 100, 3000, 50, function() return Config.EspRange end, function(v) Config.EspRange = v end, "%d studs")
section(pFruit, "FRUIT TRACKER")
button(pFruit, "Quét trái cây ngay", function()
	if refreshFruitESP then refreshFruitESP() end
	fruitInfo.Text = string.format("Đã phát hiện %d đối tượng trái cây trong tầm ESP. Bộ dò dùng tên, thuộc tính và thư mục Fruit đang được tải.", Run.fruitCount or 0)
end)
fruitInfo.Text = "Bật ESP trái cây để đánh dấu các đối tượng fruit đang được stream vào Workspace."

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

-- ===== Tab Cài đặt =====
local pMisc = newPage("Cài đặt")
section(pMisc, "HIỆU NĂNG")
local perfT = {}
perfT[1] = toggle(pMisc, "Tắt render 3D", function() return State.NoRender end, function(v)
	State.NoRender = v
	applyRender(v)
end, "Ẩn thế giới 3D, menu vẫn hiện")
perfT[2] = toggle(pMisc, "Giảm đồ họa", function() return State.LowGfx end, function(v)
	State.LowGfx = v
	setLowGfx(v)
end, "Giảm hạt, bóng và hậu kỳ")
perfT[3] = toggle(pMisc, "Ẩn hiệu ứng đòn / số sát thương", function() return State.HideFx end, function(v)
	State.HideFx = v
	if v then sweepSpam() end
end)
slider(pMisc, "Giới hạn FPS (0 = mặc định)", 0, 120, 5, function() return Config.FpsCap end, function(v)
	Config.FpsCap = v
	applyFpsCap(v)
end)
section(pMisc, "GIAO DIỆN")
slider(pMisc, "Cỡ menu", 0.6, 1.2, 0.05, function() return Config.UIScale end, function(v)
	Config.UIScale = v
	applyUIScale()
end, "x%.2f")
section(pMisc, "TIỆN ÍCH")
button(pMisc, "Lưu cài đặt", function() toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không có writefile") end)
button(pMisc, "Nạp cài đặt", function() toast(loadSettings() and "Đã nạp; khởi chạy lại để áp dụng" or "Chưa có file") end)
button(pMisc, "Vào lại server", function()
	local ok, err = pcall(function() TeleportService:Teleport(game.PlaceId, lp) end)
	if ok then toast("Đang yêu cầu vào lại server...") else toast("Không thể chuyển server: " .. tostring(err)) end
end)
button(pMisc, "Gỡ script", function()
	if env.FrostFarmUnload then env.FrostFarmUnload() end
end)

-- ===== Cập nhật nhãn (0.3 giây, chỉ phần đang hiển thị) =====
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
			local gomText = State.Bring and string.format("Gom: %d/%d  |  không có quyền %d  |  ngoài tầm %d", Run.bring.moved + Run.bring.held, Run.bring.cand, Run.bring.notOwned, Run.bring.far) or "Gom: tắt"
				farmInfo.Text = string.format("%s\nQuest: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐứng %.1f/%.1f studs  |  Trúng %d%%  |  Nhịp %.2fs\n%s", Run.status, Q.last, myLevel(), Run.kills,
					math.floor(currentDps()), math.floor(fpsAvg), Run.reach, Config.FarmDist, hitRate(), Run.attackGap or Config.AttackInterval, gomText)
				if Run.fired > 200 then Run.fired, Run.landed = Run.fired / 2, Run.landed / 2 end   -- tỉ lệ trúng chỉ tính theo đoạn gần đây
			diagInfo.Text = Run.diag
			fruitInfo.Text = string.format("Fruit trong tầm: %d  |  ESP quái: %s  |  ESP fruit: %s", Run.fruitCount or 0, State.ESP and "BẬT" or "TẮT", State.FruitESP and "BẬT" or "TẮT")
		end
	end
end)

-- ===== Gỡ =====
env.FrostFarmUnload = function()
	Alive = false
	State.Farm = false
	State.QuietCombat = false
	State.FruitESP = false
	pcall(scanCombatSounds)
	if refreshFruitESP then pcall(refreshFruitESP) end
	pcall(restoreCharacterCollisions)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
	table.clear(charConns)
	for m in pairs(esp) do espClear(m) end
	pcall(function() targetHl:Destroy() end)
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
