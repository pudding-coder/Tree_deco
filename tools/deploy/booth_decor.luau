--!strict
-- 광장 둘레 마켓 부스 네 개 둘레 눈밭 꾸미기 (place_market_booths2.luau가 부른다).
-- 부스마다 테마가 다르다 (레퍼런스: 구역별 조경 아이디어):
--   룰렛    = 캔디 케인 거리 (빨강·아이보리·분홍): 캐릭터보다 큰 사탕 지팡이, 페퍼민트 바닥 타일, 막대사탕, 사탕 지팡이 가로등, 리본 선물 상자
--   업그레이드 = 산타의 장난감 마을 (원목·빨강·골드): 큰 호두까기 인형, 장난감 기차와 철로, 진저브레드 쿠키, 흔들목마, 선물 더미
--   물약    = 눈꽃 마법 정원 (보라·하늘색·은색): 큰 스노우글로브, 빛나는 얼음 수정, 눈꽃 조명, 큰 물약병, 마법 가루 반짝이
--   트리효과 = 오너먼트 숲 (짙은 초록·골드·버건디): 크기가 다른 큰 오너먼트, 황금빛 루돌프, 오너먼트 아치, 별 단 작은 트리
-- 네 부스 모두 광장에 있는 눈사람·크리스마스 트리·식탁(Workspace.MapDecor["map deco"])을 복사해 같이 놓는다.
--
-- 자리는 부스 기준 Blender 좌표(bx = 부스 가로, by = 앞뒤, by < 0이 광장 쪽)다. 부스 바닥 크기는 색 표 json의 lo·hi.
-- yaw: 0이면 모델 앞(-Z)이 광장을 본다. 180이면 바깥(트리 구역)을 본다.
-- Creator Store 무료 모델은 assets/models/store/<에셋 ID>.rbxm (스크립트 없음. 용접·제약·소리는 버린다).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local function rgb(r: number, g: number, b: number): any
	return Color3.fromRGB(r, g, b)
end

local RED, CREAM, PINK, GOLD = rgb(200, 30, 40), rgb(250, 240, 225), rgb(255, 150, 190), rgb(230, 180, 60)
local GREEN, BURGUNDY, WHITE = rgb(30, 110, 60), rgb(120, 20, 40), rgb(245, 245, 250)
local PURPLE, SKY, SILVER = rgb(140, 90, 210), rgb(140, 200, 255), rgb(205, 210, 225)
local WOOD = rgb(150, 95, 55)

-- 놓을 것. store = Creator Store 에셋 ID / plaza = 광장 모델 이름 / gifts·balls·arch = 파트로 만든다
-- h = 높이, size = 가장 긴 변, scale = 배율. solid = false면 지나갈 수 있다. gold = 금색으로 칠한다 (텍스처 없는 모델만)
-- pedestal = 그 색 금박 받침 위에 올린다 (루돌프: 모델에 텍스처가 있어 색을 바꿀 수 없어서)
-- light = 점광원 {색, 범위}, sparkle = 마법 가루 반짝이 색, top = 꼭대기에 얹을 별 (트리)
local CANE, CANE2, CANE_LAMP, LOLLIPOP, PEPPERMINT = 86092775892310, 11886074683, 1185729743, 14812315349, 12788470628
local NUTCRACKER, NUTCRACKER2, TRAIN, ROCKING_HORSE, GINGERBREAD = 6354537066, 101569956513407, 262702702, 4722865973, 15416100949
local GLOBE, GLOBE2, CRYSTAL, CRYSTAL2, POTION, POTION2 = 15544065823, 194889143, 132757970707421, 188986094, 2216504761, 8677090207
local FLAKE_LAMP, SNOWFLAKE = 2560618109, 660550925
local ORN1, ORN2, ORN3, ORN4, REINDEER, TREE1, TREE2, STAR = 41952776, 5843691439, 2624954088, 4493356974, 2373996703, 91115027995235, 11765164778, 18342945877

local function both(list: { any }, e: any)
	-- 앞(광장 쪽)과 뒤(트리 구역 쪽)에 하나씩: 뒤는 by·bx를 뒤집고 바깥을 보게 한다
	local a = table.clone(e)
	table.insert(list, a)
	local b = table.clone(e)
	b.bx, b.by, b.yaw = -e.bx, -e.by, (e.yaw or 0) + 180
	b.flip = true
	table.insert(list, b)
end
local function pair(list: { any }, e: any)
	-- 가로로 마주 보게 둘: 왼쪽(bx < 0)과 오른쪽
	local a = table.clone(e)
	table.insert(list, a)
	local b = table.clone(e)
	b.bx = -e.bx
	b.yaw = e.mirrorYaw or e.yaw
	table.insert(list, b)
end

local THEMES = {}

-- 룰렛: 캔디 케인 거리
do
	local L = {}
	for i, p in { { 0, -12.6 }, { 1.4, -15.8 }, { -0.4, -19.0 }, { 1.0, -22.2 } } do
		both(L, { store = PEPPERMINT, size = 3.0, bx = p[1], by = p[2], yaw = i * 40, solid = false })
	end
	both(L, { store = CANE, h = 9, bx = -5.2, by = -12.6, yaw = 0 })
	both(L, { store = CANE, h = 9, bx = 5.2, by = -12.6, yaw = 180 })
	both(L, { gifts = { RED, CREAM }, ribbon = GOLD, bx = -9.5, by = -12.9 })
	both(L, { gifts = { PINK, CREAM }, ribbon = RED, bx = 9.5, by = -12.9 })
	both(L, { store = LOLLIPOP, h = 6.5, bx = -14.2, by = -13.2, yaw = 0 })
	both(L, { store = LOLLIPOP, h = 6.0, bx = 14.2, by = -13.2, yaw = 20 })
	both(L, { store = CANE2, h = 6, bx = -17.4, by = -14.6, yaw = 30 })
	both(L, { store = CANE2, h = 6, bx = 17.4, by = -14.6, yaw = 150 })
	-- 사탕 지팡이 가로등은 앞에만 (뒤는 부스 뒤에서 가로등으로 가는 전구 줄 바로 아래라 낮은 사탕 지팡이)
	table.insert(L, { store = CANE_LAMP, h = 12, bx = -21.0, by = -12.4, yaw = 0, light = { rgb(255, 210, 160), 16 } })
	table.insert(L, { store = CANE_LAMP, h = 12, bx = 21.0, by = -12.4, yaw = 0, light = { rgb(255, 210, 160), 16 } })
	table.insert(L, { store = CANE, h = 7.5, bx = -21.0, by = 12.6, yaw = 180 })
	table.insert(L, { store = CANE, h = 7.5, bx = 21.0, by = 12.6, yaw = 0 })
	table.insert(L, { plaza = "Snowman", bx = -24.0, by = -4.0, yaw = 0 })
	table.insert(L, { plaza = "Festive Table", bx = -25.5, by = 6.5, yaw = 90 })
	table.insert(L, { plaza = "Christmas Tree", h = 12, bx = 24.5, by = 5.0 })
	table.insert(L, { gifts = { RED, PINK, CREAM }, ribbon = GOLD, bx = 23.0, by = -4.5, big = true })
	THEMES.Booth2Roulette = L
end

-- 업그레이드: 산타의 장난감 마을
do
	local L = {}
	table.insert(L, { store = NUTCRACKER, h = 9, bx = -6.0, by = -10.2, yaw = 0 })
	table.insert(L, { store = NUTCRACKER, h = 9, bx = 6.0, by = -10.2, yaw = 0 })
	table.insert(L, { store = NUTCRACKER2, h = 9, bx = -6.0, by = 10.2, yaw = 180 })
	table.insert(L, { store = NUTCRACKER2, h = 9, bx = 6.0, by = 10.2, yaw = 180 })
	both(L, { store = TRAIN, size = 12, bx = 13.5, by = -12.6, yaw = 0 })
	both(L, { store = GINGERBREAD, h = 6, bx = -15.5, by = -11.2, yaw = 0, keepCharacter = true })
	both(L, { store = ROCKING_HORSE, h = 3.6, bx = -10.4, by = -11.6, yaw = 90 })
	table.insert(L, { gifts = { RED, GREEN, GOLD }, ribbon = WHITE, bx = -19.8, by = -9.6, big = true })
	table.insert(L, { gifts = { RED, WOOD }, ribbon = GOLD, bx = 22.5, by = -9.4 })
	table.insert(L, { plaza = "Snowman", bx = 24.0, by = 1.5, yaw = 0 })
	table.insert(L, { plaza = "Festive Table", bx = 23.8, by = 10.5, yaw = 90 })
	table.insert(L, { plaza = "Christmas Tree", h = 12, bx = -23.5, by = 9.0 })
	THEMES.Booth2Upgrade = L
end

-- 물약: 눈꽃 마법 정원
do
	local L = {}
	local ice = { rgb(150, 210, 255), 10 }
	local dust = rgb(200, 150, 255)
	both(L, { store = GLOBE, h = 7, bx = -8.0, by = -11.0, yaw = 0, light = { rgb(190, 160, 255), 12 }, sparkle = dust })
	both(L, { store = GLOBE2, h = 5, bx = 8.0, by = -11.4, yaw = 0 })
	both(L, { store = CRYSTAL, h = 5, bx = -12.8, by = -10.6, yaw = 0, light = ice, sparkle = rgb(170, 220, 255), glow = SKY })
	both(L, { store = CRYSTAL2, h = 3.0, bx = -16.3, by = -12.6, yaw = 30, glow = PURPLE })
	both(L, { store = CRYSTAL, h = 4, bx = 12.6, by = -10.4, yaw = 60, light = ice, glow = SKY })
	table.insert(L, { store = POTION, h = 6, bx = -20.6, by = -11.0, yaw = 0, sparkle = dust })
	both(L, { store = POTION2, h = 5, bx = 16.2, by = -11.4, yaw = 0, sparkle = rgb(150, 230, 255) })
	table.insert(L, { store = FLAKE_LAMP, h = 12, bx = -21.5, by = -6.0, yaw = 90, keepLights = true })
	table.insert(L, { store = SNOWFLAKE, size = 7, bx = -13.0, by = 15.0, yaw = 180, glow = SKY, neon = true })
	table.insert(L, { plaza = "Snowman", bx = -24.8, by = 1.5, yaw = 0 })
	table.insert(L, { plaza = "Christmas Tree", h = 12, bx = -23.0, by = 11.0 })
	table.insert(L, { plaza = "Festive Table", bx = 23.0, by = 7.0, yaw = 90 })
	THEMES.Booth2Potion = L
end

-- 트리효과: 오너먼트 숲
do
	local L = {}
	both(L, { arch = true, bx = 0, by = -11.8 })
	table.insert(L, { store = ORN1, size = 4.6, bx = -9.6, by = -11.6, yaw = 0 })
	table.insert(L, { store = ORN2, size = 4.0, bx = 9.6, by = -11.6, yaw = 0 })
	table.insert(L, { store = ORN3, size = 4.2, bx = 9.6, by = 11.6, yaw = 180 })
	table.insert(L, { store = ORN4, size = 3.0, bx = -9.6, by = 11.6, yaw = 180 })
	both(L, { balls = { { -13.0, -15.6, 1.4, BURGUNDY }, { -11.2, -16.9, 1.0, GOLD }, { -14.6, -17.2, 0.8, GREEN } }, bx = 0, by = 0 })
	both(L, { balls = { { 13.0, -15.6, 1.3, GOLD }, { 14.7, -16.9, 0.9, RED }, { 11.4, -17.2, 0.8, BURGUNDY } }, bx = 0, by = 0 })
	table.insert(L, { store = REINDEER, h = 6, bx = -18.0, by = -10.4, yaw = 0, pedestal = GOLD })
	table.insert(L, { store = REINDEER, h = 6, bx = 18.0, by = -10.4, yaw = 0, pedestal = GOLD })
	table.insert(L, { store = REINDEER, h = 6, bx = -18.0, by = 10.4, yaw = 180, pedestal = GOLD })
	table.insert(L, { store = REINDEER, h = 6, bx = 18.0, by = 10.4, yaw = 180, pedestal = GOLD })
	pair(L, { store = TREE1, h = 8, bx = -22.0, by = -3.0, yaw = 0, top = true, lightsOn = true })
	pair(L, { store = TREE2, h = 8, bx = -22.5, by = 6.5, yaw = 0, top = true, lightsOn = true })
	table.insert(L, { plaza = "Snowman", bx = 24.5, by = -10.0, yaw = 0 })
	table.insert(L, { plaza = "Christmas Tree", h = 12, bx = -23.5, by = 15.0 })
	table.insert(L, { plaza = "Festive Table", bx = 25.0, by = 14.0, yaw = 0 })
	THEMES.Booth2TreeFx = L
end

local KEEP = { BasePart = true, DataModelMesh = true, Decal = true, Texture = true, SurfaceAppearance = true, Model = true, Folder = true }
local CHARACTER = { Humanoid = true, Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true, Accessory = true, Attachment = true }
local LIGHTS = { PointLight = true, SpotLight = true, SurfaceLight = true }

local function keepable(inst: any, e: any): boolean
	for class in KEEP do
		if inst:IsA(class) then
			return true
		end
	end
	if e.keepCharacter and CHARACTER[inst.ClassName] then
		return true
	end
	return e.keepLights == true and LIGHTS[inst.ClassName] == true
end

local function bounds(parts: { any }, frame: any?): (any, any)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in parts do
		local cf, half = p.CFrame, p.Size / 2
		if frame then
			cf = frame * cf
		end
		local ext = Vector3.new(
			math.abs(cf.XVector.X) * half.X + math.abs(cf.YVector.X) * half.Y + math.abs(cf.ZVector.X) * half.Z,
			math.abs(cf.XVector.Y) * half.X + math.abs(cf.YVector.Y) * half.Y + math.abs(cf.ZVector.Y) * half.Z,
			math.abs(cf.XVector.Z) * half.X + math.abs(cf.YVector.Z) * half.Y + math.abs(cf.ZVector.Z) * half.Z
		)
		local c = cf.Position
		lo = Vector3.new(math.min(lo.X, c.X - ext.X), math.min(lo.Y, c.Y - ext.Y), math.min(lo.Z, c.Z - ext.Z))
		hi = Vector3.new(math.max(hi.X, c.X + ext.X), math.max(hi.Y, c.Y + ext.Y), math.max(hi.Z, c.Z + ext.Z))
	end
	return lo, hi
end

local function settle(p: any, solid: boolean)
	p.Anchored = true
	p.CanCollide = solid
	p.CanTouch = false
	p.CanQuery = false
	p.Locked = true
end

local function newPart(parent: any, name: string, shape: any, size: any, cf: any, color: any, material: any): any
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	settle(p, true)
	p.Parent = parent
	return p
end

local function sparkle(part: any, color: any)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "MagicDust"
	pe.Color = roblox.ColorSequence.new(color, rgb(255, 255, 255))
	pe.LightEmission = 1
	pe.Size = roblox.NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, 0.25), roblox.NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = roblox.NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, 0.2), roblox.NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = roblox.NumberRange.new(2, 3.5)
	pe.Rate = 6
	pe.Speed = roblox.NumberRange.new(0.4, 1.2)
	pe.SpreadAngle = roblox.Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, 0.6, 0)
	pe.Parent = part
end

local function pointLight(part: any, color: any, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = 1.4
	l.Shadows = false
	l.Parent = part
end

return function(args: any)
	local game, folder, pivots, groundY, storeDir = args.game, args.folder, args.pivots, args.groundY, args.storeDir
	local ws = game:GetService("Workspace")
	local plazaDeco = ws:FindFirstChild("MapDecor") and ws.MapDecor:FindFirstChild("map deco")
	local storeCache = {}

	-- 부스 기준 자리 -> 세계 CFrame (바닥 높이)
	local function at(name: string, bx: number, by: number, yaw: number?): any
		local pivot = pivots[name]
		local p = pivot * CFrame.new(-bx, 0, by)
		return CFrame.new(p.Position.X, groundY, p.Position.Z) * pivot.Rotation * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end

	-- 모델(파트 묶음)을 바닥 가운데가 place에 오게 옮기고 크기를 맞춘다
	local function fit(prop: any, e: any, place: any)
		local parts = {}
		for _, d in prop:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Transparency >= 1 then
					d:Destroy()
				else
					table.insert(parts, d)
				end
			end
		end
		if #parts == 0 then
			error("파트가 없습니다: " .. prop.Name)
		end
		local lo, hi = bounds(parts)
		local size = hi - lo
		local s = if e.scale then e.scale elseif e.h then e.h / size.Y elseif e.size then e.size / math.max(size.X, size.Y, size.Z) else 1
		local bottom = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
		for _, p in parts do
			local cf = p.CFrame
			p.Size = p.Size * s
			p.CFrame = place * (CFrame.new((cf.Position - bottom) * s) * cf.Rotation)
			settle(p, e.solid ~= false)
			if e.gold then
				p.Color = GOLD
				p.Material = Enum.Material.Foil
				p.Reflectance = 0.15
			elseif e.glow then
				p.Color = e.glow
				p.Material = if e.neon then Enum.Material.Neon else Enum.Material.Glass
				p.Transparency = if e.neon then 0 else 0.15
			end
		end
		for _, d in prop:GetDescendants() do
			if d:IsA("SpecialMesh") then
				if d.MeshType == Enum.MeshType.FileMesh then
					d.Scale = d.Scale * s
				end
				d.Offset = d.Offset * s
			elseif d:IsA("DataModelMesh") then
				d.Offset = d.Offset * s
			elseif d:IsA("Texture") then
				d.StudsPerTileU = d.StudsPerTileU * s
				d.StudsPerTileV = d.StudsPerTileV * s
			elseif d:IsA("Attachment") then
				local ok, cf = pcall(function()
					return d.CFrame
				end)
				if ok then
					d.CFrame = CFrame.new(cf.Position * s) * cf.Rotation
				end
			elseif d:IsA("Humanoid") then
				d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
				d.NameDisplayDistance = 0
			end
		end
		return parts
	end

	local function storeModel(e: any, label: string): any
		if not storeCache[e.store] then
			local path = storeDir .. "/" .. tostring(e.store) .. ".rbxm"
			if not fs.isFile(path) then
				error("스토어 모델이 없습니다: " .. path)
			end
			storeCache[e.store] = roblox.deserializeModel(fs.readFile(path))
		end
		local prop = Instance.new("Model")
		prop.Name = label
		prop:SetAttribute("CreatorStoreAsset", e.store)
		local function take(inst: any)
			for _, d in inst:GetChildren() do
				if keepable(d, e) then
					take(d)
				elseif d:FindFirstChildWhichIsA("BasePart", true) then
					take(d)
					for _, c in d:GetChildren() do
						c.Parent = inst
					end
					d:Destroy()
				else
					d:Destroy()
				end
			end
		end
		for _, root in storeCache[e.store] do
			local c = root:Clone()
			if c:IsA("BasePart") or c:IsA("Model") or c:IsA("Folder") then
				c.Parent = prop
			else
				for _, d in c:GetChildren() do
					d.Parent = prop
				end
			end
		end
		take(prop)
		return prop
	end

	local function plazaModel(e: any, label: string): any
		local src = plazaDeco and plazaDeco:FindFirstChild(e.plaza)
		if not src then
			error("광장 모델이 없습니다: MapDecor.map deco." .. e.plaza)
		end
		local prop = Instance.new("Model")
		prop.Name = label
		prop:SetAttribute("CopiedFrom", "MapDecor.map deco." .. e.plaza)
		for _, d in src:GetChildren() do
			if not d:IsA("LuaSourceContainer") then
				d:Clone().Parent = prop
			end
		end
		for _, d in prop:GetDescendants() do
			if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("WeldConstraint") or d:IsA("Sound") then
				d:Destroy()
			end
		end
		return prop
	end

	-- 리본 선물 상자 더미 (파트)
	local function gifts(prop: any, e: any, place: any)
		local sizes = if e.big
			then { { 0, 0, 2.6, 2.2, 2.4 }, { 2.3, 0.4, 1.8, 1.6, 1.8 }, { -0.4, 2.1, 1.6, 1.4, 1.5 }, { 0.3, 0.2, 1.5, 1.4, 1.4, true } }
			else { { 0, 0, 2.0, 1.8, 2.0 }, { 1.9, 0.5, 1.4, 1.3, 1.4 }, { 0.2, 0.1, 1.2, 1.1, 1.2, true } }
		for i, g in sizes do
			local w, h, d = g[3], g[4], g[5]
			local y = 0
			if g[6] then
				y = sizes[1][4] -- 맨 위 상자는 첫 상자 위에 얹는다
			end
			local cf = place * CFrame.new(g[1], y + h / 2, g[2]) * CFrame.Angles(0, math.rad(i * 23), 0)
			local color = e.gifts[(i - 1) % #e.gifts + 1]
			newPart(prop, "Gift", Enum.PartType.Block, Vector3.new(w, h, d), cf, color, Enum.Material.SmoothPlastic)
			newPart(prop, "Ribbon", Enum.PartType.Block, Vector3.new(w + 0.04, h + 0.04, 0.3), cf, e.ribbon, Enum.Material.SmoothPlastic)
			newPart(prop, "Ribbon", Enum.PartType.Block, Vector3.new(0.3, h + 0.04, d + 0.04), cf, e.ribbon, Enum.Material.SmoothPlastic)
			for _, s in { -1, 1 } do
				local bow = newPart(prop, "Bow", Enum.PartType.Ball, Vector3.new(0.6, 0.6, 0.6), cf * CFrame.new(s * 0.3, h / 2 + 0.2, 0), e.ribbon, Enum.Material.SmoothPlastic)
				bow.CanCollide = false
			end
		end
	end

	-- 오너먼트 공 (파트). 꼭지 달린 공
	local function ball(prop: any, pos: any, r: number, color: any)
		local b = newPart(prop, "Ornament", Enum.PartType.Ball, Vector3.new(2 * r, 2 * r, 2 * r), CFrame.new(pos), color, Enum.Material.SmoothPlastic)
		b.Reflectance = 0.25
		local cap = newPart(prop, "Cap", Enum.PartType.Cylinder, Vector3.new(r * 0.35, r * 0.45, r * 0.45), CFrame.new(pos + Vector3.new(0, r * 0.98, 0)) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Foil)
		cap.CanCollide = false
		return b
	end

	-- 오너먼트 아치: 크고 작은 공을 반원으로 (지나갈 수 있다)
	local function arch(prop: any, place: any)
		local colors = { RED, GOLD, BURGUNDY, GOLD, GREEN, RED, GOLD }
		local R, LEG = 4.6, 3.0
		local n = 0
		local function put(x: number, y: number, r: number)
			n += 1
			local b = ball(prop, (place * CFrame.new(x, y, (n % 3 - 1) * 0.35)).Position, r, colors[n % #colors + 1])
			b.CanCollide = false
		end
		for y = 0.8, LEG, 1.1 do
			put(-R, y, 0.8 + (y % 0.5))
			put(R, y, 0.8 + (y % 0.5))
		end
		for i = 0, 16 do
			local t = math.pi * i / 16
			put(-math.cos(t) * R, LEG + math.sin(t) * R * 1.05, if i % 2 == 0 then 0.95 else 0.65)
		end
		-- 꼭대기 큰 금 별 자리: 큰 공
		put(0, LEG + R * 1.05 + 1.2, 1.1)
		for _, p in prop:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
			end
		end
	end

	-- 장애물 (겹침 확인용): 길, 다른 부스, 다른 물건 (눈·전구 줄·지형 빼고)
	local obstacles = {}
	local skipNames = { MapSnow = true, Baseplate = true, Strings = true, ChristmasVillageExterior = true }
	for _, d in ws:GetDescendants() do
		if d:IsA("BasePart") and d.ClassName ~= "Terrain" and d.Transparency < 1 then
			local skip = false
			local p = d.Parent
			while p and p ~= ws do
				if skipNames[p.Name] or p == folder then
					skip = true
					break
				end
				p = p.Parent
			end
			if not skip then
				local lo, hi = bounds({ d })
				if lo.Y < groundY + 8 and (hi - lo).Magnitude < 120 then
					local top = d
					while top.Parent and top.Parent ~= ws and not top.Parent:IsA("Folder") do
						top = top.Parent
					end
					table.insert(obstacles, { lo = lo, hi = hi, name = top:GetFullName(), path = d:IsDescendantOf(ws:FindFirstChild("MapPaths") or folder) })
				end
			end
		end
	end
	-- 부스 몸통 (Collision 상자들): 부스 기준 좌표로 잰다 (돌아간 상자를 세계 축 상자로 감싸면 너무 커진다)
	local boothBoxes = {}
	for _, booth in folder:GetChildren() do
		local col = booth:FindFirstChild("Collision")
		local pivot = pivots[booth.Name]
		if col and pivot then
			local inv = pivot:Inverse()
			for _, c in col:GetChildren() do
				if c:IsA("BasePart") then
					local lo, hi = bounds({ c }, inv)
					table.insert(boothBoxes, { inv = inv, lo = lo, hi = hi, name = booth.Name .. "." .. c.Name })
				end
			end
		end
	end
	local placedByBooth = {}

	local count, hits = 0, 0
	for name, list in THEMES do
		local booth = folder:FindFirstChild(name)
		if not booth or not pivots[name] then
			continue
		end
		local decorFolder = Instance.new("Folder")
		decorFolder.Name = "Decor"
		decorFolder:SetAttribute("Theme", name)
		decorFolder.Parent = booth
		for i, e in list do
			local place = at(name, e.bx, e.by, e.yaw)
			local base = place
			if e.pedestal then
				place = place * CFrame.new(0, 0.7, 0)
			end
			if e.balls then
				local b = e.balls[1]
				local f = if e.flip then -1 else 1
				e.bx, e.by = f * b[1], f * b[2] -- 겹침 알림에 쓰는 자리
			end
			local label = string.format("%02d_", i)
			local prop
			if e.store then
				prop = storeModel(e, label .. tostring(e.store))
				fit(prop, e, place)
			elseif e.plaza then
				prop = plazaModel(e, label .. e.plaza)
				fit(prop, e, place)
			elseif e.gifts then
				prop = Instance.new("Model")
				prop.Name = label .. "Gifts"
				gifts(prop, e, place)
			elseif e.balls then
				prop = Instance.new("Model")
				prop.Name = label .. "Ornaments"
				for _, b in e.balls do
					local f = if e.flip then -1 else 1
					ball(prop, (at(name, f * b[1], f * b[2], 0) * CFrame.new(0, b[3], 0)).Position, b[3], b[4])
				end
			elseif e.arch then
				prop = Instance.new("Model")
				prop.Name = label .. "OrnamentArch"
				arch(prop, place)
			end
			if e.pedestal then
				local plo, phi = bounds((function()
					local l = {}
					for _, d in prop:GetDescendants() do
						if d:IsA("BasePart") then
							table.insert(l, d)
						end
					end
					return l
				end)(), place:Inverse())
				local plinth = newPart(prop, "Pedestal", Enum.PartType.Block, Vector3.new(phi.X - plo.X + 0.6, 0.7, phi.Z - plo.Z + 0.6), base * CFrame.new((plo.X + phi.X) / 2, 0.35, (plo.Z + phi.Z) / 2), e.pedestal, Enum.Material.Foil)
				plinth.Reflectance = 0.1
			end
			-- 꾸밈: 빛, 반짝이, 트리 꼭대기 별, 트리 전구
			local parts = {}
			for _, d in prop:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			local lo, hi = bounds(parts)
			local anchor = parts[1]
			if e.light then
				local core = newPart(prop, "LightCore", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), CFrame.new((lo + hi) / 2 + Vector3.new(0, (hi.Y - lo.Y) * 0.3, 0)), WHITE, Enum.Material.SmoothPlastic)
				core.Transparency = 1
				core.CanCollide = false
				pointLight(core, e.light[1], e.light[2])
			end
			if e.sparkle then
				sparkle(anchor, e.sparkle)
			end
			if e.top then
				local star = storeModel({ store = STAR }, "Star")
				fit(star, { size = 2.2, solid = false }, CFrame.new((lo.X + hi.X) / 2, hi.Y - 0.4, (lo.Z + hi.Z) / 2) * place.Rotation)
				for _, p in star:GetDescendants() do
					if p:IsA("BasePart") then
						p.Color = GOLD
						p.Material = Enum.Material.Neon
					end
				end
				star.Parent = prop
			end
			if e.lightsOn then
				-- 트리를 감는 작은 전구 (나선)
				local colors = { rgb(255, 80, 80), rgb(255, 220, 90), rgb(110, 200, 255), rgb(120, 255, 140) }
				local c = (lo + hi) / 2
				local height = hi.Y - lo.Y
				local radius = math.min(hi.X - lo.X, hi.Z - lo.Z) / 2
				for k = 0, 27 do
					local t = k / 28
					local y = lo.Y + 1.2 + t * (height - 2.4)
					local r = radius * (1 - t) * 0.92 + 0.3
					local a = t * math.pi * 7
					local bulb = newPart(prop, "TreeBulb", Enum.PartType.Ball, Vector3.new(0.35, 0.35, 0.35), CFrame.new(c.X + math.cos(a) * r, y, c.Z + math.sin(a) * r), colors[k % #colors + 1], Enum.Material.Neon)
					bulb.CanCollide = false
				end
			end
			prop.Parent = decorFolder
			count += 1
			-- 겹침 확인 (가장자리 0.3 여유). 부스·같은 부스 꾸밈은 부스 기준 좌표로, 나머지는 세계 축 상자로
			local isFlat = e.solid == false
			local function overlap(alo: any, ahi: any, blo: any, bhi: any, flatOk: boolean): boolean
				local ox = math.min(ahi.X, bhi.X) - math.max(alo.X, blo.X)
				local oz = math.min(ahi.Z, bhi.Z) - math.max(alo.Z, blo.Z)
				local oy = math.min(ahi.Y, bhi.Y) - math.max(alo.Y + 0.25, blo.Y)
				return ox > 0.3 and oz > 0.3 and (oy > 0 or flatOk)
			end
			local hitName = nil
			local inv = pivots[name]:Inverse()
			local llo, lhi = bounds(parts, inv)
			for _, bb in boothBoxes do
				local blo, bhi = llo, lhi
				if bb.inv ~= inv then
					blo, bhi = bounds(parts, bb.inv)
				end
				if overlap(blo, bhi, bb.lo, bb.hi, false) then
					hitName = bb.name
					break
				end
			end
			if args.debug then
				-- 부스 기준 Blender 좌표로: bx = -X, by = Z
				print(string.format("  [자리] %s %-24s bx %6.1f..%6.1f  by %6.1f..%6.1f  높이 %4.1f", name, prop.Name, -lhi.X, -llo.X, llo.Z, lhi.Z, lhi.Y - llo.Y))
			end
			placedByBooth[name] = placedByBooth[name] or {}
			if not hitName then
				for _, q in placedByBooth[name] do
					if overlap(llo, lhi, q.lo, q.hi, false) and not (isFlat or q.flat) then
						hitName = name .. "." .. q.name
						break
					end
				end
			end
			if hitName then
				hits += 1
				print(string.format("[부스 꾸미기 겹침] %s %s (bx %.1f, by %.1f) -> %s", name, prop.Name, e.bx, e.by, hitName))
			end
			table.insert(placedByBooth[name], { lo = llo, hi = lhi, name = prop.Name, flat = isFlat })
			for _, o in (if hitName then {} else obstacles) do
				local ox = math.min(hi.X, o.hi.X) - math.max(lo.X, o.lo.X)
				local oz = math.min(hi.Z, o.hi.Z) - math.max(lo.Z, o.lo.Z)
				local oy = math.min(hi.Y, o.hi.Y) - math.max(lo.Y + 0.25, o.lo.Y)
				if ox > 0.3 and oz > 0.3 and (oy > 0 or o.path) and not (isFlat and o.path) then
					hits += 1
					print(string.format("[부스 꾸미기 겹침] %s %s (bx %.1f, by %.1f) -> %s", name, prop.Name, e.bx, e.by, o.name))
					break
				end
			end
		end
	end
	print(string.format("[부스 꾸미기] 부스 둘레에 %d개를 놓았습니다 (겹침 %d개)", count, hits))
end
