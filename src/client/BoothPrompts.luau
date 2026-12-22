-- 광장 마켓 부스(Workspace.MapDecor.MarketBooths)의 버튼. 부스마다 한 번에 하나만 뜨고, 누르면 그 부스의 창을 연다.
-- - 룰렛 부스: 슬롯머신 의자에 앉았을 때만 → 룰렛 창. 3D 버튼(ProximityPrompt)은 자리가 화면에 잡혀야 뜨는데
--   앉으면 자리가 몸에 겹쳐서, 화면 아래 가운데의 버튼(누르기, E 키, 패드 X)으로 띄운다
-- - 물약 부스·업그레이드 부스: 바로 앞까지 가까이 갔을 때 → 업그레이드 창 (물약은 업그레이드 창 안에 있다)
-- - 트리효과 부스: 온실 안에 들어갔을 때 → 상점 창 (트리 효과·바닥 아이템)
-- - 리더보드 부스: 레드카펫에 가까이 갔을 때 → 순위 창 (전체 트리 가치 탭)
-- 그 부스 창이 열려 있는 동안에는 버튼을 숨긴다.
-- 부스에서 멀어지면 그 부스로 연 창을 닫는다(룰렛이 돌아가는 중이면 그대로 둔다).
-- 버튼 자리는 부스마다 여러 개 있는 투명 파트 PromptSpot이다(tools/deploy/place_market_booths2.luau가 만든다).
-- 조건에 맞을 때 가장 가까운 자리 하나에만 버튼을 붙인다(update).
-- 버튼은 내 화면에서만 만든다. 뽑기·구매 결과는 원래대로 서버가 정한다.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local GachaUI = require(script.Parent.GachaUI)

local player = Players.LocalPlayer

local BoothPrompts = {}

local NEAR_DISTANCE = 4.5 -- when = "near"인 부스: 버튼 자리에서 이 거리(바닥 기준) 안이면 버튼이 뜬다
local SWITCH_GAP = 2 -- 다른 자리가 이만큼 더 가까워져야 버튼을 옮긴다 (걸을 때 깜빡이지 않게)
local MAX_HEIGHT = 8 -- 버튼 자리와 높이 차이가 이보다 크면(지붕 위 등) 뜨지 않는다
local UPDATE_INTERVAL = 0.15
local CLOSE_DISTANCE = 20 -- 버튼 자리에서 이만큼 멀어지면 부스로 연 창을 닫는다

-- when: 버튼이 뜨는 때 ("seat" 의자에 앉음, "inside" 마루 안, "near" 가까이)
-- 부스 종류: 모델 이름(Booth2<종류>, 예: Booth2Potion. 옛 이름 Booth<종류>...도 읽는다)으로 정한다
local KINDS = {
	Roulette = { kind = "roulette", when = "seat", action = "룰렛 열기", object = "룰렛 부스" },
	Potion = { kind = "potion", when = "near", action = "물약 열기", object = "물약 부스" },
	Upgrade = { kind = "upgrade", when = "near", action = "업그레이드 열기", object = "업그레이드 부스" },
	TreeFx = { kind = "treefx", when = "inside", action = "트리 효과 열기", object = "트리효과 부스" },
	Leaderboard = { kind = "leaderboard", when = "near", action = "순위 열기", object = "리더보드 부스" },
}

local opened = nil -- { kind, model } 부스 버튼으로 연 창

local function kindOf(model: Instance)
	for key, info in KINDS do
		if string.find(model.Name, "^Booth2?" .. key) then
			return info
		end
	end
	return nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- 부스 마루(Collision.Floor) 위인지
local function onFloor(model: Instance, position: Vector3): boolean
	local collision = model:FindFirstChild("Collision")
	local floor = collision and collision:FindFirstChild("Floor")
	if not floor or not floor:IsA("BasePart") then
		return false
	end
	local p = floor.CFrame:PointToObjectSpace(position)
	return math.abs(p.X) < floor.Size.X / 2 and math.abs(p.Z) < floor.Size.Z / 2
end

-- 지금 이 부스에서 버튼을 띄울 자리 (없으면 nil). current는 지금 버튼이 붙어 있는 자리
local function pickSpot(model: Instance, when: string, humanoid: Humanoid, position: Vector3, current: Instance?): BasePart?
	if when == "inside" and not onFloor(model, position) then
		return nil
	end
	local best, bestDistance, currentDistance = nil, math.huge, nil
	for _, d in model:GetChildren() do
		if d.Name ~= "PromptSpot" or not d:IsA("BasePart") or math.abs(d.Position.Y - position.Y) > MAX_HEIGHT then
			continue
		end
		if when == "inside" and not onFloor(model, d.Position) then
			continue -- 온실 입구 밖 자리는 쓰지 않는다
		end
		local distance = flatDistance(d.Position, position)
		if when == "near" and distance > NEAR_DISTANCE then
			continue
		end
		if d == current then
			currentDistance = distance
		end
		if distance < bestDistance then
			best, bestDistance = d, distance
		end
	end
	if currentDistance and currentDistance - bestDistance < SWITCH_GAP then
		return current :: BasePart
	end
	return best
end

local prompts = {} -- [부스 모델] = ProximityPrompt (부스마다 하나)

local seatButton: TextButton? = nil -- 의자에 앉았을 때 화면에 뜨는 버튼
local seatTarget = nil -- { info, model } 지금 그 버튼이 여는 것

local function openBooth(info, model: Instance)
	GachaUI.OpenBoothWindow(info.kind)
	opened = { kind = info.kind, model = model }
end

local function showSeatButton(target)
	seatTarget = target
	if seatButton then
		seatButton.Visible = target ~= nil
	end
end

local function pressSeatButton()
	local target = seatTarget
	if target then
		showSeatButton(nil)
		openBooth(target.info, target.model)
	end
end

local function buildSeatButton()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BoothSeatButton"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	local style = GachaUI.Style
	local btn = style.button({
		Name = "Open",
		Text = if UserInputService.KeyboardEnabled then "룰렛 열기 [E]" else "룰렛 열기",
		TextSize = 22,
		Color = style.COLORS.green,
		Size = UDim2.fromOffset(220, 56),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Parent = gui,
	})
	btn.Visible = false
	btn.Activated:Connect(pressSeatButton)
	seatButton = btn
	gui.Parent = player:WaitForChild("PlayerGui")

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX) then
			pressSeatButton()
		end
	end)
end

-- 그 부스의 슬롯머신 의자에 앉아 있는지
local function seatedAt(model: Instance, humanoid: Humanoid): boolean
	local seat = humanoid.SeatPart
	return seat ~= nil and seat.Name == "SlotChair" and seat:IsDescendantOf(model)
end

local function createPrompt(model: Instance, info): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BoothPrompt"
	prompt.ActionText = info.action
	prompt.ObjectText = info.object
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14 -- 뜰지 말지는 pickSpot이 정한다. 여기서는 끊기지 않게 넉넉히
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Triggered:Connect(function()
		openBooth(info, model)
	end)
	return prompt
end

-- 맵이 스트리밍되므로 부스와 버튼 자리는 생기고 사라진다. 그때그때 있는 것만 본다
local function update(folder: Instance)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for model, prompt in prompts do
		if not model:IsDescendantOf(folder) then
			prompt:Destroy()
			prompts[model] = nil
		end
	end
	local seated = nil
	for _, model in folder:GetChildren() do
		local info = kindOf(model)
		if not info then
			continue
		end
		if info.when == "seat" then
			if humanoid and humanoid.Health > 0 and seatedAt(model, humanoid) and not GachaUI.IsBoothWindowOpen(info.kind) then
				seated = { info = info, model = model }
			end
			continue
		end
		local prompt = prompts[model]
		local spot = nil
		if humanoid and root and humanoid.Health > 0 and not GachaUI.IsBoothWindowOpen(info.kind) then
			spot = pickSpot(model, info.when, humanoid, root.Position, prompt and prompt.Parent)
		end
		if spot and (not prompt or prompt.Parent ~= spot) then
			-- 자리가 스트리밍으로 사라지면 버튼도 같이 없어질 수 있어, 옮길 때마다 새로 만든다
			if prompt then
				prompt:Destroy()
			end
			prompt = createPrompt(model, info)
			prompt.Parent = spot
			prompts[model] = prompt
		elseif not spot and prompt then
			prompt:Destroy()
			prompts[model] = nil
		end
	end
	showSeatButton(seated)
end

-- 그 부스의 버튼 자리 중 가장 가까운 곳까지 거리
local function nearest(model: Instance, from: Vector3): number
	local best = math.huge
	for _, d in model:GetChildren() do
		if d.Name == "PromptSpot" and d:IsA("BasePart") then
			best = math.min(best, (d.Position - from).Magnitude)
		end
	end
	return best
end

local function watchDistance()
	while true do
		task.wait(0.5)
		if opened then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local model = opened.model
			if not GachaUI.IsBoothWindowOpen(opened.kind) or not model.Parent then
				opened = nil -- 직접 닫았거나 부스가 화면에서 빠졌다
			elseif root and nearest(model, root.Position) > CLOSE_DISTANCE then
				GachaUI.CloseBoothWindow(opened.kind)
				if not GachaUI.IsBoothWindowOpen(opened.kind) then
					opened = nil
				end
			end
		end
	end
end

function BoothPrompts.Start()
	local decor = workspace:WaitForChild("MapDecor", 60)
	local folder = decor and decor:WaitForChild("MarketBooths", 60)
	if not folder then
		return
	end
	buildSeatButton()
	task.spawn(watchDistance)
	while true do
		update(folder)
		task.wait(UPDATE_INTERVAL)
	end
end

return BoothPrompts
