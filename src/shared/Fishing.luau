-- 빙어 힘겨루기(장력) 공식 (GAME_RULES.md '빙어 낚시'). 서버는 성공 판정에, 클라이언트는 게이지를 바로 움직이는 데 같은 공식을 쓴다.
-- 고정 간격(STEP)으로만 계산하므로 같은 seed와 같은 누름 기록이면 두 곳의 결과가 같다.
local Config = require(script.Parent.Config)

local Fishing = {}

Fishing.STEP = 1 / 30

-- 빙어가 당기거나 풀어 주는 빠르기 (장력 변화/초). 버튼과 상관없이 불규칙하게 더해진다
function Fishing.Pull(seed: number, t: number): number
	local a = (seed % 997) / 997 * 2 * math.pi
	local b = (seed % 613) / 613 * 2 * math.pi
	local fade = math.min(1, t / 0.8) -- 처음에는 얌전하다
	return fade * Config.FISHING_FISH_PULL * (math.sin(t * 3.1 + a) * 0.7 + math.sin(t * 7.3 + b) * 0.4)
end

-- 힘겨루기 한 판. held: 지금 낚시 버튼을 누르고 있는지
function Fishing.NewReel(seed: number)
	return { seed = seed, t = 0, tension = 0.5, good = 0, out = 0, held = true, result = nil :: string? }
end

local function step(reel)
	local dt = Fishing.STEP
	local rate = if reel.held then Config.FISHING_TENSION_RISE else -Config.FISHING_TENSION_FALL
	reel.tension = math.clamp(reel.tension + (rate + Fishing.Pull(reel.seed, reel.t)) * dt, 0, 1)
	reel.t += dt
	if reel.tension >= Config.FISHING_GREEN_LOW and reel.tension <= Config.FISHING_GREEN_HIGH then
		reel.good += dt
		reel.out = 0
	else
		reel.out += dt
	end
	if reel.good >= Config.FISHING_GOOD_TIME - 1e-6 then
		reel.result = "success"
	elseif reel.out >= Config.FISHING_SLIP_TIME - 1e-6 then
		reel.result = if reel.tension > Config.FISHING_GREEN_HIGH then "snapped" else "slack"
	elseif reel.t >= Config.FISHING_REEL_LIMIT then
		reel.result = "slack"
	end
end

-- 힘겨루기를 untilT(시작한 뒤 흐른 초)까지 계산한다. 결과가 나면 멈춘다
function Fishing.Advance(reel, untilT: number)
	while not reel.result and reel.t + Fishing.STEP <= untilT do
		step(reel)
	end
end

return Fishing
