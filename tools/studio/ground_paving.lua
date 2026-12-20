-- 바닥 다시 깔기: 평평한 눈 바닥 + 보도블럭(길·광장) + 길 가장자리 입체 눈. docs/MAP.md "2-1-d" 참고.
--
-- 하는 일 (한 번 실행으로 끝난다)
--   1. 옛 바닥을 치운다: Baseplate 폴더 안 울퉁불퉁한 눈 메시(SnowBase 등)와 옛 길(MapPaths), MapGround·MapFloor.
--      지우지 않고 ServerStorage.RemovedOldGround로 옮긴다(되돌릴 때 다시 끌어 놓는다).
--   2. 기본 바닥 = Baseplate 파트(윗면 Y = 0). Studio 격자 무늬를 떼고 눈 재질·눈색으로 바꾼다. 충돌은 그대로.
--   3. 옛 눈 위에 서 있던 것들을 새 바닥 높이로 내린다(옆으로는 움직이지 않는다).
--      트리 자리 판·매트, 별 기둥, 가로등·전구 줄, 벽 가로등, 빙어 체험 존, 스폰, 부스·장식, 벽 밖 마을.
--      공중에 매달린 장식(줄 조명, 간판)은 그대로 둔다.
--   4. 길을 새로 깐다(MapPaths): 줄눈 바닥 + 돌 한 장씩(색 4가지 섞음) + 길 가장자리 경계 블럭.
--      길 모양(둘레길·광장·세 갈래 길)은 예전 길 스크립트와 같은 계산이라 자리는 그대로다.
--      빙어 체험 존 길(둘레길 -> 문 -> 얼음 가장자리)과 산장 길(얼음 가장자리 -> 산장 문)도 같은 돌로 깐다.
--      그 자리에 있던 갈색 돌길(IceFishingZone.Path·CabinPath)은 지우지 않고 안 보이게·안 부딪히게만 해 둔다
--      (다시 실행할 때 길 자리를 거기서 읽는다).
--   5. 입체 눈을 놓는다(MapSnow): Creator Store "smooth mountain of snow"(15353654638) 메시를 늘리고 줄여서
--      길 가장자리엔 낮고 완만하게(돌 가장자리를 살짝 덮게), 트리 자리 뒤·가로등 밑·부스 둘레엔 중간,
--      투명벽 밖엔 크고 높게. 눈은 부딪히지 않고(CanCollide) 광선에도 안 걸린다(CanQuery).
--
-- 쓰는 법: Play를 멈춘 상태에서 View -> Command Bar에 이 파일 전체를 붙여 넣고 Enter.
--   다시 실행해도 된다(이미 내려간 것은 그대로, 길과 눈만 새로 만든다). Ctrl + Z 한 번이면 실행 전으로 돌아간다.
--   끝나면 저장하고 Publish.

local PAVE_TOP = 0.4 -- 보도블럭 윗면 높이(바닥 위). 두께 0.4
local JOINT_TOP = 0.28 -- 돌 사이 줄눈 윗면 높이
local CURB_TOP = 0.5 -- 경계 블럭 윗면 높이
local CURB_WIDTH = 1.2 -- 경계 블럭 폭
local STONE = 3 -- 돌 한 장 크기(스터드)
local JOINT = 0.22 -- 돌 사이 줄눈 폭
local STONE_MATERIAL = Enum.Material.Slate
local STONE_COLORS = { -- 시안의 네 가지 톤. 비율대로 섞는다
	{ 0.55, Color3.fromRGB(150, 140, 134) }, -- 기본 (회갈색)
	{ 0.17, Color3.fromRGB(162, 132, 114) }, -- 따뜻한 톤
	{ 0.16, Color3.fromRGB(132, 138, 150) }, -- 차가운 톤
	{ 0.12, Color3.fromRGB(104, 99, 102) }, -- 어두운 톤
}
local JOINT_COLOR = Color3.fromRGB(84, 78, 80) -- 줄눈
local CURB_COLOR = Color3.fromRGB(118, 113, 112) -- 경계 블럭
local GROUND_COLOR = Color3.fromRGB(236, 241, 248) -- 기본 바닥 눈색
-- 길 모양: tools/studio/paths_mesh_floor.lua · lamps_ring.lua와 같은 값이어야 예전 자리와 맞는다
local RING_WIDTH = 14 -- 트리 구경 둘레길 폭
local RING_GAP = 8 -- 트리 매트 안쪽 끝과 둘레길 사이 여유
local PLAZA_RADIUS = 30 -- 가운데 광장 반지름
local SPOKE_WIDTH = 12 -- 세 갈래 길 폭
local PHOTO_REACH = 30 -- 포토존 갈래가 트리 자리 원보다 더 나가는 길이
-- 입체 눈
local SNOW_ASSET = 15353654638 -- Creator Store "smooth mountain of snow" (seG1as). 메시 하나짜리 모델
local SNOW_COLOR = Color3.fromRGB(240, 244, 250)
local SNOW_MATERIAL = Enum.Material.Snow
local EDGE_SPACING = 8 -- 길 가장자리 눈 사이 간격(스터드)
local EDGE_CHANCE = 0.7 -- 길 가장자리 자리마다 눈을 놓을 확률 (1이면 빈틈없이)
local EDGE_HEIGHT = { 0.8, 1.3 } -- 길 가장자리 눈 높이
local EDGE_COVER = 0.3 -- 눈이 돌 가장자리를 덮는 폭(경계 블럭 안쪽으로)
local OUTER_MOUNDS = 34 -- 투명벽 밖 큰 눈 언덕 수
local SEED = 1217 -- 바꾸면 돌 색·눈 배치가 달라진다
-- 옛 눈 위에 서 있었다고 보는 기준: 바닥 아래쪽이 옛 눈 표면보다 이만큼 위까지
local STAND_TOLERANCE = 1.6
local MAX_SINK = 0.5 -- 옛 눈에 묻혀 있던 것은 새 바닥에 이만큼까지만 묻는다

----------------------------------------------------------------
local STUDIO = RaycastParams ~= nil
local ServerStorage = game:GetService("ServerStorage")

-- 같은 SEED면 Studio와 검수 도구에서 똑같이 나오는 난수
local seed = SEED
local function rand(a, b)
	seed = (seed * 1103515245 + 12345) % 2147483648
	local r = seed / 2147483648
	if a then
		return a + (b - a) * r
	end
	return r
end

local function bounds(root)
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	local list = root:GetDescendants()
	if root:IsA("BasePart") then
		table.insert(list, root)
	end
	local any = false
	for _, d in list do
		if d:IsA("BasePart") then
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = d.CFrame:GetComponents()
			if x ~= x or y ~= y or z ~= z then
				continue -- 위치가 깨진 파트(NaN)는 건너뛴다
			end
			local s = d.Size
			local hx = math.abs(r00) * s.X / 2 + math.abs(r01) * s.Y / 2 + math.abs(r02) * s.Z / 2
			local hy = math.abs(r10) * s.X / 2 + math.abs(r11) * s.Y / 2 + math.abs(r12) * s.Z / 2
			local hz = math.abs(r20) * s.X / 2 + math.abs(r21) * s.Y / 2 + math.abs(r22) * s.Z / 2
			lo = Vector3.new(math.min(lo.X, x - hx), math.min(lo.Y, y - hy), math.min(lo.Z, z - hz))
			hi = Vector3.new(math.max(hi.X, x + hx), math.max(hi.Y, y + hy), math.max(hi.Z, z + hz))
			any = true
		end
	end
	if not any then
		return nil
	end
	return lo, hi
end

local function shift(root, dy)
	if math.abs(dy) < 0.001 then
		return
	end
	if STUDIO and root:IsA("Model") then
		root:PivotTo(root:GetPivot() + Vector3.new(0, dy, 0))
		return
	end
	local list = root:GetDescendants()
	if root:IsA("BasePart") then
		table.insert(list, root)
	end
	for _, d in list do
		if d:IsA("BasePart") then
			d.CFrame += Vector3.new(0, dy, 0)
		end
	end
end

local recording
if STUDIO then
	local ok, id = pcall(function()
		return game:GetService("ChangeHistoryService"):TryBeginRecording("ground_paving")
	end)
	recording = ok and id or nil
end

-- 0. 기준: 트리 자리, 별 기둥, 기본 바닥 ---------------------------------------------
local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다")
local spotList = {}
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(spotList, p)
	end
end
assert(#spotList > 0, "PlotSpots 안에 판이 없습니다")
local pole = workspace:FindFirstChild("StarPole", true)
assert(pole, "StarPole(별 기둥)이 없습니다")
local poleLo, poleHi = bounds(pole)
local center = Vector3.new((poleLo.X + poleHi.X) / 2, 0, (poleLo.Z + poleHi.Z) / 2)
local poleRadius = math.max(poleHi.X - poleLo.X, poleHi.Z - poleLo.Z) / 2

local baseFolder = workspace:FindFirstChild("Baseplate")
local basePart = baseFolder and (if baseFolder:IsA("BasePart") then baseFolder else baseFolder:FindFirstChild("Baseplate"))
assert(basePart and basePart:IsA("BasePart"), "Workspace.Baseplate 안에 Baseplate 파트가 없습니다")
local FLOOR_Y = basePart.CFrame.Position.Y + basePart.Size.Y / 2

-- 트리 자리 원 반지름, 매트 크기, 포토존 방향 (paths_mesh_floor.lua와 같은 계산)
local angles, total, pad = {}, 0, 0
for _, p in spotList do
	local d = Vector3.new(p.CFrame.Position.X, 0, p.CFrame.Position.Z) - center
	total += d.Magnitude
	pad = math.max(pad, math.min(p.Size.X, p.Size.Z))
	table.insert(angles, math.atan2(d.X, -d.Z))
end
local treeRadius = total / #spotList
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
local rIn, rOut = ringRadius - RING_WIDTH / 2, ringRadius + RING_WIDTH / 2

-- 1. 옛 바닥 (치우기 전에 높이를 재 둔다) ------------------------------------------
local backup = ServerStorage:FindFirstChild("RemovedOldGround")
local oldFloors = {} -- 치울 것
if baseFolder and not baseFolder:IsA("BasePart") then
	for _, c in baseFolder:GetChildren() do
		if c ~= basePart then
			table.insert(oldFloors, c)
		end
	end
end
for _, name in { "MapGround", "MapFloor", "MapPaths" } do
	local f = workspace:FindFirstChild(name)
	if f and not f:GetAttribute("GroundPaving") then
		table.insert(oldFloors, f)
	end
end

-- 옛 눈 표면 높이: Studio에서는 옛 바닥에만 광선을 쏜다. 검수 도구에서는 SURFACE_AT(높이 표)
local rayParams
if STUDIO then
	rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = oldFloors
end
local function oldSurface(x, z)
	if SURFACE_AT then
		return SURFACE_AT(x, z)
	end
	if #oldFloors == 0 then
		return nil
	end
	local hit = workspace:Raycast(Vector3.new(x, FLOOR_Y + 300, z), Vector3.new(0, -600, 0), rayParams)
	return hit and hit.Position.Y
end
-- 물건 밑(가운데 + 네 귀퉁이 안쪽) 옛 표면: 가운데값(서 있었는지 볼 때)과 가장 높은 곳(얼마나 묻혔는지 볼 때)
local function surfaceUnder(lo, hi)
	local list = {}
	local cx, cz = (lo.X + hi.X) / 2, (lo.Z + hi.Z) / 2
	local ex, ez = (hi.X - lo.X) * 0.4, (hi.Z - lo.Z) * 0.4
	for _, o in { { 0, 0 }, { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
		local y = oldSurface(cx + o[1] * ex, cz + o[2] * ez)
		if y then
			table.insert(list, y)
		end
	end
	if #list == 0 then
		return nil
	end
	table.sort(list)
	return list[math.ceil(#list / 2)], list[#list]
end

-- 2. 내릴 것과 내릴 거리 -------------------------------------------------------------
local moves = {} -- { root, dy }
local handled = {} -- 따로 처리한 것 (일반 규칙에서 뺀다)
local report = { spots = 0, lamps = 0, wallLamps = 0, decor = 0, village = 0, kept = 0 }

local function standOnFloor(root)
	local lo = bounds(root)
	local dy = if lo then FLOOR_Y - lo.Y else 0
	table.insert(moves, { root, dy })
	handled[root] = true
	return dy
end

-- 2-1. 트리 자리 판 + 매트: 매트 흙 윗면이 보도블럭 윗면과 같게 (판 바닥 = 흙 윗면 - 0.15)
local pads = workspace:FindFirstChild("PlotSpotPads")
for _, spot in spotList do
	local bottom = spot.CFrame.Position.Y - spot.Size.Y / 2
	local dy = FLOOR_Y + PAVE_TOP - 0.15 - bottom
	table.insert(moves, { spot, dy })
	local padModel = pads and pads:FindFirstChild("Spot" .. spot.Name)
	if padModel then
		table.insert(moves, { padModel, dy })
	end
	report.spots += 1
end
handled[spots] = true
if pads then
	handled[pads] = true
end

-- 2-2. 별 기둥, 스폰
local poleDy = standOnFloor(pole)
local spawn = workspace:FindFirstChild("SpawnLocation")
if spawn then
	standOnFloor(spawn)
end

-- 2-3. 가로등(둘레길) + 벽 가로등: 바닥에 세우고, 전구 줄은 양 끝이 내려간 만큼 사이를 나눠 내린다
local lampGroups = {} -- { lamps = { {pos, dy} }, strings = { folder } }
local function collectLamps(folder, extraAnchor)
	if not folder then
		return
	end
	local group = { anchors = {}, strings = {} }
	if extraAnchor then
		table.insert(group.anchors, extraAnchor)
	end
	for _, c in folder:GetChildren() do
		if c:IsA("Folder") or string.find(c.Name, "Strings$") then
			table.insert(group.strings, c)
		else
			local lo, hi = bounds(c)
			if lo then
				local dy = FLOOR_Y - lo.Y
				table.insert(moves, { c, dy })
				table.insert(group.anchors, { pos = Vector3.new((lo.X + hi.X) / 2, 0, (lo.Z + hi.Z) / 2), dy = dy })
				report.lamps += 1
			end
		end
		handled[c] = true
	end
	handled[folder] = true
	table.insert(lampGroups, group)
end
collectLamps(workspace:FindFirstChild("MapLamps"), { pos = center, dy = poleDy })
collectLamps(workspace:FindFirstChild("WallLamps", true))

-- 2-4. 빙어 체험 존: 통째로. 얼음 윗면이 바닥 + 0.3이 되게
local ice = workspace:FindFirstChild("IceFishingZone")
local icePath, cabinPath
if ice then
	local pond = ice:FindFirstChild("Pond")
	local iceTop = pond and pond:FindFirstChild("Ice")
	local iceLo, iceHi
	if iceTop then
		iceLo, iceHi = bounds(iceTop)
	end
	if iceHi then
		table.insert(moves, { ice, FLOOR_Y + 0.3 - iceHi.Y })
	else
		standOnFloor(ice)
	end
	handled[ice] = true
	icePath = ice:FindFirstChild("Path")
	cabinPath = ice:FindFirstChild("CabinPath")
end

-- 2-5. 나머지(부스·장식·벽 밖 마을): 옛 눈 위에 서 있던 것만 내린다
local SKIP = {
	Camera = true, Terrain = true, Baseplate = true, MapWalls = true, Walls = true, TreeTemplate = true,
	MapPaths = true, MapGround = true, MapFloor = true, MapSnow = true,
}
-- 장식은 먼저 모으고, 바닥이 낮은 것부터 정한다. 다른 장식 위에 얹혔거나 매달린 것(접시 위 음식, 부스에 건 줄 조명)은
-- 받쳐 주는 장식과 똑같이 움직인다. 벽 밖 마을은 서로 얹히지 않으므로 하나씩 본다
local units = {}
local function consider(unit)
	if handled[unit] then
		return
	end
	local lo, hi = bounds(unit)
	if lo then
		table.insert(units, { unit = unit, lo = lo, hi = hi, village = unit:FindFirstAncestor("ChristmasVillageExterior") ~= nil })
	end
end
local function walk(container)
	for _, c in container:GetChildren() do
		if handled[c] or SKIP[c.Name] and c.Parent == workspace then
			continue
		end
		if c:IsA("Folder") then
			walk(c)
		elseif c:IsA("Model") or c:IsA("BasePart") then
			-- 별 기둥이 든 모델은 안을 하나씩 본다
			if c:IsA("Model") and pole:IsDescendantOf(c) then
				walk(c)
			else
				consider(c)
			end
		end
	end
end
walk(workspace)
table.sort(units, function(a, b)
	return a.lo.Y < b.lo.Y
end)
local resolved = {}
for _, u in units do
	local lo, hi = u.lo, u.hi
	local dy
	if not u.village then
		for _, s in resolved do
			if s.lo.Y < lo.Y - 0.05 and s.hi.Y > lo.Y - 0.3
				and s.lo.X < hi.X and s.hi.X > lo.X and s.lo.Z < hi.Z and s.hi.Z > lo.Z then
				dy = s.dy -- 받쳐 주는 장식을 따라간다
				break
			end
		end
	end
	if dy == nil then
		dy = 0
		if lo.Y > FLOOR_Y + 0.6 then -- 이미 기본 바닥 높이(또는 일부러 묻어 둔 것)면 그대로
			local mid, high = surfaceUnder(lo, hi)
			if mid and lo.Y - mid > STAND_TOLERANCE then
				report.kept += 1 -- 매달린 장식·간판: 그대로
			elseif mid then
				dy = FLOOR_Y + math.clamp(lo.Y - high, -MAX_SINK, 0) - lo.Y
			end
		end
	end
	u.dy = dy
	if not u.village then
		table.insert(resolved, u)
	end
	if math.abs(dy) > 0.001 then
		table.insert(moves, { u.unit, dy })
		if u.village then
			report.village += 1
		else
			report.decor += 1
		end
	end
end

-- 3. 옮기기 ---------------------------------------------------------------------------
-- 전구 줄 파트마다 내릴 거리: 가장 가까운 두 끝(가로등·별 기둥)을 잇는 선 위 위치로 나눈다
local stringMoves = 0
for _, group in lampGroups do
	local anchors = group.anchors
	local function dyAt(p)
		if #anchors == 0 then
			return 0
		end
		if #anchors == 1 then
			return anchors[1].dy
		end
		local near = table.clone(anchors)
		table.sort(near, function(a, b)
			return (a.pos - p).Magnitude < (b.pos - p).Magnitude
		end)
		local best, bestDy = math.huge, near[1].dy
		for i = 1, math.min(4, #near) do
			for j = i + 1, math.min(4, #near) do
				local a, b = near[i], near[j]
				local seg = b.pos - a.pos
				local len2 = seg:Dot(seg)
				local t = if len2 > 0 then math.clamp((p - a.pos):Dot(seg) / len2, 0, 1) else 0
				local dist = (p - (a.pos + seg * t)).Magnitude
				if dist < best then
					best, bestDy = dist, a.dy + (b.dy - a.dy) * t
				end
			end
		end
		return bestDy
	end
	for _, folder in group.strings do
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				local p = d.CFrame.Position
				if p.X == p.X then
					d.CFrame += Vector3.new(0, dyAt(Vector3.new(p.X, 0, p.Z)), 0)
					stringMoves += 1
				end
			end
		end
	end
end
for _, m in moves do
	shift(m[1], m[2])
end

-- 4. 옛 바닥 치우기 + 기본 바닥 ------------------------------------------------------
if not backup then
	backup = Instance.new("Folder")
	backup.Name = "RemovedOldGround"
	backup.Parent = ServerStorage
end
local removed = 0
for _, f in oldFloors do
	f:SetAttribute("OriginalParent", f.Parent:GetFullName())
	f.Parent = backup
	removed += 1
end
for _, f in { "MapPaths", "MapSnow" } do
	local mine = workspace:FindFirstChild(f)
	if mine then
		mine:Destroy() -- 이 스크립트가 예전에 만든 것
	end
end
for _, c in basePart:GetChildren() do
	if c:IsA("Texture") or c:IsA("Decal") then
		c:SetAttribute("OriginalParent", basePart:GetFullName())
		c.Parent = backup -- Studio 격자 무늬
	end
end
basePart.Material = Enum.Material.Snow
basePart.Color = GROUND_COLOR
basePart.CanCollide = true
-- 빙어 체험 존의 갈색 돌길: 새 보도블럭 밑에 숨긴다 (자리만 남긴다)
for _, old in { icePath, cabinPath } do
	if old then
		for _, d in (if old:IsA("BasePart") then { old } else old:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
				d:SetAttribute("PavedOver", true)
			end
		end
	end
end

-- 5. 길 ---------------------------------------------------------------------------------
local paths = Instance.new("Folder")
paths.Name = "MapPaths"
paths:SetAttribute("GroundPaving", true)
paths.Parent = workspace
local function dirOf(a)
	return Vector3.new(math.sin(a), 0, -math.cos(a))
end
local function pickColor()
	local r, acc = rand(), 0
	for _, c in STONE_COLORS do
		acc += c[1]
		if r <= acc then
			local k = rand(0.94, 1.06)
			return Color3.new(math.min(c[2].R * k, 1), math.min(c[2].G * k, 1), math.min(c[2].B * k, 1))
		end
	end
	return STONE_COLORS[1][2]
end
-- 상자: pos(바닥 높이 무시), along(길이 방향), 가로·길이, 윗면 높이
local partCount = 0
local function box(name, parent, pos, along, width, length, top, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material
	p.Color = color
	local h = top + 0.05 -- 바닥보다 0.05 아래에서 시작 (바닥과 면이 겹치지 않게)
	p.Size = Vector3.new(width, h, length)
	p.CFrame = CFrame.new(pos.X, FLOOR_Y + top - h / 2, pos.Z) * CFrame.Angles(0, math.atan2(along.X, along.Z), 0)
	p.Parent = parent
	partCount += 1
	return p
end

-- 길 영역 (눈·경계 블럭이 길을 피할 때 쓴다)
local straights = {} -- { d = 방향, off = 가운데에서 옆으로 떨어진 거리, t0, t1, w, name }
for k = 0, 2 do
	local a = photo + k * math.pi * 2 / 3
	table.insert(straights, {
		name = if k == 0 then "PhotoSpoke" else "Spoke" .. k,
		d = dirOf(a), off = 0, t0 = 0, w = SPOKE_WIDTH,
		t1 = if k == 0 then treeRadius + PHOTO_REACH + SPOKE_WIDTH / 2 else rIn + 1, -- 예전 길 끝(둥근 끝)까지
		cap = k == 0, -- 끝에 경계 블럭
	})
end
-- 빙어 체험 존 얼음(둘레 눈 테두리 포함): 길 끝을 여기에 닿게 하고, 눈·경계 블럭은 이 위에 놓지 않는다
local pondC, pondR
do
	local pond = ice and ice:FindFirstChild("Pond")
	local rim = pond and (pond:FindFirstChild("SnowRim") or pond:FindFirstChild("Ice"))
	if rim and rim:IsA("BasePart") then
		pondC = Vector3.new(rim.CFrame.Position.X, 0, rim.CFrame.Position.Z)
		pondR = math.max(rim.Size.Y, rim.Size.Z) / 2 -- 옆으로 누운 원통
	end
end
local function onPond(p, margin)
	return pondC ~= nil and (Vector3.new(p.X, 0, p.Z) - pondC).Magnitude < pondR + margin
end
-- 빙어 체험 존 길: 둘레길에서 문을 지나 얼음 가장자리까지 한 줄로
if icePath then
	local lo, hi = bounds(icePath)
	if lo then
		local alongX = (hi.X - lo.X) >= (hi.Z - lo.Z)
		local mid = Vector3.new((lo.X + hi.X) / 2, 0, (lo.Z + hi.Z) / 2) - center
		local d = if alongX then Vector3.new(if mid.X >= 0 then 1 else -1, 0, 0) else Vector3.new(0, 0, if mid.Z >= 0 then 1 else -1)
		local side = Vector3.new(-d.Z, 0, d.X)
		local off = mid:Dot(side)
		local farT = math.max(
			(Vector3.new(lo.X, 0, lo.Z) - center):Dot(d),
			(Vector3.new(hi.X, 0, hi.Z) - center):Dot(d)
		)
		local t1 = farT
		if pondC then
			-- 길 가운데 줄이 얼음 테두리 원에 닿는 곳 + 0.5 (양옆 귀퉁이도 테두리에 닿는다)
			local v = center + side * off - pondC
			local b = v:Dot(d)
			local disc = b * b - (v:Dot(v) - pondR * pondR)
			if disc > 0 then
				t1 = math.max(t1, -b - math.sqrt(disc) + 0.5)
			end
		end
		local w = if alongX then hi.Z - lo.Z else hi.X - lo.X
		table.insert(straights, {
			name = "IcePath", d = d, off = off, w = w, t0 = ringRadius, t1 = t1, link = true,
		})
	end
end
-- 산장 길: 얼음 가장자리에서 산장 문까지 (길쭉한 판마다 한 줄)
if cabinPath then
	for _, tile in (if cabinPath:IsA("BasePart") then { cabinPath } else cabinPath:GetDescendants()) do
		if not tile:IsA("BasePart") then
			continue
		end
		local cf, size = tile.CFrame, tile.Size
		local axis = if size.Z >= size.X then cf.LookVector else cf.RightVector
		local d = Vector3.new(axis.X, 0, axis.Z).Unit
		local mid = Vector3.new(cf.Position.X, 0, cf.Position.Z) - center
		if mid:Dot(d) < 0 then
			d = -d
		end
		local side = Vector3.new(-d.Z, 0, d.X)
		local len = math.max(size.X, size.Z)
		table.insert(straights, {
			name = "CabinPath", d = d, off = mid:Dot(side), w = math.min(size.X, size.Z),
			t0 = mid:Dot(d) - len / 2, t1 = mid:Dot(d) + len / 2, link = true,
		})
	end
end
local function local2(s, p)
	local v = Vector3.new(p.X, 0, p.Z) - center
	return v:Dot(s.d), v:Dot(Vector3.new(-s.d.Z, 0, s.d.X))
end
local function inStraight(s, p, margin)
	local t, l = local2(s, p)
	return t >= s.t0 - margin and t <= s.t1 + margin and math.abs(l - s.off) <= s.w / 2 + margin
end
local function paved(p, margin)
	local r = (Vector3.new(p.X, 0, p.Z) - center).Magnitude
	if r <= PLAZA_RADIUS + margin or (r >= rIn - margin and r <= rOut + margin) then
		return true
	end
	for _, s in straights do
		if inStraight(s, p, margin) then
			return true
		end
	end
	return false
end

-- 피할 것: 가로등·부스·별 기둥·빙어 존·스폰 등 서 있는 것의 바닥 자리 (트리 매트는 원으로 따로)
local obstacles = {}
local function addObstacle(root, kind)
	local lo, hi = bounds(root)
	if lo and hi.Y > FLOOR_Y + 0.2 and lo.Y < FLOOR_Y + 3 then
		local o = { lo = lo, hi = hi, kind = kind }
		if kind == "ice" and root:IsA("BasePart") then
			-- 돌려 놓인 파트(산장 통나무 메시, 비스듬한 울타리)는 돌린 상자 그대로 본다
			o.inv = root.CFrame:Inverse()
			o.half = root.Size / 2
		end
		table.insert(obstacles, o)
	end
end
for _, group in lampGroups do
	for _, a in group.anchors do
		if a.pos ~= center then
			table.insert(obstacles, { lo = a.pos - Vector3.new(1.8, 0, 1.8), hi = a.pos + Vector3.new(1.8, 0, 1.8), kind = "lamp" })
		end
	end
end
addObstacle(pole, "decor")
if spawn then
	addObstacle(spawn, "decor")
end
if ice then
	-- 길과 얼음은 피할 것이 아니다. 문·울타리·산장은 파트마다 따로 (모델 통째 상자는 길까지 덮는다)
	for _, c in ice:GetChildren() do
		if c == icePath or c == cabinPath or c.Name == "Pond" then
			continue
		end
		if c:IsA("BasePart") then
			addObstacle(c, "ice")
		else
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					addObstacle(d, "ice")
				end
			end
		end
	end
end
local decor = workspace:FindFirstChild("MapDecor")
if decor then
	local function addDecor(container)
		for _, c in container:GetChildren() do
			if c.Name == "ChristmasVillageExterior" or c.Name == "WallLamps" then
				continue
			end
			if c:IsA("Folder") or (c:IsA("Model") and pole:IsDescendantOf(c)) then
				addDecor(c)
			elseif c:IsA("Model") or c:IsA("BasePart") then
				addObstacle(c, "decor")
			end
		end
	end
	addDecor(decor)
end
local function hitsObstacle(p, radius, ignoreLamps)
	for _, o in obstacles do
		if ignoreLamps and o.kind == "lamp" then
			continue
		end
		if p.X > o.lo.X - radius and p.X < o.hi.X + radius and p.Z > o.lo.Z - radius and p.Z < o.hi.Z + radius then
			if not o.inv then
				return true
			end
			local lp = o.inv * Vector3.new(p.X, (o.lo.Y + o.hi.Y) / 2, p.Z)
			if math.abs(lp.X) < o.half.X + radius and math.abs(lp.Z) < o.half.Z + radius then
				return true
			end
		end
	end
	return false
end
local padRadius = pad / 2
local function onPad(p, radius)
	for _, s in spotList do
		if (Vector3.new(p.X - s.CFrame.Position.X, 0, p.Z - s.CFrame.Position.Z)).Magnitude < padRadius + radius then
			return true
		end
	end
	return false
end

-- 5-1. 줄눈 바닥 (돌 밑에 깔리는 짙은 판. 돌 사이로 보인다)
local joints = Instance.new("Folder")
joints.Name = "Joints"
joints.Parent = paths
do
	local plaza = box("PlazaJoint", joints, center, Vector3.new(0, 0, 1), PLAZA_RADIUS * 2, PLAZA_RADIUS * 2, JOINT_TOP, JOINT_COLOR, Enum.Material.SmoothPlastic)
	plaza.Shape = Enum.PartType.Cylinder
	plaza.Size = Vector3.new(JOINT_TOP + 0.05, PLAZA_RADIUS * 2 + 0.4, PLAZA_RADIUS * 2 + 0.4)
	plaza.CFrame = CFrame.new(center.X, FLOOR_Y + JOINT_TOP - plaza.Size.X / 2, center.Z) * CFrame.Angles(0, 0, math.pi / 2)
	local n = 96
	local len = 2 * rOut * math.tan(math.pi / n) + 0.2
	for i = 1, n do
		local a = (i - 0.5) / n * math.pi * 2
		box("RingJoint", joints, center + dirOf(a) * ringRadius, Vector3.new(math.cos(a), 0, math.sin(a)), RING_WIDTH + 0.4, len, JOINT_TOP - 0.01, JOINT_COLOR, Enum.Material.SmoothPlastic)
	end
	for _, s in straights do
		local from = if s.link then s.t0 else PLAZA_RADIUS - 1
		local mid = center + s.d * ((from + s.t1) / 2) + Vector3.new(-s.d.Z, 0, s.d.X) * s.off
		box(s.name .. "Joint", joints, mid, s.d, s.w + 0.4, s.t1 - from, JOINT_TOP - 0.02, JOINT_COLOR, Enum.Material.SmoothPlastic)
	end
end

-- 5-2. 돌
local stones = Instance.new("Folder")
stones.Name = "Stones"
stones.Parent = paths
local function stoneTop()
	return PAVE_TOP + rand(-0.03, 0.03) -- 돌마다 아주 조금씩 다르게 (걸리지 않을 만큼)
end
-- 원 둘레 줄 [r0, r1]을 돌로 채운다 (돌이 서로·옆 줄과 겹치지 않게 귀퉁이까지 맞춘다)
local function ringRow(r0, r1, name)
	local inner = r0 + JOINT / 2
	local outer = r1 - JOINT / 2
	if outer - inner < 0.6 then
		return
	end
	local count = math.max(6, math.floor(2 * math.pi * (r0 + r1) / 2 / STONE + 0.5))
	local weights, sum = {}, 0
	for i = 1, count do
		weights[i] = rand(0.75, 1.25)
		sum += weights[i]
	end
	local a = rand(0, math.pi * 2)
	for i = 1, count do
		local span = weights[i] / sum * math.pi * 2
		local h = inner * math.tan(span / 2) - JOINT / 2 -- 반 길이: 안쪽 귀퉁이가 이웃 돌과 안 겹치게
		if h > 0.3 then
			local depth = math.sqrt(math.max(outer * outer - h * h, 0)) - inner -- 바깥 귀퉁이가 바깥 줄과 안 겹치게
			if depth > 0.4 then
				local mid = a + span / 2
				local c = inner + depth / 2
				-- 너비 = 반지름 방향, 길이 = 둘레 방향
				box(name, stones, center + dirOf(mid) * c, Vector3.new(math.cos(mid), 0, math.sin(mid)), depth, h * 2, stoneTop(), pickColor(), STONE_MATERIAL)
			end
		end
		a += span
	end
end
-- 광장: 별 기둥 받침에 가려지는 안쪽은 건너뛰고 가장자리까지 동심원
do
	local r = math.max(0, poleRadius - STONE)
	while r < PLAZA_RADIUS - 0.5 do
		local w = math.min(STONE, PLAZA_RADIUS - r)
		ringRow(r, r + w, "Plaza")
		r += w
	end
end
-- 둘레길: 폭을 돌 크기에 가깝게 나눈 줄
do
	local rows = math.max(1, math.floor(RING_WIDTH / STONE + 0.5))
	for k = 0, rows - 1 do
		ringRow(rIn + k * RING_WIDTH / rows, rIn + (k + 1) * RING_WIDTH / rows, "Ring")
	end
end
-- 곧은 길: 줄마다 광장·둘레길과 겹치지 않는 구간에 돌을 엇갈려 놓는다
local function allowed(s, l0, l1, keepOut)
	-- keepOut: 광장 반지름, 둘레길 안·밖 반지름에 더할 여유
	local lmin = if l0 <= 0 and l1 >= 0 then 0 else math.min(math.abs(l0), math.abs(l1))
	local lmax = math.max(math.abs(l0), math.abs(l1))
	local function reach(radius, l)
		return math.sqrt(math.max(radius * radius - l * l, 0))
	end
	local list = {}
	local plazaOut = if s.link then -math.huge else reach(PLAZA_RADIUS + keepOut.plaza, lmin)
	local ringIn = reach(rIn - keepOut.ring, lmax)
	if rIn - keepOut.ring <= lmax then
		ringIn = -math.huge
	end
	local ringOut = reach(rOut + keepOut.ring, lmin)
	local a, b = math.max(s.t0, plazaOut), math.min(s.t1, ringIn)
	if b - a > 0.6 then
		table.insert(list, { a, b })
	end
	a, b = math.max(s.t0, ringOut, plazaOut), s.t1
	if b - a > 0.6 then
		table.insert(list, { a, b })
	end
	return list
end
for _, s in straights do
	local side = Vector3.new(-s.d.Z, 0, s.d.X)
	local rows = math.max(1, math.floor(s.w / STONE + 0.5))
	local rowW = s.w / rows
	for k = 0, rows - 1 do
		local l0 = s.off - s.w / 2 + k * rowW
		local l1 = l0 + rowW
		local stagger = if k % 2 == 0 then 0 else STONE / 2
		for _, span in allowed(s, l0, l1, { plaza = JOINT / 2, ring = JOINT / 2 }) do
			local t = span[1]
			local first = true
			while t < span[2] - 0.3 do
				local len = STONE * rand(0.8, 1.2)
				if first then
					len = math.max(0.8, len - stagger)
					first = false
				end
				local t2 = math.min(t + len, span[2])
				if span[2] - t2 < 0.8 then
					t2 = span[2] -- 끝에 너무 짧은 조각이 남지 않게
				end
				local mid = center + s.d * ((t + t2) / 2) + side * ((l0 + l1) / 2)
				box(s.name, stones, mid, s.d, rowW - JOINT, t2 - t - JOINT, stoneTop(), pickColor(), STONE_MATERIAL)
				t = t2
			end
		end
	end
end

-- 5-3. 경계 블럭: 길 바깥 가장자리. 다른 길이 이어지는 곳과 가로등 자리는 비운다
local curbs = Instance.new("Folder")
curbs.Name = "Curbs"
curbs.Parent = paths
local curbCount = 0
local function curbOk(p, own)
	for _, s in straights do
		if s ~= own and inStraight(s, p, 0.1) then
			return false
		end
	end
	return not hitsObstacle(p, 0.2) and not onPad(p, 0.5)
end
local function curbRing(r0, r1)
	local n = math.floor(2 * math.pi * (r0 + r1) / 2 / STONE + 0.5)
	local span = math.pi * 2 / n
	local h = r0 * math.tan(span / 2) - 0.08
	local depth = math.sqrt(r1 * r1 - h * h) - r0
	for i = 1, n do
		local a = (i - 0.5) * span
		local c = r0 + depth / 2
		local p = center + dirOf(a) * c
		local ok = curbOk(p, nil)
		-- 귀퉁이도 확인 (이어지는 길 가장자리에 걸치지 않게)
		local t = Vector3.new(math.cos(a), 0, math.sin(a))
		ok = ok and curbOk(p + t * h, nil) and curbOk(p - t * h, nil)
		if ok then
			box("Curb", curbs, p, t, depth, h * 2, CURB_TOP, CURB_COLOR, STONE_MATERIAL)
			curbCount += 1
		end
	end
end
curbRing(PLAZA_RADIUS, PLAZA_RADIUS + CURB_WIDTH)
curbRing(rIn - CURB_WIDTH, rIn)
curbRing(rOut, rOut + CURB_WIDTH)
for _, s in straights do
	local side = Vector3.new(-s.d.Z, 0, s.d.X)
	for _, sign in { -1, 1 } do
		local l0 = if sign > 0 then s.w / 2 else -s.w / 2 - CURB_WIDTH
		local l1 = l0 + CURB_WIDTH
		local lc = (l0 + l1) / 2
		for _, span in allowed(s, s.off + l0, s.off + l1, { plaza = CURB_WIDTH, ring = CURB_WIDTH }) do
			local t = span[1]
			while t < span[2] - 0.3 do
				local t2 = math.min(t + STONE, span[2])
				local mid = center + s.d * ((t + t2) / 2) + side * (s.off + lc)
				if curbOk(mid, s) and not onPond(mid, CURB_WIDTH / 2) then
					box("Curb", curbs, mid, s.d, CURB_WIDTH, t2 - t - 0.08, CURB_TOP, CURB_COLOR, STONE_MATERIAL)
					curbCount += 1
				end
				t = t2
			end
		end
	end
	if s.cap then
		local mid = center + s.d * (s.t1 + CURB_WIDTH / 2) + side * s.off
		box("Curb", curbs, mid, side, CURB_WIDTH, s.w + CURB_WIDTH * 2, CURB_TOP, CURB_COLOR, STONE_MATERIAL)
		curbCount += 1
	end
end

-- 6. 입체 눈 ------------------------------------------------------------------------------
local snowTemplate
do
	local ok, objects = pcall(function()
		if LOAD_ASSET then
			return LOAD_ASSET(SNOW_ASSET)
		end
		return game:GetObjects("rbxassetid://" .. SNOW_ASSET)
	end)
	if ok and objects then
		for _, o in objects do
			local list = o:GetDescendants()
			table.insert(list, 1, o)
			for _, d in list do
				if d:IsA("MeshPart") and not snowTemplate then
					snowTemplate = d:Clone()
				end
			end
		end
	end
	if not snowTemplate then
		warn("눈 언덕 모델(" .. SNOW_ASSET .. ")을 불러오지 못했습니다. 입체 눈 없이 바닥과 길만 깔았습니다.")
	else
		for _, c in snowTemplate:GetChildren() do
			c:Destroy() -- 모델에 딸린 것(스크립트 등)은 쓰지 않는다
		end
	end
end
local snowFolder = Instance.new("Folder")
snowFolder.Name = "MapSnow"
snowFolder:SetAttribute("GroundPaving", true)
snowFolder.Parent = workspace
local snowCounts = { edge = 0, feature = 0, outer = 0 }
local function drift(kind, parent, pos, along, length, width, height)
	if not snowTemplate then
		return
	end
	local m = snowTemplate:Clone()
	m.Name = "Snow"
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CanTouch = false
	m.CastShadow = false
	m.Locked = true
	m.Material = SNOW_MATERIAL
	m.Color = SNOW_COLOR
	m.Size = Vector3.new(width, height, length)
	-- 메시 바닥 = 가운데 - 높이/2. 바닥에 0.05 묻는다
	m.CFrame = CFrame.new(pos.X, FLOOR_Y + height / 2 - 0.05, pos.Z) * CFrame.Angles(0, math.atan2(along.X, along.Z), 0)
	m.Parent = parent
	snowCounts[kind] += 1
end
local function sub(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = snowFolder
	return f
end
local edgeFolder, featureFolder, outerFolder = sub("PathEdge"), sub("Features"), sub("Outer")

-- 6-1. 길 가장자리: 경계 블럭 바깥에 낮게, 안쪽으로 EDGE_COVER만큼 돌을 덮는다
local function edgeDrift(p, along, out)
	if rand() > EDGE_CHANCE then
		return
	end
	local length = rand(5, 9)
	local width = rand(3.4, 4.6)
	local height = rand(EDGE_HEIGHT[1], EDGE_HEIGHT[2])
	-- p: 길(돌) 가장자리. 눈 안쪽 끝이 돌 위 EDGE_COVER에 오게
	local c = p + out * (width / 2 - EDGE_COVER)
	local tip1, tip2 = c + along * (length * 0.45), c - along * (length * 0.45)
	-- 이어지는 다른 길 위로 올라가지 않게, 트리 매트·부스·빙어 존을 덮지 않게
	if paved(c + out * 0.5, 0) or paved(tip1 + out * 0.6, 0) or paved(tip2 + out * 0.6, 0) then
		return
	end
	if onPad(c, width / 2) or hitsObstacle(c, width / 2 - 0.5, true) or onPond(c, width / 2) then
		return
	end
	drift("edge", edgeFolder, c, along, length, width, height)
end
local function edgeCircle(r, out)
	local n = math.floor(2 * math.pi * r / EDGE_SPACING + 0.5)
	local a0 = rand(0, math.pi * 2)
	for i = 1, n do
		local a = a0 + (i - 1 + rand(-0.25, 0.25)) / n * math.pi * 2
		local d = dirOf(a)
		edgeDrift(center + d * r, Vector3.new(math.cos(a), 0, math.sin(a)), d * out)
	end
end
edgeCircle(PLAZA_RADIUS, 1) -- 광장 가장자리(밖으로)
edgeCircle(rIn, -1) -- 둘레길 안쪽(광장 쪽으로)
edgeCircle(rOut, 1) -- 둘레길 바깥(트리 쪽으로)
for _, s in straights do
	local side = Vector3.new(-s.d.Z, 0, s.d.X)
	for _, sign in { -1, 1 } do
		local t = s.t0 + rand(0, EDGE_SPACING)
		while t < s.t1 do
			local p = center + s.d * t + side * (s.off + sign * s.w / 2)
			edgeDrift(p, s.d, side * sign)
			t += EDGE_SPACING * rand(0.8, 1.2)
		end
	end
	if s.cap then
		edgeDrift(center + s.d * s.t1 + side * s.off, side, s.d)
	end
end

-- 6-2. 트리 자리 뒤·옆(정면은 비운다), 가로등 밑, 부스 둘레
local function freeSpot(c, radius)
	return not paved(c, radius * 0.6) and not onPad(c, radius * 0.6) and not hitsObstacle(c, radius * 0.5, true)
end
for _, s in spotList do
	local look = s.CFrame.LookVector
	local front = Vector3.new(look.X, 0, look.Z).Unit
	local right = Vector3.new(-front.Z, 0, front.X)
	for _, deg in { 115, 165, 205, 250 } do
		local a = math.rad(deg + rand(-12, 12))
		local dir = front * math.cos(a) + right * math.sin(a)
		local length, width = rand(7, 11), rand(4, 6)
		local c = Vector3.new(s.CFrame.Position.X, 0, s.CFrame.Position.Z) + dir * (padRadius + width / 2 - 0.6)
		if not paved(c, width / 2) and not hitsObstacle(c, width / 2, true) then
			-- 다른 트리 매트에 걸치면 건너뛴다 (자기 매트 테두리는 살짝 덮어도 된다)
			local clash = false
			for _, o in spotList do
				if o ~= s and (Vector3.new(c.X - o.CFrame.Position.X, 0, c.Z - o.CFrame.Position.Z)).Magnitude < padRadius + width / 2 then
					clash = true
				end
			end
			if not clash then
				drift("feature", featureFolder, c, Vector3.new(-dir.Z, 0, dir.X), length, width, rand(1.2, 2))
			end
		end
	end
end
for _, group in lampGroups do
	for _, a in group.anchors do
		if a.pos ~= center then
			local p = a.pos + Vector3.new(rand(-0.6, 0.6), 0, rand(-0.6, 0.6))
			if not paved(p, 1.2) then
				drift("feature", featureFolder, p, dirOf(rand(0, math.pi * 2)), rand(3.5, 5), rand(3, 4), rand(0.7, 1.1))
			end
		end
	end
end
for _, o in obstacles do
	if o.kind ~= "decor" then
		continue
	end
	local size = math.max(o.hi.X - o.lo.X, o.hi.Z - o.lo.Z)
	if size < 2.5 or size > 40 then
		continue
	end
	local c = Vector3.new((o.lo.X + o.hi.X) / 2, 0, (o.lo.Z + o.hi.Z) / 2)
	for _ = 1, 2 do
		local a = rand(0, math.pi * 2)
		local d = dirOf(a)
		local length, width = rand(4, 7), rand(3, 4.5)
		-- 상자 둘레 바로 바깥
		local reach = math.abs(d.X) * (o.hi.X - o.lo.X) / 2 + math.abs(d.Z) * (o.hi.Z - o.lo.Z) / 2 + width / 2 - 0.4
		local p = c + d * reach
		if freeSpot(p, width) then
			drift("feature", featureFolder, p, Vector3.new(-d.Z, 0, d.X), length, width, rand(0.8, 1.5))
		end
	end
end

-- 6-3. 투명벽 밖: 큰 눈 언덕 (벽 밖 마을 건물·울타리·가로등을 피해서)
do
	local walls = workspace:FindFirstChild("MapWalls")
	local mainC = walls and walls:GetAttribute("MainCenter")
	local mainR = walls and walls:GetAttribute("MainRadius")
	local iceC = walls and walls:GetAttribute("IceFishingCenter")
	local iceR = walls and walls:GetAttribute("IceFishingRadius")
	local village = {}
	local ext = workspace:FindFirstChild("ChristmasVillageExterior", true)
	if ext then
		for _, layer in ext:GetChildren() do
			if layer.Name == "L4_Forest" then
				continue
			end
			for _, m in layer:GetChildren() do
				local lo, hi = bounds(m)
				if lo and not string.find(m.Name, "snow") then
					table.insert(village, { lo = lo, hi = hi })
				end
			end
		end
	end
	if mainC and mainR then
		local placed = 0
		for i = 1, OUTER_MOUNDS * 3 do
			if placed >= OUTER_MOUNDS then
				break
			end
			local a = (i - 1) / (OUTER_MOUNDS * 3) * math.pi * 2 + rand(-0.05, 0.05)
			-- 벽 밖 마을의 거리(벽 + 20~26)와 집(벽 + 58) 사이 빈 눈밭
			local length, width = rand(18, 30), rand(12, 18)
			local r = mainR + 4 + 38 + rand(-4, 4)
			local c = Vector3.new(mainC.X, 0, mainC.Z) + dirOf(a) * r
			local ok = true
			if iceC and iceR and (Vector3.new(c.X - iceC.X, 0, c.Z - iceC.Z)).Magnitude < iceR + 4 + width / 2 + 6 then
				ok = false
			end
			for _, v in village do
				if ok and c.X > v.lo.X - width / 2 and c.X < v.hi.X + width / 2 and c.Z > v.lo.Z - width / 2 and c.Z < v.hi.Z + width / 2 then
					ok = false
				end
			end
			if ok then
				drift("outer", outerFolder, c, Vector3.new(math.cos(a), 0, math.sin(a)), length, width, rand(4, 9))
				placed += 1
			end
		end
	end
end

if recording then
	game:GetService("ChangeHistoryService"):FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(string.format(
	"바닥을 다시 깔았습니다: 기본 바닥 높이 %.2f, 옛 바닥 %d개를 ServerStorage.RemovedOldGround로 옮김\n"
		.. "  내린 것: 트리 자리 %d, 가로등 %d(전구 줄 파트 %d), 부스·장식 %d, 벽 밖 마을 %d (매달린 장식 %d개는 그대로)\n"
		.. "  길: 파트 %d개 (경계 블럭 %d), 둘레길 반지름 %.0f, 포토존 방향 %.0f도\n"
		.. "  입체 눈: 길 가장자리 %d, 트리·가로등·부스 둘레 %d, 벽 밖 %d",
	FLOOR_Y, removed, report.spots, report.lamps, stringMoves, report.decor, report.village, report.kept,
	partCount, curbCount, ringRadius, math.deg(photo) % 360, snowCounts.edge, snowCounts.feature, snowCounts.outer
))
