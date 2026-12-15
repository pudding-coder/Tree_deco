-- 크리스마스 마켓 리뉴얼 배치 (Command Bar)
-- 투명벽(MapWalls) 바깥을 유럽풍 마을 건물·소나무 숲·눈 언덕으로 두르고, 광장 부스(룰렛·물약·업그레이드)와
-- 포토존(리스 아치·선물 상자·눈사람)을 새 모델로 바꾼다. 자세한 순서는 docs/CHRISTMAS_MARKET_RENEWAL.md
--
-- 먼저 할 일: assets/models/map/MarketBuildings.fbx, MarketStalls.fbx를 Import 3D로 불러온다
--            (불러온 모델은 Workspace에 그대로 두면 이 스크립트가 ServerStorage.ChristmasMarketKit로 옮긴다)
-- 쓰는 법: Play를 멈춘 상태에서 이 파일 전체를 Command Bar에 붙여 넣고 Enter
--
-- 하는 일
--   1. PlotSpots·MapWalls·StarPole을 검사한다 (없으면 멈춘다). 맵 크기·트리 자리·벽·길은 바꾸지 않는다
--   2. 새 장식은 전부 Workspace.MapDecor.ChristmasMarketRenewal 아래에 만든다. 다시 실행하면 이 폴더만 지우고 새로 만든다(중복 없음)
--   3. 기존 부스(StallRoulette·StallPotion·StallUpgrade)와 PhotoArch는 지우지 않고 ServerStorage.ChristmasMarketRenewalBackup으로 옮긴다
--      (안에 ProximityPrompt·ClickDetector·스크립트가 있으면 옮기지 않고 그대로 둔다)
--   4. 가로등·전구 줄 색을 따뜻한 금색으로 맞춘다 (원래 색은 속성 CMR_OrigColor에 적어 둔다)
-- 되돌리기: MODE = "remove"로 바꿔 다시 실행 → 리뉴얼 폴더를 지우고, 옮긴 부스를 제자리로, 전구 색을 원래대로

local MODE = "build" -- "build" 만들기 · "remove" 되돌리기

-- 배치 (tools/blender/market_layout.py와 같은 값이어야 미리보기 그림과 같은 모습이 된다)
local SEED = 2025 -- 바꾸면 건물 순서가 달라진다
local ROW1_GAP = 12 -- 투명벽 바깥 끝에서 1열 건물 앞면까지(스터드)
local ROW2_GAP = 40 -- 1열 앞면에서 2열 앞면까지
local ROW3_GAP = 40 -- 2열 앞면에서 소나무 숲까지
local WINDMILL_ANGLES = { 150, 235 } -- 풍차 자리: 포토존 방향에서 시계방향 각도(도)
local ROW1_SCALE = { 1.3, 1.5 } -- 1열 건물 크기 배율
local ROW2_SCALE = { 1.6, 2.0 } -- 2열 (뒤쪽 실루엣)
local ROW3_SCALE = { 1.8, 2.8 } -- 소나무 숲
local USE_ROW2 = true -- false면 2열을 만들지 않는다 (모바일이 무거울 때)
local USE_ROW3 = true -- false면 소나무 숲을 만들지 않는다
local GROUND_EXTRA = 160 -- 소나무 숲 바깥으로 더 까는 눈 바닥(스터드)
local GROUND_DROP = 0.3 -- 눈 바닥 윗면을 맵 바닥보다 이만큼 낮춘다 (겹쳐 깜빡이지 않게)

-- 부스·포토존
local STALL_FACING = "keep" -- "keep" 기존 부스 방향 그대로 · "outward" 광장 바깥을 보게 · "inward" 별 기둥을 보게
local STALL_RADIUS = 44 -- 기존 부스가 없을 때 새 부스를 놓을 반지름(별 기둥에서)
local STALL_ANGLES = { Stall_Roulette = 180, Stall_Potion = 60, Stall_Upgrade = -60 } -- 기존 부스가 없을 때 자리(포토존에서 각도)
local SIGN_TEXT = { Stall_Roulette = "룰렛", Stall_Potion = "물약", Stall_Upgrade = "업그레이드" }
local OLD_NAMES = { Stall_Roulette = "StallRoulette", Stall_Potion = "StallPotion", Stall_Upgrade = "StallUpgrade" }
local OLD_ARCH_NAME = "PhotoArch"
local TEAM_MACHINE_NAME = "RouletteMachineTeam" -- 팀원이 만든 룰렛 기계 모델 이름 (있으면 키트 기계 대신 쓴다)
local FIT_TEAM_MACHINE = true -- 팀원 기계를 키트 기계 높이에 맞춰 키우거나 줄인다
local TEAM_MACHINE_TURN = 0 -- 팀원 기계가 뒤를 보면 180
local FLIP_FRONT = false -- 새 모델이 모두 뒤를 보면(창문·문이 바깥쪽) true

-- 불빛 (모바일: 새 PointLight는 부스 3 + 아치 1 = 4개뿐. 창문·전구는 빛을 내지 않는 Neon)
local WARM = Color3.fromRGB(255, 213, 138) -- 따뜻한 금색 전구
local UNIFY_WARM_LIGHTS = true -- 기존 가로등(MapLamps, LampPost)·전구 줄 색을 WARM으로 맞춘다
local LIGHT_RANGE = 18
local LIGHT_BRIGHTNESS = 1.2

-- KIT_INFO_BEGIN
local KIT = { -- make_christmas_market.py가 만든 치수 (손으로 고치지 않는다)
	House_TimberA = { kind = "house", width = 23.70, depth = 21.20, height = 27.85, front = 10.60, back = 10.60, xmin = -11.85, xmax = 11.85,
		Body = { center = Vector3.new(0.000, 13.805, -0.000), size = Vector3.new(23.694, 28.090, 21.201) },
		Glow = { center = Vector3.new(0.000, 9.470, 0.625), size = Vector3.new(21.454, 12.140, 18.390) },
	},
	House_TimberB = { kind = "house", width = 23.70, depth = 21.20, height = 27.85, front = 10.60, back = 10.60, xmin = -11.85, xmax = 11.85,
		Body = { center = Vector3.new(0.000, 13.805, -0.000), size = Vector3.new(23.694, 28.090, 21.201) },
		Glow = { center = Vector3.new(0.000, 9.470, 0.625), size = Vector3.new(21.454, 12.140, 18.390) },
	},
	House_TimberC = { kind = "house", width = 24.72, depth = 19.55, height = 26.85, front = 9.80, back = 9.75, xmin = -12.36, xmax = 12.36,
		Body = { center = Vector3.new(0.000, 13.305, 0.025), size = Vector3.new(24.712, 27.090, 19.550) },
		Glow = { center = Vector3.new(0.050, 12.650, 0.090), size = Vector3.new(15.700, 18.500, 17.320) },
	},
	House_BrickA = { kind = "house", width = 25.10, depth = 20.70, height = 27.45, front = 10.35, back = 10.35, xmin = -12.55, xmax = 12.55,
		Body = { center = Vector3.new(0.000, 13.725, -0.000), size = Vector3.new(25.100, 27.450, 20.702) },
		Glow = { center = Vector3.new(0.000, 12.300, 0.497), size = Vector3.new(21.350, 17.600, 18.135) },
	},
	House_BrickB = { kind = "house", width = 25.10, depth = 20.70, height = 27.45, front = 10.35, back = 10.35, xmin = -12.55, xmax = 12.55,
		Body = { center = Vector3.new(0.000, 13.725, -0.000), size = Vector3.new(25.100, 27.450, 20.702) },
		Glow = { center = Vector3.new(0.000, 12.300, 0.497), size = Vector3.new(21.350, 17.600, 18.135) },
	},
	Shop_A = { kind = "shop", width = 21.10, depth = 20.20, height = 24.35, front = 10.81, back = 9.39, xmin = -10.55, xmax = 10.55,
		Body = { center = Vector3.new(0.000, 12.175, 0.708), size = Vector3.new(21.100, 24.350, 20.196) },
		Glow = { center = Vector3.new(0.000, 7.800, 0.448), size = Vector3.new(16.650, 12.200, 16.035) },
	},
	Shop_B = { kind = "shop", width = 21.10, depth = 20.20, height = 24.35, front = 10.81, back = 9.39, xmin = -10.55, xmax = 10.55,
		Body = { center = Vector3.new(0.000, 12.175, 0.708), size = Vector3.new(21.100, 24.350, 20.196) },
		Glow = { center = Vector3.new(0.000, 7.800, 0.448), size = Vector3.new(16.650, 12.200, 16.035) },
	},
	Townhouse_A = { kind = "townhouse", width = 12.60, depth = 15.85, height = 36.00, front = 8.30, back = 7.55, xmin = -6.30, xmax = 6.30,
		Body = { center = Vector3.new(0.000, 18.000, 0.375), size = Vector3.new(12.600, 36.000, 15.850) },
		Glow = { center = Vector3.new(0.000, 16.050, 0.125), size = Vector3.new(11.183, 26.300, 14.390) },
	},
	Townhouse_B = { kind = "townhouse", width = 16.60, depth = 16.15, height = 33.00, front = 8.30, back = 7.85, xmin = -8.30, xmax = 8.30,
		Body = { center = Vector3.new(0.000, 16.500, 0.225), size = Vector3.new(16.608, 33.000, 16.150) },
		Glow = { center = Vector3.new(0.000, 15.350, 0.125), size = Vector3.new(11.183, 24.900, 14.390) },
	},
	Townhouse_C = { kind = "townhouse", width = 12.60, depth = 15.85, height = 36.00, front = 8.30, back = 7.55, xmin = -6.30, xmax = 6.30,
		Body = { center = Vector3.new(0.000, 18.000, 0.375), size = Vector3.new(12.600, 36.000, 15.850) },
		Glow = { center = Vector3.new(0.000, 16.050, 0.125), size = Vector3.new(11.183, 26.300, 14.390) },
	},
	Townhouse_D = { kind = "townhouse", width = 16.60, depth = 16.15, height = 33.00, front = 8.30, back = 7.85, xmin = -8.30, xmax = 8.30,
		Body = { center = Vector3.new(0.000, 16.500, 0.225), size = Vector3.new(16.608, 33.000, 16.150) },
		Glow = { center = Vector3.new(0.000, 15.350, 0.125), size = Vector3.new(11.183, 24.900, 14.390) },
	},
	Windmill_A = { kind = "windmill", width = 28.78, depth = 17.36, height = 38.89, front = 8.68, back = 8.68, xmin = -14.39, xmax = 14.39,
		Body = { center = Vector3.new(0.000, 19.235, -0.000), size = Vector3.new(28.779, 39.310, 17.369) },
		Glow = { center = Vector3.new(0.000, 13.225, 7.557), size = Vector3.new(12.999, 17.350, 3.582) },
	},
	Cottage_A = { kind = "cottage", width = 15.74, depth = 15.68, height = 15.29, front = 7.84, back = 7.84, xmin = -7.92, xmax = 7.82,
		Body = { center = Vector3.new(-0.050, 7.465, -0.000), size = Vector3.new(15.748, 15.649, 15.679) },
		Glow = { center = Vector3.new(0.000, 5.263, 6.145), size = Vector3.new(12.804, 4.126, 1.550) },
	},
	Cottage_B = { kind = "cottage", width = 15.74, depth = 15.68, height = 15.29, front = 7.84, back = 7.84, xmin = -7.92, xmax = 7.82,
		Body = { center = Vector3.new(-0.050, 7.465, -0.000), size = Vector3.new(15.748, 15.649, 15.679) },
		Glow = { center = Vector3.new(0.000, 5.263, 6.145), size = Vector3.new(12.804, 4.126, 1.550) },
	},
	Pine_A = { kind = "pine", width = 14.40, depth = 14.40, height = 20.52, front = 7.20, back = 7.20, xmin = -7.20, xmax = 7.20,
		Body = { center = Vector3.new(0.000, 10.260, -0.000), size = Vector3.new(14.400, 20.520, 14.400) },
	},
	Pine_B = { kind = "pine", width = 11.52, depth = 11.52, height = 20.52, front = 5.76, back = 5.76, xmin = -5.76, xmax = 5.76,
		Body = { center = Vector3.new(0.000, 10.260, -0.000), size = Vector3.new(11.520, 20.520, 11.520) },
	},
	SnowBank_A = { kind = "snowbank", width = 18.20, depth = 11.00, height = 2.60, front = 5.50, back = 5.50, xmin = -8.92, xmax = 9.28,
		Body = { center = Vector3.new(0.178, 0.000, 0.000), size = Vector3.new(18.204, 5.200, 11.000) },
	},
	Stall_Roulette = { kind = "prop", width = 20.42, depth = 15.07, height = 19.70, front = 8.32, back = 6.75, xmin = -10.22, xmax = 10.20,
		Body = { center = Vector3.new(-0.015, 9.838, 0.787), size = Vector3.new(20.421, 19.725, 15.075) },
		Glow = { center = Vector3.new(0.000, 13.322, 7.205), size = Vector3.new(18.279, 5.577, 0.520) },
		MachineAnchor = { pos = Vector3.new(0.000, 1.200, 2.600) },
		SignAnchor = { pos = Vector3.new(0.000, 13.000, 6.070), w = 7.6, h = 1.8 },
	},
	RouletteMachine = { kind = "prop", width = 7.82, depth = 4.80, height = 9.25, front = 2.90, back = 1.90, xmin = -3.20, xmax = 4.62,
		Body = { center = Vector3.new(0.710, 4.625, 0.500), size = Vector3.new(7.821, 9.250, 4.800) },
		Glow = { center = Vector3.new(0.000, 7.872, 1.923), size = Vector3.new(6.025, 2.855, 0.405) },
	},
	Stall_Potion = { kind = "prop", width = 20.40, depth = 14.41, height = 17.70, front = 7.66, back = 6.75, xmin = -10.20, xmax = 10.20,
		Body = { center = Vector3.new(0.000, 8.850, 0.454), size = Vector3.new(20.391, 17.700, 14.407) },
		Glow = { center = Vector3.new(0.000, 9.580, 5.331), size = Vector3.new(18.279, 9.061, 4.268) },
		SignAnchor = { pos = Vector3.new(0.000, 11.000, 6.070), w = 7.6, h = 1.8 },
	},
	Stall_Upgrade = { kind = "prop", width = 20.40, depth = 14.41, height = 17.70, front = 7.66, back = 6.75, xmin = -10.20, xmax = 10.20,
		Body = { center = Vector3.new(0.000, 8.850, 0.454), size = Vector3.new(20.391, 17.700, 14.407) },
		Glow = { center = Vector3.new(0.000, 11.068, 1.570), size = Vector3.new(18.279, 6.086, 11.790) },
		SignAnchor = { pos = Vector3.new(0.000, 11.000, 6.070), w = 7.6, h = 1.8 },
	},
	WreathArch = { kind = "prop", width = 24.80, depth = 4.80, height = 21.40, front = 2.40, back = 2.40, xmin = -12.40, xmax = 12.40,
		Body = { center = Vector3.new(0.000, 10.700, -0.000), size = Vector3.new(24.800, 21.400, 4.800) },
		Glow = { center = Vector3.new(0.000, 11.697, 1.300), size = Vector3.new(17.681, 8.446, 0.640) },
	},
	GiftStack = { kind = "prop", width = 7.16, depth = 4.86, height = 5.26, front = 3.33, back = 1.53, xmin = -3.43, xmax = 3.73,
		Body = { center = Vector3.new(0.150, 2.615, 0.900), size = Vector3.new(7.160, 5.289, 4.860) },
	},
	Snowman_A = { kind = "prop", width = 7.82, depth = 4.68, height = 11.20, front = 2.34, back = 2.34, xmin = -3.91, xmax = 3.91,
		Body = { center = Vector3.new(0.000, 5.500, -0.000), size = Vector3.new(7.827, 11.400, 4.680) },
	},
}
-- KIT_INFO_END

----------------------------------------------------------------
local ServerStorage = game:GetService("ServerStorage")
local RENEWAL_NAME = "ChristmasMarketRenewal"
local BACKUP_NAME = "ChristmasMarketRenewalBackup"
local KIT_FOLDER = "ChristmasMarketKit"
local warnings = {}
local function note(msg)
	table.insert(warnings, msg)
	warn("[마켓] " .. msg)
end

-- 되돌리기 ------------------------------------------------------------------
local function restoreColors()
	local n = 0
	for _, d in workspace:GetDescendants() do
		local orig = d:GetAttribute("CMR_OrigColor")
		if orig ~= nil then
			pcall(function()
				d.Color = orig
			end)
			d:SetAttribute("CMR_OrigColor", nil)
			n += 1
		end
	end
	return n
end

local function restoreBackups()
	local backup = ServerStorage:FindFirstChild(BACKUP_NAME)
	local n = 0
	if not backup then
		return 0
	end
	for _, item in backup:GetChildren() do
		local ref = item:FindFirstChild("CMR_OriginalParent")
		if item:IsA("ObjectValue") then
			continue
		end
		local parent = ref and ref.Value
		if ref then
			ref:Destroy()
		end
		item.Parent = parent or workspace
		n += 1
	end
	if #backup:GetChildren() == 0 then
		backup:Destroy()
	end
	return n
end

if MODE == "remove" then
	local decor = workspace:FindFirstChild("MapDecor")
	local folder = decor and decor:FindFirstChild(RENEWAL_NAME)
	if folder then
		folder:Destroy()
	end
	local moved = restoreBackups()
	local colors = restoreColors()
	print(string.format("[마켓] 되돌렸습니다: 리뉴얼 폴더 %s, 부스·아치 %d개 제자리로, 전구 색 %d곳 원래대로",
		if folder then "지움" else "없음", moved, colors))
	return
end
assert(MODE == "build", 'MODE는 "build" 또는 "remove"여야 합니다')
assert(KIT, "KIT 표가 없습니다. tools/blender/make_christmas_market.py를 다시 실행해 주세요")

-- 1. 맵 검사 -----------------------------------------------------------------
local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다. docs/MAP.md 1장을 먼저 해 주세요")
local plots = {}
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(plots, p)
	end
end
assert(#plots > 0, "PlotSpots 안에 판이 없습니다")
if #plots ~= 12 then
	note(string.format("트리 자리가 %d개입니다 (Config.SERVER_MAX_PLAYERS는 12). 자리는 그대로 두고 진행합니다", #plots))
end
local walls = workspace:FindFirstChild("MapWalls") or workspace:FindFirstChild("Walls")
assert(walls, "MapWalls(투명벽)가 없습니다. tools/studio/walls_round.lua를 먼저 실행해 주세요")
local pole = workspace:FindFirstChild("StarPole", true)

local sum = Vector3.zero
for _, p in plots do
	sum += p.Position
end
local c
if pole then
	c = if pole:IsA("Model") then pole:GetPivot().Position else pole.Position
else
	c = sum / #plots
	note("StarPole이 없어 트리 자리들의 가운데를 광장 가운데로 씁니다")
end
local center = Vector3.new(c.X, 0, c.Z)
local function flat(v: Vector3)
	return Vector3.new(v.X, 0, v.Z)
end

-- 트리 자리 원 반지름과 포토존 방향(판 사이 가장 크게 빈 곳)
local angles, total, plotBottom = {}, 0, math.huge
for _, p in plots do
	local d = flat(p.Position) - center
	total += d.Magnitude
	plotBottom = math.min(plotBottom, p.Position.Y - p.Size.Y / 2)
	table.insert(angles, math.atan2(d.X, -d.Z))
end
local treeRadius = total / #plots
table.sort(angles)
local photo, widest = 0, -1
for i, a in angles do
	local nextA = angles[i % #angles + 1] + (if i == #angles then math.pi * 2 else 0)
	if nextA - a > widest then
		widest = nextA - a
		photo = (a + nextA) / 2
	end
end

-- 벽 바깥 끝: 벽 조각 네 모서리 중 가운데에서 가장 먼 곳
local wallR, wallParts, wallMinR = 0, 0, math.huge
for _, w in walls:GetDescendants() do
	if w:IsA("BasePart") then
		wallParts += 1
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local corner = w.CFrame * Vector3.new(sx * w.Size.X / 2, 0, sz * w.Size.Z / 2)
				local r = (flat(corner) - center).Magnitude
				wallR = math.max(wallR, r)
				wallMinR = math.min(wallMinR, r)
			end
		end
	end
end
assert(wallParts > 0, "MapWalls 안에 벽 파트가 없습니다")
if wallMinR < treeRadius then
	note("투명벽 일부가 트리 자리보다 안쪽에 있습니다. 벽 모양이 원이 아니면 바깥 건물이 벽과 떨어져 보일 수 있습니다")
end

-- 바닥 높이: 벽 바로 안쪽 바닥 여러 곳을 재서 가운데 값
local floors = { workspace.Terrain }
for _, name in { "MapGround", "MapFloor", "Baseplate", "MapPaths" } do
	local f = workspace:FindFirstChild(name)
	if f then
		table.insert(floors, f)
	end
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = floors
local heights = {}
for k = 1, 16 do
	local a = k / 16 * math.pi * 2
	local q = center + Vector3.new(math.sin(a), 0, -math.cos(a)) * (wallMinR - 8)
	local hit = workspace:Raycast(Vector3.new(q.X, c.Y + 300, q.Z), Vector3.new(0, -1000, 0), rayParams)
	if hit then
		table.insert(heights, hit.Position.Y)
	end
end
table.sort(heights)
local groundY = if #heights > 0 then heights[math.ceil(#heights / 2)] else plotBottom
print(string.format("[마켓] 검사: 트리 자리 %d개(반지름 %.0f), 투명벽 조각 %d개(바깥 끝 %.0f), 포토존 방향 %.0f도, 바닥 높이 %.1f",
	#plots, treeRadius, wallParts, wallR, math.floor(math.deg(photo) % 360 + 0.5) % 360, groundY))

-- 2. 키트 찾기 ---------------------------------------------------------------
local kitFolder = ServerStorage:FindFirstChild(KIT_FOLDER)
if not kitFolder then
	kitFolder = Instance.new("Folder")
	kitFolder.Name = KIT_FOLDER
	kitFolder.Parent = ServerStorage
end
for _, d in workspace:GetChildren() do
	if (d.Name == "MarketBuildings" or d.Name == "MarketStalls" or d.Name == TEAM_MACHINE_NAME) and not d:IsA("Folder") then
		d.Parent = kitFolder -- Import 3D로 막 불러온 키트를 보관함으로
		print("[마켓] 키트를 ServerStorage." .. KIT_FOLDER .. "로 옮겼습니다:", d.Name)
	end
end
local templates = {}
for _, d in kitFolder:GetDescendants() do
	if d:IsA("MeshPart") then
		local name, part = string.match(d.Name, "^(.-)__(%a+)$")
		if name and KIT[name] and KIT[name][part] then
			templates[name] = templates[name] or {}
			templates[name][part] = d
		end
	end
end
local missing = {}
for name in KIT do
	if not (templates[name] and templates[name].Body) then
		table.insert(missing, name)
	end
end
table.sort(missing)
assert(#missing == 0, "키트 모델이 없습니다: " .. table.concat(missing, ", ")
	.. "\nassets/models/map/MarketBuildings.fbx와 MarketStalls.fbx를 Import 3D로 불러온 뒤 다시 실행해 주세요")
-- 축 검사: 불러온 크기의 비율이 Blender 치수와 같아야 한다 (배율은 상관없음. 크기는 아래에서 직접 맞춘다)
for name, t in templates do
	local want = KIT[name].Body.size
	local got = t.Body.Size
	local rx, ry, rz = got.X / want.X, got.Y / want.Y, got.Z / want.Z
	if math.abs(rx - ry) > 0.05 * rx or math.abs(rx - rz) > 0.05 * rx then
		error(string.format("%s 크기 비율이 다릅니다 (불러온 %s, 기대 %s). Import 3D 설정에서 축(Up/Forward)을 바꾸지 말고 다시 불러와 주세요",
			name, tostring(got), tostring(want)))
	end
end

-- 3. 리뉴얼 폴더 (다시 실행하면 이것만 지우고 새로 만든다) ---------------------
local decor = workspace:FindFirstChild("MapDecor")
if not decor then
	decor = Instance.new("Folder")
	decor.Name = "MapDecor"
	decor.Parent = workspace
end
local old = decor:FindFirstChild(RENEWAL_NAME)
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = RENEWAL_NAME
local function sub(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end
local fGround, fRow0, fRow1, fRow2, fRow3 = sub("OuterGround"), sub("Row0_SnowBanks"), sub("Row1_Buildings"), sub("Row2_Silhouette"), sub("Row3_Forest")
local fPlaza, fPhoto = sub("PlazaStalls"), sub("PhotoZone")
local counts = { meshes = 0, lights = 0 }

-- 앞(+Z)이 dir을 보는 CFrame
local function facing(pos: Vector3, dir: Vector3): CFrame
	local d = flat(dir).Unit
	local cf = CFrame.lookAt(pos, pos - d)
	if FLIP_FRONT then
		cf *= CFrame.Angles(0, math.pi, 0)
	end
	return cf
end

-- 키트 모듈 하나: 원점(바닥 가운데)을 cf에 둔다
local function placeModule(name: string, cf: CFrame, scale: number, parent: Instance, opts)
	opts = opts or {}
	local model = Instance.new("Model")
	model.Name = name
	for _, part in { "Body", "Glow" } do
		local t = templates[name][part]
		local info = KIT[name][part]
		if not t or not info then
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.Locked = true
		p.CanQuery = false
		p.CanTouch = false
		p.CanCollide = part == "Body" and opts.collide == true
		p.CastShadow = part == "Body" and opts.shadow ~= false
		p.Size = info.size * scale
		p.CFrame = cf * CFrame.new(info.center * scale)
		if part == "Glow" then
			-- 창문·전구: 빛나는 재질(주변을 비추는 불빛은 달지 않는다)
			for _, sa in p:GetChildren() do
				if sa:IsA("SurfaceAppearance") then
					sa:Destroy()
				end
			end
			pcall(function()
				p.TextureID = ""
			end)
			p.Material = Enum.Material.Neon
			p.Color = WARM
		elseif opts.collide then
			pcall(function()
				p.CollisionFidelity = Enum.CollisionFidelity.Hull
			end)
		end
		p.Parent = model
		if part == "Body" then
			model.PrimaryPart = p
		end
		counts.meshes += 1
	end
	model.Parent = parent
	return model
end

local function addLight(parent: Instance, cf: CFrame)
	local holder = Instance.new("Part")
	holder.Name = "WarmLight"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Locked = true
	holder.Transparency = 1
	holder.Size = Vector3.new(0.4, 0.4, 0.4)
	holder.CFrame = cf
	local light = Instance.new("PointLight")
	light.Color = WARM
	light.Range = LIGHT_RANGE
	light.Brightness = LIGHT_BRIGHTNESS
	light.Shadows = false
	light.Parent = holder
	holder.Parent = parent
	counts.lights += 1
end

-- 4. 바깥 눈 바닥 -------------------------------------------------------------
local R1 = wallR + ROW1_GAP
local R2 = R1 + ROW2_GAP
local R3 = R2 + ROW3_GAP
do
	local radius = math.min((if USE_ROW3 then R3 else R2) + GROUND_EXTRA, 1024)
	local g = Instance.new("Part")
	g.Name = "SnowField"
	g.Shape = Enum.PartType.Cylinder
	g.Anchored = true
	g.Locked = true
	g.CanCollide = true
	g.CanQuery = false
	g.CanTouch = false
	g.CastShadow = false
	g.Material = Enum.Material.Snow
	g.Color = Color3.fromRGB(233, 239, 247)
	g.TopSurface = Enum.SurfaceType.Smooth
	g.BottomSurface = Enum.SurfaceType.Smooth
	g.Size = Vector3.new(4, radius * 2, radius * 2)
	g.CFrame = CFrame.new(center.X, groundY - GROUND_DROP - 2, center.Z) * CFrame.Angles(0, 0, math.pi / 2)
	g.Parent = fGround
end

-- 5. 바깥 마을 (market_layout.py와 같은 계산) ---------------------------------
local Rng = {}
Rng.__index = Rng
function Rng.new(seed)
	local s = seed % 2147483647
	if s == 0 then
		s = 1
	end
	return setmetatable({ s = s }, Rng)
end
function Rng:next()
	self.s = (self.s * 16807) % 2147483647
	return self.s / 2147483647
end
function Rng:range(a, b)
	return a + (b - a) * self:next()
end
function Rng:pick(list)
	return list[math.min(#list, math.floor(self:next() * #list) + 1)]
end
local function prefix(name)
	return string.match(name or "", "^[^_]+") or ""
end

local ROW1_POOL = { "House_TimberA", "House_TimberB", "House_TimberC", "House_BrickA", "House_BrickB", "Shop_A", "Shop_B",
	"Townhouse_A", "Townhouse_B", "Townhouse_C", "Townhouse_D" }
local ROW2_POOL = { "House_TimberA", "House_TimberB", "House_TimberC", "House_BrickA", "House_BrickB", "Townhouse_A",
	"Townhouse_B", "Townhouse_C", "Townhouse_D" }

local rng = Rng.new(SEED)
local items = {} -- { name, angle, radius, scale, row }
local function add(name, a, r, s, row)
	table.insert(items, { name, a, r, s, row })
end
local a0 = photo + math.pi
do -- 1열
	local total1 = 2 * math.pi * R1
	local mills = {}
	for _, d in WINDMILL_ANGLES do
		table.insert(mills, ((math.rad(d) + photo - a0) % (2 * math.pi)) * R1)
	end
	table.sort(mills)
	local s, prev = 0, nil
	while true do
		local name
		if #mills > 0 and mills[1] <= s + 30 then
			name = "Windmill_A"
			table.remove(mills, 1)
		else
			for _ = 1, 6 do
				name = rng:pick(ROW1_POOL)
				if prefix(name) ~= prefix(prev) then
					break
				end
			end
		end
		local scale = rng:range(ROW1_SCALE[1], ROW1_SCALE[2])
		local w = KIT[name].width * scale
		if s + w > total1 - 3 then
			for _, f in { { "Cottage_A", 1.3 }, { "Pine_A", 1.2 }, { "Pine_B", 1.0 } } do
				local fw = KIT[f[1]].width * f[2]
				if s + fw <= total1 - 1 then
					add(f[1], a0 + (s + fw / 2) / R1, R1 + KIT[f[1]].front * f[2] + (if string.find(f[1], "Pine") then 4 else 0), f[2], 1)
					s += fw + 1
				end
			end
			break
		end
		add(name, a0 + (s + w / 2) / R1, R1 + KIT[name].front * scale, scale, 1)
		prev = name
		s += w + rng:range(1.0, 4.0)
		local r = rng:next()
		if r < 0.22 then
			local sc = rng:range(1.1, 1.5)
			local fw = KIT.Pine_A.width * sc * 0.75
			add("Pine_A", a0 + (s + fw / 2) / R1, R1 + 5 + KIT.Pine_A.front * sc, sc, 1)
			s += fw + 1
		elseif r < 0.36 then
			local sc = rng:range(1.2, 1.35)
			local fw = KIT.Cottage_B.width * sc
			local nm = if rng:next() < 0.5 then "Cottage_A" else "Cottage_B"
			add(nm, a0 + (s + fw / 2) / R1, R1 + 2 + KIT[nm].front * sc, sc, 1)
			s += fw + 1.5
		elseif r < 0.5 then
			local sc = rng:range(0.8, 1.2)
			local fw = KIT.SnowBank_A.width * sc * 0.6
			add("SnowBank_A", a0 + (s + fw / 2) / R1, R1 + 3, sc, 1)
			s += fw
		end
	end
end
for k = 0, 17 do -- 벽과 1열 사이 눈 언덕
	local a = photo + (k + rng:range(0.2, 0.8)) * 2 * math.pi / 18
	add("SnowBank_A", a, wallR + rng:range(5, ROW1_GAP - 4), rng:range(0.6, 0.9), 0)
end
do -- 2열
	local total2 = 2 * math.pi * R2
	local s = rng:range(0, 10)
	local start, prev = s, nil
	while true do
		local name
		for _ = 1, 6 do
			name = rng:pick(ROW2_POOL)
			if prefix(name) ~= prefix(prev) then
				break
			end
		end
		local scale = rng:range(ROW2_SCALE[1], ROW2_SCALE[2])
		local w = KIT[name].width * scale
		if s + w > total2 + start - 2 then
			break
		end
		add(name, a0 + (s + w / 2) / R2, R2 + KIT[name].front * scale, scale, 2)
		prev = name
		s += w + rng:range(-1.0, 3.0)
		if rng:next() < 0.3 then
			local sc = rng:range(1.5, 2.0)
			local fw = KIT.Pine_A.width * sc * 0.6
			add("Pine_B", a0 + (s + fw / 2) / R2, R2 + 6 + KIT.Pine_B.front * sc, sc, 2)
			s += fw
		end
	end
end
do -- 3열: 소나무 숲 + 큰 눈 언덕
	local total3 = 2 * math.pi * R3
	local s = 0
	while s < total3 - 6 do
		local sc = rng:range(ROW3_SCALE[1], ROW3_SCALE[2])
		local nm = if rng:next() < 0.6 then "Pine_A" else "Pine_B"
		add(nm, a0 + s / R3, R3 + rng:range(-4, 8), sc, 3)
		s += KIT[nm].width * sc * rng:range(0.5, 0.75)
		if rng:next() < 0.18 then
			add("SnowBank_A", a0 + s / R3, R3 + 22 + rng:range(0, 10), rng:range(2.0, 3.0), 3)
		end
	end
end

local rowFolder = { [0] = fRow0, [1] = fRow1, [2] = fRow2, [3] = fRow3 }
local placed = { [0] = 0, [1] = 0, [2] = 0, [3] = 0 }
for _, it in items do
	local name, a, r, s, row = it[1], it[2], it[3], it[4], it[5]
	if (row == 2 and not USE_ROW2) or (row == 3 and not USE_ROW3) then
		continue
	end
	local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
	local pos = Vector3.new(center.X, groundY, center.Z) + dir * r
	-- 앞면이 광장 가운데를 보게. 바깥 장식은 부딪히지 않는다(투명벽이 막는다)
	placeModule(name, facing(pos, -dir), s, rowFolder[row], { collide = false, shadow = row <= 1 })
	placed[row] += 1
end

-- 6. 광장 부스 ---------------------------------------------------------------
local backup = ServerStorage:FindFirstChild(BACKUP_NAME)
local function isInteractive(inst: Instance)
	for _, d in inst:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("LuaSourceContainer") then
			return true
		end
	end
	return false
end
local function findOld(name: string)
	for _, d in workspace:GetDescendants() do
		if d.Name == name and (d:IsA("Model") or d:IsA("BasePart")) and not d:IsDescendantOf(root) then
			return d
		end
	end
	if backup then -- 전에 실행해서 백업으로 옮긴 것
		local b = backup:FindFirstChild(name)
		if b then
			return b, true
		end
	end
	return nil
end
local function moveToBackup(inst: Instance)
	if not backup then
		backup = Instance.new("Folder")
		backup.Name = BACKUP_NAME
		backup.Parent = ServerStorage
	end
	local ref = Instance.new("ObjectValue")
	ref.Name = "CMR_OriginalParent"
	ref.Value = inst.Parent
	ref.Parent = inst
	inst.Parent = backup
end
-- 기존 것 자리(바닥 가운데)와 정면 방향. 기존 FBX 에셋도 키트처럼 앞이 피벗의 +Z(= -LookVector)다
local function oldSpot(inst: Instance)
	local cf, size
	if inst:IsA("Model") then
		cf, size = inst:GetBoundingBox()
	else
		cf, size = inst.CFrame, inst.Size
	end
	local pivot = if inst:IsA("Model") then inst:GetPivot() else inst.CFrame
	local pos = Vector3.new(cf.Position.X, cf.Position.Y - size.Y / 2, cf.Position.Z)
	local look = flat(pivot.LookVector)
	return pos, (if look.Magnitude > 0.01 then -look.Unit else Vector3.new(0, 0, 1))
end
local function overlapCheck(label: string, cf: CFrame, size: Vector3)
	local params = OverlapParams.new()
	local ignore = { root, spots, walls, workspace.Terrain }
	for _, name in { "MapGround", "MapFloor", "Baseplate", "MapPaths", "PlotSpotPads" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hits = workspace:GetPartBoundsInBox(cf * CFrame.new(0, size.Y / 2 + 0.5, 0), size - Vector3.new(0, 1, 0), params)
	local names = {}
	for _, h in hits do
		if #names < 4 then
			table.insert(names, h:GetFullName())
		end
	end
	if #hits > 0 then
		note(string.format("%s 자리에 다른 물건이 겹칩니다: %s", label, table.concat(names, ", ")))
	end
end

local stallCF = {}
for _, name in { "Stall_Roulette", "Stall_Potion", "Stall_Upgrade" } do
	local oldInst, inBackup = findOld(OLD_NAMES[name])
	local pos, front
	if oldInst then
		if not inBackup and isInteractive(oldInst) then
			note(OLD_NAMES[name] .. " 안에 상호작용(프롬프트·클릭·스크립트)이 있어 그대로 둡니다. 새 " .. name .. "는 만들지 않습니다")
			continue
		end
		pos, front = oldSpot(oldInst) -- keep이면 기존 부스 방향 그대로
		if not inBackup then
			moveToBackup(oldInst)
		end
	else
		local a = photo + math.rad(STALL_ANGLES[name])
		local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
		pos = Vector3.new(center.X, groundY, center.Z) + dir * STALL_RADIUS
		front = dir
		note(OLD_NAMES[name] .. "가 없어 별 기둥에서 " .. STALL_RADIUS .. " 떨어진 자리에 새로 놓습니다. 위치를 확인해 주세요")
	end
	local out = flat(pos - center)
	if STALL_FACING == "outward" and out.Magnitude > 1 then
		front = out.Unit
	elseif STALL_FACING == "inward" and out.Magnitude > 1 then
		front = -out.Unit
	end
	local cf = facing(pos, front)
	stallCF[name] = cf
	local model = placeModule(name, cf, 1, fPlaza, { collide = true })
	overlapCheck(name, cf, Vector3.new(KIT[name].width, KIT[name].height, KIT[name].depth) * 0.8)
	-- 간판 글자 (이모지 없이 글자만)
	local anchor = KIT[name].SignAnchor
	if anchor then
		local sign = Instance.new("Part")
		sign.Name = "SignText"
		sign.Anchored = true
		sign.CanCollide = false
		sign.CanQuery = false
		sign.CanTouch = false
		sign.CastShadow = false
		sign.Locked = true
		sign.Transparency = 1
		sign.Size = Vector3.new(anchor.w, anchor.h, 0.05)
		sign.CFrame = cf * CFrame.new(anchor.pos)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back -- 부품의 +Z 면 = 부스 정면
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = SIGN_TEXT[name]
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.TextColor3 = Color3.fromRGB(85, 54, 39)
		label.Parent = gui
		gui.Parent = sign
		sign.Parent = model
	end
	addLight(model, cf * CFrame.new(0, KIT[name].height * 0.55, KIT[name].front * 0.6))
end

-- 룰렛 기계: 팀원 모델이 있으면 그것, 없으면 키트 기계
if stallCF.Stall_Roulette then
	local anchor = KIT.Stall_Roulette.MachineAnchor
	local spot = stallCF.Stall_Roulette * CFrame.new(anchor.pos)
	local team = kitFolder:FindFirstChild(TEAM_MACHINE_NAME, true) or workspace:FindFirstChild(TEAM_MACHINE_NAME, true)
	if team and team:IsDescendantOf(root) then
		team = nil
	end
	if team then
		local m = team:Clone()
		if m:IsA("BasePart") then
			local wrap = Instance.new("Model")
			m.Parent = wrap
			m = wrap
		end
		m.Name = "RouletteMachine"
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.Locked = true
			elseif d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
		local box, size = m:GetBoundingBox()
		if FIT_TEAM_MACHINE and size.Y > 0 then
			m:ScaleTo(m:GetScale() * KIT.RouletteMachine.height / size.Y)
			box, size = m:GetBoundingBox()
		end
		-- 바닥 가운데를 기계 자리에 맞춘다 (모델 방향은 피벗 기준)
		local pivot = m:GetPivot()
		local bottom = box.Position - Vector3.new(0, size.Y / 2, 0)
		local offset = pivot:ToObjectSpace(CFrame.new(bottom))
		local target = spot * CFrame.Angles(0, math.rad(TEAM_MACHINE_TURN), 0)
		m:PivotTo(target * CFrame.new(-offset.Position))
		m.Parent = fPlaza
		print("[마켓] 팀원 룰렛 기계를 놓았습니다:", team:GetFullName())
	else
		placeModule("RouletteMachine", spot, 1, fPlaza, { collide = true })
		print("[마켓] 키트 룰렛 기계를 놓았습니다 (팀원 기계를 쓰려면 모델 이름을 " .. TEAM_MACHINE_NAME .. "로)")
	end
end

-- 7. 포토존 ------------------------------------------------------------------
do
	local oldArch, inBackup = findOld(OLD_ARCH_NAME)
	local pos, front
	if oldArch and not inBackup and isInteractive(oldArch) then
		note("PhotoArch 안에 상호작용이 있어 그대로 두고, 새 리스 아치는 그 앞에 놓지 않습니다")
	else
		if oldArch then
			pos, front = oldSpot(oldArch)
			-- 아치는 앞뒤가 같아 보이므로 광장 쪽을 보게 맞춘다
			if front:Dot(flat(center - pos)) < 0 then
				front = -front
			end
			if not inBackup then
				moveToBackup(oldArch)
			end
		else
			local dir = Vector3.new(math.sin(photo), 0, -math.cos(photo))
			pos = Vector3.new(center.X, groundY, center.Z) + dir * (treeRadius + 4)
			front = -dir
			note("PhotoArch가 없어 트리 자리 사이 빈 곳(포토존 방향)에 리스 아치를 놓습니다")
		end
		local cf = facing(pos, front)
		local arch = placeModule("WreathArch", cf, 1, fPhoto, { collide = true })
		local right = cf.RightVector
		placeModule("GiftStack", facing(pos - right * 15 - cf.LookVector * 2, front:Lerp(right, 0.3)), 1, fPhoto, { collide = true })
		placeModule("GiftStack", facing(pos + right * 15 - cf.LookVector * 1, front:Lerp(-right, 0.25)), 0.8, fPhoto, { collide = true })
		placeModule("Snowman_A", facing(pos + right * 19 + front * 3, front), 1, fPhoto, { collide = true })
		addLight(arch, cf * CFrame.new(0, 9, 6))
		overlapCheck("WreathArch", cf, Vector3.new(KIT.WreathArch.width, KIT.WreathArch.height, KIT.WreathArch.depth) * 0.8)
	end
end

root.Parent = decor

-- 8. 가로등·전구 줄 색 맞추기 ---------------------------------------------------
local recolored = 0
if UNIFY_WARM_LIGHTS then
	local targets = {}
	local lamps = workspace:FindFirstChild("MapLamps")
	if lamps then
		table.insert(targets, lamps)
	end
	for _, d in workspace:GetDescendants() do
		if (d.Name == "LampPost" or d.Name == "StringLight") and not d:IsDescendantOf(root) then
			table.insert(targets, d)
		end
	end
	local function warmUp(x: Instance)
		if x:GetAttribute("CMR_OrigColor") == nil then
			x:SetAttribute("CMR_OrigColor", (x :: any).Color)
		end;
		(x :: any).Color = WARM
		recolored += 1
	end
	local seen = {}
	for _, t in targets do
		local list = t:GetDescendants()
		table.insert(list, t)
		for _, d in list do
			if seen[d] then
				continue
			end
			seen[d] = true
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
				warmUp(d)
			elseif d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
				warmUp(d)
			end
		end
	end
end

-- 9. 결과 --------------------------------------------------------------------
local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
if spawn and (flat(spawn.Position) - center).Magnitude > wallR then
	note("SpawnLocation이 투명벽 바깥에 있습니다. 확인해 주세요")
end
print(string.format(
	"[마켓] 만들었습니다 (MapDecor.%s): 1열 %d · 벽 앞 눈 언덕 %d · 2열 %d · 숲 %d, 메시 %d개, 새 불빛 %d개, 전구 색 %d곳. 반지름 1열 %.0f / 2열 %.0f / 숲 %.0f",
	RENEWAL_NAME, placed[1], placed[0], placed[2], placed[3], counts.meshes, counts.lights, recolored, R1, R2, R3))
if #warnings > 0 then
	print(string.format("[마켓] 확인할 것 %d개 (위 노란 경고)", #warnings))
end
print("[마켓] 조명은 tools/studio/christmas_market_lighting.lua로 따로 켭니다. 저장(Cmd + S)을 잊지 마세요")
