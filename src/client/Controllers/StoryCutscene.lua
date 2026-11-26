-- Story cutscenes: a full-screen moment played in the middle of a scene (StoryScript's
-- { cutscene = name } steps; StoryDialogue waits for it to end). A small court, the ball and the
-- character, built in a ViewportFrame of its own, posed frame by frame, with flat 2D effects over
-- it. (The owner, 2026-11-25, on chapter 4's final: "i want like a cutscene of him spiking", after
-- The Spike's Nishikawa: "i want the black thunderclap and then a cut to black", and "maybe we show
-- kaien also spiking".)
--   thunderclap: YeJun crouches in the dark, sparks crawling over him, and leaps; at the top he
--     swings and the screen cuts to black: he hangs there drawn in yellow light while bolts crack
--     around him, then huge flat yellow shards slash across, the court comes back tilted with the
--     ball buried in the far floor, and it cuts to black.
--   tsunami: Kaien leaps, a wall of water rears up behind him and he spikes riding its front; the
--     ball streaks across, water bursts off the far floor, and it fades back.
-- (Studio only: Workspace attribute TestCutscene = a name plays one; CutsceneSlow = a time scale,
-- e.g. 0.25, to look at it beat by beat; CutsceneAt = a time holds it right there.)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StoryLook = require(Shared.StoryLook)
local Assets = require(Shared.Assets)
local Gui = require(script.Parent.Gui)

local StoryCutscene = {}
local mods

local player = Players.LocalPlayer
local make = Gui.make
local rad = math.rad
local YELLOW = Color3.fromRGB(255, 232, 40)
local WATER = Color3.fromRGB(40, 150, 230)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- spike poses, degrees per joint as StoryDialogue's (X raises an arm forward and up)
local function pose(def)
	local out = {}
	for joint, a in pairs(def) do
		out[joint] = CFrame.Angles(rad(a[1]), rad(a[2]), rad(a[3]))
	end
	return out
end
local POSE = {
	Crouch = pose({ Waist = { 28, 0, 0 }, Neck = { -18, 0, 0 }, LeftShoulder = { -50, 0, -12 }, RightShoulder = { -50, 0, 12 }, LeftElbow = { 10, 0, 0 }, RightElbow = { 10, 0, 0 }, LeftHip = { 55, 0, 0 }, RightHip = { 55, 0, 0 }, LeftKnee = { -80, 0, 0 }, RightKnee = { -80, 0, 0 } }),
	Rise = pose({ Waist = { -6, 0, 0 }, Neck = { -6, 0, 0 }, LeftShoulder = { 170, 0, -14 }, RightShoulder = { 170, 0, 14 }, LeftElbow = { 6, 0, 0 }, RightElbow = { 6, 0, 0 }, LeftHip = { 10, 0, 0 }, RightHip = { 4, 0, 0 }, LeftKnee = { -20, 0, 0 }, RightKnee = { -10, 0, 0 } }),
	Cock = pose({ Waist = { -18, -24, 0 }, Neck = { -20, 10, 0 }, LeftShoulder = { 150, 0, -24 }, LeftElbow = { 8, 0, 0 }, RightShoulder = { 172, 0, 26 }, RightElbow = { 110, 0, 0 }, LeftHip = { 20, 0, 0 }, RightHip = { -10, 0, 0 }, LeftKnee = { -40, 0, 0 }, RightKnee = { -50, 0, 0 } }),
	Reach = pose({ Waist = { -22, 32, 10 }, Neck = { -24, 14, 0 }, RightShoulder = { 165, 0, 34 }, RightElbow = { 12, 0, 0 }, LeftShoulder = { 70, 0, -62 }, LeftElbow = { 40, 0, 0 }, LeftHip = { 85, 0, -10 }, LeftKnee = { -105, 0, 0 }, RightHip = { 28, 0, 8 }, RightKnee = { -60, 0, 0 } }), -- (the owner's picture: twisted, an arm up at the ball, a knee tucked)
	Hit = pose({ Waist = { 24, 18, 0 }, Neck = { 12, -6, 0 }, LeftShoulder = { 30, 0, -26 }, LeftElbow = { 30, 0, 0 }, RightShoulder = { 120, 0, 8 }, RightElbow = { 4, 0, 0 }, LeftHip = { 30, 0, 0 }, RightHip = { 16, 0, 0 }, LeftKnee = { -30, 0, 0 }, RightKnee = { -24, 0, 0 } }),
}

local function blend(a, b, t)
	local out = {}
	for joint, cf in pairs(a) do
		out[joint] = cf:Lerp(b[joint] or CFrame.identity, t)
	end
	for joint, cf in pairs(b) do
		if not a[joint] then
			out[joint] = CFrame.identity:Lerp(cf, t)
		end
	end
	return out
end

-- the ball squashed flat into the floor where it lands (the owner: "make the ball flatten, like
-- pancake kind of")
local function pancake(ball, at)
	local mesh = ball:FindFirstChildOfClass("SpecialMesh") or Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1.9, 0.28, 1.9)
	mesh.Parent = ball
	ball.CFrame = CFrame.new(at.X, 0.2, at.Z)
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) * (1 - t)
end

local function sound(key, volume)
	if mods and mods.AudioController then
		pcall(mods.AudioController.play, key, { volume = volume or 1, minGap = 0 })
	end
end

-- the stage: a ScreenGui over everything, a black backdrop, a ViewportFrame with a court in it
local function stage()
	local gui = make("ScreenGui", { Name = "SpikeRushCutscene", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 120, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
	local back = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 1 }, gui)
	local shake = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, gui)
	-- a glow behind the figure for the black thunderclap (off until then)
	local glow = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.9, 1.4), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = YELLOW, ImageTransparency = 1, ZIndex = 1 }, shake)
	local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 8, 14), BackgroundTransparency = 0, Ambient = Color3.fromRGB(90, 90, 110), LightColor = Color3.fromRGB(255, 240, 210), LightDirection = Vector3.new(-0.4, -1, 0.3), ZIndex = 2 }, shake)
	local fx = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5, ClipsDescendants = true }, gui)
	local fade = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 9 }, gui)
	local cam = make("Camera", { FieldOfView = 40 }, vp)
	vp.CurrentCamera = cam
	local court = {}
	local function part(size, cf, color, shape)
		local p = make("Part", { Anchored = true, Size = size, CFrame = cf, Color = color, Material = Enum.Material.SmoothPlastic, TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth }, vp)
		if shape then
			p.Shape = shape
		end
		table.insert(court, p)
		return p
	end
	-- an arena like the game's (the owner: "touch up the terrain its so ugly"): an orange court in a
	-- blue free zone, its lines, a padded net (z = 0), and stands full of people behind it (-x, the
	-- side the camera looks toward); the far side (+z) is where the ball comes down
	part(Vector3.new(80, 1, 100), CFrame.new(0, -0.5, 0), Color3.fromRGB(28, 110, 150))
	part(Vector3.new(18, 0.06, 36), CFrame.new(0, 0.01, 0), Color3.fromRGB(232, 120, 44))
	for _, z in ipairs({ -18, -6, 0, 6, 18 }) do
		part(Vector3.new(18.3, 0.08, 0.3), CFrame.new(0, 0.03, z), WHITE)
	end
	for _, x in ipairs({ -9, 9 }) do
		part(Vector3.new(0.3, 0.08, 36.3), CFrame.new(x, 0.03, 0), WHITE)
	end
	for _, x in ipairs({ -10.5, 10.5 }) do
		part(Vector3.new(0.45, 8.6, 0.45), CFrame.new(x, 4.3, 0), Color3.fromRGB(205, 210, 220))
		part(Vector3.new(1, 2.4, 1), CFrame.new(x, 1.2, 0), Color3.fromRGB(240, 110, 40)) -- the padding
	end
	-- the net: a dark mesh (strands), a white tape over it, a band under it
	part(Vector3.new(21, 0.3, 0.12), CFrame.new(0, 7.85, 0), WHITE)
	part(Vector3.new(21, 0.12, 0.08), CFrame.new(0, 5.4, 0), Color3.fromRGB(30, 30, 36))
	for i = 0, 5 do
		part(Vector3.new(21, 0.05, 0.05), CFrame.new(0, 5.4 + i * 0.42, 0), Color3.fromRGB(26, 26, 32))
	end
	for i = -20, 20 do
		part(Vector3.new(0.05, 2.45, 0.05), CFrame.new(i * 0.5, 6.62, 0), Color3.fromRGB(26, 26, 32))
	end
	-- the stands: steps rising away from the court, a crowd on them, a wall with a banner
	local rng = Random.new(7)
	local CROWD = { Color3.fromRGB(240, 120, 50), Color3.fromRGB(60, 140, 230), Color3.fromRGB(250, 220, 80), WHITE, Color3.fromRGB(230, 70, 90), Color3.fromRGB(90, 200, 120) }
	for row = 0, 6 do
		local x = -17 - row * 2.2
		local y = 0.9 + row * 1.6
		part(Vector3.new(2.2, 1.6, 70), CFrame.new(x, y - 0.8, 0), Color3.fromRGB(34, 44, 76))
		for i = 1, 26 do
			local z = -33 + i * 2.5 + rng:NextNumber(-0.6, 0.6)
			local c = CROWD[rng:NextInteger(1, #CROWD)]
			part(Vector3.new(0.9, 1.3, 0.9), CFrame.new(x + rng:NextNumber(-0.3, 0.3), y + 0.65, z), c)
			part(Vector3.new(0.7, 0.7, 0.7), CFrame.new(x, y + 1.65, z), Color3.fromRGB(240, 200, 170))
		end
	end
	part(Vector3.new(1, 22, 100), CFrame.new(-34, 11, 0), Color3.fromRGB(20, 24, 44))
	part(Vector3.new(0.3, 2, 60), CFrame.new(-33.3, 13.5, 0), Color3.fromRGB(240, 120, 50))
	local ball = part(Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, -20, 0), Color3.fromRGB(250, 230, 90), Enum.PartType.Ball)
	return { gui = gui, vp = vp, cam = cam, fx = fx, fade = fade, shake = shake, back = back, court = court, ball = ball, glow = glow }
end

-- a jagged bolt on the 2D layer from a to b (scale positions), drawn as thin bars
local function bolt(parent, a, b, color, thick, kinks)
	local abs = parent.AbsoluteSize
	local pts = { a }
	kinks = kinks or 5
	for i = 1, kinks - 1 do
		local t = i / kinks
		local p = a:Lerp(b, t)
		local n = Vector2.new(-(b.Y - a.Y), b.X - a.X)
		if n.Magnitude > 0 then
			n = n.Unit
		end
		table.insert(pts, p + n * (math.random() - 0.5) * 0.08)
	end
	table.insert(pts, b)
	local bars = {}
	for i = 1, #pts - 1 do
		local p, q = pts[i] * abs, pts[i + 1] * abs
		local mid, d = (p + q) / 2, q - p
		table.insert(bars, make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(mid.X, mid.Y), Size = UDim2.fromOffset(d.Magnitude + thick, thick), Rotation = math.deg(math.atan2(d.Y, d.X)), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, parent))
	end
	return bars
end

local function flashBolt(parent, a, b, color, thick, life)
	local bars = bolt(parent, a, b, color, thick)
	task.delay(life or 0.09, function()
		for _, f in ipairs(bars) do
			f:Destroy()
		end
	end)
end

-- a flat shard slashing across the screen: a long thin wedge flying edge to edge
local function shard(parent, y, angle, dur, color)
	local s = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.6, y), Size = UDim2.fromScale(1.6, 0.09 + math.random() * 0.08), Rotation = angle, BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 7 }, parent)
	make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }) }, s)
	TweenService:Create(s, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.fromScale(1.6, y - 0.1) }):Play()
	task.delay(dur + 0.05, s.Destroy, s)
end

-- 2D effects over the shot (the owner: "make sure to add effects and all that")
-- a full-screen flash of `color` fading over `dur`
local function flashScreen(st, color, dur, from)
	local f = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = from or 0, BorderSizePixel = 0, ZIndex = 8 }, st.fx)
	TweenService:Create(f, TweenInfo.new(dur, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	task.delay(dur + 0.05, f.Destroy, f)
end

-- speed lines: thin streaks rushing out from the middle of the screen (or `at`, a scale point)
local function speedLines(st, n, color, at)
	local c = at or Vector2.new(0.5, 0.5)
	for _ = 1, n do
		local a = math.random() * math.pi * 2
		local d = Vector2.new(math.cos(a), math.sin(a))
		local p0 = c + d * (0.12 + math.random() * 0.15)
		local line = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(p0.X, p0.Y), Size = UDim2.fromScale(0.12 + math.random() * 0.18, 0.004 + math.random() * 0.004), Rotation = math.deg(a), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, st.fx)
		local p1 = c + d * (0.9 + math.random() * 0.3)
		TweenService:Create(line, TweenInfo.new(0.28, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(p1.X, p1.Y), BackgroundTransparency = 1 }):Play()
		task.delay(0.3, line.Destroy, line)
	end
end

-- a shockwave ring opening out from a scale point
local function ring(st, at, color, size)
	local img = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(at.X, at.Y), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Shock) or "", ImageColor3 = color, ZIndex = 7 }, st.fx)
	TweenService:Create(img, TweenInfo.new(0.45, Enum.EasingStyle.Quart), { Size = UDim2.fromOffset(size, size), ImageTransparency = 1 }):Play()
	task.delay(0.5, img.Destroy, img)
end

-- the impact frame: a blink of black and white, the way an anime cuts on the hit
local function impactFrame(st)
	local b = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 8 }, st.fx)
	task.delay(0.05, function()
		b.BackgroundColor3 = WHITE
		TweenService:Create(b, TweenInfo.new(0.18), { BackgroundTransparency = 1 }):Play()
		task.delay(0.2, b.Destroy, b)
	end)
end

-- shaking the shot: `amp` pixels until `untilT` (scene time), each frame (the loop calls it)
local function shakeStep(st, t)
	if st.shakeUntil and t < st.shakeUntil then
		local a = st.shakeAmp or 10
		st.shake.Position = UDim2.fromOffset((math.random() - 0.5) * a, (math.random() - 0.5) * a)
	else
		st.shake.Position = UDim2.new()
	end
end

-- the character on the court, posed by the frame
local function actor(st, id)
	local model = StoryLook.build(id, nil, nil, true) -- (yields; a plain body: the whole figure shows)
	if not model then
		return nil
	end
	local rig = mods.AnimationController.rig(model)
	if not rig then
		model:Destroy()
		return nil
	end
	rig.model.Parent = st.vp
	-- (its body colours, which a viewport doesn't apply by itself)
	local bc = model:FindFirstChildOfClass("BodyColors")
	if bc then
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") then
				local n = p.Name
				p.Color = (n == "Head" or n:find("Arm") or n:find("Hand")) and bc.HeadColor3 or (n:find("Torso") and bc.TorsoColor3 or bc.LeftLegColor3)
			end
		end
	end
	return rig
end

-- every visible part of a model drawn as flat light (the black thunderclap), and back
local function silhouette(model, on, color, saved)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			if on then
				saved[p] = saved[p] or { c = p.Color, m = p.Material, t = p:IsA("MeshPart") and p.TextureID or nil }
				p.Color = color
				p.Material = Enum.Material.Neon
				if p:IsA("MeshPart") then
					p.TextureID = ""
				end
			elseif saved[p] then
				p.Color, p.Material = saved[p].c, saved[p].m
				if saved[p].t then
					p.TextureID = saved[p].t
				end
			end
		elseif p:IsA("SpecialMesh") then
			if on then
				saved[p] = saved[p] or { tex = p.TextureId }
				p.TextureId = ""
			elseif saved[p] then
				p.TextureId = saved[p].tex
			end
		elseif p:IsA("Decal") or p:IsA("SurfaceAppearance") or p:IsA("Shirt") or p:IsA("Pants") then
			-- (clothing and faces hidden: just the shape)
			if p:IsA("Decal") then
				if on then
					saved[p] = saved[p] or { tr = p.Transparency }
					p.Transparency = 1
				elseif saved[p] then
					p.Transparency = saved[p].tr
				end
			elseif on then
				saved[p] = saved[p] or { parent = p.Parent }
				p.Parent = nil
			elseif saved[p] then
				p.Parent = saved[p].parent
			end
		end
	end
end

local SCENES = {}
local TIDE_TURN = 0 -- (the wave mesh's turn about Y so its curl faces +z: checked in Studio)

-- YeJun's thunder spike, the black thunderclap, and the cut to black
SCENES.thunderclap = function(st, at, cancelled)
	local rig = actor(st, "yejun")
	if not rig then
		return
	end
	local face = CFrame.Angles(0, math.pi, 0) -- facing +z, the net
	local Z0 = -3.5
	local saved = {}
	st.vp.Ambient = Color3.fromRGB(70, 70, 90)
	st.vp.LightColor = Color3.fromRGB(255, 230, 140)
	TweenService:Create(st.fade, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	sound("Thunder", 0.6)
	local phase = "court"
	local nextSpark, nextBolt, shardsAt = 0, 0, 0
	while not cancelled() do
		local t = at()
		if t >= 3.45 then
			break
		end
		-- the body: crouch, leap, cock, hit
		local jumpY, joints = 0, POSE.Crouch
		if t < 0.55 then
			joints = POSE.Crouch
		elseif t < 0.95 then
			local k = (t - 0.55) / 0.4
			jumpY = 7 * ease(k)
			joints = blend(POSE.Crouch, POSE.Rise, math.min(1, k * 1.6))
		elseif t < 1.15 then
			jumpY = 7
			joints = blend(POSE.Rise, POSE.Cock, (t - 0.95) / 0.2)
		else
			jumpY = 7
			joints = blend(POSE.Cock, POSE.Hit, math.min(1, (t - 1.15) / 0.06))
		end
		mods.AnimationController.poseModel(rig, joints, CFrame.new(0, 2.9 + jumpY, Z0) * face)
		-- the ball comes up to his hand, then it's gone (into the far floor)
		if t < 1.18 then
			local k = math.clamp((t - 0.6) / 0.55, 0, 1)
			st.ball.CFrame = CFrame.new(0, 3 + 8.6 * ease(k), Z0 + 1.6)
		elseif phase ~= "back" then
			st.ball.CFrame = CFrame.new(0, -20, 0)
		end
		-- the camera: low and close in the dark, rising with him and rolling in
		if phase == "court" then
			local k = math.clamp((t - 0.5) / 0.7, 0, 1)
			local h = 3 + jumpY
			local roll = rad(7 * k)
			st.cam.CFrame = CFrame.lookAt(Vector3.new(19 - 6 * k, h + 0.5, Z0 - 5), Vector3.new(0, h + 0.2, Z0 + 1.5)) * CFrame.Angles(0, 0, roll)
			-- sparks crawling over him while he loads
			if t >= nextSpark then
				nextSpark = t + 0.08
				local c = Vector2.new(0.5 + (math.random() - 0.5) * 0.12, 0.55 - 0.35 * k + (math.random() - 0.5) * 0.25)
				flashBolt(st.fx, c, c + Vector2.new((math.random() - 0.5) * 0.12, (math.random() - 0.5) * 0.12), YELLOW, 3, 0.07)
			end
		end
		-- the hit: a white flash, then black, and him drawn in yellow light
		if phase == "court" and t >= 1.2 then
			phase = "clap"
			make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 8 }, st.fx)
			task.delay(0.06, function()
				for _, f in ipairs(st.fx:GetChildren()) do
					if f:IsA("Frame") and f.BackgroundColor3 == WHITE and f.Size == UDim2.fromScale(1, 1) then
						f:Destroy()
					end
				end
			end)
			sound("ScoreThunder", 1)
			for _, p in ipairs(st.court) do
				p:SetAttribute("T0", p:GetAttribute("T0") or p.Transparency)
				p.Transparency = 1
			end
			st.vp.BackgroundTransparency = 1
			st.vp.Ambient = YELLOW
			st.vp.LightColor = YELLOW
			st.glow.ImageTransparency = 0.25
			silhouette(rig.model, true, YELLOW, saved)
			st.cam.CFrame = CFrame.lookAt(Vector3.new(14, 10.5, Z0 - 5), Vector3.new(0, 9.9, Z0 + 0.5)) * CFrame.Angles(0, 0, rad(-10))
		end
		if phase == "clap" then
			st.glow.ImageTransparency = 0.2 + math.random() * 0.25
			-- bolts cracking around him in the black
			if t >= nextBolt then
				nextBolt = t + 0.06
				local a = Vector2.new(0.5 + (math.random() - 0.5) * 0.5, 0.45 + (math.random() - 0.5) * 0.5)
				local b = a + Vector2.new((math.random() - 0.5) * 0.35, (math.random() - 0.5) * 0.35)
				flashBolt(st.fx, a, b, YELLOW, 4 + math.random() * 4, 0.1)
			end
			-- then the shards slash across
			if t >= 2.0 and t >= shardsAt then
				shardsAt = t + 0.09
				shard(st.fx, 0.15 + math.random() * 0.7, -20 + math.random() * 40, 0.35, YELLOW)
				st.shake.Position = UDim2.fromOffset((math.random() - 0.5) * 18, (math.random() - 0.5) * 18)
			end
			if t >= 2.75 then
				-- the court back, tilted, the ball buried in the far floor
				phase = "back"
				silhouette(rig.model, false, YELLOW, saved)
				for _, p in ipairs(st.court) do
					p.Transparency = p:GetAttribute("T0") or 0
				end
				st.vp.BackgroundTransparency = 0
				st.glow.ImageTransparency = 1
				st.vp.Ambient = Color3.fromRGB(110, 100, 70)
				st.vp.LightColor = Color3.fromRGB(255, 236, 160)
				pancake(st.ball, Vector3.new(1.5, 0, 9))
				-- the impact: a scorched crater, a ring of light, rubble, and the beam it came down
				local at0 = Vector3.new(1.5, 0.03, 9)
				local function bit(size, cf, color, mat, shape)
					local q = make("Part", { Anchored = true, Size = size, CFrame = cf, Color = color, Material = mat or Enum.Material.SmoothPlastic }, st.vp)
					if shape then
						q.Shape = shape
					end
					return q
				end
				bit(Vector3.new(0.1, 4.6, 4.6), CFrame.new(at0) * CFrame.Angles(0, 0, rad(90)), Color3.fromRGB(40, 28, 20), nil, Enum.PartType.Cylinder)
				bit(Vector3.new(0.12, 6.2, 6.2), CFrame.new(at0 - Vector3.new(0, 0.02, 0)) * CFrame.Angles(0, 0, rad(90)), YELLOW, Enum.Material.Neon, Enum.PartType.Cylinder)
				bit(Vector3.new(0.14, 5.4, 5.4), CFrame.new(at0 - Vector3.new(0, 0.01, 0)) * CFrame.Angles(0, 0, rad(90)), Color3.fromRGB(40, 28, 20), nil, Enum.PartType.Cylinder)
				for i = 1, 10 do
					local ang = i / 10 * math.pi * 2
					local r = 2.6 + math.random() * 1.2
					bit(Vector3.new(0.5, 0.35 + math.random() * 0.4, 0.6), CFrame.new(at0 + Vector3.new(math.cos(ang) * r, 0.25, math.sin(ang) * r)) * CFrame.Angles(math.random(), math.random() * 6, math.random()), Color3.fromRGB(120, 78, 42))
				end
				local top = Vector3.new(-3, 22, -6)
				local beam = bit(Vector3.new(0.5, 0.5, (top - at0).Magnitude), CFrame.lookAt((top + at0) / 2, at0), YELLOW, Enum.Material.Neon)
				beam.Transparency = 0.1
				st.cam.CFrame = CFrame.lookAt(Vector3.new(12, 6, 2), Vector3.new(0, 1, 8)) * CFrame.Angles(0, 0, rad(18))
				st.shake.Position = UDim2.new()
				sound("ScoreThunder", 0.6)
			end
		end
		if phase == "back" and t >= shardsAt then
			shardsAt = t + 0.12
			shard(st.fx, 0.2 + math.random() * 0.6, -30 + math.random() * 60, 0.3, YELLOW)
		end
		RunService.RenderStepped:Wait()
	end
	-- the cut to black, held a moment
	st.fade.BackgroundTransparency = 0
	local hold = at() + 0.7
	while at() < hold and not cancelled() do
		RunService.RenderStepped:Wait()
	end
end

-- Kaien's Tsunami, cut like the owner's reference (2026-11-26: "we can make kaien's spike look like
-- this"; "after this frame, make him jump, at this angle and add like his little typhoon jump below
-- him, then continue on with the animation" with a picture of the reach, "make him face the other way
-- tho"; "wave should rise out behind him around here", over the tape): shots one after another:
--   0.00 at the net, on his face as he loads
--   0.45 low under him as he leaps, a little water typhoon (FxMeshes.TideSpout) spinning up beneath him
--   0.95 close in, circling him through a flip
--   1.30 the ball close up, spray streaming off it
--   1.50 from below by the post: him twisted in the air, reaching up for the ball (facing left)
--   1.80 from behind the net: him over the tape, ball overhead, and the wave rising behind him
--   2.20 the hit, then wide: the ball pancaked on the far floor, the wave crashing down
SCENES.tsunami = function(st, at, cancelled)
	local rig = actor(st, "kaien")
	if not rig then
		return
	end
	local face = CFrame.Angles(0, math.pi, 0) -- facing +z, the net
	local Z0 = -3.5
	local HIT = 2.2
	st.vp.Ambient = Color3.fromRGB(90, 115, 150)
	st.vp.LightColor = Color3.fromRGB(210, 235, 255)
	local fxm = ReplicatedStorage:FindFirstChild("FxMeshes")
	local function mesh(name, color)
		local src = fxm and fxm:FindFirstChild(name)
		if not (src and src:IsA("MeshPart")) then
			return nil, nil
		end
		local m = src:Clone()
		m.Anchored = true
		m.Material = Enum.Material.SmoothPlastic
		m.Color = color
		m.Transparency = 1
		m.Parent = st.vp
		return m, src.Size
	end
	local wave, waveSize = mesh("TideWave", WATER)
	local crest, crestSize = mesh("TideCrest", WHITE)
	local crestK = (crestSize and waveSize) and crestSize.Y / waveSize.Y or 1
	local spout, spoutSize = mesh("TideSpout", Color3.fromRGB(120, 200, 255))
	local drops = {}
	local function spray(at0, n, speed, color)
		for i = 1, n do
			local d = make("Part", { Anchored = true, Shape = Enum.PartType.Ball, Size = Vector3.one * (0.3 + math.random() * 0.5), Color = (i % 3 == 0) and WHITE or (color or WATER), Material = Enum.Material.SmoothPlastic }, st.vp)
			table.insert(drops, { p = d, v = Vector3.new((math.random() - 0.5) * speed, speed * (0.5 + math.random() * 0.7), (math.random() - 0.5) * speed), at = at0 })
		end
	end
	TweenService:Create(st.fade, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
	sound("BigSplash", 0.6)
	local leapt, rose, hit, landed = false, false, false, false
	local flipped, closed, reached = false, false, false
	local orbit = {}
	local lastT = 0
	while not cancelled() do
		local t = at()
		if t >= HIT + 1.1 then
			break
		end
		local dt = math.clamp(t - lastT, 0, 0.05)
		lastT = t
		-- his body
		local jumpY, joints, flip = 0, POSE.Crouch, 0
		if t < 0.45 then
			joints = POSE.Crouch
		elseif t < 0.95 then
			local k = (t - 0.45) / 0.5
			jumpY = 7 * ease(k)
			joints = blend(POSE.Crouch, POSE.Rise, math.min(1, k * 2))
		elseif t < 1.3 then
			local k = (t - 0.95) / 0.35
			jumpY = 7 + 0.6 * math.sin(k * math.pi)
			flip = k * math.pi * 2
			joints = blend(POSE.Rise, POSE.Crouch, math.sin(k * math.pi))
		elseif t < 1.8 then
			jumpY = 7.3
			joints = blend(POSE.Rise, POSE.Reach, math.min(1, (t - 1.3) / 0.2))
		elseif t < HIT then
			jumpY = 7.3
			joints = blend(POSE.Reach, POSE.Cock, math.min(1, (t - 1.8) / 0.2))
		else
			jumpY = math.max(0, 7.3 - math.max(0, t - HIT - 0.3) * 9)
			joints = blend(POSE.Cock, POSE.Hit, math.min(1, (t - HIT) / 0.06))
		end
		local body = CFrame.new(0, 2.9 + jumpY, Z0) * face
		mods.AnimationController.poseModel(rig, joints, body * CFrame.new(0, 0.6, 0) * CFrame.Angles(-flip, 0, 0) * CFrame.new(0, -0.6, 0))
		local hand = Vector3.new(0, 2.9 + jumpY + 2.6, Z0 + 1.2)
		-- the typhoon: spinning up from the floor to his feet as he leaves it, gone by the flip
		if spout then
			if t >= 0.4 and t < 1.15 then
				local h = math.max(0.5, jumpY + 0.6)
				local w = h * spoutSize.X / spoutSize.Y
				spout.Size = Vector3.new(w, h, w)
				spout.CFrame = CFrame.new(0, h / 2, Z0) * CFrame.Angles(0, t * 14, 0)
				spout.Transparency = 0.1 + 0.9 * math.clamp((t - 0.95) / 0.2, 0, 1)
			else
				spout.Transparency = 1
			end
		end
		if not leapt and t >= 0.45 then
			leapt = true
			sound("TsunamiRush", 0.5)
			spray(Vector3.new(0, 0.4, Z0), 18, 16, Color3.fromRGB(140, 210, 255))
			flashScreen(st, Color3.fromRGB(200, 235, 255), 0.25, 0.3)
			speedLines(st, 22, WHITE, Vector2.new(0.5, 0.35))
			st.shakeUntil, st.shakeAmp = t + 0.25, 12
		end
		-- the beats inside the air: the flip, the ball, the reach
		if not flipped and t >= 0.95 then
			flipped = true
			speedLines(st, 18, Color3.fromRGB(170, 220, 255))
			sound("BigSplash", 0.4)
		end
		if not closed and t >= 1.3 then
			closed = true
			speedLines(st, 26, WHITE)
			ring(st, Vector2.new(0.5, 0.5), Color3.fromRGB(150, 210, 255), 500)
		end
		if not reached and t >= 1.5 then
			reached = true
			flashScreen(st, WHITE, 0.15, 0.5)
		end
		-- water orbiting him while he's in the air
		if t >= 0.5 and t < HIT then
			if #orbit == 0 then
				for i = 1, 10 do
					local o = make("Part", { Anchored = true, Shape = Enum.PartType.Ball, Size = Vector3.one * (0.25 + math.random() * 0.3), Color = (i % 2 == 0) and WHITE or Color3.fromRGB(120, 200, 255), Material = Enum.Material.SmoothPlastic }, st.vp)
					table.insert(orbit, { p = o, a = i / 10 * math.pi * 2, r = 1.6 + math.random() * 0.8, y = (math.random() - 0.5) * 3 })
				end
			end
			for _, o in ipairs(orbit) do
				local a = o.a + t * 6
				o.p.CFrame = CFrame.new(Vector3.new(math.cos(a) * o.r, 2.9 + jumpY + o.y, Z0 + math.sin(a) * o.r))
				o.p.Transparency = 0
			end
		elseif #orbit > 0 then
			for _, o in ipairs(orbit) do
				o.p.Transparency = 1
			end
		end
		-- the wave: rising behind him over the tape, curling over him, crashing after the hit
		if wave then
			local rise = math.clamp((t - 1.8) / 0.35, 0, 1)
			local fall = math.clamp((t - HIT - 0.2) / 0.8, 0, 1)
			local h = math.max(0.3, 11 * ease(rise) * (1 - 0.85 * fall))
			local z = Z0 - 3.2 + 2.5 * math.clamp((t - HIT) / 0.4, 0, 1)
			local d = h * waveSize.Z / waveSize.Y
			local turn = CFrame.Angles(0, TIDE_TURN, 0)
			wave.Size = Vector3.new(10, h, d)
			wave.CFrame = CFrame.new(0, h / 2, z) * turn
			wave.Transparency = (rise <= 0) and 1 or (0.1 + 0.9 * fall)
			if crest then
				crest.Size = Vector3.new(10, h * crestK, d)
				crest.CFrame = CFrame.new(0, h * crestK / 2, z) * turn
				crest.Transparency = (rise <= 0) and 1 or fall
			end
			if not rose and rise > 0 then
				rose = true
				sound("BigSplash", 0.8)
				flashScreen(st, Color3.fromRGB(60, 150, 230), 0.35, 0.35)
				spray(Vector3.new(0, 0.5, Z0 - 3), 24, 20)
				st.shakeUntil, st.shakeAmp = t + 0.35, 14
			end
		end
		-- the ball
		if t < HIT then
			local k = math.clamp((t - 0.5) / 0.6, 0, 1)
			st.ball.CFrame = CFrame.new(Vector3.new(0, 3, Z0 + 1.2):Lerp(hand + Vector3.new(0, 1.1, 0), ease(k)))
		elseif not landed then
			if not hit then
				hit = true
				sound("TsunamiCrash", 0.8)
				impactFrame(st)
				speedLines(st, 30, WHITE, Vector2.new(0.5, 0.4))
				st.shakeUntil, st.shakeAmp = t + 0.3, 20
			end
			local k = math.clamp((t - HIT) / 0.2, 0, 1)
			st.ball.CFrame = CFrame.new(Vector3.new(0, 11, Z0 + 2):Lerp(Vector3.new(0, 0.6, Z0 + 14.6), k))
			if k >= 1 then
				landed = true
				pancake(st.ball, Vector3.new(0, 0, Z0 + 14.6))
				spray(Vector3.new(0, 0.6, Z0 + 14.6), 40, 24)
				flashScreen(st, Color3.fromRGB(180, 225, 255), 0.3, 0.2)
				ring(st, Vector2.new(0.62, 0.62), WHITE, 700)
				st.shakeUntil, st.shakeAmp = t + 0.4, 22
			end
		end
		if t >= 1.3 and t < 1.5 and math.random() < 0.6 then
			spray(st.ball.Position, 1, 3, Color3.fromRGB(180, 220, 255))
		end
		shakeStep(st, t)
		for _, dd in ipairs(drops) do
			dd.v = dd.v + Vector3.new(0, -40, 0) * dt
			dd.at = dd.at + dd.v * dt
			dd.p.CFrame = CFrame.new(dd.at)
		end
		-- the shots
		local focus = Vector3.new(0, 2.9 + jumpY + 0.5, Z0)
		if t < 0.45 then
			st.cam.CFrame = CFrame.lookAt(Vector3.new(2.2, 3.4, Z0 + 5.5), Vector3.new(0, 2.6, Z0))
		elseif t < 0.95 then
			-- low, almost under him, looking up as he goes and the typhoon spins up below him
			st.cam.CFrame = CFrame.lookAt(Vector3.new(3.5, 0.5, Z0 - 2.5), focus + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, rad(-10))
		elseif t < 1.3 then
			local a = (t - 0.95) / 0.35 * math.pi * 0.9 + 0.3
			st.cam.CFrame = CFrame.lookAt(focus + Vector3.new(math.cos(a) * 5, 0.8, math.sin(a) * 5), focus)
		elseif t < 1.5 then
			local b = st.ball.Position
			st.cam.CFrame = CFrame.lookAt(b + Vector3.new(2.2, -0.4, 1.8), b)
		elseif t < 1.8 then
			-- from below by the post, him reaching up for the ball, the net on the left
			st.cam.CFrame = CFrame.lookAt(Vector3.new(-6, 4, Z0 + 1.5), focus + Vector3.new(0, 1.8, 0.8)) * CFrame.Angles(0, 0, rad(6))
		elseif t < HIT + 0.05 then
			-- from behind the net: him over the tape, the wave rising behind him
			st.cam.CFrame = CFrame.lookAt(Vector3.new(1.5, 8.5, 6), focus + Vector3.new(0, 1.5, 0))
		else
			st.cam.CFrame = CFrame.lookAt(Vector3.new(28, 8, Z0 + 6), Vector3.new(0, 3, Z0 + 8))
		end
		RunService.RenderStepped:Wait()
	end
	TweenService:Create(st.fade, TweenInfo.new(0.3), { BackgroundTransparency = 0 }):Play()
	local hold = at() + 0.35
	while at() < hold and not cancelled() do
		RunService.RenderStepped:Wait()
	end
end

-- Plays cutscene `name` and returns when it's over (it yields). `cancelled` (optional) ends it
-- early: the scene's Skip.
function StoryCutscene.play(name, cancelled)
	local scene = SCENES[name]
	if not scene then
		return
	end
	cancelled = cancelled or function()
		return false
	end
	local st = stage()
	local t0 = os.clock()
	local function at()
		if RunService:IsStudio() then
			-- (CutsceneAt: held at that moment, to look at; CutsceneSlow: a time scale)
			local held = tonumber(workspace:GetAttribute("CutsceneAt"))
			if held then
				return held
			end
			local slow = tonumber(workspace:GetAttribute("CutsceneSlow"))
			return (os.clock() - t0) * (slow or 1)
		end
		return os.clock() - t0
	end
	local ok, err = pcall(scene, st, at, cancelled)
	if not ok then
		warn("[SpikeRush] cutscene " .. tostring(name) .. ": " .. tostring(err))
	end
	st.gui:Destroy()
end

function StoryCutscene.init(m)
	mods = m
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("TestCutscene"):Connect(function()
			local name = workspace:GetAttribute("TestCutscene")
			if type(name) == "string" and SCENES[name] then
				task.spawn(function()
					StoryCutscene.play(name)
					workspace:SetAttribute("TestCutscene", nil)
				end)
			end
		end)
	end
end

return StoryCutscene
