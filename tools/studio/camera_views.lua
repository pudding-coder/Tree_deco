-- 같은 카메라 시점으로 전후 스크린샷 찍기 (편집 화면, Play를 멈춘 상태). docs/MAP.md "2-1-d" 참고.
-- VIEW를 바꿔 Command Bar에서 실행하면 카메라가 그 시점으로 간다. 바닥을 고치기 전과 후에 같은 VIEW로 찍는다.
--   1 광장: 포토존 길 위에서 별 기둥 쪽, 사람 눈높이
--   2 갈림길: 둘레길과 갈래 길이 만나는 곳, 무릎 높이(낮은 시점)
--   3 트리 자리: 1번 트리 매트 앞 둘레길 가장자리, 낮은 시점
--   4 하늘에서: 광장 전체를 비스듬히 위에서
--   "save" 지금 시점을 저장 / "load" 저장한 시점으로 (아무 시점이나 전후 비교할 때)
local VIEW = 1

local cam = workspace.CurrentCamera
if VIEW == "save" then
	workspace:SetAttribute("SavedCameraView", cam.CFrame)
	print("지금 카메라 시점을 저장했습니다")
	return
elseif VIEW == "load" then
	local cf = workspace:GetAttribute("SavedCameraView")
	assert(cf, "저장한 시점이 없습니다. 먼저 VIEW = \"save\"로 실행해 주세요")
	cam.CFrame = cf
	print("저장한 시점으로 옮겼습니다")
	return
end

-- 기준: 별 기둥과 트리 자리 (길 스크립트와 같은 계산)
local pole = workspace:FindFirstChild("StarPole", true)
local spots = workspace:FindFirstChild("PlotSpots")
assert(pole and spots, "StarPole·PlotSpots가 없습니다")
local box = if pole:IsA("Model") then pole:GetBoundingBox() else pole.CFrame
local center = Vector3.new(box.Position.X, 0, box.Position.Z)
local list, angles, total, pad = {}, {}, 0, 0
for _, p in spots:GetChildren() do
	if p:IsA("BasePart") then
		table.insert(list, p)
		local d = Vector3.new(p.Position.X, 0, p.Position.Z) - center
		total += d.Magnitude
		pad = math.max(pad, math.min(p.Size.X, p.Size.Z))
		table.insert(angles, math.atan2(d.X, -d.Z))
	end
end
local treeRadius = total / #list
table.sort(angles)
local photo, widest = 0, -1
for i, a in angles do
	local nextA = angles[i % #angles + 1] + (if i == #angles then math.pi * 2 else 0)
	if nextA - a > widest then
		widest = nextA - a
		photo = (a + nextA) / 2
	end
end
local ringRadius = treeRadius - pad / 2 - 8 - 7
local function dirOf(a)
	return Vector3.new(math.sin(a), 0, -math.cos(a))
end
-- 높이는 옛 바닥(약 3)과 새 바닥(0) 어느 쪽이어도 같은 자리에서 보이게 고정값으로 둔다
local views = {
	[1] = { center + dirOf(photo) * 52 + Vector3.new(0, 6, 0), center + Vector3.new(0, 4, 0) },
	[2] = {
		center + dirOf(photo + math.pi * 2 / 3) * (ringRadius - 22) + dirOf(photo + math.pi * 2 / 3 + math.pi / 2) * 9 + Vector3.new(0, 2.2, 0),
		center + dirOf(photo + math.pi * 2 / 3) * ringRadius + Vector3.new(0, 0.5, 0),
	},
	[3] = (function()
		local s = spots:FindFirstChild("1") or list[1]
		local sp = Vector3.new(s.Position.X, 0, s.Position.Z)
		local toward = (center - sp).Unit
		local side = Vector3.new(-toward.Z, 0, toward.X)
		return { sp + toward * (pad / 2 + 12) + side * 10 + Vector3.new(0, 2.5, 0), sp + Vector3.new(0, 1, 0) }
	end)(),
	[4] = { center + dirOf(photo) * 150 + Vector3.new(0, 90, 0), center },
}
local v = views[VIEW]
assert(v, "VIEW는 1~4, \"save\", \"load\" 중 하나입니다")
cam.CFrame = CFrame.lookAt(v[1], v[2])
print(string.format("카메라를 시점 %d로 옮겼습니다", VIEW))
