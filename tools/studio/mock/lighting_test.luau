-- christmas_market_lighting.lua를 apply → apply → restore 순서로 돌려 원래 조명이 돌아오는지 검사한다
local bloom = Instance.new("BloomEffect"); bloom.Intensity = 1; bloom.Size = 24; bloom.Threshold = 2; bloom.Parent = game.Lighting
local function run(mode)
	local src = if mode == "restore" then string.gsub(SCRIPT, 'local MODE = "apply"', 'local MODE = "restore"') else SCRIPT
	local f, err = loadstring(src); assert(f, err); f()
end
run("apply")
print("CHECK applied", game.Lighting.ClockTime, game.Lighting.Atmosphere ~= nil, game.Lighting.BloomEffect.Intensity)
run("apply")
print("CHECK backup_clock_kept", game.ServerStorage.ChristmasMarketLightingBackup:GetAttribute("ClockTime"))
run("restore")
local L = game.Lighting
print("CHECK restored", L.ClockTime, L.Brightness, L:FindFirstChild("Atmosphere") == nil, L:FindFirstChild("ColorCorrectionEffect") == nil, L.BloomEffect.Intensity, #L:GetChildren(), game.ServerStorage:FindFirstChild("ChristmasMarketLightingBackup") == nil)
