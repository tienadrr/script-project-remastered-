local function __FrostFarmBuildUI__()
-- ===== Giao diện Liquid Glass (iOS 27) =====
-- Giữ đúng bộ API của bản UI cũ (mk/round/stroke/toggle/slider/dropdown/button/infoBox/makeList/tabs/pill...)
-- để uiext / uiext2 / fx dùng lại bình thường.
-- Kính lỏng: nền trong, đốm sáng cực quang trôi phía sau, viền specular xoay, vệt sáng lướt qua mặt kính,
-- chuyển cảnh lò xo, công tắc kiểu iOS, nút nổi kéo được + tự hít mép màn hình.
local FONT, FONT_MED, FONT_BOLD = Enum.Font.Gotham, Enum.Font.GothamMedium, Enum.Font.GothamBold
local WHITE = Color3.new(1, 1, 1)

-- ============ Chủ đề ============
local Themes = {
	Aurora = {accent = Color3.fromRGB(120, 214, 255), good = Color3.fromRGB(92, 226, 176), orb1 = Color3.fromRGB(64, 196, 255), orb2 = Color3.fromRGB(140, 110, 255), orb3 = Color3.fromRGB(70, 226, 200)},
	Sunset = {accent = Color3.fromRGB(255, 160, 128), good = Color3.fromRGB(255, 208, 120), orb1 = Color3.fromRGB(255, 122, 92), orb2 = Color3.fromRGB(255, 186, 96), orb3 = Color3.fromRGB(196, 104, 255)},
	Mint = {accent = Color3.fromRGB(124, 240, 202), good = Color3.fromRGB(128, 232, 148), orb1 = Color3.fromRGB(72, 220, 190), orb2 = Color3.fromRGB(120, 240, 140), orb3 = Color3.fromRGB(90, 190, 255)},
	Candy = {accent = Color3.fromRGB(255, 150, 214), good = Color3.fromRGB(184, 172, 255), orb1 = Color3.fromRGB(255, 130, 200), orb2 = Color3.fromRGB(150, 140, 255), orb3 = Color3.fromRGB(120, 220, 255)},
	Mono = {accent = Color3.fromRGB(236, 242, 250), good = Color3.fromRGB(204, 218, 232), orb1 = Color3.fromRGB(190, 205, 225), orb2 = Color3.fromRGB(150, 170, 200), orb3 = Color3.fromRGB(220, 230, 245)},
}
local THEME_ORDER = {"Aurora", "Sunset", "Mint", "Candy", "Mono"}

-- ============ Cấu hình riêng của giao diện ============
if State.Motion == nil then State.Motion = true end
if State.AutoSnap == nil then State.AutoSnap = true end
if State.PillVisible == nil then State.PillVisible = true end
local UI_CFG = {"Glass", "PillScale", "Theme", "Keybind"}
local UI_ST = {"Motion", "AutoSnap", "PillVisible"}
for _, k in ipairs(UI_CFG) do SAVE_CFG[#SAVE_CFG + 1] = k end
for _, k in ipairs(UI_ST) do SAVE_ST[#SAVE_ST + 1] = k end
do
	local okR, saved = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then return HttpService:JSONDecode(readfile(SAVE_FILE)) end
	end)
	if okR and type(saved) == "table" then
		local c = saved.cfg
		if type(c) == "table" then
			if type(c.Glass) == "number" then Config.Glass = c.Glass end
			if type(c.PillScale) == "number" then Config.PillScale = c.PillScale end
			if type(c.Theme) == "string" and Themes[c.Theme] then Config.Theme = c.Theme end
			if type(c.Keybind) == "string" and Enum.KeyCode[c.Keybind] then Config.Keybind = c.Keybind end
		end
		local st = saved.st
		if type(st) == "table" then
			for _, k in ipairs(UI_ST) do
				if type(st[k]) == "boolean" then State[k] = st[k] end
			end
		end
	end
end
Config.Glass = math.clamp(tonumber(Config.Glass) or 0.62, 0.30, 0.95)
Config.PillScale = math.clamp(tonumber(Config.PillScale) or 1, 0.8, 1.3)
if not (type(Config.Theme) == "string" and Themes[Config.Theme]) then Config.Theme = "Aurora" end
if not (type(Config.Keybind) == "string" and Enum.KeyCode[Config.Keybind]) then Config.Keybind = "RightShift" end

local T = {ddBg = Color3.fromRGB(18, 28, 46), pill = Color3.fromRGB(14, 22, 36), knobOff = Color3.fromRGB(206, 218, 232), knobOn = WHITE}

-- ============ Tiện ích ============
local function mtime(t) if State.Motion == false then return 0.001 end return t end
local function tw(obj, t, props, style, dir)
	local x = TweenService:Create(obj, TweenInfo.new(mtime(t), style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function pulse(obj, base)
	tw(obj, 0.07, {BackgroundColor3 = C.hover})
	task.delay(0.09, function()
		if obj.Parent then tw(obj, 0.2, {BackgroundColor3 = base}) end
	end)
end
local function stroke(o, transparency, thickness, color)
	return mk("UIStroke", {Color = color or WHITE, Transparency = transparency or 0.91, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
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

-- ============ Lớp kính: đăng ký độ mờ để chỉnh chung ============
local glassList = {}
local function glass(obj, factor, minT)
	glassList[#glassList + 1] = {o = obj, f = factor or 0.6, m = minT or 0.05}
	return obj
end
local function applyGlass()
	local alpha = math.clamp(Config.Glass, 0.30, 0.95)
	for _, g in ipairs(glassList) do
		local o = g.o
		if o and o.Parent then
			o.BackgroundTransparency = math.clamp(1 - alpha * g.f, g.m, 0.97)
		end
	end
end

-- ============ Đổi chủ đề ============
local orbs = {}
local function nearCol(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.09
end
local function swapCol(col, from, to)
	if not col then return col end
	for i = 1, #from do
		if nearCol(col, from[i]) then return to[i] end
	end
	return col
end
local function recolorAll(fromA, fromG, toA, toG)
	local from, to = {fromA, fromG}, {toA, toG}
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiObject") then
			d.BackgroundColor3 = swapCol(d.BackgroundColor3, from, to)
			if d:IsA("ImageLabel") or d:IsA("ImageButton") then d.ImageColor3 = swapCol(d.ImageColor3, from, to) end
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then d.TextColor3 = swapCol(d.TextColor3, from, to) end
		elseif d:IsA("UIStroke") then
			d.Color = swapCol(d.Color, from, to)
		elseif d:IsA("UIGradient") then
			local kp = d.Color.Keypoints
			local nk, changed = {}, false
			for i = 1, #kp do
				local c = swapCol(kp[i].Value, from, to)
				if c ~= kp[i].Value then changed = true end
				nk[i] = ColorSequenceKeypoint.new(kp[i].Time, c)
			end
			if changed then d.Color = ColorSequence.new(nk) end
		end
	end
end
local function applyThemeColors()
	local th = Themes[Config.Theme] or Themes.Aurora
	C.accent, C.good = th.accent, th.good
end
local function setTheme(name)
	if not Themes[name] or name == Config.Theme then return end
	local prev = Themes[Config.Theme] or Themes.Aurora
	Config.Theme = name
	local th = Themes[name]
	applyThemeColors()
	recolorAll(prev.accent, prev.good, th.accent, th.good)
	for _, o in ipairs(orbs) do
		if o.obj and o.obj.Parent and o.key then o.obj.BackgroundColor3 = th[o.key] or th.accent end
	end
end
applyThemeColors()

-- ============ Cỡ cửa sổ ============
local W, H
local function fitSize()
	local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
	local scale = math.clamp(Config.UIScale, 0.6, 1.2)
	local width = math.min(620, math.max(280, math.floor((vp.X - 16) / scale)))
	local height = math.min(520, math.max(230, math.floor((vp.Y - 96) / scale)))
	return width, height
end
W, H = fitSize()
local RAIL = math.clamp(math.floor(W * 0.24), 112, 138)
local winOpen = true

-- ============ Cửa sổ kính ============
local win = mk("Frame", {Name = "FFWin", BackgroundColor3 = Color3.fromRGB(11, 17, 28), Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74), ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 30}, gui)
round(win, 30)
glass(win, 1.02, 0.08)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 60, 94)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(17, 27, 46)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 13, 24)),
}), Rotation = 126}, win)
local winStroke = stroke(win, 0.62, 1.25, WHITE)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.32, C.accent),
	ColorSequenceKeypoint.new(0.6, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(1, C.accent),
}), Rotation = 0}, winStroke)
local winScale = mk("UIScale", {Scale = Config.UIScale}, win)

-- Đốm sáng cực quang phía sau lớp kính
local orbLayer = mk("Frame", {Name = "FFOrbs", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 30}, win)
local function newOrb(key, x, y, size, alpha)
	local col = (Themes[Config.Theme] or Themes.Aurora)[key] or C.accent
	local o = round(mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = col, BackgroundTransparency = alpha, BorderSizePixel = 0, ZIndex = 30,
	}, orbLayer), math.floor(size * 0.5))
	return o
end
do
	local defs = {
		{key = "orb1", x = 0.14, y = 0.12, size = 250, alpha = 0.72, ax = 0.09, ay = 0.06, sp = 0.11, ph = 0},
		{key = "orb2", x = 0.86, y = 0.86, size = 280, alpha = 0.76, ax = 0.08, ay = 0.09, sp = 0.085, ph = 2.1},
		{key = "orb3", x = 0.78, y = 0.10, size = 190, alpha = 0.78, ax = 0.11, ay = 0.06, sp = 0.14, ph = 4.2},
	}
	for _, d in ipairs(defs) do
		orbs[#orbs + 1] = {obj = newOrb(d.key, d.x, d.y, d.size, d.alpha), key = d.key, x = d.x, y = d.y, ax = d.ax, ay = d.ay, sp = d.sp, ph = d.ph}
	end
end

-- Vệt sáng lướt qua mặt kính
local sweep = mk("Frame", {Size = UDim2.fromOffset(110, H * 2.2), Position = UDim2.fromOffset(-260, -H * 0.6), Rotation = 18, BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, BorderSizePixel = 0, ZIndex = 30}, win)
mk("UIGradient", {Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.45, 0.72), NumberSequenceKeypoint.new(0.55, 0.72), NumberSequenceKeypoint.new(1, 1),
}), Rotation = 0}, sweep)

-- Viền sáng trên/dưới (rim light)
local rim = mk("Frame", {Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -52, 0, 2), BackgroundColor3 = WHITE, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 40}, win)
mk("UIGradient", {Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.1), NumberSequenceKeypoint.new(0.65, 0.1), NumberSequenceKeypoint.new(1, 1),
}), Rotation = 0}, rim)
mk("Frame", {Position = UDim2.fromOffset(26, H - 1), Size = UDim2.new(1, -52, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.9, BorderSizePixel = 0, ZIndex = 40}, win)

-- ============ Ray trái ============
local rail = mk("Frame", {Position = UDim2.fromOffset(10, 64), Size = UDim2.fromOffset(RAIL - 12, H - 74), BackgroundColor3 = Color3.fromRGB(20, 31, 50), BackgroundTransparency = 0.55, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 33}, win)
round(rail, 22)
glass(rail, 0.95, 0.12)
stroke(rail, 0.88, 1, WHITE)
mk("TextLabel", {Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -18, 0, 20), BackgroundTransparency = 1, Text = "Frost Farm", Font = FONT_BOLD, TextSize = 14, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
mk("TextLabel", {Position = UDim2.fromOffset(14, 26), Size = UDim2.new(1, -18, 0, 14), BackgroundTransparency = 1, Text = "LIQUID GLASS", Font = FONT_MED, TextSize = 8.5, TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, rail)
local TAB_Y0, TAB_STEP, TAB_H = 52, 42, 38
local railGlow = round(mk("Frame", {Position = UDim2.fromOffset(2, TAB_Y0 - 2), Size = UDim2.new(1, -4, 0, TAB_H + 4), BackgroundColor3 = C.accent, BackgroundTransparency = 0.84, BorderSizePixel = 0, ZIndex = 33}, rail), 20)
local railInd = round(mk("Frame", {Position = UDim2.fromOffset(5, TAB_Y0), Size = UDim2.new(1, -10, 0, TAB_H), BackgroundColor3 = C.card2, BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 34}, rail), 17)
stroke(railInd, 0.62, 1, C.accent)

-- ============ Thanh trên ============
local topBar = mk("Frame", {Position = UDim2.fromOffset(RAIL, 0), Size = UDim2.new(1, -RAIL, 0, 56), BackgroundTransparency = 1, Active = true, ZIndex = 38}, win)
local paneTitle = mk("TextLabel", {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.55, 0, 1, 0), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "Farm", TextColor3 = C.text, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 39}, topBar)
do
	local clockLbl = mk("TextLabel", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -54, 0.5, 0), Size = UDim2.fromOffset(64, 20), BackgroundTransparency = 1, Font = FONT_MED, Text = os.date("%H:%M"), TextColor3 = C.sub, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 39}, topBar)
	task.spawn(function()
		while Alive do
			if clockLbl.Parent then clockLbl.Text = os.date("%H:%M") end
			task.wait(15)
		end
	end)
end
draggable(topBar, win, nil, winScale)
local content = mk("Frame", {Position = UDim2.fromOffset(RAIL - 2, 56), Size = UDim2.new(1, -(RAIL - 2), 1, -56), BackgroundTransparency = 1, ZIndex = 32}, win)

-- Nút đóng kiểu kính
local showWin, toggleWin
do
	local closeBtn = round(mk("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = C.red, BackgroundTransparency = 0.86, Text = "", AutoButtonColor = false, ZIndex = 39}, topBar), 16)
	stroke(closeBtn, 0.82, 1, WHITE)
	local xs = {}
	for _, r in ipairs({45, -45}) do
		xs[#xs + 1] = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(13, 2), Rotation = r, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 40}, closeBtn), 1)
	end
	closeBtn.MouseEnter:Connect(function()
		tw(closeBtn, 0.12, {BackgroundTransparency = 0.72})
		for _, x in ipairs(xs) do tw(x, 0.12, {BackgroundColor3 = WHITE}) end
	end)
	closeBtn.MouseLeave:Connect(function()
		tw(closeBtn, 0.15, {BackgroundTransparency = 0.86})
		for _, x in ipairs(xs) do tw(x, 0.15, {BackgroundColor3 = C.sub}) end
	end)
	closeBtn.MouseButton1Click:Connect(function()
		showWin(false)
	end)
end

-- ============ Nút nổi (pill) ============
local pill = mk("Frame", {Name = "FFPill", Position = UDim2.new(0.5, -108, 0, 16), Size = UDim2.fromOffset(216, 52), BackgroundColor3 = Color3.fromRGB(14, 22, 36), BackgroundTransparency = 0.2, BorderSizePixel = 0, Active = true, ZIndex = 60}, gui)
round(pill, 26)
glass(pill, 1.08, 0.1)
mk("UIGradient", {Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(46, 70, 108)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 20, 34)),
}), Rotation = 20}, pill)
local pillStroke = stroke(pill, 0.5, 1.2, C.good)
local pillScale = mk("UIScale", {Scale = Config.PillScale}, pill)
do
	local ava = round(mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Color3.fromRGB(31, 49, 70), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 61}, pill), 16)
	stroke(ava, 0.16, 1.3, C.accent)
	local avatarImage = mk("ImageLabel", {
		Name = "ProfileAvatar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.9), BackgroundTransparency = 1, BorderSizePixel = 0,
		Image = "", ScaleType = Enum.ScaleType.Crop, ZIndex = 63,
	}, ava)
	round(avatarImage, 15)
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)
		if ok and avatarImage.Parent then avatarImage.Image = image end
	end)
end
local avaDot = round(mk("Frame", {Position = UDim2.fromOffset(30, 30), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 65}, pill), 5)
stroke(avaDot, 0, 2, T.pill)
mk("TextLabel", {Position = UDim2.fromOffset(46, 6), Size = UDim2.fromOffset(96, 16), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "CÀY TUYẾT", TextColor3 = C.text, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 62}, pill)
local pillSub = mk("TextLabel", {Position = UDim2.fromOffset(46, 22), Size = UDim2.fromOffset(96, 12), BackgroundTransparency = 1, Font = FONT_MED, Text = "@" .. lp.Name, TextColor3 = C.sub, TextSize = 7.5, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 62}, pill)
local hpFill
do
	local hpTrack = round(mk("Frame", {Position = UDim2.fromOffset(46, 40), Size = UDim2.fromOffset(96, 3), BackgroundColor3 = C.off, BorderSizePixel = 0, ZIndex = 62}, pill), 2)
	hpFill = round(mk("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.good, BorderSizePixel = 0, ZIndex = 63}, hpTrack), 2)
end
mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 148, 0.5, 0), Size = UDim2.fromOffset(1, 16), BackgroundColor3 = WHITE, BackgroundTransparency = 0.82, BorderSizePixel = 0, ZIndex = 62}, pill)
local pillStat = mk("TextLabel", {Position = UDim2.fromOffset(152, 0), Size = UDim2.fromOffset(28, 52), BackgroundTransparency = 1, Font = FONT_BOLD, Text = "OFF", TextColor3 = C.sub, TextSize = 9, ZIndex = 62}, pill)
local farmBtn = round(mk("TextButton", {Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(178, 11), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = Color3.fromRGB(42, 62, 90), BackgroundTransparency = 0.15, ZIndex = 63}, pill), 15)
local farmBtnStroke = stroke(farmBtn, 0.7, 1.2, WHITE)
local farmGlyph = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 64}, farmBtn), 5)
local farmTapAt = -10
farmBtn.MouseButton1Click:Connect(function()
	farmTapAt = os.clock()
	State.Farm = not State.Farm
	if not State.Farm then setStatus("Tắt") end
	Run.rev = Run.rev + 1
	pulse(farmBtn, Color3.fromRGB(42, 62, 90))
end)
local pillChev = chevron(pill, UDim2.new(0, 205, 0.5, 0), C.accent, 62)
pillChev.root.Rotation = 180
pill.MouseEnter:Connect(function() tw(pillScale, 0.16, {Scale = Config.PillScale * 1.04}, Enum.EasingStyle.Back) end)
pill.MouseLeave:Connect(function() tw(pillScale, 0.16, {Scale = Config.PillScale}) end)

-- Kéo pill: thả ra thì hít vào mép gần nhất
local function snapPill()
	if not State.AutoSnap or not pill.Visible then return end
	local cam = workspace.CurrentCamera
	local vp = (cam and cam.ViewportSize) or Vector2.new(800, 450)
	local s = pillScale.Scale > 0 and pillScale.Scale or 1
	local abs = pill.AbsolutePosition
	local size = pill.AbsoluteSize
	local cx, cy = abs.X + size.X * 0.5, abs.Y + size.Y * 0.5
	local dl, dr, dt, db = cx, vp.X - cx, cy, vp.Y - cy
	local m = math.min(dl, dr, dt, db)
	local tx, ty
	if m == dl then
		tx, ty = 8, math.clamp(abs.Y, 8, math.max(8, vp.Y - size.Y - 8))
	elseif m == dr then
		tx, ty = vp.X - size.X - 8, math.clamp(abs.Y, 8, math.max(8, vp.Y - size.Y - 8))
	elseif m == dt then
		tx, ty = math.clamp(abs.X, 8, math.max(8, vp.X - size.X - 8)), 8
	else
		tx, ty = math.clamp(abs.X, 8, math.max(8, vp.X - size.X - 8)), vp.Y - size.Y - 8
	end
	tw(pill, 0.34, {Position = UDim2.fromOffset(tx / s, ty / s)}, Enum.EasingStyle.Back)
end
do
	local dragging, moved, startIn, startPos = false, false, nil, nil
	pill.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startIn, startPos = true, false, i.Position, pill.Position
			local c
			c = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					dragging = false
					c:Disconnect()
					if moved then
						snapPill()
					elseif os.clock() - farmTapAt > 0.35 then
						toggleWin()
					end
				end
			end)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startIn
			if d.Magnitude > 6 then moved = true end
			if moved then
				local s = (pillScale.Scale > 0) and pillScale.Scale or 1
				pill.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X / s, startPos.Y.Scale, startPos.Y.Offset + d.Y / s)
			end
		end
	end)
end

-- ============ Mở / thu cửa sổ ============
showWin = function(v)
	if v == winOpen then return end
	winOpen = v
	tw(pillChev.root, 0.22, {Rotation = v and 180 or 0})
	pillChev.tint(v and C.accent or C.sub, true)
	local base = Config.UIScale
	if v then
		win.Visible = true
		winScale.Scale = base * 0.88
		tw(winScale, 0.26, {Scale = base}, Enum.EasingStyle.Back)
	else
		local t = tw(winScale, 0.16, {Scale = base * 0.86}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			if not winOpen then win.Visible = false end
		end)
	end
end
toggleWin = function() showWin(not winOpen) end
local function refreshWindowLayout()
	W, H = fitSize()
	winScale.Scale = Config.UIScale
	win.Size = UDim2.fromOffset(W, H)
	rail.Size = UDim2.fromOffset(RAIL - 12, H - 74)
	content.Size = UDim2.new(1, -(RAIL - 2), 1, -56)
	sweep.Size = UDim2.fromOffset(110, H * 2.2)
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
local function applyPillScale()
	Config.PillScale = math.clamp(Config.PillScale, 0.8, 1.3)
	pillScale.Scale = Config.PillScale
end
local function applyPillVisible() pill.Visible = State.PillVisible ~= false end
local function bindToggleKey(codeName)
	if type(codeName) == "string" and Enum.KeyCode[codeName] then Config.Keybind = codeName end
end
local captureKey = false
local function setKeyCapture(v) captureKey = (v == true) end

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
bind(UIS.InputBegan, function(i, gp)
	if gp then return end
	if captureKey then return end
	local kc = Enum.KeyCode[Config.Keybind]
	if kc and i.KeyCode == kc then toggleWin() end
end)

-- ============ Tab ============
local tabs, tabOrder = {}, 0
local rebuildTeleport, rebuildShop
local function drawIcon(kind, parent)
	local root = mk("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ZIndex = 37}, parent)
	local parts, strokes = {}, {}
	local function bar(w, h, rot, x, y, r)
		local f = round(mk("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot, BackgroundColor3 = C.sub, BorderSizePixel = 0, ZIndex = 37}, root), r or math.min(w, h) / 2)
		parts[#parts + 1] = f
		return f
	end
	if kind == "Farm" then
		for _, r in ipairs({0, 60, 120}) do bar(17, 2, r, 9, 9) end
	elseif kind == "Skill" then
		bar(10, 10, 45, 9, 9, 2)
	elseif kind == "Tele" then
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
			tw(railInd, 0.26, {Position = UDim2.fromOffset(5, TAB_Y0 + (t.idx - 1) * TAB_STEP)}, Enum.EasingStyle.Back)
			tw(railGlow, 0.26, {Position = UDim2.fromOffset(2, TAB_Y0 - 2 + (t.idx - 1) * TAB_STEP)}, Enum.EasingStyle.Back)
			t.page.frame.CanvasPosition = Vector2.new(0, 0)
			t.page.frame.Position = UDim2.fromOffset(16, 0)
			tw(t.page.frame, 0.26, {Position = UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quint)
		end
	end
	if name == "Tele" and rebuildTeleport then rebuildTeleport() end
	if name == "Shop" and rebuildShop then rebuildShop() end
	if name == "Fruit/ESP" and refreshFruitESP then refreshFruitESP() end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable, Active = true, ClipsDescendants = true, ScrollBarThickness = 3, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.7, Visible = false, ZIndex = 32}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 30), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 18)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local idx = tabOrder
	local btn = round(mk("TextButton", {Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.fromOffset(5, TAB_Y0 + (idx - 1) * TAB_STEP), Size = UDim2.new(1, -10, 0, TAB_H), ZIndex = 36}, rail), 17)
	local lbl = mk("TextLabel", {Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -38, 1, 0), BackgroundTransparency = 1, Text = name, Font = FONT_BOLD, TextSize = 11.5, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 37}, btn)
	local tint = drawIcon(name, btn)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	btn.MouseEnter:Connect(function() if tabs[name] and paneTitle.Text ~= name then lbl.TextColor3 = C.text end end)
	btn.MouseLeave:Connect(function() if paneTitle.Text ~= name then lbl.TextColor3 = C.sub end end)
	tabs[name] = {page = p, lbl = lbl, tint = tint, idx = idx}
	return p
end

-- ============ Tuyết trên mặt kính ============
local snowLayer = mk("Frame", {Name = "SnowfallLayer", Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true, Active = false, ZIndex = 31}, win)
local flakes = {}
do
	for i = 1, 26 do
		local size = 2 + math.random() * 2.2
		local dot = mk("Frame", {
			Name = "Snowflake" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(math.random(), math.random()),
			Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.fromRGB(240, 248, 255), BackgroundTransparency = 0.25 + math.random() * 0.4,
			BorderSizePixel = 0, Active = false, ZIndex = 31,
		}, snowLayer)
		round(dot, 3)
		flakes[i] = {ui = dot, x = math.random(), y = math.random(), speed = 0.08 + math.random() * 0.12, drift = 0.015 + math.random() * 0.022, phase = math.random() * math.pi * 2, freq = 0.7 + math.random() * 1.1}
	end
end

-- ============ Vòng hoạt ảnh (30 khung/giây, chỉ khi cửa sổ mở) ============
do
	local acc = 0
	local t0 = os.clock()
	bind(RunService.RenderStepped, function(dt)
		if not win.Visible then return end
		if Run.perf and (Run.perf.level or 0) >= 1 then return end   -- máy đang lag: đứng yên, đỡ tốn khung hình
		acc = acc + math.min(dt or 0.016, 0.05)
		if acc < 0.033 then return end
		acc = 0
		local t = os.clock() - t0
		if State.Motion ~= false then
			for _, o in ipairs(orbs) do
				if o.obj and o.obj.Parent then
					o.obj.Position = UDim2.fromScale(o.x + math.sin(t * o.sp + o.ph) * o.ax, o.y + math.cos(t * o.sp * 0.83 + o.ph) * o.ay)
				end
			end
		end
		if State.Snow and winOpen then
			local sdt = 1 / 30
			for _, f in ipairs(flakes) do
				f.y = f.y + f.speed * sdt
				f.x = f.x + math.sin(t * f.freq + f.phase) * f.drift * sdt
				if f.y > 1.04 then f.y = -0.04; f.x = math.random() end
				if f.x < -0.03 then f.x = 1.03 elseif f.x > 1.03 then f.x = -0.03 end
				f.ui.Position = UDim2.fromScale(f.x, f.y)
			end
		elseif State.Snow == false then
			for _, f in ipairs(flakes) do f.ui.Visible = false end
		end
		if State.Snow then
			for _, f in ipairs(flakes) do if not f.ui.Visible then f.ui.Visible = true end end
		end
	end)
	-- vệt sáng lướt qua mặt kính mỗi ~6.5 giây
	task.spawn(function()
		while Alive do
			task.wait(6.5)
			if win.Visible and State.Motion ~= false then
				sweep.Position = UDim2.fromOffset(-220, -H * 0.6)
				tw(sweep, 1.5, {Position = UDim2.fromOffset(W + 160, -H * 0.6)}, Enum.EasingStyle.Linear)
			end
		end
	end)
end

-- ============ Thành phần: thẻ, công tắc, nút, thanh trượt, danh sách ============
local CARD_BG = Color3.fromRGB(32, 48, 74)
local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = CARD_BG, Size = UDim2.new(1, 0, 0, h), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(f, 18)
	glass(f, 0.8, 0.1)
	stroke(f, 0.86, 1, Color3.fromRGB(172, 204, 236))
	f.MouseEnter:Connect(function() tw(f, 0.12, {BackgroundColor3 = C.hover}) end)
	f.MouseLeave:Connect(function() tw(f, 0.16, {BackgroundColor3 = CARD_BG}) end)
	return f
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or FONT_MED, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w, ZIndex = 34}, parent)
end
local function section(p, text)
	local head = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = p:next(), ZIndex = 33}, p.frame)
	round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromOffset(3, 12), Position = UDim2.fromOffset(2, 6), BorderSizePixel = 0, ZIndex = 34}, head), 2)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = FONT_BOLD, TextSize = 11, TextColor3 = C.accent, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -12, 1, 0), ZIndex = 34}, head)
end
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = Color3.fromRGB(22, 34, 54), Size = UDim2.new(1, 0, 0, h), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), Font = FONT, TextSize = 12.5, LineHeight = 1.15, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 33}, p.frame)
	round(l, 16)
	glass(l, 0.72, 0.1)
	stroke(l, 0.88, 1, Color3.fromRGB(140, 176, 212))
	mk("UIPadding", {PaddingLeft = UDim.new(0, 14), PaddingTop = UDim.new(0, 10), PaddingRight = UDim.new(0, 14), PaddingBottom = UDim.new(0, 10)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 58 or 46)
	label(row, text, 14, C.text, 14, hint and 7 or 0, UDim2.new(1, -88, 0, hint and 21 or 46))
	if hint then label(row, hint, 10.5, C.sub, 14, 31, UDim2.new(1, -88, 0, 18), FONT) end
	local sw = round(mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(50, 30), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 35}, row), 15)
	local swStroke = stroke(sw, 0.84, 1, WHITE)
	local knob = round(mk("Frame", {BackgroundColor3 = T.knobOff, Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 36}, sw), 12)
	local function refresh(anim)
		local on = get()
		local pos = on and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3)
		local col = on and C.good or C.off
		local kc = on and T.knobOn or T.knobOff
		local strokeCol = on and C.good or WHITE
		if anim then
			tw(knob, 0.22, {Position = pos, BackgroundColor3 = kc}, Enum.EasingStyle.Back)
			tw(sw, 0.18, {BackgroundColor3 = col})
			tw(swStroke, 0.18, {Color = strokeCol, Transparency = on and 0.2 or 0.84})
		else
			knob.Position, knob.BackgroundColor3, sw.BackgroundColor3 = pos, kc, col
			swStroke.Color, swStroke.Transparency = strokeCol, on and 0.2 or 0.84
		end
	end
	sw.MouseButton1Click:Connect(function()
		set(not get())
		Run.rev = Run.rev + 1
		refresh(true)
	end)
	refresh(false)
	return {refresh = refresh, sw = sw}
end

local function button(p, text, fn)
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(40, 60, 92), TextColor3 = C.text, Font = FONT_BOLD, TextSize = 13, Size = UDim2.new(1, 0, 0, 44), BorderSizePixel = 0, LayoutOrder = p:next(), ZIndex = 34}, p.frame)
	round(b, 18)
	glass(b, 0.75, 0.1)
	stroke(b, 0.82, 1, Color3.fromRGB(160, 196, 230))
	b.MouseEnter:Connect(function() tw(b, 0.1, {BackgroundColor3 = C.hover}) end)
	b.MouseLeave:Connect(function() tw(b, 0.15, {BackgroundColor3 = Color3.fromRGB(40, 60, 92)}) end)
	b.MouseButton1Click:Connect(function()
		pulse(b, Color3.fromRGB(40, 60, 92))
		fn(b)
	end)
	return b
end

local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = card(p, 64)
	label(row, text, 14, C.text, 14, 7, UDim2.new(0.64, -4, 0, 20))
	local val = label(row, "", 13, C.accent, 0, 7, UDim2.new(0.36, -14, 0, 20), FONT_BOLD, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.64, 0, 0, 7)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -32, 0, 6), Position = UDim2.new(0, 16, 0, 48), BorderSizePixel = 0, ZIndex = 34}, row), 3)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, ZIndex = 35}, track), 3)
	local knob = round(mk("Frame", {BackgroundColor3 = WHITE, Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BorderSizePixel = 0, ZIndex = 36}, track), 9)
	stroke(knob, 0.1, 2, C.accent)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Position = UDim2.new(0, 0, 0, -16), ZIndex = 37}, track)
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
			tw(knob, 0.12, {Size = UDim2.fromOffset(22, 22)}, Enum.EasingStyle.Back)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then apply(i.Position.X) end
	end)
	bind(UIS.InputEnded, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			p.frame.ScrollingEnabled = true
			tw(knob, 0.16, {Size = UDim2.fromOffset(18, 18)}, Enum.EasingStyle.Back)
			Run.rev = Run.rev + 1
		end
	end)
	render()
	return {render = render}
end
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = round(mk("Frame", {BackgroundColor3 = CARD_BG, Size = UDim2.new(1, 0, 0, 46), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, LayoutOrder = p:next(), ClipsDescendants = true, ZIndex = 34}, p.frame), 18)
	glass(holder, 0.8, 0.1)
	stroke(holder, 0.86, 1, Color3.fromRGB(172, 204, 236))
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 1, ZIndex = 35}, holder)
	head.MouseEnter:Connect(function() holder.BackgroundColor3 = C.hover end)
	head.MouseLeave:Connect(function() holder.BackgroundColor3 = CARD_BG end)
	label(head, text, 14, C.text, 14, 0, UDim2.new(0.42, 0, 1, 0)).ZIndex = 36
	local cur = label(head, "", 13, C.accent, 0, 0, UDim2.new(0.58, -36, 1, 0), FONT_MED, Enum.TextXAlignment.Right)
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
		tw(chev.root, 0.18, {Rotation = 180}, Enum.EasingStyle.Back)
		chev.tint(C.accent, true)
		for idx, opt in ipairs(getOptions()) do
			local sel = opt.value == getCurrent()
			local b = round(mk("TextButton", {Text = "  " .. opt.label, Font = sel and FONT_BOLD or FONT_MED, TextSize = 13, TextColor3 = sel and C.accent or C.sub, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.accent, BackgroundTransparency = sel and 0.84 or 1, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = idx, ZIndex = 36}, list), 12)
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
	return {update = updateCur}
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
		mk("TextLabel", {BackgroundTransparency = 1, Text = t, Font = FONT_BOLD, TextSize = 12, TextColor3 = C.accent, TextTransparency = 0.15, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, ZIndex = 33}, holder)
	end
	function api.item(text, fn)
		order = order + 1
		local b = mk("TextButton", {Text = text, Font = FONT_MED, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = CARD_BG, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = order, ZIndex = 34}, holder)
		round(b, 14)
		glass(b, 0.7, 0.1)
		stroke(b, 0.88, 1, Color3.fromRGB(160, 196, 230))
		mk("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, b)
		b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
		b.MouseLeave:Connect(function() b.BackgroundColor3 = CARD_BG end)
		b.MouseButton1Click:Connect(function()
			pulse(b, CARD_BG)
			fn()
		end)
	end
	return api
end

-- ============ Các tab ============
local pFarm = newPage("Farm")
local pShop = newPage("Shop")
local pFruit = newPage("Fruit/ESP")
local pTp = newPage("Tele")
local pMisc = newPage("Cài đặt")

-- Nội dung dự phòng (uiext sẽ xoá và dựng lại bản đầy đủ; nếu uiext lỗi thì vẫn dùng được)
local farmInfo = infoBox(pFarm, 88)
toggle(pFarm, "Tự động cày quái", function() return State.Farm end, function(v)
	State.Farm = v
	if not v then setStatus("Tắt") else currentType = nil end
end, "Tự chọn quái theo cấp, đủ cấp thì tự qua đảo")
toggle(pFarm, "Tự nhận nhiệm vụ", function() return State.Quest end, function(v) State.Quest = v end)
slider(pFarm, "Tốc độ đánh", 1, 20, 1, function() return Config.HitRate or 10 end, function(v)
	Config.HitRate = v
	Config.HitGap = 1 / v
	Config.GapSet = Config.HitGap
end, "%d đòn/giây")
local diagInfo = infoBox(pFarm, 90)
button(pFarm, "Chẩn đoán và copy", function()
	Run.diag = diagText()
	if setclipboard then pcall(setclipboard, Run.diag) end
end)

local shopInfo = infoBox(pShop, 60)
shopInfo.Text = "Tab Cửa Hàng sẽ được dựng đầy đủ khi phần mở rộng cửa hàng nạp xong."

local fruitInfo = infoBox(pFruit, 60)
toggle(pFruit, "ESP quái", function() return State.ESP end, function(v) State.ESP = v end, "Tên, cấp, máu và khoảng cách")
slider(pFruit, "Tầm ESP", 100, 3000, 50, function() return Config.EspRange end, function(v) Config.EspRange = v end, "%d studs")

local teleInfo = infoBox(pTp, 60)
teleInfo.Text = "Danh sách dịch chuyển sẽ hiện khi phần mở rộng giao diện nạp xong."

slider(pMisc, "Cỡ menu", 0.6, 1.2, 0.05, function() return Config.UIScale end, function(v)
	Config.UIScale = v
	applyUIScale()
end, "x%.2f")
toggle(pMisc, "Tuyết rơi trên menu", function() return State.Snow end, function(v) State.Snow = v end)
section(pMisc, "CÔNG CỤ")
button(pMisc, "Lưu cài đặt", function() toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không có writefile") end)
button(pMisc, "Gỡ script", function()
	if env.FrostFarmUnload then env.FrostFarmUnload() end
end)

-- ============ Vùng quái (dùng cho tab Di Chuyển) ============
local function buildZones()
	local zones = {}
	for name, k in pairs(Known) do
		for _, s in ipairs(k.spots or {}) do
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

-- ============ Cập nhật nhãn (0.3 giây) ============
task.spawn(function()
	while Alive do
		task.wait(0.3)
		pcall(function()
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
			farmGlyph.BackgroundColor3 = on and C.good or C.sub
			farmBtnStroke.Color = on and C.good or WHITE
			farmBtnStroke.Transparency = on and 0.35 or 0.72
			pillStroke.Color = on and C.good or WHITE
			pillStroke.Transparency = on and 0.45 or 0.84
			pill.Visible = State.PillVisible ~= false
			local ratio = (h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0
			TweenService:Create(hpFill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = ratio < Config.SafeLow and C.red or C.good}):Play()
			if win.Visible then
				local gomText = State.Bring and string.format("Gom: %d/%d  |  không có quyền %d  |  ngoài tầm %d", Run.bring.moved + Run.bring.held, Run.bring.cand, Run.bring.notOwned, Run.bring.far) or "Gom: tắt"
				if farmInfo and farmInfo.Parent then
					farmInfo.Text = string.format("%s\nQuest: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐứng %.1f/%.1f studs  |  Trúng %d%%  |  Nhịp %.2fs\n%s", Run.status, Q.last, myLevel(), Run.kills,
						math.floor(currentDps()), math.floor(fpsAvg), Run.reach, Config.FarmDist, hitRate(), Run.attackGap or Config.AttackInterval, gomText)
				end
				if Run.fired > 200 then Run.fired, Run.landed = Run.fired / 2, Run.landed / 2 end
				if diagInfo and diagInfo.Parent then diagInfo.Text = Run.diag end
				if fruitInfo and fruitInfo.Parent then
					fruitInfo.Text = string.format("Fruit trong tầm: %d  |  ESP quái: %s  |  ESP fruit: %s", Run.fruitCount or 0, State.ESP and "BẬT" or "TẮT", State.FruitESP and "BẬT" or "TẮT")
				end
			end
		end)
	end
end)

-- ============ Gỡ script ============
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

applyGlass()
applyPillScale()
applyPillVisible()
if State.NoRender then applyRender(true) end
if State.LowGfx then setLowGfx(true) end
if State.HideFx then sweepSpam() end
if Config.FpsCap > 0 then applyFpsCap(Config.FpsCap) end
selectTab("Farm")
showWin(true)
toast("Cày Tuyết · Liquid Glass đã sẵn sàng")

