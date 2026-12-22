-- 광장 마켓 부스(Workspace.MapDecor.MarketBooths) 앞·뒤·안에 서면 버튼이 떠서 그 부스의 창을 연다.
-- - 룰렛 부스: 룰렛 창 (슬롯머신 의자마다)
-- - 물약 부스·업그레이드 부스: 업그레이드 창 (물약은 업그레이드 창 안에 있다)
-- - 트리효과 부스: 상점 창 (트리 효과·바닥 아이템)
-- - 리더보드 부스: 순위 창 (전체 트리 가치 탭)
-- 부스에서 멀어지면 그 부스로 연 창을 닫는다(룰렛이 돌아가는 중이면 그대로 둔다).
-- 버튼 자리는 부스마다 여러 개 있는 투명 파트 PromptSpot이다(tools/deploy/place_market_booths2.luau가 만든다).
-- 같은 키(E) 버튼은 가장 가까운 것 하나만 보인다(Exclusivity OnePerButton).
-- 버튼은 내 화면에서만 만든다. 뽑기·구매 결과는 원래대로 서버가 정한다.
local Players = game:GetService("Players")

local GachaUI = require(script.Parent.GachaUI)

local player = Players.LocalPlayer

local BoothPrompts = {}

local PROMPT_DISTANCE = 9 -- 버튼이 뜨는 거리
local CLOSE_DISTANCE = 20 -- 버튼 자리에서 이만큼 멀어지면 부스로 연 창을 닫는다

-- 부스 종류: 모델 이름(Booth2<종류>, 예: Booth2Potion. 옛 이름 Booth<종류>...도 읽는다)으로 정한다
local KINDS = {
	Roulette = { kind = "roulette", action = "룰렛 열기", object = "룰렛 부스" },
	Potion = { kind = "potion", action = "물약 열기", object = "물약 부스" },
	Upgrade = { kind = "upgrade", action = "업그레이드 열기", object = "업그레이드 부스" },
	TreeFx = { kind = "treefx", action = "트리 효과 열기", object = "트리효과 부스" },
	Leaderboard = { kind = "leaderboard", action = "순위 열기", object = "리더보드 부스" },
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

-- 맵이 스트리밍되므로 PromptSpot은 가까이 가야 생긴다. 생길 때마다 버튼을 단다
local function attach(spot: Instance)
	if not spot:IsA("BasePart") or spot.Name ~= "PromptSpot" or spot:FindFirstChild("BoothPrompt") then
		return
	end
	local model = spot:FindFirstAncestorWhichIsA("Model")
	local info = model and kindOf(model)
	if not info then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BoothPrompt"
	prompt.ActionText = info.action
	prompt.ObjectText = info.object
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Triggered:Connect(function()
		GachaUI.OpenBoothWindow(info.kind)
		opened = { kind = info.kind, model = model }
	end)
	prompt.Parent = spot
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
	folder.DescendantAdded:Connect(attach)
	for _, d in folder:GetDescendants() do
		attach(d)
	end
	task.spawn(watchDistance)
end

return BoothPrompts
