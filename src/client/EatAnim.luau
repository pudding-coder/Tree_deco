--[[
	포장마차에서 음식을 젓가락으로 "먹방처럼" 먹는 동작

	요리가 나오면 서버(FoodService)가 캐릭터에 "Chopsticks" 특성을 켠다 → 모든 클라이언트가 그 캐릭터 오른손에 젓가락을 그린다.
	접시 주인에게는 "served"가 오고, 접시 위에 "음식을 눌러 먹어 주세요"와 남은 조각 수를 띄운다.
	음식(접시 위 투명한 상자, ClickDetector)을 누르면 서버가 { type = "bite", character, piece, time }을 모두에게 보낸다.
	  - 먹는 사람 자신의 클라이언트만 팔 애니메이션(EAT_ANIM_ID)을 튼다. 자기 캐릭터의 Animator로 튼 동작은 다른 사람에게도 보인다.
	  - 모든 클라이언트가 젓가락 끝으로 조각을 집어 입으로 옮긴다 (각자 화면에서 같은 계산을 한다)
	  0.00 쉼 → 0.15~0.42 젓가락을 접시로 뻗어 조각을 집음 → 0.75 입 앞 → 0.85 한 입 (조각이 작아지고 부스러기)
	  → 1.20 가슴 앞에 들고 씹기 → 1.55 다시 입 앞 → 1.65 마지막 한 입 (조각이 없어짐) → 2.00 쉼   (EAT_ANIM_LENGTH초 기준)
	조각을 실제로 없애는 것은 서버가 1.65에 맞춰 한다.

	이 게임은 StarterPlayer.AvatarJointUpgrade가 켜져 있어 캐릭터 관절이 Motor6D가 아니다.
	그래서 관절을 직접 돌리지 않고 애니메이션 에셋을 쓴다. 젓가락과 조각은 매 프레임 손·머리 위치로 놓는다.
	애니메이션 만들기·올리기: tools/deploy/make_eat_animation.luau, tools/deploy/upload_animation.py
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GachaUI = require(script.Parent.GachaUI)
local THEME = GachaUI.Style.THEME

local EatAnim = {}

local EAT_ANIM_ID = "rbxassetid://86685200121594" -- EatBite (오른팔을 접시로 뻗었다가 입으로 두 번 가져간다)
local EAT_ANIM_LENGTH = 2.0 -- 애니메이션 길이(초). 서버가 보낸 한 입 시간에 맞춰 빠르기를 바꾼다

-- 젓가락 모양
local STICK_LENGTH = 1.25 -- 한 짝 길이(스터드)
local STICK_THICK = 0.06
local STICK_COLOR = Color3.fromRGB(196, 150, 96) -- 나무 젓가락
local TIP_OPEN = 0.09 -- 집기 전 두 짝 끝 사이
local TIP_CLOSED = 0.025 -- 집고 있을 때
local REST_REACH = 0.75 -- 쉬는 동안 손에서 젓가락 끝까지
local MAX_REACH = 1.7 -- 손에서 이보다 먼 조각은 젓가락 끝이 여기까지만 간다

-- 한 입 동작 중 때 (EAT_ANIM_LENGTH 기준, 애니메이션 키와 맞춘다)
local T_REACH, T_GRAB, T_MOUTH1, T_BITE1, T_CHEST, T_MOUTH2, T_BITE2 = 0.15, 0.42, 0.75, 0.85, 1.20, 1.55, 1.65
local NIBBLE_SCALE = 0.6 -- 첫 입 뒤 조각 크기

local animation = Instance.new("Animation")
animation.AnimationId = EAT_ANIM_ID
local tracks = {} -- [Animator] = AnimationTrack

local folder: Folder? = nil
local eaters = {} -- [Model] = { sticks = { Part, Part }, bite = { piece, start, length, from, sizes, nibbled, hidden }? }

local function play(duration: number)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local track = tracks[animator]
	if not track then
		local ok, loaded = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if not ok then
			warn("[EatAnim] 먹는 동작을 불러오지 못했습니다:", loaded)
			return
		end
		track = loaded
		track.Priority = Enum.AnimationPriority.Action
		track.Looped = false
		tracks[animator] = track
		animator.Destroying:Connect(function()
			tracks[animator] = nil
		end)
	end
	track:Play(0.1)
	track:AdjustSpeed(EAT_ANIM_LENGTH / duration)
end

local function smooth(a: number, b: number, t: number): number
	local x = math.clamp((t - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end

local function handOf(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

-- 젓가락을 쥐는 곳과 쉬는 방향 (손가락 끝 쪽에서 조금 앞으로 기울인다)
local function grip(hand: BasePart): (Vector3, Vector3)
	local cf = hand.CFrame
	local pos = cf:PointToWorldSpace(Vector3.new(0, -hand.Size.Y / 2 + 0.08, -hand.Size.Z * 0.2))
	local dir = cf:VectorToWorldSpace(Vector3.new(0, -0.55, -0.85).Unit)
	return pos, dir
end

-- 입 자리 (머리 앞면 아래쪽)
local function mouth(character: Model): (Vector3?, Vector3?)
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return nil, nil
	end
	local s = head.Size.Y / 1.2
	return head.CFrame:PointToWorldSpace(Vector3.new(0, -0.22 * s, -head.Size.Z * 0.42)), head.CFrame.LookVector
end

local function newStick(): Part
	local p = Instance.new("Part")
	p.Name = "Chopstick"
	p.Size = Vector3.new(STICK_THICK, STICK_THICK, STICK_LENGTH)
	p.Color = STICK_COLOR
	p.Material = Enum.Material.Wood
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function placeStick(stick: Part, from: Vector3, to: Vector3)
	local d = to - from
	if d.Magnitude < 1e-3 then
		return
	end
	stick.Size = Vector3.new(STICK_THICK, STICK_THICK, d.Magnitude)
	stick.CFrame = CFrame.lookAt((from + to) / 2, to)
end

-- 조각 모양 전체 (조각 하나가 MeshPart 하나일 수도, 여러 파트일 수도 있다)
local function pieceParts(piece: Instance): { BasePart }
	local list = {}
	if piece:IsA("BasePart") then
		table.insert(list, piece)
	end
	for _, d in piece:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

-- 부스러기 몇 개 (먹는 사람 입에서)
local function crumbs(at: Vector3, color: Color3)
	local a = Instance.new("Part")
	a.Transparency = 1
	a.Size = Vector3.new(0.1, 0.1, 0.1)
	a.Anchored = true
	a.CanCollide = false
	a.CanTouch = false
	a.CanQuery = false
	a.Position = at
	a.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(0.07, 0.02)
	e.Lifetime = NumberRange.new(0.35, 0.6)
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Acceleration = Vector3.new(0, -14, 0)
	e.Rate = 0
	e.LightEmission = 0
	e.Parent = a
	e:Emit(6)
	task.delay(1, function()
		a:Destroy()
	end)
end

local function stopBite(state)
	local bite = state.bite
	state.bite = nil
	if bite and bite.piece.Parent then
		-- 서버가 없애기 전에 끝났으면(멀어짐 등) 원래 자리로 돌려 둔다
		for i, part in bite.parts do
			part.Size = bite.sizes[i]
			part.CFrame = bite.cframes[i]
			part.LocalTransparencyModifier = 0
		end
	end
end

local function removeEater(character: Model)
	local state = eaters[character]
	if not state then
		return
	end
	eaters[character] = nil
	stopBite(state)
	for _, s in state.sticks do
		s:Destroy()
	end
end

local function addEater(character: Model)
	if eaters[character] then
		return
	end
	eaters[character] = { sticks = { newStick(), newStick() }, bite = nil }
end

local function watchCharacter(character: Model)
	local function refresh()
		if character:GetAttribute("Chopsticks") == true and character.Parent then
			addEater(character)
		else
			removeEater(character)
		end
	end
	character:GetAttributeChangedSignal("Chopsticks"):Connect(refresh)
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			removeEater(character)
		end
	end)
	refresh()
end

local function startBite(character: Model, piece: Instance, length: number)
	addEater(character) -- 특성보다 먼저 올 수 있다
	local state = eaters[character]
	stopBite(state)
	local parts = pieceParts(piece)
	if #parts == 0 then
		return
	end
	local sizes, cframes = {}, {}
	for i, p in parts do
		sizes[i] = p.Size
		cframes[i] = p.CFrame
	end
	local pivot = if piece:IsA("BasePart") then piece.CFrame elseif piece:IsA("Model") then piece:GetPivot() else parts[1].CFrame
	state.bite = {
		piece = piece,
		parts = parts,
		sizes = sizes,
		cframes = cframes,
		pivot = pivot,
		start = os.clock(),
		length = length,
		nibbled = false,
		hidden = false,
	}
end

-- 조각을 pos로 옮긴다 (돌기는 그대로, 크기는 scale배)
local function movePiece(bite, pos: Vector3, scale: number)
	local to = CFrame.new(pos) * bite.pivot.Rotation
	for i, part in bite.parts do
		local rel = bite.pivot:ToObjectSpace(bite.cframes[i])
		part.Size = bite.sizes[i] * scale
		part.CFrame = to * (rel.Rotation + rel.Position * scale)
	end
end

local function update()
	for character, state in eaters do
		local hand = handOf(character)
		if not hand then
			continue
		end
		local base, restDir = grip(hand)
		local restTip = base + restDir * REST_REACH
		local tip = restTip
		local spread = TIP_OPEN
		local bite = state.bite
		if bite and not bite.piece.Parent then
			state.bite = nil
			bite = nil
		end
		if bite then
			local t = (os.clock() - bite.start) / bite.length * EAT_ANIM_LENGTH
			local m, look = mouth(character)
			if t >= EAT_ANIM_LENGTH or not m then
				stopBite(state)
			else
				local front = m + look * 0.35
				local plate = bite.pivot.Position
				local pos
				if t < T_GRAB then
					pos = plate
					tip = restTip:Lerp(plate, smooth(T_REACH, T_GRAB, t))
				elseif t < T_MOUTH1 then
					pos = plate:Lerp(front, smooth(T_GRAB, T_MOUTH1, t))
				elseif t < T_BITE1 then
					pos = front:Lerp(m, smooth(T_MOUTH1, T_BITE1, t))
				elseif t < T_CHEST then
					pos = m:Lerp(restTip, smooth(T_BITE1, T_CHEST, t))
				elseif t < T_MOUTH2 then
					pos = restTip:Lerp(front, smooth(T_CHEST, T_MOUTH2, t))
				elseif t < T_BITE2 then
					pos = front:Lerp(m, smooth(T_MOUTH2, T_BITE2, t))
				end
				if t >= T_BITE1 and not bite.nibbled then
					bite.nibbled = true
					crumbs(m, bite.parts[1].Color)
				end
				if pos then
					if t >= T_GRAB then
						tip = pos
						spread = TIP_CLOSED
					end
					movePiece(bite, pos, if bite.nibbled then NIBBLE_SCALE else 1)
				elseif not bite.hidden then
					bite.hidden = true
					crumbs(m, bite.parts[1].Color)
					for _, part in bite.parts do
						part.LocalTransparencyModifier = 1 -- 서버가 곧 없앤다
					end
				end
			end
		end
		-- 손에서 너무 먼 곳은 젓가락이 닿는 데까지만
		local toTip = tip - base
		if toTip.Magnitude > MAX_REACH then
			tip = base + toTip.Unit * MAX_REACH
			toTip = tip - base
		end
		local dir = if toTip.Magnitude > 0.05 then toTip.Unit else restDir
		-- 젓가락은 가운데쯤을 쥔다: 끝에서 STICK_LENGTH만큼 뒤가 손 뒤로 나온다
		local tail = tip - dir * STICK_LENGTH
		local side = dir:Cross(hand.CFrame.RightVector)
		side = if side.Magnitude > 0.05 then side.Unit else hand.CFrame.UpVector
		placeStick(state.sticks[1], tail + side * 0.05, tip + side * spread / 2)
		placeStick(state.sticks[2], tail - side * 0.02, tip - side * spread / 2)
	end
end

-- 접시 주인 화면: 접시 위에 안내와 남은 조각 수
local function showHint(plate: Model, total: number)
	local box = plate:WaitForChild("EatHitbox", 5)
	if not (box and box:IsA("BasePart")) then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "EatHint"
	gui.Adornee = box
	gui.Size = UDim2.fromOffset(220, 56)
	gui.StudsOffsetWorldSpace = Vector3.new(0, box.Size.Y / 2 + 1.2, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 40
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = THEME.font
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = THEME.outline
	label.TextStrokeTransparency = 0
	label.Parent = gui
	local bob = Instance.new("UIScale")
	bob.Parent = label
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local tween = TweenService:Create(bob, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.08 })
	tween:Play()
	task.spawn(function()
		while gui.Parent and plate.Parent do
			local left = 0
			for _, d in plate:GetDescendants() do
				if d:IsA("BasePart") and (d.Name == "Bite" or string.match(d.Name, "^Bite%d+$")) and d.LocalTransparencyModifier < 1 then
					left += 1
				end
			end
			left = math.min(left, total)
			if left <= 0 then
				break
			end
			label.Text = string.format("음식을 눌러 먹어 주세요\n남은 조각 %d", left)
			task.wait(0.2)
		end
		tween:Cancel()
		gui:Destroy()
	end)
end

function EatAnim.Start()
	local f = Instance.new("Folder")
	f.Name = "LocalChopsticks"
	f.Parent = workspace
	folder = f

	local function watchPlayer(p: Player)
		if p.Character then
			watchCharacter(p.Character)
		end
		p.CharacterAdded:Connect(watchCharacter)
	end
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	RunService.RenderStepped:Connect(update)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local event = remotes:WaitForChild("FoodEvent") :: RemoteEvent
	event.OnClientEvent:Connect(function(msg)
		if type(msg) ~= "table" then
			return
		end
		if msg.type == "served" then
			if typeof(msg.plate) == "Instance" and msg.plate:IsA("Model") then
				task.spawn(showHint, msg.plate, if type(msg.bites) == "number" then msg.bites else 99)
			end
			return
		end
		if msg.type ~= "bite" or typeof(msg.character) ~= "Instance" or not msg.character:IsA("Model") then
			return
		end
		local duration = if type(msg.time) == "number" and msg.time > 0.5 then msg.time else EAT_ANIM_LENGTH
		if typeof(msg.piece) == "Instance" then
			startBite(msg.character, msg.piece, duration)
		end
		if msg.character == Players.LocalPlayer.Character then
			play(duration) -- 다른 사람의 팔 동작은 그 사람 클라이언트가 틀고 Roblox가 보여 준다
		end
	end)
end

return EatAnim
