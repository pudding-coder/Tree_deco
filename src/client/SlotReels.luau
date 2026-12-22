-- 룰렛 부스(Workspace.MapDecor.MarketBooths.Booth2Roulette) 슬롯머신 릴 돌리기.
-- 룰렛을 돌리면(GachaUI.OnReelSpin) 내 캐릭터에서 가장 가까운 슬롯머신의 릴 세 개가 같이 돈다.
-- 보이기만 하는 연출이다: 멈춘 그림은 룰렛 결과와 상관없다(결과는 서버가 정하고 룰렛 창에 나온다). 내 화면에서만 돈다.
-- 릴은 tools/deploy/place_market_booths2.luau가 만든 Reels.R<대><릴> 모델이고, 안의 Axle 파트 RightVector가 릴 축이다.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GachaUI = require(script.Parent.GachaUI)

local player = Players.LocalPlayer

local SlotReels = {}

local MAX_DISTANCE = 30 -- 이보다 먼 슬롯머신은 돌리지 않는다 (부스 밖에서 돌리면 아무것도 안 돈다)
local TOP_SPEED = math.rad(900) -- 가장 빠를 때 초당 각도
local SPIN_UP = 0.25 -- 빨라지는 시간
local STOP_GAP = 0.3 -- 릴이 하나씩 멈추는 간격 (1번 릴이 먼저)
local SYMBOLS = 8 -- 릴 한 바퀴의 그림 수 (make_slot_machine.py REEL_ORDERS). 멈출 때 그림이 창 가운데 오게 한다

local spinningMachines = {} -- [machine 번호] = true

local function reelsFolder(): Instance?
	local decor = workspace:FindFirstChild("MapDecor")
	local booths = decor and decor:FindFirstChild("MarketBooths")
	local booth = booths and booths:FindFirstChild("Booth2Roulette")
	return booth and booth:FindFirstChild("Reels")
end

-- 릴 하나: 축 파트와 메시들, 메시마다 축 기준 처음 자리
local function reelParts(reel: Instance)
	local axle = reel:FindFirstChild("Axle")
	if not (axle and axle:IsA("BasePart")) then
		return nil
	end
	local base = axle.CFrame
	local meshes = {}
	for _, d in reel:GetChildren() do
		if d:IsA("BasePart") and d ~= axle then
			table.insert(meshes, { part = d, offset = base:Inverse() * d.CFrame })
		end
	end
	return { base = base, meshes = meshes }
end

local function spinMachine(reels: { any }, machine: number, duration: number)
	if spinningMachines[machine] then
		return
	end
	spinningMachines[machine] = true
	local parts = {}
	for _, reel in reels do
		local p = reelParts(reel)
		if p then
			p.index = reel:GetAttribute("Reel") or 1
			p.angle = 0
			table.insert(parts, p)
		end
	end
	local spinEnd = math.max(0.6, duration)
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - start
		local done = true
		for _, p in parts do
			-- 1번 릴부터 차례로 멈춘다. 멈출 때는 가장 가까운 그림 자리(SYMBOLS 칸)까지 천천히 간다
			local stopAt = spinEnd - (#parts - p.index) * STOP_GAP
			if t < stopAt then
				done = false
				local speed = TOP_SPEED * math.min(1, t / SPIN_UP)
				p.angle += speed * dt
				p.target = nil
			else
				if not p.target then
					local step = 2 * math.pi / SYMBOLS
					p.target = math.ceil((p.angle + step * 0.5) / step) * step
				end
				local left = p.target - p.angle
				if left > 0.002 then
					done = false
					p.angle += math.min(left, math.max(left * 10 * dt, math.rad(60) * dt))
				else
					p.angle = p.target
				end
			end
			local cf = p.base * CFrame.Angles(-p.angle, 0, 0) -- 그림이 창에서 아래로 내려가게 돈다
			for _, m in p.meshes do
				if m.part.Parent then
					m.part.CFrame = cf * m.offset
				end
			end
		end
		if done then
			conn:Disconnect()
			spinningMachines[machine] = nil
		end
	end)
end

local function onSpin(duration: number)
	local folder = reelsFolder()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (folder and root) then
		return
	end
	-- 가장 가까운 슬롯머신 (릴 축 가운데로 잰다)
	local best, bestDist = nil, MAX_DISTANCE
	local byMachine = {}
	for _, reel in folder:GetChildren() do
		local machine = reel:GetAttribute("Machine")
		local axle = reel:FindFirstChild("Axle")
		if machine and axle and axle:IsA("BasePart") then
			byMachine[machine] = byMachine[machine] or {}
			table.insert(byMachine[machine], reel)
			local dist = (axle.Position - root.Position).Magnitude
			if dist < bestDist then
				best, bestDist = machine, dist
			end
		end
	end
	if best then
		spinMachine(byMachine[best], best, duration)
	end
end

function SlotReels.Start()
	GachaUI.OnReelSpin = onSpin
end

return SlotReels
