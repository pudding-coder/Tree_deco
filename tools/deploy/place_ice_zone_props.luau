--!strict
-- 빙어 체험 존을 소품으로 꾸민다: Blender로 만든 소품(빙어 상자·얼음 블록·나무 썰매·빙어 건조대·휴식 벤치)과
-- Creator Store 무료 모델(펭귄·눈사람·얼음낚시 텐트·낚싯대 걸이·나무통·장작·모닥불·눈 덮인 소나무).
--
-- 사용법: lune run tools/deploy/place_ice_zone_props.luau <플레이스.rbxl> <결과.rbxl> <Blender 모델 폴더> <색 표.json> <스토어 모델 폴더>
--   <Blender 모델 폴더>: tools/deploy/upload_models.py로 올리고 받은 build/models/<이름>.rbxm
--   <색 표.json>: assets/models/map/IceZoneProps_colors.json (tools/blender/make_ice_zone_props.py가 만든다)
--   <스토어 모델 폴더>: assets/models/store/<에셋 ID>.rbxm
-- 결과는 Workspace.IceFishingZone.Decor 에 들어간다. 여러 번 돌려도 같다(있던 Decor를 지우고 다시 만든다).
--
-- 자리: 작은 원 가운데에서 본 각도(도, 0도 = 큰 원 쪽 = 입구)와 거리(스터드). ice_fishing_zone.lua·place_log_cabin.luau와 같은 각도.
--   지금 있는 것: 입구 0도(울타리 반지름 42), 산장 130도·60, 포장마차 트럭 -35도·57, 낚시 자리 ±45·±135도·17,
--   얼음 호수 반지름 34, 눈 테두리 37.5, 벽 가로등 약 49·80·113.5·146.5·180도(와 음수)·68
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local basePath, outPath, modelDir, colorsPath, storeDir =
	process.args[1], process.args[2], process.args[3], process.args[4], process.args[5]
if not (basePath and outPath and modelDir and colorsPath and storeDir) then
	print("사용법: lune run tools/deploy/place_ice_zone_props.luau <플레이스.rbxl> <결과.rbxl> <Blender 모델 폴더> <색 표.json> <스토어 모델 폴더>")
	process.exit(2)
end

local function fail(msg: string)
	print("빙어 체험 존 소품 넣기 실패: " .. msg)
	process.exit(1)
end

-- 놓을 것. on = 바닥 ("ground" 울타리 밖 눈밭, "rim" 호수 눈 테두리, "ice" 얼음 위)
-- face = 앞(-Z)이 보는 곳: "center"(호수 가운데), "out"(바깥), "path"(입구 길 바깥쪽, 오는 사람을 본다), {a, r}(그 자리)
-- yaw = face 뒤에 더 돌리는 각도(도). side = 반지름 방향에 수직으로 옮기는 거리(+ = 각도가 커지는 쪽)
-- blender = Blender 모델 이름, scale = 배율 / store = 에셋 ID, height 또는 size(가장 긴 변) 또는 scale(배율 그대로)
-- solid = 부딪힘 (기본 true), fx = 불·연기를 남긴다
local PLACES = {
	-- 펭귄 조형물 (25 Days of Christmas: Day 16 - Penguin, 1248547871): 입구 밖 오른쪽에서 오는 사람을 맞는다
	{ store = 1248547871, height = 7.5, a = 18, r = 47.5, on = "ground", face = "path" },
	-- 눈사람 (Snowman, 1428488219): 입구 밖 왼쪽
	{ store = 1428488219, height = 7.0, a = -18, r = 47.5, on = "ground", face = "path", yaw = -90 }, -- 원래 앞이 -X
	-- 얼음 블록: 입구 기둥 아래 작은 것 둘, 호수 가장자리 큰 것 둘
	{ blender = "IceBlocks", scale = 0.42, a = 13, r = 44.2, on = "ground", face = "out", yaw = 20 },
	{ blender = "IceBlocks", scale = 0.38, a = -13, r = 44.2, on = "ground", face = "out", yaw = -40 },
	{ blender = "IceBlocks", scale = 0.9, a = 100, r = 35.5, on = "rim", face = "center", yaw = 180 },
	{ blender = "IceBlocks", scale = 0.8, a = -112, r = 35.5, on = "rim", face = "center", yaw = 150 },
	-- 빙어 상자: 낚시 자리 넷 옆, 산장 앞 길 왼쪽에 둘 쌓기
	{ blender = "FishCrate", a = 60, r = 25.5, on = "ice", face = "center", yaw = 12 },
	{ blender = "FishCrate", a = -60, r = 25.5, on = "ice", face = "center", yaw = -8 },
	{ blender = "FishCrate", a = 120, r = 25.5, on = "ice", face = "center", yaw = 5 },
	{ blender = "FishCrate", a = -120, r = 25.5, on = "ice", face = "center", yaw = -15 },
	{ blender = "FishCrate", a = 130, r = 48.5, side = -6.5, on = "ground", face = "center", yaw = 90 },
	{ blender = "FishCrate", a = 130, r = 48.5, side = -6.5, lift = 1.9, on = "ground", face = "center", yaw = 98 },
	{ blender = "FishCrate", a = 130, r = 45.6, side = -6.8, on = "ground", face = "center", yaw = 80 },
	-- 나무 썰매: 산장 앞 오른쪽 빈 곳
	{ blender = "WoodSled", a = 130, r = 50, side = 8.5, on = "ground", face = "center", yaw = 35 },
	-- 빙어 건조대: 산장 왼쪽 벽 옆 (벽과 나란히)
	{ blender = "DryingRack", a = 130, r = 51, side = -15.5, on = "ground", face = "center", yaw = 90 },
	-- 장작 더미·나무통: 산장 오른쪽 벽 옆
	{ store = 14725885274, size = 6.5, a = 130, r = 56, side = 11.6, on = "ground", face = "center", yaw = 90 },
	{ store = 14725885274, size = 6.0, a = 130, r = 56.2, side = 11.6, lift = 1.75, on = "ground", face = "center", yaw = 92 },
	{ store = 11646010485, height = 3.3, a = 130, r = 51.2, side = 12.2, on = "ground", face = "center" },
	{ store = 11646010485, height = 3.0, a = 130, r = 50.5, side = 15, on = "ground", face = "center", yaw = 40 },
	{ store = 11646010485, height = 3.3, a = 130, r = 53, side = -11, on = "ground", face = "center", yaw = 10 },
	-- 휴식 벤치: 울타리 안쪽 눈 테두리에서 호수를 본다
	{ blender = "SnowBench", a = 65, r = 39.6, on = "rim", face = "center", solid = false },
	{ blender = "SnowBench", a = -65, r = 39.6, on = "rim", face = "center", solid = false },
	{ blender = "SnowBench", a = 165, r = 39.6, on = "rim", face = "center", solid = false },
	-- 모닥불 쉼터: 울타리 밖 남쪽, 모닥불을 벤치 둘과 장작이 둘러싼다
	{ store = 2889936178, size = 3.6, a = -96, r = 53, on = "ground", face = "center", fx = true, solid = false },
	{ blender = "SnowBench", a = -96, r = 47.6, on = "ground", face = { -96, 53 }, solid = false },
	{ blender = "SnowBench", a = -96, r = 58.4, on = "ground", face = { -96, 53 }, solid = false },
	{ store = 14725885274, size = 5.0, a = -96, r = 53, side = -6, on = "ground", face = { -96, 53 }, yaw = 90 },
	-- 얼음낚시 텐트 (tent mesh, 82123545): 호수 건너편과 남쪽 얼음 위.
	-- 옛 메시(version 1.00)라 파트 상자(7)보다 실제 모양이 크다(약 27 x 25 x 13): scale로 직접 줄이고, 메시 바닥이 파트 바닥보다 1.85배 아래라 lift로 올린다
	{ store = 82123545, scale = 0.42, lift = 0.78, a = 180, r = 24, on = "ice", face = "center" },
	{ store = 82123545, scale = 0.38, lift = 0.7, a = -90, r = 25, on = "ice", face = "center", yaw = 20 },
	-- 낚싯대 걸이 (Fishing rods in holders, 14312312046): 텐트 옆
	{ store = 14312312046, height = 6.0, a = -164, r = 25.5, on = "ice", face = "center" },
	-- 눈 덮인 소나무 (Snowy Pine Tree, 1389824471): 울타리와 벽 가로등 사이 빈 곳
	{ store = 1389824471, height = 15, a = 33, r = 57, on = "ground", face = "center", yaw = 10 },
	{ store = 1389824471, height = 17, a = 96, r = 57, on = "ground", face = "center", yaw = 70 },
	{ store = 1389824471, height = 16, a = -64, r = 57, on = "ground", face = "center", yaw = 140 },
	{ store = 1389824471, height = 15, a = -131, r = 57, on = "ground", face = "center", yaw = 200 },
}

-- 벤치 앉는 자리 (벤치 기준, make_ice_zone_props.py의 좌판 높이 1.87 + 눈): 좌우 ±1.5, 앞이 -Z
local BENCH_SEAT_X, BENCH_SEAT_Y, BENCH_SEAT_Z = 1.5, 2.0, -0.05

local palette = serde.decode("json", fs.readFile(colorsPath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local zone = ws:FindFirstChild("IceFishingZone")
local walls = ws:FindFirstChild("MapWalls")
if not (zone and walls) then
	fail("Workspace에 IceFishingZone·MapWalls가 없습니다")
end
local zoneCenter = walls:GetAttribute("IceFishingCenter")
local mainCenter = walls:GetAttribute("MainCenter")
if not (zoneCenter and mainCenter) then
	fail("MapWalls에 IceFishingCenter·MainCenter 속성이 없습니다")
end
local cx, cz = zoneCenter.X, zoneCenter.Z
local toMain = Vector3.new(mainCenter.X - cx, 0, mainCenter.Z - cz).Unit
local side = Vector3.new(-toMain.Z, 0, toMain.X)
local function dirAt(deg: number): any
	local a = math.rad(deg)
	return toMain * math.cos(a) + side * math.sin(a)
end

-- 바닥 높이
local ground = 3.3
local fence = zone:FindFirstChild("Fence")
if fence then
	for _, p in fence:GetChildren() do
		if p.Name == "Post" then
			ground = p.CFrame.Position.Y - 2.1
			break
		end
	end
end
local pond = zone:FindFirstChild("Pond")
local function topOf(name: string, default: number): number
	local p = pond and pond:FindFirstChild(name)
	if p and p:IsA("BasePart") then
		return p.CFrame.Position.Y + p.Size.X / 2 -- 원기둥은 X가 높이
	end
	return default
end
local iceTop = topOf("Ice", ground)
local rimTop = topOf("SnowRim", ground)
print(string.format("[바닥] 눈밭 %.2f, 눈 테두리 %.2f, 얼음 %.2f", ground, rimTop, iceTop))

local old = zone:FindFirstChild("Decor")
if old then
	old:Destroy()
	print("[지움] IceFishingZone.Decor")
end
local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = zone

local function pointAt(a: number, r: number, s: number?): any
	local d = dirAt(a)
	local t = Vector3.new(-d.Z, 0, d.X) -- 각도가 커지는 쪽
	return Vector3.new(cx, 0, cz) + d * r + t * (s or 0)
end

local function placeCFrame(e: any): any
	local floor = if e.on == "ice" then iceTop elseif e.on == "rim" then rimTop else ground
	local p = pointAt(e.a, e.r, e.side)
	local pos = Vector3.new(p.X, floor + (e.lift or 0), p.Z)
	local target
	if e.face == "center" then
		target = Vector3.new(cx, pos.Y, cz)
	elseif e.face == "out" then
		target = pos + (pos - Vector3.new(cx, pos.Y, cz))
	elseif e.face == "path" then
		target = Vector3.new(cx, pos.Y, cz) + toMain * 120 -- 입구 길 저 멀리 (큰 원 쪽에서 오는 사람)
	elseif type(e.face) == "table" then
		local q = pointAt(e.face[1], e.face[2])
		target = Vector3.new(q.X, pos.Y, q.Z)
	end
	local cf = if target and (target - pos).Magnitude > 0.01 then CFrame.lookAt(pos, target) else CFrame.new(pos)
	return cf * CFrame.Angles(0, math.rad(e.yaw or 0), 0)
end

local function settle(p: any, solid: boolean)
	p.Anchored = true
	p.CanCollide = solid
	p.CanTouch = false
	p.CanQuery = solid
	p.Locked = true
end

-- 1. Blender 소품: 메시 파트마다 색 표의 색·재질을 칠한다. Roblox가 FBX를 키워 들이므로 Blender 크기로 되돌린다
local blenderCache = {}
local function blenderModel(name: string): { any }
	if blenderCache[name] then
		return blenderCache[name]
	end
	local path = modelDir .. "/" .. name .. ".rbxm"
	if not fs.isFile(path) then
		fail("Blender 모델이 없습니다: " .. path)
	end
	local meshes = {}
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		for _, d in root:GetDescendants() do
			if d:IsA("MeshPart") then
				table.insert(meshes, d)
			end
		end
	end
	local info = palette.models[name]
	if not info or #meshes == 0 then
		fail("색 표나 모델에 " .. name .. " 이(가) 없습니다")
	end
	-- 모든 조각을 감싸는 X 폭으로 배율을 구한다 (Blender X 폭 = Roblox X 폭)
	local lo, hi = math.huge, -math.huge
	for _, m in meshes do
		local x, half = m.CFrame.Position.X, m.Size.X / 2
		lo, hi = math.min(lo, x - half), math.max(hi, x + half)
	end
	local k = info.size[1] / (hi - lo)
	blenderCache[name] = { meshes = meshes, k = k }
	return blenderCache[name]
end

local function placeBlender(e: any, index: number)
	local src = blenderModel(e.blender)
	local k = src.k * (e.scale or 1)
	local place = placeCFrame(e)
	local model = Instance.new("Model")
	model.Name = string.format("%s_%d", e.blender, index)
	model:SetAttribute("BlenderModel", true)
	for _, m0 in src.meshes do
		local m = m0:Clone()
		local key = string.match(m.Name, "^" .. e.blender .. "_(%w+)$")
		local rgb = key and palette.colors[key]
		if not rgb then
			fail("색 표에 없는 이름: " .. m.Name)
		end
		local local_ = m0.CFrame
		m.Size = m0.Size * k
		m.CFrame = place * (CFrame.new(local_.Position * k) * local_.Rotation)
		m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		local mat = palette.materials[key]
		m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
		if key == "FishBelly" or key == "FishFin" or key == "IceChip" then
			m.Reflectance = 0.15 -- 비늘·얼음 반짝임
		end
		for _, d in m:GetChildren() do
			d:Destroy()
		end
		settle(m, e.solid ~= false)
		m.Parent = model
	end
	-- 벤치에는 앉을 자리 둘 (투명 Seat. 벤치 몸통은 부딪히지 않게 해서 다가가면 앉는다)
	if e.blender == "SnowBench" then
		for _, x in { -BENCH_SEAT_X, BENCH_SEAT_X } do
			local seat = Instance.new("Seat")
			seat.Name = "BenchSeat"
			seat.Size = Vector3.new(1.8, 0.2, 1.2)
			seat.CFrame = place * CFrame.new(x * (e.scale or 1), BENCH_SEAT_Y * (e.scale or 1), BENCH_SEAT_Z)
			seat.Anchored = true
			seat.CanCollide = false
			seat.CanTouch = true
			seat.Transparency = 1
			seat.Locked = true
			seat.Parent = model
		end
	end
	model.Parent = decor
end

-- 2. Creator Store 모델: 스크립트·용접·소리·빛은 버리고 크기를 맞춘다
local storeCache = {}
local KEEP = { BasePart = true, DataModelMesh = true, Decal = true, Texture = true, SurfaceAppearance = true, Model = true, Folder = true }
local FX = { Fire = true, Smoke = true }
local function keepable(inst: any, fx: boolean): boolean
	for class in KEEP do
		if inst:IsA(class) then
			return true
		end
	end
	return fx and FX[inst.ClassName] == true
end

local function placeStore(e: any, index: number)
	if not storeCache[e.store] then
		local path = storeDir .. "/" .. tostring(e.store) .. ".rbxm"
		if not fs.isFile(path) then
			fail("스토어 모델이 없습니다: " .. path)
		end
		storeCache[e.store] = roblox.deserializeModel(fs.readFile(path))
	end
	local prop = Instance.new("Model")
	prop.Name = string.format("Store%d_%d", index, e.store)
	prop:SetAttribute("CreatorStoreAsset", e.store)
	local fx = e.fx == true
	-- 그릇(Hat·Accessory·Tool 같은)은 안의 파트만 꺼내고, 나머지 버릴 것은 버린다
	local function take(inst: any)
		for _, d in inst:GetChildren() do
			if keepable(d, fx) then
				take(d)
			elseif d:FindFirstChildWhichIsA("BasePart", true) then
				take(d)
				for _, c in d:GetChildren() do
					c.Parent = inst
				end
				d:Destroy()
			else
				d:Destroy()
			end
		end
	end
	for _, root in storeCache[e.store] do
		root:Clone().Parent = prop
	end
	take(prop)
	local parts = {}
	for _, d in prop:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Transparency >= 1 and not fx then
				d:Destroy() -- 보이지 않는 받침·충돌 파트
			else
				table.insert(parts, d)
			end
		end
	end
	if #parts == 0 then
		fail(string.format("스토어 모델 %d 에 파트가 없습니다", e.store))
	end
	-- 경계 상자 (돌아간 파트도 감싼다)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in parts do
		local cf, half = p.CFrame, p.Size / 2
		local ext = Vector3.new(
			math.abs(cf.XVector.X) * half.X + math.abs(cf.YVector.X) * half.Y + math.abs(cf.ZVector.X) * half.Z,
			math.abs(cf.XVector.Y) * half.X + math.abs(cf.YVector.Y) * half.Y + math.abs(cf.ZVector.Y) * half.Z,
			math.abs(cf.XVector.Z) * half.X + math.abs(cf.YVector.Z) * half.Y + math.abs(cf.ZVector.Z) * half.Z
		)
		local c = cf.Position
		lo = Vector3.new(math.min(lo.X, c.X - ext.X), math.min(lo.Y, c.Y - ext.Y), math.min(lo.Z, c.Z - ext.Z))
		hi = Vector3.new(math.max(hi.X, c.X + ext.X), math.max(hi.Y, c.Y + ext.Y), math.max(hi.Z, c.Z + ext.Z))
	end
	local size = hi - lo
	local s = if e.scale then e.scale elseif e.height then e.height / size.Y else e.size / math.max(size.X, size.Y, size.Z)
	local bottom = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	local place = placeCFrame(e)
	for _, p in parts do
		local cf = p.CFrame
		p.Size = p.Size * s
		p.CFrame = place * (CFrame.new((cf.Position - bottom) * s) * cf.Rotation)
		settle(p, e.solid ~= false and p.Transparency < 1)
	end
	for _, d in prop:GetDescendants() do
		if d:IsA("SpecialMesh") then
			if d.MeshType == Enum.MeshType.FileMesh then
				d.Scale = d.Scale * s
			end
			d.Offset = d.Offset * s
		elseif d:IsA("DataModelMesh") then
			d.Offset = d.Offset * s
		elseif d:IsA("Texture") then
			d.StudsPerTileU = d.StudsPerTileU * s
			d.StudsPerTileV = d.StudsPerTileV * s
		elseif d:IsA("Fire") then
			d.Size = math.clamp(d.Size * s, 2, 30)
			d.Heat = d.Heat * s
		elseif d:IsA("Smoke") then
			d.Size = d.Size * s
		end
	end
	prop.Parent = decor
end

local counts = { blender = 0, store = 0 }
for i, e in PLACES do
	if e.blender then
		placeBlender(e, i)
		counts.blender += 1
	else
		placeStore(e, i)
		counts.store += 1
	end
end
-- 모닥불 불빛 (밤에 따뜻하게)
for _, m in decor:GetChildren() do
	if m:GetAttribute("CreatorStoreAsset") == 2889936178 then
		local lo = nil
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				lo = p
				break
			end
		end
		if lo then
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 170, 90)
			l.Range = 14
			l.Brightness = 1.2
			l.Shadows = false
			l.Parent = lo
		end
	end
end
print(string.format("[빙어 체험 존 꾸미기] Blender 소품 %d개, Creator Store 모델 %d개", counts.blender, counts.store))

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
