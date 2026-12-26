-- ===== Thành phần UI =====
local function pulse(obj, base)
	TweenService:Create(obj, TweenInfo.new(0.07), {BackgroundColor3 = C.hover}):Play()
	task.delay(0.09, function()
		if obj.Parent then TweenService:Create(obj, TweenInfo.new(0.2), {BackgroundColor3 = base}):Play() end
	end)
end

-- scaleObj: UIScale của đối tượng kéo, để chia độ dời cho khớp ngón tay khi menu được thu nhỏ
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

-- Avatar thật của người chơi (ảnh đầu), dùng cho viên thuốc và thanh tiêu đề
local avatars = {}
task.spawn(function()
	local ok, img = pcall(function() return Players:GetUserThumbnailAsync(lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100) end)
	if ok and img then
		for _, a in ipairs(avatars) do a.Image = img end
	end
end)

local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 450)
local WBASE, HBASE = 500, 310
local function fitSize()
	local s = Config.UIScale
	return math.floor(math.min(WBASE, (vp.X - 16) / s)), math.floor(math.min(HBASE, (vp.Y - 16) / s))
end
local W, H = fitSize()
local win = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ClipsDescendants = true}, gui)
round(win, 12)
mk("UIStroke", {Color = C.line, Thickness = 1, Transparency = 0.4}, win)
mk("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(18, 28, 48), Color3.fromRGB(10, 15, 27)), Rotation = 90}, win)
local winScale = mk("UIScale", {Scale = Config.UIScale}, win)

-- Tuyết: ít và nhỏ, chỉ rơi ở thanh bên (không lọt qua các thẻ nên không còn đốm bẩn)
local snowTweens = {}
local function makeSnow(parent, w, h)
	for _ = 1, 8 do
		local s, x = math.random(2, 3), math.random(6, math.max(w - 6, 7))
		local f = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.45 + math.random() * 0.3, Size = UDim2.fromOffset(s, s), Position = UDim2.fromOffset(x, -6), BorderSizePixel = 0}, parent)
		round(f, s)
		local t = TweenService:Create(f, TweenInfo.new(5 + math.random() * 5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false, math.random() * 4), {Position = UDim2.fromOffset(x + math.random(-14, 14), h + 6)})
		snowTweens[#snowTweens + 1] = t
		t:Play()
	end
end

local winToken = 0
local function showWin(v)
	winToken = winToken + 1
	local mine = winToken
	for _, t in ipairs(snowTweens) do
		if v then t:Play() else t:Pause() end
	end
	local base = Config.UIScale
	if v then
		win.Visible = true
		winScale.Scale = base * 0.9
		TweenService:Create(winScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = base}):Play()
	else
		TweenService:Create(winScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = base * 0.9}):Play()
		task.delay(0.15, function()
			if mine == winToken then win.Visible = false end
		end)
	end
end
local function toggleWin() showWin(not win.Visible) end
local function applyUIScale()
	W, H = fitSize()
	win.Size = UDim2.fromOffset(W, H)
	winScale.Scale = Config.UIScale
end

-- Thanh tiêu đề: nền trong suốt (tránh góc vuông lòi ra ngoài góc bo), avatar, tên, sọc kẹo mảnh
local titleBar = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), BorderSizePixel = 0}, win)
local tAvatar = mk("ImageLabel", {BackgroundColor3 = C.card, Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(12, 7), Image = ""}, titleBar)
round(tAvatar, 13)
avatars[#avatars + 1] = tAvatar
mk("UIStroke", {Color = C.red, Thickness = 1.5}, tAvatar)
mk("TextLabel", {BackgroundTransparency = 1, Text = "Frost Farm", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(46, 4), Size = UDim2.new(1, -100, 0, 18)}, titleBar)
mk("TextLabel", {BackgroundTransparency = 1, Text = "Giáng sinh an lành  ·  " .. lp.DisplayName, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(46, 21), Size = UDim2.new(1, -100, 0, 14)}, titleBar)
local stripe = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BorderSizePixel = 0}, titleBar)
local kp = {}
for i = 0, 8 do
	local col = (i % 2 == 0) and C.red or Color3.new(1, 1, 1)
	kp[#kp + 1] = ColorSequenceKeypoint.new(i / 9, col)
	kp[#kp + 1] = ColorSequenceKeypoint.new(math.min((i + 1) / 9 - 0.001, 1), col)
end
kp[#kp] = ColorSequenceKeypoint.new(1, kp[#kp].Value)
mk("UIGradient", {Color = ColorSequence.new(kp)}, stripe)
local closeBtn = mk("TextButton", {Text = "–", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.sub, BackgroundColor3 = C.card, AutoButtonColor = false, Size = UDim2.fromOffset(28, 22), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, -1)}, titleBar)
round(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function() showWin(false) end)
draggable(titleBar, win, nil, winScale)

-- Viên thuốc mở/thu menu: avatar + mũ ông già Noel + trạng thái farm
local pill = mk("Frame", {BackgroundColor3 = C.bg, Size = UDim2.fromOffset(184, 50), Position = UDim2.new(0, 14, 0.5, -25), ZIndex = 40}, gui)
round(pill, 25)
local pillStroke = mk("UIStroke", {Color = C.accent, Thickness = 1.5, Transparency = 0.15}, pill)
local pillScale = mk("UIScale", {Scale = 1}, pill)
local pAvatar = mk("ImageLabel", {BackgroundColor3 = C.card, Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(4, 4), ZIndex = 41, Image = ""}, pill)
round(pAvatar, 21)
avatars[#avatars + 1] = pAvatar
local hat = mk("Frame", {BackgroundColor3 = C.red, Size = UDim2.fromOffset(28, 17), Position = UDim2.fromOffset(6, -5), Rotation = -14, ZIndex = 43, BorderSizePixel = 0}, pill)
round(hat, 9)
local band = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(36, 7), Position = UDim2.fromOffset(3, 7), Rotation = -14, ZIndex = 44, BorderSizePixel = 0}, pill)
round(band, 4)
local pom = mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(9, 9), Position = UDim2.fromOffset(0, -8), ZIndex = 44, BorderSizePixel = 0}, pill)
round(pom, 5)
local pillTop = mk("TextLabel", {BackgroundTransparency = 1, Text = "Frost Farm", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(54, 7), Size = UDim2.fromOffset(122, 15), ZIndex = 41}, pill)
local pillSub = mk("TextLabel", {BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(54, 23), Size = UDim2.fromOffset(122, 14), ZIndex = 41}, pill)
local hpTrack = mk("Frame", {BackgroundColor3 = C.off, Position = UDim2.fromOffset(54, 40), Size = UDim2.fromOffset(120, 4), ZIndex = 41, BorderSizePixel = 0}, pill)
round(hpTrack, 2)
local hpFill = mk("Frame", {BackgroundColor3 = C.good, Size = UDim2.fromScale(1, 1), ZIndex = 42, BorderSizePixel = 0}, hpTrack)
round(hpFill, 2)
draggable(pill, pill, toggleWin, pillScale)
pill.MouseEnter:Connect(function() TweenService:Create(pillScale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1.05}):Play() end)
pill.MouseLeave:Connect(function() TweenService:Create(pillScale, TweenInfo.new(0.15), {Scale = 1}):Play() end)
bind(UIS.InputBegan, function(i, gp)
	if not gp and i.KeyCode == Enum.KeyCode.RightShift then toggleWin() end
end)

-- Thanh bên: nền trong suốt, vạch ngăn mảnh, tuyết rơi phía trên
local SIDEW = 98
local side = mk("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(0, SIDEW, 1, -40), BorderSizePixel = 0}, win)
mk("UIListLayout", {Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder}, side)
mk("UIPadding", {PaddingTop = UDim.new(0, 10)}, side)
mk("Frame", {BackgroundColor3 = C.line, BackgroundTransparency = 0.72, Size = UDim2.new(0, 1, 1, -40), Position = UDim2.fromOffset(SIDEW, 40), BorderSizePixel = 0}, win)
local snowLayer = mk("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(0, SIDEW, 1, -40), ClipsDescendants = true, BorderSizePixel = 0}, win)
makeSnow(snowLayer, SIDEW, HBASE)
local content = mk("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(SIDEW + 8, 48), Size = UDim2.new(1, -(SIDEW + 14), 1, -54)}, win)

local tabs, tabOrder = {}, 0
local rebuildTeleport
local function selectTab(name)
	for n, t in pairs(tabs) do
		local on, f = n == name, t.page.frame
		TweenService:Create(t.btn, TweenInfo.new(0.15), {BackgroundTransparency = on and 0 or 1, TextColor3 = on and C.accent or C.sub}):Play()
		TweenService:Create(t.bar, TweenInfo.new(0.15), {BackgroundTransparency = on and 0 or 1}):Play()
		if on and not f.Visible then
			f.Position = UDim2.fromOffset(12, 0)
			f.Visible = true
			TweenService:Create(f, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.fromOffset(0, 0)}):Play()
		elseif not on then
			f.Visible = false
		end
	end
	if name == "Tele" and rebuildTeleport then rebuildTeleport() end
end
local function newPage(name)
	local sf = mk("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.line, Visible = false}, content)
	mk("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, sf)
	mk("UIPadding", {PaddingBottom = UDim.new(0, 8), PaddingRight = UDim.new(0, 7)}, sf)
	local p = {frame = sf, order = 0}
	function p:next()
		self.order = self.order + 1
		return self.order
	end
	tabOrder = tabOrder + 1
	local btn = mk("TextButton", {Text = name, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = C.sub, BackgroundColor3 = C.card2, BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.new(1, -14, 0, 32), LayoutOrder = tabOrder}, side)
	round(btn, 8)
	local bar = round(mk("Frame", {BackgroundColor3 = C.accent, BackgroundTransparency = 1, Size = UDim2.new(0, 3, 0.55, 0), Position = UDim2.new(0, 0, 0.225, 0), BorderSizePixel = 0}, btn), 2)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	tabs[name] = {page = p, btn = btn, bar = bar}
	return p
end

local function card(p, h)
	local f = mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), LayoutOrder = p:next()}, p.frame)
	round(f, 8)
	mk("UIStroke", {Color = C.line, Thickness = 1, Transparency = 0.72}, f)
	return f
end
local function label(parent, text, size, color, x, y, w, font, align)
	return mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = font or Enum.Font.GothamMedium, TextSize = size, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(x, y), Size = w}, parent)
end
local function section(p, text)
	mk("TextLabel", {BackgroundTransparency = 1, Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.accent, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = p:next()}, p.frame)
end
-- Hộp chữ tự giãn theo nội dung (h là chiều cao tối thiểu)
local function infoBox(p, h)
	local l = mk("TextLabel", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, h), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next(), Font = Enum.Font.Gotham, TextSize = 12, LineHeight = 1.12, TextColor3 = C.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = ""}, p.frame)
	round(l, 8)
	mk("UIStroke", {Color = C.line, Thickness = 1, Transparency = 0.72}, l)
	mk("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 8)}, l)
	return l
end

local function toggle(p, text, get, set, hint)
	local row = card(p, hint and 46 or 36)
	label(row, text, 13, C.text, 12, hint and 5 or 0, UDim2.new(1, -66, 0, hint and 20 or 36))
	if hint then label(row, hint, 11, C.sub, 12, 25, UDim2.new(1, -66, 0, 16), Enum.Font.Gotham) end
	local sw = mk("TextButton", {Text = "", AutoButtonColor = false, BackgroundColor3 = C.off, Size = UDim2.fromOffset(36, 20), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0)}, row)
	round(sw, 10)
	local knob = round(mk("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(3, 3)}, sw), 7)
	local function refresh(anim)
		local on = get()
		local pos, col = on and UDim2.fromOffset(19, 3) or UDim2.fromOffset(3, 3), on and C.accent or C.off
		if anim then
			TweenService:Create(knob, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = pos}):Play()
			TweenService:Create(sw, TweenInfo.new(0.14), {BackgroundColor3 = col}):Play()
		else
			knob.Position, sw.BackgroundColor3 = pos, col
		end
	end
	sw.MouseButton1Click:Connect(function()
		set(not get())
		refresh(true)
	end)
	refresh(false)
	return {refresh = refresh}
end

local function button(p, text, fn)
	local b = mk("TextButton", {Text = text, AutoButtonColor = false, BackgroundColor3 = C.card2, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 13, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = p:next()}, p.frame)
	round(b, 8)
	mk("UIStroke", {Color = C.line, Thickness = 1, Transparency = 0.65}, b)
	b.MouseEnter:Connect(function() TweenService:Create(b, TweenInfo.new(0.1), {BackgroundColor3 = C.hover}):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(b, TweenInfo.new(0.15), {BackgroundColor3 = C.card2}):Play() end)
	b.MouseButton1Click:Connect(function()
		pulse(b, C.card2)
		fn(b)
	end)
	return b
end

-- fmt: chuỗi string.format hoặc hàm nhận giá trị trả về chữ hiển thị
local function slider(p, text, min, max, step, get, set, fmt)
	fmt = fmt or "%d"
	local row = card(p, 50)
	label(row, text, 13, C.text, 12, 6, UDim2.new(0.68, 0, 0, 18))
	local val = label(row, "", 12, C.accent, 0, 6, UDim2.new(0.32, -12, 0, 18), Enum.Font.GothamBold, Enum.TextXAlignment.Right)
	val.Position = UDim2.new(0.68, 0, 0, 6)
	local track = round(mk("Frame", {BackgroundColor3 = C.off, Size = UDim2.new(1, -28, 0, 4), Position = UDim2.new(0, 14, 0, 35)}, row), 2)
	local fill = round(mk("Frame", {BackgroundColor3 = C.accent, Size = UDim2.fromScale(0, 1)}, track), 2)
	local knob = round(mk("Frame", {BackgroundColor3 = C.text, Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5)}, track), 6)
	local hit = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0, -11)}, track)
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
		end
	end)
	render()
end
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

-- Danh sách chọn: chỉ tạo mục khi mở, đóng thì huỷ
local function dropdown(p, text, getOptions, getCurrent, onPick)
	local holder = round(mk("Frame", {BackgroundColor3 = C.card, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next(), ClipsDescendants = true}, p.frame), 8)
	mk("UIStroke", {Color = C.line, Thickness = 1, Transparency = 0.72}, holder)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local head = mk("TextButton", {Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 1}, holder)
	label(head, text, 13, C.text, 12, 0, UDim2.new(0.45, 0, 1, 0))
	local cur = label(head, "", 12, C.accent, 0, 0, UDim2.new(0.55, -30, 1, 0), Enum.Font.Gotham, Enum.TextXAlignment.Right)
	cur.Position = UDim2.new(0.45, 0, 0, 0)
	local arrow = mk("TextLabel", {BackgroundTransparency = 1, Text = "v", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.sub, Position = UDim2.new(1, -26, 0, 0), Size = UDim2.fromOffset(20, 36)}, head)
	local list = mk("ScrollingFrame", {Visible = false, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 2, BackgroundColor3 = C.side, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.line}, holder)
	mk("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, list)
	local function updateCur() cur.Text = tostring(getCurrent() or "-") end
	local function close()
		list.Visible, arrow.Text = false, "v"
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
	end
	head.MouseButton1Click:Connect(function()
		if list.Visible then close() return end
		list.Visible, arrow.Text = true, "^"
		for idx, opt in ipairs(getOptions()) do
			local b = mk("TextButton", {Text = "  " .. opt.label, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = (opt.value == getCurrent()) and C.accent or C.text, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.side, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = idx}, list)
			b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
			b.MouseLeave:Connect(function() b.BackgroundColor3 = C.side end)
			b.MouseButton1Click:Connect(function()
				onPick(opt.value)
				updateCur()
				close()
			end)
		end
	end)
	updateCur()
end

local function makeList(p)
	local holder = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = p:next()}, p.frame)
	mk("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, holder)
	local order, api = 0, {}
	function api.clear()
		for _, c in ipairs(holder:GetChildren()) do
			if not c:IsA("UIListLayout") then c:Destroy() end
		end
		order = 0
	end
	function api.head(t)
		order = order + 1
		mk("TextLabel", {BackgroundTransparency = 1, Text = t, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.accent, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order}, holder)
	end
	function api.item(text, fn)
		order = order + 1
		local b = mk("TextButton", {Text = text, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = C.card, AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order}, holder)
		round(b, 8)
		mk("UIStroke", {Color = C.line, Thickness = 1, Transparency = 0.78}, b)
		mk("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10)}, b)
		b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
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
local farmInfo = infoBox(pFarm, 92)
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
slider(pFarm, "Khoảng cách đứng", 3, 14, 0.5, function() return Config.FarmDist end, function(v)
	Config.FarmDist = v
	Run.reach = v
end, "%.1f studs")
slider(pFarm, "Độ cao đứng", 0, 12, 0.5, function() return Config.FarmHeight end, function(v) Config.FarmHeight = v end, "%.1f studs")
toggle(pFarm, "Tự canh tầm đánh", function() return State.AutoReach end, function(v)
	State.AutoReach = v
	Run.reach = Config.FarmDist
end, "Không trúng thì lại gần, trúng đều thì lùi xa dần")
slider(pFarm, "Nhịp đánh (nhỏ = nhanh)", 0.5, 1.5, 0.05, function() return Config.SpeedMul end, function(v) Config.SpeedMul = v end, "x%.2f")
toggle(pFarm, "Nhảy thẳng tới quái", function() return Config.FastHop end, function(v) Config.FastHop = v end, "Tắt thì di chuyển bằng tween")

section(pFarm, "GOM QUÁI")
toggle(pFarm, "Gom quái", function() return State.Bring end, function(v)
	State.Bring = v
	if v and not isnetworkowner then toast("Executor thiếu isnetworkowner: gom quái sẽ không chạy") end
end, "Chỉ gom quái mà client giữ quyền vật lý")
toggle(pFarm, "Quét điểm spawn khi thiếu quái", function() return State.Sweep end, function(v) State.Sweep = v end, "Ghé điểm spawn khác để nạp thêm quái cần gom")
slider(pFarm, "Gom tối thiểu (con)", 1, 8, 1, function() return Config.BringMin end, function(v) Config.BringMin = v end)
slider(pFarm, "Gom tối đa (con)", 1, 15, 1, function() return Config.BringMax end, function(v) Config.BringMax = v end)
slider(pFarm, "Bán kính gom", 50, 500, 10, function() return Config.BringRadius end, function(v) Config.BringRadius = v end, "%d studs")

section(pFarm, "AN TOÀN")
toggle(pFarm, "Lùi lên cao khi máu thấp", function() return State.SafeMode end, function(v) State.SafeMode = v end, "Treo trên cao chờ hồi máu")
slider(pFarm, "Lùi khi máu dưới", 0.10, 0.60, 0.05, function() return Config.SafeLow end, function(v) Config.SafeLow = v end, pct)
toggle(pFarm, "Tự né khi máu thấp", function() return State.AutoDodge end, function(v) State.AutoDodge = v end, "Bấm nút Né của game khi vừa bị đánh")
slider(pFarm, "Né khi máu dưới", 0.20, 0.90, 0.05, function() return Config.DodgeHp end, function(v) Config.DodgeHp = v end, pct)
button(pFarm, "Thử né ngay", function()
	task.spawn(function()
		ensureDodgeButton()
		local t0 = os.clock()
		while Dodge.scanning and os.clock() - t0 < 4 do task.wait(0.1) end
		if doDodge(true) then
			Run.pendingToast = "Đã gửi lệnh né (" .. Dodge.method .. ")"
		else
			Run.pendingToast = "Không bấm được né: " .. Dodge.how
		end
	end)
end)

section(pFarm, "NHIỆM VỤ VÀ PHẠM VI")
toggle(pFarm, "Auto Quest", function() return State.Quest end, function(v) State.Quest = v end, "Nhận quest bằng tay 1 lần để script học")
slider(pFarm, "Bán kính chế độ Quanh đây", 50, 800, 10, function() return Config.AroundRadius end, function(v) Config.AroundRadius = v end)
slider(pFarm, "Cho phép đánh cao hơn level", 0, 60, 1, function() return Config.LevelMargin end, function(v) Config.LevelMargin = v end)

section(pFarm, "CHẨN ĐOÁN KHI KẸT")
local diagInfo = infoBox(pFarm, 128)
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
section(pMisc, "TIỆN ÍCH")
button(pMisc, "Lưu cài đặt", function() toast(saveSettings() and "Đã lưu FrostFarm.json" or "Executor không có writefile") end)
button(pMisc, "Nạp cài đặt", function() toast(loadSettings() and "Đã nạp, chạy lại script để thấy công tắc" or "Chưa có file") end)
button(pMisc, "Vào lại server", function() pcall(function() TeleportService:Teleport(game.PlaceId, lp) end) end)
button(pMisc, "Gỡ script", function()
	if env.FrostFarmUnload then env.FrostFarmUnload() end
end)

-- ===== Cập nhật nhãn (0.3 giây, chỉ phần đang hiển thị) =====
local fabOn = false
task.spawn(function()
	while Alive do
		task.wait(0.3)
		if Run.pendingToast then
			toast(Run.pendingToast)
			Run.pendingToast = nil
		end
		if State.Farm ~= fabOn then
			fabOn = State.Farm
			TweenService:Create(pillStroke, TweenInfo.new(0.3), {Color = fabOn and C.good or C.accent}):Play()
		end
		local h = hum()
		pillTop.Text = (State.Farm and "● " or "○ ") .. Run.status
		pillSub.Text = string.format("Lv %d  |  Giết %d  |  %d DPS", myLevel(), Run.kills, math.floor(currentDps()))
		local ratio = (h and h.MaxHealth > 0) and h.Health / h.MaxHealth or 0
		TweenService:Create(hpFill, TweenInfo.new(0.25), {Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = ratio < Config.SafeLow and C.red or C.good}):Play()
		if win.Visible then
			local modeText = ({Level = "Auto theo level", Around = "Quanh đây (" .. Config.AroundRadius .. " studs)", Manual = "Quái: " .. tostring(Config.TargetName), Boss = "Boss: " .. tostring(Config.BossName)})[Config.Mode]
			local learned = "chưa (nhận quest bằng tay 1 lần)"
			if type(Learned) == "table" then learned = tostring(Learned.Table) .. " #" .. tostring(Learned.Number) end
			local gomText = State.Bring and string.format("Gom: tụ %d/%d (không quyền %d, xa %d)", Run.bring.moved + Run.bring.held, Run.bring.cand, Run.bring.notOwned, Run.bring.far) or "Gom: tắt"
			farmInfo.Text = string.format("Trạng thái: %s\nChế độ: %s\nCấp %d  |  Giết %d  |  DPS %d  |  FPS %d\nĐòn: %s  |  Trúng thật %d%%\nTầm đứng: %.1f / %.1f studs  |  %s\nNé: %s  |  Quest: %s", Run.status, modeText, myLevel(), Run.kills,
				math.floor(currentDps()), math.floor(fpsAvg), M1.seen and "theo config game" or "mặc định 0.5s", hitRate(), Run.reach, Config.FarmDist, gomText,
				Dodge.btn and "đã thấy nút" or "chưa thấy nút", learned)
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
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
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
