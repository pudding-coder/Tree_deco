--!strict
-- Creator Store에서 받은 모델을 상점 트리 효과용으로 다듬는다. 스크립트·소리·용접·안 보이는 파트를 빼고 크기와 방향을 맞춘다.
-- 사용법: lune run tools/deploy/make_tree_effect_models.luau <받은 폴더(<에셋 ID>.rbxm)> <결과 폴더>
-- 결과(<효과 id>.rbxm)는 assets/models/tree_effects에 두고, 배포할 때 insert_tree_effects.luau가 게임에 넣는다.
-- 모든 결과는 앞이 -Z, 밑면이 y=0, 가운데가 원점이다 (나비는 머리가 원점).
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance :: any
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum :: any

local inDir, outDir = process.args[1], process.args[2]
assert(inDir and outDir, "사용법: lune run tools/deploy/make_tree_effect_models.luau <받은 폴더> <결과 폴더>")
fs.writeDir(outDir)

local function load(assetId: number): any
	return roblox.deserializeModel(fs.readFile(`{inDir}/{assetId}.rbxm`))[1]
end

local function newModel(name: string): any
	local model = Instance.new("Model")
	model.Name = name
	return model
end

local function still(part: any)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

local function partsOf(root: any): { any }
	local list = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

-- 돌린 다음 밑면 가운데를 원점에 맞춘다 (turn은 부모가 모두 같은 좌표라고 보고 파트마다 곱한다)
local function settle(parts: { any }, turn: any)
	local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	for _, p in parts do
		p.CFrame = turn * p.CFrame
		for x = -1, 1, 2 do
			for y = -1, 1, 2 do
				for z = -1, 1, 2 do
					local c = (p.CFrame * CFrame.new(p.Size.X / 2 * x, p.Size.Y / 2 * y, p.Size.Z / 2 * z)).Position
					lo = Vector3.new(math.min(lo.X, c.X), math.min(lo.Y, c.Y), math.min(lo.Z, c.Z))
					hi = Vector3.new(math.max(hi.X, c.X), math.max(hi.Y, c.Y), math.max(hi.Z, c.Z))
				end
			end
		end
	end
	local move = CFrame.new(-(lo.X + hi.X) / 2, -lo.Y, -(lo.Z + hi.Z) / 2)
	for _, p in parts do
		p.CFrame = move * p.CFrame
	end
	return hi - lo
end

local function save(model: any, note: string)
	fs.writeFile(`{outDir}/{model.Name}.rbxm`, roblox.serializeModel({ model }))
	print(string.format("%-14s 파트 %d개  %s", model.Name, #partsOf(model), note))
end

-- 눈사람: 팔 벌린 눈사람 (얼굴이 +Z라 반 바퀴 돌린다)
do
	local model = newModel("Snowman")
	local parts = {}
	for _, p in partsOf(load(581503701)) do
		for _, c in p:GetChildren() do
			if not c:IsA("SpecialMesh") then
				c:Destroy()
			end
		end
		still(p)
		p.Parent = model
		table.insert(parts, p)
	end
	local size = settle(parts, CFrame.Angles(0, math.pi, 0))
	save(model, tostring(size))
end

-- 곰인형: 리본 곰 (메시 하나, 얼굴이 이미 -Z)
do
	local model = newModel("TeddyBear")
	local part = partsOf(load(89367567224768))[1]
	part.Name = "Bear"
	still(part)
	part.CastShadow = true
	part.Parent = model
	local size = settle({ part }, CFrame.new())
	save(model, tostring(size))
end

-- 선물 더미: 상자만 남긴다 (받은 파일에는 남의 맵과 스크립트가 섞여 있다). 다른 상자에 가려진 면과 상자는 뺀다
do
	local STEP = 4 -- 상자 한 변
	local root = load(67221663)
	local model = newModel("GiftPile")
	local cells = {}
	local function key(v: any): string
		return string.format("%d,%d,%d", math.round(v.X / STEP), math.round((v.Y - 2.4) / STEP), math.round(v.Z / STEP))
	end
	for _, p in partsOf(root) do
		if p.Name == "XmasPresent" and p.CFrame.Position.Z > -30 then
			cells[key(p.CFrame.Position)] = p
		end
	end
	local parts = {}
	local decals = 0
	for _, p in cells do
		local shown = 0
		for _, c in p:GetChildren() do
			local covered = true
			if c:IsA("Decal") then
				local cf = p.CFrame
				local dirs = {
					Right = cf.RightVector,
					Left = -cf.RightVector,
					Top = cf.UpVector,
					Bottom = -cf.UpVector,
					Front = cf.LookVector,
					Back = -cf.LookVector,
				}
				local dir = (dirs :: any)[c.Face.Name]
				covered = dir.Y < -0.5 or cells[key(cf.Position + dir * STEP)] ~= nil
			end
			if covered then
				c:Destroy()
			else
				shown += 1
			end
		end
		if shown > 0 then
			still(p)
			decals += shown
			table.insert(parts, p)
		end
	end
	for _, p in parts do
		p.Parent = model
	end
	local size = settle(parts, CFrame.new())
	save(model, `{size} 그림 {decals}장`)
end

-- 고양이: 뼈대 있는 줄무늬 고양이. 머리가 앞(-Z)을 보게 돌리고 실제 크기로 키운다 (걷기는 src/client/TreeFxMotion.luau)
-- 뼈(Bone)는 RootPart 안에 있고 몸·눈은 Motor6D로 RootPart에 붙어 있다. 이 연결이 있어야 뼈가 몸을 움직이므로 그대로 두고,
-- RootPart만 고정한다 (RootPart를 옮기면 몸이 따라온다)
do
	local SCALE = 1.8 -- 몸길이 약 2.7스터드
	local model = newModel("WalkingCats")
	local cat = newModel("Cat")
	cat.Parent = model
	local parts = {}
	for _, p in partsOf(load(11698333905)) do
		for _, d in p:GetDescendants() do
			if d:IsA("Bone") then
				d.CFrame = CFrame.new(d.CFrame.Position * SCALE) * d.CFrame.Rotation
			elseif d:IsA("Motor6D") then
				d.C0 = CFrame.new(d.C0.Position * SCALE) * d.C0.Rotation
				d.C1 = CFrame.new(d.C1.Position * SCALE) * d.C1.Rotation
			end
		end
		local cf = p.CFrame
		p.Size *= SCALE
		p.CFrame = CFrame.new(cf.Position * SCALE) * cf.Rotation
		still(p)
		p.Anchored = p.Name == "RootPart"
		p.Massless = true
		p.CastShadow = true
		table.insert(parts, p)
	end
	for _, p in parts do
		p.Parent = cat
	end
	-- 등뼈가 가리키는 앞은 (-0.901, 0, -0.433). 이것을 -Z로 돌린다
	local size = settle(parts, CFrame.lookAt(Vector3.new(), Vector3.new(-0.901, 0, -0.433)):Inverse())
	save(model, tostring(size))
end

-- 나비: 한 마리만 두고 서버가 여러 마리로 복사한다. 스크립트 대신 src/client/TreeFxMotion.luau가 날린다
-- 메시(BlockMesh·쐐기)로 줄인 크기를 파트 크기로 바꿔 넣는다
do
	local SCALE = 1.3 -- 날개폭 약 1.4스터드
	local model = newModel("Butterflies")
	local fly = load(215461132):FindFirstChild("Butterfly")
	local anchorOf = { [fly.Name] = fly:FindFirstChild("Head"), RightWing = false, LeftWing = false }
	for _, w in { "RightWing", "LeftWing" } do
		anchorOf[w] = fly:FindFirstChild(w):FindFirstChild("Center")
	end
	local base = {}
	for name, a in anchorOf do
		base[name] = (a :: any).CFrame
	end
	-- 원래 스크립트의 날개 자리 (펼친 모양)
	local spot = {
		Butterfly = CFrame.new(),
		RightWing = CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(-0.24, 0.04, -0.2) * CFrame.Angles(0, 0.07, 0),
		LeftWing = CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(0.24, 0.04, -0.2) * CFrame.Angles(0, 0.07, 0),
	}
	for _, p in partsOf(fly) do
		local mesh = p:FindFirstChildWhichIsA("DataModelMesh")
		local size = p.Size
		if mesh then
			size = Vector3.new(size.X * mesh.Scale.X, size.Y * mesh.Scale.Y, size.Z * mesh.Scale.Z)
			mesh:Destroy()
		end
		local group = p.Parent.Name
		local cf = spot[group] * (base[group]:Inverse() * p.CFrame)
		p.Size = size * SCALE
		-- 원래 좌표는 머리가 +Y, 등이 -Z. 머리가 앞(-Z), 등이 위(+Y)가 되게 돌린다
		p.CFrame = CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(cf.Position * SCALE) * cf.Rotation
		p.Material = Enum.Material.SmoothPlastic
		still(p)
	end
	fly.Parent = model
	save(model, "")
end

-- UFO: 접시와 초록 빛 원뿔만. 원래 데미지를 주는 스크립트·투명 파트는 뺀다
do
	local WIDTH = 11 -- 접시 지름(스터드)
	local HEIGHT = 25 -- 접시가 떠 있는 높이(스터드). 트리 꼭대기 이름표보다 위
	local CONE = 15 -- 바닥에 닿는 빛 지름(스터드). 트리(약 11)보다 넓게
	local model = newModel("UFO")
	for _, p in partsOf(load(3592990501)) do
		local mesh = p:FindFirstChildWhichIsA("SpecialMesh")
		if mesh then
			for _, c in p:GetChildren() do
				if c ~= mesh then
					c:Destroy()
				end
			end
			if p.Name == "Handle2" then
				p.Name = "Beam"
				mesh.Scale = Vector3.new(CONE / 2.01, HEIGHT / 0.75, CONE / 2.01) -- 원뿔 메시 원래 크기 2.01 x 0.75
				p.Size = Vector3.new(CONE, HEIGHT, CONE)
				p.CFrame = CFrame.new(0, HEIGHT / 2, 0)
				p.Transparency = 0.8
				p.Material = Enum.Material.SmoothPlastic
			else
				p.Name = "Saucer"
				local k = WIDTH / 5.65 -- 접시 메시 원래 지름
				mesh.Scale = Vector3.new(k, k, k)
				p.Size = Vector3.new(WIDTH, 2.06 * k, WIDTH)
				p.CFrame = CFrame.new(0, HEIGHT + 0.9, 0)
			end
			still(p)
			p.Parent = model
		end
	end
	save(model, "")
end

-- 오로라: 빛 띠(Beam) 다섯 장의 그림·색은 그대로 두고, 트리를 빙 두르는 세로 커튼 고리로 바꾼다
-- 고리 하나 = 반원 띠 두 장. 띠는 양 끝이 투명해지므로 고리마다 이음매를 돌려 놓아 서로 가린다
do
	-- 원본 띠 순서대로. radius: 고리 반지름, height: 커튼 높이, y: 커튼 가운데 높이, turn: 이음매 방향(도), wave: 이음매끼리 높이 차
	-- 트리는 반지름 약 5.5, 높이 약 13.6스터드
	local RINGS = {
		{ radius = 7.2, height = 13, y = 7.5, turn = 36, wave = 1.2 },
		{ radius = 6.8, height = 9, y = 6, turn = 108, wave = -1.5 },
		{ radius = 8.4, height = 15, y = 8.5, turn = 72, wave = 1 },
		{ radius = 7.6, height = 14, y = 8, turn = 0, wave = -1 },
		{ radius = 8, height = 13, y = 7.5, turn = 90, wave = 1.4 },
	}
	local model = newModel("Aurora")
	local source = load(4556126742)
	local sky = Instance.new("Part")
	sky.Name = "Sky"
	sky.Size = Vector3.new(1, 1, 1)
	sky.Transparency = 1
	sky.CFrame = CFrame.new()
	still(sky)
	sky.Parent = model
	local index = 0
	for _, beam in source:GetChildren() do
		if not beam:IsA("Beam") then
			continue
		end
		index += 1
		local ring = RINGS[index]
		-- 원본처럼 Attachment의 위(Y)를 아래로 뒤집어야 그림의 위아래가 맞다. 이때 X축은 -X
		local function attach(z: number, side: number)
			local a = Instance.new("Attachment")
			a.CFrame = CFrame.new(0, ring.y, 0)
				* CFrame.Angles(0, math.rad(ring.turn), 0)
				* CFrame.new(0, ring.wave * side, z)
				* CFrame.Angles(0, 0, math.pi)
			a.Parent = sky
			return a
		end
		local a0, a1 = attach(ring.radius, 1), attach(-ring.radius, -1)
		local curve = ring.radius * 4 / 3 -- 곡선 하나로 반원을 만드는 값
		for half = 1, 2 do
			local b = beam:Clone()
			b.Attachment0 = if half == 1 then a0 else a1
			b.Attachment1 = if half == 1 then a1 else a0
			local sign = if half == 1 then 1 else -1
			b.CurveSize0 = curve * sign
			b.CurveSize1 = -curve * sign
			b.Width0 = ring.height
			b.Width1 = ring.height
			b.TextureLength = beam.TextureLength * 0.04 -- 원본은 하늘 전체 크기(폭 1000)
			b.FaceCamera = false -- 카메라를 보게 하면 고리가 비틀린다
			b.Segments = 40
			b.Parent = sky
		end
	end
	assert(index == #RINGS, "오로라 띠 수가 다릅니다: " .. index)
	save(model, "")
end
