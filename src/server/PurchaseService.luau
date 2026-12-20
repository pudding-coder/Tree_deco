-- 로벅스 결제: 게임패스(행운·속도·자동 돌리기)와 개발자 상품(룰렛 50·300회, 물약 1·5개, 가방 확장)
-- GAME_RULES.md '로벅스 결제'. 상품 id는 Config.GAMEPASS_IDS · Config.PRODUCT_IDS (0이면 '준비 중')
--
-- 구매 창은 클라이언트가 Remotes.Purchase로 부탁하면 서버가 연다. 서버가 먼저
-- 지역 제한(유료 랜덤 상품)과 로벅스 룰렛 하루 상한을 확인하기 위해서다.
-- 지급은 ProcessReceipt에서 한다. 같은 영수증을 두 번 주지 않도록 영수증 id를 저장 데이터에 남기고,
-- 바로 저장에 성공해야 PurchaseGranted를 돌려준다 (실패하면 Roblox가 나중에 다시 부른다).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local GachaService = require(script.Parent.GachaService)

local PurchaseService = {}

local PROFILE_WAIT = 30 -- 접속한 사람의 데이터가 준비될 때까지 기다리는 최대 시간(초)

-- 상품 id → 이름 (Config에서 0이 아닌 것만)
local productNameById = {}
for name, id in Config.PRODUCT_IDS do
	if id ~= 0 then
		productNameById[id] = name
	end
end
local passNameById = {}
for name, id in Config.GAMEPASS_IDS do
	if id ~= 0 then
		passNameById[id] = name
	end
end

local function fail(reason: string)
	return { ok = false, reason = reason }
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- 날짜가 바뀌었으면 오늘 산 로벅스 룰렛 수를 비운다
local function refreshSpinDay(profile)
	local today = Gacha.GetVoteDay(now())
	if profile.robuxSpinDay ~= today then
		profile.robuxSpinDay = today
		profile.robuxSpinBought = 0
	end
end

local function waitForProfile(player: Player)
	local deadline = os.clock() + PROFILE_WAIT
	while player.Parent and os.clock() < deadline do
		local profile = PlayerData.Get(player)
		if profile then
			return profile
		end
		task.wait(0.5)
	end
	return nil
end

-- 화면에 알림과 새 상태를 보낸다
local function notify(player: Player, text: string)
	Remotes.PurchaseGranted:FireClient(player, { text = text, state = GachaService.BuildState(player) })
end

----------------------------------------------------------------
-- 개발자 상품 지급
----------------------------------------------------------------

-- 상품마다 profile을 바꾸고 알림 글을 돌려준다
local GRANTS = {}

local function grantSpins(name: string)
	return function(profile)
		local count = Config.ROBUX_SPIN_PACK[name]
		refreshSpinDay(profile)
		profile.robuxSpins += count
		profile.robuxSpinBought += count
		return string.format("룰렛 %d회를 받았습니다. 남은 횟수 %d회", count, profile.robuxSpins)
	end
end

local function grantPotions(name: string)
	return function(profile)
		local count = Config.ROBUX_POTION_PACK[name]
		-- 바로 마신다. 이미 켜져 있으면 남은 시간에 더한다 (코인 물약과 같다)
		profile.potionEndsAt = math.max(profile.potionEndsAt, now()) + Config.POTION_DURATION * count
		return string.format("물약 %d개를 마셨습니다", count)
	end
end

GRANTS.Spin50 = grantSpins("Spin50")
GRANTS.Spin300 = grantSpins("Spin300")
GRANTS.Potion1 = grantPotions("Potion1")
GRANTS.Potion5 = grantPotions("Potion5")
GRANTS.BagExpand = function(profile)
	-- 최대 칸 수에 닿았으면 구매 창을 열지 않으므로 보통 여기서 넘치지 않는다. 넘쳐도 결제는 지급 처리한다
	profile.bagCapacity = math.min(profile.bagCapacity + Config.BAG_EXPAND_SLOTS, Config.BAG_MAX_SLOTS)
	return string.format("가방이 %d칸이 되었습니다", profile.bagCapacity)
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local profile = player and PlayerData.Get(player)
	if not player or not profile then
		-- 나갔거나 아직 데이터를 불러오는 중: 다음 접속 때 Roblox가 다시 부른다
		return Enum.ProductPurchaseDecision.NotYetProcessed
	end

	local purchaseId = tostring(receipt.PurchaseId)
	if table.find(profile.receipts, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- 이미 줬다
	end

	local name = productNameById[receipt.ProductId]
	local grant = name and GRANTS[name]
	if not grant then
		warn("[Purchase] 모르는 개발자 상품 id:", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotYetProcessed
	end

	local text = grant(profile)
	table.insert(profile.receipts, purchaseId)
	while #profile.receipts > PlayerData.RECEIPT_KEEP do
		table.remove(profile.receipts, 1)
	end

	if not PlayerData.SaveNow(player) then
		-- 지급과 영수증 기록은 그대로 둔다. 다시 불리면 영수증을 보고 두 번 주지 않고, 다음 저장 때 같이 저장된다
		warn("[Purchase] 지급 후 저장 실패, 나중에 다시 처리합니다:", purchaseId)
		notify(player, text)
		return Enum.ProductPurchaseDecision.NotYetProcessed
	end

	notify(player, text)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

----------------------------------------------------------------
-- 구매 창 열기 (클라이언트 요청)
----------------------------------------------------------------

local function onPurchase(player: Player, kind: any)
	if type(kind) ~= "string" then
		return fail("잘못된 요청입니다")
	end
	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end

	-- 게임패스
	local passId = Config.GAMEPASS_IDS[kind]
	if passId ~= nil then
		if passId == 0 then
			return fail("준비 중인 상품입니다")
		end
		if profile.passes[kind] then
			return fail("이미 가지고 있습니다")
		end
		MarketplaceService:PromptGamePassPurchase(player, passId)
		return { ok = true }
	end

	-- 개발자 상품
	local productId = Config.PRODUCT_IDS[kind]
	if productId == nil then
		return fail("잘못된 요청입니다")
	end
	if productId == 0 then
		return fail("준비 중인 상품입니다")
	end
	local spinCount = Config.ROBUX_SPIN_PACK[kind]
	if spinCount then
		if profile.paidRandomRestricted then
			return fail("이 지역에서는 로벅스 룰렛을 살 수 없습니다")
		end
		refreshSpinDay(profile)
		if profile.robuxSpinBought + spinCount > Config.ROBUX_SPIN_DAILY_LIMIT then
			return fail(string.format(
				"로벅스 룰렛은 하루 %d회까지 살 수 있습니다. 오늘 남은 수 %d회",
				Config.ROBUX_SPIN_DAILY_LIMIT,
				math.max(0, Config.ROBUX_SPIN_DAILY_LIMIT - profile.robuxSpinBought)
			))
		end
	end
	if kind == "BagExpand" and profile.bagCapacity + Config.BAG_EXPAND_SLOTS > Config.BAG_MAX_SLOTS then
		return fail("가방이 이미 최대 크기입니다")
	end
	MarketplaceService:PromptProductPurchase(player, productId)
	return { ok = true }
end

----------------------------------------------------------------
-- 게임패스 확인 · 지역 제한
----------------------------------------------------------------

local function ownsPass(player: Player, passId: number): boolean
	for attempt = 1, 3 do
		local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
		if ok then
			return owns
		end
		task.wait(attempt)
	end
	return false
end

local function onPlayerAdded(player: Player)
	local profile = waitForProfile(player)
	if not profile then
		return
	end

	for name, id in Config.GAMEPASS_IDS do
		if id ~= 0 and ownsPass(player, id) then
			profile.passes[name] = true
		end
	end

	-- 지역 제한: 알 수 없으면(실패) 팔지 않는 쪽으로 둔다. Studio는 테스트 구매라 막지 않는다
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	if ok then
		profile.paidRandomRestricted = type(info) == "table" and info.ArePaidRandomItemsRestricted == true
	else
		profile.paidRandomRestricted = not RunService:IsStudio()
	end

	if player.Parent then
		Remotes.PurchaseGranted:FireClient(player, { state = GachaService.BuildState(player) })
	end
end

local function onPassPurchaseFinished(player: Player, passId: number, purchased: boolean)
	local name = passNameById[passId]
	local profile = PlayerData.Get(player)
	if not purchased or not name or not profile then
		return
	end
	profile.passes[name] = true
	local text = if name == "Luck"
		then "행운 게임패스를 샀습니다. 행운이 올랐습니다"
		elseif name == "Speed" then "속도 게임패스를 샀습니다. 룰렛이 빨라졌습니다"
		else "자동 돌리기 게임패스를 샀습니다. 룰렛 창에서 켤 수 있습니다"
	notify(player, text)
end

function PurchaseService.Init()
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPurchaseFinished)
	Remotes.Purchase.OnServerInvoke = onPurchase

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PurchaseService
