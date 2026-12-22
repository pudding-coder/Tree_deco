-- 트리 꾸미기·전시 (GAME_RULES.md '트리 꾸미기', '전시·수익')
-- 서버는 빈 광장에서 시작한다. 플레이어가 들어오면 플롯(트리)이 생기고, 나가면 PLOT_KEEP_SECONDS 뒤에 사라진다.
-- 플롯에는 트리가 서 있고, 정해진 자리에 장식을 건다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local GachaService = require(script.Parent.GachaService)
local Income = require(script.Parent.Income)
local TraitEffects = require(script.Parent.TraitEffects)
local TreeFx = require(script.Parent.TreeFx)

local TreeService = {}
-- 남의 트리에서 투표 버튼을 눌렀을 때 부르는 함수 (VoteService가 채운다)
TreeService.OnVotePrompt = nil :: ((voter: Player, owner: Player) -> ())?

local AREA_CAPACITY = PlayerData.AREA_CAPACITY

----------------------------------------------------------------
-- 모양 (스터드 단위)
----------------------------------------------------------------

-- 플롯 자리: 광장을 둘러싼 원 여러 겹. 안쪽 원부터 채운다
local PLOT_RINGS = {
	{ radius = 70, count = 8 },
	{ radius = 120, count = 12 },
	{ radius = 170, count = 16 },
}
local PLOT_SIZE = 36
-- 트리 크기 배수: 아래 밑동·층 크기에 곱한다. 0.85면 트리 높이(토퍼 제외)가 16 -> 13.6스터드 (땅속에 TREE_SINK만큼 박힌다)
-- 사람 눈높이에서 장식이 잘 보이게 낮췄다. 장식 크기(MODEL_SIZE)는 그대로다
local TREE_SCALE = 0.85
local TRUNK_HEIGHT = 2.7 * TREE_SCALE
local TREE_SINK = 1.2 -- TreeTemplate 트리를 땅속으로 박는 깊이(스터드). 밑동 기둥이 덜 보이게 한다. 장식 자리도 같이 내려간다
-- 트리 몸통(원기둥 트리): 아래층부터 { 반지름, 높이 }. 트리 높이(토퍼 제외) = (2.7 + 층 높이 합) × TREE_SCALE
-- TreeTemplate도 이 높이에 맞춰 크기가 조절된다
local LAYERS = {
	{ radius = 6, height = 3.3 },
	{ radius = 5, height = 3 },
	{ radius = 4, height = 2.7 },
	{ radius = 3, height = 2.3 },
	{ radius = 2, height = 2 },
}
for _, layer in LAYERS do
	layer.radius *= TREE_SCALE
	layer.height *= TREE_SCALE
end
-- TreeTemplate에서 층마다 밖으로 보이는 경사면 높이 { 아래, 위 } (트리 높이 대비 비율, 아래층부터)
-- assets/models/ChristmasTree.fbx를 재서 정했다. 층이 서로 겹쳐서 아래층일수록 보이는 부분이 좁다
-- 트리 모델을 바꾸면 다시 재야 한다
local TEMPLATE_TIER_BANDS = {
	{ 0.16, 0.24 },
	{ 0.27, 0.38 },
	{ 0.42, 0.52 },
	{ 0.54, 0.66 },
	{ 0.70, 0.86 },
}
-- 오너먼트 자리: 어느 띠를 따라 걸지(띠 번호)와 각도(0 = 광장 쪽 정면, 도 단위)
-- 띠가 비스듬하므로 같은 띠의 오너먼트는 사선으로 이어진다. 띠를 안 걸어도 그 자리를 따른다
-- 1번 자리부터 채워지므로 아래 띠 → 가운데 띠 → 위 띠 순서로, 같은 띠에서는 앞쪽부터 둔다
-- (띠 2번이 아래, 1번이 가운데, 3번이 위: GARLAND_TIERS)
-- 정확히 옆(±90도)은 트리 가장자리에 떠 보여서 피한다
local ORNAMENT_SPOTS = {
	-- 아래 띠: 앞 둘, 뒤 둘
	{ garland = 2, angle = -45 },
	{ garland = 2, angle = 45 },
	{ garland = 2, angle = 135 },
	{ garland = 2, angle = -135 },
	-- 가운데 띠: 정면, 뒤 양쪽
	{ garland = 1, angle = 0 },
	{ garland = 1, angle = -120 },
	{ garland = 1, angle = 120 },
	-- 위 띠: 앞 둘, 뒤
	{ garland = 3, angle = -50 },
	{ garland = 3, angle = 50 },
	{ garland = 3, angle = 180 },
}
local ORNAMENT_DROP = 0.4 -- 오너먼트가 띠 전선보다 이만큼 아래에 매달린다
-- 띠가 걸리는 층 (띠 1번부터). 1층은 보이는 부분이 좁아서 쓰지 않는다
-- 가운데 띠(1번)는 3층: 사람 눈높이 근처라 오너먼트가 잘 보인다. 위 띠(3번)는 4층, 4번 띠는 맨 위 5층
local GARLAND_TIERS = { 3, 2, 4, 5 }
local GARLAND_POINTS = 48 -- 줄을 이루는 점 수 (많을수록 줄이 매끄럽게 휜다)
local GARLAND_SWAGS = 8 -- 한 바퀴에 줄이 늘어지는 마디 수. 마디 끝(고정점) 사이가 아래로 처진다
local GARLAND_SAG = 0 -- 마디 가운데가 고정점보다 처지는 깊이(스터드). 0이면 처지지 않는다
local GARLAND_BULB_GAP = 0.9 -- 전구 사이 간격(스터드, 대략). 한 바퀴를 똑같이 나눠 이 간격에 가장 가깝게 단다. 둘레가 짧은 위쪽 띠는 전구가 적다
local GARLAND_BULB_SIZE = 0.3 -- 전구 지름(스터드)
local GARLAND_TILT = 0.35 -- 띠 기울기: 층에서 보이는 경사면 높이에 대한 비율. 한쪽은 높고 반대쪽은 낮게 비스듬히 두른다
local GARLAND_WIRE_COLOR = Color3.fromRGB(30, 45, 30)
-- 띠에 3D 모델이 있으면 전구 대신 그 모델을 줄에 단다 (예: CCTV 카메라 줄)
local GARLAND_BEAD_SIZE = 0.75 -- 띠에 다는 모델 하나의 가장 긴 변(스터드). 장식 줄의 size로 배수
local GARLAND_BEAD_GAP = 1.6 -- 모델 사이 간격(스터드, 대략). 한 바퀴를 똑같이 나눠 단다. 둘레가 짧은 위쪽 띠는 모델이 적다
local GARLAND_BEAD_SWAY = 10 -- 매달린 모델이 좌우로 흔들려 보이는 최대 각도(도). 모델마다 조금씩 다르다
local GARLAND_BEAD_GAP_TO_TREE = 0.1 -- 띠에 단 모델 뒷면과 트리 겉면 사이 최소 간격(스터드). 묻히면 이만큼 떨어지게 바깥으로 민다
local GARLAND_BEAD_TWIST = 20 -- 매달린 모델이 옆으로 돌아간 최대 각도(도)
-- 장식 모델의 빛·네온 줄이기 (무료 모델은 너무 밝게 만들어진 것이 많다. 1이면 그대로)
-- 네온은 색이 어두울수록 덜 번진다
local MODEL_LIGHT_SCALE = 0.35 -- 토퍼·오너먼트 모델 안 빛(PointLight 등)의 밝기 배율
local MODEL_NEON_SCALE = 0.5 -- 토퍼·오너먼트 모델 네온 파츠 색 밝기 배율
-- 띠 모델은 같은 모델을 여러 개 다므로 빛이 겹쳐 더 눈부시다
local GARLAND_LIGHT_EVERY = 4 -- 모델 안 빛은 몇 개마다 하나만 남길지
local GARLAND_LIGHT_SCALE = 0.15 -- 남긴 빛의 밝기 배율
local GARLAND_NEON_SCALE = 0.4 -- 네온 파츠 색 밝기 배율
-- 토퍼 은은한 빛: 모든 토퍼 가운데에 빛을 하나 두어 트리 꼭대기 주변을 밝힌다
-- 빛이 모델 안쪽에서 나오므로 토퍼 겉면은 거의 비추지 않고 주변(트리 윗부분·바닥 쪽)만 밝아진다
-- 너무 세면 토퍼가 빛 덩어리로 보이므로 밝기는 낮게 둔다
local TOPPER_GLOW_COLOR = Color3.fromRGB(255, 225, 170) -- 따뜻한 흰빛
local TOPPER_GLOW_BRIGHTNESS = 1.2
local TOPPER_GLOW_RANGE = 12 -- 스터드

local TREE_GREEN = Color3.fromRGB(34, 110, 60)
local TRUNK_BROWN = Color3.fromRGB(110, 72, 40)

----------------------------------------------------------------
-- 플롯
----------------------------------------------------------------

local plotsFolder = nil
local plotPositions = {} -- [자리 번호] = 플롯 중심 CFrame (광장을 바라봄)
local plotPadDiameters = {} -- [자리 번호] = 맵 트리 자리 매트 지름 (PlotSpots 판 크기. 맵이 없으면 비어 있음)
local plots = {} -- [자리 번호] = { cframe, spawn, model, decorations, signLabel, owner, keptFor, keptName, keptUntil }
local plotOf = {} -- [Player] = 자리 번호

do
	for _, ring in PLOT_RINGS do
		for k = 1, ring.count do
			if #plotPositions >= Config.SERVER_MAX_PLAYERS then
				break
			end
			-- 겹마다 시작 각도를 조금 돌려서 안쪽 트리 뒤에 가리지 않게
			local angle = (k - 1) / ring.count * math.pi * 2 + ring.radius * 0.01
			local position = Vector3.new(math.cos(angle) * ring.radius, 0, math.sin(angle) * ring.radius)
			table.insert(plotPositions, CFrame.lookAt(position, Vector3.new(0, 0, 0)))
		end
	end
	-- 원이 모자라면 맨 바깥 원 밖으로 더 늘린다
	local extraRadius = PLOT_RINGS[#PLOT_RINGS].radius
	while #plotPositions < Config.SERVER_MAX_PLAYERS do
		extraRadius += 50
		local count = math.floor(2 * math.pi * extraRadius / 60)
		for k = 1, count do
			if #plotPositions >= Config.SERVER_MAX_PLAYERS then
				break
			end
			local angle = (k - 1) / count * math.pi * 2
			local position = Vector3.new(math.cos(angle) * extraRadius, 0, math.sin(angle) * extraRadius)
			table.insert(plotPositions, CFrame.lookAt(position, Vector3.new(0, 0, 0)))
		end
	end
end

-- ServerStorage.TreeTemplate(Studio에서 넣은 트리 모델)이 있으면 원기둥 대신 그 모델을 쓴다 (docs/MAP.md)
local treeTemplate: Model? = nil
local treeTemplatePivot = CFrame.identity -- 밑동 가운데가 (0, 0, 0)에 오게 하는 피벗
local ornamentPoints = {} -- [오너먼트 자리] = 플롯 기준 점 (트리 겉면)
local garlandPaths = {} -- [띠 자리] = { [k] = 플롯 기준 점 또는 nil } 트리 겉면을 비스듬히 한 바퀴 도는 전구 자리
local garlandCenters = {} -- [띠 자리] = 띠 가운데 높이
local topperY = nil -- 트리 꼭대기 끝 높이 (모델에서 잰 값)
-- TreeTemplate 안 Slots 폴더에 직접 놓은 자리 표시 (docs/MAP.md). 있으면 자동 위치보다 먼저 쓴다
local customSlots = { Topper = {}, Ornament = {}, Garland = {} } -- [영역][번호] = 플롯 기준 위치(Vector3)
local slotOrder = {} -- [영역] = { 자리 번호, ... } 아래 자리부터. 빈자리를 채우는 순서로도 쓴다 (publishSlotOrder)

local function layerBottom(layerIndex: number): number
	local y = TRUNK_HEIGHT
	for i = 1, layerIndex - 1 do
		y += LAYERS[i].height
	end
	return y
end

local function treeTop(): number
	return layerBottom(#LAYERS + 1)
end

-- 플롯 기준 좌표: 앞(-Z) = 광장 쪽
local function localPoint(angleDeg: number, radius: number, y: number): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * radius, y, -math.cos(a) * radius)
end

-- 자리별 위치 (플롯 기준)
local function slotOffset(area: string, index: number): CFrame
	local custom = customSlots[area] and customSlots[area][index]
	if custom then
		if area == "Ornament" then
			return CFrame.lookAt(custom, Vector3.new(0, custom.Y, 0)) -- 트리 쪽을 바라보게
		elseif area == "Garland" then
			return CFrame.new(0, custom.Y, 0) -- 띠는 표시 높이에서 트리를 한 바퀴 두른다
		end
		return CFrame.new(custom)
	end
	if area == "Topper" then
		-- 토퍼 밑면이 앉을 자리 (꼭대기 끝)
		return CFrame.new(0, topperY or treeTop(), 0)
	elseif area == "Ornament" then
		local spot = ORNAMENT_SPOTS[index]
		local pos = ornamentPoints[index] or localPoint(spot.angle, LAYERS[1].radius + 0.4, layerBottom(1) + 0.8)
		return CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)) -- 트리 쪽을 바라보게
	else -- Garland: 띠 가운데 높이의 트리 중심
		return CFrame.new(0, garlandCenters[index] or (layerBottom(index + 1) + 0.2), 0)
	end
end

-- 띠 줄이 그 각도(도)에서 고정점보다 처진 깊이: 마디 끝에서 0, 마디 가운데에서 GARLAND_SAG
local function garlandSag(angle: number): number
	local frac = (angle / 360 * GARLAND_SWAGS) % 1
	return GARLAND_SAG * math.sin(math.pi * frac)
end

-- 띠 자리마다 트리 겉면을 비스듬히 한 바퀴 도는 점을 만들고, 오너먼트를 띠와 나란히 놓는다
-- bands: 층마다 밖으로 보이는 경사면 높이 { 아래, 위 } (스터드, 아래층부터)
-- surfaceRadius(각도, 높이): 그 높이에서 트리 겉면까지 거리 (없으면 nil)
local function buildSlotPositions(bands: { { number } }, surfaceRadius: (number, number) -> number?)
	local count = AREA_CAPACITY.Garland
	local garlandTilts = {} -- [띠 자리] = 기울기 (스터드)
	for i = 1, count do
		-- 보이는 경사면 가운데를 비스듬히 두른다
		local tier = math.clamp(GARLAND_TIERS[i] or i, 1, #bands)
		local bottom, top = bands[tier][1], bands[tier][2]
		local gap = top - bottom
		local center = (bottom + top) / 2
		local custom = customSlots.Garland[i]
		if custom then
			center = custom.Y
		end
		local tilt = gap * GARLAND_TILT
		garlandTilts[i] = tilt

		local points = {}
		for k = 1, GARLAND_POINTS do
			local angle = (k - 1) / GARLAND_POINTS * 360
			local y = center + tilt * math.sin(math.rad(angle)) - garlandSag(angle)
			local r = surfaceRadius(angle, y)
			if r then
				points[k] = localPoint(angle, r + 0.35, y)
			end
		end
		garlandPaths[i] = points
		garlandCenters[i] = center
	end

	-- 오너먼트: 띠를 따라 그 각도의 띠 높이에 매단다 (그래서 사선으로 이어진다)
	for i, spot in ORNAMENT_SPOTS do
		local g = math.clamp(spot.garland, 1, count)
		local y = garlandCenters[g] + garlandTilts[g] * math.sin(math.rad(spot.angle)) - garlandSag(spot.angle) - ORNAMENT_DROP
		local r = surfaceRadius(spot.angle, y)
		if r then
			ornamentPoints[i] = localPoint(spot.angle, r + 0.6, y)
		end
	end
end

-- 원기둥 트리의 겉면 거리
local function cylinderSurfaceRadius(_angle: number, y: number): number?
	for i, layer in LAYERS do
		if y >= layerBottom(i) and y < layerBottom(i) + layer.height then
			return layer.radius
		end
	end
	return nil
end

-- 트리 모델을 원기둥 트리와 같은 높이로 맞추고, 장식이 겉면에 붙도록 거리를 잰다
local function loadTreeTemplate()
	-- 편집하기 편하게 Workspace에 둬도 된다. 게임이 시작되면 Workspace의 원본은 치운다
	local source = game:GetService("ServerStorage"):FindFirstChild("TreeTemplate") or workspace:FindFirstChild("TreeTemplate")
	if not source then
		warn("[Tree] ServerStorage에 TreeTemplate이 없어 원기둥 트리를 씁니다.")
		return
	end
	if not source:IsA("Model") then
		warn("[Tree] TreeTemplate은 Model이어야 합니다. 지금은 " .. source.ClassName .. "입니다. 원기둥 트리를 씁니다.")
		return
	end
	local model = source:Clone()
	if source.Parent == workspace then
		source.Parent = nil
	end

	-- 자리 표시(Slots 폴더)는 크기 재기 전에 빼 두고, 모델 피벗 기준 위치만 기억한다
	local markers = {} -- { area, index, name, point }
	local slotsFolder = model:FindFirstChild("Slots")
	if slotsFolder then
		local pivot = model:GetPivot()
		for _, marker in slotsFolder:GetChildren() do
			if not marker:IsA("BasePart") then
				continue
			end
			local area, number = string.match(marker.Name, "^(%a+)(%d*)$")
			local index = tonumber(number) or 1
			local capacity = area and AREA_CAPACITY[area]
			if not capacity or index < 1 or index > capacity then
				warn(string.format(
					"[Tree] TreeTemplate.Slots의 '%s'는 쓸 수 없는 이름입니다. Topper, Ornament1~%d, Garland1~%d 중 하나로 지어 주세요.",
					marker.Name,
					AREA_CAPACITY.Ornament,
					AREA_CAPACITY.Garland
				))
				continue
			end
			table.insert(markers, { area = area, index = index, point = pivot:PointToObjectSpace(marker.Position) })
		end
		slotsFolder:Destroy()
	end

	local parts = {}
	local roughMeshes = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			table.insert(parts, descendant)
			if descendant:IsA("MeshPart") and descendant.CollisionFidelity ~= Enum.CollisionFidelity.PreciseConvexDecomposition then
				roughMeshes += 1
			end
		end
	end
	if roughMeshes > 0 then
		-- 장식을 붙일 때 광선으로 겉면을 재는데, 광선은 보이는 모양이 아니라 충돌 모양에 맞는다
		-- 충돌 모양이 덩어리(Default·Hull·Box)면 층 사이 오목한 곳을 못 재서 장식·띠가 떠 보인다
		warn(string.format(
			"[Tree] TreeTemplate의 MeshPart %d개가 CollisionFidelity = PreciseConvexDecomposition이 아닙니다. 장식이 트리에서 떠 보입니다. docs/MAP.md를 보고 바꿔 주세요.",
			roughMeshes
		))
	end
	if #parts == 0 then
		warn("[Tree] ServerStorage.TreeTemplate 안에 파츠가 없습니다. 원기둥 트리를 씁니다.")
		return
	end

	local _, size = model:GetBoundingBox()
	local scale = treeTop() / size.Y
	model:ScaleTo(model:GetScale() * scale) -- 피벗을 중심으로 커지거나 작아진다

	-- 밑동 가운데를 원점에 맞춘다
	model:PivotTo(CFrame.identity)
	local box, boxSize = model:GetBoundingBox()
	treeTemplatePivot = CFrame.new(-box.X, boxSize.Y / 2 - box.Y - TREE_SINK, -box.Z)
	model:PivotTo(treeTemplatePivot)

	for _, marker in markers do
		customSlots[marker.area][marker.index] = treeTemplatePivot:PointToWorldSpace(marker.point * scale)
	end
	if #markers > 0 then
		print(string.format("[Tree] TreeTemplate.Slots에서 장식 자리 %d곳을 읽었습니다", #markers))
	end

	-- 원점에 잠깐 놓고 이 모델만 맞히는 광선으로 겉면 거리를 잰다 (같은 프레임에 치워서 보이지 않는다)
	model.Parent = workspace
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { model }
	local function surfaceRadius(angleDeg: number, y: number): number?
		local origin = localPoint(angleDeg, 100, y)
		local target = Vector3.new(0, y, 0)
		local hit = workspace:Raycast(origin, target - origin, params)
		if hit then
			return Vector3.new(hit.Position.X, 0, hit.Position.Z).Magnitude
		end
		return nil
	end

	-- 꼭대기 끝: 위에서 아래로 쏜 광선이 처음 맞는 높이
	local topHit = workspace:Raycast(Vector3.new(0, treeTop() + 50, 0), Vector3.new(0, -(treeTop() + 60), 0), params)
	topperY = if topHit then topHit.Position.Y else treeTop() - TREE_SINK

	local bands = {}
	for _, band in TEMPLATE_TIER_BANDS do
		table.insert(bands, { band[1] * treeTop() - TREE_SINK, band[2] * treeTop() - TREE_SINK })
	end
	buildSlotPositions(bands, surfaceRadius)
	model.Parent = nil

	treeTemplate = model
	print(string.format(
		"[Tree] TreeTemplate을 씁니다 (파츠 %d개, 오너먼트 자리 %d곳 맞춤, 꼭대기 높이 %.1f)",
		#parts,
		#ornamentPoints,
		topperY
	))
end

local function newPart(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		if key ~= "Parent" then
			part[key] = value
		end
	end
	part.Parent = props.Parent
	return part
end

-- 맵에 트리 자리 표시(Workspace.PlotSpots 폴더의 파츠)가 있으면 그 자리를 쓴다 (docs/MAP.md)
local usingMapSpots = false

-- 투명벽: 편집할 때는 보이게(반투명) 두고, 게임이 시작되면 안 보이게 한다 (docs/MAP.md '투명벽')
local function hideMapWalls()
	for _, name in { "MapWalls", "Walls" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			for _, part in folder:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = 1
					part.CanQuery = false
					part.CastShadow = false
					part:ClearAllChildren() -- 편집용 글자 표시 등
				end
			end
		end
	end
end

-- 트리 자리: 둥근 흙바닥 + 돌 테두리를 깐다 (자리 판 자체는 안 보이게 하고, 판 크기에 맞춘 원으로)
-- 흙은 판 바닥 높이 바로 위, 돌 테두리는 조금 더 높게 둘러 매트처럼 보이게 한다
local SPOT_DIRT_COLOR = Color3.fromRGB(110, 78, 52) -- 흙
local SPOT_STONE_COLOR = Color3.fromRGB(150, 148, 145) -- 돌 테두리
local SPOT_RIM_WIDTH = 1.6 -- 돌 테두리 폭(스터드)
local SPOT_RIM_HEIGHT = 0.7 -- 돌 테두리가 흙보다 솟은 높이
local SPOT_RIM_SEGMENTS = 28 -- 테두리 돌 조각 수
local function addSpotPad(spot: BasePart, parent: Instance)
	local diameter = math.min(spot.Size.X, spot.Size.Z)
	local base = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0) -- 트리가 서는 판 바닥
	local model = Instance.new("Model")
	model.Name = "Spot" .. spot.Name

	local function part(props)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		for key, value in props do
			p[key] = value
		end
		p.Parent = model
		return p
	end

	-- 흙바닥: 아래까지 두껍게 채워 울퉁불퉁한 눈 바닥의 빈틈을 가린다. 윗면은 판 바닥 + 0.15
	-- 판 안에서 눈이 가장 낮은 곳까지 내려가게 두께를 정한다 (loadMapSpots가 잰 PadDepth)
	local thick = 2 + (tonumber(spot:GetAttribute("PadDepth")) or 0)
	part({
		Name = "Dirt",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Ground,
		Color = SPOT_DIRT_COLOR,
		Size = Vector3.new(thick, diameter - SPOT_RIM_WIDTH, diameter - SPOT_RIM_WIDTH),
		CFrame = base * CFrame.new(0, 0.15 - thick / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
	})
	-- 돌 테두리: 짧은 돌 조각을 원 둘레에 이어 붙인다
	local r = diameter / 2 - SPOT_RIM_WIDTH / 2
	local length = 2 * (r + SPOT_RIM_WIDTH / 2) * math.tan(math.pi / SPOT_RIM_SEGMENTS) + 0.1
	local rimHeight = thick + SPOT_RIM_HEIGHT
	for i = 1, SPOT_RIM_SEGMENTS do
		local a = (i - 1) / SPOT_RIM_SEGMENTS * math.pi * 2
		local pos = base * CFrame.new(math.sin(a) * r, 0.15 + SPOT_RIM_HEIGHT - rimHeight / 2, -math.cos(a) * r)
		part({
			Name = "Rim" .. i,
			Material = Enum.Material.Slate,
			Color = SPOT_STONE_COLOR,
			Size = Vector3.new(length, rimHeight, SPOT_RIM_WIDTH),
			CFrame = CFrame.lookAt(pos.Position, base.Position + Vector3.new(0, pos.Y - base.Y, 0)),
		})
	end
	model.Parent = parent
end

local function loadMapSpots()
	local folder = workspace:FindFirstChild("PlotSpots")
	if not folder then
		return
	end
	local spots = {}
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(spots, child)
		end
	end
	if #spots == 0 then
		return
	end
	-- 이름이 숫자면 숫자 순서(1, 2, 3 ...), 아니면 이름 순서로 채운다
	table.sort(spots, function(a, b)
		local na, nb = tonumber(a.Name), tonumber(b.Name)
		if na and nb then
			return na < nb
		elseif na or nb then
			return na ~= nil
		end
		return a.Name < b.Name
	end)

	plotPositions = {}
	plotPadDiameters = {}
	-- 편집 화면용 미리보기 매트(docs/MAP.md '둥근 매트 미리보기')가 남아 있으면 지운다 (게임에서 겹치지 않게)
	local preview = workspace:FindFirstChild("PlotSpotPadsPreview")
	if preview then
		preview:Destroy()
	end
	-- 고정 방식: Studio에서 '트리 자리 매트 만들기'(docs/MAP.md)로 만든 PlotSpotPads가 있으면
	-- 판 높이와 매트를 그대로 쓴다 (편집 화면 = 게임 화면). 없을 때만 예전처럼 여기서 높이를 재서 매트를 만든다
	local pads = workspace:FindFirstChild("PlotSpotPads")
	local baked = pads ~= nil
	if not baked then
		pads = Instance.new("Folder")
		pads.Name = "PlotSpotPads"
		pads.Parent = workspace
		-- 판을 그 자리의 바닥 표면(지형 눈, Workspace의 MapGround·MapPaths·MapFloor·Baseplate 안의 바닥 파트)에 맞춘다. 판이 눈에 묻혀 있거나 떠 있어도
		-- 트리·매트·사람이 서는 곳이 실제 바닥 위가 된다. 바닥을 못 찾으면 판 위치 그대로
		local floorParams = RaycastParams.new()
		floorParams.FilterType = Enum.RaycastFilterType.Include
		local floors = { workspace.Terrain }
		for _, name in { "MapGround", "MapPaths", "MapFloor", "Baseplate" } do
			local floorFolder = workspace:FindFirstChild(name)
			if floorFolder then
				table.insert(floors, floorFolder)
			end
		end
		floorParams.FilterDescendantsInstances = floors
		-- 판 안 여러 곳(가운데 + 원 둘레 두 겹)의 높이를 재서 가장 높은 곳에 맞춘다. 그래야 볼록한 눈이 흙바닥을 뚫고 나오지 않는다
		-- 가장 낮은 곳까지는 흙을 두껍게 채워 빈틈을 가린다 (PadDepth 속성으로 addSpotPad에 넘긴다)
		for _, spot in spots do
			local bottomY = spot.Position.Y - spot.Size.Y / 2
			local radius = math.min(spot.Size.X, spot.Size.Z) / 2
			local samples = { Vector3.zero }
			for ring, scale in { 0.45, 0.9 } do
				local count = ring * 8
				for k = 1, count do
					local a = (k - 1) / count * math.pi * 2
					table.insert(samples, Vector3.new(math.sin(a), 0, math.cos(a)) * radius * scale)
				end
			end
			local high, low = -math.huge, math.huge
			for _, offset in samples do
				local p = spot.Position + offset
				local hit = workspace:Raycast(Vector3.new(p.X, bottomY + 300, p.Z), Vector3.new(0, -800, 0), floorParams)
				if hit then
					high = math.max(high, hit.Position.Y)
					low = math.min(low, hit.Position.Y)
				end
			end
			if high > -math.huge then
				spot.CFrame += Vector3.new(0, high - bottomY, 0)
				spot:SetAttribute("PadDepth", high - low)
			end
		end
	end
	for _, spot in spots do
		if not baked then
			addSpotPad(spot, pads)
		end
		-- 파츠 바닥 가운데에 트리를 세운다. 파츠의 앞면(Front) 쪽이 트리 정면(사람이 서는 쪽)
		table.insert(plotPositions, spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0))
		table.insert(plotPadDiameters, math.min(spot.Size.X, spot.Size.Z))
		spot.Transparency = 1
		spot:ClearAllChildren() -- "앞" 글자(SurfaceGui) 같은 편집용 표시를 지운다
		spot.CanCollide = false
		spot.CanQuery = false
		spot.CanTouch = false
	end
	usingMapSpots = true
	if #plotPositions < Config.SERVER_MAX_PLAYERS then
		warn(string.format(
			"[Tree] PlotSpots에 자리가 %d개뿐입니다. 서버 인원(%d명)보다 적으면 늦게 온 사람은 트리를 받지 못합니다.",
			#plotPositions,
			Config.SERVER_MAX_PLAYERS
		))
	end
end

-- 트리 모델이 없을 때 쓰는 원기둥 트리
local function buildCylinderTree(model: Model, base: CFrame)
	newPart({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(TRUNK_HEIGHT, 2.4, 2.4),
		CFrame = base * CFrame.new(0, TRUNK_HEIGHT / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = TRUNK_BROWN,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	for i, layer in LAYERS do
		newPart({
			Name = "Layer" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(layer.height, layer.radius * 2, layer.radius * 2),
			CFrame = base * CFrame.new(0, layerBottom(i) + layer.height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = TREE_GREEN,
			Material = Enum.Material.Grass,
			CanCollide = i == 1,
			Parent = model,
		})
	end
end

local function buildPlot(index: number)
	local cframe = plotPositions[index]

	local model = Instance.new("Model")
	model.Name = "Plot" .. index

	-- 맵이 없을 때만 눈 바닥을 깐다 (맵이 있으면 맵 바닥을 그대로 쓴다)
	local base = cframe
	if not usingMapSpots then
		newPart({
			Name = "Ground",
			Size = Vector3.new(PLOT_SIZE, 1, PLOT_SIZE),
			CFrame = cframe * CFrame.new(0, 0.5, 0),
			Color = Color3.fromRGB(235, 240, 245),
			Material = Enum.Material.Snow,
			Parent = model,
		})
		base = cframe * CFrame.new(0, 1, 0)
	end
	model:SetAttribute("Base", base) -- 트리 밑동 바닥 가운데 (장난 시스템: PrankService·PrankFx)
	if treeTemplate then
		local tree = treeTemplate:Clone()
		tree.Name = "Tree"
		tree:PivotTo(base * treeTemplatePivot)
		tree.Parent = model
	else
		buildCylinderTree(model, base)
	end

	-- 이름표
	local signPart = newPart({
		Name = "Sign",
		Size = Vector3.new(1, 1, 1),
		CFrame = base * CFrame.new(0, treeTop() + 6, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(260, 60)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 150
	billboard.Parent = signPart
	local signLabel = Instance.new("TextLabel")
	signLabel.Size = UDim2.fromScale(1, 1)
	signLabel.BackgroundTransparency = 1
	signLabel.Font = Enum.Font.GothamBold
	signLabel.TextScaled = true
	signLabel.TextColor3 = Color3.new(1, 1, 1)
	signLabel.TextStrokeTransparency = 0.4
	signLabel.Text = "빈 자리"
	signLabel.Parent = billboard

	-- 투표 버튼: 트리 가운데에 두고 가까이 오면 뜬다. 주인이 없으면(자리 비움) 끈다.
	-- 자기 트리에서는 클라이언트(VotePrompts.luau)가 숨긴다
	local votePart = newPart({
		Name = "VotePoint",
		Size = Vector3.new(1, 1, 1),
		CFrame = base * CFrame.new(0, 4, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	local votePrompt = Instance.new("ProximityPrompt")
	votePrompt.Name = "VotePrompt"
	votePrompt.ActionText = "투표하기"
	votePrompt.ObjectText = "트리 투표"
	votePrompt.HoldDuration = 0.3
	votePrompt.MaxActivationDistance = Config.VOTE_PROMPT_DISTANCE
	votePrompt.RequiresLineOfSight = false -- 트리 몸통에 가려도 뜨게
	votePrompt.Enabled = false
	votePrompt.Parent = votePart
	votePrompt.Triggered:Connect(function(voter: Player)
		local plot = plots[index]
		local owner = plot and plot.model == model and plot.owner
		if owner and TreeService.OnVotePrompt then
			TreeService.OnVotePrompt(voter, owner)
		end
	end)

	local decorations = Instance.new("Folder")
	decorations.Name = "Decorations"
	decorations.Parent = model
	local effects = Instance.new("Folder")
	effects.Name = "Effects" -- 상점 트리 효과·바닥 아이템
	effects.Parent = model

	model.Parent = plotsFolder
	plots[index] = {
		cframe = base, -- 트리 밑동 기준
		padDiameter = plotPadDiameters[index], -- 매트 지름 (맵이 없으면 nil)
		spawn = base * CFrame.new(0, 3, -14) * CFrame.Angles(0, math.pi, 0), -- 트리 앞 14스터드, 트리를 바라봄
		model = model,
		decorations = decorations,
		effects = effects,
		signLabel = signLabel,
		votePrompt = votePrompt,
		owner = nil,
	}
end

----------------------------------------------------------------
-- 장식 모양
----------------------------------------------------------------

-- 임시 모양(등급 색 공)의 겉모습. withExtras가 false면 특성 파티클·빛은 붙이지 않는다
local function decorateLook(part: BasePart, deco, trait, withExtras: boolean?)
	local r = Rarity.List[deco.rarity]
	part.Color = r.color
	part.Material = if deco.rarity >= 4 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if deco.rarity >= 5 then
		local light = Instance.new("PointLight")
		light.Color = r.color
		light.Range = 8
		light.Parent = part
	end
	TraitEffects.Apply(part, trait, withExtras)
end

-- Studio에서 만든 모델이 있으면 그걸 쓴다 (ReplicatedStorage.DecorationModels.장식id 또는 model에 적은 이름)
-- 장식 모델 크기: 모델에서 가장 긴 변을 이 길이(스터드)에 맞춘다. 장식 목록의 size로 장식마다 배수를 줄 수 있다
-- 임시 공(오너먼트 1.4, 토퍼 2.4)보다 크다. 띠는 모델이 줄 모양이라 아직 크기를 맞추지 않는다
local MODEL_SIZE = { Topper = 4, Ornament = 2.3 }
-- 오너먼트 모델이 가지에 매달린 것처럼 보이게 윗부분을 트리 쪽으로 기울인다(도). 장식 목록의 lean으로 장식마다 바꿀 수 있다
local ORNAMENT_LEAN = 10
-- 오너먼트 모델의 가장 안쪽(트리 쪽 끝)이 자리보다 이만큼 바깥에 오게 한다(스터드. 음수면 안쪽)
-- 자리는 트리 겉면 +0.6, 띠 전구 가운데는 겉면 +0.35라서 -0.25면 트리 쪽 끝이 전구 가운데 깊이에 온다
local ORNAMENT_GAP = -0.25
-- 위 계산은 어림이라, 놓은 뒤 실제 트리 겉면까지 광선으로 재서 다시 붙인다
-- 모델의 트리 쪽 끝이 실제 겉면에서 이만큼 바깥에 온다(스터드). 띠 전구 가운데가 겉면 +0.35
-- 음수면 그만큼 트리 안으로 파묻는다. 충돌 모양이 보이는 겉면보다 조금 바깥이라 살짝 파묻어야 붙어 보인다
local ORNAMENT_SURFACE_GAP = -0.3
local ORNAMENT_LOWER_SINK = 0.3 -- 오너먼트 아랫부분이 트리 겉면 안으로 들어가도 되는 최대 깊이(스터드). 더 묻히면 장식 전체를 바깥으로 덜 붙인다
local ORNAMENT_GARLAND_GAP = 0.05 -- 오너먼트 뒷면과 그 뒤 띠(줄·띠 모델) 사이 최소 간격(스터드). 띠에 묻히지 않게 이만큼 앞으로 낸다

local function cloneModel(deco)
	-- model을 적지 않았으면 장식 id와 같은 이름의 모델을 쓴다
	local modelName = deco.model or deco.id
	local folder = ReplicatedStorage:FindFirstChild("DecorationModels")
	local template = folder and folder:FindFirstChild(modelName)
	if not template then
		if deco.model then -- 직접 적은 이름만 경고한다 (모델이 아직 없는 장식은 임시 모양으로 보인다)
			warn("[Tree] 장식 모델을 찾지 못했습니다:", deco.model)
		end
		return nil
	end
	local clone = template:Clone()
	if clone:IsA("BasePart") then
		-- 파츠 하나짜리 모델도 Model로 감싸서 똑같이 다룬다
		local holder = Instance.new("Model")
		holder.Name = clone.Name
		clone.Parent = holder
		holder.PrimaryPart = clone
		clone = holder
	elseif not clone:IsA("Model") and clone:FindFirstChildWhichIsA("BasePart", true) then
		-- Tool(손에 드는 도구)·Accessory(모자류)처럼 안에 파츠가 든 것도 Model로 감싸서 쓴다
		local holder = Instance.new("Model")
		holder.Name = clone.Name
		clone.Parent = holder
		clone = holder
	elseif not clone:IsA("Model") then
		warn("[Tree] 장식 모델 안에 파츠가 없습니다:", modelName, clone.ClassName)
		return nil
	end
	-- 장식은 보기만 하는 것: 줍기·들기·앉기·누르기가 되지 않게 한다
	-- Tool·Accessory는 닿으면 플레이어가 주워 들 수 있으므로 Model로 바꾸고, 스크립트와 닿음 판정을 없앤다
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("Tool") or descendant:IsA("Accessory") or descendant:IsA("HopperBin") then
			local plain = Instance.new("Model")
			plain.Name = descendant.Name
			for _, child in descendant:GetChildren() do
				child.Parent = plain
			end
			plain.Parent = descendant.Parent
			descendant:Destroy()
		end
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
		elseif
			descendant:IsA("LuaSourceContainer")
			or descendant:IsA("TouchTransmitter")
			or descendant:IsA("ClickDetector")
			or descendant:IsA("ProximityPrompt")
		then
			descendant:Destroy()
		end
	end
	-- 방향 기준: DecorationModels에 놓인 그대로의 월드 방향을 쓴다 (모델 피벗 방향은 무시)
	-- Studio에서 모델의 앞이 Front(-Z), 위가 위(+Y)를 보게 돌려 두면 트리에서도 그쪽이 앞이 된다 (docs/DECORATION_MODELS.md)
	-- PrimaryPart가 있으면 피벗이 그 파츠 방향을 따라가므로 잠깐 빼고, 놓은 뒤 renderEntry에서 되돌린다
	local primary = clone.PrimaryPart
	clone.PrimaryPart = nil
	clone.WorldPivot = CFrame.new(clone:GetPivot().Position)
	return clone, primary
end

-- 서버 시작 때 장식 모델 연결 상태를 Output에 알린다 (모델이 안 보일 때 원인 찾기용)
local function reportDecorationModels()
	if workspace:FindFirstChild("DecorationPreview") then
		warn("[Tree] Workspace에 DecorationPreview가 남아 있습니다. 꺼내 둔 모델은 게임에 쓰이지 않습니다. Play를 멈추고 docs/DECORATION_MODELS.md의 3번(다시 넣기) 스크립트를 실행해 주세요.")
	end
	local folder = ReplicatedStorage:FindFirstChild("DecorationModels")
	if not folder then
		warn("[Tree] ReplicatedStorage에 DecorationModels 폴더가 없습니다. 모든 장식이 임시 모양으로 보입니다.")
		return
	end
	local linked, missing = {}, {}
	local used = {}
	for _, deco in Catalog.Decorations do
		local modelName = deco.model or deco.id
		if folder:FindFirstChild(modelName) then
			table.insert(linked, deco.id)
			used[modelName] = true
		elseif deco.model then
			table.insert(missing, deco.id .. "(" .. deco.model .. ")")
		end
	end
	local unused = {}
	for _, child in folder:GetChildren() do
		if not used[child.Name] then
			table.insert(unused, child.Name)
		end
	end
	print(string.format("[Tree] 장식 모델 %d개 연결: %s", #linked, table.concat(linked, ", ")))
	if #missing > 0 then
		warn("[Tree] model에 적었지만 폴더에 없는 모델: " .. table.concat(missing, ", "))
	end
	if #unused > 0 then
		warn("[Tree] 이름이 어떤 장식 id와도 맞지 않는 모델: " .. table.concat(unused, ", "))
	end
end

-- 모델을 자리에 맞춰 놓는다: 크기를 맞추고, 정면이 바깥을 보게 돌리고, 모델 가운데가 자리에 오게 한다
-- (FBX로 들여온 모델은 피벗이 가운데가 아닌 경우가 많아서 피벗 대신 모델 상자 가운데를 기준으로 한다)
-- sizeScale: 뽑을 때 정해진 크기 배수 (Config.SIZES의 scale)
local function placeModel(model: Model, area: string, deco, cf: CFrame, sizeScale: number)
	local target = MODEL_SIZE[area]
	if target then
		local _, boxSize = model:GetBoundingBox()
		local longest = math.max(boxSize.X, boxSize.Y, boxSize.Z)
		if longest > 0 then
			model:ScaleTo(model:GetScale() * target * deco.size * sizeScale / longest)
		end
	end

	local facing = cf
	if area == "Ornament" then
		local lean = math.rad(deco.lean or ORNAMENT_LEAN)
		-- 모델 앞뒤 두께(turn으로 돌린 뒤 기준)와 기울였을 때 윗부분이 트리 쪽으로 들어오는 만큼 바깥으로 밀어
		-- 모델이 띠·트리에 묻히지 않게 한다
		local _, boxSize = model:GetBoundingBox()
		local t = math.rad(deco.turn)
		local depth = math.abs(math.cos(t)) * boxSize.Z + math.abs(math.sin(t)) * boxSize.X
		local out = depth / 2 + boxSize.Y / 2 * math.abs(math.sin(lean)) + ORNAMENT_GAP
		-- 오너먼트 자리는 트리 쪽을 바라본다(LookVector가 트리 쪽). 바깥으로 밀고, 모델 정면(-Z)이 바깥을 보게 뒤집는다
		facing = (cf - cf.LookVector * out) * CFrame.Angles(0, math.pi, 0)
		-- 윗부분을 트리 쪽(+Z)으로 기울인다. turn보다 먼저 해서 모델을 돌려도 트리 쪽으로 기운다
		facing *= CFrame.Angles(lean, 0, 0)
	end
	facing *= CFrame.Angles(0, math.rad(deco.turn), 0)

	local box = model:GetBoundingBox()
	local pivotFromBox = box:ToObjectSpace(model:GetPivot())
	model:PivotTo(facing * pivotFromBox)
end

-- 오너먼트 모델 뒷면 윗부분 여러 점에서 트리 쪽으로 광선을 쏴 실제 겉면까지 거리를 재고, 가장 가까운 점이 ORNAMENT_SURFACE_GAP에 오게 옮긴다
-- 윗부분을 기준으로 붙인다: 트리는 층마다 아래 가지가 튀어나와서, 아랫부분으로 붙이면 그 가지에 걸려 윗부분이 떠 보인다.
-- 매달린 장식처럼 윗부분(고리 쪽)을 트리에 붙이고, 아랫부분은 ORNAMENT_LOWER_SINK까지만 가지에 걸치게 한다(납작한 장식이 묻히지 않게). 광선이 하나도 안 맞으면 그대로 둔다
-- 광선(origin + dir * t, t는 0~1)이 회전된 상자(cf, size)에 처음 닿는 t. 안 닿으면 nil
local function rayBoxT(origin: Vector3, dir: Vector3, cf: CFrame, size: Vector3): number?
	local o = cf:PointToObjectSpace(origin)
	local d = cf:VectorToObjectSpace(dir)
	local tmin, tmax = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local half = (size :: any)[axis] / 2
		local oa, da = (o :: any)[axis], (d :: any)[axis]
		if math.abs(da) < 1e-6 then
			if oa < -half or oa > half then
				return nil
			end
		else
			local t1, t2 = (-half - oa) / da, (half - oa) / da
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	return tmin
end

-- 이 플롯에 걸린 띠(줄·띠 모델)의 보이는 파츠
local function garlandParts(plot): { BasePart }
	local list = {}
	for _, child in plot.decorations:GetChildren() do
		if child:GetAttribute("Garland") then
			for _, d in child:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 1 then
					table.insert(list, d)
				end
			end
		end
	end
	return list
end

local snapMissWarned = {} -- 같은 경고를 한 번만 띄운다
local function snapToTree(model: Model, deco, plot, cf: CFrame)
	local treeParts = {}
	for _, child in plot.model:GetChildren() do
		if child ~= plot.decorations and child.Name ~= "Sign" and child.Name ~= "Ground" then
			table.insert(treeParts, child)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = treeParts

	local inward = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if inward.Magnitude < 1e-3 then
		return
	end
	inward = inward.Unit
	local box, size = model:GetBoundingBox() -- 놓은 방향(기울기 포함)을 따른 상자. +Z가 트리 쪽
	local nearest = math.huge
	local lowest = math.huge -- 아랫부분에서 트리 겉면까지 가장 가까운 거리 (아랫부분이 묻히지 않게)
	for _, u in { -0.4, 0, 0.4 } do
		for _, v in { -0.45, -0.25, 0.05, 0.25, 0.45 } do
			local point = box:PointToWorldSpace(Vector3.new(u * size.X, v * size.Y, size.Z / 2))
			local origin = point - inward * 5 -- 모델이 트리에 묻혀 있어도 바깥에서 쏜다
			local hit = workspace:Raycast(origin, inward * 20, params)
			if hit then
				local d = (hit.Position - point):Dot(inward)
				if v > 0 then
					nearest = math.min(nearest, d)
				else
					lowest = math.min(lowest, d)
				end
			end
		end
	end
	if nearest < math.huge then
		-- 윗부분을 겉면에 붙이되, 그러면 아랫부분이 ORNAMENT_LOWER_SINK보다 깊이 묻히는 경우는 덜 붙인다
		local move = nearest - ORNAMENT_SURFACE_GAP - deco.out
		if lowest < math.huge then
			move = math.min(move, lowest + ORNAMENT_LOWER_SINK - deco.out)
		end
		-- 띠가 오너먼트 뒤를 지나가면 띠 앞에 오게 한다 (띠에 묻히지 않게)
		local garland = garlandParts(plot)
		if #garland > 0 then
			local behind = math.huge
			for _, u in { -0.45, -0.2, 0, 0.2, 0.45 } do
				for _, v in { -0.45, -0.2, 0, 0.2, 0.45 } do
					local point = box:PointToWorldSpace(Vector3.new(u * size.X, v * size.Y, size.Z / 2))
					local origin = point - inward * 6
					local dir = inward * 12
					for _, part in garland do
						local t = rayBoxT(origin, dir, part.CFrame, part.Size)
						if t then
							behind = math.min(behind, t * 12 - 6)
						end
					end
				end
			end
			if behind < math.huge then
				move = math.min(move, behind - ORNAMENT_GARLAND_GAP)
			end
		end
		model:PivotTo(model:GetPivot() + inward * move)
	elseif not snapMissWarned[model.Name] then
		snapMissWarned[model.Name] = true
		warn("[Tree] 오너먼트를 트리에 붙이지 못했습니다(광선이 트리에 안 맞음). 계산한 위치에 둡니다:", model.Name)
	end
end

----------------------------------------------------------------
-- 잡을 수 있는 장식 (holdable): 캐릭터가 장식에 닿으면 손을 뻗어 잡은 채 트리에 그대로 붙는다
-- 보이지 않는 사본 Tool을 장식 자리에 고정해 두고 캐릭터가 그것을 든다(도구 드는 팔 자세).
-- 손잡이가 고정돼 있어서 캐릭터가 트리에 매달린다. 점프하면 놓고 내려온다. 장식은 트리에서 빠지지 않는다
----------------------------------------------------------------

local HOLD_ATTRIBUTE = "HoldDecoId" -- 잡기용 사본 Tool에 붙여 둔다
local HOLD_COOLDOWN = 1.5 -- 놓은 뒤 이 시간(초) 동안은 닿아도 다시 잡지 않는다 (내려올 수 있게)
local holdCooldown = {} -- [Player] = 다시 잡을 수 있는 시각

-- 사본 Tool: DecorationModels 원본(안에 Tool이 있으면 그 Tool) 모양 그대로, 보이지 않게
local function buildHoldTool(deco): Tool?
	local folder = ReplicatedStorage:FindFirstChild("DecorationModels")
	local template = folder and folder:FindFirstChild(deco.model or deco.id)
	if not template then
		return nil
	end
	local source = if template:IsA("Tool") then template else template:FindFirstChildWhichIsA("Tool", true)
	local tool = Instance.new("Tool")
	tool.Name = deco.name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	tool:SetAttribute(HOLD_ATTRIBUTE, deco.id)
	if source then
		tool.Grip = source.Grip
	end
	local root = (source or template):Clone()
	if root:IsA("BasePart") then
		root.Parent = tool
	else
		for _, child in root:GetChildren() do
			child.Parent = tool
		end
		root:Destroy()
	end
	local parts = {}
	for _, d in tool:GetDescendants() do
		if
			d:IsA("LuaSourceContainer")
			or d:IsA("ProximityPrompt")
			or d:IsA("ClickDetector")
			or d:IsA("Decal")
			or d:IsA("Texture")
		then
			d:Destroy()
		elseif d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		tool:Destroy()
		return nil
	end
	local handle = tool:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		table.sort(parts, function(x, y)
			return x.Size.Magnitude > y.Size.Magnitude
		end)
		handle = parts[1]
		handle.Name = "Handle"
		handle.Parent = tool
	end
	for _, part in parts do
		part.Transparency = 1 -- 트리의 장식이 보이므로 사본은 숨긴다
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.Anchored = part == handle -- 손잡이만 고정: 이걸 쥔 캐릭터가 그 자리에 매달린다
		if part ~= handle then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = handle
		end
	end
	return tool
end

-- 잡은 것을 놓는다 (점프했을 때)
local function releaseHold(player: Player)
	local character = player.Character
	if not character then
		return
	end
	for _, item in character:GetChildren() do
		if item:IsA("Tool") and item:GetAttribute(HOLD_ATTRIBUTE) then
			item:Destroy()
			holdCooldown[player] = os.clock() + HOLD_COOLDOWN
		end
	end
	character:SetAttribute("HoldingTree", nil)
end

-- 캐릭터가 트리의 holdable 장식에 닿았다
local function tryHold(model: Model, deco, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player or not model.Parent then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:GetAttribute("HoldingTree") then
		return
	end
	if os.clock() < (holdCooldown[player] or 0) then
		return
	end
	-- 트리 장식의 손잡이 자리 (원본이 Tool이면 Handle, 아니면 가장 큰 파츠)
	local anchor = model:FindFirstChild("Handle", true)
	if not (anchor and anchor:IsA("BasePart")) then
		local biggest = 0
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Size.Magnitude > biggest then
				anchor, biggest = part, part.Size.Magnitude
			end
		end
	end
	if not anchor then
		return
	end
	local tool = buildHoldTool(deco)
	if not tool then
		return
	end
	character:SetAttribute("HoldingTree", true)
	humanoid:UnequipTools() -- 다른 도구를 들고 있으면 내려놓는다
	tool.Handle.CFrame = anchor.CFrame
	tool.Parent = character -- 들면 손과 손잡이가 이어지고, 손잡이가 고정돼 있어 트리에 매달린다
	-- 장식이 트리에서 빠지면 같이 놓는다
	model.AncestryChanged:Connect(function(_, parent)
		if parent == nil and tool.Parent then
			releaseHold(player)
		end
	end)
	-- 손에서 떨어지면(아래 도구 칸을 눌러 내려놓기, 죽음 등) 바로 없앤다
	-- 가방(Backpack)에 남겨 두면 다시 들 때 엉뚱한 자리에 매달리고, 또 닿으면 사본이 하나 더 생긴다
	tool.AncestryChanged:Connect(function()
		if tool.Parent == character then
			return
		end
		if tool.Parent then
			tool:Destroy()
		end
		holdCooldown[player] = os.clock() + HOLD_COOLDOWN
		if character.Parent then
			character:SetAttribute("HoldingTree", nil)
		end
	end)
end

-- 트리에 걸린 holdable 장식이 닿으면 잡히게 한다
local function makeHoldable(model: Model, deco)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanTouch = true
			part.Touched:Connect(function(hit)
				tryHold(model, deco, hit)
			end)
		end
	end
end

-- 띠: 트리 겉면을 비스듬히 도는 줄. bead(3D 모델)가 있으면 전구 대신 그 모델을 줄에 달고, 없으면 등급 색 전구
-- bead는 cloneModel이 만든 원본 복제본이라 여기서 쓰고 지운다
-- 모델 안 빛을 줄이고(removeLights면 지우고), 네온 파츠 색을 어둡게 해 번짐을 줄인다
local function dimModel(model: Instance, lightScale: number, neonScale: number, removeLights: boolean?)
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			if removeLights then
				d:Destroy()
			else
				d.Brightness *= lightScale
				if d:IsA("PointLight") or d:IsA("SpotLight") then
					d.Range *= math.min(1, lightScale * 2)
				end
			end
		elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
			local c = d.Color
			d.Color = Color3.new(c.R * neonScale, c.G * neonScale, c.B * neonScale)
		end
	end
end

-- 토퍼 가운데(worldPos)에 은은한 빛을 단다. part는 빛을 붙일 토퍼의 파츠
local function addTopperGlow(part: BasePart, worldPos: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = "TopperGlow"
	attachment.Parent = part
	attachment.WorldPosition = worldPos
	local light = Instance.new("PointLight")
	light.Name = "TopperGlow"
	light.Color = TOPPER_GLOW_COLOR
	light.Brightness = TOPPER_GLOW_BRIGHTNESS
	light.Range = TOPPER_GLOW_RANGE
	light.Shadows = false
	light.Parent = attachment
end

-- 띠에 단 모델이 트리에 묻혔으면 바깥(outward 수평 방향)으로 민다. 안쪽으로는 당기지 않는다
local function pushOutOfTree(model: Model, plot, outward: Vector3, gap: number)
	local flat = Vector3.new(outward.X, 0, outward.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	local inward = -flat.Unit
	local treeParts = {}
	for _, child in plot.model:GetChildren() do
		if child ~= plot.decorations and child.Name ~= "Sign" and child.Name ~= "Ground" then
			table.insert(treeParts, child)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = treeParts
	local box, size = model:GetBoundingBox()
	local push = 0
	for _, u in { -0.45, 0, 0.45 } do
		for _, v in { -0.45, 0, 0.45 } do
			for _, w in { 0.5, 0 } do -- 뒷면과 가운데 (옆으로 돌아간 모델도 잡히게)
				local point = box:PointToWorldSpace(Vector3.new(u * size.X, v * size.Y, w * size.Z))
				local origin = point - inward * 6 -- 묻혀 있어도 바깥에서 쏜다
				local hit = workspace:Raycast(origin, inward * 20, params)
				if hit then
					local d = (hit.Position - point):Dot(inward) -- 트리 겉면까지 남은 거리 (음수면 묻힘)
					push = math.max(push, gap - d)
				end
			end
		end
	end
	if push > 0 then
		model:PivotTo(model:GetPivot() + flat.Unit * push)
	end
end

local function renderGarland(plot, entry, deco, trait, bead: Model?)
	-- 트리 겉면을 비스듬히 도는 전구 줄: 전구 사이를 가는 전선으로 잇는다
	local holder = Instance.new("Model")
	holder.Name = deco.id
	holder:SetAttribute("Garland", true) -- 오너먼트가 띠 앞에 오게 할 때 찾는다 (snapToTree)
	local points = garlandPaths[entry.i] or {}
	-- 모델마다 흔들린 각도를 다르게 하되, 다시 그려도 같은 모양이 나오게 띠 자리로 정한 난수를 쓴다
	local sway = Random.new(entry.i * 7919 + #deco.id)
	local beadIndex = 0 -- 몇 번째로 단 모델인지 (빛 줄이기용)
	-- 모델에 속성 BeadCycle = true가 있으면 안의 Model들을 이름 순서대로 번갈아 단다 (예: 황금 키보드 줄의 Q W E R T Y 별)
	local beadChoices: { Model } = {}
	if bead and bead:GetAttribute("BeadCycle") == true then
		for _, child in bead:GetChildren() do
			if child:IsA("Model") then
				table.insert(beadChoices, child)
			end
		end
		table.sort(beadChoices, function(a, b)
			return a.Name < b.Name
		end)
	end
	-- 하나를 줄 위의 점(플롯 기준)에 매단다
	local function hangAt(point: Vector3)
		if bead then
			-- 모델을 작게 복제해 줄 아래에 매단다. 정면(-Z)이 대체로 트리 바깥을 보고, 하나하나 조금씩 기울어 있다
			local source = if #beadChoices > 0 then beadChoices[beadIndex % #beadChoices + 1] else bead
			local copy = source:Clone()
			local _, size = copy:GetBoundingBox()
			local longest = math.max(size.X, size.Y, size.Z)
			if longest > 0 then
				copy:ScaleTo(copy:GetScale() * GARLAND_BEAD_SIZE * deco.size / longest)
			end
			local world = plot.cframe:PointToWorldSpace(point)
			local center = plot.cframe:PointToWorldSpace(Vector3.new(0, point.Y, 0))
			local outward = world - center
			local _, scaled = copy:GetBoundingBox()
			-- 줄에 걸린 점(모델 윗부분)을 기준으로 돌린 뒤, 모델 가운데를 그 아래·바깥에 둔다
			local hang = if outward.Magnitude > 0.01 then CFrame.lookAt(world, world + outward) else CFrame.new(world)
			hang *= CFrame.Angles(0, math.rad(deco.turn + sway:NextNumber(-GARLAND_BEAD_TWIST, GARLAND_BEAD_TWIST)), 0)
			hang *= CFrame.Angles(0, 0, math.rad(sway:NextNumber(-GARLAND_BEAD_SWAY, GARLAND_BEAD_SWAY)))
			local facing = hang * CFrame.new(0, -scaled.Y / 2 + 0.05, -(scaled.Z / 2 - 0.2)) -- 뒤쪽이 줄에 닿게 (트리에 묻히지 않게)
			local box = copy:GetBoundingBox()
			copy:PivotTo(facing * box:ToObjectSpace(copy:GetPivot()))
			-- 줄 아래로 늘어진 부분은 트리가 더 넓어지는 곳이라 묻히기 쉽다. 뒷면 여러 점에서 트리까지 재서 묻힌 만큼 바깥으로 민다
			pushOutOfTree(copy, plot, outward, GARLAND_BEAD_GAP_TO_TREE + (deco.out or 0))
			-- 같은 모델을 여러 개 달아 빛이 겹치므로, 빛은 GARLAND_LIGHT_EVERY개마다 하나만 남기고 어둡게
			dimModel(copy, GARLAND_LIGHT_SCALE, GARLAND_NEON_SCALE, beadIndex % GARLAND_LIGHT_EVERY ~= 0)
			beadIndex += 1
			copy.Parent = holder
		else
			-- 작은 전구를 줄 바로 아래에 매단다
			local ball = newPart({
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(GARLAND_BULB_SIZE, GARLAND_BULB_SIZE, GARLAND_BULB_SIZE),
				CFrame = plot.cframe * CFrame.new(point - Vector3.new(0, GARLAND_BULB_SIZE * 0.55, 0)),
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = holder,
			})
			-- 특성 효과는 전구가 아니라 아래 띠 모양 운반 파츠에 붙인다
			decorateLook(ball, deco, trait, false)
		end
	end

	-- 전선: 점과 점 사이를 가는 파츠로 잇는다
	local loopLength = 0
	for k = 1, GARLAND_POINTS do
		local a, b = points[k], points[k % GARLAND_POINTS + 1]
		if not a or not b then
			continue
		end
		loopLength += (b - a).Magnitude
		local wa = plot.cframe:PointToWorldSpace(a)
		local wb = plot.cframe:PointToWorldSpace(b)
		newPart({
			Name = "Wire",
			Size = Vector3.new(0.1, 0.1, (wb - wa).Magnitude),
			CFrame = CFrame.lookAt((wa + wb) / 2, wb),
			Color = GARLAND_WIRE_COLOR,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = holder,
		})
	end

	-- 전구·모델: 줄을 따라 같은 거리마다 하나씩 (점 사이 어디든 달 수 있어서 간격이 정확히 같다)
	-- 한 바퀴 길이를 똑같이 나눠 처음 자리로 돌아오는 마지막 칸도 간격이 같다. 둘레가 짧은 위쪽 띠는 개수가 적다
	local gap = if bead then GARLAND_BEAD_GAP * deco.size else GARLAND_BULB_GAP
	if loopLength > 0 then
		gap = loopLength / math.max(1, math.round(loopLength / gap))
		local nextAt = 0 -- 다음 것을 달 거리 (줄 처음부터)
		local walked = 0
		for k = 1, GARLAND_POINTS do
			local a, b = points[k], points[k % GARLAND_POINTS + 1]
			if not a or not b then
				continue
			end
			local length = (b - a).Magnitude
			while nextAt < walked + length - 0.001 and nextAt < loopLength - 0.001 do
				hangAt(a:Lerp(b, (nextAt - walked) / length))
				nextAt += gap
			end
			walked += length
		end
	end
	-- 특성 효과: 점 3개마다 보이지 않는 길쭉한 파츠를 놓고 거기에 효과를 붙여 줄 전체를 띠처럼 감싼다
	if trait.effect then
		local carrier = 0
		for k = 1, GARLAND_POINTS, 3 do
			local from = points[k]
			local to = points[(k + 2) % GARLAND_POINTS + 1]
			if not from or not to then
				continue
			end
			local a = plot.cframe:PointToWorldSpace(from)
			local b = plot.cframe:PointToWorldSpace(to)
			carrier += 1
			local band = newPart({
				Name = "TraitBand",
				Size = Vector3.new(0.8, 0.8, (b - a).Magnitude),
				CFrame = CFrame.lookAt((a + b) / 2, b),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Parent = holder,
			})
			-- 빛은 몇 곳에만 (많으면 무거워진다)
			TraitEffects.Apply(band, trait, { radius = 0.6, rateScale = 0.35, light = carrier % 4 == 1 })
		end
	end
	holder.Parent = plot.decorations
	if bead then
		bead:Destroy()
	end
end

local function renderEntry(plot, entry)
	local deco = Catalog.DecorationById[entry.d]
	local trait = Catalog.TraitById[entry.t]
	if not deco or not trait then
		return -- 카탈로그에 없는 장식은 보이지 않는다
	end
	local cf = plot.cframe * slotOffset(entry.a, entry.i)

	local sizeScale = Catalog.SizeOf(entry.s).scale -- 뽑을 때 정해진 크기 (띠는 항상 보통)
	local model, primary = cloneModel(deco)
	if model and entry.a == "Garland" then
		renderGarland(plot, entry, deco, trait, model)
		return
	end
	if model then
		dimModel(model, MODEL_LIGHT_SCALE, MODEL_NEON_SCALE)
		placeModel(model, entry.a, deco, cf, sizeScale)
		if entry.a == "Ornament" then
			snapToTree(model, deco, plot, cf)
		end
		if entry.a == "Topper" then
			-- 모델 밑면이 꼭대기 끝에 살짝 걸치게 올린다. sink만큼(모델 높이 비율) 더 내려 꼭대기에 씌운다
			local box, boxSize = model:GetBoundingBox()
			local lift = (cf.Y - 0.3 - boxSize.Y * deco.sink) - (box.Y - boxSize.Y / 2)
			model:PivotTo(model:GetPivot() + Vector3.new(0, lift, 0))
			local glowPart = primary or model:FindFirstChildWhichIsA("BasePart", true)
			if glowPart then
				addTopperGlow(glowPart, (box + Vector3.new(0, lift, 0)).Position)
			end
		end
		model.PrimaryPart = primary -- 특성 분위기가 붙을 파츠
		TraitEffects.Apply(model, trait)
		if deco.holdable then
			makeHoldable(model, deco)
		end
		model.Parent = plot.decorations
		return
	end

	-- 임시 모양
	if entry.a == "Garland" then
		renderGarland(plot, entry, deco, trait, nil)
	else
		local size = (if entry.a == "Topper" then 2.4 else 1.4) * sizeScale
		local part = newPart({
			Name = deco.id,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size, size, size),
			-- 토퍼는 공 밑면이 꼭대기 끝에 살짝 걸치게
			CFrame = if entry.a == "Topper" then cf * CFrame.new(0, size / 2 - 0.3, 0) else cf,
			CanCollide = false,
			Parent = plot.decorations,
		})
		decorateLook(part, deco, trait)
		if entry.a == "Topper" then
			part.Material = Enum.Material.Neon
			addTopperGlow(part, part.Position)
		end
	end
end

local function updateSign(plotIndex: number)
	local plot = plots[plotIndex]
	if not plot then
		return
	end
	local owner = plot.owner
	if owner then
		local profile = PlayerData.Get(owner)
		local value = if profile then Income.GetTreeValue(profile) else 0
		local votes = if profile then profile.votes else 0
		plot.signLabel.Text = string.format(
			"%s님의 트리\n가치 %s코인 · 투표 %s표",
			owner.DisplayName,
			Gacha.FormatNumber(value),
			Gacha.FormatNumber(votes)
		)
	elseif plot.keptName then
		plot.signLabel.Text = string.format("%s님의 트리\n(자리 비움)", plot.keptName)
	else
		plot.signLabel.Text = "빈 자리"
	end
end

local function updateTreeValueStat(player: Player)
	local profile = PlayerData.Get(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	local stat = leaderstats and leaderstats:FindFirstChild("TreeValue")
	if profile and stat then
		stat.Value = Income.GetTreeValue(profile)
	end
end

-- 상점 트리 효과와 바닥 아이템을 다시 만든다 (TreeFx.luau)
-- 장식을 걸 때마다 render가 불리므로, 켠 효과가 바뀌었을 때만 다시 만든다 (벼락·컨페티가 끊기지 않게)
local function renderEffects(plot, profile)
	local key = (profile.effect or "") .. "|" .. table.concat(profile.floor, ",")
	if plot.effectsKey == key then
		return
	end
	plot.effectsKey = key
	plot.effects:ClearAllChildren()
	local radius = LAYERS[1].radius
	local tree = plot.model:FindFirstChild("Tree")
	if tree and tree:IsA("Model") then
		local _, size = tree:GetBoundingBox()
		radius = math.max(size.X, size.Z) / 2
	end
	-- 넓게 까는 바닥(잔디 등)은 매트의 돌 테두리 안쪽을 꽉 채운다
	local floorDiameter = if plot.padDiameter then plot.padDiameter - SPOT_RIM_WIDTH * 2 else nil
	local ctx = { base = plot.cframe, height = treeTop(), radius = radius, spot = 1, floorDiameter = floorDiameter }

	local list = {}
	if profile.effect then
		table.insert(list, profile.effect)
	end
	for _, id in profile.floor do
		table.insert(list, id)
	end
	local spot = 0
	for _, id in list do
		local fx = Catalog.TreeEffectById[id]
		if not fx then
			continue -- 카탈로그에서 빠진 효과는 보이지 않는다
		end
		if fx.area == "Floor" and not fx.spread then
			spot += 1
			ctx.spot = spot
		end
		local ok, inst = pcall(TreeFx.Build, fx, ctx)
		if not ok then
			warn("[Tree] 트리 효과를 만들지 못했습니다:", id, inst)
		elseif inst then
			inst.Parent = plot.effects
		end
	end
end

local function render(player: Player)
	local plotIndex = plotOf[player]
	local profile = PlayerData.Get(player)
	if not plotIndex or not profile then
		return
	end
	local plot = plots[plotIndex]
	plot.decorations:ClearAllChildren()
	-- 띠를 먼저 그린다: 오너먼트가 띠 위치를 보고 그 앞에 걸린다
	for _, entry in profile.tree do
		if entry.a == "Garland" then
			renderEntry(plot, entry)
		end
	end
	for _, entry in profile.tree do
		if entry.a ~= "Garland" then
			renderEntry(plot, entry)
		end
	end
	renderEffects(plot, profile)
	updateSign(plotIndex)
	updateTreeValueStat(player)
end

-- 플롯을 없앤다 (자리를 비운다)
local function destroyPlot(plotIndex: number)
	local plot = plots[plotIndex]
	if plot then
		plot.model:Destroy()
		plots[plotIndex] = nil
	end
end

----------------------------------------------------------------
-- 배정
----------------------------------------------------------------

-- 트리 앞으로 옮긴다. 바닥(지형 눈 등)이 울퉁불퉁하므로 그 자리의 실제 바닥 표면을 재서 그 위에 세운다
local SPAWN_HEIGHT = 3 -- 바닥 표면에서 이만큼 위에 내려놓는다(스터드)
local function groundedSpawn(spawn: CFrame, character: Model): CFrame
	local ignore = { character, plotsFolder }
	for _, name in { "PlotSpots", "MapWalls", "Walls" } do -- 매트(PlotSpotPads)는 밟는 바닥이라 뺀다
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true -- 밟을 수 없는 것(장식·투명 표시)은 건너뛴다
	local hit = workspace:Raycast(spawn.Position + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), params)
	if not hit then
		return spawn
	end
	return spawn.Rotation + Vector3.new(spawn.X, hit.Position.Y + SPAWN_HEIGHT, spawn.Z)
end

local function teleportToPlot(player: Player)
	local plotIndex = plotOf[player]
	local character = player.Character
	if plotIndex and character then
		character:PivotTo(groundedSpawn(plots[plotIndex].spawn, character))
	end
end

-- 메뉴 이동 버튼(내 트리·광장·빙어 체험): 이동할 자리를 서버가 정한다.
-- 맵에 Workspace.TravelSpots 폴더를 만들고 Plaza·Fishing 파트를 넣으면 그 자리(앞면 방향)를 먼저 쓴다 (docs/UI.md)
local TRAVEL_COOLDOWN = 2 -- 같은 사람이 다시 이동할 수 있을 때까지(초)
local TRAVEL_FISHING_DIST = 46 -- 빙어 체험 존 가운데에서 입구 밖까지 (울타리 반지름 42보다 조금 멀리)
local travelCooldown = {} -- [Player] = 다시 이동할 수 있는 시각

local function travelSpot(name: string): CFrame?
	local folder = workspace:FindFirstChild("TravelSpots")
	local part = folder and folder:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part.CFrame
	end
	return nil
end

local function plazaCFrame(): CFrame?
	local custom = travelSpot("Plaza")
	if custom then
		return custom
	end
	local spawnLocation = workspace:FindFirstChild("SpawnLocation")
	if spawnLocation and spawnLocation:IsA("BasePart") then
		return CFrame.new(spawnLocation.Position) * spawnLocation.CFrame.Rotation
	end
	local walls = workspace:FindFirstChild("MapWalls")
	local center = walls and walls:GetAttribute("MainCenter")
	if typeof(center) == "Vector3" then
		return CFrame.new(center)
	end
	return nil
end

local function fishingCFrame(): CFrame?
	local custom = travelSpot("Fishing")
	if custom then
		return custom
	end
	local walls = workspace:FindFirstChild("MapWalls")
	local center = walls and walls:GetAttribute("IceFishingCenter")
	local radius = walls and walls:GetAttribute("IceFishingRadius")
	local main = walls and walls:GetAttribute("MainCenter")
	if typeof(center) ~= "Vector3" then
		local zone = workspace:FindFirstChild("IceFishingZone")
		if not zone then
			return nil
		end
		center = zone:GetPivot().Position
	end
	-- 입구(큰 광장 쪽) 바로 밖에 세우고 호수를 바라보게 한다
	local toMain = if typeof(main) == "Vector3" then (main - center) * Vector3.new(1, 0, 1) else Vector3.zero
	local dir = if toMain.Magnitude > 0.1 then toMain.Unit else Vector3.new(0, 0, 1)
	local dist = TRAVEL_FISHING_DIST
	if type(radius) == "number" then
		dist = math.min(dist, radius - 4)
	end
	local position = center + dir * dist
	return CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
end

local TRAVEL_NAMES = { Tree = "내 트리", Plaza = "광장", Fishing = "빙어 체험 존" }

local function onTravel(player: Player, place: any)
	if type(place) ~= "string" or not TRAVEL_NAMES[place] then
		return { ok = false, reason = "갈 수 없는 곳입니다" }
	end
	local now = os.clock()
	if (travelCooldown[player] or 0) > now then
		return { ok = false, reason = "잠시 후에 다시 눌러 주세요" }
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or not character:FindFirstChild("HumanoidRootPart") then
		return { ok = false, reason = "지금은 이동할 수 없습니다" }
	end
	local target: CFrame?
	if place == "Tree" then
		local plotIndex = plotOf[player]
		target = plotIndex and plots[plotIndex] and plots[plotIndex].spawn
	elseif place == "Plaza" then
		target = plazaCFrame()
	else
		target = fishingCFrame()
	end
	if not target then
		return { ok = false, reason = TRAVEL_NAMES[place] .. "을(를) 찾지 못했습니다" }
	end
	travelCooldown[player] = now + TRAVEL_COOLDOWN
	-- 의자(낚시 자리·포장마차)에 앉아 있으면 먼저 일으킨다
	local seat = humanoid.SeatPart
	if seat then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		humanoid.Sit = false
	end
	character:PivotTo(groundedSpawn(target, character))
	return { ok = true, name = TRAVEL_NAMES[place] }
end

-- 플롯 주인을 정한다. 주인이 있을 때만 투표 버튼을 켜고, 클라이언트가 자기 트리를 알아보도록 UserId를 적어 둔다
local function setPlotOwner(plotIndex: number, player: Player?)
	local plot = plots[plotIndex]
	plot.owner = player
	plot.model:SetAttribute("OwnerUserId", if player then player.UserId else nil)
	plot.votePrompt.Enabled = player ~= nil
	if player then
		plotOf[player] = plotIndex
	end
end

-- 자리 배정: 5분 안에 돌아온 사람은 원래 자리 → 비어 있는 가장 안쪽 자리 → 남겨 둔 트리 중 가장 오래된 것을 치우고 그 자리
local function assignPlot(player: Player)
	for index, plot in plots do
		if plot.owner == nil and plot.keptFor == player.UserId then
			plot.keptFor, plot.keptName, plot.keptUntil = nil, nil, nil
			setPlotOwner(index, player)
			return index
		end
	end

	for index = 1, #plotPositions do
		if not plots[index] then
			buildPlot(index)
			setPlotOwner(index, player)
			return index
		end
	end

	local oldestIndex, oldestUntil = nil, math.huge
	for index, plot in plots do
		if plot.owner == nil and (plot.keptUntil or 0) < oldestUntil then
			oldestIndex, oldestUntil = index, plot.keptUntil or 0
		end
	end
	if oldestIndex then
		destroyPlot(oldestIndex)
		buildPlot(oldestIndex)
		setPlotOwner(oldestIndex, player)
		return oldestIndex
	end
	return nil
end

local function onPlayerAdded(player: Player)
	-- 데이터를 다 불러올 때까지 기다린다
	local waited = 0
	while not PlayerData.Get(player) and player.Parent and waited < 30 do
		waited += task.wait(0.2)
	end
	if not PlayerData.Get(player) or not player.Parent then
		return
	end

	local leaderstats = player:WaitForChild("leaderstats", 10)
	if leaderstats and not leaderstats:FindFirstChild("TreeValue") then
		local stat = Instance.new("IntValue")
		stat.Name = "TreeValue"
		stat.Parent = leaderstats
	end

	if not assignPlot(player) then
		warn("[Tree] 빈 플롯이 없습니다. 서버 인원 설정을 확인해 주세요:", player.Name)
		return
	end
	render(player)

	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait()
		teleportToPlot(player)
	end)
	teleportToPlot(player)
end

-- 나가면 트리를 PLOT_KEEP_SECONDS 동안 남겨 둔다 (수입은 없음)
local function onPlayerRemoving(player: Player)
	local plotIndex = plotOf[player]
	plotOf[player] = nil
	local plot = plotIndex and plots[plotIndex]
	if not plot then
		return
	end
	setPlotOwner(plotIndex, nil)
	plot.keptFor = player.UserId
	plot.keptName = player.DisplayName
	plot.keptUntil = workspace:GetServerTimeNow() + Config.PLOT_KEEP_SECONDS
	updateSign(plotIndex)

	local model = plot.model
	task.delay(Config.PLOT_KEEP_SECONDS, function()
		local current = plots[plotIndex]
		-- 그사이 돌아왔거나 다른 사람이 자리를 받았으면 그대로 둔다
		if current and current.model == model and current.owner == nil and current.keptFor == player.UserId then
			destroyPlot(plotIndex)
		end
	end)
end

----------------------------------------------------------------
-- 걸기·빼기
----------------------------------------------------------------

local function fail(reason: string)
	return { ok = false, reason = reason }
end

local function isWholeNumber(value: any, min: number, max: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= min and value <= max
end

local function getReadyProfile(player: Player)
	local profile = PlayerData.Get(player)
	if not profile then
		return nil, "데이터를 불러오는 중입니다"
	end
	if not plotOf[player] then
		return nil, "트리 자리를 준비하는 중입니다"
	end
	-- 슬롯이 돌아가는 중에 바꾸면 결과가 미리 보이므로 막는다
	if workspace:GetServerTimeNow() < profile.busyUntil then
		return nil, "룰렛이 멈춘 뒤에 할 수 있습니다"
	end
	return profile, nil
end

local function findEntry(profile, area: string, index: number)
	for i, entry in profile.tree do
		if entry.a == area and entry.i == index then
			return entry, i
		end
	end
	return nil, nil
end

-- 가방의 장식 1개를 트리에 건다. index가 있으면 그 자리에, 없으면 그 장식 영역의 첫 빈자리에
-- 빈자리가 없으면 그 영역에서 가장 오래전에 건 장식을 가방에 돌려놓고 그 자리에 건다
local function onPlace(player: Player, key: any, index: any)
	if type(key) ~= "string" then
		return fail("잘못된 요청입니다")
	end
	local profile, reason = getReadyProfile(player)
	if not profile then
		return fail(reason)
	end
	local stack = PlayerData.FindStack(profile, key)
	if not stack or stack.c <= 0 or not PlayerData.IsKnownStack(stack) then
		return fail("가방에 없는 장식입니다")
	end
	local deco = Catalog.DecorationById[stack.d]
	local capacity = AREA_CAPACITY[deco.area]

	local freeIndex = nil
	if index ~= nil then
		if not isWholeNumber(index, 1, capacity) then
			return fail("잘못된 요청입니다")
		end
		if findEntry(profile, deco.area, index) then
			return fail("이미 장식이 걸린 자리입니다")
		end
		freeIndex = index
	else
		-- 아래 자리부터 채운다 (내 트리 창의 1, 2, 3 ... 순서)
		for _, i in slotOrder[deco.area] or {} do
			if not findEntry(profile, deco.area, i) then
				freeIndex = i
				break
			end
		end
	end
	-- 자리가 모두 찼으면 그 영역에서 가장 먼저 건 장식을 가방에 돌려놓고 그 자리에 건다
	-- (profile.tree는 건 순서대로 쌓이므로 그 영역의 첫 항목이 가장 오래된 장식이다)
	local oldEntry, oldPosition = nil, nil
	if not freeIndex then
		for i, entry in profile.tree do
			if entry.a == deco.area then
				oldEntry, oldPosition = entry, i
				break
			end
		end
		if not oldEntry then
			return fail(string.format("%s 자리가 없습니다", Catalog.AREAS[deco.area]))
		end
		-- 돌려놓을 장식이 가방에 새 칸을 차지하면 칸이 남는지 본다 (거는 장식이 마지막 1개면 그 칸이 빈다)
		local oldKey = PlayerData.StackKey(oldEntry.d, oldEntry.t, oldEntry.s)
		if oldKey ~= key and not PlayerData.FindStack(profile, oldKey) then
			local free = profile.bagCapacity - PlayerData.GetBagSlotsUsed(profile)
			if stack.c == 1 then
				free += 1
			end
			if free < 1 then
				return fail("가방이 가득 차서 바꿀 수 없습니다. 판매하거나 확장해 주세요")
			end
		end
		freeIndex = oldEntry.i
	end

	stack.c -= 1
	local replaced = nil
	if oldEntry then
		table.remove(profile.tree, oldPosition)
		local oldDeco = Catalog.DecorationById[oldEntry.d]
		local oldTrait = Catalog.TraitById[oldEntry.t]
		local existing = PlayerData.FindStack(profile, PlayerData.StackKey(oldEntry.d, oldEntry.t, oldEntry.s))
		if existing then
			existing.c += 1
		elseif oldDeco and oldTrait then
			PlayerData.AddItem(profile, oldDeco, oldTrait, 1, oldEntry.s)
		else
			table.insert(profile.stacks, { d = oldEntry.d, t = oldEntry.t, s = oldEntry.s, c = 1, l = false })
		end
		replaced = oldEntry.d
	end
	PlayerData.RemoveEmptyStacks(profile)
	table.insert(profile.tree, { a = deco.area, i = freeIndex, d = stack.d, t = stack.t, s = stack.s })
	render(player)

	return {
		ok = true,
		area = deco.area,
		index = freeIndex,
		replaced = replaced,
		state = GachaService.BuildState(player),
	}
end

----------------------------------------------------------------
-- 빈자리 자동 채우기
----------------------------------------------------------------

-- 가방에서 그 영역에 걸 가장 좋은 장식 칸: 등급이 높은 것, 같으면 가치(특성·크기 포함)가 높은 것
local function bestStackFor(profile, area: string)
	local best, bestRarity, bestValue = nil, 0, 0
	for _, stack in profile.stacks do
		if stack.c <= 0 or not PlayerData.IsKnownStack(stack) then
			continue
		end
		local deco = Catalog.DecorationById[stack.d]
		if deco.area ~= area then
			continue
		end
		local value = Gacha.GetItemValue(deco, Catalog.ValueMult(Catalog.TraitById[stack.t], stack.s))
		if not best or deco.rarity > bestRarity or (deco.rarity == bestRarity and value > bestValue) then
			best, bestRarity, bestValue = stack, deco.rarity, value
		end
	end
	return best
end

-- 트리의 빈자리를 아래 자리부터 가방의 가장 좋은 장식으로 채운다. 채운 개수를 돌려준다 (트리 모습은 바꾸지 않는다)
local function autoFillProfile(profile): number
	local placed = 0
	for area in AREA_CAPACITY do
		for _, index in slotOrder[area] or {} do
			if findEntry(profile, area, index) then
				continue
			end
			local stack = bestStackFor(profile, area)
			if not stack then
				break -- 이 영역에 걸 장식이 없다
			end
			stack.c -= 1
			table.insert(profile.tree, { a = area, i = index, d = stack.d, t = stack.t, s = stack.s })
			placed += 1
		end
	end
	if placed > 0 then
		PlayerData.RemoveEmptyStacks(profile)
	end
	return placed
end

-- 뽑은 장식이 가방에 들어간 뒤 (GachaService가 부른다). 트리 모습은 슬롯이 멈춘 뒤에 바꿔서 결과를 미리 보여주지 않는다
local function onItemAdded(player: Player, profile, revealDelay: number)
	if not profile.autoFill or not plotOf[player] then
		return
	end
	if autoFillProfile(profile) > 0 then
		task.delay(revealDelay, function()
			if plotOf[player] then
				render(player)
			end
		end)
	end
end

-- 자동 채우기 켜고 끄기. 켜면 지금 빈자리도 바로 채운다
local function onSetAutoFill(player: Player, enabled: any)
	if type(enabled) ~= "boolean" then
		return fail("잘못된 요청입니다")
	end
	local profile, reason = getReadyProfile(player)
	if not profile then
		return fail(reason)
	end
	profile.autoFill = enabled
	local placed = 0
	if enabled then
		placed = autoFillProfile(profile)
		if placed > 0 then
			render(player)
		end
	end
	return { ok = true, placed = placed, state = GachaService.BuildState(player) }
end

-- 트리에서 장식을 빼서 가방에 넣는다. slots = { { a = 영역, i = 자리 번호 }, ... } (여러 개를 한 번에)
-- 가방 칸이 모자라면 하나도 빼지 않는다
local function onRemove(player: Player, slots: any)
	local totalCapacity = 0
	for _, capacity in AREA_CAPACITY do
		totalCapacity += capacity
	end
	if type(slots) ~= "table" or #slots < 1 or #slots > totalCapacity then
		return fail("잘못된 요청입니다")
	end
	local profile, reason = getReadyProfile(player)
	if not profile then
		return fail(reason)
	end

	local entries = {}
	local seen = {}
	for _, slot in slots do
		if type(slot) ~= "table" then
			return fail("잘못된 요청입니다")
		end
		local area, index = slot.a, slot.i
		if type(area) ~= "string" or not AREA_CAPACITY[area] or not isWholeNumber(index, 1, AREA_CAPACITY[area]) then
			return fail("잘못된 요청입니다")
		end
		local slotKey = area .. ":" .. index
		if seen[slotKey] then
			return fail("잘못된 요청입니다")
		end
		seen[slotKey] = true
		local entry = findEntry(profile, area, index)
		if not entry then
			return fail("빈 자리는 뺄 수 없습니다")
		end
		table.insert(entries, entry)
	end

	-- 가방에 같은 칸이 없으면 새 칸이 필요하다
	local newKeys = {}
	local needed = 0
	for _, entry in entries do
		local key = PlayerData.StackKey(entry.d, entry.t, entry.s)
		if not PlayerData.FindStack(profile, key) and not newKeys[key] then
			newKeys[key] = true
			needed += 1
		end
	end
	local free = profile.bagCapacity - PlayerData.GetBagSlotsUsed(profile)
	if needed > free then
		return fail(string.format("가방 칸이 %d칸 모자랍니다. 판매하거나 확장해 주세요", needed - free))
	end

	for _, entry in entries do
		local _, position = findEntry(profile, entry.a, entry.i)
		if position then
			table.remove(profile.tree, position)
		end
		local deco = Catalog.DecorationById[entry.d]
		local trait = Catalog.TraitById[entry.t]
		local existing = PlayerData.FindStack(profile, PlayerData.StackKey(entry.d, entry.t, entry.s))
		if existing then
			existing.c += 1
		elseif deco and trait then
			PlayerData.AddItem(profile, deco, trait, 1, entry.s)
		else
			table.insert(profile.stacks, { d = entry.d, t = entry.t, s = entry.s, c = 1, l = false })
		end
	end
	render(player)

	return { ok = true, removed = #entries, state = GachaService.BuildState(player) }
end

----------------------------------------------------------------
-- 시작
----------------------------------------------------------------

-- 내 트리 창이 칸을 아래부터 보여 주도록, 영역별 자리 번호를 높이가 낮은 순서로 알려 준다
-- (자리 번호 자체는 처음 몇 개만 걸어도 퍼지게 섞여 있어서 화면 순서와 다르다)
-- ReplicatedStorage 속성 TreeSlotOrder_<영역> = "2,5,1,..." (아래 자리부터)
local function publishSlotOrder()
	for area, capacity in AREA_CAPACITY do
		local heights = {}
		local indexes = {}
		for i = 1, capacity do
			table.insert(indexes, i)
			if area == "Ornament" and not ORNAMENT_SPOTS[i] and not customSlots.Ornament[i] then
				heights[i] = math.huge -- 자리 정보가 없는 번호는 맨 뒤로
			else
				heights[i] = slotOffset(area, i).Position.Y
			end
		end
		table.sort(indexes, function(a, b)
			if math.abs(heights[a] - heights[b]) > 0.05 then
				return heights[a] < heights[b]
			end
			return a < b
		end)
		slotOrder[area] = indexes
		ReplicatedStorage:SetAttribute("TreeSlotOrder_" .. area, table.concat(indexes, ","))
	end
end

-- 투표를 받은 뒤 이름표의 투표 수를 고친다 (VoteService)
function TreeService.RefreshSign(player: Player)
	local plotIndex = plotOf[player]
	if plotIndex then
		updateSign(plotIndex)
	end
end

-- 상점에서 트리 효과를 사거나 켜고 끈 뒤 부른다 (TreeEffectService)
function TreeService.RefreshEffects(player: Player)
	local plotIndex = plotOf[player]
	local profile = PlayerData.Get(player)
	if plotIndex and profile and plots[plotIndex] then
		renderEffects(plots[plotIndex], profile)
	end
end

function TreeService.Init()
	hideMapWalls()
	loadMapSpots()
	loadTreeTemplate()
	if not treeTemplate then
		local bands = {}
		for i, layer in LAYERS do
			table.insert(bands, { layerBottom(i), layerBottom(i) + layer.height })
		end
		buildSlotPositions(bands, cylinderSurfaceRadius)
	end
	publishSlotOrder()
	reportDecorationModels()
	TreeFx.Report(Catalog.TreeEffects)
	plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = workspace

	Remotes.ReleaseHold.OnServerEvent:Connect(releaseHold)
	Players.PlayerRemoving:Connect(function(player)
		holdCooldown[player] = nil
		travelCooldown[player] = nil
	end)
	Remotes.PlaceDecoration.OnServerInvoke = onPlace
	Remotes.RemoveDecoration.OnServerInvoke = onRemove
	Remotes.SetAutoFill.OnServerInvoke = onSetAutoFill
	Remotes.Travel.OnServerInvoke = onTravel
	GachaService.AfterItemAdded = onItemAdded

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- 전시 수익: 1초마다 코인을 넣는다 (소수점은 모아 뒀다가 1이 되면 넣는다)
	task.spawn(function()
		while true do
			task.wait(1)
			for player in plotOf do
				local profile = PlayerData.Get(player)
				if profile then
					profile.coinCarry += Income.GetPerSec(profile)
					local whole = math.floor(profile.coinCarry)
					if whole >= 1 then
						profile.coinCarry -= whole
						PlayerData.AddCoins(player, whole)
					end
				end
			end
			-- 이름표의 트리 가치는 그대로지만, 주인이 바뀐 경우를 위해 가끔 갱신
		end
	end)
end

-- 손에 드는 장식(HoldService)이 트리와 같은 모양을 쓰도록 내보낸다
TreeService.CloneDecorationModel = cloneModel
TreeService.DimModel = dimModel
TreeService.DecorateLook = decorateLook

return TreeService
