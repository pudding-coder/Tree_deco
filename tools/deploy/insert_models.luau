--!strict
-- Blender로 만들어 올린 장식 모델(.rbxm)을 플레이스의 ReplicatedStorage.DecorationModels에 넣는다.
-- 사용법: lune run tools/deploy/insert_models.luau <플레이스.rbxl> <결과.rbxl> <색 표.json> <id>=<모델.rbxm> ...
--
-- - 모델 안 MeshPart 이름은 Blender 물체 이름 그대로다: <id>_<색 이름> (tools/blender/make_keyring_set.py)
--   이름 끝의 색 이름으로 색 표(keyring_set_colors.json)에서 색을 칠한다. 색 이름이 Metal·Neon으로 끝나면 그 재질로 바꾼다.
-- - <id>_<묶음>_<색 이름>처럼 가운데 묶음 이름이 있으면 묶음마다 Model을 만들고 속성 BeadCycle = true를 붙인다.
--   띠는 이 묶음들을 이름 순서대로 번갈아 단다 (TreeService.luau의 renderGarland).
-- - 같은 이름 모델이 이미 있으면 지우고 새로 넣는다. 파트는 고정하고 닿음을 끈다.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Color3 = roblox.Color3
local Enum = roblox.Enum

local basePath, outPath, colorsPath = process.args[1], process.args[2], process.args[3]
if not (basePath and outPath and colorsPath) then
	print("사용법: lune run tools/deploy/insert_models.luau <플레이스.rbxl> <결과.rbxl> <색 표.json> <id>=<모델.rbxm> ...")
	process.exit(2)
end

local colors = serde.decode("json", fs.readFile(colorsPath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local folder = game:GetService("ReplicatedStorage"):FindFirstChild("DecorationModels")
if not folder then
	print("DecorationModels 폴더가 없습니다")
	process.exit(1)
end

local function colorOf(name: string): any
	local key = string.match(name, "_([%w]+)$")
	local c = key and colors[key]
	if not c then
		return nil, key
	end
	return Color3.fromRGB(c[1], c[2], c[3]), key
end

for i = 4, #process.args do
	local id, path = string.match(process.args[i], "^([^=]+)=(.+)$")
	assert(id and path, "인자는 <id>=<모델.rbxm> 형식이어야 합니다: " .. process.args[i])
	local roots = roblox.deserializeModel(fs.readFile(path))
	local meshes = {}
	for _, root in roots do
		if root:IsA("MeshPart") then
			table.insert(meshes, root)
		end
		for _, d in root:GetDescendants() do
			if d:IsA("MeshPart") then
				table.insert(meshes, d)
			end
		end
	end
	assert(#meshes > 0, id .. ": 모델 안에 MeshPart가 없습니다")

	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = id
	model:SetAttribute("BlenderModel", true)
	local groups = {}
	local painted = 0
	for _, part in meshes do
		local c, key = colorOf(part.Name)
		if c then
			part.Color = c
			painted += 1
		else
			print(string.format("  [%s] 색 표에 없는 이름: %s (%s)", id, part.Name, tostring(key)))
		end
		-- 색 이름이 Metal로 끝나면 금속, Neon으로 끝나면 네온 (예: GoldMetal, StarNeon. make_fishing_items.py)
		part.Material = if key and string.find(key, "Metal$")
			then Enum.Material.Metal
			elseif key and string.find(key, "Neon$") then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CastShadow = true
		for _, d in part:GetChildren() do
			d:Destroy() -- 텍스처·표면 모양 등은 쓰지 않는다 (색은 Color로)
		end
		-- 묶음: <id>_<묶음>_<색>
		local group = string.match(part.Name, "^" .. id .. "_([%w]+)_[%w]+$")
		if group then
			if not groups[group] then
				local g = Instance.new("Model")
				g.Name = group
				g.Parent = model
				groups[group] = g
			end
			part.Parent = groups[group]
		else
			part.Parent = model
		end
	end
	if next(groups) then
		model:SetAttribute("BeadCycle", true)
	end
	model.Parent = folder
	print(string.format("[넣음] %s: MeshPart %d개 (색 칠함 %d)%s", id, #meshes, painted, if next(groups) then " 묶음 있음" else ""))
end

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
