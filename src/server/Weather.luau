-- 하늘·눈 박자: 서버는 "언제"만 정해 Workspace 속성으로 알린다. 실제 하늘색과 눈송이는 클라이언트(src/client/Weather.luau)가 그린다
--   SkyCycleStart  하늘 한 바퀴(노을 → 저녁 → 밤 → 저녁)가 시작된 서버 시각. 모두 같은 시각을 보므로 화면이 서로 맞는다
--   Snowing        true면 눈이 내린다. 그치고 내리는 시간은 Config.SNOW_CLEAR_SECONDS / SNOW_FALL_SECONDS 사이에서 무작위
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Weather = {}

function Weather.Init()
	workspace:SetAttribute("SkyCycleStart", workspace:GetServerTimeNow())
	workspace:SetAttribute("Snowing", false)
	if not Config.SNOW_ENABLED then
		return
	end
	task.spawn(function()
		local rng = Random.new()
		local clear, fall = Config.SNOW_CLEAR_SECONDS, Config.SNOW_FALL_SECONDS
		-- 서버가 막 열렸을 때는 첫 눈을 조금 빨리 내린다
		task.wait(rng:NextNumber(clear[1] * 0.3, clear[1]))
		while true do
			workspace:SetAttribute("Snowing", true)
			task.wait(rng:NextNumber(fall[1], fall[2]))
			workspace:SetAttribute("Snowing", false)
			task.wait(rng:NextNumber(clear[1], clear[2]))
		end
	end)
end

return Weather
