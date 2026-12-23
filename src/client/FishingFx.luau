-- 낚시의 3D 모습 (GAME_RULES.md '빙어 낚시'). 서버가 캐릭터 속성 FishingState·FishingHole·FishingTension·FishingCatch에
-- 적은 것을 보고 모든 사람의 자세·낚싯대 휨·찌·느낌표·물보라·잡힌 빙어를 내 화면에서 그린다.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Catalog = require(Shared:WaitForChild("Catalog"))

local FishingFx = {}

-- 내 낚시는 서버를 기다리지 않고 바로 반응한다 (FishingUI가 적는다): { state = string?, tension = number? }
FishingFx.Mine = {}

local MAX_DISTANCE = 160 -- 카메라가 이보다 멀면 그리지 않는다
local CATCH_SIZE = 2.2 -- 낚싯줄에 매달린 빙어의 가장 긴 변(스터드)
local WATER_COLOR = Color3.fromRGB(170, 220, 255)
local GALAXY_COLORS = { Color3.fromRGB(150, 90, 255), Color3.fromRGB(80, 140, 255), Color3.fromRGB(255, 255, 255) }

-- 효과음 (Roblox에 들어 있는 기본 소리. 바꾸려면 rbxassetid://숫자 로 적는다)
local SOUNDS = {
	cast = { "rbxasset://sounds/impact_water.mp3", 0.3, 1.2 }, -- 찌가 물에 떨어질 때
	sink = { "rbxasset://sounds/impact_water.mp3", 0.7, 1.6 }, -- 찌가 잠길 때
	bite = { "rbxasset://sounds/electronicpingshort.wav", 0.6, 1.1 }, -- 입질 알림
	line = { "rbxasset://sounds/switch.wav", 0.6, 0.7 }, -- 줄이 당겨질 때
	splash = { "rbxasset://sounds/impact_water.mp3", 0.45, 1 }, -- 빙어가 버둥거릴 때
	catch = { "rbxasset://sounds/impact_water.mp3", 0.8, 0.9 }, -- 빙어가 튀어나올 때
}

----------------------------------------------------------------
-- 작은 도구
----------------------------------------------------------------

local function playSound(name: string, parent: Instance)
	local spec = SOUNDS[name]
	local sound = Instance.new("Sound")
	sound.SoundId = spec[1]
	sound.Volume = spec[2]
	sound.PlaybackSpeed = spec[3]
	sound.RollOffMaxDistance = 90
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 4)
end

local function ghostPart(position: Vector3, life: number): Part
	local p = Instance.new("Part")
	p.Name = "FishingFx"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(position)
	p.Parent = workspace
	Debris:AddItem(p, life)
	return p
end

local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number, life: number)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.4
	e.Size = NumberSequence.new(size, 0)
	e.Transparency = NumberSequence.new(0, 0.6)
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.SpreadAngle = Vector2.new(35, 35)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, -workspace.Gravity * 0.2, 0)
	e.Rate = 0
	e.Parent = ghostPart(position, life + 1)
	e:Emit(count)
end

-- 물결: 가는 고리가 퍼지며 사라진다
local function ripple(position: Vector3)
	local anchor = ghostPart(position + Vector3.new(0, 0.04, 0), 1.2)
	local ring = Instance.new("CylinderHandleAdornment")
	ring.Adornee = anchor
	ring.CFrame = CFrame.Angles(math.rad(90), 0, 0)
	ring.Height = 0.02
	ring.Radius = 0.4
	ring.InnerRadius = 0.3
	ring.Color3 = Color3.fromRGB(225, 242, 255)
	ring.Transparency = 0.2
	ring.Parent = anchor
	TweenService:Create(ring, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Radius = 2,
		InnerRadius = 1.93,
		Transparency = 1,
	}):Play()
end

-- 글자 없이 그린 작은 빙어 그림 (게이지·빙어 수·+1에 쓴다)
function FishingFx.FishIcon(parent: Instance, width: number): Frame
	local holder = Instance.new("Frame")
	holder.Name = "FishIcon"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(width, width * 0.55)
	holder.Parent = parent
	local function blob(x: number, y: number, w: number, h: number, color: Color3, rotation: number?, round: boolean?)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.Rotation = rotation or 0
		f.Parent = holder
		if round ~= false then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = f
		end
	end
	local silver = Color3.fromRGB(236, 244, 255)
	blob(0.84, 0.5, 0.2, 0.34, silver, 45, false) -- 꼬리
	blob(0.43, 0.5, 0.8, 0.66, silver)
	blob(0.2, 0.42, 0.08, 0.15, Color3.fromRGB(30, 36, 60)) -- 눈
	return holder
end

----------------------------------------------------------------
-- 등급 연출 (구멍 위치에서)
----------------------------------------------------------------

local function rarityReveal(position: Vector3, rarity: number)
	local r = Rarity.List[rarity]
	burst(position, WATER_COLOR, 14, 14, 0.35, 0.9)
	ripple(position)
	local anchor = ghostPart(position, 6)
	local sound = Instance.new("Sound")
	sound.SoundId = Config.GACHA_RARITY_SOUND_IDS[math.max(rarity, 3)] or ""
	sound.Volume = 0.7
	sound.RollOffMaxDistance = 90
	sound.Parent = anchor
	sound:Play()
	if rarity < 3 then
		return
	end
	burst(position + Vector3.new(0, 1, 0), r.color, 10 + rarity * 3, 10, 0.5, 1.4)
	if rarity >= 6 then
		-- 미스틱: 물기둥과 빛 / 시크릿: 은하수 빛이 높이 솟는다
		local secret = rarity >= Rarity.Count
		local column = Instance.new("Part")
		column.Name = "FishingColumn"
		column.Shape = Enum.PartType.Cylinder
		column.Anchored = true
		column.CanCollide = false
		column.CanQuery = false
		column.CanTouch = false
		column.Material = Enum.Material.Glass
		column.Color = if secret then GALAXY_COLORS[1] else Color3.fromRGB(120, 190, 255)
		column.Transparency = 0.35
		column.Size = Vector3.new(0.2, 2.4, 2.4)
		column.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
		column.Parent = workspace
		local height = if secret then 30 else 14
		TweenService:Create(column, TweenInfo.new(if secret then 1.6 else 0.5), {
			Size = Vector3.new(height, 2.4, 2.4),
			CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		}):Play()
		task.delay(if secret then 3 else 1.4, function()
			TweenService:Create(column, TweenInfo.new(0.8), { Transparency = 1 }):Play()
		end)
		Debris:AddItem(column, if secret then 4 else 2.4)
		local light = Instance.new("PointLight")
		light.Color = if secret then GALAXY_COLORS[2] else Color3.fromRGB(200, 235, 255)
		light.Range = 30
		light.Brightness = 4
		light.Parent = anchor
		TweenService:Create(light, TweenInfo.new(if secret then 4 else 1.6), { Brightness = 0 }):Play()
	end
end

----------------------------------------------------------------
-- 잡힌 빙어 (내 화면에서만 만든다)
----------------------------------------------------------------

local function catchModel(decoId: string): (Model?, CFrame?)
	local deco = Catalog.DecorationById[decoId]
	local folder = ReplicatedStorage:FindFirstChild("DecorationModels")
	local source = deco and folder and folder:FindFirstChild(deco.model or deco.id)
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	else
		model = Instance.new("Model")
		local p = Instance.new("Part")
		p.Size = Vector3.new(1.8, 0.5, 0.3)
		p.Color = Color3.fromRGB(206, 218, 232)
		p.Parent = model
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local _, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	if longest <= 0 then
		model:Destroy()
		return nil, nil
	end
	model:ScaleTo(model:GetScale() * CATCH_SIZE / longest)
	local center = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(center.Position)
	-- 빙어는 주둥이(+X)를 위로 세운다
	local upright = if string.find(decoId, "Smelt") then CFrame.Angles(0, 0, math.rad(90)) else CFrame.identity
	return model, upright
end

local function sparkle(part: BasePart, decoId: string)
	local e = Instance.new("ParticleEmitter")
	e.Color = if decoId == "FishGalaxySmelt"
		then ColorSequence.new(GALAXY_COLORS[1], GALAXY_COLORS[2])
		else ColorSequence.new(Color3.fromRGB(255, 226, 130))
	e.LightEmission = 0.8
	e.Size = NumberSequence.new(0.3, 0)
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 16
	e.Parent = part
end

-- 빙어 그림과 +1이 떠올랐다가 사라진다
local function plusOne(position: Vector3)
	local anchor = ghostPart(position, 1.6)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(104, 40)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 90
	gui.StudsOffset = Vector3.new(2.2, 0, 0)
	gui.Parent = anchor
	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = Color3.fromRGB(28, 36, 72)
	pill.BackgroundTransparency = 0.15
	pill.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = pill
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 248, 230)
	stroke.Thickness = 2
	stroke.Parent = pill
	local icon = FishingFx.FishIcon(pill, 46)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 8, 0.5, 0)
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.new(1, -60, 1, 0)
	text.Position = UDim2.fromOffset(58, 0)
	text.Text = "+1"
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 24
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.Parent = pill
	TweenService:Create(gui, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(2.2, 2.4, 0) }):Play()
end

----------------------------------------------------------------
-- 자세
----------------------------------------------------------------

local function joint(character: Model, partName: string, jointName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	local j = part and part:FindFirstChild(jointName)
	return if j and j:IsA("Motor6D") then j else nil
end

local function joints(character: Model)
	return {
		right = joint(character, "RightUpperArm", "RightShoulder") or joint(character, "Torso", "Right Shoulder"),
		left = joint(character, "LeftUpperArm", "LeftShoulder") or joint(character, "Torso", "Left Shoulder"),
		rightElbow = joint(character, "RightLowerArm", "RightElbow"),
		leftElbow = joint(character, "LeftLowerArm", "LeftElbow"),
		waist = joint(character, "UpperTorso", "Waist"),
	}
end

-- 상태마다 { 오른팔, 왼팔, 허리(+ 뒤로 기울기), 낚싯대 휨 } (도, 휨은 라디안)
local function poseFor(state: string, tension: number, t: number): (number, number, number, number)
	if state == "Waiting" then
		return 65, 20, 0, 0.03
	elseif state == "Bite" then
		return 74 + math.sin(t * 20) * 3, 45, -10, 0.22 + 0.08 * math.sin(t * 18)
	elseif state == "Reeling" then
		return 72 + 32 * tension, 55 + 20 * tension, -4 + 26 * tension, 0.04 + 0.34 * tension + 0.02 * math.sin(t * 23)
	elseif state == "Success" then
		return 125, 90, 16, 0.14
	end
	return 55, 15, -5, 0 -- Fail
end

local function apply(j: Motor6D?, angle: number)
	if not j then
		return
	end
	if j.Name:find(" ") then -- R6 어깨는 축이 옆으로 누워 있다
		local sign = if j.Name == "Right Shoulder" then 1 else -1
		j.Transform = CFrame.Angles(0, 0, math.rad(angle) * sign)
	else
		j.Transform = CFrame.Angles(math.rad(angle), 0, 0)
	end
end

----------------------------------------------------------------
-- 낚시하는 사람 한 명
----------------------------------------------------------------

local anglers = {} -- [Player] = 그리는 중인 상태

local function holeSpot(index: number): Instance?
	local zone = workspace:FindFirstChild("IceFishingZone")
	return zone and zone:FindFirstChild("FishingSpot" .. index)
end

local function bobberOf(userId: number, hole: number): Model?
	local spot = holeSpot(hole)
	local holePart = spot and spot:FindFirstChild("Hole")
	for _, child in if holePart then holePart:GetChildren() else {} do
		if child.Name == "FishingBobber" and child:GetAttribute("FishingUser") == userId then
			return child :: Model
		end
	end
	return nil
end

local function removeBillboard(a)
	if a.mark then
		a.mark:Destroy()
		a.mark = nil
	end
end

local function removeCatch(a)
	if a.catch then
		a.catch:Destroy()
		a.catch = nil
	end
end

-- 구멍 위의 빨간 느낌표 (흰 테두리)
local function exclaim(a, position: Vector3)
	local anchor = ghostPart(position + Vector3.new(0, 3.2, 0), Config.FISHING_BITE_WINDOW + 1)
	local gui = Instance.new("BillboardGui")
	gui.Name = "FishingBite"
	gui.Size = UDim2.fromOffset(46, 76)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	gui.Parent = anchor
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = "!"
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(232, 42, 44)
	text.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Thickness = 4
	stroke.Parent = text
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = text
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	a.mark = anchor
	a.markGui = gui
end

local function enter(a, state: string, position: Vector3?)
	a.state = state
	a.since = os.clock()
	a.nextFx = 0
	removeBillboard(a)
	removeCatch(a)
	if not position then
		return
	end
	if state == "Waiting" then
		ripple(position)
		burst(position, WATER_COLOR, 6, 8, 0.25, 0.7)
		playSound("cast", ghostPart(position, 3))
	elseif state == "Bite" then
		exclaim(a, position)
		ripple(position)
		burst(position, WATER_COLOR, 12, 11, 0.3, 0.7)
		local at = ghostPart(position, 3)
		playSound("sink", at)
		playSound("bite", at)
	elseif state == "Reeling" then
		playSound("line", ghostPart(position, 3))
	elseif state == "Fail" then
		ripple(position)
		burst(position, WATER_COLOR, 6, 7, 0.25, 0.6)
	end
end

local function tipPosition(character: Model): Vector3?
	local rod = character:FindFirstChild("FishingRod")
	local tip = rod and rod:FindFirstChild("Tip", true)
	return if tip and tip:IsA("Attachment") then tip.WorldPosition else nil
end

-- 빙어: 물에서 튀어나옴 → 줄에 매달려 흔들림 → 양동이로
local function animateCatch(a, character: Model, home: CFrame, hole: number, decoId: string, t: number): CFrame?
	local tip = tipPosition(character)
	if not tip then
		return nil
	end
	if not a.catch and not a.caught then
		local model, upright = catchModel(decoId)
		if not model then
			return nil
		end
		a.catch, a.upright, a.caught = model, upright, true
		a.baseScale = model:GetScale()
		model.Parent = workspace
		local first = model:FindFirstChildWhichIsA("BasePart", true)
		if first then
			sparkle(first, decoId)
		end
		burst(home.Position, WATER_COLOR, 18, 14, 0.35, 0.8)
		playSound("catch", ghostPart(home.Position, 3))
	end
	local model = a.catch
	if not model then
		return nil
	end
	local hang = tip + Vector3.new(0, -1.9, 0)
	local water = home.Position + Vector3.new(0, -0.6, 0)
	local position, swing = hang, math.sin((t - 0.35) * 11) * 0.4 * math.max(0, 1 - (t - 0.35))
	local scale = 1
	local total = Config.FISHING_SUCCESS_TIME
	if t < 0.35 then
		local k = t / 0.35
		position = water:Lerp(hang, 1 - (1 - k) ^ 2)
		swing = 0
	elseif t > total - 0.45 then
		local k = math.clamp((t - (total - 0.45)) / 0.4, 0, 1)
		local spot = holeSpot(hole)
		local pail = spot and spot:FindFirstChild("FishPail")
		local goal = if pail and pail:IsA("Model") then pail:GetPivot().Position + Vector3.new(0, 1.4, 0) else home.Position
		position = hang:Lerp(goal, k) + Vector3.new(0, math.sin(k * math.pi) * 1.8, 0)
		swing = k * 3
		scale = 1 - 0.45 * k
		if k >= 1 then
			burst(goal, WATER_COLOR, 6, 6, 0.2, 0.5)
			removeCatch(a)
			return nil
		end
	end
	if not a.plus and t > 0.45 then
		a.plus = true
		plusOne(hang)
	end
	model:ScaleTo(a.baseScale * scale)
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, 0, swing) * a.upright)
	-- 낚싯줄 끝(찌)은 빙어 주둥이를 따라간다
	return CFrame.new(position + Vector3.new(0, CATCH_SIZE / 2 * scale, 0))
end

local function draw(player: Player, camera: Camera)
	local character = player.Character
	local mine = player == Players.LocalPlayer
	local state = character and character:GetAttribute("FishingState")
	local tension = character and character:GetAttribute("FishingTension")
	if mine and state and FishingFx.Mine.state then
		state = FishingFx.Mine.state
		tension = FishingFx.Mine.tension
	end
	local a = anglers[player]
	if a and (a.character ~= character or not state) then
		-- 그만두면 관절을 원래대로 돌려놓는다 (앉기 애니메이션이 안 건드리는 관절도 있다)
		for _, j in a.joints or {} do
			j.Transform = CFrame.identity
		end
		removeBillboard(a)
		removeCatch(a)
		anglers[player] = nil
		a = nil
	end
	if not character or type(state) ~= "string" then
		return
	end
	local hole = character:GetAttribute("FishingHole")
	local bobber = if type(hole) == "number" then bobberOf(player.UserId, hole) else nil
	local home = bobber and bobber:GetAttribute("Home")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or (camera.CFrame.Position - (root :: BasePart).Position).Magnitude > MAX_DISTANCE then
		return
	end
	if not a then
		a = { character = character, smooth = { 0, 0, 0, 0 } }
		anglers[player] = a
	end
	local position = if typeof(home) == "CFrame" then home.Position else nil
	if a.state ~= state then
		a.caught, a.plus = false, false
		enter(a, state, position)
	end
	local now = os.clock()
	local t = now - a.since
	local pull = if type(tension) == "number" then tension else 0.5

	-- 자세와 낚싯대
	local right, left, waist, bend = poseFor(state, pull, now)
	local k = 0.22
	for i, goal in { right, left, waist, bend } do
		a.smooth[i] += (goal - a.smooth[i]) * k
	end
	a.joints = a.joints or joints(character)
	local j = a.joints
	apply(j.right, a.smooth[1])
	apply(j.left, a.smooth[2])
	apply(j.waist, a.smooth[3])
	apply(j.rightElbow, 0)
	apply(j.leftElbow, 20)
	local rod = character:FindFirstChild("FishingRod")
	for _, d in if rod then rod:GetDescendants() else {} do
		if d:IsA("Motor6D") and d.Name == "Bend" then
			d.Transform = CFrame.Angles(-a.smooth[4], 0, 0)
		end
	end

	-- 찌
	if not bobber or typeof(home) ~= "CFrame" or not bobber.PrimaryPart then
		return
	end
	local at = home
	if state == "Waiting" then
		at = home + Vector3.new(0, math.sin(now * 2.4) * 0.07, 0)
		if t > a.nextFx then
			a.nextFx = t + 1.7
			ripple(home.Position)
		end
	elseif state == "Bite" then
		at = home + Vector3.new(0, -0.42 - math.abs(math.sin(now * 14)) * 0.12, 0)
		if a.markGui then
			a.markGui.StudsOffset = Vector3.new(0, math.abs(math.sin(t * 7)) * 0.8, 0)
		end
	elseif state == "Reeling" then
		at = home + Vector3.new(math.sin(now * 5.3) * 0.5, -0.3 + math.sin(now * 9) * 0.1, math.cos(now * 4.1) * 0.45)
		-- 빙어가 버둥거릴 때 물보라
		if t > a.nextFx then
			a.nextFx = t + 0.45 + math.random() * 0.5
			burst(at.Position + Vector3.new(0, 0.3, 0), WATER_COLOR, 9, 11, 0.3, 0.6)
			ripple(home.Position)
			playSound("splash", ghostPart(home.Position, 3))
		end
	elseif state == "Success" then
		local decoId = character:GetAttribute("FishingCatch")
		if type(decoId) == "string" then
			at = animateCatch(a, character, home, hole :: number, decoId, t) or home
		end
	end
	bobber.PrimaryPart.CFrame = at
end

function FishingFx.Start()
	Players.PlayerRemoving:Connect(function(player)
		local a = anglers[player]
		if a then
			removeBillboard(a)
			removeCatch(a)
			anglers[player] = nil
		end
	end)
	-- 애니메이션이 관절을 정한 뒤에 덮어쓴다
	RunService.Stepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		for _, player in Players:GetPlayers() do
			draw(player, camera)
		end
	end)
	-- 잡았을 때의 등급 연출
	local Remotes = ReplicatedStorage:WaitForChild("Remotes")
	Remotes.FishingEvent.OnClientEvent:Connect(function(data)
		if type(data) ~= "table" or data.phase ~= "catch" then
			return
		end
		local camera = workspace.CurrentCamera
		if typeof(data.position) ~= "Vector3" or type(data.rarity) ~= "number" then
			return
		end
		if camera and (camera.CFrame.Position - data.position).Magnitude > MAX_DISTANCE then
			return
		end
		rarityReveal(data.position, math.clamp(math.floor(data.rarity), 1, Rarity.Count))
	end)
end

return FishingFx
