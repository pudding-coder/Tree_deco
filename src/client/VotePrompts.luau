-- 트리 투표 버튼(서버 TreeService가 플롯마다 만드는 VotePrompt)을 내 화면에 맞게 고친다
-- - 내 트리의 버튼은 숨긴다
-- - 버튼 아래 글자에 남은 투표권 또는 "오늘 투표함"을 보여 준다
-- 실제 투표 처리와 검사는 서버(VoteService)가 한다
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gacha = require(Shared:WaitForChild("Gacha"))

local player = Players.LocalPlayer

local VotePrompts = {}

local state = nil
local watched = {} -- [ProximityPrompt] = 플롯 모델

-- 오늘 남은 투표권과 오늘 표를 준 트리 주인 목록 (날짜가 지났으면 처음부터)
local function todayTickets()
	if not state then
		return Config.VOTES_PER_DAY, {}
	end
	if state.voteDay ~= Gacha.GetVoteDay(workspace:GetServerTimeNow()) then
		return Config.VOTES_PER_DAY, {}
	end
	return math.max(0, Config.VOTES_PER_DAY - (state.votesUsed or 0)), state.votedFor or {}
end

local function sync(prompt: ProximityPrompt, model: Instance)
	local ownerId = model:GetAttribute("OwnerUserId")
	if ownerId == player.UserId then
		if prompt.Enabled then
			prompt.Enabled = false -- 서버가 켜도 내 화면에서는 끈다
		end
		return
	end
	local left, votedFor = todayTickets()
	if ownerId and (votedFor[tostring(ownerId)] or 0) >= Config.VOTES_PER_TREE_PER_DAY then
		prompt.ObjectText = "오늘 투표했습니다"
	elseif left <= 0 then
		prompt.ObjectText = "오늘 투표권을 모두 썼습니다"
	else
		prompt.ObjectText = string.format("남은 투표권 %d", left)
	end
end

local function watch(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") or prompt.Name ~= "VotePrompt" or watched[prompt] then
		return
	end
	local model = prompt:FindFirstAncestorWhichIsA("Model")
	if not model then
		return
	end
	watched[prompt] = model
	model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		sync(prompt, model)
	end)
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		sync(prompt, model)
	end)
	prompt.Destroying:Connect(function()
		watched[prompt] = nil
	end)
	sync(prompt, model)
end

-- 서버에서 받은 내 상태가 바뀔 때마다 부른다 (GachaUI.applyState)
function VotePrompts.Refresh(newState)
	state = newState
	for prompt, model in watched do
		sync(prompt, model)
	end
end

function VotePrompts.Start()
	local plotsFolder = workspace:WaitForChild("Plots")
	plotsFolder.DescendantAdded:Connect(watch)
	for _, descendant in plotsFolder:GetDescendants() do
		watch(descendant)
	end
	-- 투표권 초기화 시각이 지나면 글자를 다시 쓴다
	task.spawn(function()
		local day = Gacha.GetVoteDay(workspace:GetServerTimeNow())
		while true do
			task.wait(30)
			local now = Gacha.GetVoteDay(workspace:GetServerTimeNow())
			if now ~= day then
				day = now
				VotePrompts.Refresh(state)
			end
		end
	end)
end

return VotePrompts
