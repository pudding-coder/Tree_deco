--!strict
-- 빙어 체험 존 입구에 Blender로 만든 나무 문(IceGate)을 세운다. 옛 간판(IceFishingZone.Gate)을 지우고 같은 이름으로 넣는다.
--
-- 사용법: lune run tools/deploy/place_ice_gate.luau <플레이스.rbxl> <결과.rbxl> <IceGate.rbxm> <색 표.json>
--   <색 표.json>: assets/models/map/IceGate_colors.json (tools/blender/make_ice_gate.py가 만든다)
-- 여러 번 돌려도 같다. 문과 겹치던 것도 정리한다:
--   문 옆벽과 겹치는 울타리 끝 기둥은 빼고, 입구 옆 작은 얼음 블록 둘은 빼고, 펭귄·눈사람은 옆으로 옮긴다
--   (place_ice_zone_props.luau의 PLACES와 같은 자리).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local SCALE = 0.97 -- 울타리 가로대 끝이 문 옆벽 속에 묻히는 크기 (통로 높이 약 10)
local DIST = 41.2 -- 작은 원 가운데에서 문 가운데까지 (울타리 끝 기둥 줄)

-- 충돌 상자 (Blender 치수, SCALE 곱하기 전). Roblox 좌표: x = -Blender x, y = Blender z, z = Blender y (정면 -Z)
local BOXES = {
	{ name = "WallL", center = Vector3.new(8.3, 5.2, 0), size = Vector3.new(1.5, 10.4, 6.7) },
	{ name = "WallR", center = Vector3.new(-8.3, 5.2, 0), size = Vector3.new(1.5, 10.4, 6.7) },
	{ name = "Panel", center = Vector3.new(6.3, 4.4, -2.7), size = Vector3.new(2.8, 8.8, 0.6) },
	{ name = "Barrel", center = Vector3.new(-11.6, 1.5, -3.5), size = Vector3.new(2.8, 3, 2.8) },
	{ name = "Top", center = Vector3.new(0, 13, 0), size = Vector3.new(18, 5, 7) },
}
-- 옮길 소품: 각도(0도 = 입구), 거리
local MOVE = {
	{ asset = 1248547871, a = 20.5, r = 48 }, -- 펭귄
	{ asset = 1428488219, a = -21, r = 48.7 }, -- 눈사람 (나무통 옆)
}

local basePath, outPath, modelPath, colorsPath = process.args[1], process.args[2], process.args[3], process.args[4]
if not (basePath and outPath and modelPath and colorsPath) then
	print("사용법: lune run tools/deploy/place_ice_gate.luau <플레이스.rbxl> <결과.rbxl> <IceGate.rbxm> <색 표.json>")
	process.exit(2)
end
local function fail(msg: string)
	print("입구 문 넣기 실패: " .. msg)
	process.exit(1)
end

local palette = serde.decode("json", fs.readFile(colorsPath))
local game = roblox.deserializePlace(fs.readFile(basePath))
local ws = game:GetService("Workspace")
local zone = ws:FindFirstChild("IceFishingZone")
local walls = ws:FindFirstChild("MapWalls")
local center = walls and walls:GetAttribute("IceFishingCenter")
local main = walls and walls:GetAttribute("MainCenter")
if not (zone and center and main) then
	fail("IceFishingZone 또는 MapWalls의 IceFishingCenter·MainCenter가 없습니다")
end
local toMain = Vector3.new(main.X - center.X, 0, main.Z - center.Z).Unit
local side = Vector3.new(-toMain.Z, 0, toMain.X)

local ground: number? = nil
local fence = zone:FindFirstChild("Fence")
for _, p in if fence then fence:GetChildren() else {} do
	if p.Name == "Post" then
		ground = p.CFrame.Position.Y - 2.1 -- ice_fishing_zone.lua가 세운 높이
		break
	end
end
if not ground then
	fail("울타리 기둥이 없어 바닥 높이를 알 수 없습니다")
end
local pos = Vector3.new(center.X, ground, center.Z) + toMain * DIST
local pivot = CFrame.lookAt(pos, pos + toMain)

-- 1. 옛 문 지우기
local old = zone:FindFirstChild("Gate")
if old then
	old:Destroy()
	print("[지움] IceFishingZone.Gate")
end

-- 2. 메시. Roblox가 FBX를 키워 들이므로 Blender 크기로 되돌린다
local meshes, ks = {}, {}
for _, root in roblox.deserializeModel(fs.readFile(modelPath)) do
	for _, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			local want = palette.meshes[d.Name]
			if not want then
				fail("색 표에 없는 메시: " .. d.Name)
			end
			table.insert(meshes, d)
			table.insert(ks, want / math.max(d.Size.X, d.Size.Y, d.Size.Z))
		end
	end
end
local wantCount = 0
for _ in palette.meshes do
	wantCount += 1
end
if #meshes ~= wantCount then
	fail(string.format("메시 수가 다릅니다 (%d / %d)", #meshes, wantCount))
end
table.sort(ks)
if ks[#ks] / ks[1] > 1.02 then
	fail(string.format("메시 배율이 서로 다릅니다 (%.5f ~ %.5f)", ks[1], ks[#ks]))
end
local k = ks[math.floor(#ks / 2) + 1] * SCALE

local gate = Instance.new("Model")
gate.Name = "Gate"
gate:SetAttribute("BlenderModel", true)
for _, m in meshes do
	local key = string.match(m.Name, "^IceGate_(%w+)$")
	local rgb = palette.colors[key]
	local from = m.CFrame
	m.Size = m.Size * k
	m.CFrame = pivot * (CFrame.new(from.Position * k) * from.Rotation)
	m.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	local mat = palette.materials[key]
	m.Material = if mat then (Enum.Material :: any)[mat] else Enum.Material.SmoothPlastic
	m.Anchored = true
	m.CanCollide = false
	m.CanTouch = false
	m.CanQuery = false
	m.CastShadow = mat ~= "Neon"
	m.Locked = true
	for _, d in m:GetChildren() do
		d:Destroy()
	end
	m.Parent = gate
end

local function hidden(name: string, cf: any, size: any, collide: boolean, parent: any): any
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
local collision = Instance.new("Folder")
collision.Name = "Collision"
collision.Parent = gate
for _, b in BOXES do
	hidden(b.name, pivot * CFrame.new(b.center * SCALE), b.size * SCALE, true, collision)
end

-- 3. 불빛 (밤에 Weather.luau가 IceFishingZone 불빛을 밝힌다)
local function light(x: number, y: number, z: number, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 204, 128)
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = hidden("LanternLight", pivot * CFrame.new(Vector3.new(x, y, z) * SCALE), Vector3.new(0.2, 0.2, 0.2), false, gate)
end
for _, sx in { -1, 1 } do
	for _, sz in { -1, 1 } do
		light(sx * 9.95, 9, sz * 4.2, 13, 1.1)
	end
end
light(0, 8.8, 0, 16, 1)
light(0, 12.5, -7, 13, 0.8) -- 앞 간판
gate.WorldPivot = pivot
gate.Parent = zone

-- 4. 문 옆벽 자리의 울타리 끝 기둥 빼기 (가로대는 벽 속으로 들어간다)
local removed = 0
for _, p in fence:GetChildren() do
	if p:IsA("BasePart") and p.Name ~= "Rail" then
		local q = pivot:Inverse() * p.CFrame.Position
		if math.abs(q.X) < 9 and math.abs(q.Z) < 3 then
			p:Destroy()
			removed += 1
		end
	end
end
print(string.format("[울타리] 입구 끝 기둥 파트 %d개를 뺐습니다", removed))

-- 5. 소품 정리
local decor = zone:FindFirstChild("Decor")
if decor then
	for _, m in decor:GetChildren() do
		if string.match(m.Name, "^IceBlocks_") then
			local part = m:FindFirstChildWhichIsA("BasePart", true)
			local q = part and pivot:Inverse() * part.CFrame.Position
			if q and math.abs(q.X) < 13 and math.abs(q.Z) < 6 then
				print("[뺌] " .. m.Name)
				m:Destroy()
			end
		end
	end
	for _, e in MOVE do
		local found = false
		for _, m in decor:GetChildren() do
			if string.match(m.Name, "^Store%d+_(%d+)$") == tostring(e.asset) then
				found = true
				local lo, hi, parts = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge), {}
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") then
						local p = d.CFrame.Position
						lo = Vector3.new(math.min(lo.X, p.X), 0, math.min(lo.Z, p.Z))
						hi = Vector3.new(math.max(hi.X, p.X), 0, math.max(hi.Z, p.Z))
						table.insert(parts, d)
					end
				end
				local a = math.rad(e.a)
				local want = center + (toMain * math.cos(a) + side * math.sin(a)) * e.r
				local mid = (lo + hi) / 2
				local delta = Vector3.new(want.X - mid.X, 0, want.Z - mid.Z)
				for _, d in parts do
					d.CFrame = d.CFrame + delta
				end
				print(string.format("[옮김] %s %.1f스터드", m.Name, delta.Magnitude))
			end
		end
		if not found then
			print(string.format("[주의] 옮길 소품 %d 을(를) 찾지 못했습니다", e.asset))
		end
	end
end

-- 6. 문과 겹치는 다른 것 알려 주기
local hits = {}
for _, d in ws:GetDescendants() do
	if d:IsA("BasePart") and d.Transparency < 1 and not d:IsDescendantOf(gate) and d.Size.Magnitude < 60 then
		local q = pivot:Inverse() * d.CFrame.Position
		if math.abs(q.X) < 13.5 and math.abs(q.Z) < 5.5 and q.Y > 0.6 and q.Y < 18 then
			hits[d:GetFullName()] = true
		end
	end
end
for name in hits do
	print("[겹침 확인] " .. name)
end
print(string.format("[입구 문] 메시 %d개, 배율 %.5f, 자리 (%.1f, %.1f, %.1f)", #meshes, k, pos.X, pos.Y, pos.Z))
fs.writeFile(outPath, roblox.serializePlace(game))
print("저장: " .. outPath)
