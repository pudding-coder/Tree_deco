-- 트리 장난의 모습 (서버 src/server/PrankService.luau가 플롯 모델 속성으로 알려 준다)
-- 불(불꽃·연기·전구 깜빡임·그을림), 중력 뒤집기, 휴지 감기, 물 붓기와 손에 든 아이템의 움직임을 내 화면에서만 그린다.
-- 트리·장식의 원래 자리와 색을 적어 두었다가 끝나면 그 값 그대로 되돌린다. 서버의 트리는 바뀌지 않으므로 장식 걸기·저장과 상관없다.
-- 장난 도중에 장식이 새로 걸리거나 스트리밍으로 들어온 파트도 그때 적어 두고 똑같이 움직인다.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PrankFx = {}

local MAX_DISTANCE = 220 -- 카메라가 이보다 멀면 움직임을 쉬게 한다
local TOOL_DISTANCE = 80
local CHAR_COLOR = Color3.fromRGB(26, 22, 22)
local CHAR_AMOUNT = 0.88 -- 가장 그을렸을 때 검은색이 섞이는 정도
local CHAR_STEPS = 12 -- 색은 이만큼 나눠서 바꾼다 (매 프레임 칠하지 않는다)
local RECOVER_SECONDS = 1.6 -- 불이 꺼진 뒤 원래 색으로 돌아오는 시간

local GRAVITY_TRAVEL = 0.5 -- 마법 구슬이 트리까지 날아가는 시간
local GRAVITY_IN = 3.4 -- 다 뒤집힐 때까지(초)
local GRAVITY_OUT = 3.2 -- 돌아오는 데 걸리는 시간
local GRAVITY_LIFT = 2 -- 뒤집힌 트리와 바닥 사이(스터드)

local TISSUE_FLY = 0.8 -- 휴지가 트리까지 날아가는 시간
local TISSUE_WRAP = 3.4 -- 한 바퀴씩 다 감는 시간
local TISSUE_FALL = 0.9 -- 떼어 낼 때 떨어지는 시간

local FLAME_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local PAPER_COLOR = Color3.fromRGB(250, 245, 234)
local WATER_COLOR = Color3.fromRGB(150, 210, 240)

local active = {} -- [플롯 모델] = { kind, update(t, dt), stop(instant) }
local fxFolder: Folder

local function now(): number
	return workspace:GetServerTimeNow()
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function sequence(...): NumberSequence
	local keys, values = {}, { ... }
	for i, v in values do
		table.insert(keys, NumberSequenceKeypoint.new((i - 1) / (#values - 1), v))
	end
	return NumberSequence.new(keys)
end

local function gradient(...): ColorSequence
	local keys, colors = {}, { ... }
	for i, c in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), c))
	end
	return ColorSequence.new(keys)
end

local function holder(cf: CFrame, size: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cf
	part.Parent = fxFolder
	return part
end

local function emitter(parent: Instance, props): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

local function dropAfter(inst: Instance, seconds: number)
	task.delay(seconds, function()
		inst:Destroy()
	end)
end

-- 트리와 장식의 모든 자손을 지금 것부터 앞으로 생길 것까지 visit으로 넘긴다. 돌려준 함수를 부르면 멈춘다
local function eachPart(model: Instance, visit: (Instance) -> ()): () -> ()
	local connections = {}
	local seen = {}
	local function watch(folder: Instance)
		if seen[folder] or not (folder.Name == "Tree" or folder.Name == "Decorations" or folder.Name == "Trunk" or folder.Name == "Layer") then
			return
		end
		seen[folder] = true
		visit(folder)
		for _, d in folder:GetDescendants() do
			visit(d)
		end
		table.insert(connections, folder.DescendantAdded:Connect(visit))
	end
	for _, child in model:GetChildren() do
		watch(child)
	end
	table.insert(connections, model.ChildAdded:Connect(watch))
	return function()
		for _, c in connections do
			c:Disconnect()
		end
	end
end

----------------------------------------------------------------
-- 불
----------------------------------------------------------------

-- 트리 층마다 겉면을 따라 피어오르는 불꽃 { 높이 비율, 반지름 비율, 늦게 붙는 정도 }
local FLAME_RINGS = {
	{ 0.02, 1.15, 0 }, -- 밑동 둘레 바닥 불
	{ 0.16, 0.9, 0 },
	{ 0.34, 0.74, 0.15 },
	{ 0.52, 0.56, 0.3 },
	{ 0.7, 0.38, 0.45 },
	{ 0.88, 0.16, 0.6 }, -- 꼭대기 불기둥
}

local function treeSize(model: Instance): (number, number)
	local tree = model:FindFirstChild("Tree")
	if tree and tree:IsA("Model") then
		local _, size = tree:GetBoundingBox()
		return size.Y - 1, math.min(size.X, size.Z) / 2
	end
	return 13, 5
end

local function startFire(model: Instance)
	local base = model:GetAttribute("Base") :: CFrame
	local height, radius = treeSize(model)
	local rings = {}
	for _, r in FLAME_RINGS do
		local w = radius * r[2] * 2
		local part = holder(base * CFrame.new(0, height * r[1], 0), Vector3.new(w, 0.6, w))
		local flame = emitter(part, {
			Texture = FLAME_TEXTURE,
			Shape = Enum.ParticleEmitterShape.Cylinder,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
			EmissionDirection = Enum.NormalId.Top,
			Color = gradient(Color3.fromRGB(255, 226, 130), Color3.fromRGB(255, 142, 44), Color3.fromRGB(206, 52, 24)),
			LightEmission = 0.55,
			LightInfluence = 0,
			Transparency = sequence(0.55, 0.05, 0.25, 1),
			Lifetime = NumberRange.new(0.7, 1.35),
			Speed = NumberRange.new(1.2, 2.8),
			Acceleration = Vector3.new(0, 11, 0),
			Drag = 1.5,
			RotSpeed = NumberRange.new(-60, 60),
			Rotation = NumberRange.new(-25, 25),
			SpreadAngle = Vector2.new(14, 14),
			Rate = 0,
		})
		table.insert(rings, { part = part, flame = flame, late = r[3] })
	end
	local top = holder(base * CFrame.new(0, height * 0.75, 0), Vector3.new(radius * 0.8, 1, radius * 0.8))
	local smoke = emitter(top, {
		Texture = SMOKE_TEXTURE,
		Color = gradient(Color3.fromRGB(56, 50, 48), Color3.fromRGB(110, 106, 106)),
		Transparency = sequence(1, 0.35, 0.55, 1),
		Size = sequence(2.4, 5.5, 8.5),
		Lifetime = NumberRange.new(3, 4.5),
		Speed = NumberRange.new(4, 6.5),
		Acceleration = Vector3.new(0.6, 1.5, 0),
		RotSpeed = NumberRange.new(-20, 20),
		Rotation = NumberRange.new(0, 360),
		SpreadAngle = Vector2.new(16, 16),
		Rate = 0,
	})
	local sparks = emitter(top, {
		Texture = SPARK_TEXTURE,
		Color = ColorSequence.new(Color3.fromRGB(255, 180, 80)),
		LightEmission = 0.6,
		Size = sequence(0.34, 0.2, 0),
		Lifetime = NumberRange.new(1.2, 2.4),
		Speed = NumberRange.new(5, 11),
		SpreadAngle = Vector2.new(55, 55),
		Acceleration = Vector3.new(0, 1, 0),
		Rate = 0,
	})
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 150, 70)
	glow.Range = radius * 5
	glow.Shadows = false
	glow.Brightness = 0
	glow.Parent = rings[3].part

	-- 원래 색·불빛: 끝나면 이 값 그대로 되돌린다
	local colors = {} -- [인스턴스] = { 속성 이름, 원래 값 }
	local lights = {} -- [Light] = 원래 Enabled
	local bulbs = {} -- [Neon 파트] = true
	local char, step, dark = 0, 0, false
	local function tint(inst, saved)
		local name, value = saved[1], saved[2]
		if bulbs[inst] and dark then
			(inst :: any)[name] = value:Lerp(CHAR_COLOR, 0.8)
		else
			(inst :: any)[name] = if char <= 0 then value else value:Lerp(CHAR_COLOR, char)
		end
	end
	local disconnect = eachPart(model, function(d)
		if d:HasTag("TraitRainbow") or d:HasTag("TraitAurora") then
			return -- 색이 계속 바뀌는 특성은 TraitAnimator가 칠한다
		end
		if d:IsA("BasePart") and d.Transparency < 1 and not colors[d] then
			colors[d] = { "Color", d.Color }
			if d.Material == Enum.Material.Neon then
				bulbs[d] = true
			end
			tint(d, colors[d])
		elseif (d:IsA("SurfaceAppearance") or d:IsA("Decal")) and not colors[d] then
			local name = if d:IsA("Decal") then "Color3" else "Color"
			local ok, value = pcall(function()
				return (d :: any)[name]
			end)
			if ok and typeof(value) == "Color3" and pcall(tint, d, { name, value }) then
				colors[d] = { name, value }
			end
		elseif d:IsA("Light") and lights[d] == nil then
			lights[d] = d.Enabled
			d.Enabled = d.Enabled and not dark
		end
	end)
	local function paint(all: boolean)
		for inst, saved in colors do
			if all or bulbs[inst] then
				tint(inst, saved)
			end
		end
		for light, on in lights do
			light.Enabled = on and not dark
		end
	end

	local acc = 0
	local rng = Random.new(math.floor(base.X * 7 + base.Z))
	local function update(t: number, dt: number)
		acc += dt
		if acc < 0.08 then
			return
		end
		acc = 0
		local grow = math.clamp(t / Config.PRANK_FIRE_GROW_SECONDS, 0, 1)
		for i, ring in rings do
			local k = smooth(math.clamp((grow - ring.late * 0.8) / 0.4 + (if i == 1 then 0.25 else 0), 0, 1))
			local width = ring.part.Size.X
			ring.flame.Rate = math.clamp(width * 3.4, 12, 34) * k -- 넓은 고리일수록 불꽃을 많이
			local big = if i == #rings then 4.6 else 4.4 - i * 0.3
			ring.flame.Size = sequence(0.8 + 1.2 * k, 1.2 + big * k, 0.4)
		end
		smoke.Rate = 3 + 12 * grow
		sparks.Rate = 30 * grow
		glow.Brightness = (0.9 + 2.2 * grow) * (0.85 + 0.15 * math.sin(t * 11) * math.sin(t * 17.3))
		-- 그을림과 전구
		local wanted = math.floor(smooth((t - Config.PRANK_CHAR_START) / Config.PRANK_CHAR_SECONDS) * CHAR_STEPS + 0.5)
		local burnt = wanted >= CHAR_STEPS
		local off = burnt or (t > 1 and rng:NextNumber() < 0.28 + 0.4 * grow)
		if wanted ~= step then
			step, dark = wanted, off
			char = CHAR_AMOUNT * step / CHAR_STEPS
			paint(true)
		elseif off ~= dark then
			dark = off
			paint(false)
		end
	end
	local function stop(instant: boolean)
		disconnect()
		dark = false
		local function restore()
			char = 0
			paint(true) -- 적어 둔 값 그대로 (검은색이 0만큼 섞인다)
		end
		local parts = { top }
		for _, ring in rings do
			ring.flame.Enabled = false
			table.insert(parts, ring.part)
		end
		smoke.Enabled = false
		sparks.Enabled = false
		glow.Enabled = false
		for _, part in parts do
			dropAfter(part, if instant then 0 else 4)
		end
		if instant then
			restore()
			return nil
		end
		-- 조금씩 원래 색으로. 그사이 다른 장난이 시작되는 일은 없다 (보호 시간)
		local from = char
		local passed = 0
		return function(dt: number, finish: boolean): boolean
			passed += dt
			if finish or passed >= RECOVER_SECONDS then
				restore()
				return true
			end
			local level = math.ceil((1 - passed / RECOVER_SECONDS) * CHAR_STEPS) / CHAR_STEPS
			if from * level ~= char then
				char = from * level
				paint(true)
			end
			return false
		end
	end
	return { update = update, stop = stop }
end

----------------------------------------------------------------
-- 중력 반전
----------------------------------------------------------------

local function magicBurst(cf: CFrame, size: Vector3, count: number)
	local part = holder(cf, size)
	local e = emitter(part, {
		Texture = SPARK_TEXTURE,
		Color = gradient(Color3.fromRGB(196, 150, 255), Color3.fromRGB(255, 214, 110)),
		LightEmission = 0.5,
		Size = sequence(0.15, 0.55, 0),
		Transparency = sequence(0, 0.1, 1),
		Lifetime = NumberRange.new(1, 1.8),
		Speed = NumberRange.new(3, 7),
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, 3, 0),
		Rate = 0,
	})
	e:Emit(count)
	dropAfter(part, 2.5)
end

local function startGravity(model: Instance, duration: number)
	local base = model:GetAttribute("Base") :: CFrame
	local from = model:GetAttribute("PrankFrom")
	local parts, home, solid = {}, {}, {} -- 파트, 원래 자리, 원래 CanCollide
	local index = {} -- [파트] = 번호
	local disconnect = eachPart(model, function(d)
		if d:IsA("BasePart") and d.Anchored and not index[d] then
			table.insert(parts, d)
			table.insert(home, d.CFrame)
			table.insert(solid, d.CanCollide)
			index[d] = #parts
			d.CanCollide = false -- 움직이는 트리에 사람이 밀리지 않게
		end
	end)
	-- 토퍼까지 포함한 높이. 이 가운데를 축으로 뒤집는다
	local low, high = math.huge, -math.huge
	for i, part in parts do
		local cf, s = base:ToObjectSpace(home[i]), part.Size / 2
		local reach = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
		low, high = math.min(low, cf.Y - reach), math.max(high, cf.Y + reach)
	end
	if low > high then
		low, high = 0, 14
	end
	local half, mid = (high - low) / 2, (high + low) / 2
	local center = base * CFrame.new(0, mid, 0)
	local inverse = center:Inverse()

	local swirl = holder(base * CFrame.new(0, 0.5, 0), Vector3.new(9, 0.4, 9))
	local dust = emitter(swirl, {
		Texture = SPARK_TEXTURE,
		Color = gradient(Color3.fromRGB(150, 130, 255), Color3.fromRGB(255, 220, 130)),
		LightEmission = 0.45,
		Size = sequence(0, 0.35, 0),
		Transparency = sequence(0.2, 0.2, 1),
		Lifetime = NumberRange.new(1.6, 2.6),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(12, 12),
		Acceleration = Vector3.new(0, 1.5, 0),
		Rate = 0,
	})
	local orb: Part? = nil
	local burst, burstBack = false, false
	local moved = {}

	local function place(height: number, turn: number, sway: number)
		local shift = base * CFrame.new(0, height, 0) * CFrame.Angles(turn, 0, sway) * inverse
		for i, cf in home do
			moved[i] = shift * cf
		end
		workspace:BulkMoveTo(parts, moved, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local function update(t: number)
		if t < GRAVITY_TRAVEL then
			if typeof(from) == "Vector3" then
				if not orb then
					orb = holder(CFrame.new(from), Vector3.new(0.7, 0.7, 0.7));
					(orb :: Part).Shape = Enum.PartType.Ball;
					(orb :: Part).Color = Color3.fromRGB(170, 160, 255);
					(orb :: Part).Transparency = 0.2
					emitter(orb :: Part, {
						Texture = SPARK_TEXTURE,
						Color = ColorSequence.new(Color3.fromRGB(255, 220, 130)),
						LightEmission = 0.5,
						Size = sequence(0.5, 0),
						Lifetime = NumberRange.new(0.3, 0.6),
						Speed = NumberRange.new(0, 1),
						Rate = 60,
					})
				end
				(orb :: Part).CFrame = CFrame.new((from + Vector3.new(0, 2, 0)):Lerp(center.Position, smooth(t / GRAVITY_TRAVEL)))
			end
			return
		end
		if orb then
			orb:Destroy()
			orb = nil
		end
		if not burst then
			burst = true
			dust.Rate = 16
			if t < GRAVITY_TRAVEL + 1 then
				magicBurst(center, Vector3.new(6, 8, 6), 60)
			end
		end
		-- 떠오름 → 뒤집힘 → 떠 있기, 끝날 때는 거꾸로
		local k = (t - GRAVITY_TRAVEL) / (GRAVITY_IN - GRAVITY_TRAVEL)
		local left = duration - t
		if left < GRAVITY_OUT then
			k = math.max(0, (left - 0.1) / (GRAVITY_OUT - 0.1))
			if not burstBack then
				burstBack = true
				dust.Rate = 0
				magicBurst(center, Vector3.new(6, 8, 6), 36)
			end
		end
		k = math.clamp(k, 0, 1)
		local up = half + 4 -- 도는 동안 바닥에 닿지 않는 높이
		local rest = half + GRAVITY_LIFT
		local height = if k < 0.4 then mid + (up - mid) * smooth(k / 0.4) else up + (rest - up) * smooth((k - 0.7) / 0.3)
		local turn = math.pi * smooth((k - 0.25) / 0.6)
		local calm = smooth((k - 0.8) / 0.2)
		place(height + math.sin(t * 1.6) * 0.3 * calm, turn, math.sin(t * 1.1) * 0.035 * calm)
	end
	local function stop()
		disconnect()
		if orb then
			orb:Destroy()
		end
		swirl:Destroy()
		for i, part in parts do
			-- 그사이 없어진 장식은 건너뛰고, 남은 것은 적어 둔 자리로 정확하게 돌려놓는다
			if part.Parent then
				part.CFrame = home[i]
				part.CanCollide = solid[i]
			end
		end
		return nil
	end
	return { update = update, stop = stop }
end

----------------------------------------------------------------
-- 휴지 감기
----------------------------------------------------------------

-- 나뭇잎 메시(가장 큰 MeshPart). 휴지 모양은 이 메시에 맞춰 만들었다
local function foliageOf(model: Instance): BasePart?
	local best = nil
	local tree = model:FindFirstChild("Tree")
	for _, d in if tree then tree:GetDescendants() else {} do
		if d:IsA("MeshPart") and (not best or d.Size.X * d.Size.Y * d.Size.Z > best.Size.X * best.Size.Y * best.Size.Z) then
			best = d
		end
	end
	return best
end

local function startTissue(model: Instance)
	local models = ReplicatedStorage:FindFirstChild("PrankModels")
	local source = models and models:FindFirstChild("PrankWrap")
	local foliage = foliageOf(model)
	local from = model:GetAttribute("PrankFrom")
	local base = model:GetAttribute("Base") :: CFrame
	if not source then
		return { update = function() end, stop = function() return nil end }
	end
	-- 트리 크기에 맞춰 늘린다
	local ref = source:GetAttribute("FoliageSize") :: Vector3
	local at, scale = base * CFrame.new(0, 6.5, 0), Vector3.one
	if foliage then
		at, scale = foliage.CFrame, foliage.Size / ref
	end
	local group = Instance.new("Model")
	group.Name = "PrankWrap"
	local strips, tails, paths = {}, {}, {}
	for _, original in source:GetChildren() do
		local kind, number = string.match(original.Name, "^PrankWrap_(%a)(%d+)_")
		if not kind or not original:IsA("BasePart") then
			continue
		end
		local part = original:Clone()
		part.Size = original.Size * scale
		part.CFrame = at * (CFrame.new(original.Position * scale) * original.CFrame.Rotation)
		part.Transparency = 1
		part.CastShadow = false
		part.Parent = group
		local n = tonumber(number) :: number
		local item = { part = part, home = part.CFrame, n = n, shown = false }
		if kind == "S" then
			table.insert(strips, item)
			if string.sub(part.Name, -7) == "_Tissue" then
				paths[n] = part.Position
			end
		else
			table.insert(tails, item)
		end
	end
	group.Parent = fxFolder
	local count = #paths

	-- 풀리면서 날아가는 두루마리와, 거기 이어진 종이 띠
	local roll = Instance.new("Model")
	local rollSource = models:FindFirstChild("PrankTissue")
	for _, original in if rollSource then rollSource:GetChildren() else {} do
		if original:IsA("BasePart") and not string.find(original.Name, "Sheet_Tissue$") and not string.find(original.Name, "Shade$") then
			original:Clone().Parent = roll
		end
	end
	local rollRoot = holder(CFrame.identity, Vector3.new(0.2, 0.2, 0.2))
	rollRoot.Parent = roll
	roll.PrimaryPart = rollRoot
	roll.WorldPivot = CFrame.identity
	local start = holder(CFrame.new(if typeof(from) == "Vector3" then from else base.Position), Vector3.new(0.2, 0.2, 0.2))
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = start
	a1.Parent = rollRoot
	local paper = Instance.new("Beam")
	paper.Attachment0, paper.Attachment1 = a0, a1
	paper.Width0, paper.Width1 = 1, 1
	paper.Color = ColorSequence.new(PAPER_COLOR)
	paper.Transparency = NumberSequence.new(0)
	paper.LightInfluence = 1
	paper.LightEmission = 0
	paper.Segments = 14
	paper.CurveSize0, paper.CurveSize1 = 2, -2
	paper.Parent = rollRoot
	roll.Parent = fxFolder
	local rolling = true
	local function dropRoll()
		if rolling then
			rolling = false
			roll:Destroy()
			start:Destroy()
		end
	end

	-- 감는 길: 휴지 조각 가운데를 바깥으로 조금 밀어 이은 선
	local function pathAt(x: number): Vector3
		local i = math.clamp(math.floor(x), 1, math.max(1, count - 1))
		local p, q = paths[i] or at.Position, paths[math.min(count, i + 1)] or at.Position
		local mid = p:Lerp(q, math.clamp(x - i, 0, 1))
		local out = (mid - at.Position) * Vector3.new(1, 0, 1)
		-- 조각은 한 바퀴의 절반쯤 되므로 가운데 점들이 안쪽에 있다: 트리 겉까지 밀어낸다
		local want = 6.4 - 4.4 * math.clamp((mid.Y - base.Y) / 14, 0, 1)
		local dir = if out.Magnitude > 0.05 then out.Unit else Vector3.xAxis
		return Vector3.new(at.X, mid.Y, at.Z) + dir * want
	end

	local spin = 0
	local function update(t: number, dt: number)
		local x = (t - TISSUE_FLY) / TISSUE_WRAP * count -- 지금까지 감은 조각 수
		for _, item in strips do
			if not item.shown and x >= item.n - 0.4 then
				item.shown = true
				item.part.Transparency = 0
			end
		end
		for _, item in tails do
			if not item.shown and x >= count * item.n / 6 then
				item.shown = true
				item.part.Transparency = 0
			end
			if item.shown then
				-- 늘어진 끝은 위쪽을 잡고 살랑거린다
				local hang = CFrame.new(item.home.Position + Vector3.new(0, item.part.Size.Y / 2, 0))
				local sway = CFrame.Angles(math.sin(t * 1.5 + item.n) * 0.05, 0, math.sin(t * 1.9 + item.n * 2) * 0.06)
				item.part.CFrame = hang * sway * hang:Inverse() * item.home
			end
		end
		if rolling then
			if x >= count then
				dropRoll()
				return
			end
			spin += dt * 14
			local goal
			if x < 0 then
				local k = t / TISSUE_FLY
				goal = start.Position:Lerp(pathAt(1), k) + Vector3.new(0, math.sin(k * math.pi) * 3, 0)
			else
				goal = pathAt(1 + x)
				start.CFrame = CFrame.new(pathAt(math.max(1, x - 0.2)))
			end
			roll:PivotTo(CFrame.new(goal) * CFrame.Angles(0, spin, 0.2))
		end
	end
	local function stop(instant: boolean)
		dropRoll()
		if instant then
			group:Destroy()
			return nil
		end
		local passed = 0
		return function(dt: number, finish: boolean): boolean
			passed += dt
			if finish or passed >= TISSUE_FALL then
				group:Destroy()
				return true
			end
			local k = passed / TISSUE_FALL
			for _, list in { strips, tails } do
				for _, item in list do
					if item.shown then
						item.part.CFrame = item.home * CFrame.Angles(0, 0, k * 0.12 * (if item.n % 2 == 0 then 1 else -1)) - Vector3.new(0, k * k * 5, 0)
						item.part.Transparency = math.max(0, k * 1.6 - 0.6)
					end
				end
			end
			return false
		end
	end
	return { update = update, stop = stop }
end

----------------------------------------------------------------
-- 물 붓기
----------------------------------------------------------------

local function splashAt(position: Vector3, size: number, steam: boolean)
	local part = holder(CFrame.new(position), Vector3.new(size, 1, size))
	emitter(part, {
		Texture = SPARK_TEXTURE,
		Color = ColorSequence.new(WATER_COLOR),
		LightEmission = 0.1,
		Size = sequence(0.5, 0.35, 0.1),
		Transparency = sequence(0.1, 0.3, 1),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(6, 12),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -30, 0),
		Rate = 0,
	}):Emit(if steam then 60 else 34)
	if steam then
		local cloud = emitter(part, {
			Texture = SMOKE_TEXTURE,
			Color = ColorSequence.new(Color3.fromRGB(240, 245, 250)),
			Size = sequence(2, 4.5, 6.5),
			Transparency = sequence(0.9, 0.45, 0.65, 1),
			Lifetime = NumberRange.new(1.6, 2.6),
			Speed = NumberRange.new(4, 7),
			SpreadAngle = Vector2.new(30, 30),
			Acceleration = Vector3.new(0, 2, 0),
			RotSpeed = NumberRange.new(-25, 25),
			Rotation = NumberRange.new(0, 360),
			Rate = 22,
		})
		task.delay(1.4, function()
			cloud.Enabled = false
		end)
	end
	dropAfter(part, 4.5)
end

local function pour(player: Player?, to: Vector3, douse: boolean, target: Player?)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - to).Magnitude > MAX_DISTANCE then
		return
	end
	local from = if root then (root :: BasePart).CFrame:PointToWorldSpace(Vector3.new(1, 0.4, -2)) else to + Vector3.new(0, 2, 6)
	local flat = (to - from) * Vector3.new(1, 0, 1)
	if douse and flat.Magnitude > 4 then
		to -= flat.Unit * 3.5 -- 트리 가운데가 아니라 겉에 맞는다
	end
	local drops = {}
	for i = 1, 9 do
		local drop = holder(CFrame.new(from), Vector3.one * (0.35 + 0.12 * (i % 4)))
		drop.Shape = Enum.PartType.Ball
		drop.Color = WATER_COLOR
		drop.Material = Enum.Material.Glass
		drop.Transparency = 0.25
		table.insert(drops, { part = drop, delay = i * 0.035, side = Vector3.new(math.sin(i * 2.4), math.cos(i * 1.7) * 0.6, math.cos(i * 3.1)) })
	end
	local passed, hit = 0, false
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		passed += dt
		local goal = to
		local targetRoot = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		if targetRoot then
			goal = (targetRoot :: BasePart).Position + Vector3.new(0, 1, 0)
		end
		for _, d in drops do
			local k = math.clamp((passed - d.delay) / 0.45, 0, 1)
			d.part.CFrame = CFrame.new(from:Lerp(goal, k) + d.side * k * 0.8 + Vector3.new(0, math.sin(k * math.pi) * 1.8, 0))
			d.part.Transparency = if k >= 1 then 1 else 0.25
		end
		if not hit and passed > 0.5 then
			hit = true
			splashAt(goal, if douse then 5 else 1.5, douse)
		end
		if passed > 1 then
			connection:Disconnect()
			for _, d in drops do
				d.part:Destroy()
			end
		end
	end)
end

----------------------------------------------------------------
-- 손에 든 아이템: 중력봉 고리, 양동이 물, 성냥 불꽃
----------------------------------------------------------------

local tools = {} -- [Tool] = { kind, welds, ... }

local function prepareTool(tool: Instance)
	local kind = tool:GetAttribute("PrankItem")
	local handle = tool:FindFirstChild("Handle")
	if not kind or not handle or not handle:IsA("BasePart") then
		return nil
	end
	for _, name in { "Flame", "Drips" } do
		local before = handle:FindFirstChild(name)
		if before then
			before:Destroy() -- 다시 준비할 때 두 개가 되지 않게
		end
	end
	local info = { kind = kind, welds = {}, last = handle.Position, tilt = Vector2.zero, speed = Vector2.zero, count = #tool:GetChildren() } :: any
	for _, part in tool:GetChildren() do
		local moving = string.find(part.Name, "_Ring_") or string.find(part.Name, "_Water_")
		local weld = moving and part:FindFirstChild("PartWeld")
		if weld then
			-- C0의 처음 값은 속성에 적어 둔다 (스트리밍으로 다시 준비해도 어긋나지 않게)
			local home = weld:GetAttribute("Home") or weld.C0
			weld:SetAttribute("Home", home)
			table.insert(info.welds, { weld = weld, home = home })
		end
	end
	if kind == "Match" then
		local spot = Instance.new("Attachment")
		spot.Name = "Flame"
		spot.Position = Vector3.new(0, 1.42, 0)
		spot.Parent = handle
		emitter(spot, {
			Texture = FLAME_TEXTURE,
			Color = gradient(Color3.fromRGB(255, 226, 130), Color3.fromRGB(255, 130, 40)),
			LightEmission = 0.5,
			LightInfluence = 0,
			Size = sequence(0.45, 0.35, 0),
			Transparency = sequence(0.3, 0.2, 1),
			Lifetime = NumberRange.new(0.25, 0.45),
			Speed = NumberRange.new(1, 1.6),
			SpreadAngle = Vector2.new(8, 8),
			Rate = 18,
		})
	elseif kind == "Bucket" then
		local spot = Instance.new("Attachment")
		spot.Name = "Drips"
		spot.Position = Vector3.new(0, -0.95, 0)
		spot.Parent = handle
		info.drips = emitter(spot, {
			Texture = SPARK_TEXTURE,
			Color = ColorSequence.new(WATER_COLOR),
			LightEmission = 0.05,
			Size = sequence(0.22, 0.16, 0.05),
			Transparency = sequence(0.1, 0.2, 1),
			Lifetime = NumberRange.new(0.35, 0.6),
			Speed = NumberRange.new(3, 5),
			SpreadAngle = Vector2.new(55, 55),
			Acceleration = Vector3.new(0, -26, 0),
			Rate = 0,
		})
	end
	return info
end

local function animateTool(tool: Instance, info, t: number, dt: number)
	local handle = tool:FindFirstChild("Handle") :: BasePart
	if info.kind == "Wand" then
		for _, item in info.welds do
			item.weld.C0 = CFrame.new(item.home.Position) * CFrame.Angles(0, t * 1.6, 0) * item.home.Rotation
		end
	elseif info.kind == "Bucket" then
		-- 물은 움직임을 늦게 따라가며 출렁인다 (용수철)
		local velocity = (handle.Position - info.last) / math.max(dt, 1 / 240)
		info.last = handle.Position
		local l = handle.CFrame:VectorToObjectSpace(velocity)
		local pull = Vector2.new(math.clamp(l.Z, -20, 20), math.clamp(-l.X, -20, 20)) * 0.012
		info.speed += ((pull - info.tilt) * 60 - info.speed * 5) * math.min(dt, 1 / 30)
		info.tilt += info.speed * math.min(dt, 1 / 30)
		local moving = Vector2.new(velocity.X, velocity.Z).Magnitude > 6
		local wobble = if moving then 0.05 else 0.012
		local tilt = CFrame.Angles(
			math.clamp(info.tilt.X, -0.2, 0.2) + math.sin(t * 6.1) * wobble,
			0,
			math.clamp(info.tilt.Y, -0.2, 0.2) + math.sin(t * 7.7) * wobble
		)
		local surface = CFrame.new(0, -1.09, 0)
		for _, item in info.welds do
			item.weld.C0 = surface * tilt * surface:Inverse() * item.home
		end
		if info.drips then
			info.drips.Rate = if moving and tool:GetAttribute("PrankFilled") then 9 else 0
		end
	end
end

----------------------------------------------------------------
-- 시작
----------------------------------------------------------------

local recovering = {} -- [플롯 모델] = 되돌리는 함수(dt, finish) -> 끝났는지

local function finishRecover(model: Instance)
	local step = recovering[model]
	if step then
		recovering[model] = nil
		step(0, true)
	end
end

local function sync(model: Instance)
	local kind = model:GetAttribute("PrankKind")
	local fx = active[model]
	if fx and (not kind or fx.start ~= model:GetAttribute("PrankStart")) then
		active[model] = nil
		-- 트리가 없어졌거나 주인이 나갔으면 바로, 아니면 천천히 되돌린다
		local instant = not model:IsDescendantOf(workspace) or not model:GetAttribute("OwnerUserId")
		recovering[model] = fx.stop(instant)
		fx = nil
	end
	local startAt, endAt = model:GetAttribute("PrankStart"), model:GetAttribute("PrankEnd")
	if not kind or fx or not startAt or not endAt or typeof(model:GetAttribute("Base")) ~= "CFrame" then
		return
	end
	if not model:IsDescendantOf(workspace) then
		return
	end
	finishRecover(model)
	if kind == "Fire" then
		fx = startFire(model)
	elseif kind == "Gravity" then
		fx = startGravity(model, endAt - startAt)
	elseif kind == "Tissue" then
		fx = startTissue(model)
	else
		return
	end
	fx.start = startAt
	active[model] = fx
end

local function watchPlot(model: Instance)
	model:GetAttributeChangedSignal("PrankKind"):Connect(function()
		sync(model)
	end)
	model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		if active[model] and not model:GetAttribute("OwnerUserId") then
			local fx = active[model]
			active[model] = nil
			fx.stop(true)
		end
		if not model:GetAttribute("OwnerUserId") then
			finishRecover(model)
		end
	end)
	sync(model)
end

function PrankFx.Start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "PrankFx"
	fxFolder.Parent = workspace

	Remotes.PrankEvent.OnClientEvent:Connect(function(kind, player, to, douse, target)
		if kind == "water" and typeof(to) == "Vector3" then
			pour(player, to, douse == true, target)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local t = now()
		for model, fx in active do
			local base = model:GetAttribute("Base")
			local close = typeof(base) == "CFrame" and (base.Position - eye).Magnitude < MAX_DISTANCE
			if close then
				fx.update(math.max(0, t - fx.start), dt)
			end
		end
		for model, step in recovering do
			if step(dt, false) then
				recovering[model] = nil
			end
		end
		for _, tool in CollectionService:GetTagged("PrankTool") do
			local handle = tool:FindFirstChild("Handle")
			if handle and tool:IsDescendantOf(workspace) and (handle.Position - eye).Magnitude < TOOL_DISTANCE then
				-- 조각이 늦게 들어오면 다시 준비한다
				if not tools[tool] or tools[tool].count ~= #tool:GetChildren() then
					tools[tool] = prepareTool(tool)
				end
				if tools[tool] then
					animateTool(tool, tools[tool], os.clock(), dt)
				end
			end
		end
	end)
	CollectionService:GetInstanceRemovedSignal("PrankTool"):Connect(function(tool)
		if not tool:IsDescendantOf(game) then
			tools[tool] = nil
		end
	end)

	local plots = workspace:WaitForChild("Plots")
	plots.ChildAdded:Connect(watchPlot)
	plots.ChildRemoved:Connect(function(model)
		local fx = active[model]
		active[model] = nil
		if fx then
			fx.stop(true)
		end
		finishRecover(model)
	end)
	for _, model in plots:GetChildren() do
		watchPlot(model)
	end
end

return PrankFx
