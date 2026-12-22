--!strict
-- 마켓 부스 다섯 개 둘레 눈밭에 꾸미기 모델(tools/blender/make_booth_yards.py)을 놓는다. 업그레이드 부스에는 도는 기차도 놓는다.
--
-- 사용법: lune run tools/deploy/place_booth_yards.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <표 폴더>
--   <모델 폴더>: tools/deploy/upload_models.py로 받은 Yard2Roulette·Yard2TreeFx·Yard2Upgrade·Yard2Potion·Yard2Leaderboard.rbxm이 든 폴더
--   <표 폴더>: assets/models/map (Yard2<종류>.json)
-- 결과: MapDecor.MarketBooths.<부스>.Yard (메시, Collision, 불빛, 업그레이드는 Train).
-- 여러 번 돌려도 같다(Yard를 지우고 다시 만든다). 부스를 다시 놓으면(place_market_booths2.luau) Yard도 지워지므로 이 스크립트도 다시 돌린다.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local KINDS = { "Roulette", "TreeFx", "Upgrade", "Potion", "Leaderboard" }
local TRAIN_TAG = "BoothTrain" -- src/client/BoothTrain.luau와 같게

local basePath, outPath, modelDir, tableDir = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelDir and tableDir) then
	print("사용법: lune run tools/deploy/place_booth_yards.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <표 폴더>")
	process.exit(2)
end

local function fail(msg: string): any
	print("부스 둘레 꾸미기 실패: " .. msg)
	return process.exit(1)
end

local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local booths = ws:FindFirstChild("MapDecor") and ws.MapDecor:FindFirstChild("MarketBooths")
if not booths then
	fail("MapDecor.MarketBooths가 없습니다")
end

-- Blender 좌표(앞이 -y, 위가 z)를 부스 기준 Roblox 좌표(앞이 -Z)로
local function B(x: number, y: number, z: number): any
	return Vector3.new(-x, z, y)
end

local function settle(p: any, collide: boolean)
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = false
	p.Locked = true
end

local function hidden(parent: any, name: string, cf: any, size: any, collide: boolean): any
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CastShadow = false
	settle(p, collide)
	p.Parent = parent
	return p
end

local function loadMeshes(name: string, sizes: any): ({ any }, number)
	local path = modelDir .. "/" .. name .. ".rbxm"
	if not fs.isFile(path) then
		fail(path .. " 이 없습니다 (upload_models.py로 받아 주세요)")
	end
	local meshes, ks = {}, {}
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, d in list do
			if d:IsA("MeshPart") then
				local want = sizes[d.Name] or fail("표에 없는 메시 이름: " .. d.Name)
				table.insert(meshes, d)
				table.insert(ks, want / math.max(d.Size.X, d.Size.Y, d.Size.Z))
			end
		end
	end
	local n = 0
	for _ in sizes do
		n += 1
	end
	if #meshes ~= n then
		fail(string.format("%s 메시가 %d개여야 하는데 %d개입니다", name, n, #meshes))
	end
	-- Roblox가 FBX를 들일 때 키운 배율을 되찾는다
	table.sort(ks)
	if ks[#ks] / ks[1] > 1.02 then
		fail(string.format("%s 메시 배율이 서로 다릅니다 (%.5f ~ %.5f)", name, ks[1], ks[#ks]))
	end
	return meshes, ks[math.floor(#ks / 2) + 1]
end

-- 둥근 네모 선로 (yard_kit.py RoundRect와 같다). 부스 기준 Roblox 좌표
local function trackPoint(t: any, s: number): any
	local hx, hy, r = t.hx, t.hy, t.r
	local a, c, q = 2 * (hx - r), 2 * (hy - r), math.pi * r / 2
	s %= 2 * (a + c) + 4 * q
	local starts = { { -(hx - r), -hy, 0 }, { hx, -(hy - r), math.pi / 2 }, { hx - r, hy, math.pi }, { -hx, hy - r, 1.5 * math.pi } }
	local corners = { { hx - r, -(hy - r), -math.pi / 2 }, { hx - r, hy - r, 0 }, { -(hx - r), hy - r, math.pi / 2 }, { -(hx - r), -(hy - r), math.pi } }
	for k = 1, 4 do
		local line = if k % 2 == 1 then a else c
		if s <= line then
			local p = starts[k]
			return B(t.cx + p[1] + math.cos(p[3]) * s, t.cy + p[2] + math.sin(p[3]) * s, t.railTop)
		end
		s -= line
		if s <= q or k == 4 then
			local p = corners[k]
			local ang = p[3] + s / r
			return B(t.cx + p[1] + math.cos(ang) * r, t.cy + p[2] + math.sin(ang) * r, t.railTop)
		end
		s -= q
	end
	return nil
end

local pivots, infos = {}, {}
for _, kind in KINDS do
	local booth = booths:FindFirstChild("Booth2" .. kind) or fail("Booth2" .. kind .. "가 없습니다")
	local floor = booth.Collision:FindFirstChild("Floor") or booth.Collision.Wall -- 리더보드 부스는 마루 대신 가운데 벽
	local pivot = floor.CFrame * CFrame.new(0, -floor.Size.Y / 2, 0) -- 부스 바닥 가운데, 앞이 -Z
	pivots[kind] = pivot
	local name = "Yard2" .. kind
	local info = serde.decode("json", fs.readFile(tableDir .. "/" .. name .. ".json"))
	infos[kind] = info
	local old = booth:FindFirstChild("Yard")
	if old then
		old:Destroy()
	end
	local yard = Instance.new("Folder")
	yard.Name = "Yard"
	yard.Parent = booth

	-- 기차 칸 모델
	local cars = {}
	local train = nil
	if info.train then
		train = Instance.new("Model")
		train.Name = "Train"
		for _, key in { "hx", "hy", "r", "cx", "cy", "railTop" } do
			train:SetAttribute(key, info.train[key])
		end
		train:SetAttribute("Base", pivot)
		train.Parent = yard
		for _, c in info.train.cars do
			local car = Instance.new("Model")
			car.Name = c.name
			local s = 25 + c.offset
			local front, rear = trackPoint(info.train, s + 1.1), trackPoint(info.train, s - 1.1)
			local frame = pivot * CFrame.lookAt((front + rear) / 2, front)
			car:SetAttribute("Offset", c.offset)
			car:SetAttribute("Frame", frame) -- 처음 놓인 자리. 클라이언트가 파트마다 칸 기준 자리를 되찾는 데 쓴다
			car.Parent = train
			cars[c.name] = { model = car, frame = frame }
		end
	end

	local meshes, k = loadMeshes(name, info.meshes)
	for _, m in meshes do
		local key = string.match(m.Name, "_(%w+)$") :: string
		local rgb = info.colors[key] or fail("표에 없는 색: " .. m.Name)
		local car = cars[string.match(m.Name, "_(T%d+)_") or ""]
		local cf = m.CFrame
		m.Size = m.Size * k
		m.CFrame = (if car then car.frame else pivot) * (CFrame.new(cf.Position * k) * cf.Rotation)
		m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		local mat = info.materials[key]
		m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
		m.Transparency = info.transparency[key] or 0
		settle(m, false)
		m.CastShadow = not (car or mat == "Neon" or mat == "Glass" or key == "Snow" or key == "Snow2")
		for _, d in m:GetChildren() do
			d:Destroy()
		end
		m.Parent = if car then car.model else yard
	end

	if train then
		-- 굴뚝 연기와 앞등
		local loco = cars.T1
		local puff = hidden(loco.model, "Chimney", loco.frame * CFrame.new(B(0, -1.2, 3.35)), Vector3.new(0.3, 0.3, 0.3), false)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "Smoke"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = roblox.ColorSequence.new(Color3.fromRGB(245, 245, 250))
		smoke.Size = roblox.NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, 0.35), roblox.NumberSequenceKeypoint.new(1, 1.5) })
		smoke.Transparency = roblox.NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, 0.35), roblox.NumberSequenceKeypoint.new(1, 1) })
		smoke.Lifetime = roblox.NumberRange.new(1.2, 1.8)
		smoke.Rate = 6
		smoke.Speed = roblox.NumberRange.new(1.6, 2.4)
		smoke.SpreadAngle = roblox.Vector2.new(12, 12)
		smoke.Parent = puff
		local head = hidden(loco.model, "Headlight", loco.frame * CFrame.new(B(0, -2.5, 1.67)), Vector3.new(0.2, 0.2, 0.2), false)
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 220, 150)
		pl.Range = 9
		pl.Brightness = 1.2
		pl.Shadows = false
		pl.Parent = head
		local n = 0
		for _, d in train:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		train:SetAttribute("PartCount", n) -- 클라이언트가 파트를 다 받았는지 확인하는 수
		train:AddTag(TRAIN_TAG)
	end

	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = yard
	for _, b in info.solids do
		-- Blender z축 회전 a는 Roblox에서 Y축 -a (x가 뒤집힌다)
		local at = pivot * CFrame.new(B(b[1], b[2], b[6] / 2)) * CFrame.Angles(0, -math.rad(b[3]), 0)
		hidden(collision, "Solid", at, Vector3.new(b[4], b[6], b[5]), true)
	end
	for _, l in info.lights do
		local p = hidden(yard, "YardLight", pivot * CFrame.new(B(l[1], l[2], l[3])), Vector3.new(0.2, 0.2, 0.2), false)
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(l[6][1], l[6][2], l[6][3])
		pl.Range = l[4]
		pl.Brightness = l[5]
		pl.Shadows = false
		pl.Parent = p
	end
	print(string.format("[%s] 메시 %d개, 충돌 %d개, 불빛 %d개%s", name, #meshes, #info.solids, #info.lights, if train then ", 기차 " .. #info.train.cars .. "칸" else ""))
end

-- 입체 눈(MapSnow): 눈밭 가운데 솟은 덩이(Features)는 장식을 덮으므로 ServerStorage.RemovedByYards로 옮긴다 (지우지 않는다).
-- 길 가장자리 눈(PathEdge)은 선로·장식 상자에 닿는 것만 옮긴다. RemovedByBooths에 넣으면 place_market_booths2.luau가
-- "부스와 안 겹치는 눈"으로 보고 되돌려 놓으므로 따로 둔다. 전에 옮긴 것은 먼저 모두 되돌리고 다시 고른다.
local function inZone(poly: any, x: number, y: number): boolean
	local hit = false
	local k = #poly
	for i = 1, #poly do
		local a, b = poly[i], poly[k]
		if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then
			hit = not hit
		end
		k = i
	end
	return hit
end
-- 눈 덩이가 덮는 원 안에 선로나 장식 상자가 있는지
local function covers(info: any, x: number, y: number, r: number): boolean
	if info.train then
		for s = 0, 140 do
			local p = trackPoint(info.train, s)
			if math.sqrt((-p.X - x) ^ 2 + (p.Z - y) ^ 2) < r + 1.2 then
				return true
			end
		end
	end
	for _, b in info.solids do
		if math.sqrt((b[1] - x) ^ 2 + (b[2] - y) ^ 2) < r * 0.6 + math.min(b[4], b[5]) / 2 then
			return true
		end
	end
	return false
end
local moved, back = 0, 0
local snow = ws:FindFirstChild("MapSnow")
if snow then
	local store = game:GetService("ServerStorage")
	local keep = store:FindFirstChild("RemovedByYards") or Instance.new("Folder")
	keep.Name = "RemovedByYards"
	keep.Parent = store
	for _, d in keep:GetChildren() do
		local home = snow:FindFirstChild(string.match(d:GetAttribute("OriginalParent") or "", "([^%.]+)$") or "")
		if home then
			d.Parent = home
			back += 1
		end
	end
	for _, d in snow:GetDescendants() do
		if d:IsA("BasePart") then
			for kind, pivot in pivots do
				local l = pivot:PointToObjectSpace(d.CFrame.Position)
				local x, y, r = -l.X, l.Z, math.min(d.Size.X, d.Size.Z) / 2
				local gone = if d.Parent.Name == "Features" then inZone(infos[kind].zone, x, y) else covers(infos[kind], x, y, r)
				if gone then
					d:SetAttribute("OriginalParent", d.Parent:GetFullName())
					d.Parent = keep
					moved += 1
					break
				end
			end
		end
	end
end
print(string.format("[눈] 입체 눈 %d개를 ServerStorage.RemovedByYards로 옮기고 %d개를 되돌렸습니다", moved, back))

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
