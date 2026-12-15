-- 가짜 맵(docs/MAP.md 기본값)을 만들고 christmas_market_layout.lua를 build → build(재실행) → remove 순서로 돌려 결과를 검사한다
-- fake map (docs/MAP.md defaults) -----------------------------------------
local kitSrc = string.match(SCRIPT, "%-%- KIT_INFO_BEGIN\n(.-)%-%- KIT_INFO_END")
local KIT = loadstring(kitSrc .. "\nreturn KIT")()

local function part(name, parent, cf, size, class)
	local p = Instance.new(class or "Part")
	p.Name = name
	p.CFrame = cf
	p.Size = size
	p.Parent = parent
	return p
end
local COUNT, PAD = 12, 50
local radius = ((COUNT - 1) * 54 + 50 + 50) / (2 * math.pi)
local spots = Instance.new("Folder"); spots.Name = "PlotSpots"; spots.Parent = workspace
local step, first = 54 / radius, (100 / 2) / radius
for i = 1, COUNT do
	local a = first + (i - 1) * step
	local pos = Vector3.new(math.sin(a) * radius, 0.2, -math.cos(a) * radius)
	part(tostring(i), spots, CFrame.lookAt(pos, Vector3.new(0, 0.2, 0)), Vector3.new(PAD, 0.4, PAD))
end
local walls = Instance.new("Folder"); walls.Name = "MapWalls"; walls.Parent = workspace
local WR = radius + 45
for i = 1, 64 do
	local a = (i - 1) / 64 * math.pi * 2
	local r = WR + 2
	local pos = Vector3.new(math.cos(a) * r, 35, math.sin(a) * r)
	part("Wall" .. i, walls, CFrame.lookAt(pos, Vector3.new(0, 35, 0)), Vector3.new(2 * r * math.tan(math.pi / 64) + 0.5, 80, 4))
end
local pole = Instance.new("Model"); pole.Name = "StarPole"; pole.Parent = workspace
part("StarPole_Wood", pole, CFrame.new(0, 13, 0), Vector3.new(2, 26, 2))
local ground = Instance.new("Folder"); ground.Name = "MapGround"; ground.Parent = workspace
part("Grass", ground, CFrame.new(0, -2, 0), Vector3.new(4, 330, 330))
-- old stall (rotated: its front +Z faces outward at angle 180 -> +Z world)
local old = Instance.new("Model"); old.Name = "StallRoulette"; old.Parent = workspace
part("StallRoulette_Red", old, CFrame.new(0, 8, 44), Vector3.new(16, 16, 10))
old.WorldPivot = CFrame.new(0, 0, 44) -- identity rotation: front (+Z) = outward (+Z)
local oldP = Instance.new("Model"); oldP.Name = "StallPotion"; oldP.Parent = workspace
part("StallPotion_Wood", oldP, CFrame.new(30, 8, -20), Vector3.new(16, 16, 10))
local prompt = Instance.new("ProximityPrompt"); prompt.Parent = oldP.StallPotion_Wood -- interactive: must be kept
local arch = Instance.new("Model"); arch.Name = "PhotoArch"; arch.Parent = workspace
part("PhotoArch_GreenDark", arch, CFrame.new(0, 9, -114), Vector3.new(23, 18, 3))
arch.WorldPivot = CFrame.new(0, 0, -114)
local lamps = Instance.new("Folder"); lamps.Name = "MapLamps"; lamps.Parent = workspace
local bulb = part("Bulb", lamps, CFrame.new(0, 10, 60), Vector3.new(1, 1, 1)); bulb.Material = "Material.Neon"; bulb.Color = Color3.fromRGB(233, 63, 57)
local pl = Instance.new("PointLight"); pl.Color = Color3.fromRGB(90, 161, 240); pl.Parent = bulb
local spawnL = part("SpawnLocation", workspace, CFrame.new(10, 0.5, 0), Vector3.new(6, 1, 6), "SpawnLocation")
-- imported kit in workspace (Import 3D: MeshParts sized like the Blender meshes, uniform import scale 1)
for _, group in { "MarketBuildings", "MarketStalls" } do
	local m = Instance.new("Model"); m.Name = group; m.Parent = workspace
end
local stallNames = { Stall_Roulette = 1, RouletteMachine = 1, Stall_Potion = 1, Stall_Upgrade = 1, WreathArch = 1, GiftStack = 1, Snowman_A = 1 }
for name, info in KIT do
	local parent = if stallNames[name] then workspace.MarketStalls else workspace.MarketBuildings
	for _, pn in { "Body", "Glow" } do
		if info[pn] then
			local mp = part(name .. "__" .. pn, parent, CFrame.new(0, 0, 0), info[pn].size, "MeshPart")
			mp.TextureID = "rbxassetid://0"
		end
	end
end

local function run(mode)
	local src = if mode == "remove" then string.gsub(SCRIPT, 'local MODE = "build"', 'local MODE = "remove"') else SCRIPT
	local f, err = loadstring(src)
	assert(f, err)
	f()
end

local function count(inst)
	local n = 0
	for _ in inst:GetDescendants() do n += 1 end
	return n
end
-- dump placed modules (origin angle/radius/scale) for comparison with Python
local function dump(tag)
	local root = workspace.MapDecor.ChristmasMarketRenewal
	for _, folder in root:GetChildren() do
		for _, m in folder:GetChildren() do
			local body = m:FindFirstChild(m.Name .. "__Body")
			local info = KIT[m.Name]
			if body and info then
				local s = body.Size.X / info.Body.size.X
				local origin = body.CFrame * (-(info.Body.center * s))
				local front = body.CFrame.LookVector * -1 -- +Z of the module = front
				realprint(string.format("%s %s %s %.4f %.3f %.3f %.3f %.3f %.3f", tag, folder.Name, m.Name,
					math.atan2(origin.X, -origin.Z), math.sqrt(origin.X ^ 2 + origin.Z ^ 2), s, origin.Y, front.X, front.Z))
			end
		end
	end
end

run("build")
local root = workspace.MapDecor.ChristmasMarketRenewal
realprint("CHECK renewal_desc", count(root))
realprint("CHECK kit_moved", ss.ChristmasMarketKit and #ss.ChristmasMarketKit:GetChildren())
realprint("CHECK backup", ss:FindFirstChild("ChristmasMarketRenewalBackup") and #ss.ChristmasMarketRenewalBackup:GetChildren())
realprint("CHECK potion_kept", oldP.Parent == workspace)
realprint("CHECK lamp_color", bulb.Color.rgb[1], bulb.Color.rgb[2], bulb.Color.rgb[3], pl.Color.rgb[1])
dump("RUN1")
local n1 = count(root)
run("build")
local roots = 0
for _, c in workspace.MapDecor:GetChildren() do if c.Name == "ChristmasMarketRenewal" then roots += 1 end end
realprint("CHECK rerun_roots", roots, "desc", count(workspace.MapDecor.ChristmasMarketRenewal), "same", count(workspace.MapDecor.ChristmasMarketRenewal) == n1)
realprint("CHECK backup_after_rerun", #ss.ChristmasMarketRenewalBackup:GetChildren())
realprint("CHECK lamp_orig_kept", bulb:GetAttribute("CMR_OrigColor").rgb[1])
run("remove")
realprint("CHECK after_remove_renewal", workspace.MapDecor:FindFirstChild("ChristmasMarketRenewal") == nil)
realprint("CHECK stall_back", old.Parent == workspace, arch.Parent == workspace, "backup gone", ss:FindFirstChild("ChristmasMarketRenewalBackup") == nil)
realprint("CHECK lamp_restored", bulb.Color.rgb[1], pl.Color.rgb[1], bulb:GetAttribute("CMR_OrigColor") == nil)
