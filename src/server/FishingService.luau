-- 빙어 낚시 서버 처리 (GAME_RULES.md '빙어 낚시'). 잡히는지와 무엇이 잡히는지는 항상 서버가 정한다.
--
-- 흐름: 구멍 앞에서 "start" → 낚싯대를 들고 바로 던진다(waiting) → FISHING_BITE_MIN~MAX초 뒤 입질(bite)
--   → 게이지 바늘이 성공 구간에 있을 때 "hit" → 성공이면 머리 위로 들어 보인다(show) → 다시 "cast"로 던진다(idle에서)
--   언제든 "cancel"로 그만둔다. 움직이거나 죽거나 나가면 서버가 정리한다.
-- 얼음 구멍: Workspace.IceFishingZone.FishingSpot<번호>.Hole (맵은 플레이스 파일에 있다, docs/MAP.md 2-2)
-- 구멍 하나에 한 명만. 쓰는 사람의 UserId를 Hole의 속성 FishingUser에 적는다(0이면 빈 구멍)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Fishing = require(Shared:WaitForChild("Fishing"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlayerData = require(script.Parent.PlayerData)
local GachaService = require(script.Parent.GachaService)

local FishingService = {}

local rng = Random.new()

local ROD_COLOR = Color3.fromRGB(92, 60, 36)
local ROD_TIP_COLOR = Color3.fromRGB(230, 70, 60)
local LINE_COLOR = Color3.fromRGB(240, 244, 250)
local CATCH_SIZE = 2.6 -- 머리 위로 든 물고기의 가장 긴 변(스터드)

local holes = {} -- [번호] = Hole 파트
local seats = {} -- [번호] = 구멍 옆 의자(Seat). 앉으면 낚시를 시작하고, 일어나면 그만둔다
local holeUser = {} -- [번호] = Player
local sessions = {} -- [Player] = 낚시 상태
local lastRequest = {} -- [Player] = 마지막 요청 시각

local function now(): number
	return workspace:GetServerTimeNow()
end

local function fail(reason: string)
	return { ok = false, reason = reason }
end

----------------------------------------------------------------
-- 구멍 찾기
----------------------------------------------------------------

local beginSession -- 아래에서 정한다 (의자에 앉았을 때도 쓴다)
local endSession
local tell

-- 구멍 옆 의자: 맵의 StoolSeat(꾸밈 원기둥) 위에 투명한 Seat를 얹고 구멍을 보게 돌린다
local function makeSeat(spot: Instance, hole: BasePart, index: number)
	local stool = spot:FindFirstChild("StoolSeat")
	if not (stool and stool:IsA("BasePart")) then
		return
	end
	local top = stool.Position + Vector3.new(0, math.min(stool.Size.X, stool.Size.Y, stool.Size.Z) / 2, 0)
	local seat = Instance.new("Seat")
	seat.Name = "FishingSeat"
	seat.Size = Vector3.new(2.2, 0.2, 2.2)
	local at = top + Vector3.new(0, 0.1, 0)
	local toward = Vector3.new(hole.Position.X, at.Y, hole.Position.Z)
	seat.CFrame = CFrame.lookAt(at, toward)
	seat.Anchored = true
	seat.Transparency = 1
	seat.CanTouch = true
	seat:SetAttribute("FishingHole", index)
	seat.Parent = spot
	seats[index] = seat

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = seat.Occupant
		if humanoid then
			local player = Players:GetPlayerFromCharacter(humanoid.Parent)
			if not player then
				return
			end
			local session = sessions[player]
			if session and session.hole == index then
				return -- 낚시하기 버튼으로 앉힌 경우 (이미 시작함)
			end
			if session then
				endSession(player, nil)
			end
			local result = beginSession(player, index)
			if result.ok then
				tell(player, { type = "started", hole = index })
			else
				tell(player, { type = "refused", reason = result.reason })
				task.delay(0.3, function()
					if seat.Occupant == humanoid then
						humanoid.Sit = false
						humanoid.Jump = true
					end
				end)
			end
		else
			-- 일어나면 그만둔다
			for player, session in sessions do
				if session.hole == index and session.seated then
					endSession(player, "자리에서 일어나 낚시를 그만두었습니다")
				end
			end
		end
	end)
end

local function findHoles()
	local zone = workspace:FindFirstChild("IceFishingZone")
	if not zone then
		warn("[Fishing] Workspace에 IceFishingZone이 없습니다. 낚시를 할 수 없습니다.")
		return
	end
	for _, spot in zone:GetChildren() do
		local index = tonumber(string.match(spot.Name, "^FishingSpot(%d+)$"))
		local hole = index and spot:FindFirstChild("Hole")
		if hole and hole:IsA("BasePart") then
			holes[index] = hole
			hole:SetAttribute("FishingHole", index)
			hole:SetAttribute("FishingUser", 0)
			makeSeat(spot, hole, index)
		end
	end
end

-- 통나무 산장(IceFishingZone.LogCabin) 안 긴 의자에 앉을 자리를 만든다.
-- 의자 모양은 메시라 앉을 수 없어서, 의자 충돌 파트(Collision.Bench) 위에 투명 Seat를 의자마다 CABIN_SEATS_PER_BENCH개 놓는다.
-- 탁자(Collision.Table)를 바라보게 앉는다. 낚시·요리와 상관없는 그냥 의자다.
local CABIN_SEATS_PER_BENCH = 2
local CABIN_SEAT_SPACING = 2 -- 한 의자 위 자리 사이 거리(스터드)

local function makeCabinSeats()
	local zone = workspace:FindFirstChild("IceFishingZone")
	local cabin = zone and zone:FindFirstChild("LogCabin")
	local collision = cabin and cabin:FindFirstChild("Collision")
	if not collision then
		return
	end
	local tablePart = collision:FindFirstChild("Table")
	local count = 0
	for _, bench in collision:GetChildren() do
		if bench.Name ~= "Bench" or not bench:IsA("BasePart") then
			continue
		end
		local forward = bench.CFrame.LookVector
		if tablePart and (tablePart.Position - bench.Position):Dot(forward) < 0 then
			forward = -forward
		end
		local right = bench.CFrame.RightVector
		for i = 1, CABIN_SEATS_PER_BENCH do
			local offset = (i - (CABIN_SEATS_PER_BENCH + 1) / 2) * CABIN_SEAT_SPACING
			local at = bench.Position + right * offset + Vector3.new(0, bench.Size.Y / 2 + 0.1, 0)
			local seat = Instance.new("Seat")
			seat.Name = "CabinSeat"
			seat.Size = Vector3.new(1.8, 0.2, 1)
			seat.CFrame = CFrame.lookAt(at, at + Vector3.new(forward.X, 0, forward.Z))
			seat.Anchored = true
			seat.CanCollide = false
			seat.CanTouch = true
			seat.Transparency = 1
			seat.Parent = cabin
			count += 1
		end
	end
	if count == 0 then
		warn("[Fishing] 산장 안 의자(LogCabin.Collision.Bench)를 찾지 못했습니다. 산장에 앉을 자리가 없습니다.")
	end
end

-- 물 위 한가운데 (Hole은 납작한 원기둥이라 윗면 높이는 크기에서 구한다)
local function waterPoint(hole: BasePart): Vector3
	local thickness = math.min(hole.Size.X, hole.Size.Y, hole.Size.Z)
	return hole.Position + Vector3.new(0, thickness / 2 + 0.02, 0)
end

----------------------------------------------------------------
-- 캐릭터 꾸미기 (서버에서 만들어 모두에게 보인다)
----------------------------------------------------------------

local function characterParts(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return nil
	end
	return character, humanoid, root
end

-- 어깨 관절: R15는 UpperArm 안의 Shoulder, R6은 Torso 안의 "Right Shoulder"
local function shoulders(character: Model)
	local out = {}
	for _, side in { "Right", "Left" } do
		local arm = character:FindFirstChild(side .. "UpperArm")
		local joint = arm and arm:FindFirstChild(side .. "Shoulder")
		if not joint then
			local torso = character:FindFirstChild("Torso")
			joint = torso and torso:FindFirstChild(side .. " Shoulder")
		end
		if joint and joint:IsA("Motor6D") then
			out[side] = joint
		end
	end
	return out
end

-- 팔 자세. "rod": 오른팔을 앞으로 든다, "lift": 두 팔을 머리 위로, nil: 원래대로
-- 관절 C0를 바꾸므로 걷기·대기 애니메이션 위에 덧붙어 보인다
local function setPose(session, pose: string?)
	local joints = shoulders(session.character)
	for side, joint in joints do
		local base = session.baseC0[joint]
		if not base then
			base = joint.C0
			session.baseC0[joint] = base
		end
		-- R6 어깨는 축이 옆으로 누워 있어 Z축으로 돌린다
		local isR6 = joint.Name:find(" ") ~= nil
		local angle = 0
		if pose == "rod" and side == "Right" then
			angle = 65
		elseif pose == "lift" then
			angle = 165
		end
		local sign = if isR6 and side == "Right" then 1 elseif isR6 then -1 else 1
		joint.C0 = if isR6
			then base * CFrame.Angles(0, 0, math.rad(angle) * sign)
			else base * CFrame.Angles(math.rad(angle), 0, 0)
	end
end

local function restorePose(session)
	for joint, base in session.baseC0 do
		if joint.Parent then
			joint.C0 = base
		end
	end
	table.clear(session.baseC0)
end

local function weld(a: BasePart, b: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
	return w
end

local function rodPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Parent = parent
	return p
end

-- 낚싯대: 손잡이 + 3마디(입질 때 클라이언트가 마디 관절을 굽힌다) + 끝에서 구멍의 찌로 이어지는 줄(Beam)
local function attachRod(session)
	local character = session.character
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	local model = Instance.new("Model")
	model.Name = "FishingRod"
	local grip = rodPart("Grip", Vector3.new(0.3, 0.3, 1.2), Color3.fromRGB(40, 40, 44), model)
	-- 손 기준 앞(-Z)에서 35도 아래로 꽂는다. 팔을 65도 들면(setPose "rod") 앞쪽 위 30도를 가리킨다
	local handOffset = if hand.Name == "RightHand" then CFrame.new(0, -0.15, 0) else CFrame.new(0, -1, 0)
	weld(hand, grip, handOffset * CFrame.Angles(math.rad(-35), 0, 0))
	local prev = grip
	local prevLength = 1.2
	for i, length in { 2.2, 2.0, 1.8 } do
		local thick = 0.22 - i * 0.04
		local seg = rodPart("Seg" .. i, Vector3.new(thick, thick, length), if i == 3 then ROD_TIP_COLOR else ROD_COLOR, model)
		-- 마디 사이는 Motor6D (Transform을 클라이언트가 바꿔 휘게 한다)
		local m = Instance.new("Motor6D")
		m.Name = "Bend"
		m.Part0 = prev
		m.Part1 = seg
		m.C0 = CFrame.new(0, 0, -prevLength / 2)
		m.C1 = CFrame.new(0, 0, length / 2)
		m.Parent = seg
		prev = seg
		prevLength = length
	end
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Position = Vector3.new(0, 0, -prevLength / 2)
	tip.Parent = prev
	model.Parent = character
	session.rod = model

	-- 찌: 구멍 물 위에 떠 있다 (고정된 파트라 캐릭터 안에 두지 않는다)
	local bobber = Instance.new("Part")
	bobber.Name = "FishingBobber"
	bobber.Shape = Enum.PartType.Ball
	bobber.Size = Vector3.new(0.45, 0.45, 0.45)
	bobber.Color = Color3.fromRGB(235, 60, 50)
	bobber.Material = Enum.Material.SmoothPlastic
	bobber.Anchored = true
	bobber.CanCollide = false
	bobber.CanQuery = false
	bobber.CanTouch = false
	bobber.CFrame = CFrame.new(waterPoint(holes[session.hole]) + Vector3.new(0, 0.1, 0))
	local ring = Instance.new("Attachment")
	ring.Name = "LineEnd"
	ring.Parent = bobber
	local line = Instance.new("Beam")
	line.Name = "Line"
	line.Attachment0 = tip
	line.Attachment1 = ring
	line.Width0 = 0.05
	line.Width1 = 0.05
	line.Color = ColorSequence.new(LINE_COLOR)
	line.FaceCamera = true
	line.CurveSize0 = 0
	line.CurveSize1 = 0
	line.Segments = 4
	line.Parent = bobber
	bobber:SetAttribute("FishingUser", session.player.UserId)
	bobber.Parent = holes[session.hole]
	session.bobber = bobber
end

local function removeCatch(session)
	if session.catch then
		session.catch:Destroy()
		session.catch = nil
	end
end

-- 잡은 물고기를 머리 위에 붙인다 (DecorationModels의 장식 모델, 없으면 등급 색 덩어리)
local function showCatch(session, deco)
	removeCatch(session)
	local head = session.character:FindFirstChild("Head")
	if not head then
		return
	end
	local folder = ReplicatedStorage:FindFirstChild("DecorationModels")
	local source = folder and folder:FindFirstChild(deco.model or deco.id)
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	else
		model = Instance.new("Model")
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(1.6, 0.8, 0.8)
		p.Color = Color3.fromRGB(200, 214, 228)
		p.Parent = model
	end
	model.Name = "FishingCatch"
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			table.insert(parts, d)
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	if #parts == 0 then
		model:Destroy()
		return
	end
	local _, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * CATCH_SIZE / longest)
	end
	local center = model:GetBoundingBox()
	local anchor = parts[1]
	-- 모든 파트를 첫 파트에 붙이고, 첫 파트를 머리 위에 붙인다
	for i = 2, #parts do
		weld(anchor, parts[i], anchor.CFrame:ToObjectSpace(parts[i].CFrame))
	end
	local above = CFrame.new(0, head.Size.Y / 2 + 0.6 + CATCH_SIZE / 2, 0)
	local w = weld(head, anchor, above * center:ToObjectSpace(anchor.CFrame))
	w.Name = "CatchWeld"
	model:SetAttribute("DecoId", deco.id)
	model.Parent = session.character
	session.catch = model
end

----------------------------------------------------------------
-- 상태
----------------------------------------------------------------

local function fireFx(session, phase: string, extra)
	local hole = holes[session.hole]
	local data = extra or {}
	data.phase = phase
	data.userId = session.player.UserId
	data.hole = session.hole
	data.position = if hole then waterPoint(hole) else nil
	Remotes.FishingEvent:FireAllClients(data)
end

function tell(player: Player, data)
	Remotes.FishingEvent:FireClient(player, data)
end

function endSession(player: Player, reason: string?)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	session.token += 1
	if holeUser[session.hole] == player then
		holeUser[session.hole] = nil
		local hole = holes[session.hole]
		if hole then
			hole:SetAttribute("FishingUser", 0)
		end
	end
	restorePose(session)
	removeCatch(session)
	if session.rod then
		session.rod:Destroy()
	end
	if session.bobber then
		session.bobber:Destroy()
	end
	fireFx(session, "end")
	-- 의자에 앉아 있으면 일으킨다
	local seat = seats[session.hole]
	local humanoid = session.character:FindFirstChildOfClass("Humanoid")
	if seat and humanoid and seat.Occupant == humanoid then
		humanoid.Sit = false
		humanoid.Jump = true
	end
	if reason and player.Parent then
		tell(player, { type = "ended", reason = reason })
	end
end

-- 찌를 던진다: 입질 시각을 서버가 정하고, 그 시각에 입질을 알린다
local function cast(session)
	session.token += 1
	local token = session.token
	session.state = "waiting"
	session.zoneCenter = nil
	setPose(session, "rod")
	fireFx(session, "cast")
	local delay = rng:NextNumber(Config.FISHING_BITE_MIN, Config.FISHING_BITE_MAX)
	task.delay(delay, function()
		if sessions[session.player] ~= session or session.token ~= token or session.state ~= "waiting" then
			return
		end
		session.state = "bite"
		session.biteAt = now()
		local lo, hi = Fishing.ZoneRange()
		session.zoneCenter = rng:NextNumber(lo, hi)
		tell(session.player, { type = "bite", biteAt = session.biteAt, zoneCenter = session.zoneCenter })
		fireFx(session, "bite")
		-- 시간 안에 누르지 않으면 도망간다
		task.delay(Config.FISHING_BITE_WINDOW + Config.FISHING_LAG_ALLOWANCE, function()
			if sessions[session.player] == session and session.token == token and session.state == "bite" then
				session.state = "idle"
				tell(session.player, { type = "escape", reason = "물고기가 도망갔습니다" })
				fireFx(session, "escape")
			end
		end)
	end)
end

-- 이 플레이어가 지금 아무 낚시 아이템이나 받을 수 있는지 (빈 칸이 있거나, 모든 낚시 아이템 칸이 이미 있으면)
local function canReceiveAnyFish(profile): boolean
	if PlayerData.GetBagSlotsUsed(profile) < profile.bagCapacity then
		return true
	end
	for _, deco in Catalog.FishingItems do
		local stack = PlayerData.FindStack(profile, PlayerData.StackKey(deco.id, Catalog.BaseTrait.id, nil))
		if not stack or stack.c <= 0 then
			return false
		end
	end
	return true
end

local function canReceive(profile, deco): boolean
	local stack = PlayerData.FindStack(profile, PlayerData.StackKey(deco.id, Catalog.BaseTrait.id, nil))
	return (stack ~= nil and stack.c > 0) or PlayerData.GetBagSlotsUsed(profile) < profile.bagCapacity
end

----------------------------------------------------------------
-- 요청
----------------------------------------------------------------

-- 낚시 시작 (낚시하기 버튼, 또는 의자에 앉았을 때). 의자가 있으면 앉혀서 구멍을 보게 한다
function beginSession(player: Player, holeIndex: number)
	if sessions[player] then
		return fail("이미 낚시 중입니다")
	end
	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end
	local character, humanoid, root = characterParts(player)
	if not character then
		return fail("캐릭터가 준비되지 않았습니다")
	end
	local hole = holes[holeIndex]
	local seat = seats[holeIndex]
	local flat = Vector3.new(1, 0, 1)
	local near = if seat then seat.Position else hole.Position
	if ((root.Position - near) * flat).Magnitude > Config.FISHING_START_DISTANCE then
		return fail("얼음 구멍에 더 가까이 가 주세요")
	end
	local user = holeUser[holeIndex]
	if user and user.Parent and user ~= player then
		return fail("다른 사람이 쓰고 있는 구멍입니다")
	end
	if seat and seat.Occupant and seat.Occupant ~= humanoid then
		return fail("다른 사람이 앉아 있는 자리입니다")
	end
	if not canReceiveAnyFish(profile) then
		return fail("가방이 가득 찼습니다. 판매하거나 확장해 주세요")
	end

	local session = {
		player = player,
		character = character,
		hole = holeIndex,
		startPos = if seat then seat.Position else root.Position,
		seated = seat ~= nil,
		state = "idle",
		token = 0,
		baseC0 = {},
	}
	sessions[player] = session
	holeUser[holeIndex] = player
	hole:SetAttribute("FishingUser", player.UserId)
	if seat then
		if seat.Occupant ~= humanoid then
			seat:Sit(humanoid) -- 의자가 구멍을 보고 있다
		end
	else
		-- 의자가 없는 구멍: 서 있는 자리에서 구멍을 보게 돌린다
		local look = (hole.Position - root.Position) * flat
		if look.Magnitude > 0.1 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
		end
	end
	attachRod(session)
	cast(session)
	return { ok = true, hole = holeIndex }
end

local function onStart(player: Player, holeIndex: any)
	if type(holeIndex) ~= "number" or holeIndex % 1 ~= 0 or not holes[holeIndex] then
		return fail("잘못된 요청입니다")
	end
	return beginSession(player, holeIndex)
end

local function onCast(player: Player)
	local session = sessions[player]
	if not session then
		return fail("낚시 중이 아닙니다")
	end
	if session.state ~= "idle" then
		return fail(if session.state == "show" then "잠시 후 다시 던질 수 있습니다" else "이미 찌를 던졌습니다")
	end
	local profile = PlayerData.Get(player)
	if not profile or not canReceiveAnyFish(profile) then
		return fail("가방이 가득 찼습니다. 판매하거나 확장해 주세요")
	end
	cast(session)
	return { ok = true }
end

-- pressedAt: 클라이언트가 누른 서버 시각(workspace:GetServerTimeNow()). 지연을 봐주되 FISHING_LAG_ALLOWANCE보다 옛날 시각은 받지 않는다
local function onHit(player: Player, pressedAt: any)
	local session = sessions[player]
	if not session then
		return fail("낚시 중이 아닙니다")
	end
	if session.state ~= "bite" then
		return fail(if session.state == "waiting" then "아직 입질이 없습니다" else "지금은 당길 수 없습니다")
	end
	-- 입질 한 번에 한 번만 누를 수 있다
	session.state = "idle"
	session.token += 1
	local token = session.token

	local t = now()
	local pressTime = t
	if type(pressedAt) == "number" and pressedAt == pressedAt and pressedAt <= t + 0.05 and pressedAt >= t - Config.FISHING_LAG_ALLOWANCE then
		pressTime = math.min(pressedAt, t)
	end
	local elapsed = pressTime - session.biteAt
	local success = elapsed >= 0
		and elapsed <= Config.FISHING_BITE_WINDOW
		and Fishing.InZone(Fishing.NeedleAt(elapsed), session.zoneCenter)
	if not success then
		fireFx(session, "escape")
		return { ok = true, success = false, reason = "타이밍을 놓쳐 물고기가 도망갔습니다" }
	end

	local profile = PlayerData.Get(player)
	if not profile then
		return fail("데이터를 불러오는 중입니다")
	end
	local deco = Catalog.RollFish(rng)
	if not canReceive(profile, deco) then
		fireFx(session, "escape")
		return { ok = true, success = false, reason = "가방이 가득 차서 놓쳤습니다. 판매하거나 확장해 주세요" }
	end
	PlayerData.AddItem(profile, deco, Catalog.BaseTrait, 1, nil)
	GachaService.AnnounceItem(player, deco, Catalog.BaseTrait.id, nil, true)

	-- 머리 위로 들어 보인다. 이 동안은 다시 던질 수 없다
	session.state = "show"
	setPose(session, "lift")
	if session.rod then
		session.rod.Parent = nil
	end
	if session.bobber then
		session.bobber.Parent = nil
	end
	showCatch(session, deco)
	fireFx(session, "catch", { decoId = deco.id, rarity = deco.rarity })
	task.delay(Config.FISHING_SHOW_TIME, function()
		if sessions[player] ~= session or session.token ~= token then
			return
		end
		removeCatch(session)
		session.state = "idle"
		if session.rod and session.character.Parent then
			session.rod.Parent = session.character
		end
		if session.bobber and holes[session.hole] then
			session.bobber.Parent = holes[session.hole]
		end
		setPose(session, "rod")
		tell(player, { type = "ready" })
	end)

	return {
		ok = true,
		success = true,
		decoId = deco.id,
		rarity = deco.rarity,
		chance = Catalog.FishChance(deco),
		state = GachaService.BuildState(player),
	}
end

local function onRequest(player: Player, action: any, arg: any)
	-- 그만두기는 간격 제한 없이 항상 받는다 (당기기 바로 뒤에 눌러도 낚싯대가 남지 않게)
	if action == "cancel" then
		endSession(player, nil)
		return { ok = true }
	end
	local t = os.clock()
	if lastRequest[player] and t - lastRequest[player] < Config.FISHING_REQUEST_GAP then
		return fail("잠시 후 다시 해 주세요")
	end
	lastRequest[player] = t
	if action == "start" then
		return onStart(player, arg)
	elseif action == "cast" then
		return onCast(player)
	elseif action == "hit" then
		return onHit(player, arg)
	end
	return fail("잘못된 요청입니다")
end

-- 움직이거나 죽거나 캐릭터가 바뀌면 정리한다
local function watch()
	for player, session in sessions do
		local character, _, root = characterParts(player)
		if not character or character ~= session.character then
			endSession(player, "낚시가 끝났습니다")
		elseif ((root.Position - session.startPos) * Vector3.new(1, 0, 1)).Magnitude > Config.FISHING_LEAVE_DISTANCE then
			endSession(player, "자리를 벗어나 낚시를 그만두었습니다")
		end
	end
end

function FishingService.Init()
	findHoles()
	makeCabinSeats()
	Remotes.Fishing.OnServerInvoke = onRequest
	Players.PlayerRemoving:Connect(function(player)
		endSession(player, nil)
		lastRequest[player] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.25 then
			acc = 0
			watch()
		end
	end)
end

return FishingService
