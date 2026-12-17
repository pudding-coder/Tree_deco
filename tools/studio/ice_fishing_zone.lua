-- 빙어 체험 존: 작은 원 안에 얼음 호수, 얼음 구멍, 낚시 의자·낚싯대·양동이, 울타리, 입구 간판, 오두막을 만든다.
-- docs/MAP.md "2-2. 빙어 체험 존" 참고. 먼저 tools/studio/walls_round.lua로 작은 원 벽을 세운 뒤 실행한다.
-- Play를 멈춘 상태에서 View -> Command Bar에 붙여 넣고 Enter. 다시 실행하면 IceFishingZone을 지우고 새로 만든다.
-- 파트로만 만든다(무료 모델 스크립트 걱정 없음). 결과는 Workspace.IceFishingZone 하나에 들어간다.

local POND_RADIUS = 34 -- 얼음 호수 반지름
local FENCE_RADIUS = 42 -- 울타리 반지름 (호수보다 크게)
local HOLE_COUNT = 4 -- 얼음 구멍(낚시 자리) 수
local HOLE_RING = 17 -- 호수 가운데에서 구멍까지 거리
local GATE_HALF_ANGLE = 11 -- 울타리 입구 반쪽 각도(도). 클수록 입구가 넓다
local SIGN_TEXT = "빙어 체험 존"
local PATH_FROM = 148 -- 길 시작: 작은 원 가운데에서 큰 원 쪽으로 이만큼 (큰 원 둘레길에 닿게)
local PATH_WIDTH = 8
local DEFAULT_GROUND = 3.3 -- 바닥을 못 찾을 때 쓰는 높이

-- 색
local WOOD = Color3.fromRGB(128, 84, 52)
local WOOD_DARK = Color3.fromRGB(88, 54, 34)
local SNOW = Color3.fromRGB(242, 247, 255)
local ICE = Color3.fromRGB(168, 214, 240)
local WATER = Color3.fromRGB(18, 42, 74)
local RED = Color3.fromRGB(172, 36, 40)
local WARM = Color3.fromRGB(255, 204, 128)
local PATH = Color3.fromRGB(150, 108, 80) -- MapPaths Cobblestone 색

-- 1. 작은 원 자리 찾기 (walls_round.lua가 MapWalls에 남긴 값)
local walls = workspace:FindFirstChild("MapWalls")
local zoneCenter = walls and walls:GetAttribute("IceFishingCenter")
local zoneRadius = walls and walls:GetAttribute("IceFishingRadius")
local mainCenter = walls and walls:GetAttribute("MainCenter")
if not (zoneCenter and zoneRadius and mainCenter) then
	error("MapWalls에 IceFishing 원 정보가 없습니다. tools/studio/walls_round.lua를 먼저 실행해 주세요.")
end

local old = workspace:FindFirstChild("IceFishingZone")
if old then
	old:Destroy()
end
local zone = Instance.new("Model")
zone.Name = "IceFishingZone"

-- 바닥 높이: Studio에서는 Baseplate·Terrain에 아래로 쏴서 찾는다
local rayParams = nil
if RaycastParams then
	rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	local list = { workspace.Terrain }
	if workspace:FindFirstChild("Baseplate") then
		table.insert(list, workspace.Baseplate)
	end
	rayParams.FilterDescendantsInstances = list
end
local function groundAt(x, z)
	if rayParams then
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -600, 0), rayParams)
		if hit then
			return hit.Position.Y
		end
	end
	return DEFAULT_GROUND
end

-- 작은 원 기준 좌표: u = 큰 원 쪽, v = 옆
local cx, cz = zoneCenter.X, zoneCenter.Z
local toMain = Vector3.new(mainCenter.X - cx, 0, mainCenter.Z - cz).Unit
local side = Vector3.new(-toMain.Z, 0, toMain.X)
local function at(u, v)
	return cx + toMain.X * u + side.X * v, cz + toMain.Z * u + side.Z * v
end
local function dirAt(deg) -- 0도 = 큰 원 쪽
	local a = math.rad(deg)
	return toMain * math.cos(a) + side * math.sin(a)
end

local function part(name, size, cf, color, material, parent, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent or zone
	return p
end
-- 바닥에 눕힌 원판(세로 축 원기둥). top = 윗면 높이
local function disc(name, x, z, radius, thick, top, color, material, parent)
	return part(
		name,
		Vector3.new(thick, radius * 2, radius * 2),
		CFrame.new(x, top - thick / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		parent,
		Enum.PartType.Cylinder
	)
end
-- a에서 b까지 잇는 막대
local function stick(name, a, b, thick, color, material, parent)
	local len = (b - a).Magnitude
	return part(name, Vector3.new(thick, thick, len), CFrame.lookAt((a + b) / 2, b), color, material, parent)
end
local function light(p, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = WARM
	l.Range = range
	l.Brightness = brightness
	l.Parent = p
end

-- 2. 얼음 호수: 바닥이 울퉁불퉁해도 눈이 얼음을 뚫고 나오지 않게 가장 높은 곳에 맞춘다
local iceTop = groundAt(cx, cz)
for k = 0, 11 do
	local d = dirAt(k * 30)
	iceTop = math.max(iceTop, groundAt(cx + d.X * POND_RADIUS * 0.9, cz + d.Z * POND_RADIUS * 0.9))
end
iceTop += 0.3
local pond = Instance.new("Model")
pond.Name = "Pond"
pond.Parent = zone
disc("SnowRim", cx, cz, POND_RADIUS + 3.5, 8, iceTop - 0.05, SNOW, Enum.Material.Snow, pond)
local ice = disc("Ice", cx, cz, POND_RADIUS, 8, iceTop, ICE, Enum.Material.Ice, pond)
ice.Reflectance = 0.1

-- 3. 얼음 구멍마다 의자·낚싯대·양동이
for i = 1, HOLE_COUNT do
	local d = dirAt(45 + (i - 1) * 360 / HOLE_COUNT)
	local hx, hz = cx + d.X * HOLE_RING, cz + d.Z * HOLE_RING
	local spot = Instance.new("Model")
	spot.Name = "FishingSpot" .. i
	spot.Parent = zone
	local s = Vector3.new(-d.Z, 0, d.X) -- 구멍 기준 옆
	local hole = Vector3.new(hx, iceTop, hz)

	disc("HoleRim", hx, hz, 3.3, 0.3, iceTop + 0.08, SNOW, Enum.Material.Snow, spot)
	local water = disc("Hole", hx, hz, 2.5, 0.3, iceTop + 0.12, WATER, Enum.Material.SmoothPlastic, spot)
	water.Reflectance = 0.25
	for k = 1, 3 do -- 깨진 얼음 조각
		local a = math.rad(k * 120 + i * 17)
		local p = hole + Vector3.new(math.cos(a) * 3.6, 0.25, math.sin(a) * 3.6)
		local chunk = part("IceChunk", Vector3.new(1.1, 0.5, 0.8), CFrame.new(p) * CFrame.Angles(0.2, a, 0.15), ICE, Enum.Material.Ice, spot)
		chunk.CanCollide = false
	end

	-- 의자 (구멍 바깥쪽)
	local seat = hole + d * 4.4
	disc("StoolSeat", seat.X, seat.Z, 1.3, 0.5, iceTop + 2.1, WOOD, Enum.Material.Wood, spot)
	for k = 1, 3 do
		local a = math.rad(k * 120)
		local foot = seat + Vector3.new(math.cos(a) * 0.8, 0, math.sin(a) * 0.8)
		stick("StoolLeg", foot, Vector3.new(seat.X, iceTop + 1.9, seat.Z) + Vector3.new(math.cos(a) * 0.5, 0, math.sin(a) * 0.5), 0.3, WOOD_DARK, Enum.Material.Wood, spot)
	end

	-- 낚싯대: 의자 옆 받침대에 꽂혀 구멍 위로 뻗는다
	local base = hole + d * 3.2 + s * 1.3 + Vector3.new(0, 2.4, 0)
	local tip = hole + Vector3.new(0, 5.2, 0) - d * 0.4
	stick("RodStand", base - Vector3.new(0, 2.4, 0), base, 0.35, WOOD_DARK, Enum.Material.Wood, spot)
	stick("Rod", base - (tip - base).Unit * 1.2, tip, 0.22, Color3.fromRGB(60, 40, 30), Enum.Material.SmoothPlastic, spot)
	local reel = part("Reel", Vector3.new(0.4, 0.6, 0.6), CFrame.lookAt(base, tip) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(200, 60, 50), Enum.Material.Metal, spot, Enum.PartType.Cylinder)
	reel.CanCollide = false
	local line = stick("Line", tip, Vector3.new(tip.X, iceTop + 0.1, tip.Z), 0.1, Color3.fromRGB(235, 235, 235), Enum.Material.SmoothPlastic, spot)
	line.CanCollide = false
	line.CastShadow = false

	-- 양동이 + 빙어
	local b = hole + d * 3.6 - s * 2.8
	local bucket = disc("Bucket", b.X, b.Z, 0.95, 1.8, iceTop + 1.8, Color3.fromRGB(128, 138, 150), Enum.Material.Metal, spot)
	bucket.CanCollide = false
	local bw = disc("BucketWater", b.X, b.Z, 0.8, 0.1, iceTop + 1.72, Color3.fromRGB(46, 96, 146), Enum.Material.SmoothPlastic, spot)
	bw.CanCollide = false
	stick("BucketHandle", b + Vector3.new(-0.9, 2.5, 0), b + Vector3.new(0.9, 2.5, 0), 0.1, Color3.fromRGB(90, 90, 96), Enum.Material.Metal, spot).CanCollide = false
	for k = 1, 2 do
		local f = part("Smelt", Vector3.new(0.25, 0.3, 1.0), CFrame.new(b + Vector3.new(k * 0.4 - 0.6, 2.0, 0)) * CFrame.Angles(math.rad(55), k * 1.2, 0), Color3.fromRGB(205, 215, 225), Enum.Material.Metal, spot)
		f.CanCollide = false
	end
end

-- 4. 울타리 (입구는 큰 원 쪽)
local fence = Instance.new("Model")
fence.Name = "Fence"
fence.Parent = zone
local posts = {}
local STEP = 8
for deg = GATE_HALF_ANGLE, 360 - GATE_HALF_ANGLE, STEP do
	local d = dirAt(deg)
	local x, z = cx + d.X * FENCE_RADIUS, cz + d.Z * FENCE_RADIUS
	local g = groundAt(x, z)
	part("Post", Vector3.new(0.9, 4.6, 0.9), CFrame.new(x, g + 2.1, z), WOOD, Enum.Material.Wood, fence)
	part("PostSnow", Vector3.new(1.1, 0.35, 1.1), CFrame.new(x, g + 4.55, z), SNOW, Enum.Material.Snow, fence)
	table.insert(posts, Vector3.new(x, g, z))
	if #posts % 5 == 3 then
		local lamp = part("Lantern", Vector3.new(0.7, 0.9, 0.7), CFrame.new(x, g + 5.3, z), WARM, Enum.Material.Neon, fence)
		lamp.CanCollide = false
		part("LanternCap", Vector3.new(0.9, 0.2, 0.9), CFrame.new(x, g + 5.85, z), Color3.fromRGB(40, 40, 46), Enum.Material.Metal, fence).CanCollide = false
		light(lamp, 12, 1.2)
	end
end
for k = 1, #posts - 1 do
	local a, b = posts[k], posts[k + 1]
	for _, h in { 1.5, 3.1 } do
		stick("Rail", a + Vector3.new(0, h, 0), b + Vector3.new(0, h, 0), 0.45, WOOD, Enum.Material.Wood, fence)
	end
end

-- 5. 입구 간판
local gate = Instance.new("Model")
gate.Name = "Gate"
gate.Parent = zone
local gl, gr = dirAt(-GATE_HALF_ANGLE), dirAt(GATE_HALF_ANGLE)
local pl = Vector3.new(cx + gl.X * FENCE_RADIUS, 0, cz + gl.Z * FENCE_RADIUS)
local pr = Vector3.new(cx + gr.X * FENCE_RADIUS, 0, cz + gr.Z * FENCE_RADIUS)
pl = Vector3.new(pl.X, groundAt(pl.X, pl.Z), pl.Z)
pr = Vector3.new(pr.X, groundAt(pr.X, pr.Z), pr.Z)
local SIGN_H = 10
for _, p in { pl, pr } do
	part("GatePost", Vector3.new(1.3, SIGN_H + 1, 1.3), CFrame.new(p + Vector3.new(0, (SIGN_H + 1) / 2 - 0.5, 0)), WOOD_DARK, Enum.Material.Wood, gate)
	part("GatePostSnow", Vector3.new(1.6, 0.4, 1.6), CFrame.new(p + Vector3.new(0, SIGN_H + 0.7, 0)), SNOW, Enum.Material.Snow, gate)
end
local mid = (pl + pr) / 2 + Vector3.new(0, SIGN_H - 1.6, 0)
local width = (pr - pl).Magnitude + 1.5
local boardCf = CFrame.lookAt(mid, mid + toMain) -- 앞면이 큰 원 쪽(들어오는 사람)을 본다
local board = part("SignBoard", Vector3.new(width, 3, 0.6), boardCf, RED, Enum.Material.SmoothPlastic, gate)
part("SignTrim", Vector3.new(width + 0.4, 0.3, 0.8), boardCf * CFrame.new(0, 1.6, 0), Color3.fromRGB(255, 205, 90), Enum.Material.Neon, gate)
part("SignSnow", Vector3.new(width + 0.6, 0.45, 1.0), boardCf * CFrame.new(0, 1.95, 0), SNOW, Enum.Material.Snow, gate)
for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = SIGN_TEXT
	label.TextScaled = true
	label.FontFace = Font.fromEnum(Enum.Font.GothamBold)
	label.TextColor3 = Color3.fromRGB(255, 248, 235)
	label.Parent = gui
end

-- 6. 오두막 (호수 건너편, 호수를 본다)
local hut = Instance.new("Model")
hut.Name = "Hut"
hut.Parent = zone
local hd = (-toMain * math.cos(math.rad(50)) + side * math.sin(math.rad(50))).Unit
local hutDist = math.min(57, zoneRadius - 12)
local hx, hz = cx + hd.X * hutDist, cz + hd.Z * hutDist
local hg = groundAt(hx, hz)
local W, D, H = 14, 11, 8
local hutCf = CFrame.lookAt(Vector3.new(hx, hg, hz), Vector3.new(cx, hg, cz)) -- 앞(-Z)이 호수
local function hp(name, size, offset, color, material, shape)
	return part(name, size, hutCf * offset, color, material, hut, shape)
end
hp("Foundation", Vector3.new(W + 0.8, 1.2, D + 0.8), CFrame.new(0, 0.2, 0), Color3.fromRGB(120, 112, 118), Enum.Material.Slate)
hp("Walls", Vector3.new(W, H, D), CFrame.new(0, 0.8 + H / 2, 0), Color3.fromRGB(150, 96, 60), Enum.Material.WoodPlanks)
for _, sx in { -1, 1 } do
	for _, sz in { -1, 1 } do
		hp("Beam", Vector3.new(0.8, H, 0.8), CFrame.new(sx * (W / 2), 0.8 + H / 2, sz * (D / 2)), WOOD_DARK, Enum.Material.Wood)
	end
end
local wallTop = 0.8 + H
local RH = 5 -- 지붕 높이
local half = D / 2 + 1.2 -- 처마 포함 반쪽 깊이
local function wedge(name, size, cf, color, material)
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material
	w.Parent = hut
	return w
end
for _, back in { false, true } do
	local rot = back and CFrame.Angles(0, math.pi, 0) or CFrame.new()
	-- WedgePart는 +Z 쪽이 높고 -Z 쪽으로 내려간다: 높은 쪽을 용마루(가운데)에 둔다
	wedge("Roof", Vector3.new(W + 2, RH, half), hutCf * CFrame.new(0, wallTop + RH / 2, 0) * rot * CFrame.new(0, 0, -half / 2), RED, Enum.Material.SmoothPlastic)
	local k = 0.55 -- 용마루 쪽 눈: 같은 경사의 작은 쐐기
	wedge("RoofSnow", Vector3.new(W + 2.3, RH * k, half * k), hutCf * CFrame.new(0, wallTop + RH - RH * k / 2 + 0.35, 0) * rot * CFrame.new(0, 0, -half * k / 2), SNOW, Enum.Material.Snow)
end
hp("Chimney", Vector3.new(1.8, 5, 1.8), CFrame.new(W / 2 - 3, wallTop + RH - 0.5, 2.2), Color3.fromRGB(140, 70, 60), Enum.Material.Brick)
hp("ChimneySnow", Vector3.new(2.1, 0.4, 2.1), CFrame.new(W / 2 - 3, wallTop + RH + 2.2, 2.2), SNOW, Enum.Material.Snow)
hp("Door", Vector3.new(3.2, 5.6, 0.3), CFrame.new(0, 0.8 + 2.8, -D / 2 - 0.1), WOOD_DARK, Enum.Material.Wood)
local doorLamp = hp("DoorLamp", Vector3.new(0.8, 0.9, 0.8), CFrame.new(0, 0.8 + 6.6, -D / 2 - 0.6), WARM, Enum.Material.Neon)
light(doorLamp, 14, 1.5)
for _, wx in { -4.3, 4.3 } do
	hp("WindowFrame", Vector3.new(2.9, 2.7, 0.3), CFrame.new(wx, 0.8 + 4.6, -D / 2 - 0.1), WOOD_DARK, Enum.Material.Wood)
	hp("Window", Vector3.new(2.3, 2.1, 0.3), CFrame.new(wx, 0.8 + 4.6, -D / 2 - 0.2), WARM, Enum.Material.Neon)
end

-- 7. 큰 원 둘레길에서 입구까지 길 + 입구 양옆 가로등(MapLamps의 가로등을 복사)
local path = Instance.new("Model")
path.Name = "Path"
path.Parent = zone
local SEG = 12
local u = FENCE_RADIUS - 2
while u < PATH_FROM do
	local len = math.min(SEG, PATH_FROM - u)
	local x, z = at(u + len / 2, 0)
	local g = math.max(groundAt(x, z), groundAt(at(u, 0)), groundAt(at(u + len, 0)))
	local tile = part("PathTile", Vector3.new(PATH_WIDTH, 1, len + 0.2), CFrame.lookAt(Vector3.new(x, g - 0.3, z), Vector3.new(x + toMain.X, g - 0.3, z + toMain.Z)), PATH, Enum.Material.Cobblestone, path)
	tile.CanCollide = true
	u += len
end

local lampSource = workspace:FindFirstChild("MapLamps") and workspace.MapLamps:FindFirstChild("LampPost1")
if lampSource then
	local sum, n, minY = Vector3.new(0, 0, 0), 0, math.huge
	for _, d in lampSource:GetDescendants() do
		if d:IsA("BasePart") then
			sum += d.CFrame.Position
			n += 1
			minY = math.min(minY, d.CFrame.Position.Y - d.Size.Y / 2)
		end
	end
	local base = Vector3.new(sum.X / n, minY, sum.Z / n)
	for k, v in { -PATH_WIDTH / 2 - 3, PATH_WIDTH / 2 + 3 } do
		local x, z = at(FENCE_RADIUS + 10, v)
		local lamp = lampSource:Clone()
		lamp.Name = "GateLamp" .. k
		local delta = Vector3.new(x, groundAt(x, z), z) - base
		for _, d in lamp:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame = d.CFrame + delta
			end
		end
		lamp.Parent = zone
	end
end

-- 8. 작은 원 안에 있던 나무·바위는 원 밖으로 옮긴다
local SKIP = {
	MapWalls = true, IceFishingZone = true, PlotSpots = true, PlotSpotPads = true, MapPaths = true,
	MapDecor = true, MapLamps = true, Baseplate = true, Terrain = true, Camera = true,
	SpawnLocation = true, naturedeco = true, TreeTemplate = true, MapGround = true,
}
local candidates = {}
for _, c in workspace:GetChildren() do
	if not SKIP[c.Name] then
		table.insert(candidates, c)
	end
end
if workspace:FindFirstChild("naturedeco") then
	for _, c in workspace.naturedeco:GetChildren() do
		table.insert(candidates, c)
	end
end
for _, c in candidates do
	local list = c:GetDescendants()
	table.insert(list, c)
	local sum, n, reach = Vector3.new(0, 0, 0), 0, 0
	for _, d in list do
		if d:IsA("BasePart") then
			sum += d.CFrame.Position
			n += 1
		end
	end
	if n > 0 then
		local center = sum / n
		for _, d in list do
			if d:IsA("BasePart") then
				local off = d.CFrame.Position - center
				reach = math.max(reach, Vector3.new(off.X, 0, off.Z).Magnitude + math.max(d.Size.X, d.Size.Z) / 2)
			end
		end
		local flat = Vector3.new(center.X - cx, 0, center.Z - cz)
		if flat.Magnitude < zoneRadius + 2 then
			-- 원래 방향에서 가까운 쪽부터 돌려 보며, 큰 원과 작은 원 둘 다 바깥인 자리를 고른다
			local base = flat.Magnitude > 1 and math.atan2(flat.Z, flat.X) or math.atan2(-toMain.Z, -toMain.X)
			local dist = zoneRadius + 6 + reach
			local mainR = walls:GetAttribute("MainRadius")
			local target = nil
			for step = 0, 36 do
				for _, sign in { 1, -1 } do
					if not target then
						local a = base + sign * math.rad(step * 5)
						local tx, tz = cx + math.cos(a) * dist, cz + math.sin(a) * dist
						if Vector3.new(tx - mainCenter.X, 0, tz - mainCenter.Z).Magnitude > mainR + 6 + reach then
							target = Vector3.new(tx, center.Y, tz)
						end
					end
				end
			end
			target = target or Vector3.new(cx, center.Y, cz) - toMain * dist
			local delta = target - center
			for _, d in list do
				if d:IsA("BasePart") then
					d.CFrame = d.CFrame + delta
				end
			end
			print(string.format("작은 원 안에 있던 %s을(를) 원 밖으로 %d스터드 옮겼습니다", c:GetFullName(), delta.Magnitude))
		end
	end
end

zone.Parent = workspace
local parts = 0
for _, d in zone:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
print(string.format("빙어 체험 존을 만들었습니다: 파트 %d개, 얼음 높이 %.1f (IceFishingZone)", parts, iceTop))
