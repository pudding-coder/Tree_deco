-- 뽑기(룰렛) 효과음. 소리 id·음량은 모두 src/shared/Config.luau의 "뽑기 효과음" 절에 있다
-- 비워 둔("") 소리는 그냥 안 난다
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Rarity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rarity"))

local GachaSfx = {}

local function newSound(name: string, id: string, volume: number, looped: boolean?): Sound?
	if id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Volume = volume
	sound.Looped = looped == true
	sound.Parent = SoundService
	return sound
end

-- 한 번 재생하고 끝나면 스스로 지우는 효과음 (여러 개가 겹쳐 울려도 서로 안 끊긴다)
local function playOnce(id: string, volume: number, pitch: number?)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = pitch or 1
	sound.Parent = SoundService
	sound:Play()
	game:GetService("Debris"):AddItem(sound, 10)
end

function GachaSfx.PlayClick()
	playOnce(Config.GACHA_CLICK_SOUND_ID, Config.GACHA_SFX_VOLUME)
end

function GachaSfx.PlayReverse()
	playOnce(Config.GACHA_REVERSE_SOUND_ID, Config.GACHA_SFX_VOLUME)
end

-- order: 몇 번째로 멈추는 칸인지 (1, 2, 3). 두 번째만 음을 높인다
function GachaSfx.PlayStop(order: number)
	local pitch = if order == 2 then Config.GACHA_STOP_PITCH_2 else 1
	playOnce(Config.GACHA_STOP_SOUND_ID, Config.GACHA_SFX_VOLUME, pitch)
end

function GachaSfx.PlayRarity(rarityIndex: number)
	local id = Config.GACHA_RARITY_SOUND_IDS[rarityIndex]
	if id then
		playOnce(id, Config.GACHA_SFX_VOLUME)
	end
	if rarityIndex == Rarity.Count then
		playOnce(Config.GACHA_SECRET_EXTRA_SOUND_ID, Config.GACHA_SFX_VOLUME)
	end
end

-- 슬롯이 도는 동안 계속 반복되는 소리. slowdown(0~1, 1이면 마지막으로 완전히 느려짐)을 매 프레임 알려 주면
-- 마지막 칸이 멈추기 직전에 소리가 천천히 늘어진다
local spinSound: Sound? = nil

function GachaSfx.StartSpin()
	GachaSfx.StopSpin()
	spinSound = newSound("GachaSpin", Config.GACHA_SPIN_SOUND_ID, Config.GACHA_SFX_VOLUME, true)
	if spinSound then
		spinSound:Play()
	end
end

function GachaSfx.SetSpinSlowdown(slowdown: number)
	if not spinSound then
		return
	end
	local t = math.clamp(slowdown, 0, 1)
	spinSound.PlaybackSpeed = 1 - t * (1 - Config.GACHA_SPIN_SLOWEST_SPEED)
end

function GachaSfx.StopSpin()
	if spinSound then
		spinSound:Stop()
		spinSound:Destroy()
		spinSound = nil
	end
end

return GachaSfx
