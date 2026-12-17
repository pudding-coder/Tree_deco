-- 얼음 위에서 살짝 미끄러지기
-- 발밑 재질이 Ice(빙어 체험 존 얼음 호수 등)이면 움직이는 방향이 바로 바뀌지 않고 천천히 따라온다.
-- 그래서 출발할 때 조금 늦게 붙고, 멈추거나 방향을 틀면 원래 가던 쪽으로 조금 더 미끄러진다.
-- 얼음에서 점프한 동안에도 이어지고, 얼음이 아닌 바닥에 닿으면 원래대로 돌아온다.
-- 세기는 Config.ICE_SLIDE_GRIP (작을수록 많이 미끄러진다, 0이면 끔). 보기만 바뀌고 게임 결과와 상관없다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local IceSlide = {}

-- 카메라 기준 입력(오른쪽 x, 앞 -z)을 세상 방향으로 바꾼다 (기본 조작이 하는 것과 같게)
local function toWorld(move: Vector3): Vector3
	local camera = workspace.CurrentCamera
	if not camera or move.Magnitude < 1e-3 then
		return Vector3.zero
	end
	local _, yaw = camera.CFrame:ToEulerAnglesYXZ()
	local v = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(move)
	v = Vector3.new(v.X, 0, v.Z)
	return if v.Magnitude > 1 then v.Unit else v
end

function IceSlide.Start()
	local grip = Config.ICE_SLIDE_GRIP
	if type(grip) ~= "number" or grip <= 0 then
		return
	end
	local player = Players.LocalPlayer
	local ok, controls = pcall(function()
		local module = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
		return module:GetControls()
	end)
	if not ok or not controls then
		warn("[얼음] 조작 모듈을 찾지 못해 미끄러지기를 끕니다")
		return
	end

	local slide = Vector3.zero
	local onIce = false
	-- 기본 조작(Input 순서)이 Move를 부른 다음에 덮어쓴다
	RunService:BindToRenderStep("IceSlide", Enum.RenderPriority.Character.Value + 1, function(dt: number)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or humanoid.Sit then
			slide, onIce = Vector3.zero, false
			return
		end
		local floor = humanoid.FloorMaterial
		if floor == Enum.Material.Ice then
			onIce = true
		elseif floor ~= Enum.Material.Air then
			onIce = false -- 공중이면 마지막 바닥 그대로
		end
		local desired = toWorld(controls:GetMoveVector())
		if not onIce then
			slide = desired
			return
		end
		slide = slide:Lerp(desired, 1 - math.exp(-grip * dt))
		if desired == Vector3.zero and slide.Magnitude < 0.03 then
			slide = Vector3.zero
		end
		humanoid:Move(slide, false)
	end)
end

return IceSlide
