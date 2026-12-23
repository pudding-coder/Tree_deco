-- 로벅스 결제: 게임패스 확인, 개발자 상품 지급 (GAME_RULES.md '로벅스 결제')
-- 결제 창은 Roblox가 띄우고, 지급은 ProcessReceipt에서만 한다.
-- 영수증 번호를 프로필에 같이 저장하고, 저장이 끝난 뒤에만 '지급 완료'를 돌려준다. 그래서 두 번 주거나 못 주는 일이 없다.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local RobuxProducts = require(Shared:WaitForChild("RobuxProducts"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local TreeEffectService = require(script.Parent.TreeEffectService)

local RobuxService = {}

local MAX_TRIES = 5

local function fail(reason: string)
	return { ok = false, reason = reason }
end

-- 오늘 산 로벅스 룰렛 횟수 (투표권과 같은 시각에 날짜가 바뀐다)
local function spinsBoughtToday(profile): number
	local day = Gacha.GetVoteDay(workspace:GetServerTimeNow())
	if profile.robuxSpinDay ~= day then
		profile.robuxSpinDay = day
		profile.robuxSpinsBought = 0
	end
	return profile.robuxSpinsBought
end

-- 화면에 알리고 새 상태를 받아 가게 한다
local function notify(player: Player, text: string?)
	Remotes.RobuxEvent:FireClient(player, text)
end

----------------------------------------------------------------
-- 구매 요청: 살 수 있는지 먼저 보고 결제 창을 띄운다
----------------------------------------------------------------

local function onBuy(player: Player, key: any)
	local item = type(key) == "string" and RobuxProducts.ByKey[key]
	if not item then
		return fail("잘못된 요청입니다")
	end
	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end
	if item.id <= 0 then
		return fail("아직 준비 중인 상품입니다")
	end
	if item.random and not profile.paidRandom then
		return fail("이 지역에서는 살 수 없는 상품입니다")
	end

	if item.kind == "pass" then
		if profile.passes[item.pass] then
			return fail("이미 가지고 있습니다")
		end
		MarketplaceService:PromptGamePassPurchase(player, item.id)
		return { ok = true }
	end

	if item.spins and spinsBoughtToday(profile) + item.spins > Config.ROBUX_SPIN_DAILY_LIMIT then
		return fail(
			string.format(
				"로벅스 룰렛은 하루 %d회까지 살 수 있습니다 (오늘 %d회 구매)",
				Config.ROBUX_SPIN_DAILY_LIMIT,
				spinsBoughtToday(profile)
			)
		)
	end
	if item.bag and profile.bagCapacity + Config.BAG_EXPAND_SLOTS > Config.BAG_MAX_SLOTS then
		return fail("가방이 이미 최대 크기입니다")
	end
	if item.effect and profile.ownedEffects[item.effect] then
		return fail("이미 가지고 있습니다")
	end
	MarketplaceService:PromptProductPurchase(player, item.id)
	return { ok = true }
end

----------------------------------------------------------------
-- 지급
----------------------------------------------------------------

-- 이미 돈을 낸 뒤라 한도와 상관없이 꼭 준다. 화면에 띄울 문장을 돌려준다
local function grant(player: Player, profile, item): string
	if item.spins then
		spinsBoughtToday(profile)
		profile.robuxSpinsBought += item.spins
		profile.robuxSpins += item.spins
		return string.format("룰렛 %d회를 받았습니다", item.spins)
	elseif item.potions then
		local now = workspace:GetServerTimeNow()
		profile.potionEndsAt = math.max(profile.potionEndsAt, now) + Config.POTION_DURATION * item.potions
		return string.format("물약 %d개를 마셨습니다", item.potions)
	elseif item.bag then
		profile.bagCapacity = math.min(profile.bagCapacity + Config.BAG_EXPAND_SLOTS, Config.BAG_MAX_SLOTS)
		return string.format("가방이 %d칸이 되었습니다", profile.bagCapacity)
	end
	local fx = Catalog.TreeEffectById[item.effect]
	if profile.ownedEffects[fx.id] then
		-- 결제 창이 떠 있는 사이 코인으로 산 경우: 코인 가격만큼 돌려준다
		PlayerData.AddCoins(player, fx.cost or 0)
		return "이미 가진 효과라 코인으로 돌려드렸습니다"
	end
	TreeEffectService.Grant(player, profile, fx)
	return "구매했습니다: " .. fx.name
end

local function processReceipt(info): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local profile = player and PlayerData.Get(player)
	if not player or not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- 다시 들어오면 Roblox가 또 부른다
	end
	local item = RobuxProducts.ByProductId[info.ProductId]
	if not item then
		warn("[Robux] 모르는 상품 id: " .. tostring(info.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if not table.find(profile.receipts, info.PurchaseId) then
		table.insert(profile.receipts, info.PurchaseId)
		while #profile.receipts > PlayerData.MAX_RECEIPTS do
			table.remove(profile.receipts, 1)
		end
		notify(player, grant(player, profile, item))
	end
	-- 지급한 내용과 영수증 번호가 함께 저장돼야 끝난 것으로 친다. 실패하면 Roblox가 나중에 다시 부르고,
	-- 그때는 영수증 번호가 있어 저장만 다시 한다
	if PlayerData.SaveNow(player.UserId, profile) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

----------------------------------------------------------------
-- 접속: 게임패스와 지역 제한 확인
----------------------------------------------------------------

local function try(player: Player, fn: () -> any): (boolean, any)
	for attempt = 1, MAX_TRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if attempt == MAX_TRIES or not player.Parent then
			warn("[Robux] 확인 실패: " .. tostring(result))
			break
		end
		task.wait(attempt * 2)
	end
	return false, nil
end

local function onPlayer(player: Player)
	local profile = PlayerData.Get(player)
	while not profile do
		if not player.Parent then
			return
		end
		task.wait(0.25)
		profile = PlayerData.Get(player)
	end

	-- 확인하지 못하면 제한된 것으로 둔다 (profile.paidRandom의 처음 값이 false)
	task.spawn(function()
		local ok, policy = try(player, function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and policy.ArePaidRandomItemsRestricted == false then
			profile.paidRandom = true
			notify(player)
		end
	end)
	for passId, item in RobuxProducts.ByPassId do
		task.spawn(function()
			local ok, owns = try(player, function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
			end)
			if ok and owns and not profile.passes[item.pass] then
				profile.passes[item.pass] = true
				notify(player)
			end
		end)
	end
end

function RobuxService.Init()
	MarketplaceService.ProcessReceipt = processReceipt
	Remotes.BuyRobux.OnServerInvoke = onBuy
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local item = RobuxProducts.ByPassId[passId]
		local profile = PlayerData.Get(player)
		if purchased and item and profile and not profile.passes[item.pass] then
			profile.passes[item.pass] = true
			notify(player, "구매했습니다: " .. item.name)
		end
	end)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

return RobuxService
