-- 전체 서버 순위 (GAME_RULES.md '전시·수익'의 랭킹)
-- 받은 투표 수와 최고 트리 가치를 OrderedDataStore에 적고, 상위 목록을 몇 분마다 받아 둔다.
-- 이 서버 순위는 leaderstats(Votes, TreeValue)를 보고 클라이언트가 직접 만든다.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local Income = require(script.Parent.Income)
local LeaderboardBooth = require(script.Parent.LeaderboardBooth)

local LeaderboardService = {}

local TOP_COUNT = 50 -- 전체 순위에 보여 줄 인원
local WRITE_INTERVAL = 120 -- 접속 중인 사람의 값을 적는 간격(초). 값이 바뀐 사람만 적는다
local READ_INTERVAL = 180 -- 상위 목록을 다시 받는 간격(초)

-- 순위 종류: 저장소 이름과 값 읽는 법. best = true면 지금까지의 최고값만 남긴다
local BOARDS = {
	votes = {
		store = "Leaderboard_Votes_v1",
		read = function(profile)
			return profile.votes
		end,
	},
	treeValue = {
		store = "Leaderboard_TreeValue_v1",
		best = true,
		read = function(profile)
			return Income.GetTreeValue(profile)
		end,
	},
}

local stores = {} -- [종류] = OrderedDataStore (못 열었으면 없음)
local cache = {} -- [종류] = { ok, entries = { { userId, name, value } }, updatedAt }
local written = {} -- [UserId] = { [종류] = 마지막으로 적은 값 }
local names = {} -- [UserId] = 표시 이름

for kind, board in BOARDS do
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(board.store)
	end)
	if ok then
		stores[kind] = store
	end
	cache[kind] = { ok = false, entries = {}, updatedAt = 0 }
end

local function writeValue(userId: number, kind: string, value: number)
	local store = stores[kind]
	if not store then
		return
	end
	value = math.floor(value)
	local mine = written[userId]
	if not mine then
		mine = {}
		written[userId] = mine
	end
	if mine[kind] == value then
		return -- 바뀐 것이 없다
	end
	local ok, err = pcall(function()
		if BOARDS[kind].best then
			store:UpdateAsync(tostring(userId), function(old)
				if type(old) == "number" and old >= value then
					return nil -- 예전 최고값이 더 크면 그대로 둔다
				end
				return value
			end)
		else
			store:SetAsync(tostring(userId), value)
		end
	end)
	if ok then
		mine[kind] = value
	else
		warn("[Leaderboard] 순위 저장 실패 (Studio에서는 정상일 수 있음):", kind, err)
	end
end

local function writePlayer(player: Player, profile: any?)
	profile = profile or PlayerData.Get(player)
	if not profile or not profile.canSave or player.UserId <= 0 then
		return -- 저장하지 않는 테스트 데이터와 Studio 테스트 플레이어(UserId가 0 이하)는 순위에 넣지 않는다
	end
	for kind, board in BOARDS do
		writeValue(player.UserId, kind, board.read(profile))
	end
end

-- 표시 이름을 한꺼번에 찾는다 (못 찾으면 "알 수 없음")
local function resolveNames(userIds: { number })
	local missing = {}
	for _, userId in userIds do
		if not names[userId] then
			local online = Players:GetPlayerByUserId(userId)
			if online then
				names[userId] = online.DisplayName
			else
				table.insert(missing, userId)
			end
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok then
		for _, info in infos do
			names[info.Id] = info.DisplayName
		end
	end
end

local function readBoard(kind: string)
	local store = stores[kind]
	if not store then
		return
	end
	local ok, pageOrErr = pcall(function()
		return store:GetSortedAsync(false, TOP_COUNT)
	end)
	if not ok then
		warn("[Leaderboard] 순위 불러오기 실패 (Studio에서는 정상일 수 있음):", kind, pageOrErr)
		return
	end
	local rows = pageOrErr:GetCurrentPage()
	local userIds = {}
	for _, row in rows do
		local userId = tonumber(row.key)
		if userId then
			table.insert(userIds, userId)
		end
	end
	resolveNames(userIds)
	local entries = {}
	for _, row in rows do
		local userId = tonumber(row.key)
		if userId and row.value > 0 then
			table.insert(entries, { userId = userId, name = names[userId] or "알 수 없음", value = row.value })
		end
	end
	cache[kind] = { ok = true, entries = entries, updatedAt = workspace:GetServerTimeNow() }
	if kind == "treeValue" then
		LeaderboardBooth.Update(entries) -- 광장 리더보드 부스 판
	end
end

local function onGetLeaderboard(_player: Player, kind: any)
	if type(kind) ~= "string" or not BOARDS[kind] then
		return nil
	end
	return cache[kind]
end

function LeaderboardService.Init()
	Remotes.GetLeaderboard.OnServerInvoke = onGetLeaderboard

	-- 나갈 때 마지막 값을 적는다
	PlayerData.BeforeRemove = function(player, profile)
		writePlayer(player, profile)
		written[player.UserId] = nil
	end

	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				task.spawn(writePlayer, player)
			end
			task.wait(WRITE_INTERVAL)
		end
	end)
	task.spawn(function()
		task.wait(10) -- 처음 들어온 사람의 값이 먼저 적히도록 조금 기다린다
		while true do
			for kind in BOARDS do
				task.spawn(readBoard, kind)
			end
			task.wait(READ_INTERVAL)
		end
	end)
end

return LeaderboardService
