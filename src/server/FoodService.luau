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
	hair = 76606012541286, -- curly short hair / WhoseTrade: 짧고 뽀글뽀글한 파마머리
	apron = 80659885550649, -- Apron / rhulk: 베이지 앞치마 (등 칸 아이템이지만 몸 앞에 걸리게 만들어져 있다)
	shirt = 5661266369, -- Flower shirt / pink_spritz: 장미 꽃무늬 긴팔 블라우스 (클래식 셔츠)
	pants = 6446851629, -- Floral pants! / Our Little Vees: 꽃무늬 바지 (클래식 바지)
	skin = Color3.fromRGB(238, 196, 160),
	glove = Color3.fromRGB(226, 62, 82), -- 빨간 고무장갑
	idleAnim = "rbxassetid://507766388", -- Roblox 기본 R15 서 있기 동작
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
		desc.HairAccessory = tostring(VENDOR_LOOK.hair)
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

	return { ok = true, foodId = food.id, state = GachaService.BuildState(player) }
end

function FoodService.Init()
	Remotes.Cook.OnServerInvoke = onCook
	Players.PlayerRemoving:Connect(function(player)
		lastCook[player] = nil
	end)
	task.spawn(spawnVendor) -- 아바타 아이템을 받는 동안 기다리므로 따로 돌린다
end

return FoodService
