-- 상점 트리 효과 움직임: 산책하는 고양이, 나비 떼, UFO. 서버(src/server/TreeFx.luau)가 놓고 표시한 모델을 내 화면에서만 움직인다.
-- 꾸미기 연출이라 화면마다 자리가 조금 달라도 된다. 카메라에서 먼 것은 움직이지 않는다.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local TreeFxMotion = {}

local MOTION_TAG = "TreeFxMotion" -- src/server/TreeFx.luau와 같게
local MAX_DISTANCE = 130 -- 카메라에서 이보다 먼 것은 멈춰 둔다(스터드)

-- 고양이
local CAT_SPEED = 2.2 -- 걷는 속도(스터드/초)
local CAT_TURN = 3 -- 몸을 돌리는 속도(라디안/초)
local CAT_PATH = 6.5 -- 트리 겉면에서 1번 고양이 길까지 거리. 바닥 자리 아이템 바깥, 매트 돌 테두리 안쪽
local CAT_PATH_GAP = 1.2 -- 고양이마다 길 사이 간격
local CAT_STEP = 7 -- 다리 흔드는 빠르기(라디안/초)
local LEG_SWING = math.rad(24)
local LEG_BEND = math.rad(28)
-- 뼈 이름은 모델(Creator Store 11698333905)의 것. phase가 같은 다리가 같이 움직인다 (대각선끼리)
local CAT_LEGS = {
	{ upper = "Bone.015", lower = "Bone.016", phase = 0 }, -- 앞다리
	{ upper = "Bone.019", lower = "Bone.020", phase = math.pi },
	{ upper = "Bone.011", lower = "Bone.012", phase = math.pi }, -- 뒷다리
	{ upper = "Bone.023", lower = "Bone.024", phase = 0 },
}
local CAT_TAIL = { "Bone.006", "Bone.007", "Bone.008", "Bone.009" }

local movers = {} -- [모델] = { update = (dt, now) -> (), position = Vector3 }

----------------------------------------------------------------
-- 고양이: 트리 둘레를 걷다가 쉬고, 가끔 뒤로 돌아 걷는다
----------------------------------------------------------------
local function catMover(model: Model)
	local root = model:FindFirstChild("RootPart") :: BasePart
	local home = model:GetAttribute("Home") :: CFrame
	local base = model:GetAttribute("Base") :: CFrame
	local index = model:GetAttribute("Index") :: number
	local pathRadius = (model:GetAttribute("TreeRadius") :: number) + CAT_PATH + (index - 1) * CAT_PATH_GAP
	local rootOffset = home:Inverse() * root.CFrame
	local lift = base:PointToObjectSpace(home.Position).Y

	-- 뼈마다 "몸의 오른쪽 축"과 "위쪽 축"을 그 뼈 좌표로 바꿔 둔다
	local bones = {}
	for _, d in root:GetDescendants() do
		if d:IsA("Bone") then
			local cf = d.WorldCFrame
			bones[d.Name] = {
				bone = d,
				right = cf:VectorToObjectSpace(home.RightVector),
				up = cf:VectorToObjectSpace(home.UpVector),
			}
		end
	end
	local function bend(name: string, axis: string, angle: number)
		local b = bones[name]
		if b then
			b.bone.Transform = CFrame.fromAxisAngle(b[axis], angle)
		end
	end

	local rng = Random.new()
	local p = base:PointToObjectSpace(home.Position)
	local angle = math.atan2(p.X, -p.Z)
	local direction = if index % 2 == 0 then -1 else 1
	local walking = true
	local untilTime = os.clock() + rng:NextNumber(3, 8)
	local yaw = nil
	local stride = 0 -- 0 서 있음 ~ 1 걷는 중
	local phase = rng:NextNumber(0, 6)

	local mover = { position = home.Position }
	function mover.update(dt: number, now: number)
		if now >= untilTime then
			walking = not walking
			untilTime = now + (if walking then rng:NextNumber(6, 14) else rng:NextNumber(1.5, 4))
			if walking and rng:NextNumber() < 0.35 then
				direction = -direction
			end
		end
		-- 가려는 쪽으로 몸을 돌린다. 다 돌기 전에는 천천히 걷는다
		local want = math.atan2(-math.cos(angle) * direction, -math.sin(angle) * direction)
		yaw = yaw or want
		local diff = (want - yaw + math.pi) % (math.pi * 2) - math.pi
		yaw += math.clamp(diff, -CAT_TURN * dt, CAT_TURN * dt)
		local go = if walking then math.max(0, math.cos(diff)) else 0
		stride += (go - stride) * math.min(1, dt * 5)
		angle += direction * CAT_SPEED * stride * dt / pathRadius
		phase += CAT_STEP * dt * stride

		local r = pathRadius + math.sin(now * 0.3 + index * 2) * 0.3
		local bob = math.abs(math.sin(phase)) * 0.05 * stride
		local frame = base
			* CFrame.new(math.sin(angle) * r, lift + bob, -math.cos(angle) * r)
			* CFrame.Angles(0, yaw, 0)
		root.CFrame = frame * rootOffset
		mover.position = frame.Position

		for _, leg in CAT_LEGS do
			local a = phase + leg.phase
			bend(leg.upper, "right", math.sin(a) * LEG_SWING * stride)
			bend(leg.lower, "right", -math.max(0, math.cos(a)) * LEG_BEND * stride) -- 발을 앞으로 옮길 때 접는다
		end
		for i, name in CAT_TAIL do
			bend(name, "up", math.sin(now * 2 + index - i * 0.6) * math.rad(9))
		end
	end
	return mover
end

----------------------------------------------------------------
-- 나비: 트리 둘레를 오르내리며 돈다
----------------------------------------------------------------
local function butterflyMover(model: Model)
	local home = model:GetAttribute("Home") :: CFrame
	local base = model:GetAttribute("Base") :: CFrame
	local index = model:GetAttribute("Index") :: number
	local radius = model:GetAttribute("TreeRadius") :: number
	local parts, offsets, sides = {}, {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local offset = home:Inverse() * d.CFrame
			table.insert(parts, d)
			table.insert(offsets, offset)
			local isWing = d.Parent and (d.Parent.Name == "LeftWing" or d.Parent.Name == "RightWing")
			table.insert(sides, if isWing then math.sign(offset.X) else 0)
		end
	end
	local direction = if index % 3 == 0 then -1 else 1
	local speed = (0.28 + index % 4 * 0.05) * direction
	local function at(t: number): Vector3
		local a = index * 0.9 + t * speed
		local r = radius + 1.8 + math.sin(t * 0.7 + index * 2.1) * 1.3
		local y = 2.5 + index * 1.6 + math.sin(t * 0.9 + index) * 1.2 + math.sin(t * 2.3 + index * 3) * 0.35
		return Vector3.new(math.sin(a) * r, y, -math.cos(a) * r)
	end

	local mover = { position = home.Position }
	local cframes = table.create(#parts)
	function mover.update(_dt: number, now: number)
		local here, ahead = at(now), at(now + 0.15)
		local frame = base * CFrame.lookAt(here, Vector3.new(ahead.X, here.Y + (ahead.Y - here.Y) * 0.5, ahead.Z))
		local flap = math.rad(35 + 35 * math.sin(now * 17 + index * 1.7))
		for i, offset in offsets do
			local side = sides[i]
			cframes[i] = if side == 0 then frame * offset else frame * CFrame.Angles(0, 0, flap * side) * offset
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		mover.position = frame.Position
	end
	return mover
end

----------------------------------------------------------------
-- UFO: 접시가 천천히 돌며 떠 있다
----------------------------------------------------------------
local function ufoMover(model: Model)
	local saucer = model:FindFirstChild("Saucer") :: BasePart
	local start = saucer.CFrame
	local mover = { position = start.Position }
	function mover.update(_dt: number, now: number)
		saucer.CFrame = start
			* CFrame.new(0, math.sin(now * 1.3) * 0.35, 0)
			* CFrame.Angles(math.sin(now * 0.8) * 0.05, now * 0.6 % (math.pi * 2), math.cos(now * 0.8) * 0.05)
	end
	return mover
end

local BUILDERS = { Cat = catMover, Butterfly = butterflyMover, UFO = ufoMover }

local function countParts(model: Instance): number
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

local function add(model: Instance)
	-- 파트가 다 도착할 때까지 기다린다
	for _ = 1, 40 do
		local want = model:GetAttribute("PartCount")
		if want and countParts(model) >= want then
			break
		end
		task.wait(0.25)
	end
	local builder = BUILDERS[model:GetAttribute("Kind")]
	local want = model:GetAttribute("PartCount")
	if not builder or not want or countParts(model) < want or not CollectionService:HasTag(model, MOTION_TAG) then
		return
	end
	if not model:IsDescendantOf(workspace) then
		return
	end
	movers[model] = builder(model)
end

function TreeFxMotion.Start()
	CollectionService:GetInstanceAddedSignal(MOTION_TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(MOTION_TAG):Connect(function(model)
		movers[model] = nil
	end)
	for _, model in CollectionService:GetTagged(MOTION_TAG) do
		task.spawn(add, model)
	end
	RunService.PreSimulation:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local now = os.clock()
		for _, mover in movers do
			if (mover.position - eye).Magnitude < MAX_DISTANCE then
				mover.update(math.min(dt, 0.1), now)
			end
		end
	end)
end

return TreeFxMotion
