-- 빙어 낚시 서버 처리 (GAME_RULES.md '빙어 낚시'). 잡히는지와 무엇이 잡히는지는 항상 서버가 정한다.
--
-- 흐름: 구멍 앞에서 "start" → Waiting → FISHING_BITE_MIN~MAX초 뒤 Bite → 시간 안에 "hit"하면 Reeling(장력 힘겨루기)
--   → Success 또는 Fail → 잠시 뒤 저절로 다시 Waiting. 언제든 "cancel"로 그만둔다(Idle). 움직이거나 죽거나 나가면 서버가 정리한다.
-- 상태는 캐릭터 속성 FishingState·FishingHole·FishingTension·FishingCatch에 적는다. 모두의 화면(src/client/FishingFx.luau)이
-- 그것을 보고 자세·낚싯대 휨·찌·빙어를 그린다. 힘겨루기 중 누르고 놓는 것은 FishingEvent:FireServer("hold", 흐른 초, 누름)로 받는다.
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

local LINE_COLOR = Color3.fromRGB(240, 244, 250)
-- 낚싯대 마디 이음새가 손에서 앞으로 떨어진 거리 (tools/blender/make_fishing_kit.py의 JOINTS와 같아야 한다)
local ROD_JOINTS = { 0.7, 2.4, 3.9, 5.3 }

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

local function weld(a: BasePart, b: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
	return w
end

local function loosePart(p: BasePart)
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
end

-- 플레이스의 ReplicatedStorage.FishingModels에서 가져온다 (tools/deploy/place_fishing_kit.luau).
-- 없으면(Studio에서 코드만 돌릴 때) 같은 묶음 이름의 단순한 파트로 만든다
local function kitParts(name: string): { BasePart }
	local models = ReplicatedStorage:FindFirstChild("FishingModels")
	local source = models and models:FindFirstChild(name)
	local out = {}
	if source then
		for _, d in source:GetChildren() do
			if d:IsA("BasePart") then
				table.insert(out, d:Clone())
			end
		end
	end
	if #out > 0 then
		return out
	end
	local function box(group: string, size: Vector3, at: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Name = name .. "_" .. group .. "_Simple"
		p.Size = size
		p.CFrame = at
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		table.insert(out, p)
	end
	if name == "FishRod" then
		box("Handle", Vector3.new(0.28, 0.28, 1.2), CFrame.new(0, 0, -0.1), Color3.fromRGB(96, 58, 32))
		for i = 1, 3 do
			local a, b = ROD_JOINTS[i], ROD_JOINTS[i + 1]
			local thick = 0.2 - i * 0.04
			box("Seg" .. i, Vector3.new(thick, thick, b - a), CFrame.new(0, 0, -(a + b) / 2), Color3.fromRGB(150, 94, 52))
		end
	else
		box("Body", Vector3.new(0.5, 0.6, 0.5), CFrame.new(), Color3.fromRGB(214, 40, 42))
	end
	return out
end

-- 낚싯대: 손잡이 + 3마디(각 화면이 마디 관절 Bend를 굽힌다) + 끝에서 구멍의 찌로 이어지는 줄(Beam)
local function attachRod(session)
	local character = session.character
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	local model = Instance.new("Model")
	model.Name = "FishingRod"
	local groups = {} -- [묶음] = 대표 파트 (나머지 색은 여기에 붙인다)
	local at = {} -- [파트] = 낚싯대 원점 기준 CFrame
	for _, part in kitParts("FishRod") do
		local group = string.match(part.Name, "^FishRod_(%w+)_") or "Handle"
		at[part] = part.CFrame
		loosePart(part)
		local main = groups[group]
		if main then
			weld(main, part, at[main]:ToObjectSpace(at[part]))
		else
			groups[group] = part
		end
		part.Parent = model
	end
	local handle = groups.Handle
	if not handle then
		model:Destroy()
		return
	end
	-- 손 기준 앞(-Z)에서 35도 아래로 꽂는다. 팔을 앞으로 들면(FishingFx) 앞쪽 위를 가리킨다
	local handOffset = if hand.Name == "RightHand" then CFrame.new(0, -0.15, 0) else CFrame.new(0, -1, 0)
	weld(hand, handle, handOffset * CFrame.Angles(math.rad(-35), 0, 0) * at[handle])
	local prev = handle
	for i = 1, 3 do
		local seg = groups["Seg" .. i]
		if not seg then
			break
		end
		local joint = CFrame.new(0, 0, -ROD_JOINTS[i])
		local m = Instance.new("Motor6D")
		m.Name = "Bend"
		m.Part0 = prev
		m.Part1 = seg
		m.C0 = at[prev]:ToObjectSpace(joint)
		m.C1 = at[seg]:ToObjectSpace(joint)
		m.Parent = seg
		prev = seg
	end
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.CFrame = at[prev]:ToObjectSpace(CFrame.new(0, 0, -ROD_JOINTS[4]))
	tip.Parent = prev
	model.Parent = character
	session.rod = model

	-- 찌: 구멍 물 위에 떠 있다 (고정한 첫 파트에 나머지를 붙인다. 캐릭터 안에는 두지 않는다)
	local hole = holes[session.hole]
	local home = CFrame.new(waterPoint(hole) + Vector3.new(0, 0.05, 0))
	local bobber = Instance.new("Model")
	bobber.Name = "FishingBobber"
	local main
	for _, part in kitParts("FishBobber") do
		local offset = part.CFrame
		loosePart(part)
		part.CFrame = home * offset
		if main then
			weld(main, part, main.CFrame:ToObjectSpace(part.CFrame))
		else
			main = part
			main.Anchored = true
		end
		part.Parent = bobber
	end
	bobber.PrimaryPart = main
	local ring = Instance.new("Attachment")
	ring.Name = "LineEnd"
	ring.CFrame = main.CFrame:ToObjectSpace(home * CFrame.new(0, 0.55, 0))
	ring.Parent = main
	local line = Instance.new("Beam")
	line.Name = "Line"
	line.Attachment0 = tip
	line.Attachment1 = ring
	line.Width0 = 0.05
	line.Width1 = 0.05
	line.Color = ColorSequence.new(LINE_COLOR)
	line.FaceCamera = true
	line.Segments = 4
	line.Parent = main
	bobber:SetAttribute("FishingUser", session.player.UserId)
	bobber:SetAttribute("Home", main.CFrame)
	bobber.Parent = hole
	session.bobber = bobber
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

local function setState(session, state: string)
	session.state = state
	session.character:SetAttribute("FishingState", state)
end

function endSession(player: Player, reason: string?)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	session.token += 1
	session.reel = nil
	if holeUser[session.hole] == player then
		holeUser[session.hole] = nil
		local hole = holes[session.hole]
		if hole then
			hole:SetAttribute("FishingUser", 0)
		end
	end
	for _, name in { "FishingState", "FishingHole", "FishingTension", "FishingCatch" } do
		session.character:SetAttribute(name, nil)
	end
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
-- 낚시 흐름
----------------------------------------------------------------

local cast

-- seconds 뒤에도 같은 판이면 fn을 부른다
local function later(session, seconds: number, fn: () -> ())
	local token = session.token
	task.delay(seconds, function()
		if sessions[session.player] == session and session.token == token then
			fn()
		end
	end)
end

-- 낚았거나 놓친 뒤: 잠시 보여 주고 다시 던진다
local function again(session, seconds: number)
	later(session, seconds, function()
		local profile = PlayerData.Get(session.player)
		if not profile or not canReceiveAnyFish(profile) then
			endSession(session.player, "가방이 가득 찼습니다. 판매하거나 확장해 주세요")
			return
		end
		cast(session)
	end)
end

local function miss(session, reason: string)
	session.token += 1
	session.reel = nil
	setState(session, "Fail")
	session.character:SetAttribute("FishingTension", nil)
	tell(session.player, { type = "fail", reason = reason })
	fireFx(session, "escape")
	again(session, Config.FISHING_FAIL_TIME)
end

-- 찌를 던진다: 입질 시각을 서버가 정하고, 그 시각에 입질을 알린다
function cast(session)
	session.token += 1
	session.character:SetAttribute("FishingCatch", nil)
	session.character:SetAttribute("FishingTension", nil)
	setState(session, "Waiting")
	fireFx(session, "cast")
	later(session, rng:NextNumber(Config.FISHING_BITE_MIN, Config.FISHING_BITE_MAX), function()
		session.biteAt = now()
		session.seed = rng:NextInteger(1, 1000000)
		setState(session, "Bite")
		tell(session.player, { type = "bite", biteAt = session.biteAt, seed = session.seed })
		fireFx(session, "bite")
		-- 시간 안에 누르지 않으면 도망간다
		later(session, Config.FISHING_BITE_WINDOW + Config.FISHING_LAG_ALLOWANCE, function()
			if session.state == "Bite" then
				miss(session, "물고기가 도망갔습니다")
			end
		end)
	end)
end

local function reward(session)
	local player = session.player
	local profile = PlayerData.Get(player)
	if not profile then
		return miss(session, "물고기가 도망갔습니다")
	end
	local deco = Catalog.RollFish(rng)
	if not canReceive(profile, deco) then
		return miss(session, "가방이 가득 차서 놓쳤습니다. 판매하거나 확장해 주세요")
	end
	session.token += 1
	session.reel = nil
	PlayerData.AddItem(profile, deco, Catalog.BaseTrait, 1, nil)
	GachaService.AnnounceItem(player, deco, Catalog.BaseTrait.id, nil, true)
	session.character:SetAttribute("FishingCatch", deco.id)
	session.character:SetAttribute("FishingTension", nil)
	setState(session, "Success")
	tell(player, { type = "success", decoId = deco.id, state = GachaService.BuildState(player) })
	fireFx(session, "catch", { decoId = deco.id, rarity = deco.rarity })
	again(session, Config.FISHING_SUCCESS_TIME)
end

local function advanceReel(session, untilT: number)
	local reel = session.reel
	Fishing.Advance(reel, untilT)
	if reel.result == "success" then
		reward(session)
	elseif reel.result then
		miss(session, if reel.result == "snapped" then "줄이 너무 팽팽해서 놓쳤습니다" else "줄이 느슨해서 놓쳤습니다")
	end
end

-- 매 프레임: 힘겨루기를 서버 시각에 맞춰 계산한다 (누름 기록이 늦게 닿는 만큼 뒤에서 따라간다)
local function stepReels()
	for _, session in sessions do
		if session.state == "Reeling" and session.reel then
			advanceReel(session, now() - session.reelStart - Config.FISHING_LAG_ALLOWANCE)
			if session.reel then
				session.character:SetAttribute("FishingTension", math.floor(session.reel.tension * 50 + 0.5) / 50)
			end
		end
	end
end

-- 낚시 버튼을 누르고 놓은 때. t: 힘겨루기를 시작한 뒤 흐른 초 (지난 계산보다 앞이거나 앞날이면 맞춰 쓴다)
local function onHold(player: Player, kind: any, t: any, held: any)
	local session = sessions[player]
	if kind ~= "hold" or not session or session.state ~= "Reeling" or not session.reel then
		return
	end
	if type(t) ~= "number" or t ~= t or type(held) ~= "boolean" then
		return
	end
	advanceReel(session, math.min(t, now() - session.reelStart + 0.05))
	if session.reel then
		session.reel.held = held
	end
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
		state = "Idle",
		token = 0,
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
	character:SetAttribute("FishingHole", holeIndex)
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

-- 입질에 반응해 낚시 버튼을 눌렀다. pressedAt: 누른 서버 시각. FISHING_LAG_ALLOWANCE보다 옛날 시각은 받지 않는다
local function onHit(player: Player, pressedAt: any)
	local session = sessions[player]
	if not session then
		return fail("낚시 중이 아닙니다")
	end
	if session.state ~= "Bite" then
		return fail("지금은 당길 수 없습니다")
	end
	local t = now()
	local pressTime = t
	if type(pressedAt) == "number" and pressedAt == pressedAt and pressedAt <= t + 0.05 and pressedAt >= t - Config.FISHING_LAG_ALLOWANCE then
		pressTime = math.min(pressedAt, t)
	end
	if pressTime - session.biteAt > Config.FISHING_BITE_WINDOW then
		miss(session, "물고기가 도망갔습니다")
		return fail("물고기가 도망갔습니다")
	end
	session.token += 1
	session.reel = Fishing.NewReel(session.seed)
	session.reelStart = pressTime
	setState(session, "Reeling")
	fireFx(session, "reel")
	return { ok = true }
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
	Remotes.FishingEvent.OnServerEvent:Connect(onHold)
	Players.PlayerRemoving:Connect(function(player)
		endSession(player, nil)
		lastRequest[player] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		stepReels()
		acc += dt
		if acc >= 0.25 then
			acc = 0
			watch()
		end
	end)
end

return FishingService
