--[[
	포장마차에서 음식을 먹는 동작 (모든 클라이언트가 각자 그린다)

	서버(FoodService)가 한 입마다 Remotes.FoodEvent로 { type = "bite", character, piece, time }을 보낸다.
	  1. 팔을 접시로 뻗는다 (0 ~ REACH_AT)
	  2. 조각(piece)을 집어 손에 들고 입으로 가져간다 (REACH_AT ~ MOUTH_AT)
	  3. 입에 넣으면 조각이 사라지고 고개를 끄덕이며 씹는다, 팔은 내려온다 (MOUTH_AT ~ 끝)
	조각은 서버가 MOUTH_AT 즈음에 없앤다 (FoodService의 EAT_MOUTH_AT과 같게 둔다).
	관절(Motor6D)의 C0을 이 클라이언트에서만 바꾸므로 다른 사람에게 퍼지지 않고, 끝나면 원래대로 되돌린다.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EatAnim = {}

local REACH_AT = 0.25 -- 한 입 시간 중 조각을 집는 때 (비율)
local MOUTH_AT = 0.55 -- 조각이 입에 닿는 때
local ARM_BACK_AT = 0.8 -- 팔이 다 내려온 때

local active = {} -- [character] = { token, joints = { [Motor6D] = 원래 C0 } }

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function joints(character: Model)
	local upper = character:FindFirstChild("RightUpperArm")
	if upper then -- R15
		local lower = character:FindFirstChild("RightLowerArm")
		local head = character:FindFirstChild("Head")
		return {
			r6 = false,
			shoulder = upper:FindFirstChild("RightShoulder"),
			elbow = lower and lower:FindFirstChild("RightElbow"),
			neck = head and head:FindFirstChild("Neck"),
			hand = character:FindFirstChild("RightHand"),
		}
	end
	local torso = character:FindFirstChild("Torso")
	if torso then -- R6
		return {
			r6 = true,
			shoulder = torso:FindFirstChild("Right Shoulder"),
			elbow = nil,
			neck = torso:FindFirstChild("Neck"),
			hand = character:FindFirstChild("Right Arm"),
		}
	end
	return nil
end

-- 시간 t(0~1)의 팔 자세: 어깨를 앞으로 든 각, 안쪽으로 모은 각, 팔꿈치를 굽힌 각 (도)
local function armPose(t: number): (number, number, number)
	if t < REACH_AT then -- 접시로 뻗기
		local k = ease(t / REACH_AT)
		return 55 * k, 10 * k, 25 * k
	elseif t < MOUTH_AT then -- 입으로
		local k = ease((t - REACH_AT) / (MOUTH_AT - REACH_AT))
		return 55 + 30 * k, 10 + 25 * k, 25 + 85 * k
	elseif t < ARM_BACK_AT then -- 잠깐 입에 댄 뒤 내리기
		local k = ease((t - MOUTH_AT) / (ARM_BACK_AT - MOUTH_AT))
		return 85 * (1 - k), 35 * (1 - k), 110 * (1 - k)
	end
	return 0, 0, 0
end

local function play(character: Model, piece: BasePart?, duration: number)
	local j = joints(character)
	if not (j and j.shoulder and j.shoulder:IsA("Motor6D")) then
		return
	end
	local state = active[character]
	if not state then
		state = { joints = {} }
		active[character] = state
	end
	local token = {}
	state.token = token
	for _, joint in { j.shoulder, j.elbow, j.neck } do
		if joint and joint:IsA("Motor6D") and state.joints[joint] == nil then
			state.joints[joint] = joint.C0
		end
	end
	local base = state.joints

	local start = os.clock()
	local picked: CFrame? = nil -- 집은 순간 조각 자리
	local grip: CFrame? = nil -- 손에 대한 조각 방향
	local hidden = false
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) / duration
		if state.token ~= token or t >= 1 or not character.Parent then
			conn:Disconnect()
			if state.token == token then
				for joint, c0 in base do
					if joint.Parent then
						joint.C0 = c0
					end
				end
				active[character] = nil
			end
			return
		end
		local lift, inward, bend = armPose(t)
		if j.r6 then
			j.shoulder.C0 = base[j.shoulder] * CFrame.Angles(0, math.rad(-inward * 0.5), math.rad(lift + bend * 0.4))
		else
			j.shoulder.C0 = base[j.shoulder] * CFrame.Angles(0, math.rad(inward), 0) * CFrame.Angles(math.rad(lift), 0, 0)
			if j.elbow and base[j.elbow] then
				j.elbow.C0 = base[j.elbow] * CFrame.Angles(math.rad(bend), 0, 0)
			end
		end
		-- 씹기: 입에 넣은 뒤 고개를 세 번 살짝 끄덕인다
		if j.neck and base[j.neck] then
			local chew = if t > MOUTH_AT then math.sin((t - MOUTH_AT) / (1 - MOUTH_AT) * math.pi * 6) * (1 - t) * 10 else 0
			local look = if t < MOUTH_AT then -8 * ease(t / MOUTH_AT) else -8 * (1 - ease((t - MOUTH_AT) / (1 - MOUTH_AT)))
			j.neck.C0 = base[j.neck] * CFrame.Angles(math.rad(look + chew), 0, 0)
		end
		-- 조각: 집은 뒤 손에 붙어 입으로 가고, 입에 닿으면 사라진다 (서버가 곧 없앤다)
		if piece and piece.Parent and j.hand and not hidden then
			if t >= MOUTH_AT then
				hidden = true
				piece.LocalTransparencyModifier = 1
				piece.Transparency = 1
			elseif t >= REACH_AT then
				local hand = j.hand.CFrame
				if not picked then
					picked = piece.CFrame
					grip = hand.Rotation:Inverse() * piece.CFrame.Rotation
				end
				local tip = (hand * CFrame.new(0, -0.45, 0)).Position
				local k = ease((t - REACH_AT) / 0.12)
				local pos = (picked :: CFrame).Position:Lerp(tip, k)
				piece.CFrame = CFrame.new(pos) * hand.Rotation * (grip :: CFrame)
			end
		end
	end)
end

function EatAnim.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local event = remotes:WaitForChild("FoodEvent") :: RemoteEvent
	event.OnClientEvent:Connect(function(msg)
		if type(msg) ~= "table" or msg.type ~= "bite" then
			return
		end
		local character = msg.character
		if typeof(character) ~= "Instance" or not character:IsA("Model") then
			return
		end
		local piece = if typeof(msg.piece) == "Instance" and msg.piece:IsA("BasePart") then msg.piece else nil
		local duration = if type(msg.time) == "number" and msg.time > 0.3 then msg.time else 1.3
		play(character, piece, duration)
	end)
end

return EatAnim
