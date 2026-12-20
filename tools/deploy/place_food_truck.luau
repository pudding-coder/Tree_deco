--!strict
-- 빙어 체험 존 옆에 "포장마차" 트럭(떡볶이·빙어튀김)(Workspace.MapDecor.FoodTruck)을 놓는다.
-- 울타리 밖, 입구 길(0도)과 IceLamp5(-49도) 사이에 판매 창이 호수 가운데를 보게 세운다.
--
-- 사용법: lune run tools/deploy/place_food_truck.luau <플레이스.rbxl> <결과.rbxl> <트럭.rbxm> <색 표.json>
--   <트럭.rbxm>: tools/deploy/upload_models.py로 올리고 받은 build/models/FoodTruck.rbxm
--   <색 표.json>: assets/models/map/FoodTruck_colors.json (tools/blender/make_food_truck.py가 만든다)
-- 여러 번 돌려도 같다(있던 FoodTruck을 지우고 다시 만든다).
--
-- 만드는 것:
--   - 트럭 메시 (색 표대로 칠하고 닿지 않게)
--   - Collision: 짐칸·운전석·판매대 투명 충돌 상자
--   - VendorSpot: 판매대 앞 투명 파트. 클라이언트(FishingUI)가 여기에 "주문하기" 버튼을 달고,
--     서버(FoodService)는 여기서 Config.FOOD_COOK_DISTANCE 안에서만 요리를 받는다
--   - FoodSeat1~3: 판매대 앞 높은 의자 위 Seat. 안의 Plate가 그 자리 앞 판매대 위 음식 놓는 곳
--   - VendorNpcSpot: 가게 안 디딤판 위 주인 자리(발 높이, 앞 = 판매 창). 서버(FoodService)가 게임을 시작할 때
--     여기에 Roblox NPC 주인(파마머리·앞치마·고무장갑 아주머니)을 세운다
--   - 따뜻한 노란 빛 두 개, 냄비·큰 그릇 위 김(연기 파티클, 적게)

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum
local ColorSequence = roblox.ColorSequence
local NumberSequence = roblox.NumberSequence
local NumberRange = roblox.NumberRange

local TRUCK_ANGLE = -36 -- 작은 원 가운데에서 본 트럭 방향(도). 0도 = 큰 원 쪽(입구 길), 산장은 130도
local TRUCK_DIST = 60 -- 작은 원 가운데에서 트럭 가운데까지 (울타리 42, 바깥 벽 약 77)
-- Blender 모델 치수 (make_food_truck.py의 CHASSIS_L): 차대 길이로 원래 스터드 크기를 되찾는다
local CHASSIS_L = 19.6

local basePath, outPath, modelPath, colorsPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelPath and colorsPath) then
	print("사용법: lune run tools/deploy/place_food_truck.luau <플레이스.rbxl> <결과.rbxl> <트럭.rbxm> <색 표.json>")
	process.exit(2)
end

local function fail(msg: string)
	print("포장마차 넣기 실패: " .. msg)
	process.exit(1)
end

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
local decor = ws:FindFirstChild("MapDecor")
if not decor then
	decor = Instance.new("Folder")
	decor.Name = "MapDecor"
	decor.Parent = ws
end

-- 작은 원 기준 방향 (ice_fishing_zone.lua의 dirAt과 같다)
local cx, cz = zoneCenter.X, zoneCenter.Z
local toMain = Vector3.new(mainCenter.X - cx, 0, mainCenter.Z - cz).Unit
local side = Vector3.new(-toMain.Z, 0, toMain.X)
local function dirAt(deg: number): any
	local a = math.rad(deg)
	return toMain * math.cos(a) + side * math.sin(a)
end

-- 바닥 높이: 울타리 기둥(땅 + 2.1)에서 읽는다
local ground = 0
local fence = zone:FindFirstChild("Fence")
if fence then
	for _, p in fence:GetChildren() do
		if p.Name == "Post" then
			ground = p.CFrame.Position.Y - 2.1
			break
		end
	end
end

-- 1. 있던 트럭 지우기
local old = decor:FindFirstChild("FoodTruck")
if old then
	old:Destroy()
	print("[지움] MapDecor.FoodTruck")
end

-- 2. 트럭 놓기: 판매 창(-Z)이 호수 가운데를 본다
local hd = dirAt(TRUCK_ANGLE)
local pos = Vector3.new(cx + hd.X * TRUCK_DIST, ground, cz + hd.Z * TRUCK_DIST)
local pivot = CFrame.lookAt(pos, Vector3.new(cx, ground, cz))

local roots = roblox.deserializeModel(fs.readFile(modelPath))
local meshes = {}
for _, root in roots do
	if root:IsA("MeshPart") then
		table.insert(meshes, root)
	end
	for _, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			table.insert(meshes, d)
		end
	end
end
local chassis = nil
for _, m in meshes do
	if m.Name == "FoodTruck_Chassis" then
		chassis = m
	end
end
if not chassis then
	fail("트럭 모델에 FoodTruck_Chassis가 없습니다")
end
-- Roblox가 FBX를 들일 때 크기를 바꾼다: 차대 길이로 원래 스터드 크기를 되찾는다
local k = CHASSIS_L / chassis.Size.X
print(string.format("[트럭] 메시 %d개, 크기 배율 %.5f", #meshes, k))

local truck = Instance.new("Model")
truck.Name = "FoodTruck"
truck:SetAttribute("BlenderModel", true)
for _, m in meshes do
	local key = string.match(m.Name, "^FoodTruck_(%w+)$")
	local rgb = key and palette.colors[key]
	if not rgb then
		fail("색 표에 없는 이름: " .. m.Name)
	end
	local local_ = m.CFrame
	m.Size = m.Size * k
	m.CFrame = pivot * (CFrame.new(local_.Position * k) * local_.Rotation)
	m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	local mat = palette.materials[key]
	m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
	if mat == "Glass" then
		m.Transparency = 0.35
	end
	m.Anchored = true
	m.CanCollide = false
	m.CanTouch = false
	m.CanQuery = false
	m.CastShadow = mat ~= "Neon"
	m.Locked = true
	for _, d in m:GetChildren() do
		d:Destroy()
	end
	m.Parent = truck
end

-- 3. 충돌 상자. 좌표는 트럭 기준(판매 창 -Z). FBX를 들이면 Blender x가 뒤집힌다: Roblox x = -Blender x,
--    Roblox y = Blender z, Roblox z = Blender y (운전석이 -X 쪽)
local collision = Instance.new("Folder")
collision.Name = "Collision"
collision.Parent = truck
local function block(name: string, center: any, size: any)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = pivot * CFrame.new(center)
	p.Transparency = 1
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = false
	p.Locked = true
	p.Parent = collision
	return p
end
block("Body", Vector3.new(1, 4.8, 0), Vector3.new(16, 9.6, 7.5)) -- 짐칸 (Blender x -9~7)
block("Cab", Vector3.new(-9.2, 3.7, 0), Vector3.new(4.4, 7.4, 7.5)) -- 운전석 (Blender x 7~11.4)
block("Counter", Vector3.new(1, 4.7, -4.4), Vector3.new(11.8, 0.3, 1.8)) -- 판매대 (Blender y -5.25~-3.5)

-- 4. 주인 앞 자리 (주문하기 버튼·요리 거리 검사 기준)
local spot = Instance.new("Part")
spot.Name = "VendorSpot"
spot.Anchored = true
spot.CanCollide = false
spot.CanTouch = false
spot.CanQuery = false
spot.Transparency = 1
spot.Size = Vector3.new(2, 2, 2)
spot.CFrame = pivot * CFrame.new(-1.9, 3.5, -5.6) -- 주인(Blender x 1.9) 앞, 판매대 바깥
spot.Locked = true
spot.Parent = truck

-- 주인 NPC가 설 자리: 디딤판(Blender x 1.9, y -1.15, 높이 2.6) 위. 앞(-Z)이 판매 창
local npcSpot = Instance.new("Part")
npcSpot.Name = "VendorNpcSpot"
npcSpot.Anchored = true
npcSpot.CanCollide = false
npcSpot.CanTouch = false
npcSpot.CanQuery = false
npcSpot.Transparency = 1
npcSpot.Size = Vector3.new(1, 0.2, 1)
npcSpot.CFrame = pivot * CFrame.new(-1.9, 2.6, -1.15)
npcSpot.Locked = true
npcSpot.Parent = truck

-- 판매대 앞 높은 의자 세 개 위에 Seat (make_food_truck.py의 STOOL_XS·STOOL_Y·STOOL_TOP).
-- 앞이 트럭(판매대)을 보고, 안의 Plate(Attachment)가 그 자리 앞 판매대 위 음식 놓는 곳이다 (FoodService)
local STOOL_XS = { -4.4, -1.2, 2.0 } -- Blender x
local STOOL_Y, STOOL_TOP = -6.75, 3.4
local COUNTER_TOP, PLATE_Z = 4.85, -4.85
for i, bx in STOOL_XS do
	local seat = Instance.new("Seat")
	seat.Name = "FoodSeat" .. i
	seat.Anchored = true
	seat.Transparency = 1
	seat.Size = Vector3.new(1.8, 0.2, 1.8)
	-- 앞(-Z)이 트럭 쪽(+Z)을 보게 180도 돌린다
	seat.CFrame = pivot * CFrame.new(-bx, STOOL_TOP + 0.1, STOOL_Y) * CFrame.Angles(0, math.pi, 0)
	seat.Locked = true
	local plate = Instance.new("Attachment")
	plate.Name = "Plate"
	plate.CFrame = seat.CFrame:Inverse() * (pivot * CFrame.new(-bx, COUNTER_TOP, PLATE_Z))
	plate.Parent = seat
	seat.Parent = truck
end

-- 5. 따뜻한 노란 빛 (차양 아래·가게 안)
local WARM = Color3.fromRGB(255, 200, 120)
local function light(name: string, at: any, range: number, brightness: number)
	local a = Instance.new("Part")
	a.Name = name
	a.Anchored = true
	a.CanCollide = false
	a.CanTouch = false
	a.CanQuery = false
	a.Transparency = 1
	a.Size = Vector3.new(0.2, 0.2, 0.2)
	a.CFrame = pivot * CFrame.new(at)
	a.Locked = true
	local l = Instance.new("PointLight")
	l.Color = WARM
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = a
	a.Parent = truck
end
light("AwningLight", Vector3.new(1, 7.4, -5.5), 22, 1.6)
light("InsideLight", Vector3.new(1, 8.2, 0), 14, 1.2)

-- 6. 김 (냄비와 큰 그릇 위. 가벼운 기기를 위해 적게)
local function steam(name: string, at: any, rate: number, size: number)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = at
	local e = Instance.new("ParticleEmitter")
	e.Name = "Steam"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	e.Transparency = NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, 0.6), roblox.NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, size), roblox.NumberSequenceKeypoint.new(1, size * 2.5) })
	e.Lifetime = NumberRange.new(1.5, 2.5)
	e.Speed = NumberRange.new(1.5, 2.5)
	e.Rate = rate
	e.SpreadAngle = roblox.Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Top
	e.LightInfluence = 0.5
	e.Parent = a
	return a
end
local steamBase = Instance.new("Part")
steamBase.Name = "SteamBase"
steamBase.Anchored = true
steamBase.CanCollide = false
steamBase.CanTouch = false
steamBase.CanQuery = false
steamBase.Transparency = 1
steamBase.Size = Vector3.new(0.2, 0.2, 0.2)
steamBase.CFrame = pivot
steamBase.Locked = true
steam("PotSteam", Vector3.new(3.4, 5.8, -2.75), 3, 0.8).Parent = steamBase -- 떡볶이 냄비 (Blender x -3.4)
steam("BowlSteam", Vector3.new(0.4, 13.8, 0.9), 2, 1.6).Parent = steamBase -- 지붕 위 큰 그릇
steamBase.Parent = truck

truck.PrimaryPart = chassis
truck.Parent = decor
print(string.format("[트럭] %.1f도 · %.1f스터드, 자리 (%.1f, %.1f, %.1f)", TRUCK_ANGLE, TRUCK_DIST, pos.X, pos.Y, pos.Z))

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
