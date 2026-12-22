-- 광장 리더보드 부스(Workspace.MapDecor.MarketBooths.Booth2Leaderboard) 판에 전체 서버 최고 트리 가치 1~3위를 적는다.
-- 판의 막대마다 투명 파트 RankBar(속성 Rank)가 앞뒤로 있다 (tools/deploy/place_market_booths2.luau가 만든다).
-- 밝은 막대 길이는 1위 값에 대한 비율이다. 아직 그 순위가 없으면 모델의 기본 막대가 그대로 보인다.
-- 값은 LeaderboardService가 상위 목록을 새로 받을 때마다 넘겨준다.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gacha = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gacha"))

local LeaderboardBooth = {}

local PIXELS_PER_STUD = 100
local MIN_FILL = 0.06 -- 값이 아주 작아도 막대가 조금은 보이게
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
local BAR_COLOR = Color3.fromRGB(176, 158, 146) -- 모델 막대(LbBar)보다 조금 밝게: 글자가 잘 보이도록
local FILL_COLOR = Color3.fromRGB(255, 240, 214) -- 모델의 LbBarFill
local TEXT_COLOR = Color3.fromRGB(62, 34, 24)

local function textLabel(name: string, x: number, width: number, align: Enum.TextXAlignment, parent: Instance)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextColor3 = TEXT_COLOR
	label.TextScaled = true
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.TextXAlignment = align
	label.Position = UDim2.fromScale(x, 0.14)
	label.Size = UDim2.fromScale(width, 0.72)
	label.ZIndex = 3
	label.Parent = parent
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 18
	limit.MaxTextSize = 52
	limit.Parent = label
	return label
end

local function buildGui(bar: BasePart)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "RankGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS_PER_STUD
	gui.LightInfluence = 0.3
	gui.MaxDistance = 150
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.BackgroundColor3 = BAR_COLOR
	back.BorderSizePixel = 0
	back.Size = UDim2.fromScale(1, 1)
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = FILL_COLOR
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = back
	textLabel("PlayerName", 0.03, 0.52, Enum.TextXAlignment.Left, back)
	textLabel("Value", 0.57, 0.4, Enum.TextXAlignment.Right, back)
	gui.Parent = bar
	return gui
end

-- entries: { { userId, name, value } } (높은 순서)
function LeaderboardBooth.Update(entries: { any })
	local decor = workspace:FindFirstChild("MapDecor")
	local booths = decor and decor:FindFirstChild("MarketBooths")
	local booth = booths and booths:FindFirstChild("Booth2Leaderboard")
	if not booth then
		return
	end
	local top = entries[1] and entries[1].value or 0
	for _, bar in booth:GetChildren() do
		if bar.Name ~= "RankBar" or not bar:IsA("BasePart") then
			continue
		end
		local entry = entries[bar:GetAttribute("Rank")]
		local gui: any = bar:FindFirstChild("RankGui")
		if entry then
			gui = gui or buildGui(bar)
			gui.Back.Fill.Size = UDim2.fromScale(math.clamp(entry.value / math.max(top, 1), MIN_FILL, 1), 1)
			gui.Back.PlayerName.Text = entry.name
			gui.Back.Value.Text = Gacha.FormatNumber(entry.value) .. "코인"
			gui.Enabled = true
		elseif gui then
			gui.Enabled = false
		end
	end
end

return LeaderboardBooth
