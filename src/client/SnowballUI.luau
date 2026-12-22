-- 눈뭉치 화면 (GAME_RULES.md '눈뭉치'): 꾹 눌러 조준·던지기, 날아가는 모습, 눈가루, 소리, 던지는 팔 동작
-- 던지는 법: 눈뭉치를 든 채 화면을 꾹 누르면 조준선이 나온다. 끌어서 겨냥하고 손을 떼면 던진다.
--   짧게 사람을 누르면 바로 던진다. 키보드 Q(마우스 쪽)·게임패드 L1(화면 가운데)도 누르고 있다가 떼면 던진다.
-- 개수와 맞았는지는 서버(src/server/SnowballService.luau)가 정한다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HoldPose = require(Shared:WaitForChild("HoldPose"))
local Snowball = require(Shared:WaitForChild("Snowball"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GachaUI = require(script.Parent.GachaUI)

local player = Players.LocalPlayer

local SnowballUI = {}

local COUNT = Snowball.COUNT_ATTRIBUTE
local HOLD_SECONDS = 0.25 -- 이만큼 누르고 있으면 조준 시작
local DRAG_CANCEL = 16 -- 조준이 시작되기 전에 손가락이 이만큼(픽셀) 움직이면 화면 돌리기로 본다
local AIM_SNAP = 4 -- 겨냥한 선에서 이 거리(스터드) 안의 사람에게 붙는다
local DOTS = 22 -- 조준선 점 개수
local DOT_GAP = 0.045 -- 점 사이 시간(초)
local AIM_COLOR = Color3.fromRGB(120, 200, 255)
local HIT_COLOR = Color3.fromRGB(255, 200, 60) -- 사람에게 맞는 조준일 때
local SWING_SECONDS = 0.35 -- 팔을 휘두르는 시간
local COLOR = Color3.fromRGB(235, 245, 255)
local PUFF_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

local flying = {} -- [번호] = { part, origin, velocity, start }
local swings = {} -- [캐릭터] = { arm, start }
local lastThrow = 0

local function rootOf(target: Player): BasePart?
	local character = target.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root then root :: BasePart else nil
end

----------------------------------------------------------------
-- 소리·눈가루
----------------------------------------------------------------

local function playSound(parent: Instance, pitch: number, volume: number)
	if Config.SNOW_FOOTSTEP_SOUND_ID == "" then
		return
	end
	local sound = Instance.new("Sound") -- 눈 밟는 소리를 짧게 잘라 쓴다
	sound.SoundId = Config.SNOW_FOOTSTEP_SOUND_ID
	sound.PlaybackSpeed = pitch
	sound.Volume = volume
	sound.RollOffMaxDistance = 80
	sound.Parent = parent
	sound:Play()
	task.delay(0.4, function()
		sound:Destroy()
	end)
end

local function puff(position: Vector3, big: boolean)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Parent = workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = PUFF_TEXTURE
	emitter.Color = ColorSequence.new(COLOR)
	emitter.Size = NumberSequence.new(if big then 1.1 else 0.7, 0)
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.35, 0.8)
	emitter.Speed = NumberRange.new(4, 11)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -25, 0)
	emitter.Enabled = false
	emitter.Parent = anchor
	emitter:Emit(if big then 30 else 14)
	playSound(anchor, 1.3, 0.8)
	task.delay(1.2, function()
		anchor:Destroy()
	end)
end

----------------------------------------------------------------
-- 서버가 알려 준 던지기·맞음
----------------------------------------------------------------

local function removeFlying(id: number)
	local ball = flying[id]
	if ball then
		ball.part:Destroy()
		flying[id] = nil
	end
end

local function onThrown(id: number, thrower: Player?, origin: Vector3, velocity: Vector3)
	local part = Instance.new("Part")
	part.Name = "FlyingSnowball"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(0.9, 0.9, 0.9)
	part.Color = COLOR
	part.Material = Enum.Material.Sand
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Position = origin
	part.Parent = workspace
	flying[id] = { part = part, origin = origin, velocity = velocity, start = os.clock() }

	local character = thrower and thrower.Character
	if character and character:GetAttribute(HoldPose.POSE_ATTRIBUTE) == nil then
		local ok, arm = pcall(HoldPose.Arm, character, "Right")
		if ok and arm then
			swings[character] = { arm = arm, start = os.clock() }
		end
	end
end

local function onHit(id: number, thrower: Player?, position: Vector3, victim: Player?)
	removeFlying(id)
	puff(position, victim ~= nil)
	if victim == player and thrower then
		GachaUI.ShowToast(thrower.DisplayName .. "님이 던진 눈뭉치에 맞았습니다")
	elseif victim and thrower == player then
		GachaUI.ShowToast(victim.DisplayName .. "님을 눈뭉치로 맞혔습니다")
	end
end

----------------------------------------------------------------
-- 던지기
----------------------------------------------------------------

local function throw(target: any)
	local now = os.clock()
	if (player:GetAttribute(COUNT) or 0) <= 0 or now - lastThrow < Config.SNOWBALL_THROW_COOLDOWN then
		return
	end
	if not rootOf(player) then
		return
	end
	lastThrow = now
	Remotes.ThrowSnowball:FireServer(target)
end

-- 그 광선에 처음 닿는 다른 사람
local function playerOnRay(ray: Ray): Player?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local hit = workspace:Raycast(ray.Origin, ray.Direction * (Config.SNOWBALL_RANGE + 60), params)
	local node = hit and hit.Instance
	while node and node ~= workspace do
		local other = Players:GetPlayerFromCharacter(node)
		if other then
			return if other ~= player then other else nil
		end
		node = node.Parent
	end
	return nil
end

----------------------------------------------------------------
-- 조준
----------------------------------------------------------------

local press = nil -- 누르고 있는 것 { input, kind = "mouse"|"touch"|"key", start, from }
local aim = nil -- 조준 중 { target = 겨냥한 사람 또는 자리, cameraOffset }
local dots = {} -- 조준선 점 (내 화면에만)
local marker: Part? = nil

local function previewPart(size: number): Part
	local part = Instance.new("Part")
	part.Name = "SnowballAim"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(size, size, size)
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function hidePreview()
	for _, dot in dots do
		dot.Parent = nil
	end
	if marker then
		marker.Parent = nil
	end
end

-- 지금 겨냥하는 광선
local function aimRay(): Ray
	local camera = workspace.CurrentCamera
	if press.kind == "touch" then
		return camera:ScreenPointToRay(press.input.Position.X, press.input.Position.Y)
	elseif press.kind == "key" and press.input.KeyCode == Enum.KeyCode.ButtonL1 then
		return camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	end
	local mouse = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(mouse.X, mouse.Y)
end

-- 광선에서 겨냥한 것: 선 가까이의 사람, 없으면 광선이 닿는 자리
local function aimTarget(root: BasePart): (Player?, Vector3)
	local ray = aimRay()
	local origin, direction = ray.Origin, ray.Direction.Unit
	local best, bestDistance = nil, AIM_SNAP
	for _, other in Players:GetPlayers() do
		local otherRoot = other ~= player and rootOf(other)
		if otherRoot and (otherRoot.Position - root.Position).Magnitude <= Config.SNOWBALL_RANGE then
			local offset = otherRoot.Position - origin
			local along = offset:Dot(direction)
			local distance = (offset - direction * along).Magnitude
			if along > 0 and distance < bestDistance then
				best, bestDistance = other, distance
			end
		end
	end
	if best then
		return best, (rootOf(best) :: BasePart).Position
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	params.RespectCanCollide = true
	local hit = workspace:Raycast(origin, direction * 400, params)
	return nil, if hit then hit.Position else origin + direction * Config.SNOWBALL_RANGE
end

-- 서버와 같은 식으로 날아갈 길을 그린다
local function drawPreview(root: BasePart)
	local victim, goal = aimTarget(root)
	aim.target = victim or goal
	local velocity = Vector3.zero
	if victim then
		local v = (rootOf(victim) :: BasePart).AssemblyLinearVelocity
		velocity = Vector3.new(v.X, 0, v.Z)
		if velocity.Magnitude > 40 then
			velocity = Vector3.zero
		end
	end
	local origin, launch = Snowball.Launch(root.CFrame, goal, velocity, Config)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true

	local points, landing, hitsPlayer = {}, nil, false
	local a = origin
	for i = 1, DOTS * 3 do
		local b = Snowball.At(origin, launch, Config.SNOWBALL_GRAVITY, i * DOT_GAP)
		local wall = workspace:Raycast(a, b - a, params)
		local first = if wall then wall.Distance / math.max((b - a).Magnitude, 1e-3) else math.huge
		for _, other in Players:GetPlayers() do
			local otherRoot = other ~= player and rootOf(other)
			if otherRoot then
				-- 걷는 사람은 그 시간만큼 움직인 자리로 잰다
				local at = otherRoot.Position + (if other == victim then velocity * (i * DOT_GAP) else Vector3.zero)
				local distance, k = Snowball.SegmentDistance(a, b, at)
				if distance <= Config.SNOWBALL_HIT_RADIUS and k < first then
					landing, first, hitsPlayer = a + (b - a) * k, k, true
				end
			end
		end
		if not landing and wall then
			landing = wall.Position
		end
		if landing then
			break
		end
		if i <= DOTS then
			table.insert(points, b)
		end
		a = b
	end

	local color = if hitsPlayer then HIT_COLOR else AIM_COLOR
	for i = 1, DOTS do
		local dot = dots[i]
		if not dot then
			dot = previewPart(0.35)
			dots[i] = dot
		end
		if points[i] then
			dot.Position = points[i]
			dot.Color = color
			dot.Parent = workspace
		else
			dot.Parent = nil
		end
	end
	local ring = marker or previewPart(1.4)
	marker = ring
	ring.Transparency = 0.45
	ring.Color = color
	ring.Position = landing or a
	ring.Parent = workspace
end

local function stopAim()
	if aim and aim.cameraOffset then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
	aim, press = nil, nil
	hidePreview()
end

local function canThrow(): boolean
	return (player:GetAttribute(COUNT) or 0) > 0 and rootOf(player) ~= nil
end

local function startPress(input: InputObject, kind: string)
	if press or not canThrow() then
		return
	end
	press = { input = input, kind = kind, start = os.clock(), from = input.Position }
end

local function endPress()
	if aim then
		local target = aim.target
		stopAim()
		if target then
			throw(target)
		end
		return
	end
	local current = press
	press = nil
	-- 짧게 누른 것: 그 자리에 사람이 있으면 바로 던진다
	if current and current.kind ~= "key" and os.clock() - current.start < HOLD_SECONDS then
		local camera = workspace.CurrentCamera
		local p = current.input.Position
		local target = playerOnRay(camera:ScreenPointToRay(p.X, p.Y))
		if target then
			throw(target)
		end
	end
end

local function updateAim()
	if not press then
		return
	end
	if not canThrow() then
		stopAim()
		return
	end
	local root = rootOf(player) :: BasePart
	local camera = workspace.CurrentCamera
	if not aim then
		if press.kind == "touch" then
			if (press.input.Position - press.from).Magnitude > DRAG_CANCEL then
				press = nil -- 화면을 돌리는 중이다
				return
			end
			-- 왼쪽 아래는 이동 조이스틱 자리라 조준하지 않는다
			local size = camera.ViewportSize
			if press.from.X < size.X * 0.4 and press.from.Y > size.Y * 0.35 then
				return
			end
		end
		if press.kind ~= "key" and os.clock() - press.start < HOLD_SECONDS then
			return
		end
		aim = {}
		-- 폰은 끌면 화면이 돌아가므로 조준하는 동안 카메라를 붙잡는다 (캐릭터는 따라간다)
		if press.kind == "touch" and camera.CameraType == Enum.CameraType.Custom then
			aim.cameraOffset = camera.CFrame - root.Position
			camera.CameraType = Enum.CameraType.Scriptable
		end
	end
	if aim.cameraOffset then
		camera.CFrame = aim.cameraOffset + root.Position
	end
	drawPreview(root)
end

----------------------------------------------------------------
-- 화면
----------------------------------------------------------------

-- 몇 개 들었는지와 던지는 법 (누르는 버튼이 아니다)
local function buildCounter()
	local style = GachaUI.Style
	local gui = Instance.new("ScreenGui")
	gui.Name = "SnowballGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- 다른 창이 위에 덮는다
	local counter = style.label({
		Text = "",
		TextSize = 16,
		Size = UDim2.fromOffset(320, 24),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Parent = gui,
	})
	gui.Parent = player:WaitForChild("PlayerGui")

	local before = player:GetAttribute(COUNT) or 0
	local told = false
	local function refresh()
		local count = player:GetAttribute(COUNT) or 0
		counter.Visible = count > 0
		counter.Text = `눈뭉치 {count}/{Config.SNOWBALL_CARRY_MAX} · 꾹 눌러 조준`
		if count > before then
			local root = rootOf(player)
			if root then
				playSound(root, 1.6, 0.5)
			end
			if not told then
				told = true
				GachaUI.ShowToast("눈뭉치를 주웠습니다. 화면을 꾹 눌러 조준하고 떼면 던집니다")
			end
		end
		before = count
	end
	player:GetAttributeChangedSignal(COUNT):Connect(refresh)
	refresh()
end

function SnowballUI.Start()
	buildCounter()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			startPress(input, "mouse")
		elseif input.UserInputType == Enum.UserInputType.Touch then
			startPress(input, "touch")
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL1 then
			startPress(input, "key")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not press then
			return
		end
		local same
		if press.kind == "touch" then
			same = input == press.input
		elseif press.kind == "mouse" then
			same = input.UserInputType == Enum.UserInputType.MouseButton1
		else
			same = input.KeyCode == press.input.KeyCode
		end
		if same then
			endPress()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(stopAim)
	RunService:BindToRenderStep("SnowballAim", Enum.RenderPriority.Camera.Value + 1, updateAim)

	Remotes.SnowballEvent.OnClientEvent:Connect(function(kind, ...)
		if kind == "throw" then
			onThrown(...)
		elseif kind == "hit" then
			onHit(...)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for id, ball in flying do
			local t = now - ball.start
			if t > 5 then
				removeFlying(id) -- 아무것도 맞지 않았다
			else
				ball.part.Position = Snowball.At(ball.origin, ball.velocity, Config.SNOWBALL_GRAVITY, t)
			end
		end
	end)
	-- 팔 휘두르기: 위로 든 팔을 앞으로 내린다 (애니메이션 뒤에 덮어쓴다)
	RunService.Stepped:Connect(function()
		local now = os.clock()
		for character, swing in swings do
			local k = (now - swing.start) / SWING_SECONDS
			if k >= 1 or not character.Parent then
				swings[character] = nil
			else
				pcall(HoldPose.Apply, swing.arm, 170 - 130 * k, 0)
			end
		end
	end)
end

return SnowballUI
