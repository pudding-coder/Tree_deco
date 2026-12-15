-- 가로등을 트리 구경 둘레길(원) 안쪽 가장자리를 따라 고르게 세우고, 가로등마다 별 기둥(StarPole)까지 전구 줄을 잇는다
-- 쓰는 법: Explorer에서 가로등 모델 하나(LampPost)를 고르고 Command Bar에 붙여 넣어 실행한다
--          (아무것도 안 고르면 Workspace에서 LampPost라는 이름의 모델을 찾는다)
-- 다시 실행하면 예전 MapLamps 폴더를 지우고 새로 만든다. 고른 원본 가로등은 그대로 남으니 필요 없으면 지운다
local LAMP_COUNT = 12 -- 가로등 개수 (3의 배수면 세 갈래 길 사이에 똑같이 나뉜다)
local SIDE = "inner" -- "inner" 둘레길 안쪽(광장 쪽) · "outer" 바깥쪽(트리 쪽)
local EDGE_GAP = 2.5 -- 둘레길 가장자리에서 눈 쪽으로 떨어뜨리는 거리(스터드)
local LAMP_TURN = 0 -- 가로등을 더 돌리는 각도(도). 등이 길 반대쪽을 보면 180
local STRING_EVERY = 1 -- 몇 개마다 줄을 이을지 (1 = 모든 가로등, 2 = 하나 걸러)
local POLE_HEIGHT = 0.7 -- 별 기둥의 어느 높이에 줄을 묶을지 (0 = 바닥, 1 = 꼭대기)
local POLE_RADIUS = 1.2 -- 별 기둥 가운데에서 줄 끝까지 거리(스터드)
local SAG = 0.06 -- 줄 처짐 (줄 길이 대비. 0이면 팽팽)
local WIRE_THICK = 0.15 -- 전선 굵기
local BULB_SPACING = 3 -- 전구 간격(스터드)
local BULB_SIZE = 0.55 -- 전구 크기
local BULB_COLORS = { -- 전구 색을 이 순서로 돌려 쓴다. 따뜻한 한 가지 색만 쓰려면 { { 255, 227, 151 } }
	{ 255, 227, 151 }, -- 따뜻한 흰색 (GlowWarm)
	{ 233, 63, 57 }, -- 빨강
	{ 121, 231, 191 }, -- 초록
	{ 255, 217, 73 }, -- 금색
	{ 90, 161, 240 }, -- 파랑
}
local WIRE_COLOR = Color3.fromRGB(39, 43, 55) -- 전선 (Iron)
-- 둘레길 모양 (paths_mesh_floor.lua와 같은 값이어야 길 가장자리에 맞는다)
local RING_WIDTH = 14
local RING_GAP = 8

----------------------------------------------------------------
local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다")
local pole = workspace:FindFirstChild("StarPole", true)
assert(pole, "StarPole(별 기둥)이 없습니다")

-- 가로등 원본
local template = game:GetService("Selection"):Get()[1]
if not (template and template:IsA("Model")) then
	template = nil
	for _, d in workspace:GetDescendants() do
		if d:IsA("Model") and d.Name == "LampPost" and not d:FindFirstAncestor("MapLamps") then
			template = d
			break
		end
	end
end
assert(template, "가로등 모델을 Explorer에서 하나 골라 주세요 (LampPost)")

-- 가운데, 트리 자리 원 반지름, 포토존 방향 (길 깔기 스크립트와 같은 계산)
local poleBox, poleSize
if pole:IsA("Model") then
	poleBox, poleSize = pole:GetBoundingBox()
else
	poleBox, poleSize = pole.CFrame, pole.Size
end
local center = Vector3.new(poleBox.Position.X, 0, poleBox.Position.Z)
local list = {}
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(list, p)
	end
end
assert(#list > 0, "PlotSpots 안에 판이 없습니다")
local angles, total, pad = {}, 0, 0
for _, p in list do
	local d = Vector3.new(p.Position.X, 0, p.Position.Z) - center
	total += d.Magnitude
	pad = math.max(pad, math.min(p.Size.X, p.Size.Z))
	table.insert(angles, math.atan2(d.X, -d.Z))
end
local treeRadius = total / #list
table.sort(angles)
local photo, widest = 0, -1
for i, a in angles do
	local nextA = angles[i % #angles + 1] + (if i == #angles then math.pi * 2 else 0)
	if nextA - a > widest then
		widest = nextA - a
		photo = (a + nextA) / 2
	end
end
local ringRadius = treeRadius - pad / 2 - RING_GAP - RING_WIDTH / 2
local lampRadius = if SIDE == "outer"
	then ringRadius + RING_WIDTH / 2 + EDGE_GAP
	else ringRadius - RING_WIDTH / 2 - EDGE_GAP

local function dirOf(a)
	return Vector3.new(math.sin(a), 0, -math.cos(a))
end

-- 바닥: 지형 + 길 타일 + 바닥 폴더
local floors = { workspace.Terrain }
for _, name in { "Baseplate", "MapFloor", "MapGround", "MapPaths" } do
	local f = workspace:FindFirstChild(name)
	if f then
		table.insert(floors, f)
	end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = floors
local function groundY(pos: Vector3): number?
	local hit = workspace:Raycast(Vector3.new(pos.X, poleBox.Position.Y + 300, pos.Z), Vector3.new(0, -2000, 0), params)
	return hit and hit.Position.Y
end

local old = workspace:FindFirstChild("MapLamps")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "MapLamps"
folder.Parent = workspace
local stringsFolder = Instance.new("Folder")
stringsFolder.Name = "Strings"
stringsFolder.Parent = folder

-- 줄을 묶을 가로등 위치: 등(GlowWarm) 꼭대기, 없으면 모델 꼭대기
local function lampTop(lamp: Model): Vector3
	for _, d in lamp:GetDescendants() do
		if d:IsA("BasePart") and string.find(d.Name, "GlowWarm") then
			return d.Position + Vector3.new(0, d.Size.Y / 2, 0)
		end
	end
	local box, size = lamp:GetBoundingBox()
	return box.Position + Vector3.new(0, size.Y / 2 - 0.3, 0)
end

local function newPart(name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true -- 꾸밀 때 집히지 않게
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	return p
end

-- a에서 b까지 아래로 처진 전구 줄
local bulbIndex = 0
local function makeString(a: Vector3, b: Vector3, parent: Instance)
	local length = (b - a).Magnitude
	local segments = math.max(8, math.ceil(length / 2))
	local function at(t)
		return a:Lerp(b, t) - Vector3.new(0, length * SAG * 4 * t * (1 - t), 0)
	end
	local prev = at(0)
	for i = 1, segments do
		local p = at(i / segments)
		local seg = (p - prev).Magnitude
		local wire = newPart(
			"Wire",
			Vector3.new(WIRE_THICK, WIRE_THICK, seg + WIRE_THICK),
			CFrame.lookAt((prev + p) / 2, p),
			WIRE_COLOR,
			Enum.Material.SmoothPlastic
		)
		wire.Parent = parent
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

-- 가로등 세우기: 세 갈래 길 사이에 고르게 (첫 가로등은 포토존 갈래에서 반 칸 옆)
local placed, missed = 0, 0
local poleY = poleBox.Position.Y - poleSize.Y / 2 + poleSize.Y * POLE_HEIGHT
for i = 0, LAMP_COUNT - 1 do
	local a = photo + (i + 0.5) / LAMP_COUNT * math.pi * 2
	local dir = dirOf(a)
	local pos = center + dir * lampRadius
	local y = groundY(pos)
	if not y then
		missed += 1
		continue
	end
	local lamp = template:Clone()
	lamp.Name = "LampPost" .. (i + 1)
	-- 먼저 세우고 방향을 정한 다음, 밑바닥을 바닥 높이에 맞춘다
	local face = CFrame.lookAt(pos, center) * CFrame.Angles(0, math.rad(LAMP_TURN), 0)
	lamp:PivotTo(face.Rotation + pos)
	local box, size = lamp:GetBoundingBox()
	lamp:PivotTo(lamp:GetPivot() + Vector3.new(0, y - (box.Position.Y - size.Y / 2), 0))
	for _, d in lamp:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	lamp.Parent = folder
	placed += 1

	if i % STRING_EVERY == 0 then
		local poleEnd = Vector3.new(center.X, poleY, center.Z) + dir * POLE_RADIUS
		local rope = Instance.new("Model")
		rope.Name = "String" .. (i + 1)
		rope.Parent = stringsFolder
		makeString(lampTop(lamp), poleEnd, rope)
	end
end

print(string.format(
	"가로등 %d개를 세웠습니다 (바닥 못 찾음 %d). 둘레길 반지름 %.0f, 가로등 반지름 %.0f, 전구 %d개 (MapLamps)",
	placed, missed, ringRadius, lampRadius, bulbIndex
))
print("원본 가로등은 그대로 있습니다: " .. template:GetFullName() .. " (필요 없으면 지워 주세요)")
