-- 빙어 낚시 얼음 구멍의 물 움직임: 빙어가 빙빙 헤엄치고, 물결이 퍼지고, 얼음 조각이 출렁인다. 보기만 한다.
-- 모델(FishingSpot<번호>.HoleArt)은 플레이스에 있다 (tools/deploy/place_ice_holes.luau). 내 화면에서만 움직인다.
local RunService = game:GetService("RunService")

local IceWater = {}

local MAX_DISTANCE = 90 -- 카메라가 이보다 멀면 움직이지 않는다
local FISH_SPEED = { Fish1 = 0.55, Fish2 = 0.4, Fish3 = 0.75 } -- 도는 빠르기(라디안/초). 모델의 머리 쪽(+)으로만 돈다
local RIPPLE_SECONDS = 2.6 -- 물결 하나가 퍼져 사라지는 시간

local function prepare(art: Instance)
	local center = art:GetAttribute("Center")
	if typeof(center) ~= "CFrame" then
		return nil
	end
	local parts = {}
	for _, part in art:GetChildren() do
		local group = string.match(part.Name, "^(%a+%d)_")
		if part:IsA("BasePart") and group then
			-- 처음 상태를 적어 두고 매번 거기에서 계산한다
			table.insert(parts, {
				part = part,
				group = group,
				base = part:GetAttribute("Base") or part.CFrame,
				size = part:GetAttribute("BaseSize") or part.Size,
			})
			part:SetAttribute("Base", parts[#parts].base)
			part:SetAttribute("BaseSize", parts[#parts].size)
		end
	end
	return { art = art, center = center, parts = parts, count = #art:GetChildren() }
end

local function animate(hole, now: number)
	local center = hole.center
	for _, item in hole.parts do
		local part, group, base = item.part, item.group, item.base
		if not part.Parent then
			continue
		end
		if FISH_SPEED[group] then
			-- 구멍 가운데를 돌면서 살짝 꼬리를 친다
			local turn = now * FISH_SPEED[group] + math.sin(now * 9) * 0.04
			local spin = center * CFrame.Angles(0, turn, 0) * center:Inverse()
			part.CFrame = spin * base
		elseif string.sub(group, 1, 6) == "Ripple" then
			local k = (now / RIPPLE_SECONDS + (if group == "Ripple2" then 0.5 else 0)) % 1
			local scale = 0.4 + k * 1.1
			part.Size = item.size * Vector3.new(scale, 1, scale)
			part.Transparency = 0.25 + 0.75 * k
		elseif string.sub(group, 1, 4) == "Chip" then
			local n = tonumber(string.sub(group, 5)) or 1
			part.CFrame = base + Vector3.new(0, math.sin(now * 1.7 + n * 2.1) * 0.045, 0)
		end
	end
end

function IceWater.Start()
	local holes = {} -- [HoleArt] = 준비한 것
	task.spawn(function()
		local zone = workspace:WaitForChild("IceFishingZone", 120)
		if not zone then
			return
		end
		while true do
			for _, spot in zone:GetChildren() do
				local art = spot:FindFirstChild("HoleArt")
				-- 맵이 스트리밍되므로 파트가 늦게 올 수 있다. 수가 늘면 다시 준비한다
				if art and (not holes[art] or holes[art].count < #art:GetChildren()) then
					holes[art] = prepare(art)
				end
			end
			task.wait(2)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local now = workspace:GetServerTimeNow()
		for art, hole in holes do
			if not art.Parent then
				holes[art] = nil
			elseif camera and (camera.CFrame.Position - hole.center.Position).Magnitude < MAX_DISTANCE then
				animate(hole, now)
			end
		end
	end)
end

return IceWater
