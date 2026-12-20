-- 하늘·눈 그리기 (내 화면에서만 바꾼다. 언제 바뀌는지는 서버 src/server/Weather.luau가 정한다)
--
-- 하늘: 낮 → 노을 → 저녁 → 밤 → 저녁 → 노을 → 낮 ... 을 왔다갔다한다. 머무는 시간은 Config.SKY_*_SECONDS
--   단계별 모양은 아래 SKY_LOOKS. 시각(ClockTime)·밝기·빛 색·Atmosphere 색을 단계 사이에서 부드럽게 섞는다
--   밤에는 맵 가로등 불빛(LAMP_FOLDERS 안의 Light)을 lamp 배수만큼 밝게 한다
-- 눈: Workspace 속성 Snowing이 true면 내 카메라 위에서 눈송이가 떨어진다. 그치고 내릴 때 Config.SNOW_FADE_SECONDS 동안 서서히 바뀐다
--   통나무 산장 같은 실내(아래 SHELTER_*)에 들어가 있으면 눈이 내리지 않는다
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

-- 눈이 안 들어오는 실내: 내 캐릭터나 카메라가 이 상자 안에 있으면 눈을 멈추고 떨어지던 눈송이도 지운다
--   빙어 체험 존 통나무 산장(IceFishingZone.LogCabin): 충돌 파트(바닥·벽)를 감싼 상자 + 지붕 높이
--   그 밖에 속성 NoSnow = true인 모델·파트: 그 상자 그대로
local SHELTER_ROOF_EXTRA = 8 -- 산장 벽 위로 지붕까지 더 올리는 높이(스터드)
local SHELTER_REFRESH = 2 -- 실내 상자를 다시 찾는 간격(초). 맵이 늦게 들어와도 잡힌다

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

local function makeSnow(): (BasePart, ParticleEmitter)
	local part = Instance.new("Part")
	part.Name = "LocalSnow"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(Config.SNOW_AREA, 1, Config.SNOW_AREA)

	local e = Instance.new("ParticleEmitter")
	e.Name = "Snow"
	e.Texture = Config.SNOW_TEXTURE
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.Speed = NumberRange.new(4, 7)
	e.Lifetime = NumberRange.new(8, 11)
	e.Acceleration = Vector3.new(0.8, -1.2, 0.4) -- 살짝 바람에 날리며 떨어진다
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

type Shelter = { cf: CFrame, half: Vector3 }

-- 산장 충돌 파트(Collision 폴더)를 바닥 파트 기준으로 감싼 상자 (문 앞 매트·문 위 등불은 빠진다)
local function cabinShelter(cabin: Instance): Shelter?
	local collision = cabin:FindFirstChild("Collision")
	local floor = collision and collision:FindFirstChild("Floor")
	if not (floor and floor:IsA("BasePart")) then
		return nil
	end
	local frame = floor.CFrame
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in (collision :: Instance):GetChildren() do
		if p:IsA("BasePart") then
			local h = p.Size / 2
			for _, c in { Vector3.new(-1, -1, -1), Vector3.new(1, 1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, -1, -1),
				Vector3.new(1, -1, 1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1), Vector3.new(-1, -1, 1) } do
				local v = frame:PointToObjectSpace((p.CFrame * CFrame.new(h * c)).Position)
				lo = lo:Min(v)
				hi = hi:Max(v)
			end
		end
	end
	hi += Vector3.new(0, SHELTER_ROOF_EXTRA, 0)
	return { cf = frame * CFrame.new((lo + hi) / 2), half = (hi - lo) / 2 }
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
		if d:GetAttribute("NoSnow") == true then
			if d:IsA("Model") then
				local cf, size = d:GetBoundingBox()
				table.insert(list, { cf = cf, half = size / 2 })
			elseif d:IsA("BasePart") then
				table.insert(list, { cf = d.CFrame, half = d.Size / 2 })
			end
		end
	end
	return list
end

local function insideAny(shelters: { Shelter }, pos: Vector3): boolean
	for _, s in shelters do
		local v = s.cf:PointToObjectSpace(pos)
		if math.abs(v.X) <= s.half.X and math.abs(v.Y) <= s.half.Y and math.abs(v.Z) <= s.half.Z then
			return true
		end
	end
	return false
end

function Weather.Start()
	local steps, total = buildSteps()
	local atmo = findAtmosphere()
	if Config.SKY_CYCLE_ENABLED then
		watchLamps()
	end

	local snowPart, snowEmitter
	if Config.SNOW_ENABLED then
		snowPart, snowEmitter = makeSnow()
	end
	local snowAmount = 0 -- 0 = 안 옴, 1 = 가장 많이
	local lampTimer = 0
	local shelters: { Shelter } = {}
	local shelterTimer = SHELTER_REFRESH -- 처음 프레임에 바로 찾는다
	local wasInside = false
	local player = game:GetService("Players").LocalPlayer

	RunService.RenderStepped:Connect(function(dt)
		-- 눈
		local snowing = workspace:GetAttribute("Snowing") == true
		local fadeStep = dt / math.max(Config.SNOW_FADE_SECONDS, 0.01)
		if snowing then
			snowAmount = math.min(1, snowAmount + fadeStep)
		else
			snowAmount = math.max(0, snowAmount - fadeStep)
		end
		if snowPart and snowEmitter then
			shelterTimer += dt
			if shelterTimer >= SHELTER_REFRESH then
				shelterTimer = 0
				shelters = findShelters()
			end
			local cam = workspace.CurrentCamera
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local inside = (cam ~= nil and insideAny(shelters, cam.CFrame.Position))
				or (root ~= nil and root:IsA("BasePart") and insideAny(shelters, root.Position))
			if inside and not wasInside then
				snowEmitter:Clear() -- 지붕을 뚫고 떨어지던 눈송이를 지운다
			end
			wasInside = inside
			snowEmitter.Rate = if inside then 0 else Config.SNOW_RATE * snowAmount
			if cam then
				snowPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, SNOW_HEIGHT, 0))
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
