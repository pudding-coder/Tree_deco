-- 투명벽: 큰 원(광장) + 옆에 붙은 작은 원(빙어 체험 존). docs/MAP.md "2. 투명벽" 참고.
-- Play를 멈춘 상태에서 View -> Command Bar에 붙여 넣고 Enter. 다시 실행하면 MapWalls를 지우고 새로 세운다.
local MARGIN = 45 -- 가장 바깥 트리 자리에서 벽까지 거리(스터드). 트리 폭 13 + 사람이 서는 앞 14 + 여유
local RADIUS = nil -- 큰 원 반지름을 직접 정하려면 숫자로 (예: 220). nil이면 트리 자리 + MARGIN
local CENTER = nil -- 큰 원 가운데를 직접 정하려면 Vector3.new(x, 0, z). nil이면 트리 자리들의 가운데
local SEGMENT_LENGTH = 18 -- 벽 조각 하나 길이(짧을수록 매끈한 원)
local HEIGHT = 80 -- 벽 높이 (뛰어넘기 방지)
local THICK = 4 -- 벽 두께

-- 큰 원에 붙는 작은 원들. 없애려면 EXTRA = {} 로.
-- angle: 큰 원 가운데에서 본 방향(도). 0 = +X(스폰에서 앞을 보면 오른쪽), 90 = +Z
-- radius: 작은 원 반지름, neck: 두 원이 이어지는 입구 폭
local EXTRA = {
	{ name = "IceFishing", angle = 0, radius = 75, neck = 70 },
}

local points, groundY = {}, 0
local spots = workspace:FindFirstChild("PlotSpots")
if spots then
	for _, p in spots:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(points, p.CFrame.Position)
		end
	end
end
local center = CENTER
if #points > 0 then
	local sum = Vector3.new(0, 0, 0)
	groundY = math.huge
	for _, pos in points do
		sum += pos
	end
	for _, p in spots:GetChildren() do
		if p:IsA("BasePart") then
			groundY = math.min(groundY, p.CFrame.Position.Y - p.Size.Y / 2)
		end
	end
	center = center or sum / #points
end
center = center or Vector3.new(0, 0, 0)
local radius = RADIUS
if not radius then
	local far = 170 -- 트리 자리 표시가 없으면 코드가 자동 배치하는 바깥 반지름
	if #points > 0 then
		far = 0
		for _, pos in points do
			far = math.max(far, (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude)
		end
	end
	radius = far + MARGIN
end

-- 원 목록: 첫 번째가 큰 원
local circles = { { name = "Main", x = center.X, z = center.Z, r = radius } }
for _, e in EXTRA do
	local half = math.min(e.neck / 2, e.radius - 1, radius - 1)
	-- 두 원의 교점이 입구 폭(neck)만큼 벌어지는 거리. 먼 쪽 해를 쓴다(작은 원이 바깥으로 나오게)
	local cx = math.sqrt(radius ^ 2 - half ^ 2)
	local cy = math.sqrt(e.radius ^ 2 - half ^ 2)
	local dist = cx + cy
	local a = math.rad(e.angle)
	table.insert(circles, {
		name = e.name,
		x = center.X + math.cos(a) * dist,
		z = center.Z + math.sin(a) * dist,
		r = e.radius,
	})
end

local old = workspace:FindFirstChild("MapWalls")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "MapWalls"
folder.Parent = workspace

local y = groundY - 5 + HEIGHT / 2 -- 땅속 5스터드부터 세워 바닥 틈을 막는다
local count = 0

local function insideOther(i, px, pz)
	for j, c in circles do
		if j ~= i and (px - c.x) ^ 2 + (pz - c.z) ^ 2 < c.r ^ 2 then
			return true
		end
	end
	return false
end

for i, c in circles do
	-- 다른 원 안에 들어가는 호는 빼고, 남은 호마다 벽 조각을 고르게 세운다
	local STEPS = 720
	local outside = {}
	for s = 0, STEPS - 1 do
		local t = s / STEPS * math.pi * 2
		outside[s] = not insideOther(i, c.x + math.cos(t) * c.r, c.z + math.sin(t) * c.r)
	end
	local runs = {}
	local all = true
	for s = 0, STEPS - 1 do
		if not outside[s] then
			all = false
		end
	end
	if all then
		runs = { { 0, math.pi * 2 } }
	else
		local start = nil
		for k = 0, STEPS * 2 - 1 do -- 한 바퀴 더 돌아 0도를 걸친 호도 잡는다
			local s = k % STEPS
			if outside[s] and not outside[(s - 1) % STEPS] then
				start = k
			elseif not outside[s] and outside[(s - 1) % STEPS] and start then
				if start < STEPS then
					table.insert(runs, { start / STEPS * math.pi * 2, k / STEPS * math.pi * 2 })
				end
				start = nil
			end
		end
	end
	local r = c.r + THICK / 2 -- 벽 안쪽 면이 원 위에 오게
	for _, run in runs do
		local from, to = run[1], run[2]
		if to - from < math.pi * 2 - 1e-6 then
			-- 이웃 원 벽과 겹치도록 양 끝을 조금 늘린다
			local pad = (THICK * 1.5) / r
			from -= pad
			to += pad
		end
		local n = math.max(1, math.ceil((to - from) * r / SEGMENT_LENGTH))
		local step = (to - from) / n
		local length = 2 * r * math.tan(step / 2) + 0.5 -- 이웃 조각과 살짝 겹치게
		for k = 1, n do
			local angle = from + (k - 0.5) * step
			local pos = Vector3.new(c.x + math.cos(angle) * r, y, c.z + math.sin(angle) * r)
			local p = Instance.new("Part")
			count += 1
			p.Name = "Wall" .. count
			p.Anchored = true
			p.CanCollide = true
			p.CanQuery = false
			p.CastShadow = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = Color3.fromRGB(255, 80, 80)
			p.Transparency = 0.7 -- 편집 중에만 보인다. 게임이 시작되면 1이 된다
			p.Size = Vector3.new(length, HEIGHT, THICK)
			p.CFrame = CFrame.lookAt(pos, Vector3.new(c.x, y, c.z)) -- 넓은 면이 원 가운데를 본다
			p.Parent = folder
		end
	end
	if i > 1 then
		-- 다른 스크립트(빙어 체험 존 등)가 작은 원 자리를 찾을 때 쓴다
		folder:SetAttribute(c.name .. "Center", Vector3.new(c.x, groundY, c.z))
		folder:SetAttribute(c.name .. "Radius", c.r)
	end
end
folder:SetAttribute("MainCenter", Vector3.new(center.X, groundY, center.Z))
folder:SetAttribute("MainRadius", radius)

local summary = {}
for _, c in circles do
	table.insert(summary, string.format("%s 가운데 (%d, %d) 반지름 %d", c.name, c.x, c.z, c.r))
end
print(string.format("투명벽을 세웠습니다: 조각 %d개, 높이 %d (MapWalls). %s", count, HEIGHT, table.concat(summary, " / ")))
