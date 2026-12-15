-- 크리스마스 마켓 조명: 보라·분홍 겨울 저녁 하늘 + 따뜻한 빛 (Command Bar)
-- 쓰는 법: Play를 멈춘 상태에서 이 파일 전체를 Command Bar에 붙여 넣고 Enter
--   MODE = "apply"   지금 조명을 ServerStorage.ChristmasMarketLightingBackup에 적어 두고 저녁 조명을 켠다
--                    (다시 실행해도 처음 적어 둔 원래 조명은 덮어쓰지 않는다)
--   MODE = "restore" 적어 둔 원래 조명으로 되돌리고 백업을 지운다
-- 하늘 그림(Sky)은 바꾸지 않는다(에셋 ID를 쓰지 않는다). 노을색은 Atmosphere와 시간(ClockTime)으로 낸다.
-- 블룸은 약하게(번지지 않게) 둔다. 그림자·조명 방식(Technology)은 그대로 둔다.

local MODE = "apply" -- "apply" 켜기 · "restore" 되돌리기

local LIGHTING = { -- Lighting 속성
	ClockTime = 17.6, -- 해가 낮게 깔린 저녁
	Brightness = 1.6,
	Ambient = Color3.fromRGB(78, 70, 96), -- 그늘: 보라 기운
	OutdoorAmbient = Color3.fromRGB(122, 108, 150),
	ColorShift_Top = Color3.fromRGB(255, 196, 150), -- 햇빛 받는 면: 따뜻한 분홍 금색
	ColorShift_Bottom = Color3.fromRGB(119, 115, 157), -- 아래 면: 더스크 퍼플
	EnvironmentDiffuseScale = 0.6,
	EnvironmentSpecularScale = 0.4,
	ExposureCompensation = 0.1,
	ShadowSoftness = 0.3,
}
local ATMOSPHERE = { -- 멀리 갈수록 분홍·보라 안개 (맵 끝이 하늘에 녹아 보이게)
	Density = 0.36,
	Offset = 0.2,
	Color = Color3.fromRGB(229, 176, 172), -- Pink E5B0AC
	Decay = Color3.fromRGB(119, 115, 157), -- Purple 77739D
	Glare = 0.2,
	Haze = 1.6,
}
local BLOOM = { Intensity = 0.35, Size = 18, Threshold = 1.4 } -- 약한 블룸
local COLOR = { -- 살짝 따뜻하고 부드럽게
	Brightness = 0.02,
	Contrast = 0.06,
	Saturation = 0.08,
	TintColor = Color3.fromRGB(255, 244, 236),
}

----------------------------------------------------------------
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")
local BACKUP = "ChristmasMarketLightingBackup"
local EFFECT_CLASSES = { "Atmosphere", "BloomEffect", "ColorCorrectionEffect" }

local function isEffect(inst: Instance)
	for _, cls in EFFECT_CLASSES do
		if inst:IsA(cls) then
			return true
		end
	end
	return false
end

if MODE == "restore" then
	local backup = ServerStorage:FindFirstChild(BACKUP)
	assert(backup, "백업이 없습니다. apply를 한 적이 없거나 이미 되돌렸습니다")
	for key in LIGHTING do
		local v = backup:GetAttribute(key)
		if v ~= nil then
			Lighting[key] = v
		end
	end
	for _, d in Lighting:GetChildren() do
		if isEffect(d) then
			d:Destroy()
		end
	end
	local saved = backup:FindFirstChild("Effects")
	local n = 0
	if saved then
		for _, e in saved:GetChildren() do
			e.Parent = Lighting
			n += 1
		end
	end
	backup:Destroy()
	print(string.format("[조명] 원래 조명으로 되돌렸습니다 (효과 %d개 복원)", n))
	return
end
assert(MODE == "apply", 'MODE는 "apply" 또는 "restore"여야 합니다')

-- 1. 원래 조명 적어 두기 (처음 한 번만)
local backup = ServerStorage:FindFirstChild(BACKUP)
if not backup then
	backup = Instance.new("Configuration")
	backup.Name = BACKUP
	for key in LIGHTING do
		backup:SetAttribute(key, Lighting[key])
	end
	local saved = Instance.new("Folder")
	saved.Name = "Effects"
	saved.Parent = backup
	for _, d in Lighting:GetChildren() do
		if isEffect(d) then
			d:Clone().Parent = saved
		end
	end
	backup.Parent = ServerStorage
	print("[조명] 원래 조명을 ServerStorage." .. BACKUP .. "에 적어 두었습니다")
end

-- 2. 저녁 조명 켜기
for key, v in LIGHTING do
	Lighting[key] = v
end
local function effect(class: string, props)
	local e = Lighting:FindFirstChildOfClass(class)
	if not e then
		e = Instance.new(class)
		e.Parent = Lighting
	end
	for k, v in props do
		e[k] = v
	end
	pcall(function()
		e.Enabled = true -- Atmosphere에는 Enabled가 없다
	end)
	return e
end
effect("Atmosphere", ATMOSPHERE)
effect("BloomEffect", BLOOM)
effect("ColorCorrectionEffect", COLOR)
print("[조명] 저녁 조명을 켰습니다. 되돌리려면 MODE를 \"restore\"로 바꿔 다시 실행해 주세요. 저장(Cmd + S)을 잊지 마세요")
