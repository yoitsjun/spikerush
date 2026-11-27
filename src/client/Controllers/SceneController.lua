-- The menu scenes: two small sets built on this client only, far from the court.
--   * Home: the Rush Arena, a pro hall in daylight (a maple court, the net behind you, stands
--     with a crowd, banners, the big screen and the scoreboard, rows of lights on the roof) with
--     your own avatar posed in front of the camera. Its room (Config.Rooms, Home's Decorate) can
--     swap it: the Neon Court (the same court at night under stage beams) or the Haunted Forest
--     (a moonlit clearing) is built in its place (setRoom).
--   * Gym: a school gym (vaulted ceiling with timber arches, tall windows throwing light shafts,
--     a stage with a red curtain, a ball cart) where recruiting happens: three silhouettes of
--     your avatar stand in for the players you can recruit, and the recruit sequence plays
--     (volleyballs falling out of the sky into the ball cart, then rising to line up over the
--     stage).
-- The Locker previews unlockables in the gym: your avatar spikes on a loop with the spike style,
-- colour, trail and score effect you're looking at.
-- The bench, the ball carts and every ball are Toolbox models when their slots in
-- ReplicatedStorage.ToolboxAssets.Models are filled (Bench, BallCart, Volleyball), and
-- simple built stand-ins when they aren't. A cart's own balls are swapped for the volleyball.
-- While a scene is shown this controller owns the camera (CameraController stands down) and a
-- local colour grade and depth of field are switched on.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local Spins = require(Shared.Spins)
local Fx = require(script.Parent.Fx)
local BallSkins = require(script.Parent.BallSkins)

local SceneController = {}
local mods

local player = Players.LocalPlayer
local HOME = Vector3.new(1600, 0, -400)
local GYM = Vector3.new(1600, 0, 400)
-- the recruit's ball cart (the owner, 2026-10-30: "maybe we can do a ball cart and the balls fall
-- from the sky inside of it"): a wire basket on casters on the court, the pulls dropping into it
local CART = GYM + Vector3.new(0, 0, 38)
local CART_FLOOR, CART_RIM = 2.4, 6.4 -- the basket's floor and top rim above the boards
local CART_HX, CART_HZ = 4.4, 2.9 -- half the basket, across and deep

local folder
local homeBuilt, gymBuilt = false, false
local homeProps, gymProps -- the furniture, rebuilt when a Toolbox model lands
local rng = Random.new()
local current = nil
local camCF, camFov = nil, 40
local shotFrom, shotTo, shotT0, shotDur = nil, nil, 0, 0
local grade, dof
local homeRig, showcase = nil, {}
local homeBits = {} -- the arena (a room in its place hides it)
local roomState = { key = nil, decor = nil, flicker = {} } -- the room shown (setRoom) and its decor
local practice = nil -- the Locker's practice spike (see below)
local balls = {}
local dropping = {} -- the pulls falling into the cart (SceneController.dropBalls)
local rising = {} -- and rising out of it to the line-up (SceneController.lineUp)
local cartBeam, cartHalo -- the shaft of light they fall down, and its soft edge (buildCart)
local beamFx = nil -- { t0, t1, color }: the shaft shows over that time
local shake = { t0 = 0, t1 = 0, amp = 0 } -- the camera's jolt as a rare pull lands

------------------------------------------------------------------------------------------
-- building blocks
------------------------------------------------------------------------------------------

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent or folder
	return p
end

local function box(parent, size, cf, color, material, extra)
	local p = part({ Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic }, parent)
	for k, v in pairs(extra or {}) do
		p[k] = v
	end
	return p
end

local function light(parent, class, props)
	local l = Instance.new(class)
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- A copy of the Toolbox model in ReplicatedStorage.ToolboxAssets.Models.<slot> as a Model with
-- its scripts stripped, or nil. Unlike on the court, props cast shadows in the menu sets.
local function toolboxModel(slot)
	local template = Assets.toolbox("Models." .. slot)
	if not template then
		return nil
	end
	local clone = Assets.sanitize(template:Clone())
	local m = clone
	if not clone:IsA("Model") then
		m = Instance.new("Model")
		if clone:IsA("BasePart") then
			clone.Parent = m
		else
			-- a Tool, Accessory or Folder: keep its parts
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") and not d.Parent:IsA("BasePart") then
					d.Parent = m
				end
			end
			clone:Destroy()
		end
	end
	if not m:FindFirstChildWhichIsA("BasePart", true) then
		m:Destroy()
		return nil
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CastShadow = d.Transparency < 1
		end
	end
	m.Name = slot
	return m
end

-- A volleyball: the Toolbox ball when there is one, else white with a yellow and a blue band.
-- Its PrimaryPart is a core at the centre (invisible under a Toolbox ball) that carries lights and
-- trails, so the whole ball moves with PivotTo. `tumble` turns it at random (balls at rest).
local function makeBall(parent, radius, pos, tumble)
	local m = Instance.new("Model")
	m.Name = "Ball"
	local core = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * radius * 2, CFrame = CFrame.new(pos), Color = Color3.fromRGB(250, 250, 244) }, m)
	m.PrimaryPart = core
	local look = toolboxModel("Volleyball")
	if look then
		look:SetAttribute("BallLook", true)
		core.Transparency = 1
		core.CastShadow = false
		local _, size = look:GetBoundingBox()
		look:ScaleTo(look:GetScale() * radius * 2 / math.max(size.X, size.Y, size.Z, 0.01))
		local box = look:GetBoundingBox()
		local turn = tumble and CFrame.Angles(rng:NextNumber() * math.pi * 2, rng:NextNumber() * math.pi * 2, rng:NextNumber() * math.pi * 2) or CFrame.identity
		look:PivotTo(CFrame.new(pos) * turn * box:ToObjectSpace(look:GetPivot()))
		look.Parent = m
	else
		-- two bands through the centre, crossed, so the ball stays round from every side
		local tilt = CFrame.new(pos) * CFrame.Angles(math.rad(20), math.rad(30), math.rad(90))
		local a = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(radius * 0.62, radius * 2.04, radius * 2.04), CFrame = tilt, Color = Color3.fromRGB(255, 205, 40) }, m)
		local b = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(radius * 0.62, radius * 2.04, radius * 2.04), CFrame = tilt * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(34, 86, 196) }, m)
		a:SetAttribute("BallLook", true)
		b:SetAttribute("BallLook", true)
	end
	m.Parent = parent
	return m
end

-- Scale a prop to fit `fit` (studs along each axis, 0 for any) keeping its proportions, then
-- stand it on `base`: the bottom of its box on base's position and its front (the box's -Z face)
-- along base's LookVector, or its back on base's position with `back` (against a wall). A Toolbox
-- model that faces another way can carry a number attribute "Yaw" (degrees) that turns it.
-- Returns the size it stands at.
local function standProp(m, base, fit, back)
	local yaw = math.rad(m:GetAttribute("Yaw") or 0)
	local _, size = m:GetBoundingBox()
	if math.abs(math.cos(yaw)) < 0.5 then
		size = Vector3.new(size.Z, size.Y, size.X) -- a quarter turn swaps width and depth
	end
	local s = math.huge
	if fit.X > 0 then
		s = math.min(s, fit.X / size.X)
	end
	if fit.Y > 0 then
		s = math.min(s, fit.Y / size.Y)
	end
	if fit.Z > 0 then
		s = math.min(s, fit.Z / size.Z)
	end
	if s < math.huge then
		m:ScaleTo(m:GetScale() * s)
		size = size * s
	end
	local box = m:GetBoundingBox()
	local centre = base * CFrame.new(0, size.Y / 2, back and -size.Z / 2 or 0)
	m:PivotTo(centre * CFrame.Angles(0, yaw, 0) * box:ToObjectSpace(m:GetPivot()))
	return size
end

-- Swap every ball in a prop (a part about as deep and tall as it is wide, and at least `minSize`
-- across) for a volleyball: a Toolbox ball cart may come stocked with basketballs.
local function stockWithBalls(m, minSize)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Parent then
			local s = d.Size
			local lo, hi = math.min(s.X, s.Y, s.Z), math.max(s.X, s.Y, s.Z)
			if lo >= minSize and hi <= lo * 1.1 then
				local pos = d.Position
				d:Destroy()
				makeBall(m, lo / 2, pos, true)
			end
		end
	end
end

local function surfaceText(p, face, text, color, font, bg)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.LightInfluence = 0.4
	sg.PixelsPerStud = 40
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = bg and 0 or 1
	l.BackgroundColor3 = bg or Color3.new(0, 0, 0)
	l.Text = text
	l.TextScaled = true
	l.Font = font or Enum.Font.FredokaOne
	l.TextColor3 = color
	l.Parent = sg
	return l
end

------------------------------------------------------------------------------------------
-- home: the Rush Arena (the default room, still keyed "Clubhouse" in Config.Rooms for saves), and
-- the Neon Court (Config.Rooms' Neon) built in its place like the Haunted Forest
------------------------------------------------------------------------------------------

local CYAN = Color3.fromRGB(0, 229, 255)
local MAGENTA = Color3.fromRGB(255, 46, 170)
local ORANGE = Color3.fromRGB(255, 124, 28)
local NIGHT = Color3.fromRGB(12, 14, 32)
-- a room's moving parts (updateArena): LED tickers scrolling, stage beams sweeping, rig lights
-- pulsing; a build adds to `arena`, the set of the room being built
local anims = { pro = { tickers = {}, beams = {}, pulses = {} }, neon = { tickers = {}, beams = {}, pulses = {} } }
local arena = anims.pro

-- Courtside furniture into `props`: the Toolbox bench and ball cart (else built stand-ins) where
-- the room has them (`at`: bench and cart CFrames, the towel's colour, loose balls).
local function furnish(props, at)
	props:ClearAllChildren()
	local benchTop = 2.45
	local bench = toolboxModel("Bench")
	if bench then
		bench.Parent = props
		benchTop = standProp(bench, at.bench, Vector3.new(11, 0, 0)).Y
	else
		local seat = box(props, Vector3.new(11, 0.5, 2.2), at.bench * CFrame.new(0, 2.2, 0), Color3.fromRGB(34, 38, 70), Enum.Material.SmoothPlastic)
		for _, dx in ipairs({ -4.8, 4.8 }) do
			box(props, Vector3.new(0.4, 2, 1.8), seat.CFrame * CFrame.new(dx, -1.2, 0), Color3.fromRGB(60, 62, 70), Enum.Material.Metal)
		end
	end
	box(props, Vector3.new(3, 0.16, 1.3), at.bench * CFrame.new(2.5, benchTop + 0.08, 0.2) * CFrame.Angles(0, math.rad(16), 0), at.towel, Enum.Material.Fabric)
	local cart = toolboxModel("BallCart")
	if cart then
		cart.Parent = props
		local size = standProp(cart, at.cart, Vector3.new(8, 0, 0))
		stockWithBalls(cart, size.Y * 0.15)
	else
		local base = at.cart.Position
		local basket = box(props, Vector3.new(5, 3.4, 4), at.cart * CFrame.new(0, 1.7, 0), Color3.fromRGB(30, 34, 70), Enum.Material.Fabric)
		basket.Reflectance = 0
		for i = 0, 4 do
			makeBall(props, 0.9, base + Vector3.new(-1.6 + i * 0.85, 3.9 + (i % 2) * 0.5, -0.8 + (i % 3) * 0.7), true)
		end
	end
	for _, p in ipairs(at.balls) do
		makeBall(props, 0.9, p, true)
	end
end

-- (the camera looks down +Z, so the screen's right is -X: the cart on the right, as in the owner's
-- picture, the bench on the left)
local PRO_AT = {
	bench = CFrame.new(HOME + Vector3.new(13, 0, 6)) * CFrame.Angles(0, math.rad(6), 0),
	cart = CFrame.new(HOME + Vector3.new(-13.5, 0, 13)) * CFrame.Angles(0, math.rad(24), 0),
	towel = ORANGE,
	balls = { HOME + Vector3.new(8, 0.9, 9.5), HOME + Vector3.new(-6, 0.9, 14) },
}
local NEON_AT = {
	bench = CFrame.new(HOME + Vector3.new(-12, 0, 9)) * CFrame.Angles(0, math.rad(-8), 0),
	cart = CFrame.new(HOME + Vector3.new(12, 0, 14)) * CFrame.Angles(0, math.rad(-20), 0),
	towel = CYAN,
	balls = { HOME + Vector3.new(8.5, 0.9, 9.5), HOME + Vector3.new(-5.5, 0.9, 13) },
}

-- The Rush Arena's furniture (homeProps). Runs again whenever a Toolbox model lands.
local function furnishHome()
	if homeProps then
		furnish(homeProps, PRO_AT)
	end
end

-- A neon strip: a thin glowing bar.
local function strip(parent, size, cf, color, alpha)
	local p = box(parent, size, cf, color, Enum.Material.Neon)
	p.Transparency = alpha or 0
	p.CastShadow = false
	return p
end

-- An LED board: a dark panel whose face scrolls `text` (updateArena moves it).
local function ticker(parent, size, cf, text, color, speed, bgColor)
	local p = box(parent, size, cf, Color3.fromRGB(6, 8, 18), Enum.Material.SmoothPlastic)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Brightness = 2.2
	sg.PixelsPerStud = 24
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.ClipsDescendants = true
	sg.Parent = p
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = bgColor or Color3.fromRGB(8, 10, 26)
	bg.BorderSizePixel = 0
	bg.Parent = sg
	local row = Instance.new("TextLabel")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(3, 0, 0.8, 0)
	row.Position = UDim2.fromScale(0, 0.1)
	row.TextScaled = true
	row.Font = Enum.Font.GothamBlack
	row.TextColor3 = color
	row.Text = string.rep(text, 6)
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.Parent = bg
	table.insert(arena.tickers, { label = row, speed = speed or 0.04 })
	return p
end

-- A stage beam: two crossed glowing planes from `from` toward `to`, swept a little by
-- updateArena.
local function beam(parent, from, to, color, width, seed)
	local len = (to - from).Magnitude
	local pivot = Instance.new("Part")
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.Transparency = 1
	pivot.Size = Vector3.one * 0.2
	pivot.CFrame = CFrame.lookAt(from, to)
	pivot.Parent = parent
	local planes = {}
	for i = 0, 1 do
		local p = box(parent, Vector3.new(width, 0.05, len), CFrame.identity, color, Enum.Material.Neon)
		p.Transparency = 0.93
		p.CastShadow = false
		table.insert(planes, { part = p, roll = i * math.pi / 2 })
	end
	local b = { base = pivot.CFrame, planes = planes, len = len, seed = seed }
	table.insert(arena.beams, b)
	return b
end

local function placeBeam(b, now)
	local sway = CFrame.Angles(math.sin(now * 0.45 + b.seed) * 0.16, math.sin(now * 0.33 + b.seed * 2) * 0.22, 0)
	for _, pl in ipairs(b.planes) do
		pl.part.CFrame = b.base * sway * CFrame.Angles(0, 0, pl.roll) * CFrame.new(0, 0, -b.len / 2)
	end
end

local function updateArena(set, now)
	for _, t in ipairs(set.tickers) do
		t.label.Position = UDim2.new(-((now * t.speed) % (1 / 3)) * 3, 0, 0.1, 0)
	end
	for _, b in ipairs(set.beams) do
		placeBeam(b, now)
	end
	for _, p in ipairs(set.pulses) do
		p.light.Brightness = p.base * (0.75 + 0.25 * math.sin(now * p.rate + p.seed))
	end
end

-- A screen face: a SurfaceGui on the part's front with a gradient background; returns its frame.
local function screenFace(p, c0, c1, ppu)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Brightness = 1.6
	sg.PixelsPerStud = ppu or 14
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = p
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.Parent = sg
	local g = Instance.new("UIGradient")
	g.Rotation = 20
	g.Color = ColorSequence.new(c0, c1)
	g.Parent = bg
	return bg
end

-- A word on a screen face: heavy, a vertical gradient, an ink outline, tilted a touch.
local function screenWord(bg, text, pos, size, c0, c1, tilt, stroke)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Text = text
	l.TextScaled = true
	l.Font = Enum.Font.GothamBlack
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Rotation = tilt or -3
	l.Parent = bg
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(c0, c1)
	g.Parent = l
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(6, 8, 20)
	st.Thickness = stroke or 6
	st.Parent = l
	return l
end

-- Tiered stands with a crowd: `rows` steps rising away from the court along `dir` (a unit
-- Vector3 across the floor) from `front` (the front step's centre), each `len` studs long,
-- seats in `seat`, about `fill` of them taken; phones lit with `phones` (0..1).
local function stands(parent, front, dir, len, rows, seat, fill, phones, seed, edge)
	local crowd = Instance.new("Model")
	crowd.Name = "Crowd"
	crowd.Parent = parent
	local rng2 = Random.new(seed)
	local along = Vector3.yAxis:Cross(dir).Unit
	local look = CFrame.lookAt(Vector3.zero, -dir)
	local shirts = { Color3.fromRGB(236, 118, 40), Color3.fromRGB(40, 92, 200), Color3.fromRGB(230, 230, 236), Color3.fromRGB(40, 44, 60), Color3.fromRGB(200, 50, 70), Color3.fromRGB(70, 170, 120) }
	for i = 0, rows - 1 do
		local c = front + dir * (i * 3.4) + Vector3.new(0, i * 1.9, 0)
		box(parent, Vector3.new(len, 1.9, 3.4), CFrame.new(c + Vector3.new(0, 0.95, 0)) * look, Color3.fromRGB(26, 30, 52))
		box(parent, Vector3.new(len, 0.5, 1.1), CFrame.new(c + Vector3.new(0, 2.15, 0) + dir * 0.6) * look, seat)
		if edge then
			strip(parent, Vector3.new(len, 0.12, 0.12), CFrame.new(c + Vector3.new(0, 1.95, 0) - dir * 1.66) * look, i % 2 == 0 and edge[1] or edge[2], 0.55)
		end
		local n = math.floor(len / 2.3)
		for k = 0, n do
			if rng2:NextNumber() < fill then
				local off = -len / 2 + k * 2.3 + rng2:NextNumber() * 0.8
				local h = 2 + rng2:NextNumber() * 0.5
				local spot = c + along * off + dir * 0.4
				local body = box(crowd, Vector3.new(1.3, h, 0.9), CFrame.new(spot + Vector3.new(0, 1.9 + h / 2, 0)) * look, shirts[rng2:NextInteger(1, #shirts)])
				body.CastShadow = false
				local head = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.95, CFrame = CFrame.new(spot + Vector3.new(0, 2.4 + h, 0)), Color = Color3.fromRGB(rng2:NextInteger(150, 230), rng2:NextInteger(110, 180), rng2:NextInteger(80, 140)), CastShadow = false }, crowd)
				head.Material = Enum.Material.SmoothPlastic
				if rng2:NextNumber() < phones then
					strip(crowd, Vector3.new(0.3, 0.45, 0.08), CFrame.new(spot + Vector3.new(0, 2.9 + h, 0) - dir * 0.5) * look, Color3.fromRGB(230, 240, 255))
				end
			end
		end
	end
end

-- The net across the court at `z`: posts padded in `pad` with `stripe` bands, the white top
-- band, the mesh, red and white antennas.
local function courtNet(parent, z, pad, stripe, stripe2)
	local H = HOME
	for _, x in ipairs({ -19.5, 19.5 }) do
		part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(9.4, 0.7, 0.7), CFrame = CFrame.new(H + Vector3.new(x, 4.7, z)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(200, 206, 220), Material = Enum.Material.Metal }, parent)
		box(parent, Vector3.new(1.3, 6, 1.3), CFrame.new(H + Vector3.new(x, 3, z)), pad, Enum.Material.Fabric)
		strip(parent, Vector3.new(1.34, 0.35, 1.34), CFrame.new(H + Vector3.new(x, 5.4, z)), stripe)
		strip(parent, Vector3.new(1.34, 0.35, 1.34), CFrame.new(H + Vector3.new(x, 1.2, z)), stripe2)
	end
	local cord = Color3.fromRGB(225, 230, 245)
	box(parent, Vector3.new(39, 0.36, 0.1), CFrame.new(H + Vector3.new(0, 7.9, z)), Color3.fromRGB(250, 250, 255), Enum.Material.Fabric)
	box(parent, Vector3.new(39, 0.14, 0.08), CFrame.new(H + Vector3.new(0, 5.05, z)), Color3.fromRGB(30, 32, 50), Enum.Material.Fabric)
	for x = -19, 19, 0.75 do
		local c = box(parent, Vector3.new(0.05, 2.75, 0.05), CFrame.new(H + Vector3.new(x, 6.45, z)), cord)
		c.Transparency = 0.35
		c.CastShadow = false
	end
	for y = 5.4, 7.6, 0.75 do
		local c = box(parent, Vector3.new(39, 0.05, 0.05), CFrame.new(H + Vector3.new(0, y, z)), cord)
		c.Transparency = 0.35
		c.CastShadow = false
	end
	for _, x in ipairs({ -17, 17 }) do
		for s = 0, 4 do
			box(parent, Vector3.new(0.14, 0.62, 0.14), CFrame.new(H + Vector3.new(x, 8.4 + s * 0.62, z)), s % 2 == 0 and Color3.fromRGB(230, 40, 60) or Color3.new(1, 1, 1))
		end
	end
end

-- The court's lines at the net `z`: the side lines, the end and centre lines, the attack lines
-- (in `attack`).
local function courtLines(parent, z, attack, attackNeon)
	local H = HOME
	local lineY, lw, white = 0.08, 0.28, Color3.fromRGB(240, 244, 255)
	for _, x in ipairs({ -17, 17 }) do
		box(parent, Vector3.new(lw, 0.02, 68), CFrame.new(H + Vector3.new(x, lineY, z)), white)
	end
	for _, lz in ipairs({ z - 34, z, z + 34 }) do
		box(parent, Vector3.new(34, 0.02, lw), CFrame.new(H + Vector3.new(0, lineY, lz)), white)
	end
	for _, lz in ipairs({ z - 9.8, z + 9.8 }) do
		if attackNeon then
			strip(parent, Vector3.new(34, 0.02, lw), CFrame.new(H + Vector3.new(0, lineY, lz)), attack, 0.15)
		else
			box(parent, Vector3.new(34, 0.02, lw), CFrame.new(H + Vector3.new(0, lineY, lz)), attack)
		end
	end
end

-- The name painted on the floor between you and the net.
local function floorName(parent, color, alpha)
	local paint = box(parent, Vector3.new(4.4, 0.02, 22), CFrame.new(HOME + Vector3.new(1, 0.07, 13)) * CFrame.Angles(0, math.rad(90), 0), Color3.new(1, 1, 1))
	paint.Transparency = 1
	local word = surfaceText(paint, Enum.NormalId.Top, "VOLLEYBALL RUSH", color, Enum.Font.GothamBlack)
	word.TextTransparency = alpha
end

-- Dust drifting through the light.
local function dustIn(parent, cf, size, rate, color)
	local haze = box(parent, size, cf, Color3.new(1, 1, 1))
	haze.Transparency = 1
	haze.CastShadow = false
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = Assets.id(Assets.Fx.Dot) or ""
	dust.Shape = Enum.ParticleEmitterShape.Box
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	dust.Rate = rate
	dust.Lifetime = NumberRange.new(8, 12)
	dust.Speed = NumberRange.new(0.2, 0.6)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Size = NumberSequence.new(0.14)
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.6), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 1) })
	dust.LightEmission = 1
	dust.Color = ColorSequence.new(color)
	dust.Parent = haze
end

-- The Neon Court (Config.Rooms' Neon): center court at night, built in the arena's place like
-- the Haunted Forest: the net behind you, a crowd in the dark with phones lit, scrolling LED
-- boards, the big screen with the logo, cyan and magenta stage beams sweeping from the rig, rim
-- lights on you, dust in the light.
local function buildNeon()
	local d = Instance.new("Model")
	d.Name = "NeonCourt"
	d.Parent = folder
	local H = HOME
	local NET_Z = 16
	anims.neon = { tickers = {}, beams = {}, pulses = {} }
	arena = anims.neon

	-- the hall: a glossy dark floor, a roof that keeps the sky out, dark walls
	box(d, Vector3.new(170, 1, 190), CFrame.new(H + Vector3.new(0, -0.5, 50)), Color3.fromRGB(14, 16, 34), Enum.Material.SmoothPlastic, { Reflectance = 0.16 })
	box(d, Vector3.new(170, 2, 190), CFrame.new(H + Vector3.new(0, 64, 50)), Color3.fromRGB(6, 7, 16))
	box(d, Vector3.new(1, 66, 190), CFrame.new(H + Vector3.new(-85, 32, 50)), NIGHT)
	box(d, Vector3.new(1, 66, 190), CFrame.new(H + Vector3.new(85, 32, 50)), NIGHT)
	box(d, Vector3.new(170, 66, 1), CFrame.new(H + Vector3.new(0, 32, 140)), NIGHT)
	box(d, Vector3.new(170, 66, 1), CFrame.new(H + Vector3.new(0, 32, -40)), NIGHT)

	-- the court: navy free zone, a blue playing area, white lines, cyan attack lines
	box(d, Vector3.new(56, 0.04, 92), CFrame.new(H + Vector3.new(0, 0.02, NET_Z)), Color3.fromRGB(18, 26, 68), Enum.Material.SmoothPlastic, { Reflectance = 0.12 })
	box(d, Vector3.new(34, 0.05, 68), CFrame.new(H + Vector3.new(0, 0.04, NET_Z)), Color3.fromRGB(28, 52, 132), Enum.Material.SmoothPlastic, { Reflectance = 0.1 })
	courtLines(d, NET_Z, CYAN, true)
	floorName(d, CYAN, 0.55)
	courtNet(d, NET_Z, Color3.fromRGB(26, 28, 52), MAGENTA, CYAN)

	-- the far stands: tiers rising behind the end line, a crowd in the dark with phones lit
	stands(d, H + Vector3.new(0, 0, 64), Vector3.zAxis, 130, 10, Color3.fromRGB(16, 18, 36), 0.82, 0.12, 11, { CYAN, MAGENTA })
	-- an LED ribbon along the front of the stands, and the sideline boards
	ticker(d, Vector3.new(96, 2.6, 0.4), CFrame.new(H + Vector3.new(0, 1.5, 58)), "VOLLEYBALL RUSH  //  RANKED  //  CLANS  //  ", CYAN, 0.035)
	ticker(d, Vector3.new(40, 2.2, 0.4), CFrame.new(H + Vector3.new(-26, 1.3, NET_Z + 20)) * CFrame.Angles(0, math.rad(-90), 0), "SPIKE IT  //  ", MAGENTA, 0.05)
	ticker(d, Vector3.new(40, 2.2, 0.4), CFrame.new(H + Vector3.new(26, 1.3, NET_Z + 20)) * CFrame.Angles(0, math.rad(90), 0), "SPIKE IT  //  ", MAGENTA, 0.05)

	-- the big screen over the stands: the logo in neon colours
	local screen = box(d, Vector3.new(66, 20, 0.6), CFrame.new(H + Vector3.new(0, 36, 104)), Color3.fromRGB(6, 8, 18))
	local bg = screenFace(screen, Color3.fromRGB(10, 18, 54), Color3.fromRGB(48, 10, 52))
	screenWord(bg, "VOLLEYBALL", UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.84, 0.46), Color3.fromRGB(236, 255, 255), CYAN)
	screenWord(bg, "RUSH", UDim2.fromScale(0.3, 0.52), UDim2.fromScale(0.4, 0.4), Color3.fromRGB(255, 170, 225), MAGENTA)
	strip(d, Vector3.new(67, 0.4, 0.4), CFrame.new(H + Vector3.new(0, 46.2, 103.6)), CYAN)
	strip(d, Vector3.new(67, 0.4, 0.4), CFrame.new(H + Vector3.new(0, 25.8, 103.6)), MAGENTA)

	-- the lighting rig: trusses across the roof, lamps on them, beams sweeping down
	for _, z in ipairs({ 6, 30, 54 }) do
		box(d, Vector3.new(120, 1.2, 1.2), CFrame.new(H + Vector3.new(0, 48, z)), Color3.fromRGB(34, 36, 48), Enum.Material.Metal)
		box(d, Vector3.new(120, 0.5, 0.5), CFrame.new(H + Vector3.new(0, 46.4, z)), Color3.fromRGB(34, 36, 48), Enum.Material.Metal)
	end
	local bseed = 0
	for _, rig in ipairs({
		{ -36, 54, -14, 30, CYAN }, { -16, 54, -6, 40, MAGENTA }, { 2, 54, 4, 44, CYAN }, { 20, 54, 10, 36, MAGENTA }, { 38, 54, 16, 28, CYAN },
	}) do
		local from = H + Vector3.new(rig[1], 46, rig[2])
		local lamp = strip(d, Vector3.new(1.4, 1, 1.4), CFrame.new(from), rig[5])
		bseed = bseed + 1.7
		beam(d, from + Vector3.new(0, -0.6, 0), H + Vector3.new(rig[3], 0, rig[4]), rig[5], 1.8, bseed)
		local spot = light(lamp, "SpotLight", { Face = Enum.NormalId.Bottom, Range = 60, Angle = 28, Brightness = 2.4, Color = rig[5], Shadows = false })
		table.insert(arena.pulses, { light = spot, base = 2.4, rate = 0.7 + (bseed % 1), seed = bseed })
	end
	for _, b in ipairs(arena.beams) do
		placeBeam(b, 0)
	end

	-- you: a cool key light in front, a cyan rim from the left and a magenta one from the right
	local key = box(d, Vector3.one * 0.2, CFrame.new(H + Vector3.new(1, 9, -2)), Color3.new(1, 1, 1))
	key.Transparency = 1
	light(key, "PointLight", { Range = 22, Brightness = 1.1, Color = Color3.fromRGB(226, 236, 255), Shadows = false })
	for _, r in ipairs({ { Vector3.new(-7, 11, 14), CYAN }, { Vector3.new(11, 11, 13), MAGENTA } }) do
		local rim = box(d, Vector3.one * 0.2, CFrame.lookAt(H + r[1], H + Vector3.new(2.6, 3, 7)), Color3.new(1, 1, 1))
		rim.Transparency = 1
		light(rim, "SpotLight", { Face = Enum.NormalId.Front, Range = 22, Angle = 40, Brightness = 5, Color = r[2], Shadows = false })
	end
	-- cool floodlight over the whole court
	local flood = box(d, Vector3.new(30, 0.2, 40), CFrame.new(H + Vector3.new(0, 45, 26)), Color3.new(1, 1, 1))
	flood.Transparency = 1
	light(flood, "SurfaceLight", { Face = Enum.NormalId.Bottom, Range = 60, Angle = 80, Brightness = 0.9, Color = Color3.fromRGB(200, 214, 255), Shadows = true })

	-- glowing edges where the floor meets the dark
	strip(d, Vector3.new(0.3, 0.1, 92), CFrame.new(H + Vector3.new(-28, 0.05, NET_Z)), CYAN, 0.2)
	strip(d, Vector3.new(0.3, 0.1, 92), CFrame.new(H + Vector3.new(28, 0.05, NET_Z)), MAGENTA, 0.2)
	dustIn(d, CFrame.new(H + Vector3.new(0, 18, 30)), Vector3.new(60, 30, 50), 14, Color3.fromRGB(200, 236, 255))

	-- its own bench and ball cart
	local props = Instance.new("Model")
	props.Name = "Props"
	props.Parent = d
	furnish(props, NEON_AT)
	arena = anims.pro
	return d
end

-- A hanging banner: a long cloth with a stripe, the ball mark and three words, turned `yaw`
-- degrees toward the court.
local function banner(parent, at, yaw, words)
	local cloth = box(parent, Vector3.new(7, 16, 0.2), CFrame.new(at) * CFrame.Angles(0, math.rad(yaw), 0), Color3.fromRGB(18, 26, 56), Enum.Material.Fabric)
	box(parent, Vector3.new(7.6, 0.4, 0.4), cloth.CFrame * CFrame.new(0, 8.2, 0), Color3.fromRGB(60, 64, 76), Enum.Material.Metal)
	for _, dx in ipairs({ -3, 3 }) do
		box(parent, Vector3.new(0.08, 12, 0.08), cloth.CFrame * CFrame.new(dx, 14.2, 0), Color3.fromRGB(60, 64, 76), Enum.Material.Metal)
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0.6
	sg.PixelsPerStud = 24
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = cloth
	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0.14, 0, 1, 0)
	stripe.Position = UDim2.fromScale(0.08, 0)
	stripe.BackgroundColor3 = ORANGE
	stripe.BorderSizePixel = 0
	stripe.Parent = sg
	-- the ball mark: a ring with a seam through it
	local mark = Instance.new("Frame")
	mark.AnchorPoint = Vector2.new(0.5, 0)
	mark.Position = UDim2.fromScale(0.58, 0.08)
	mark.Size = UDim2.fromOffset(90, 90)
	mark.BackgroundTransparency = 1
	mark.Parent = sg
	local ring = Instance.new("UIStroke")
	ring.Color = Color3.new(1, 1, 1)
	ring.Thickness = 7
	ring.Parent = mark
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0.5, 0)
	rc.Parent = mark
	local seam = Instance.new("Frame")
	seam.AnchorPoint = Vector2.new(0.5, 0.5)
	seam.Position = UDim2.fromScale(0.5, 0.5)
	seam.Size = UDim2.new(1, 0, 0, 7)
	seam.Rotation = -30
	seam.BackgroundColor3 = ORANGE
	seam.BorderSizePixel = 0
	seam.Parent = mark
	local lines = Instance.new("TextLabel")
	lines.BackgroundTransparency = 1
	lines.AnchorPoint = Vector2.new(0.5, 0)
	lines.Position = UDim2.fromScale(0.58, 0.32)
	lines.Size = UDim2.fromScale(0.72, 0.6)
	lines.Text = table.concat(words, "\n")
	lines.TextScaled = true
	lines.Font = Enum.Font.GothamBlack
	lines.TextColor3 = Color3.fromRGB(240, 242, 250)
	lines.Rotation = -6
	lines.Parent = sg
end

-- The Rush Arena (the owner, 2026-10-28, after a picture of an arena: "i like how this arena
-- looks"): a pro hall in daylight, a maple court with a navy free zone under rows of lights on
-- the roof trusses, the net behind you, stands with a crowd down the right and behind the far
-- end, banners hanging over the stands, the big screen and the scoreboard, courtside LED boards,
-- the umpire's chair, the bench and the ball cart.
local function buildHome()
	if homeBuilt then
		return
	end
	homeBuilt = true
	local room = Instance.new("Model")
	room.Name = "HomeRoom"
	room.Parent = folder
	local H = HOME
	local NET_Z = 16
	arena = anims.pro

	-- the hall: a dark floor round the court, a roof, padded navy walls with grey above
	box(room, Vector3.new(170, 1, 190), CFrame.new(H + Vector3.new(0, -0.5, 50)), Color3.fromRGB(34, 38, 54), Enum.Material.SmoothPlastic, { Reflectance = 0.06 })
	box(room, Vector3.new(170, 2, 190), CFrame.new(H + Vector3.new(0, 64, 50)), Color3.fromRGB(92, 96, 110))
	for _, w in ipairs({
		{ Vector3.new(1, 66, 190), Vector3.new(-85, 32, 50) }, { Vector3.new(1, 66, 190), Vector3.new(85, 32, 50) },
		{ Vector3.new(170, 66, 1), Vector3.new(0, 32, 140) }, { Vector3.new(170, 66, 1), Vector3.new(0, 32, -40) },
	}) do
		box(room, w[1], CFrame.new(H + w[2]), Color3.fromRGB(56, 62, 78))
	end
	box(room, Vector3.new(1, 6, 120), CFrame.new(H + Vector3.new(30, 3, 26)), Color3.fromRGB(20, 30, 66), Enum.Material.Fabric)
	-- high windows round the top of the hall, the daylight coming in over the stands
	for _, w in ipairs({ { Vector3.new(150, 10, 0.4), Vector3.new(0, 53, 139) }, { Vector3.new(0.4, 10, 170), Vector3.new(-84, 53, 50) } }) do
		local glass = box(room, w[1], CFrame.new(H + w[2]), Color3.fromRGB(255, 200, 136), Enum.Material.Neon)
		glass.Transparency = 0.2
		glass.CastShadow = false
	end
	-- late sun slanting in through them across the hall
	for _, sh in ipairs({ { -40, 120, -8, 30 }, { -10, 120, 6, 40 }, { 20, 120, 18, 34 }, { -70, 70, -24, 20 }, { -70, 30, -22, 4 } }) do
		local from = H + Vector3.new(sh[1], 52, sh[2])
		local to = H + Vector3.new(sh[3], 0, sh[4])
		local len = (to - from).Magnitude
		local base = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len / 2)
		for i = 0, 1 do
			local ray = box(room, Vector3.new(8, 0.1, len), base * CFrame.Angles(0, 0, i * math.pi / 2), Color3.fromRGB(255, 206, 140), Enum.Material.Neon)
			ray.Transparency = 0.955
			ray.CastShadow = false
		end
	end
	for x = -72, 72, 12 do
		box(room, Vector3.new(1.2, 12, 1), CFrame.new(H + Vector3.new(x, 53, 138.4)), Color3.fromRGB(60, 64, 76), Enum.Material.Metal)
	end
	for z = -24, 124, 12 do
		box(room, Vector3.new(1, 12, 1.2), CFrame.new(H + Vector3.new(-83.4, 53, z)), Color3.fromRGB(60, 64, 76), Enum.Material.Metal)
	end

	-- the court: a polished amber playing area on a teal free zone, white lines (the warm glow of
	-- an anime gym: the owner, "replicate the orange glow and feel of haikyuu volleyball courts")
	box(room, Vector3.new(56, 0.04, 92), CFrame.new(H + Vector3.new(0, 0.02, NET_Z)), Color3.fromRGB(22, 96, 132), Enum.Material.SmoothPlastic, { Reflectance = 0.14 })
	box(room, Vector3.new(34, 0.05, 68), CFrame.new(H + Vector3.new(0, 0.04, NET_Z)), Color3.fromRGB(244, 166, 96), Enum.Material.WoodPlanks, { Reflectance = 0.12 })
	courtLines(room, NET_Z, Color3.fromRGB(240, 244, 255), false)
	floorName(room, ORANGE, 0.5)
	courtNet(room, NET_Z, Color3.fromRGB(20, 28, 60), ORANGE, ORANGE)
	-- the umpire's chair at the post on the screen's left
	local U = H + Vector3.new(22, 0, NET_Z)
	for _, o in ipairs({ Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) }) do
		box(room, Vector3.new(0.25, 6.4, 0.25), CFrame.new(U + o + Vector3.new(0, 3.2, 0)), Color3.fromRGB(200, 204, 214), Enum.Material.Metal)
	end
	box(room, Vector3.new(2.6, 0.3, 2.6), CFrame.new(U + Vector3.new(0, 6.4, 0)), Color3.fromRGB(20, 28, 60))
	box(room, Vector3.new(2.6, 2, 0.3), CFrame.new(U + Vector3.new(0, 7.5, 1.15)), Color3.fromRGB(20, 28, 60))
	for y = 1.4, 5.4, 1.3 do
		box(room, Vector3.new(2.2, 0.15, 0.4), CFrame.new(U + Vector3.new(0, y, -1.1)), Color3.fromRGB(200, 204, 214), Enum.Material.Metal)
	end

	-- the stands: down the touchline on the screen's right, and behind the far end
	stands(room, H + Vector3.new(-31, 0, 24), -Vector3.xAxis, 70, 9, Color3.fromRGB(40, 86, 180), 0.42, 0.04, 21)
	stands(room, H + Vector3.new(0, 0, 66), Vector3.zAxis, 120, 9, Color3.fromRGB(40, 86, 180), 0.38, 0.04, 31)
	-- courtside LED boards: along both touchlines and the far end
	ticker(room, Vector3.new(96, 2.6, 0.4), CFrame.new(H + Vector3.new(0, 1.3, 60)), "VOLLEYBALL RUSH  //  RANKED  //  CLANS  //  ", ORANGE, 0.035, Color3.fromRGB(12, 18, 44))
	ticker(room, Vector3.new(50, 2.2, 0.4), CFrame.new(H + Vector3.new(-27, 1.2, NET_Z + 10)) * CFrame.Angles(0, math.rad(-90), 0), "VOLLEYBALL RUSH  //  ", Color3.fromRGB(240, 242, 250), 0.05, Color3.fromRGB(12, 18, 44))
	ticker(room, Vector3.new(50, 2.2, 0.4), CFrame.new(H + Vector3.new(27, 1.2, NET_Z + 10)) * CFrame.Angles(0, math.rad(90), 0), "SPIKE IT  //  JUMP HIGHER  //  ", ORANGE, 0.05, Color3.fromRGB(12, 18, 44))

	-- the big screen over the far stands: the logo and a line, our own
	local screen = box(room, Vector3.new(48, 24, 0.8), CFrame.new(H + Vector3.new(-14, 34, 100)), Color3.fromRGB(10, 12, 20))
	box(room, Vector3.new(49.6, 25.6, 0.6), CFrame.new(H + Vector3.new(-14, 34, 100.6)), Color3.fromRGB(40, 44, 56), Enum.Material.Metal)
	local bg = screenFace(screen, Color3.fromRGB(14, 22, 58), Color3.fromRGB(40, 16, 30))
	for i = 0, 4 do
		local slash = Instance.new("Frame")
		slash.AnchorPoint = Vector2.new(0.5, 0.5)
		slash.Position = UDim2.fromScale(0.62 + i * 0.07, 0.5)
		slash.Size = UDim2.new(0, 26, 1.6, 0)
		slash.Rotation = 24
		slash.BackgroundColor3 = ORANGE
		slash.BackgroundTransparency = 0.55 + i * 0.08
		slash.BorderSizePixel = 0
		slash.Parent = bg
	end
	screenWord(bg, "VOLLEYBALL", UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.62, 0.34), Color3.new(1, 1, 1), Color3.fromRGB(220, 226, 240))
	screenWord(bg, "RUSH", UDim2.fromScale(0.18, 0.44), UDim2.fromScale(0.36, 0.3), Color3.fromRGB(255, 196, 120), ORANGE)
	screenWord(bg, "JUMP HIGHER. HIT HARDER.", UDim2.fromScale(0.06, 0.78), UDim2.fromScale(0.58, 0.12), Color3.new(1, 1, 1), Color3.fromRGB(200, 210, 230), 0, 3)
	-- and the scoreboard beside it
	local board = box(room, Vector3.new(26, 12, 0.8), CFrame.new(H + Vector3.new(30, 30, 100)), Color3.fromRGB(10, 12, 20))
	local sb = screenFace(board, Color3.fromRGB(10, 14, 30), Color3.fromRGB(16, 20, 40), 16)
	screenWord(sb, "SUN  25 : 23  TDL", UDim2.fromScale(0.06, 0.18), UDim2.fromScale(0.88, 0.42), Color3.new(1, 1, 1), Color3.fromRGB(230, 234, 245), 0, 4)
	screenWord(sb, "SET 3", UDim2.fromScale(0.36, 0.64), UDim2.fromScale(0.28, 0.22), Color3.fromRGB(255, 196, 120), ORANGE, 0, 3)

	-- banners hanging over those stands, turned toward the court
	banner(room, H + Vector3.new(-27, 30, 22), -60, { "SERVE", "SPIKE", "RISE" })
	banner(room, H + Vector3.new(-31, 31, 42), -55, { "ONE", "MORE", "POINT" })
	banner(room, H + Vector3.new(-35, 32, 62), -48, { "RULE", "THE", "NET" })

	-- the roof: trusses across, rows of lamps on them; the light that matters is cool and bright
	for _, z in ipairs({ -4, 16, 36, 56, 76 }) do
		box(room, Vector3.new(150, 1.4, 1.4), CFrame.new(H + Vector3.new(0, 52, z)), Color3.fromRGB(70, 74, 86), Enum.Material.Metal)
		box(room, Vector3.new(150, 0.6, 0.6), CFrame.new(H + Vector3.new(0, 49.6, z)), Color3.fromRGB(70, 74, 86), Enum.Material.Metal)
		for x = -60, 60, 12 do
			local lamp = box(room, Vector3.new(4, 0.5, 1.6), CFrame.new(H + Vector3.new(x, 49, z)), Color3.fromRGB(236, 244, 255), Enum.Material.Neon)
			lamp.CastShadow = false
		end
	end
	for _, z in ipairs({ 0, 26, 52 }) do
		local panel = box(room, Vector3.new(60, 0.2, 18), CFrame.new(H + Vector3.new(0, 47, z)), Color3.new(1, 1, 1))
		panel.Transparency = 1
		-- (bright enough on its own: the menu room shares the game's lighting with whatever court is up)
		light(panel, "SurfaceLight", { Face = Enum.NormalId.Bottom, Range = 60, Angle = 90, Brightness = 1.8, Color = Color3.fromRGB(255, 236, 208), Shadows = z == 26 })
		light(panel, "SurfaceLight", { Face = Enum.NormalId.Top, Range = 20, Angle = 90, Brightness = 0.7, Color = Color3.fromRGB(220, 230, 250), Shadows = false }) -- (the roof and trusses, lit from under)
	end
	-- you: a soft key in front, a warm rim from the right
	local key = box(room, Vector3.one * 0.2, CFrame.new(H + Vector3.new(1, 9, -2)), Color3.new(1, 1, 1))
	key.Transparency = 1
	light(key, "PointLight", { Range = 22, Brightness = 1.3, Color = Color3.fromRGB(255, 244, 230), Shadows = false })
	local rim = box(room, Vector3.one * 0.2, CFrame.lookAt(H + Vector3.new(-8, 11, 13), H + Vector3.new(2.6, 3, 7)), Color3.new(1, 1, 1))
	rim.Transparency = 1
	light(rim, "SpotLight", { Face = Enum.NormalId.Front, Range = 22, Angle = 40, Brightness = 2.2, Color = Color3.fromRGB(255, 180, 120), Shadows = false })
	dustIn(room, CFrame.new(H + Vector3.new(0, 24, 34)), Vector3.new(60, 36, 50), 16, Color3.fromRGB(255, 222, 176))

	-- the bench and the ball cart (furnishHome)
	homeProps = Instance.new("Model")
	homeProps.Name = "Props"
	homeProps.Parent = room
	furnishHome()

	homeBits.room = room
	if room and SceneController.roomKey then
		SceneController.applyRoom()
	end
end

------------------------------------------------------------------------------------------
-- rooms (Config.Rooms): the default arena and the rooms that replace it
------------------------------------------------------------------------------------------

-- A jack-o'-lantern: the owner's Pumpkin ball (its carved face lit, a candle's light inside; its
-- face is -z, toward the camera), or an orange ball with a glow while the mesh isn't in the place.
local function jackLantern(parent, at, size, yaw)
	local m = BallSkins.build("Pumpkin", size / 2)
	if m then
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("ParticleEmitter") then
				d.Rate = 4 -- (a few embers, not a ball's trail)
			elseif d:IsA("PointLight") then
				d.Range = size * 3.4
				d.Brightness = 1.4
				d.Shadows = false
				table.insert(roomState.flicker, { light = d, base = 1.4, seed = rng:NextNumber() * 10 })
			end
		end
		-- standing on the ground by its real height (at size x 0.42 it sat half under it: the owner,
		-- "the pumpkins are hidden inside the ground")
		local _, extent = m:GetBoundingBox()
		m:PivotTo(CFrame.new(at + Vector3.new(0, extent.Y / 2 + 0.03, 0)) * CFrame.Angles(0, math.rad(yaw or 0), 0))
		m.Parent = parent
		return m
	end
	local p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, CFrame = CFrame.new(at + Vector3.new(0, size / 2, 0)), Color = Color3.fromRGB(255, 120, 20) }, parent)
	local l = light(p, "PointLight", { Range = size * 3.4, Brightness = 1.4, Color = Color3.fromRGB(255, 150, 40), Shadows = false })
	table.insert(roomState.flicker, { light = l, base = 1.4, seed = rng:NextNumber() * 10 })
	return p
end

-- A gravestone: a slab with a round top, RIP on its face.
local function gravestone(parent, at, yaw, scale)
	local cf = CFrame.new(at) * CFrame.Angles(0, math.rad(yaw), math.rad((rng:NextNumber() - 0.5) * 8))
	local stone = Color3.fromRGB(116, 118, 128)
	local slab = box(parent, Vector3.new(2.2, 2.4, 0.5) * scale, cf * CFrame.new(0, 1.2 * scale, 0), stone, Enum.Material.Slate)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 2.2, 2.2) * scale, CFrame = cf * CFrame.new(0, 2.4 * scale, 0) * CFrame.Angles(0, math.rad(90), 0), Color = stone, Material = Enum.Material.Slate }, parent)
	surfaceText(slab, Enum.NormalId.Front, "RIP", Color3.fromRGB(40, 40, 48), Enum.Font.Fondamento)
	box(parent, Vector3.new(2.6, 0.3, 1.2) * scale, cf * CFrame.new(0, 0.15, 0), Color3.fromRGB(70, 52, 40), Enum.Material.Ground)
end

-- A candle: wax, a flame and its flickering light.
local function candle(parent, at, h)
	box(parent, Vector3.new(0.35, h, 0.35), CFrame.new(at + Vector3.new(0, h / 2, 0)), Color3.fromRGB(240, 232, 214), Enum.Material.SmoothPlastic)
	local flame = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.22, 0.4, 0.22), CFrame = CFrame.new(at + Vector3.new(0, h + 0.22, 0)), Color = Color3.fromRGB(255, 200, 90), Material = Enum.Material.Neon }, parent)
	flame.CastShadow = false
	local l = light(flame, "PointLight", { Range = 7, Brightness = 0.9, Color = Color3.fromRGB(255, 170, 70), Shadows = false })
	table.insert(roomState.flicker, { light = l, base = 0.9, seed = rng:NextNumber() * 10, flame = flame })
end

-- A picture on a billboard (bats hanging from the ceiling, ghosts drifting): bobbing in update().
local function floater(parent, at, key, size, color, alpha, bob)
	local anchor = part({ Size = Vector3.one * 0.1, CFrame = CFrame.new(at), Transparency = 1 }, parent)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(size, size)
	bb.LightInfluence = 0
	bb.Parent = anchor
	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.Image = Assets.id(Assets.Fx[key]) or ""
	img.ImageColor3 = color
	img.ImageTransparency = alpha or 0
	img.Parent = bb
	table.insert(roomState.flicker, { anchor = anchor, home = at, bob = bob or 0.4, seed = rng:NextNumber() * 10, img = img })
	return anchor
end

-- A dead tree: a dark trunk leaning a little, bare branches reaching out and up with a twig at
-- each end, and now and then a dark clump of leaves still on it.
local function deadTree(parent, base, height, rng, dark)
	local wood = dark and Color3.fromRGB(18, 15, 16) or Color3.fromRGB(32, 25, 23)
	local d = height * (0.045 + rng:NextNumber() * 0.02)
	local lean = CFrame.Angles(math.rad((rng:NextNumber() - 0.5) * 8), 0, math.rad((rng:NextNumber() - 0.5) * 8))
	local foot = CFrame.new(base) * lean
	local trunk = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, d, d), CFrame = foot * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = wood, Material = Enum.Material.Wood }, parent)
	trunk.CastShadow = not dark
	for _ = 1, 3 + rng:NextInteger(0, 3) do
		local at = foot * CFrame.new(0, height * (0.45 + rng:NextNumber() * 0.45), 0)
		local dir = CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0) * CFrame.Angles(math.rad(25 + rng:NextNumber() * 40), 0, 0)
		local len = height * (0.18 + rng:NextNumber() * 0.18)
		local cf = at * dir
		local tip = (cf * CFrame.new(0, len, 0)).Position
		local limb = part({ Size = Vector3.new(d * 0.32, len, d * 0.32), CFrame = cf * CFrame.new(0, len / 2, 0), Color = wood, Material = Enum.Material.Wood }, parent)
		limb.CastShadow = false
		local twigDir = CFrame.new(tip) * dir.Rotation * CFrame.Angles(math.rad((rng:NextNumber() - 0.5) * 70), 0, math.rad((rng:NextNumber() - 0.5) * 50))
		local tl = len * 0.45
		part({ Size = Vector3.new(d * 0.16, tl, d * 0.16), CFrame = twigDir * CFrame.new(0, tl / 2, 0), Color = wood, Material = Enum.Material.Wood, CastShadow = false }, parent)
		if rng:NextNumber() < 0.18 then
			local s = height * (0.12 + rng:NextNumber() * 0.1)
			part({ Shape = Enum.PartType.Ball, Size = Vector3.new(s, s * 0.7, s), CFrame = CFrame.new(tip), Color = Color3.fromRGB(20, 26, 22), Material = Enum.Material.Grass, CastShadow = false }, parent)
		end
	end
	return trunk
end

-- A string of bulbs sagging from a to b, orange and violet, with a light or two on it.
local function stringLights(parent, a, b, n, sag)
	local colors = { Color3.fromRGB(255, 140, 40), Color3.fromRGB(170, 90, 255), Color3.fromRGB(255, 200, 90) }
	local prev = a
	for i = 1, n do
		local t = i / n
		local pt = a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
		part({ Size = Vector3.new(0.05, 0.05, (pt - prev).Magnitude), CFrame = CFrame.lookAt((prev + pt) / 2, pt), Color = Color3.fromRGB(20, 18, 22), CastShadow = false }, parent)
		if i < n then
			local bulb = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.4, CFrame = CFrame.new(pt - Vector3.new(0, 0.25, 0)), Color = colors[(i - 1) % #colors + 1], Material = Enum.Material.Neon, CastShadow = false }, parent)
			if i % 6 == 3 then
				light(bulb, "PointLight", { Range = 10, Brightness = 0.7, Color = bulb.Color, Shadows = false })
			end
		end
		prev = pt
	end
end

-- The night sky on the backdrop: deep blue into violet over an ember horizon, stars, a huge
-- orange moon with a halo and cloud wisps across it, bats, and a far treeline.
local function nightSky(wall)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Brightness = 1
	sg.PixelsPerStud = 4
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = wall
	local sky = Instance.new("Frame")
	sky.Size = UDim2.fromScale(1, 1)
	sky.BorderSizePixel = 0
	sky.BackgroundColor3 = Color3.new(1, 1, 1)
	sky.Parent = sg
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(6, 8, 26)), ColorSequenceKeypoint.new(0.62, Color3.fromRGB(38, 20, 70)), ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 46, 50)) })
	g.Parent = sky
	local rnd = Random.new(5)
	for _ = 1, 90 do
		local st = Instance.new("Frame")
		local s = rnd:NextInteger(2, 5)
		st.Size = UDim2.fromOffset(s, s)
		st.Position = UDim2.fromScale(rnd:NextNumber(), rnd:NextNumber() * 0.55)
		st.BackgroundColor3 = Color3.fromRGB(235, 236, 255)
		st.BackgroundTransparency = rnd:NextNumber() * 0.5
		st.BorderSizePixel = 0
		st.Parent = sky
	end
	local function disc(size, pos, a, b, alpha, z)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = pos
		f.Size = UDim2.fromOffset(size, size)
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BackgroundTransparency = alpha or 0
		f.BorderSizePixel = 0
		f.ZIndex = z or 1
		f.Parent = sky
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		local mg = Instance.new("UIGradient")
		mg.Color = ColorSequence.new(a, b)
		mg.Rotation = 45
		mg.Parent = f
		return f
	end
	local moonAt = UDim2.fromScale(0.6, 0.27)
	disc(420, moonAt, Color3.fromRGB(255, 170, 90), Color3.fromRGB(255, 110, 60), 0.86, 1)
	disc(300, moonAt, Color3.fromRGB(255, 190, 110), Color3.fromRGB(255, 120, 60), 0.72, 1)
	disc(200, moonAt, Color3.fromRGB(255, 236, 170), Color3.fromRGB(255, 150, 60), 0, 2)
	for i = 1, 3 do
		local cloud = Instance.new("Frame")
		cloud.AnchorPoint = Vector2.new(0.5, 0.5)
		cloud.Position = UDim2.new(0.6, (i - 2) * 70, 0.27, (i - 2) * 26 + 18)
		cloud.Size = UDim2.fromOffset(240 - i * 30, 22)
		cloud.BackgroundColor3 = Color3.fromRGB(16, 10, 28)
		cloud.BackgroundTransparency = 0.25
		cloud.BorderSizePixel = 0
		cloud.ZIndex = 3
		cloud.Parent = sky
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = cloud
	end
	for _ = 1, 7 do
		local bat = Instance.new("ImageLabel")
		bat.AnchorPoint = Vector2.new(0.5, 0.5)
		bat.BackgroundTransparency = 1
		bat.Image = Assets.id(Assets.Fx.Bat) or ""
		bat.ImageColor3 = Color3.fromRGB(8, 6, 14)
		local s = rnd:NextInteger(26, 52)
		bat.Size = UDim2.fromOffset(s, s)
		bat.Position = UDim2.new(0.6, rnd:NextInteger(-220, 220), 0.27, rnd:NextInteger(-150, 110))
		bat.ZIndex = 4
		bat.Parent = sky
	end
	-- the far treeline
	for i = 0, 40 do
		local w = rnd:NextInteger(30, 70)
		local h = rnd:NextInteger(60, 150)
		local t = Instance.new("Frame")
		t.AnchorPoint = Vector2.new(0.5, 1)
		t.Position = UDim2.new(i / 40, 0, 1, 0)
		t.Size = UDim2.fromOffset(w, h)
		t.BackgroundColor3 = Color3.fromRGB(10, 8, 18)
		t.BorderSizePixel = 0
		t.ZIndex = 5
		t.Parent = sky
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = t
	end
	local ground = Instance.new("Frame")
	ground.AnchorPoint = Vector2.new(0, 1)
	ground.Position = UDim2.fromScale(0, 1)
	ground.Size = UDim2.new(1, 0, 0, 40)
	ground.BackgroundColor3 = Color3.fromRGB(10, 8, 18)
	ground.BorderSizePixel = 0
	ground.ZIndex = 5
	ground.Parent = sky
end

-- The clubhouse in the woods: a plank cabin with a sagging gable roof, two windows glowing orange,
-- a door with light at its edges, a CLUBHOUSE sign, a crooked smoking chimney, a lantern by the
-- door and jack-o'-lanterns on the porch. `at`: the middle of its front at the ground.
local function cabin(parent, at)
	local plank = Color3.fromRGB(56, 40, 31)
	local dark = Color3.fromRGB(28, 22, 22)
	local cf = CFrame.new(at)
	box(parent, Vector3.new(18, 0.8, 4), cf * CFrame.new(0, 0.4, -1.6), Color3.fromRGB(44, 32, 26), Enum.Material.WoodPlanks)
	box(parent, Vector3.new(16, 10, 12), cf * CFrame.new(0, 5, 6), plank, Enum.Material.WoodPlanks)
	for _, side in ipairs({ -1, 1 }) do
		box(parent, Vector3.new(17.6, 0.7, 8.6), cf * CFrame.new(0, 12.2, 6 + side * 3.3) * CFrame.Angles(math.rad(-side * 34), 0, 0), Color3.fromRGB(30, 24, 28), Enum.Material.Slate)
	end
	box(parent, Vector3.new(16, 3.4, 0.4), cf * CFrame.new(0, 11.4, 0.1), plank, Enum.Material.WoodPlanks) -- the gable's face
	for _, x in ipairs({ -4.5, 4.5 }) do
		local pane = box(parent, Vector3.new(2.6, 2.6, 0.2), cf * CFrame.new(x, 5.6, -0.05), Color3.fromRGB(255, 160, 70), Enum.Material.Neon)
		light(pane, "SurfaceLight", { Face = Enum.NormalId.Front, Range = 18, Angle = 80, Brightness = 1.4, Color = Color3.fromRGB(255, 150, 60), Shadows = true })
		box(parent, Vector3.new(2.9, 0.22, 0.3), cf * CFrame.new(x, 5.6, -0.1), dark)
		box(parent, Vector3.new(0.22, 2.9, 0.3), cf * CFrame.new(x, 5.6, -0.1), dark)
		box(parent, Vector3.new(3.2, 0.3, 0.6), cf * CFrame.new(x, 4.1, -0.25), dark)
	end
	box(parent, Vector3.new(3, 6.2, 0.3), cf * CFrame.new(0, 3.9, -0.05), dark, Enum.Material.WoodPlanks)
	box(parent, Vector3.new(3.3, 0.12, 0.25), cf * CFrame.new(0, 7.05, -0.08), Color3.fromRGB(255, 170, 80), Enum.Material.Neon) -- light under the lintel
	local sign = box(parent, Vector3.new(7, 1.6, 0.25), cf * CFrame.new(0, 8.6, -0.2) * CFrame.Angles(0, 0, math.rad(-3)), Color3.fromRGB(70, 50, 36), Enum.Material.WoodPlanks)
	surfaceText(sign, Enum.NormalId.Front, "CLUBHOUSE", Color3.fromRGB(255, 170, 70), Enum.Font.Creepster)
	local chim = box(parent, Vector3.new(2, 7, 2), cf * CFrame.new(5, 14.5, 8) * CFrame.Angles(0, 0, math.rad(6)), Color3.fromRGB(46, 42, 46), Enum.Material.Slate)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = Assets.id(Assets.Fx.Glow) or ""
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 84, 100))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new(2, 7)
	smoke.Lifetime = NumberRange.new(3, 5)
	smoke.Rate = 4
	smoke.Speed = NumberRange.new(2, 4)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.LightInfluence = 0.3
	smoke.Parent = chim
	local hook = box(parent, Vector3.new(0.4, 0.4, 0.4), cf * CFrame.new(-2.6, 6.6, -0.6), Color3.fromRGB(255, 190, 90), Enum.Material.Neon)
	local l = light(hook, "PointLight", { Range = 12, Brightness = 1.2, Color = Color3.fromRGB(255, 170, 80), Shadows = false })
	table.insert(roomState.flicker, { light = l, base = 1.2, seed = rng:NextNumber() * 10 })
	jackLantern(parent, at + Vector3.new(-6.5, 0.8, -1.6), 1.6, 15)
	jackLantern(parent, at + Vector3.new(6.2, 0.8, -1.9), 1.9, -20)
end

-- An iron fence round a rectangle (x0..x1, z0..z1), open at the front's middle.
local function fence(parent, x0, x1, z0, z1)
	local iron = Color3.fromRGB(16, 15, 18)
	local function run(a, b, gap)
		local len = (b - a).Magnitude
		local n = math.floor(len / 1.4)
		for i = 0, n do
			local p = a:Lerp(b, i / n)
			if not (gap and math.abs(i / n - 0.5) < 0.16) then
				box(parent, Vector3.new(0.18, 3.2, 0.18), CFrame.new(p + Vector3.new(0, 1.6, 0)), iron, Enum.Material.Metal).CastShadow = false
				part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.32, CFrame = CFrame.new(p + Vector3.new(0, 3.3, 0)), Color = iron, Material = Enum.Material.Metal, CastShadow = false }, parent)
			end
		end
		for _, y in ipairs({ 1, 2.6 }) do
			box(parent, Vector3.new(0.12, 0.12, len), CFrame.lookAt((a + b) / 2 + Vector3.new(0, y, 0), b + Vector3.new(0, y, 0)), iron, Enum.Material.Metal).CastShadow = false
		end
	end
	run(Vector3.new(x0, 0, z0), Vector3.new(x1, 0, z0), true)
	run(Vector3.new(x1, 0, z0), Vector3.new(x1, 0, z1))
	run(Vector3.new(x1, 0, z1), Vector3.new(x0, 0, z1))
	run(Vector3.new(x0, 0, z1), Vector3.new(x0, 0, z0))
end

-- The Haunted Forest (the owner, 2026-10-15: "lets make the halloween clubhouse more unique eh?
-- maybe in a forest or such"): Home out in a moonlit forest. A clearing where you stand, ringed by
-- dead trees in layers fading into violet fog; the clubhouse a plank cabin to the left with its
-- windows glowing; a fenced graveyard to the right; a cauldron bubbling green; a tattered
-- volleyball net strung behind you; a log bench with the witch's hat; string lights; jack-o'-
-- lanterns (the owner's pumpkin) flickering; leaves on the ground; a huge orange moon in a starry
-- sky; bats, ghosts and souls drifting. Closed in by the sky's backdrop and a dark lid, so it reads
-- as night whatever the court's light, and kept small enough not to show from a court.
local function buildForest()
	local H = HOME
	local d = Instance.new("Model")
	d.Name = "HauntedForest"
	d.Parent = folder
	local trng = Random.new(7)
	-- the ground, the sky and the lid
	box(d, Vector3.new(330, 1, 230), CFrame.new(H + Vector3.new(0, -0.5, 60)), Color3.fromRGB(36, 34, 30), Enum.Material.Ground)
	box(d, Vector3.new(40, 0.2, 30), CFrame.new(H + Vector3.new(2, 0.02, 8)), Color3.fromRGB(46, 50, 36), Enum.Material.Grass).CastShadow = false
	local wall = box(d, Vector3.new(340, 180, 1), CFrame.new(H + Vector3.new(0, 70, 170)), Color3.fromRGB(10, 8, 20))
	nightSky(wall)
	box(d, Vector3.new(340, 2, 240), CFrame.new(H + Vector3.new(0, 100, 50)), Color3.fromRGB(4, 4, 8))
	-- trees: two framing the shot, a ring round the clearing, then layers back into the fog
	deadTree(d, H + Vector3.new(-13.5, 0, -0.5), 46, trng)
	deadTree(d, H + Vector3.new(17.5, 0, 1.5), 44, trng)
	for _, p in ipairs({ Vector3.new(-11, 0, 15), Vector3.new(11, 0, 19), Vector3.new(23, 0, 12), Vector3.new(-26, 0, 9) }) do
		deadTree(d, H + p, 30 + trng:NextNumber() * 10, trng)
	end
	local function clearOf(x, z)
		local cabinArea = x > -27 and x < -5 and z > 18 and z < 38
		local graves = x > 10 and x < 28 and z > 16 and z < 34
		local moonGap = x > -2 and x < 16 and z < 70
		return not (cabinArea or graves or moonGap)
	end
	local placed = 0
	while placed < 16 do
		local x, z = -60 + trng:NextNumber() * 125, 26 + trng:NextNumber() * 40
		if clearOf(x, z) then
			deadTree(d, H + Vector3.new(x, 0, z), 34 + trng:NextNumber() * 18, trng)
			placed = placed + 1
		end
	end
	placed = 0
	while placed < 28 do
		local x, z = -150 + trng:NextNumber() * 300, 70 + trng:NextNumber() * 85
		if clearOf(x, z) then
			deadTree(d, H + Vector3.new(x, 0, z), 48 + trng:NextNumber() * 30, trng, true)
			placed = placed + 1
		end
	end
	-- violet fog, thicker with distance
	for i, z in ipairs({ 42, 72, 104, 140 }) do
		local f = box(d, Vector3.new(340, 70, 0.2), CFrame.new(H + Vector3.new(0, 30, z)), Color3.fromRGB(110, 96, 160), Enum.Material.Neon)
		f.Transparency = 0.955 - i * 0.008
		f.CastShadow = false
	end
	-- the clubhouse, the graveyard
	cabin(d, H + Vector3.new(-16, 0, 22))
	for _, x in ipairs({ -22, -19.5, -12, -9.5, -24.5 }) do
		local sz = 1 + trng:NextNumber() * 0.6
		local at = H + Vector3.new(x, sz / 2, 17.5 + trng:NextNumber() * 2)
		local gourd = part({ Size = Vector3.new(sz * 1.3, sz, sz * 1.3), CFrame = CFrame.new(at), Color = Color3.fromRGB(230, 110, 20), Material = Enum.Material.SmoothPlastic }, d)
		local shape = Instance.new("SpecialMesh")
		shape.MeshType = Enum.MeshType.Sphere
		shape.Parent = gourd
		box(d, Vector3.new(0.18, 0.4, 0.18), CFrame.new(at + Vector3.new(0, sz / 2 + 0.15, 0)) * CFrame.Angles(0, 0, math.rad(12)), Color3.fromRGB(70, 90, 40)) -- the stem
	end
	fence(d, H.X + 12, H.X + 27, H.Z + 18, H.Z + 33)
	for _, spec in ipairs({ { 15, 22, -6, 1 }, { 19.5, 21.5, 4, 0.85 }, { 24, 23, -10, 1.1 }, { 16.5, 27.5, 8, 0.9 }, { 21.5, 28, -3, 1 }, { 25, 30, 12, 0.8 } }) do
		gravestone(d, H + Vector3.new(spec[1], 0, spec[2]), 180 + spec[3], spec[4])
	end
	deadTree(d, H + Vector3.new(25.5, 0, 31.5), 22, trng)
	box(d, Vector3.new(0.4, 6, 0.4), CFrame.new(H + Vector3.new(13, 3, 17)), Color3.fromRGB(20, 18, 22), Enum.Material.Metal)
	local wisp = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7, CFrame = CFrame.new(H + Vector3.new(13, 6.4, 17)), Color = Color3.fromRGB(120, 255, 170), Material = Enum.Material.Neon }, d)
	local gl = light(wisp, "PointLight", { Range = 14, Brightness = 1.3, Color = Color3.fromRGB(110, 255, 160), Shadows = false })
	table.insert(roomState.flicker, { light = gl, base = 1.3, seed = trng:NextNumber() * 10 })
	-- the clearing: the cauldron, the log bench with the witch's hat, the net behind you
	local pot = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(3.2, 2.6, 3.2), CFrame = CFrame.new(H + Vector3.new(9.5, 1.2, 9)), Color = Color3.fromRGB(16, 16, 20), Material = Enum.Material.Metal }, d)
	-- the brew inside the mouth (the pot narrows to about 2 studs there), under an iron lip (it
	-- spilled out past the pot: the owner, "the cauldron goop is overflowing")
	local brew = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.8, 1.8), CFrame = CFrame.new(H + Vector3.new(9.5, 2.12, 9)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(110, 255, 90), Material = Enum.Material.Neon }, d)
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		local seg = CFrame.new(H + Vector3.new(9.5 + math.cos(a) * 1.02, 2.24, 9 + math.sin(a) * 1.02)) * CFrame.Angles(0, -a, 0)
		box(d, Vector3.new(0.34, 0.26, 0.6), seg, Color3.fromRGB(22, 22, 26), Enum.Material.Metal)
	end
	local bl = light(brew, "PointLight", { Range = 14, Brightness = 1.6, Color = Color3.fromRGB(110, 255, 100), Shadows = false })
	table.insert(roomState.flicker, { light = bl, base = 1.6, seed = trng:NextNumber() * 10 })
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = Assets.id(Assets.Fx.Glow) or ""
	bubbles.Color = ColorSequence.new(Color3.fromRGB(150, 255, 120), Color3.fromRGB(60, 200, 80))
	bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1.4) })
	bubbles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	bubbles.Lifetime = NumberRange.new(0.8, 1.6)
	bubbles.Rate = 10
	bubbles.Speed = NumberRange.new(1, 2.5)
	bubbles.SpreadAngle = Vector2.new(25, 25)
	bubbles.LightEmission = 0.8
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Parent = pot
	for _, a in ipairs({ 0, 120, 240 }) do
		local leg = CFrame.new(H + Vector3.new(9.5, 0, 9)) * CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 0.6, 1.3)
		box(d, Vector3.new(0.3, 1.2, 0.3), leg, Color3.fromRGB(16, 16, 20), Enum.Material.Metal)
	end
	local logCF = CFrame.new(H + Vector3.new(-4.5, 0.7, 10.5)) * CFrame.Angles(0, math.rad(12), 0)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 1.4, 1.4), CFrame = logCF, Color = Color3.fromRGB(70, 50, 36), Material = Enum.Material.Wood }, d)
	local hat = BallSkins.build("WitchHat", 0.8)
	if hat then
		for _, x in ipairs(hat:GetDescendants()) do
			if x:IsA("ParticleEmitter") then
				x:Destroy()
			elseif x:IsA("PointLight") then
				x.Brightness = 0.5
			end
		end
		hat:PivotTo(logCF * CFrame.new(1.6, 1.3, 0) * CFrame.Angles(0, math.rad(-30), math.rad(-10)))
		hat.Parent = d
	end
	for _, x in ipairs({ -7, 13 }) do
		box(d, Vector3.new(0.5, 8.5, 0.5), CFrame.new(H + Vector3.new(x, 4.25, 18)), Color3.fromRGB(54, 40, 32), Enum.Material.Wood)
	end
	local cord = Color3.fromRGB(30, 28, 32)
	for k = 0, 4 do
		local y = 5.2 + k * 0.75
		local gap = k == 2 and 0.42 or 1 -- (a torn row)
		box(d, Vector3.new(20 * gap, 0.06, 0.06), CFrame.new(H + Vector3.new(3 - 10 * (1 - gap), y, 18)), cord).CastShadow = false
	end
	for k = 0, 26 do
		if k % 7 ~= 4 then
			box(d, Vector3.new(0.06, 3, 0.06), CFrame.new(H + Vector3.new(-6.6 + k * 0.75, 6.7, 18)), cord).CastShadow = false
		end
	end
	box(d, Vector3.new(20, 0.35, 0.12), CFrame.new(H + Vector3.new(3, 8.3, 18)), Color3.fromRGB(220, 220, 214)).CastShadow = false -- the tape
	stringLights(d, H + Vector3.new(-11, 12.5, 15.5), H + Vector3.new(11, 11.5, 19), 22, 2.4)
	-- jack-o'-lanterns round the clearing
	for _, spec in ipairs({ { -9.5, 4.5, 2.2, -20 }, { 7.5, 3.6, 1.8, 15 }, { -15.5, 7, 2.6, 25 }, { 14.5, 12.5, 2, -10 }, { -2.5, 16, 1.5, 0 }, { 4.8, 14.6, 1.3, 30 }, { -18, -4, 3.4, -25 } }) do
		jackLantern(d, H + Vector3.new(spec[1], 0, spec[2]), spec[3], spec[4])
	end
	-- leaves on the ground
	local leaf = { Color3.fromRGB(170, 70, 24), Color3.fromRGB(196, 110, 30), Color3.fromRGB(120, 40, 26), Color3.fromRGB(90, 60, 30) }
	for _ = 1, 80 do
		local x, z = -16 + trng:NextNumber() * 34, -6 + trng:NextNumber() * 24
		local s = 0.5 + trng:NextNumber() * 0.7
		part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, s, s * 0.7), CFrame = CFrame.new(H + Vector3.new(x, 0.05, z)) * CFrame.Angles(0, trng:NextNumber() * math.pi * 2, math.rad(90)), Color = leaf[trng:NextInteger(1, #leaf)], Material = Enum.Material.Fabric, CastShadow = false }, d)
	end
	-- bats up near the moon side, ghosts between the trees, souls round the graves
	for i, at in ipairs({ Vector3.new(10, 26, 46), Vector3.new(20, 30, 58), Vector3.new(4, 33, 64), Vector3.new(28, 24, 50) }) do
		floater(d, H + at, "Bat", 2.6 + (i % 2), Color3.fromRGB(10, 8, 16), 0, 1)
	end
	floater(d, H + Vector3.new(-30, 9, 36), "GhostSheet", 4, Color3.fromRGB(230, 236, 255), 0.4, 1.2)
	floater(d, H + Vector3.new(34, 11, 44), "GhostSheet", 3.4, Color3.fromRGB(220, 255, 236), 0.5, 1)
	for _, at in ipairs({ Vector3.new(16, 2.5, 25), Vector3.new(23, 3, 29), Vector3.new(19, 2, 31) }) do
		floater(d, H + at, "SoulWisp", 1.8, Color3.fromRGB(150, 230, 255), 0.25, 0.5)
	end
	-- mist along the ground
	local mist = box(d, Vector3.new(60, 0.2, 40), CFrame.new(H + Vector3.new(2, 0.3, 14)), Color3.new(1, 1, 1))
	mist.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Texture = Assets.id(Assets.Fx.Glow) or ""
	e.Color = ColorSequence.new(Color3.fromRGB(150, 130, 220), Color3.fromRGB(90, 70, 150))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.84), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new(6, 11)
	e.Lifetime = NumberRange.new(6, 9)
	e.Rate = 7
	e.Speed = NumberRange.new(0.3, 0.8)
	e.SpreadAngle = Vector2.new(180, 10)
	e.LightEmission = 0.4
	e.LightInfluence = 0
	e.Rotation = NumberRange.new(0, 360)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = mist
	-- moonlight from behind and to the right (the trees' long shadows), a cool fill on you
	local moon = box(d, Vector3.one, CFrame.lookAt(H + Vector3.new(16, 40, 46), H + Vector3.new(2, 0, 8)), Color3.new(1, 1, 1))
	moon.Transparency = 1
	light(moon, "SpotLight", { Face = Enum.NormalId.Front, Range = 60, Angle = 55, Brightness = 2.4, Color = Color3.fromRGB(170, 180, 255), Shadows = true })
	local fill = box(d, Vector3.one, CFrame.new(H + Vector3.new(1, 8, -4)), Color3.new(1, 1, 1))
	fill.Transparency = 1
	light(fill, "PointLight", { Range = 24, Brightness = 0.55, Color = Color3.fromRGB(150, 160, 230), Shadows = false })
	return d
end

-- Christmas Eve (the Winter event's; the owner, 2026-11-17: "i want a christmas menu... you can
-- stick this one in the battlepass"): Home out in a snowy clearing at night. A log lodge to the
-- left, its windows warm, a wreath on the door, lights along the eaves and smoke from the chimney;
-- a big decorated tree to the right with presents under it; snowy pines all round fading into the
-- snowfall; a volleyball net behind you strung with Christmas lights; a snowman and a bench with a
-- Santa hat and mugs of cocoa; an aurora and a pale moon on the sky; snow falling.
local XMAS_LIGHTS = { Color3.fromRGB(255, 70, 70), Color3.fromRGB(90, 230, 120), Color3.fromRGB(255, 206, 80), Color3.fromRGB(90, 170, 255) }

local function xmasStringLights(parent, a, b, n, sag)
	local prev = a
	for i = 1, n do
		local t = i / n
		local pt = a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
		part({ Size = Vector3.new(0.05, 0.05, (pt - prev).Magnitude), CFrame = CFrame.lookAt((prev + pt) / 2, pt), Color = Color3.fromRGB(20, 40, 26), CastShadow = false }, parent)
		if i < n then
			local bulb = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.42, CFrame = CFrame.new(pt - Vector3.new(0, 0.25, 0)), Color = XMAS_LIGHTS[(i - 1) % #XMAS_LIGHTS + 1], Material = Enum.Material.Neon, CastShadow = false }, parent)
			if i % 6 == 3 then
				light(bulb, "PointLight", { Range = 10, Brightness = 0.6, Color = bulb.Color, Shadows = false })
			end
		end
		prev = pt
	end
end

-- a cone (Roblox's cone mesh: 1.7 across and 0.74 tall at scale 1), `w` across and `h` tall,
-- its base at `at`
local function xmasCone(parent, at, w, h, color, material)
	local p = part({ Size = Vector3.new(w, h, w), CFrame = CFrame.new(at + Vector3.new(0, h / 2, 0)), Color = color, Material = material or Enum.Material.Grass }, parent)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.FileMesh
	m.MeshId = "rbxassetid://1033714"
	m.Scale = Vector3.new(w / 1.7, h / 0.74, w / 1.7)
	m.Parent = p
	return p
end

local function snowyPine(parent, base, height, dark)
	local w = height * 0.44
	local green = dark and Color3.fromRGB(16, 54, 36) or Color3.fromRGB(24, 82, 50)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(height * 0.2, w * 0.14, w * 0.14), CFrame = CFrame.new(base + Vector3.new(0, height * 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(70, 46, 30), Material = Enum.Material.Wood }, parent)
	for k = 0, 2 do
		local tw = w * (1 - k * 0.27)
		local th = height * 0.36
		xmasCone(parent, base + Vector3.new(0, height * (0.16 + k * 0.24), 0), tw, th, green).CastShadow = not dark
	end
	local tip = height * 0.36 * 0.42
	xmasCone(parent, base + Vector3.new(0, height * (0.16 + 2 * 0.24) + height * 0.36 - tip, 0), w * 0.2, tip, Color3.fromRGB(240, 246, 255), Enum.Material.Snow)
end

-- The sky on the backdrop: deep night blue, stars, a pale moon, an aurora's green and violet
-- curtains, a far line of pines on snowy hills.
local function winterSky(wall)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Brightness = 1
	sg.PixelsPerStud = 4
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = wall
	local sky = Instance.new("Frame")
	sky.Size = UDim2.fromScale(1, 1)
	sky.BorderSizePixel = 0
	sky.BackgroundColor3 = Color3.new(1, 1, 1)
	sky.Parent = sg
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(4, 8, 26)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(18, 36, 84)), ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 96, 150)) })
	g.Parent = sky
	local rnd = Random.new(9)
	for _ = 1, 110 do
		local st = Instance.new("Frame")
		local s = rnd:NextInteger(2, 5)
		st.Size = UDim2.fromOffset(s, s)
		st.Position = UDim2.fromScale(rnd:NextNumber(), rnd:NextNumber() * 0.6)
		st.BackgroundColor3 = Color3.fromRGB(235, 240, 255)
		st.BackgroundTransparency = rnd:NextNumber() * 0.5
		st.BorderSizePixel = 0
		st.Parent = sky
	end
	-- the aurora: soft curtains of green into violet across the upper sky
	for i = 1, 4 do
		local band = Instance.new("Frame")
		band.AnchorPoint = Vector2.new(0.5, 0.5)
		band.Position = UDim2.fromScale(0.2 + i * 0.14, 0.4 + (i % 2) * 0.05) -- (the lid hides the top third)
		band.Size = UDim2.fromOffset(520, 150)
		band.Rotation = -12 + i * 7
		band.BackgroundColor3 = Color3.new(1, 1, 1)
		band.BorderSizePixel = 0
		band.Parent = sky
		local bg = Instance.new("UIGradient")
		bg.Rotation = 90
		bg.Color = ColorSequence.new((i % 2 == 0) and Color3.fromRGB(150, 110, 255) or Color3.fromRGB(80, 255, 170), Color3.fromRGB(40, 140, 255))
		bg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.45, 0.55), NumberSequenceKeypoint.new(1, 1) })
		bg.Parent = band
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = band
	end
	local moon = Instance.new("Frame")
	moon.AnchorPoint = Vector2.new(0.5, 0.5)
	moon.Position = UDim2.fromScale(0.6, 0.47)
	moon.Size = UDim2.fromOffset(150, 150)
	moon.BackgroundColor3 = Color3.fromRGB(240, 246, 255)
	moon.BorderSizePixel = 0
	moon.ZIndex = 2
	moon.Parent = sky
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0.5, 0)
	mc.Parent = moon
	-- snowy hills, then a far line of pines
	for i = 0, 6 do
		local hill = Instance.new("Frame")
		hill.AnchorPoint = Vector2.new(0.5, 0)
		hill.Position = UDim2.new(i / 6, 0, 1, -90 - (i % 2) * 30)
		hill.Size = UDim2.fromOffset(600, 400)
		hill.BackgroundColor3 = (i % 2 == 0) and Color3.fromRGB(150, 170, 210) or Color3.fromRGB(120, 140, 186)
		hill.BorderSizePixel = 0
		hill.ZIndex = 3
		hill.Parent = sky
		local hc = Instance.new("UICorner")
		hc.CornerRadius = UDim.new(0.5, 0)
		hc.Parent = hill
	end
	for i = 0, 50 do
		local w = rnd:NextInteger(18, 34)
		local h = rnd:NextInteger(50, 110)
		for k = 0, 2 do
			local t = Instance.new("Frame")
			t.AnchorPoint = Vector2.new(0.5, 1)
			t.Position = UDim2.new(i / 50, 0, 1, -50 - k * h * 0.28)
			t.Size = UDim2.fromOffset(math.floor(w * (1 - k * 0.3)), math.floor(h * 0.42))
			t.BackgroundColor3 = Color3.fromRGB(12, 30, 34)
			t.BorderSizePixel = 0
			t.ZIndex = 4
			t.Parent = sky
		end
	end
	local ground = Instance.new("Frame")
	ground.AnchorPoint = Vector2.new(0, 1)
	ground.Position = UDim2.fromScale(0, 1)
	ground.Size = UDim2.new(1, 0, 0, 50)
	ground.BackgroundColor3 = Color3.fromRGB(170, 190, 226)
	ground.BorderSizePixel = 0
	ground.ZIndex = 5
	ground.Parent = sky
end

-- The lodge: log walls, a snowy gable roof, warm windows, a door with a wreath, a LODGE sign, lights
-- along the eaves, a smoking chimney, presents on the porch. `at`: the middle of its front.
local function lodge(parent, at)
	local logC = Color3.fromRGB(104, 66, 40)
	local dark = Color3.fromRGB(44, 30, 22)
	local cf = CFrame.new(at)
	box(parent, Vector3.new(18, 0.8, 4), cf * CFrame.new(0, 0.4, -1.6), Color3.fromRGB(80, 54, 34), Enum.Material.WoodPlanks)
	box(parent, Vector3.new(16, 10, 12), cf * CFrame.new(0, 5, 6), logC, Enum.Material.WoodPlanks)
	for _, side in ipairs({ -1, 1 }) do
		box(parent, Vector3.new(17.6, 0.7, 8.6), cf * CFrame.new(0, 12.2, 6 + side * 3.3) * CFrame.Angles(math.rad(-side * 34), 0, 0), Color3.fromRGB(70, 40, 30), Enum.Material.Slate)
		box(parent, Vector3.new(17.8, 0.5, 8.8), cf * CFrame.new(0, 12.7, 6 + side * 3.35) * CFrame.Angles(math.rad(-side * 34), 0, 0), Color3.fromRGB(240, 246, 255), Enum.Material.Snow)
	end
	box(parent, Vector3.new(16, 3.4, 0.4), cf * CFrame.new(0, 11.4, 0.1), logC, Enum.Material.WoodPlanks)
	for _, x in ipairs({ -4.5, 4.5 }) do
		local pane = box(parent, Vector3.new(2.6, 2.6, 0.2), cf * CFrame.new(x, 5.6, -0.05), Color3.fromRGB(255, 190, 100), Enum.Material.Neon)
		light(pane, "SurfaceLight", { Face = Enum.NormalId.Front, Range = 18, Angle = 80, Brightness = 1.4, Color = Color3.fromRGB(255, 170, 80), Shadows = true })
		box(parent, Vector3.new(2.9, 0.22, 0.3), cf * CFrame.new(x, 5.6, -0.1), dark)
		box(parent, Vector3.new(0.22, 2.9, 0.3), cf * CFrame.new(x, 5.6, -0.1), dark)
		box(parent, Vector3.new(3.2, 0.4, 0.7), cf * CFrame.new(x, 4.1, -0.3), Color3.fromRGB(240, 246, 255), Enum.Material.Snow) -- snow on the sill
	end
	box(parent, Vector3.new(3, 6.2, 0.3), cf * CFrame.new(0, 3.9, -0.05), Color3.fromRGB(150, 30, 36), Enum.Material.WoodPlanks)
	-- the wreath and its bow
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7, CFrame = cf * CFrame.new(math.cos(a) * 0.85, 5.2 + math.sin(a) * 0.85, -0.35), Color = Color3.fromRGB(30, 110, 60), Material = Enum.Material.Grass }, parent)
	end
	part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.5, 0.4), CFrame = cf * CFrame.new(0, 4.35, -0.5), Color = Color3.fromRGB(220, 30, 40) }, parent)
	local sign = box(parent, Vector3.new(7, 1.6, 0.25), cf * CFrame.new(0, 8.6, -0.2), Color3.fromRGB(90, 58, 36), Enum.Material.WoodPlanks)
	surfaceText(sign, Enum.NormalId.Front, "LODGE", Color3.fromRGB(255, 220, 140), Enum.Font.FredokaOne)
	local chim = box(parent, Vector3.new(2, 7, 2), cf * CFrame.new(5, 14.5, 8), Color3.fromRGB(120, 60, 50), Enum.Material.Brick)
	box(parent, Vector3.new(2.3, 0.5, 2.3), cf * CFrame.new(5, 18.1, 8), Color3.fromRGB(240, 246, 255), Enum.Material.Snow)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = Assets.id(Assets.Fx.Glow) or ""
	smoke.Color = ColorSequence.new(Color3.fromRGB(190, 196, 210))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new(2, 7)
	smoke.Lifetime = NumberRange.new(3, 5)
	smoke.Rate = 4
	smoke.Speed = NumberRange.new(2, 4)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.LightInfluence = 0.3
	smoke.Parent = chim
	-- lights along the eaves
	xmasStringLights(parent, at + Vector3.new(-8.6, 9.6, -0.3), at + Vector3.new(8.6, 9.6, -0.3), 26, 0.9)
	-- presents on the porch
	for i, spec in ipairs({ { -6.2, 1.2, 1.6 }, { -4.6, 1.0, 1.1 }, { 5.6, 1.4, 1.4 } }) do
		local s = spec[3]
		local col = ({ Color3.fromRGB(214, 36, 52), Color3.fromRGB(40, 140, 80), Color3.fromRGB(70, 140, 230) })[i]
		local pcf = cf * CFrame.new(spec[1], 0.8 + s / 2, -1.6) * CFrame.Angles(0, math.rad(i * 20), 0)
		box(parent, Vector3.new(s, s, s), pcf, col)
		box(parent, Vector3.new(s + 0.03, s + 0.03, s * 0.2), pcf, Color3.fromRGB(255, 206, 70), Enum.Material.Metal)
	end
end

local function buildChristmas()
	local H = HOME
	local d = Instance.new("Model")
	d.Name = "ChristmasEve"
	d.Parent = folder
	local trng = Random.new(11)
	local SNOW = Color3.fromRGB(236, 243, 252)
	-- the ground, the sky and the lid
	box(d, Vector3.new(330, 1, 230), CFrame.new(H + Vector3.new(0, -0.5, 60)), SNOW, Enum.Material.Snow)
	local wall = box(d, Vector3.new(340, 180, 1), CFrame.new(H + Vector3.new(0, 70, 170)), Color3.fromRGB(10, 16, 40))
	winterSky(wall)
	box(d, Vector3.new(340, 2, 240), CFrame.new(H + Vector3.new(0, 100, 50)), Color3.fromRGB(4, 6, 14))
	-- pines: two framing the shot, a ring round the clearing, then layers back into the snowfall
	snowyPine(d, H + Vector3.new(-13.5, 0, -0.5), 30)
	snowyPine(d, H + Vector3.new(17.5, 0, 1.5), 28)
	local function clearOf(x, z)
		local lodgeArea = x > -27 and x < -5 and z > 18 and z < 38
		local treeArea = x > 10 and x < 28 and z > 16 and z < 34
		local moonGap = x > -2 and x < 16 and z < 70
		return not (lodgeArea or treeArea or moonGap)
	end
	local placed = 0
	while placed < 16 do
		local x, z = -60 + trng:NextNumber() * 125, 26 + trng:NextNumber() * 40
		if clearOf(x, z) then
			snowyPine(d, H + Vector3.new(x, 0, z), 22 + trng:NextNumber() * 14)
			placed = placed + 1
		end
	end
	placed = 0
	while placed < 30 do
		local x, z = -150 + trng:NextNumber() * 300, 70 + trng:NextNumber() * 85
		if clearOf(x, z) then
			snowyPine(d, H + Vector3.new(x, 0, z), 34 + trng:NextNumber() * 22, true)
			placed = placed + 1
		end
	end
	-- a cold haze, thicker with distance
	for i, z in ipairs({ 42, 72, 104, 140 }) do
		local f = box(d, Vector3.new(340, 70, 0.2), CFrame.new(H + Vector3.new(0, 30, z)), Color3.fromRGB(150, 176, 226), Enum.Material.Neon)
		f.Transparency = 0.955 - i * 0.008
		f.CastShadow = false
	end
	-- the lodge
	lodge(d, H + Vector3.new(-16, 0, 22))
	-- the big tree: the menu's FX_Tree (its baubles and star), scaled up, more lights on it, gifts
	local fxm = ReplicatedStorage:FindFirstChild("FxMeshes")
	local tpl = fxm and fxm:FindFirstChild("FX_Tree", true)
	local TX, TZ, TH = 18.5, 24, 17
	if tpl and tpl:IsA("MeshPart") then
		local tree = tpl:Clone()
		tree.Size = tpl.Size * (TH / tpl.Size.Y)
		tree.CFrame = CFrame.new(H + Vector3.new(TX, TH / 2, TZ))
		tree.Anchored = true
		tree.CanCollide = false
		tree.Parent = d
		local k = TH / 13
		for _, rim in ipairs({ { 2.2, 3.75 }, { 4.7, 2.95 }, { 6.8, 2.25 }, { 8.65, 1.55 } }) do
			local y, r = rim[1] * k, rim[2] * k
			local n = math.floor(r * 3)
			for j = 0, n - 1 do
				local a = j / n * math.pi * 2
				local b = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.38, CFrame = CFrame.new(H + Vector3.new(TX + math.cos(a) * r, y - 0.2 * math.abs(math.sin(a * 3)), TZ + math.sin(a) * r)), Color = XMAS_LIGHTS[j % #XMAS_LIGHTS + 1], Material = Enum.Material.Neon, CastShadow = false }, d)
				if j % 8 == 0 then
					light(b, "PointLight", { Range = 9, Brightness = 0.5, Color = b.Color, Shadows = false })
				end
			end
		end
		local star = part({ Size = Vector3.one * 0.5, CFrame = CFrame.new(H + Vector3.new(TX, TH - 0.6, TZ)), Transparency = 1 }, d)
		local sl = light(star, "PointLight", { Range = 22, Brightness = 1.6, Color = Color3.fromRGB(255, 214, 120), Shadows = false })
		table.insert(roomState.flicker, { light = sl, base = 1.6, seed = trng:NextNumber() * 10 })
	end
	for i = 1, 8 do
		local a = (i / 8) * math.pi * 2 + 0.3
		local s = 1.1 + trng:NextNumber() * 1.1
		local col = ({ Color3.fromRGB(214, 36, 52), Color3.fromRGB(40, 140, 80), Color3.fromRGB(70, 140, 230), Color3.fromRGB(240, 240, 250) })[i % 4 + 1]
		local pcf = CFrame.new(H + Vector3.new(TX + math.cos(a) * 5.4, s / 2, TZ + math.sin(a) * 5.4)) * CFrame.Angles(0, trng:NextNumber() * 6.28, 0)
		box(d, Vector3.new(s, s, s), pcf, col)
		box(d, Vector3.new(s + 0.03, s + 0.03, s * 0.18), pcf, Color3.fromRGB(255, 206, 70), Enum.Material.Metal)
		box(d, Vector3.new(s * 0.18, s + 0.03, s + 0.03), pcf, Color3.fromRGB(255, 206, 70), Enum.Material.Metal)
	end
	-- the clearing: a snowman, the bench with a Santa hat and cocoa, the net behind you
	local sm = H + Vector3.new(9.5, 0, 9)
	for i, spec in ipairs({ { 2.6, 1.2 }, { 1.9, 3.2 }, { 1.4, 4.7 } }) do
		part({ Shape = Enum.PartType.Ball, Size = Vector3.one * spec[1], CFrame = CFrame.new(sm + Vector3.new(0, spec[2], 0)), Color = SNOW, Material = Enum.Material.Snow }, d)
	end
	for _, dx in ipairs({ -0.25, 0.25 }) do
		part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.18, CFrame = CFrame.new(sm + Vector3.new(dx, 4.9, -0.62)), Color = Color3.fromRGB(20, 20, 24) }, d)
	end
	box(d, Vector3.new(0.16, 0.16, 0.7), CFrame.new(sm + Vector3.new(0, 4.65, -0.9)), Color3.fromRGB(255, 120, 30))
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 1.5, 1.5), CFrame = CFrame.new(sm + Vector3.new(0, 4.05, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(214, 36, 52), Material = Enum.Material.Fabric }, d)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 1.5, 1.5), CFrame = CFrame.new(sm + Vector3.new(0, 5.4, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(24, 22, 26) }, d)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 0.95, 0.95), CFrame = CFrame.new(sm + Vector3.new(0, 5.9, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(24, 22, 26) }, d)
	for _, side in ipairs({ -1, 1 }) do
		local a, b = sm + Vector3.new(side * 0.8, 3.4, 0), sm + Vector3.new(side * 2.2, 4.4, 0)
		box(d, Vector3.new(0.14, 0.14, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), Color3.fromRGB(90, 58, 34), Enum.Material.Wood)
	end
	local logCF = CFrame.new(H + Vector3.new(-4.5, 0.7, 10.5)) * CFrame.Angles(0, math.rad(12), 0)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 1.4, 1.4), CFrame = logCF, Color = Color3.fromRGB(90, 60, 38), Material = Enum.Material.Wood }, d)
	box(d, Vector3.new(7, 0.25, 1.2), logCF * CFrame.new(0, 0.72, 0), SNOW, Enum.Material.Snow)
	-- the Santa hat on the bench, and two mugs of cocoa
	local hatAt = logCF * CFrame.new(1.6, 1.1, 0)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 1.3, 1.3), CFrame = hatAt * CFrame.Angles(0, 0, math.rad(90)), Color = SNOW, Material = Enum.Material.Fabric }, d)
	local hatCone = part({ Size = Vector3.new(1, 1.4, 1), CFrame = hatAt * CFrame.new(0.15, 0.85, 0) * CFrame.Angles(0, 0, math.rad(-20)), Color = Color3.fromRGB(214, 30, 44), Material = Enum.Material.Fabric }, d)
	local hm = Instance.new("SpecialMesh")
	hm.MeshType = Enum.MeshType.FileMesh
	hm.MeshId = "rbxassetid://1033714"
	hm.Scale = Vector3.new(1 / 1.7, 1.4 / 0.74, 1 / 1.7)
	hm.Parent = hatCone
	part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.4, CFrame = hatAt * CFrame.new(0.45, 1.55, 0), Color = SNOW }, d)
	for _, dx in ipairs({ -1.4, -0.6 }) do
		local mug = logCF * CFrame.new(dx, 1.15, 0)
		part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 0.5, 0.5), CFrame = mug * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(214, 36, 52) }, d)
		part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.42, 0.42), CFrame = mug * CFrame.new(0, 0.29, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(110, 60, 30) }, d)
	end
	for _, x in ipairs({ -7, 13 }) do
		box(d, Vector3.new(0.5, 8.5, 0.5), CFrame.new(H + Vector3.new(x, 4.25, 18)), Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
		box(d, Vector3.new(0.8, 0.4, 0.8), CFrame.new(H + Vector3.new(x, 8.6, 18)), SNOW, Enum.Material.Snow)
	end
	local cord = Color3.fromRGB(30, 28, 32)
	for k = 0, 4 do
		box(d, Vector3.new(20, 0.06, 0.06), CFrame.new(H + Vector3.new(3, 5.2 + k * 0.75, 18)), cord).CastShadow = false
	end
	for k = 0, 26 do
		box(d, Vector3.new(0.06, 3, 0.06), CFrame.new(H + Vector3.new(-6.6 + k * 0.75, 6.7, 18)), cord).CastShadow = false
	end
	box(d, Vector3.new(20, 0.35, 0.12), CFrame.new(H + Vector3.new(3, 8.3, 18)), Color3.fromRGB(240, 240, 236)).CastShadow = false
	xmasStringLights(d, H + Vector3.new(-11, 12.5, 15.5), H + Vector3.new(11, 11.5, 19), 22, 2.4)
	-- snowballs and drifts round the clearing
	for _ = 1, 12 do
		local x, z = -16 + trng:NextNumber() * 34, -4 + trng:NextNumber() * 20
		local s = 0.5 + trng:NextNumber() * 1.2
		part({ Shape = Enum.PartType.Ball, Size = Vector3.new(s * 2.2, s, s * 1.8), CFrame = CFrame.new(H + Vector3.new(x, 0, z)), Color = SNOW, Material = Enum.Material.Snow, CastShadow = false }, d)
	end
	-- snow falling over all of it
	local fall = box(d, Vector3.new(70, 0.2, 60), CFrame.new(H + Vector3.new(2, 32, 22)), Color3.new(1, 1, 1))
	fall.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Texture = Assets.id(Assets.Fx.Dot) or ""
	e.Color = ColorSequence.new(Color3.new(1, 1, 1))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.1), NumberSequenceKeypoint.new(0.9, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new(0.25)
	e.Lifetime = NumberRange.new(8, 12)
	e.Rate = 70
	e.Speed = NumberRange.new(3, 5)
	e.SpreadAngle = Vector2.new(15, 15)
	e.LightEmission = 0.5
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Parent = fall
	-- moonlight from behind and to the right, a cool fill on you, the lodge's warmth
	local moon = box(d, Vector3.one, CFrame.lookAt(H + Vector3.new(16, 40, 46), H + Vector3.new(2, 0, 8)), Color3.new(1, 1, 1))
	moon.Transparency = 1
	light(moon, "SpotLight", { Face = Enum.NormalId.Front, Range = 60, Angle = 55, Brightness = 2.2, Color = Color3.fromRGB(190, 210, 255), Shadows = true })
	local fill = box(d, Vector3.one, CFrame.new(H + Vector3.new(1, 8, -4)), Color3.new(1, 1, 1))
	fill.Transparency = 1
	light(fill, "PointLight", { Range = 24, Brightness = 0.6, Color = Color3.fromRGB(190, 205, 255), Shadows = false })
	return d
end

-- The Haunted Forest is only in the world while Home is on screen (the owner, 2026-10-21: "haunted
-- forest shows in the background of beach": Home sits along the court camera's line, and the
-- forest's back wall and lid are tall enough to rise over a court's horizon).
local function placeForest()
	if roomState.decor then
		roomState.decor.Parent = (current == "home") and folder or nil
	end
end

-- The room on show (Config.Rooms; Home's Decorate): the arena, or the Haunted Forest in its
-- place (the arena goes while the forest is up, and comes back after).
function SceneController.applyRoom()
	local key = SceneController.roomKey or Config.Rooms.Default
	if not homeBits.room or roomState.key == key then
		return
	end
	roomState.key = key
	if roomState.decor then
		roomState.decor:Destroy()
		roomState.decor = nil
	end
	roomState.flicker = {}
	-- (a room built in the arena's place: the Haunted Forest, the Neon Court)
	local build = (key == "Haunted" and buildForest) or (key == "Neon" and buildNeon) or (key == "Christmas" and buildChristmas) or nil
	homeBits.room.Parent = (not build) and folder or nil
	if build then
		roomState.decor = build()
		placeForest()
	end
	-- (each room has its own Home shot: glide to it if Home's is up)
	if current == "home" and SceneController.reshootHome then
		SceneController.reshootHome()
	end
	SceneController.refreshGrade()
end

-- The menus' room (Config.Rooms key; Home's Decorate), drawn when the arena is up.
function SceneController.setRoom(key)
	if SceneController.roomKey == key then
		return
	end
	SceneController.roomKey = key
	SceneController.applyRoom()
end

-- The colour grade for the scene shown: the Rush Arena's bright one, the Neon Court's cool night
-- one, the Haunted Forest's cold moonlit one, or the gym's warm one.
function SceneController.refreshGrade()
	if not grade then
		return
	end
	local forest = current == "home" and roomState.key == "Haunted"
	local neon = current == "home" and roomState.key == "Neon"
	local xmas = current == "home" and roomState.key == "Christmas"
	local pro = current == "home" and not forest and not neon and not xmas
	grade.TintColor = forest and Color3.fromRGB(214, 222, 255) or xmas and Color3.fromRGB(226, 236, 255) or neon and Color3.fromRGB(232, 238, 255) or pro and Color3.fromRGB(255, 234, 212) or Color3.fromRGB(255, 242, 226)
	grade.Brightness = forest and -0.06 or xmas and -0.02 or neon and -0.01 or pro and 0.03 or 0.02
	grade.Contrast = forest and 0.2 or xmas and 0.16 or neon and 0.16 or pro and 0.12 or 0.08
	grade.Saturation = forest and 0.06 or xmas and 0.12 or neon and 0.14 or pro and 0.14 or 0.08
end

local function updateRoom(now)
	for _, f in ipairs(roomState.flicker) do
		if f.light then
			local n = math.noise(now * 3.1, f.seed) * 0.5 + math.noise(now * 9, f.seed + 4) * 0.25
			f.light.Brightness = f.base * (0.85 + n)
			if f.flame then
				f.flame.Size = Vector3.new(0.22, 0.4 + n * 0.25, 0.22)
			end
		elseif f.anchor then
			f.anchor.Position = f.home + Vector3.new(0, math.sin(now * 1.3 + f.seed) * f.bob, math.cos(now * 0.7 + f.seed) * f.bob * 0.5)
		end
	end
end

------------------------------------------------------------------------------------------
-- gym: the recruit hall
------------------------------------------------------------------------------------------

-- The recruit cart (CART): an open wire basket on four casters, an orange rim, a push handle,
-- a few volleyballs in the bottom and, over it, the shaft of light the pulls fall down (hidden
-- until a recruit). Every rod lies along an axis, so each is one box between two corners.
local function buildCart(parent)
	local frame = Color3.fromRGB(34, 38, 56)
	local wire = Color3.fromRGB(198, 202, 212)
	local function rod(a, b, th, color, material)
		local d = b - a
		local size = Vector3.new(math.max(math.abs(d.X), th), math.max(math.abs(d.Y), th), math.max(math.abs(d.Z), th))
		return box(parent, size, CFrame.new(CART + (a + b) / 2), color, material or Enum.Material.Metal)
	end
	local X, Z, F, R = CART_HX, CART_HZ, CART_FLOOR, CART_RIM
	local function ring(y, th, color, material)
		rod(Vector3.new(-X, y, -Z), Vector3.new(X, y, -Z), th, color, material)
		rod(Vector3.new(-X, y, Z), Vector3.new(X, y, Z), th, color, material)
		rod(Vector3.new(-X, y, -Z), Vector3.new(-X, y, Z), th, color, material)
		rod(Vector3.new(X, y, -Z), Vector3.new(X, y, Z), th, color, material)
	end
	ring(R, 0.34, ORANGE, Enum.Material.SmoothPlastic)
	ring(F, 0.26, frame)
	ring((F + R) / 2, 0.14, frame)
	for _, y in ipairs({ F + 1, F + 3 }) do
		ring(y, 0.08, wire)
	end
	-- the corner posts down to the casters, and the rails under the basket
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			rod(Vector3.new(sx * X, 1.05, sz * Z), Vector3.new(sx * X, R, sz * Z), 0.34, frame)
			local at = CART + Vector3.new(sx * (X - 0.15), 0, sz * (Z - 0.15))
			box(parent, Vector3.new(0.34, 0.5, 0.34), CFrame.new(at + Vector3.new(0, 0.95, 0)), frame, Enum.Material.Metal)
			part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.42, 0.9, 0.9), CFrame = CFrame.new(at + Vector3.new(0, 0.45, 0)), Color = Color3.fromRGB(30, 30, 34) }, parent)
		end
		rod(Vector3.new(-X, 1.05, sx * Z), Vector3.new(X, 1.05, sx * Z), 0.22, frame)
	end
	-- the wire walls and floor
	local nx = math.floor(2 * X / 0.62)
	for i = 1, nx - 1 do
		local x = -X + i * 2 * X / nx
		rod(Vector3.new(x, F, -Z), Vector3.new(x, R, -Z), 0.09, wire)
		rod(Vector3.new(x, F, Z), Vector3.new(x, R, Z), 0.09, wire)
		rod(Vector3.new(x, F, -Z), Vector3.new(x, F, Z), 0.09, wire)
	end
	local nz = math.floor(2 * Z / 0.62)
	for i = 1, nz - 1 do
		local z = -Z + i * 2 * Z / nz
		rod(Vector3.new(-X, F, z), Vector3.new(-X, R, z), 0.09, wire)
		rod(Vector3.new(X, F, z), Vector3.new(X, R, z), 0.09, wire)
		rod(Vector3.new(-X, F, z), Vector3.new(X, F, z), 0.09, wire)
	end
	box(parent, Vector3.new(2 * X, 0.08, 2 * Z), CFrame.new(CART + Vector3.new(0, F - 0.12, 0)), NIGHT, Enum.Material.Fabric)
	-- the push handle at the right-hand end (the screen's right is -X)
	for _, sz in ipairs({ -1.5, 1.5 }) do
		rod(Vector3.new(-X, R, sz), Vector3.new(-X, R + 0.9, sz), 0.2, frame)
		rod(Vector3.new(-X, R + 0.9, sz), Vector3.new(-X - 1, R + 0.9, sz), 0.2, frame)
	end
	rod(Vector3.new(-X - 1, R + 0.9, -1.6), Vector3.new(-X - 1, R + 0.9, 1.6), 0.3, Color3.fromRGB(26, 26, 30), Enum.Material.Fabric)
	-- its name on the front, toward the camera
	local plate = box(parent, Vector3.new(4.4, 0.95, 0.12), CFrame.new(CART + Vector3.new(0, (F + R) / 2 + 0.75, -Z - 0.12)), NIGHT, Enum.Material.SmoothPlastic)
	surfaceText(plate, Enum.NormalId.Front, "VOLLEYBALL RUSH", ORANGE, Enum.Font.FredokaOne)
	-- a few balls already in it
	for _, p in ipairs({ { -3.2, -1.5 }, { -1.1, -1.6 }, { 1.0, -1.4 }, { 3.1, -1.5 }, { -2.2, 1.4 }, { 0.1, 1.5 }, { 2.3, 1.4 } }) do
		makeBall(parent, 1, CART + Vector3.new(p[1], F + 1, p[2]), true)
	end
	-- the shaft of light from the roof (shown while the pulls fall: beamFx)
	local up = CFrame.new(CART + Vector3.new(0, R + 23, 0)) * CFrame.Angles(0, 0, math.rad(90))
	cartBeam = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(46, 4.5, 4.5), CFrame = up, Color = Color3.fromRGB(255, 232, 190), Material = Enum.Material.Neon, Transparency = 1, CastShadow = false }, parent)
	cartHalo = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(46, 10, 10), CFrame = up, Color = Color3.fromRGB(255, 232, 190), Material = Enum.Material.Neon, Transparency = 1, CastShadow = false }, parent)
end

-- The recruit hall's furniture, into gymProps: the recruit cart (buildCart) on the court and the
-- Toolbox ball rack beside the stage, else a built stand-in for it. Runs again whenever a Toolbox
-- model lands.
local function furnishGym()
	if not gymProps then
		return
	end
	gymProps:ClearAllChildren()
	buildCart(gymProps)
	local at = CFrame.new(GYM + Vector3.new(30, 0, 76)) * CFrame.Angles(0, math.rad(25), 0)
	local rack = toolboxModel("BallCart")
	if rack then
		rack.Parent = gymProps
		local size = standProp(rack, at, Vector3.new(10, 0, 0))
		stockWithBalls(rack, size.Y * 0.15)
		return
	end
	local body = box(gymProps, Vector3.new(9, 5, 6), at * CFrame.new(0, 6, 0), Color3.fromRGB(34, 74, 190), Enum.Material.Fabric)
	surfaceText(body, Enum.NormalId.Front, "VOLLEYBALL RUSH", Color3.fromRGB(245, 245, 250), Enum.Font.FredokaOne)
	box(gymProps, Vector3.new(9.2, 0.4, 6.2), at * CFrame.new(0, 8.6, 0), Color3.fromRGB(24, 54, 150), Enum.Material.Fabric)
	for _, dx in ipairs({ -4.2, 4.2 }) do
		for _, dz in ipairs({ -2.7, 2.7 }) do
			box(gymProps, Vector3.new(0.3, 3.5, 0.3), at * CFrame.new(dx, 1.9, dz), Color3.fromRGB(190, 194, 200), Enum.Material.Metal)
			part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 0.8, 0.8), CFrame = at * CFrame.new(dx, 0.4, dz), Color = Color3.fromRGB(40, 40, 44) }, gymProps)
		end
	end
end

local function buildGym()
	if gymBuilt then
		return
	end
	gymBuilt = true
	local hall = Instance.new("Model")
	hall.Name = "RecruitGym"
	hall.Parent = folder
	local G = GYM
	local floorWood = Color3.fromRGB(206, 150, 96)
	local panel = Color3.fromRGB(168, 116, 72)
	local cream = Color3.fromRGB(226, 204, 168)
	local timber = Color3.fromRGB(74, 50, 36)
	local floor = box(hall, Vector3.new(104, 1, 150), CFrame.new(G + Vector3.new(0, -0.5, 20)), floorWood, Enum.Material.WoodPlanks)
	floor.Reflectance = 0.08
	-- court lines
	local lineC = Color3.fromRGB(246, 242, 232)
	for _, z in ipairs({ -30, 30 }) do
		box(hall, Vector3.new(34, 0.05, 0.4), CFrame.new(G + Vector3.new(0, 0.03, z + 20)), lineC)
	end
	for _, x in ipairs({ -17, 17 }) do
		box(hall, Vector3.new(0.4, 0.05, 60), CFrame.new(G + Vector3.new(x, 0.03, 20)), lineC)
	end
	box(hall, Vector3.new(34, 0.05, 0.4), CFrame.new(G + Vector3.new(0, 0.03, 20)), lineC)

	-- walls: wood panelling below, cream above, tall windows
	for _, sx in ipairs({ -1, 1 }) do
		box(hall, Vector3.new(1, 9, 150), CFrame.new(G + Vector3.new(sx * 52, 4.5, 20)), panel, Enum.Material.WoodPlanks)
		-- (up to 41, past where the vault starts at 37: the roof once showed the sky along its foot)
		box(hall, Vector3.new(1, 32, 150), CFrame.new(G + Vector3.new(sx * 52, 25, 20)), cream)
		for i = 0, 4 do
			local z = -30 + i * 24
			local w = box(hall, Vector3.new(0.2, 12, 14), CFrame.new(G + Vector3.new(sx * 51.4, 21, z)), Color3.fromRGB(255, 246, 220), Enum.Material.Neon)
			if sx < 0 then
				light(w, "SurfaceLight", { Face = Enum.NormalId.Right, Range = 50, Angle = 60, Brightness = 1.6, Color = Color3.fromRGB(255, 226, 170), Shadows = true })
			end
			for _, dz in ipairs({ -7, 0, 7 }) do
				box(hall, Vector3.new(0.5, 12.6, 0.5), CFrame.new(G + Vector3.new(sx * 51.2, 21, z + dz)), Color3.fromRGB(240, 236, 226))
			end
			box(hall, Vector3.new(0.5, 0.5, 14.6), CFrame.new(G + Vector3.new(sx * 51.2, 21, z)), Color3.fromRGB(240, 236, 226))
			if sx < 0 then
				-- a warm shaft of sunlight across the floor
				local shaft = box(hall, Vector3.new(0.1, 40, 11), CFrame.new(G + Vector3.new(-28, 12, z + 6)) * CFrame.Angles(0, 0, math.rad(-52)), Color3.fromRGB(255, 226, 170), Enum.Material.Neon)
				shaft.Transparency = 0.9
				shaft.CastShadow = false
			end
		end
	end
	-- the end walls rise past the vault's ridge (53), so no sky shows over them
	box(hall, Vector3.new(106, 58, 1), CFrame.new(G + Vector3.new(0, 29, -56)), cream)

	-- the stage and its curtain
	local S = G + Vector3.new(0, 0, 90)
	box(hall, Vector3.new(106, 58, 1), CFrame.new(S + Vector3.new(0, 29, 4)), cream)
	box(hall, Vector3.new(50, 5, 12), CFrame.new(S + Vector3.new(0, 2.5, -3)), Color3.fromRGB(176, 126, 80), Enum.Material.WoodPlanks)
	box(hall, Vector3.new(50, 0.6, 0.4), CFrame.new(S + Vector3.new(0, 5, -9)), Color3.fromRGB(120, 84, 56))
	box(hall, Vector3.new(40, 20, 1), CFrame.new(S + Vector3.new(0, 15, 2.5)), Color3.fromRGB(128, 24, 30), Enum.Material.Fabric)
	box(hall, Vector3.new(46, 3.4, 1.6), CFrame.new(S + Vector3.new(0, 25.5, 2)), Color3.fromRGB(96, 18, 24), Enum.Material.Fabric)
	box(hall, Vector3.new(50, 3, 1.4), CFrame.new(S + Vector3.new(0, 28.5, 3)), panel, Enum.Material.WoodPlanks)
	for _, x in ipairs({ -30, 30 }) do
		box(hall, Vector3.new(5, 3, 0.4), CFrame.new(S + Vector3.new(x, 20, 3.3)), Color3.fromRGB(244, 240, 230))
	end

	-- vaulted ceiling: timber arches across the hall and panels between them
	local seg = 14
	local function archPoint(i)
		local a = math.pi * i / seg
		return Vector3.new(-52 * math.cos(a), 37 + 15 * math.sin(a), 0)
	end
	for k = 0, 7 do
		local z = -48 + k * 19
		for i = 0, seg - 1 do
			local p1, p2 = archPoint(i), archPoint(i + 1)
			local mid = (p1 + p2) / 2
			local len = (p2 - p1).Magnitude
			box(hall, Vector3.new(len + 0.4, 1.6, 1.4), CFrame.lookAt(G + mid + Vector3.new(0, 0, z), G + p2 + Vector3.new(0, 0, z)) * CFrame.Angles(0, math.rad(90), 0), timber, Enum.Material.Wood)
		end
	end
	for i = 0, seg - 1 do
		local p1, p2 = archPoint(i), archPoint(i + 1)
		local mid = (p1 + p2) / 2
		local len = (p2 - p1).Magnitude
		local panelPart = box(hall, Vector3.new(len + 0.3, 0.6, 150), CFrame.lookAt(G + mid + Vector3.new(0, 1, 20), G + p2 + Vector3.new(0, 1, 20)) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(116, 90, 72), Enum.Material.WoodPlanks)
		if i == seg / 2 - 1 or i == seg / 2 then
			panelPart.Color = Color3.fromRGB(150, 128, 108)
		end
	end
	-- lights hung under the ridge
	for k = 0, 5 do
		local lamp = box(hall, Vector3.new(3, 0.4, 3), CFrame.new(G + Vector3.new(0, 44, -40 + k * 24)), Color3.fromRGB(255, 244, 220), Enum.Material.Neon)
		light(lamp, "PointLight", { Range = 50, Brightness = 1.2, Color = Color3.fromRGB(255, 228, 190), Shadows = false })
	end

	-- the ball cart (furnishGym)
	gymProps = Instance.new("Model")
	gymProps.Name = "Props"
	gymProps.Parent = hall
	furnishGym()
end

-- Toolbox models can land after the sets are built (ToolboxService loads ids when the server
-- starts): refurnish the built sets when the Models folder changes.
local function watchToolbox()
	task.spawn(function()
		local root = ReplicatedStorage:WaitForChild("ToolboxAssets", 30)
		local models = root and root:WaitForChild("Models", 10)
		if not models then
			return
		end
		local queued = false
		local function refurnish()
			if queued then
				return
			end
			queued = true
			task.defer(function()
				queued = false
				furnishHome()
				furnishGym()
			end)
		end
		models.ChildAdded:Connect(refurnish)
		models.ChildRemoved:Connect(refurnish)
	end)
end

------------------------------------------------------------------------------------------
-- avatars
------------------------------------------------------------------------------------------

-- A static, posable copy of your avatar (nil until your character has loaded).
function SceneController.cloneAvatar(silhouette)
	local char = player.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local was = char.Archivable
	char.Archivable = true
	local ok, clone = pcall(function()
		return char:Clone()
	end)
	char.Archivable = was
	if not ok or not clone then
		return nil
	end
	clone.Name = "Avatar"
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("ForceField") or d:IsA("BillboardGui") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("Highlight") or d:IsA("Attachment") and d.Name == "SpikeRushHang" then
			d:Destroy()
		end
	end
	if silhouette then
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Color = Color3.fromRGB(14, 14, 18)
				d.Material = Enum.Material.SmoothPlastic
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
			elseif d:IsA("Decal") or d:IsA("Texture") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") or d:IsA("SurfaceAppearance") then
				d:Destroy()
			elseif d:IsA("SpecialMesh") then
				d.TextureId = ""
			end
		end
	end
	local rig = mods.AnimationController.rig(clone)
	return rig
end

local function groundOffset(rig)
	local hum = rig.model:FindFirstChildOfClass("Humanoid")
	return (hum and hum.HipHeight or 2) + rig.root.Size.Y / 2
end

local function placeRig(rig, pose, pos, yaw)
	local AC = mods.AnimationController
	AC.poseModel(rig, AC.poseJoints(pose), CFrame.new(pos + Vector3.new(0, groundOffset(rig), 0)) * CFrame.Angles(0, math.rad(yaw or 0), 0))
end

-- The posed copy of your avatar the menus stand beside (nil before it's built): the Style tab's preview
-- hides it while it shows the character instead.
function SceneController.homeAvatar()
	return homeRig and homeRig.model or nil
end

function SceneController.refreshHomeAvatar()
	if homeRig then
		homeRig.model:Destroy()
		homeRig = nil
	end
	if not homeBuilt then
		return
	end
	homeRig = SceneController.cloneAvatar(false)
	if homeRig then
		homeRig.model.Parent = folder
		placeRig(homeRig, "ShowCool", HOME + Vector3.new(2.6, 0, 7), 196)
		if SceneController.homeProp and mods.Skins then
			mods.Skins.prop(homeRig.model, SceneController.homeProp)
		end
	end
end

-- What your avatar in the menu room wears: a skin's piece ("Reaper": the scythe, "FallenAngel":
-- the wing; on that character's page with the skin on, or the one you play) or nil.
function SceneController.setHomeProp(kind)
	if SceneController.homeProp == kind then
		return
	end
	SceneController.homeProp = kind
	if homeRig and mods.Skins then
		mods.Skins.prop(homeRig.model, kind)
	end
end

-- The recruit hall shows three silhouettes of your avatar (the players you could recruit).
function SceneController.refreshShowcase()
	for _, r in ipairs(showcase) do
		r.model:Destroy()
	end
	showcase = {}
	if not gymBuilt then
		return
	end
	local spots = {
		{ pose = "ShowIdle", pos = GYM + Vector3.new(6.5, 0, -12), yaw = 200 },
		{ pose = "ShowCool", pos = GYM + Vector3.new(11, 0, -9.5), yaw = 186 },
		{ pose = "ShowReady", pos = GYM + Vector3.new(15.5, 0, -12.5), yaw = 170 },
	}
	for _, s in ipairs(spots) do
		local rig = SceneController.cloneAvatar(true)
		if rig then
			rig.model.Parent = folder
			local hl = Instance.new("Highlight")
			hl.FillTransparency = 1
			hl.OutlineColor = Color3.fromRGB(255, 236, 190)
			hl.OutlineTransparency = 0.15
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Parent = rig.model
			placeRig(rig, s.pose, s.pos, s.yaw)
			if practice then
				rig.model.Parent = nil -- the Locker preview is using the hall
			end
			table.insert(showcase, rig)
		end
	end
end

------------------------------------------------------------------------------------------
-- camera shots
------------------------------------------------------------------------------------------

local SHOTS = {
	home = { from = HOME + Vector3.new(0.4, 4.2, -8.5), to = HOME + Vector3.new(2.2, 3.7, 7), fov = 42 },
	-- the Players screens: the same room, turned so your avatar stands in the left third
	roster = { from = HOME + Vector3.new(-1.6, 4.2, -8.5), to = HOME + Vector3.new(-1.2, 3.7, 7), fov = 42 },
	recruit = { from = GYM + Vector3.new(1, 5.2, -30), to = GYM + Vector3.new(9.5, 4.8, -11), fov = 40 },
	-- the recruit's drop: up the shaft of light over the cart, then down into the cart
	cartSky = { from = CART + Vector3.new(0, 4, -20), to = CART + Vector3.new(0, 30, 2), fov = 64 },
	cart = { from = CART + Vector3.new(0, 10.5, -17.5), to = CART + Vector3.new(0, 4.2, 0), fov = 54 },
	lineup = { from = GYM + Vector3.new(0, 9.5, 12), to = GYM + Vector3.new(0, 18, 88), fov = 58 },
	-- the Locker's practice spike, side on like the match camera, wide enough that the spiker and
	-- the score effect where the ball lands both play left of the Locker's panel (the owner: "have
	-- the angle a bit moved over... i cant see it too well")
	practice = { from = GYM + Vector3.new(-42, 10, 19), to = GYM + Vector3.new(0, 7, 19), fov = 46 },
	-- Home in the Rush Arena, wider (the owner: "i do kind of want a more zoomed out look on the
	-- real court"): a little higher and further, a wide lens, you centre-right, the hall around you
	homeWide = { from = HOME + Vector3.new(-0.5, 4.2, -6), to = HOME + Vector3.new(6.8, 5, 14), fov = 62, focus = 13.4, blur = 0.12 },
	-- story mode's backdrops (StoryDialogue): the school gym down its length toward the stage,
	-- and the arena past where your avatar stands, both left soft behind the faces
	storyGym = { from = GYM + Vector3.new(-16, 5, -18), to = GYM + Vector3.new(22, 8, 70), fov = 50 },
	storyArena = { from = HOME + Vector3.new(-6, 5, 12), to = HOME + Vector3.new(8, 7, 60), fov = 55 },
}
local lastShot = nil

-- Home's shot for the room up: the Rush Arena's wide one, else the close one.
local function homeShot()
	if roomState.key == "Haunted" or roomState.key == "Neon" or roomState.key == "Christmas" then
		return "home"
	end
	return "homeWide"
end

local function shotCF(name)
	if name == "home" then
		name = homeShot()
	end
	local s = SHOTS[name]
	return CFrame.lookAt(s.from, s.to), s.fov
end

-- Cut (duration 0) or glide to a named shot.
function SceneController.shot(name, duration)
	lastShot = name
	local cf, fov = shotCF(name)
	if not duration or duration <= 0 or not camCF then
		camCF, camFov = cf, fov
		shotFrom = nil
		return
	end
	shotFrom = { cf = camCF, fov = camFov }
	shotTo = { cf = cf, fov = fov }
	shotT0 = os.clock()
	shotDur = duration
end

-- Home's shot again for the room now up, when Home's is the shot (each room has its own).
function SceneController.reshootHome()
	if lastShot == "home" then
		SceneController.shot("home", 0.5)
		local s = SHOTS[homeShot()]
		dof.FocusDistance = s.focus or 16
		dof.FarIntensity = s.blur or 0.35
	end
end

-- Show a scene ("home" or "gym") or nil to hand the camera back to the game.
function SceneController.show(name)
	if name == current then
		return
	end
	current = name
	if name == "home" then
		buildHome()
		if not homeRig then
			SceneController.refreshHomeAvatar()
		end
		SceneController.shot("home")
		dof.FocusDistance = SHOTS[homeShot()].focus or 16
		dof.FarIntensity = SHOTS[homeShot()].blur or 0.35
		dof.InFocusRadius = 6
	elseif name == "gym" then
		buildGym()
		if #showcase == 0 then
			SceneController.refreshShowcase()
		end
		SceneController.shot("recruit")
		dof.FocusDistance = 22
		dof.FarIntensity = 0.35
		dof.InFocusRadius = 12
	end
	grade.Enabled = name ~= nil
	dof.Enabled = name ~= nil
	-- (no menu room showing, a match on: the rooms leave the world, so no court's sky shows them;
	-- the haze hid them only on some courts: the owner, 2026-11-18, "recruit thing in the background
	-- again, also same with beach")
	if folder then
		folder.Parent = name ~= nil and workspace or nil
	end
	placeForest()
	SceneController.refreshGrade()
end

function SceneController.active()
	return current
end

-- Story mode's scenes use the room as a backdrop (StoryDialogue): on, the lens goes soft past
-- arm's length; off, the scene showing gets its own shot and focus back.
function SceneController.storyStage(on)
	if on then
		SceneController.story = true
		dof.FocusDistance = 5
		dof.InFocusRadius = 5
		dof.FarIntensity = 0.42
	elseif SceneController.story then
		SceneController.story = nil
		local was = current
		if was then
			current = nil
			SceneController.show(was)
		end
	end
end

------------------------------------------------------------------------------------------
-- the recruit sequence's 3D part
------------------------------------------------------------------------------------------

local function glowBall(model, color, strength)
	local core = model.PrimaryPart
	local hl = Instance.new("Highlight")
	hl.FillColor = color
	hl.FillTransparency = 1 - 0.55 * strength
	hl.OutlineColor = color
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = model
	local pl = light(core, "PointLight", { Range = 10 + 8 * strength, Brightness = 2 + 3 * strength, Color = color, Shadows = false })
	if strength > 1 then
		-- a Mythic: the glow throbs
		local pulse = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		hl.FillTransparency = 0.15
		TweenService:Create(hl, pulse, { FillTransparency = 0.6 }):Play()
		if pl then
			TweenService:Create(pl, pulse, { Brightness = 1.5 }):Play()
		end
	end
	if strength > 0.7 then
		local att = Instance.new("Attachment")
		att.Parent = core
		local sp = Instance.new("ParticleEmitter")
		sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sp.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
		sp.LightEmission = 1
		sp.Rate = strength > 1 and 55 or 30
		sp.Lifetime = NumberRange.new(0.4, 0.8)
		sp.Speed = NumberRange.new(1, 3)
		sp.SpreadAngle = Vector2.new(180, 180)
		sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
		sp.Parent = att
	end
end

function SceneController.clearBalls()
	for _, m in ipairs(balls) do
		m:Destroy()
	end
	balls = {}
	for _, d in ipairs(dropping) do
		d.model:Destroy()
	end
	dropping = {}
	rising = {}
	beamFx = nil
	if cartBeam then
		cartBeam.Transparency = 1
		cartHalo.Transparency = 1
	end
end

-- A comet's tail on a falling pull, in its colour (off until it starts to fall).
local function cometTrail(m, color)
	local core = m.PrimaryPart
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-0.7, 0, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0.7, 0, 0)
	a1.Parent = core
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.FaceCamera = true
	t.Lifetime = 0.22
	t.LightEmission = 1
	t.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	t.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
	t.Enabled = false
	t.Parent = core
	return t
end

-- Where each of n pulls comes to rest in the cart: a row of up to five on the cart's own balls,
-- the rest in a row behind, a little higher, so the heap tops the rim.
local function cartSlots(n)
	local out = {}
	for i = 1, n do
		local row = math.floor((i - 1) / 5)
		local inRow = row == 0 and math.min(n, 5) or (n - 5)
		local k = (i - 1) % 5
		local x = (k - (inRow - 1) / 2) * 1.95 + rng:NextNumber(-0.15, 0.15)
		local z = (n <= 5 and 0 or (row == 0 and -1.05 or 1.05)) + rng:NextNumber(-0.15, 0.15)
		out[i] = CART + Vector3.new(x, CART_FLOOR + (row == 0 and 2.5 or 3), z)
	end
	return out
end

local DROP_HEIGHT, DROP_FALL, DROP_GAP, DROP_PAUSE = 32, 0.72, 0.1, 0.35

-- The pulls fall out of the sky into the recruit cart (the owner, 2026-10-30: "maybe we can do a
-- ball cart and the balls fall from the sky inside of it"): down the shaft of light one after
-- another, the rarest last (after a beat when it's a Legendary or better), each a comet in its
-- rarity's colour that lands on the heap with a bump; a rare one lands with a burst and a jolt.
-- colors[i] = rarity colour, strength[i] = how much it glows. Returns how long the drop takes.
function SceneController.dropBalls(colors, strength)
	SceneController.clearBalls()
	local n = #colors
	local order = {}
	for i = 1, n do
		order[i] = i
	end
	table.sort(order, function(a, b)
		if strength[a] ~= strength[b] then
			return strength[a] < strength[b]
		end
		return a < b
	end)
	local slots = cartSlots(n)
	local now = os.clock()
	local last, best = 0, 0
	for p, i in ipairs(order) do
		local delay = 0.25 + (p - 1) * DROP_GAP
		if p == n and n > 1 and strength[i] >= 1 then
			delay = delay + DROP_PAUSE
		end
		local to = slots[p]
		local from = to + Vector3.new(rng:NextNumber(-1.5, 1.5), DROP_HEIGHT, rng:NextNumber(-1.5, 1.5))
		local m = makeBall(folder, 1, CART - Vector3.new(0, 400, 0))
		glowBall(m, colors[i], strength[i])
		-- (ten lights in a heap on the floor wash the shot out: dimmed in the cart, back up in the line)
		local pl = m.PrimaryPart:FindFirstChildOfClass("PointLight")
		local lit = pl and pl.Brightness
		if pl and strength[i] <= 1 then
			pl.Brightness = lit * 0.3
		end
		dropping[i] = {
			model = m,
			light = pl,
			lit = lit,
			trail = cometTrail(m, colors[i]),
			from = from,
			to = to,
			t0 = now,
			delay = delay,
			axis = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-1, 1)).Unit,
			strength = strength[i],
			color = colors[i],
		}
		last = math.max(last, delay + DROP_FALL)
		best = math.max(best, strength[i])
	end
	beamFx = { t0 = now, t1 = now + last + 0.6, color = best >= 1 and colors[order[n]] or Color3.fromRGB(255, 232, 190) }
	return last + 0.45
end

-- A pull lands in the cart: a bump, a puff, and for a rare one a ring, a burst and a jolt.
local function landed(d)
	if mods and mods.AudioController then
		mods.AudioController.play("Bump", { volume = 0.25, minGap = 0.04 })
	end
	Fx.play("Dust", d.to - Vector3.new(0, 0.6, 0), { scale = 0.35 })
	if d.strength >= 0.65 then
		Fx.play("Ring", d.to, { color = d.color, scale = 0.55 })
	end
	if d.strength >= 1 then
		Fx.play("Burst", d.to, { color = d.color, scale = 0.9 })
		Fx.play("Sparks", d.to, { color = d.color, n = 14, scale = 0.8 })
		local now = os.clock()
		shake.t0, shake.t1, shake.amp = now, now + 0.35, d.strength > 1 and 0.45 or 0.3
	end
end

-- The pulls lined up over the stage, each glowing in its rarity colour. After dropBalls, with
-- `rise` (seconds), they lift out of the cart and arc up to the line, growing as they go;
-- otherwise (or after a skip) they're simply there.
function SceneController.lineUp(colors, strength, rise)
	local n = #colors
	local spacing = n > 1 and math.min(4.2, 38 / (n - 1)) or 0
	local from = {}
	if rise and rise > 0 then
		for i = 1, n do
			local d = dropping[i]
			if not d or not d.model.Parent then
				from = nil
				break
			end
			from[i] = d
		end
	else
		from = nil
	end
	if not from then
		SceneController.clearBalls()
	end
	local now = os.clock()
	dropping = {}
	rising = {}
	for i = 1, n do
		local to = GYM + Vector3.new((i - (n + 1) / 2) * spacing, 30, 84)
		local m
		if from then
			local d = from[i]
			m = d.model
			d.trail.Enabled = false
			if d.light and d.strength <= 1 then
				d.light.Brightness = d.lit
			end
			table.insert(rising, { model = m, from = m:GetPivot().Position, to = to, t0 = now, delay = (i - 1) * 0.035, dur = rise, base = m:GetScale() })
		else
			m = makeBall(folder, 1.35, to)
			glowBall(m, colors[i], strength[i])
		end
		table.insert(balls, m)
	end
	return balls
end

-- A ball bursts (it's been opened): a hit star, a ring and sparks in its colour.
function SceneController.popBall(i, color)
	local m = balls[i]
	if not m or not m.Parent then
		return
	end
	local pos = m.PrimaryPart.Position
	m:Destroy()
	Fx.play("Burst", pos, { color = color, scale = 0.8 })
	Fx.play("Ring", pos, { color = color, scale = 0.9 })
	Fx.play("Sparks", pos, { color = color, n = 10, scale = 0.8 })
end

------------------------------------------------------------------------------------------
-- the Locker's practice spike
------------------------------------------------------------------------------------------

local PRACTICE = GYM + Vector3.new(0, 0, 16)
local LOOP = 3.1 -- seconds per spike
local TAKEOFF, AIR, CONTACT = 0.35, 1.15, 0.92
local LAND = PRACTICE + Vector3.new(0, 1.2, -20)

local function fadeSeq(from)
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(1, 1) })
end

local function emitter(parent, texture)
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Lifetime = NumberRange.new(0.25, 0.55)
	e.Speed = NumberRange.new(0.5, 2.5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Enabled = false
	e.Parent = parent
	return e
end

-- A ball dressed like a match ball's attack: a wide ribbon, a white core, sparkles, a flame
-- aura and a light.
local function practiceBall()
	local m = makeBall(folder, 1.15, PRACTICE + Vector3.new(0, -60, 0))
	local core = m.PrimaryPart
	local function ribbon(width, x)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(x, width / 2, 0)
		a0.Parent = core
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(x, -width / 2, 0)
		a1.Parent = core
		local t = Instance.new("Trail")
		t.Attachment0 = a0
		t.Attachment1 = a1
		t.FaceCamera = false
		t.LightInfluence = 0
		t.MinLength = 0.02
		t.Enabled = false
		t.Parent = core
		return t
	end
	local b = { model = m, core = core, bolts = {} }
	b.trail = ribbon(3.4, 0)
	b.coreTrail = ribbon(1, -0.05)
	b.coreTrail.Color = ColorSequence.new(Color3.new(1, 1, 1))
	b.coreTrail.Transparency = fadeSeq(0.1)
	b.coreTrail.LightEmission = 1
	local att = Instance.new("Attachment")
	att.Parent = core
	b.att = att
	b.kits = {}
	b.sparkles = emitter(att, Assets.id(Assets.Fx.Glint) or "")
	b.sparkles.RotSpeed = NumberRange.new(-180, 180)
	b.sparkles.Transparency = fadeSeq(0)
	b.aura = emitter(att, Assets.id(Assets.Fx.FireWhite) or "")
	b.aura.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	b.aura.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	b.aura.Lifetime = NumberRange.new(0.18, 0.32)
	b.aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.8), NumberSequenceKeypoint.new(1, 0) })
	b.aura.Transparency = fadeSeq(0.2)
	b.glow = light(core, "PointLight", { Range = 14, Brightness = 0, Shadows = false })
	return b
end

-- The same looks the match ball gives an attack (BallRenderer), from the previewed unlocks.
-- Dress a ball model in a skin (BallSkins), anchored where its core is; the classic look is the
-- one makeBall gave it, hidden while a skin is on. `owner` is whose head Big Head copies.
local function skinBall(b, key, owner)
	if b.skinKey == key and key ~= "BigHead" then
		return
	end
	b.skinKey = key
	if b.skin then
		b.skin:Destroy()
		b.skin = nil
	end
	local skin = key and key ~= "Classic" and BallSkins.build(key, b.core.Size.X / 2, owner) or nil
	for _, c in ipairs(b.model:GetChildren()) do
		if c:GetAttribute("BallLook") then
			for _, d in ipairs(c:IsA("Model") and c:GetDescendants() or { c }) do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = skin and 1 or 0
				end
			end
		end
	end
	if skin then
		for _, d in ipairs(skin:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		skin:PivotTo(b.core.CFrame)
		skin.Parent = b.model
		b.skin = skin
	end
end

local function styleBall(b, colorKey, trailKey)
	local colorItem = Spins.resolve("Color", colorKey)
	local tint = Spins.tint(colorItem)
	b.tint = tint
	b.prism = colorItem and colorItem.Key == "Prism"
	local accent = tint or Color3.fromRGB(255, 90, 110)
	b.trail.Color = Spins.tintSequence(colorItem) or ColorSequence.new(Color3.fromRGB(255, 40, 140), Color3.fromRGB(255, 90, 70))
	b.trail.Transparency = fadeSeq(0.12)
	b.trail.Lifetime = 0.6
	b.trail.LightEmission = (colorItem and colorItem.Emission) or 0.9
	b.trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.6) })
	b.dark = colorItem ~= nil and colorItem.Emission ~= nil -- (no white core inside a black trail)
	b.coreTrail.Enabled = not b.dark
	if colorItem and colorItem.Emission then
		b.trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 1) })
		b.trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0.05) })
	end
	b.coreTrail.Lifetime = 0.3
	b.sparkleOn = true
	b.sparkles.Rate = 80
	b.sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 1.8), NumberSequenceKeypoint.new(1, 0) })
	b.sparkles.Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.6))
	b.auraOn = false
	b.glow.Color = accent
	if b.kit then
		b.kit.set(false)
	end
	b.kit = nil
	-- a solid trail (Rainbow, Bat Swarm) is the ribbon in its own colours; one with a kit of its own
	-- (Bat Swarm's bats) rides it as in a match (BallRenderer); it was dropped here, so the Locker
	-- showed Bat Swarm as a colour (the owner: "it only is a color right now")
	local trailItem = Spins.resolve("Trail", trailKey)
	local solid, emission = Spins.solidTrail(trailItem)
	b.bats = trailItem ~= nil and trailItem.Key == "Bats"
	if b.bats and not b.batRing then
		b.batRing = Fx.batRing(b.core)
	end
	if solid then
		b.trail.Color = solid
		b.trail.LightEmission = emission
		b.trail.Lifetime = 0.75
		b.prism = false
		-- (its sparkles and light in its own colours, as in a match: BallRenderer)
		accent = trailItem.Solid[#trailItem.Solid]
		b.sparkles.Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.4), accent)
		b.glow.Color = accent
		trailKey = Fx.has("Trail" .. trailItem.Key) and trailItem.Key or "Ribbon"
	end
	if trailKey and trailKey ~= "Ribbon" then
		-- the unlock's hand-drawn kit rides the ball, as in a match (BallRenderer)
		local kit = b.kits[trailKey]
		if not kit then
			kit = Fx.attach("Trail" .. trailKey, b.att)
			b.kits[trailKey] = kit
		end
		b.kit = kit
		b.kitColor = trailKey == "Flame" and tint or accent
	end
	if trailKey == "Comet" then
		b.trail.Lifetime = 1.0
		b.trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.35), NumberSequenceKeypoint.new(1, 0.05) })
		b.coreTrail.Lifetime = 0.45
	elseif trailKey == "Flame" then
		b.glow.Color = Color3.fromRGB(255, 140, 60)
	elseif trailKey == "Stardust" then
		b.trail.Lifetime = 0.8
	end
end

local function launchFx(b, on)
	b.trail.Enabled = on
	b.coreTrail.Enabled = on and not b.dark
	b.sparkles.Enabled = on and b.sparkleOn
	b.aura.Enabled = on and b.auraOn
	b.glow.Brightness = on and 3 or 0
	if b.kit then
		b.kit.set(on, b.kitColor)
	end
	if b.batRing then
		b.batRing.set(on and b.bats)
	end
end

-- Start, restyle (opts = { style, color, trail, effect, pose } keys; `posing` holds the intro
-- pose instead of spiking) or stop (nil) the practice spike.
-- The Locker's practice spike plays the picked score effect once, where its next ball lands.
function SceneController.queuePracticeEffect()
	if practice then
		practice.fxQueued = true
	end
end

function SceneController.setPractice(opts)
	if not opts then
		if practice then
			if practice.rig then
				practice.rig.model:Destroy()
			end
			practice.ball.model:Destroy()
			practice = nil
		end
		for _, r in ipairs(showcase) do
			r.model.Parent = folder
		end
		return
	end
	buildGym()
	if not practice then
		practice = { t0 = os.clock(), ball = practiceBall(), cycle = -1 }
	end
	if not practice.rig then
		practice.rig = SceneController.cloneAvatar(false)
		if practice.rig then
			practice.rig.model.Parent = folder
		end
	end
	practice.opts = opts
	if practice.rig then
		-- (the pose being previewed: Almighty Ascension's statue stands in it)
		practice.rig.model:SetAttribute(Config.Cosmetics.Attribute.Pose, opts.pose)
	end
	styleBall(practice.ball, opts.color, opts.trail)
	skinBall(practice.ball, opts.ball, practice.rig and practice.rig.model)
	if opts.posing then
		launchFx(practice.ball, false)
		practice.ball.model:PivotTo(CFrame.new(PRACTICE + Vector3.new(0, -60, 0)))
	end
	for _, r in ipairs(showcase) do
		r.model.Parent = nil -- the silhouettes stand where the practice ball lands
	end
end

local function practicePose(p, t)
	local AC = mods.AnimationController
	local style = p.opts.style or "Classic"
	local cock = AC.poseJoints("Cock_" .. style) or AC.poseJoints("Cock")
	local swing = AC.clipDuration("Swing_" .. style) and ("Swing_" .. style) or "Swing"
	local air = AC.clipDuration("Air_" .. style) and ("Air_" .. style) or nil
	if t < TAKEOFF then
		return AC.blendJoints(AC.poseJoints("Ready"), AC.poseJoints("Gather"), t / TAKEOFF), 0
	end
	if t < TAKEOFF + AIR then
		local a = (t - TAKEOFF) / AIR
		local up = 4 * 8 * a * (1 - a)
		if air and t >= TAKEOFF + 0.1 and t < CONTACT then
			-- a style with a move on the way up (Tornado's spin, the Bicycle's flip), as in a match
			return AC.clipJoints(air, t - TAKEOFF - 0.1), up
		elseif t < TAKEOFF + 0.2 then
			return AC.poseJoints("Rise"), up
		elseif t < CONTACT then
			return AC.blendJoints(AC.poseJoints("Rise"), cock, math.clamp((t - TAKEOFF - 0.2) / 0.22, 0, 1)), up
		end
		local st = t - CONTACT
		if st < AC.clipDuration(swing) then
			return AC.clipJoints(swing, st), up
		end
		return AC.poseJoints("SpikeFollow"), up
	end
	return AC.blendJoints(AC.poseJoints("LandCrouch"), AC.poseJoints("Ready"), math.clamp((t - TAKEOFF - AIR) / 0.5, 0, 1)), 0
end

local function updatePractice(now)
	local p = practice
	if not p or not p.rig or current ~= "gym" then
		return
	end
	if p.opts.posing then
		-- the Locker's Intro pose tab: your avatar holds the picked pose, turned to the camera
		local AC = mods.AnimationController
		local name = "Intro_" .. tostring(p.opts.pose)
		local joints = AC.poseJoints(name) or AC.poseJoints("Intro_Ready")
		local bob = math.sin(now * 2.1) * (name == "Intro_Air" and 0.16 or 0.035)
		AC.poseModel(p.rig, joints, CFrame.new(PRACTICE + Vector3.new(0, groundOffset(p.rig) + bob, 0)) * CFrame.Angles(0, math.rad(118), 0))
		return
	end
	local t = (now - p.t0) % LOOP
	local cycle = math.floor((now - p.t0) / LOOP)
	local joints, up = practicePose(p, t)
	local base = PRACTICE + Vector3.new(0, groundOffset(p.rig) + up, 0)
	mods.AnimationController.poseModel(p.rig, joints, CFrame.new(base))
	-- the jump effect at takeoff, once a loop
	if t >= TAKEOFF and p.jumpCycle ~= cycle then
		p.jumpCycle = cycle
		mods.VFXController.jumpEffect(PRACTICE + Vector3.new(0, 0.25, 0), p.opts.jump, p.ball.tint, true, p.rig and p.rig.model)
	end
	local b = p.ball
	local hand = base + Vector3.new(0, 3.1, -1.4)
	local drop = TAKEOFF + 0.1
	if t < drop then
		b.model:PivotTo(CFrame.new(PRACTICE + Vector3.new(0, -60, 0)))
	elseif t < CONTACT then
		-- the set comes down into the hand
		local a = (t - drop) / (CONTACT - drop)
		b.model:PivotTo(CFrame.new(hand + Vector3.new(0, 7 * (1 - a), 3 * (1 - a))))
	else
		if p.cycle ~= cycle then
			p.cycle = cycle
			p.from = hand
			p.landed = false
			p.last = hand
			launchFx(b, true)
		end
		local a = math.clamp((t - CONTACT) / 0.36, 0, 1)
		local pos = p.from:Lerp(LAND, a) + Vector3.new(0, math.sin(a * math.pi) * 0.8, 0)
		if not p.landed then
			b.model:PivotTo(CFrame.new(pos))
			if b.batRing then
				b.batRing.step(now, pos - p.last)
			end
			if b.prism then
				b.trail.Color = ColorSequence.new(Spins.tint(Spins.resolve("Color", "Prism"), now))
			end
			p.last = pos
		end
		if a >= 1 and not p.landed then
			p.landed = true
			launchFx(b, false)
			b.model:PivotTo(CFrame.new(LAND + Vector3.new(0, -60, 0)))
			-- the score effect only when asked for (a click on its card): the owner found it
			-- "quite annoying when it keeps repeated"; otherwise the plain floor impact
			local effect = p.fxQueued and p.opts.effect or "Dust"
			p.fxQueued = false
			mods.VFXController.previewEffect(LAND - Vector3.new(0, 1.1, 0), effect, b.tint, -1, nil, p.rig and p.rig.model)
		end
	end
end

------------------------------------------------------------------------------------------
-- per frame
------------------------------------------------------------------------------------------

-- The recruit's balls: falling into the cart (a comet, then a hop on the heap), rising to the
-- line-up (an arc, growing to the line's size), and the shaft of light over the cart.
local function updateRecruit(now)
	for _, d in pairs(dropping) do
		local t = now - d.t0 - d.delay
		if t < 0 then
			d.model:PivotTo(CFrame.new(CART - Vector3.new(0, 400, 0))) -- (waiting, out of sight under the floor)
		elseif t < DROP_FALL then
			local a = t / DROP_FALL
			d.model:PivotTo(CFrame.new(d.from:Lerp(d.to, a * a)) * CFrame.fromAxisAngle(d.axis, t * 11))
			d.trail.Enabled = t > 0.03 -- (a frame in, so no streak from the waiting spot)
		else
			if not d.landed then
				d.landed = true
				landed(d)
			end
			local u = t - DROP_FALL
			local hop = u < 0.32 and math.sin(u / 0.32 * math.pi) * 0.75 or 0
			d.model:PivotTo(CFrame.new(d.to + Vector3.new(0, hop, 0)) * CFrame.fromAxisAngle(d.axis, DROP_FALL * 11 + math.min(u, 0.32) * 5))
			d.trail.Enabled = u < 0.08
		end
	end
	for i = #rising, 1, -1 do
		local r = rising[i]
		local a = math.clamp((now - r.t0 - r.delay) / r.dur, 0, 1)
		local e = a * a * (3 - 2 * a)
		if r.model.Parent then
			r.model:ScaleTo(r.base * (1 + 0.35 * e))
			r.model:PivotTo(CFrame.new(r.from:Lerp(r.to, e) + Vector3.new(0, math.sin(a * math.pi) * 5, 0)))
		end
		if a >= 1 then
			table.remove(rising, i)
		end
	end
	if beamFx and cartBeam then
		local a = math.clamp((now - beamFx.t0) / 0.3, 0, 1) * math.clamp((beamFx.t1 - now) / 0.5, 0, 1)
		cartBeam.Color, cartHalo.Color = beamFx.color, beamFx.color
		cartBeam.Transparency = 1 - 0.09 * a
		cartHalo.Transparency = 1 - 0.035 * a
		if now > beamFx.t1 then
			beamFx = nil
			cartBeam.Transparency, cartHalo.Transparency = 1, 1
		end
	end
end

local function update()
	local now = os.clock()
	updateRecruit(now)
	if not current or (mods and mods.State and mods.State.camPreview) then
		return -- (Settings > Camera's preview has the camera: CameraController)
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if shotFrom then
		local a = math.clamp((now - shotT0) / shotDur, 0, 1)
		local e = 1 - (1 - a) ^ 3
		camCF = shotFrom.cf:Lerp(shotTo.cf, e)
		camFov = shotFrom.fov + (shotTo.fov - shotFrom.fov) * e
		if a >= 1 then
			shotFrom = nil
		end
	end
	-- a gentle handheld drift keeps the shot alive (and a rare pull landing jolts it)
	local drift = CFrame.Angles(math.sin(now * 0.4) * 0.004, math.sin(now * 0.31) * 0.006, 0)
	if now < shake.t1 then
		local k = shake.amp * (shake.t1 - now) / (shake.t1 - shake.t0)
		drift = drift * CFrame.new(rng:NextNumber(-k, k), rng:NextNumber(-k, k), 0)
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = camCF * drift
	cam.FieldOfView = camFov
	updatePractice(now)
	if current == "home" and #roomState.flicker > 0 then
		updateRoom(now)
	end
	if current == "home" then
		if roomState.key == "Neon" then
			updateArena(anims.neon, now)
		elseif roomState.key ~= "Haunted" and roomState.key ~= "Christmas" then
			updateArena(anims.pro, now)
		end
	end
	if homeRig and current == "home" then
		-- breathing
		local bob = math.sin(now * 1.6) * 0.03
		homeRig.model:PivotTo(CFrame.new(0, bob - (homeRig.bob or 0), 0) * homeRig.model:GetPivot())
		homeRig.bob = bob
	end
end

function SceneController.init(m)
	mods = m
	folder = Instance.new("Folder")
	folder.Name = "SpikeRushScenes"
	folder.Parent = workspace
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "SpikeRushSceneGrade"
	grade.TintColor = Color3.fromRGB(255, 242, 226)
	grade.Contrast = 0.08
	grade.Saturation = 0.08
	grade.Brightness = 0.02
	grade.Enabled = false
	grade.Parent = Lighting
	dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "SpikeRushSceneFocus"
	dof.FarIntensity = 0.35
	dof.NearIntensity = 0
	dof.FocusDistance = 16
	dof.InFocusRadius = 6
	dof.Enabled = false
	dof.Parent = Lighting
	local function onCharacter(char)
		task.spawn(function()
			if not player:HasAppearanceLoaded() then
				player.CharacterAppearanceLoaded:Wait()
			end
			task.wait(0.3)
			if char.Parent then
				SceneController.refreshHomeAvatar()
				SceneController.refreshShowcase()
			end
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
	watchToolbox()
	RunService:BindToRenderStep("SpikeRushScene", Enum.RenderPriority.Camera.Value + 2, function()
		local ok, err = pcall(update)
		if not ok then
			warn("[SpikeRush] scene: " .. tostring(err))
		end
	end)
end

return SceneController
