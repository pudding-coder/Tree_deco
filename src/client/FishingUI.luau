-- 빙어 낚시 조작 화면 · 포장마차 요리 메뉴 · 요리 버프 표시 (GAME_RULES.md '빙어 낚시', '포장마차')
-- 결과(잡혔는지, 무엇이 잡혔는지, 재료 빼기, 버프)는 모두 서버가 정한다. 여기서는 보여 주고 요청만 보낸다.
--
-- - 얼음 구멍(IceFishingZone.FishingSpot<번호>.Hole) 앞에 서면 "낚시하기" 버튼이 뜬다. 누가 쓰는 구멍이면 뜨지 않는다
-- - 포장마차(MapDecor.FoodTruck)의 VendorSpot 앞에 서거나 의자에 앉으면 화면 아래에 초록 "주문하기" 버튼이 뜬다 (요리 메뉴가 열려 있으면 숨긴다)
-- - 화면 왼쪽 위에 켜진 요리 버프와 남은 시간이 보인다
-- - 낚시 중에는 화면 가운데를 비운다: 오른쪽 아래(점프 자리) 낚시 버튼, 그 옆 "낚시 종료", 힘겨루기 때만 왼쪽 장력 게이지
-- - 낚시하는 3D 모습(자세·낚싯대·찌·느낌표·빙어)은 모두 src/client/FishingFx.luau가 그린다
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
local FishingFx = require(script.Parent.FishingFx)

local player = Players.LocalPlayer
local S = GachaUI.Style
local COLORS = S.COLORS
local THEME = S.THEME

local FishingUI = {}

local PROMPT_DISTANCE = 10 -- 구멍·포장마차 버튼이 뜨는 거리 (서버 FISHING_START_DISTANCE보다 짧게)
local MENU_CLOSE_DISTANCE = 24 -- 포장마차에서 이만큼 멀어지면 요리 메뉴를 닫는다
local COOK_TIME = Config.FOOD_COOK_TIME -- 요리하는 연출 시간(초). 버프는 서버가 이미 켰다
-- 낚시 버튼과 같은 키. Space·ButtonA는 점프 대신 낚시에 쓴다 (앉은 자리에서 일어나지 않게)
local HIT_KEYS = { Enum.KeyCode.Space, Enum.KeyCode.F, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonA }

-- 효과음 (Roblox에 들어 있는 기본 소리. 바꾸려면 rbxassetid://숫자 로 적는다)
local SOUNDS = {
	cook = "rbxasset://sounds/action_swim.mp3", -- 요리할 때 (지글지글 대신. 알맞은 소리를 찾으면 바꾼다)
	reel = "rbxasset://sounds/clickfast.wav", -- 낚싯줄을 감는 동안
}

local ui = {}
local fishing = nil -- 내 낚시 상태 { state = "Idle"|"Waiting"|"Bite"|"Reeling"|"Success"|"Fail", reel, reelStart, seed }
local holding = false -- 낚시 버튼을 누르고 있는지
local busy = false -- 서버 응답을 기다리는 중
local menuOpen = false
local vendorSpot: BasePart? = nil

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

----------------------------------------------------------------
-- 낚시 조작 화면
----------------------------------------------------------------

local IVORY = Color3.fromRGB(255, 248, 230)
local NAVY = Color3.fromRGB(24, 32, 68)
local GOLD = Color3.fromRGB(255, 214, 74)

local function frame(parent: Instance, name: string, props): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function round(parent: Instance, radius: UDim?)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius or UDim.new(1, 0)
	c.Parent = parent
end

local function outline(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- 두 점(버튼 안 0~1 좌표)을 잇는 막대 (낚싯대 그림)
local function bar(parent: Instance, size: number, x1: number, y1: number, x2: number, y2: number, thick: number, color: Color3)
	local dx, dy = (x2 - x1) * size, (y2 - y1) * size
	local f = frame(parent, "Bar", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale((x1 + x2) / 2, (y1 + y2) / 2),
		Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), thick),
		Rotation = math.deg(math.atan2(dy, dx)),
		BackgroundColor3 = color,
	})
	round(f)
end

-- 점프 버튼 자리 (Roblox 터치 조작과 같은 계산): 작은 화면은 작게
local function placeButtons()
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local small = math.min(view.X, view.Y) <= 500
	local size = if small then 84 else 124
	local x, y = if small then -60 else -110, if small then -55 else -150
	ui.fishButton.Size = UDim2.fromOffset(size, size)
	ui.fishButton.Position = UDim2.new(1, x, 1, y)
	ui.cancelButton.Position = UDim2.new(1, x - size / 2 - 12, 1, y + size / 2)
	ui.rodIcon:ClearAllChildren()
	local s = size * 0.9
	ui.rodIcon.Size = UDim2.fromOffset(s, s)
	bar(ui.rodIcon, s, 0.2, 0.84, 0.36, 0.64, s * 0.1, IVORY) -- 손잡이
	bar(ui.rodIcon, s, 0.34, 0.66, 0.56, 0.36, s * 0.055, IVORY)
	bar(ui.rodIcon, s, 0.55, 0.37, 0.76, 0.18, s * 0.035, IVORY)
	bar(ui.rodIcon, s, 0.76, 0.18, 0.78, 0.64, math.max(1, s * 0.015), IVORY) -- 줄
	local float = frame(ui.rodIcon, "Float", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.78, 0.67),
		Size = UDim2.fromOffset(s * 0.09, s * 0.09),
		BackgroundColor3 = Color3.fromRGB(235, 70, 60),
	})
	round(float)
	local reel = frame(ui.rodIcon, "Reel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.45, 0.66),
		Size = UDim2.fromOffset(s * 0.11, s * 0.11),
		BackgroundColor3 = IVORY,
	})
	round(reel)
end

local function buildFishingHud(gui: ScreenGui)
	local button = Instance.new("TextButton")
	button.Name = "FishButton"
	button.Text = ""
	button.AutoButtonColor = false
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.BackgroundColor3 = NAVY
	button.BackgroundTransparency = 0.3
	button.Visible = false
	button.Parent = gui
	round(button)
	ui.fishStroke = outline(button, IVORY, 4)
	ui.fishScale = Instance.new("UIScale")
	ui.fishScale.Parent = button
	ui.rodIcon = frame(button, "Rod", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1 })
	ui.fishButton = button

	local cancel = S.button({
		Name = "FishCancel",
		Text = "낚시 종료",
		TextSize = 15,
		Size = UDim2.fromOffset(104, 40),
		AnchorPoint = Vector2.new(1, 1),
		Color = COLORS.panelLight,
		Parent = gui,
	})
	cancel.Visible = false
	ui.cancelButton = cancel

	-- 장력 게이지: 왼쪽 가운데. 위 빨강(너무 팽팽), 가운데 초록(안정), 아래 노랑(느슨)
	local gauge = frame(gui, "Tension", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.55, 0),
		Size = UDim2.new(0, 38, 0.36, 0),
		BackgroundColor3 = NAVY,
		BackgroundTransparency = 0.3,
		Visible = false,
	})
	round(gauge)
	outline(gauge, IVORY, 2.5)
	ui.gauge = gauge
	local icon = FishingFx.FishIcon(gauge, 26)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 10)
	local track = frame(gauge, "Track", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 32),
		Size = UDim2.new(0, 16, 1, -58),
		BackgroundTransparency = 1,
	})
	local function zone(name: string, low: number, high: number, color: Color3)
		frame(track, name, {
			Position = UDim2.fromScale(0, 1 - high),
			Size = UDim2.fromScale(1, high - low),
			BackgroundColor3 = color,
		})
	end
	zone("Red", Config.FISHING_GREEN_HIGH, 1, Color3.fromRGB(232, 66, 58))
	zone("Green", Config.FISHING_GREEN_LOW, Config.FISHING_GREEN_HIGH, Color3.fromRGB(96, 206, 74))
	zone("Yellow", 0, Config.FISHING_GREEN_LOW, Color3.fromRGB(244, 196, 54))
	ui.needle = frame(track, "Needle", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 14, 0, 6),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		ZIndex = 2,
	})
	round(ui.needle)
	outline(ui.needle, NAVY, 1.5)
	local progress = frame(gauge, "Progress", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -12, 0, 7),
		BackgroundColor3 = Color3.fromRGB(12, 16, 38),
	})
	round(progress)
	ui.progress = frame(progress, "Fill", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = GOLD })
	round(ui.progress)

	ui.reelSound = Instance.new("Sound")
	ui.reelSound.Name = "FishingReel"
	ui.reelSound.SoundId = SOUNDS.reel
	ui.reelSound.Looped = true
	ui.reelSound.Volume = 0.25
	ui.reelSound.Parent = gui

	placeButtons()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(placeButtons)
	end
end

-- 낚시 중에는 점프를 막고 점프 버튼을 숨긴다 (그 자리에 낚시 버튼이 있다)
local jumpWas = nil
local function lockJump(lock: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if lock and not jumpWas then
			jumpWas = { humanoid = humanoid }
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		elseif not lock and jumpWas then
			jumpWas.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			jumpWas = nil
		end
	else
		jumpWas = nil
	end
	local touch = player.PlayerGui:FindFirstChild("TouchGui")
	local jump = touch and touch:FindFirstChild("JumpButton", true)
	if jump and jump:IsA("GuiObject") then
		jump.Visible = not lock
	end
end

local function setHolding(held: boolean)
	if holding == held then
		return
	end
	holding = held
	if fishing and fishing.state == "Reeling" and fishing.reel then
		local t = serverNow() - fishing.reelStart
		Fishing.Advance(fishing.reel, t)
		fishing.reel.held = held
		Remotes.FishingEvent:FireServer("hold", t, held)
	end
end

-- 버튼·게이지 모양 (매 프레임)
local function refreshHud()
	local state = fishing and fishing.state
	ui.fishButton.Visible = fishing ~= nil
	ui.cancelButton.Visible = fishing ~= nil
	ui.gauge.Visible = state == "Reeling"
	if not fishing then
		return
	end
	local biting = state == "Bite"
	local pulse = if biting then 1 + 0.08 * math.abs(math.sin(os.clock() * 7)) else 1
	ui.fishScale.Scale = pulse * (if holding then 0.9 else 1)
	ui.fishStroke.Color = if biting or state == "Reeling" then GOLD else IVORY
	ui.fishStroke.Thickness = if biting then 7 else 4
	ui.fishButton.BackgroundColor3 = if holding then Color3.fromRGB(196, 138, 30) else NAVY
	ui.fishButton.BackgroundTransparency = if holding then 0.05 else 0.3
	local reel = fishing.reel
	if state == "Reeling" and reel then
		ui.needle.Position = UDim2.fromScale(0.5, 1 - reel.tension)
		ui.progress.Size = UDim2.fromScale(math.clamp(reel.good / Config.FISHING_GOOD_TIME, 0, 1), 1)
	end
end

local function enter(state: string)
	if not fishing then
		return
	end
	fishing.state = state
	FishingFx.Mine.state = state
	FishingFx.Mine.tension = nil
	if state ~= "Reeling" then
		fishing.reel = nil
		ui.reelSound:Stop()
	end
end

local function onPressed()
	setHolding(true)
	if not fishing or fishing.state ~= "Bite" or busy then
		return
	end
	-- 입질에 반응했다: 서버를 기다리지 않고 바로 힘겨루기를 시작한다
	local pressedAt = serverNow()
	fishing.reel = Fishing.NewReel(fishing.seed)
	fishing.reelStart = pressedAt
	enter("Reeling")
	local reel = fishing.reel
	busy = true
	task.spawn(function()
		local result = request(Remotes.Fishing, "hit", pressedAt)
		busy = false
		if not result.ok and fishing and fishing.reel == reel then
			enter("Fail")
			toast(result.reason or "물고기가 도망갔습니다", COLORS.errorText)
		end
	end)
	-- 요청보다 먼저 손을 뗀 경우
	if not holding then
		reel.held = false
		task.defer(function()
			Remotes.FishingEvent:FireServer("hold", 0, false)
		end)
	end
end

local function onReleased()
	setHolding(false)
end

local hinted = false
local function openFishing()
	fishing = { state = "Waiting" }
	holding = false
	FishingFx.Mine.state = "Waiting"
	if not hinted then
		hinted = true
		toast("느낌표가 뜨면 낚시 버튼을 눌러 주세요. 그다음 누르고 놓으며 초록 칸을 지켜 주세요")
	end
	ContextActionService:BindActionAtPriority("FishingHit", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			onPressed()
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			onReleased()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, table.unpack(HIT_KEYS))
	lockJump(true)
end

local function closeFishing()
	fishing = nil
	holding = false
	FishingFx.Mine.state = nil
	FishingFx.Mine.tension = nil
	ContextActionService:UnbindAction("FishingHit")
	ui.reelSound:Stop()
	lockJump(false)
end

local function startFishing(holeIndex: number)
	if fishing or busy then
		return
	end
	busy = true
	local result = request(Remotes.Fishing, "start", holeIndex)
	busy = false
	if not result.ok then
		toast(result.reason or "낚시를 시작하지 못했습니다", COLORS.error)
	elseif not fishing then
		openFishing()
	end
end

local function cancelFishing()
	if not fishing then
		return
	end
	closeFishing()
	-- 앉아 있으면 일어선다 (점프를 막아 두어서 내 쪽에서 일으켜야 한다)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.SeatPart and humanoid.SeatPart.Name == "FishingSeat" then
		humanoid.Sit = false
		humanoid.Jump = true
	end
	task.spawn(request, Remotes.Fishing, "cancel")
end

-- 서버가 나에게만 보내는 알림
local function onPersonal(data)
	if type(data) ~= "table" or data.phase then
		return
	end
	if data.type == "started" then
		-- 의자에 앉아서 시작했다
		if not fishing then
			openFishing()
		end
	elseif data.type == "refused" then
		toast(tostring(data.reason or "낚시를 시작하지 못했습니다"), COLORS.error)
	elseif data.type == "ended" then
		if fishing then
			closeFishing()
			toast(tostring(data.reason or "낚시가 끝났습니다"), COLORS.subText)
		end
	elseif data.type == "bite" and type(data.seed) == "number" then
		if fishing then
			fishing.seed = data.seed
			enter("Bite")
		end
	elseif data.type == "success" then
		enter("Success")
		if data.state then
			GachaUI.ApplyState(data.state)
		end
		local deco = Catalog.DecorationById[data.decoId]
		if deco then
			local r = Rarity.List[deco.rarity]
			toast(string.format("낚았습니다: %s [%s] · 판매 %s코인", deco.name, r.name, Gacha.FormatNumber(Gacha.GetSellPrice(deco, 1))), r.color)
		end
	elseif data.type == "fail" then
		if fishing then
			enter("Fail")
			toast(tostring(data.reason or "물고기가 도망갔습니다"), COLORS.errorText)
		end
	end
end

-- 매 프레임: 힘겨루기 예측, 버튼·게이지, 서버가 알려 주는 다음 상태
local function stepFishing()
	if fishing then
		local reel = fishing.reel
		if fishing.state == "Reeling" and reel then
			Fishing.Advance(reel, serverNow() - fishing.reelStart)
			FishingFx.Mine.tension = reel.tension
			-- 결과는 서버가 정한다 (success·fail 알림)
			if holding and not reel.result then
				if not ui.reelSound.IsPlaying then
					ui.reelSound:Play()
				end
			else
				ui.reelSound:Stop()
			end
		elseif fishing.state == "Success" or fishing.state == "Fail" then
			-- 서버가 다시 던지면 대기 상태로
			local character = player.Character
			if character and character:GetAttribute("FishingState") == "Waiting" then
				enter("Waiting")
			end
		end
		lockJump(true)
	end
	refreshHud()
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
	-- 낚시 중에는 가진 빙어 수도 여기에 보인다
	local count = frame(hud, "SmeltCount", {
		LayoutOrder = 0,
		Size = UDim2.fromOffset(112, 36),
		BackgroundColor3 = NAVY,
		BackgroundTransparency = 0.2,
		Visible = false,
	})
	round(count)
	outline(count, IVORY, 2)
	local icon = FishingFx.FishIcon(count, 38)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	ui.smeltLabel = S.label({
		Name = "Count",
		Text = "0",
		TextSize = 18,
		Size = UDim2.new(1, -58, 1, 0),
		Position = UDim2.fromOffset(56, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = count,
	})
	ui.smeltCount = count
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
	ui.smeltCount.Visible = fishing ~= nil
	if fishing and state then
		local total = 0
		for _, stack in state.stacks do
			if string.find(stack.d, "Smelt") then
				total += stack.c
			end
		end
		ui.smeltLabel.Text = "×" .. total
	end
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
	buildFishingHud(gui)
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

	-- 낚시 버튼: 누르고 있는 동안 장력이 오른다. 손가락이 버튼 밖으로 나가서 떼어도 놓은 것으로 본다
	local pressInput: InputObject? = nil
	ui.fishButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressInput = input
			onPressed()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if pressInput and (input == pressInput or (input.UserInputType == Enum.UserInputType.MouseButton1 and pressInput.UserInputType == Enum.UserInputType.MouseButton1)) then
			pressInput = nil
			onReleased()
		end
	end)
	ui.cancelButton.Activated:Connect(cancelFishing)

	Remotes.FishingEvent.OnClientEvent:Connect(onPersonal) -- 모두에게 보내는 연출 알림(phase)은 FishingFx가 받는다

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

	RunService.RenderStepped:Connect(stepFishing)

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
