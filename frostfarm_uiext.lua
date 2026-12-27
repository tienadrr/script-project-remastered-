-- Frost Farm UI EXT (Aurora): làm sáng giao diện cũ, nút avatar người chơi, thêm điều khiển bay/đòn.
-- Chạy trong phạm vi hàm UI (thấy win, pill, pFarm, toggle, slider...). CHƯA CHẠY THỬ trong game.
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

-- Chèn nhóm điều khiển mới vào tab Farm ngay dưới các danh sách chọn (vị trí 6)
local function addAt(pos, build)
	local before = {}
	for _, c in ipairs(pFarm.frame:GetChildren()) do before[c] = true end
	build()
	local added = {}
	for _, c in ipairs(pFarm.frame:GetChildren()) do
		if not before[c] and c:IsA("GuiObject") then added[#added + 1] = c end
	end
	table.sort(added, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	for _, c in ipairs(pFarm.frame:GetChildren()) do
		if before[c] and c:IsA("GuiObject") and c.LayoutOrder >= pos then c.LayoutOrder = c.LayoutOrder + #added end
	end
	for i, c in ipairs(added) do c.LayoutOrder = pos + i - 1 end
end

local bayInfo
addAt(6, function()
	section(pFarm, "BAY VÀ ĐÒN SIÊU TỐC")
	bayInfo = infoBox(pFarm, 40)
	slider(pFarm, "Tốc độ bay", 100, 1000, 50, function() return Config.FlySpeed end, function(v)
		Config.FlySpeed = v
		if Run.fly then Run.fly.scale = 1 end
	end, "%d studs/s")
	toggle(pFarm, "Đòn siêu nhanh", function() return State.Turbo end, function(v)
		State.Turbo = v
		Run.pace = 1
	end, "Thử nhanh hơn cooldown, tự lùi khi trượt")
	toggle(pFarm, "Chặn Kick từ client", function() return State.AntiKick end, function(v) State.AntiKick = v end, "Server kick thì không chặn được")
end)

task.spawn(function()
	while Alive do
		task.wait(0.5)
		if win.Visible and bayInfo then
			local f = Run.fly
			bayInfo.Text = string.format("Bay: %d studs/s (hệ số x%.2f)  |  Nhịp đòn x%.2f", math.floor(math.clamp(Config.FlySpeed * (f and f.scale or 1), 120, 1000)), f and f.scale or 1, Run.pace)
		end
	end
end)
