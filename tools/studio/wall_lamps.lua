-- 투명벽 안쪽 둘레에 가로등 + 꼬마전구 줄 + 가운데 별 기둥 빛내기 (Command Bar에 붙여 넣고 실행)
--
-- 하는 일
--   1) Workspace.MapLamps.LampPost1(맵에 있는 가로등)을 복사해 투명벽(MapWalls) 안쪽을 따라 고르게 세운다.
--      큰 원과 빙어 체험존 원 둘 다. 두 원이 만나는 목(입구 길)은 비워 둔다.
--      길(MapPaths), 트리 자리(PlotSpotPads), 빙어 체험존 물건, 가운데 꾸밈, 기존 가로등과 겹치면 옆으로 조금 비켜 세운다.
--   2) 이웃한 가로등끼리 꼬마전구 줄(전선 + 흰 전구)로 잇는다.
--   3) 가운데 별 기둥(StarPole)의 별(_GlowGold)과 금색 띠(_Gold)를 Neon으로 빛나게 하고 불빛(PointLight)을 단다.
--      나머지 부분은 색 그림(텍스처)이 있으므로 건드리지 않는다.
--
-- 결과는 Workspace.MapDecor.WallLamps 한 폴더에 모인다. 다시 실행하면 그 폴더를 지우고 새로 만든다.
-- MapDecor 안에 있어서 밤에는 Weather가 가로등 불빛을 더 밝게 한다. 스크립트는 하나도 넣지 않는다.

-- ===== 설정 =====
local SPACING = 40 -- 가로등 사이 거리(스터드)
local INSET = 8 -- 투명벽 중심선에서 안쪽으로 얼마나 들어와 세울지
local NECK_CLEAR = 14 -- 두 원이 만나는 목 둘레를 이만큼 더 비운다
local CLEARANCE = 4 -- 길·트리 자리 같은 물건과 띄울 거리
local NUDGE_MAX = 14 -- 겹치면 둘레를 따라 이만큼까지 비켜 본다
local STRING_DROP = 2.5 -- 가로등 꼭대기에서 줄을 거는 높이까지 내려오는 거리

local WIRE_THICK = 0.15
local WIRE_COLOR = Color3.fromRGB(39, 43, 55)
local BULB_SIZE = 0.6
local BULB_SPACING = 3
local SAG = 0.06
local BULB_COLORS = { -- 색 없는 흰 전구 (여러 색으로 바꾸려면 { 255, 227, 151 }, { 233, 63, 57 } 처럼 늘린다)
	{ 255, 255, 255 },
}

-- 별 기둥
local STAR_COLOR = Color3.fromRGB(255, 217, 73)
local STAR_LIGHT_RANGE = 45
local STAR_LIGHT_BRIGHTNESS = 4
local POLE_LIGHT_RANGE = 28
local POLE_LIGHT_BRIGHTNESS = 1.5
-- ================

local walls = workspace:FindFirstChild("MapWalls")
assert(walls, "Workspace.MapWalls가 없습니다")
local mainC = walls:GetAttribute("MainCenter")
local mainR = walls:GetAttribute("MainRadius")
local iceC = walls:GetAttribute("IceFishingCenter")
local iceR = walls:GetAttribute("IceFishingRadius")
assert(mainC and mainR, "MapWalls에 MainCenter/MainRadius 속성이 없습니다")

local lampsFolder = workspace:FindFirstChild("MapLamps")
local template = lampsFolder and lampsFolder:FindFirstChild("LampPost1")
assert(template, "Workspace.MapLamps.LampPost1(가로등)이 없습니다")

local decor = workspace:FindFirstChild("MapDecor")
if not decor then
	decor = Instance.new("Folder")
	decor.Name = "MapDecor"
	decor.Parent = workspace
end
local old = decor:FindFirstChild("WallLamps")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "WallLamps"

-- 바닥 높이: Studio에서는 아래로 광선을 쏜다. 검수 도구에서는 GROUND_AT(바닥 높이 표)을 쓴다.
local rayParams
if RaycastParams then
	rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	local list = {}
	local base = workspace:FindFirstChild("Baseplate")
	if base then
		table.insert(list, base)
	end
	if workspace.Terrain then
		table.insert(list, workspace.Terrain)
	end
	rayParams.FilterDescendantsInstances = list
end
local function groundAt(x, z)
	if rayParams then
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -600, 0), rayParams)
		return hit and hit.Position.Y or 0
	end
	if GROUND_AT then
		return GROUND_AT(x, z)
	end
	return 1.5
end

-- 피해야 할 물건(바닥 평면 위 회전된 사각형)
local obstacles = {}
local function addObstacles(root)
	if not root then
		return
	end
	local list = root:IsA("BasePart") and { root } or root:GetDescendants()
	for _, d in list do
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(obstacles, { cf = d.CFrame, hx = d.Size.X / 2, hz = d.Size.Z / 2, hy = d.Size.Y / 2 })
		end
	end
end
addObstacles(workspace:FindFirstChild("MapPaths"))
addObstacles(workspace:FindFirstChild("PlotSpotPads"))
addObstacles(workspace:FindFirstChild("PlotSpots"))
addObstacles(workspace:FindFirstChild("IceFishingZone"))
addObstacles(workspace:FindFirstChild("SpawnLocation"))
addObstacles(decor:FindFirstChild("map deco"))
for _, c in lampsFolder:GetChildren() do
	if c:IsA("Model") then
		addObstacles(c)
	end
end

local function blocked(x, z)
	for _, o in obstacles do
		-- 회전된 상자를 바닥에 눌러 본 크기로 넉넉히 잰다
		local l = o.cf:PointToObjectSpace(Vector3.new(x, o.cf.Position.Y, z))
		if math.abs(l.X) <= o.hx + CLEARANCE and math.abs(l.Z) <= o.hz + CLEARANCE and math.abs(l.Y) <= o.hy + CLEARANCE then
			return true
		end
	end
	return false
end

-- 가로등 모양: 밑바닥 가운데와 높이
local parts = {}
for _, d in template:GetDescendants() do
	if d:IsA("BasePart") then
		table.insert(parts, d)
	end
end
local minY, maxY, lowest = math.huge, -math.huge, nil
for _, p in parts do
	local cy = p.CFrame.Position.Y
	if cy - p.Size.Y / 2 < minY then
		minY = cy - p.Size.Y / 2
		lowest = p
	end
	maxY = math.max(maxY, cy + p.Size.Y / 2)
end
local lampHeight = maxY - minY
local basePos = Vector3.new(lowest.CFrame.Position.X, minY, lowest.CFrame.Position.Z)
-- 원래 가로등이 바라보던 쪽(큰 원 가운데)을 기준으로 삼는다
local baseFrame = CFrame.lookAt(basePos, Vector3.new(mainC.X, minY, mainC.Z))
local baseInv = baseFrame:Inverse()

local function placeLamp(name, pos, faceTo)
	local y = groundAt(pos.X, pos.Z)
	local at = Vector3.new(pos.X, y, pos.Z)
	local frame = CFrame.lookAt(at, Vector3.new(faceTo.X, y, faceTo.Z))
	local lamp = template:Clone()
	lamp.Name = name
	local rel = frame * baseInv
	for _, d in lamp:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = rel * d.CFrame
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	if lamp:IsA("Model") then
		pcall(function()
			lamp.WorldPivot = rel * lamp.WorldPivot
		end)
	end
	lamp.Parent = folder
	return at + Vector3.new(0, lampHeight - STRING_DROP, 0)
end

local function newPart(name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local bulbIndex = 0
local function makeString(a, b, parent)
	local length = (b - a).Magnitude
	local segments = math.max(6, math.ceil(length / 4))
	local function at(t)
		return a + (b - a) * t - Vector3.new(0, length * SAG * 4 * t * (1 - t), 0)
	end
	local prev = at(0)
	for i = 1, segments do
		local p = at(i / segments)
		local seg = (p - prev).Magnitude
		newPart(
			"Wire",
			Vector3.new(WIRE_THICK, WIRE_THICK, seg + WIRE_THICK),
			CFrame.lookAt((prev + p) / 2, p),
			WIRE_COLOR,
			Enum.Material.SmoothPlastic
		).Parent = parent
		prev = p
	end
	local count = math.floor(length / BULB_SPACING)
	for i = 1, count - 1 do
		bulbIndex += 1
		local rgb = BULB_COLORS[(bulbIndex - 1) % #BULB_COLORS + 1]
		local bulb = newPart(
			"Bulb",
			Vector3.new(BULB_SIZE, BULB_SIZE, BULB_SIZE),
			CFrame.new(at(i / count) - Vector3.new(0, BULB_SIZE * 0.6, 0)),
			Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
			Enum.Material.Neon
		)
		bulb.Shape = Enum.PartType.Ball
		bulb.Parent = parent
	end
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- 빙어 체험 존 통나무 산장(LogCabin)을 가로지르는 줄은 걸지 않는다 (지붕을 뚫고 지나가므로)
local cabinFloor = workspace:FindFirstChild("IceFishingZone") and workspace.IceFishingZone:FindFirstChild("LogCabin")
cabinFloor = cabinFloor and cabinFloor:FindFirstChild("Collision") and cabinFloor.Collision:FindFirstChild("Floor")
local function crossesCabin(a, b)
	if not cabinFloor then
		return false
	end
	for i = 0, 20 do
		local l = cabinFloor.CFrame:PointToObjectSpace(a + (b - a) * (i / 20))
		if math.abs(l.X) < 10.5 and math.abs(l.Z) < 12 then
			return true
		end
	end
	return false
end

-- 한 원의 둘레를 따라 가로등을 세운다. 다른 원 안쪽(목)은 건너뛰고, 끊긴 곳에서는 줄을 잇지 않는다.
local placed, skipped, strings = 0, 0, 0
local function ring(label, center, radius, other, otherR)
	local r = radius - INSET
	local count = math.max(3, math.floor(2 * math.pi * r / SPACING + 0.5))
	local step = 2 * math.pi / count
	local nudges = { 0 }
	for d = 2, NUDGE_MAX, 2 do
		table.insert(nudges, d)
		table.insert(nudges, -d)
	end
	local tops = {} -- [i] = 줄 걸 위치 (없으면 nil)
	for i = 0, count - 1 do
		local found
		for _, n in nudges do
			local a = i * step + n / r
			local pos = Vector3.new(center.X + math.cos(a) * r, 0, center.Z + math.sin(a) * r)
			local inOther = other and (flat(pos) - flat(other)).Magnitude < otherR + NECK_CLEAR
			if not inOther and not blocked(pos.X, pos.Z) then
				found = pos
				break
			end
		end
		if found then
			placed += 1
			tops[i] = placeLamp(label .. (i + 1), found, center)
		else
			skipped += 1
		end
	end
	local strFolder = Instance.new("Folder")
	strFolder.Name = label .. "Strings"
	strFolder.Parent = folder
	for i = 0, count - 1 do
		local a, b = tops[i], tops[(i + 1) % count]
		-- 둘 다 있고 너무 멀지 않을 때만 (목을 가로지르지 않게)
		if a and b and (b - a).Magnitude < SPACING * 1.8 and not crossesCabin(a, b) then
			makeString(a, b, strFolder)
			strings += 1
		end
	end
end

ring("MainLamp", mainC, mainR, iceC, iceR)
if iceC and iceR then
	ring("IceLamp", iceC, iceR, mainC, mainR)
end
folder.Parent = decor

-- 가운데 별 기둥 빛내기
local pole = workspace:FindFirstChild("StarPole", true)
local poleDone = false
if pole then
	for _, d in pole:GetDescendants() do
		if d:IsA("Light") and d.Name == "StarGlow" then
			d:Destroy()
		end
	end
	local star, wood
	for _, p in pole:GetDescendants() do
		if p:IsA("BasePart") then
			local suffix = p.Name:match("_(%w+)$")
			if suffix == "GlowGold" then
				p.Color = STAR_COLOR
				p.Material = Enum.Material.Neon
				star = p
			elseif suffix == "Gold" then
				p.Color = STAR_COLOR
				p.Material = Enum.Material.Neon
			elseif suffix == "Wood" then
				wood = p
			end
		end
	end
	if star then
		local light = Instance.new("PointLight")
		light.Name = "StarGlow"
		light.Color = STAR_COLOR
		light.Range = STAR_LIGHT_RANGE
		light.Brightness = STAR_LIGHT_BRIGHTNESS
		light.Shadows = false
		light.Parent = star
		poleDone = true
	end
	if wood then
		local light = Instance.new("PointLight")
		light.Name = "StarGlow"
		light.Color = Color3.fromRGB(255, 200, 120)
		light.Range = POLE_LIGHT_RANGE
		light.Brightness = POLE_LIGHT_BRIGHTNESS
		light.Shadows = false
		light.Parent = wood
	end
end

print(
	string.format(
		"[WallLamps] 가로등 %d개, 꼬마전구 줄 %d개 (자리가 없어 건너뜀 %d), 별 기둥 %s",
		placed,
		strings,
		skipped,
		poleDone and "빛냄" or "못 찾음"
	)
)
