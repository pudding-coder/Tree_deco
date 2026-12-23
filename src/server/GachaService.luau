-- 룰렛(뽑기) 서버 처리. 결과는 항상 서버에서 정한다.
-- 한 번 돌리면 레어도 → 장식 → 특성 순서로 정해진다.
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local Income = require(script.Parent.Income)

local GachaService = {}
-- 뽑은 장식이 가방에 들어간 뒤 부르는 함수 (TreeService가 채운다: 자동 걸기)
GachaService.AfterItemAdded = nil :: ((player: Player, profile: any, reelTime: number) -> ())?

local GLOBAL_TOPIC = "TreeDeco_GlobalAnnounce"
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isPotionActive(profile): boolean
	return profile.potionEndsAt > now()
end

-- 행운 부스트 = 물약 × 행운 게임패스 × 포장마차 행운 요리. 상한은 Gacha.GetLuckMultiplier에서 적용
local function getLuckBoost(player: Player): number
	local profile = PlayerData.Get(player)
	if not profile then
		return 1
	end
	local potion = if isPotionActive(profile) then Config.POTION_LUCK_MULT else 1
	local pass = if profile.passes.luck then Config.GAMEPASS_LUCK_MULT else 1
	return potion * pass * PlayerData.GetBuffMult(profile, "luck")
end

-- 속도 부스트 (시간에 곱함) = 물약 × 속도 게임패스 × 포장마차 속도 요리
local function getSpeedBoost(player: Player): number
	local profile = PlayerData.Get(player)
	if not profile then
		return 1
	end
	local potion = if isPotionActive(profile) then Config.POTION_SPEED_MULT else 1
	local pass = if profile.passes.speed then Config.GAMEPASS_SPEED_MULT else 1
	return potion * pass * PlayerData.GetBuffMult(profile, "speed")
end

-- 초당 전시 수익 (코인 룰렛·물약 가격·투표 보상이 여기에 비례한다). 포장마차 수익 버프는 빼고 센다
local function getIncomePerSec(player: Player): number
	return Income.GetPerSec(PlayerData.Get(player), false)
end

GachaService.GetIncomePerSec = getIncomePerSec

-- 시연 계정이면 행운에 곱하는 값 (Config.DEMO_LUCK_NAMES)
local function getDemoLuck(player: Player): number
	if PlayerData.IsListed(Config.DEMO_LUCK_NAMES, player) then
		return Config.DEMO_LUCK_MULT
	end
	return 1
end

-- 코인 룰렛 가격에 쓰는 행운: 업그레이드만. 물약·게임패스를 샀다고 비용이 오르지 않게 부스트는 뺀다
local function getCostLuck(profile): number
	return Gacha.GetLuckMultiplier(profile.luckLevel, 1)
end

-- 뽑기와 확률 표시에 쓰는 행운 (시연 계정이면 상한 없이 DEMO_LUCK_MULT배)
local function getLuck(player: Player, profile): number
	return Gacha.GetLuckMultiplier(profile.luckLevel, getLuckBoost(player)) * getDemoLuck(player)
end

-- 클라이언트 화면에 필요한 값
function GachaService.BuildState(player: Player)
	local profile = PlayerData.Get(player)
	if not profile then
		return nil
	end
	local luck = getLuck(player, profile)
	local speedBoost = getSpeedBoost(player)

	-- 카탈로그에 있는 칸만 보낸다
	local stacks = {}
	for _, stack in profile.stacks do
		if stack.c > 0 and PlayerData.IsKnownStack(stack) then
			table.insert(stacks, { d = stack.d, t = stack.t, s = stack.s, c = stack.c, l = stack.l })
		end
	end

	return {
		coins = profile.coins,
		luck = luck,
		reelTime = Gacha.GetReelTime(profile.speedLevel, speedBoost),
		freeCooldown = Gacha.GetFreeCooldown(profile.speedLevel, speedBoost),
		nextFreeSpinAt = profile.nextFreeSpinAt,
		coinSpinCost = Gacha.GetCoinSpinCost(getCostLuck(profile), getIncomePerSec(player)),
		costLuck = getCostLuck(profile), -- 코인 룰렛 가격용 행운 (업그레이드만)
		stacks = stacks,
		bagUsed = #stacks,
		bagCapacity = profile.bagCapacity,
		autoSellMask = profile.autoSellMask,
		autoFill = profile.autoFill,

		-- 업그레이드
		luckLevel = profile.luckLevel,
		speedLevel = profile.speedLevel,
		potionEndsAt = profile.potionEndsAt,
		-- 포장마차 요리 버프: { [종류] = { id = 요리 id, endsAt = 서버 시각 } }
		buffs = PlayerData.BuffList(profile),
		incomeBoost = PlayerData.GetBuffMult(profile, "income"),
		potionCost = Gacha.GetPotionCost(getIncomePerSec(player)),

		-- 트리
		tree = table.clone(profile.tree),
		treeValue = Income.GetTreeValue(profile),
		votes = profile.votes,
		displayStartedAt = profile.displayStartedAt,

		-- 투표 (오늘 쓴 투표권. 날짜가 지났으면 클라이언트가 다 남은 것으로 본다)
		voteDay = profile.voteDay,
		votesUsed = profile.votesUsed,
		votedFor = table.clone(profile.votedFor),

		-- 트리 효과 상점
		ownedEffects = PlayerData.OwnedEffectList(profile.ownedEffects),
		effect = profile.effect,
		floor = table.clone(profile.floor),

		-- 로벅스
		robuxSpins = profile.robuxSpins,
		passes = table.clone(profile.passes),
		paidRandom = profile.paidRandom,
	}
end

----------------------------------------------------------------
-- 공지
----------------------------------------------------------------

-- fished: 빙어 낚시로 잡은 것이면 true ("낚았습니다"로 보인다)
local function announceToServer(playerName: string, decoId: string, traitId: string, sizeId: string?, isGlobal: boolean, fished: boolean?)
	Remotes.Announce:FireAllClients({
		playerName = playerName,
		decoId = decoId,
		traitId = traitId,
		sizeId = sizeId,
		global = isGlobal,
		fished = fished == true,
	})
end

local function publishGlobal(playerName: string, decoId: string, traitId: string, sizeId: string?, fished: boolean?)
	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:PublishAsync(GLOBAL_TOPIC, {
				jobId = game.JobId,
				playerName = playerName,
				decoId = decoId,
				traitId = traitId,
				sizeId = sizeId,
				fished = fished == true,
			})
		end)
		if not ok then
			warn("[Gacha] 전체 서버 공지 실패:", err)
		end
	end)
end

local function onGlobalMessage(message)
	local data = message.Data
	if type(data) ~= "table" then
		return
	end
	if data.jobId == game.JobId then
		return -- 우리 서버 공지는 이미 보냈다
	end
	-- 다른 버전의 서버가 보낸, 이 서버가 모르는 장식이면 무시한다
	if not Catalog.DecorationById[data.decoId] or not Catalog.TraitById[data.traitId] then
		return
	end
	local sizeId = if type(data.sizeId) == "string" and Catalog.SizeById[data.sizeId] then data.sizeId else nil
	announceToServer(tostring(data.playerName), data.decoId, data.traitId, sizeId, true, data.fished == true)
end

-- 낚시처럼 룰렛 밖에서 얻은 장식 공지 (등급 기준은 룰렛과 같다: SERVER_ANNOUNCE_MIN_RARITY, GLOBAL_ANNOUNCE_MIN_RARITY)
function GachaService.AnnounceItem(player: Player, deco, traitId: string, sizeId: string?, fished: boolean?)
	if deco.rarity < Config.SERVER_ANNOUNCE_MIN_RARITY then
		return
	end
	local isGlobal = deco.rarity >= Config.GLOBAL_ANNOUNCE_MIN_RARITY
	announceToServer(player.DisplayName, deco.id, traitId, sizeId, isGlobal, fished)
	if isGlobal then
		publishGlobal(player.DisplayName, deco.id, traitId, sizeId, fished)
	end
end

----------------------------------------------------------------
-- 돌리기
----------------------------------------------------------------

local function fail(reason: string)
	return { ok = false, reason = reason }
end

local function onSpin(player: Player, kind: any)
	if kind ~= "free" and kind ~= "coin" and kind ~= "robux" then
		return fail("잘못된 요청입니다")
	end

	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end

	local t = now()
	if t < profile.busyUntil then
		return fail("룰렛이 돌아가는 중입니다")
	end
	if PlayerData.GetBagSlotsUsed(profile) >= profile.bagCapacity then
		return fail("가방이 가득 찼습니다. 판매하거나 확장해 주세요")
	end

	local luck = getLuck(player, profile)
	local speedBoost = getSpeedBoost(player)

	if kind == "free" then
		if t < profile.nextFreeSpinAt then
			return fail("무료 룰렛을 기다리는 중입니다")
		end
		profile.nextFreeSpinAt = t + Gacha.GetFreeCooldown(profile.speedLevel, speedBoost)
	elseif kind == "robux" then
		if not profile.paidRandom then
			return fail("이 지역에서는 로벅스 룰렛을 쓸 수 없습니다")
		end
		if profile.robuxSpins <= 0 then
			return fail("로벅스 룰렛 횟수가 없습니다")
		end
		profile.robuxSpins -= 1
	else
		local cost = Gacha.GetCoinSpinCost(getCostLuck(profile), getIncomePerSec(player))
		if profile.coins < cost then
			return fail("코인이 부족합니다")
		end
		PlayerData.AddCoins(player, -cost)
	end

	local reelTime = Gacha.GetReelTime(profile.speedLevel, speedBoost)
	profile.busyUntil = t + reelTime - 0.05

	local rarityIndex = Gacha.Roll(luck, rng)
	local deco = Catalog.RollDecoration(rarityIndex, rng)
	local trait = Catalog.RollTrait(rng)
	-- 크기: 띠는 항상 보통. 보통은 저장하지 않는다(nil)
	local size = if deco.area == "Garland" then Catalog.BaseSize else Catalog.RollSize(rng)
	local sizeId = if size ~= Catalog.BaseSize then size.id else nil
	local coinsAfterCost = profile.coins

	-- 자동 판매: 지정한 등급 이하이고, 그 칸이 잠기지 않았고, (설정에 따라) 특성이 없을 때
	local key = PlayerData.StackKey(deco.id, trait.id, sizeId)
	local existing = PlayerData.FindStack(profile, key)
	local isLocked = if existing
		then existing.l
		else rarityIndex >= Config.DEFAULT_LOCK_MIN_RARITY
	local traitAllowed = (trait == Catalog.BaseTrait and sizeId == nil) or not Config.AUTO_SELL_ONLY_BASE_TRAIT

	local saleCoins = 0
	if PlayerData.IsAutoSold(profile, rarityIndex) and not isLocked and traitAllowed then
		saleCoins = Gacha.GetSellPrice(rarityIndex, Catalog.ValueMult(trait, sizeId))
		PlayerData.AddCoins(player, saleCoins)
	else
		PlayerData.AddItem(profile, deco, trait, 1, sizeId)
		-- 트리 빈자리 자동 채우기 (TreeService가 정한다). 트리 모습은 슬롯이 멈춘 뒤에 바뀐다
		if GachaService.AfterItemAdded then
			GachaService.AfterItemAdded(player, profile, reelTime)
		end
	end

	-- 공지는 슬롯이 멈춘 뒤에 띄운다 (결과를 미리 알리지 않도록)
	if rarityIndex >= Config.SERVER_ANNOUNCE_MIN_RARITY then
		local playerName = player.DisplayName
		local isGlobal = rarityIndex >= Config.GLOBAL_ANNOUNCE_MIN_RARITY
		task.delay(reelTime, function()
			announceToServer(playerName, deco.id, trait.id, sizeId, isGlobal)
			if isGlobal then
				publishGlobal(playerName, deco.id, trait.id, sizeId)
			end
		end)
	end

	return {
		ok = true,
		rarity = rarityIndex,
		decoId = deco.id,
		traitId = trait.id,
		sizeId = sizeId,
		reelTime = reelTime,
		autoSold = saleCoins > 0,
		saleCoins = saleCoins,
		coinsAfterCost = coinsAfterCost, -- 결과가 드러나기 전에 보여줄 코인
		state = GachaService.BuildState(player),
	}
end

function GachaService.Init()
	Remotes.Spin.OnServerInvoke = onSpin
	Remotes.GetState.OnServerInvoke = function(player)
		return GachaService.BuildState(player)
	end

	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:SubscribeAsync(GLOBAL_TOPIC, onGlobalMessage)
		end)
		if not ok then
			warn("[Gacha] 전체 서버 공지 구독 실패 (Studio에서는 정상일 수 있음):", err)
		end
	end)
end

return GachaService
