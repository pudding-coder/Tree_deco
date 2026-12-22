-- 업그레이드 부스 둘레를 도는 작은 기차. 서버 파트는 가만히 있고 내 화면에서만 움직인다.
-- 서버 시각으로 자리를 정해서 모두에게 같은 자리에 보인다. 카메라에서 멀면 멈춰 둔다.
-- 모델·선로 값은 tools/deploy/place_booth_yards.luau가 넣는다 (MapDecor.MarketBooths.Booth2Upgrade.Yard.Train).
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local BoothTrain = {}

local TRAIN_TAG = "BoothTrain" -- place_booth_yards.luau와 같게
local SPEED = 5 -- 달리는 속도(스터드/초). 한 바퀴 약 23초
local MAX_DISTANCE = 220 -- 카메라가 이보다 멀면 움직이지 않는다(스터드)
local AXLE = 1.1 -- 칸 가운데에서 앞뒤 바퀴까지. 굽은 선로에서 칸이 자연스럽게 돈다

-- 둥근 네모 선로 위 자리 (tools/blender/yard_kit.py의 RoundRect와 같다). 부스 기준: Blender x → -X, y → Z
local function makeTrack(train: Instance)
	local function n(key: string): number
		return train:GetAttribute(key) :: number
	end
	local hx, hy, r, cx, cy, top = n("hx"), n("hy"), n("r"), n("cx"), n("cy"), n("railTop")
	local a, c, q = 2 * (hx - r), 2 * (hy - r), math.pi * r / 2
	local half = math.pi / 2
	local starts = { { -(hx - r), -hy, 0 }, { hx, -(hy - r), half }, { hx - r, hy, math.pi }, { -hx, hy - r, 3 * half } }
	local corners = { { hx - r, -(hy - r), -half }, { hx - r, hy - r, 0 }, { -(hx - r), hy - r, half }, { -(hx - r), -(hy - r), math.pi } }
	local length = 2 * (a + c) + 4 * q
	local function at(s: number): Vector3
		s %= length
		for k = 1, 4 do
			local line = if k % 2 == 1 then a else c
			if s <= line then
				local p = starts[k]
				return Vector3.new(-(cx + p[1] + math.cos(p[3]) * s), top, cy + p[2] + math.sin(p[3]) * s)
			end
			s -= line
			if s <= q or k == 4 then
				local p = corners[k]
				local angle = p[3] + s / r
				return Vector3.new(-(cx + p[1] + math.cos(angle) * r), top, cy + p[2] + math.sin(angle) * r)
			end
			s -= q
		end
		return Vector3.zero
	end
	return at, length
end

local function countParts(model: Instance): number
	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local movers = {} -- [기차 모델] = (now) -> ()

local function add(train: Instance)
	-- 파트가 다 도착할 때까지 기다린다 (멀리 있으면 나중에 스트리밍으로 온다)
	while train.Parent and countParts(train) < (train:GetAttribute("PartCount") or math.huge) do
		task.wait(0.5)
	end
	if not train.Parent then
		return
	end
	local base = train:GetAttribute("Base") :: CFrame
	local at, length = makeTrack(train)
	local parts, offsets, cars = {}, {}, {}
	for _, car in train:GetChildren() do
		local frame = car:GetAttribute("Frame") :: CFrame
		local first = #parts + 1
		for _, d in car:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
				table.insert(offsets, frame:Inverse() * d.CFrame)
			end
		end
		table.insert(cars, { offset = car:GetAttribute("Offset") :: number, first = first, last = #parts })
	end
	local cframes = table.create(#parts)
	movers[train] = function(now: number)
		local camera = workspace.CurrentCamera
		if not camera or (camera.CFrame.Position - base.Position).Magnitude > MAX_DISTANCE then
			return
		end
		local s = now * SPEED % length
		for i, car in cars do
			local front, rear = at(s + car.offset + AXLE), at(s + car.offset - AXLE)
			local bob = Vector3.new(0, math.abs(math.sin(now * 7 + i)) * 0.03, 0) -- 덜컹덜컹
			local frame = base * CFrame.lookAt((front + rear) / 2 + bob, front + bob)
			for j = car.first, car.last do
				cframes[j] = frame * offsets[j]
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function BoothTrain.Start()
	CollectionService:GetInstanceAddedSignal(TRAIN_TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TRAIN_TAG):Connect(function(train)
		movers[train] = nil
	end)
	for _, train in CollectionService:GetTagged(TRAIN_TAG) do
		task.spawn(add, train)
	end
	RunService.PreSimulation:Connect(function()
		local now = workspace:GetServerTimeNow()
		for _, move in movers do
			move(now)
		end
	end)
end

return BoothTrain
