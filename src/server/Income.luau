-- 트리 가치와 전시 수익 계산 (GAME_RULES.md '전시·수익')
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gacha = require(Shared:WaitForChild("Gacha"))
local Catalog = require(Shared:WaitForChild("Catalog"))

local Income = {}

-- 트리 가치 = 걸린 장식 가치의 합 (카탈로그에 없는 장식은 0)
function Income.GetTreeValue(profile): number
	local total = 0
	for _, entry in profile.tree do
		local deco = Catalog.DecorationById[entry.d]
		local trait = Catalog.TraitById[entry.t]
		if deco and trait then
			total += Gacha.GetItemValue(deco, Catalog.ValueMult(trait, entry.s))
		end
	end
	return total
end

-- 이번 접속에서 전시한 시간(분)
function Income.GetDisplayMinutes(profile): number
	return (workspace:GetServerTimeNow() - profile.displayStartedAt) / 60
end

-- 포장마차 수익 버프 배수 (PlayerData.GetBuffMult와 같다. PlayerData를 부르면 서로 부르게 되어 여기서 센다)
local function incomeBoost(profile): number
	local buff = profile.buffs and profile.buffs.income
	if not buff or buff.endsAt <= workspace:GetServerTimeNow() then
		return 1
	end
	local food = Catalog.FoodById[buff.id]
	return if food then food.mult else 1
end

-- 초당 수입. withBuff가 false면 포장마차 수익 버프를 빼고 센다 (가격 계산용)
function Income.GetPerSec(profile, withBuff: boolean?): number
	if not profile then
		return 0
	end
	local boost = if withBuff == false then 1 else incomeBoost(profile)
	return Gacha.GetIncomePerSec(Income.GetTreeValue(profile), profile.votes, Income.GetDisplayMinutes(profile), boost)
end

return Income
