-- 배경음악: Config.MUSIC_PLAYLIST의 곡을 차례로 반복 재생한다 (각 플레이어 화면에서만)
-- 곡·음량은 Config.luau의 "배경음악" 절. 끄고 켜는 버튼은 GachaUI의 설정 창에 있다
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Music = {}

local LOAD_TIMEOUT = 10 -- 곡을 불러오지 못하면 이 시간(초) 뒤 다음 곡으로 넘어간다

local sound: Sound? = nil
local enabled = true
local index = 0
local token = 0 -- 곡이 바뀔 때마다 늘려서, 이전 곡의 기다림이 다음 곡을 건드리지 않게 한다
local changedCallbacks = {}

local function playNext()
	local list = Config.MUSIC_PLAYLIST
	if not sound or #list == 0 then
		return
	end
	token += 1
	local myToken = token
	index = index % #list + 1
	sound:Stop()
	sound.SoundId = list[index]
	sound:Play()
	-- 지워졌거나 막힌 곡이면 Ended가 오지 않으므로 다음 곡으로 넘긴다
	task.delay(LOAD_TIMEOUT, function()
		if myToken == token and sound and not sound.IsLoaded then
			warn("[Music] 곡을 불러오지 못했습니다: " .. list[index])
			playNext()
		end
	end)
end

function Music.IsEnabled(): boolean
	return enabled
end

function Music.SetEnabled(on: boolean)
	enabled = on
	if sound then
		sound.Volume = if on then Config.MUSIC_VOLUME else 0
	end
	for _, callback in changedCallbacks do
		callback(on)
	end
end

function Music.OnChanged(callback: (boolean) -> ())
	table.insert(changedCallbacks, callback)
end

function Music.Start()
	if #Config.MUSIC_PLAYLIST == 0 then
		return
	end
	sound = Instance.new("Sound")
	sound.Name = "BackgroundMusic"
	sound.Volume = Config.MUSIC_VOLUME
	sound.Looped = false
	sound.Parent = SoundService
	sound.Ended:Connect(playNext)
	-- 매번 첫 곡만 들리지 않게 시작 곡을 무작위로 고른다
	index = math.random(0, #Config.MUSIC_PLAYLIST - 1)
	playNext()
end

return Music
