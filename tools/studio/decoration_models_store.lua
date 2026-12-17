-- 흰 공(임시 모양)으로 보이던 장식에 Creator Store 모델을 넣는다. docs/DECORATION_MODELS.md "Creator Store 모델 한꺼번에 넣기" 참고.
-- 모델을 받아 스크립트·소리·효과·Humanoid 등을 모두 지우고(검수), 앞이 -Z(Front)를 보게 돌려
-- ReplicatedStorage.DecorationModels에 장식 id 이름으로 넣는다. 크기·위치는 게임이 자동으로 맞춘다.
-- 다시 실행하면 이 스크립트가 넣었던 모델(속성 StoreAsset)만 바꾼다. 손으로 넣은 모델이 이미 있으면 건드리지 않는다.
-- 띠(Garland)는 모델 하나를 게임이 줄을 따라 여러 개 매달아 띠 모양을 만든다.

-- id: 장식 id, asset: Creator Store 에셋 ID, rot: 앞이 -Z를 보게 돌리는 각도(도, X·Y·Z 순서)
local MODELS = {
	{ id = "Noob", asset = 80194092692694, rot = { 0, 0, 0 } }, -- happy noob / Weiser39 (비슷한 것: 뉴비 피규어(키링 고리 없음))
	{ id = "DotPresentBox", asset = 11746359784, rot = { 0, 0, 0 } }, -- Gift of the Christmas Birthday / Tyler_inzk (흰 바탕 빨간 무늬)
	{ id = "Snowflake", asset = 3251705941, rot = { 0, 90, 0 } }, -- Snowflake / H_uskys
	{ id = "PresentBox", asset = 15297567420, rot = { 0, 0, 0 } }, -- Gift Box / oqywiwhwg (빨간 바탕 눈꽃 무늬)
	{ id = "IceBingsu", asset = 1007404712, rot = { 0, 0, 0 } }, -- Halo-Halo / ChillesAGame (비슷한 것: Halo-Halo(필리핀 빙수))
	{ id = "Gingerbread", asset = 16323546147, rot = { 0, 0, 0 } }, -- CHARACTER_Gingerbread Man / TheMr_Eager
	{ id = "Snowman", asset = 192140614, rot = { 0, 0, 0 } }, -- Snowman / Elliott_RBLX
	{ id = "Stocking", asset = 12614627403, rot = { 0, 90, 0 } }, -- Christmas Stocking / Astrra
	{ id = "NoEntrySign", asset = 1686584845, rot = { 0, 0, 0 } }, -- No Entry Sign / caIxm (비슷한 것: 빨간 진입금지 도로 표지판(글자 없음))
	{ id = "Donut", asset = 13742217239, rot = { -90, 0, 0 } }, -- Obby Spinning Donut / redDevi1
	{ id = "ChristmasRingDonut", asset = 564892183, rot = { -90, 0, 0 } }, -- Day 4: Christmas Donut Hat / Azibuhh
	{ id = "Tinsel", asset = 159714170, rot = { 0, 0, 0 } }, -- Retro Weekend: Sparkle Time Tornado / 4Sci (비슷한 것: 금색 나선 반짝이 리본을 줄에 반복)
	{ id = "DonutGarland", asset = 107066701950749, rot = { -90, 0, 0 } }, -- Sweet Choco Donut / MetaverseEngedi
	{ id = "SantaHat", asset = 717529054, rot = { 0, 0, 0 } }, -- Santa Hat / lordlesha
	{ id = "CuteSnowman", asset = 5760375852, rot = { 0, 0, 0 } }, -- Cute SnowMan / vikitor567
	{ id = "KeycapGarland", asset = 136114739124766, rot = { -90, 0, 0 } }, -- Keycap / HonzaSC66
	{ id = "Angel", asset = 107723081577505, rot = { 0, 0, 0 } }, -- Angel Creature / cube3D
	{ id = "BusinessHoursSign", asset = 1596037791, rot = { 0, 0, 0 } }, -- Neon Sign Open / MainFunny_Guest1337 (비슷한 것: 네온 OPEN 간판)
	{ id = "CandyCaneChain", asset = 4517715767, rot = { 0, 0, 0 } }, -- Candy Cane / Conigin
	{ id = "NeonLights", asset = 41756458, rot = { 0, 0, 0 } }, -- Christmas Tree Lights / Darknesschaos
	{ id = "BombardiroTopper", asset = 111138597903728, rot = { 0, 0, 0 } }, -- Bombardiro crocodilo / NoStart Studios
	{ id = "TralaleroKeyring", asset = 111854862176457, rot = { 0, 0, 0 } }, -- Tralalero Tralala / BeanGGTV (비슷한 것: 트랄랄레로 피규어(키링 고리 없음))
	{ id = "AuroraRibbon", asset = 4147864335, rot = { 0, 90, 0 } }, -- Cute Bow / Cymbopo (비슷한 것: 연보라 리본을 줄에 반복)
	{ id = "SantaSleigh", asset = 11590155491, rot = { 0, 0, 0 } }, -- Santa Sleigh! / TheBeterDev
	{ id = "CrystalSnowflake", asset = 19750555, rot = { -90, 0, 0 } }, -- ice topper! / Imbued
	{ id = "SantaWithSleigh", asset = 11800452962, rot = { 0, 0, 0 } }, -- Santa's sleigh with reindeers / saulitoelchido2011
	{ id = "HeartPresentBox", asset = 82447893844853, rot = { 0, 0, 0 } }, -- Heart Valentine Chocolate Box [Red] / Rhysisadougus3
	{ id = "GiantTungSahur", asset = 138151705692565, rot = { 0, -90, 0 } }, -- Tung Tung Tung Sahur / ArrogantArgon
	{ id = "GalaxyOrb", asset = 125503433480279, rot = { 0, 0, 0 } }, -- Galaxy Orb / cube3D
}

local REMOVE = {
	"LuaSourceContainer", "ParticleEmitter", "Smoke", "Fire", "Sparkles", "Sound", "Beam", "Trail", "Light",
	"Humanoid", "CharacterMesh", "BodyColors", "Camera", "ClickDetector", "ProximityPrompt", "Explosion",
	"BodyMover", "Constraint", "JointInstance", "ValueBase", "Configuration", "BindableEvent", "BindableFunction",
	"RemoteEvent", "RemoteFunction", "Dialog", "ForceField",
}

local function loadAsset(id)
	if LOAD_ASSET then -- 검수 도구가 내려받은 파일을 넣어 줄 때
		return LOAD_ASSET(id)
	end
	return game:GetObjects("rbxassetid://" .. id)
end

local RS = game:GetService("ReplicatedStorage")
local folder = RS:FindFirstChild("DecorationModels")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "DecorationModels"
	folder.Parent = RS
end

local done, skipped, failed = {}, {}, {}
for _, info in MODELS do
	local existing = folder:FindFirstChild(info.id)
	if existing and existing:GetAttribute("StoreAsset") == nil then
		table.insert(skipped, info.id)
		continue
	end
	local ok, objects = pcall(loadAsset, info.asset)
	if not ok or not objects or #objects == 0 then
		table.insert(failed, info.id)
		warn("불러오지 못했습니다:", info.id, info.asset, objects)
		continue
	end
	local model = Instance.new("Model")
	model.Name = info.id
	for _, o in objects do
		o.Parent = model
	end
	-- Tool·Accessory·Hat은 안의 것을 꺼내고 껍데기만 없앤다 (주워 들 수 없게)
	local shells = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Tool") or d:IsA("Accessory") or d:IsA("Accoutrement") or d:IsA("HopperBin") then
			table.insert(shells, d)
		end
	end
	for i = #shells, 1, -1 do
		local s = shells[i]
		for _, c in s:GetChildren() do
			c.Parent = s.Parent
		end
		s.Parent = nil
	end
	-- 지울 것을 모두 모은 뒤 지운다
	local kills, scripts = {}, 0
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			scripts += 1
		end
		for _, cls in REMOVE do
			if d:IsA(cls) then
				table.insert(kills, d)
				break
			end
		end
	end
	for _, d in kills do
		d.Parent = nil
	end
	-- 완전히 투명한 손잡이 파츠(Handle 등)는 크기 계산을 틀어지게 하므로 뺀다. 안에 든 파츠는 위로 꺼내고,
	-- 데칼·텍스처·SurfaceGui가 붙은 투명 파츠(글자판)는 보이는 것이라 남긴다
	local hidden = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency >= 0.99 and not d:FindFirstChildWhichIsA("Decal") and not d:FindFirstChildWhichIsA("SurfaceGui") then
			table.insert(hidden, d)
		end
	end
	for _, d in hidden do
		for _, c in d:GetChildren() do
			if c:IsA("BasePart") or c:IsA("Model") then
				c.Parent = d.Parent
			end
		end
		d.Parent = nil
	end
	-- 파츠: 고정, 닿음 없음, 앉기·스폰 끔
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			if d:IsA("Seat") or d:IsA("VehicleSeat") then
				d.Disabled = true
			end
			if d:IsA("SpawnLocation") then
				d.Enabled = false
			end
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		table.insert(failed, info.id)
		warn("파츠가 없는 모델입니다:", info.id, info.asset)
		continue
	end
	-- 모델 상자 가운데를 축으로 돌려 앞이 -Z를 보게
	local mn, mx
	for _, p in parts do
		local c, h = p.CFrame.Position, p.Size / 2
		mn = mn and Vector3.new(math.min(mn.X, c.X - h.X), math.min(mn.Y, c.Y - h.Y), math.min(mn.Z, c.Z - h.Z)) or c - h
		mx = mx and Vector3.new(math.max(mx.X, c.X + h.X), math.max(mx.Y, c.Y + h.Y), math.max(mx.Z, c.Z + h.Z)) or c + h
	end
	local center = (mn + mx) / 2
	local turn = CFrame.new(center) * CFrame.Angles(math.rad(info.rot[1]), math.rad(info.rot[2]), math.rad(info.rot[3])) * CFrame.new(-center)
	for _, p in parts do
		p.CFrame = turn * p.CFrame
	end
	model:SetAttribute("StoreAsset", tostring(info.asset)) -- 큰 ID가 잘리지 않게 글자로
	if existing then
		existing:Destroy()
	end
	model.Parent = folder
	table.insert(done, string.format("%s(스크립트 %d개 지움)", info.id, scripts))
end

print(string.format("장식 모델 %d개를 넣었습니다: %s", #done, table.concat(done, ", ")))
if #skipped > 0 then
	print("이미 손으로 넣은 모델이 있어 건너뛰었습니다: " .. table.concat(skipped, ", "))
end
if #failed > 0 then
	warn("넣지 못했습니다: " .. table.concat(failed, ", "))
end
