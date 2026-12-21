-- 얼음 위에서 살짝 미끄러지기
-- 발밑(아래로 쏜 광선)에 얼음 파트가 있으면 캐릭터의 가로 속도가 바로 바뀌지 않고 천천히 따라온다.
-- 그래서 출발할 때 조금 늦게 붙고, 멈추거나 방향을 틀면 가던 쪽으로 조금 더 미끄러진다.
-- 얼음에서 점프한 동안에도 이어지고, 얼음이 아닌 바닥에 닿으면 원래대로 돌아온다.
--
-- 얼음 파트: 재질이 Ice이고 닿는(CanCollide) 파트, 또는 속성 Slippery = true가 붙은 파트(나 그 모델 안 파트).
--   발밑 재질(FloorMaterial)만 보면 얼음을 살짝 뚫고 나온 눈 바닥을 밟을 때 풀리므로 얼음 파트만 골라 광선을 쏜다.
-- 기본 조작이 걷는 방향을 정한 뒤(물리 계산 뒤) 속도를 덮어쓰므로 조작 스크립트 순서와 상관없이 동작한다.
-- 세기는 Config.ICE_SLIDE_GRIP (작을수록 많이 미끄러진다, 0이면 끔). 얼음에서 걷는 속도는 Config.ICE_SPEED_MULT배.
-- 보기만 바뀌고 게임 결과와 상관없다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local IceSlide = {}

local RAY_EXTRA = 3.5 -- 발밑에서 이만큼 더 아래까지 얼음을 찾는다 (맵 눈 바닥 SnowBase가 호수 절반 위로 최대 3스터드쯤 솟아 있다)

local function isSlippery(inst: Instance): boolean
	if not inst:IsA("BasePart") then
		return false
	end
	if inst.Material == Enum.Material.Ice and inst.CanCollide then
		return true
	end
	local node: Instance? = inst
	while node and node ~= workspace do
		if node:GetAttribute("Slippery") == true then
			return true
		end
		node = node.Parent
	end
	return false
end

function IceSlide.Start()
	local grip = Config.ICE_SLIDE_GRIP
	if type(grip) ~= "number" or grip <= 0 then
		return
	end
	local player = Players.LocalPlayer
	local speedMult = if type(Config.ICE_SPEED_MULT) == "number" then Config.ICE_SPEED_MULT else 1

	-- 얼음 파트 목록 (맵이 나중에 불러와져도 따라 넣는다)
	local icy: { Instance } = {}
	local icySet: { [Instance]: boolean } = {}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.RespectCanCollide = false
	local function refresh()
		params.FilterDescendantsInstances = icy
	end
	local function consider(inst: Instance)
		if not icySet[inst] and isSlippery(inst) then
			icySet[inst] = true
			table.insert(icy, inst)
			refresh()
		end
	end
	for _, d in workspace:GetDescendants() do
		consider(d)
	end
	workspace.DescendantAdded:Connect(consider)
	workspace.DescendantRemoving:Connect(function(inst)
		if icySet[inst] then
			icySet[inst] = nil
			local i = table.find(icy, inst)
			if i then
				table.remove(icy, i)
			end
			refresh()
		end
	end)

	local slide: Vector3? = nil -- 지난 프레임에 정한 가로 속도 (얼음 위일 때만)
	local onIce = false
	local function onGround(humanoid: Humanoid, root: BasePart): boolean
		if #icy == 0 then
			return false
		end
		local depth = humanoid.HipHeight + root.Size.Y / 2 + RAY_EXTRA
		return workspace:Raycast(root.Position, Vector3.new(0, -depth, 0), params) ~= nil
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (humanoid and root) or humanoid.Health <= 0 or humanoid.Sit or root.Anchored then
			slide, onIce = nil, false
			return
		end
		local floor = humanoid.FloorMaterial
		if floor ~= Enum.Material.Air then
			onIce = onGround(humanoid, root) -- 공중이면 마지막 바닥 그대로
		end
		local v = root.AssemblyLinearVelocity
		local now = Vector3.new(v.X, 0, v.Z)
		if not onIce then
			slide = nil
			return
		end
		-- 기본 조작이 바로 맞춘 속도(now)를 지난 속도(slide)에서 천천히 따라가게 한다
		-- 걷는 중이면 목표 속도를 걷기 속도 × ICE_SPEED_MULT로 (얼음에서 조금 더 빠르다)
		local target = now
		local move = humanoid.MoveDirection
		if move.Magnitude > 0.01 then
			local flat = Vector3.new(move.X, 0, move.Z)
			target = flat * humanoid.WalkSpeed * speedMult
		end
		local prev = slide or now
		local nextV = prev:Lerp(target, 1 - math.exp(-grip * dt))
		if nextV.Magnitude < 0.05 then
			nextV = Vector3.zero
		end
		slide = nextV
		root.AssemblyLinearVelocity = Vector3.new(nextV.X, v.Y, nextV.Z)
	end)
end

return IceSlide
