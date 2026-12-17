-- 투명벽 바깥 크리스마스 마을 (외곽 경관). docs/MAP.md "2-3. 투명벽 바깥 마을" 참고.
-- Creator Store 무료 에셋을 불러와 스크립트·효과를 모두 지우고(검수), 큰 원 + 빙어 체험 존 작은 원 바깥에 4겹으로 배치한다.
--   L1 벽 바로 바깥: 눈 언덕, 바위, 눈 덤불, 선물 더미
--   L2: 가로등, 울타리, 소나무 몇 그루, 장작·썰매(빙어 체험 존 쪽)
--   L3: 유럽풍 집·상점(큰 원), 눈 덮인 산장(작은 원), 풍차·시계탑(랜드마크)
--   L4: 촘촘한 소나무 숲, 멀리 설산
-- 먼저 tools/studio/walls_round.lua로 투명벽을 세운 뒤 실행한다(MapWalls 속성에서 두 원을 읽는다).
-- Play를 멈춘 상태에서 View -> Command Bar에 붙여 넣고 Enter. 다시 실행하면 MapDecor.ChristmasVillageExterior를 지우고 똑같이 다시 만든다(SEED가 같으면 배치도 같다).

local SEED = 20261217 -- 바꾸면 나무·바위 위치가 달라진다
local RECOLOR_BASEPLATE = true -- 맵 끝 회색 Baseplate를 눈색으로 (원래 색은 속성 OriginalColor에 남긴다)
local CUSP_CLEAR = 45 -- 두 원이 만나는 입구 바깥 모서리에서 이 거리 안에는 건물·큰 물건을 두지 않는다
local REMOVE_OLD_ROCKS = true -- 예전부터 맵에 있던 바위(이름에 rock)를 ServerStorage.RemovedMapRocks로 옮긴다
local REMOVE_OLD_OUTSIDE = true -- 예전에 벽 바깥에 넣어 둔 장식(빙산·집·나무 등)을 ServerStorage.RemovedMapDecor로 옮긴다
local FOREST_ROWS = 6 -- 건물 뒤 숲 줄 수(최대 6). 휴대폰에서 무거우면 4로 줄인다 (숲 나무 약 30% 감소)

-- 에셋 (Creator Store 무료 모델, 실제 받아서 확인한 ID). front: 모델의 정면이 원래 바라보는 축
local A = {
	houseTimber = { id = 135724387578473, front = "+Z", scale = 1.0, lights = 1 }, -- Medieval House (반목조 2동 연립)
	houseTall = { id = 110116692194607, front = "-Z", scale = 1.0, lights = 1 }, -- Medieval House 2 Stone (반목조 3층)
	houseGerman = { id = 116646893069812, front = "-Z", scale = 1.0, lights = 1 }, -- German Haus (독일풍 목조)
	houseMedieval = { id = 98893909113449, front = "-Z", scale = 1.0, lights = 0 }, -- Medieval house 1
	shop = { id = 8252600452, front = "+X", scale = 0.62, lights = 0 }, -- Christmas Shop (붉은 상점)
	cabinLog = { id = 124566818623975, front = "-Z", scale = 0.9, lights = 1 }, -- Winter House Cozy (통나무 산장)
	cabinSnow = { id = 131892977257526, front = "+Z", scale = 0.85, lights = 1 }, -- Winter house Snowflake (눈 덮인 산장)
	windmill = { id = 895471822, front = "+Z", scale = 1.7, lights = 0 }, -- Windmill (풍차)
	clockTower = { id = 7022675655, front = "-Z", scale = 0.75, lights = 0 }, -- Medieval clock tower (시계탑)
	pine = { id = 8923797125, front = "-Z", scale = 1.0, lights = 0 }, -- SnowyPineTree (눈 덮인 소나무, 메시)
	pineLarge = { id = 80528888387639, front = "-Z", scale = 3.2, lights = 0 }, -- Winter Tree Large (큰 소나무, 메시)
	rock = { id = 136263529375244, front = "-Z", scale = 4.0, lights = 0 }, -- Snowy Rock (눈 덮인 바위)
	snowMound = { id = 15353654638, front = "-Z", scale = 1.1, lights = 0 }, -- snow (눈 언덕)
	snowBush = { id = 8569105130, front = "-Z", scale = 1.3, lights = 0 }, -- Snow Bush (눈 덤불)
	gifts = { id = 88236659444785, front = "-Z", scale = 1.6, lights = 0 }, -- Pile of Gifts (선물 더미)
	lamp = { id = 14984686584, front = "-Z", scale = 1.0, lights = 1 }, -- Street lamp (빈티지 가로등)
	fence = { id = 15813914465, front = "-Z", scale = 1.0, lights = 0 }, -- Snowy fence (눈 쌓인 나무 울타리)
	firewood = { id = 13032691488, front = "-Z", scale = 1.6, lights = 0 }, -- Prop Firewood Log Holder (장작 더미)
	sled = { id = 87203767962342, front = "-Z", scale = 2.5, lights = 0 }, -- Snow Sled (썰매)
	mountain = { id = 15173362991, front = "-Z", scale = 1.0, lights = 0 }, -- Low Poly Mountain (설산 배경)
}

-- 0. 두 원 읽기 -------------------------------------------------------------
local walls = workspace:FindFirstChild("MapWalls")
local mainCenter = walls and walls:GetAttribute("MainCenter")
local mainR = walls and walls:GetAttribute("MainRadius")
local iceCenter = walls and walls:GetAttribute("IceFishingCenter")
local iceR = walls and walls:GetAttribute("IceFishingRadius")
if not (mainCenter and mainR and iceCenter and iceR) then
	error("MapWalls에 원 정보가 없습니다. tools/studio/walls_round.lua를 먼저 실행해 주세요.")
end
local WALL = 4 -- 벽 두께: 벽 바깥 면 = 반지름 + 4
local circles = {
	{ name = "village", x = mainCenter.X, z = mainCenter.Z, r = mainR + WALL },
	{ name = "ice", x = iceCenter.X, z = iceCenter.Z, r = iceR + WALL },
}

-- 0. 예전 맵 바위 치우기: 지우지 않고 ServerStorage.RemovedMapRocks로 옮긴다 (되돌릴 때 다시 Workspace로) ----
if REMOVE_OLD_ROCKS then
	local keep = { ChristmasVillageExterior = true, IceFishingZone = true, MapWalls = true }
	local store = game:GetService("ServerStorage"):FindFirstChild("RemovedMapRocks")
	if not store then
		store = Instance.new("Folder")
		store.Name = "RemovedMapRocks"
		store.Parent = game:GetService("ServerStorage")
	end
	local moved = {}
	for _, d in workspace:GetDescendants() do
		if (d:IsA("BasePart") or d:IsA("Model")) and string.find(string.lower(d.Name), "rock") then
			local skip = false
			local a = d.Parent
			while a and a ~= workspace do
				if keep[a.Name] or string.find(string.lower(a.Name), "rock") then
					skip = true
				end
				a = a.Parent
			end
			if not skip then
				table.insert(moved, d)
			end
		end
	end
	for _, d in moved do
		d:SetAttribute("OriginalParent", d.Parent:GetFullName())
		d.Parent = store
	end
	print(string.format("예전 바위 %d개를 ServerStorage.RemovedMapRocks로 옮겼습니다.", #moved))
end

-- 0-b. 예전에 벽 바깥에 직접 넣어 둔 장식(빙산, 집, 나무 등) 치우기: ServerStorage.RemovedMapDecor로 옮긴다 ----
-- 게임에 쓰이는 폴더(KEEP_OUTSIDE)는 건드리지 않는다. 그 밖의 Workspace 물체는 가운데가 벽 바깥이면 옮긴다.
-- 폴더(예: naturedeco)는 폴더째가 아니라 안의 물체를 하나씩 본다(벽 안 잔디 같은 건 남는다)
if REMOVE_OLD_OUTSIDE then
	local KEEP_OUTSIDE = {
		Terrain = true, Camera = true, Baseplate = true, MapWalls = true, Walls = true, MapPaths = true,
		MapLamps = true, PlotSpots = true, PlotSpotPads = true, IceFishingZone = true, MapDecor = true,
		SpawnLocation = true, TreeTemplate = true, DecorationPreview = true,
	}
	local store = game:GetService("ServerStorage"):FindFirstChild("RemovedMapDecor")
	if not store then
		store = Instance.new("Folder")
		store.Name = "RemovedMapDecor"
		store.Parent = game:GetService("ServerStorage")
	end
	local function centerOf(obj)
		local mn, mx
		local list = obj:GetDescendants()
		table.insert(list, obj)
		for _, d in list do
			if d:IsA("BasePart") then
				local p, h = d.CFrame.Position, d.Size / 2
				mn = mn and Vector3.new(math.min(mn.X, p.X - h.X), 0, math.min(mn.Z, p.Z - h.Z)) or Vector3.new(p.X - h.X, 0, p.Z - h.Z)
				mx = mx and Vector3.new(math.max(mx.X, p.X + h.X), 0, math.max(mx.Z, p.Z + h.Z)) or Vector3.new(p.X + h.X, 0, p.Z + h.Z)
			end
		end
		return mn and (mn + mx) / 2
	end
	local function outsideWalls(p)
		for _, c in circles do
			if (p.X - c.x) ^ 2 + (p.Z - c.z) ^ 2 < c.r ^ 2 then
				return false
			end
		end
		return true
	end
	local moved = {}
	local function check(obj)
		local ctr = centerOf(obj)
		if ctr and outsideWalls(ctr) then
			table.insert(moved, obj)
		end
	end
	for _, top in workspace:GetChildren() do
		if not KEEP_OUTSIDE[top.Name] and not top:IsA("Terrain") and not top:IsA("Camera") then
			if top:IsA("Folder") then
				for _, child in top:GetChildren() do
					check(child)
				end
			else
				check(top)
			end
		end
	end
	local names = {}
	for _, d in moved do
		d:SetAttribute("OriginalParent", d.Parent:GetFullName())
		d.Parent = store
		table.insert(names, d.Name)
	end
	print(string.format("벽 바깥 예전 장식 %d개를 ServerStorage.RemovedMapDecor로 옮겼습니다: %s", #moved, table.concat(names, ", ")))
end

-- 결정적 난수 (Studio·다른 실행기에서 같은 결과)
local seed = SEED
local function rand()
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end
local function rr(a, b)
	return a + (b - a) * rand()
end

-- 바닥 높이
local rayParams = nil
if RaycastParams then
	rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	local list = { workspace.Terrain }
	if workspace:FindFirstChild("Baseplate") then
		table.insert(list, workspace.Baseplate)
	end
	rayParams.FilterDescendantsInstances = list
end
local function groundAt(x, z)
	if rayParams then
		local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), rayParams)
		if hit then
			return hit.Position.Y
		end
		return 0
	end
	-- Studio 밖(검수 도구)에서 돌릴 때: 눈 바닥 메시 위면 1.5, 아니면 Baseplate 윗면 0
	local base = workspace:FindFirstChild("Baseplate")
	if base then
		for _, g in base:GetChildren() do
			if g:IsA("BasePart") and g.Name ~= "Baseplate" then
				local l = g.CFrame:PointToObjectSpace(Vector3.new(x, g.CFrame.Position.Y, z))
				if math.abs(l.X) <= g.Size.X / 2 and math.abs(l.Z) <= g.Size.Z / 2 then
					return 1.5
				end
			end
		end
	end
	return 0
end

-- 1. 에셋 불러오기 + 검수 -----------------------------------------------------
local REMOVE = {
	"LuaSourceContainer", "ParticleEmitter", "Smoke", "Fire", "Sparkles", "Sound", "Beam", "Trail",
	"Humanoid", "Camera", "ClickDetector", "ProximityPrompt", "Tool", "Explosion", "BodyMover", "Constraint",
}
local report = {}
local function loadAsset(id)
	if LOAD_ASSET then -- 검수 도구가 내려받은 파일을 넣어 줄 때
		return LOAD_ASSET(id)
	end
	return game:GetObjects("rbxassetid://" .. id)
end

local function prepare(key, a)
	local ok, objects = pcall(loadAsset, a.id)
	if not ok or not objects or #objects == 0 then
		warn("불러오지 못했습니다:", key, a.id, objects)
		return nil
	end
	local model = Instance.new("Model")
	model.Name = key
	for _, o in objects do
		o.Parent = model
	end
	local removed, scripts, lightsKept, lightsRemoved = 0, 0, 0, 0
	-- 먼저 지울 것을 모두 모은 뒤 지운다 (스크립트가 숨어 있던 상위 객체까지 통째로)
	local kills = {}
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
		removed += 1
		d.Parent = nil
	end
	for _, d in kills do
		d:Destroy()
	end
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			if lightsKept < a.lights then
				lightsKept += 1
				d.Shadows = false
				d.Range = math.min(d.Range, 18)
			else
				lightsRemoved += 1
				d:Destroy()
			end
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Locked = true
		end
	end
	-- 바닥 가운데 기준점, 정면을 -Z로 돌리는 회전
	local mn = Vector3.new(1e9, 1e9, 1e9)
	local mx = Vector3.new(-1e9, -1e9, -1e9)
	local parts = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			for _, sx in { -0.5, 0.5 } do
				for _, sy in { -0.5, 0.5 } do
					for _, sz in { -0.5, 0.5 } do
						local p = d.CFrame * Vector3.new(d.Size.X * sx, d.Size.Y * sy, d.Size.Z * sz)
						mn = Vector3.new(math.min(mn.X, p.X), math.min(mn.Y, p.Y), math.min(mn.Z, p.Z))
						mx = Vector3.new(math.max(mx.X, p.X), math.max(mx.Y, p.Y), math.max(mx.Z, p.Z))
					end
				end
			end
		end
	end
	if parts == 0 then
		warn("파트가 없습니다:", key, a.id)
		return nil
	end
	local turn = ({ ["-Z"] = 0, ["+Z"] = math.pi, ["+X"] = math.pi / 2, ["-X"] = -math.pi / 2 })[a.front]
	local size = (mx - mn) * a.scale
	local width, depth = size.X, size.Z
	if a.front == "+X" or a.front == "-X" then
		width, depth = size.Z, size.X
	end
	table.insert(report, string.format("%s(%d): 스크립트 %d개, 효과 %d개 지움, 불빛 %d개 남김 %d개 지움, 파트 %d", key, a.id, scripts, removed, lightsKept, lightsRemoved, parts))
	return {
		key = key, model = model, base = Vector3.new((mn.X + mx.X) / 2, mn.Y, (mn.Z + mx.Z) / 2),
		rot = CFrame.Angles(0, turn, 0), scale = a.scale, width = width, depth = depth, height = size.Y, parts = parts,
	}
end

local T = {}
for key, a in A do
	T[key] = prepare(key, a)
end

-- 2. 배치 도구 --------------------------------------------------------------
local old = workspace:FindFirstChild("MapDecor") and workspace.MapDecor:FindFirstChild("ChristmasVillageExterior")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "ChristmasVillageExterior"
local layers = {}
for _, n in { "L1_Ground", "L2_Street", "L3_Buildings", "L4_Forest" } do
	local f = Instance.new("Folder")
	f.Name = n
	f.Parent = root
	layers[n] = f
end
local placedParts = 0

-- pos: 바닥 점, face: 정면이 볼 방향(수평), extraScale: 에셋 scale에 곱함
local function place(key, layer, pos, face, extraScale, yaw)
	local t = T[key]
	if not t then
		return nil
	end
	local s = t.scale * (extraScale or 1)
	local m = t.model:Clone()
	local final = CFrame.lookAt(pos, pos + face) * CFrame.Angles(0, yaw or 0, 0) * t.rot
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local rel = CFrame.new(-t.base) * d.CFrame
			d.Size = d.Size * s
			d.CFrame = final * (CFrame.new(rel.Position * s) * (rel - rel.Position))
			placedParts += 1
		elseif d:IsA("SpecialMesh") then
			if d.MeshType == Enum.MeshType.FileMesh then
				d.Scale = d.Scale * s
			end
		elseif d:IsA("Texture") then
			d.StudsPerTileU = d.StudsPerTileU * s
			d.StudsPerTileV = d.StudsPerTileV * s
		elseif d:IsA("Attachment") then
			d.CFrame = CFrame.new(d.CFrame.Position * s) * (d.CFrame - d.CFrame.Position)
		elseif d:IsA("Light") then
			d.Range = math.min(d.Range * s, 24)
		end
	end
	m.Parent = layers[layer]
	return m
end

-- 바깥 거리: 두 원(벽 바깥 면) 중 가까운 쪽까지. 0보다 작으면 벽 안
local function outside(x, z)
	local best = math.huge
	for _, c in circles do
		best = math.min(best, math.sqrt((x - c.x) ^ 2 + (z - c.z) ^ 2) - c.r)
	end
	return best
end
-- 두 원이 만나는 바깥 모서리(입구 양쪽)
local cusps = {}
do
	local c0, c1 = circles[1], circles[2]
	local dx, dz = c1.x - c0.x, c1.z - c0.z
	local dist = math.sqrt(dx * dx + dz * dz)
	local a = (c0.r ^ 2 - c1.r ^ 2 + dist ^ 2) / (2 * dist)
	local h = math.sqrt(math.max(0, c0.r ^ 2 - a ^ 2))
	local mxp, mzp = c0.x + dx * a / dist, c0.z + dz * a / dist
	table.insert(cusps, Vector3.new(mxp + h * dz / dist, 0, mzp - h * dx / dist))
	table.insert(cusps, Vector3.new(mxp - h * dz / dist, 0, mzp + h * dx / dist))
end
local function nearCusp(x, z, clear)
	for _, c in cusps do
		if (Vector3.new(x, 0, z) - c).Magnitude < clear then
			return true
		end
	end
	return false
end

-- 두 원을 d만큼 바깥으로 넓힌 경계를 원마다 1스터드 간격 점 목록(이어진 호)으로
local function contour(d)
	local runs = {}
	for i, c in circles do
		local r = c.r + d
		local n = math.max(36, math.floor(2 * math.pi * r))
		local inside = {}
		for k = 0, n - 1 do
			local t = k / n * 2 * math.pi
			local x, z = c.x + math.cos(t) * r, c.z + math.sin(t) * r
			local hidden = false
			for j, o in circles do
				if j ~= i and (x - o.x) ^ 2 + (z - o.z) ^ 2 < (o.r + d) ^ 2 then
					hidden = true
				end
			end
			inside[k] = hidden
		end
		-- 가려지지 않은 구간의 시작을 찾아 한 바퀴 돈다
		local start = 0
		for k = 0, n - 1 do
			if inside[k] and not inside[(k + 1) % n] then
				start = (k + 1) % n
				break
			end
		end
		local run = nil
		for step = 0, n - 1 do
			local k = (start + step) % n
			if not inside[k] then
				local t = k / n * 2 * math.pi
				local x, z = c.x + math.cos(t) * r, c.z + math.sin(t) * r
				run = run or { circle = c, pts = {} }
				table.insert(run.pts, { x = x, z = z, face = Vector3.new(c.x - x, 0, c.z - z).Unit, len = 2 * math.pi * r / n })
			elseif run then
				table.insert(runs, run)
				run = nil
			end
		end
		if run then
			table.insert(runs, run)
		end
	end
	return runs
end

-- 호를 따라 걸으며 간격마다 콜백. gap(i)는 다음 간격
local function walk(d, gapFn, fn)
	for _, run in contour(d) do
		local acc, i, nextAt = 0, 0, gapFn(0) / 2
		for _, p in run.pts do
			acc += p.len
			if acc >= nextAt then
				i += 1
				local used = fn(p, run.circle, i)
				nextAt = acc + (used or gapFn(i))
			end
		end
	end
end

local function at(p, back, side)
	-- p에서 바깥으로 back, 옆으로 side 만큼
	local out = -p.face
	local s = Vector3.new(-out.Z, 0, out.X)
	local x, z = p.x + out.X * back + s.X * side, p.z + out.Z * back + s.Z * side
	return Vector3.new(x, groundAt(x, z), z)
end

-- 3. L3 건물 + 랜드마크 -------------------------------------------------------
local villageCycle = { "houseTimber", "houseTall", "houseMedieval", "houseGerman", "houseTall", "shop", "houseTimber", "houseMedieval", "houseTall" }
local cabinCycle = { "cabinLog", "cabinSnow" }
local LANDMARKS = { -- 큰 원 가운데에서 본 각도(도). 0 = +X(빙어 체험 존 쪽), -90 = -Z(스폰에서 앞)
	{ key = "windmill", angle = -58 },
	{ key = "clockTower", angle = -128 },
}
local landmarkDone = {}
local vi, ci = 0, 0
local BUILD_D = 58
walk(BUILD_D, function()
	return 6
end, function(p, c, _)
	if nearCusp(p.x, p.z, CUSP_CLEAR + 20) then
		return 4
	end
	local key
	if c.name == "village" then
		local ang = math.deg(math.atan2(p.z - c.z, p.x - c.x))
		for _, lm in LANDMARKS do
			local diff = (ang - lm.angle + 540) % 360 - 180
			if not landmarkDone[lm.key] and math.abs(diff) < 9 then
				key = lm.key
				landmarkDone[lm.key] = true
			end
		end
		if not key then
			vi += 1
			key = villageCycle[(vi - 1) % #villageCycle + 1]
		end
	else
		ci += 1
		key = cabinCycle[(ci - 1) % #cabinCycle + 1]
	end
	local t = T[key]
	if not t then
		return 10
	end
	-- 건물 앞면이 BUILD_D 줄에 오도록 깊이 절반만큼 뒤로
	local pos = at(p, t.depth / 2, 0)
	place(key, "L3_Buildings", pos, p.face, 1, math.rad(rr(-6, 6)))
	-- 건물 사이 틈은 소나무로 메운다
	local tree = at(p, t.depth / 2 + rr(4, 12), t.width / 2 + 4)
	place("pine", "L3_Buildings", tree, p.face, rr(0.9, 1.25), rr(0, 6.28))
	return t.width + rr(9, 14)
end)

-- 4. L2 거리: 가로등·울타리·소나무 / 빙어 체험 존 쪽은 장작·썰매 ----------------------
walk(20, function()
	return 34
end, function(p, c, i)
	if nearCusp(p.x, p.z, CUSP_CLEAR) then
		return 6
	end
	if i % 2 == 1 then
		place("lamp", "L2_Street", at(p, 0, 0), p.face, 1, 0)
	elseif c.name == "ice" then
		place(i % 4 == 0 and "firewood" or "sled", "L2_Street", at(p, rr(0, 4), rr(-3, 3)), p.face, 1, rr(-0.6, 0.6))
	else
		place("pine", "L2_Street", at(p, rr(2, 6), 0), p.face, rr(0.8, 1.05), rr(0, 6.28))
	end
	return nil
end)
-- 울타리: 가로등 사이 띄엄띄엄
walk(26, function()
	return 11
end, function(p, c, i)
	if nearCusp(p.x, p.z, CUSP_CLEAR) or (c.name == "village" and i % 4 >= 2) then
		return nil
	end
	place("fence", "L2_Street", at(p, 0, 0), p.face, 1, 0)
	return nil
end)

-- 5. L1 벽 바로 바깥: 눈 언덕·바위·덤불·선물 --------------------------------------
local L1 = { "snowMound", "rock", "snowBush", "snowMound", "gifts", "snowBush", "rock" }
walk(4, function()
	return rr(9, 15)
end, function(p, _, i)
	if nearCusp(p.x, p.z, 18) then
		return nil
	end
	local key = L1[(i - 1) % #L1 + 1]
	local t = T[key]
	if not t then
		return nil
	end
	-- 어느 방향으로 돌아도 벽 안으로 넘어오지 않게 반경만큼 뒤로
	local s = rr(0.8, 1.3)
	local radius = math.sqrt(t.width ^ 2 + t.depth ^ 2) / 2 * s
	place(key, "L1_Ground", at(p, radius + rr(0, 3), rr(-3, 3)), p.face, s, rr(0, 6.28))
	return nil
end)

-- 5-b. 입구 바깥 모서리 채우기: 두 원이 만나는 오목한 곳(예전 큰 바위 자리)을 소나무·눈 덤불로 ----------
for ci, cusp in cusps do
	local STEP = 12
	for gx = -90, 90, STEP do
		for gz = -90, 90, STEP do
			local x = cusp.X + gx + rr(-4, 4)
			local z = cusp.Z + gz + rr(-4, 4)
			local dc = math.sqrt((x - cusp.X) ^ 2 + (z - cusp.Z) ^ 2)
			if dc < 90 and nearCusp(x, z, CUSP_CLEAR + 25) then
				local out = outside(x, z)
				local key, s
				if out < 22 then
					key, s = (rand() < 0.5 and "snowBush" or "snowMound"), rr(0.8, 1.2)
				else
					key, s = (rand() < 0.25 and "pineLarge" or "pine"), rr(1.1, 1.6)
				end
				local t = T[key]
				if t then
					local radius = math.sqrt(t.width ^ 2 + t.depth ^ 2) / 2 * s
					if out > radius + 3 then
						local face = Vector3.new(mainCenter.X - x, 0, mainCenter.Z - z).Unit
						place(key, "L2_Street", Vector3.new(x, groundAt(x, z), z), face, s, rr(0, 6.28))
					end
				end
			end
		end
	end
end

-- 6. L4 숲: 건물 뒤로 여러 줄, 바깥으로 갈수록 크게 --------------------------------
local ROWS = { 108, 128, 150, 175, 205, 240 }
for ri, d in ROWS do
	if ri > FOREST_ROWS then
		break
	end
	local spacing = 16 + ri * 2
	walk(d, function()
		return spacing * rr(0.8, 1.2)
	end, function(p, _, _)
		local s = 1.2 + ri * 0.18
		local key = rand() < 0.3 and "pineLarge" or "pine"
		place(key, "L4_Forest", at(p, rr(-5, 5), rr(-4, 4)), p.face, s * rr(0.85, 1.15), rr(0, 6.28))
		return nil
	end)
end

-- 7. L4 설산: 큰 원 가운데에서 멀리 빙 둘러 ------------------------------------------
if T.mountain then
	local MOUNTAINS = 10
	for k = 1, MOUNTAINS do
		local ang = (k - 1) / MOUNTAINS * 2 * math.pi + rr(-0.1, 0.1)
		local dist = rr(720, 800)
		local x, z = mainCenter.X + math.cos(ang) * dist, mainCenter.Z + math.sin(ang) * dist
		local face = Vector3.new(mainCenter.X - x, 0, mainCenter.Z - z).Unit
		place("mountain", "L4_Forest", Vector3.new(x, -8, z), face, rr(0.95, 1.3), rr(0, 6.28))
	end
end

-- 8. 마무리 ---------------------------------------------------------------
if RECOLOR_BASEPLATE then
	local bp = workspace:FindFirstChild("Baseplate") and workspace.Baseplate:FindFirstChild("Baseplate")
	if bp and bp:IsA("BasePart") then
		if bp:GetAttribute("OriginalColor") == nil then
			bp:SetAttribute("OriginalColor", bp.Color)
		end
		bp.Color = Color3.fromRGB(236, 241, 248)
		bp.Material = Enum.Material.Snow
	end
end

local decor = workspace:FindFirstChild("MapDecor")
if not decor then
	decor = Instance.new("Folder")
	decor.Name = "MapDecor"
	decor.Parent = workspace
end
root.Parent = decor

for _, line in report do
	print("[검수] " .. line)
end
local counts = {}
for name, f in layers do
	table.insert(counts, string.format("%s %d개", name, #f:GetChildren()))
end
table.sort(counts)
print(string.format("투명벽 바깥 마을을 만들었습니다: 파트 %d개 (%s). MapDecor.ChristmasVillageExterior", placedParts, table.concat(counts, ", ")))
