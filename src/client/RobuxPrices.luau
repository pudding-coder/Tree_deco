-- 로벅스 상품의 실제 가격. 지역·가격 최적화로 사람마다 다를 수 있어 내 화면에서 Roblox에 물어본다.
-- 답이 오기 전이나 실패하면 Config.ROBUX_PRICES의 기준 가격을 쓴다. 결제 창에 나오는 가격이 최종 가격이다.
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RobuxProducts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RobuxProducts"))

local RobuxPrices = {}

local changed = Instance.new("BindableEvent")
RobuxPrices.Changed = changed.Event

local loaded = {} -- [key] = 가격

function RobuxPrices.Get(key: string): number
	return loaded[key] or RobuxProducts.ByKey[key].price
end

-- 버튼 글자: "로벅스 49" 또는 "준비 중"
function RobuxPrices.Text(key: string): string
	if not RobuxPrices.IsReady(key) then
		return "준비 중"
	end
	return "로벅스 " .. RobuxPrices.Get(key)
end

-- 대시보드에 등록돼 살 수 있는 상품인지
function RobuxPrices.IsReady(key: string): boolean
	return RobuxProducts.ByKey[key].id > 0
end

function RobuxPrices.Start()
	for _, item in RobuxProducts.List do
		if item.id <= 0 then
			continue
		end
		task.spawn(function()
			local infoType = if item.kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
			for attempt = 1, 3 do
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfoAsync(item.id, infoType)
				end)
				if ok and type(info) == "table" then
					if type(info.PriceInRobux) == "number" then
						loaded[item.key] = info.PriceInRobux
						changed:Fire()
					end
					return
				end
				task.wait(attempt * 3)
			end
		end)
	end
end

return RobuxPrices
