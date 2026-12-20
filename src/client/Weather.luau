-- 하늘·눈 그리기 (내 화면에서만 바꾼다. 언제 바뀌는지는 서버 src/server/Weather.luau가 정한다)
--
-- 하늘: 낮 → 노을 → 저녁 → 밤 → 저녁 → 노을 → 낮 ... 을 왔다갔다한다. 머무는 시간은 Config.SKY_*_SECONDS
--   단계별 모양은 아래 SKY_LOOKS. 시각(ClockTime)·밝기·빛 색·Atmosphere 색을 단계 사이에서 부드럽게 섞는다
--   밤에는 맵 가로등 불빛(LAMP_FOLDERS 안의 Light)을 lamp 배수만큼 밝게 한다
-- 눈: Workspace 속성 Snowing이 true면 내 카메라 위에서 눈송이가 떨어진다. 그치고 내릴 때 Config.SNOW_FADE_SECONDS 동안 서서히 바뀐다
--   눈송이는 지붕을 뚫지 않는다: 통나무 산장 같은 건물 위로 가는 눈송이는 지붕 높이에서 사라진다(아래 SNOW_GRID·SHELTER_*)
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Weather = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- 단계별 하늘 모양
--   clock      하루 중 시각 (13 = 한낮, 17.7 = 해가 지평선에 걸림, 18.4 = 해 진 직후, 21.5 = 달 뜬 밤)
--   brightness 햇빛·달빛 세기     exposure 화면 전체 밝기 보정
--   ambient    그늘 색            outdoor  바깥 그늘 색        shift 햇빛 받는 면에 더해지는 색
--   atmo*      Atmosphere 색·먼 하늘 색·짙기·해 주변 빛·뿌연 정도
--   lamp       맵 불빛 밝기 배수 (1이면 Studio에 정한 그대로)
local SKY_LOOKS = {
	Day = { -- 해가 조금 기운 오후. 눈 덮인 맵이 눈부시지 않게 햇빛·노출을 낮춘다
		clock = 15, brightness = 1.7, exposure = -0.3,
		ambient = rgb(96, 100, 114), outdoor = rgb(112, 116, 132), shift = rgb(0, 0, 0),
		atmoColor = rgb(196, 204, 220), atmoDecay = rgb(104, 122, 152), atmoDensity = 0.32, atmoGlare = 0, atmoHaze = 1.2,
		lamp = 0.7,
	},
	Sunset = { -- 붉은 노을: 해가 지평선에 걸리고 하늘과 빛이 붉다
		clock = 17.85, brightness = 2.2, exposure = 0,
		ambient = rgb(132, 78, 84), outdoor = rgb(184, 92, 82), shift = rgb(255, 84, 56),
		atmoColor = rgb(255, 128, 106), atmoDecay = rgb(204, 58, 58), atmoDensity = 0.34, atmoGlare = 0.8, atmoHaze = 2,
		lamp = 1,
	},
	Evening = {
		clock = 18.4, brightness = 1.4, exposure = 0.05,
		ambient = rgb(92, 90, 132), outdoor = rgb(112, 104, 152), shift = rgb(196, 120, 156),
		atmoColor = rgb(176, 152, 196), atmoDecay = rgb(96, 80, 146), atmoDensity = 0.34, atmoGlare = 0.2, atmoHaze = 1.2,
		lamp = 1.4,
	},
	Night = {
		clock = 21.5, brightness = 1, exposure = 0.2,
		ambient = rgb(70, 80, 116), outdoor = rgb(90, 104, 150), shift = rgb(120, 140, 200),
		atmoColor = rgb(92, 102, 142), atmoDecay = rgb(40, 50, 92), atmoDensity = 0.34, atmoGlare = 0, atmoHaze = 0.5,
		lamp = 1.8,
	},
}

-- 눈 오는 동안 하늘을 조금 뿌옇게 한다 (눈이 가장 많을 때 더하는 값)
local SNOW_EXTRA_DENSITY = 0.08
local SNOW_EXTRA_HAZE = 1

-- 밤에 밝게 할 불빛이 든 Workspace 폴더 (트리 자리 Plots의 불빛은 건드리지 않는다)
local LAMP_FOLDERS = { "MapLamps", "MapDecor", "IceFishingZone" }
local LAMP_UPDATE_INTERVAL = 0.5 -- 불빛 밝기를 고치는 간격(초)

local SNOW_HEIGHT = 45 -- 카메라 위 몇 스터드에서 눈이 시작되는지

-- 지붕 아래로는 눈이 안 들어오게 한다: 눈송이는 무엇에도 부딪히지 않아서 그냥 두면 지붕을 뚫는다
--   그래서 눈 판을 SNOW_GRID x SNOW_GRID 칸으로 나누고, 눈송이가 지붕 쪽으로 날아갈 수 있는 칸은
--   눈송이가 지붕 꼭대기 높이에 닿을 때 사라지게 수명을 맞춘다(지붕 위에 내려앉는 것처럼 보인다). 바깥 눈은 그대로 내린다
--   막는 곳: 빙어 체험 존 통나무 산장(IceFishingZone.LogCabin, 충돌 파트를 감싼 상자 + 지붕 높이)
--            그 밖에 속성 NoSnow = true인 모델·파트(그 상자 그대로)
local SNOW_GRID = 8 -- 눈 판을 한 변에 몇 칸으로 나누는지
local SHELTER_ROOF_EXTRA = 9.5 -- 산장 벽(충돌 파트) 위로 용마루까지 더 올리는 높이(스터드)
local SHELTER_ABOVE = 1 -- 지붕 꼭대기보다 이만큼 위에서 눈송이가 사라진다
local SHELTER_REFRESH = 2 -- 막는 곳을 다시 찾는 간격(초). 맵이 늦게 들어와도 잡힌다
local SNOW_CLASSIFY_INTERVAL = 0.2 -- 칸마다 막을지 다시 정하는 간격(초)
-- 눈송이가 바람(Acceleration +X, +Z)에 떠밀려 가는 가장 먼 거리. 이 범위 안에 막는 곳이 있으면 그 칸은 지붕 높이에서 끊는다
local SNOW_DRIFT_X = 32
local SNOW_DRIFT_Z = 16
local SNOW_SPREAD_MARGIN = 8 -- 퍼지는 각도(SpreadAngle) 때문에 사방으로 더 보는 거리
local SNOW_CUT_SPEED = 5.5 -- 끊는 칸의 눈송이 처음 속도(일정해야 사라지는 높이를 맞출 수 있다)
local SNOW_FALL_ACCEL = 1.2 -- 아래 Acceleration의 아래쪽 값과 같게

local function smooth(a: number): number
	return a * a * (3 - 2 * a)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- 한 바퀴 순서: 낮 → 노을 → 저녁 → 밤 → 저녁 → 노을 → (처음으로). 단계마다 머문 뒤 다음 단계로 천천히 넘어간다
local function buildSteps()
	local hold = {
		Day = Config.SKY_DAY_SECONDS,
		Sunset = Config.SKY_SUNSET_SECONDS,
		Evening = Config.SKY_EVENING_SECONDS,
		Night = Config.SKY_NIGHT_SECONDS,
	}
	local order = { "Day", "Sunset", "Evening", "Night", "Evening", "Sunset" }
	local steps = {}
	local total = 0
	for i, name in order do
		local nextName = order[i % #order + 1]
		table.insert(steps, { from = name, to = name, length = hold[name] })
		table.insert(steps, { from = name, to = nextName, length = Config.SKY_CHANGE_SECONDS })
		total += hold[name] + Config.SKY_CHANGE_SECONDS
	end
	return steps, total
end

-- 지금 시각의 하늘: 두 단계와 섞는 비율
local function skyAt(steps, total: number, elapsed: number)
	local t = elapsed % total
	for _, step in steps do
		if t < step.length then
			return SKY_LOOKS[step.from], SKY_LOOKS[step.to], smooth(t / math.max(step.length, 0.001))
		end
		t -= step.length
	end
	return SKY_LOOKS.Sunset, SKY_LOOKS.Sunset, 0
end

local function findAtmosphere(): Atmosphere
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Parent = Lighting
	end
	return atmo
end

-- 맵 불빛: 처음 밝기를 기억해 두고 배수만 곱한다
local lampBase: { [Light]: number } = setmetatable({}, { __mode = "k" }) :: any

local function trackLight(inst: Instance)
	if inst:IsA("Light") and lampBase[inst] == nil then
		lampBase[inst] = inst.Brightness
	end
end

local function watchLamps()
	for _, name in LAMP_FOLDERS do
		task.spawn(function()
			local folder = workspace:WaitForChild(name, 30)
			if not folder then
				return
			end
			for _, d in folder:GetDescendants() do
				trackLight(d)
			end
			folder.DescendantAdded:Connect(trackLight)
		end)
	end
end

local function makeSnowTile(size: number): (BasePart, ParticleEmitter)
	local part = Instance.new("Part")
	part.Name = "LocalSnow"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(size, 1, size)

	local e = Instance.new("ParticleEmitter")
	e.Name = "Snow"
	e.Texture = Config.SNOW_TEXTURE
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.Speed = NumberRange.new(4, 7)
	e.Lifetime = NumberRange.new(8, 11)
	e.Acceleration = Vector3.new(0.8, -SNOW_FALL_ACCEL, 0.4) -- 살짝 바람에 날리며 떨어진다
	e.Drag = 0.3
	e.SpreadAngle = Vector2.new(15, 15)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.5),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.08, 0.1),
		NumberSequenceKeypoint.new(0.85, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Color = ColorSequence.new(Color3.new(1, 1, 1))
	e.LightEmission = 0.2
	e.LightInfluence = 0.6 -- 밤에는 눈도 조금 어둡게 보인다
	e.LockedToPart = false -- 카메라를 따라 판이 움직여도 이미 떨어지는 눈은 그 자리에 남는다
	e.Parent = part

	part.Parent = workspace
	return part, e
end

-- 막는 곳: 월드 기준 가로·세로 범위와 지붕 꼭대기 높이
type Shelter = { minX: number, maxX: number, minZ: number, maxZ: number, top: number }

local CORNERS = {
	Vector3.new(-1, -1, -1), Vector3.new(1, 1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, -1, -1),
	Vector3.new(1, -1, 1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1), Vector3.new(-1, -1, 1),
}

local function addBox(box: Shelter, cf: CFrame, size: Vector3)
	local h = size / 2
	for _, c in CORNERS do
		local v = (cf * CFrame.new(h * c)).Position
		box.minX = math.min(box.minX, v.X)
		box.maxX = math.max(box.maxX, v.X)
		box.minZ = math.min(box.minZ, v.Z)
		box.maxZ = math.max(box.maxZ, v.Z)
		box.top = math.max(box.top, v.Y)
	end
end

local function emptyBox(): Shelter
	return { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge, top = -math.huge }
end

-- 산장: 충돌 파트(바닥·벽)를 감싼 상자 (문 앞 매트·문 위 등불은 빠진다) + 지붕 높이
local function cabinShelter(cabin: Instance): Shelter?
	local collision = cabin:FindFirstChild("Collision")
	if not collision then
		return nil
	end
	local box = emptyBox()
	for _, p in collision:GetChildren() do
		if p:IsA("BasePart") then
			addBox(box, p.CFrame, p.Size)
		end
	end
	if box.top == -math.huge then
		return nil
	end
	box.top += SHELTER_ROOF_EXTRA
	return box
end

local function findShelters(): { Shelter }
	local list = {}
	local zone = workspace:FindFirstChild("IceFishingZone")
	local cabin = zone and zone:FindFirstChild("LogCabin")
	if cabin then
		local s = cabinShelter(cabin)
		if s then
			table.insert(list, s)
		end
	end
	for _, d in workspace:GetDescendants() do
		if d:GetAttribute("NoSnow") == true and (d:IsA("Model") or d:IsA("BasePart")) then
			local box = emptyBox()
			if d:IsA("Model") then
				local cf, size = d:GetBoundingBox()
				addBox(box, cf, size)
			else
				addBox(box, (d :: BasePart).CFrame, (d :: BasePart).Size)
			end
			table.insert(list, box)
		end
	end
	return list
end

-- 이 칸(x0~x1, z0~z1)에서 나온 눈송이가 닿을 수 있는 막는 곳 중 가장 높은 지붕. 없으면 nil
local function coveredTop(shelters: { Shelter }, x0: number, x1: number, z0: number, z1: number): number?
	local ax0, ax1 = x0 - SNOW_SPREAD_MARGIN, x1 + SNOW_DRIFT_X + SNOW_SPREAD_MARGIN
	local az0, az1 = z0 - SNOW_SPREAD_MARGIN, z1 + SNOW_DRIFT_Z + SNOW_SPREAD_MARGIN
	local top = nil
	for _, s in shelters do
		if ax0 <= s.maxX and ax1 >= s.minX and az0 <= s.maxZ and az1 >= s.minZ then
			top = if top then math.max(top, s.top) else s.top
		end
	end
	return top
end

function Weather.Start()
	local steps, total = buildSteps()
	local atmo = findAtmosphere()
	if Config.SKY_CYCLE_ENABLED then
		watchLamps()
	end

	-- 눈 판 칸들. 칸 자리는 월드 격자에 맞춰 카메라를 따라간다(같은 자리 칸은 늘 같은 방식으로 내린다)
	local tileSize = Config.SNOW_AREA / SNOW_GRID
	local tiles: { { part: BasePart, emitter: ParticleEmitter, cut: boolean, cutTop: number? } } = {}
	if Config.SNOW_ENABLED then
		for _ = 1, SNOW_GRID * SNOW_GRID do
			local part, emitter = makeSnowTile(tileSize)
			table.insert(tiles, { part = part, emitter = emitter, cut = false, cutTop = nil })
		end
	end
	local normalSpeed = if tiles[1] then tiles[1].emitter.Speed else NumberRange.new(4, 7)
	local normalLifetime = if tiles[1] then tiles[1].emitter.Lifetime else NumberRange.new(8, 11)
	local normalDrag = if tiles[1] then tiles[1].emitter.Drag else 0.3
	local snowAmount = 0 -- 0 = 안 옴, 1 = 가장 많이
	local lampTimer = 0
	local shelters: { Shelter } = {}
	local shelterTimer = SHELTER_REFRESH -- 처음 프레임에 바로 찾는다
	local classifyTimer = SNOW_CLASSIFY_INTERVAL

	RunService.RenderStepped:Connect(function(dt)
		-- 눈
		local snowing = workspace:GetAttribute("Snowing") == true
		local fadeStep = dt / math.max(Config.SNOW_FADE_SECONDS, 0.01)
		if snowing then
			snowAmount = math.min(1, snowAmount + fadeStep)
		else
			snowAmount = math.max(0, snowAmount - fadeStep)
		end
		local cam = workspace.CurrentCamera
		if #tiles > 0 and cam then
			shelterTimer += dt
			if shelterTimer >= SHELTER_REFRESH then
				shelterTimer = 0
				shelters = findShelters()
			end
			local camPos = cam.CFrame.Position
			local emitY = camPos.Y + SNOW_HEIGHT
			local gx = math.floor(camPos.X / tileSize) - SNOW_GRID / 2
			local gz = math.floor(camPos.Z / tileSize) - SNOW_GRID / 2
			classifyTimer += dt
			local classify = classifyTimer >= SNOW_CLASSIFY_INTERVAL
			if classify then
				classifyTimer = 0
			end
			local rate = Config.SNOW_RATE * snowAmount / #tiles
			for i, tile in tiles do
				local ix = (i - 1) % SNOW_GRID
				local iz = (i - 1) // SNOW_GRID
				local x0 = (gx + ix) * tileSize
				local z0 = (gz + iz) * tileSize
				tile.part.CFrame = CFrame.new(x0 + tileSize / 2, emitY, z0 + tileSize / 2)
				if classify then
					tile.cutTop = coveredTop(shelters, x0, x0 + tileSize, z0, z0 + tileSize)
				end
				local e = tile.emitter
				local top = tile.cutTop
				if top then
					-- 지붕 꼭대기 높이에 닿을 때 수명이 다하게: 떨어지는 거리 = 속도 * t + 가속/2 * t^2
					local fall = emitY - (top + SHELTER_ABOVE)
					if fall <= 0 then
						e.Rate = 0
					else
						local v = SNOW_CUT_SPEED
						local t = (-v + math.sqrt(v * v + 2 * SNOW_FALL_ACCEL * fall)) / SNOW_FALL_ACCEL
						if not tile.cut then
							tile.cut = true
							e.Speed = NumberRange.new(v)
							e.Drag = 0
						end
						e.Lifetime = NumberRange.new(t) -- 카메라 높이가 바뀌면 바로 맞춘다
						e.Rate = rate
					end
				else
					if tile.cut then
						tile.cut = false
						e.Speed = normalSpeed
						e.Lifetime = normalLifetime
						e.Drag = normalDrag
					end
					e.Rate = rate
				end
			end
		end

		-- 하늘
		if not Config.SKY_CYCLE_ENABLED then
			return
		end
		local start = workspace:GetAttribute("SkyCycleStart")
		if typeof(start) ~= "number" then
			return
		end
		local a, b, t = skyAt(steps, total, workspace:GetServerTimeNow() - start)
		Lighting.ClockTime = lerp(a.clock, b.clock, t)
		Lighting.Brightness = lerp(a.brightness, b.brightness, t)
		Lighting.ExposureCompensation = lerp(a.exposure, b.exposure, t)
		Lighting.Ambient = a.ambient:Lerp(b.ambient, t)
		Lighting.OutdoorAmbient = a.outdoor:Lerp(b.outdoor, t)
		Lighting.ColorShift_Top = a.shift:Lerp(b.shift, t)
		if atmo.Parent then
			atmo.Color = a.atmoColor:Lerp(b.atmoColor, t)
			atmo.Decay = a.atmoDecay:Lerp(b.atmoDecay, t)
			atmo.Density = lerp(a.atmoDensity, b.atmoDensity, t) + SNOW_EXTRA_DENSITY * snowAmount
			atmo.Glare = lerp(a.atmoGlare, b.atmoGlare, t) * (1 - snowAmount)
			atmo.Haze = lerp(a.atmoHaze, b.atmoHaze, t) + SNOW_EXTRA_HAZE * snowAmount
		end

		lampTimer += dt
		if lampTimer >= LAMP_UPDATE_INTERVAL then
			lampTimer = 0
			local mult = lerp(a.lamp, b.lamp, t)
			for light, base in lampBase do
				if light.Parent then
					light.Brightness = base * mult
				end
			end
		end
	end)
end

return Weather
