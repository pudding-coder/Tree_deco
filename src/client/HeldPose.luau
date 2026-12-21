-- 장식을 손에 든 캐릭터(서버 HoldService가 속성 HeldPose를 붙임)의 팔 자세를 매 프레임 고정한다.
-- 내 캐릭터뿐 아니라 다른 사람 캐릭터도 이 화면에서 같은 자세로 보인다. 계산은 src/shared/HoldPose.luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HoldPose = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HoldPose"))

local HeldPose = {}

function HeldPose.Start()
	local cache = {} -- [character] = { pose, arms }
	RunService.Stepped:Connect(function()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if not character then
				continue
			end
			local pose = character:GetAttribute(HoldPose.POSE_ATTRIBUTE)
			if pose ~= "one" and pose ~= "two" then
				cache[character] = nil
				continue
			end
			local entry = cache[character]
			if not entry or entry.pose ~= pose then
				local arms = {}
				local right = HoldPose.Arm(character, "Right")
				if right then
					table.insert(arms, right)
				end
				if pose == "two" then
					local left = HoldPose.Arm(character, "Left")
					if left then
						table.insert(arms, left)
					end
				end
				entry = { pose = pose, arms = arms }
				cache[character] = entry
			end
			for _, arm in entry.arms do
				pcall(HoldPose.Apply, arm, HoldPose.RAISE[pose], HoldPose.SPREAD[pose])
			end
		end
		for character in cache do
			if not character.Parent then
				cache[character] = nil
			end
		end
	end)
end

return HeldPose
