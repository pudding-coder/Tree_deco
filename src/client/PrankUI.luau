-- 트리 장난 버튼 (GAME_RULES.md '트리 장난'). 화면에 새 창이나 버튼을 두지 않고 ProximityPrompt 하나만 쓴다.
-- 지금 할 수 있는 일 하나(집기, 불붙이기, 물 담기 …)를 골라 그 자리에 버튼을 옮겨 붙인다. 폰에서는 눌러서, 컴퓨터에서는 E 키로 쓴다.
-- 같은 자리의 다른 버튼(투표하기·낚시하기)은 장난 버튼이 떠 있는 동안에만 잠깐 물러난다.
-- 여기서는 부탁만 하고, 소유·거리·쿨타임·허용 여부는 서버(PrankService)가 다시 검사한다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GachaUI = require(script.Parent.GachaUI)

local player = Players.LocalPlayer

local PrankUI = {}

local UPDATE_INTERVAL = 0.15
local HINT_SECONDS = 60 -- 같은 트리 앞에서 못 쓰는 까닭을 다시 알려 줄 때까지(초)
local HINT_GAP = 10 -- 다른 트리라도 이보다 자주 알리지 않는다(초)

local NAMES = { Match = "마법 성냥", Wand = "중력봉", Tissue = "휴지 폭탄", Bucket = "양동이" }
local TAKEN = { Match = "마법 성냥을", Wand = "중력봉을", Tissue = "휴지 폭탄을" }
local USE = { Match = "불붙이기", Wand = "트리 뒤집기", Tissue = "휴지 던지기" }

local prompt: ProximityPrompt? = nil
local currentKey = nil -- 지금 버튼이 하는 일 (같으면 다시 만들지 않는다)
local muted: ProximityPrompt? = nil -- 물러나게 한 다른 버튼
local mutedDistance = 0
local hinted = setmetatable({}, { __mode = "k" }) :: any -- [플롯 모델] = 마지막으로 알려 준 시각
local lastHint = -HINT_GAP
local cooldownEnds = 0 -- 내 쿨타임이 끝나는 서버 시각 (안내용. 실제 검사는 서버)

local function flat(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function mute(other: Instance?)
	if muted == other then
		return
	end
	if muted then
		muted.MaxActivationDistance = mutedDistance
	end
	muted = nil
	if other and other:IsA("ProximityPrompt") then
		muted, mutedDistance = other, other.MaxActivationDistance
		other.MaxActivationDistance = 0
	end
end

local function request(action: string, arg: any)
	local ok, result = pcall(function()
		return Remotes.Prank:InvokeServer(action, arg)
	end)
	if not ok or type(result) ~= "table" then
		GachaUI.ShowToast("서버와 연결이 불안정합니다. 다시 눌러 주세요")
	elseif not result.ok then
		GachaUI.ShowToast(result.reason or "지금은 할 수 없습니다", GachaUI.Style.COLORS.error)
	elseif action == "use" or action == "splash" then
		cooldownEnds = workspace:GetServerTimeNow() + Config.PRANK_COOLDOWN
	elseif action == "stand" and result.item then
		GachaUI.ShowToast(
			if result.item == "Bucket"
				then "양동이를 들었습니다. 빙어 연못의 얼음 구멍에서 물을 담을 수 있습니다"
				else TAKEN[result.item] .. " 들었습니다. 다른 사람의 트리에 가까이 가 주세요"
		)
	end
end

local function show(key: string?, at: Instance?, offset: Vector3?, action: string?, object: string?, other: Instance?, run: (() -> ())?)
	mute(other)
	if key == currentKey and (not prompt or prompt.Parent) then
		return
	end
	currentKey = key
	if prompt then
		if prompt.Parent then
			prompt.Parent:Destroy() -- 버튼을 붙인 Attachment째로 치운다
		end
		prompt = nil
	end
	if not (key and at and run) then
		return
	end
	local spot = Instance.new("Attachment")
	spot.Name = "PrankPromptAt"
	spot.Position = offset or Vector3.zero
	local new = Instance.new("ProximityPrompt")
	new.Name = "PrankPrompt"
	new.ActionText = action :: string
	new.ObjectText = object :: string
	new.HoldDuration = 0
	new.RequiresLineOfSight = false
	new.MaxActivationDistance = 30 -- 뜰지 말지는 pick이 정한다
	new.KeyboardKeyCode = Enum.KeyCode.E
	new.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	new.Triggered:Connect(run)
	new.Parent = spot
	spot.Parent = at
	prompt = new
end

-- 가까운 트리들: 가장 가까운 것부터 { model, distance, owner }
local function nearestPlot(root: BasePart, match: (Instance) -> boolean): Instance?
	local plots = workspace:FindFirstChild("Plots")
	local best, bestDistance = nil, Config.PRANK_USE_DISTANCE
	for _, model in if plots then plots:GetChildren() else {} do
		local base = model:GetAttribute("Base")
		if typeof(base) == "CFrame" and model:GetAttribute("OwnerUserId") and model:FindFirstChild("VotePoint") then
			local d = flat(root.Position, base.Position)
			if d <= bestDistance and math.abs(root.Position.Y - base.Position.Y) < 15 and match(model) then
				best, bestDistance = model, d
			end
		end
	end
	return best
end

local function ownerName(model: Instance): string
	local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerUserId") or 0)
	return if owner then owner.DisplayName .. "의 트리" else "트리"
end

local function plotButton(model: Instance, id: string, action: string, run: () -> ())
	local point = model:FindFirstChild("VotePoint") :: BasePart
	show(id .. model.Name .. tostring(model:GetAttribute("OwnerUserId")), point, Vector3.zero, action, ownerName(model), point:FindFirstChild("VotePrompt"), run)
end

-- 왜 못 쓰는지 (쓸 수 있으면 nil)
local function blocked(model: Instance): string?
	local wait = cooldownEnds - workspace:GetServerTimeNow()
	if not model:GetAttribute("PrankAllowed") then
		return "장난을 받지 않는 트리입니다"
	elseif model:GetAttribute("PrankKind") then
		return "이미 장난 중인 트리입니다"
	elseif wait > 0 then
		return string.format("다음 장난은 %d초 뒤에 할 수 있습니다", math.ceil(wait))
	end
	return nil
end

-- 지금 할 수 있는 일을 하나 골라 버튼을 붙인다
local function update()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart")) or GachaUI.IsBusy() or humanoid.SeatPart then
		show(nil)
		return
	end
	local item = character:GetAttribute("PrankItem")
	local tool = character:FindFirstChildOfClass("Tool")
	local filled = tool ~= nil and tool:GetAttribute("PrankFilled") == true

	-- 불 끄기 (내 트리도 된다)
	if item == "Bucket" and filled then
		local model = nearestPlot(root, function(m)
			return m:GetAttribute("PrankKind") == "Fire"
		end)
		if model then
			plotButton(model, "douse", "불 끄기", function()
				request("douse", model:GetAttribute("OwnerUserId"))
			end)
			return
		end
	end

	-- 내 트리의 휴지 떼기
	local mine = nearestPlot(root, function(m)
		return m:GetAttribute("OwnerUserId") == player.UserId and m:GetAttribute("PrankKind") == "Tissue"
	end)
	if mine then
		plotButton(mine, "clean", "휴지 제거", function()
			request("clean")
		end)
		return
	end

	-- 다른 사람 트리에 쓰기
	if item and USE[item] then
		local model = nearestPlot(root, function(m)
			return m:GetAttribute("OwnerUserId") ~= player.UserId
		end)
		if model then
			local reason = blocked(model)
			if not reason then
				plotButton(model, "use" .. item, USE[item], function()
					request("use", model:GetAttribute("OwnerUserId"))
				end)
				return
			end
			local t = os.clock()
			if t - lastHint >= HINT_GAP and t - (hinted[model] or -HINT_SECONDS) >= HINT_SECONDS then
				hinted[model], lastHint = t, t
				GachaUI.ShowToast(reason)
			end
		end
	end

	-- 거치대
	local decor = workspace:FindFirstChild("MapDecor")
	local stands = decor and decor:FindFirstChild("PrankStands")
	for _, stand in if stands then stands:GetChildren() else {} do
		local spot = stand:FindFirstChild("PromptSpot")
		local kind = stand:GetAttribute("PrankItem")
		if spot and spot:IsA("BasePart") and NAMES[kind] and flat(root.Position, spot.Position) <= Config.PRANK_STAND_DISTANCE and math.abs(root.Position.Y - spot.Position.Y) < 8 then
			show("stand" .. kind .. tostring(item == kind), spot, Vector3.zero, if item == kind then "돌려놓기" elseif item then "바꿔 들기" else "집기", NAMES[kind], nil, function()
				request("stand", kind)
			end)
			return
		end
	end

	if item == "Bucket" and not filled then
		-- 물 담기
		local zone = workspace:FindFirstChild("IceFishingZone")
		for _, spot in if zone then zone:GetChildren() else {} do
			local hole = spot:FindFirstChild("Hole")
			local index = hole and hole:GetAttribute("FishingHole")
			if index and flat(root.Position, hole.Position) <= Config.PRANK_FILL_DISTANCE then
				show("fill" .. index, hole, Vector3.zero, "물 담기", "얼음 구멍", hole:FindFirstChild("FishingPrompt"), function()
					request("fill", index)
				end)
				return
			end
		end
	elseif item == "Bucket" and cooldownEnds <= workspace:GetServerTimeNow() then
		-- 가까운 사람에게 물 뿌리기
		local best, bestRoot, bestDistance = nil, nil, Config.PRANK_SPLASH_DISTANCE
		for _, other in Players:GetPlayers() do
			local otherRoot = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if otherRoot and (otherRoot.Position - root.Position).Magnitude < bestDistance then
				best, bestRoot, bestDistance = other, otherRoot, (otherRoot.Position - root.Position).Magnitude
			end
		end
		if best then
			show("splash" .. best.UserId, bestRoot, Vector3.zero, "물 뿌리기", best.DisplayName, nil, function()
				request("splash", best.UserId)
			end)
			return
		end
	end
	show(nil)
end

function PrankUI.Start()
	Remotes.PrankEvent.OnClientEvent:Connect(function(kind, text)
		if kind == "notice" and type(text) == "string" then
			GachaUI.ShowToast(text)
		end
	end)
	task.spawn(function()
		local sent = false
		while true do
			task.wait(UPDATE_INTERVAL)
			update()
			-- 꾸미기·룰렛 창을 열고 있으면 서버에 알려 내 트리를 지킨다
			local busy = GachaUI.IsBusy()
			if busy ~= sent then
				sent = busy
				task.spawn(function()
					pcall(function()
						Remotes.Prank:InvokeServer("busy", busy)
					end)
				end)
			end
		end
	end)
end

return PrankUI
