-- 로벅스 상점 창과 확률 정보 창 (GAME_RULES.md '로벅스 결제')
-- 살 수 있는지와 지급은 서버(RobuxService)가 정한다. 여기서는 보여 주고 요청만 한다.
-- 유료 랜덤 상품은 사기 전에 모든 결과의 확률을 백분율로 볼 수 있어야 한다 (Roblox 정책)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local RobuxProducts = require(Shared:WaitForChild("RobuxProducts"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GachaUI = require(script.Parent.GachaUI)
local RobuxPrices = require(script.Parent.RobuxPrices)

local RobuxShopUI = {}

local Style = GachaUI.Style
local COLORS = Style.COLORS

local shopWindow, oddsWindow
local rows = {} -- [key] = { frame, info, button }
local oddsRows = {} -- { label, get(luck) }
local oddsTitle

-- 백분율. 처음 0이 아닌 자리부터 네 자리를 더 보여 준다 (정책이 정한 반올림 기준)
local function percent(p: number): string
	local value = p * 100
	if value <= 0 then
		return "0%"
	end
	local decimals = if value >= 1 then 4 else math.ceil(-math.log10(value)) + 4
	return string.format("%." .. decimals .. "f%%", value)
end

local function makeWindow(gui, name: string, title: string, height: number, zIndex: number)
	local window = Style.panel({
		Name = name,
		Size = UDim2.fromOffset(560, height),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Visible = false,
		Parent = gui,
	})
	window.ZIndex = zIndex
	local titleLabel = Style.label({
		Text = title,
		FontFace = Style.THEME.font,
		TextSize = 20,
		Size = UDim2.new(1, -170, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = window,
	})
	local close = Style.button({
		Text = "X",
		TextSize = 18,
		Size = UDim2.fromOffset(32, 30),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = window,
	})
	Style.useCloseIcon(close)
	close.Activated:Connect(function()
		window.Visible = false
	end)
	local list = Style.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.new(1, 0, 1, -60),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = window,
	})
	return window, titleLabel, list
end

local function note(parent, text: string, y: number)
	return Style.scaledLabel({
		Text = text,
		Font = Enum.Font.Gotham,
		TextColor3 = COLORS.subText,
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, y),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	}, 14, 9)
end

local function buildShop(gui)
	local list
	shopWindow, _, list = makeWindow(gui, "RobuxShop", "로벅스 상점", 460, 6)
	note(shopWindow, "룰렛은 결과가 무작위입니다. 사기 전에 확률 정보를 확인해 주세요.", 34)
	local oddsButton = Style.button({
		Text = "확률 정보",
		TextSize = 15,
		Size = UDim2.fromOffset(110, 30),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -44, 0, 0),
		Parent = shopWindow,
	})
	oddsButton.Activated:Connect(RobuxShopUI.OpenOdds)

	Style.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	for order, item in RobuxProducts.List do
		local frame = Style.create("Frame", {
			BackgroundColor3 = COLORS.panelLight,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -10, 0, 74),
			LayoutOrder = order,
			Parent = list,
		})
		Style.corner(frame, 10)
		Style.padding(frame, 12)
		Style.label({
			Text = item.name,
			TextSize = 18,
			Size = UDim2.new(1, -170, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		local info = Style.scaledLabel({
			Text = item.info,
			Font = Enum.Font.Gotham,
			TextColor3 = COLORS.subText,
			Size = UDim2.new(1, -170, 0, 24),
			Position = UDim2.fromOffset(0, 26),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		}, 14, 9)
		local button = Style.button({
			Text = "",
			TextSize = 16,
			Size = UDim2.fromOffset(150, 46),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Parent = frame,
		})
		button.Activated:Connect(function()
			RobuxShopUI.Buy(item.key)
		end)
		rows[item.key] = { frame = frame, info = info, button = button }
	end
end

local function buildOdds(gui)
	local list
	oddsWindow, oddsTitle, list = makeWindow(gui, "RobuxOdds", "확률 정보", 480, 7)
	note(oddsWindow, "지금 내 행운이 반영된 확률입니다. 반올림한 값이라 표시된 확률의 합이 100%와 조금 다를 수 있습니다.", 34)
	Style.create("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })

	local order = 0
	local function row(name: string, color: Color3, isTitle: boolean, get: ((probs: { number }) -> number)?)
		order += 1
		local frame = Style.create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, if isTitle then 30 else 22),
			LayoutOrder = order,
			Parent = list,
		})
		local size = if isTitle then 17 else 14
		Style.label({
			Text = name,
			TextSize = size,
			TextColor3 = color,
			Size = UDim2.fromScale(0.65, 1),
			Position = UDim2.fromOffset(if isTitle then 0 else 14, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		if get then
			local value = Style.label({
				Text = "",
				TextSize = size,
				Size = UDim2.fromScale(0.35, 1),
				Position = UDim2.fromScale(0.65, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = frame,
			})
			table.insert(oddsRows, { label = value, get = get })
		end
	end

	-- 장식: 등급 확률과 그 안의 장식 하나하나 (Catalog.RollDecoration과 같은 가중치)
	for rarityIndex, r in Rarity.List do
		row(r.name, r.color, true, function(probs)
			return probs[rarityIndex]
		end)
		local pool = Catalog.DecorationsByRarity[rarityIndex]
		local total = 0
		for _, deco in pool do
			total += deco.weight
		end
		for _, deco in pool do
			row(Catalog.ItemName(deco, Catalog.BaseTrait), COLORS.text, false, function(probs)
				return probs[rarityIndex] * deco.weight / total
			end)
		end
	end
	-- 특성·크기: 장식과 따로 뽑는다 (행운이 적용되지 않는다)
	local function group(title: string, entries, base)
		row(title, COLORS.gold, true)
		local rest = 1
		for _, entry in entries do
			if entry.n and not entry.retired then
				rest -= 1 / entry.n
			end
		end
		for _, entry in entries do
			if entry == base or (entry.n and not entry.retired) then
				row(string.format("%s (가치 ×%s)", entry.name, tostring(entry.mult)), COLORS.text, false, function()
					return if entry == base then rest else 1 / entry.n
				end)
			end
		end
	end
	group("특성 (장식마다 따로 정해집니다)", Catalog.Traits, Catalog.BaseTrait)
	group("크기 (가랜드는 항상 보통입니다)", Catalog.Sizes, Catalog.BaseSize)
end

local function refreshOdds(state)
	if not oddsWindow.Visible then
		return
	end
	oddsTitle.Text = string.format("확률 정보 · 행운 ×%.2f", state.luck)
	local probs = Gacha.GetProbabilities(state.luck)
	for _, entry in oddsRows do
		entry.label.Text = percent(entry.get(probs))
	end
end

local function refresh()
	local state = GachaUI.GetState()
	if not state then
		return
	end
	for _, item in RobuxProducts.List do
		local row = rows[item.key]
		row.frame.Visible = not item.random or state.paidRandom == true
		local owned = (item.pass and state.passes[item.pass]) or (item.effect and table.find(state.ownedEffects, item.effect) ~= nil)
		if owned then
			Style.setButton(row.button, "보유 중", false, COLORS.green)
		else
			Style.setButton(row.button, RobuxPrices.Text(item.key), RobuxPrices.IsReady(item.key), COLORS.green)
		end
		if item.spins then
			row.info.Text = string.format("%s (남은 횟수 %d회)", item.info, state.robuxSpins)
		end
	end
	refreshOdds(state)
end

-- 결제 창을 띄워 달라고 서버에 요청한다
local buying = false
function RobuxShopUI.Buy(key: string)
	if buying then
		return
	end
	buying = true
	local ok, result = pcall(function()
		return Remotes.BuyRobux:InvokeServer(key)
	end)
	buying = false
	if not ok or type(result) ~= "table" then
		GachaUI.ShowToast("서버와 연결이 불안정합니다. 다시 눌러 주세요", COLORS.error)
	elseif not result.ok then
		GachaUI.ShowToast(result.reason or "지금은 살 수 없습니다", COLORS.error)
	end
end

function RobuxShopUI.Open()
	GachaUI.CloseWindows()
	shopWindow.Visible = true
	refresh()
end

function RobuxShopUI.OpenOdds()
	oddsWindow.Visible = true
	refresh()
end

function RobuxShopUI.Start()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GachaGui")
	buildShop(gui)
	buildOdds(gui)
	GachaUI.RegisterWindow(shopWindow)
	GachaUI.RegisterWindow(oddsWindow)
	GachaUI.OpenRobuxShop = RobuxShopUI.Open
	GachaUI.BuyRobux = RobuxShopUI.Buy
	GachaUI.StateChanged:Connect(refresh)
	RobuxPrices.Changed:Connect(refresh)

	-- 지급됐거나 게임패스·지역 확인이 끝났다. 룰렛이 도는 중이면 결과가 미리 보이지 않게 멈춘 뒤에 받는다
	Remotes.RobuxEvent.OnClientEvent:Connect(function(text: string?)
		if text then
			GachaUI.ShowToast(text, COLORS.gold)
		end
		GachaUI.RefreshFromServer()
	end)
	RobuxPrices.Start()
	refresh()
end

return RobuxShopUI
