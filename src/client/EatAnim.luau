--[[
	포장마차에서 음식을 "들고 먹는" 동작

	서버(FoodService)가 한 입마다 Remotes.FoodEvent로 { type = "bite", character, time }을 모두에게 보낸다.
	먹는 사람 자신의 클라이언트만 애니메이션(EAT_ANIM_ID)을 튼다. 자기 캐릭터의 Animator로 튼 동작은 다른 사람에게도 보인다.
	  0.00 쉼 → 0.35 접시로 손을 뻗음 → 0.42 조각을 쥠 → 0.75 입으로 → 0.85 한 입
	  → 1.20 가슴 앞에 들고 씹기 → 1.55 다시 입으로 → 1.65 마지막 한 입 → 2.00 쉼   (EAT_ANIM_LENGTH초 기준)
	조각을 손에 쥐어 주고 작게 만들고 없애는 것은 서버가 같은 때에 맞춰 한다 (FoodService의 EAT_GRAB_AT 등).

	이 게임은 StarterPlayer.AvatarJointUpgrade가 켜져 있어 캐릭터 관절이 Motor6D가 아니다.
	그래서 관절을 직접 돌리지 않고 애니메이션 에셋을 쓴다.
	애니메이션 만들기·올리기: tools/deploy/make_eat_animation.luau, tools/deploy/upload_animation.py
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EatAnim = {}

local EAT_ANIM_ID = "rbxassetid://86685200121594" -- EatBite (오른팔로 들고 두 번 베어 문다)
local EAT_ANIM_LENGTH = 2.0 -- 애니메이션 길이(초). 서버가 보낸 한 입 시간에 맞춰 빠르기를 바꾼다

local animation = Instance.new("Animation")
animation.AnimationId = EAT_ANIM_ID
local tracks = {} -- [Animator] = AnimationTrack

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

function EatAnim.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local event = remotes:WaitForChild("FoodEvent") :: RemoteEvent
	event.OnClientEvent:Connect(function(msg)
		if type(msg) ~= "table" or msg.type ~= "bite" then
			return
		end
		if msg.character ~= Players.LocalPlayer.Character then
			return -- 다른 사람의 동작은 그 사람 클라이언트가 틀고 Roblox가 보여 준다
		end
		local duration = if type(msg.time) == "number" and msg.time > 0.5 then msg.time else EAT_ANIM_LENGTH
		play(duration)
	end)
end

return EatAnim
