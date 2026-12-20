--!strict
-- 포장마차 요리 모델(.rbxm, tools/blender/make_smelt_dishes.py → upload_models.py)을
-- 플레이스의 ReplicatedStorage.FoodModels에 넣는다. 서버(FoodService)가 요리가 나올 때 여기서 복사해 판매대 위에 놓는다.
--
-- 사용법: lune run tools/deploy/insert_food_models.luau <플레이스.rbxl> <결과.rbxl> <크기 표.json> <텍스처 표.json> <id>=<모델.rbxm> ...
--   <크기 표.json>: assets/models/food/FoodDishes_sizes.json (Base의 원래 크기, Roblox 축)
--   <텍스처 표.json>: build/models/textures.json (tools/deploy/upload_textures.py가 만든다: {id: 이미지 ID})
--
-- 만드는 것: FoodModels.<id> (Model)
--   - Base: 그릇·곁들이 (안 없어짐), Bite1~3: 한 입마다 하나씩 없어지는 조각
--   - 모든 MeshPart에 같은 텍스처(TextureID). 고정, 닿지 않음
--   - 조각의 자리는 원점(그릇 바닥 가운데) 기준, 앞(-Z) = 손님 쪽. 서버가 조각마다 접시 자리 CFrame을 곱해 옮긴다
--     (lune으로는 Model.WorldPivot이 파일에 남지 않아서 기준점에 기대지 않는다)
-- 같은 이름 모델이 있으면 지우고 다시 넣는다.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local basePath, outPath, sizesPath, texPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and sizesPath and texPath) then
	print("사용법: lune run tools/deploy/insert_food_models.luau <플레이스.rbxl> <결과.rbxl> <크기 표.json> <텍스처 표.json> <id>=<모델.rbxm> ...")
	process.exit(2)
end

local sizes = serde.decode("json", fs.readFile(sizesPath))
local textures = serde.decode("json", fs.readFile(texPath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local storage = game:GetService("ReplicatedStorage")
local folder = storage:FindFirstChild("FoodModels")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "FoodModels"
	folder.Parent = storage
end

for i = 5, #process.args do
	local id, path = string.match(process.args[i], "^([^=]+)=(.+)$")
	assert(id and path, "인자는 <id>=<모델.rbxm> 형식이어야 합니다: " .. process.args[i])
	local size = sizes[id]
	local tex = textures[id]
	assert(size and size.Base, id .. ": 크기 표에 없습니다")
	assert(tex, id .. ": 텍스처 표에 없습니다 (upload_textures.py를 먼저 돌려 주세요)")

	local meshes = {}
	for _, root in roblox.deserializeModel(fs.readFile(path)) do
		if root:IsA("MeshPart") then
			table.insert(meshes, root)
		end
		for _, d in root:GetDescendants() do
			if d:IsA("MeshPart") then
				table.insert(meshes, d)
			end
		end
	end
	local base = nil
	for _, m in meshes do
		if m.Name == id .. "_Base" then
			base = m
		end
	end
	assert(base, id .. ": 모델 안에 " .. id .. "_Base가 없습니다")
	-- Roblox가 FBX를 들일 때 크기를 바꾼다: Base의 가로 길이로 원래 스터드 크기를 되찾는다
	local k = size.Base[1] / base.Size.X

	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = id
	model:SetAttribute("BlenderModel", true)
	local bites = 0
	for _, m in meshes do
		local part = string.match(m.Name, "^" .. id .. "_(%w+)$")
		assert(part, id .. ": 이름이 <id>_<Base|BiteN>이 아닙니다: " .. m.Name)
		local cf = m.CFrame
		m.Size = m.Size * k
		m.CFrame = CFrame.new(cf.Position * k) * cf.Rotation
		m.Name = part
		-- 새 파일 형식은 TextureContent에 저장한다 (TextureID에 넣으면 이미 있는 빈 TextureContent가 이겨서 사라진다)
		m.TextureContent = roblox.Content.fromUri("rbxassetid://" .. tostring(tex))
		m.Color = Color3.fromRGB(255, 255, 255)
		m.Material = Enum.Material.SmoothPlastic
		m.Anchored = true
		m.CanCollide = false
		m.CanTouch = false
		m.CanQuery = false
		m.CastShadow = true
		for _, d in m:GetChildren() do
			d:Destroy()
		end
		if string.match(part, "^Bite%d+$") then
			bites += 1
		end
		m.Parent = model
	end
	model.Parent = folder
	print(string.format("[넣음] FoodModels.%s: 조각 %d개, 배율 %.5f, 텍스처 %s", id, bites, k, tostring(tex)))
end

fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
