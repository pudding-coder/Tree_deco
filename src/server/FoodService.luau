-- 빙어튀김 포장마차: 가방의 낚시 재료로 요리해서 시간제 버프를 켠다 (GAME_RULES.md '포장마차')
-- 재료 확인 → 재료 빼기 → 버프 켜기를 한 번에 한다 (중간에 기다리지 않으므로 두 번 받거나 재료만 빠지는 일이 없다)
-- 포장마차 주인 자리: Workspace.MapDecor.FoodTruck 안의 VendorSpot 파트 (tools/deploy/place_food_truck.luau)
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
end

return FoodService
