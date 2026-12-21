-- 포장마차: 가방의 낚시 재료로 요리해서 시간제 버프를 켠다 (GAME_RULES.md '포장마차')
-- 재료 확인 → 재료 빼기 → 버프 켜기를 한 번에 한다 (중간에 기다리지 않으므로 두 번 받거나 재료만 빠지는 일이 없다)
-- 포장마차 주인 자리: Workspace.MapDecor.FoodTruck 안의 VendorSpot 파트 (tools/deploy/place_food_truck.luau)
-- 주인 NPC: 게임을 시작할 때 VendorNpcSpot에 Roblox 아바타 아이템으로 만든 아주머니를 세운다 (VENDOR_LOOK)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local GachaService = require(script.Parent.GachaService)

local FoodService = {}

local COOK_GAP = 0.5 -- 요리 요청 사이 최소 간격(초)
local lastCook = {} -- [Player] = os.clock()

local function fail(reason: string)
	return { ok = false, reason = reason }
end

local function vendorSpot(): BasePart?
	local decor = workspace:FindFirstChild("MapDecor")
	local truck = decor and decor:FindFirstChild("FoodTruck")
	local spot = truck and truck:FindFirstChild("VendorSpot", true)
	return if spot and spot:IsA("BasePart") then spot else nil
end

-- 포장마차 주인 NPC 모습: 아바타 상점 아이템 (에셋 ID). 고무장갑은 맞는 아이템이 없어 손·아래팔에 빨간 덮개를 붙인다
local VENDOR_LOOK = {
	apron = 80659885550649, -- Apron / rhulk: 베이지 앞치마 (등 칸 아이템이지만 몸 앞에 걸리게 만들어져 있다)
	shirt = 5661266369, -- Flower shirt / pink_spritz: 장미 꽃무늬 긴팔 블라우스 (클래식 셔츠)
	pants = 6446851629, -- Floral pants! / Our Little Vees: 꽃무늬 바지 (클래식 바지)
	skin = Color3.fromRGB(238, 196, 160),
	glove = Color3.fromRGB(226, 62, 82), -- 빨간 고무장갑
	idleAnim = "rbxassetid://507766388", -- Roblox 기본 R15 서 있기 동작
	permColors = { Color3.fromRGB(46, 32, 28), Color3.fromRGB(62, 42, 34), Color3.fromRGB(38, 28, 26) }, -- 짙은 밤색 파마
	lip = Color3.fromRGB(188, 52, 62), -- 빨간 립스틱
	cheek = Color3.fromRGB(255, 150, 150),
}


local function vendorNpcSpot(): BasePart?
	local decor = workspace:FindFirstChild("MapDecor")
	local truck = decor and decor:FindFirstChild("FoodTruck")
	local spot = truck and truck:FindFirstChild("VendorNpcSpot", true)
	return if spot and spot:IsA("BasePart") then spot else nil
end

local function buildVendor(withItems: boolean): Model?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = VENDOR_LOOK.skin
	desc.TorsoColor = VENDOR_LOOK.skin
	desc.LeftArmColor = VENDOR_LOOK.skin
	desc.RightArmColor = VENDOR_LOOK.skin
	desc.LeftLegColor = VENDOR_LOOK.skin
	desc.RightLegColor = VENDOR_LOOK.skin
	if withItems then
		desc.BackAccessory = tostring(VENDOR_LOOK.apron)
		desc.Shirt = VENDOR_LOOK.shirt
		desc.Pants = VENDOR_LOOK.pants
	end
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		warn("[FoodService] 포장마차 주인을 만들지 못했습니다:", model)
		return nil
	end
	return model
end

-- 손·아래팔을 감싸는 빨간 덮개 (고무장갑)
local function addGloves(npc: Model)
	for name, pad in { LeftHand = 0.1, RightHand = 0.1, LeftLowerArm = 0.06, RightLowerArm = 0.06 } do
		local part = npc:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local g = Instance.new("Part")
			g.Name = "RubberGlove"
			g.Size = part.Size + Vector3.new(pad, pad * 0.5, pad)
			g.CFrame = part.CFrame
			g.Color = VENDOR_LOOK.glove
			g.Material = Enum.Material.SmoothPlastic
			g.Reflectance = 0.05
			g.CanCollide = false
			g.CanTouch = false
			g.CanQuery = false
			g.Massless = true
			g.CastShadow = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = part
			weld.Part1 = g
			weld.Parent = g
			g.Parent = part
		end
	end
end

-- 머리에 붙는 꾸밈 파트 하나 (닿지 않고 무게 없음). at = 머리 기준 자리
local function headPart(head: BasePart, name: string, size: Vector3, at: CFrame, color: Color3, sphere: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = head.CFrame * at
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = false
	if sphere then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere -- 파트 크기대로 늘어나는 타원 공
		mesh.Parent = p
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = p
	weld.Parent = p
	p.Parent = head
	return p
end

-- 뽀글 파마: 머리 위·옆·뒤를 작은 공으로 덮는다. 이마 위로만 내려와 눈을 가리지 않는다
-- (아바타 상점 파마머리는 앞머리가 눈을 덮어 얼굴이 입만 보였다)
local function addPerm(npc: Model, head: BasePart)
	local s = head.Size.Y / 1.2
	local radius = Vector3.new(0.66, 0.6, 0.68) * s
	local center = CFrame.new(0, 0.14 * s, 0.05 * s)
	local n = 180
	local golden = math.pi * (3 - math.sqrt(5))
	local rng = Random.new(7)
	local count = 0
	for i = 0, n - 1 do
		local y = 1 - (i + 0.5) / n * 2
		local r = math.sqrt(1 - y * y)
		local u = Vector3.new(math.cos(golden * i) * r, y, math.sin(golden * i) * r)
		-- 앞(-Z)은 이마 위까지만, 옆은 귀 위까지, 뒤는 목덜미까지
		local limit = if u.Z < -0.35 then 0.5 elseif u.Z > 0.35 then -0.45 else -0.15
		if u.Y > limit then
			local d = (0.28 + rng:NextNumber(0, 0.08)) * s
			local pos = center * Vector3.new(u.X * radius.X, u.Y * radius.Y, u.Z * radius.Z)
			local colors = VENDOR_LOOK.permColors
			headPart(head, "Perm", Vector3.new(d, d, d), CFrame.new(pos), colors[rng:NextInteger(1, #colors)], true)
			count += 1
		end
	end
	return count
end

-- 눈·눈썹·볼·입 (머리 앞면에 얇게 붙인다)
local function addFace(npc: Model, head: BasePart)
	local s = head.Size.Y / 1.2
	local z = -head.Size.Z / 2 - 0.004
	local dark = Color3.fromRGB(28, 22, 22)
	for _, side in { -1, 1 } do
		headPart(head, "Eye", Vector3.new(0.11, 0.15, 0.04) * s, CFrame.new(side * 0.2 * s, 0.06 * s, z), dark, true)
		headPart(head, "EyeShine", Vector3.new(0.035, 0.035, 0.02) * s, CFrame.new(side * 0.2 * s + 0.025 * s, 0.1 * s, z - 0.02), Color3.new(1, 1, 1), true)
		headPart(head, "Brow", Vector3.new(0.19, 0.035, 0.03) * s,
			CFrame.new(side * 0.21 * s, 0.22 * s, z) * CFrame.Angles(0, 0, math.rad(side * -8)), Color3.fromRGB(44, 30, 26), false)
		local cheek = headPart(head, "Cheek", Vector3.new(0.17, 0.1, 0.02) * s, CFrame.new(side * 0.32 * s, -0.09 * s, z), VENDOR_LOOK.cheek, true)
		cheek.Transparency = 0.35
	end
	-- 웃는 입: 아래로 휜 짧은 호
	for k = -3, 3 do
		local x = k * 0.045 * s
		local y = (-0.2 + 0.07 * (k / 3) ^ 2) * s
		headPart(head, "Mouth", Vector3.new(0.055, 0.035, 0.03) * s, CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(k * 9)), VENDOR_LOOK.lip, false)
	end
end

local function spawnVendor()
	local spot = vendorNpcSpot()
	if not spot then
		return -- 맵에 아직 트럭이 없다
	end
	local npc = buildVendor(true) or buildVendor(false)
	if not npc then
		return
	end
	npc.Name = "포장마차 주인"
	for _, d in npc:GetDescendants() do
		if d:IsA("BaseScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
		end
	end
	addGloves(npc)
	-- 얼굴과 머리: 있던 얼굴을 지우고 파트로 만든 뽀글 파마·눈·눈썹·볼·입을 머리에 붙인다
	local head = npc:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		for _, d in head:GetChildren() do
			if d:IsA("Decal") or d:IsA("FaceControls") then
				d:Destroy()
			end
		end
		addPerm(npc, head)
		addFace(npc, head)
	end
	local humanoid = npc:FindFirstChildOfClass("Humanoid")
	local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (humanoid and root) then
		npc:Destroy()
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	root.Anchored = true
	-- 발이 자리(디딤판 위)에 오고, 앞이 판매 창을 본다
	npc.PrimaryPart = root
	npc:PivotTo(CFrame.new(spot.Position + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)) * spot.CFrame.Rotation)
	npc.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	npc.Parent = spot.Parent

	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local anim = Instance.new("Animation")
	anim.AnimationId = VENDOR_LOOK.idleAnim
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if ok and track then
		track.Looped = true
		track:Play()
	end
end

----------------------------------------------------------------
-- 음식 내오기와 먹기: 요리하면 앉은 의자(FoodSeat) 앞 판매대 위에 접시가 나오고, 한 입씩 먹는다
-- 접시는 서버가 만들어 모두에게 보인다. 버프는 요리할 때 이미 켜졌으므로 먹는 것은 연출이다
----------------------------------------------------------------

local FRIED = Color3.fromRGB(214, 150, 60)
local plates = {} -- [Plate Attachment] = 접시 Model
local foodEvent = Remotes:WaitForChild("FoodEvent") :: RemoteEvent
-- 한 입 시간 중 때 (비율). 먹는 애니메이션(tools/deploy/make_eat_animation.luau, 2초)의 키와 맞춘다
local EAT_DONE_AT = 1.65 / 2 -- 마지막 입: 조각이 없어진다 (젓가락으로 집어 옮기고 작아지는 것은 클라이언트 EatAnim이 한다)
local eating = {} -- [Player] = 지금 접시 표시(table)
local function foodPart(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = model
	return p
end

-- 요리 모델이 없을 때(Studio 테스트 등) 쓰는 단순한 모양. 돌아온 값: 접시 Model, 한 입씩 없앨 조각들
local function buildSimpleFood(foodId: string, base: CFrame): (Model, { BasePart })
	local model = Instance.new("Model")
	model.Name = "FoodPlate"
	local up = CFrame.Angles(0, 0, math.rad(90)) -- 원기둥 축(X)을 세운다
	local bites = {}
	local n = Config.FOOD_EAT_BITES
	if foodId == "SmeltStew" then
		foodPart(model, "Bowl", Vector3.new(0.55, 1.15, 1.15), base * CFrame.new(0, 0.28, 0) * up, Color3.fromRGB(150, 70, 45), Enum.PartType.Cylinder)
		foodPart(model, "Soup", Vector3.new(0.04, 1.0, 1.0), base * CFrame.new(0, 0.56, 0) * up, Color3.fromRGB(222, 90, 40), Enum.PartType.Cylinder)
		for i = 1, n do
			local a = (i / n) * math.pi * 2
			table.insert(bites, foodPart(model, "Bite", Vector3.new(0.42, 0.1, 0.14),
				base * CFrame.new(0.22 * math.cos(a), 0.6, 0.22 * math.sin(a)) * CFrame.Angles(0, a, 0), Color3.fromRGB(205, 212, 218)))
		end
	else
		foodPart(model, "Dish", Vector3.new(0.08, 1.5, 1.5), base * CFrame.new(0, 0.04, 0) * up, Color3.fromRGB(245, 245, 240), Enum.PartType.Cylinder)
		local golden = foodId == "GoldenFriedSmelt"
		local color = if golden then Color3.fromRGB(255, 196, 60) else FRIED
		if foodId == "SmeltSkewer" then
			local stick = foodPart(model, "Stick", Vector3.new(1.7, 0.06, 0.06), base * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, math.rad(25), 0), Color3.fromRGB(196, 160, 110))
			for i = 1, n do
				local x = (i - (n + 1) / 2) * 0.42
				table.insert(bites, foodPart(model, "Bite", Vector3.new(0.3, 0.24, 0.42), stick.CFrame * CFrame.new(x, 0, 0), color))
			end
		else
			for i = 1, n do
				local x = (i - (n + 1) / 2) * 0.32
				local piece = foodPart(model, "Bite", Vector3.new(0.85, 0.22, 0.28),
					base * CFrame.new(x * 0.6, 0.2, x) * CFrame.Angles(0, math.rad(15 * i), 0), color)
				if golden then
					piece.Reflectance = 0.3
				end
				table.insert(bites, piece)
			end
		end
	end
	return model, bites
end

-- 요리 모양: ReplicatedStorage.FoodModels.<요리 id>(Blender로 만들고 텍스처를 입힌 모델, tools/blender/make_smelt_dishes.py)를
-- 복사해 놓는다. 안의 Bite1~N이 한 입마다 하나씩 없어진다. 모델이 없으면 단순한 모양으로 대신한다
local function buildFood(foodId: string, base: CFrame): (Model, { BasePart })
	local models = ReplicatedStorage:FindFirstChild("FoodModels")
	local source = models and models:FindFirstChild(foodId)
	if not (source and source:IsA("Model")) then
		return buildSimpleFood(foodId, base)
	end
	local model = source:Clone()
	model.Name = "FoodPlate"
	-- FoodModels 안의 조각은 원점(그릇 바닥 가운데) 기준 자리에 있다: 그대로 base로 옮긴다
	local bites = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = base * d.CFrame
			if string.match(d.Name, "^Bite%d+$") then
				table.insert(bites, d)
			end
		end
	end
	table.sort(bites, function(a, b)
		return (tonumber(string.match(a.Name, "%d+")) or 0) < (tonumber(string.match(b.Name, "%d+")) or 0)
	end)
	return model, bites
end

local function foodSeatOf(humanoid: Humanoid): Seat?
	local seat = humanoid.SeatPart
	if seat and seat:IsA("Seat") and string.match(seat.Name, "^FoodSeat") and seat:FindFirstChild("Plate") then
		return seat
	end
	return nil
end

-- 앉아 있지 않으면 가장 가까운 자리 앞에 놓는다
local function nearestPlate(position: Vector3): Attachment?
	local decor = workspace:FindFirstChild("MapDecor")
	local truck = decor and decor:FindFirstChild("FoodTruck")
	local best, bestDist = nil, math.huge
	if truck then
		for _, seat in truck:GetChildren() do
			local plate = string.match(seat.Name, "^FoodSeat") and seat:FindFirstChild("Plate")
			if plate and plate:IsA("Attachment") then
				local d = (plate.WorldPosition - position).Magnitude
				if d < bestDist then
					best, bestDist = plate, d
				end
			end
		end
	end
	return best
end

-- 접시 위에 누를 수 있는 투명한 상자를 씌운다 (손가락으로 누르기 쉽게 접시보다 조금 크게)
local function addEatButton(model: Model): ClickDetector
	local cf, size = model:GetBoundingBox()
	local box = Instance.new("Part")
	box.Name = "EatHitbox"
	box.Size = size + Vector3.new(0.8, 0.8, 0.8)
	box.CFrame = cf
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanTouch = false
	box.CanQuery = true
	box.CastShadow = false
	box.Parent = model
	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = Config.FOOD_EAT_REACH + 6
	click.Parent = box
	return click
end

local function setChopsticks(character: Model?, on: boolean)
	if character and character.Parent then
		character:SetAttribute("Chopsticks", if on then true else nil)
	end
end

-- 요리가 나오면 오른손에 젓가락을 쥐고 기다린다. 플레이어가 음식을 누를 때마다 젓가락으로 한 조각을 집어 먹는다
-- (먹방처럼: 집기 → 입으로 → 한 입 → 씹기 → 다시 한 입). 버프는 요리할 때 이미 켜졌으므로 먹는 것은 연출이다
local function serveAndEat(player: Player, foodId: string)
	task.wait(Config.FOOD_COOK_TIME)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (character and humanoid and root) or humanoid.Health <= 0 then
		return
	end
	local seat = foodSeatOf(humanoid)
	local plate = if seat then seat:FindFirstChild("Plate") :: Attachment else nearestPlate(root.Position)
	if not plate then
		return
	end
	if plates[plate] then
		plates[plate]:Destroy()
	end
	local model, bites = buildFood(foodId, plate.WorldCFrame)
	model:SetAttribute("OwnerUserId", player.UserId)
	local click = addEatButton(model)
	model.Parent = plate.Parent and plate.Parent.Parent or workspace
	plates[plate] = model

	local token = {}
	eating[player] = token
	setChopsticks(character, true)
	foodEvent:FireClient(player, { type = "served", plate = model, bites = #bites })

	local T = Config.FOOD_EAT_BITE_TIME
	local nextBite = 1
	local busy = false
	local lastActive = os.clock()
	local function stillHere(): boolean
		return eating[player] == token and model.Parent ~= nil and player.Character == character and humanoid.Health > 0
			and (root.Position - plate.WorldPosition).Magnitude <= Config.FOOD_EAT_REACH
	end

	click.MouseClick:Connect(function(who: Player)
		if who ~= player or busy or nextBite > #bites or not stillHere() then
			return
		end
		busy = true
		lastActive = os.clock()
		local piece = bites[nextBite]
		nextBite += 1
		-- 모두에게 알린다: 먹는 사람의 클라이언트는 애니메이션을 틀고, 모든 클라이언트가 젓가락과 조각을 움직인다 (src/client/EatAnim.luau)
		foodEvent:FireAllClients({ type = "bite", character = character, piece = piece, time = T })
		task.wait(T * EAT_DONE_AT)
		if piece.Parent then
			piece:Destroy()
		end
		task.wait(T * (1 - EAT_DONE_AT))
		lastActive = os.clock()
		busy = false
	end)

	-- 다 먹었거나, 오래 누르지 않았거나, 떠났거나, 새 요리가 나오면 접시를 치운다
	while model.Parent and eating[player] == token do
		if nextBite > #bites and not busy then
			task.wait(Config.FOOD_PLATE_LINGER)
			break
		end
		if os.clock() - lastActive > Config.FOOD_PLATE_WAIT or not player.Parent or player.Character ~= character then
			break
		end
		task.wait(0.25)
	end
	if eating[player] == token then
		eating[player] = nil
		setChopsticks(character, false)
	end
	if plates[plate] == model then
		plates[plate] = nil
	end
	model:Destroy()
end

-- 재료 칸: 낚시 아이템은 기본 특성·보통 크기로만 들어온다
local function ingredientStack(profile, decoId: string)
	return PlayerData.FindStack(profile, PlayerData.StackKey(decoId, Catalog.BaseTrait.id, nil))
end

local function onCook(player: Player, foodId: any)
	local t = os.clock()
	if lastCook[player] and t - lastCook[player] < COOK_GAP then
		return fail("잠시 후 다시 해 주세요")
	end
	lastCook[player] = t

	local food = type(foodId) == "string" and Catalog.FoodById[foodId]
	if not food then
		return fail("잘못된 요청입니다")
	end
	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end

	-- 포장마차 앞에서만 (맵에 포장마차가 없으면 검사하지 않는다: Studio 테스트용)
	local spot = vendorSpot()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if spot and (not root or (root.Position - spot.Position).Magnitude > Config.FOOD_COOK_DISTANCE) then
		return fail("포장마차에 더 가까이 가 주세요")
	end

	-- 같은 종류 버프: 더 강한 것이 켜져 있으면 만들지 않는다 (약한 버프가 강한 버프를 덮지 않게)
	local now = workspace:GetServerTimeNow()
	local current = profile.buffs[food.buff]
	local currentFood = current and current.endsAt > now and Catalog.FoodById[current.id]
	if currentFood
		and Catalog.BuffStrength(food.buff, currentFood.mult) > Catalog.BuffStrength(food.buff, food.mult) + 1e-9
	then
		return fail(string.format("더 강한 %s 효과(%s)가 켜져 있습니다", Catalog.BUFF_KINDS[food.buff], currentFood.name))
	end

	-- 재료 확인 (잠긴 칸도 쓴다: 메뉴에서 직접 고른 요리이므로)
	for _, need in food.needs do
		local stack = ingredientStack(profile, need.decoId)
		local have = if stack then stack.c else 0
		if have < need.count then
			local deco = Catalog.DecorationById[need.decoId]
			return fail(string.format("%s %d마리가 더 필요합니다", deco.name, need.count - have))
		end
	end

	-- 재료 빼기 → 버프 켜기 (같거나 더 강한 요리면 새로 바꾼다. 시간은 더하지 않는다)
	for _, need in food.needs do
		local stack = ingredientStack(profile, need.decoId)
		stack.c -= need.count
	end
	PlayerData.RemoveEmptyStacks(profile)
	profile.buffs[food.buff] = { id = food.id, endsAt = now + food.duration }
	task.spawn(serveAndEat, player, food.id)

	return { ok = true, foodId = food.id, state = GachaService.BuildState(player) }
end

function FoodService.Init()
	Remotes.Cook.OnServerInvoke = onCook
	Players.PlayerRemoving:Connect(function(player)
		lastCook[player] = nil
		eating[player] = nil
	end)
	task.spawn(spawnVendor) -- 아바타 아이템을 받는 동안 기다리므로 따로 돌린다
end

return FoodService
