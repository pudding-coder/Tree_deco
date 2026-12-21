--!strict
-- 포장마차에서 음식을 "들고 먹는" R15 동작(KeyframeSequence)을 만든다. 오른팔만 움직이고 고개를 끄덕인다.
-- 사용법: lune run tools/deploy/make_eat_animation.luau <저장할 .rbxm>   (예: assets/animations/EatBite.rbxm)
-- 올리기: python3 tools/deploy/upload_animation.py assets/animations/EatBite.rbxm EatBite
--   → 나온 애니메이션 ID를 src/client/EatAnim.luau의 EAT_ANIM_ID에 적는다
--
-- 한 입 = LENGTH(2초). 서버(FoodService)는 같은 때에 맞춰 조각을 손에 쥐어 주고(GRAB) 두 번 베어 문다(NIBBLE·EATEN):
--   0.00 쉼 → 0.35 접시로 손을 뻗음 → 0.42 조각을 쥠 → 0.75 입으로 → 0.85 한 입 (조각이 작아짐)
--   → 1.20 가슴 앞에 들고 씹기 → 1.55 다시 입으로 → 1.65 마지막 한 입 (조각이 없어짐) → 2.00 쉼
-- 관절 방향 (R15, Pose.CFrame = 관절 Transform): 어깨 X+ = 팔을 앞으로 든다, Y+ = 손이 몸 가운데로 모인다,
-- 팔꿈치 X+ = 아래팔을 앞·위로 굽힌다, 목 X+ = 고개를 든다
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Enum = roblox.Enum

local out = process.args[1]
if not out then
	print("사용법: lune run tools/deploy/make_eat_animation.luau <저장할 .rbxm>")
	process.exit(2)
end

local LENGTH = 2.0
-- { 시간, 어깨 들기, 어깨 모으기, 팔꿈치, 손목, 고개 }
local KEYS = {
	{ 0.00, 0, 0, 0, 0, 0 },
	{ 0.35, 50, 10, 20, 0, -12 }, -- 접시로 뻗기 (내려다봄)
	{ 0.45, 48, 12, 28, 0, -10 }, -- 쥐기
	{ 0.75, 80, 38, 118, -20, -4 }, -- 입으로
	{ 0.85, 80, 38, 122, -20, -11 }, -- 한 입 (고개를 숙이며 문다)
	{ 0.95, 78, 36, 116, -18, -2 },
	{ 1.20, 55, 25, 95, -10, 2 }, -- 가슴 앞에 들고 씹기
	{ 1.30, 55, 25, 95, -10, -4 },
	{ 1.40, 55, 25, 95, -10, 2 },
	{ 1.55, 80, 38, 118, -20, -4 }, -- 다시 입으로
	{ 1.65, 80, 38, 122, -20, -11 }, -- 마지막 한 입
	{ 1.75, 62, 26, 92, -10, -2 },
	{ 1.88, 30, 12, 50, 0, 3 }, -- 씹으며 팔을 내린다
	{ 2.00, 0, 0, 0, 0, 0 },
}

local ks = Instance.new("KeyframeSequence")
ks.Name = "EatBite"
ks.Loop = false
ks.Priority = Enum.AnimationPriority.Action

local function pose(name: string, parent: any, cf: any, weight: number)
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf
	p.Weight = weight
	p.EasingStyle = Enum.PoseEasingStyle.Cubic
	p.EasingDirection = Enum.PoseEasingDirection.InOut
	p.Parent = parent
	return p
end

for _, k in KEYS do
	local t, lift, inward, bend, wrist, head = k[1], k[2], k[3], k[4], k[5], k[6]
	local kf = Instance.new("Keyframe")
	kf.Time = t
	kf.Parent = ks
	-- 몸통은 무게 0: 앉은 자세(다른 동작)를 그대로 둔다
	local root = pose("HumanoidRootPart", kf, CFrame.new(), 0)
	local lower = pose("LowerTorso", root, CFrame.new(), 0)
	local upper = pose("UpperTorso", lower, CFrame.new(), 0)
	local arm = pose("RightUpperArm", upper, CFrame.Angles(0, math.rad(inward), 0) * CFrame.Angles(math.rad(lift), 0, 0), 1)
	local fore = pose("RightLowerArm", arm, CFrame.Angles(math.rad(bend), 0, 0), 1)
	pose("RightHand", fore, CFrame.Angles(math.rad(wrist), 0, 0), 1)
	pose("Head", upper, CFrame.Angles(math.rad(head), 0, 0), 1)
end
assert(KEYS[#KEYS][1] == LENGTH)

fs.writeFile(out, roblox.serializeModel({ ks }))
print(string.format("저장: %s (%d키, %.1f초)", out, #KEYS, LENGTH))
