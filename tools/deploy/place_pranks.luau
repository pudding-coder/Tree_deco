--!strict
-- 트리 장난 아이템(tools/blender/make_prank_items.py)을 플레이스에 넣는다.
--
-- 사용법: lune run tools/deploy/place_pranks.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <표.json>
--   <모델 폴더>: tools/deploy/upload_models.py로 받은 Prank*.rbxm이 든 폴더, <표>: assets/models/map/PrankItems.json
-- 결과: ReplicatedStorage.PrankModels(손에 드는 아이템·트리에 감기는 휴지), Workspace.MapDecor.PrankStands(거치대 넷).
-- 여러 번 돌려도 같다(두 폴더만 지우고 다시 만든다). 부스·둘레 장식은 건드리지 않는다.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local ITEMS = { "PrankMatch", "PrankWand", "PrankTissue", "PrankBucket", "PrankWrap" }
-- 거치대 자리. 부스 기준 Blender 좌표(앞이 -y)와 돌리는 각도(도). 둘레 장식의 빈자리다
local STANDS = {
	{ model = "PrankStandMatch", item = "Match", booth = "Booth2Roulette", x = -19.2, y = -1.4, yaw = -35 },
	{ model = "PrankStandWand", item = "Wand", booth = "Booth2Potion", x = -14.6, y = -9.6, yaw = -8 },
	{ model = "PrankStandTissue", item = "Tissue", booth = "Booth2Upgrade", x = 18.1, y = -7.2, yaw = 90 },
	-- 빙어 체험 존: 호수 가운데 기준 각도(입구 0도)·거리. 울타리 안쪽 눈 테두리에서 호수를 본다
	{ model = "PrankStandBucket", item = "Bucket", angle = 31, r = 39.7 },
}

local basePath, outPath, modelDir, tablePath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelDir and tablePath) then
	print("사용법: lune run tools/deploy/place_pranks.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <표.json>")
	process.exit(2)
end

local function fail(msg: string): any
	print("트리 장난 넣기 실패: " .. msg)
	return process.exit(1)
end

local info = serde.decode("json", fs.readFile(tablePath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local storage = game:GetService("ReplicatedStorage")
local decor = ws:FindFirstChild("MapDecor") or fail("MapDecor가 없습니다")
local booths = decor:FindFirstChild("MarketBooths") or fail("MapDecor.MarketBooths가 없습니다")

local function B(x: number, y: number, z: number): any
	return Vector3.new(-x, z, y)
end

-- 메시를 읽어 원래 크기로 되돌리고 색·재질을 칠한다. CFrame은 모델 원점 기준
local function load(name: string): { any }
	local path = modelDir .. "/" .. name .. ".rbxm"
	if not fs.isFile(path) then
		fail(path .. " 이 없습니다 (upload_models.py로 받아 주세요)")
	end
	local sizes = info.models[name].meshes
	local meshes, ks, want = {}, {}, 0
	for _ in sizes do
		want += 1
	end
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, d in list do
			if d:IsA("MeshPart") then
				local size = sizes[d.Name] or fail("표에 없는 메시 이름: " .. d.Name)
				table.insert(meshes, d)
				table.insert(ks, size / math.max(d.Size.X, d.Size.Y, d.Size.Z))
			end
		end
	end
	if #meshes ~= want then
		fail(string.format("%s 메시가 %d개여야 하는데 %d개입니다", name, want, #meshes))
	end
	table.sort(ks)
	if ks[#ks] / ks[1] > 1.03 then
		fail(string.format("%s 메시 배율이 서로 다릅니다 (%.5f ~ %.5f)", name, ks[1], ks[#ks]))
	end
	local k = ks[math.floor(#ks / 2) + 1]
	for _, m in meshes do
		local key = string.match(m.Name, "_(%w+)$") :: string
		local rgb = info.colors[key] or fail("표에 없는 색: " .. m.Name)
		local cf = m.CFrame
		m.Size = m.Size * k
		m.CFrame = CFrame.new(cf.Position * k) * cf.Rotation
		m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		local mat = info.materials[key]
		m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
		m.Transparency = info.transparency[key] or 0
		m.Anchored = true
		m.CanCollide = false
		m.CanTouch = false
		m.CanQuery = false
		m.CastShadow = not (mat == "Neon" or mat == "Glass" or key == "Snow" or key == "Snow2")
		for _, d in m:GetChildren() do
			d:Destroy()
		end
	end
	return meshes
end

local function hidden(parent: any, name: string, cf: any, size: any, collide: boolean): any
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CastShadow = false
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = collide -- 바닥 눈뭉치가 거치대 자리에 떨어지지 않게 광선에 걸린다
	p.Locked = true
	p.Parent = parent
	return p
end

-- 손에 드는 아이템: 원점 기준 그대로 넣는다. 서버(PrankService)가 Tool로 묶는다
local old = storage:FindFirstChild("PrankModels")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "PrankModels"
folder.Parent = storage
for _, name in ITEMS do
	local model = Instance.new("Model")
	model.Name = name
	for _, m in load(name) do
		m.Parent = model
	end
	local ref = info.models[name].foliage
	if ref then
		model:SetAttribute("FoliageSize", Vector3.new(ref[1], ref[3], ref[2])) -- 이 크기의 나뭇잎 메시에 맞춘 모양이다
	end
	model.Parent = folder
	print(string.format("[넣음] PrankModels.%s: 메시 %d개", name, #model:GetChildren()))
end

-- 거치대
local before = decor:FindFirstChild("PrankStands")
if before then
	before:Destroy()
end
local stands = Instance.new("Folder")
stands.Name = "PrankStands"
stands.Parent = decor
for _, s in STANDS do
	local pivot
	if s.booth then
		local booth = booths:FindFirstChild(s.booth) or fail(s.booth .. "가 없습니다")
		local floor = booth.Collision:FindFirstChild("Floor") or fail(s.booth .. "에 Collision.Floor가 없습니다")
		pivot = floor.CFrame * CFrame.new(0, -floor.Size.Y / 2, 0) * CFrame.new(B(s.x, s.y, 0)) * CFrame.Angles(0, -math.rad(s.yaw), 0)
	else
		local zone = ws:FindFirstChild("IceFishingZone") or fail("IceFishingZone이 없습니다")
		local c, main = ws.MapWalls:GetAttribute("IceFishingCenter"), ws.MapWalls:GetAttribute("MainCenter")
		local to = Vector3.new(main.X - c.X, 0, main.Z - c.Z).Unit
		local side = Vector3.new(-to.Z, 0, to.X)
		local a = math.rad(s.angle)
		local rim = zone.Pond.SnowRim
		local at = Vector3.new(c.X, rim.CFrame.Position.Y + rim.Size.X / 2, c.Z) + (to * math.cos(a) + side * math.sin(a)) * s.r
		pivot = CFrame.lookAt(at, Vector3.new(c.X, at.Y, c.Z)) -- 앞(-Z)이 호수
	end
	local model = Instance.new("Model")
	model.Name = s.item .. "Stand"
	model:SetAttribute("PrankItem", s.item) -- src/server/PrankService.luau의 아이템 이름
	local spec = info.models[s.model]
	local meshes = load(s.model)
	for _, m in meshes do
		m.CFrame = pivot * m.CFrame
		m.Locked = true
		m.Parent = model
	end
	for _, b in spec.solids do
		hidden(model, "Solid", pivot * CFrame.new(B(b[1], b[2], b[6] / 2)) * CFrame.Angles(0, -math.rad(b[3]), 0), Vector3.new(b[4], b[6], b[5]), true)
	end
	for _, l in spec.lights do
		local p = hidden(model, "StandLight", pivot * CFrame.new(B(l[1], l[2], l[3])), Vector3.new(0.2, 0.2, 0.2), false)
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(l[6][1], l[6][2], l[6][3])
		pl.Range = l[4]
		pl.Brightness = l[5]
		pl.Shadows = false
		pl.Parent = p
	end
	local spot = hidden(model, "PromptSpot", pivot * CFrame.new(B(spec.spot[1], spec.spot[2], spec.spot[3])), Vector3.new(0.4, 0.4, 0.4), false)
	model.PrimaryPart = spot
	model.Parent = stands
	local p = pivot.Position
	print(string.format("[거치대] %s: 메시 %d개, 자리 (%.1f, %.2f, %.1f)", model.Name, #meshes, p.X, p.Y, p.Z))
end

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
