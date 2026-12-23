# 맵 꾸미기 (크리스마스 마켓)

맵은 Studio에서 직접 만든다. 코드(Rojo)는 `Workspace`를 건드리지 않으므로, 맵은 **플레이스 파일에 저장**된다(`Cmd + S` / Publish).

---

## 1. 트리 자리 정하기 (PlotSpots)

트리가 설 자리를 맵에 직접 표시한다. 표시가 없으면 코드가 광장 둘레에 원 모양으로 자동 배치한다.

### 만드는 법

1. Explorer에서 `Workspace`에 **Folder**를 만들고 이름을 정확히 `PlotSpots`로 바꾼다.
2. 그 안에 **Part**를 넣는다. 파트 하나 = 트리 하나.
   - 이름: `1`, `2`, `3` ... (숫자 순서대로 먼저 채워진다. **사람이 많이 지나가는 좋은 자리를 작은 번호로**)
   - 크기: **30 × 0.4 × 30** (트리 + 바닥 아이템이 들어가는 내 자리 넓이). 파트 **바닥 가운데**에 트리가 선다 → 파트를 땅 위에 올려 둔다. 이미 만든 자리는 아래 "자리 크기 한 번에 맞추기"로 바꾼다.
   - `Anchored` 켜기
3. 파트의 **앞면(Front)** 이 트리 정면이다. 사람은 앞면 쪽 14스터드에 나타나 트리를 바라본다. 파트에는 앞면을 보여주는 속성이 없으므로 글자를 붙여 표시한다 (**1번에만 하고 복제**):
   1. 파트 `1`의 `+` → **SurfaceGui** (`Face`가 기본으로 Front)
   2. SurfaceGui의 `+` → **TextLabel** → `Size` `{1,0},{1,0}`, `Text` `앞`, `TextScaled` 체크
   3. "앞" 글자가 통로를 향하게 회전 (`Cmd + 4`)
   4. 파트를 `Cmd + D`로 복제하면 글자도 같이 복사된다. 파트 크기를 6 × 4 × 6 정도로 키우면 잘 보인다.
   - 게임이 시작되면 표시 파트와 글자는 자동으로 사라진다.
4. **서버 인원(`SERVER_MAX_PLAYERS`, 지금 16)만큼** 만든다. 모자라면 Output에 경고가 나오고 늦게 온 사람은 트리를 못 받는다.

게임이 시작되면 표시 파트는 자동으로 투명해지고(안의 글자도 지워짐) 부딪히지 않는다. 트리 자리 매트는 아래 **"트리 자리 매트 만들기: 고정"**으로 플레이스에 만들어 두면 그대로 쓰인다. 만들어 두지 않으면 게임이 시작될 때 판을 **그 자리의 바닥 표면에 맞추고** 매트를 만든다(판 안 25곳을 재서 가장 높은 곳에 흙바닥을 맞추고, 가장 낮은 곳까지 흙을 두껍게 채운다)(바닥으로 보는 것: 지형, 그리고 Workspace의 `MapGround`·`MapPaths`·`MapFloor`·`Baseplate` 안의 파트. 무료 바닥 에셋을 쓰면 이 이름 중 하나의 폴더·모델에 넣는다)(눈에 묻혀 있어도 트리는 눈 위에 선다). 대신 판 크기에 맞춘 **둥근 흙바닥 + 돌 테두리**가 깔린다(`TreeService.luau`의 `SPOT_DIRT_COLOR`·`SPOT_STONE_COLOR`·`SPOT_RIM_WIDTH`·`SPOT_RIM_HEIGHT`). 편집할 때는 판 전체가 보이니 그대로 두면 된다.

### 원 따라 둥글게 놓기 (Command Bar)

트리 자리 판을 **원 둘레에 같은 간격으로** 세운다. 판 앞(노란 띠)은 모두 **원 가운데(광장)**를 본다. 그래서 사람은 광장 쪽에 나타나 자기 트리를 바라본다. **Play를 멈춘 상태**에서 실행하고, 끝나면 투명벽 스크립트를 다시 실행해 벽을 맞춘다.

- `COUNT`: 자리 수(서버 인원 `SERVER_MAX_PLAYERS`와 같게). 이미 있는 `PlotSpots` 파트는 번호 순서대로 다시 쓰고, 모자라면 만들고, 남으면 지운다.
- `GAP`: 이웃 판 사이 빈 통로 폭. 반지름은 판이 겹치지 않게 자동으로 정한다(직접 정하려면 `RADIUS`).
- `CENTER`: 광장 가운데. `nil`이면 지금 자리들의 가운데(없으면 원점).
- `START_ANGLE`: 1번 자리 방향(도). 0이면 가운데에서 -Z 쪽. 입구·스폰 앞에 1번이 오게 돌린다.

```lua
local COUNT = 16 -- 자리 수 (SERVER_MAX_PLAYERS)
local PAD = 30 -- 판 가로·세로
local PAD_H = 0.4 -- 판 두께
local GAP = 8 -- 이웃 판 사이 통로 폭
local RADIUS = nil -- 원 반지름을 직접 정하려면 숫자로. nil이면 판이 안 겹치게 자동
local CENTER = nil -- 광장 가운데 Vector3.new(x, 0, z). nil이면 지금 자리들의 가운데
local START_ANGLE = 0 -- 1번 자리 방향(도)

local folder = workspace:FindFirstChild("PlotSpots")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "PlotSpots"
	folder.Parent = workspace
end
local parts = {}
for _, p in folder:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(parts, p)
	end
end
table.sort(parts, function(a, b)
	return (tonumber(a.Name) or math.huge) < (tonumber(b.Name) or math.huge)
end)

-- 가운데와 바닥 높이: 지금 자리들 기준
local center, groundY = CENTER, 0
if #parts > 0 then
	local sum, low = Vector3.zero, math.huge
	for _, p in parts do
		sum += p.Position
		low = math.min(low, p.Position.Y - p.Size.Y / 2)
	end
	center = center or sum / #parts
	groundY = low
end
center = center or Vector3.zero

-- 반지름: 이웃 판 중심 사이가 (판 대각선 + 통로)가 되게
local step = math.pi * 2 / COUNT
local need = PAD * math.sqrt(2) + GAP
local radius = RADIUS or need / (2 * math.sin(step / 2))

for i = 1, COUNT do
	local p = parts[i]
	if not p then
		p = Instance.new("Part")
		p.Parent = folder
	end
	p.Name = tostring(i)
	p.Anchored = true
	p.CanCollide = false
	p.Color = Color3.fromRGB(120, 200, 255)
	p.Transparency = 0.3
	p.Size = Vector3.new(PAD, PAD_H, PAD)
	local angle = math.rad(START_ANGLE) + (i - 1) * step
	local pos = Vector3.new(center.X + math.sin(angle) * radius, groundY + PAD_H / 2, center.Z - math.cos(angle) * radius)
	-- 앞(-Z)이 원 가운데를 보게
	p.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
	local old = p:FindFirstChild("FrontEdge")
	if old then old:Destroy() end
	local edge = Instance.new("Part")
	edge.Name = "FrontEdge"
	edge.Anchored = true
	edge.CanCollide = false
	edge.Color = Color3.fromRGB(255, 210, 60)
	edge.Size = Vector3.new(PAD, PAD_H + 0.1, 1.5)
	edge.CFrame = p.CFrame * CFrame.new(0, 0.05, -PAD / 2 + 0.75)
	edge.Parent = p
end
for i = COUNT + 1, #parts do
	parts[i]:Destroy() -- 남는 자리 표시는 지운다
end
print(string.format("트리 자리 %d개를 반지름 %.0f 원 위에 놓았습니다 (가운데 %.0f, %.0f)", COUNT, radius, center.X, center.Z))
```

### 자리 크기 한 번에 맞추기 (Command Bar)

`PlotSpots` 안의 파트를 모두 **넓고 납작한 판(30 × 0.4 × 30)**으로 바꾼다. 트리가 서는 바닥 가운데 위치와 앞 방향은 그대로 두고 크기만 바꾼다. 판 앞쪽 가장자리에 **노란 띠**를 붙여 정면을 보여 준다(게임이 시작되면 판과 띠는 사라진다). **Play를 멈춘 상태**에서 실행한다.

판 하나에 들어가는 것: 트리(폭 13), 넓게 까는 바닥 아이템(잔디·마법진, 지름 약 20), 트리 둘레 바닥 자리 아이템(지름 약 23). 사람은 판 앞 가장자리 근처(트리 앞 14)에 나타난다.

```lua
local PAD = 30 -- 판 가로·세로(스터드)
local PAD_H = 0.4 -- 판 두께
local folder = workspace:FindFirstChild("PlotSpots")
local spots = {}
for _, p in (folder and folder:GetChildren() or {}) do
	if p:IsA("BasePart") then
		local bottom = p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0) -- 트리가 서는 곳 (그대로 둔다)
		p.Size = Vector3.new(PAD, PAD_H, PAD)
		p.CFrame = bottom * CFrame.new(0, PAD_H / 2, 0)
		p.Anchored = true
		p.CanCollide = false
		local old = p:FindFirstChild("FrontEdge")
		if old then old:Destroy() end
		local edge = Instance.new("Part")
		edge.Name = "FrontEdge" -- 앞쪽 표시 (편집용)
		edge.Anchored = true
		edge.CanCollide = false
		edge.Color = Color3.fromRGB(255, 210, 60)
		edge.Size = Vector3.new(PAD, PAD_H + 0.1, 1.5)
		edge.CFrame = p.CFrame * CFrame.new(0, 0.05, -PAD / 2 + 0.75)
		edge.Parent = p
		table.insert(spots, p)
	end
end
-- 판끼리 겹치는 자리를 알려 준다
for i = 1, #spots do
	for j = i + 1, #spots do
		local a, b = spots[i].Position, spots[j].Position
		local dist = (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
		if dist < PAD then
			warn(string.format("자리 %s와 %s가 겹칩니다 (중심 간격 %.0f, %d 이상 필요)", spots[i].Name, spots[j].Name, dist, PAD))
		end
	end
end
print(string.format("트리 자리 %d개를 %d × %.1f × %d 판으로 바꿨습니다", #spots, PAD, PAD_H, PAD))
```

- 겹친다는 경고가 나오면 그 자리를 옮겨 **중심 간격 30 이상**(사이로 지나가려면 36 이상) 띄운다.
- 판을 돌려 앞(노란 띠)을 통로 쪽으로 맞춘다. 돌릴 때는 판을 선택하고 `Cmd + R`(90도)이나 Rotate 도구.

### 지금 맵: 16자리, 길 피해서 놓기 (배포 스크립트)

**지금 맵은 이 방식으로 놓았다(2026-12-21, v284).** Roblox 게임 설정의 서버 최대 인원은 아직 50이다(API 키에 `universe.place:write` 권한이 없어 바꾸지 못함). Creator Dashboard에서 16으로 맞춰야 17번째 사람부터 트리를 못 받는 일이 없다. Studio 없이 지금 게임 플레이스를 받아서 자리를 다시 놓고 바로 게시한다.

```bash
PLOT_LAYOUT=1 tools/deploy/deploy.sh --publish   # main에서
```

`tools/deploy/layout_plot_spots.luau`가 하는 일:

- 별 기둥 가운데를 원 가운데로, 둘레길 바깥 가장자리에서 `RING_CLEAR`(14)만큼 띄워 매트 원을 잡는다(지금 반지름 약 136.5).
- 매트 원을 지나는 길(빙어 체험 존 길 약 93도, 포토존 길 약 333도)을 `MapPaths`의 돌·경계 블럭에서 찾아, 길 가장자리에서 `PATH_CLEAR`(10) 안은 비운다.
- 남은 두 구간에 `COUNT`(16)개 매트를 고르게 나눈다. 1번은 포토존 길 바로 오른쪽(시계방향)부터. 지금 포토존~빙어 길 사이 5개(틈 17.7), 빙어 길~포토존 사이 11개(틈 13.8).
- 매트 지름 `PAD` 36(예전 45). 트리 폭(약 11)과 바닥 아이템 자리(트리에서 2 바깥)는 넉넉히 들어간다.
- 옛 매트 둘레 입체 눈은 지우고 새 매트 뒤·옆에 다시 놓는다(`ground_paving.lua` 6-2와 같은 모양). 새 매트 안에 들어간 길 옆 눈도 지운다.
- 매트가 길·매트끼리·다른 물건(바닥 위 0.6~30 높이 파트)과 겹치면 저장하지 않고 멈춘다.
- 자리 수를 바꾸면 `Config.SERVER_MAX_PLAYERS`와 Roblox 게임 설정의 서버 최대 인원도 같이 바꾼다.

### 자리 다시 놓기 + 매트 만들기 한 번에 (Command Bar)

> 예전 방식이다. 이 스크립트는 포토존만 비우고 **빙어 체험 존 길은 피하지 않는다**(12자리 때 4번 매트가 빙어 길 위에 놓였다). 자리를 다시 놓을 때는 위 배포 스크립트를 쓴다.

판을 **포토존 자리만 비우고** 원 둘레에 같은 간격으로 다시 놓은 뒤, 매트까지 새로 만든다. 자리 수(`COUNT`)·매트 지름(`PAD`)·사이 틈(`SPACING`)을 바꾸면 반지름은 겹치지 않게 자동으로 정해진다. 포토존 방향은 지금 판들 사이가 가장 크게 빈 곳(또는 `PHOTO_ANGLE`). 실행한 뒤 **투명벽·길 스크립트를 다시 실행**한다.

```lua
-- 트리 자리를 포토존 자리만 비우고 원 둘레에 같은 간격으로 놓은 뒤, 매트까지 다시 만든다
local COUNT = 16 -- 자리 수 (Config.SERVER_MAX_PLAYERS와 같게)
local PAD = 36 -- 매트 지름 (판 가로·세로)
local SPACING = 4 -- 이웃 매트 사이 빈 틈
local PHOTO_GAP = 50 -- 포토존 자리로 비워 둘 폭(스터드, 판 원 둘레 기준)
local PHOTO_ANGLE = nil -- 포토존 방향(도, 0 = 가운데에서 -Z 쪽, 시계방향). nil이면 지금 판들 사이가 가장 크게 빈 곳
-- 매트 모양 (src/server/TreeService.luau의 SPOT_ 값과 같게)
local DIRT_COLOR = Color3.fromRGB(110, 78, 52)
local STONE_COLOR = Color3.fromRGB(150, 148, 145)
local RIM_WIDTH = 1.6
local RIM_HEIGHT = 0.7
local SEGMENTS = 28

local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다")
local pole = workspace:FindFirstChild("StarPole", true)
local parts, sum = {}, Vector3.zero
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(parts, p)
		sum += p.Position
	end
end
assert(#parts > 0, "PlotSpots 안에 판이 하나는 있어야 합니다")
local c = if pole then (if pole:IsA("Model") then pole:GetPivot().Position else pole.Position) else sum / #parts
local center = Vector3.new(c.X, 0, c.Z)
local thickness = parts[1].Size.Y

-- 포토존 방향: 지금 판들 사이가 가장 크게 빈 곳 (또는 PHOTO_ANGLE)
local photo
if PHOTO_ANGLE then
	photo = math.rad(PHOTO_ANGLE)
else
	local angles = {}
	for _, p in parts do
		local d = Vector3.new(p.Position.X, 0, p.Position.Z) - center
		table.insert(angles, math.atan2(d.X, -d.Z))
	end
	table.sort(angles)
	local widest = -1
	for i, a in angles do
		local nextA = angles[i % #angles + 1] + (if i == #angles then math.pi * 2 else 0)
		if nextA - a > widest then
			widest = nextA - a
			photo = (a + nextA) / 2
		end
	end
end

-- 반지름: 이웃 매트가 SPACING만큼 떨어지고, 포토존 쪽에 PHOTO_GAP이 남게
-- 매트 사이 (COUNT-1)칸 + 포토존 한 칸이 원 둘레를 나눠 갖는다 (중심 사이 거리 기준)
local circumference = (COUNT - 1) * (PAD + SPACING) + PHOTO_GAP + PAD
local radius = circumference / (2 * math.pi)
local step = (PAD + SPACING) / radius -- 이웃 매트 사이 각도
local first = photo + (PHOTO_GAP + PAD) / 2 / radius -- 포토존 오른쪽 첫 자리

-- 판: 번호순으로 다시 쓰고, 모자라면 만들고, 남으면 지운다
table.sort(parts, function(a, b)
	return (tonumber(a.Name) or math.huge) < (tonumber(b.Name) or math.huge)
end)
local groundY = math.huge
for _, p in parts do
	groundY = math.min(groundY, p.Position.Y - p.Size.Y / 2)
end
for i = 1, COUNT do
	local p = parts[i]
	if not p then
		p = parts[1]:Clone()
		p.Parent = spots
	end
	p.Name = tostring(i)
	p.Size = Vector3.new(PAD, thickness, PAD)
	local a = first + (i - 1) * step
	local pos = Vector3.new(center.X + math.sin(a) * radius, groundY + thickness / 2, center.Z - math.cos(a) * radius)
	p.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z)) -- 앞이 광장 가운데를 보게
	local edge = p:FindFirstChild("FrontEdge")
	if edge then
		edge.Size = Vector3.new(4, edge.Size.Y, 1.5)
		edge.CFrame = p.CFrame * CFrame.new(0, thickness / 2 + 0.03, -PAD / 2 + 2.5)
	end
end
for i = COUNT + 1, #parts do
	parts[i]:Destroy()
end

-- 매트 다시 만들기 (판 높이도 바닥에 맞춘다)
for _, name in { "PlotSpotPads", "PlotSpotPadsPreview" } do
	local old = workspace:FindFirstChild(name)
	if old then old:Destroy() end
end
local folder = Instance.new("Folder")
folder.Name = "PlotSpotPads"
folder.Parent = workspace
local floors = { workspace.Terrain }
for _, name in { "MapGround", "MapPaths", "MapFloor", "Baseplate" } do
	local f = workspace:FindFirstChild(name)
	if f then
		table.insert(floors, f)
	end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = floors
for _, spot in spots:GetChildren() do
	if not spot:IsA("BasePart") then
		continue
	end
	local bottomY = spot.Position.Y - spot.Size.Y / 2
	local r0 = PAD / 2
	local samples = { Vector3.zero }
	for ring, scale in { 0.45, 0.9 } do
		local n = ring * 8
		for k = 1, n do
			local a = (k - 1) / n * math.pi * 2
			table.insert(samples, Vector3.new(math.sin(a), 0, math.cos(a)) * r0 * scale)
		end
	end
	local high, low = -math.huge, math.huge
	for _, offset in samples do
		local q = spot.Position + offset
		local hit = workspace:Raycast(Vector3.new(q.X, bottomY + 300, q.Z), Vector3.new(0, -800, 0), params)
		if hit then
			high = math.max(high, hit.Position.Y)
			low = math.min(low, hit.Position.Y)
		end
	end
	local depth = 0
	if high > -math.huge then
		spot.CFrame += Vector3.new(0, high - bottomY, 0)
		depth = high - low
	end
	spot.Transparency = 1
	local look = spot:FindFirstChild("RoundLook")
	if look then look:Destroy() end

	local base = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0)
	local model = Instance.new("Model")
	model.Name = "Spot" .. spot.Name
	local function part(props)
		local q = Instance.new("Part")
		q.Anchored = true
		q.CanCollide = true
		q.CanQuery = false
		q.CanTouch = false
		q.CastShadow = false
		q.TopSurface = Enum.SurfaceType.Smooth
		q.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in props do
			q[k] = v
		end
		q.Parent = model
	end
	local thick = 2 + depth
	part({
		Name = "Dirt",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Ground,
		Color = DIRT_COLOR,
		Size = Vector3.new(thick, PAD - RIM_WIDTH, PAD - RIM_WIDTH),
		CFrame = base * CFrame.new(0, 0.15 - thick / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
	})
	local r = PAD / 2 - RIM_WIDTH / 2
	local length = 2 * (r + RIM_WIDTH / 2) * math.tan(math.pi / SEGMENTS) + 0.1
	local rimHeight = thick + RIM_HEIGHT
	for i = 1, SEGMENTS do
		local a = (i - 1) / SEGMENTS * math.pi * 2
		local pos = base * CFrame.new(math.sin(a) * r, 0.15 + RIM_HEIGHT - rimHeight / 2, -math.cos(a) * r)
		part({
			Name = "Rim" .. i,
			Material = Enum.Material.Slate,
			Color = STONE_COLOR,
			Size = Vector3.new(length, rimHeight, RIM_WIDTH),
			CFrame = CFrame.lookAt(pos.Position, base.Position + Vector3.new(0, pos.Y - base.Y, 0)),
		})
	end
	model.Parent = folder
end
print(string.format("트리 자리 %d개를 놓고 매트를 만들었습니다: 반지름 %.0f, 포토존 방향 %.0f도. 투명벽·길 스크립트도 다시 실행해 주세요",
	COUNT, radius, math.deg(photo) % 360))
```

### 트리 자리 매트 만들기: 고정 (Command Bar)

판 위치를 정했으면 이걸 실행해 **둥근 흙바닥 + 돌 테두리 매트를 플레이스에 만든다**. 판마다 안쪽 25곳의 바닥 높이를 재서, 가장 높은 곳에 흙바닥을 맞추고 가장 낮은 곳까지 흙을 채운다(볼록한 눈이 흙을 뚫고 나오지 않는다). **편집 화면에 보이는 그대로 게임에 나온다.**

- 게임은 `Workspace.PlotSpotPads`가 있으면 판 높이와 매트를 **건드리지 않고 그대로** 쓴다. 없으면 게임이 시작될 때 스스로 높이를 재서 매트를 만든다(예전 방식).
- 판을 옮기거나 바닥을 바꿨으면 **다시 실행**한다(예전 매트를 지우고 새로 만든다).
- 한 자리만 높이를 손보려면 그 판(`PlotSpots`의 숫자)과 매트(`PlotSpotPads`의 `Spot숫자`)를 **같이 선택해서** 옮긴다. 트리는 판 바닥 높이에 선다.

```lua
-- 트리 자리 매트 만들기 (고정): 판마다 바닥 높이를 재서 판을 맞추고, 둥근 흙바닥 + 돌 테두리 매트를 플레이스에 만든다
-- 다시 실행하면 예전 매트를 지우고 새로 만든다. 판을 옮기거나 바닥을 바꿨으면 다시 실행한다
-- 아래 값은 src/server/TreeService.luau의 SPOT_ 값과 같게
local DIRT_COLOR = Color3.fromRGB(110, 78, 52)
local STONE_COLOR = Color3.fromRGB(150, 148, 145)
local RIM_WIDTH = 1.6
local RIM_HEIGHT = 0.7
local SEGMENTS = 28

local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다")
for _, name in { "PlotSpotPads", "PlotSpotPadsPreview" } do
	local old = workspace:FindFirstChild(name)
	if old then old:Destroy() end
end
local folder = Instance.new("Folder")
folder.Name = "PlotSpotPads"
folder.Parent = workspace

-- 바닥으로 보는 것: 지형 + 이 이름의 폴더·모델 안 파트
local floors = { workspace.Terrain }
for _, name in { "MapGround", "MapPaths", "MapFloor", "Baseplate" } do
	local f = workspace:FindFirstChild(name)
	if f then
		table.insert(floors, f)
	end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = floors

local made, missed = 0, 0
for _, spot in spots:GetChildren() do
	if not spot:IsA("BasePart") then
		continue
	end
	-- 판 안 25곳(가운데 + 원 두 겹)의 바닥 높이: 가장 높은 곳에 흙바닥을 맞추고, 가장 낮은 곳까지 흙을 채운다
	local bottomY = spot.Position.Y - spot.Size.Y / 2
	local radius = math.min(spot.Size.X, spot.Size.Z) / 2
	local samples = { Vector3.zero }
	for ring, scale in { 0.45, 0.9 } do
		local count = ring * 8
		for k = 1, count do
			local a = (k - 1) / count * math.pi * 2
			table.insert(samples, Vector3.new(math.sin(a), 0, math.cos(a)) * radius * scale)
		end
	end
	local high, low = -math.huge, math.huge
	for _, offset in samples do
		local p = spot.Position + offset
		local hit = workspace:Raycast(Vector3.new(p.X, bottomY + 300, p.Z), Vector3.new(0, -800, 0), params)
		if hit then
			high = math.max(high, hit.Position.Y)
			low = math.min(low, hit.Position.Y)
		end
	end
	local depth = 0
	if high > -math.huge then
		spot.CFrame += Vector3.new(0, high - bottomY, 0)
		depth = high - low
	else
		missed += 1
		warn("밑에 바닥이 없어 판 높이 그대로 둡니다:", spot.Name)
	end

	-- 판은 안 보이게 (위치 표시 역할은 그대로). 예전 둥근 그림은 지운다
	spot.Transparency = 1
	local look = spot:FindFirstChild("RoundLook")
	if look then look:Destroy() end

	local base = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0) -- 트리가 서는 곳
	local diameter = math.min(spot.Size.X, spot.Size.Z)
	local model = Instance.new("Model")
	model.Name = "Spot" .. spot.Name
	local function part(props)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in props do
			p[k] = v
		end
		p.Parent = model
	end
	local thick = 2 + depth
	part({
		Name = "Dirt",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Ground,
		Color = DIRT_COLOR,
		Size = Vector3.new(thick, diameter - RIM_WIDTH, diameter - RIM_WIDTH),
		CFrame = base * CFrame.new(0, 0.15 - thick / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
	})
	local r = diameter / 2 - RIM_WIDTH / 2
	local length = 2 * (r + RIM_WIDTH / 2) * math.tan(math.pi / SEGMENTS) + 0.1
	local rimHeight = thick + RIM_HEIGHT
	for i = 1, SEGMENTS do
		local a = (i - 1) / SEGMENTS * math.pi * 2
		local pos = base * CFrame.new(math.sin(a) * r, 0.15 + RIM_HEIGHT - rimHeight / 2, -math.cos(a) * r)
		part({
			Name = "Rim" .. i,
			Material = Enum.Material.Slate,
			Color = STONE_COLOR,
			Size = Vector3.new(length, rimHeight, RIM_WIDTH),
			CFrame = CFrame.lookAt(pos.Position, base.Position + Vector3.new(0, pos.Y - base.Y, 0)),
		})
	end
	model.Parent = folder
	made += 1
end
print(string.format("트리 자리 매트 %d개를 만들었습니다 (바닥 못 찾음 %d개). 저장하면 게임도 이대로 나옵니다", made, missed))
```

### 트리 크기 (자리 사이 간격 잡을 때)

| 항목 | 크기 (스터드) |
| --- | --- |
| 트리 폭 (맨 아래층 지름) | 약 13 |
| 트리 높이 (토퍼 포함) | 약 18 |
| 이름표 높이 | 바닥에서 약 22 |
| 띠 장식 | 트리 폭 안 |
| 사람이 나타나는 곳 | 트리 앞 14 |

- 트리끼리는 **중심 간격 18 이상**이면 겹치지 않지만, 바닥 아이템까지 넣는 내 자리(판 30)를 쓰려면 **30 이상**, 사이로 사람이 지나가려면 36 이상 띄운다.
- 트리 앞 14스터드 안에 부스·벽이 있으면 사람이 그 안에 끼일 수 있다. 앞쪽은 비워 둔다.
- 트리 모양·크기를 바꾸고 싶으면 Claude에게 말한다 (`src/server/TreeService.luau`의 `LAYERS`).

### 트리 모델 (TreeTemplate)

`ServerStorage`에 `TreeTemplate`이라는 **Model**이 있으면 원기둥 트리 대신 그 모델을 세운다. 없으면 원기둥 트리가 나온다.

- 원본: `assets/models/ChristmasTree.fbx` (Blender 스크립트 `tools/blender/make_tree.py`로 만듦)
- Studio에서 **Home → Import**로 불러온 뒤, 생긴 Model을 `ServerStorage`로 옮기고 이름을 `TreeTemplate`으로 바꾼다.
- 트리는 **똑바로 선 모습**으로 두고, 피벗을 돌리지 않는다. 크기·위치는 아무래도 된다. 게임이 시작될 때 높이를 위 표의 트리 높이(토퍼 제외 16)에 맞추고 밑동을 자리 바닥 가운데에 세운다.
- 장식은 모델 겉면에 맞춰 자동으로 붙는다. 위치를 직접 정하려면 아래 "장식 자리 직접 정하기"를 따른다.
  - 토퍼: 꼭대기 끝에 앉는다.
  - 띠: 층마다 겉면을 **비스듬히** 한 바퀴 두르는 전구 줄이다 (`GARLAND_TIERS` 순서: 3층, 2층, 4층, 5층). 기울기는 `TreeService.luau`의 `GARLAND_TILT`.
  - 오너먼트: 띠 3줄을 따라 트리 둘레 360도에 고르게 매달려 사선으로 이어진다 (`ORNAMENT_SPOTS`에서 띠 번호와 각도). 띠를 안 걸어도 그 자리를 따른다. 걸면 트리에서 낮은 자리부터 채워진다(내 트리 창 번호 1, 2, 3 ... 순서).
- 층마다 밖으로 보이는 경사면 높이는 `TreeService.luau`의 `TEMPLATE_TIER_BANDS`에 적혀 있다 (`assets/models/ChristmasTree.fbx`를 재서 정함). **트리 모델 모양을 바꾸면 Claude에게 다시 재 달라고 한다.**
- **장식·띠가 트리에서 떠 보이면** 트리 MeshPart의 `CollisionFidelity`를 `PreciseConvexDecomposition`으로 바꾼다. 장식 위치는 광선으로 트리 겉면을 재서 정하는데, 광선은 보이는 모양이 아니라 충돌 모양에 맞는다. 기본값(덩어리 모양)이면 층 사이 오목한 곳을 못 재서 떠 보인다. Play를 멈춘 상태에서 Command Bar에 아래를 실행하고 저장(`Cmd + S`)한다. 안 돼 있으면 Play할 때 Output에 경고가 나온다.
  ```lua
  local t = game.ServerStorage:FindFirstChild("TreeTemplate") or workspace:FindFirstChild("TreeTemplate")
  for _, p in t:GetDescendants() do
  	if p:IsA("MeshPart") then p.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition end
  end
  print("바꿈")
  ```
- `ServerStorage`는 Rojo가 건드리지 않으므로 모델은 플레이스 파일에 저장된다 (`Cmd + S`).
- 편집할 때는 `TreeTemplate`을 `Workspace`에 꺼내 둬도 된다. 게임이 시작되면 Workspace에 있는 원본은 자동으로 치워지고 트리 자리마다 복제된다.

### 장식 자리 직접 정하기 (Slots)

`TreeTemplate` 안에 자리 표시 파트를 넣으면 코드가 정한 자리 대신 그 위치에 장식이 걸린다.

1. `ServerStorage`의 `TreeTemplate`을 `Workspace`로 드래그해서 화면에 보이게 한다.
2. `TreeTemplate` 안에 **Folder**를 만들고 이름을 정확히 `Slots`로 바꾼다.
3. `Slots` 안에 작은 **Part**(예: 1 × 1 × 1)를 넣고 장식이 걸릴 곳에 옮긴다. 이름으로 어느 자리인지 정한다.

   | 이름 | 뜻 |
   | --- | --- |
   | `Topper` | 꼭대기 장식이 앉을 자리 (파트 가운데가 토퍼 밑면) |
   | `Ornament1` ~ `Ornament10` | 오너먼트 위치 (파트 가운데. 트리 겉면에 반쯤 걸치게) |
   | `Garland1` ~ `Garland3` | 띠 높이. 파트 높이가 비스듬한 띠의 가운데 높이가 된다 (앞뒤 위치는 상관없음) |

   - 번호 개수는 `Config.luau`의 `MAX_ORNAMENT`, `MAX_GARLAND`를 따른다. 표시가 없는 번호는 자동 위치를 쓴다.
   - 이름이 틀리면 Play할 때 Output에 노란 경고가 나온다.
   - 파트 하나를 만들고 `Cmd + D`로 복제하면 편하다. 색을 눈에 띄게 하고 `Anchored`, `CanCollide` 끄기를 권한다.
4. 다 했으면 Play로 확인한다. Output에 `[Tree] TreeTemplate.Slots에서 장식 자리 N곳을 읽었습니다`가 나온다.
5. 확인이 끝나면 `TreeTemplate`을 `ServerStorage`로 되돌리거나 Workspace에 그대로 두고 `Cmd + S`로 저장한다.

- 모델 크기는 아무래도 된다. 게임이 트리 높이를 맞출 때 표시도 같이 늘거나 줄어든다.
- 트리 정면은 모델의 **피벗 앞(-Z) 방향**이다. 피벗을 돌리지 않았다면 처음 불러온 방향 그대로다.
- 이미 걸려 있는 장식은 번호(`Ornament3` 등)로 저장되어 있어서, 표시를 옮기면 기존 장식도 새 위치로 옮겨진다.

---

## 2. 투명벽 (맵 밖으로 못 나가게)

### 자동으로 만들기 (Command Bar)

트리 자리(`PlotSpots`)를 모두 감싸는 **큰 원**과, 그 옆에 붙은 **작은 원**(빙어 체험 존)을 합친 투명벽을 한 번에 세운다. 위에서 보면 눈사람처럼 두 원이 입구로 이어진 모양이다. 짧은 벽 조각을 원 둘레에 빙 둘러 세우고, 다른 원 안으로 들어가는 부분은 비워서 두 원이 통하게 한다.

스크립트는 `tools/studio/walls_round.lua`. **Play를 멈춘 상태**에서 **View → Command Bar**에 붙여 넣고 Enter.

- 편집할 때는 **빨간 반투명**으로 보여서 위치를 확인하기 좋다. **게임이 시작되면 자동으로 안 보이게** 된다(코드가 `MapWalls`·`Walls` 폴더의 파트를 투명하게 바꾼다).
- 다시 실행하면 예전 `MapWalls`를 지우고 새로 세운다.
- 큰 원의 가운데는 트리 자리들의 가운데(없으면 맵 원점), 반지름은 가장 바깥 트리 자리 + `MARGIN`이다.
- 작은 원 위치는 `MapWalls`의 속성(`IceFishingCenter`, `IceFishingRadius`)에 남는다. 빙어 체험 존 스크립트가 이 값을 읽는다.
- 다 됐으면 저장(`Cmd + S`).

| 값 | 뜻 |
| --- | --- |
| `MARGIN` | 가장 바깥 트리 자리에서 큰 원 벽까지 거리 |
| `RADIUS`, `CENTER` | 큰 원 반지름·가운데를 직접 정할 때 |
| `SEGMENT_LENGTH` | 벽 조각 하나 길이 (짧을수록 매끈) |
| `HEIGHT`, `THICK` | 벽 높이·두께 |
| `EXTRA` | 붙일 작은 원 목록. `angle`(큰 원 가운데에서 본 방향, 0 = +X = 스폰에서 앞을 보면 오른쪽), `radius`(작은 원 반지름), `neck`(두 원이 이어지는 입구 폭). 작은 원을 없애려면 `EXTRA = {}` |

### 손으로 만들기

1. `Workspace`에 **Folder** `Walls`를 만든다 (정리용, 이름은 자유).
2. **Part**를 넣고 맵 가장자리를 따라 세운다.
   - 크기 예: 두께 2, 높이 60 이상 (점프·뛰어넘기 방지)
   - Properties:
     | 속성 | 값 |
     | --- | --- |
     | `Anchored` | 켜기 |
     | `CanCollide` | 켜기 |
     | `Transparency` | `1` |
     | `CastShadow` | 끄기 |
     | `CanQuery` | 끄기 (클릭·레이 판정에서 빠짐) |
3. 모서리는 벽끼리 살짝 겹치게 해서 틈을 없앤다.
4. 천장도 필요하면(아주 높이 점프하는 게임패스 등) 같은 방법으로 위를 덮는다.

> 편집 중에 투명벽이 안 보여서 헷갈리면, 만들 때는 `Transparency`를 `0.7`로 두고 다 만든 뒤 `1`로 바꾼다.

---

## 2-1-d. 바닥 다시 깔기: 평평한 눈 바닥 + 보도블럭 + 입체 눈 (지금 맵, Command Bar)

**지금 맵은 이 방식이다.** 아래 2-0 ~ 2-1-c는 예전 방식이라 다시 실행하지 않는다(`MapPaths`를 지우고 옛 길을 깐다).

예전에는 울퉁불퉁한 눈 메시(`Baseplate.SnowBase` 등 5개) 위에 길 타일을 높이에 맞춰 깔아서, 눈이 높은 곳의 타일이 떠 보이고 트리·가로등·부스가 제각각 다른 높이에 서 있었다. 이제는 층을 셋으로 나눈다.

| 층 | 무엇 | 높이 | 충돌 |
| --- | --- | --- | --- |
| 1 기본 바닥 | `Baseplate.Baseplate` 파트 (눈 재질, 눈색) | 윗면 Y = 0 | 있음 (걷는 바닥) |
| 2 보도블럭 | `MapPaths`: 줄눈 판(`Joints`) + 돌(`Stones`) + 경계 블럭(`Curbs`) | 돌 윗면 0.4, 경계 블럭 0.5 | 있음 |
| 3 입체 눈 | `MapSnow`: 길 가장자리(`PathEdge`), 트리 자리 뒤·가로등 밑·부스 둘레(`Features`), 벽 밖(`Outer`) | 길 옆 0.8~1.3, 둘레 0.7~2, 벽 밖 4~9 | 없음, 광선에도 안 걸림 |

- 돌·줄눈·경계 블럭은 모두 바닥보다 0.05 아래에서 시작해 **옆면과 바닥 사이에 틈이 없다**. 돌은 시안의 네 톤(기본 회갈색·따뜻한·차가운·어두운)을 섞고, 높이를 ±0.03 안에서만 바꿔 걸리지 않는다.
- 광장은 별 기둥을 둘러싼 동심원, 둘레길은 곡선 줄, 세 갈래 길은 엇갈린 줄로 깐다. **길 자리(둘레길 반지름·폭, 광장, 세 갈래 방향)는 예전 길 스크립트와 같은 계산**이라 그대로다.
- 트리 자리 판은 바닥이 0.25가 되게 내려서 매트 흙 윗면(0.4)이 돌 윗면과 같다. 매트는 판과 같이 내려가므로 다시 만들 필요 없다.
- 입체 눈은 Creator Store 무료 에셋 **smooth mountain of snow** (`15353654638`, seG1as, 벽 밖 마을 L1에서도 쓰는 것)의 메시 하나를 늘리고 줄여 쓴다. 길 옆 눈은 경계 블럭을 덮고 돌 가장자리를 0.3 정도 살짝 덮는다. 트리 매트 안쪽, 부스, 빙어 체험 존 얼음 위에는 놓지 않는다.
- 눈은 `CanCollide`·`CanQuery`·`CanTouch`가 모두 꺼져 있어 사람이 걸리지 않고, 발소리·트리 자리 높이 재기(`TreeService`) 광선에도 안 걸린다. 그래서 바닥 폴더 이름(`MapGround`·`MapPaths`·`MapFloor`·`Baseplate`)에 넣지 않았다.

### 실행

1. Play를 멈춘 상태에서 (전후 비교 스크린샷을 남기려면) `tools/studio/camera_views.lua`로 시점을 잡고 찍어 둔다.
2. `tools/studio/ground_paving.lua` 전체를 Command Bar에 붙여 넣고 Enter. 눈 언덕 모델을 받아 오느라 몇 초 걸린다.
3. Output에 `바닥을 다시 깔았습니다: ...`가 나오면 된 것이다. 같은 시점으로 다시 찍는다.
4. 저장하고 Publish.

다시 실행해도 된다. 이미 바닥에 내려간 것은 그대로 두고 `MapPaths`·`MapSnow`만 새로 만든다. 마음에 안 들면 Ctrl + Z로 되돌리고, 안 되면 저장하지 말고 닫거나 Creator Hub 버전 기록에서 되돌린다.

트리 자리를 옮기려고 `make_pads`·`layout_plots_and_pads`를 다시 돌렸으면, 이 스크립트도 한 번 더 실행해 판 높이(0.25)와 길 옆 눈을 맞춘다.

### 하는 일 (순서대로)

1. 옛 바닥 높이를 재 둔다(옛 눈 메시와 옛 길에만 광선을 쏜다).
2. 내릴 것과 거리를 정한다. 옆(X·Z)으로는 아무것도 움직이지 않는다.
   - 트리 자리 판 + 매트: 판 바닥 0.25
   - 별 기둥, 스폰, 가로등(`MapLamps`), 벽 가로등(`MapDecor.WallLamps`): 바닥 0
   - 전구 줄: 양 끝(가로등·별 기둥)이 내려간 만큼 사이를 나눠 내린다(처짐 모양 그대로)
   - 빙어 체험 존: 통째로. 얼음 윗면 0.3
   - 나머지 장식·벽 밖 마을: 옛 눈 위에 서 있던 것만 바닥으로(옛 눈에 묻혀 있던 것은 0.5까지만 묻는다). 다른 장식에 얹히거나 매달린 것(부스 줄 조명 등)은 받쳐 주는 장식과 같이 움직인다. 옛 눈보다 1.6 넘게 떠 있던 것(간판)은 그대로
3. 옮긴다.
4. 옛 바닥(`Baseplate` 폴더 안 눈 메시 5개, 옛 `MapPaths`, 있으면 `MapGround`·`MapFloor`)과 Baseplate의 Studio 격자 무늬를 `ServerStorage.RemovedOldGround`로 옮긴다(지우지 않는다. 원래 위치는 속성 `OriginalParent`). Baseplate를 눈 재질·눈색으로.
5. 길을 깐다. 이어지는 길·가로등·트리 매트 자리는 경계 블럭을 비운다. **맵의 길은 모두 이 보도블럭이다.**
   - 빙어 체험 존 길: 둘레길에서 문을 지나 얼음 눈 테두리(`Pond.SnowRim`)까지 한 줄(`IcePath`)
   - 산장 길: 얼음 가장자리에서 산장 문까지(`CabinPath`). 산장 바닥 윗면이 0.5라 돌(0.4)에서 0.1만 오른다
   - 그 자리에 있던 갈색 돌길 `IceFishingZone.Path`·`CabinPath`는 지우지 않고 안 보이게·안 부딪히게만 해 둔다(속성 `PavedOver`). 스크립트를 다시 실행할 때 길 자리를 여기서 읽는다. `tools/deploy/place_log_cabin.luau`로 산장을 다시 넣으면 갈색 산장 길이 다시 생기므로 이 스크립트를 한 번 더 실행한다
6. 입체 눈을 놓는다.

### 바꿀 수 있는 값 (스크립트 맨 위)

| 값 | 뜻 |
| --- | --- |
| `PAVE_TOP`, `CURB_TOP` | 돌·경계 블럭 윗면 높이 (시안: 보도블럭 두께 0.2~0.4) |
| `STONE`, `JOINT` | 돌 한 장 크기, 줄눈 폭 |
| `STONE_COLORS` | 돌 색 네 톤과 섞는 비율 |
| `RING_WIDTH` ... `PHOTO_REACH` | 길 모양. `paths_mesh_floor.lua`·`lamps_ring.lua`와 같은 값이어야 예전 자리·가로등과 맞는다 |
| `EDGE_SPACING`, `EDGE_CHANCE`, `EDGE_HEIGHT`, `EDGE_COVER` | 길 옆 눈 간격·확률·높이·돌을 덮는 폭 |
| `OUTER_MOUNDS` | 벽 밖 큰 눈 언덕 수(벽 밖 마을 거리와 집 사이 빈 곳에만 놓는다) |
| `SEED` | 돌 색·눈 배치 |

### 검수 결과 (2026-12-17, 지금 게임 플레이스로 돌려 본 것)

- 옛 바닥: 눈 메시 5개(높이 0~6.7)와 옛 길 타일 1,801개(높이 0.5~5.3)
- 내린 것: 트리 자리 12(바닥 3.0~6.5 → 0.25), 가로등 12 + 벽 가로등 36(0.9~4.5 → 0), 전구 줄 파트 1,575, 별 기둥(3.0 → 0), 스폰(3.1 → 0), 빙어 체험 존(통째로 -3.3), Candyhouse(3.0 → 0), 벽 밖 마을 모델 899(1.5 → 0 ~ -0.5)
- 그대로: 이미 바닥 높이인 부스 장식, 부스 줄 조명(`lamp line`, 부스에 매달림), 떠 있는 간판(`Workspace.MeshPart`, 높이 8.7)
- 길: 파트 2,299개(돌 1,645, 경계 블럭 553, 줄눈 판 101). 돌·경계 블럭끼리 겹침 0, 새 길 면적의 98%가 옛 길 자리 안(나머지는 옛 길 가장자리의 들쭉날쭉한 칸)
- 입체 눈: 278개(길 옆 165, 둘레 98, 벽 밖 15). 트리 매트 안쪽·얼음 위 0개
- 같은 메시 하나를 되풀이해 쓰고, 메시가 거리에 따라 자동으로 낮춰 그려진다(LOD). 옛 눈 메시 5개가 빠지고 눈 언덕 278개가 들어온다
- 그 뒤 광장 동쪽 `Candyhouse`와 둘레길 옆 잔디 `naturedeco.AnimatedGrass`를 뺐다. 지우지 않고 `ServerStorage.RemovedMapDecor`로 옮겨 두었다(원래 위치는 속성 `OriginalParent`). 되돌릴 때는 다시 Workspace로 끌어 놓고 `ground_paving.lua`를 한 번 더 실행해 둘레 눈을 맞춘다
- 2026-12-20: 빙어 체험 존 길(돌 113, 둘레길 -> 얼음 가장자리)과 산장 길(돌 9)도 보도블럭으로 바꿨다. 경계 블럭 632개, 겹침 0. 빙어 체험 존의 문·울타리·산장은 돌려 놓인 상자 그대로 피한다

## 2-0. 바닥 깔기: 잔디 + 눈 (Command Bar)

> 예전 방식이다. 지금 맵은 위 **2-1-d**로 깔았다. 이 스크립트를 실행하면 `MapPaths`를 지우고 옛 길을 다시 깐다.

길을 깔기 **전에** 바닥부터 깐다. 투명벽 안쪽(조금 더 넓게)에 **잔디 원판**을 깔고, 그 위에 **눈 무더기**를 흩뿌린다(가장자리일수록 많이). 다시 실행하면 예전 `MapGround`를 지우고 새로 깐다.

- 먼저 **기본 `Baseplate`를 지운다**(잔디와 같은 높이라 겹쳐서 깜빡인다). 맵 밖이 허공이 되므로 투명벽 밖 꾸미기(숲·눈 언덕)는 따로 바닥을 깐다.
- 눈 무더기는 길보다 얇고 낮게 깔려서, 길을 깔면 길이 눈 위로 보인다. 트리 자리 위에 눈이 겹쳐도 트리가 그 위에 선다.
- 눈 양은 `SNOW_PATCHES`, 배치는 `SEED`를 바꿔 다시 실행한다. 다 됐으면 `Locked`로 잠근다.

```lua
local GRASS_COLOR = Color3.fromRGB(104, 150, 82) -- 잔디색
local SNOW_COLOR = Color3.fromRGB(240, 245, 252) -- 눈색
local SNOW_PATCHES = 160 -- 눈 무더기 수 (늘리면 눈이 많아진다)
local SNOW_SIZE = { 6, 22 } -- 눈 무더기 지름 범위(스터드)
local EDGE_SNOW = 2 -- 클수록 맵 가장자리에 눈이 몰린다 (1이면 고르게)
local MARGIN = 6 -- 투명벽 밖으로 더 까는 여유
local SEED = 7 -- 바꾸면 눈 무더기 배치가 달라진다

-- 가운데·바닥 높이·반지름: 트리 자리와 투명벽 기준
local center, groundY, radius = Vector3.zero, 0, 210
local spots = workspace:FindFirstChild("PlotSpots")
if spots then
	local sum, low, n = Vector3.zero, math.huge, 0
	for _, p in spots:GetChildren() do
		if p:IsA("BasePart") then
			sum += p.Position
			low = math.min(low, p.Position.Y - p.Size.Y / 2)
			n += 1
		end
	end
	if n > 0 then
		center, groundY = sum / n, low
	end
end
local walls = workspace:FindFirstChild("MapWalls")
if walls then
	local far = 0
	for _, w in walls:GetChildren() do
		if w:IsA("BasePart") then
			far = math.max(far, (Vector3.new(w.Position.X, 0, w.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude)
		end
	end
	if far > 0 then
		radius = far
	end
end
radius += MARGIN

local old = workspace:FindFirstChild("MapGround")
if old then old:Destroy() end
local folder = Instance.new("Folder")
folder.Name = "MapGround"
folder.Parent = workspace

local function disc(name, x, z, diameter, thick, topY, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material
	p.Color = color
	p.Size = Vector3.new(thick, diameter, diameter)
	p.CFrame = CFrame.new(x, topY - thick / 2, z) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = folder
	return p
end

-- 잔디 원판: 윗면이 트리 자리 바닥 높이보다 아주 조금 위 (길은 이 위에 얹힌다)
disc("Grass", center.X, center.Z, radius * 2, 4, groundY + 0.02, GRASS_COLOR, Enum.Material.Grass)

-- 눈 무더기: 원 몇 개를 겹쳐 울퉁불퉁한 모양으로. 가장자리일수록 많이
local rng = Random.new(SEED)
for i = 1, SNOW_PATCHES do
	local r = radius * (rng:NextNumber() ^ (1 / (EDGE_SNOW + 1)))
	local a = rng:NextNumber() * math.pi * 2
	local x, z = center.X + math.sin(a) * r, center.Z - math.cos(a) * r
	local size = rng:NextNumber(SNOW_SIZE[1], SNOW_SIZE[2])
	for k = 1, rng:NextInteger(2, 4) do
		local ox, oz = rng:NextNumber(-0.4, 0.4) * size, rng:NextNumber(-0.4, 0.4) * size
		local d = size * rng:NextNumber(0.5, 1)
		-- 원판 밖으로 나가지 않게
		if (Vector3.new(x + ox, 0, z + oz) - Vector3.new(center.X, 0, center.Z)).Magnitude + d / 2 < radius then
			disc("Snow" .. i .. "_" .. k, x + ox, z + oz, d, 0.3, groundY + 0.06 + k * 0.01, SNOW_COLOR, Enum.Material.Snow)
		end
	end
end
print(string.format("바닥을 깔았습니다: 잔디 반지름 %.0f, 눈 무더기 %d곳 (MapGround)", radius, SNOW_PATCHES))
```

## 2-1. 길 깔기: 지형(눈) 바닥 위에 (Command Bar)

> 예전 방식이다. 지금 맵은 위 **2-1-d**로 깔았다. 이 스크립트를 실행하면 `MapPaths`를 지우고 옛 길을 다시 깐다.

바닥이 **지형(Terrain)**일 때 쓴다. 파트를 까는 대신 **지형 표면의 재질만 길 재질로 바꾼다**. 그래서 울퉁불퉁한 눈 바닥을 그대로 따라 길이 생기고, 떠 보이거나 묻히지 않는다.

- **가운데 광장**: `StarPole`(별 기둥) 둘레. 붉은 벽돌 재질
- **트리 구경 둘레길**: 트리 자리 판 안쪽을 한 바퀴
- **세 갈래 길**: 광장에서 120도 간격. 첫 갈래는 **트리 자리 판이 가장 크게 비어 있는 곳(포토존)**으로 자동으로 향해 판 원 바깥까지 이어진다
- 길 색은 지형 재질 색을 바꾸는 것이라, 같은 재질(Cobblestone·Brick)을 쓰는 다른 지형도 같은 색이 된다
- 마음에 안 들면 `REVERT = true`로 한 번 실행해 눈으로 되돌린 뒤, 숫자를 고쳐 다시 깐다

```lua
local RING_WIDTH = 14 -- 트리 구경 둘레길 폭
local RING_GAP = 8 -- 트리 자리 판 안쪽 끝과 둘레길 사이 여유
local PLAZA_RADIUS = 30 -- 가운데 광장(별 기둥 둘레) 반지름
local SPOKE_WIDTH = 12 -- 세 갈래 길 폭
local PHOTO_REACH = 20 -- 포토존 갈래가 트리 자리 원보다 더 나가는 길이
local PATH_MATERIAL = Enum.Material.Cobblestone -- 길 재질
local PLAZA_MATERIAL = Enum.Material.Brick -- 광장 재질
local PATH_COLOR = Color3.fromRGB(150, 108, 80) -- 길 색 (지형 재질 색이라 이 재질을 쓰는 지형 전체에 적용)
local PLAZA_COLOR = Color3.fromRGB(170, 92, 82)
local FROM = { Enum.Material.Snow, Enum.Material.Glacier, Enum.Material.Grass, Enum.Material.Ground } -- 바꿀 원래 바닥 재질
local REVERT = false -- true로 다시 실행하면 길을 눈으로 되돌린다

local terrain = workspace.Terrain
local pole = workspace:FindFirstChild("StarPole", true)
local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다")

-- 가운데: 별 기둥 (없으면 트리 자리들의 가운데)
local list, sum = {}, Vector3.zero
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(list, p)
		sum += p.Position
	end
end
assert(#list > 0, "PlotSpots 안에 판이 없습니다")
local c = if pole then (if pole:IsA("Model") then pole:GetPivot().Position else pole.Position) else sum / #list
local center = Vector3.new(c.X, 0, c.Z)

-- 트리 자리 원 반지름과 판 크기, 판들의 각도
local angles, total, pad = {}, 0, 0
for _, p in list do
	local d = Vector3.new(p.Position.X, 0, p.Position.Z) - center
	total += d.Magnitude
	pad = math.max(pad, p.Size.X, p.Size.Z)
	table.insert(angles, math.atan2(d.X, -d.Z))
end
local treeRadius = total / #list
table.sort(angles)

-- 포토존 방향: 판 사이가 가장 크게 빈 곳의 가운데
local photoAngle, widest = 0, -1
for i, a in angles do
	local nextA = angles[i % #angles + 1] + (if i == #angles then math.pi * 2 else 0)
	if nextA - a > widest then
		widest = nextA - a
		photoAngle = (a + nextA) / 2
	end
end
local ringRadius = treeRadius - pad / 2 - RING_GAP - RING_WIDTH / 2

-- 길이 될 칸(지형 4스터드 격자의 기둥)을 모은다
local cells = {} -- ["x,z"] = 재질
local function mark(x, z, material)
	local gx, gz = math.floor(x / 4) * 4, math.floor(z / 4) * 4
	local key = gx .. "," .. gz
	if cells[key] ~= PLAZA_MATERIAL then
		cells[key] = material
	end
end
local function stamp(pos, radius, material)
	for dx = -radius, radius, 2 do
		for dz = -radius, radius, 2 do
			if dx * dx + dz * dz <= radius * radius then
				mark(pos.X + dx, pos.Z + dz, material)
			end
		end
	end
end
local function dirOf(a)
	return Vector3.new(math.sin(a), 0, -math.cos(a))
end

-- 1. 둘레길
local steps = math.ceil(2 * math.pi * ringRadius / 2)
for i = 0, steps - 1 do
	stamp(center + dirOf(i / steps * math.pi * 2) * ringRadius, RING_WIDTH / 2, PATH_MATERIAL)
end
-- 2. 세 갈래 길: 포토존 쪽 하나 + 120도씩 둘
for k = 0, 2 do
	local dir = dirOf(photoAngle + k * math.pi * 2 / 3)
	local to = if k == 0 then treeRadius + PHOTO_REACH else ringRadius
	for r = PLAZA_RADIUS - 2, to, 2 do
		stamp(center + dir * r, SPOKE_WIDTH / 2, PATH_MATERIAL)
	end
end
-- 3. 광장
stamp(center, PLAZA_RADIUS, PLAZA_MATERIAL)

-- 칸마다 지형 표면을 찾아 겉 재질만 바꾼다 (모양은 그대로라 울퉁불퉁한 눈 위에 그대로 길이 생긴다)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { terrain }
local changed = 0
for key, material in cells do
	local gx, gz = string.match(key, "(-?%d+),(-?%d+)")
	gx, gz = tonumber(gx), tonumber(gz)
	local hit = workspace:Raycast(Vector3.new(gx + 2, c.Y + 300, gz + 2), Vector3.new(0, -1000, 0), params)
	if hit then
		local y = hit.Position.Y
		local region = Region3.new(Vector3.new(gx, y - 8, gz), Vector3.new(gx + 4, y + 4, gz + 4)):ExpandToGrid(4)
		if REVERT then
			terrain:ReplaceMaterial(region, 4, material, Enum.Material.Snow)
		else
			for _, from in FROM do
				terrain:ReplaceMaterial(region, 4, from, material)
			end
		end
		changed += 1
	end
end
if not REVERT then
	terrain:SetMaterialColor(PATH_MATERIAL, PATH_COLOR)
	terrain:SetMaterialColor(PLAZA_MATERIAL, PLAZA_COLOR)
end
print(string.format("%s: 칸 %d개, 둘레길 반지름 %.0f, 포토존 방향 %.0f도, 광장 반지름 %d",
	if REVERT then "길을 눈으로 되돌렸습니다" else "길을 깔았습니다", changed, ringRadius, math.deg(photoAngle) % 360, PLAZA_RADIUS))
```

## 2-1-c. 길 깔기: 울퉁불퉁한 메시 바닥 위에 (Command Bar)

> 예전 방식이다. 지금 맵은 위 **2-1-d**로 깔았다. 이 스크립트를 실행하면 `MapPaths`를 지우고 옛 길을 다시 깐다.

바닥이 **메시 파트**(예: `Workspace.Baseplate.SnowBase`)일 때 쓴다. 작은 돌 타일을 바닥 높이와 기울기에 맞춰 하나씩 깔아서, 울퉁불퉁한 눈 위에 길이 붙어 보인다. 가운데는 `StarPole`, 포토존 갈래는 판 사이가 가장 크게 빈 곳으로 자동으로 정한다. 다시 실행하면 예전 `MapPaths`를 지우고 새로 깐다. 타일은 잠겨 있어 꾸밀 때 집히지 않는다.

```lua
-- 길 깔기: 울퉁불퉁한 바닥(메시 눈 바닥·지형) 위에 작은 돌 타일을 바닥 모양대로 깐다
local TILE = 3 -- 타일 한 칸 크기(스터드). 작을수록 바닥을 잘 따라가지만 파트가 많아진다
local RING_WIDTH = 14 -- 트리 구경 둘레길 폭
local RING_GAP = 8 -- 트리 매트 안쪽 끝과 둘레길 사이 여유
local PLAZA_RADIUS = 30 -- 가운데 광장(별 기둥 둘레) 반지름
local SPOKE_WIDTH = 12 -- 세 갈래 길 폭
local PHOTO_REACH = 30 -- 포토존 갈래가 트리 자리 원보다 더 나가는 길이
local PATH_COLOR = Color3.fromRGB(150, 108, 80) -- 길 (갈색 돌)
local PLAZA_COLOR = Color3.fromRGB(170, 92, 82) -- 광장 (붉은 돌)
local LIFT = 0.12 -- 바닥 위로 띄우는 높이 (눈에 묻히면 키운다)

local spots = workspace:FindFirstChild("PlotSpots")
assert(spots, "PlotSpots가 없습니다")
local pole = workspace:FindFirstChild("StarPole", true)
local list, sum = {}, Vector3.zero
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(list, p)
		sum += p.Position
	end
end
assert(#list > 0, "PlotSpots 안에 판이 없습니다")
local c = if pole then (if pole:IsA("Model") then pole:GetPivot().Position else pole.Position) else sum / #list
local center = Vector3.new(c.X, 0, c.Z)

-- 트리 자리 원 반지름, 매트 크기, 포토존 방향(판 사이가 가장 크게 빈 곳)
local angles, total, pad = {}, 0, 0
for _, p in list do
	local d = Vector3.new(p.Position.X, 0, p.Position.Z) - center
	total += d.Magnitude
	pad = math.max(pad, math.min(p.Size.X, p.Size.Z))
	table.insert(angles, math.atan2(d.X, -d.Z))
end
local treeRadius = total / #list
table.sort(angles)
local photo, widest = 0, -1
for i, a in angles do
	local nextA = angles[i % #angles + 1] + (if i == #angles then math.pi * 2 else 0)
	if nextA - a > widest then
		widest = nextA - a
		photo = (a + nextA) / 2
	end
end
local ringRadius = treeRadius - pad / 2 - RING_GAP - RING_WIDTH / 2

-- 길이 될 칸 모으기 (TILE 격자)
local cells = {} -- ["x,z"] = "path" | "plaza"
local function mark(x, z, kind)
	local key = math.floor(x / TILE) .. "," .. math.floor(z / TILE)
	if cells[key] ~= "plaza" then
		cells[key] = kind
	end
end
local function stamp(pos, radius, kind)
	for dx = -radius, radius, TILE / 2 do
		for dz = -radius, radius, TILE / 2 do
			if dx * dx + dz * dz <= radius * radius then
				mark(pos.X + dx, pos.Z + dz, kind)
			end
		end
	end
end
local function dirOf(a)
	return Vector3.new(math.sin(a), 0, -math.cos(a))
end
local steps = math.ceil(2 * math.pi * ringRadius / (TILE / 2))
for i = 0, steps - 1 do
	stamp(center + dirOf(i / steps * math.pi * 2) * ringRadius, RING_WIDTH / 2, "path")
end
for k = 0, 2 do
	local dir = dirOf(photo + k * math.pi * 2 / 3)
	local to = if k == 0 then treeRadius + PHOTO_REACH else ringRadius
	for r = PLAZA_RADIUS - 2, to, TILE / 2 do
		stamp(center + dir * r, SPOKE_WIDTH / 2, "path")
	end
end
stamp(center, PLAZA_RADIUS, "plaza")

-- 바닥: 지형 + 이 이름의 폴더·모델 안 파트
local floors = { workspace.Terrain }
for _, name in { "Baseplate", "MapFloor", "MapGround" } do
	local f = workspace:FindFirstChild(name)
	if f then
		table.insert(floors, f)
	end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = floors

local old = workspace:FindFirstChild("MapPaths")
if old then old:Destroy() end
local folder = Instance.new("Folder")
folder.Name = "MapPaths"
folder.Parent = workspace

-- 칸마다 바닥 높이와 기울기를 재서 그 모양대로 타일을 놓는다
local made, missed = 0, 0
for key, kind in cells do
	local gx, gz = string.match(key, "(-?%d+),(-?%d+)")
	local x, z = (tonumber(gx) + 0.5) * TILE, (tonumber(gz) + 0.5) * TILE
	local hit = workspace:Raycast(Vector3.new(x, c.Y + 300, z), Vector3.new(0, -1000, 0), params)
	if not hit then
		missed += 1
		continue
	end
	-- 바닥 기울기(법선)에 맞춰 타일을 눕힌다
	local up = hit.Normal
	local r = up:Cross(Vector3.zAxis)
	local right = if r.Magnitude > 0.01 then r.Unit else Vector3.xAxis
	local back = right:Cross(up).Unit
	local p = Instance.new("Part")
	p.Name = if kind == "plaza" then "Plaza" else "Path"
	p.Anchored = true
	p.CanCollide = true
	p.CastShadow = false
	p.Locked = true -- 꾸밀 때 집히지 않게
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = if kind == "plaza" then Enum.Material.Brick else Enum.Material.Cobblestone
	p.Color = if kind == "plaza" then PLAZA_COLOR else PATH_COLOR
	p.Size = Vector3.new(TILE + 0.3, 0.6, TILE + 0.3) -- 이웃 타일과 살짝 겹쳐 틈을 막는다
	p.CFrame = CFrame.fromMatrix(hit.Position + up * (LIFT - 0.3), right, up, back) -- 윗면이 바닥 + LIFT
	p.Parent = folder
	made += 1
end
print(string.format("길을 깔았습니다: 타일 %d개 (바닥 못 찾음 %d), 둘레길 반지름 %.0f, 포토존 방향 %.0f도 (MapPaths)",
	made, missed, ringRadius, math.deg(photo) % 360))
```

## 2-1-b. 길 깔기: 평평한 파트 바닥 위에 (Command Bar)

> 예전 방식이다. 지금 맵은 위 **2-1-d**로 깔았다. 이 스크립트를 실행하면 `MapPaths`를 지우고 옛 길을 다시 깐다.

바닥이 평평한 파트(위 "2-0. 바닥 깔기")일 때 쓴다. 갈색 돌길 파트를 깐다.



맵 분위기 초안의 길을 한 번에 깐다. **트리 자리를 원 따라 놓은 뒤** 실행한다(트리 자리 원을 기준으로 길 크기를 정한다). 다시 실행하면 예전 `MapPaths`를 지우고 새로 깐다.

- **트리 구경 둘레길**: 트리 자리 판 안쪽을 한 바퀴 도는 갈색 돌길
- **가운데 광장**: 룰렛 가게가 설 붉은 돌 원판
- **세 갈래 길**: 광장에서 둘레길까지 120도 간격 세 갈래. 세 갈래 모두 둘레길에서 멈춘다(`EXTEND`를 늘리면 첫 갈래가 1번·2번 자리 사이로 포토존 쪽까지 이어진다)
- 재질은 Roblox 기본 `Cobblestone`(돌길 무늬). 색·폭은 맨 위 숫자로 바꾼다. 다 됐으면 `Locked`로 잠가 두면 꾸밀 때 안 집힌다

```lua
local PAD = 30 -- 트리 자리 판 크기 (원 따라 놓기 스크립트와 같게)
local RING_WIDTH = 14 -- 트리 구경 둘레길 폭
local RING_GAP = 8 -- 트리 자리 판 안쪽 끝과 둘레길 사이 여유
local PLAZA_RADIUS = 30 -- 가운데 광장(룰렛 자리) 반지름
local SPOKE_WIDTH = 12 -- 세 갈래 길 폭
local START_ANGLE = 0 -- 원 따라 놓기의 START_ANGLE과 같게. 첫 갈래는 1번·2번 자리 사이(포토존 쪽)로 맵 끝까지 이어진다
local EXTEND = 0 -- 첫 갈래를 둘레길 밖으로 더 늘릴 길이 (포토존 쪽으로 이으려면 40 정도)
local SEGMENTS = 72 -- 둘레길 조각 수
local THICK = 0.2 -- 길 두께
local PATH_COLOR = Color3.fromRGB(150, 108, 80) -- 돌길 갈색
local PLAZA_COLOR = Color3.fromRGB(170, 92, 82) -- 가운데 광장 붉은 돌

-- 트리 자리들로 가운데·반지름·바닥 높이를 정한다
local spots = workspace:FindFirstChild("PlotSpots")
local center, groundY, treeRadius, count = Vector3.zero, 0, 160, 0
if spots then
	local sum, low = Vector3.zero, math.huge
	for _, p in spots:GetChildren() do
		if p:IsA("BasePart") then
			sum += p.Position
			low = math.min(low, p.Position.Y - p.Size.Y / 2)
			count += 1
		end
	end
	if count > 0 then
		center = sum / count
		groundY = low
		local total = 0
		for _, p in spots:GetChildren() do
			if p:IsA("BasePart") then
				total += (Vector3.new(p.Position.X, 0, p.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
			end
		end
		treeRadius = total / count
	end
end
local ringRadius = treeRadius - PAD / 2 - RING_GAP - RING_WIDTH / 2 -- 둘레길 가운데선 반지름

local old = workspace:FindFirstChild("MapPaths")
if old then old:Destroy() end
local folder = Instance.new("Folder")
folder.Name = "MapPaths"
folder.Parent = workspace

local function slab(name, cf, size, color, lift)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.Cobblestone
	p.Color = color
	p.Size = size
	p.CFrame = cf + Vector3.new(0, lift, 0)
	p.Parent = folder
	return p
end
local base = groundY + THICK / 2

-- 1. 트리 구경 둘레길: 조각을 원 둘레에 이어 붙인다
local outer = ringRadius + RING_WIDTH / 2
local length = 2 * outer * math.tan(math.pi / SEGMENTS) + 0.3
for i = 1, SEGMENTS do
	local a = (i - 1) / SEGMENTS * math.pi * 2
	local pos = Vector3.new(center.X + math.sin(a) * ringRadius, base, center.Z - math.cos(a) * ringRadius)
	local cf = CFrame.lookAt(pos, Vector3.new(center.X, base, center.Z))
	slab("Ring" .. i, cf, Vector3.new(length, THICK, RING_WIDTH), PATH_COLOR, 0)
end

-- 2. 가운데 광장: 납작한 원판
local plaza = slab("Plaza", CFrame.new(center.X, base, center.Z) * CFrame.Angles(0, 0, math.pi / 2),
	Vector3.new(THICK, PLAZA_RADIUS * 2, PLAZA_RADIUS * 2), PLAZA_COLOR, 0.04)
plaza.Shape = Enum.PartType.Cylinder

-- 3. 세 갈래 길: 광장에서 둘레길까지 (첫 갈래는 1번·2번 자리 사이로 맵 끝까지)
local step = spots and count > 0 and (360 / count) or 18
for k = 0, 2 do
	local deg = START_ANGLE + step / 2 + k * 120
	local a = math.rad(deg)
	local dir = Vector3.new(math.sin(a), 0, -math.cos(a))
	local from = PLAZA_RADIUS - 2
	local to = ringRadius + RING_WIDTH / 2 + (k == 0 and EXTEND or 0)
	local mid = Vector3.new(center.X, base, center.Z) + dir * ((from + to) / 2)
	local cf = CFrame.lookAt(mid, mid + dir)
	slab("Spoke" .. (k + 1), cf, Vector3.new(SPOKE_WIDTH, THICK, to - from), PATH_COLOR, 0.02)
end
print(string.format("길을 깔았습니다: 둘레길 반지름 %.0f (폭 %d), 광장 반지름 %d, 세 갈래 길 (MapPaths)", ringRadius, RING_WIDTH, PLAZA_RADIUS))
```

## 2-2. 빙어 체험 존 (Command Bar)

투명벽의 작은 원 안에 빙어 체험 존을 만든다. **파트로만** 만들어서 무료 모델의 숨은 스크립트 걱정이 없다.
낚시 기능은 코드가 맡는다(`GAME_RULES.md`의 "빙어 낚시"). 각 자리의 `StoolSeat`(의자) 위에 서버가 투명한 `FishingSeat`(Seat)를 얹어, 앉으면 낚시가 시작된다. 서버 `FishingService`가 `IceFishingZone.FishingSpot<번호>.Hole`을 얼음 구멍으로 쓰므로, 구멍 이름·구조를 바꾸면 낚시가 안 된다.

| 들어가는 것 | 모양 |
| --- | --- |
| 얼음 호수 | 가운데 큰 얼음 원판 + 눈 테두리 |
| 낚시 자리 4곳 | 얼음 구멍(아래 Blender 모양 `HoleArt`), 깨진 얼음 조각, 나무 의자, 받침대에 꽂힌 낚싯대와 줄, 빙어 두 마리가 든 양동이 |
| 울타리 | 호수를 빙 두른 나무 울타리(기둥 위 눈, 몇 개에 등불). 큰 원 쪽이 입구 |
| 입구 간판 | 입구 양쪽 기둥 + 빨간 간판 `빙어 체험 존` |
| 통나무 산장 | 호수 건너편(130도, 가운데에서 60) Blender로 만든 통나무 산장. 안에 들어갈 수 있다(아래 "통나무 산장") |
| 산장 입구 | 산장 쪽 울타리 기둥 하나를 비운 입구, 양옆 등불 기둥, 문 앞 매트까지 돌길 |
| 길·가로등 | 큰 원 둘레길에서 입구까지 길, 입구 양옆에 `MapLamps`의 가로등 복사 |

얼음 구멍 모양(`FishingSpot<번호>.HoleArt`): 깨진 얼음 테두리, 깊이감 있는 반투명 물, 빙어 세 마리, 물결, 얼음 조각. 모델은 `tools/blender/make_ice_hole.py`(→ `assets/models/map/IceHole.fbx`, 미리보기 `IceHole_preview.png`), 맵에 넣기 `tools/deploy/place_ice_holes.luau`(배포 `ICE_HOLES=build/models/IceHole.rbxm`), 움직임 `src/client/IceWater.luau`. 원래 `Hole`·`HoleRim`·`IceChunk`는 지우지 않고 감춘다(`Hole`은 낚시 코드가 자리와 찌 높이에 쓴다). 낚시 존을 다시 만들면 이 스크립트도 다시 돌린다.

1. 먼저 위 `tools/studio/walls_round.lua`로 투명벽을 세운다(작은 원 자리가 정해진다).
2. `tools/studio/ice_fishing_zone.lua`를 Command Bar에 붙여 넣고 Enter.
3. Output에 `빙어 체험 존을 만들었습니다`가 나오면 된 것이다. 결과는 `Workspace.IceFishingZone`에 들어간다.
4. 작은 원 안에 원래 있던 나무·바위는 원 밖으로 옮겨지고 Output에 이름이 나온다. 마음에 안 들면 손으로 옮긴다.
5. 저장(`Cmd + S`)하고, 실제 게임에 올리려면 Publish한다.

다시 실행하면 `IceFishingZone`을 지우고 새로 만든다. 맨 위 숫자로 크기를 바꾼다.

| 값 | 뜻 |
| --- | --- |
| `POND_RADIUS` | 얼음 호수 반지름 |
| `FENCE_RADIUS` | 울타리 반지름 (호수보다 크게) |
| `HOLE_COUNT`, `HOLE_RING` | 얼음 구멍 수, 호수 가운데에서 구멍까지 거리 |
| `GATE_HALF_ANGLE` | 울타리 입구 넓이(반쪽 각도) |
| `SIGN_TEXT` | 간판 글자 |
| `PATH_FROM`, `PATH_WIDTH` | 길이 시작하는 거리(큰 원 둘레길에 닿게), 길 폭 |

얼음 높이는 호수 자리 바닥에서 가장 높은 곳에 맞춘다(울퉁불퉁한 눈이 얼음을 뚫고 나오지 않게).

얼음(재질 `Ice`) 위에서는 플레이어가 살짝 미끄러진다(`src/client/IceSlide.luau`, 세기는 `Config.luau`의 `ICE_SLIDE_GRIP`). 얼음 위에서는 걷는 속도가 `ICE_SPEED_MULT`배로 조금 빠르다. 미끄러지게 하고 싶은 바닥은 재질을 `Ice`로 하거나 파트(또는 모델)에 속성 `Slippery` = true를 붙인다. 얼음 위로 눈 바닥이 조금 솟은 곳도 얼음으로 본다(발밑 3.5스터드 아래까지 얼음을 찾는다. 맵 눈 바닥 `SnowBase`가 호수 절반 위로 최대 3스터드쯤 솟아 있다).

### 낚싯대·찌·의자·양동이 (Blender)

`tools/blender/make_fishing_kit.py` → `assets/models/map/Fish{Rod,Bobber,Pail,Stool}.fbx` → `tools/deploy/upload_models.py` → `FISHING_KIT=build/models tools/deploy/deploy.sh --publish`. 낚싯대·찌는 `ReplicatedStorage.FishingModels`(서버가 복제), 접이식 의자 `FishStool`·빙어 양동이 `FishPail`은 낚시 자리마다 놓는다. 원래 파트 의자·양동이·꽂힌 낚싯대는 감춘다(`StoolSeat`는 앉는 자리 계산에 쓴다). 낚시 존을 다시 만들면 다시 돌린다.

### 통나무 산장 (Blender)

예전 빨간 지붕 오두막(`Hut`)을 통나무 산장 `IceFishingZone.LogCabin`으로 바꿨다(2026-12-17). 통나무를 엇갈려 쌓은 벽, 앞뒤로 긴 통나무 지붕, 박공의 팔각 창, 팔각 윗부분 문(안쪽으로 열려 있음), 굴뚝, 문 앞 빨간 줄무늬 매트.
안에는 마루, 벽난로(불꽃·불빛), 탁자와 긴 의자 둘, 깔개, 장작 더미, 천장 등이 있다.
- 긴 의자 두 개에 각각 두 명씩 앉을 수 있다. 서버가 시작할 때 `Collision.Bench` 위에 투명 `CabinSeat`를 놓고 탁자를 바라보게 한다(`src/server/FishingService.luau`의 `makeCabinSeats`, 자리 수 `CABIN_SEATS_PER_BENCH`). 의자 충돌 파트 이름을 바꾸면 앉을 수 없다.

| 무엇 | 어디 |
| --- | --- |
| 모델 만드는 스크립트 | `tools/blender/make_log_cabin.py` (치수·색을 맨 위에서 고친다) |
| 모델 파일·미리보기 | `assets/models/map/LogCabin.fbx`·`.blend`, `LogCabin_preview.png`, `LogCabin_inside.png`, 색 표 `LogCabin_colors.json` |
| 맵에 넣는 스크립트 | `tools/deploy/place_log_cabin.luau` (옛 `Hut` 지우기, 산장 놓기, 울타리 뚫기, 입구 기둥·길, 산장을 가로지르는 전구 줄 빼기) |
| 올린 모델 에셋 | `89489179922717` (2026-12-18 벽 맨 윗줄 빠진 틈 고침. 처음 올린 것은 `98370306215207`) |

- 메시는 모두 닿지 않는다(`CanCollide` 끔). 대신 `LogCabin.Collision`의 투명 파트가 바닥·벽(문 구멍은 비움)·벽난로·탁자·의자·장작을 막는다.
- 불빛: `CeilingLamp`, `FireLight`, `DoorLight` (밤에 `Weather.luau`가 밝힌다).
- `ice_fishing_zone.lua`를 다시 돌려도 `LogCabin`은 지우지 않고 그대로 옮겨 담는다. 산장 쪽 울타리 입구와 길도 같이 만든다.
- `wall_lamps.lua`는 산장을 가로지르는 전구 줄을 걸지 않는다.
- 눈송이가 산장 지붕을 뚫지 않는다(`src/client/Weather.luau`가 `Collision` 파트로 산장 자리를 잡고, 그 위로 가는 눈송이를 지붕 높이에서 없앤다. 아래 2-4).

**모양을 바꿀 때** (Claude에게 말하면 이 순서로 한다)

```bash
python3 tools/blender/make_log_cabin.py -- assets/models/map --render
```
```bash
python3 tools/deploy/upload_models.py assets/models/map build/models LogCabin
```
(다시 올릴 때는 `build/models/uploaded.json`에서 `LogCabin` 줄을 지운다.) 그 다음 `main`에서

```bash
LOG_CABIN=build/models/LogCabin.rbxm tools/deploy/deploy.sh --publish
```

Roblox는 FBX를 들일 때 가장 긴 변을 2048에 맞춰 키우므로, `place_log_cabin.luau`가 마루 폭으로 원래 스터드 크기로 되돌린다.

### 포장마차 트럭 (Blender)

울타리 밖, 입구 길(0도)과 `IceLamp5`(-49도) 사이(-36도, 가운데에서 60)에 "포장마차" 트럭(떡볶이·빙어튀김) `MapDecor.FoodTruck`을 놓는다. 판매 창이 호수 가운데를 본다.
사용자가 준 푸드트럭 그림(빨강·흰색 트럭, 파란 기와 차양, 지붕 위 큰 국수 그릇)을 떡볶이 버전으로 바꿨다.

- 지붕: 큰 떡볶이 그릇(빨간 양념, 가래떡, 어묵 꼬치, 삶은 달걀, 파, 떡을 집은 젓가락, 김), 노란 간판 `포장마차`(앞뒤)
- 판매 창: 파란 기와 차양과 기둥, 빨간 등 두 개(차양 양 끝 기둥 옆에만 짧게. 앉은 손님 시야를 가리지 않게), 전구 줄(빛나지 않는 재질), 나무 판매대
- 가게 안(사용자가 준 분식 트럭 사진처럼): 스테인리스 줄무늬 철판 벽(`DiamondPlate`)과 어두운 천장, 형광등 두 줄, 창 위 노란 메뉴 현수막(`떡볶이 빙어튀김 빙어꼬치 빙어탕 어묵`), 뒤 벽 노란 메뉴판 넷과 양념 선반, 왼쪽 뒤 음료 냉장고(유리문, 초록 병·캔)
- 조리대(창 바로 안, 판매대보다 조금 높다): 튀김기(빙어튀김), 손님 쪽으로 기운 떡볶이 철판(떡·어묵·파, 국자), 어묵 국물 통(꼬치 어묵), 빙어꼬치 굽는 판
- 판매대: 의자 앞 접시 자리는 비우고 사이에 젓가락 통 둘·휴지 상자, 왼쪽 끝 핫도그 통 / 트럭 앞 땅: 빨간 양동이에 해바라기, 엎어 쌓은 양동이
- Creator Store 음식 소품(`FoodTruck.Props`, 아래 표): 찌개 냄비, 떡볶이 그릇, 핫도그 셋, 어묵 꼬치 둘, 미트볼 꼬치 둘. 스크립트·빛·소리·파티클은 지우고 크기를 맞춰 놓는다
- 안: 주인이 서는 디딤판 / 앞: 빨간 둥근 높은 의자 세 개(`FoodSeat1~3`. 앉아서 요리하면 앞 판매대 위 `Plate` 자리에 요리 모델이 나와 먹는다)
- 빛: 차양 아래 따뜻한 빛(밝기 0.6), 가게 안 형광등 빛(0.45, 조금 차가운 흰빛). 예전에는 흰 벽에 밝은 빛(1.2·1.6)과 네온 전구라 눈부셨다
- 주인은 Blender로 만들지 않고 **Roblox NPC**다. 서버(`src/server/FoodService.luau`의 `VENDOR_LOOK`)가 게임을 시작할 때 `VendorNpcSpot`(디딤판 위, 앞이 판매 창)에 아바타 상점 아이템으로 만든 아주머니를 세운다.
  - 앞치마 `80659885550649`(Apron), 꽃무늬 블라우스 `5661266369`(클래식 셔츠), 꽃무늬 바지 `6446851629`(클래식 바지)
  - 고무장갑은 손에 끼는 아이템이 없어서 손·아래팔에 빨간 덮개 파트를 붙인다
  - 머리와 얼굴은 아바타 아이템이 아니라 머리에 붙인 파트다(`addPerm`·`addFace`). 짙은 밤색 작은 공 여러 개로 뽀글 파마를 만들고(앞머리는 눈썹 위까지만), 검은 눈·눈썹·분홍 볼·빨간 립스틱 웃는 입을 머리 앞에 붙인다. 예전에는 아바타 상점 파마머리(`76606012541286`)와 얼굴 데칼을 썼는데, 이 게임은 `StarterPlayer.AvatarJointUpgrade`가 켜져 있어 머리카락을 옮길 수 없었고 앞머리가 눈을 덮어 입만 보였다(v282·v283)
  - Roblox 기본 서 있기 동작을 반복한다. 부딪히지 않고 클릭·터치도 안 된다(주문은 판매대 앞(`VendorSpot`)에 서거나 의자에 앉으면 화면 아래에 뜨는 초록 `주문하기` 버튼)
  - 아이템을 못 받으면 맨몸 NPC라도 세운다. 모습을 바꾸려면 `VENDOR_LOOK`의 에셋 ID를 바꾼다

| 무엇 | 어디 |
| --- | --- |
| 모델 만드는 스크립트 | `tools/blender/make_food_truck.py` (간판 글꼴 `assets/fonts/BlackHanSans-Regular.ttf`) |
| 모델 파일·미리보기 | `assets/models/map/FoodTruck.fbx`·`.blend`, `FoodTruck_preview.png`, `FoodTruck_counter.png`, `FoodTruck_back.png`, 앉은 눈높이 `FoodTruck_seat.png`·`FoodTruck_seat_cam.png`, 색 표 `FoodTruck_colors.json` |
| 맵에 넣는 스크립트 | `tools/deploy/place_food_truck.luau` (트럭 놓기, 충돌 상자, `VendorSpot`, 주인 자리 `VendorNpcSpot`, 빛 둘, 철판·어묵 통·그릇 위 김, Creator Store 소품 `PROPS`) |
| Creator Store 소품 | `assets/models/store/<에셋 ID>.rbxm`: Stew `1195891917`(찌개 냄비), 떡볶이 `10868713454`(i0811i), Hotdog on a stick `92303189844731`, fish ball `5036201897`, Meatball Skewer `72922726671519` (모두 무료, 스크립트 없음) |
| 요리 모델 | `ReplicatedStorage.FoodModels` (아래 "포장마차 요리 모델") |
| 올린 모델 에셋 | 111433107570808 (2026-12-21 v282, 가게 안을 분식 트럭처럼 다시 꾸밈) / 이전 108729336420394 (v281) |

- 메시는 닿지 않는다. `FoodTruck.Collision`의 투명 상자가 짐칸·운전석·판매대를 막는다(의자·차양 기둥은 꾸미기라 막지 않는다).
- `VendorSpot`(판매대 앞 투명 파트) 가까이 가면 화면 아래에 `주문하기` 버튼이 뜨고, 서버는 여기서 `FOOD_COOK_DISTANCE` 안에서만 요리를 받는다. 이름을 바꾸면 요리가 안 된다.
- 자리를 바꾸려면 `place_food_truck.luau` 맨 위 `TRUCK_ANGLE`·`TRUCK_DIST`를 고친다. 지금 자리 둘레 16스터드 안에는 눈 무더기 하나뿐이고, 위로 지나가는 전구 줄은 없다(2026-12-20 지금 게임 플레이스로 확인).

**다시 넣는 순서** (모델을 고쳤을 때)

```bash
python3 tools/blender/make_food_truck.py -- assets/models/map --render
```
```bash
python3 tools/deploy/upload_models.py assets/models/map build/models FoodTruck
```
그 다음 `main`에서

```bash
FOOD_TRUCK=build/models/FoodTruck.rbxm tools/deploy/deploy.sh --publish
```

Roblox가 FBX 크기를 바꾸므로 `place_food_truck.luau`가 차대(`FoodTruck_Chassis`) 길이로 원래 스터드 크기를 되찾는다.

### 포장마차 요리 모델 (Blender, 텍스처)

요리하면 판매대 위에 나오는 네 요리는 `tools/blender/make_smelt_dishes.py`로 만든 텍스처 모델이다(2026-12-20, v282에 게임에 넣음).
절차적 재질(노이즈·보로노이·물결)로 칠하고 UV를 한 장에 펼쳐 Cycles로 색과 그늘(AO)을 구운 1024 텍스처 한 장을 모델 전체가 같이 쓴다.

| 요리 id | 모양 | 모델 에셋 | 텍스처 이미지 |
| --- | --- | --- | --- |
| `FriedSmelt` | 대나무 바구니·체크무늬 종이 위 튀김옷 빙어(한 입에 두 마리), 간장 종지, 레몬 | 101377640549588 | 89052202441952 |
| `SmeltSkewer` | 하얀 긴 접시, 꼬치에 꿴 양념 구이 빙어 셋(석쇠 자국·깨·쪽파) | 140023801293358 | 125126936045880 |
| `SmeltStew` | 나무 받침 위 뚝배기, 빨간 국물(기름 방울)·두부·대파·고추·쑥갓, 빙어 셋 | 73599749340248 | 98968387671058 |
| `GoldenFriedSmelt` | 금테 검은 접시, 반짝이는 황금 튀김옷 빙어 셋, 금박 | 79467628699063 | 126425640072314 |

- 모델 하나 = `Base`(그릇·곁들이) + `Bite1~3`(한 입마다 하나씩 없어지는 조각). 기준점은 그릇 바닥 가운데, 앞(-Z)이 손님 쪽
- 파일: `assets/models/food/<id>.fbx`·`.blend`·`.png`(텍스처)·`_preview.png`, 크기 표 `FoodDishes_sizes.json`
- 게임에서는 `ReplicatedStorage.FoodModels.<id>`에 있다. 없으면 서버가 단순한 모양으로 대신한다(`FoodService.luau`의 `buildSimpleFood`)

```bash
python3 tools/blender/make_smelt_dishes.py -- assets/models/food --render
python3 tools/deploy/upload_models.py assets/models/food build/models FriedSmelt SmeltSkewer SmeltStew GoldenFriedSmelt
python3 tools/deploy/upload_textures.py assets/models/food build/models FriedSmelt SmeltSkewer SmeltStew GoldenFriedSmelt
```
그 다음 `main`에서

```bash
FOOD_MODELS="FriedSmelt=build/models/FriedSmelt.rbxm SmeltSkewer=build/models/SmeltSkewer.rbxm SmeltStew=build/models/SmeltStew.rbxm GoldenFriedSmelt=build/models/GoldenFriedSmelt.rbxm" tools/deploy/deploy.sh --publish
```

먹는 동작은 음식을 누를 때마다 튼다. 팔은 애니메이션 에셋 `86685200121594`(EatBite, 2초: 접시로 뻗었다가 입으로 두 번)이고, 젓가락과 조각은 `src/client/EatAnim.luau`가 매 프레임 손·입 위치로 놓는다. 이 게임은 `AvatarJointUpgrade`가 켜져 있어 관절(Motor6D)을 코드로 돌리는 방식은 동작하지 않는다(v282).
고치려면 `tools/deploy/make_eat_animation.luau`의 `KEYS`를 바꾸고 `lune run tools/deploy/make_eat_animation.luau assets/animations/EatBite.rbxm` → `python3 tools/deploy/upload_animation.py assets/animations/EatBite.rbxm EatBite` → 나온 ID를 `src/client/EatAnim.luau`의 `EAT_ANIM_ID`에 적는다. 젓가락으로 집고 베는 때는 `EatAnim.luau`의 `T_GRAB`·`T_BITE1`·`T_BITE2`, 서버가 조각을 없애는 때는 `FoodService.luau`의 `EAT_DONE_AT`과 맞춘다.

텍스처를 바꿨으면 `build/models/textures.json`에서 그 줄을 지우고 `upload_textures.py`를 다시 돌린다(이미지는 데칼로 올린 뒤 안의 이미지 ID를 꺼내 쓴다).

### 입구 문 (Blender)

빨간 간판 문을 사용자가 준 시안의 나무 문으로 바꿨다(2026-12-22). 눈 쌓인 두 단 지붕, 입체 글자 `빙어 체험존`(앞뒤), 파란 빙어, 꼭대기 리본 화환, 등불, 전구 줄, 말린 빙어 넷, 빨간 장식판, 뜰채, 나무통. 시안의 생선 상자는 사용자 요청으로 뺐다.

| 무엇 | 값 |
| --- | --- |
| 모델 만들기 | `tools/blender/make_ice_gate.py` (도우미는 `make_market_booths.py`의 앞부분을 읽어 쓴다) |
| 모델 에셋 | 73360134754421 (`assets/models/map/IceGate.fbx`, 색·재질 `IceGate_colors.json`) |
| 맵에 넣기 | `tools/deploy/place_ice_gate.luau` (결과 `IceFishingZone.Gate`, `SCALE` 0.97) |

- 메시는 부딪히지 않고 투명 상자(`Gate.Collision`)가 막는다. 가운데 통로 약 10스터드는 비어 있다
- 문을 넣을 때 옆벽과 겹치는 울타리 끝 기둥 하나와 입구 옆 작은 얼음 블록 둘을 빼고, 펭귄·눈사람을 옆으로 옮긴다
- `ice_fishing_zone.lua`를 다시 돌리면 옛 빨간 간판이 생기므로 이 단계를 다시 한다

```bash
python3 tools/blender/make_ice_gate.py -- assets/models/map --render
python3 tools/deploy/upload_models.py assets/models/map build/models IceGate
ICE_GATE=build/models/IceGate.rbxm tools/deploy/deploy.sh --publish   # main에서
```

### 빙어 체험 존 소품 (Blender + Creator Store)

체험 존 안팎을 소품으로 꾸민다(2026-12-21 v296에 게임에 넣음). 결과는 `Workspace.IceFishingZone.Decor`에 들어가고, 넣는 스크립트는 `tools/deploy/place_ice_zone_props.luau`다(맨 위 `PLACES`에 자리·크기·방향). 자리는 다른 스크립트와 같은 각도(0도 = 입구 = 큰 원 쪽)와 거리로 적는다.

Blender로 만든 것 (`tools/blender/make_ice_zone_props.py`, 실사 비율의 로우폴리. 색마다 조각 하나에 Roblox 재질을 입힌다. 색·재질 표 `assets/models/map/IceZoneProps_colors.json`)

| 이름 | 모양 | 모델 에셋 | 놓은 곳 |
| --- | --- | --- | --- |
| `FishCrate` | 파란 플라스틱 상자에 은빛 빙어와 얼음 조각 | 110940173540982 | 낚시 자리 넷 옆 얼음 위, 산장 앞 길 왼쪽에 셋(둘은 쌓음) |
| `IceBlocks` | 눈 둔덕 위 얼음 기둥과 덩어리 | 123283012265212 | 호수 가장자리 둘(100·-112도) |
| `WoodSled` | 앞이 말린 나무 썰매, 끈, 판자 위 눈 | 75909988095936 | 산장 앞 오른쪽 |
| `DryingRack` | 나뭇가지 A자 틀과 매단 말린 빙어 여섯 | 105784066574830 | 산장 앞 왼쪽 옆 (벽과 나란히) |
| `SnowBench` | 붉은 나무 벤치, 눈이 쌓임. 앉을 수 있다(투명 `BenchSeat` 둘, 벤치 몸통은 부딪히지 않아 다가가면 앉는다) | 77460548282263 | 울타리 안 눈 테두리 셋(65·-65·165도, 호수를 봄), 모닥불 쉼터 둘 |

- 같은 스크립트로 만든 펭귄(`Penguin`)은 쓰지 않는다. 사용자가 Creator Store 펭귄으로 바꿨다
- Roblox가 FBX를 100배로 들이므로 넣는 스크립트가 색 표의 크기(`models.<이름>.size`)로 되돌린다

Creator Store 무료 모델 (스크립트 없음. 받은 파일 `assets/models/store/<에셋 ID>.rbxm`. 넣을 때 용접·소리·빛·보이지 않는 파트는 버리고, 모닥불만 불·연기를 남긴다)

| 에셋 | 이름 (만든 사람) | 놓은 곳 |
| --- | --- | --- |
| 1248547871 | 25 Days of Christmas: Day 16 - Penguin (HolidayPwner). 흰 산타 모자·빨간 목도리 | 입구 밖 오른쪽, 키 7.5. 오는 사람을 본다 (체험 존 마스코트) |
| 1428488219 | Snowman (Rlckyisms) | 입구 밖 왼쪽, 키 7 |
| 82123545 | tent mesh (Resroo). 얼음낚시 텐트 | 호수 건너편(180도)과 남쪽(-90도) 얼음 위 |
| 14312312046 | Fishing rods in holders (matejdakic1) | 건너편 텐트 옆 |
| 11646010485 | Wooden Barrel Low Poly (RenanMSV) | 산장 앞 양옆 셋 |
| 14725885274 | Stacked Logs (goodentity4568) | 산장 오른쪽 벽 옆(두 겹), 모닥불 옆 |
| 2889936178 | Camp fire (roblox_user_182806450) | 울타리 밖 남쪽(-96도) 모닥불 쉼터. 불빛 PointLight를 더한다 |
| 1389824471 | Snowy Pine Tree (Maxoso41) | 울타리와 벽 가로등 사이 넷(33·96·-64·-131도) |

- 텐트(82123545)는 옛 메시(version 1.00)라 파트 상자(7)보다 실제 모양이 훨씬 크다(약 27 x 25 x 13). 그래서 `scale`로 직접 줄이고 `lift`로 얼음 위에 올린다
- 눈사람은 원래 앞이 -X라 `yaw = -90`으로 돌린다
- 비워 둔 곳: 입구 길(순간이동 자리 입구 밖 46), 낚시 구멍 둘레, 산장 문 앞 길, 트럭 앞, 벽 가로등과 전구 줄 아래

```bash
python3 tools/blender/make_ice_zone_props.py -- assets/models/map --render
python3 tools/deploy/upload_models.py assets/models/map build/models FishCrate IceBlocks WoodSled DryingRack SnowBench
```
그 다음 `main`에서 (자리만 바꿀 때도 같다)

```bash
ICE_ZONE_PROPS=build/models tools/deploy/deploy.sh --publish
```


---

## 2-3. 투명벽 바깥 마을 (Command Bar)

광장이 벽에 갇힌 느낌이 아니라 **큰 크리스마스 마을의 중앙 광장**처럼 보이게, 투명벽(큰 원 + 빙어 체험 존 작은 원) 바깥을 Creator Store 무료 모델로 4겹 둘러싼다. 직접 만든 모델(블렌더)은 쓰지 않는다.

| 겹 | 벽 바깥 거리 | 들어가는 것 |
| --- | --- | --- |
| L1 바닥 | 약 4~15 | 눈 언덕, 눈 덮인 바위, 눈 덤불, 선물 더미 (벽이 바닥에 닿는 선을 가린다) |
| L2 거리 | 20, 26 | 가로등(불빛), 울타리, 소나무. 빙어 쪽은 장작 더미·썰매 |
| L3 건물 | 58 | 큰 원: 유럽풍 반목조 집·독일풍 집·붉은 상점, 풍차(-58도)·시계탑(-128도). 작은 원: 통나무 산장·눈 덮인 산장. 정면은 광장을 본다. 집 사이 틈엔 소나무 |
| L4 배경 | 108~240, 720~800 | 소나무 숲 여러 줄(바깥일수록 크게), 멀리 설산 10개 |

두 원이 만나는 입구 바깥 모서리(`CUSP_CLEAR`)에는 건물을 두지 않는다. 빙어 체험 존으로 가는 길목에는 아무것도 놓지 않는다.

### 실행

1. 먼저 `walls_round.lua`(투명벽)를 실행해 둔다. 이 스크립트는 `MapWalls`의 속성(`MainCenter`, `MainRadius`, `IceFishingCenter`, `IceFishingRadius`)을 읽어 자리를 잡는다.
2. `tools/studio/village_exterior.lua`를 Command Bar에 붙여 넣고 Enter. 모델 20개를 받아 오느라 10~30초 걸린다.
3. Output에 `[검수] ...` 줄(모델마다 지운 스크립트·효과·불빛 수)과 `투명벽 바깥 마을을 만들었습니다`가 나오면 된 것이다.
4. 결과는 `Workspace.MapDecor.ChristmasVillageExterior` 안 `L1_Ground`, `L2_Street`, `L3_Buildings`, `L4_Forest`에 들어간다.
5. 저장하고 Publish.

다시 실행하면 `ChristmasVillageExterior`만 지우고 새로 만든다(겹치지 않는다). 다른 맵 오브젝트는 건드리지 않는다. 단, `RECOLOR_BASEPLATE = true`면 `Workspace.Baseplate.Baseplate`를 눈색(Snow)으로 바꾸고 원래 색은 속성 `OriginalColor`에 남긴다.

| 값 | 뜻 |
| --- | --- |
| `SEED` | 바꾸면 나무·바위 위치가 달라진다 (같은 값이면 늘 같은 배치) |
| `RECOLOR_BASEPLATE` | 맵 끝 회색 바닥을 눈색으로 |
| `REMOVE_OLD_ROCKS` | 예전부터 맵에 있던 바위(이름에 `rock`이 든 것)를 `ServerStorage.RemovedMapRocks`로 옮긴다. 지우지 않으므로 되돌릴 때 다시 Workspace로 끌어 놓는다(원래 위치는 속성 `OriginalParent`) |
| `REMOVE_OLD_OUTSIDE` | 예전에 벽 바깥에 직접 넣어 둔 장식(큰 빙산 `Model`, 유럽풍 집, `naturedeco`의 나무 등)을 `ServerStorage.RemovedMapDecor`로 옮긴다. 게임에 쓰는 폴더(`MapWalls`, `MapPaths`, `MapLamps`, `PlotSpots`, `PlotSpotPads`, `IceFishingZone`, `MapDecor`, `Baseplate`, `TreeTemplate`, `SpawnLocation`)와 벽 안 물체는 남긴다. 되돌릴 때는 다시 Workspace로 끌어 놓는다(원래 위치는 속성 `OriginalParent`) |
| `CUSP_CLEAR` | 입구 모서리에서 건물을 비우는 거리. 그 자리(예전 큰 바위 자리)는 소나무·눈 덤불로 채운다 |
| `FOREST_ROWS` | 숲 줄 수(최대 6). 휴대폰이 무거우면 4 (숲 나무 682 → 477) |
| `A` 표 | 쓰는 모델 ID, 정면 축(`front`), 크기(`scale`), 남길 불빛 수(`lights`) |
| `LANDMARKS` | 풍차·시계탑 각도 |

### 넣을 때 하는 검수 (스크립트가 자동으로)

- Script·LocalScript·ModuleScript는 **전부** 지운다(쓸모 있어 보여도). 2025~2026년 무료 모델 상당수에 `TextureConfiguration`, `CoreSkyboxSystem`, `LightConfig` 같은 이름으로 위장한 백도어가 들어 있다.
- 파티클·연기·불·반짝이·소리·빔·트레일, Humanoid, ClickDetector, ProximityPrompt, Tool, 물리 제약(Constraint·BodyMover)도 지운다.
- 불빛은 모델마다 `lights` 수만 남기고 그림자 끔, 범위 최대 18(크기 키우면 24).
- 모든 파트: `Anchored` 켬, `CanCollide`·`CanTouch`·`CanQuery` 끔, `Locked` 켬.
- 모델 바닥을 땅 높이에 맞추고, 정면이 광장을 보게 돌린다.

2026-12-17 실행 결과: 지운 스크립트(모델 하나 기준) houseGerman 2, houseTimber 2, houseTall 2, houseMedieval 2, cabinLog 3, cabinSnow 3, gifts 2, pineLarge 6. 나머지 12개는 0개. 배치 후 마을 안 스크립트 0, 고정 안 된 파트 0, 충돌·터치·쿼리 켜진 파트 0, 불빛 37개, 파트 17,503개.

### 쓴 모델 (Creator Store, 실제로 받아서 확인한 ID)

주소는 `https://create.roblox.com/store/asset/<ID>`.

| 키 | ID | 이름 (스토어 표기) | 만든 사람 | 쓰는 곳 |
| --- | --- | --- | --- | --- |
| houseTimber | 135724387578473 | Medieval House Armor Village Knights Castle | PrismMiner82504 | L3 반목조 연립 |
| houseTall | 110116692194607 | Medieval House 2 Stone Cottage Village Build Pack | Silv3rInPho3nixl | L3 반목조 3층 |
| houseGerman | 116646893069812 | German Haus Germany Flag Deutschland | GhostStorm9486 | L3 독일풍 목조 |
| houseMedieval | 98893909113449 | [FREE] Medieval house 1 (By Matt) | RiderEpicAqua52 | L3 |
| shop | 8252600452 | Adopt Me Christmas Shop | maquito_2012 | L3 붉은 상점 |
| cabinLog | 124566818623975 | Winter House 2 Christmas Snowflake Snowman | XzGh0stPXFusi0nqzX16 | L3 빙어 쪽 산장 |
| cabinSnow | 131892977257526 | Winter house 1 Snowflake Christmas Frost Winter | XzHunterPVPixelatedI | L3 빙어 쪽 산장 |
| windmill | 895471822 | Windmill | Vindinction | L3 랜드마크 |
| clockTower | 7022675655 | Medieval clock tower | BattleBrada | L3 랜드마크 |
| pine | 8923797125 | Snowy Pine Tree | zaragosa126 | L2·L3·L4 |
| pineLarge | 80528888387639 | Winter Tree Large Christmas Decorations Pack Snow | LavaHBNinjaMBBear194 | L4 |
| rock | 136263529375244 | Snowy Rock | cube3D (그룹) | L1 |
| snowMound | 15353654638 | smooth mountain of snow | seG1as | L1 |
| snowBush | 8569105130 | Snow Bush | Mehdiw8 | L1 |
| gifts | 88236659444785 | pile of gifts | RobloxComedy4Fun | L1 |
| lamp | 14984686584 | Street lamp | eridid2 | L2 |
| fence | 15813914465 | Snowy fence | leonpoene | L2 |
| firewood | 13032691488 | Prop Firewood Log Holder Shelf Logs | realOmlet | L2 빙어 쪽 |
| sled | 87203767962342 | Snow Sled | cube3D (그룹) | L2 빙어 쪽 |
| mountain | 15173362991 | Low Poly Mountain | ItzRoVoider | L4 설산 |

`shop`은 이름에 다른 게임(Adopt Me) 이름이 들어간 팬 제작 모델이다. 걱정되면 `A` 표에서 다른 상점 모델로 바꾸거나, 스크립트의 마을 순서(`villageCycle`)에서 `shop`을 빼면 된다.

### 손으로 바꾸기

- 모델 하나를 바꾸려면 `A` 표의 `id`만 바꾸고 다시 실행한다. 정면이 엇나가면 `front`(`+Z`/`-Z`/`+X`/`-X`), 크기가 안 맞으면 `scale`을 고친다.
- `game:GetObjects`가 실패한 모델은 Output에 `불러오지 못했습니다`로 나오고 건너뛴다. 그 모델은 Toolbox에서 직접 넣고 `tools/studio/clean_selection.lua`로 검수한 뒤 원하는 폴더로 옮긴다.
- 한두 채만 옮기고 싶으면 직접 옮겨도 되지만, 다시 실행하면 원래 자리로 돌아간다.

### 성능 (휴대폰)

- 파트 17,503개. 메시 종류는 기존 장식까지 합쳐 59개뿐이라 같은 메시를 되풀이해 쓰고 메모리는 크지 않다.
- 삼각형은 대략 150만 개이고 그중 약 88만 개가 소나무다. 멀리 있는 메시는 Roblox가 자동으로 낮춰 그리지만(RenderFidelity Automatic), 저사양 폰에서 끊기면 `FOREST_ROWS = 4`로 줄인다.
- 그림자 켜진 불빛 0개, 불빛 37개(범위 18 이하).
- 모든 파트가 고정이고 충돌이 꺼져 있어 물리 계산은 없다.

---

## 2-4. 하늘(낮·노을·저녁·밤)과 눈

코드가 정하므로 Studio에서 따로 만들 것은 없다.

- 하늘은 **낮 → 노을 → 저녁 → 밤 → 저녁 → 노을 → 낮**을 계속 왔다갔다한다. 저녁이 가장 길다. 머무는 시간은 `Config.luau`의 `SKY_DAY_SECONDS`·`SKY_SUNSET_SECONDS`·`SKY_EVENING_SECONDS`·`SKY_NIGHT_SECONDS`, 넘어가는 시간은 `SKY_CHANGE_SECONDS`.
- 단계별 색(시각, 햇빛 세기, 그늘 색, Atmosphere 색)은 `src/client/Weather.luau`의 `SKY_LOOKS`에서 고친다. 밤에는 `MapLamps`·`MapDecor`·`IceFishingZone` 안 불빛이 `lamp` 배수만큼 밝아진다.
- 눈은 서버가 정한 때에 모두의 화면에서 같이 내린다. 간격은 `SNOW_CLEAR_SECONDS`, 내리는 시간은 `SNOW_FALL_SECONDS`, 양은 `SNOW_RATE`. 눈송이는 각자 카메라 위에서만 만들어져 맵 크기와 상관없다. 눈송이는 무엇에도 부딪히지 않으므로, 눈 판을 8x8 칸으로 나눠 빙어 체험 존 통나무 산장(`IceFishingZone.LogCabin`) 쪽으로 날아갈 수 있는 칸의 눈송이는 지붕 꼭대기 높이에서 사라지게 한다. 그래서 산장 안에는 눈이 안 들어오고, 안에서 내다봐도 바깥 눈은 계속 내린다(`src/client/Weather.luau`의 `SNOW_GRID`·`SHELTER_*`·`SNOW_DRIFT_*`). 산장 근처 바람 위쪽(-X, -Z 쪽 약 40스터드 안)의 눈송이도 지붕 높이에서 사라진다. 다른 건물도 막고 싶으면 그 모델이나 투명 파트에 속성 `NoSnow` = true를 붙인다(그 상자 위에서 눈송이가 사라진다).
- Studio의 `Lighting`을 직접 맞추며 보고 싶으면 `SKY_CYCLE_ENABLED = false`로 잠시 끈다(눈은 `SNOW_ENABLED`). 켜져 있으면 Lighting의 시각·밝기·그늘 색·Atmosphere 값은 Play 중에 코드가 덮어쓴다. Sky(하늘 그림)·Bloom·SunRays는 건드리지 않으므로 Creator Store 하늘 그림을 `Lighting`에 넣어도 그대로 쓰인다.

---

## 2-5. 투명벽 안쪽 가로등 · 꼬마전구 · 별 기둥 불빛 (Command Bar)

맵이 어두울 때 쓴다. `tools/studio/wall_lamps.lua`를 Command Bar에 붙여 넣고 실행한다. 투명벽(`walls_round`)과 빙어 체험 존(`ice_fishing_zone`)을 만든 다음에 돌린다.

- `Workspace.MapLamps.LampPost1`(맵에 있는 가로등)을 복사해 **투명벽 안쪽 둘레**에 40스터드 간격으로 세운다. 큰 원 28자리, 빙어 체험 존 원 11자리이고, 두 원이 만나는 목(입구 길)은 비운다(지금 맵에서 36개).
- 길·트리 자리·빙어 체험 존 물건·가운데 꾸밈·기존 가로등과 겹치면 둘레를 따라 조금 비켜 세우고, 자리가 없으면 건너뛴다.
- 이웃한 가로등끼리 **꼬마전구 줄**(전선 + 흰색 Neon 전구)로 잇는다. 목을 가로지르는 줄은 만들지 않는다.
- 가운데 `StarPole`의 별(`_GlowGold`)과 금색 띠(`_Gold`)를 Neon으로 빛나게 하고 불빛(`StarGlow`, PointLight)을 단다. 나머지는 색 그림(텍스처)이 있으므로 건드리지 않는다.
- 결과는 `Workspace.MapDecor.WallLamps`에 모인다. 다시 실행하면 이 폴더를 지우고 새로 만든다(별 기둥 불빛도 하나만 남는다). `MapDecor` 안이라 밤에는 `Weather`가 불빛을 더 밝게 한다.
- 간격·벽에서 들어오는 거리·전구 색은 스크립트 위쪽 설정(`SPACING`, `INSET`, `BULB_COLORS`)에서, 별 밝기는 `STAR_LIGHT_RANGE`·`STAR_LIGHT_BRIGHTNESS`에서 고친다.
- 파트 약 1,100개, 불빛 36개(가로등마다 원래 있던 SurfaceLight). 모두 고정이고 충돌이 꺼져 있다.

## 2-6. 광장 마켓 부스 (Blender, 세 종류 18개)

> 옛 부스 기록이다. 지금 부스는 아래쪽 "2-6. 광장 마켓 부스 (Blender, 네 개)"를 본다.

광장 둘레 세 갈래 길 사이 눈밭에 크리스마스 마켓 부스를 세운다(2026-12-17, 룰렛 부스는 12-18에 안을 슬롯머신으로 바꿈, 12-18에 광장 돌바닥에서 눈밭으로 옮기고 18개로 늘림). 시안은 "크리스마스 마켓 부스 리디자인" 컨셉보드다: 눈 쌓인 둥근 지붕, 물결 자락 줄무늬 차양, 가랜드 + 전구, 기둥 등불, 계산대 걸개, 입체 간판. **룰렛 부스는 계산대(앞 판자·걸개·가랜드)가 없어 앞이 열려 있고, 안에 슬롯머신이 있어 들어가서 돌릴 수 있다.**

| 부스 | 색 | 안에 놓인 것 |
| --- | --- | --- |
| 룰렛 부스 `BoothRoulette` | 빨강·하양 차양, 계산대 없음 | 뒷벽 앞에 크리스마스 슬롯머신(`SlotMachine.blend`, `tools/blender/make_slot_machine.py`, 0.97배로 지붕 밑에 맞춤). 양옆 바닥 선물, 부스 밖 선물 더미, 진저브레드·하트 쿠키·방울, 뒷벽 화환 |
| 물약 부스 `BoothPotion` | 초록·하양 차양, 초록 판자 | 뒷벽 선반 두 단의 물약병(빛나는 물약 + 유리 + 코르크), 병이 든 나무 상자 둘, 가운데 큰 병, 자루, 매단 별·눈송이 |
| 업그레이드 부스 `BoothUpgrade` | 초록·하양·빨강 차양, 나무 판자 | 책·톱니바퀴·금 별 선반, 두루마리, 보물상자, 액자 별, 책 더미, 망치, 매단 별 |

- **간판 글자는 3D 메시다** (SurfaceGui·BillboardGui·TextLabel·텍스처를 쓰지 않는다). Blender 글자 물체를 두께 있게 밀어낸 뒤 메시로 바꿨다. 크림색 앞면 아래에 조금 더 굵은 진한 색 테두리 층을 깔아 시안처럼 테두리 있는 글자로 보인다. 글꼴은 `assets/fonts/BlackHanSans-Regular.ttf` (SIL OFL, 라이선스 `assets/fonts/BlackHanSans-OFL.txt`).
- 자리: 세 갈래 길(약 2도·122도·-117도) 사이 **눈밭 세 칸**(`S1` 2~122도, `S2` 122~243도, `S3` -117~2도)마다 **물약·룰렛·업그레이드** 세 자리를 각도 30도 간격으로 나란히 둔다(`S1` 33·63·93도, `S2` 153·183·213도, `S3` -87·-57·-27도). 별 기둥에서 가로등(거리 85, 18도부터 30도마다)으로 늘어진 전구 줄 사이 각도라 줄 밑을 피한다.
- **자리마다 같은 부스 두 개를 등을 맞대고** 세운다(1배, 원래 크기): `Booth<종류><칸>Plaza`(예: `BoothPotionS1Plaza`)는 별 기둥(광장)을, `Booth<종류><칸>Tree`는 바깥 트리 자리 쪽을 본다. 그래서 광장에서도 바깥 둘레길에서도 부스 앞면이 보인다. 모두 3칸 x 3자리 x 2개 = 18개.
- 맞댄 뒷벽이 별 기둥에서 64, 부스 앞(룰렛 밖 선물 포함)은 약 54.5~73.5 (광장 끝 30, 가로등 85, 둘레 길 87 사이 눈 바닥). 바닥 높이는 Baseplate 윗면(눈밭이라 보도블럭 없음). `S2`의 첫 자리(153도)는 150~167도 거리 31~50의 장식 탁자·트리보다 바깥이다. 거리·각도·배율은 `place_market_booths.luau`의 `DIST`·`SECTORS`·`STEP`·`SCALE`.
- 등을 맞댄 모습 미리보기: `assets/models/map/MarketBooths_pair.png`
- 높이는 간판 꼭대기까지 약 18.3.
- 메시는 모두 닿지 않는다(`CanCollide` 끔). 대신 `LogCabin.Collision`의 투명 파트가 바닥·벽(문 구멍은 비움)·벽난로·탁자·의자·장작을 막는다.
- 불빛: `CeilingLamp`, `FireLight`, `DoorLight` (밤에 `Weather.luau`가 밝힌다).
- `ice_fishing_zone.lua`를 다시 돌려도 `LogCabin`은 지우지 않고 그대로 옮겨 담는다. 산장 쪽 울타리 입구와 길도 같이 만든다.
- `wall_lamps.lua`는 산장을 가로지르는 전구 줄을 걸지 않는다.
- 눈송이가 산장 지붕을 뚫지 않는다(`src/client/Weather.luau`가 `Collision` 파트로 산장 자리를 잡고, 그 위로 가는 눈송이를 지붕 높이에서 없앤다. 아래 2-4).

**모양을 바꿀 때** (Claude에게 말하면 이 순서로 한다)

```bash
python3 tools/blender/make_log_cabin.py -- assets/models/map --render
```
```bash
python3 tools/deploy/upload_models.py assets/models/map build/models LogCabin
```
(다시 올릴 때는 `build/models/uploaded.json`에서 `LogCabin` 줄을 지운다.) 그 다음 `main`에서

```bash
LOG_CABIN=build/models/LogCabin.rbxm tools/deploy/deploy.sh --publish
```

Roblox는 FBX를 들일 때 가장 긴 변을 2048에 맞춰 키우므로, `place_log_cabin.luau`가 마루 폭으로 원래 스터드 크기로 되돌린다.

---

## 2-3. 투명벽 바깥 마을 (Command Bar)

광장이 벽에 갇힌 느낌이 아니라 **큰 크리스마스 마을의 중앙 광장**처럼 보이게, 투명벽(큰 원 + 빙어 체험 존 작은 원) 바깥을 Creator Store 무료 모델로 4겹 둘러싼다. 직접 만든 모델(블렌더)은 쓰지 않는다.

| 겹 | 벽 바깥 거리 | 들어가는 것 |
| --- | --- | --- |
| L1 바닥 | 약 4~15 | 눈 언덕, 눈 덮인 바위, 눈 덤불, 선물 더미 (벽이 바닥에 닿는 선을 가린다) |
| L2 거리 | 20, 26 | 가로등(불빛), 울타리, 소나무. 빙어 쪽은 장작 더미·썰매 |
| L3 건물 | 58 | 큰 원: 유럽풍 반목조 집·독일풍 집·붉은 상점, 풍차(-58도)·시계탑(-128도). 작은 원: 통나무 산장·눈 덮인 산장. 정면은 광장을 본다. 집 사이 틈엔 소나무 |
| L4 배경 | 108~240, 720~800 | 소나무 숲 여러 줄(바깥일수록 크게), 멀리 설산 10개 |

두 원이 만나는 입구 바깥 모서리(`CUSP_CLEAR`)에는 건물을 두지 않는다. 빙어 체험 존으로 가는 길목에는 아무것도 놓지 않는다.

### 실행

1. 먼저 `walls_round.lua`(투명벽)를 실행해 둔다. 이 스크립트는 `MapWalls`의 속성(`MainCenter`, `MainRadius`, `IceFishingCenter`, `IceFishingRadius`)을 읽어 자리를 잡는다.
2. `tools/studio/village_exterior.lua`를 Command Bar에 붙여 넣고 Enter. 모델 20개를 받아 오느라 10~30초 걸린다.
3. Output에 `[검수] ...` 줄(모델마다 지운 스크립트·효과·불빛 수)과 `투명벽 바깥 마을을 만들었습니다`가 나오면 된 것이다.
4. 결과는 `Workspace.MapDecor.ChristmasVillageExterior` 안 `L1_Ground`, `L2_Street`, `L3_Buildings`, `L4_Forest`에 들어간다.
5. 저장하고 Publish.

다시 실행하면 `ChristmasVillageExterior`만 지우고 새로 만든다(겹치지 않는다). 다른 맵 오브젝트는 건드리지 않는다. 단, `RECOLOR_BASEPLATE = true`면 `Workspace.Baseplate.Baseplate`를 눈색(Snow)으로 바꾸고 원래 색은 속성 `OriginalColor`에 남긴다.

| 값 | 뜻 |
| --- | --- |
| `SEED` | 바꾸면 나무·바위 위치가 달라진다 (같은 값이면 늘 같은 배치) |
| `RECOLOR_BASEPLATE` | 맵 끝 회색 바닥을 눈색으로 |
| `REMOVE_OLD_ROCKS` | 예전부터 맵에 있던 바위(이름에 `rock`이 든 것)를 `ServerStorage.RemovedMapRocks`로 옮긴다. 지우지 않으므로 되돌릴 때 다시 Workspace로 끌어 놓는다(원래 위치는 속성 `OriginalParent`) |
| `REMOVE_OLD_OUTSIDE` | 예전에 벽 바깥에 직접 넣어 둔 장식(큰 빙산 `Model`, 유럽풍 집, `naturedeco`의 나무 등)을 `ServerStorage.RemovedMapDecor`로 옮긴다. 게임에 쓰는 폴더(`MapWalls`, `MapPaths`, `MapLamps`, `PlotSpots`, `PlotSpotPads`, `IceFishingZone`, `MapDecor`, `Baseplate`, `TreeTemplate`, `SpawnLocation`)와 벽 안 물체는 남긴다. 되돌릴 때는 다시 Workspace로 끌어 놓는다(원래 위치는 속성 `OriginalParent`) |
| `CUSP_CLEAR` | 입구 모서리에서 건물을 비우는 거리. 그 자리(예전 큰 바위 자리)는 소나무·눈 덤불로 채운다 |
| `FOREST_ROWS` | 숲 줄 수(최대 6). 휴대폰이 무거우면 4 (숲 나무 682 → 477) |
| `A` 표 | 쓰는 모델 ID, 정면 축(`front`), 크기(`scale`), 남길 불빛 수(`lights`) |
| `LANDMARKS` | 풍차·시계탑 각도 |

### 넣을 때 하는 검수 (스크립트가 자동으로)

- Script·LocalScript·ModuleScript는 **전부** 지운다(쓸모 있어 보여도). 2025~2026년 무료 모델 상당수에 `TextureConfiguration`, `CoreSkyboxSystem`, `LightConfig` 같은 이름으로 위장한 백도어가 들어 있다.
- 파티클·연기·불·반짝이·소리·빔·트레일, Humanoid, ClickDetector, ProximityPrompt, Tool, 물리 제약(Constraint·BodyMover)도 지운다.
- 불빛은 모델마다 `lights` 수만 남기고 그림자 끔, 범위 최대 18(크기 키우면 24).
- 모든 파트: `Anchored` 켬, `CanCollide`·`CanTouch`·`CanQuery` 끔, `Locked` 켬.
- 모델 바닥을 땅 높이에 맞추고, 정면이 광장을 보게 돌린다.

2026-12-17 실행 결과: 지운 스크립트(모델 하나 기준) houseGerman 2, houseTimber 2, houseTall 2, houseMedieval 2, cabinLog 3, cabinSnow 3, gifts 2, pineLarge 6. 나머지 12개는 0개. 배치 후 마을 안 스크립트 0, 고정 안 된 파트 0, 충돌·터치·쿼리 켜진 파트 0, 불빛 37개, 파트 17,503개.

### 쓴 모델 (Creator Store, 실제로 받아서 확인한 ID)

주소는 `https://create.roblox.com/store/asset/<ID>`.

| 키 | ID | 이름 (스토어 표기) | 만든 사람 | 쓰는 곳 |
| --- | --- | --- | --- | --- |
| houseTimber | 135724387578473 | Medieval House Armor Village Knights Castle | PrismMiner82504 | L3 반목조 연립 |
| houseTall | 110116692194607 | Medieval House 2 Stone Cottage Village Build Pack | Silv3rInPho3nixl | L3 반목조 3층 |
| houseGerman | 116646893069812 | German Haus Germany Flag Deutschland | GhostStorm9486 | L3 독일풍 목조 |
| houseMedieval | 98893909113449 | [FREE] Medieval house 1 (By Matt) | RiderEpicAqua52 | L3 |
| shop | 8252600452 | Adopt Me Christmas Shop | maquito_2012 | L3 붉은 상점 |
| cabinLog | 124566818623975 | Winter House 2 Christmas Snowflake Snowman | XzGh0stPXFusi0nqzX16 | L3 빙어 쪽 산장 |
| cabinSnow | 131892977257526 | Winter house 1 Snowflake Christmas Frost Winter | XzHunterPVPixelatedI | L3 빙어 쪽 산장 |
| windmill | 895471822 | Windmill | Vindinction | L3 랜드마크 |
| clockTower | 7022675655 | Medieval clock tower | BattleBrada | L3 랜드마크 |
| pine | 8923797125 | Snowy Pine Tree | zaragosa126 | L2·L3·L4 |
| pineLarge | 80528888387639 | Winter Tree Large Christmas Decorations Pack Snow | LavaHBNinjaMBBear194 | L4 |
| rock | 136263529375244 | Snowy Rock | cube3D (그룹) | L1 |
| snowMound | 15353654638 | smooth mountain of snow | seG1as | L1 |
| snowBush | 8569105130 | Snow Bush | Mehdiw8 | L1 |
| gifts | 88236659444785 | pile of gifts | RobloxComedy4Fun | L1 |
| lamp | 14984686584 | Street lamp | eridid2 | L2 |
| fence | 15813914465 | Snowy fence | leonpoene | L2 |
| firewood | 13032691488 | Prop Firewood Log Holder Shelf Logs | realOmlet | L2 빙어 쪽 |
| sled | 87203767962342 | Snow Sled | cube3D (그룹) | L2 빙어 쪽 |
| mountain | 15173362991 | Low Poly Mountain | ItzRoVoider | L4 설산 |

`shop`은 이름에 다른 게임(Adopt Me) 이름이 들어간 팬 제작 모델이다. 걱정되면 `A` 표에서 다른 상점 모델로 바꾸거나, 스크립트의 마을 순서(`villageCycle`)에서 `shop`을 빼면 된다.

### 손으로 바꾸기

- 모델 하나를 바꾸려면 `A` 표의 `id`만 바꾸고 다시 실행한다. 정면이 엇나가면 `front`(`+Z`/`-Z`/`+X`/`-X`), 크기가 안 맞으면 `scale`을 고친다.
- `game:GetObjects`가 실패한 모델은 Output에 `불러오지 못했습니다`로 나오고 건너뛴다. 그 모델은 Toolbox에서 직접 넣고 `tools/studio/clean_selection.lua`로 검수한 뒤 원하는 폴더로 옮긴다.
- 한두 채만 옮기고 싶으면 직접 옮겨도 되지만, 다시 실행하면 원래 자리로 돌아간다.

### 성능 (휴대폰)

- 파트 17,503개. 메시 종류는 기존 장식까지 합쳐 59개뿐이라 같은 메시를 되풀이해 쓰고 메모리는 크지 않다.
- 삼각형은 대략 150만 개이고 그중 약 88만 개가 소나무다. 멀리 있는 메시는 Roblox가 자동으로 낮춰 그리지만(RenderFidelity Automatic), 저사양 폰에서 끊기면 `FOREST_ROWS = 4`로 줄인다.
- 그림자 켜진 불빛 0개, 불빛 37개(범위 18 이하).
- 모든 파트가 고정이고 충돌이 꺼져 있어 물리 계산은 없다.

---

## 2-4. 하늘(낮·노을·저녁·밤)과 눈

코드가 정하므로 Studio에서 따로 만들 것은 없다.

- 하늘은 **낮 → 노을 → 저녁 → 밤 → 저녁 → 노을 → 낮**을 계속 왔다갔다한다. 저녁이 가장 길다. 머무는 시간은 `Config.luau`의 `SKY_DAY_SECONDS`·`SKY_SUNSET_SECONDS`·`SKY_EVENING_SECONDS`·`SKY_NIGHT_SECONDS`, 넘어가는 시간은 `SKY_CHANGE_SECONDS`.
- 단계별 색(시각, 햇빛 세기, 그늘 색, Atmosphere 색)은 `src/client/Weather.luau`의 `SKY_LOOKS`에서 고친다. 밤에는 `MapLamps`·`MapDecor`·`IceFishingZone` 안 불빛이 `lamp` 배수만큼 밝아진다.
- 눈은 서버가 정한 때에 모두의 화면에서 같이 내린다. 간격은 `SNOW_CLEAR_SECONDS`, 내리는 시간은 `SNOW_FALL_SECONDS`, 양은 `SNOW_RATE`. 눈송이는 각자 카메라 위에서만 만들어져 맵 크기와 상관없다. 눈송이는 무엇에도 부딪히지 않으므로, 눈 판을 8x8 칸으로 나눠 빙어 체험 존 통나무 산장(`IceFishingZone.LogCabin`) 쪽으로 날아갈 수 있는 칸의 눈송이는 지붕 꼭대기 높이에서 사라지게 한다. 그래서 산장 안에는 눈이 안 들어오고, 안에서 내다봐도 바깥 눈은 계속 내린다(`src/client/Weather.luau`의 `SNOW_GRID`·`SHELTER_*`·`SNOW_DRIFT_*`). 산장 근처 바람 위쪽(-X, -Z 쪽 약 40스터드 안)의 눈송이도 지붕 높이에서 사라진다. 다른 건물도 막고 싶으면 그 모델이나 투명 파트에 속성 `NoSnow` = true를 붙인다(그 상자 위에서 눈송이가 사라진다).
- Studio의 `Lighting`을 직접 맞추며 보고 싶으면 `SKY_CYCLE_ENABLED = false`로 잠시 끈다(눈은 `SNOW_ENABLED`). 켜져 있으면 Lighting의 시각·밝기·그늘 색·Atmosphere 값은 Play 중에 코드가 덮어쓴다. Sky(하늘 그림)·Bloom·SunRays는 건드리지 않으므로 Creator Store 하늘 그림을 `Lighting`에 넣어도 그대로 쓰인다.

---

## 2-5. 투명벽 안쪽 가로등 · 꼬마전구 · 별 기둥 불빛 (Command Bar)

맵이 어두울 때 쓴다. `tools/studio/wall_lamps.lua`를 Command Bar에 붙여 넣고 실행한다. 투명벽(`walls_round`)과 빙어 체험 존(`ice_fishing_zone`)을 만든 다음에 돌린다.

- `Workspace.MapLamps.LampPost1`(맵에 있는 가로등)을 복사해 **투명벽 안쪽 둘레**에 40스터드 간격으로 세운다. 큰 원 28자리, 빙어 체험 존 원 11자리이고, 두 원이 만나는 목(입구 길)은 비운다(지금 맵에서 36개).
- 길·트리 자리·빙어 체험 존 물건·가운데 꾸밈·기존 가로등과 겹치면 둘레를 따라 조금 비켜 세우고, 자리가 없으면 건너뛴다.
- 이웃한 가로등끼리 **꼬마전구 줄**(전선 + 흰색 Neon 전구)로 잇는다. 목을 가로지르는 줄은 만들지 않는다.
- 가운데 `StarPole`의 별(`_GlowGold`)과 금색 띠(`_Gold`)를 Neon으로 빛나게 하고 불빛(`StarGlow`, PointLight)을 단다. 나머지는 색 그림(텍스처)이 있으므로 건드리지 않는다.
- 결과는 `Workspace.MapDecor.WallLamps`에 모인다. 다시 실행하면 이 폴더를 지우고 새로 만든다(별 기둥 불빛도 하나만 남는다). `MapDecor` 안이라 밤에는 `Weather`가 불빛을 더 밝게 한다.
- 간격·벽에서 들어오는 거리·전구 색은 스크립트 위쪽 설정(`SPACING`, `INSET`, `BULB_COLORS`)에서, 별 밝기는 `STAR_LIGHT_RANGE`·`STAR_LIGHT_BRIGHTNESS`에서 고친다.
- 파트 약 1,100개, 불빛 36개(가로등마다 원래 있던 SurfaceLight). 모두 고정이고 충돌이 꺼져 있다.

## 2-6. 광장 마켓 부스 (Blender, 네 개: 룰렛·트리효과·물약·업그레이드)

2026-12-22에 옛 부스 18개(세 종류를 등 맞대 두 개씩)를 **앞뒤 양면 부스 네 개**로 바꿨다. 부스 하나가 앞(간판·차양)은 광장을, 뒤(같은 간판)는 바깥 트리 자리 쪽을 봐서 양쪽에서 다 보인다. 안에 들어갔을 때 카메라가 지붕에 가려 얼굴이 안 보이지 않게 처마를 13(온실은 12)으로 높였다.

부스마다 **테마 장식이 다르다** (앞뒤는 같은 테마지만 좌우·소품을 바꿔 똑같아 보이지 않는다):

| 부스 | 구역·자리 | 크기(장식 포함) | 테마와 장식 |
| --- | --- | --- | --- |
| 룰렛 부스 `Booth2Roulette` | 가 구역(2~122도 길 사이), 62도, 별 기둥에서 58 | 38 x 21, 높이 20.3 | 카지노·카니발: 지붕선 마키 전구(금 테 + 큰 전구), 간판 옆 큰 주사위, 보 밑 트럼프 카드·주사위·금 별, 입구 금 기둥 + 빨간 벨벳 줄, 큰 카드·주사위 더미·보물상자·금화 더미·풍선. 안에 슬롯머신 여섯 대(원래 `SlotMachine.blend`, 0.7배, 면 수 40%): 세 대는 광장, 세 대는 트리 쪽을 보고 등을 맞댐. 슬롯머신마다 앞에 **앉을 수 있는 의자**(`SlotChair`, Seat, 앞면에서 2.4) |
| 트리효과 부스 `Booth2TreeFx` | 나 구역(122~243도), 200도, 59 | 35 x 18, 높이 17.8 | 겨울 정원 유리 온실(앞뒤 입구): 가운데 큰 트리와 마법진, 양 날개에 딸기 러그·낙엽·잔디밭·벼락 트리·불 트리·컨페티 트리. 밖에 눈사람, 작은 가로등, 포인세티아 화단, 썰매, 새집, 화분 트리 |
| 물약 부스 `Booth2Potion` | 다 구역(-117~2도), -80도, 60 | 35 x 15, 높이 19.2 | 마녀 상점: 보라·파랑 수정 방울 가랜드, 간판 옆 초승달과 별, 보 밑 물약병·달·약초·별·수정, 기둥에 병 등불, 가마솥, 버섯, 수정 덩어리, 빗자루, 부엉이, 마법책 더미와 촛불 |
| 업그레이드 부스 `Booth2Upgrade` | 다 구역, -36도, 60 | 35 x 15, 높이 19.2 | 엘프 공방: 빨간 열매·나무 별 가랜드, 간판 옆 큰 톱니바퀴, 보 밑 종·톱니·사탕지팡이·진저브레드, 기둥 양말, 호두까기 인형, 나무통, 상자, 손수레, 공구판, 모루, 트로피 |

- 자리는 `tools/deploy/place_market_booths2.luau`의 `BOOTHS`(각도·거리).
- **별 기둥 전구 줄**(`MapLamps.Strings`)보다 부스가 높으므로, 부스를 지나는 줄(지금 다섯 개: String2·3·6·7·11)은 같은 스크립트가 **부스 앞뒤 지붕 처마 끝에 묶는다**: 별 기둥에서 앞 처마까지, 뒤 처마에서 가로등까지 두 토막으로 처지게 하고, 부스 위를 지나던 전선·전구는 `ServerStorage.RemovedByBooths.Strings`로 옮긴다. 묶는 자리는 스크립트 맨 아래 `TIE`(처마 앞뒤 거리·높이). 줄 양 끝은 줄 속성 `EndA`·`EndB`, 전선·전구의 줄 위 자리는 속성 `T0`·`T1`·`T`에 적어 두어 여러 번 돌려도 같다. (2026-12-22까지는 부스 위로 들어 올렸는데, 게임에서 줄이 꺾여 보여 바꿨다.)
- **부스 둘레 눈밭 꾸미기** (`tools/deploy/booth_decor.luau`, 같은 스크립트가 부른다. 결과는 부스 모델의 `Decor` 폴더). **지금은 트리효과 부스에 입구 앞뒤 오너먼트 공 아치(파트, 지나갈 수 있음)와 큰 크리스마스 트리 하나(광장 `MapDecor["map deco"]` 트리를 12로 줄여 복사)만** 둔다.
  - **광장 꾸밈**(`MapDecor["map deco"]`의 눈사람·크리스마스 트리·식탁·과일 케이크·핫초코·산타 오리·산타·큰 전구 줄 `lamp line`, `MapDecor`의 접시 음식·책·리스)은 사용자 요청으로 뺐다(2026-12-22). 같은 스크립트가 `ServerStorage.RemovedPlazaDeco`로 옮긴다(지우지 않음, 되돌리려면 Studio에서 `Workspace.MapDecor["map deco"]`로 다시 옮기고 스크립트 3-1 목록에서 뺀다). 별 기둥 `StarPole`은 그대로. 트리효과 부스 옆 큰 트리는 여기 있는 트리를 복사한다.
  - 2026-12-22에 네 부스 둘레를 테마별(사탕·장난감·마법 정원·오너먼트 숲)로 꾸몄다가 사용자 요청으로 모두 뺐다(Creator Store 모델 파일도 지웠다). 식탁에 광장 음식을 올리는 방법(`foods`)은 스크립트에 남아 있다.
  - 다른 것을 놓으려면 `THEMES`에 부스 이름으로 목록을 더한다. 자리는 부스 기준 Blender 좌표 `bx`·`by`(`by < 0`이 광장 쪽). 겹치면 `[부스 꾸미기 겹침]`으로 알려 준다. `BOOTH_DECOR_DEBUG=1`이면 물건마다 차지한 자리를 찍는다.
- **부스 둘레 눈밭 (Blender, 부스마다 앞뒤 꽉 차게)**: 부스 모델의 `Yard` 폴더. 사용자가 준 컨셉 그림대로 룰렛은 사탕 나라(큰 지팡이 사탕·진저브레드 집·막대 사탕), 트리효과는 오너먼트 정원(큰 눈꽃 오너먼트·사슴·눈사람), 업그레이드는 장난감 공방(호두까기 인형·흔들 목마·블록 + **부스를 한 바퀴 도는 기차**), 물약은 마법 정원(스노글로브·수정·가마솥·버섯), 리더보드는 시상식 축제(옆에 큰 우승컵 둘, 큰 1위 메달, 방석 위 왕관, 동물 관중 응원석, 깃발·풍선·색종이). 공통: 눈 언덕, 전구 울타리, 등, 바닥 원판 길, 네 모서리 전구 기둥. 둘레 나무(눈 덮인 나무·꾸민 트리)와 리더보드의 나팔 병정·무대 조명·축포는 사용자 요청으로 뺐다(2026-12-22, 부품 함수는 `yard_kit.py`에 남아 있다).
  - 모델 `tools/blender/make_booth_yards.py`(배치)와 `yard_kit.py`(장식 부품) → `assets/models/map/Yard2<종류>.fbx`·`.blend`·`.json`. 맵에 넣기 `tools/deploy/place_booth_yards.luau`. 미리보기 `BoothYards_sheet.png`, 광장 전체는 `BoothYards_plaza.png`.
  - **눈밭 모양**: 두 원 보도와 길 세 개 사이의 부채꼴을 끝까지 쓴다(`make_booth_yards.py`의 `Zone`·`BOOTHS`·`ROADS`). 배치 좌표는 부스 가까이 모은 값이고 `Yard.spread`가 눈밭 크기에 맞춰 벌린다. 남은 자리는 `Yard.fill`이 이미 놓은 것에서 먼 곳부터 채운다(개수·간격은 각 `yard_*` 함수의 `y.fill`). 부스 각도·거리나 길을 바꾸면 `BOOTHS`·`ROADS`도 고치고 다시 만든다.
  - 눈밭 가운데 입체 눈(`MapSnow.Features`)과 선로·장식에 닿는 길가 눈은 `ServerStorage.RemovedByYards`로 옮긴다(다시 돌리면 되돌리고 새로 고른다).
  - 앞뒤 가운데 길(폭 약 9)과 부스 바로 앞뒤 통로는 비워 둔다. 큰 장식·울타리는 투명 상자(`Yard.Collision`)가 막고, 눈 언덕·선로·기차는 지나갈 수 있다. 높이는 전구 줄(12.9)보다 낮다.
  - 기차(`Yard.Train`, 6칸)는 `src/client/BoothTrain.luau`가 화면에서만 움직인다. 서버 시각으로 자리를 정해 모두에게 같은 자리에 보인다. 속도는 그 파일의 `SPEED`.
  - 바꿀 때: `python3 tools/blender/make_booth_yards.py -- assets/models/map` → `python3 tools/deploy/upload_models.py assets/models/map build/models Yard2Roulette Yard2TreeFx Yard2Upgrade Yard2Potion Yard2Leaderboard` → `BOOTH_YARDS=build/models tools/deploy/deploy.sh --publish`. `MARKET_BOOTHS2=`나 `LEADERBOARD_BOOTH=`로 부스를 다시 놓으면 그 부스의 `Yard`도 지워지므로 `BOOTH_YARDS=`를 꼭 같이 준다.
- 메시는 닿지 않는다. `Collision`의 투명 파트가 막는다: 마루·기둥·옆 낮은 벽, 물약·업그레이드는 앞 계산대와 가운데 진열대(뒤가 열려 있어 들어갈 수 있다), 룰렛은 슬롯머신·가운데 칸막이·선물, 트리효과는 유리벽(앞뒤 입구는 비움)·트리·받침대.
- **버튼**(`src/client/BoothPrompts.luau`, E 키 또는 누르기): **부스마다 한 번에 하나만** 뜬다(조건에 맞을 때 가장 가까운 `PromptSpot`에 붙는다). 룰렛 `룰렛 열기`는 슬롯머신 의자에 **앉았을 때만**(앉으면 1인칭 시점이라 눈앞의 슬롯머신에 뜬다. 자리는 `SEAT_PROMPT_OFFSET`), 물약 `물약 열기`·업그레이드 `업그레이드 열기`(업그레이드 창)는 버튼 자리에 `NEAR_DISTANCE`(4.5) 안으로 **가까이 갔을 때만**, 트리효과 `트리 효과 열기`(상점 창)는 **온실 안에 들어갔을 때만**, 리더보드 `순위 열기`는 가까이 갔을 때만. 그 창이 열려 있으면 버튼을 숨긴다. 조건은 `KINDS`의 `when`(`seat`·`near`·`inside`). 버튼 자리에서 모두 20 넘게 멀어지면 부스로 연 창을 닫는다(룰렛이 도는 중이면 그대로).
- 불빛 `BoothLight` (PointLight, `MapDecor` 안이라 밤에 `Weather.luau`가 밝힌다).
- 미리보기: `assets/models/map/MarketBooths2_sheet.png`(정면·비스듬히·후면).
- **룰렛을 돌리면 가장 가까운 슬롯머신의 릴 세 개가 같이 돈다** (`src/client/SlotReels.luau`, 내 화면에서만). 룰렛 릴 시간만큼 돌고 1번 릴부터 하나씩 그림 칸에 맞춰 멈춘다. 보이기만 하는 연출이라 멈춘 그림은 결과와 상관없다. 릴은 모델 안 `Reels.R<대><릴>`(릴마다 색 메시 + 축 파트 `Axle`, RightVector가 축)이고, 축 자리는 색 표 json의 `reels`에서 온다. 부스에서 30보다 멀면 돌지 않는다. 레버는 몸통에 합쳐져 있어 움직이지 않는다.

| 무엇 | 어디 |
| --- | --- |
| 모델 만드는 스크립트 | `tools/blender/make_market_booths2.py` (공통 조각 `tools/blender/booth_kit.py`) |
| 모델 파일 | `assets/models/map/Booth2*.fbx`, `MarketBooths2.blend`, 색 표 `MarketBooths2_colors.json` |
| 맵에 넣는 스크립트 | `tools/deploy/place_market_booths2.luau` |
| 올린 모델 에셋 | 룰렛 `86183029264850`, 물약 `76725784312673`, 업그레이드 `129884085271448`, 트리효과 `121859545177503`, 리더보드 `127887128343244` |

**모양을 바꿀 때** (Claude에게 말하면 이 순서로 한다. Blender는 `pip install bpy`로 받은 Python 모듈을 쓴다)

```bash
python tools/blender/make_market_booths2.py -- assets/models/map          # 미리보기까지: 끝에 --render
python3 tools/deploy/upload_models.py assets/models/map build/models Booth2Roulette Booth2Potion Booth2Upgrade Booth2TreeFx
```
(다시 올릴 때는 `build/models/uploaded.json`에서 그 줄을 지운다.) 그 다음 `main`에서

```bash
MARKET_BOOTHS2=build/models tools/deploy/deploy.sh --publish
```

### 리더보드 부스 `Booth2Leaderboard`

시안 그림(`리더보드 부스`, 2026-12-22)을 그대로 옮긴 순위 부스. **가운데 벽을 두고 앞(광장)과 뒤(트리 구역)가 똑같은 정면**이라 양쪽에서 간판·순위 판·시상대가 다 보인다. 간판에는 시안처럼 글자가 없다(빛나는 트리와 월계수).

- 자리: 나 구역 153도, 별 기둥에서 60 (트리효과 부스 옆). 크기(눈 더미 포함) 38.7 x 26.7, 높이 18.4. 양옆 전구 줄(String9·10)은 지붕 끝보다 위로 지나가서 묶지 않는다.
- 있는 것(앞뒤 각각): 눈 덮인 둥근 지붕, 가랜드·큰 전구·리본, 금 테 초록 간판, 빨강·하양 차양 12줄, 순위 판(왕관·월계수 숫자·트리·막대), 걸개, 빛나는 눈꽃, 기둥 등불, 1·2·3위 시상대와 금·은·동 트로피, 레드카펫, 벨벳 줄, 빛나는 별, 선물, 스노볼, 눈 쌓인 트리 넷.
- **순위 판에는 전체 서버 최고 트리 가치 1~3위의 이름과 값이 나온다** (`src/server/LeaderboardBooth.luau`, `LeaderboardService`가 목록을 새로 받을 때마다 고침). 밝은 막대 길이는 1위 값에 대한 비율이다. 글자 자리는 투명 파트 `RankBar`(속성 `Rank`)이고, 순위가 아직 없으면 모델의 기본 막대가 보인다.
- 버튼 `순위 열기`: 앞뒤 레드카펫 위에서 순위 창(전체 트리 가치 탭)을 연다.
- 미리보기: `assets/models/map/LeaderboardBooth_front.png`·`_side.png`·`_back.png`

| 무엇 | 어디 |
| --- | --- |
| 모델 만드는 스크립트 | `tools/blender/make_leaderboard_booth.py` (공통 조각 `booth_kit.py`) |
| 모델 파일 | `assets/models/map/Booth2Leaderboard.fbx`, `LeaderboardBooth.blend`, 색 표 `LeaderboardBooth_colors.json` |
| 맵에 넣는 스크립트 | `tools/deploy/place_market_booths2.luau` (`BOOTHS2_ONLY=Booth2Leaderboard`면 이 부스만 넣고 나머지는 그대로 둔다. 여럿이면 쉼표) |

```bash
python tools/blender/make_leaderboard_booth.py -- assets/models/map          # 미리보기까지: 끝에 --render
python3 tools/deploy/upload_models.py assets/models/map build/models Booth2Leaderboard
LEADERBOARD_BOOTH=build/models tools/deploy/deploy.sh --publish               # main에서
```

부스를 모두 다시 넣을 때(`MARKET_BOOTHS2=`)는 `build/models`에 `Booth2Leaderboard.rbxm`도 있어야 한다.

옛 부스 스크립트(`make_market_booths.py`, `place_market_booths.luau`, `MARKET_BOOTHS=`)는 남아 있지만 쓰면 새 부스를 옛 18개로 되돌리므로 쓰지 않는다.

## 3. 시작 위치

- `SpawnLocation`은 **처음 들어와서 데이터를 불러오는 1~2초 동안** 서 있는 곳이다. 데이터가 오면 자기 트리 앞으로 순간이동한다.
- 마켓 입구나 광장 가운데에 하나 두면 된다.

---

## 4. 저장하고 확인

1. 맵을 고친 뒤 `Cmd + S` (Save to Roblox).
2. Play → Output에 `PlotSpots에 자리가 N개뿐입니다` 경고가 없는지 확인.
3. **Test** 탭에서 플레이어를 2~3명으로 두고 Start → 트리가 1번, 2번, 3번 자리에 차례로 생기는지 확인.

## 5. 꾸미기 에셋

맵 분위기 초안(원형 광장 · 가운데 별 기둥 스폰 · 룰렛/업그레이드/물약 가게 · 세 갈래 길 · 트리 구경 둘레길 · 포토존 아치 · 리더보드 · 숲 · 눈 언덕)에 맞춘 에셋.

### 우리가 만든 에셋 (먼저 쓰기)

`assets/models/map/`의 FBX 14종은 이 초안에 맞춰 만든 것이다. **Home → Import 3D**로 하나씩 불러온다(1단위 = 1스터드).

| 초안 | 파일 |
| --- | --- |
| 가운데 별 기둥(스폰) | `StarPole.fbx` (색 그림 포함: 불러오기만 하면 색이 보인다. 색 입히기 스크립트를 쓰지 않는다. 미리보기 `StarPole_preview.png`, 만드는 스크립트 `tools/blender/make_starpole.py`) |
| 룰렛·업그레이드·물약 가게 | 지금 맵은 새 부스 `BoothRoulette.fbx` · `BoothPotion.fbx` · `BoothUpgrade.fbx` (위 2-6). 예전 것: `StallRoulette.fbx` · `StallUpgrade.fbx` · `StallPotion.fbx` |
| 포토존 아치 · 벤치 · 눈사람 · 선물상자 | `PhotoArch.fbx` · `Bench.fbx` · `Snowman.fbx` · `GiftBox.fbx` |
| 길가 가로등 · 전구 줄 | `LampPost.fbx` · `StringLight.fbx`(이어 붙이는 조각) |
| 각자의 트리 자리 받침 | `PlotBase.fbx` |
| 리더보드 판 | `Leaderboard.fbx` |
| 숲 · 눈 언덕 | `PineTree.fbx` · `SnowHill.fbx` |
| 크리스마스 슬롯머신(뽑기 자리) | `SlotMachine.fbx` (색 그림 포함: 불러오기만 하면 색이 보인다. 높이 약 11스터드. 릴 `SlotMachine_Reel1~3`은 각자 X축으로 돌리면 돌아가고, 레버 `SlotMachine_Lever`는 Pivot을 아래 축으로 옮겨서 돌린다. 전구 `SlotMachine_Lights`는 Material을 Neon으로. 미리보기 `SlotMachine_preview.png`, 만드는 스크립트 `tools/blender/make_slot_machine.py`). 지금 맵의 룰렛 부스 안에 0.97배로 들어 있다(위 2-6) |

### 우리 FBX 색 입히기 (Command Bar)

Import 3D로 불러오면 색이 빠져서 **회색**으로 나올 수 있다(텍스처 없이 재질 색만 쓴 모델이라). 파트 이름 끝(`StarPole_Stone`의 `Stone`)을 보고 Blender에서 정한 색을 다시 입힌다. `Glow…`는 빛나는 Neon, `GlowWarm`(가로등·가게 전구)에는 불빛도 단다. **선택한 모델에만** 입히고, 아무것도 선택하지 않으면 Workspace 전체에 입힌다.

```lua
local COLORS = {
	Coal = { 24, 24, 28 }, Cream = { 246, 241, 231 }, Glass = { 192, 231, 255 },
	GlowBlue = { 90, 161, 240 }, GlowGold = { 255, 217, 73 }, GlowGreen = { 121, 231, 191 },
	GlowRed = { 233, 63, 57 }, GlowWarm = { 255, 227, 151 }, Gold = { 255, 217, 73 },
	Green = { 43, 155, 92 }, GreenDark = { 32, 107, 74 }, Iron = { 39, 43, 55 },
	Orange = { 255, 155, 57 }, Potion = { 181, 92, 255 }, Purple = { 139, 92, 240 },
	Red = { 217, 46, 55 }, Snow = { 244, 248, 255 }, Stone = { 142, 128, 135 },
	Wood = { 139, 85, 46 }, WoodDark = { 95, 55, 26 }, WoodLight = { 177, 123, 75 },
}
local roots = game:GetService("Selection"):Get()
if #roots == 0 then
	roots = { workspace }
end
local painted = 0
for _, root in roots do
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, p in list do
		if not p:IsA("BasePart") then
			continue
		end
		local key = string.match(p.Name, "_([%a]+)$") or p.Name
		local rgb = COLORS[key]
		if not rgb then
			continue
		end
		p.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		if p.Name == "StarPole_GlowGold" then
			-- 별 기둥의 별: Neon이면 면 음영이 사라져 모양이 안 보인다. 금속 느낌 + 불빛으로
			p.Material = Enum.Material.Metal
			if not p:FindFirstChildOfClass("PointLight") then
				local light = Instance.new("PointLight")
				light.Color = p.Color
				light.Range = 20
				light.Brightness = 2
				light.Parent = p
			end
		elseif string.sub(key, 1, 4) == "Glow" then
			p.Material = Enum.Material.Neon
		elseif key == "Glass" then
			p.Material = Enum.Material.Glass
			p.Transparency = 0.4
		else
			p.Material = Enum.Material.SmoothPlastic
		end
		if key == "GlowWarm" and not p:FindFirstChildOfClass("PointLight") then
			local light = Instance.new("PointLight")
			light.Color = p.Color
			light.Range = 14
			light.Brightness = 1.5
			light.Parent = p
		end
		painted += 1
	end
end
print("색을 입힌 파트:", painted)
```

### 가로등을 둘레길 따라 세우고 별 기둥까지 전구 줄 잇기 (Command Bar)

트리 구경 둘레길(원) 안쪽 가장자리를 따라 가로등을 고르게 세우고, 가로등마다 가운데 `StarPole`까지 처진 전구 줄을 잇는다. 세 갈래 길 위에는 세우지 않는다(길 사이에 똑같이 나뉜다). 스크립트는 `tools/studio/lamps_ring.lua`.

1. `LampPost.fbx`를 Import 3D로 하나 불러오고, 위 '색 입히기'로 색과 등 불빛을 입힌다.
2. Explorer에서 그 가로등 모델을 고른다.
3. `tools/studio/lamps_ring.lua` 내용을 Command Bar에 붙여 넣고 Enter.
4. Output에 `가로등 12개를 세웠습니다`가 나오면 된 것이다. 새 가로등과 줄은 `Workspace.MapLamps`에 들어간다. 고른 원본 가로등과 전에 손으로 놓은 가로등·줄은 그대로 남으니 지운다.

다시 실행하면 `MapLamps`를 지우고 새로 만든다. 맨 위 숫자만 고쳐서 다시 돌린다.

| 값 | 뜻 |
| --- | --- |
| `LAMP_COUNT` | 가로등 개수 (3의 배수 권장) |
| `SIDE` | `"inner"` 둘레길 안쪽(광장 쪽), `"outer"` 바깥쪽(트리 쪽) |
| `EDGE_GAP` | 길 가장자리에서 떨어뜨리는 거리 |
| `LAMP_TURN` | 가로등이 엉뚱한 쪽을 보면 90·180으로 돌린다 |
| `STRING_EVERY` | 2면 가로등 하나 걸러 줄을 잇는다 |
| `POLE_HEIGHT` | 별 기둥의 어느 높이에 묶을지 (0 바닥 ~ 1 꼭대기) |
| `SAG` | 줄 처짐 |
| `BULB_COLORS` | 전구 색 (순서대로 돌려 씀) |
| `RING_WIDTH`, `RING_GAP` | 길 깔기 스크립트와 같은 값으로 둔다 |

전구는 Neon 파트라 빛나 보이지만 주변을 비추는 불빛(PointLight)은 달지 않는다(수가 많아 느려지므로). 주변 밝기는 가로등 등이 맡는다. 파트는 잠겨 있어(`Locked`) 꾸밀 때 집히지 않는다. 고치려면 `tools/studio/lock_toggle.lua`로 푼다.

### 무료 에셋 후보 (Creator Store)

웹 검색으로 찾은 후보다. 품질·라이선스·스크립트 여부는 **직접 확인하지 못했다**. 아래 스크립트로 한꺼번에 꺼내 보고 마음에 드는 것만 남긴다.

| 용도 | 에셋 ID | 이름 |
| --- | --- | --- |
| 가게 | 2994923203 | Shop Model (FREE!) |
| 전구 줄 | 8236432063 | Christmas Lights - Decoration |
| 전구 줄 | 208231531 | Simple Christmas Lights |
| 가로등 | 18184120049 | Old Roblox Lamp Post |
| 눈사람 | 2115285171 | Snowman |
| 눈사람 | 5722668698 | Snowman Couple |
| 선물상자 | 12606769394 | Gift Box (MrCat) |
| 선물상자 | 15480976264 | Gift box |
| 벤치 | 86392811 | Park Bench |
| 벤치 | 1127298073 | Modern Park Bench |
| 사탕지팡이(아치 꾸미기) | 11766336375 | Christmas Candy Cane |
| 숲 | 13986682846 | Low Poly Pine Tree |
| 숲 | 261980178 | Pine Tree (Snowy) |
| 숲 | 12016295226 | Low poly snow tree |
| 눈 언덕 | 17139851600 | Low Poly Hills |
| 눈 언덕 | 11821992228 | Low Poly Mountain |
| 맵 둘레 산 | 13883219499 | Mountain border for Terrain maps (Low-Poly) |
| 바위 | 14566490393 | Low Poly Rock |
| 모음 팩 | 6286468514 | Low poly Village and Nature Asset Pack |
| 모음 팩 | 8379202496 | FREE LOW POLY ASSET PACK 2.0 |

### 무료 모델 넣은 뒤 꼭: 숨은 스크립트 검사 (Command Bar)

Toolbox 무료 모델에는 `qTexture`·`TextureConfiguration`·`CoreViewSystem`·`cTextureManager`처럼 **이름을 위장한 백도어 스크립트**가 자주 숨어 있다(다른 사람 코드를 에셋 ID로 몰래 불러오려 한다. Creator Hub 오류에 `cannot require using asset ID (lacking capability LoadUnownedAsset)`로 보인다). 맵에 모델을 넣었으면 아래로 검사한다. 우리 코드(Rojo의 `Server`·`Client`·`Shared`) 밖 스크립트를 모두 찾는다. 처음엔 목록만 보고, 확인 뒤 `DELETE = true`로 다시 실행해 지운 다음 저장·퍼블리시한다.

```lua
local DELETE = false -- 목록을 확인한 뒤 true로 바꿔 다시 실행하면 지운다
local keep = {
	game.ServerScriptService:FindFirstChild("Server"),
	game.StarterPlayer.StarterPlayerScripts:FindFirstChild("Client"),
	game.ReplicatedStorage:FindFirstChild("Shared"),
}
local function isOurs(inst)
	for _, root in keep do
		if root and (inst == root or inst:IsDescendantOf(root)) then
			return true
		end
	end
	return false
end
local found = 0
for _, service in { workspace, game.ReplicatedStorage, game.ServerStorage, game.ServerScriptService, game.StarterGui, game.StarterPack, game.StarterPlayer, game.Lighting } do
	for _, d in service:GetDescendants() do
		if d:IsA("LuaSourceContainer") and not isOurs(d) then
			found += 1
			warn("우리 코드 밖 스크립트:", d:GetFullName(), d.ClassName)
			if DELETE then
				d:Destroy()
			end
		end
	end
end
print(DELETE and "지움:" or "찾음:", found)
```

### 후보 한꺼번에 꺼내 보기 (Command Bar)

`Workspace`의 `AssetInbox` 폴더에 후보를 한 줄로 늘어놓는다(높이 300 공중, 스크립트는 지움). 고른 것은 `MapDecor` 등으로 옮기고, 끝나면 `AssetInbox`를 통째로 지운다. Explorer에서 `AssetInbox`를 고르고 `F`를 누르면 카메라가 간다.

```lua
local IDS = {
	2994923203, 8236432063, 208231531, 18184120049, 2115285171, 5722668698,
	12606769394, 15480976264, 86392811, 1127298073, 11766336375, 13986682846,
	261980178, 12016295226, 17139851600, 11821992228, 13883219499, 14566490393,
	6286468514, 8379202496,
}
local GAP = 40
local inbox = workspace:FindFirstChild("AssetInbox") or Instance.new("Folder")
inbox.Name = "AssetInbox"
inbox.Parent = workspace
for i, id in IDS do
	local ok, objects = pcall(function()
		return game:GetObjects("rbxassetid://" .. id)
	end)
	if not ok or #objects == 0 then
		warn("못 불러옴:", id, objects)
		continue
	end
	local holder = Instance.new("Model")
	holder.Name = string.format("%02d_%d_%s", i, id, objects[1].Name)
	for _, obj in objects do
		obj.Parent = holder
	end
	local removed = 0
	for _, d in holder:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
			removed += 1
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	holder.Parent = inbox
	if holder:FindFirstChildWhichIsA("BasePart", true) then
		local box = holder:GetBoundingBox()
		holder:PivotTo(holder:GetPivot() + (Vector3.new((i - 1) * GAP, 300, 0) - box.Position))
	end
	print(string.format("꺼냄 %s (스크립트 %d개 지움)", holder.Name, removed))
end
```

---

## 팀 작업 주의

- 맵은 GitHub가 아니라 **플레이스 파일**에 있다. 팀원이 각자 만든 테스트 플레이스에는 맵이 없으므로 트리가 원 모양으로 배치된다(정상).
- 원래 게임 플레이스의 맵은 공동 편집(Collaborate)으로 같이 고친다.
