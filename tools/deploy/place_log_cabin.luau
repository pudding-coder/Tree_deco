--!strict
-- 빙어 체험 존의 옛 오두막(Hut)을 Blender로 만든 통나무 산장(LogCabin)으로 바꾸고,
-- 산장 쪽 울타리를 뚫어 길로 잇는다. 산장 안에 들어갈 수 있게 투명 충돌 벽·바닥을 세운다.
--
-- 사용법: lune run tools/deploy/place_log_cabin.luau <플레이스.rbxl> <결과.rbxl> <산장.rbxm> <색 표.json>
--   <산장.rbxm>: tools/deploy/upload_models.py로 올리고 받은 build/models/LogCabin.rbxm
--   <색 표.json>: assets/models/map/LogCabin_colors.json (tools/blender/make_log_cabin.py가 만든다)
-- 여러 번 돌려도 같다(있던 LogCabin·CabinGate·CabinPath를 지우고 다시 만든다).
-- 자리·크기는 tools/studio/ice_fishing_zone.lua의 CABIN_* 값과 같게 둔다.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local CABIN_ANGLE = 130 -- 작은 원 가운데에서 본 산장 방향(도). 0도 = 큰 원 쪽 (예전 오두막 자리)
local CABIN_DIST = 60 -- 작은 원 가운데에서 산장 가운데까지 (작은 원 반지름 75 안에 지붕까지 들어간다)
local FENCE_RADIUS = 42 -- ice_fishing_zone.lua와 같게
local GAP_HALF_ANGLE = 6 -- 이 각도 안의 울타리 기둥을 뺀다 (기둥 간격 8도라 하나가 빠진다)
local PATH_WIDTH = 6
-- Blender 모델 치수 (make_log_cabin.py): 마루 폭 = 2 * (W/2 - LOG_R)
local FLOOR_WIDTH = 2 * (16 / 2 - 0.62)

local basePath, outPath, modelPath, colorsPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelPath and colorsPath) then
	print("사용법: lune run tools/deploy/place_log_cabin.luau <플레이스.rbxl> <결과.rbxl> <산장.rbxm> <색 표.json>")
	process.exit(2)
end

local function fail(msg: string)
	print("산장 넣기 실패: " .. msg)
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

-- 작은 원 기준 방향 (ice_fishing_zone.lua의 dirAt과 같다)
local cx, cz = zoneCenter.X, zoneCenter.Z
local toMain = Vector3.new(mainCenter.X - cx, 0, mainCenter.Z - cz).Unit
local side = Vector3.new(-toMain.Z, 0, toMain.X)
local function dirAt(deg: number): any
	local a = math.rad(deg)
	return toMain * math.cos(a) + side * math.sin(a)
end
local function flatAngle(p: any): number -- 0도 = 큰 원 쪽, ice_fishing_zone.lua의 각도와 같은 방향
	local d = Vector3.new(p.X - cx, 0, p.Z - cz)
	return math.deg(math.atan2(d:Dot(side), d:Dot(toMain)))
end
local function angleDiff(a: number, b: number): number
	return math.abs((a - b + 180) % 360 - 180)
end

-- 바닥 높이: 울타리 기둥(땅 + 2.1)에서 읽는다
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

-- 1. 옛 오두막·옛 산장 지우기
for _, name in { "Hut", "LogCabin", "CabinGate", "CabinPath" } do
	local old = zone:FindFirstChild(name)
	if old then
		old:Destroy()
		print("[지움] IceFishingZone." .. name)
	end
end

-- 2. 산장 놓기: 정면(-Z)이 호수 가운데를 본다
local hd = dirAt(CABIN_ANGLE)
local pos = Vector3.new(cx + hd.X * CABIN_DIST, ground, cz + hd.Z * CABIN_DIST)
local pivot = CFrame.lookAt(pos, Vector3.new(cx, ground, cz))

local roots = roblox.deserializeModel(fs.readFile(modelPath))
local meshes = {}
for _, root in roots do
	for _, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			table.insert(meshes, d)
		end
	end
end
local floor = nil
for _, m in meshes do
	if m.Name == "LogCabin_Floor" then
		floor = m
	end
end
if not floor then
	fail("산장 모델에 LogCabin_Floor가 없습니다")
end
-- Roblox가 FBX를 들일 때 가장 긴 변을 2048에 맞춰 키운다: 마루 폭으로 원래 스터드 크기를 되찾는다
local k = FLOOR_WIDTH / floor.Size.X
print(string.format("[산장] 메시 %d개, 크기 배율 %.5f", #meshes, k))

local cabin = Instance.new("Model")
cabin.Name = "LogCabin"
cabin:SetAttribute("BlenderModel", true)
for _, m in meshes do
	local key = string.match(m.Name, "^LogCabin_(%w+)$")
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
	m.Anchored = true
	m.CanCollide = false
	m.CanTouch = false
	m.CanQuery = false
	m.CastShadow = mat ~= "Neon"
	m.Locked = true
	for _, d in m:GetChildren() do
		d:Destroy()
	end
	m.Parent = cabin
end

-- 3. 충돌: 투명 파트로 바닥·벽(문 구멍 비움)·가구를 세운다. 좌표는 산장 기준(정면 -Z, 문 가운데 x=0)
-- FBX를 들이면 Blender의 x가 뒤집힌다: Blender x = -Roblox x (굴뚝·벽난로가 +x 쪽)
local collision = Instance.new("Folder")
collision.Name = "Collision"
collision.Parent = cabin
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
	p.CastShadow = false
	p.Locked = true
	p.Parent = collision
end
local HX, HY, WALL_TOP = 8, 9, 10.5
block("Floor", Vector3.new(0, -0.5, 0), Vector3.new(15, 2, 17))
for _, sx in { -1, 1 } do
	block("SideWall", Vector3.new(sx * HX, WALL_TOP / 2, 0), Vector3.new(1.4, WALL_TOP, 2 * HY + 2.4))
	block("FrontWall", Vector3.new(sx * 5.7, WALL_TOP / 2, -HY), Vector3.new(6.6, WALL_TOP, 1.4))
end
block("BackWall", Vector3.new(0, WALL_TOP / 2, HY), Vector3.new(2 * HX + 2.4, WALL_TOP, 1.4))
block("AboveDoor", Vector3.new(0, (6.6 + WALL_TOP) / 2, -HY), Vector3.new(4.8, WALL_TOP - 6.6, 1.4))
block("Fireplace", Vector3.new(3.6, 2.6, 6.95), Vector3.new(5.4, 5.2, 2.9))
block("Table", Vector3.new(-2.6, 1.9, 1.0), Vector3.new(4.4, 2.9, 2.8))
for _, sy in { -1, 1 } do
	block("Bench", Vector3.new(-2.6, 1.3, 1.0 + sy * 2.5), Vector3.new(4.0, 1.6, 1.0))
end
block("Firewood", Vector3.new(-5.45, 1.4, 6.75), Vector3.new(2.2, 2.0, 2.8))

-- 4. 불빛: 매단 등, 벽난로, 문 위 (Weather.luau가 밤에 IceFishingZone 불빛을 밝힌다)
local function light(name: string, at: any, color: any, range: number, brightness: number)
	local a = Instance.new("Part")
	a.Name = name
	a.Anchored = true
	a.Size = Vector3.new(0.2, 0.2, 0.2)
	a.CFrame = pivot * CFrame.new(at)
	a.Transparency = 1
	a.CanCollide = false
	a.CanTouch = false
	a.CanQuery = false
	a.CastShadow = false
	a.Locked = true
	a.Parent = cabin
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = a
end
light("CeilingLamp", Vector3.new(0, 9.6, 0), Color3.fromRGB(255, 204, 128), 18, 1.4)
light("FireLight", Vector3.new(3.6, 1.6, 5.6), Color3.fromRGB(255, 140, 60), 14, 1.6)
light("DoorLight", Vector3.new(0, 7.5, -HY - 2.5), Color3.fromRGB(255, 204, 128), 14, 1.2)
cabin.Parent = zone

-- 5. 산장 쪽 울타리 뚫기: 가장 가까운 기둥과 그 위 눈·등불, 그 기둥에 닿는 가로대를 뺀다
local removed = 0
if fence then
	local gone = {}
	for _, p in fence:GetChildren() do
		if p.Name == "Post" and angleDiff(flatAngle(p.CFrame.Position), CABIN_ANGLE) < GAP_HALF_ANGLE then
			table.insert(gone, p.CFrame.Position)
		end
	end
	local function nearGone(q: any): boolean
		for _, g in gone do
			if Vector3.new(q.X - g.X, 0, q.Z - g.Z).Magnitude < 0.8 then
				return true
			end
		end
		return false
	end
	for _, p in fence:GetChildren() do
		if p:IsA("BasePart") then
			local q = p.CFrame.Position
			local hit = false
			if p.Name == "Rail" then
				local half = p.CFrame.LookVector * (p.Size.Z / 2)
				hit = nearGone(q + half) or nearGone(q - half)
			else
				hit = nearGone(q)
			end
			if hit then
				p:Destroy()
				removed += 1
			end
		end
	end
end
print(string.format("[울타리] 파트 %d개를 빼서 산장 쪽 입구를 냈습니다", removed))

-- 6. 울타리 입구 기둥 두 개(눈·등불), 입구에서 산장 문 앞 매트까지 길 (간판은 문을 가려서 두지 않는다)
local WOOD_DARK = Color3.fromRGB(88, 54, 34)
local SNOW = Color3.fromRGB(242, 247, 255)
local WARM = Color3.fromRGB(255, 204, 128)
local function part(parent: any, name: string, size: any, cf: any, color: any, material: any): any
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local gate = Instance.new("Model")
gate.Name = "CabinGate"
-- 입구 기둥은 뚫린 자리 양옆에 남은 울타리 기둥 자리에 세운다
local edges = {}
if fence then
	for _, sgn in { -1, 1 } do
		local best, bestDiff = nil, math.huge
		for _, p in fence:GetChildren() do
			if p.Name == "Post" then
				local a = flatAngle(p.CFrame.Position)
				local diff = (a - CABIN_ANGLE + 180) % 360 - 180
				if diff * sgn > 0 and math.abs(diff) < bestDiff then
					best, bestDiff = p.CFrame.Position, math.abs(diff)
				end
			end
		end
		if best then
			table.insert(edges, Vector3.new(best.X, ground, best.Z))
		end
	end
end
if #edges < 2 then
	edges = {}
	for _, sgn in { -1, 1 } do
		local d = dirAt(CABIN_ANGLE + sgn * 8)
		table.insert(edges, Vector3.new(cx + d.X * FENCE_RADIUS, ground, cz + d.Z * FENCE_RADIUS))
	end
end
local SIGN_H = 7.5
for _, p in edges do
	part(gate, "GatePost", Vector3.new(1.2, SIGN_H + 1, 1.2), CFrame.new(p + Vector3.new(0, (SIGN_H + 1) / 2 - 0.5, 0)), WOOD_DARK, Enum.Material.Wood)
	part(gate, "GatePostSnow", Vector3.new(1.5, 0.4, 1.5), CFrame.new(p + Vector3.new(0, SIGN_H + 0.7, 0)), SNOW, Enum.Material.Snow)
	local lamp = part(gate, "Lantern", Vector3.new(0.7, 0.9, 0.7), CFrame.new(p - hd * 0.95 + Vector3.new(0, SIGN_H - 3.2, 0)), WARM, Enum.Material.Neon)
	lamp.CanCollide = false
	local l = Instance.new("PointLight")
	l.Color = WARM
	l.Range = 12
	l.Brightness = 1.1
	l.Parent = lamp
end
gate.Parent = zone

local path = Instance.new("Model")
path.Name = "CabinPath"
local from, to = FENCE_RADIUS - 4, CABIN_DIST - 9 - 1.2 -- 호수 눈 테두리 ~ 문 앞 매트 밑
local pm = Vector3.new(cx + hd.X * (from + to) / 2, ground - 0.45, cz + hd.Z * (from + to) / 2)
local tile = part(path, "PathTile", Vector3.new(PATH_WIDTH, 1, to - from), CFrame.lookAt(pm, pm + hd), Color3.fromRGB(150, 108, 80), Enum.Material.Cobblestone)
tile.CanCollide = true
path.Parent = zone

-- 7. 가로등 사이 전구 줄(tools/studio/wall_lamps.lua)이 산장을 가로지르면 그 줄 하나를 뺀다
local inv = pivot:Inverse()
local function inFootprint(q: any): boolean
	local l = inv * q
	return math.abs(l.X) < 10.5 and math.abs(l.Z) < 12 and l.Y < 20
end
local lampsFolder = ws:FindFirstChild("MapDecor") and ws.MapDecor:FindFirstChild("WallLamps")
local cut = 0
if lampsFolder then
	for _, strings in lampsFolder:GetChildren() do
		if strings:IsA("Folder") and string.match(strings.Name, "Strings$") then
			-- 산장 안에 든 줄 조각에서 줄 방향을 읽는다
			local p0, u = nil, nil
			for _, d in strings:GetChildren() do
				if d:IsA("BasePart") and inFootprint(d.CFrame.Position) then
					p0 = p0 or d.CFrame.Position
					if d.Name == "Wire" and not u then
						local lv = d.CFrame.LookVector
						u = Vector3.new(lv.X, 0, lv.Z).Unit
					end
				end
			end
			if p0 and u then
				local n = Vector3.new(-u.Z, 0, u.X)
				for _, d in strings:GetChildren() do
					if d:IsA("BasePart") then
						local q = d.CFrame.Position
						local off = Vector3.new(q.X - p0.X, 0, q.Z - p0.Z)
						if math.abs(off:Dot(n)) < 0.5 and off.Magnitude < 45 then
							d:Destroy()
							cut += 1
						end
					end
				end
			end
		end
	end
end
print(string.format("[전구 줄] 산장을 가로지르는 줄 조각 %d개를 뺐습니다", cut))

local parts = 0
for _, d in cabin:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
print(string.format("[산장] 파트 %d개, 자리 (%.1f, %.1f, %.1f), 바닥 %.1f", parts, pos.X, pos.Y, pos.Z, ground))
fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
