--!strict
-- 트리 자리(Workspace.PlotSpots)와 매트(Workspace.PlotSpotPads)를 다시 놓는다. 길과 겹치지 않게 한다.
--
-- 사용법: lune run tools/deploy/layout_plot_spots.luau <플레이스.rbxl> <결과.rbxl>
--   deploy.sh에서는 PLOT_LAYOUT=1 tools/deploy/deploy.sh --publish
-- 여러 번 돌려도 같다.
--
-- 하는 일
--   1. 별 기둥 가운데를 원 가운데로, 둘레길 바깥에 COUNT개 자리를 원 둘레에 놓는다.
--   2. 원 둘레를 지나는 길(빙어 체험 존 길, 포토존 길)을 MapPaths의 돌·경계 블럭에서 찾아
--      그 양옆 PATH_CLEAR만큼은 비우고, 나머지 구간에 매트를 고르게 나눠 놓는다.
--   3. 판(PlotSpots)은 PAD × 두께 × PAD로, 앞(노란 띠)이 광장 가운데를 보게 한다. 모자라면 복제하고 남으면 지운다.
--   4. 매트(PlotSpotPads)를 새로 만든다(둥근 흙바닥 + 돌 테두리. TreeService의 SPOT_ 값과 같은 모양).
--   5. 새 매트 안에 들어간 입체 눈(MapSnow)은 지운다.
--   6. 매트가 길·다른 물건과 겹치는지 검사해서, 겹치면 저장하지 않고 멈춘다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local COUNT = 16 -- 자리 수 (Config.SERVER_MAX_PLAYERS와 같게)
local PAD = 36 -- 매트 지름 (판 가로·세로)
local RING_CLEAR = 14 -- 둘레길 바깥 가장자리에서 매트 안쪽 끝까지
local PATH_CLEAR = 10 -- 원 둘레를 지나는 길 가장자리에서 매트 끝까지 (최소)
-- 매트 모양 (src/server/TreeService.luau의 SPOT_ 값과 같게)
local DIRT_COLOR = Color3.fromRGB(110, 78, 52)
local STONE_COLOR = Color3.fromRGB(150, 148, 145)
local RIM_WIDTH = 1.6
local RIM_HEIGHT = 0.7
local SEGMENTS = 28
local DIRT_THICK = 3.4 -- 흙 두께 (윗면은 판 바닥 + 0.15)

local basePath, outPath = process.args[1], process.args[2]
if not (basePath and outPath) then
	print("사용법: lune run tools/deploy/layout_plot_spots.luau <플레이스.rbxl> <결과.rbxl>")
	process.exit(2)
end
local function fail(msg: string)
	print("트리 자리 배치 실패: " .. msg)
	process.exit(1)
end

local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local spots = ws:FindFirstChild("PlotSpots")
local paths = ws:FindFirstChild("MapPaths")
local pole = ws:FindFirstChild("StarPole", true)
if not (spots and paths and pole) then
	fail("Workspace에 PlotSpots·MapPaths·StarPole이 있어야 합니다")
end

-- 파트 바닥 사각형(가로·세로 반 크기)과 위아래
local function footprint(p: any)
	local cf, s = p.CFrame, p.Size
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	local hy = math.abs(r10) * s.X / 2 + math.abs(r11) * s.Y / 2 + math.abs(r12) * s.Z / 2
	return {
		cf = cf,
		hx = s.X / 2,
		hz = s.Z / 2,
		pos = Vector3.new(x, y, z),
		lo = y - hy,
		hi = y + hy,
		-- 기울어진 파트는 바닥 사각형을 넉넉하게 본다
		round = math.abs(r11) < 0.95 and math.sqrt(s.X * s.X + s.Y * s.Y + s.Z * s.Z) / 2 or nil,
	}
end
-- 원(가운데 c, 반지름 r)과 파트 바닥 사각형 사이 거리 (겹치면 0 이하)
local function gapToDisk(f: any, c: any, r: number): number
	if f.round then
		local d = Vector3.new(f.pos.X - c.X, 0, f.pos.Z - c.Z).Magnitude
		return d - f.round - r
	end
	local l = f.cf:PointToObjectSpace(Vector3.new(c.X, f.pos.Y, c.Z))
	local dx = math.max(math.abs(l.X) - f.hx, 0)
	local dz = math.max(math.abs(l.Z) - f.hz, 0)
	return math.sqrt(dx * dx + dz * dz) - r
end

local function boundsCenter(root: any)
	local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, d in list do
		if d:IsA("BasePart") then
			local f = footprint(d)
			local m = math.max(f.hx, f.hz)
			lo = lo:Min(f.pos - Vector3.new(m, 0, m))
			hi = hi:Max(f.pos + Vector3.new(m, 0, m))
		end
	end
	return (lo + hi) / 2, (hi - lo)
end

-- 1. 가운데·반지름 ------------------------------------------------------------------
local mid = boundsCenter(pole)
local center = Vector3.new(mid.X, 0, mid.Z)
local function polar(p: any): (number, number)
	local d = Vector3.new(p.X - center.X, 0, p.Z - center.Z)
	return d.Magnitude, math.atan2(d.X, -d.Z) -- 0 = 가운데에서 -Z 쪽, 시계방향
end

local pathParts = {}
for _, d in paths:GetDescendants() do
	if d:IsA("BasePart") then
		local f = footprint(d)
		f.stone = d:FindFirstAncestor("Joints") == nil
		table.insert(pathParts, f)
	end
end
if #pathParts == 0 then
	fail("MapPaths에 길 파트가 없습니다")
end

-- 둘레길 바깥 가장자리: 가운데에서 가까운 쪽부터 길 파트가 끊기지 않고 이어지는 마지막 반지름
-- (둘레길은 모든 방향에 있다. 방향 36칸 중 30칸 이상에 파트가 있는 반지름까지를 둘레길로 본다)
local ringOuter = 0
for r = 40, 200 do
	local seen = {}
	local n = 0
	for _, f in pathParts do
		local d, a = polar(f.pos)
		if f.stone and math.abs(d - r) < 1.5 then
			local k = math.floor((a % (2 * math.pi)) / (2 * math.pi) * 36)
			if not seen[k] then
				seen[k] = true
				n += 1
			end
		end
	end
	if n >= 30 then
		ringOuter = r
	elseif ringOuter > 0 and r > ringOuter + 4 then
		break
	end
end
if ringOuter == 0 then
	fail("둘레길을 찾지 못했습니다")
end
ringOuter += 1.5 -- 경계 블럭 바깥까지
local radius = ringOuter + RING_CLEAR + PAD / 2

-- 2. 원 둘레를 지나는 길: 매트 띠(radius ± PAD/2) 안에 있는 길 파트의 방향 구간 -------------------
local band = {}
for _, f in pathParts do
	if not f.stone then
		continue -- 줄눈 판은 길이가 길어서 방향을 재기 어렵다. 돌·경계 블럭이 길을 다 덮는다
	end
	local _, ac = polar(f.pos)
	local lo, hi, near, far = 0, 0, math.huge, 0
	for _, o in { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
		local q = f.cf:PointToWorldSpace(Vector3.new(o[1] * f.hx, 0, o[2] * f.hz))
		local d, a = polar(q)
		local da = (a - ac + math.pi) % (2 * math.pi) - math.pi
		lo, hi = math.min(lo, da), math.max(hi, da)
		near, far = math.min(near, d), math.max(far, d)
	end
	if far > radius - PAD / 2 - PATH_CLEAR and near < radius + PAD / 2 + PATH_CLEAR then
		table.insert(band, { a = (ac + lo) % (2 * math.pi), w = hi - lo })
	end
end
if #band == 0 then
	fail("매트 띠를 지나는 길이 없습니다 (빙어 체험 존 길·포토존 길을 찾지 못함)")
end
table.sort(band, function(x, y)
	return x.a < y.a
end)
-- 이어진 것끼리 묶는다
local blocks = {}
for _, b in band do
	local last = blocks[#blocks]
	if last and b.a <= last.hi + math.rad(2) then
		last.hi = math.max(last.hi, b.a + b.w)
	else
		table.insert(blocks, { lo = b.a, hi = b.a + b.w })
	end
end
-- 0도를 넘어 이어진 구간
if #blocks > 1 and blocks[1].lo + 2 * math.pi <= blocks[#blocks].hi + math.rad(2) then
	blocks[#blocks].hi = blocks[1].hi + 2 * math.pi
	table.remove(blocks, 1)
end
for _, b in blocks do
	print(string.format("[길] %.1f도 ~ %.1f도 (가운데 %.1f도)", math.deg(b.lo) % 360, math.deg(b.hi) % 360,
		math.deg((b.lo + b.hi) / 2) % 360))
end

-- 빈 구간(길 사이)과 그 길이(스터드, 매트 원 위)
local free = {}
for i, b in blocks do
	local nextB = blocks[i % #blocks + 1]
	local startA = b.hi + PATH_CLEAR / radius
	local endA = nextB.lo + (if i == #blocks then 2 * math.pi else 0) - PATH_CLEAR / radius
	table.insert(free, { a = startA, len = (endA - startA) * radius, n = 0 })
end

-- 자리 수 나누기: 매트 사이 틈이 가장 좁은 구간에 하나씩 더 준다 (각 구간은 양 끝에 매트를 붙인다)
local function innerGap(fr: any, n: number): number
	if n <= 1 then
		return math.huge
	end
	return (fr.len - n * PAD) / (n - 1)
end
for _, fr in free do
	if fr.len >= PAD then
		fr.n = 1
	end
end
local placed = 0
for _, fr in free do
	placed += fr.n
end
while placed < COUNT do
	local best, bestGap = nil, -math.huge
	for _, fr in free do
		local g = innerGap(fr, fr.n + 1)
		if g > bestGap then
			best, bestGap = fr, g
		end
	end
	if not best or bestGap < 6 then
		fail(string.format("매트 %d개가 들어갈 자리가 없습니다 (PAD %d, 반지름 %.0f)", COUNT, PAD, radius))
	end
	best.n += 1
	placed += 1
end

-- 자리 각도: 포토존 길(가장 넓은 빈 구간이 끝나는 길이 아니라, 원래 1번 자리처럼 포토존 오른쪽부터) 번호를 매긴다
-- 포토존 길 = 둘레 밖으로 가장 멀리 나가지 않는 짧은 갈래. 빙어 체험 존 길은 벽 밖까지 나간다
local function reach(b: any): number
	local far = 0
	for _, f in pathParts do
		local d, a = polar(f.pos)
		if not f.stone then
			continue
		end
		a %= 2 * math.pi
		local inBlock = (a >= b.lo and a <= b.hi) or (a + 2 * math.pi >= b.lo and a + 2 * math.pi <= b.hi)
		if inBlock and d > far then
			far = d
		end
	end
	return far
end
local photoIndex, shortest = 1, math.huge
for i, b in blocks do
	local r = reach(b)
	if r < shortest then
		photoIndex, shortest = i, r
	end
end
local angles = {}
for k = 0, #free - 1 do
	local fr = free[(photoIndex - 1 + k) % #free + 1]
	local step = if fr.n > 1 then (fr.len - PAD) / (fr.n - 1) else 0
	local first = fr.a + (if fr.n > 1 then PAD / 2 else fr.len / 2) / radius
	for j = 0, fr.n - 1 do
		table.insert(angles, first + j * step / radius)
	end
	print(string.format("[구간] %.1f도부터 %.0f스터드: 매트 %d개, 사이 틈 %.1f", math.deg(fr.a) % 360, fr.len, fr.n,
		if fr.n > 1 then step - PAD else 0))
end

-- 3. 판 ------------------------------------------------------------------------------
local parts = {}
local bottomY = math.huge
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(parts, p)
		bottomY = math.min(bottomY, p.CFrame.Position.Y - p.Size.Y / 2)
	end
end
if #parts == 0 then
	fail("PlotSpots 안에 판이 하나는 있어야 합니다")
end
table.sort(parts, function(a, b)
	return (tonumber(a.Name) or math.huge) < (tonumber(b.Name) or math.huge)
end)
local thickness = parts[1].Size.Y
local oldSpots = {}
for _, p in parts do
	table.insert(oldSpots, { pos = p.CFrame.Position, r = math.min(p.Size.X, p.Size.Z) / 2 })
end
local spotCFrames = {}
for i = 1, COUNT do
	local p = parts[i]
	if not p then
		p = parts[1]:Clone()
		p.Parent = spots
	end
	p.Name = tostring(i)
	p.Size = Vector3.new(PAD, thickness, PAD)
	local a = angles[i]
	local pos = Vector3.new(center.X + math.sin(a) * radius, bottomY + thickness / 2, center.Z - math.cos(a) * radius)
	p.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z)) -- 앞이 광장 가운데를 보게
	local edge = p:FindFirstChild("FrontEdge")
	if edge and edge:IsA("BasePart") then
		local old = parts[1].CFrame:ToObjectSpace(edge.CFrame)
		edge.CFrame = p.CFrame * CFrame.new(0, old.Position.Y, -PAD / 2 + 2.5)
	end
	spotCFrames[i] = p.CFrame
end
for i = COUNT + 1, #parts do
	parts[i]:Destroy()
end

-- 4. 매트 ----------------------------------------------------------------------------
for _, name in { "PlotSpotPads", "PlotSpotPadsPreview" } do
	local old = ws:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
local folder = Instance.new("Folder")
folder.Name = "PlotSpotPads"
for i = 1, COUNT do
	local base = spotCFrames[i] * CFrame.new(0, -thickness / 2, 0)
	local model = Instance.new("Model")
	model.Name = "Spot" .. i
	local function part(props: { [string]: any })
		local q = Instance.new("Part")
		q.Anchored = true
		q.CanCollide = true
		q.CanQuery = false
		q.CanTouch = false
		q.CastShadow = false
		q.TopSurface = Enum.SurfaceType.Smooth
		q.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in props do
			(q :: any)[k] = v
		end
		q.Parent = model
	end
	part({
		Name = "Dirt",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Ground,
		Color = DIRT_COLOR,
		Size = Vector3.new(DIRT_THICK, PAD - RIM_WIDTH, PAD - RIM_WIDTH),
		CFrame = base * CFrame.new(0, 0.15 - DIRT_THICK / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
	})
	local r = PAD / 2 - RIM_WIDTH / 2
	local length = 2 * (r + RIM_WIDTH / 2) * math.tan(math.pi / SEGMENTS) + 0.1
	local rimHeight = DIRT_THICK + RIM_HEIGHT
	for k = 1, SEGMENTS do
		local a = (k - 1) / SEGMENTS * math.pi * 2
		local pos = base * CFrame.new(math.sin(a) * r, 0.15 + RIM_HEIGHT - rimHeight / 2, -math.cos(a) * r)
		part({
			Name = "Rim" .. k,
			Material = Enum.Material.Slate,
			Color = STONE_COLOR,
			Size = Vector3.new(length, rimHeight, RIM_WIDTH),
			CFrame = CFrame.lookAt(pos.Position, base.Position + Vector3.new(0, pos.Y - base.Y, 0)),
		})
	end
	model.Parent = folder
end
folder.Parent = ws

-- 5. 입체 눈: 옛 매트 둘레 눈은 지우고 새 매트 뒤·옆에 다시 놓는다. 새 매트 안에 들어간 눈도 지운다 ------------
-- (ground_paving.lua "6-2. 트리 자리 뒤·옆"과 같은 모양)
local seed = 1221
local function rand(a: number, b: number): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return a + (b - a) * seed / 2147483648
end
local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local removedSnow, addedSnow = 0, 0
local snow = ws:FindFirstChild("MapSnow")
local features = snow and snow:FindFirstChild("Features")
local template
if snow then
	for _, d in snow:GetDescendants() do
		if not (d:IsA("BasePart") and d.Parent) then
			continue
		end
		local f = footprint(d)
		local gone = false
		for i = 1, COUNT do
			local c = spotCFrames[i].Position
			if (flat(f.pos) - flat(c)).Magnitude < PAD / 2 + math.min(f.hx, f.hz) * 0.5 then
				gone = true
				break
			end
		end
		if not gone and features and d:IsDescendantOf(features) then
			for _, o in oldSpots do
				if math.abs((flat(f.pos) - flat(o.pos)).Magnitude - o.r) < 6 then
					gone = true -- 옛 매트 둘레에 붙여 놓았던 눈
					break
				end
			end
		end
		if gone then
			if not template and d:IsA("MeshPart") then
				template = d:Clone()
			end
			d:Destroy()
			removedSnow += 1
		end
	end
end
if features and template then
	local floorY = bottomY - 0.25 -- 바닥(Baseplate) 윗면. 판 바닥은 바닥 + 0.25
	for i = 1, COUNT do
		local cf = spotCFrames[i]
		local front = flat(cf.LookVector).Unit
		local right = Vector3.new(-front.Z, 0, front.X)
		for _, deg in { 115, 165, 205, 250 } do
			local a = math.rad(deg + rand(-12, 12))
			local dir = front * math.cos(a) + right * math.sin(a)
			local length, width, height = rand(7, 11), rand(4, 6), rand(1.2, 2)
			local c = flat(cf.Position) + dir * (PAD / 2 + width / 2 - 0.6)
			local ok = true
			for j = 1, COUNT do
				if j ~= i and (c - flat(spotCFrames[j].Position)).Magnitude < PAD / 2 + width / 2 then
					ok = false
				end
			end
			for _, f in pathParts do
				if ok and gapToDisk(f, c, width / 2) < 0 then
					ok = false
				end
			end
			if ok then
				local m = template:Clone()
				m.Size = Vector3.new(width, height, length)
				local along = Vector3.new(-dir.Z, 0, dir.X)
				m.CFrame = CFrame.new(c.X, floorY + height / 2 - 0.05, c.Z) * CFrame.Angles(0, math.atan2(along.X, along.Z), 0)
				m.Parent = features
				addedSnow += 1
			end
		end
	end
end

-- 6. 겹침 검사 --------------------------------------------------------------------------
-- 길: 매트 가장자리에서 PATH_CLEAR - 0.5 안에 길 파트가 없어야 한다
local worst = math.huge
for _, f in pathParts do
	for i = 1, COUNT do
		local g = gapToDisk(f, spotCFrames[i].Position, PAD / 2)
		worst = math.min(worst, g)
	end
end
if worst < math.min(PATH_CLEAR, RING_CLEAR) - 0.5 then
	fail(string.format("매트가 길과 너무 가깝습니다 (가장 가까운 거리 %.1f)", worst))
end
-- 매트끼리
local minPair = math.huge
for i = 1, COUNT do
	for j = i + 1, COUNT do
		local d = (spotCFrames[i].Position - spotCFrames[j].Position).Magnitude - PAD
		minPair = math.min(minPair, d)
	end
end
if minPair < 4 then
	fail(string.format("매트끼리 너무 가깝습니다 (%.1f)", minPair))
end
-- 다른 물건: 바닥 위로 솟은 파트가 매트 안에 있으면 안 된다
local SKIP = { Camera = true, Terrain = true, Baseplate = true, PlotSpots = true, PlotSpotPads = true, MapSnow = true,
	MapPaths = true, TreeTemplate = true }
local hits = {}
for _, top in ws:GetChildren() do
	if SKIP[top.Name] then
		continue
	end
	local list = top:GetDescendants()
	table.insert(list, top)
	for _, d in list do
		if d:IsA("BasePart") then
			local ok, f = pcall(footprint, d)
			if not ok or f.hi < 0.6 or f.lo > 30 then
				continue -- 바닥에 깔린 것, 높이 매달린 것은 상관없다
			end
			for i = 1, COUNT do
				if gapToDisk(f, spotCFrames[i].Position, PAD / 2) < 0 then
					table.insert(hits, string.format("%s (자리 %d)", d:GetFullName(), i))
					break
				end
			end
		end
	end
end
if #hits > 0 then
	for i = 1, math.min(#hits, 20) do
		print("  겹침: " .. hits[i])
	end
	fail(string.format("매트와 겹치는 물건이 %d개 있습니다", #hits))
end

fs.writeFile(outPath, roblox.serializePlace(game))
print(string.format(
	"[트리 자리] %d개, 매트 지름 %d, 반지름 %.1f (가운데 %.1f, %.1f), 둘레길 바깥 %.1f, 길까지 가장 가까운 거리 %.1f, 매트 사이 가장 좁은 틈 %.1f, 지운 눈 %d, 새로 놓은 눈 %d",
	COUNT, PAD, radius, center.X, center.Z, ringOuter, worst, minPair, removedSnow, addedSnow))
