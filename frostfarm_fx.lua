--[[
  Frost Farm FX | lớp hiệu ứng giao diện chạy RIÊNG sau khi menu đã dựng xong.
  CHƯA CHẠY THỬ trong game. Không sửa frostfarm_ui.lua; chỉ thêm hiệu ứng lên giao diện có sẵn nên nếu file này lỗi thì menu và farm vẫn chạy bình thường.
  Thêm: nhấn nút co nhẹ + gợn sóng, viền thẻ sáng khi rê chuột, bóng nhiều lớp quanh cửa sổ, viền cửa sổ chuyển màu xoay chậm,
  sóng lan quanh pill khi đang FARM. Nút/thẻ tạo sau này (danh sách Tele, dropdown) cũng tự có hiệu ứng.
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local host = (gethui and gethui()) or game:GetService("CoreGui")
local gui = host:FindFirstChild("FrostFarm") or host:WaitForChild("FrostFarm", 10)
if not gui then
	warn("[FrostFarmFX] không thấy giao diện FrostFarm, bỏ qua")
	return
end

local ACCENT = Color3.fromRGB(112, 207, 235)
local GOOD = Color3.fromRGB(88, 196, 158)
local alive, conns = true, {}
local function bind(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end
gui.Destroying:Connect(function()
	alive = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end)

local function tw(o, t, props, style, dir)
	local x = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
local function safe(name, fn)
	local ok, err = pcall(fn)
	if not ok then warn("[FrostFarmFX] " .. name .. ": " .. tostring(err)) end
end

-- Nhận diện cửa sổ chính và pill theo kích thước / ZIndex đã đặt trong frostfarm_ui.lua
local win, pill
for _, c in ipairs(gui:GetChildren()) do
	if c:IsA("Frame") then
		if c.ClipsDescendants and c.ZIndex == 30 then win = c end
		if c.Size.X.Offset == 176 and c.Size.Y.Offset == 44 then pill = c end
	end
end

-- ===== Nút: co nhẹ khi nhấn + gợn sóng (nút đủ lớn) =====
local handledBtn = setmetatable({}, {__mode = "k"})
local function scaleAbove(o)
	local s, cur = 1, o.Parent
	while cur and cur ~= gui do
		local u = cur:FindFirstChildOfClass("UIScale")
		if u then s = s * u.Scale end
		cur = cur.Parent
	end
	return s
end
local function setupButton(b)
	if handledBtn[b] then return end
	handledBtn[b] = true
	if b.Name == "SnowHitZone" then return end
	local par = b.Parent
	if par and par:IsA("GuiObject") and par.Size.Y.Offset == 5 then return end   -- vùng chạm của thanh trượt
	local us = Instance.new("UIScale")
	us.Parent = b
	bind(b.InputBegan, function(i)
		if not isPress(i) then return end
		tw(us, 0.07, {Scale = 0.965})
		task.delay(0.12, function()
			if us.Parent then tw(us, 0.2, {Scale = 1}, Enum.EasingStyle.Back) end
		end)
		local sz = b.AbsoluteSize
		if sz.X < 100 or sz.Y < 34 then return end
		local s = scaleAbove(b)
		local lx = (i.Position.X - b.AbsolutePosition.X) / s
		local ly = (i.Position.Y - b.AbsolutePosition.Y) / s
		b.ClipsDescendants = true
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromOffset(lx, ly)
		r.Size = UDim2.fromOffset(0, 0)
		r.BackgroundColor3 = Color3.new(1, 1, 1)
		r.BackgroundTransparency = 0.82
		r.BorderSizePixel = 0
		r.ZIndex = b.ZIndex + 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = r
		r.Parent = b
		local d = math.max(sz.X, sz.Y) / s * 1.7
		tw(r, 0.45, {Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1})
		task.delay(0.5, function() r:Destroy() end)
	end)
end

-- ===== Thẻ: viền sáng khi rê chuột =====
local handledStroke = setmetatable({}, {__mode = "k"})
local function setupStroke(st)
	if handledStroke[st] then return end
	handledStroke[st] = true
	local par = st.Parent
	if not (par and par:IsA("GuiObject")) or par == win or par == pill then return end
	local baseT, baseC = st.Transparency, st.Color
	if baseT < 0.85 or baseT > 0.95 then return end
	if win and not par:IsDescendantOf(win) then return end
	bind(par.MouseEnter, function() tw(st, 0.14, {Transparency = 0.55, Color = ACCENT}) end)
	bind(par.MouseLeave, function() tw(st, 0.2, {Transparency = baseT, Color = baseC}) end)
end

local function consider(d)
	if not alive then return end
	if d:IsA("GuiButton") then
		safe("nút", function() setupButton(d) end)
	elseif d:IsA("UIStroke") then
		safe("viền thẻ", function() setupStroke(d) end)
	end
end
for _, d in ipairs(gui:GetDescendants()) do consider(d) end
bind(gui.DescendantAdded, function(d)
	if d:IsA("GuiButton") or d:IsA("UIStroke") then task.defer(consider, d) end
end)

-- ===== Đổ bóng gọn: không tạo mảng đen dày tràn khỏi cửa sổ =====
safe("bóng cửa sổ", function()
	if not win then return end
	local shadow = Instance.new("Frame")
	shadow.Name = "FxShadow"
	shadow.BackgroundTransparency = 1
	shadow.BorderSizePixel = 0
	shadow.Active = false
	shadow.ZIndex = 29
	shadow.Parent = gui
	for i = 1, 3 do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(1, i * 5, 1, i * 5)
		f.BackgroundColor3 = Color3.fromRGB(5, 12, 24)
		f.BackgroundTransparency = 0.92 + i * 0.02
		f.BorderSizePixel = 0
		f.ZIndex = 29
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 16 + i * 3)
		c.Parent = f
		f.Parent = shadow
	end
	local function sync()
		shadow.Visible = win.Visible
		local p, s = win.AbsolutePosition, win.AbsoluteSize
		shadow.Position = UDim2.fromOffset(p.X, p.Y + 4)
		shadow.Size = UDim2.fromOffset(s.X, s.Y)
	end
	bind(win:GetPropertyChangedSignal("AbsolutePosition"), sync)
	bind(win:GetPropertyChangedSignal("AbsoluteSize"), sync)
	bind(win:GetPropertyChangedSignal("Visible"), sync)
	sync()
end)

-- ===== Viền cửa sổ chuyển màu xoay chậm =====
safe("viền chuyển màu", function()
	if not win then return end
	local st = win:FindFirstChildOfClass("UIStroke")
	if not st then return end
	st.Transparency = 0.62
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, ACCENT),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(235, 242, 250)),
		ColorSequenceKeypoint.new(1, ACCENT),
	})
	g.Parent = st
	local t0 = os.clock()
	bind(RunService.RenderStepped, function()
		if win.Visible then g.Rotation = ((os.clock() - t0) * 28) % 360 end
	end)
end)

-- ===== Sóng lan quanh pill khi đang FARM =====
safe("sóng pill", function()
	if not pill then return end
	local statL
	for _, d in ipairs(pill:GetDescendants()) do
		if d:IsA("TextLabel") and d.TextSize == 9 then
			statL = d
			break
		end
	end
	if not statL then return end
	local function ping()
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromScale(0.5, 0.5)
		r.Size = UDim2.fromScale(1, 1)
		r.BackgroundTransparency = 1
		r.BorderSizePixel = 0
		r.ZIndex = 59
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 22)
		c.Parent = r
		local s = Instance.new("UIStroke")
		s.Color = GOOD
		s.Thickness = 2
		s.Transparency = 0.35
		s.Parent = r
		r.Parent = pill
		tw(r, 1.2, {Size = UDim2.new(1, 22, 1, 22)})
		tw(s, 1.2, {Transparency = 1})
		task.delay(1.3, function() r:Destroy() end)
	end
	task.spawn(function()
		while alive do
			if statL.Text == "FARM" then
				ping()
				task.wait(1.6)
			else
				task.wait(0.4)
			end
		end
	end)
end)

print("[FrostFarmFX] đã nạp hiệu ứng giao diện")
