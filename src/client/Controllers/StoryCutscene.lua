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
	-- (the net as long as the owner's reference: "net is way too small in comparison to the video ...
	-- make it way longer"; posts at x = +-16, a 0.6-stud mesh, a thick tape; the court widened to fit)
	part(Vector3.new(28, 0.06, 40), CFrame.new(0, 0.01, 0), Color3.fromRGB(232, 120, 44))
	for _, z in ipairs({ -20, -6, 0, 6, 20 }) do
		part(Vector3.new(28.3, 0.08, 0.3), CFrame.new(0, 0.03, z), WHITE)
	end
	for _, x in ipairs({ -14, 14 }) do
		part(Vector3.new(0.3, 0.08, 40.3), CFrame.new(x, 0.03, 0), WHITE)
	end
	for _, x in ipairs({ -16, 16 }) do
		part(Vector3.new(0.5, 8.6, 0.5), CFrame.new(x, 4.3, 0), Color3.fromRGB(205, 210, 220))
		part(Vector3.new(1.1, 2.4, 1.1), CFrame.new(x, 1.2, 0), Color3.fromRGB(240, 110, 40)) -- the padding
	end
	-- the net: a dark mesh (strands), a white tape over it, a band under it
	part(Vector3.new(32, 0.45, 0.14), CFrame.new(0, 7.8, 0), WHITE)
	part(Vector3.new(32, 0.14, 0.1), CFrame.new(0, 5.3, 0), Color3.fromRGB(30, 30, 36))
	for i = 0, 4 do
		part(Vector3.new(32, 0.07, 0.07), CFrame.new(0, 5.3 + i * 0.6, 0), Color3.fromRGB(26, 26, 32))
	end
	for i = -26, 26 do
		part(Vector3.new(0.07, 2.45, 0.07), CFrame.new(i * 0.6, 6.55, 0), Color3.fromRGB(26, 26, 32))
	end
	-- the stands: steps rising away from the court, a crowd on them, a wall with a banner
	local rng = Random.new(7)
	local CROWD = { Color3.fromRGB(240, 120, 50), Color3.fromRGB(60, 140, 230), Color3.fromRGB(250, 220, 80), WHITE, Color3.fromRGB(230, 70, 90), Color3.fromRGB(90, 200, 120) }
	for row = 0, 6 do
		local x = -20 - row * 2.2
		local y = 0.9 + row * 1.6
		part(Vector3.new(2.2, 1.6, 70), CFrame.new(x, y - 0.8, 0), Color3.fromRGB(34, 44, 76))
		for i = 1, 26 do
			local z = -33 + i * 2.5 + rng:NextNumber(-0.6, 0.6)
			local c = CROWD[rng:NextInteger(1, #CROWD)]
			part(Vector3.new(0.9, 1.3, 0.9), CFrame.new(x + rng:NextNumber(-0.3, 0.3), y + 0.65, z), c)
			part(Vector3.new(0.7, 0.7, 0.7), CFrame.new(x, y + 1.65, z), Color3.fromRGB(240, 200, 170))
		end
	end
	part(Vector3.new(1, 22, 100), CFrame.new(-37, 11, 0), Color3.fromRGB(20, 24, 44))
	part(Vector3.new(0.3, 2, 60), CFrame.new(-36.3, 13.5, 0), Color3.fromRGB(240, 120, 50))
	local ball = part(Vector3.new(1.9, 1.9, 1.9), CFrame.new(0, -20, 0), Color3.fromRGB(250, 230, 90), Enum.PartType.Ball) -- (the owner: "make the ball bigger")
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

-- Kaien's Tsunami, rotoscoped from the owner's reference video (2026-11-26: "i want the animation down
-- to a tee"; matched in Blender frame by frame against the video, his rig posed with poseModel's own
-- maths). The take is one long camera move: behind him at the net with the ball up on his hand, the
-- toss, a whip along the net and up as he launches off a little water typhoon ("add like his little
-- typhoon jump below him"), circling him close as he rises with his arms spread, a whip past the net,
-- up from under his feet into the reach, rising over the tape as the ball drops onto his hand, then
-- across the net over the tape while the wave rises behind him ("wave should rise out behind him
-- around here"), and the hit, wide from under the net. He spikes from the left side of the net ("make
-- him spike on either the left or right hand side"); he stays clear of the net all the way ("he's
-- clipping through the net yk": checked every 1/40 s in Blender).
-- TSUNAMI_TAKE: keys at t seconds. pose: p (his root), r (root angles), j (joint angles, CFrame.Angles
-- degrees); cam: pos, look, roll, fov; ball: pos, or hand (riding his right hand, studs past it,
-- and front: studs in front of it, the owner's "in front o the top portion of his hand");
-- `cut` = jump to this key instead of easing into it. Positions run through a Catmull-Rom spline,
-- rotations blend key to key (CFrame:Lerp), exactly as the Blender match did.
local TSUNAMI_TAKE = {
	pose = {
		{ t = 0, p = { -10, 3.2, -3.2 }, r = { 0, 90, 0 }, j = { LeftHip = { 4, 0, 0 }, LeftShoulder = { -12, 0, -6 }, Neck = { 8, 0, 0 }, RightHip = { -4, 0, 0 }, RightShoulder = { 160, 0, 0 } } }, -- toss
		{ t = 0.75, p = { -10, 3.2, -3.2 }, r = { 0, 90, 0 }, j = { LeftHip = { 4, 0, 0 }, LeftShoulder = { -12, 0, -6 }, Neck = { 8, 0, 0 }, RightHip = { -4, 0, 0 }, RightShoulder = { 160, 0, 0 } } }, -- toss
		{ t = 0.85, p = { -10, 3.25, -3.2 }, r = { 0, 90, 0 }, j = { LeftHip = { 4, 0, 0 }, LeftShoulder = { -20, 0, -6 }, Neck = { 18, 0, 0 }, RightHip = { -4, 0, 0 }, RightShoulder = { 178, 0, 4 } } }, -- tossed
		{ t = 0.9, p = { -10, 3.12, -3.2 }, r = { 0, 112, 0 }, j = { LeftHip = { 50, 0, 0 }, LeftKnee = { -75, 0, 0 }, LeftShoulder = { -50, 0, -10 }, Neck = { 10, 0, 0 }, RightHip = { 50, 0, 0 }, RightKnee = { -75, 0, 0 }, RightShoulder = { -50, 0, 10 }, Waist = { -22, 0, 0 } } }, -- dip
		{ t = 0.95, p = { -10, 3.12, -3.2 }, r = { 0, 135, 0 }, j = { LeftHip = { 50, 0, 0 }, LeftKnee = { -75, 0, 0 }, LeftShoulder = { -50, 0, -10 }, Neck = { 10, 0, 0 }, RightHip = { 50, 0, 0 }, RightKnee = { -75, 0, 0 }, RightShoulder = { -50, 0, 10 }, Waist = { -22, 0, 0 } } }, -- dip
		{ t = 1, p = { -10, 4.8, -3.1 }, r = { 0, 160, 0 }, j = { LeftHip = { 6, 0, 0 }, LeftKnee = { -8, 0, 0 }, LeftShoulder = { 40, 0, -60 }, Neck = { 6, 0, 0 }, RightHip = { -6, 0, 0 }, RightKnee = { -8, 0, 0 }, RightShoulder = { 40, 0, 60 }, Waist = { 6, 0, 0 } } }, -- lift
		{ t = 1.05, p = { -10, 8.5, -3 }, r = { 0, 180, 0 }, j = { LeftHip = { 6, 0, 0 }, LeftKnee = { -8, 0, 0 }, LeftShoulder = { 40, 0, -60 }, Neck = { 6, 0, 0 }, RightHip = { -6, 0, 0 }, RightKnee = { -8, 0, 0 }, RightShoulder = { 40, 0, 60 }, Waist = { 6, 0, 0 } } }, -- lift
		{ t = 1.15, p = { -10, 9.4, -3.4 }, r = { 0, -135, 0 }, j = { LeftElbow = { 10, 0, 0 }, LeftHip = { 26, 0, -4 }, LeftKnee = { -12, 0, 0 }, LeftShoulder = { 20, 0, -112 }, Neck = { 4, 0, 0 }, RightElbow = { 10, 0, 0 }, RightHip = { -16, 0, 4 }, RightKnee = { -20, 0, 0 }, RightShoulder = { 20, 0, 112 }, Waist = { 8, 0, 0 } } }, -- wings
		{ t = 1.25, p = { -10, 9.6, -3.3 }, r = { 0, -90, 0 }, j = { LeftElbow = { 10, 0, 0 }, LeftHip = { 26, 0, -4 }, LeftKnee = { -12, 0, 0 }, LeftShoulder = { 20, 0, -112 }, Neck = { 4, 0, 0 }, RightElbow = { 10, 0, 0 }, RightHip = { -16, 0, 4 }, RightKnee = { -20, 0, 0 }, RightShoulder = { 20, 0, 112 }, Waist = { 8, 0, 0 } } }, -- wings
		{ t = 2.35, p = { -10, 9.8, -3.2 }, r = { 0, -90, 0 }, j = { LeftElbow = { 10, 0, 0 }, LeftHip = { 26, 0, -4 }, LeftKnee = { -12, 0, 0 }, LeftShoulder = { 20, 0, -112 }, Neck = { 4, 0, 0 }, RightElbow = { 10, 0, 0 }, RightHip = { -16, 0, 4 }, RightKnee = { -20, 0, 0 }, RightShoulder = { 20, 0, 112 }, Waist = { 8, 0, 0 } } }, -- wings
		{ t = 2.4, p = { -10, 9.2, -3.1 }, r = { 0, -135, 0 }, j = { LeftElbow = { 4, 0, 0 }, LeftHip = { 42, 0, -10 }, LeftKnee = { -90, 0, 0 }, LeftShoulder = { 168, 0, -10 }, Neck = { 22, -8, 0 }, RightElbow = { 90, 0, 0 }, RightHip = { 18, 0, 10 }, RightKnee = { -95, 0, 0 }, RightShoulder = { 82.4, 13, 120.9 }, Waist = { 22, 18, 0 } } }, -- reach
		{ t = 2.55, p = { -10, 8.7, -2.5 }, r = { 0, 180, 0 }, j = { LeftElbow = { 4, 0, 0 }, LeftHip = { 42, 0, -10 }, LeftKnee = { -90, 0, 0 }, LeftShoulder = { 168, 0, -10 }, Neck = { 22, -8, 0 }, RightElbow = { 90, 0, 0 }, RightHip = { 18, 0, 10 }, RightKnee = { -95, 0, 0 }, RightShoulder = { 82.4, 13, 120.9 }, Waist = { 22, 18, 0 } } }, -- reach
		{ t = 3.4, p = { -10, 8.2, -2.45 }, r = { 0, 180, 0 }, j = { LeftElbow = { 4, 0, 0 }, LeftHip = { 42, 0, -10 }, LeftKnee = { -90, 0, 0 }, LeftShoulder = { 168, 0, -10 }, Neck = { 22, -8, 0 }, RightElbow = { 90, 0, 0 }, RightHip = { 18, 0, 10 }, RightKnee = { -95, 0, 0 }, RightShoulder = { 82.4, 13, 120.9 }, Waist = { 22, 18, 0 } } }, -- reach
		{ t = 3.65, p = { -10, 7.05, -2.4 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 8, 0, -6 }, LeftKnee = { -14, 0, 0 }, LeftShoulder = { 40, 0, -30 }, Neck = { 6, 0, 0 }, RightElbow = { 2, 0, 0 }, RightHip = { 2, 0, 6 }, RightKnee = { -18, 0, 0 }, RightShoulder = { 176, 0, -12 }, Waist = { 4, 0, 0 } } }, -- hang
		{ t = 5.55, p = { -10, 7, -2.4 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 8, 0, -6 }, LeftKnee = { -14, 0, 0 }, LeftShoulder = { 40, 0, -30 }, Neck = { 6, 0, 0 }, RightElbow = { 2, 0, 0 }, RightHip = { 2, 0, 6 }, RightKnee = { -18, 0, 0 }, RightShoulder = { 176, 0, -12 }, Waist = { 4, 0, 0 } } }, -- hang
		{ t = 5.6, p = { -10, 7, -2.6 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 36, 0, -4 }, LeftKnee = { -30, 0, 0 }, LeftShoulder = { -20, 0, -24 }, Neck = { -6, 0, 0 }, RightElbow = { 6, 0, 0 }, RightHip = { 24, 0, 4 }, RightKnee = { -36, 0, 0 }, RightShoulder = { 70, 0, 6 }, Waist = { -26, 0, 0 } } }, -- hit
		{ t = 5.7, p = { -10, 5.2, -2.6 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 36, 0, -4 }, LeftKnee = { -30, 0, 0 }, LeftShoulder = { -20, 0, -24 }, Neck = { -6, 0, 0 }, RightElbow = { 6, 0, 0 }, RightHip = { 24, 0, 4 }, RightKnee = { -36, 0, 0 }, RightShoulder = { 70, 0, 6 }, Waist = { -26, 0, 0 } } }, -- hit
		{ t = 5.8, p = { -10, 3.1, -2.5 }, r = { 0, 180, 0 }, j = { LeftElbow = { 24, 0, 0 }, LeftHip = { 70, 0, -8 }, LeftKnee = { -100, 0, 0 }, LeftShoulder = { -24, 0, -20 }, Neck = { 18, 0, 0 }, RightElbow = { 30, 0, 0 }, RightHip = { 50, 0, 8 }, RightKnee = { -80, 0, 0 }, RightShoulder = { 30, 0, 14 }, Waist = { -30, 0, 0 } } }, -- land
		{ t = 6.95, p = { -10, 3.1, -2.5 }, r = { 0, 180, 0 }, j = { LeftElbow = { 24, 0, 0 }, LeftHip = { 70, 0, -8 }, LeftKnee = { -100, 0, 0 }, LeftShoulder = { -24, 0, -20 }, Neck = { 18, 0, 0 }, RightElbow = { 30, 0, 0 }, RightHip = { 50, 0, 8 }, RightKnee = { -80, 0, 0 }, RightShoulder = { 30, 0, 14 }, Waist = { -30, 0, 0 } } }, -- land
	},
	cam = {
		{ t = 0, pos = { -10.46, 5.26, -8.1 }, look = { -10.46, 5.56, -1.2 }, roll = 0, fov = 70 },
		{ t = 0.75, pos = { -10.43, 5.6, -6.8 }, look = { -10.43, 5.9, -1.2 }, roll = 0, fov = 70 },
		{ t = 0.85, pos = { -10.3, 5.5, -6.1 }, look = { -10.6, 6.2, -1.2 }, roll = 0, fov = 70 },
		{ t = 0.95, pos = { -10.6, 5.4, -6 }, look = { -24, 5.6, -2.2 }, roll = 0, fov = 70 },
		{ t = 1.05, pos = { -13, 2, -5.2 }, look = { -7, 14, -3 }, roll = 0, fov = 70 },
		{ t = 1.15, pos = { -6, 2, -4.7 }, look = { -2, 0, -3.7 }, roll = 0, fov = 70 },
		{ t = 1.25, pos = { -1, 0.6, -4.2 }, look = { 10, 0.4, -3.7 }, roll = 0, fov = 70 },
		{ t = 1.3, pos = { 4, 0.35, -3.9 }, look = { -10, 4.5, -3.3 }, roll = 0, fov = 70 },
		{ t = 1.35, pos = { 1, 0.6, -3.7 }, look = { -10, 7, -3.3 }, roll = 25, fov = 70 },
		{ t = 1.4, pos = { -7.4, 6, -3.6 }, look = { -10, 9, -2.5 }, roll = 10, fov = 70 },
		{ t = 1.5, pos = { -7.4, 7.4, -5.3 }, look = { -9.7, 8.2, -3.4 }, roll = 0, fov = 70 },
		{ t = 1.95, pos = { -6.8, 7, -4.9 }, look = { -9.8, 8.4, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.2, pos = { -6, 6.4, -3.7 }, look = { -10, 9.6, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.3, pos = { -5.6, 6.8, -3.4 }, look = { -10, 9.8, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.35, pos = { -5, 9.4, -3.3 }, look = { -10, 9.7, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.4, pos = { -8, 8.6, -2 }, look = { -9, 7.5, -0.2 }, roll = 0, fov = 70 },
		{ t = 2.5, pos = { -9.2, 4, -1.8 }, look = { -9.4, 0, -1.7 }, roll = 0, fov = 70 },
		{ t = 2.55, pos = { -8.8, 3.4, -5.2 }, look = { -10, 9, -2.5 }, roll = 0, fov = 70 },
		{ t = 2.8, pos = { -7.7, 4, -9.5 }, look = { -7, 9.8, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.3, pos = { -7.5, 3.8, -9.9 }, look = { -7, 9.5, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.4, pos = { -11, 7.4, -0.05 }, look = { -10.6, 9.2, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.5, pos = { -9, 8.5, 2.6 }, look = { -9.9, 9, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.6, pos = { -9.6, 8.3, 4.8 }, look = { -9.9, 9.1, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.65, pos = { -9.6, 8.2, 3.2 }, look = { -10, 8.4, -2.4 }, roll = -3, fov = 70, cut = true },
		{ t = 3.7, pos = { -9.6, 8.2, 3.4 }, look = { -10, 8.4, -2.4 }, roll = 0, fov = 70 },
		{ t = 5.55, pos = { -9.6, 8, 10.3 }, look = { -10, 8.3, -2.4 }, roll = 0, fov = 70 },
		{ t = 5.6, pos = { -9.4, 0.8, 6.5 }, look = { -9.6, 3.5, -3 }, roll = 0, fov = 70, cut = true },
		{ t = 6.95, pos = { -9.4, 0.8, 6.5 }, look = { -9.6, 3.5, -3 }, roll = 0, fov = 70 },
	},
	ball = {
		{ t = 0, pos = { -10, 6.8, -3.2 }, hand = 1.1 },
		{ t = 0.75, pos = { -10, 6.8, -3.2 }, hand = 1.1 },
		{ t = 0.8, pos = { -10.3, 7.6, -3.2 } },
		{ t = 0.9, pos = { -10.4, 10.5, -3.1 } },
		{ t = 1.05, pos = { -10.4, 16, -3 } },
		{ t = 2.5, pos = { -9, 13, -1.7 } },
		{ t = 2.8, pos = { -7.5, 13.3, -2.2 } },
		{ t = 3.3, pos = { -7.6, 13, -2.2 } },
		{ t = 3.5, pos = { -10.8, 11, -2 } },
		{ t = 3.6, pos = { -11.1, 10.4, -2.4 }, hand = 0.5, front = 1 },
		{ t = 5.6, pos = { -11.1, 10.4, -1.2 }, hand = 0.5, front = 1 },
		{ t = 5.65, pos = { -10.6, 5, 0.9 } },
		{ t = 5.7, pos = { -10.6, 0.65, 1.6 } },
		{ t = 6.95, pos = { -10.6, 0.65, 1.6 } },
	},
}

local function takeSeg(keys, t)
	if t <= keys[1].t then
		return 1, 0
	end
	for i = 1, #keys - 1 do
		if t < keys[i + 1].t then
			if keys[i + 1].cut then
				return i, 0
			end
			return i, (t - keys[i].t) / (keys[i + 1].t - keys[i].t)
		end
	end
	return #keys, 0
end

local function takeSpline(keys, field, t)
	local i, u = takeSeg(keys, t)
	local n = #keys
	local function k(j)
		local a = keys[math.clamp(j, 1, n)][field]
		return Vector3.new(a[1], a[2], a[3])
	end
	if i >= n or u == 0 then
		return k(i)
	end
	local a = (keys[i].cut or i == 1) and k(i) or k(i - 1)
	local d = (i + 2 > n or keys[i + 2].cut) and k(i + 1) or k(i + 2)
	local b, c = k(i), k(i + 1)
	local u2, u3 = u * u, u * u * u
	return 0.5 * ((2 * b) + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u2 + (3 * b - a - 3 * c + d) * u3)
end

local function takeLin(keys, field, t, default)
	local i, u = takeSeg(keys, t)
	local a = keys[i][field] or default
	local b = keys[math.min(i + 1, #keys)][field] or default
	return a + (b - a) * u
end

local function takeAngles(a)
	return CFrame.Angles(rad(a[1]), rad(a[2]), rad(a[3]))
end

local function takeJoints(keys, t)
	local i, u = takeSeg(keys, t)
	local a, b = keys[i].j, keys[math.min(i + 1, #keys)].j
	local out = {}
	for name, v in pairs(a) do
		out[name] = takeAngles(v):Lerp(b[name] and takeAngles(b[name]) or CFrame.identity, u)
	end
	for name, v in pairs(b) do
		if not a[name] then
			out[name] = CFrame.identity:Lerp(takeAngles(v), u)
		end
	end
	return out
end

local function takeRoot(keys, t)
	local i, u = takeSeg(keys, t)
	local ra, rb = takeAngles(keys[i].r), takeAngles(keys[math.min(i + 1, #keys)].r)
	return CFrame.new(takeSpline(keys, "p", t)) * ra:Lerp(rb, u)
end

SCENES.tsunami = function(st, at, cancelled)
	local rig = actor(st, "kaien")
	if not rig then
		return
	end
	local T = TSUNAMI_TAKE
	local END = T.pose[#T.pose].t
	local hand = rig.model:FindFirstChild("RightHand")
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
	local spout = mesh("TideSpout", Color3.fromRGB(120, 200, 255))
	local drops = {}
	local function spray(at0, n, speed, color)
		for i = 1, n do
			local d = make("Part", { Anchored = true, Shape = Enum.PartType.Ball, Size = Vector3.one * (0.3 + math.random() * 0.5), Color = (i % 3 == 0) and WHITE or (color or WATER), Material = Enum.Material.SmoothPlastic }, st.vp)
			table.insert(drops, { p = d, v = Vector3.new((math.random() - 0.5) * speed, speed * (0.5 + math.random() * 0.7), (math.random() - 0.5) * speed), at = at0 })
		end
	end
	local orbit = {}
	for i = 1, 10 do
		local o = make("Part", { Anchored = true, Shape = Enum.PartType.Ball, Size = Vector3.one * (0.25 + math.random() * 0.3), Color = (i % 2 == 0) and WHITE or Color3.fromRGB(120, 200, 255), Material = Enum.Material.SmoothPlastic, Transparency = 1 }, st.vp)
		table.insert(orbit, { p = o, a = i / 10 * math.pi * 2, r = 1.8 + math.random() * 0.8, y = (math.random() - 0.5) * 3 })
	end
	TweenService:Create(st.fade, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
	local fired = {}
	local function once(key, t, at0)
		if t >= at0 and not fired[key] then
			fired[key] = true
			return true
		end
		return false
	end
	local landed = false
	local lastT = 0
	while not cancelled() do
		local t = at()
		if t >= END then
			break
		end
		local dt = math.clamp(t - lastT, 0, 0.05)
		lastT = t
		-- him, the camera
		local root = takeRoot(T.pose, t)
		mods.AnimationController.poseModel(rig, takeJoints(T.pose, t), root)
		local rp = root.Position
		local feet = rp.Y - 3.2
		st.cam.CFrame = CFrame.lookAt(takeSpline(T.cam, "pos", t), takeSpline(T.cam, "look", t)) * CFrame.Angles(0, 0, rad(takeLin(T.cam, "roll", t, 0)))
		st.cam.FieldOfView = takeLin(T.cam, "fov", t, 70)
		-- the ball: on his hand, or along its path; flattened where it lands
		local bk = T.ball[(takeSeg(T.ball, t))]
		if not landed then
			if bk.hand and hand then
				st.ball.CFrame = hand.CFrame * CFrame.new(0, -bk.hand, bk.front or 0) -- (front: toward his chest side)
			else
				st.ball.CFrame = CFrame.new(takeSpline(T.ball, "pos", t))
			end
		end
		-- the typhoon: from the floor up to his feet, from the takeoff through the shots from below
		if spout then
			if t >= 0.88 and t < 2.45 then
				local h = math.max(0.6, feet + 0.3)
				local w = math.min(3.4, 0.8 + h * 0.45)
				spout.Size = Vector3.new(w, h, w)
				spout.CFrame = CFrame.new(rp.X, h / 2, rp.Z) * CFrame.Angles(0, t * 14, 0)
				spout.Transparency = 0.1 + 0.9 * math.max(math.clamp((0.98 - t) / 0.1, 0, 1), math.clamp((t - 2.3) / 0.15, 0, 1))
			else
				spout.Transparency = 1
			end
		end
		-- water circling him in the air
		local airborne = t >= 1.0 and t < 2.45
		for _, o in ipairs(orbit) do
			if airborne then
				local a = o.a + t * 6
				o.p.CFrame = CFrame.new(rp + Vector3.new(math.cos(a) * o.r, o.y, math.sin(a) * o.r))
				o.p.Transparency = 0
			else
				o.p.Transparency = 1
			end
		end
		-- the wave: rising behind him while he hangs over the tape, crashing after the hit
		if wave then
			local rise = math.clamp((t - 3.8) / 0.6, 0, 1)
			local fall = math.clamp((t - 5.75) / 0.9, 0, 1)
			local h = math.max(0.3, 12 * ease(rise) * (1 - 0.85 * fall))
			-- (the mesh is 1.35x deeper than tall: its front edge held 2.5 studs behind him, so all of
			-- it stays at his back until it crashes forward after the hit)
			local d = h * waveSize.Z / waveSize.Y
			local z = rp.Z - 2.5 - d / 2 + 3 * math.clamp((t - 5.6) / 0.5, 0, 1)
			local turn = CFrame.Angles(0, TIDE_TURN, 0)
			wave.Size = Vector3.new(14, h, d)
			wave.CFrame = CFrame.new(rp.X, h / 2, z) * turn
			wave.Transparency = (rise <= 0) and 1 or (0.1 + 0.9 * fall)
			if crest then
				crest.Size = Vector3.new(14, h * crestK, d)
				crest.CFrame = CFrame.new(rp.X, h * crestK / 2, z) * turn
				crest.Transparency = (rise <= 0) and 1 or fall
			end
		end
		-- the beats
		if once("toss", t, 0.8) then
			sound("BigSplash", 0.35)
		end
		if once("leap", t, 0.95) then
			sound("TsunamiRush", 0.55)
			spray(Vector3.new(rp.X, 0.4, rp.Z), 18, 16, Color3.fromRGB(140, 210, 255))
			flashScreen(st, Color3.fromRGB(200, 235, 255), 0.25, 0.3)
			speedLines(st, 22, WHITE, Vector2.new(0.5, 0.35))
			st.shakeUntil, st.shakeAmp = t + 0.25, 12
		end
		if once("rise", t, 1.3) then
			speedLines(st, 18, Color3.fromRGB(170, 220, 255))
		end
		if once("spread", t, 2.35) then
			ring(st, Vector2.new(0.5, 0.45), Color3.fromRGB(150, 210, 255), 520)
			flashScreen(st, WHITE, 0.15, 0.6)
		end
		if once("reach", t, 2.55) then
			speedLines(st, 26, WHITE)
			sound("BigSplash", 0.4)
		end
		if t >= 3.4 and t < 3.6 and math.random() < 0.6 then
			spray(st.ball.Position, 1, 3, Color3.fromRGB(180, 220, 255))
		end
		if once("over", t, 3.65) then
			flashScreen(st, WHITE, 0.15, 0.5)
		end
		if once("wave", t, 3.8) then
			sound("BigSplash", 0.8)
			flashScreen(st, Color3.fromRGB(60, 150, 230), 0.35, 0.35)
			spray(Vector3.new(rp.X, 0.5, rp.Z - 3.6), 24, 20)
			st.shakeUntil, st.shakeAmp = t + 0.35, 14
		end
		if once("hit", t, 5.6) then
			sound("TsunamiCrash", 0.85)
			impactFrame(st)
			speedLines(st, 30, WHITE, Vector2.new(0.5, 0.4))
			st.shakeUntil, st.shakeAmp = t + 0.3, 20
		end
		if not landed and t >= T.ball[#T.ball - 1].t then
			landed = true
			local p = st.ball.Position
			pancake(st.ball, Vector3.new(p.X, 0, p.Z))
			spray(Vector3.new(p.X, 0.6, p.Z), 40, 24)
			flashScreen(st, Color3.fromRGB(180, 225, 255), 0.3, 0.2)
			ring(st, Vector2.new(0.45, 0.7), WHITE, 700)
			st.shakeUntil, st.shakeAmp = t + 0.4, 22
			sound("BigSplash", 0.7)
		end
		for _, dd in ipairs(drops) do
			dd.v = dd.v + Vector3.new(0, -40, 0) * dt
			dd.at = dd.at + dd.v * dt
			dd.p.CFrame = CFrame.new(dd.at)
		end
		shakeStep(st, t)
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
