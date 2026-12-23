-- 폰에서 늘 가로 화면으로 시작한다. 플레이스 파일의 StarterGui.ScreenOrientation 값과 상관없이 여기서 정한다
-- (LandscapeSensor: 가로로 고정하고, 폰을 뒤집으면 반대쪽 가로로 돈다)
game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui").ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local GachaUI = require(script.Parent.GachaUI)
local TraitAnimator = require(script.Parent.TraitAnimator)
local Footsteps = require(script.Parent.Footsteps)
local IceSlide = require(script.Parent.IceSlide)
local VotePrompts = require(script.Parent.VotePrompts)
local Weather = require(script.Parent.Weather)
local Music = require(script.Parent.Music)
local BoothPrompts = require(script.Parent.BoothPrompts)
local FishingUI = require(script.Parent.FishingUI)
local FishingFx = require(script.Parent.FishingFx)
local EatAnim = require(script.Parent.EatAnim)
local HeldPose = require(script.Parent.HeldPose)
local SlotReels = require(script.Parent.SlotReels)
local TreeFxMotion = require(script.Parent.TreeFxMotion)
local BoothTrain = require(script.Parent.BoothTrain)
local SnowballUI = require(script.Parent.SnowballUI)
local IceWater = require(script.Parent.IceWater)
local PrankFx = require(script.Parent.PrankFx)
local PrankUI = require(script.Parent.PrankUI)
local RobuxShopUI = require(script.Parent.RobuxShopUI)

Music.Start()
TraitAnimator.Start()
GachaUI.Start()
RobuxShopUI.Start() -- 로벅스 상점·확률 정보 창 (GachaUI의 로벅스 버튼들이 이 창을 연다)
Footsteps.Start()
IceSlide.Start()
Weather.Start()
task.spawn(VotePrompts.Start) -- 서버가 Plots 폴더를 만들 때까지 기다린다
task.spawn(BoothPrompts.Start) -- 광장 부스 앞 버튼 (룰렛·물약·업그레이드 창 열기)
FishingUI.Start() -- 빙어 낚시 버튼·장력 게이지 · 포장마차 요리 메뉴 · 요리 버프 표시
FishingFx.Start() -- 낚시하는 자세·낚싯대·찌·느낌표·잡힌 빙어 (모두의 화면)
EatAnim.Start() -- 포장마차에서 음식을 먹는 동작 (팔을 뻗어 집고 입에 넣어 씹기)
HeldPose.Start() -- 장식을 손에 든 캐릭터의 팔 자세
SlotReels.Start() -- 룰렛을 돌리면 룰렛 부스 슬롯머신 릴도 같이 돈다
TreeFxMotion.Start() -- 상점 트리 효과 움직임 (고양이 산책, 나비, UFO)
BoothTrain.Start() -- 업그레이드 부스 둘레를 도는 작은 기차
IceWater.Start() -- 빙어 낚시 얼음 구멍의 빙어·물결
SnowballUI.Start() -- 눈뭉치 조준·던지기, 날아가는 모습
task.spawn(PrankFx.Start) -- 트리 장난 효과 (불·뒤집기·휴지·물)
PrankUI.Start() -- 트리 장난 버튼 (집기·쓰기·물 담기)

-- 아래 도구 칸(Backpack)을 숨긴다. 이 게임의 도구는 트리 장식을 잡을 때 생기는 보이지 않는 사본과
-- 장난 아이템(서버 PrankService가 바로 손에 쥐여 준다)뿐이라, 칸이 보이면 눌러서 내려놓을 수 있어 헷갈린다
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
-- 오른쪽 위 플레이어 목록을 숨긴다. 그 자리에 코인 칸과 메뉴가 있어 겹친다 (코인은 코인 칸에 보인다)
-- 다시 보이게 하려면 이 줄을 지운다
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)

-- 트리에 걸린 장식을 잡고 붙어 있을 때 점프하면 놓는다 (서버 TreeService의 holdable)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local releaseHold = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ReleaseHold")
UserInputService.JumpRequest:Connect(function()
	local character = Players.LocalPlayer.Character
	if character and character:GetAttribute("HoldingTree") then
		releaseHold:FireServer()
	end
end)

print("[Tree_deco] 클라이언트 시작")
