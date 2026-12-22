-- 가방 장식 손에 들기 (GAME_RULES.md '손에 들기')
-- 가방에서 장식을 골라 '손에 들기'를 누르면 캐릭터가 그 장식을 들고 다닌다. 다른 사람에게도 보인다.
-- 오너먼트·토퍼는 오른손으로 앞으로 들고, 띠는 두 손을 앞으로 뻗어 그 사이에 늘어뜨린다.
-- 들고 있어도 가방에서 빠지지 않는다. 팔거나 트리에 걸어 가방에서 없어지면 저절로 내려놓는다.
-- 팔 자세: 캐릭터 속성 HeldPose를 붙이면 각 화면(src/client/HeldPose.luau)이 매 프레임 팔을 그 자세로 고정한다.
-- 손 자리는 src/shared/HoldPose.luau로 서버와 화면이 똑같이 계산하므로, 장식·띠 줄 끝이 손에 맞는다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local TreeService = require(script.Parent.TreeService)
local HoldPose = require(Shared:WaitForChild("HoldPose"))
local TraitEffects = require(script.Parent.TraitEffects)

local HoldService = {}

local HELD_NAME = "HeldDecoration" -- 캐릭터 안 모델 이름
local HELD_ATTRIBUTE = "HeldStack" -- 캐릭터 속성: 들고 있는 가방 칸 키 (화면 버튼 글자용)
local HELD_SIZE = { Topper = 2.6, Ornament = 1.8 } -- 손에 든 모델의 가장 긴 변(스터드). 장식 size·크기 배수를 곱한다
local HELD_SIZE_MAX = 4 -- 아무리 커도 이 이상은 줄인다
-- 팔 드는 각도는 src/shared/HoldPose.luau의 RAISE·SPREAD (화면에서도 같은 값으로 팔을 고정한다)
local TALL_RATIO = 1.3 -- 세로가 가로·앞뒤보다 이만큼 길면 세로로 긴 장식: 윗부분(머리 쪽)을 잡고 아래로 늘어뜨린다
local TALL_GRIP = 0.15 -- 세로로 긴 장식을 잡는 곳: 위에서부터 높이의 이 비율
local GARLAND_SAG = 0.7 -- 두 손 사이 띠가 가운데에서 처지는 깊이(스터드)
local GARLAND_BEADS = 9 -- 띠에 다는 모델(또는 전구) 수
local GARLAND_BEAD_SIZE = 0.6 -- 띠 모델 하나의 가장 긴 변(스터드)
local GARLAND_WIRE_COLOR = Color3.fromRGB(30, 45, 30)
local REQUEST_COOLDOWN = 0.5

local held = {} -- [Player] = { key, model }
local lastRequest = {} -- [Player] = 시각

local function fail(reason: string)
	return { ok = false, reason = reason }
end

-- 팔을 못 찾는 몸: 손 대신 몸통 앞에 붙인다 (몸통 기준 자리)
local FALLBACK_RIGHT = Vector3.new(0.6, -0.2, -1.4)
local FALLBACK_LEFT = Vector3.new(-0.6, -0.2, -1.4)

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
local function buildOneHand(character: Model, torso: BasePart, stack, deco, trait, useArms: boolean)
	local arm = if useArms then HoldPose.Arm(character, "Right") else nil
	local degrees, spread = HoldPose.RAISE.one, HoldPose.SPREAD.one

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

	-- 몸통 기준 자리. 똑바로 세우고 정면(-Z)이 앞을 보게 한다
	-- 세로로 긴 장식은 윗부분(머리 쪽)을 손에 쥐고 아래로 늘어뜨리고, 나머지는 손 위에 올린다
	local handCF = if arm then HoldPose.HandInTorso(arm, degrees, spread) else CFrame.identity
	local tip = if arm then handCF:PointToWorldSpace(arm.tip) else FALLBACK_RIGHT
	local _, size = model:GetBoundingBox()
	local tall = size.Y > math.max(size.X, size.Z) * TALL_RATIO
	local up = if tall then -(size.Y / 2 - size.Y * TALL_GRIP) else size.Y / 2 - 0.15
	local want = CFrame.new(tip + Vector3.new(0, up, -0.1)) * CFrame.Angles(0, math.rad(deco.turn or 0), 0)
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
	return holder, if arm then "one" else nil
end

-- 띠: 두 손을 앞으로 뻗고 그 사이에 늘어진 줄 (줄에 띠 모델이나 전구를 단다)
local function buildTwoHands(character: Model, torso: BasePart, stack, deco, trait, useArms: boolean)
	local left, right = nil, nil
	if useArms then
		left, right = HoldPose.Arm(character, "Left"), HoldPose.Arm(character, "Right")
		if not (left and right) then
			left, right = nil, nil
		end
	end
	local degrees, spread = HoldPose.RAISE.two, HoldPose.SPREAD.two
	local a = if left then HoldPose.HandInTorso(left, degrees, spread):PointToWorldSpace(left.tip) else FALLBACK_LEFT - Vector3.new(0.5, 0, 0)
	local b = if right then HoldPose.HandInTorso(right, degrees, spread):PointToWorldSpace(right.tip) else FALLBACK_RIGHT + Vector3.new(0.5, 0, 0)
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
	return holder, if left then "two" else nil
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
	local character = player.Character
	if character then
		character:SetAttribute(HELD_ATTRIBUTE, nil)
		character:SetAttribute(HoldPose.POSE_ATTRIBUTE, nil)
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
	local model, pose
	for _, useArms in { true, false } do
		local ok, result, resultPose = pcall(function()
			if deco.area == "Garland" then
				return buildTwoHands(character, torso, stack, deco, trait, useArms)
			end
			return buildOneHand(character, torso, stack, deco, trait, useArms)
		end)
		if ok and result then
			model, pose = result, resultPose
			break
		end
		warn("[Hold] 장식을 손에 들지 못했습니다:", deco.id, if useArms then "(팔 들기)" else "(몸통 앞)", result)
	end
	if not model then
		return fail("장식을 손에 들지 못했습니다. 잠시 후에 다시 해 주세요")
	end
	model.Parent = character
	held[player] = { key = key, model = model }
	character:SetAttribute(HELD_ATTRIBUTE, key)
	character:SetAttribute(HoldPose.POSE_ATTRIBUTE, pose) -- 각 화면이 이 자세로 팔을 고정한다 (src/client/HeldPose.luau)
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
