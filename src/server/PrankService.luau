-- 트리 장난 (GAME_RULES.md '트리 장난')
-- 거치대(Workspace.MapDecor.PrankStands)에서 성냥·중력봉·휴지·양동이를 하나 집어 다른 사람 트리에 쓴다.
-- 누가 무엇을 들었는지, 어느 트리에 어떤 장난이 언제 끝나는지는 모두 여기서 정하고 저장하지 않는다.
-- 트리·장식은 서버에서 전혀 바꾸지 않는다. 플롯 모델에 속성만 적어 두면 각 화면(src/client/PrankFx.luau)이 그 모습을 그린다:
--   PrankKind(Fire/Gravity/Tissue), PrankStart·PrankEnd(서버 시각), PrankFrom(쓴 사람 자리), PrankAllowed(주인 허용)
-- 버튼은 각 화면(src/client/PrankUI.luau)이 띄우고, 누르면 Remotes.Prank로 부탁한다. 검사는 모두 여기서 한다.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local GachaService = require(script.Parent.GachaService)
local HoldService = require(script.Parent.HoldService)

local PrankService = {}

local ITEM_ATTRIBUTE = "PrankItem" -- 캐릭터·Tool 속성: 들고 있는 아이템 (화면 버튼용)
local FILLED_ATTRIBUTE = "PrankFilled" -- 양동이에 물이 있는지
local TOOL_TAG = "PrankTool" -- 화면이 고리 돌리기·물 출렁임을 붙일 Tool
local REQUEST_COOLDOWN = 0.25
local TICK = 0.5

local ITEMS = {
	Match = { name = "마법 성냥", model = "PrankMatch", prank = "Fire", seconds = Config.PRANK_FIRE_SECONDS, notice = "%s 님이 내 트리에 불을 붙였습니다. 물이 담긴 양동이로 끌 수 있습니다" },
	Wand = { name = "중력봉", model = "PrankWand", prank = "Gravity", seconds = Config.PRANK_GRAVITY_SECONDS, notice = "%s 님이 내 트리를 뒤집었습니다. 잠시 후 돌아옵니다" },
	Tissue = { name = "휴지 폭탄", model = "PrankTissue", prank = "Tissue", seconds = Config.PRANK_TISSUE_SECONDS, notice = "%s 님이 내 트리를 휴지로 감았습니다. 트리 앞에서 떼어 낼 수 있습니다" },
	Bucket = { name = "양동이", model = "PrankBucket" },
}

local held = {} -- [Player] = { kind, tool, filled }
local active = {} -- [플롯 모델] = { kind, owner = UserId, ends }
local protectedUntil = {} -- [트리 주인 UserId] = 서버 시각
local cooldownUntil = {} -- [UserId] = 서버 시각 (나갔다 들어와도 이어진다)
local clientBusy = {} -- [Player] = 꾸미기·룰렛 창을 열고 있는지 (자기 트리를 지키는 데만 쓴다)
local lastRequest = {} -- [Player] = os.clock

local function now(): number
	return workspace:GetServerTimeNow()
end

local function fail(reason: string)
	return { ok = false, reason = reason }
end

local function rootOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid
	end
	return nil, nil
end

local function near(root: BasePart, at: Vector3, distance: number): boolean
	local d = root.Position - at
	return Vector2.new(d.X, d.Z).Magnitude <= distance + Config.PRANK_DISTANCE_SLACK and math.abs(d.Y) < 20
end

----------------------------------------------------------------
-- 찾기
----------------------------------------------------------------

-- 주인 UserId로 플롯 모델과 주인을 찾는다
local function findPlot(userId: any): (Model?, Player?)
	if type(userId) ~= "number" then
		return nil, nil
	end
	local owner = Players:GetPlayerByUserId(userId)
	local folder = workspace:FindFirstChild("Plots")
	if owner and folder then
		for _, model in folder:GetChildren() do
			if model:GetAttribute("OwnerUserId") == userId then
				return model :: Model, owner
			end
		end
	end
	return nil, nil
end

local function basePosition(model: Instance): Vector3?
	local base = model:GetAttribute("Base")
	return if typeof(base) == "CFrame" then base.Position else nil
end

local function holeOf(index: any): BasePart?
	local zone = workspace:FindFirstChild("IceFishingZone")
	if type(index) ~= "number" or not zone then
		return nil
	end
	for _, spot in zone:GetChildren() do
		local hole = spot:FindFirstChild("Hole")
		if hole and hole:IsA("BasePart") and hole:GetAttribute("FishingHole") == index then
			return hole
		end
	end
	return nil
end

local function isFishing(player: Player): boolean
	local zone = workspace:FindFirstChild("IceFishingZone")
	for _, spot in if zone then zone:GetChildren() else {} do
		local hole = spot:FindFirstChild("Hole")
		if hole and hole:GetAttribute("FishingUser") == player.UserId then
			return true
		end
	end
	return false
end

-- 꾸미기·룰렛·낚시 중인 사람에게는 장난을 치지 못한다
local function isBusy(player: Player): boolean
	local profile = PlayerData.Get(player)
	if not profile or clientBusy[player] or now() < profile.busyUntil or isFishing(player) then
		return true
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return (seat ~= nil and seat.Name == "SlotChair") or (character ~= nil and character:GetAttribute("HoldingTree") == true)
end

----------------------------------------------------------------
-- 손에 드는 아이템 (Tool)
----------------------------------------------------------------

local function putAway(player: Player)
	local info = held[player]
	held[player] = nil
	if info then
		info.tool:Destroy()
	end
	local character = player.Character
	if character then
		character:SetAttribute(ITEM_ATTRIBUTE, nil)
	end
end

local function weldTo(root: BasePart, part: BasePart, offset: CFrame)
	local weld = Instance.new("Weld")
	weld.Name = "PartWeld"
	weld.Part0 = root
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
end

local function setFilled(info, filled: boolean)
	info.filled = filled
	info.tool:SetAttribute(FILLED_ATTRIBUTE, filled)
	for _, part in info.tool:GetChildren() do
		if part:IsA("BasePart") and string.find(part.Name, "_Water_") then
			part.Transparency = if filled then part:GetAttribute("Shown") else 1
		end
	end
end

-- 모델 조각을 손잡이(원점 = 쥐는 곳)에 붙여 Tool로 만든다. 성냥갑(Box 조각)은 왼손에 붙인다
local function buildTool(kind: string, character: Model): Tool?
	local models = ReplicatedStorage:FindFirstChild("PrankModels")
	local source = models and models:FindFirstChild(ITEMS[kind].model)
	if not source then
		return nil
	end
	local tool = Instance.new("Tool")
	tool.Name = ITEMS[kind].name
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	tool.RequiresHandle = true
	tool:SetAttribute(ITEM_ATTRIBUTE, kind)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool
	local left = character:FindFirstChild("LeftHand") or character:FindFirstChild("Left Arm")
	for _, original in source:GetChildren() do
		if not original:IsA("BasePart") then
			continue
		end
		local part = original:Clone()
		local offset = part.CFrame
		part.Anchored = false
		part.Massless = true
		if string.find(part.Name, "_Water_") then
			part:SetAttribute("Shown", part.Transparency)
			part.Transparency = 1
		end
		part.Parent = tool
		if string.find(part.Name, "_Box_") and left and left:IsA("BasePart") then
			-- 늘어뜨린 왼손이 성냥갑 옆면을 쥔다
			weldTo(left, part, CFrame.new(0, -left.Size.Y / 2 - 0.2, -0.12) * CFrame.Angles(0, math.rad(90), 0) * offset)
		else
			weldTo(handle, part, offset)
		end
	end
	return tool
end

local function take(player: Player, kind: string)
	local character = player.Character
	local _, humanoid = rootOf(player)
	if not character or not humanoid then
		return fail("지금은 집을 수 없습니다")
	end
	if character:GetAttribute("HoldingTree") or isFishing(player) then
		return fail("하던 일을 마친 뒤에 집어 주세요")
	end
	local tool = buildTool(kind, character)
	if not tool then
		return fail("아이템을 준비하는 중입니다")
	end
	putAway(player) -- 한 번에 하나만 들 수 있다
	HoldService.Drop(player)
	local info = { kind = kind, tool = tool, filled = false }
	held[player] = info
	setFilled(info, false)
	tool.Parent = player:WaitForChild("Backpack", 5) or character
	humanoid:EquipTool(tool)
	CollectionService:AddTag(tool, TOOL_TAG)
	character:SetAttribute(ITEM_ATTRIBUTE, kind)
	return { ok = true, item = kind }
end

----------------------------------------------------------------
-- 장난 걸기·끝내기
----------------------------------------------------------------

local ATTRIBUTES = { "PrankKind", "PrankStart", "PrankEnd", "PrankFrom" }

-- 장난을 끝낸다. 화면은 PrankKind가 없어지면 원래 모습으로 되돌린다
local function clear(model: Instance)
	local info = active[model]
	if not info then
		return
	end
	active[model] = nil
	protectedUntil[info.owner] = now() + Config.PRANK_PROTECT_SECONDS
	for _, name in ATTRIBUTES do
		model:SetAttribute(name, nil)
	end
end

local function start(model: Model, owner: Player, by: Player, item, from: Vector3)
	local startAt = now()
	local info = { kind = item.prank, owner = owner.UserId, ends = startAt + item.seconds }
	active[model] = info
	model:SetAttribute("PrankFrom", from)
	model:SetAttribute("PrankStart", startAt)
	model:SetAttribute("PrankEnd", info.ends)
	model:SetAttribute("PrankKind", item.prank) -- 마지막에 적는다: 화면은 이 값이 바뀌면 나머지를 읽는다
	Remotes.PrankEvent:FireClient(owner, "notice", string.format(item.notice, by.DisplayName))
	task.delay(item.seconds, function()
		if active[model] == info then
			clear(model)
		end
	end)
end

local function waitText(seconds: number): string
	return string.format("%d초 뒤에 할 수 있습니다", math.max(1, math.ceil(seconds)))
end

local function use(player: Player, root: BasePart, targetId: any)
	local info = held[player]
	local item = info and ITEMS[info.kind]
	if not item or not item.prank or info.tool.Parent ~= player.Character then
		return fail("들고 있는 장난 아이템이 없습니다")
	end
	local model, owner = findPlot(targetId)
	local at = model and basePosition(model)
	if not model or not owner or not at then
		return fail("주인이 있는 트리에만 쓸 수 있습니다")
	end
	if owner == player then
		return fail("다른 사람의 트리에 써 주세요")
	end
	if not near(root, at, Config.PRANK_USE_DISTANCE) then
		return fail("트리에 더 가까이 가 주세요")
	end
	local t = now()
	if (cooldownUntil[player.UserId] or 0) > t then
		return fail("다음 장난은 " .. waitText(cooldownUntil[player.UserId] - t))
	end
	local profile = PlayerData.Get(owner)
	if not profile or not profile.allowPranks then
		return fail("장난을 받지 않는 트리입니다")
	end
	if active[model] then
		return fail("이미 장난 중인 트리입니다")
	end
	if (protectedUntil[owner.UserId] or 0) > t then
		return fail("보호 중인 트리입니다. " .. waitText(protectedUntil[owner.UserId] - t))
	end
	if isBusy(owner) then
		return fail("트리 주인이 다른 일을 하는 중입니다")
	end
	cooldownUntil[player.UserId] = t + Config.PRANK_COOLDOWN
	putAway(player) -- 쓰면 없어진다
	start(model, owner, player, item, root.Position)
	return { ok = true }
end

----------------------------------------------------------------
-- 양동이
----------------------------------------------------------------

local function bucketOf(player: Player, filled: boolean)
	local info = held[player]
	if info and info.kind == "Bucket" and info.filled == filled and info.tool.Parent == player.Character then
		return info
	end
	return nil
end

local function fillBucket(player: Player, root: BasePart, index: any)
	local info = bucketOf(player, false)
	local hole = holeOf(index)
	if not info then
		return fail("빈 양동이를 들고 있어야 합니다")
	end
	if not hole or not near(root, hole.Position, Config.PRANK_FILL_DISTANCE) then
		return fail("얼음 구멍에 더 가까이 가 주세요")
	end
	setFilled(info, true)
	return { ok = true }
end

-- 물을 붓는 모습은 모두의 화면에 보인다
local function pour(player: Player, info, to: Vector3, douse: boolean, target: Player?)
	setFilled(info, false)
	Remotes.PrankEvent:FireAllClients("water", player, to, douse, target)
end

-- 불 끄기: 누구의 트리든 끌 수 있고 기다릴 필요가 없다
local function douse(player: Player, root: BasePart, targetId: any)
	local info = bucketOf(player, true)
	if not info then
		return fail("물이 담긴 양동이를 들고 있어야 합니다")
	end
	local model, owner = findPlot(targetId)
	local at = model and basePosition(model)
	if not model or not owner or not at or not active[model] or active[model].kind ~= "Fire" then
		return fail("불이 붙은 트리가 아닙니다")
	end
	if not near(root, at, Config.PRANK_USE_DISTANCE) then
		return fail("트리에 더 가까이 가 주세요")
	end
	pour(player, info, at + Vector3.new(0, 5, 0), true, nil)
	clear(model)
	if owner ~= player then
		Remotes.PrankEvent:FireClient(owner, "notice", string.format("%s 님이 내 트리의 불을 꺼 주었습니다", player.DisplayName))
	end
	return { ok = true }
end

-- 사람에게 물 뿌리기: 보이기만 하고 움직임·조작에는 영향이 없다
local function splash(player: Player, root: BasePart, targetId: any)
	local info = bucketOf(player, true)
	if not info then
		return fail("물이 담긴 양동이를 들고 있어야 합니다")
	end
	local target = type(targetId) == "number" and Players:GetPlayerByUserId(targetId) or nil
	local targetRoot = target and rootOf(target)
	if not target or target == player or not targetRoot then
		return fail("물을 뿌릴 수 없는 사람입니다")
	end
	if not near(root, targetRoot.Position, Config.PRANK_SPLASH_DISTANCE) then
		return fail("더 가까이 가 주세요")
	end
	local t = now()
	if (cooldownUntil[player.UserId] or 0) > t then
		return fail("다음 장난은 " .. waitText(cooldownUntil[player.UserId] - t))
	end
	if isBusy(target) then
		return fail("다른 일을 하는 중인 사람입니다")
	end
	cooldownUntil[player.UserId] = t + Config.PRANK_COOLDOWN
	pour(player, info, targetRoot.Position + Vector3.new(0, 1, 0), false, target)
	return { ok = true }
end

----------------------------------------------------------------
-- 요청
----------------------------------------------------------------

-- 거치대에서 집거나(다른 것을 들고 있으면 바꾸고), 같은 것을 들고 있으면 돌려놓는다
local function useStand(player: Player, root: BasePart, kind: any)
	if type(kind) ~= "string" or not ITEMS[kind] then
		return fail("잘못된 요청입니다")
	end
	local decor = workspace:FindFirstChild("MapDecor")
	local stands = decor and decor:FindFirstChild("PrankStands")
	local close = false
	for _, stand in if stands then stands:GetChildren() else {} do
		local spot = stand:FindFirstChild("PromptSpot")
		if stand:GetAttribute("PrankItem") == kind and spot and spot:IsA("BasePart") and near(root, spot.Position, Config.PRANK_STAND_DISTANCE) then
			close = true
		end
	end
	if not close then
		return fail("거치대에 더 가까이 가 주세요")
	end
	if held[player] and held[player].kind == kind then
		putAway(player)
		return { ok = true }
	end
	return take(player, kind)
end

local function setAllowed(player: Player, on: any)
	local profile = PlayerData.Get(player)
	if type(on) ~= "boolean" or not profile then
		return fail("잠시 후에 다시 눌러 주세요")
	end
	profile.allowPranks = on
	local model = findPlot(player.UserId)
	if model then
		model:SetAttribute("PrankAllowed", on)
		if not on then
			clear(model) -- 끄면 하던 장난도 바로 끝난다
		end
	end
	return { ok = true, state = GachaService.BuildState(player) }
end

local function onRequest(player: Player, action: any, arg: any)
	if action == "busy" then
		clientBusy[player] = if arg == true then true else nil
		return { ok = true }
	end
	local t = os.clock()
	if t - (lastRequest[player] or 0) < REQUEST_COOLDOWN then
		return fail("잠시 후에 다시 눌러 주세요")
	end
	lastRequest[player] = t
	if action == "allow" then
		return setAllowed(player, arg)
	end
	local root = rootOf(player)
	if not root then
		return fail("지금은 할 수 없습니다")
	end
	if action == "stand" then
		return useStand(player, root, arg)
	elseif action == "use" then
		return use(player, root, arg)
	elseif action == "fill" then
		return fillBucket(player, root, arg)
	elseif action == "douse" then
		return douse(player, root, arg)
	elseif action == "splash" then
		return splash(player, root, arg)
	elseif action == "clean" then
		-- 내 트리의 휴지 떼기
		local model = findPlot(player.UserId)
		local at = model and basePosition(model)
		if not model or not at or not active[model] or active[model].kind ~= "Tissue" then
			return fail("떼어 낼 휴지가 없습니다")
		end
		if not near(root, at, Config.PRANK_USE_DISTANCE) then
			return fail("트리에 더 가까이 가 주세요")
		end
		clear(model)
		return { ok = true }
	end
	return fail("잘못된 요청입니다")
end

----------------------------------------------------------------
-- 시작
----------------------------------------------------------------

-- 낚시·포장마차·트리 매달리기처럼 손을 쓰는 동안에는 가방에 넣어 두고, 끝나면 다시 든다
local function syncHeld(player: Player, info)
	local character = player.Character
	local _, humanoid = rootOf(player)
	if not character or not humanoid or not info.tool:IsDescendantOf(game) then
		if not info.tool:IsDescendantOf(game) or not character then
			putAway(player)
		end
		return
	end
	if character:GetAttribute("HeldStack") ~= nil then
		putAway(player) -- 가방 장식을 손에 들면 장난 아이템은 돌려놓는다
		return
	end
	local stow = character:GetAttribute("HoldingTree") or character:GetAttribute("Chopsticks") or isFishing(player)
	if stow and info.tool.Parent == character then
		local backpack = player:FindFirstChild("Backpack")
		if backpack then
			info.tool.Parent = backpack
		end
	elseif not stow and info.tool.Parent ~= character then
		humanoid:EquipTool(info.tool)
	end
	character:SetAttribute(ITEM_ATTRIBUTE, if stow then nil else info.kind)
end

local function tick()
	for player, info in held do
		syncHeld(player, info)
	end
	for model, info in active do
		-- 트리가 치워졌거나 주인이 바뀌었으면 바로 끝낸다
		if not model.Parent or model:GetAttribute("OwnerUserId") ~= info.owner then
			clear(model)
		end
	end
	local folder = workspace:FindFirstChild("Plots")
	for _, model in if folder then folder:GetChildren() else {} do
		local id = model:GetAttribute("OwnerUserId")
		local owner = id and Players:GetPlayerByUserId(id)
		local profile = owner and PlayerData.Get(owner)
		local allowed = profile ~= nil and profile.allowPranks == true
		if model:GetAttribute("PrankAllowed") ~= allowed then
			model:SetAttribute("PrankAllowed", allowed)
		end
	end
end

function PrankService.Init()
	Remotes.Prank.OnServerInvoke = onRequest
	Players.PlayerRemoving:Connect(function(player)
		for model, info in active do
			if info.owner == player.UserId then
				clear(model)
			end
		end
		putAway(player)
		clientBusy[player] = nil
		lastRequest[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
			-- 지난 시각은 지워 둔다 (오래 켜진 서버)
			local t = now()
			for _, list in { cooldownUntil, protectedUntil } do
				for id, untilTime in list do
					if untilTime < t then
						list[id] = nil
					end
				end
			end
		end
	end)
end

return PrankService
