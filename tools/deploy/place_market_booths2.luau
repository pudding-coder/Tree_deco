--!strict
-- 광장 둘레 눈밭에 새 마켓 부스 네 개(tools/blender/make_market_booths2.py)를 세운다. 옛 부스 18개(MarketBooths)는 지운다.
-- 부스는 앞뒤 양면이라 하나씩만 세운다: 앞(간판·차양)은 광장(별 기둥)을, 뒤(같은 간판)는 바깥 트리 자리 쪽을 본다.
--   가 구역(2~122도 길 사이): 룰렛 부스
--   나 구역(122~243도): 트리효과 부스
--   나 구역: 리더보드 부스 (tools/blender/make_leaderboard_booth.py, 색 표는 같은 폴더의 LeaderboardBooth_colors.json)
--   다 구역(-117~2도): 물약 부스, 업그레이드 부스
-- 하나만 넣거나 바꾸기: 환경변수 BOOTHS2_ONLY=Booth2Leaderboard (여럿이면 쉼표). 나머지 부스·광장 꾸밈은 건드리지 않는다.
-- 부스마다 앞·뒤·안에 버튼 자리(PromptSpot)가 여럿 있다. src/client/BoothPrompts.luau가 가장 가까운 것 하나에만 버튼을 띄운다.
-- 룰렛 부스 의자 여섯 개는 앉을 수 있다(Seat).
--
-- 사용법: lune run tools/deploy/place_market_booths2.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <색 표.json>
--   <모델 폴더>: tools/deploy/upload_models.py로 받은 Booth2Roulette·Booth2Potion·Booth2Upgrade·Booth2TreeFx·Booth2Leaderboard.rbxm이 든 폴더
--   <색 표.json>: assets/models/map/MarketBooths2_colors.json
--   [스토어 모델 폴더]: assets/models/store. 주면 부스 둘레 눈밭을 테마별로 꾸민다 (tools/deploy/booth_decor.luau, 각 부스 모델의 Decor)
-- 여러 번 돌려도 같다(MapDecor.MarketBooths를 지우고 다시 만든다).

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

-- 자리: 별 기둥에서 본 방향(도, atan2(z, x))과 부스 가운데까지 거리. 길·장식 탁자를 피한 자리다 (docs/MAP.md 2-6).
-- 부스가 별 기둥 전구 줄(MapLamps.Strings)보다 높으므로, 부스를 지나는 줄은 아래 4에서 부스 앞뒤 지붕 끝에 묶는다.
local BOOTHS = {
	{ name = "Booth2Roulette", label = "룰렛 부스", sector = "가", angle = 62, dist = 58 },
	{ name = "Booth2TreeFx", label = "트리효과 부스", sector = "나", angle = 200, dist = 59 },
	{ name = "Booth2Leaderboard", label = "리더보드 부스", sector = "나", angle = 153, dist = 60 },
	{ name = "Booth2Potion", label = "물약 부스", sector = "다", angle = -80, dist = 60 },
	{ name = "Booth2Upgrade", label = "업그레이드 부스", sector = "다", angle = -36, dist = 60 },
}

-- Blender 좌표(x, y, z: y는 앞이 -, z는 위)를 부스 기준 Roblox 좌표로: x = -Blender x, y = Blender z, z = Blender y (앞이 -Z)
local function B(x: number, y: number, z: number): any
	return Vector3.new(-x, z, y)
end
-- Blender 상자 (최소, 최대) -> { 가운데, 크기 }
local function box(name: string, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number)
	local a, b = B(x0, y0, z0), B(x1, y1, z1)
	return {
		name = name,
		cf = CFrame.new((a + b) / 2),
		size = Vector3.new(math.abs(a.X - b.X), math.abs(a.Y - b.Y), math.abs(a.Z - b.Z)),
	}
end
-- Blender 바닥 위 두 점을 잇는 벽 (두께 t, 높이 z0~z1)
local function wall(name: string, x0: number, y0: number, x1: number, y1: number, t: number, z0: number, z1: number)
	local a, b = B(x0, y0, 0), B(x1, y1, 0)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt(Vector3.new(mid.X, (z0 + z1) / 2, mid.Z), Vector3.new(b.X, (z0 + z1) / 2, b.Z))
	return { name = name, cf = cf, size = Vector3.new(t, z1 - z0, len) }
end

local FLOOR = 0.5 -- 마루 윗면 (make_market_booths2.py FLOOR)
local EZ = 13 -- 가판대 부스 처마 높이 (make_market_booths2.py configure의 ez)

-- 충돌 상자 (메시는 닿지 않는다). 가판대 부스: 마루·기둥·옆 낮은 벽·앞 계산대·가운데 양면 진열대.
-- 뒤(트리 쪽)는 열려 있어 들어가서 진열대 앞뒤에 설 수 있다. 진열대 양 끝과 옆벽 사이로 앞 통로에 간다.
local function stallBoxes(hw: number, d: number)
	local list = {
		box("Floor", -hw - 0.6, -d - 0.7, 0, hw + 0.6, d + 0.7, FLOOR),
		box("Counter", -hw + 0.1, -d + 0.1, 0, hw - 0.1, -d + 2.1, 3.6),
		box("Rack", -hw + 2.4, 0.6, 0, hw - 2.4, 2.2, 8.0),
	}
	for _, sx in { -1, 1 } do
		table.insert(list, box("SideWall", sx * hw - 0.3, -d, 0, sx * hw + 0.3, d, 3.25))
		for _, sy in { -1, 1 } do
			table.insert(list, box("Post", sx * hw - 0.4, sy * d - 0.4, 0, sx * hw + 0.4, sy * d + 0.4, EZ))
		end
	end
	return list
end

-- 룰렛 부스 (make_market_booths2.py: 크기 14.5 x 7.0, 슬롯머신 0.7배 x -8.5·0·8.5, 앞줄 원점 y -1.445, 뒷줄 +1.445,
-- 의자는 슬롯머신 앞면에서 CHAIR_GAP 2.4)
local R_HW, R_D = 14.5, 7.0
local SLOT_XS = { -8.5, 0, 8.5 }
local SLOT_Y0 = 1.85 * 0.7 + 0.15
local CHAIR_Y = SLOT_Y0 + 2.4 * 0.7 + 2.4
local SEAT_TOP = FLOOR + 2.3
local function rouletteBoxes()
	local list = {
		box("Floor", -R_HW - 0.6, -R_D - 0.7, 0, R_HW + 0.6, R_D + 0.7, FLOOR),
		box("Divider", -R_HW + 1.2, -0.15, 0, R_HW - 1.2, 0.15, 7.9),
	}
	for _, sx in { -1, 1 } do
		table.insert(list, box("SideWall", sx * R_HW - 0.3, -R_D, 0, sx * R_HW + 0.3, R_D, 3.25))
		table.insert(list, box("Gifts", sx * 12.6 - 0.8, -2.0, 0, sx * 12.6 + 0.8, 2.0, 2.1))
		for _, sy in { -1, 1 } do
			table.insert(list, box("Post", sx * R_HW - 0.4, sy * R_D - 0.4, 0, sx * R_HW + 0.4, sy * R_D + 0.4, EZ))
		end
	end
	for _, x in SLOT_XS do
		for _, sy in { -1, 1 } do -- 슬롯머신 몸통 (앞면 y = 원점 - 1.68, 등 = 원점 + 1.3)
			local yFront, yBack = sy * (SLOT_Y0 + 1.68), sy * 0.1
			table.insert(list, box("SlotMachine", x - 2.5, math.min(yFront, yBack), 0, x + 2.5, math.max(yFront, yBack), FLOOR + 8.0))
		end
	end
	return list
end

-- 트리효과 부스: 팔각 유리 온실 (GH_HW 14.5, GH_D 5.6, GH_CH 2.8, GH_CX 10.6, 앞뒤 입구 반쪽 폭 5.0·높이 10.8, 처마 12)
local GH_HW, GH_D, GH_CH, GH_CX, DOOR_X, GH_EZ, DOOR_Z = 14.5, 5.6, 2.8, 10.6, 5.0, 12.0, 10.8
local function treeBoxes()
	local list = {
		box("Floor", -GH_HW, -GH_D, 0, GH_HW, GH_D, FLOOR),
		box("Tree", -2.0, -2.0, 0, 2.0, 2.0, 11.5),
		box("Platform", -2.7, -2.7, 0, 2.7, 2.7, FLOOR + 0.55),
	}
	for _, sy in { -1, 1 } do
		for _, sx in { -1, 1 } do
			table.insert(list, wall("Wall", sx * DOOR_X, sy * GH_D, sx * GH_CX, sy * GH_D, 0.4, 0, GH_EZ))
			table.insert(list, wall("Wall", sx * GH_CX, sy * GH_D, sx * GH_HW, sy * GH_CH, 0.4, 0, GH_EZ))
		end
		table.insert(list, box("DoorTop", -DOOR_X, sy * GH_D - 0.2, DOOR_Z, DOOR_X, sy * GH_D + 0.2, GH_EZ))
	end
	for _, sx in { -1, 1 } do
		table.insert(list, wall("Wall", sx * GH_HW, -GH_CH, sx * GH_HW, GH_CH, 0.4, 0, GH_EZ))
	end
	for _, p in { { -11.6, -1.9 }, { -11.8, 1.9 }, { -7.6, 3.2 }, { 11.6, -1.9 }, { 11.6, 1.9 }, { 7.6, 3.2 } } do
		table.insert(list, box("Display", p[1] - 1.0, p[2] - 1.0, 0, p[1] + 1.0, p[2] + 1.0, 2.6))
	end
	table.insert(list, box("Roof", -GH_HW, -GH_D, GH_EZ, GH_HW, GH_D, GH_EZ + 0.6))
	return list
end

local STALL_SPOTS = {
	{ -7.5, -6.2 }, { 0, -6.2 }, { 7.5, -6.2 }, -- 계산대 앞
	{ -7.5, -0.85 }, { 0, -0.85 }, { 7.5, -0.85 }, -- 안 통로
	{ -7.5, 3.4 }, { 0, 3.4 }, { 7.5, 3.4 }, -- 진열대 뒤
}
local STALL_LIGHTS = { { -6, -1.2, 11.5, 18, 1.2 }, { 6, -1.2, 11.5, 18, 1.2 }, { 0, 3.2, 11.5, 18, 1.0 } }
local SPECS = {
	Booth2Potion = {
		boxes = stallBoxes(13.5, 4.4),
		-- 버튼 자리: 계산대 앞(광장 쪽), 안 통로, 진열대 뒤(트리 쪽). 각각 가운데와 양쪽
		spots = STALL_SPOTS,
		lights = STALL_LIGHTS,
	},
	Booth2Upgrade = {
		boxes = stallBoxes(13.5, 4.4),
		spots = STALL_SPOTS,
		lights = STALL_LIGHTS,
	},
	Booth2Roulette = {
		boxes = rouletteBoxes(),
		spots = {}, -- 의자마다 (아래에서 채운다)
		lights = { { -7, -4.5, 11.5, 18, 1.1 }, { 7, -4.5, 11.5, 18, 1.1 }, { -7, 4.5, 11.5, 18, 1.1 }, { 7, 4.5, 11.5, 18, 1.1 } },
	},
	Booth2TreeFx = {
		boxes = treeBoxes(),
		-- 입구 밖(앞뒤), 트리 앞뒤, 양 날개
		spots = { { 0, -7.3 }, { 0, 7.3 }, { 0, -3.8 }, { 0, 3.8 }, { -9.5, 0 }, { 9.5, 0 } },
		lights = { { 0, -3.0, 10.5, 22, 1.3 }, { 0, 3.0, 10.5, 22, 1.3 }, { -10, 0, 9.5, 16, 1.0 }, { 10, 0, 9.5, 16, 1.0 } },
	},
}
for _, x in SLOT_XS do
	for _, sy in { -1, 1 } do
		table.insert(SPECS.Booth2Roulette.spots, { x, sy * CHAIR_Y })
	end
end

-- 리더보드 부스 (make_leaderboard_booth.py): 가운데 벽 하나를 두고 앞뒤가 똑같다. 앞쪽 상자를 180도 돌려 뒤에도 놓는다.
-- 레드카펫·눈 더미·걸개는 지나갈 수 있다.
local function leaderboardBoxes()
	local list = { box("Wall", -13.0, -0.5, 0, 13.0, 0.5, 12.0) }
	for _, p in {
		{ "Post", -12.9, -2.7, 1.5, 1.5, 12.0 }, { "Post", 12.9, -2.7, 1.5, 1.5, 12.0 },
		{ "Podium1", 0, -4.9, 5.2, 5.2, 3.3 }, { "Podium2", -5.05, -4.75, 3.9, 3.9, 2.5 }, { "Podium3", 5.05, -4.75, 3.9, 3.9, 2.3 },
		{ "Trophy1", 0, -4.9, 1.8, 1.8, 6.2 }, { "Trophy2", -5.05, -4.75, 1.4, 1.4, 4.7 }, { "Trophy3", 5.05, -4.75, 1.4, 1.4, 4.4 },
		{ "Tree", -8.9, -2.4, 2.7, 2.7, 7.5 }, { "Tree", 8.9, -2.4, 2.7, 2.7, 7.5 },
		{ "Tree", -16.0, -5.2, 2.4, 2.4, 6.5 }, { "Tree", 16.0, -5.2, 2.4, 2.4, 6.5 },
		{ "Crate", -11.35, -5.2, 2.6, 2.4, 5.1 }, { "Crate", -13.1, -7.9, 3.1, 2.7, 2.6 }, { "Star", -13.1, -7.9, 2.4, 0.8, 5.2 },
		{ "Gift", -9.0, -5.6, 1.9, 1.9, 2.8 }, { "Gift", -14.0, -10.55, 2.3, 2.2, 1.9 },
		{ "Crate", 11.35, -5.2, 3.2, 2.8, 6.4 }, { "Crate", 13.2, -8.4, 2.9, 2.5, 2.2 }, { "Star", 13.2, -8.4, 2.4, 0.8, 4.8 },
		{ "Gift", 8.35, -5.0, 1.8, 1.7, 3.2 }, { "Gift", 9.4, -7.4, 1.7, 1.6, 2.9 },
		{ "Rope", -8.75, -11.1, 0.8, 0.8, 3.8 }, { "Rope", -7.75, -8.0, 0.8, 0.8, 3.8 },
		{ "Rope", 8.75, -11.1, 0.8, 0.8, 3.8 }, { "Rope", 7.75, -8.0, 0.8, 0.8, 3.8 },
	} do
		local name, x, y, w, d, h = table.unpack(p)
		for _, s in { 1, -1 } do
			table.insert(list, box(name, s * x - w / 2, s * y - d / 2, 0, s * x + w / 2, s * y + d / 2, h))
		end
	end
	for _, s in { 1, -1 } do -- 벨벳 줄
		for _, sx in { 1, -1 } do
			table.insert(list, wall("Rope", s * sx * 8.75, s * -11.1, s * sx * 7.75, s * -8.0, 0.4, 0, 2.9))
		end
	end
	return list
end
SPECS.Booth2Leaderboard = {
	boxes = leaderboardBoxes(),
	spots = { { 0, -9.6 }, { -5, -9.6 }, { 5, -9.6 }, { 0, 9.6 }, { -5, 9.6 }, { 5, 9.6 } }, -- 레드카펫 위 (앞뒤)
	lights = {
		{ -7, -7.8, 10.2, 18, 1.2 }, { 7, -7.8, 10.2, 18, 1.2 }, { 0, -10.5, 14.5, 16, 1.0 },
		{ -7, 7.8, 10.2, 18, 1.2 }, { 7, 7.8, 10.2, 18, 1.2 }, { 0, 10.5, 14.5, 16, 1.0 },
	},
}
local FOOT_TOP = 18

local basePath, outPath, modelDir, colorsPath, storeDir = process.args[1], process.args[2], process.args[3], process.args[4], process.args[5]
if not (basePath and outPath and modelDir and colorsPath) then
	print("사용법: lune run tools/deploy/place_market_booths2.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <색 표.json>")
	process.exit(2)
end

local function fail(msg: string)
	print("부스 넣기 실패: " .. msg)
	process.exit(1)
end

local palette = serde.decode("json", fs.readFile(colorsPath))
do -- 리더보드 부스는 만드는 스크립트가 따로라 색 표도 따로다 (색 이름이 모두 Lb로 시작해 겹치지 않는다)
	local extra = serde.decode("json", fs.readFile((string.gsub(colorsPath, "[^/]+$", "LeaderboardBooth_colors.json"))))
	for _, part in { "colors", "materials", "transparency", "booths" } do
		for key, value in extra[part] do
			palette[part][key] = value
		end
	end
end
local ONLY = process.env.BOOTHS2_ONLY
if ONLY == "" then
	ONLY = nil
end
local onlySet = {}
for name in string.gmatch(ONLY or "", "[^,]+") do
	if not SPECS[name] then
		fail("BOOTHS2_ONLY에 없는 부스 이름: " .. name)
	end
	onlySet[name] = true
end
local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local decor = ws:FindFirstChild("MapDecor")
if not decor then
	fail("Workspace.MapDecor가 없습니다")
end

-- 광장 가운데: 별 기둥 파트들의 가운데
local pole = ws:FindFirstChild("StarPole", true)
if not pole then
	fail("StarPole(별 기둥)이 없습니다")
end
local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
for _, d in pole:GetDescendants() do
	if d:IsA("BasePart") then
		local p, s = d.CFrame.Position, d.Size
		lo = Vector3.new(math.min(lo.X, p.X - s.X / 2), 0, math.min(lo.Z, p.Z - s.Z / 2))
		hi = Vector3.new(math.max(hi.X, p.X + s.X / 2), 0, math.max(hi.Z, p.Z + s.Z / 2))
	end
end
local center = (lo + hi) / 2

local groundY = 0
local baseFolder = ws:FindFirstChild("Baseplate")
local basePart = baseFolder and (if baseFolder:IsA("BasePart") then baseFolder else baseFolder:FindFirstChild("Baseplate"))
if basePart and basePart:IsA("BasePart") then
	groundY = basePart.CFrame.Position.Y + basePart.Size.Y / 2
end

-- 1. 옛 부스 지우기 (옛 부스가 ServerStorage로 옮겨 둔 입체 눈은 그대로 둔다)
local old = decor:FindFirstChild("MarketBooths")
local folder
if ONLY then
	folder = old or fail("MapDecor.MarketBooths가 없습니다. BOOTHS2_ONLY 없이 먼저 돌려 주세요")
	for name in onlySet do
		local before = folder:FindFirstChild(name)
		if before then
			before:Destroy()
			print("[지움] MapDecor.MarketBooths." .. name)
		end
	end
else
	if old then
		old:Destroy()
		print("[지움] MapDecor.MarketBooths")
	end
	folder = Instance.new("Folder")
	folder.Name = "MarketBooths"
end

local function hiddenPart(parent: any, name: string, cf: any, size: any, collide: boolean)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Locked = true
	p.Parent = parent
	return p
end

local function loadMeshes(name: string): ({ any }, number)
	local spec = palette.booths[name]
	if not spec or not spec.meshes then
		fail("색 표에 " .. name .. " 치수가 없습니다")
	end
	local path = modelDir .. "/" .. name .. ".rbxm"
	if not fs.isFile(path) then
		fail(path .. " 이 없습니다 (upload_models.py로 받아 주세요)")
	end
	local meshes = {}
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, d in list do
			if d:IsA("MeshPart") then
				table.insert(meshes, d)
			end
		end
	end
	if #meshes == 0 then
		fail(name .. ".rbxm에 메시가 없습니다")
	end
	-- Roblox가 FBX를 들일 때 크기를 키운다: 메시마다 Blender에서 잰 가장 긴 변으로 배율을 되찾는다
	local ks = {}
	for _, m in meshes do
		local want = spec.meshes[m.Name]
		if not want then
			fail("색 표에 없는 메시 이름: " .. m.Name)
		end
		table.insert(ks, want / math.max(m.Size.X, m.Size.Y, m.Size.Z))
	end
	table.sort(ks)
	local k = ks[math.floor(#ks / 2) + 1]
	if ks[#ks] / ks[1] > 1.02 then
		fail(string.format("%s 메시 배율이 서로 다릅니다 (%.5f ~ %.5f)", name, ks[1], ks[#ks]))
	end
	return meshes, k
end

local footprints = {}
local pivots = {} -- 부스 이름 -> 바닥 가운데 CFrame (아래 4에서 쓴다)
for _, info in BOOTHS do
	local spec = SPECS[info.name]
	local a = math.rad(info.angle)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local pos = Vector3.new(center.X + dir.X * info.dist, groundY, center.Z + dir.Z * info.dist)
	local pivot = CFrame.lookAt(pos, Vector3.new(center.X, groundY, center.Z)) -- 앞(-Z)이 광장을 본다
	pivots[info.name] = pivot -- 전구 줄(아래 4)과 눈(아래 2)은 안 바꾸는 부스 자리도 쓴다
	local boxes = {}
	for _, bx in spec.boxes do
		table.insert(boxes, { center = bx.cf.Position, size = bx.size, cf = bx.cf })
	end
	table.insert(footprints, { inv = pivot:Inverse(), name = info.name, boxes = boxes })
	if ONLY and not onlySet[info.name] then
		continue
	end
	local meshes, k = loadMeshes(info.name)

	-- 룰렛 부스 릴: 릴마다 모델(R<대><릴>)과 축 파트(Axle, RightVector = 축). src/client/SlotReels.luau가 돌린다
	local reelModels = {}
	local reelsFolder = nil
	local reelSpec = palette.booths[info.name].reels
	if reelSpec then
		reelsFolder = Instance.new("Folder")
		reelsFolder.Name = "Reels"
		for name, r in reelSpec do
			local rm = Instance.new("Model")
			rm.Name = name
			rm:SetAttribute("Machine", r.machine)
			rm:SetAttribute("Reel", r.reel)
			local axis = Vector3.new(-r.axis[1], 0, r.axis[2])
			local axleCf = pivot * CFrame.fromMatrix(B(r.center[1], r.center[2], r.center[3]), axis, Vector3.new(0, 1, 0))
			hiddenPart(rm, "Axle", axleCf, Vector3.new(0.2, 0.2, 0.2), false)
			rm.Parent = reelsFolder
			reelModels[name] = rm
		end
	end

	local model = Instance.new("Model")
	model.Name = info.name -- BoothPrompts는 이름의 Booth2<종류>로 부스 종류를 안다
	model:SetAttribute("BlenderModel", true)
	model:SetAttribute("Label", info.label)
	model:SetAttribute("Sector", info.sector)
	for _, m in meshes do
		local key = string.match(m.Name, "^Booth2%a+_[MR]%d+_(%w+)$") or string.match(m.Name, "^Booth2%a+_(%w+)$")
		local rgb = key and palette.colors[key]
		if not rgb then
			fail("색 표에 없는 색: " .. m.Name)
		end
		local local_ = m.CFrame
		m.Size = m.Size * k
		m.CFrame = pivot * (CFrame.new(local_.Position * k) * local_.Rotation)
		m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		local mat = palette.materials[key]
		m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
		m.Transparency = palette.transparency[key] or 0
		m.Anchored = true
		m.CanCollide = false
		m.CanTouch = false
		m.CanQuery = false
		m.CastShadow = not (mat == "Neon" or mat == "Glass")
		m.Locked = true
		for _, d in m:GetChildren() do
			d:Destroy()
		end
		local reelName = string.match(m.Name, "^Booth2%a+_(R%d+)_%w+$")
		if reelName then
			m.Parent = reelModels[reelName] or fail("색 표 reels에 없는 릴: " .. m.Name)
		else
			m.Parent = model
		end
	end

	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = model
	for _, bx in spec.boxes do
		hiddenPart(collision, bx.name, pivot * bx.cf, bx.size, true)
	end

	-- 불빛 (밤에 Weather.luau가 MapDecor 불빛을 밝힌다)
	local warm = Color3.fromRGB(255, 204, 128)
	for _, l in spec.lights do
		local p = hiddenPart(model, "BoothLight", pivot * CFrame.new(B(l[1], l[2], l[3])), Vector3.new(0.2, 0.2, 0.2), false)
		local pl = Instance.new("PointLight")
		pl.Color = warm
		pl.Range = l[4]
		pl.Brightness = l[5]
		pl.Shadows = false
		pl.Parent = p
	end

	-- 버튼 자리 (src/client/BoothPrompts.luau가 ProximityPrompt를 단다)
	for _, s in spec.spots do
		hiddenPart(model, "PromptSpot", pivot * CFrame.new(B(s[1], s[2], 3.2)), Vector3.new(0.5, 0.5, 0.5), false)
	end

	-- 룰렛 부스 의자: 앉을 수 있다. 앉으면 슬롯머신을 본다
	if info.name == "Booth2Roulette" then
		for _, x in SLOT_XS do
			for _, sy in { -1, 1 } do
				local at = B(x, sy * CHAIR_Y, SEAT_TOP - 0.1)
				local look = B(x, 0, SEAT_TOP - 0.1)
				local seat = Instance.new("Seat")
				seat.Name = "SlotChair"
				seat.Anchored = true
				seat.Size = Vector3.new(1.6, 0.2, 1.6)
				seat.CFrame = pivot * CFrame.lookAt(at, look)
				seat.Transparency = 1
				seat.CanCollide = true
				seat.CanTouch = true
				seat.CastShadow = false
				seat.Parent = model
			end
		end
	end

	-- 리더보드 판 막대: 서버(src/server/LeaderboardBooth.luau)가 1~3위 이름과 값을 적는 자리. 앞면(-Z)이 보는 쪽
	for _, r in palette.booths[info.name].bars or {} do
		local x, y = (r.x0 + r.x1) / 2, r.y - 0.045
		for _, s in { 1, -1 } do
			local cf = pivot * CFrame.new(B(s * x, s * y, r.z)) * CFrame.Angles(0, if s < 0 then math.pi else 0, 0)
			hiddenPart(model, "RankBar", cf, Vector3.new(r.x1 - r.x0, r.h, 0.05), false):SetAttribute("Rank", r.rank)
		end
	end

	if reelsFolder then
		reelsFolder.Parent = model
	end
	model.WorldPivot = pivot
	model.Parent = folder
	print(string.format("[%s] 메시 %d개, 배율 %.5f, %s 구역 %d도 거리 %.1f, 자리 (%.1f, %.1f, %.1f)", model.Name, #meshes, k, info.sector,
		info.angle, info.dist, pos.X, pos.Y, pos.Z))
end
if not ONLY then
	folder.Parent = decor
end

-- 2. 부스 자리의 입체 눈(MapSnow)은 마루를 뚫고 나오므로 ServerStorage로 옮긴다 (지우지 않는다)
local function inside(q: any, margin: number): string?
	for _, f in footprints do
		local l = f.inv * q
		for _, bx in f.boxes do
			local d = bx.cf:Inverse() * l
			if math.abs(d.X) < bx.size.X / 2 + margin and math.abs(d.Z) < bx.size.Z / 2 + margin then
				return f.name
			end
		end
	end
	return nil
end
local moved = 0
local snow = ws:FindFirstChild("MapSnow")
if snow then
	local store = game:GetService("ServerStorage")
	local keep = store:FindFirstChild("RemovedByBooths") or Instance.new("Folder")
	keep.Name = "RemovedByBooths"
	keep.Parent = store
	-- 부스를 옮겨서 이제 안 겹치는 눈은 제자리로 돌려놓는다
	for _, d in keep:GetChildren() do
		local path = d:GetAttribute("OriginalParent")
		if d:IsA("BasePart") and path and not inside(d.CFrame.Position, 1) then
			local home = snow:FindFirstChild(string.match(path, "([^%.]+)$"))
			if home then
				d.Parent = home
				print("[눈] 부스가 떠난 자리의 입체 눈 하나를 되돌렸습니다")
			end
		end
	end
	for _, d in snow:GetDescendants() do
		if d:IsA("BasePart") and d.Parent and inside(d.CFrame.Position, 1) then
			local top = d
			while top.Parent ~= nil and top.Parent ~= snow and not (top.Parent :: any):IsA("Folder") do
				top = top.Parent :: any
			end
			top:SetAttribute("OriginalParent", top.Parent and top.Parent:GetFullName() or "")
			top.Parent = keep
			moved += 1
		end
	end
end
print(string.format("[눈] 부스 자리의 입체 눈 %d개를 ServerStorage.RemovedByBooths로 옮겼습니다", moved))

-- 3. 부스와 겹치는 다른 것 알려 주기 (옮기지 않는다)
local hits = {}
for _, d in ws:GetDescendants() do
	if d:IsA("BasePart") and not d:IsDescendantOf(folder) and d.Transparency < 1 then
		local skip = false
		for _, name in { "MapPaths", "MapSnow", "Baseplate", "Terrain", "ChristmasVillageExterior", "Strings" } do
			local f = ws:FindFirstChild(name, true)
			if f and (d == f or d:IsDescendantOf(f)) then
				skip = true
				break
			end
		end
		if not skip then
			local q = d.CFrame.Position
			local booth = inside(q, 0)
			if booth and q.Y < groundY + FOOT_TOP then
				local top = d
				while top.Parent and top.Parent ~= ws and top.Parent ~= decor and not top.Parent:IsA("Folder") do
					top = top.Parent
				end
				hits[top:GetFullName() .. " -> " .. booth] = true
			end
		end
	end
end
local n = 0
for key in hits do
	print("[겹침] " .. key)
	n += 1
end
print(string.format("[겹침] %d개 (손으로 옮기거나 그대로 둔다)", n))

-- 3-1. 광장 꾸밈(눈사람·크리스마스 트리·식탁·음식·산타·오리·리스·책·큰 전구 줄)을 사용자 요청으로 뺀다 (2026-12-22).
-- 지우지 않고 ServerStorage.RemovedPlazaDeco로 옮긴다 (트리효과 부스 옆 큰 트리가 여기 트리를 복사해 쓴다). 별 기둥(StarPole)은 그대로.
if not ONLY then
	local store = game:GetService("ServerStorage")
	local keep = store:FindFirstChild("RemovedPlazaDeco") or Instance.new("Folder")
	keep.Name = "RemovedPlazaDeco"
	keep.Parent = store
	local plaza = decor:FindFirstChild("map deco")
	local moved = 0
	for _, name in {
		"Snowman", "Christmas Tree", "Festive Table", "Christmas Fruitcake", "Christmas Hot Cocoa",
		"Owens Santa Duck of Christmas", "Santa Claus", "lamp line",
		"christmas food with bowl", "christmas journal", "christmas liss",
	} do
		for _, from in { plaza, decor } do
			local m = from and from:FindFirstChild(name)
			if m and m ~= plaza then
				m.Parent = keep
				moved += 1
			end
		end
	end
	print(string.format("[광장 꾸밈] %d개를 ServerStorage.RemovedPlazaDeco로 옮겼습니다", moved))
end

-- 3-2. 부스 둘레 눈밭 꾸미기 (테마별 Creator Store 모델 + 광장 눈사람·트리·식탁 복사). tools/deploy/booth_decor.luau
if storeDir and not ONLY then
	require("./booth_decor")({
		game = game,
		folder = folder,
		pivots = pivots,
		groundY = groundY,
		storeDir = storeDir,
		debug = process.env.BOOTH_DECOR_DEBUG ~= nil,
	})
end

-- 4. 별 기둥 전구 줄(MapLamps.Strings)이 부스를 지나면 부스 지붕 끝에 묶는다:
--    별 기둥에서 부스 앞 지붕 끝까지, 부스 뒤 지붕 끝에서 가로등까지 두 토막으로 처지게 하고, 부스 위를 지나던 전선·전구는 뺀다
--    (뺀 것은 ServerStorage.RemovedByBooths.Strings에 둔다). 줄은 tools/studio/lamps_ring.lua가
--    별 기둥 쪽 끝 a에서 가로등 쪽 끝 b까지 SAG만큼 처지게 만든 것이다. 여러 번 돌려도 같다: 먼저 원래 줄로 되돌린 다음 다시 묶는다.
local SAG = 0.06 -- lamps_ring.lua의 SAG
-- 묶는 곳: 지붕 처마 끝 (부스 기준 앞뒤 거리 = 지붕 RY, 높이 = 처마 EZ 조금 위). make_market_booths2.py의 configure·GH_* 값
local TIE = {
	Booth2Roulette = { depth = 7.0 + 1.1, z = 13.3 },
	Booth2Potion = { depth = 4.4 + 1.1, z = 13.3 },
	Booth2Upgrade = { depth = 4.4 + 1.1, z = 13.3 },
	Booth2TreeFx = { depth = 5.6 + 0.6, z = 12.3 },
}
-- 리더보드 부스는 TIE에 없다: 양옆 줄(138도·168도)이 지붕 끝보다 바깥·위로 지나가서 묶지 않아도 된다
local rects = {}
for _, info in BOOTHS do
	if not TIE[info.name] then
		continue
	end
	local spec = palette.booths[info.name]
	-- 부스 기준 좌표의 바닥 사각형: x = -Blender x, z = Blender y
	table.insert(rects, {
		name = info.name,
		inv = pivots[info.name]:Inverse(),
		x0 = -spec.hi[1], x1 = -spec.lo[1], z0 = spec.lo[2], z1 = spec.hi[2],
		tieY = groundY + TIE[info.name].z,
		depth = TIE[info.name].depth,
	})
end
local function rectAt(p: any): any
	for _, rc in rects do
		local l = rc.inv * p
		if l.X >= rc.x0 - 0.3 and l.X <= rc.x1 + 0.3 and l.Z >= rc.z0 - 0.3 and l.Z <= rc.z1 + 0.3 then
			return rc
		end
	end
	return nil
end
local lamps = ws:FindFirstChild("MapLamps")
local stringsFolder = lamps and lamps:FindFirstChild("Strings")
local tied = 0
if stringsFolder then
	local store = game:GetService("ServerStorage")
	local keepRoot = store:FindFirstChild("RemovedByBooths") or Instance.new("Folder")
	keepRoot.Name = "RemovedByBooths"
	keepRoot.Parent = store
	local keep = keepRoot:FindFirstChild("Strings") or Instance.new("Folder")
	keep.Name = "Strings"
	keep.Parent = keepRoot
	local flat = Vector3.new(1, 0, 1)
	for _, str in stringsFolder:GetChildren() do
		-- 전에 뺀 전선·전구를 되돌린다
		local held = keep:FindFirstChild(str.Name)
		if held then
			for _, d in held:GetChildren() do
				d.Parent = str
			end
			held:Destroy()
		end
		local wires, bulbs = {}, {}
		for _, d in str:GetChildren() do
			if d:IsA("BasePart") and d.Name == "Wire" then
				table.insert(wires, d)
			elseif d:IsA("BasePart") and d.Name == "Bulb" then
				table.insert(bulbs, d)
			end
		end
		if #wires == 0 then
			continue
		end
		local thick = wires[1].Size.X
		local function ends(w: any): (any, any)
			local half = w.CFrame.LookVector * (w.Size.Z - thick) / 2
			return w.CFrame.Position - half, w.CFrame.Position + half
		end
		-- 줄 두 끝: 전선 끝점 중 별 기둥에서 가장 가까운 것(a)과 가장 먼 것(b). 끊은 줄은 속성 EndA·EndB에 적어 둔다
		local a, b = str:GetAttribute("EndA"), str:GetAttribute("EndB")
		if not (a and b) then
			for _, w in wires do
				local p0, p1 = ends(w)
				for _, q in { p0, p1 } do
					local r = ((q - center) * flat).Magnitude
					if not a or r < ((a - center) * flat).Magnitude then
						a = q
					end
					if not b or r > ((b - center) * flat).Magnitude then
						b = q
					end
				end
			end
		end
		local length = (b - a).Magnitude
		local flatAB = (b - a) * flat
		local function tOf(q: any): number
			return math.clamp(((q - a) * flat):Dot(flatAB) / flatAB:Dot(flatAB), 0, 1)
		end
		local function sagged(p: any, q: any, u: number): any
			return p:Lerp(q, u) - Vector3.new(0, (q - p).Magnitude * SAG * 4 * u * (1 - u), 0)
		end
		-- 전선·전구마다 줄 위 자리(t, 0 = a, 1 = b)를 처음 한 번 적어 둔다 (들어 올렸던 줄도 x·z는 그대로라 t가 맞다)
		for _, w in wires do
			if not w:GetAttribute("T0") then
				local p0, p1 = ends(w)
				local t0, t1 = tOf(p0), tOf(p1)
				w:SetAttribute("T0", math.min(t0, t1))
				w:SetAttribute("T1", math.max(t0, t1))
			end
		end
		for _, bl in bulbs do
			if not bl:GetAttribute("T") then
				bl:SetAttribute("T", tOf(bl.CFrame.Position))
			end
		end
		-- 부스를 지나는 구간 [tIn, tOut]
		local tIn, tOut, rc = nil, nil, nil
		for i = 0, 400 do
			local t = i / 400
			local hit = rectAt(a:Lerp(b, t))
			if hit then
				rc = rc or hit
				tIn = tIn or t
				tOut = t
			end
		end
		local curve
		if rc then
			-- 지붕 처마 끝(부스 기준 z = -depth, +depth)을 지나는 t
			local z0, z1 = (rc.inv * a).Z, (rc.inv * b).Z
			local tF = math.clamp((-rc.depth - z0) / (z1 - z0), tIn, tOut)
			local tB = math.clamp((rc.depth - z0) / (z1 - z0), tIn, tOut)
			tIn, tOut = math.min(tF, tB), math.max(tF, tB)
			local front = Vector3.new(a:Lerp(b, tIn).X, rc.tieY, a:Lerp(b, tIn).Z)
			local back = Vector3.new(a:Lerp(b, tOut).X, rc.tieY, a:Lerp(b, tOut).Z)
			curve = function(t: number): any?
				if t <= tIn then
					return sagged(a, front, t / tIn)
				elseif t >= tOut then
					return sagged(back, b, (t - tOut) / (1 - tOut))
				end
				return nil
			end
		else
			curve = function(t: number): any?
				return sagged(a, b, t)
			end
		end
		local held2 = nil
		local function hold(part: any)
			if not held2 then
				held2 = Instance.new("Folder")
				held2.Name = str.Name
				held2.Parent = keep
			end
			part.Parent = held2
		end
		for _, w in wires do
			local t0, t1 = w:GetAttribute("T0"), w:GetAttribute("T1")
			if rc then
				if t0 >= tIn and t1 <= tOut then
					hold(w)
					continue
				elseif t0 < tIn and t1 > tIn then
					t1 = tIn
				elseif t0 < tOut and t1 > tOut then
					t0 = tOut
				end
			end
			local p0, p1 = curve(t0), curve(t1)
			local seg = (p1 - p0).Magnitude
			w.Size = Vector3.new(w.Size.X, w.Size.Y, seg + thick)
			w.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
		end
		for _, bl in bulbs do
			local t = bl:GetAttribute("T")
			local p = curve(t)
			if not p or (rc and t > tIn - 0.012 and t < tOut + 0.012) then
				hold(bl)
			else
				bl.CFrame = CFrame.new(p - Vector3.new(0, bl.Size.X * 0.6, 0))
			end
		end
		if rc then
			str:SetAttribute("EndA", a)
			str:SetAttribute("EndB", b)
			tied += 1
			print(string.format("[전구 줄] %s을 %s 지붕 끝에 묶었습니다", str.Name, rc.name))
		end
	end
end
print(string.format("[전구 줄] %d개를 부스 지붕 끝에 묶었습니다", tied))

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
