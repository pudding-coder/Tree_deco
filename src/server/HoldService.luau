-- 가방 장식 손에 들기 (GAME_RULES.md '손에 들기')
-- 가방에서 장식을 골라 '손에 들기'를 누르면 캐릭터가 그 장식을 들고 다닌다. 다른 사람에게도 보인다.
-- 오너먼트·토퍼는 오른손으로 앞으로 들고, 띠는 두 손을 앞으로 뻗어 그 사이에 늘어뜨린다.
-- 들고 있어도 가방에서 빠지지 않는다. 팔거나 트리에 걸어 가방에서 없어지면 저절로 내려놓는다.
-- 팔 자세: 어깨 관절(Motor6D)의 C0을 앞으로 돌려 둔다(애니메이션은 그 위에 더해진다). 내려놓으면 원래대로.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local TreeService = require(script.Parent.TreeService)
local TraitEffects = require(script.Parent.TraitEffects)

local HoldService = {}

local HELD_NAME = "HeldDecoration" -- 캐릭터 안 모델 이름
local HELD_ATTRIBUTE = "HeldStack" -- 캐릭터 속성: 들고 있는 가방 칸 키 (화면 버튼 글자용)
local HELD_SIZE = { Topper = 2.6, Ornament = 1.8 } -- 손에 든 모델의 가장 긴 변(스터드). 장식 size·크기 배수를 곱한다
local HELD_SIZE_MAX = 4 -- 아무리 커도 이 이상은 줄인다
local ONE_HAND_RAISE = 70 -- 오른팔을 앞으로 드는 각도(도)
local TWO_HAND_RAISE = 60 -- 띠를 들 때 두 팔을 앞으로 드는 각도(도)
local GARLAND_SAG = 1.1 -- 두 손 사이 띠가 가운데에서 처지는 깊이(스터드)
local GARLAND_BEADS = 9 -- 띠에 다는 모델(또는 전구) 수
local GARLAND_BEAD_SIZE = 0.6 -- 띠 모델 하나의 가장 긴 변(스터드)
local GARLAND_WIRE_COLOR = Color3.fromRGB(30, 45, 30)
local REQUEST_COOLDOWN = 0.5

local held = {} -- [Player] = { key, model, joints = { [Motor6D] = 원래 C0 } }
local lastRequest = {} -- [Player] = 시각

local function fail(reason: string)
	return { ok = false, reason = reason }
end

----------------------------------------------------------------
-- 몸 구조 (R15·R6)
----------------------------------------------------------------

-- 관절: 예전 몸(Motor6D: C0·C1)과 새 몸(AnimationConstraint: Attachment0·Attachment1, "아바타 관절 업그레이드") 둘 다 다룬다
-- c0 = Part0 기준 관절 자리, c1 = Part1 기준 관절 자리. Part1 = Part0 * c0 * (애니메이션) * c1:Inverse()
local function jointC0(joint): CFrame
	return if joint:IsA("Motor6D") then joint.C0 else joint.Attachment0.CFrame
end
local function jointC1(joint): CFrame
	return if joint:IsA("Motor6D") then joint.C1 else joint.Attachment1.CFrame
end
local function setJointC0(joint, cf: CFrame)
	if joint:IsA("Motor6D") then
		joint.C0 = cf
	else
		joint.Attachment0.CFrame = cf
	end
end
local function jointPart1(joint): Instance?
	if joint:IsA("Motor6D") then
		return joint.Part1
	end
	return joint.Attachment1 and joint.Attachment1.Parent
end

-- limb을 몸에 잇는 관절 (limb 안이나 캐릭터 어디에 있든 찾는다)
local function findJoint(character: Model, limb: Instance?)
	if not limb then
		return nil
	end
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") or (d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1) then
			if jointPart1(d) == limb then
				return d
			end
		end
	end
	return nil
end

-- 팔 하나: 어깨 관절, 손까지 이어지는 관절들, 손 파츠(붙일 곳), 손 끝 위치(손 파츠 기준)
local function armOf(character: Model, side: string)
	local r15Hand = character:FindFirstChild(side .. "Hand")
	if r15Hand and r15Hand:IsA("BasePart") then
		local shoulder = findJoint(character, character:FindFirstChild(side .. "UpperArm"))
		local elbow = findJoint(character, character:FindFirstChild(side .. "LowerArm"))
		local wrist = findJoint(character, r15Hand)
		if not (shoulder and elbow and wrist) then
			return nil
		end
		return { shoulder = shoulder, chain = { elbow, wrist }, hand = r15Hand, tip = Vector3.new(0, -r15Hand.Size.Y / 2, 0) }
	end
	local arm = character:FindFirstChild(side .. " Arm")
	local shoulder = findJoint(character, arm)
	if not (arm and arm:IsA("BasePart") and shoulder) then
		return nil
	end
	return { shoulder = shoulder, chain = {}, hand = arm, tip = Vector3.new(0, -arm.Size.Y / 2, 0) }
end

-- 어깨를 앞으로 들어 올린 자리 (몸통 X축으로 어깨 자리에서 돌린다. 관절 축과 상관없이 같게 움직인다)
local function raisedC0(c0: CFrame, degrees: number): CFrame
	return CFrame.new(c0.Position) * CFrame.Angles(math.rad(degrees), 0, 0) * c0.Rotation
end

-- 팔을 든다. 원래 값을 joints에 적어 두고, 내려놓을 때 되돌린다
local function raiseArm(arm, degrees: number, joints)
	joints[arm.shoulder] = jointC0(arm.shoulder)
	setJointC0(arm.shoulder, raisedC0(jointC0(arm.shoulder), degrees))
end

-- 애니메이션이 없을 때 몸통(어깨 관절 Part0) 기준 손 파츠 자리
local function handInTorso(arm): CFrame
	local cf = jointC0(arm.shoulder) * jointC1(arm.shoulder):Inverse()
	for _, joint in arm.chain do
		cf = cf * jointC0(joint) * jointC1(joint):Inverse()
	end
	return cf
end

-- 팔 관절을 못 찾는 몸: 손 대신 몸통 앞에 붙인다
local FALLBACK_RIGHT = { hand = nil, tip = Vector3.new(0.6, -0.2, -1.4) }
local FALLBACK_LEFT = { hand = nil, tip = Vector3.new(-0.6, -0.2, -1.4) }

----------------------------------------------------------------
-- 모양 만들기
----------------------------------------------------------------

-- 모델 파츠를 모두 붙이고(가장 큰 파츠 기준) 물리에 영향이 없게 한다. 기준 파츠를 돌려준다
local function weldTogether(model: Model, root: BasePart)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
			d.CastShadow = false
			if d ~= root then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = root
				weld.Part1 = d
				weld.Parent = d
			end
		end
	end
end

local function newRoot(cf: CFrame, parent: Instance): BasePart
	local root = Instance.new("Part")
	root.Name = "HeldRoot"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.CFrame = cf
	root.Parent = parent
	return root
end

local function scaleTo(model: Model, longestTarget: number)
	local _, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * longestTarget / longest)
	end
end

-- 오너먼트·토퍼: 오른손 위에 올려 든다. 정면(-Z)이 캐릭터 앞을 본다
local function buildOneHand(character: Model, torso: BasePart, stack, deco, trait, joints, useArms: boolean)
	local arm = if useArms then armOf(character, "Right") else nil
	if arm then
		local ok = pcall(raiseArm, arm, ONE_HAND_RAISE, joints)
		if not ok then
			arm = nil
		end
	end

	local holder = Instance.new("Model")
	holder.Name = HELD_NAME
	local target = math.min(HELD_SIZE[deco.area] * deco.size * Catalog.SizeOf(stack.s).scale, HELD_SIZE_MAX)
	local model, primary = TreeService.CloneDecorationModel(deco)
	if model then
		TreeService.DimModel(model, 0.35, 0.5)
		scaleTo(model, target)
	else
		model = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(1, 1, 1) * math.min(target, 1.6)
		ball.Parent = model
		TreeService.DecorateLook(ball, deco, trait, false)
	end
	model.Parent = holder

	-- 몸통 기준: 손 끝 바로 위에 모델 아래쪽이 오게
	local handCF = if arm then handInTorso(arm) else CFrame.identity
	local tip = if arm then handCF:PointToWorldSpace(arm.tip) else FALLBACK_RIGHT.tip
	local _, size = model:GetBoundingBox()
	local want = CFrame.new(tip + Vector3.new(0, size.Y / 2 - 0.15, -0.1)) * CFrame.Angles(0, math.rad(deco.turn or 0), 0)
	local world = torso.CFrame * want
	local box = model:GetBoundingBox()
	model:PivotTo(world * box:ToObjectSpace(model:GetPivot()))
	local root = newRoot(world, holder)
	weldTogether(holder, root)
	local weld = Instance.new("Weld")
	weld.Part0 = if arm then arm.hand else torso
	weld.Part1 = root
	weld.C0 = handCF:Inverse() * want
	weld.Parent = root
	model.PrimaryPart = primary
	TraitEffects.Apply(model, trait)
	return holder
end

-- 띠: 두 손을 앞으로 뻗고 그 사이에 늘어진 줄 (줄에 띠 모델이나 전구를 단다)
local function buildTwoHands(character: Model, torso: BasePart, stack, deco, trait, joints, useArms: boolean)
	local left, right = nil, nil
	if useArms then
		left, right = armOf(character, "Left"), armOf(character, "Right")
	end
	if left and right then
		local ok = pcall(function()
			raiseArm(left, TWO_HAND_RAISE, joints)
			raiseArm(right, TWO_HAND_RAISE, joints)
		end)
		if not ok then
			left, right = nil, nil
		end
	else
		left, right = nil, nil
	end
	local a = if left then handInTorso(left):PointToWorldSpace(left.tip) else FALLBACK_LEFT.tip - Vector3.new(0.5, 0, 0)
	local b = if right then handInTorso(right):PointToWorldSpace(right.tip) else FALLBACK_RIGHT.tip + Vector3.new(0.5, 0, 0)
	local mid = (a + b) / 2 - Vector3.new(0, GARLAND_SAG, 0)
	local function at(t: number): Vector3 -- 두 손 사이 늘어진 곡선 (몸통 기준)
		return (1 - t) ^ 2 * a + 2 * (1 - t) * t * (2 * mid - (a + b) / 2) + t ^ 2 * b
	end

	local holder = Instance.new("Model")
	holder.Name = HELD_NAME
	local root = newRoot(torso.CFrame, holder)
	-- 전선
	local steps = 12
	for k = 0, steps - 1 do
		local p, q = torso.CFrame:PointToWorldSpace(at(k / steps)), torso.CFrame:PointToWorldSpace(at((k + 1) / steps))
		local wire = Instance.new("Part")
		wire.Name = "Wire"
		wire.Size = Vector3.new(0.1, 0.1, (q - p).Magnitude)
		wire.CFrame = CFrame.lookAt((p + q) / 2, q)
		wire.Color = GARLAND_WIRE_COLOR
		wire.Parent = holder
	end
	-- 모델(또는 전구)을 줄 아래에 단다
	local bead = TreeService.CloneDecorationModel(deco)
	local choices: { Model } = {}
	if bead and bead:GetAttribute("BeadCycle") == true then
		for _, child in bead:GetChildren() do
			if child:IsA("Model") then
				table.insert(choices, child)
			end
		end
		table.sort(choices, function(x, y)
			return x.Name < y.Name
		end)
	end
	for i = 1, GARLAND_BEADS do
		local p = torso.CFrame:PointToWorldSpace(at(i / (GARLAND_BEADS + 1)))
		local facing = CFrame.new(p) * torso.CFrame.Rotation
		if bead then
			local source = if #choices > 0 then choices[(i - 1) % #choices + 1] else bead
			local copy = source:Clone()
			scaleTo(copy, GARLAND_BEAD_SIZE * deco.size)
			local box, size = copy:GetBoundingBox()
			local want = facing * CFrame.Angles(0, math.rad(deco.turn or 0), 0) * CFrame.new(0, -size.Y / 2, 0)
			copy:PivotTo(want * box:ToObjectSpace(copy:GetPivot()))
			TreeService.DimModel(copy, 0.35, 0.5, i % 3 ~= 1)
			copy.Parent = holder
		else
			local ball = Instance.new("Part")
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.new(0.3, 0.3, 0.3)
			ball.CFrame = facing * CFrame.new(0, -0.17, 0)
			TreeService.DecorateLook(ball, deco, trait, false)
			ball.Parent = holder
		end
	end
	if bead then
		bead:Destroy()
	end
	weldTogether(holder, root)
	local weld = Instance.new("Weld")
	weld.Part0 = torso
	weld.Part1 = root
	weld.Parent = root
	-- 특성 효과는 줄 가운데에 하나
	if trait.effect then
		local band = newRoot(torso.CFrame * CFrame.new(at(0.5)), holder)
		band.Name = "TraitBand"
		band.Size = Vector3.new(0.6, 0.6, (b - a).Magnitude)
		band.CFrame = torso.CFrame * CFrame.lookAt(at(0.5), at(0.5) + (b - a))
		band.Anchored = false
		band.CanCollide = false
		band.CanTouch = false
		band.CanQuery = false
		band.Massless = true
		local bandWeld = Instance.new("WeldConstraint")
		bandWeld.Part0 = root
		bandWeld.Part1 = band
		bandWeld.Parent = band
		TraitEffects.Apply(band, trait, { radius = 0.5, rateScale = 0.5, light = true })
	end
	return holder
end

----------------------------------------------------------------
-- 들기·내려놓기
----------------------------------------------------------------

local function drop(player: Player)
	local info = held[player]
	held[player] = nil
	if not info then
		return
	end
	if info.model then
		info.model:Destroy()
	end
	for joint, c0 in info.joints do
		if joint.Parent then
			pcall(setJointC0, joint, c0)
		end
	end
	local character = player.Character
	if character then
		character:SetAttribute(HELD_ATTRIBUTE, nil)
	end
end

local function pickUp(player: Player, key: string)
	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end
	local stack = PlayerData.FindStack(profile, key)
	if not stack or stack.c <= 0 or not PlayerData.IsKnownStack(stack) then
		return fail("가방에 없는 장식입니다")
	end
	local deco = Catalog.DecorationById[stack.d]
	local trait = Catalog.TraitById[stack.t]
	if not deco or not trait then
		return fail("가방에 없는 장식입니다")
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
	if not (humanoid and humanoid.Health > 0 and torso and torso:IsA("BasePart")) then
		return fail("지금은 들 수 없습니다")
	end
	drop(player)
	-- 먼저 팔을 들어 손에 붙여 보고, 안 되면(몸 구조가 달라서 등) 팔은 그대로 두고 몸통 앞에 붙인다
	local model, joints
	for _, useArms in { true, false } do
		joints = {}
		local ok, result = pcall(function()
			if deco.area == "Garland" then
				return buildTwoHands(character, torso, stack, deco, trait, joints, useArms)
			end
			return buildOneHand(character, torso, stack, deco, trait, joints, useArms)
		end)
		if ok and result then
			model = result
			break
		end
		warn("[Hold] 장식을 손에 들지 못했습니다:", deco.id, if useArms then "(팔 들기)" else "(몸통 앞)", result)
		for joint, c0 in joints do
			pcall(setJointC0, joint, c0)
		end
	end
	if not model then
		return fail("장식을 손에 들지 못했습니다. 잠시 후에 다시 해 주세요")
	end
	model.Parent = character
	held[player] = { key = key, model = model, joints = joints }
	character:SetAttribute(HELD_ATTRIBUTE, key)
	return { ok = true, holding = key, name = Catalog.ItemName(deco, trait, stack.s) }
end

-- key가 문자열이면 그 칸을 들고(이미 들고 있으면 내려놓고), nil이면 내려놓는다
local function onHold(player: Player, key: any)
	if key ~= nil and type(key) ~= "string" then
		return fail("잘못된 요청입니다")
	end
	local now = os.clock()
	if (lastRequest[player] or 0) > now then
		return fail("잠시 후에 다시 눌러 주세요")
	end
	lastRequest[player] = now + REQUEST_COOLDOWN
	if key == nil or (held[player] and held[player].key == key) then
		drop(player)
		return { ok = true, holding = nil }
	end
	return pickUp(player, key)
end

function HoldService.Init()
	Remotes.HoldItem.OnServerInvoke = onHold
	Players.PlayerRemoving:Connect(function(player)
		held[player] = nil
		lastRequest[player] = nil
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			held[player] = nil -- 새 캐릭터는 아무것도 들고 있지 않다
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			held[player] = nil
		end)
	end
	-- 팔거나 트리에 걸어 가방에서 없어지면 내려놓는다
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, info in held do
				local profile = PlayerData.Get(player)
				local stack = profile and PlayerData.FindStack(profile, info.key)
				if not stack or stack.c <= 0 or not (info.model and info.model.Parent) then
					drop(player)
				end
			end
		end
	end)
end

HoldService.Drop = drop

return HoldService
