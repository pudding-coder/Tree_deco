-- 눈뭉치 화면 (GAME_RULES.md '눈뭉치'): 던지기 버튼·겨냥, 날아가는 모습, 눈가루, 소리, 던지는 팔 동작
-- 던지는 법: 사람을 클릭(터치)하거나, `던지기` 버튼(Q 키, 패드 왼쪽 위 버튼)을 누른다.
--   버튼으로 던지면 보는 쪽(마우스가 있으면 마우스 쪽)에서 가장 가까운 방향의 사람을 겨냥하고, 없으면 그쪽 앞으로 던진다.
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
local AIM_CONE = 0.9 -- 겨냥 방향과 이만큼(코사인) 가까운 사람을 노린다. 약 26도
local FREE_THROW = 35 -- 겨냥한 사람이 없을 때 던지는 거리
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

local function playerAt(x: number, y: number, touch: boolean): Player?
	local camera = workspace.CurrentCamera
	-- 입력 좌표는 Roblox 위쪽 막대를 뺀 값이다. 터치는 막대를 포함한 값일 수도 있어 둘 다 본다
	return playerOnRay(camera:ScreenPointToRay(x, y)) or (if touch then playerOnRay(camera:ViewportPointToRay(x, y)) else nil)
end

local function throwAhead(useMouse: boolean)
	local root = rootOf(player)
	if not root then
		return
	end
	local camera = workspace.CurrentCamera
	local origin, direction = camera.CFrame.Position, camera.CFrame.LookVector
	if useMouse then
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		origin, direction = ray.Origin, ray.Direction.Unit
	end
	local best, bestDot = nil, AIM_CONE
	for _, other in Players:GetPlayers() do
		local otherRoot = other ~= player and rootOf(other)
		if otherRoot and (otherRoot.Position - root.Position).Magnitude <= Config.SNOWBALL_RANGE then
			local dot = (otherRoot.Position - origin).Unit:Dot(direction)
			if dot > bestDot then
				best, bestDot = other, dot
			end
		end
	end
	if best then
		throw(best)
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	flat = if flat.Magnitude > 0.05 then flat.Unit else root.CFrame.LookVector
	throw(root.Position + flat * FREE_THROW)
end

----------------------------------------------------------------
-- 화면
----------------------------------------------------------------

local function buildButton()
	local style = GachaUI.Style
	local gui = Instance.new("ScreenGui")
	gui.Name = "SnowballGui"
	gui.ResetOnSpawn = false
	local button = style.button({
		Name = "Throw",
		Text = "",
		TextSize = 18,
		Size = UDim2.fromOffset(130, 52),
		AnchorPoint = Vector2.new(1, 1),
		-- 폰에서는 점프 버튼 왼쪽, 컴퓨터에서는 오른쪽 아래
		Position = if UserInputService.TouchEnabled then UDim2.new(1, -185, 1, -24) else UDim2.new(1, -20, 1, -20),
		Parent = gui,
	})
	button.Visible = false
	button.Activated:Connect(function()
		throwAhead(false)
	end)
	gui.Parent = player:WaitForChild("PlayerGui")

	local before = player:GetAttribute(COUNT) or 0
	local told = false
	local function refresh()
		local count = player:GetAttribute(COUNT) or 0
		button.Visible = count > 0
		button.Text = `던지기 {count}/{Config.SNOWBALL_CARRY_MAX}` .. (if UserInputService.KeyboardEnabled then " [Q]" else "")
		if count > before then
			local root = rootOf(player)
			if root then
				playSound(root, 1.6, 0.5)
			end
			if not told then
				told = true
				GachaUI.ShowToast("눈뭉치를 주웠습니다. 사람을 누르면 던집니다")
			end
		end
		before = count
	end
	player:GetAttributeChangedSignal(COUNT):Connect(refresh)
	refresh()
end

function SnowballUI.Start()
	buildButton()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			throwAhead(true)
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			throwAhead(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and (player:GetAttribute(COUNT) or 0) > 0 then
			local target = playerAt(input.Position.X, input.Position.Y, false)
			if target then
				throw(target)
			end
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, processed)
		if not processed and (player:GetAttribute(COUNT) or 0) > 0 then
			local target = playerAt(position.X, position.Y, true)
			if target then
				throw(target)
			end
		end
	end)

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
