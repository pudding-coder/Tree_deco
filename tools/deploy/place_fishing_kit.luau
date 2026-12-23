--!strict
-- 빙어 낚시 도구(tools/blender/make_fishing_kit.py)를 플레이스에 넣는다.
--
-- 사용법: lune run tools/deploy/place_fishing_kit.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <표.json>
--   <모델 폴더>: tools/deploy/upload_models.py로 받은 Fish*.rbxm이 든 폴더, <표>: assets/models/map/FishingKit.json
-- 결과: ReplicatedStorage.FishingModels(낚싯대·찌, 서버가 복제해 쓴다), 낚시 자리마다 FishStool(접이식 의자)·FishPail(양동이).
-- 옛 파트 의자·양동이·꽂힌 낚싯대는 지우지 않고 감춘다(StoolSeat는 서버가 앉는 자리를 만드는 데 쓴다). 여러 번 돌려도 같다.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local STOOL_HEIGHT = 1.95 -- 모델의 앉는 면 윗면 높이
local OLD_PARTS = { "StoolSeat", "StoolLeg", "Bucket", "BucketWater", "BucketHandle", "Smelt", "Rod", "RodStand", "Reel", "Line" }

local basePath, outPath, modelDir, tablePath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelDir and tablePath) then
	print("사용법: lune run tools/deploy/place_fishing_kit.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더> <표.json>")
	process.exit(2)
end

local function fail(msg: string): any
	print("낚시 도구 넣기 실패: " .. msg)
	return process.exit(1)
end

local info = serde.decode("json", fs.readFile(tablePath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local zone = game:GetService("Workspace"):FindFirstChild("IceFishingZone") or fail("IceFishingZone이 없습니다")
local storage = game:GetService("ReplicatedStorage")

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
		m.Anchored = true
		m.CanCollide = false
		m.CanTouch = false
		m.CanQuery = false
		m.CastShadow = false
		for _, d in m:GetChildren() do
			d:Destroy()
		end
	end
	return meshes
end

local function replace(parent: any, class: string, name: string): any
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local new = Instance.new(class)
	new.Name = name
	new.Parent = parent
	return new
end

local folder = replace(storage, "Folder", "FishingModels")
for _, name in { "FishRod", "FishBobber" } do
	local model = replace(folder, "Model", name)
	for _, m in load(name) do
		m.Parent = model
	end
	print(string.format("[넣음] FishingModels.%s: 메시 %d개", name, #model:GetChildren()))
end

local count = 0
for i = 1, 8 do
	local spot = zone:FindFirstChild("FishingSpot" .. i)
	local hole = spot and spot:FindFirstChild("Hole")
	local seat = spot and spot:FindFirstChild("StoolSeat")
	local bucket = spot and spot:FindFirstChild("Bucket")
	if not (hole and seat and bucket) then
		continue
	end
	local top = seat.CFrame.Position.Y + math.min(seat.Size.X, seat.Size.Y, seat.Size.Z) / 2
	local floor = top - STOOL_HEIGHT
	local function put(name: string, source: string, at: any)
		local model = replace(spot, "Model", name)
		local pivot = CFrame.lookAt(Vector3.new(at.X, floor, at.Z), Vector3.new(hole.CFrame.Position.X, floor, hole.CFrame.Position.Z))
		for _, m in load(source) do
			m.CFrame = pivot * m.CFrame
			m.Locked = true
			m.Parent = model
		end
		model.WorldPivotData = pivot
	end
	put("FishStool", "FishStool", seat.CFrame.Position)
	put("FishPail", "FishPail", bucket.CFrame.Position)
	for _, d in spot:GetChildren() do
		if d:IsA("BasePart") and table.find(OLD_PARTS, d.Name) then
			d.Transparency = 1
			d.CastShadow = false
			if d.Name ~= "StoolSeat" then
				d.CanCollide = false
				d.CanQuery = false
			end
		end
	end
	count += 1
end
if count == 0 then
	fail("낚시 자리를 찾지 못했습니다")
end
print(string.format("[낚시 자리] %d곳에 의자·양동이", count))
fs.writeFile(outPath, roblox.serializePlace(game))
