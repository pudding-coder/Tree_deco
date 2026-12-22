--!strict
-- 빙어 낚시 얼음 구멍 모양을 Blender 모델(tools/blender/make_ice_hole.py)로 바꾼다.
-- 사용법: lune run tools/deploy/place_ice_holes.luau <플레이스.rbxl> <결과.rbxl> <IceHole.rbxm> <색 표.json>
-- 결과는 Workspace.IceFishingZone.FishingSpot<번호>.HoleArt. 여러 번 돌려도 같다(있던 HoleArt를 지우고 다시 만든다).
-- 원래 파트는 지우지 않고 감춘다: Hole(낚시 코드가 자리·찌 높이에 쓴다), HoleRim, IceChunk.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local basePath, outPath, modelPath, colorsPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelPath and colorsPath) then
	print("사용법: lune run tools/deploy/place_ice_holes.luau <플레이스.rbxl> <결과.rbxl> <IceHole.rbxm> <색 표.json>")
	process.exit(2)
end

local function fail(msg: string)
	print("얼음 구멍 넣기 실패: " .. msg)
	process.exit(1)
end

local palette = serde.decode("json", fs.readFile(colorsPath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local zone = game:GetService("Workspace"):FindFirstChild("IceFishingZone")
local ice = zone and zone:FindFirstChild("Pond") and zone.Pond:FindFirstChild("Ice")
if not ice then
	fail("IceFishingZone.Pond.Ice 가 없습니다")
end
local iceTop = ice.CFrame.Position.Y + ice.Size.X / 2 -- 원기둥은 X가 높이

local meshes = {}
for _, root in roblox.deserializeModel(fs.readFile(modelPath)) do
	for _, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			table.insert(meshes, d)
		end
	end
end
if #meshes ~= #palette.parts then
	fail(string.format("메시 수가 다릅니다: 모델 %d, 색 표 %d", #meshes, #palette.parts))
end
-- Roblox가 FBX를 키워 들이므로 Blender 크기로 되돌린다
local lo, hi = math.huge, -math.huge
for _, m in meshes do
	local x, half = m.CFrame.Position.X, m.Size.X / 2
	lo, hi = math.min(lo, x - half), math.max(hi, x + half)
end
local k = palette.size[1] / (hi - lo)

local count = 0
for i = 1, 8 do
	local spot = zone:FindFirstChild("FishingSpot" .. i)
	local hole = spot and spot:FindFirstChild("Hole")
	if not hole then
		continue
	end
	local old = spot:FindFirstChild("HoleArt")
	if old then
		old:Destroy()
	end
	local center = CFrame.new(hole.CFrame.Position.X, iceTop, hole.CFrame.Position.Z)
	local place = center * CFrame.Angles(0, math.rad(i * 97), 0) -- 구멍마다 돌려서 똑같아 보이지 않게
	local art = Instance.new("Model")
	art.Name = "HoleArt"
	art:SetAttribute("Center", center)
	for _, m0 in meshes do
		local group, color = string.match(m0.Name, "^IceHole_(%w+)_(%w+)$")
		local rgb = color and palette.colors[color]
		if not rgb then
			fail("색 표에 없는 이름: " .. m0.Name)
		end
		local m = m0:Clone()
		for _, d in m:GetChildren() do
			d:Destroy()
		end
		m.Name = group .. "_" .. color -- 화면 코드(IceWater.luau)가 묶음 이름으로 움직인다
		local local_ = m0.CFrame
		m.Size = m0.Size * k
		m.CFrame = place * (CFrame.new(local_.Position * k) * local_.Rotation)
		m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		m.Material = (Enum.Material :: any)[palette.materials[color]]
		m.Transparency = palette.transparency[color] or 0
		m.Reflectance = if color == "Ice" or color == "IceDeep" then 0.12 else 0
		m.Anchored = true
		m.CanCollide = false
		m.CanTouch = false
		m.CanQuery = false
		m.CastShadow = false
		m.Locked = true
		m.Parent = art
	end
	art.Parent = spot
	hole.Transparency = 1
	for _, d in spot:GetChildren() do
		if d.Name == "HoleRim" or d.Name == "IceChunk" then
			d.Transparency = 1
		end
	end
	count += 1
end
if count == 0 then
	fail("낚시 자리를 찾지 못했습니다")
end
print(string.format("[얼음 구멍] %d곳, 메시 %d개씩", count, #meshes))
fs.writeFile(outPath, roblox.serializePlace(game))
