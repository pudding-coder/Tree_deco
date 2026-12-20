-- 빙어 낚시 게이지 공식 (GAME_RULES.md '빙어 낚시'). 서버는 성공 판정에, 클라이언트는 게이지 그리기에 같은 공식을 쓴다.
local Config = require(script.Parent.Config)

local Fishing = {}

-- 입질 뒤 elapsed초가 지났을 때 바늘 위치 (0 = 왼쪽 끝, 1 = 오른쪽 끝). 왼쪽 끝에서 출발해 왕복한다
function Fishing.NeedleAt(elapsed: number): number
	local phase = (math.max(0, elapsed) / Config.FISHING_NEEDLE_PERIOD) % 1
	return 1 - math.abs(1 - 2 * phase)
end

-- 바늘이 성공 구간(가운데 zoneCenter, 폭 FISHING_ZONE_WIDTH) 안에 있는지
function Fishing.InZone(needle: number, zoneCenter: number): boolean
	return math.abs(needle - zoneCenter) <= Config.FISHING_ZONE_WIDTH / 2
end

-- 성공 구간 가운데를 정할 수 있는 범위 (양 끝에 붙지 않게)
function Fishing.ZoneRange(): (number, number)
	local half = Config.FISHING_ZONE_WIDTH / 2
	return 0.15 + half, 0.85 - half
end

return Fishing
