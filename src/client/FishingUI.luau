-- 빙어 낚시 화면 · 포장마차 요리 메뉴 · 요리 버프 표시 · 낚시 연출 (GAME_RULES.md '빙어 낚시', '포장마차')
-- 결과(잡혔는지, 무엇이 잡혔는지, 재료 빼기, 버프)는 모두 서버가 정한다. 여기서는 보여 주고 요청만 보낸다.
--
-- - 얼음 구멍(IceFishingZone.FishingSpot<번호>.Hole) 앞에 서면 "낚시하기" 버튼이 뜬다. 누가 쓰는 구멍이면 뜨지 않는다
-- - 포장마차(MapDecor.FoodTruck)의 VendorSpot 앞에 서거나 의자에 앉으면 화면 아래에 초록 "주문하기" 버튼이 뜬다 (요리 메뉴가 열려 있으면 숨긴다)
-- - 화면 왼쪽 위에 켜진 요리 버프와 남은 시간이 보인다
-- - 다른 사람이 낚시하는 모습(찌 던지기, 입질 느낌표, 물보라, 등급 연출)도 FishingEvent로 받아 내 화면에 그린다
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Fishing = require(Shared:WaitForChild("Fishing"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GachaUI = require(script.Parent.GachaUI)

local player = Players.LocalPlayer
local S = GachaUI.Style
local COLORS = S.COLORS
local THEME = S.THEME

local FishingUI = {}

local PROMPT_DISTANCE = 10 -- 구멍·포장마차 버튼이 뜨는 거리 (서버 FISHING_START_DISTANCE보다 짧게)
local MENU_CLOSE_DISTANCE = 24 -- 포장마차에서 이만큼 멀어지면 요리 메뉴를 닫는다
local COOK_TIME = Config.FOOD_COOK_TIME -- 요리하는 연출 시간(초). 버프는 서버가 이미 켰다
local HIT_KEYS = { Enum.KeyCode.F, Enum.KeyCode.ButtonX } -- 당기기·다시 던지기 키 (화면 버튼과 같은 동작)

-- 효과음 (Roblox에 들어 있는 기본 소리. 바꾸려면 rbxassetid://숫자 로 적는다)
local SOUNDS = {
	cast = "rbxasset://sounds/impact_water.mp3", -- 찌가 물에 떨어질 때
	bite = "rbxasset://sounds/electronicpingshort.wav", -- 입질 (느낌표와 같이)
	splash = "rbxasset://sounds/impact_water.mp3", -- 물고기를 끌어 올릴 때
	cook = "rbxasset://sounds/action_swim.mp3", -- 요리할 때 (지글지글 대신. 알맞은 소리를 찾으면 바꾼다)
}

local WATER_COLOR = Color3.fromRGB(170, 220, 255)
local GALAXY_COLORS = { Color3.fromRGB(150, 90, 255), Color3.fromRGB(80, 140, 255), Color3.fromRGB(255, 255, 255) }

local ui = {}
local fishing = nil -- 내 낚시 상태 { hole, state = "starting"|"waiting"|"bite"|"pulling"|"show"|"idle", biteAt, zoneCenter }
local busy = false -- 서버 응답을 기다리는 중
local menuOpen = false
local vendorSpot: BasePart? = nil
local bending = {} -- [UserId] = true (입질로 낚싯대가 휘는 중)

----------------------------------------------------------------
-- 작은 도구
----------------------------------------------------------------

local function playSound(id: string, parent: Instance?, volume: number?)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume or 0.6
	sound.RollOffMaxDistance = 90
	sound.Parent = parent or workspace
	sound:Play()
	Debris:AddItem(sound, 6)
end

local function toast(text: string, color: Color3?)
	GachaUI.ShowToast(text, color)
end

local function request(remote: RemoteFunction, ...)
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	if not ok or type(result) ~= "table" then
		return { ok = false, reason = "서버와 연결이 잠시 끊겼습니다. 다시 해 주세요" }
	end
	return result
end

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function characterOf(userId: number): Model?
	local p = Players:GetPlayerByUserId(userId)
	return p and p.Character
end

----------------------------------------------------------------
-- 연출 (모두의 화면에 그린다. 파티클은 적게)
----------------------------------------------------------------

-- 잠깐 보이는 보이지 않는 파트 (파티클·빛·소리를 붙인다)
local function fxAnchor(position: Vector3, life: number): Part
	local p = Instance.new("Part")
	p.Name = "FishingFx"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(position)
	p.Parent = workspace
	Debris:AddItem(p, life)
	return p
end

local function burst(position: Vector3, color: Color3 | ColorSequence, count: number, speed: number, size: number, life: number)
	local anchor = fxAnchor(position, life + 1)
	local e = Instance.new("ParticleEmitter")
	e.Color = if typeof(color) == "Color3" then ColorSequence.new(color) else color
	e.LightEmission = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.6) })
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.SpreadAngle = Vector2.new(35, 35)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, -workspace.Gravity * 0.25, 0)
	e.Rate = 0
	e.Parent = anchor
	e:Emit(count)
	return anchor
end

-- 물결: 납작한 고리가 퍼지며 사라진다
local function ripple(position: Vector3, color: Color3?)
	local ring = Instance.new("Part")
	ring.Name = "FishingRipple"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = color or WATER_COLOR
	ring.Transparency = 0.4
	ring.Size = Vector3.new(0.05, 0.6, 0.6)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, 4.4, 4.4),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 1)
end

-- 머리 위 느낌표
local function exclaim(character: Model)
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "FishingBite"
	gui.Size = UDim2.fromOffset(60, 60)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = "!"
	text.FontFace = THEME.font
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 220, 60)
	text.TextStrokeColor3 = THEME.outline
	text.TextStrokeTransparency = 0
	text.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = text
	gui.Parent = head
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	Debris:AddItem(gui, 1.6)
end

-- 입질 동안 낚싯대 마디를 아래로 휘게 한다 (마디 관절 Bend의 Transform)
local function bendRod(userId: number)
	bending[userId] = true
	task.spawn(function()
		local start = os.clock()
		while bending[userId] do
			local character = characterOf(userId)
			local rod = character and character:FindFirstChild("FishingRod")
			if rod then
				local t = os.clock() - start
				local amount = 0.22 + 0.08 * math.sin(t * 18)
				for _, joint in rod:GetDescendants() do
					if joint:IsA("Motor6D") and joint.Name == "Bend" then
						joint.Transform = CFrame.Angles(-amount, 0, 0)
					end
				end
			end
			RunService.Stepped:Wait()
		end
		local character = characterOf(userId)
		local rod = character and character:FindFirstChild("FishingRod")
		if rod then
			for _, joint in rod:GetDescendants() do
				if joint:IsA("Motor6D") and joint.Name == "Bend" then
					joint.Transform = CFrame.new()
				end
			end
		end
	end)
end

-- 머리 위 물고기: 커먼~에픽은 파닥이고, 레전더리 이상은 천천히 돈다 (시크릿은 더 천천히)
local function animateCatch(userId: number, rarity: number, decoId: string)
	task.spawn(function()
		local catch, weld
		for _ = 1, 40 do
			local character = characterOf(userId)
			catch = character and character:FindFirstChild("FishingCatch")
			if catch then
				weld = catch:FindFirstChild("CatchWeld", true)
				break
			end
			task.wait(0.05)
		end
		if not catch or not weld then
			return
		end
		-- 아이템마다 붙는 반짝이 (황금 빙어: 금빛, 은하수 빙어: 별)
		local emitterColor = if decoId == "FishGoldenSmelt"
			then ColorSequence.new(Color3.fromRGB(255, 215, 80))
			elseif decoId == "FishGalaxySmelt" then ColorSequence.new(GALAXY_COLORS[1], GALAXY_COLORS[2])
			else nil
		if emitterColor and weld.Part1 then
			local e = Instance.new("ParticleEmitter")
			e.Color = emitterColor
			e.LightEmission = 1
			e.Size = NumberSequence.new(0.35, 0)
			e.Lifetime = NumberRange.new(0.6, 1.1)
			e.Speed = NumberRange.new(0.5, 1.5)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Rate = 10
			e.Parent = weld.Part1
		end
		local base = weld.C0
		local start = os.clock()
		while weld.Parent and catch.Parent do
			local t = os.clock() - start
			local rot
			if rarity >= 5 then
				local speed = if rarity >= Rarity.Count then 0.9 else 1.6
				rot = CFrame.Angles(0, t * speed, 0)
			else
				rot = CFrame.Angles(0, 0, math.sin(t * 14) * 0.35 * math.max(0, 1 - t / 3))
			end
			weld.C0 = CFrame.new(base.Position) * rot * base.Rotation
			RunService.RenderStepped:Wait()
		end
	end)
end

-- 등급 연출 (구멍 위치에서)
local function rarityReveal(position: Vector3, rarity: number)
	local r = Rarity.List[rarity]
	playSound(SOUNDS.splash, fxAnchor(position, 3), 0.7)
	-- 커먼: 물방울만
	burst(position, WATER_COLOR, 12, 14, 0.35, 0.9)
	ripple(position)
	if rarity < 3 then
		return
	end
	-- 레어 이상: 등급 색 파티클 + 등급 소리
	burst(position + Vector3.new(0, 1, 0), r.color, 10 + rarity * 3, 10, 0.5, 1.4)
	local anchor = fxAnchor(position, 6)
	playSound(Config.GACHA_RARITY_SOUND_IDS[rarity] or "", anchor, 0.8)
	if rarity >= 6 then
		-- 미스틱: 물기둥 + 강한 빛 / 시크릿: 은하수 빛이 솟는다
		local secret = rarity >= Rarity.Count
		local column = Instance.new("Part")
		column.Name = "FishingColumn"
		column.Shape = Enum.PartType.Cylinder
		column.Anchored = true
		column.CanCollide = false
		column.CanQuery = false
		column.CanTouch = false
		column.Material = if secret then Enum.Material.Neon else Enum.Material.Glass
		column.Color = if secret then GALAXY_COLORS[1] else Color3.fromRGB(120, 190, 255)
		column.Transparency = if secret then 0.35 else 0.25
		column.Size = Vector3.new(0.2, 2.4, 2.4)
		column.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
		column.Parent = workspace
		local height = if secret then 30 else 14
		local rise = TweenInfo.new(if secret then 1.6 else 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(column, rise, {
			Size = Vector3.new(height, 2.4, 2.4),
			CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		}):Play()
		task.delay(if secret then 3 else 1.4, function()
			TweenService:Create(column, TweenInfo.new(0.8), { Transparency = 1 }):Play()
		end)
		Debris:AddItem(column, if secret then 4 else 2.4)
		local light = Instance.new("PointLight")
		light.Color = if secret then GALAXY_COLORS[2] else Color3.fromRGB(200, 235, 255)
		light.Range = 40
		light.Brightness = 8
		light.Parent = anchor
		TweenService:Create(light, TweenInfo.new(if secret then 4 else 1.6), { Brightness = 0 }):Play()
		if secret then
			-- 별이 위로 흩날린다
			local stars = Instance.new("ParticleEmitter")
			stars.Color = ColorSequence.new(GALAXY_COLORS[1], GALAXY_COLORS[3])
			stars.LightEmission = 1
			stars.Size = NumberSequence.new(0.5, 0)
			stars.Lifetime = NumberRange.new(1.5, 2.5)
			stars.Speed = NumberRange.new(6, 12)
			stars.SpreadAngle = Vector2.new(20, 20)
			stars.EmissionDirection = Enum.NormalId.Top
			stars.Rate = 18
			stars.Parent = anchor
			task.delay(3, function()
				stars.Enabled = false
			end)
		else
			burst(position, Color3.new(1, 1, 1), 16, 22, 0.6, 1.2)
		end
	end
end

local function onFx(data)
	if type(data) ~= "table" or type(data.userId) ~= "number" then
		return
	end
	local position = if typeof(data.position) == "Vector3" then data.position else nil
	local character = characterOf(data.userId)
	local phase = data.phase
	if phase ~= "bite" then
		bending[data.userId] = nil
	end
	-- 멀리 있는 낚시는 그리지 않는다 (가벼운 기기 배려)
	local camera = workspace.CurrentCamera
	if position and camera and (camera.CFrame.Position - position).Magnitude > 250 then
		return
	end
	if phase == "cast" and position then
		ripple(position)
		burst(position, WATER_COLOR, 6, 8, 0.25, 0.7)
		playSound(SOUNDS.cast, fxAnchor(position, 3), 0.35)
	elseif phase == "bite" then
		if character then
			exclaim(character)
		end
		bendRod(data.userId)
		if position then
			ripple(position)
			burst(position, WATER_COLOR, 8, 10, 0.3, 0.7)
			playSound(SOUNDS.bite, fxAnchor(position, 3), 0.8)
		end
	elseif phase == "escape" and position then
		ripple(position)
		burst(position, WATER_COLOR, 5, 6, 0.25, 0.6)
	elseif phase == "catch" and position and type(data.rarity) == "number" then
		local rarity = math.clamp(math.floor(data.rarity), 1, Rarity.Count)
		rarityReveal(position, rarity)
		animateCatch(data.userId, rarity, tostring(data.decoId))
	end
end

----------------------------------------------------------------
-- 낚시 창
----------------------------------------------------------------

local function buildFishingPanel(gui: ScreenGui)
	local panel = S.panel({
		Name = "FishingPanel",
		Size = UDim2.new(0.92, 0, 0, 196),
		Position = UDim2.new(0.5, 0, 1, -24),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
		Parent = gui,
	})
	S.create("UISizeConstraint", { MaxSize = Vector2.new(460, 196), Parent = panel })
	ui.panel = panel
	S.label({
		Text = "빙어 낚시",
		FontFace = THEME.font,
		TextSize = 20,
		Size = UDim2.new(1, 0, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	})
	ui.status = S.scaledLabel({
		Text = "",
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	}, 16, 10)
	ui.result = S.scaledLabel({
		Text = "",
		TextColor3 = COLORS.subText,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(0, 52),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	}, 14, 9)

	-- 게이지: 바늘이 왕복하고, 초록 칸에서 누르면 성공
	local gauge = S.create("Frame", {
		Name = "Gauge",
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 76),
		BackgroundColor3 = Color3.fromRGB(18, 26, 50),
		BorderSizePixel = 0,
		Parent = panel,
	})
	S.corner(gauge, 8)
	S.create("UIStroke", { Color = THEME.outline, Thickness = 2, Parent = gauge })
	ui.zone = S.create("Frame", {
		Name = "Zone",
		Size = UDim2.fromScale(Config.FISHING_ZONE_WIDTH, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		BackgroundColor3 = COLORS.green,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gauge,
	})
	S.corner(ui.zone, 6)
	ui.needle = S.create("Frame", {
		Name = "Needle",
		Size = UDim2.new(0, 6, 1, 10),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		Visible = false,
		Parent = gauge,
	})
	S.corner(ui.needle, 3)
	S.create("UIStroke", { Color = THEME.outline, Thickness = 1.5, Parent = ui.needle })
	ui.gauge = gauge

	ui.mainButton = S.button({
		Name = "Main",
		Text = "",
		TextSize = 20,
		Size = UDim2.new(0.64, -4, 0, 56),
		Position = UDim2.new(0, 0, 1, -56),
		Color = COLORS.green,
		Parent = panel,
	})
	ui.cancelButton = S.button({
		Name = "Cancel",
		Text = "그만하기",
		TextSize = 18,
		Size = UDim2.new(0.36, -4, 0, 56),
		Position = UDim2.new(1, 0, 1, -56),
		AnchorPoint = Vector2.new(1, 0),
		Color = COLORS.panelLight,
		Parent = panel,
	})
end

-- 상태에 맞게 버튼·게이지를 고친다
local function refreshFishing()
	if not fishing then
		ui.panel.Visible = false
		return
	end
	ui.panel.Visible = true
	local s = fishing.state
	ui.zone.Visible = s == "bite" or s == "pulling"
	ui.needle.Visible = s == "bite" or s == "pulling"
	if fishing.zoneCenter then
		ui.zone.Position = UDim2.fromScale(fishing.zoneCenter, 0)
	end
	if s == "bite" then
		S.setButton(ui.mainButton, "당기기", true, COLORS.green)
	elseif s == "idle" then
		S.setButton(ui.mainButton, "다시 던지기", true, Color3.fromRGB(46, 140, 240))
	elseif s == "show" then
		S.setButton(ui.mainButton, "들어 올리는 중", false, COLORS.green)
	elseif s == "pulling" then
		S.setButton(ui.mainButton, "당기는 중", false, COLORS.green)
	else
		S.setButton(ui.mainButton, "입질 기다리기", false, COLORS.green)
	end
end

local function setStatus(text: string, color: Color3?)
	ui.status.Text = text
	ui.status.TextColor3 = color or COLORS.text
end

local function closeFishing()
	fishing = nil
	ContextActionService:UnbindAction("FishingHit")
	refreshFishing()
end

local function onMainPressed()
	if not fishing or busy then
		return
	end
	if fishing.state == "bite" then
		-- 입질 한 번에 한 번만 누른다
		local pressedAt = serverNow()
		fishing.state = "pulling"
		refreshFishing()
		busy = true
		local result = request(Remotes.Fishing, "hit", pressedAt)
		busy = false
		if not fishing then
			return
		end
		if not result.ok then
			fishing.state = "idle"
			setStatus(result.reason or "다시 해 주세요", COLORS.errorText)
		elseif result.success then
			local deco = Catalog.DecorationById[result.decoId]
			local r = deco and Rarity.List[deco.rarity]
			fishing.state = "show"
			if deco and r then
				setStatus(string.format("낚았습니다: %s [%s]", deco.name, r.name), r.color)
				ui.result.Text = string.format(
					"확률 %s · 판매 %s코인 · 가방에 넣었습니다",
					Gacha.FormatOdds(Catalog.FishChance(deco)),
					Gacha.FormatNumber(Gacha.GetSellPrice(deco, 1))
				)
			end
			GachaUI.ApplyState(result.state)
		else
			fishing.state = "idle"
			setStatus(result.reason or "물고기가 도망갔습니다", COLORS.errorText)
			ui.result.Text = ""
		end
		refreshFishing()
	elseif fishing.state == "idle" then
		busy = true
		local result = request(Remotes.Fishing, "cast")
		busy = false
		if not fishing then
			return
		end
		if result.ok then
			fishing.state = "waiting"
			fishing.zoneCenter = nil
			setStatus("찌를 내렸습니다. 입질을 기다려 주세요")
			ui.result.Text = ""
		else
			setStatus(result.reason or "다시 해 주세요", COLORS.errorText)
		end
		refreshFishing()
	end
end

-- 낚시가 시작된 뒤 화면을 연다 (버튼으로 시작했을 때, 의자에 앉아 서버가 시작했을 때)
local function openFishing()
	setStatus("찌를 내렸습니다. 입질을 기다려 주세요")
	refreshFishing()
	ContextActionService:BindAction("FishingHit", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			task.spawn(onMainPressed)
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(HIT_KEYS))
end

local function startFishing(holeIndex: number)
	if fishing or busy then
		return
	end
	busy = true
	fishing = { hole = holeIndex, state = "starting" }
	setStatus("찌를 던지는 중입니다")
	ui.result.Text = ""
	refreshFishing()
	local result = request(Remotes.Fishing, "start", holeIndex)
	busy = false
	if not result.ok then
		fishing = nil
		refreshFishing()
		toast(result.reason or "낚시를 시작하지 못했습니다", COLORS.error)
		return
	end
	if fishing and fishing.state == "starting" then
		fishing.state = "waiting"
	end
	openFishing()
end

local function cancelFishing()
	if not fishing then
		return
	end
	closeFishing()
	task.spawn(request, Remotes.Fishing, "cancel")
end

-- 서버가 나에게만 보내는 알림
local function onPersonal(data)
	if type(data) ~= "table" or data.phase then
		return
	end
	if data.type == "started" and type(data.hole) == "number" then
		-- 의자에 앉아서 시작했다
		if not fishing then
			fishing = { hole = data.hole, state = "waiting" }
			ui.result.Text = ""
			openFishing()
		end
		return
	elseif data.type == "refused" then
		toast(tostring(data.reason or "낚시를 시작하지 못했습니다"), COLORS.error)
		return
	end
	if data.type == "ended" then
		if fishing then
			closeFishing()
			toast(tostring(data.reason or "낚시가 끝났습니다"), COLORS.subText)
		end
		return
	end
	if not fishing then
		return
	end
	if data.type == "bite" and type(data.biteAt) == "number" and type(data.zoneCenter) == "number" then
		fishing.state = "bite"
		fishing.biteAt = data.biteAt
		fishing.zoneCenter = data.zoneCenter
		setStatus("입질이 왔습니다! 바늘이 초록 칸에 있을 때 당겨 주세요", Color3.fromRGB(255, 220, 60))
	elseif data.type == "escape" then
		fishing.state = "idle"
		setStatus(tostring(data.reason or "물고기가 도망갔습니다"), COLORS.errorText)
	elseif data.type == "ready" then
		fishing.state = "idle"
	end
	refreshFishing()
end

----------------------------------------------------------------
-- 포장마차 요리 메뉴
----------------------------------------------------------------

local function ownedCount(state, decoId: string): number
	if not state then
		return 0
	end
	local total = 0
	for _, stack in state.stacks do
		if stack.d == decoId and stack.t == Catalog.BaseTrait.id and stack.s == nil then
			total += stack.c
		end
	end
	return total
end

-- 재료 장식 모델을 작은 창에 보여 준다 (요리 그림 대신)
local function foodPicture(parent: Instance, decoId: string)
	local frame = S.create("ViewportFrame", {
		Size = UDim2.fromOffset(64, 64),
		Position = UDim2.fromOffset(0, 4),
		BackgroundColor3 = Color3.fromRGB(255, 236, 200),
		BorderSizePixel = 0,
		Ambient = Color3.fromRGB(200, 200, 200),
		LightColor = Color3.fromRGB(255, 255, 255),
		Parent = parent,
	})
	S.corner(frame, 12)
	local folder = ReplicatedStorage:FindFirstChild("DecorationModels")
	local deco = Catalog.DecorationById[decoId]
	local source = folder and deco and folder:FindFirstChild(deco.model or deco.id)
	if not source then
		return
	end
	local model = source:Clone()
	model.Parent = frame
	local cf, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	local dist = math.max(size.X, size.Y, size.Z) * 1.3
	camera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.4, dist * 0.35, -dist), cf.Position)
	camera.FieldOfView = 45
	camera.Parent = frame
	frame.CurrentCamera = camera
end

local function buildCookWindow(gui: ScreenGui)
	local window = S.panel({
		Name = "CookWindow",
		Size = UDim2.new(0.94, 0, 0.8, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		Parent = gui,
	})
	S.create("UISizeConstraint", { MaxSize = Vector2.new(480, 520), Parent = window })
	ui.cookWindow = window
	S.label({
		Text = "포장마차",
		FontFace = THEME.font,
		TextSize = 22,
		Size = UDim2.new(1, -50, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = window,
	})
	S.label({
		Text = "낚은 빙어로 요리하면 잠깐 동안 효과가 켜집니다. 같은 종류 효과는 하나만 켜집니다",
		TextSize = 13,
		TextWrapped = true,
		TextColor3 = COLORS.subText,
		Size = UDim2.new(1, 0, 0, 32),
		Position = UDim2.fromOffset(0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = window,
	})
	local close = S.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(40, 40),
		Position = UDim2.new(1, 0, 0, -4),
		AnchorPoint = Vector2.new(1, 0),
		Parent = window,
	})
	S.useCloseIcon(close)
	close.Activated:Connect(function()
		FishingUI.SetCookOpen(false)
	end)

	local list = S.create("ScrollingFrame", {
		Name = "List",
		Size = UDim2.new(1, 0, 1, -70),
		Position = UDim2.fromOffset(0, 68),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = window,
	})
	S.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	ui.cookRows = {}
	for i, food in Catalog.Foods do
		local row = S.create("Frame", {
			Name = food.id,
			LayoutOrder = i,
			Size = UDim2.new(1, -8, 0, 96),
			BackgroundColor3 = COLORS.panelLight,
			BorderSizePixel = 0,
			Parent = list,
		})
		S.corner(row, 12)
		S.padding(row, 8)
		foodPicture(row, food.needs[1].decoId)
		S.label({
			Text = food.name,
			FontFace = THEME.font,
			TextSize = 18,
			Size = UDim2.new(1, -190, 0, 22),
			Position = UDim2.fromOffset(74, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		local buff = S.scaledLabel({
			Text = string.format("%s · %s", Catalog.BuffText(food.buff, food.mult), S.formatTime(food.duration)),
			TextColor3 = COLORS.gold,
			Size = UDim2.new(1, -190, 0, 18),
			Position = UDim2.fromOffset(74, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		}, 14, 9)
		local needs = S.scaledLabel({
			Text = "",
			Size = UDim2.new(1, -190, 0, 18),
			Position = UDim2.fromOffset(74, 44),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		}, 14, 9)
		S.scaledLabel({
			Text = food.desc,
			TextColor3 = COLORS.subText,
			Size = UDim2.new(1, -190, 0, 16),
			Position = UDim2.fromOffset(74, 64),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		}, 12, 8)
		local cook = S.button({
			Name = "Cook",
			Text = "요리하기",
			TextSize = 16,
			Size = UDim2.new(0, 104, 0, 48),
			Position = UDim2.new(1, 0, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Color = COLORS.gold,
			Parent = row,
		})
		ui.cookRows[food.id] = { needs = needs, buff = buff, button = cook, enabled = false }
		cook.Activated:Connect(function()
			FishingUI.Cook(food.id)
		end)
	end

	-- 요리하는 연출 (창 위에 덮는다)
	local overlay = S.create("Frame", {
		Name = "Cooking",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.1,
		Visible = false,
		ZIndex = 5,
		Parent = window,
	})
	S.corner(overlay, THEME.panelRadius)
	ui.cookTitle = S.label({
		Text = "",
		FontFace = THEME.font,
		TextSize = 22,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromScale(0, 0.38),
		ZIndex = 6,
		Parent = overlay,
	})
	local bar = S.create("Frame", {
		Size = UDim2.new(0.7, 0, 0, 18),
		Position = UDim2.fromScale(0.15, 0.52),
		BackgroundColor3 = Color3.fromRGB(18, 26, 50),
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = overlay,
	})
	S.corner(bar, 9)
	ui.cookFill = S.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.fromRGB(255, 150, 50),
		BorderSizePixel = 0,
		ZIndex = 7,
		Parent = bar,
	})
	S.corner(ui.cookFill, 9)
	ui.cookOverlay = overlay
end

local function refreshCook()
	local state = GachaUI.GetState()
	if not ui.cookRows then
		return
	end
	local now = serverNow()
	for _, food in Catalog.Foods do
		local row = ui.cookRows[food.id]
		local parts = {}
		local missing = nil
		for _, need in food.needs do
			local deco = Catalog.DecorationById[need.decoId]
			local have = ownedCount(state, need.decoId)
			table.insert(parts, string.format("%s %d/%d", deco.name, math.min(have, need.count), need.count))
			if have < need.count and not missing then
				missing = need.count - have
			end
		end
		row.needs.Text = "재료: " .. table.concat(parts, ", ")
		row.needs.TextColor3 = if missing then COLORS.errorText else COLORS.text
		-- 더 강한 같은 종류 버프가 켜져 있으면 만들 수 없다
		local current = state and state.buffs and state.buffs[food.buff]
		local currentFood = current and current.endsAt > now and Catalog.FoodById[current.id]
		local weaker = currentFood
			and Catalog.BuffStrength(food.buff, currentFood.mult) > Catalog.BuffStrength(food.buff, food.mult) + 1e-9
		if missing then
			S.setButton(row.button, string.format("%d마리 부족", missing), false, COLORS.gold)
		elseif weaker then
			S.setButton(row.button, "더 강한 효과 켜짐", false, COLORS.gold)
		else
			S.setButton(row.button, "요리하기", true, COLORS.gold)
		end
		row.enabled = not missing and not weaker
	end
end

local refreshOrderButton: () -> () = function() end -- Start에서 채운다

function FishingUI.SetCookOpen(open: boolean)
	menuOpen = open
	refreshOrderButton()
	if ui.cookWindow then
		ui.cookWindow.Visible = open
		if open then
			refreshCook()
		end
	end
end

function FishingUI.Cook(foodId: string)
	local row = ui.cookRows[foodId]
	if busy or not row or not row.enabled then
		return
	end
	busy = true
	local result = request(Remotes.Cook, foodId)
	if not result.ok then
		busy = false
		toast(result.reason or "요리하지 못했습니다", COLORS.error)
		refreshCook()
		return
	end
	local food = Catalog.FoodById[foodId]
	-- 요리하는 연출 (효과는 이미 켜졌다)
	ui.cookTitle.Text = "요리하는 중입니다: " .. food.name
	ui.cookFill.Size = UDim2.fromScale(0, 1)
	ui.cookOverlay.Visible = true
	playSound(SOUNDS.cook, workspace.CurrentCamera, 0.5)
	local tween = TweenService:Create(ui.cookFill, TweenInfo.new(COOK_TIME, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
	tween:Play()
	tween.Completed:Wait()
	ui.cookOverlay.Visible = false
	busy = false
	GachaUI.ApplyState(result.state)
	toast(
		string.format("요리가 나왔습니다: %s · %s · %s", food.name, Catalog.BuffText(food.buff, food.mult), S.formatTime(food.duration)),
		COLORS.gold
	)
	refreshCook()
end

----------------------------------------------------------------
-- 요리 버프 표시 (왼쪽 위)
----------------------------------------------------------------

local function buildBuffHud(gui: ScreenGui)
	local hud = S.create("Frame", {
		Name = "BuffHud",
		Size = UDim2.fromOffset(230, 0),
		Position = UDim2.fromOffset(12, 64),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = gui,
	})
	S.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = hud })
	ui.buffHud = hud
	ui.buffLabels = {}
	for i, kind in { "luck", "speed", "income" } do
		local lbl = S.label({
			Name = kind,
			LayoutOrder = i,
			Text = "",
			TextSize = 14,
			TextColor3 = COLORS.gold,
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = COLORS.panel,
			BackgroundTransparency = 0.15,
			TextXAlignment = Enum.TextXAlignment.Left,
			Visible = false,
			Parent = hud,
		})
		S.corner(lbl, 8)
		S.create("UIStroke", { Color = THEME.outline, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = lbl })
		S.create("UIPadding", { PaddingLeft = UDim.new(0, 8), Parent = lbl })
		ui.buffLabels[kind] = lbl
	end
end

local hadBuff = {}
local function refreshBuffHud()
	local state = GachaUI.GetState()
	local now = serverNow()
	local expired = false
	for kind, lbl in ui.buffLabels do
		local buff = state and state.buffs and state.buffs[kind]
		local food = buff and Catalog.FoodById[buff.id]
		local remaining = if buff then buff.endsAt - now else 0
		if food and remaining > 0 then
			lbl.Visible = true
			lbl.Text = string.format("%s · %s · %s", food.name, Catalog.BuffText(kind, food.mult), S.formatTime(remaining))
			hadBuff[kind] = true
		else
			lbl.Visible = false
			if hadBuff[kind] then
				hadBuff[kind] = nil
				expired = true
			end
		end
	end
	-- 버프가 끝나면 행운·속도·수입이 바뀌므로 서버 값을 다시 받는다
	if expired then
		task.spawn(function()
			local ok, result = pcall(function()
				return Remotes.GetState:InvokeServer()
			end)
			if ok and result then
				GachaUI.ApplyState(result)
			end
		end)
	end
end

----------------------------------------------------------------
-- 버튼(ProximityPrompt) 달기
----------------------------------------------------------------

local function newPrompt(parent: BasePart, action: string, object: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FishingPrompt"
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = parent
	return prompt
end

local function attachHole(hole: BasePart)
	local index = hole:GetAttribute("FishingHole")
	if type(index) ~= "number" or hole:FindFirstChild("FishingPrompt") then
		return
	end
	local prompt = newPrompt(hole, "낚시하기", "얼음 구멍")
	local function refresh()
		prompt.Enabled = (hole:GetAttribute("FishingUser") or 0) == 0 and fishing == nil
	end
	hole:GetAttributeChangedSignal("FishingUser"):Connect(refresh)
	refresh()
	prompt.Triggered:Connect(function()
		startFishing(index)
	end)
	-- 내가 낚시를 시작하거나 끝낼 때도 다시 본다
	task.spawn(function()
		while prompt.Parent do
			refresh()
			task.wait(0.5)
		end
	end)
end

local function attachVendor(spot: BasePart)
	-- 판매대 앞 버튼은 화면 아래 초록 "주문하기" 버튼 하나로 띄운다 (Start의 refreshOrderButton)
	vendorSpot = spot
end

local function consider(inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	if inst.Name == "Hole" and inst:GetAttribute("FishingHole") then
		attachHole(inst)
	elseif inst.Name == "VendorSpot" and inst:FindFirstAncestor("FoodTruck") then
		attachVendor(inst)
	end
end

----------------------------------------------------------------
-- 시작
----------------------------------------------------------------

function FishingUI.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FishingGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	buildFishingPanel(gui)
	buildCookWindow(gui)
	buildBuffHud(gui)

	-- 포장마차 판매대 앞(PROMPT_DISTANCE 안)이나 의자(FoodSeat)에 있으면 화면 아래에 "주문하기" 버튼을 띄운다.
	-- 요리 메뉴가 열려 있으면 숨긴다. 컴퓨터에서는 E 키로도 누를 수 있다
	local seatOrder = S.button({
		Name = "SeatOrder",
		Text = "주문하기",
		TextSize = 22,
		Size = UDim2.fromOffset(200, 56),
		Position = UDim2.new(0.5, 0, 1, -24),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = COLORS.green,
		Parent = gui,
	})
	seatOrder.Visible = false
	local onStool = false
	refreshOrderButton = function()
		local near = false
		if vendorSpot and vendorSpot.Parent then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			near = root ~= nil and (root.Position - vendorSpot.Position).Magnitude <= PROMPT_DISTANCE
		end
		seatOrder.Visible = (near or onStool) and not menuOpen
	end
	seatOrder.Activated:Connect(function()
		FishingUI.SetCookOpen(true)
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.E and seatOrder.Visible then
			FishingUI.SetCookOpen(true)
		end
	end)
	task.spawn(function()
		while true do
			refreshOrderButton()
			task.wait(0.2)
		end
	end)
	local seatConn: RBXScriptConnection? = nil
	local function watchSeat(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		if seatConn then
			seatConn:Disconnect()
		end
		local function refresh()
			local seat = humanoid.SeatPart
			onStool = seat ~= nil and string.match(seat.Name, "^FoodSeat") ~= nil
			if onStool then
				vendorSpot = vendorSpot or (seat :: Instance).Parent:FindFirstChild("VendorSpot", true) :: BasePart?
			end
			refreshOrderButton()
		end
		seatConn = humanoid:GetPropertyChangedSignal("SeatPart"):Connect(refresh)
		refresh()
	end
	player.CharacterAdded:Connect(watchSeat)
	if player.Character then
		task.spawn(watchSeat, player.Character)
	end

	ui.mainButton.Activated:Connect(function()
		task.spawn(onMainPressed)
	end)
	ui.cancelButton.Activated:Connect(cancelFishing)

	Remotes.FishingEvent.OnClientEvent:Connect(function(data)
		if type(data) ~= "table" then
			return
		end
		if data.phase then
			onFx(data)
		else
			onPersonal(data)
		end
	end)

	GachaUI.StateChanged:Connect(function()
		if menuOpen then
			refreshCook()
		end
		refreshBuffHud()
	end)

	-- 맵이 스트리밍되므로 구멍·포장마차는 가까이 가야 생긴다. 생길 때마다 버튼을 단다
	workspace.DescendantAdded:Connect(consider)
	for _, d in workspace:GetDescendants() do
		consider(d)
	end
	-- 구멍 속성(FishingHole)은 서버가 시작할 때 붙인다. 먼저 생긴 구멍은 속성이 붙을 때 다시 본다
	local zone = workspace:FindFirstChild("IceFishingZone")
	if zone then
		for _, d in zone:GetDescendants() do
			if d.Name == "Hole" and d:IsA("BasePart") then
				d:GetAttributeChangedSignal("FishingHole"):Once(function()
					attachHole(d)
				end)
			end
		end
	end

	-- 게이지 바늘
	RunService.RenderStepped:Connect(function()
		if fishing and (fishing.state == "bite" or fishing.state == "pulling") and fishing.biteAt then
			local needle = Fishing.NeedleAt(serverNow() - fishing.biteAt)
			ui.needle.Position = UDim2.fromScale(needle, 0.5)
			local inZone = fishing.zoneCenter and Fishing.InZone(needle, fishing.zoneCenter)
			ui.needle.BackgroundColor3 = if inZone then Color3.fromRGB(255, 240, 120) else Color3.fromRGB(255, 255, 255)
		end
	end)

	-- 버프 시간, 포장마차에서 멀어지면 메뉴 닫기
	task.spawn(function()
		while true do
			refreshBuffHud()
			if menuOpen and vendorSpot then
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if not vendorSpot.Parent or (root and (root.Position - vendorSpot.Position).Magnitude > MENU_CLOSE_DISTANCE) then
					FishingUI.SetCookOpen(false)
				end
			end
			task.wait(0.5)
		end
	end)
end

return FishingUI
