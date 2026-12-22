--!strict
-- 상점 트리 효과 모델을 플레이스의 ReplicatedStorage.TreeEffectModels에 넣는다. 같은 이름이 있으면 바꾼다.
-- 사용법: lune run tools/deploy/insert_tree_effects.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더(<효과 id>.rbxm)>
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local basePath, outPath, dir = process.args[1], process.args[2], process.args[3]
assert(basePath and outPath and dir, "사용법: lune run tools/deploy/insert_tree_effects.luau <플레이스.rbxl> <결과.rbxl> <모델 폴더>")

local game = roblox.deserializePlace(fs.readFile(basePath))
local storage = game:GetService("ReplicatedStorage")
local folder = storage:FindFirstChild("TreeEffectModels")
if not folder then
	folder = (roblox.Instance :: any).new("Folder")
	folder.Name = "TreeEffectModels"
	folder.Parent = storage
end
for _, file in fs.readDir(dir) do
	local id = string.match(file, "^(.+)%.rbxm$")
	if id then
		local model = roblox.deserializeModel(fs.readFile(dir .. "/" .. file))[1]
		for _, d in model:GetDescendants() do
			assert(not d:IsA("LuaSourceContainer"), id .. ": 모델에 스크립트가 있습니다")
		end
		local old = folder:FindFirstChild(id)
		if old then
			old:Destroy()
		end
		model.Name = id
		model.Parent = folder
		print("[넣음] TreeEffectModels." .. id)
	end
end
fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
