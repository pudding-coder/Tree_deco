-- 로벅스 상품 목록 (GAME_RULES.md '로벅스 결제'). 가격·id·지급량은 Config.luau의 '로벅스' 절에 있다.
-- key는 대시보드 상품과 이어지므로 출시 후 바꾸지 않는다. 대시보드 등록은 tools/deploy/robux_products.py
-- kind: "pass" 게임패스(한 번 구매) · "product" 개발자 상품(여러 번 구매)
-- random: 유료 랜덤 아이템이거나 뽑기 확률을 바꾸는 상품. 제한된 지역의 플레이어에게는 팔지 않는다
local Config = require(script.Parent.Config)
local Catalog = require(script.Parent.Catalog)

local RobuxProducts = {}

local potionMinutes = Config.POTION_DURATION // 60

local list = {
	{
		key = "PassLuck",
		kind = "pass",
		pass = "luck",
		name = "행운 게임패스",
		info = string.format("레어 이상 확률 ×%s, 영구 (물약과 합쳐 최대 ×%s)", tostring(Config.GAMEPASS_LUCK_MULT), tostring(Config.BOOST_LUCK_CAP)),
		random = true,
	},
	{
		key = "PassAuto",
		kind = "pass",
		pass = "auto",
		name = "자동 돌리기 게임패스",
		info = "룰렛 창을 열어 두면 알아서 계속 돌립니다, 영구",
	},
	{
		key = "PassSpeed",
		kind = "pass",
		pass = "speed",
		name = "속도 게임패스",
		info = string.format("돌리는 시간·무료 대기 ×%s, 영구", tostring(Config.GAMEPASS_SPEED_MULT)),
	},
	{ key = "Spin50", kind = "product", spins = 50, name = "룰렛 50회", info = "바로 돌릴 수 있는 룰렛 50회", random = true },
	{ key = "Spin300", kind = "product", spins = 300, name = "룰렛 300회", info = "50회씩 사는 것보다 저렴합니다", random = true },
	{
		key = "Potion1",
		kind = "product",
		potions = 1,
		name = "물약 1개",
		info = string.format("%d분 동안 레어 이상 확률 ×%s, 속도 증가", potionMinutes, tostring(Config.POTION_LUCK_MULT)),
		random = true,
	},
	{
		key = "Potion5",
		kind = "product",
		potions = 5,
		name = "물약 5개",
		info = string.format("%d분 동안 이어집니다. 1개씩 사는 것보다 저렴합니다", potionMinutes * 5),
		random = true,
	},
	{ key = "BagExpand", kind = "product", bag = true, name = "가방 확장", info = string.format("가방 +%d칸, 영구", Config.BAG_EXPAND_SLOTS) },
}

-- 로벅스 가격이 있는 트리 효과
for _, fx in Catalog.TreeEffects do
	if fx.robux and not fx.retired then
		table.insert(list, {
			key = "Effect" .. fx.id,
			kind = "product",
			effect = fx.id,
			name = "트리 효과: " .. fx.name,
			info = "내 트리에 켜는 꾸미기, 영구",
		})
	end
end

RobuxProducts.List = list
RobuxProducts.ByKey = {}
RobuxProducts.ByProductId = {} -- 개발자 상품 id → 상품
RobuxProducts.ByPassId = {} -- 게임패스 id → 상품
for _, item in list do
	item.id = Config.ROBUX_IDS[item.key] or 0 -- 0이면 아직 등록하지 않은 상품 (화면에 '준비 중')
	item.price = Config.ROBUX_PRICES[item.key]
	assert(item.price, "ROBUX_PRICES에 가격이 없다: " .. item.key)
	RobuxProducts.ByKey[item.key] = item
	if item.id > 0 then
		local byId = if item.kind == "pass" then RobuxProducts.ByPassId else RobuxProducts.ByProductId
		assert(not byId[item.id], "ROBUX_IDS에 같은 id가 두 번 있다: " .. item.key)
		byId[item.id] = item
	end
end

return RobuxProducts
