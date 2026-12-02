-- 투표: 남의 트리 앞에서 '투표하기' 버튼을 누르면 그 트리에 1표를 준다 (GAME_RULES.md '투표')
-- 받은 표는 누적되어 인기 배수를 올리고, 투표한 사람은 코인 보상을 받는다. 결과는 모두 서버에서 정한다.
-- 표는 주인이 이 서버에 접속해 있는 트리에만 줄 수 있다 ("(자리 비움)" 트리에는 버튼이 꺼진다).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local GachaService = require(script.Parent.GachaService)
local TreeService = require(script.Parent.TreeService)

local VoteService = {}

-- 날짜가 바뀌었으면 오늘 쓴 투표권을 비운다
function VoteService.ResetIfNewDay(profile)
	local today = Gacha.GetVoteDay(workspace:GetServerTimeNow())
	if profile.voteDay ~= today then
		profile.voteDay = today
		profile.votesUsed = 0
		profile.votedFor = {}
	end
end

local function sendResult(voter: Player, result)
	Remotes.VoteResult:FireClient(voter, result)
end

local function fail(voter: Player, reason: string)
	sendResult(voter, { ok = false, reason = reason })
end

local function onVote(voter: Player, owner: Player)
	local profile = PlayerData.Get(voter)
	local ownerProfile = PlayerData.Get(owner)
	if not profile or not ownerProfile then
		return fail(voter, "데이터를 불러오는 중입니다")
	end
	if voter == owner then
		return fail(voter, "자기 트리에는 투표할 수 없습니다")
	end

	VoteService.ResetIfNewDay(profile)
	if profile.votesUsed >= Config.VOTES_PER_DAY then
		return fail(voter, "오늘 투표권을 모두 썼습니다. 내일 다시 투표해 주세요")
	end
	local key = tostring(owner.UserId)
	if (profile.votedFor[key] or 0) >= Config.VOTES_PER_TREE_PER_DAY then
		return fail(voter, "오늘은 이 트리에 이미 투표했습니다")
	end

	-- 보상은 표를 쓰기 전 수입 기준
	local reward = Gacha.GetVoteReward(GachaService.GetIncomePerSec(voter))

	profile.votesUsed += 1
	profile.votedFor[key] = (profile.votedFor[key] or 0) + 1
	ownerProfile.votes += 1
	PlayerData.AddCoins(voter, reward)

	local stats = owner:FindFirstChild("leaderstats")
	local votesValue = stats and stats:FindFirstChild("Votes")
	if votesValue then
		votesValue.Value = ownerProfile.votes
	end
	TreeService.RefreshSign(owner)

	sendResult(voter, {
		ok = true,
		ownerName = owner.DisplayName,
		reward = reward,
		state = GachaService.BuildState(voter),
	})
	-- 트리 주인에게도 알린다 (인기 배수가 올라 초당 수입이 바뀐다)
	Remotes.VoteReceived:FireClient(owner, {
		voterName = voter.DisplayName,
		votes = ownerProfile.votes,
	})
end

function VoteService.Init()
	TreeService.OnVotePrompt = onVote
end

return VoteService
