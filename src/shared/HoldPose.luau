-- 장식 손에 들기 팔 자세 (서버 HoldService와 각 플레이어 화면 src/client/HoldPose.client 쪽이 같이 쓴다)
-- 서버는 이 계산으로 손 자리를 알고 장식을 붙이고, 각 화면은 매 프레임 같은 자세로 팔을 고정한다.
-- 그래서 걷기 애니메이션이 팔을 흔들어도 손과 장식(띠 줄 끝)이 어긋나지 않는다.
-- 예전 몸(Motor6D: C0·C1)과 새 몸(AnimationConstraint: Attachment0·Attachment1, 아바타 관절 업그레이드) 둘 다 다룬다.
--   Part1 = Part0 * c0 * Transform * c1:Inverse()
local HoldPose = {}

HoldPose.POSE_ATTRIBUTE = "HeldPose" -- 캐릭터 속성: "one"(오른팔) / "two"(두 팔). 없으면 자세를 건드리지 않는다
HoldPose.RAISE = { one = 70, two = 55 } -- 팔을 앞으로 드는 각도(도)
HoldPose.SPREAD = { one = 0, two = 12 } -- 두 팔을 안쪽으로 모으는 각도(도). 띠 줄이 너무 길게 벌어지지 않게

function HoldPose.C0(joint): CFrame
	return if joint:IsA("Motor6D") then joint.C0 else joint.Attachment0.CFrame
end

function HoldPose.C1(joint): CFrame
	return if joint:IsA("Motor6D") then joint.C1 else joint.Attachment1.CFrame
end

local function part1(joint): Instance?
	if joint:IsA("Motor6D") then
		return joint.Part1
	end
	return joint.Attachment1 and joint.Attachment1.Parent
end

-- limb을 몸에 잇는 관절들 (같은 자리에 Motor6D와 AnimationConstraint가 둘 다 있을 수 있다). 켜진 것이 앞에 온다
function HoldPose.Joints(character: Model, limb: Instance?): { Instance }
	local list = {}
	if not limb then
		return list
	end
	for _, d in character:GetDescendants() do
		local isJoint = d:IsA("Motor6D") or (d:IsA("AnimationConstraint") and d.Attachment0 ~= nil and d.Attachment1 ~= nil)
		if isJoint and part1(d) == limb then
			if (d :: any).Enabled then
				table.insert(list, 1, d)
			else
				table.insert(list, d)
			end
		end
	end
	return list
end

-- 팔 하나: 어깨·팔꿈치·손목 관절 목록, 손 파츠, 손 끝(손 파츠 기준)
function HoldPose.Arm(character: Model, side: string)
	local hand = character:FindFirstChild(side .. "Hand")
	if hand and hand:IsA("BasePart") then
		local shoulder = HoldPose.Joints(character, character:FindFirstChild(side .. "UpperArm"))
		local elbow = HoldPose.Joints(character, character:FindFirstChild(side .. "LowerArm"))
		local wrist = HoldPose.Joints(character, hand)
		if #shoulder == 0 or #elbow == 0 or #wrist == 0 then
			return nil
		end
		return { side = side, shoulder = shoulder, chain = { elbow, wrist }, hand = hand, tip = Vector3.new(0, -hand.Size.Y / 2, 0) }
	end
	local arm = character:FindFirstChild(side .. " Arm")
	if not (arm and arm:IsA("BasePart")) then
		return nil
	end
	local shoulder = HoldPose.Joints(character, arm)
	if #shoulder == 0 then
		return nil
	end
	return { side = side, shoulder = shoulder, chain = {}, hand = arm, tip = Vector3.new(0, -arm.Size.Y / 2, 0) }
end

-- 어깨 Transform: 몸통 기준으로 팔을 앞으로 degrees만큼 들고, 안쪽으로 spread만큼 모은다
function HoldPose.ShoulderTransform(arm, degrees: number, spread: number): CFrame
	local c0 = HoldPose.C0(arm.shoulder[1])
	local inward = if arm.side == "Left" then -1 else 1
	local rot = CFrame.Angles(0, math.rad(spread) * inward, 0) * CFrame.Angles(math.rad(degrees), 0, 0)
	return c0.Rotation:Inverse() * rot * c0.Rotation
end

-- 이 자세일 때 몸통(어깨 관절 Part0) 기준 손 파츠 자리 (팔꿈치·손목은 곧게 편다)
function HoldPose.HandInTorso(arm, degrees: number, spread: number): CFrame
	local shoulder = arm.shoulder[1]
	local cf = HoldPose.C0(shoulder) * HoldPose.ShoulderTransform(arm, degrees, spread) * HoldPose.C1(shoulder):Inverse()
	for _, joints in arm.chain do
		cf = cf * HoldPose.C0(joints[1]) * HoldPose.C1(joints[1]):Inverse()
	end
	return cf
end

-- 매 프레임 자세 입히기 (애니메이션 뒤, 물리 앞에 부른다)
function HoldPose.Apply(arm, degrees: number, spread: number)
	local t = HoldPose.ShoulderTransform(arm, degrees, spread)
	for _, joint in arm.shoulder do
		(joint :: any).Transform = t
	end
	for _, joints in arm.chain do
		for _, joint in joints do
			(joint :: any).Transform = CFrame.identity
		end
	end
end

return HoldPose
