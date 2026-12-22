-- 눈뭉치가 날아가는 길 계산. 서버(SnowballService, 맞았는지 판정)와 화면(SnowballUI, 그리기)이 같은 식을 쓴다
local Snowball = {}

Snowball.COUNT_ATTRIBUTE = "Snowballs" -- 플레이어 속성: 들고 있는 눈뭉치 수 (서버가 정한다)

-- t초 뒤 자리
function Snowball.At(origin: Vector3, velocity: Vector3, gravity: number, t: number): Vector3
	return origin + velocity * t - Vector3.new(0, gravity * t * t / 2, 0)
end

-- origin에서 던져 target을 지나가게 하는 처음 속도와 걸리는 시간. targetVelocity만큼 움직일 것을 미리 겨냥한다
function Snowball.Aim(origin: Vector3, target: Vector3, targetVelocity: Vector3, speed: number, gravity: number): (Vector3, number)
	local t = math.max((target - origin).Magnitude / speed, 0.1)
	local goal = target + targetVelocity * t
	return (goal - origin) / t + Vector3.new(0, gravity * t / 2, 0), t
end

-- 선분 a→b에서 point와 가장 가까운 곳까지의 거리와 그 자리(0~1)
function Snowball.SegmentDistance(a: Vector3, b: Vector3, point: Vector3): (number, number)
	local ab = b - a
	local length = ab:Dot(ab)
	local k = if length > 0 then math.clamp((point - a):Dot(ab) / length, 0, 1) else 0
	return (a + ab * k - point).Magnitude, k
end

return Snowball
