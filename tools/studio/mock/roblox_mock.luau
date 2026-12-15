--!nocheck
-- Studio 밖에서 Command Bar 스크립트를 돌려 보기 위한 아주 작은 Roblox 흉내 (Vector3·CFrame·Instance 일부만).
-- 실제 Studio와 다르다: 렌더링·물리·Import 3D·메시 업로드는 흉내 내지 않는다. 계산과 폴더 정리만 검사한다.
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	end
	return V[k]
end
local function vnew(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
end
V.__add = function(a, b) return vnew(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vnew(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return vnew(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	if type(b) == "number" then return vnew(a.X * b, a.Y * b, a.Z * b) end
	return vnew(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V.__div = function(a, b)
	if type(b) == "number" then return vnew(a.X / b, a.Y / b, a.Z / b) end
	return vnew(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V.__tostring = function(a) return string.format("%.2f, %.2f, %.2f", a.X, a.Y, a.Z) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Cross(a, b) return vnew(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function V.Lerp(a, b, t) return a + (b - a) * t end
Vector3 = { new = vnew, zero = vnew(0, 0, 0) }

-- CFrame: position p + rotation columns r (right), u (up), b (back = -look)
local C = {}
local function cnew(p, r, u, b)
	return setmetatable({ p = p, r = r, u = u, b = b }, C)
end
C.__index = function(c, k)
	if k == "Position" then return c.p
	elseif k == "LookVector" then return -c.b
	elseif k == "RightVector" then return c.r
	elseif k == "UpVector" then return c.u
	elseif k == "X" then return c.p.X
	elseif k == "Y" then return c.p.Y
	elseif k == "Z" then return c.p.Z end
	return C[k]
end
local function rot(c, v) return c.r * v.X + c.u * v.Y + c.b * v.Z end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.p + rot(a, b) end
	return cnew(a.p + rot(a, b.p), rot(a, b.r), rot(a, b.u), rot(a, b.b))
end
C.__add = function(a, v) return cnew(a.p + v, a.r, a.u, a.b) end
function C.Inverse(c)
	-- transpose rotation
	local r = vnew(c.r.X, c.u.X, c.b.X)
	local u = vnew(c.r.Y, c.u.Y, c.b.Y)
	local b = vnew(c.r.Z, c.u.Z, c.b.Z)
	local inv = cnew(vnew(0, 0, 0), r, u, b)
	return cnew(-rot(inv, c.p), r, u, b)
end
function C.ToObjectSpace(a, b) return a:Inverse() * b end
local I = cnew(vnew(0, 0, 0), vnew(1, 0, 0), vnew(0, 1, 0), vnew(0, 0, 1))
CFrame = {
	new = function(x, y, z)
		if type(x) == "table" then return cnew(x, I.r, I.u, I.b) end
		return cnew(vnew(x or 0, y or 0, z or 0), I.r, I.u, I.b)
	end,
	lookAt = function(pos, target)
		local look = (target - pos).Unit
		local right = look:Cross(vnew(0, 1, 0)).Unit
		local up = right:Cross(look)
		return cnew(pos, right, up, -look)
	end,
	Angles = function(x, y, z)
		local function rx(a) return cnew(vnew(0,0,0), vnew(1,0,0), vnew(0,math.cos(a),math.sin(a)), vnew(0,-math.sin(a),math.cos(a))) end
		local function ry(a) return cnew(vnew(0,0,0), vnew(math.cos(a),0,-math.sin(a)), vnew(0,1,0), vnew(math.sin(a),0,math.cos(a))) end
		local function rz(a) return cnew(vnew(0,0,0), vnew(math.cos(a),math.sin(a),0), vnew(-math.sin(a),math.cos(a),0), vnew(0,0,1)) end
		return rx(x) * ry(y) * rz(z)
	end,
}
Color3 = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255, rgb = { r, g, b } } end }
UDim2 = { fromScale = function(x, y) return { x, y } end }
Enum = setmetatable({}, { __index = function(_, cat)
	return setmetatable({}, { __index = function(_, item) return cat .. "." .. item end })
end })
function typeof(x) return type(x) end

-- Instances
local IS = {
	BasePart = { Part = true, MeshPart = true, SpawnLocation = true },
	LuaSourceContainer = { Script = true, LocalScript = true, ModuleScript = true },
}
local Inst = {}
local function isA(obj, class)
	local cn = rawget(obj, "ClassName")
	return cn == class or (IS[class] and IS[class][cn]) or false
end
local methods = {}
Inst.__index = function(o, k)
	if methods[k] then return methods[k] end
	local props = rawget(o, "_p")
	if k == "Position" and props.CFrame then return props.CFrame.p end
	if props[k] ~= nil then return props[k] end
	for _, c in rawget(o, "_c") do
		if c.Name == k then return c end
	end
	return nil
end
Inst.__newindex = function(o, k, v)
	local props = rawget(o, "_p")
	if k == "Parent" then
		local old = props.Parent
		if old then
			local list = rawget(old, "_c")
			for i, c in list do
				if c == o then table.remove(list, i) break end
			end
		end
		props.Parent = v
		if v then table.insert(rawget(v, "_c"), o) end
		return
	end
	if k == "TextureID" and o.ClassName ~= "MeshPart" then error("no TextureID") end
	props[k] = v
end
Inst.__tostring = function(o) return o.Name end
function Instance_new(class)
	local o = setmetatable({ ClassName = class, _p = { Name = class }, _c = {}, _a = {} }, Inst)
	if IS.BasePart[class] then
		o._p.CFrame = CFrame.new(0, 0, 0)
		o._p.Size = vnew(4, 1, 2)
	end
	return o
end
Instance = { new = Instance_new }
methods.IsA = function(o, class) return isA(o, class) end
methods.GetChildren = function(o) return table.clone(rawget(o, "_c")) end
methods.GetDescendants = function(o)
	local out = {}
	local function walk(x)
		for _, c in rawget(x, "_c") do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(o)
	return out
end
methods.FindFirstChild = function(o, name, rec)
	for _, c in (if rec then o:GetDescendants() else rawget(o, "_c")) do
		if c.Name == name then return c end
	end
	return nil
end
methods.FindFirstChildWhichIsA = function(o, class, rec)
	for _, c in (if rec then o:GetDescendants() else rawget(o, "_c")) do
		if isA(c, class) then return c end
	end
	return nil
end
methods.FindFirstChildOfClass = methods.FindFirstChildWhichIsA
methods.Destroy = function(o) o.Parent = nil end
methods.IsDescendantOf = function(o, anc)
	local p = o.Parent
	while p do
		if p == anc then return true end
		p = p.Parent
	end
	return false
end
methods.GetFullName = function(o)
	local names, p = {}, o
	while p and p ~= game do
		table.insert(names, 1, p.Name)
		p = p.Parent
	end
	return table.concat(names, ".")
end
methods.SetAttribute = function(o, k, v) rawget(o, "_a")[k] = v end
methods.GetAttribute = function(o, k) return rawget(o, "_a")[k] end
methods.Clone = function(o)
	local n = Instance_new(o.ClassName)
	for k, v in rawget(o, "_p") do
		if k ~= "Parent" then n._p[k] = v end
	end
	for k, v in rawget(o, "_a") do n._a[k] = v end
	for _, c in rawget(o, "_c") do
		local cc = c:Clone()
		cc.Parent = n
	end
	return n
end
local function parts(o)
	local list = {}
	for _, d in o:GetDescendants() do
		if isA(d, "BasePart") then table.insert(list, d) end
	end
	return list
end
methods.GetBoundingBox = function(o)
	local lo, hi = vnew(math.huge, math.huge, math.huge), vnew(-math.huge, -math.huge, -math.huge)
	for _, p in parts(o) do
		for _, sx in { -1, 1 } do for _, sy in { -1, 1 } do for _, sz in { -1, 1 } do
			local w = p.CFrame * vnew(sx * p.Size.X / 2, sy * p.Size.Y / 2, sz * p.Size.Z / 2)
			lo = vnew(math.min(lo.X, w.X), math.min(lo.Y, w.Y), math.min(lo.Z, w.Z))
			hi = vnew(math.max(hi.X, w.X), math.max(hi.Y, w.Y), math.max(hi.Z, w.Z))
		end end end
	end
	return CFrame.new((lo + hi) / 2), hi - lo
end
methods.GetPivot = function(o)
	if isA(o, "BasePart") then return o.CFrame end
	return rawget(o, "_p").WorldPivot or (o.PrimaryPart and o.PrimaryPart.CFrame) or (o:GetBoundingBox())
end
methods.PivotTo = function(o, cf)
	local old = o:GetPivot()
	local delta = cf * old:Inverse()
	for _, p in parts(o) do p.CFrame = delta * p.CFrame end
	rawget(o, "_p").WorldPivot = cf
end
methods.GetScale = function(o) return rawget(o, "_p").Scale or 1 end
methods.ScaleTo = function(o, s)
	local f = s / o:GetScale()
	local piv = o:GetPivot()
	for _, p in parts(o) do
		local rel = piv:ToObjectSpace(p.CFrame)
		p.CFrame = piv * CFrame.new(rel.p * f) * cnew(vnew(0,0,0), rel.r, rel.u, rel.b)
		p.Size = p.Size * f
	end
	rawget(o, "_p").Scale = s
end
methods.GetService = function(_, name) return game[name] end

game = Instance_new("DataModel")
workspace = Instance_new("Workspace"); workspace.Name = "Workspace"; workspace.Parent = game
local terrain = Instance_new("Terrain"); terrain.Name = "Terrain"; terrain.Parent = workspace
local ss = Instance_new("ServerStorage"); ss.Name = "ServerStorage"; ss.Parent = game
local lighting = Instance_new("Lighting"); lighting.Name = "Lighting"; lighting.Parent = game
for k, v in { ClockTime = 14, Brightness = 2, Ambient = Color3.fromRGB(70, 70, 70), OutdoorAmbient = Color3.fromRGB(128, 128, 128),
	ColorShift_Top = Color3.fromRGB(0, 0, 0), ColorShift_Bottom = Color3.fromRGB(0, 0, 0), EnvironmentDiffuseScale = 1,
	EnvironmentSpecularScale = 1, ExposureCompensation = 0, GeographicLatitude = 0, FogColor = Color3.fromRGB(192, 192, 192),
	FogStart = 0, FogEnd = 100000, GlobalShadows = true, ShadowSoftness = 0.2, Technology = "Technology.Future" } do
	lighting._p[k] = v
end
workspace.Raycast = function(self, origin, dir, params)
	return { Position = vnew(origin.X, 0, origin.Z), Normal = vnew(0, 1, 0) }
end
workspace.GetPartBoundsInBox = function() return {} end
RaycastParams = { new = function() return {} end }
OverlapParams = { new = function() return {} end }
local printed = {}
local realprint = print
print = function(...)
	local t = table.pack(...)
	for i = 1, t.n do t[i] = tostring(t[i]) end
	local line = table.concat(t, " ")
	table.insert(printed, line)
	realprint(line)
end
warn = function(...) print("WARN", ...) end
