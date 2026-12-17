--!strict
-- 배포용 플레이스 합치기.
-- 사용법: lune run tools/deploy/merge.luau <현재 게임.rbxl> <rojo 빌드.rbxl> <결과.rbxl>
--
-- 현재 게임 플레이스(맵, DecorationModels, TreeEffectModels, StarterGui 등)는 그대로 두고
-- Rojo가 관리하는 네 곳만 저장소 코드로 바꾼다. 네 곳은 default.project.json과 같아야 한다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local MANAGED = {
	{ "ReplicatedStorage", "Shared" },
	{ "ReplicatedStorage", "Remotes" },
	{ "ServerScriptService", "Server" },
	{ "StarterPlayer", "StarterPlayerScripts", "Client" },
}

local basePath, codePath, outPath = process.args[1], process.args[2], process.args[3]
if not (basePath and codePath and outPath) then
	print("사용법: lune run tools/deploy/merge.luau <현재 게임.rbxl> <rojo 빌드.rbxl> <결과.rbxl>")
	process.exit(2)
end

local base = roblox.deserializePlace(fs.readFile(basePath))
local code = roblox.deserializePlace(fs.readFile(codePath))

local function findParent(game: any, path: { string }): any
	local node = game:GetService(path[1])
	for i = 2, #path - 1 do
		node = node:FindFirstChild(path[i])
		if node == nil then
			return nil
		end
	end
	return node
end

local function countScripts(inst: any): number
	local n = 0
	for _, d in inst:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			n += 1
		end
	end
	return n
end

local function fail(msg: string)
	print("합치기 실패: " .. msg)
	process.exit(1)
end

local before = #base:GetService("Workspace"):GetDescendants()

for _, path in MANAGED do
	local name = path[#path]
	local label = table.concat(path, ".")

	local src = findParent(code, path)
	local from = src and src:FindFirstChild(name)
	if from == nil then
		fail("Rojo 빌드에 " .. label .. "이(가) 없습니다")
	end

	local parent = findParent(base, path)
	if parent == nil then
		fail("현재 게임에 " .. label .. "의 부모가 없습니다")
	end

	local old = parent:FindFirstChild(name)
	local oldCount = old and countScripts(old) or 0
	if old then
		old:Destroy()
	end
	local copy = from:Clone()
	copy.Parent = parent
	print(string.format("%-45s 스크립트 %d개 -> %d개", label, oldCount, countScripts(copy)))
end

-- 맵이 그대로인지 확인
local after = #base:GetService("Workspace"):GetDescendants()
if after ~= before or after == 0 then
	fail(string.format("Workspace 개수가 달라졌습니다 (%d -> %d)", before, after))
end
print(string.format("Workspace 그대로: %d개", after))

fs.writeFile(outPath, roblox.serializePlace(base))
print("저장: " .. outPath)
