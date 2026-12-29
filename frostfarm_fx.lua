task.spawn(function()
--[[
  Frost Farm FX | lớp hiệu ứng chạy RIÊNG sau khi menu đã dựng xong.
  Bản Liquid Glass: tìm cửa sổ theo tên FFWin / nút nổi FFPill (do frostfarm_ui.lua đặt).
  Thêm: viền kính xoay màu chậm, gợn sóng khi bấm nút, vòng sáng lan quanh nút nổi khi đang cày.
  Lỗi ở file này không ảnh hưởng menu và vòng farm.
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local host = (gethui and gethui()) or game:GetService("CoreGui")
local gui = host:FindFirstChild("FrostFarm") or host:WaitForChild("FrostFarm", 10)
if not gui then
	warn("[FrostFarmFX] không thấy giao diện FrostFarm, bỏ qua")
	return
end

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

local win = gui:FindFirstChild("FFWin")
local pill = gui:FindFirstChild("FFPill")

-- ===== Nút: co nhẹ khi nhấn + gợn sóng =====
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
	local par = b.Parent
	if par and par:IsA("GuiObject") and par.Size.Y.Offset == 6 then return end   -- vùng chạm của thanh trượt
	local us = Instance.new("UIScale")
	us.Parent = b
	bind(b.InputBegan, function(i)
		if not isPress(i) then return end
		tw(us, 0.07, {Scale = 0.965})
		task.delay(0.12, function()
			if us.Parent then tw(us, 0.2, {Scale = 1}, Enum.EasingStyle.Back) end
		end)
		local sz = b.AbsoluteSize
		if sz.X < 90 or sz.Y < 30 then return end
		local s = scaleAbove(b) + (us.Scale > 0 and us.Scale or 1) - 1
		if s <= 0 then s = 1 end
		local lx = (i.Position.X - b.AbsolutePosition.X) / s
		local ly = (i.Position.Y - b.AbsolutePosition.Y) / s
		b.ClipsDescendants = true
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromOffset(lx, ly)
		r.Size = UDim2.fromOffset(0, 0)
		r.BackgroundColor3 = Color3.new(1, 1, 1)
		r.BackgroundTransparency = 0.84
		r.BorderSizePixel = 0
		r.ZIndex = b.ZIndex + 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = r
		r.Parent = b
		local d = math.max(sz.X, sz.Y) / s * 1.7
		tw(r, 0.45, {Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1})
		task.delay(0.5, function() if r.Parent then r:Destroy() end end)
	end)
end
local function consider(d)
	if not alive then return end
	if d:IsA("GuiButton") then safe("nút", function() setupButton(d) end) end
end
for _, d in ipairs(gui:GetDescendants()) do consider(d) end
bind(gui.DescendantAdded, function(d)
	if d:IsA("GuiButton") then task.defer(consider, d) end
end)

-- ===== Viền kính xoay màu chậm =====
safe("viền xoay", function()
	if not win then return end
	local st = win:FindFirstChildOfClass("UIStroke")
	if not st then return end
	local g = st:FindFirstChildOfClass("UIGradient")
	if not g then
		g = Instance.new("UIGradient")
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(120, 214, 255)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		})
		g.Parent = st
	end
	local t0 = os.clock()
	bind(RunService.RenderStepped, function()
		if win.Visible then g.Rotation = ((os.clock() - t0) * 26) % 360 end
	end)
end)

-- ===== Vòng sáng lan quanh nút nổi khi đang cày =====
safe("sóng nút nổi", function()
	if not pill then return end
	local statL
	for _, d in ipairs(pill:GetDescendants()) do
		if d:IsA("TextLabel") and (d.Text == "FARM" or d.Text == "CÀY" or d.Text == "OFF" or d.Text == "TẮT") then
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
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = r
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(120, 220, 190)
		s.Thickness = 2
		s.Transparency = 0.4
		s.Parent = r
		r.Parent = pill
		tw(r, 1.2, {Size = UDim2.new(1, 24, 1, 24)})
		tw(s, 1.2, {Transparency = 1})
		task.delay(1.3, function() if r.Parent then r:Destroy() end end)
	end
	task.spawn(function()
		while alive do
			if statL.Text == "FARM" or statL.Text == "CÀY" then
				ping()
				task.wait(1.6)
			else
				task.wait(0.4)
			end
		end
	end)
end)

print("[FrostFarmFX] đã nạp hiệu ứng Liquid Glass")

end)
return __ffResult