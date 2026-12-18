--!strict
-- 광장 둘레 세 갈래 길 사이 눈밭에 Blender로 만든 크리스마스 마켓 부스(룰렛·물약·업그레이드)를 세운다.
-- 룰렛 부스는 계산대 없이 앞이 열려 있고 안에 슬롯머신이 있다. 물약·업그레이드 부스는 계산대가 있다.
-- 눈밭 한 칸마다 물약·룰렛·업그레이드 순서로 세 자리를 나란히 두고, 자리마다 같은 부스 두 개를
-- 등을 맞대고 세워 광장 쪽과 바깥(트리 자리) 쪽 어디서나 부스 앞면이 보인다. 모두 3칸 x 3자리 x 2개 = 18개.
--
-- 사용법: lune run tools/deploy/place_market_booths.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <색 표.json>
--   <모델 폴더>: tools/deploy/upload_models.py로 올리고 받은 BoothRoulette.rbxm·BoothPotion.rbxm·BoothUpgrade.rbxm이 든 폴더
--   <색 표.json>: assets/models/map/MarketBooths_colors.json (tools/blender/make_market_booths.py가 만든다)
-- 여러 번 돌려도 같다(있던 Workspace.MapDecor.MarketBooths를 지우고 다시 만든다).
-- 결과는 Workspace.MapDecor.MarketBooths (MapDecor 안이라 밤에 Weather.luau가 등불을 밝힌다).

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

-- 자리: 별 기둥에서 본 방향(도, atan2(z, x))과 거리. 세 갈래 길은 약 2도·122도·-117도에 있고,
-- 그 사이 눈밭이 세 칸이다. 별 기둥에서 가로등(거리 85, 18도부터 30도마다)으로 늘어진 전구 줄 밑을 피해
-- 줄과 줄 사이 각도(33도부터 30도마다)에 세운다. 한 칸 안에서 물약·룰렛·업그레이드 순서(각도가 커지는 쪽)다.
local KINDS = {
	{ name = "BoothPotion", label = "물약 부스" },
	{ name = "BoothRoulette", label = "룰렛 부스" },
	{ name = "BoothUpgrade", label = "업그레이드 부스" },
}
local SECTORS = { -- 칸마다 첫 자리 각도 (칸 가운데 자리는 +30, 마지막 자리는 +60)
	{ id = "S1", first = 33 }, -- 2도 길 ~ 122도 길
	{ id = "S2", first = 153 }, -- 122도 길 ~ 243도 길 (150~167도 거리 31~50의 장식 탁자·트리 바깥)
	{ id = "S3", first = -87 }, -- -117도 길 ~ 2도 길
}
local STEP = 30 -- 한 칸 안 자리 사이 각도
local BOOTHS = {}
for _, sec in SECTORS do
	for i, kind in KINDS do
		table.insert(BOOTHS, { name = kind.name, label = kind.label, sector = sec.id, angle = sec.first + (i - 1) * STEP })
	end
end
-- 자리마다 부스 두 개를 등을 맞대고 세운다: 하나는 별 기둥(광장)을, 하나는 바깥(트리 자리)을 본다.
local DIST = 64 -- 별 기둥 가운데에서 두 부스가 맞댄 뒷벽까지 (눈밭: 광장 끝 30 ~ 가로등 85·둘레 길 87)
local SCALE = 1.0 -- 부스 크기 배율
local BACK_OFF = 3.8 -- 부스 가운데에서 뒷벽 바깥면까지 (Blender BACK_Y + 판 두께), SCALE 곱하기 전
local SIDES = {
	{ suffix = "Plaza", outward = false }, -- 광장(별 기둥)을 본다
	{ suffix = "Tree", outward = true }, -- 바깥 트리 자리 쪽을 본다
}

-- Blender 치수 (make_market_booths.py). Roblox 쪽 좌표: x = -Blender x, y = Blender z, z = Blender y (정면 -Z)
-- 충돌 상자: { 가운데, 크기 } (부스 기준 좌표). 메시는 닿지 않고 이 투명 파트가 막는다.
-- 가판대 부스(물약·업그레이드): 계산대·벽·지붕 한 덩어리
local STALL_BOXES = {
	{ name = "Body", center = Vector3.new(0, 6.1, -0.1), size = Vector3.new(15.5, 12.2, 7.7) },
}
-- 룰렛 부스: 계산대 없이 앞이 열려 있어 안에 들어가 슬롯머신 앞에 선다. 마루·뒷벽·옆벽(뒤쪽 절반)·앞 기둥·
-- 슬롯머신(make_market_booths.py의 SLOT_SCALE 0.97, SLOT_Y 1.45)·선물만 막는다
local SLOT_BOXES = {
	{ name = "Floor", center = Vector3.new(0, 0.125, -0.2), size = Vector3.new(14.8, 0.25, 7.8) },
	{ name = "BackWall", center = Vector3.new(0, 6.1, 3.45), size = Vector3.new(15.5, 12.2, 0.7) },
	{ name = "SideWallL", center = Vector3.new(-7.4, 6.1, 1.6), size = Vector3.new(0.7, 12.2, 4.1) },
	{ name = "SideWallR", center = Vector3.new(7.4, 6.1, 1.6), size = Vector3.new(0.7, 12.2, 4.1) },
	{ name = "PostL", center = Vector3.new(-7.4, 4.7, -3.6), size = Vector3.new(0.8, 9.4, 0.8) },
	{ name = "PostR", center = Vector3.new(7.4, 4.7, -3.6), size = Vector3.new(0.8, 9.4, 0.8) },
	{ name = "SlotBase", center = Vector3.new(0, 2.4, 1.38), size = Vector3.new(6.9, 4.3, 3.8) },
	{ name = "SlotTop", center = Vector3.new(0, 7.6, 1.45), size = Vector3.new(5.8, 6.2, 2.8) },
	{ name = "GiftsInL", center = Vector3.new(5.4, 1.1, 1.6), size = Vector3.new(1.8, 2.2, 1.6) },
	{ name = "GiftsInR", center = Vector3.new(-5.4, 0.7, 1.0), size = Vector3.new(1.8, 1.4, 2.8) },
	{ name = "GiftsOut", center = Vector3.new(7.9, 1.1, -4.8), size = Vector3.new(2.6, 2.2, 2.0) },
}
local BOX_SETS = { BoothRoulette = SLOT_BOXES, BoothPotion = STALL_BOXES, BoothUpgrade = STALL_BOXES }
local FOOT_TOP = 18 -- 겹침 검사 높이

local basePath, outPath, modelDir, colorsPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelDir and colorsPath) then
	print("사용법: lune run tools/deploy/place_market_booths.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <색 표.json>")
	process.exit(2)
end

local function fail(msg: string)
	print("부스 넣기 실패: " .. msg)
	process.exit(1)
end

local palette = serde.decode("json", fs.readFile(colorsPath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local decor = ws:FindFirstChild("MapDecor")
if not decor then
	fail("Workspace.MapDecor가 없습니다")
end

-- 광장 가운데: 별 기둥 파트들의 가운데 (ground_paving.lua와 같은 계산)
local pole = ws:FindFirstChild("StarPole", true)
if not pole then
	fail("StarPole(별 기둥)이 없습니다")
end
local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
for _, d in pole:GetDescendants() do
	if d:IsA("BasePart") then
		local p, s = d.CFrame.Position, d.Size
		lo = Vector3.new(math.min(lo.X, p.X - s.X / 2), 0, math.min(lo.Z, p.Z - s.Z / 2))
		hi = Vector3.new(math.max(hi.X, p.X + s.X / 2), 0, math.max(hi.Z, p.Z + s.Z / 2))
	end
end
local center = (lo + hi) / 2

-- 바닥 높이: Baseplate 윗면 (눈밭이라 보도블럭이 없다)
local floorY = 0
local baseFolder = ws:FindFirstChild("Baseplate")
local basePart = baseFolder and (if baseFolder:IsA("BasePart") then baseFolder else baseFolder:FindFirstChild("Baseplate"))
if basePart and basePart:IsA("BasePart") then
	floorY = basePart.CFrame.Position.Y + basePart.Size.Y / 2
end
local groundY = floorY

-- 1. 옛 부스 지우기
local old = decor:FindFirstChild("MarketBooths")
if old then
	old:Destroy()
	print("[지움] MapDecor.MarketBooths")
end
local folder = Instance.new("Folder")
folder.Name = "MarketBooths"

local function invisibleBlock(parent: any, name: string, cf: any, size: any)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Locked = true
	p.Parent = parent
	return p
end

local function light(parent: any, name: string, cf: any, color: any, range: number, brightness: number)
	local a = Instance.new("Part")
	a.Name = name
	a.Anchored = true
	a.Size = Vector3.new(0.2, 0.2, 0.2)
	a.CFrame = cf
	a.Transparency = 1
	a.CanCollide = false
	a.CanTouch = false
	a.CanQuery = false
	a.CastShadow = false
	a.Locked = true
	a.Parent = parent
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = a
end

local footprints = {}
local function loadMeshes(info: any): ({ any }, number)
	local spec = palette.booths[info.name]
	if not spec then
		fail("색 표에 " .. info.name .. " 치수가 없습니다")
	end
	local path = modelDir .. "/" .. info.name .. ".rbxm"
	if not fs.isFile(path) then
		fail(path .. " 이 없습니다 (upload_models.py로 받아 주세요)")
	end
	local meshes = {}
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, d in list do
			if d:IsA("MeshPart") then
				table.insert(meshes, d)
			end
		end
	end
	if #meshes == 0 then
		fail(info.name .. ".rbxm에 메시가 없습니다")
	end
	-- Roblox가 FBX를 들일 때 크기를 키운다: 메시마다 Blender에서 잰 가장 긴 변으로 배율을 되찾는다
	local ks = {}
	for _, m in meshes do
		local want = spec.meshes[m.Name]
		if not want then
			fail("색 표에 없는 메시 이름: " .. m.Name)
		end
		table.insert(ks, want / math.max(m.Size.X, m.Size.Y, m.Size.Z))
	end
	table.sort(ks)
	local k = ks[math.floor(#ks / 2) + 1]
	if ks[#ks] / ks[1] > 1.02 then
		fail(string.format("%s 메시 배율이 서로 다릅니다 (%.5f ~ %.5f)", info.name, ks[1], ks[#ks]))
	end
	return meshes, k
end

for _, info in BOOTHS do
	local a = math.rad(info.angle)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	for _, side in SIDES do
		local meshes, k = loadMeshes(info)
		k *= SCALE
		local r = if side.outward then DIST + BACK_OFF * SCALE else DIST - BACK_OFF * SCALE
		local pos = Vector3.new(center.X + dir.X * r, groundY, center.Z + dir.Z * r)
		local pivot = if side.outward
			then CFrame.lookAt(pos, pos + dir)
			else CFrame.lookAt(pos, Vector3.new(center.X, groundY, center.Z))
		local function at(x: number, y: number, z: number): any
			return pivot * CFrame.new(x * SCALE, y * SCALE, z * SCALE)
		end

		local model = Instance.new("Model")
		model.Name = info.name .. info.sector .. side.suffix -- 예: BoothPotionS1Plaza (BoothPrompts는 앞의 Booth<종류>만 본다)
		model:SetAttribute("BlenderModel", true)
		model:SetAttribute("Label", info.label)
		model:SetAttribute("Facing", if side.outward then "Tree" else "Plaza")
		model:SetAttribute("Sector", info.sector)
		model:SetAttribute("Scale", SCALE) -- src/client/BoothPrompts.luau가 버튼 자리를 맞출 때 쓴다
		for _, m in meshes do
			local key = string.match(m.Name, "^Booth%a+_(%w+)$")
			local rgb = key and palette.colors[key]
			if not rgb then
				fail("색 표에 없는 색: " .. m.Name)
			end
			local local_ = m.CFrame
			m.Size = m.Size * k
			m.CFrame = pivot * (CFrame.new(local_.Position * k) * local_.Rotation)
			m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
			local mat = palette.materials[key]
			m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
			m.Transparency = palette.transparency[key] or 0
			m.Anchored = true
			m.CanCollide = false
			m.CanTouch = false
			m.CanQuery = false
			m.CastShadow = not (mat == "Neon" or mat == "Glass")
			m.Locked = true
			for _, d in m:GetChildren() do
				d:Destroy()
			end
			m.Parent = model
		end

		-- 충돌: 투명 파트 (메시는 닿지 않는다)
		local collision = Instance.new("Folder")
		collision.Name = "Collision"
		collision.Parent = model
		local boxes = {}
		for _, bx in BOX_SETS[info.name] do
			local c, sz = bx.center * SCALE, bx.size * SCALE
			table.insert(boxes, { center = c, size = sz })
			invisibleBlock(collision, bx.name, pivot * CFrame.new(c), sz)
		end

		-- 불빛 (밤에 Weather.luau가 MapDecor 불빛을 밝힌다)
		local warm = Color3.fromRGB(255, 204, 128)
		for _, sx in { -1, 1 } do
			light(model, "LanternLight", at(sx * 8.5, 7.3, -3.6), warm, 12, 1.1)
		end
		light(model, "CounterLight", at(0, 9.5, -1.8), warm, 16, 1.2)

		-- 부스 앞 버튼 자리 (src/client/BoothPrompts.luau가 여기에 ProximityPrompt를 단다)
		local spot = Instance.new("Part")
		spot.Name = "PromptSpot"
		spot.Anchored = true
		spot.Size = Vector3.new(0.5, 0.5, 0.5)
		spot.CFrame = at(0, 3, if info.name == "BoothRoulette" then -1.2 else -4.3) -- 룰렛: 슬롯머신 앞, 나머지: 계산대 앞
		spot.Transparency = 1
		spot.CanCollide = false
		spot.CanTouch = false
		spot.CanQuery = false
		spot.CastShadow = false
		spot.Locked = true
		spot.Parent = model

		model.WorldPivot = pivot
		model.Parent = folder
		table.insert(footprints, { inv = pivot:Inverse(), name = model.Name, boxes = boxes })
		print(string.format("[%s] 메시 %d개, 배율 %.5f, 자리 (%.1f, %.1f, %.1f), %d도, 거리 %.1f, %s 쪽을 봄", model.Name, #meshes, k, pos.X, pos.Y, pos.Z,
			info.angle, r, if side.outward then "트리" else "광장"))
	end
end
folder.Parent = decor

-- 2. 부스 자리에 있던 입체 눈(MapSnow)은 계산대·바닥을 뚫고 나오므로 ServerStorage로 옮긴다 (지우지 않는다)
local function inside(q: any, margin: number): string?
	for _, f in footprints do
		local l = f.inv * q
		for _, bx in f.boxes do
			local d = l - bx.center
			if math.abs(d.X) < bx.size.X / 2 + margin and math.abs(d.Z) < bx.size.Z / 2 + margin then
				return f.name
			end
		end
	end
	return nil
end
local moved = 0
local snow = ws:FindFirstChild("MapSnow")
if snow then
	local store = game:GetService("ServerStorage")
	local keep = store:FindFirstChild("RemovedByBooths") or Instance.new("Folder")
	keep.Name = "RemovedByBooths"
	keep.Parent = store
	for _, d in snow:GetDescendants() do
		if d:IsA("BasePart") and d.Parent and inside(d.CFrame.Position, 1) then
			local top = d
			while top.Parent ~= nil and top.Parent ~= snow and not (top.Parent :: any):IsA("Folder") do
				top = top.Parent :: any
			end
			top:SetAttribute("OriginalParent", top.Parent and top.Parent:GetFullName() or "")
			top.Parent = keep
			moved += 1
		end
	end
end
print(string.format("[눈] 부스 자리의 입체 눈 %d개를 ServerStorage.RemovedByBooths로 옮겼습니다", moved))

-- 3. 부스와 겹치는 다른 것 알려 주기 (옮기지 않는다)
local hits = {}
for _, d in ws:GetDescendants() do
	if d:IsA("BasePart") and not d:IsDescendantOf(folder) and d.Transparency < 1 then
		local skip = false
		for _, name in { "MapPaths", "MapSnow", "Baseplate", "Terrain", "ChristmasVillageExterior" } do
			local f = ws:FindFirstChild(name, true)
			if f and (d == f or d:IsDescendantOf(f)) then
				skip = true
				break
			end
		end
		if not skip then
			local q = d.CFrame.Position
			local booth = inside(q, 0)
			if booth and q.Y < groundY + FOOT_TOP then
				local top = d
				while top.Parent and top.Parent ~= ws and top.Parent ~= decor and not top.Parent:IsA("Folder") do
					top = top.Parent
				end
				hits[top:GetFullName() .. " -> " .. booth] = true
			end
		end
	end
end
local n = 0
for k in hits do
	print("[겹침] " .. k)
	n += 1
end
print(string.format("[겹침] %d개 (손으로 옮기거나 그대로 둔다)", n))

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
