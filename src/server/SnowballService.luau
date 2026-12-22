-- 눈뭉치 줍기·던지기 (GAME_RULES.md '눈뭉치')
-- 광장 바닥에 눈뭉치가 무작위로 떨어져 있고, 가까이 가면 저절로 줍는다. 사람을 겨냥해 던질 수 있다.
-- 개수·맞았는지는 서버가 정한다. 날아가는 모습·눈가루·소리는 각 화면(src/client/SnowballUI.luau)이 그린다.
-- 맞아도 코인·장식·움직임에는 아무 영향이 없다. 숫자는 Config.luau의 SNOWBALL_*
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Snowball = require(Shared:WaitForChild("Snowball"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local SnowballService = {}

local COUNT = Snowball.COUNT_ATTRIBUTE
local GROUND_NAMES = { "Baseplate", "MapPaths", "MapGround", "MapFloor" } -- 눈뭉치가 놓일 수 있는 바닥 (Workspace 아래 이름)
local GROUND_SIZE = 1.3 -- 바닥 눈뭉치 지름
local HAND_SIZE = 0.9 -- 손에 든 눈뭉치 지름
local COLOR = Color3.fromRGB(214, 234, 255) -- 흰 눈 바닥에서 보이도록 옅은 하늘색
local PICKUP_HEIGHT = 6 -- 몸통과 눈뭉치 높이 차이가 이보다 크면 줍지 않는다
local FLY_SECONDS = 4 -- 아무것도 맞지 않으면 이만큼 뒤 사라진다
local HAND_NAME = "HeldSnowball"

local folder: Folder
local balls = {} -- 바닥에 있는 눈뭉치 { BasePart }
local flights = {} -- [번호] = { player, origin, velocity, t, params }
local nextFlight = 0
local lastThrow = {} -- [Player] = 시각
local rng = Random.new()

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function newBall(size: number): Part
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(size, size, size)
	ball.Color = COLOR
	ball.Material = Enum.Material.Sand -- 살짝 거친 눈 느낌
	ball.CanCollide = false
	ball.CanTouch = false
	ball.CanQuery = false
	return ball
end

----------------------------------------------------------------
-- 바닥에 떨어뜨리기
----------------------------------------------------------------

local function center(): Vector3
	local walls = workspace:FindFirstChild("MapWalls")
	local main = walls and walls:GetAttribute("MainCenter")
	return if typeof(main) == "Vector3" then main else Vector3.zero
end

-- 위에서 볼 때 상자(cf, size) 안인지
local function inside(cf: CFrame, size: Vector3, p: Vector3): boolean
	local q = cf:PointToObjectSpace(p)
	return math.abs(q.X) < size.X / 2 + 1 and math.abs(q.Z) < size.Z / 2 + 1
end

-- 장식 눈 더미(광선에 안 걸린다)와 마켓 부스 자리. 여기에는 떨어뜨리지 않는다
local function blockedAreas()
	local areas = {}
	local snow = workspace:FindFirstChild("MapSnow")
	for _, d in if snow then snow:GetDescendants() else {} do
		if d:IsA("BasePart") then
			table.insert(areas, { d.CFrame, d.Size })
		end
	end
	local decor = workspace:FindFirstChild("MapDecor")
	local booths = decor and decor:FindFirstChild("MarketBooths")
	for _, booth in if booths then booths:GetChildren() else {} do
		if booth:IsA("Model") then
			table.insert(areas, { booth:GetBoundingBox() })
		end
	end
	return areas
end

-- 광선이 닿은 것이 어떤 바닥인지: "path"(깔린 길·광장), "snow"(눈밭), 바닥이 아니면 nil
local function groundKind(inst: Instance): string?
	if inst:IsA("Terrain") then
		return "snow"
	end
	for _, name in GROUND_NAMES do
		local ground = workspace:FindFirstChild(name)
		if ground and (inst == ground or inst:IsDescendantOf(ground)) then
			return if name == "MapPaths" then "path" else "snow"
		end
	end
	return nil
end

-- 위에서 아래로 광선을 쏴서 처음 닿는 것이 바닥이면 그 자리. 지붕·탁자·트리 위나 사람 위면 nil
local function randomSpot(middle: Vector3, areas): (Vector3?, boolean?)
	local angle = rng:NextNumber(0, 2 * math.pi)
	local radius = Config.SNOWBALL_AREA_RADIUS * math.sqrt(rng:NextNumber())
	local from = Vector3.new(middle.X + math.cos(angle) * radius, middle.Y + 60, middle.Z + math.sin(angle) * radius)
	local hit = workspace:Raycast(from, Vector3.new(0, -120, 0))
	local kind = hit and hit.Normal.Y >= 0.9 and groundKind(hit.Instance)
	if not kind then
		return nil
	end
	if kind == "path" then
		-- 길 위에는 SNOWBALL_PATH_MAX개까지만 둔다. 나머지는 눈밭에
		local onPath = 0
		for _, ball in balls do
			if ball:GetAttribute("OnPath") then
				onPath += 1
			end
		end
		if onPath >= Config.SNOWBALL_PATH_MAX then
			return nil
		end
	end
	for _, area in areas do
		if inside(area[1], area[2], hit.Position) then
			return nil
		end
	end
	for _, ball in balls do
		if (ball.Position - hit.Position).Magnitude < Config.SNOWBALL_SPACING then
			return nil
		end
	end
	return hit.Position, kind == "path"
end

local function drop(position: Vector3, onPath: boolean)
	local ball = newBall(GROUND_SIZE)
	ball:SetAttribute("OnPath", onPath)
	ball.Name = "Snowball"
	ball.Anchored = true
	ball.CFrame = CFrame.new(position + Vector3.new(0, GROUND_SIZE * 0.4, 0)) -- 바닥에 살짝 박힌다
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(Color3.fromRGB(190, 225, 255))
	sparkle.Size = NumberSequence.new(0.35, 0)
	sparkle.Lifetime = NumberRange.new(0.8, 1.4)
	sparkle.Speed = NumberRange.new(0.6, 1.4)
	sparkle.SpreadAngle = Vector2.new(50, 50)
	sparkle.LightEmission = 0.6
	sparkle.Rate = 3
	sparkle.Parent = ball
	ball.Parent = folder
	table.insert(balls, ball)
end

local function fill(count: number)
	local middle, areas = center(), blockedAreas()
	local tries = count * 25 -- 자리를 못 찾으면 다음 번에 다시 한다
	while count > 0 and tries > 0 do
		tries -= 1
		local spot, onPath = randomSpot(middle, areas)
		if spot then
			drop(spot, onPath == true)
			count -= 1
		end
	end
end

----------------------------------------------------------------
-- 줍기·손에 들기
----------------------------------------------------------------

local function countOf(player: Player): number
	return player:GetAttribute(COUNT) or 0
end

-- 눈뭉치가 있으면 오른손에 쥔 모습을 보인다. 장식을 손에 들고 있으면 숨긴다
local function refreshHand(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local want = countOf(player) > 0 and rootOf(player) ~= nil and character:GetAttribute("HeldStack") == nil and character:GetAttribute("PrankItem") == nil
	local current = character:FindFirstChild(HAND_NAME)
	if not want then
		if current then
			current:Destroy()
		end
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if current or not (hand and hand:IsA("BasePart")) then
		return
	end
	local ball = newBall(HAND_SIZE)
	ball.Name = HAND_NAME
	ball.Massless = true
	ball.CFrame = hand.CFrame * CFrame.new(0, -hand.Size.Y / 2 - HAND_SIZE * 0.3, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = ball
	weld.Parent = ball
	ball.Parent = character
end

local function pickUp(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	local p = root.Position
	for i = #balls, 1, -1 do
		if countOf(player) >= Config.SNOWBALL_CARRY_MAX then
			return
		end
		local q = balls[i].Position
		local flat = Vector3.new(p.X - q.X, 0, p.Z - q.Z).Magnitude
		if flat <= Config.SNOWBALL_PICKUP_DISTANCE and math.abs(p.Y - q.Y) <= PICKUP_HEIGHT then
			table.remove(balls, i):Destroy()
			player:SetAttribute(COUNT, countOf(player) + 1)
		end
	end
end

----------------------------------------------------------------
-- 던지기
----------------------------------------------------------------

local function isRealVector(v: any): boolean
	-- NaN(자기 자신과 다름)이나 터무니없이 큰 값을 거른다
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e5
end

-- target: 겨냥한 플레이어, 또는 겨냥한 자리(Vector3)
local function onThrow(player: Player, target: any)
	local root = rootOf(player)
	local now = os.clock()
	if not root or countOf(player) <= 0 or now - (lastThrow[player] or 0) < Config.SNOWBALL_THROW_COOLDOWN then
		return
	end
	local goal, goalVelocity
	if typeof(target) == "Instance" and target:IsA("Player") and target ~= player then
		local targetRoot = rootOf(target)
		if not targetRoot then
			return
		end
		goal = targetRoot.Position
		local v = targetRoot.AssemblyLinearVelocity
		goalVelocity = Vector3.new(v.X, 0, v.Z)
		if goalVelocity.Magnitude > 40 then
			goalVelocity = Vector3.zero -- 순간이동 등 이상한 속도는 무시
		end
	elseif isRealVector(target) then
		goal, goalVelocity = target, Vector3.zero
	else
		return
	end
	lastThrow[player] = now
	player:SetAttribute(COUNT, countOf(player) - 1)
	refreshHand(player)
	local origin, velocity = Snowball.Launch(root.CFrame, goal, goalVelocity, Config)

	-- 사람은 아래에서 따로 재므로 광선에서는 뺀다
	local exclude: { Instance } = { folder }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true -- 장식 효과처럼 닿지 않는 파트는 지나간다

	nextFlight += 1
	flights[nextFlight] = { player = player, origin = origin, velocity = velocity, t = 0, params = params }
	Remotes.SnowballEvent:FireAllClients("throw", nextFlight, player, origin, velocity)
end

local function step(dt: number)
	for id, flight in flights do
		local a = Snowball.At(flight.origin, flight.velocity, Config.SNOWBALL_GRAVITY, flight.t)
		flight.t += dt
		local b = Snowball.At(flight.origin, flight.velocity, Config.SNOWBALL_GRAVITY, flight.t)
		local wall = workspace:Raycast(a, b - a, flight.params)
		local position = wall and wall.Position
		local first = if wall then wall.Distance / math.max((b - a).Magnitude, 1e-3) else math.huge
		local victim = nil
		for _, other in Players:GetPlayers() do
			local root = other ~= flight.player and rootOf(other)
			if root then
				local distance, k = Snowball.SegmentDistance(a, b, root.Position)
				if distance <= Config.SNOWBALL_HIT_RADIUS and k < first then
					victim, first, position = other, k, a + (b - a) * k
				end
			end
		end
		if position then
			flights[id] = nil
			Remotes.SnowballEvent:FireAllClients("hit", id, flight.player, position, victim)
		elseif flight.t > FLY_SECONDS then
			flights[id] = nil
		end
	end
end

function SnowballService.Init()
	folder = Instance.new("Folder")
	folder.Name = "Snowballs"
	folder.Parent = workspace

	Remotes.ThrowSnowball.OnServerEvent:Connect(onThrow)
	Players.PlayerRemoving:Connect(function(player)
		lastThrow[player] = nil
	end)
	RunService.Heartbeat:Connect(step)

	task.spawn(function()
		task.wait(2) -- 트리 자리가 다 만들어진 뒤
		fill(Config.SNOWBALL_GROUND_COUNT)
		while true do
			task.wait(Config.SNOWBALL_RESPAWN_SECONDS)
			if #balls < Config.SNOWBALL_GROUND_COUNT then
				fill(1)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.15)
			for _, player in Players:GetPlayers() do
				pickUp(player)
				refreshHand(player)
			end
		end
	end)
end

return SnowballService
