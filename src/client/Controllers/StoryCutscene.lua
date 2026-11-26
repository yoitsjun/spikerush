-- Story cutscenes: a full-screen moment played in the middle of a scene (StoryScript's
-- { cutscene = name } steps; StoryDialogue waits for it to end). Played in the real world on one of
-- our own courts (the owner, 2026-11-26: "they are so bad", "cant you reuse our maps", "do the
-- nationals arena"): the server keeps a copy of the court in ReplicatedStorage.CutsceneCourts
-- (ArenaBuilder.cutsceneCourt); the cutscene clones it far off the map (ORIGIN) with a crowd, puts
-- the court's lighting on for the one player watching, takes the camera, and gives it all back at the
-- end. The character and the ball are posed frame by frame, with flat 2D effects over the shot. (The owner, 2026-11-25, on chapter 4's final: "i want like a cutscene of him spiking", after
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
local Config = require(Shared.Config)
local Lighting = game:GetService("Lighting")

local StoryCutscene = {}
local mods

local player = Players.LocalPlayer
local make = Gui.make
local rad = math.rad
local YELLOW = Color3.fromRGB(255, 232, 40)
local WATER = Color3.fromRGB(40, 150, 230)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
-- where the cutscene's court stands: far off the real arena, so nobody's in it and nothing of the
-- live court shows (court coordinates as the game's: floor at y = 0, the net at z = 0 along x)
local ORIGIN = CFrame.new(0, 0, 1600)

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
	local skin = ball:FindFirstChild("Skin")
	if skin then
		-- (the volleyball's own mesh squashed, so it keeps its panels)
		skin.Size = Vector3.new(ball.Size.X * 1.9, ball.Size.Y * 0.28, ball.Size.Z * 1.9)
		ball.CFrame = CFrame.new(at.X, ball.Size.Y * 0.14, at.Z)
		return
	end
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

-- opts: speed (pitch), fade (seconds before it fades out: just the front of a long one)
local function sound(key, volume, opts)
	if mods and mods.AudioController then
		opts = opts or {}
		pcall(mods.AudioController.play, key, { volume = volume or 1, minGap = 0, speed = opts.speed, fade = opts.fade })
	end
end

-- the stage: the court cloned into the world at ORIGIN with its crowd and its lighting, the camera
-- taken (st.cam: CFrame and FieldOfView, set by the scenes, put on the real camera every frame, last
-- of everything that moves it), and a ScreenGui over it for the flat effects and the fades
local function stage()
	local gui = make("ScreenGui", { Name = "SpikeRushCutscene", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 120, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
	local shake = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, gui)
	local fx = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5, ClipsDescendants = true }, gui)
	local fade = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 9 }, gui)
	local world = Instance.new("Model")
	world.Name = "SpikeRushCutsceneWorld"
	world.Parent = workspace
	local st = { gui = gui, fx = fx, fade = fade, shake = shake, world = world, court = {}, undo = {} }
	-- every other screen (the menus, the story's own box) off while it plays, back after
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
			g.Enabled = false
			table.insert(st.undo, function()
				if g.Parent then
					g.Enabled = true
				end
			end)
		end
	end
	-- the court
	local id = (Config.Story and Config.Story.CutsceneCourt) or "Nationals"
	local courts = ReplicatedStorage:WaitForChild("CutsceneCourts", 10)
	local src = courts and courts:WaitForChild(id, 10)
	if src then
		local c = src:Clone()
		local light = c:FindFirstChild("Light")
		if light then
			light.Parent = nil
		end
		c:PivotTo(ORIGIN * c:GetPivot())
		c.Parent = world
		-- its lighting, the player's own put back after
		if light then
			for k, v in pairs(light:GetAttributes()) do
				local okGet, before = pcall(function()
					return Lighting[k]
				end)
				if okGet then
					table.insert(st.undo, function()
						Lighting[k] = before
					end)
					pcall(function()
						Lighting[k] = v
					end)
				end
			end
			local ours = {}
			for _, e in ipairs(light:GetChildren()) do
				ours[e.ClassName] = e
			end
			for _, e in ipairs(Lighting:GetChildren()) do
				if e:IsA("PostEffect") then
					local was = e.Enabled
					e.Enabled = false
					table.insert(st.undo, function()
						e.Enabled = was
					end)
				elseif e:IsA("Atmosphere") and ours.Atmosphere then
					-- (one atmosphere at a time: the court's values on the one there)
					local keep = {}
					for _, k in ipairs({ "Density", "Offset", "Color", "Decay", "Glare", "Haze" }) do
						keep[k] = e[k]
						e[k] = ours.Atmosphere[k]
					end
					table.insert(st.undo, function()
						for k, v in pairs(keep) do
							e[k] = v
						end
					end)
					ours.Atmosphere:Destroy()
					ours.Atmosphere = nil
				end
			end
			for _, e in pairs(ours) do
				e.Parent = Lighting
				table.insert(st.undo, function()
					e:Destroy()
				end)
			end
			light:Destroy()
		end
		-- the crowd in its stands
		if mods.CrowdController and mods.CrowdController.crowdAt then
			local crowdFolder = Instance.new("Folder")
			crowdFolder.Name = "Crowd"
			crowdFolder.Parent = world
			local ok, update = pcall(mods.CrowdController.crowdAt, id, crowdFolder, ORIGIN)
			if ok then
				st.crowd = update
			end
		end
	end
	-- brighter than the court plays (a night hall): more exposure, and a soft fill light riding with
	-- the camera so whoever's in the shot is lit
	local exBefore = Lighting.ExposureCompensation
	Lighting.ExposureCompensation = exBefore + 0.55
	table.insert(st.undo, function()
		Lighting.ExposureCompensation = exBefore
	end)
	st.fill = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1, Size = Vector3.one * 0.2, CFrame = ORIGIN }, world)
	make("PointLight", { Brightness = 1.6, Range = 26, Color = Color3.fromRGB(255, 244, 228), Shadows = false }, st.fill)
	-- a grade the scenes can set (darker for the thunderclap's run-up)
	st.grade = Instance.new("ColorCorrectionEffect")
	st.grade.Name = "SpikeRushCutsceneGrade"
	st.grade.Parent = Lighting
	-- the ball
	st.ball = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, Shape = Enum.PartType.Ball, Size = Vector3.new(1.9, 1.9, 1.9), CFrame = ORIGIN * CFrame.new(0, -20, 0), Color = Color3.fromRGB(250, 222, 70), Material = Enum.Material.SmoothPlastic }, world) -- (the owner: "make the ball bigger")
	-- (the game's volleyball on it: the owner, "give the ball a skin, not just a yellow ball")
	local tmpl = Assets.toolbox("Models.Volleyball")
	local srcBall = tmpl and (tmpl:IsA("BasePart") and tmpl or tmpl:FindFirstChildWhichIsA("BasePart", true))
	if srcBall then
		local skin = Assets.sanitize(srcBall:Clone())
		if skin and skin:IsA("BasePart") then
			skin.Name = "Skin"
			skin.Anchored = false
			skin.CanCollide = false
			skin.CanQuery = false
			skin.Massless = true
			skin.Size = st.ball.Size
			skin.CFrame = st.ball.CFrame
			skin.Parent = st.ball
			make("WeldConstraint", { Part0 = st.ball, Part1 = skin }, skin)
			st.ball.Transparency = 1
		end
	end
	-- the camera
	local cam = workspace.CurrentCamera
	local was = { type = cam.CameraType, cf = cam.CFrame, fov = cam.FieldOfView, subject = cam.CameraSubject }
	st.cam = { CFrame = cam.CFrame, FieldOfView = 70 }
	local t0 = os.clock()
	RunService:BindToRenderStep("SpikeRushCutsceneCam", Enum.RenderPriority.Last.Value, function()
		cam.CameraType = Enum.CameraType.Scriptable
		local cf = st.cam.CFrame
		if st.shakeCF then
			cf = cf * st.shakeCF
		end
		cam.CFrame = cf
		cam.FieldOfView = st.cam.FieldOfView
		st.fill.CFrame = cf * CFrame.new(0, 1.5, -2.5)
		if st.crowd then
			pcall(st.crowd, os.clock() - t0, st.excite or 0.15)
		end
	end)
	table.insert(st.undo, function()
		RunService:UnbindFromRenderStep("SpikeRushCutsceneCam")
		cam.CameraType = was.type
		cam.CameraSubject = was.subject
		cam.CFrame = was.cf
		cam.FieldOfView = was.fov
	end)
	return st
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
		local a = (st.shakeAmp or 10) * 0.012
		st.shakeCF = CFrame.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0) * CFrame.Angles(0, 0, (math.random() - 0.5) * a * 0.06)
	else
		st.shakeCF = nil
	end
end

-- the character on the court, posed by the frame
local HEADLESS = { yejun = true }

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
	rig.model.Parent = st.world
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	-- (its body colours, set on the parts too)
	local bc = model:FindFirstChildOfClass("BodyColors")
	if bc then
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") then
				local n = p.Name
				p.Color = (n == "Head" or n:find("Arm") or n:find("Hand")) and bc.HeadColor3 or (n:find("Torso") and bc.TorsoColor3 or bc.LeftLegColor3)
			end
		end
	end
	-- (the owner: "he's bald... give him headless": YeJun's avatar is Headless, so his cutscene
	-- body hides its head and face, as on his own avatar)
	if HEADLESS[id] then
		local head = model:FindFirstChild("Head")
		if head then
			head.Transparency = 1
			for _, d in ipairs(head:GetDescendants()) do
				if d:IsA("Decal") then
					d.Transparency = 1
				end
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
		{ t = 0, p = { -15, 3.2, -3.2 }, r = { 0, 90, 0 }, j = { LeftHip = { 4, 0, 0 }, LeftShoulder = { -12, 0, -6 }, Neck = { 8, 0, 0 }, RightHip = { -4, 0, 0 }, RightShoulder = { 160, 0, 0 } } }, -- toss
		{ t = 0.75, p = { -15, 3.2, -3.2 }, r = { 0, 90, 0 }, j = { LeftHip = { 4, 0, 0 }, LeftShoulder = { -12, 0, -6 }, Neck = { 8, 0, 0 }, RightHip = { -4, 0, 0 }, RightShoulder = { 160, 0, 0 } } }, -- toss
		{ t = 0.85, p = { -15, 3.294, -3.2 }, r = { 0, 90, 0 }, j = { LeftHip = { 4, 0, 0 }, LeftShoulder = { -20, 0, -6 }, Neck = { 18, 0, 0 }, RightHip = { -4, 0, 0 }, RightShoulder = { 178, 0, 4 } } }, -- tossed
		{ t = 0.9, p = { -15, 3.12, -3.2 }, r = { 0, 112, 0 }, j = { LeftHip = { 50, 0, 0 }, LeftKnee = { -75, 0, 0 }, LeftShoulder = { -50, 0, -10 }, Neck = { 10, 0, 0 }, RightHip = { 50, 0, 0 }, RightKnee = { -75, 0, 0 }, RightShoulder = { -50, 0, 10 }, Waist = { -22, 0, 0 } } }, -- dip
		{ t = 0.95, p = { -15, 3.12, -3.2 }, r = { 0, 135, 0 }, j = { LeftHip = { 50, 0, 0 }, LeftKnee = { -75, 0, 0 }, LeftShoulder = { -50, 0, -10 }, Neck = { 10, 0, 0 }, RightHip = { 50, 0, 0 }, RightKnee = { -75, 0, 0 }, RightShoulder = { -50, 0, 10 }, Waist = { -22, 0, 0 } } }, -- dip
		{ t = 1, p = { -15, 6.205, -3.1 }, r = { 0, 160, 0 }, j = { LeftHip = { 6, 0, 0 }, LeftKnee = { -8, 0, 0 }, LeftShoulder = { 40, 0, -60 }, Neck = { 6, 0, 0 }, RightHip = { -6, 0, 0 }, RightKnee = { -8, 0, 0 }, RightShoulder = { 40, 0, 60 }, Waist = { 6, 0, 0 } } }, -- lift
		{ t = 1.05, p = { -15, 13.153, -3 }, r = { 0, 180, 0 }, j = { LeftHip = { 6, 0, 0 }, LeftKnee = { -8, 0, 0 }, LeftShoulder = { 40, 0, -60 }, Neck = { 6, 0, 0 }, RightHip = { -6, 0, 0 }, RightKnee = { -8, 0, 0 }, RightShoulder = { 40, 0, 60 }, Waist = { 6, 0, 0 } } }, -- lift
		{ t = 1.15, p = { -15, 14.843, -3.4 }, r = { 0, -135, 0 }, j = { LeftElbow = { 10, 0, 0 }, LeftHip = { 26, 0, -4 }, LeftKnee = { -12, 0, 0 }, LeftShoulder = { 20, 0, -112 }, Neck = { 4, 0, 0 }, RightElbow = { 10, 0, 0 }, RightHip = { -16, 0, 4 }, RightKnee = { -20, 0, 0 }, RightShoulder = { 20, 0, 112 }, Waist = { 8, 0, 0 } } }, -- wings
		{ t = 1.25, p = { -15, 15.219, -3.3 }, r = { 0, -90, 0 }, j = { LeftElbow = { 10, 0, 0 }, LeftHip = { 26, 0, -4 }, LeftKnee = { -12, 0, 0 }, LeftShoulder = { 20, 0, -112 }, Neck = { 4, 0, 0 }, RightElbow = { 10, 0, 0 }, RightHip = { -16, 0, 4 }, RightKnee = { -20, 0, 0 }, RightShoulder = { 20, 0, 112 }, Waist = { 8, 0, 0 } } }, -- wings
		{ t = 2.35, p = { -15, 15.594, -3.2 }, r = { 0, -90, 0 }, j = { LeftElbow = { 10, 0, 0 }, LeftHip = { 26, 0, -4 }, LeftKnee = { -12, 0, 0 }, LeftShoulder = { 20, 0, -112 }, Neck = { 4, 0, 0 }, RightElbow = { 10, 0, 0 }, RightHip = { -16, 0, 4 }, RightKnee = { -20, 0, 0 }, RightShoulder = { 20, 0, 112 }, Waist = { 8, 0, 0 } } }, -- wings
		{ t = 2.4, p = { -15, 14.468, -3.1 }, r = { 0, -135, 0 }, j = { LeftElbow = { 4, 0, 0 }, LeftHip = { 42, 0, -10 }, LeftKnee = { -90, 0, 0 }, LeftShoulder = { 168, 0, -10 }, Neck = { 22, -8, 0 }, RightElbow = { 90, 0, 0 }, RightHip = { 18, 0, 10 }, RightKnee = { -95, 0, 0 }, RightShoulder = { 82.4, 13, 120.9 }, Waist = { 22, 18, 0 } } }, -- reach
		{ t = 2.55, p = { -15, 13.529, -2.5 }, r = { 0, 180, 0 }, j = { LeftElbow = { 4, 0, 0 }, LeftHip = { 42, 0, -10 }, LeftKnee = { -90, 0, 0 }, LeftShoulder = { 168, 0, -10 }, Neck = { 22, -8, 0 }, RightElbow = { 90, 0, 0 }, RightHip = { 18, 0, 10 }, RightKnee = { -95, 0, 0 }, RightShoulder = { 82.4, 13, 120.9 }, Waist = { 22, 18, 0 } } }, -- reach
		{ t = 3.4, p = { -15, 12.59, -2.45 }, r = { 0, 180, 0 }, j = { LeftElbow = { 4, 0, 0 }, LeftHip = { 42, 0, -10 }, LeftKnee = { -90, 0, 0 }, LeftShoulder = { 168, 0, -10 }, Neck = { 22, -8, 0 }, RightElbow = { 90, 0, 0 }, RightHip = { 18, 0, 10 }, RightKnee = { -95, 0, 0 }, RightShoulder = { 82.4, 13, 120.9 }, Waist = { 22, 18, 0 } } }, -- reach
		{ t = 3.65, p = { -15, 10.43, -2.4 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 8, 0, -6 }, LeftKnee = { -14, 0, 0 }, LeftShoulder = { 40, 0, -30 }, Neck = { 6, 0, 0 }, RightElbow = { 2, 0, 0 }, RightHip = { 2, 0, 6 }, RightKnee = { -18, 0, 0 }, RightShoulder = { 176, 0, -12 }, Waist = { 4, 0, 0 } } }, -- hang
		{ t = 5.55, p = { -15, 10.336, -2.4 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 8, 0, -6 }, LeftKnee = { -14, 0, 0 }, LeftShoulder = { 40, 0, -30 }, Neck = { 6, 0, 0 }, RightElbow = { 2, 0, 0 }, RightHip = { 2, 0, 6 }, RightKnee = { -18, 0, 0 }, RightShoulder = { 176, 0, -12 }, Waist = { 4, 0, 0 } } }, -- hang
		{ t = 5.6, p = { -15, 10.336, -2.6 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 36, 0, -4 }, LeftKnee = { -30, 0, 0 }, LeftShoulder = { -20, 0, -24 }, Neck = { -6, 0, 0 }, RightElbow = { 6, 0, 0 }, RightHip = { 24, 0, 4 }, RightKnee = { -36, 0, 0 }, RightShoulder = { 70, 0, 6 }, Waist = { -26, 0, 0 } } }, -- hit
		{ t = 5.7, p = { -15, 6.956, -2.6 }, r = { 0, 180, 0 }, j = { LeftElbow = { 20, 0, 0 }, LeftHip = { 36, 0, -4 }, LeftKnee = { -30, 0, 0 }, LeftShoulder = { -20, 0, -24 }, Neck = { -6, 0, 0 }, RightElbow = { 6, 0, 0 }, RightHip = { 24, 0, 4 }, RightKnee = { -36, 0, 0 }, RightShoulder = { 70, 0, 6 }, Waist = { -26, 0, 0 } } }, -- hit
		{ t = 5.8, p = { -15, 3.388, -2.5 }, r = { 0, 180, 0 }, j = { LeftElbow = { 24, 0, 0 }, LeftHip = { 70, 0, -8 }, LeftKnee = { -100, 0, 0 }, LeftShoulder = { -24, 0, -20 }, Neck = { 18, 0, 0 }, RightElbow = { 30, 0, 0 }, RightHip = { 50, 0, 8 }, RightKnee = { -80, 0, 0 }, RightShoulder = { 30, 0, 14 }, Waist = { -30, 0, 0 } } }, -- land
		{ t = 6.95, p = { -15, 3.388, -2.5 }, r = { 0, 180, 0 }, j = { LeftElbow = { 24, 0, 0 }, LeftHip = { 70, 0, -8 }, LeftKnee = { -100, 0, 0 }, LeftShoulder = { -24, 0, -20 }, Neck = { 18, 0, 0 }, RightElbow = { 30, 0, 0 }, RightHip = { 50, 0, 8 }, RightKnee = { -80, 0, 0 }, RightShoulder = { 30, 0, 14 }, Waist = { -30, 0, 0 } } }, -- land
	},
	cam = {
		{ t = 0, pos = { -15.46, 5.26, -8.1 }, look = { -15.46, 5.56, -1.2 }, roll = 0, fov = 70 },
		{ t = 0.75, pos = { -15.43, 5.6, -6.8 }, look = { -15.43, 5.9, -1.2 }, roll = 0, fov = 70 },
		{ t = 0.85, pos = { -15.3, 5.544, -6.1 }, look = { -15.6, 6.244, -1.2 }, roll = 0, fov = 70 },
		{ t = 0.95, pos = { -15.6, 5.4, -6 }, look = { -29, 5.6, -2.2 }, roll = 0, fov = 70 },
		{ t = 1.05, pos = { -18, 6.653, -5.2 }, look = { -12, 18.653, -3 }, roll = 0, fov = 70 },
		{ t = 1.15, pos = { -11, 7.443, -4.7 }, look = { -7, 5.443, -3.7 }, roll = 0, fov = 70 },
		{ t = 1.25, pos = { -6, 6.219, -4.2 }, look = { 5, 6.019, -3.7 }, roll = 0, fov = 70 },
		{ t = 1.3, pos = { -1, 5.977, -3.9 }, look = { -15, 10.127, -3.3 }, roll = 0, fov = 70 },
		{ t = 1.35, pos = { -4, 6.235, -3.7 }, look = { -15, 12.635, -3.3 }, roll = 25, fov = 70 },
		{ t = 1.4, pos = { -12.4, 11.643, -3.6 }, look = { -15, 14.643, -2.5 }, roll = 10, fov = 70 },
		{ t = 1.5, pos = { -12.4, 13.059, -5.3 }, look = { -14.7, 13.859, -3.4 }, roll = 0, fov = 70 },
		{ t = 1.95, pos = { -11.8, 12.73, -4.9 }, look = { -14.8, 14.13, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.2, pos = { -11, 12.17, -3.7 }, look = { -15, 15.37, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.3, pos = { -10.6, 12.586, -3.4 }, look = { -15, 15.586, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.35, pos = { -10, 15.194, -3.3 }, look = { -15, 15.494, -3.3 }, roll = 0, fov = 70 },
		{ t = 2.4, pos = { -13, 13.868, -2 }, look = { -14, 12.768, -0.2 }, roll = 0, fov = 70 },
		{ t = 2.5, pos = { -14.2, 8.975, -1.8 }, look = { -14.4, 4.975, -1.7 }, roll = 0, fov = 70 },
		{ t = 2.55, pos = { -13.8, 8.229, -5.2 }, look = { -15, 13.829, -2.5 }, roll = 0, fov = 70 },
		{ t = 2.8, pos = { -12.7, 8.699, -9.5 }, look = { -12, 14.499, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.3, pos = { -12.5, 8.241, -9.9 }, look = { -12, 13.941, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.4, pos = { -16, 11.79, -0.05 }, look = { -15.6, 13.59, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.5, pos = { -14, 12.486, 2.6 }, look = { -14.9, 12.986, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.6, pos = { -14.6, 11.882, 4.8 }, look = { -14.9, 12.682, -2.5 }, roll = 0, fov = 70 },
		{ t = 3.65, pos = { -14.6, 11.58, 3.2 }, look = { -15, 11.78, -2.4 }, roll = -3, fov = 70, cut = true },
		{ t = 3.7, pos = { -14.6, 11.579, 3.4 }, look = { -15, 11.779, -2.4 }, roll = 0, fov = 70 },
		{ t = 5.55, pos = { -14.6, 11.336, 10.3 }, look = { -15, 11.636, -2.4 }, roll = 0, fov = 70 },
		{ t = 5.6, pos = { -14.4, 0.8, 6.5 }, look = { -14.6, 6, -3 }, roll = 0, fov = 70, cut = true },
		{ t = 6.95, pos = { -14.4, 0.8, 6.5 }, look = { -14.6, 6, -3 }, roll = 0, fov = 70 },
	},
	ball = {
		{ t = 0, pos = { -15, 6.8, -3.2 }, hand = 1.1 },
		{ t = 0.75, pos = { -15, 6.8, -3.2 }, hand = 1.1 },
		{ t = 0.8, pos = { -15.3, 7.622, -3.2 } },
		{ t = 0.9, pos = { -15.4, 10.5, -3.1 } },
		{ t = 1.05, pos = { -15.4, 20.653, -3 } },
		{ t = 2.5, pos = { -14, 17.975, -1.7 } },
		{ t = 2.8, pos = { -12.5, 17.999, -2.2 } },
		{ t = 3.3, pos = { -12.6, 17.441, -2.2 } },
		{ t = 3.5, pos = { -15.8, 14.986, -2 } },
		{ t = 3.6, pos = { -16.1, 13.982, -2.4 }, hand = 0.5, front = 1 },
		{ t = 5.6, pos = { -16.1, 13.736, -1.2 }, hand = 0.5, front = 1 },
		{ t = 5.65, pos = { -15.6, 5, 0.9 } },
		{ t = 5.7, pos = { -15.6, 0.65, 1.6 } },
		{ t = 6.95, pos = { -15.6, 0.65, 1.6 } },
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
		m.CanCollide = false
		m.CanQuery = false
		m.CastShadow = false
		m.Parent = st.world
		return m, src.Size
	end
	local wave, waveSize = mesh("TideWave", WATER)
	local crest, crestSize = mesh("TideCrest", WHITE)
	local crestK = (crestSize and waveSize) and crestSize.Y / waveSize.Y or 1
	local spout = mesh("TideSpout", Color3.fromRGB(120, 200, 255))
	local drops = {}
	local function spray(at0, n, speed, color)
		for i = 1, n do
			local d = make("Part", { Anchored = true, Shape = Enum.PartType.Ball, Size = Vector3.one * (0.3 + math.random() * 0.5), Color = (i % 3 == 0) and WHITE or (color or WATER), Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false, CastShadow = false }, st.world)
			table.insert(drops, { p = d, v = Vector3.new((math.random() - 0.5) * speed, speed * (0.5 + math.random() * 0.7), (math.random() - 0.5) * speed), at = at0 })
		end
	end
	local orbit = {}
	for i = 1, 10 do
		local o = make("Part", { Anchored = true, Shape = Enum.PartType.Ball, Size = Vector3.one * (0.25 + math.random() * 0.3), Color = (i % 2 == 0) and WHITE or Color3.fromRGB(120, 200, 255), Material = Enum.Material.SmoothPlastic, Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false }, st.world)
		table.insert(orbit, { p = o, a = i / 10 * math.pi * 2, r = 1.8 + math.random() * 0.8, y = (math.random() - 0.5) * 3 })
	end
	TweenService:Create(st.fade, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
	sound("CrowdServe", 0.45, { fade = 2.4 }) -- (the arena swelling as it starts)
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
		local root = ORIGIN * takeRoot(T.pose, t)
		mods.AnimationController.poseModel(rig, takeJoints(T.pose, t), root)
		local rp = root.Position
		local feet = rp.Y - 3.2
		st.cam.CFrame = ORIGIN * CFrame.lookAt(takeSpline(T.cam, "pos", t), takeSpline(T.cam, "look", t)) * CFrame.Angles(0, 0, rad(takeLin(T.cam, "roll", t, 0)))
		st.cam.FieldOfView = takeLin(T.cam, "fov", t, 70)
		-- the ball: on his hand, or along its path; flattened where it lands
		local bk = T.ball[(takeSeg(T.ball, t))]
		if not landed then
			if bk.hand and hand then
				st.ball.CFrame = hand.CFrame * CFrame.new(0, -bk.hand, bk.front or 0) -- (front: toward his chest side)
			else
				st.ball.CFrame = ORIGIN * CFrame.new(takeSpline(T.ball, "pos", t)) * CFrame.Angles(t * 9, t * 4, 0) -- (spinning in flight)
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
			local h = math.max(0.3, 17 * ease(rise) * (1 - 0.85 * fall))
			-- (the mesh is 1.35x deeper than tall: its front edge held 2.5 studs behind him, so all of
			-- it stays at his back until it crashes forward after the hit)
			local d = h * waveSize.Z / waveSize.Y
			local z = rp.Z - 2.5 - d / 2 + 3 * math.clamp((t - 5.6) / 0.5, 0, 1)
			local turn = CFrame.Angles(0, TIDE_TURN, 0)
			wave.Size = Vector3.new(18, h, d)
			wave.CFrame = CFrame.new(rp.X, h / 2, z) * turn
			wave.Transparency = (rise <= 0) and 1 or (0.1 + 0.9 * fall)
			if crest then
				crest.Size = Vector3.new(18, h * crestK, d)
				crest.CFrame = CFrame.new(rp.X, h * crestK / 2, z) * turn
				crest.Transparency = (rise <= 0) and 1 or fall
			end
		end
		-- the beats
		if once("toss", t, 0.8) then
			sound("Toss", 0.7)
			sound("BigSplash", 0.25)
		end
		if once("plant", t, 0.86) then
			sound("Squeak", 1.1)
		end
		if once("leap", t, 0.95) then
			sound("TsunamiRush", 0.55)
			sound("TornadoBurst", 0.55) -- (the typhoon spinning up under him)
			sound("Boom", 0.6)
			spray(Vector3.new(rp.X, 0.4, rp.Z), 18, 16, Color3.fromRGB(140, 210, 255))
			flashScreen(st, Color3.fromRGB(200, 235, 255), 0.25, 0.3)
			speedLines(st, 22, WHITE, Vector2.new(0.5, 0.35))
			st.shakeUntil, st.shakeAmp = t + 0.25, 12
		end
		if once("rise", t, 1.3) then
			sound("TornadoHowl", 0.35, { fade = 0.95, speed = 1.15 }) -- (the spout whistling round him)
			speedLines(st, 18, Color3.fromRGB(170, 220, 255))
		end
		if once("spread", t, 2.35) then
			sound("Whoosh", 0.7) -- (the spout blown apart)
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
			sound("Whoosh", 0.45, { speed = 0.85 })
			flashScreen(st, WHITE, 0.15, 0.5)
		end
		if once("wave", t, 3.8) then
			sound("BigSplash", 0.8)
			sound("TsunamiRush", 0.75, { speed = 0.9 }) -- (the wall of water rising at his back)
			sound("ScoreRumble", 0.35, { fade = 1.4 })
		end
		if once("build", t, 5.6 - 1.07) then
			sound("BlackHoleSuck", 0.55) -- (swelling to a hard stop on the hit)
			flashScreen(st, Color3.fromRGB(60, 150, 230), 0.35, 0.35)
			spray(Vector3.new(rp.X, 0.5, rp.Z - 3.6), 24, 20)
			st.shakeUntil, st.shakeAmp = t + 0.35, 14
		end
		if once("hit", t, 5.6) then
			st.excite = 1
			sound("TsunamiCrash", 0.85)
			sound("Spike", 1, { speed = 0.85 }) -- (the crack of it, deeper)
			sound("BlackHoleBoom", 0.55)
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
			sound("FloorHitHeavy", 1)
			sound("CrowdCheer", 0.85)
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

-- A textured effect card from FxMeshes (VFXController's way: a part wearing the mesh, its white
-- texture tinted by VertexColor, Neon), at `cf`, growing from `from` to `to` times its size over
-- `life` while it fades out from `alpha`; spin = degrees turned about its up axis meanwhile.
local function card(st, name, cf, color, from, to, life, opts)
	local fxm = ReplicatedStorage:FindFirstChild("FxMeshes")
	local t = fxm and fxm:FindFirstChild(name)
	if not (t and t:IsA("MeshPart")) then
		return nil
	end
	opts = opts or {}
	local p = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Size = Vector3.one * 0.05, Material = Enum.Material.Neon }, st.world)
	local glow = opts.glow or 1.6
	local sm = make("SpecialMesh", { MeshType = Enum.MeshType.FileMesh, MeshId = t.MeshId, TextureId = t.TextureID, VertexColor = Vector3.new(color.R * glow, color.G * glow, color.B * glow) }, p)
	local native = t.MeshSize.Magnitude > 0 and t.MeshSize or t.Size
	local function scaleOf(k)
		return Vector3.new(t.Size.X / native.X, t.Size.Y / native.Y, t.Size.Z / native.Z) * k
	end
	local function place(k, turn)
		local c = cf * CFrame.Angles(0, rad(turn or 0), 0)
		if opts.base then
			c = c * CFrame.new(0, t.Size.Y * k / 2, 0)
		end
		return c
	end
	p.Transparency = math.max(opts.alpha or 0, 0.02)
	sm.Scale = scaleOf(from)
	p.CFrame = place(from, 0)
	local info = TweenInfo.new(life, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(sm, info, { Scale = scaleOf(to) }):Play()
	TweenService:Create(p, info, { CFrame = place(to, opts.spin or 0) }):Play()
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(life + 0.05, p.Destroy, p)
	return p, sm
end

-- a jagged 3D bolt of neon bars from a to b (world points), gone after `life`
local function bolt3d(st, a, b, color, thick, life, kinks)
	kinks = kinks or 7
	local pts = { a }
	local d = b - a
	local side = d:Cross(Vector3.new(0, 0, 1))
	if side.Magnitude < 1e-3 then
		side = Vector3.new(1, 0, 0)
	end
	side = side.Unit
	local side2 = d:Cross(side).Unit
	for i = 1, kinks - 1 do
		local k = i / kinks
		local jitter = d.Magnitude * 0.09
		table.insert(pts, a + d * k + side * (math.random() - 0.5) * 2 * jitter + side2 * (math.random() - 0.5) * jitter)
	end
	table.insert(pts, b)
	for i = 1, #pts - 1 do
		local p, q = pts[i], pts[i + 1]
		local bar = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = color, Size = Vector3.new(thick, thick, (q - p).Magnitude + thick * 0.5), CFrame = CFrame.lookAt((p + q) / 2, q) }, st.world)
		task.delay(life, bar.Destroy, bar)
	end
end

-- YeJun's thunder spike (the owner's references, 2026-11-25: two clips of Nishikawa's thunder spike
-- from The Spike, "i want the black thunderclap and then a cut to black"; 2026-11-26: "lets work on
-- enhancing yejun"). Seen from the open side like that game, the stands behind him: the set and his
-- run-up; the takeoff (a white shockwave ring on the floor, red cracks, a dark streak left standing
-- from the floor up to him); a yellow bolt climbing from the floor as he rises; the white swirl round
-- him at the top and the hit; black, with a yellow lightning sigil and his figure drawn in yellow,
-- shards slicing across; the court tilted, the ball's path a thick yellow beam into the far floor
-- and out again in a V, dust bursting where it struck, shards still flying; the cut to black.
-- (2026-11-26, a third clip for the run-up: "like the run up i want": wide from the side, he waits
-- deep in his court while the pass comes in and Isao jump-sets it high; three long strides and a
-- deep low plant, arms swung back; a cut in close and low as he explodes up off the floor ring; the
-- camera rising with him until the stands fill the frame, and a long hang up there, arm up, before
-- the swing)
local THUNDER_POSES = {
	ready = { Waist = { -12, 0, 0 }, Neck = { 8, 0, 0 }, RightShoulder = { 20, 0, 10 }, LeftShoulder = { 20, 0, -10 }, RightElbow = { 40, 0, 0 }, LeftElbow = { 40, 0, 0 }, RightHip = { 30, 0, 4 }, RightKnee = { -38, 0, 0 }, LeftHip = { 30, 0, -4 }, LeftKnee = { -38, 0, 0 } },
	runA = { Waist = { -10, 0, 0 }, Neck = { 6, 0, 0 }, RightShoulder = { -25, 0, 8 }, LeftShoulder = { 35, 0, -8 }, RightElbow = { 70, 0, 0 }, LeftElbow = { 70, 0, 0 }, RightHip = { 45, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftHip = { -25, 0, 0 }, LeftKnee = { -55, 0, 0 } },
	runB = { Waist = { -10, 0, 0 }, Neck = { 6, 0, 0 }, RightShoulder = { 35, 0, 8 }, LeftShoulder = { -25, 0, -8 }, RightElbow = { 70, 0, 0 }, LeftElbow = { 70, 0, 0 }, RightHip = { -25, 0, 0 }, RightKnee = { -55, 0, 0 }, LeftHip = { 45, 0, 0 }, LeftKnee = { -30, 0, 0 } },
	reach = { Waist = { -14, 0, 0 }, Neck = { 10, 0, 0 }, RightShoulder = { 75, 0, 10 }, LeftShoulder = { 75, 0, -10 }, RightElbow = { 25, 0, 0 }, LeftElbow = { 25, 0, 0 }, RightHip = { 50, 0, 0 }, RightKnee = { -15, 0, 0 }, LeftHip = { -30, 0, 0 }, LeftKnee = { -60, 0, 0 } },
	swing = { Waist = { -30, 0, 0 }, Neck = { 22, 0, 0 }, RightShoulder = { -80, 0, 10 }, LeftShoulder = { -80, 0, -10 }, RightElbow = { 5, 0, 0 }, LeftElbow = { 5, 0, 0 }, RightHip = { 60, 0, 0 }, RightKnee = { -20, 0, 0 }, LeftHip = { -35, 0, 0 }, LeftKnee = { -45, 0, 0 } },
	plant = { Waist = { -24, 0, 0 }, Neck = { 18, 0, 0 }, RightShoulder = { -35, 0, 10 }, LeftShoulder = { -35, 0, -10 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 10, 0, 0 }, RightHip = { 58, 0, 0 }, RightKnee = { -85, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -75, 0, 0 } },
	plant2 = { Waist = { -16, 0, 0 }, Neck = { 14, 0, 0 }, RightShoulder = { 35, 0, 10 }, LeftShoulder = { 35, 0, -10 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 10, 0, 0 }, RightHip = { 45, 0, 0 }, RightKnee = { -65, 0, 0 }, LeftHip = { 40, 0, 0 }, LeftKnee = { -60, 0, 0 } },
	lift = { Waist = { -4, 0, 0 }, Neck = { 10, 0, 0 }, RightShoulder = { 135, 0, 10 }, LeftShoulder = { 135, 0, -10 }, RightHip = { 10, 0, 0 }, RightKnee = { -15, 0, 0 }, LeftHip = { 4, 0, 0 }, LeftKnee = { -10, 0, 0 } },
	rise = { Waist = { -8, 0, 0 }, Neck = { 16, 0, 0 }, RightShoulder = { 172, 0, 16 }, LeftShoulder = { 168, 0, -16 }, RightHip = { 6, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftHip = { 14, 0, 0 }, LeftKnee = { -45, 0, 0 } },
	-- (the spike pose the owner settled for Kaien's reach: the right arm cocked, the left at the ball)
	cock = { Waist = { 10, -20, 0 }, Neck = { 18, 10, 0 }, RightShoulder = { 90, 0, 143.13 }, RightElbow = { 90, 0, 0 }, LeftShoulder = { 140, 0, -8 }, LeftElbow = { 4, 0, 0 }, RightHip = { -20, 0, 6 }, RightKnee = { -105, 0, 0 }, LeftHip = { 14, 0, -4 }, LeftKnee = { -30, 0, 0 } },
	hit = { Waist = { -26, -10, 0 }, Neck = { -6, 0, 0 }, RightShoulder = { 75, 0, 6 }, RightElbow = { 6, 0, 0 }, LeftShoulder = { -20, 0, -24 }, LeftElbow = { 20, 0, 0 }, LeftHip = { 36, 0, -4 }, LeftKnee = { -30, 0, 0 }, RightHip = { 24, 0, 4 }, RightKnee = { -36, 0, 0 } },
	-- Isao, the setter
	sready = { Waist = { 8, 0, 0 }, RightShoulder = { 70, 0, 18 }, LeftShoulder = { 70, 0, -18 }, RightElbow = { 60, 0, 0 }, LeftElbow = { 60, 0, 0 }, RightHip = { 20, 0, 4 }, RightKnee = { -28, 0, 0 }, LeftHip = { 20, 0, -4 }, LeftKnee = { -28, 0, 0 } },
	sset = { Waist = { -6, 0, 0 }, Neck = { 18, 0, 0 }, RightShoulder = { 178, 0, 10 }, LeftShoulder = { 178, 0, -10 }, RightElbow = { 8, 0, 0 }, LeftElbow = { 8, 0, 0 }, RightHip = { 6, 0, 0 }, RightKnee = { -14, 0, 0 }, LeftHip = { 6, 0, 0 }, LeftKnee = { -14, 0, 0 } },
}
local function tk(t, pose, p, r)
	return { t = t, p = p, r = r, j = THUNDER_POSES[pose] }
end
local THUNDER = { TAKEOFF = 1.78, HIT = 3.45, BACK = 4.3, END = 5.3, SQUEAK = { 1.42, 1.56 } }
local THUNDER_TAKE = {
	pose = {
		tk(0, "ready", { 5, 3.03, -21 }, { 0, 180, 0 }),
		tk(0.4, "ready", { 5, 3.03, -21 }, { 0, 180, 0 }),
		tk(0.55, "runA", { 5, 2.88, -19.6 }, { 0, 180, 0 }),
		tk(0.72, "runB", { 5, 2.88, -17.6 }, { 0, 180, 0 }),
		tk(0.88, "runA", { 5, 2.88, -15.4 }, { 0, 180, 0 }),
		tk(1.03, "reach", { 5, 2.67, -13.0 }, { 0, 180, 0 }),
		-- (the penultimate step: the arms all the way back)
		tk(1.2, "swing", { 5, 2.48, -10.2 }, { 0, 180, 0 }),
		tk(1.34, "swing", { 5, 2.48, -8.5 }, { 0, 180, 0 }),
		-- (the plant: right foot then left, a squeak for each)
		tk(1.46, "plant", { 5, 2.76, -7.3 }, { 0, 180, 0 }),
		tk(1.62, "plant", { 5, 2.75, -7.0 }, { 0, 180, 0 }),
		tk(1.73, "plant2", { 5, 2.89, -6.7 }, { 0, 180, 0 }),
		tk(1.8, "lift", { 5, 4.3, -6.1 }, { 4, 180, 0 }),
		tk(2.05, "rise", { 5, 11.0, -4.0 }, { -4, 180, 0 }),
		tk(2.35, "cock", { 5, 13.4, -3.0 }, { 0, 180, 0 }),
		tk(3.3, "cock", { 5, 13.9, -2.7 }, { 0, 180, 0 }),
		tk(3.45, "hit", { 5, 13.7, -2.6 }, { 0, 180, 0 }),
		tk(5.4, "hit", { 5, 12.6, -2.6 }, { 0, 180, 0 }),
	},
	setter = {
		tk(0, "sready", { 9.5, 3.1, -1.9 }, { 0, 0, 0 }),
		tk(0.55, "sready", { 9.5, 3.1, -1.9 }, { 0, 0, 0 }),
		tk(0.72, "sset", { 9.5, 4.4, -1.9 }, { 0, 0, 0 }),
		tk(0.9, "sset", { 9.5, 3.6, -1.9 }, { 0, 0, 0 }),
		tk(1.1, "sready", { 9.5, 3.1, -1.9 }, { 0, 0, 0 }),
		tk(5.4, "sready", { 9.5, 3.1, -1.9 }, { 0, 0, 0 }),
	},
	cam = {
		{ t = 0, pos = { -19, 5.5, -18.5 }, look = { 5, 4, -17.5 }, roll = 0, fov = 45 },
		{ t = 0.8, pos = { -19, 5.2, -14.5 }, look = { 5, 4, -13.5 }, roll = 0, fov = 45 },
		{ t = 1.77, pos = { -16, 4.2, -8.6 }, look = { 5, 3.4, -7.4 }, roll = 0, fov = 45 },
		{ t = 1.78, pos = { -12, 1.2, -6.5 }, look = { 5, 4, -5.5 }, roll = -3, fov = 55, cut = true },
		{ t = 2.05, pos = { -13, 6.5, -5.5 }, look = { 5, 10, -4 }, roll = -1, fov = 52 },
		{ t = 2.35, pos = { -14, 13.5, -4.5 }, look = { 5, 14, -3.2 }, roll = 3, fov = 45 },
		-- (the hang in profile, like the owner's frame: from the side, a little under him, looking up)
		{ t = 2.85, pos = { -13, 12.6, -3.6 }, look = { 5, 14.6, -3 }, roll = 4, fov = 44 },
		{ t = 3.3, pos = { -11.5, 12.2, -3.4 }, look = { 5, 14.8, -2.9 }, roll = 6, fov = 43 },
		{ t = 3.45, pos = { -10, 12.4, -3.4 }, look = { 5, 14.8, -2.8 }, roll = 8, fov = 42 },
		-- (the court back, far enough off that the crater, the beams and the dust all sit in frame)
		{ t = 4.3, pos = { 10.5, 3.2, 25 }, look = { 5.8, 4.5, 6 }, roll = -30, fov = 55, cut = true },
		{ t = 5.2, pos = { 10, 3.4, 24 }, look = { 5.8, 5, 6 }, roll = -32, fov = 53 },
	},
	ball = {
		{ t = 0, pos = { 10, 5, -13 } },
		{ t = 0.35, pos = { 9.8, 10.5, -6.5 } },
		{ t = 0.7, pos = { 9.5, 7.8, -1.9 } },
		{ t = 1.5, pos = { 6.5, 17, -2.2 } },
		{ t = 2.1, pos = { 4.2, 19, -2.4 } },
		{ t = 2.8, pos = { 4.0, 18.3, -2.5 } },
		{ t = 3.2, pos = { 3.9, 16.8, -2.4 } },
		{ t = 3.33, pos = { 3.9, 16.2, -2.4 }, hand = 0.5, front = 0.9 },
		{ t = 3.47, pos = { 3.9, 16.2, -2.4 } },
		{ t = 3.53, pos = { 6, 0.95, 9 } },
		{ t = 5.4, pos = { 6, 0.95, 9 } },
	},
}
local THUNDER_LAND = Vector3.new(6, 0, 9)

-- a lightning strike drawn in `parent`: `n` straight bars from `a` to `b`, each kink pushed off the
-- line by up to `amp` of its length; returns the points (for forks)
local function strike(parent, a, b, color, thick, n, amp)
	local pts = { a }
	local d = b - a
	local nrm = Vector2.new(-d.Y, d.X)
	for i = 1, n - 1 do
		table.insert(pts, a + d * (i / n) + nrm * (math.random() - 0.5) * amp)
	end
	table.insert(pts, b)
	for i = 1, #pts - 1 do
		bolt(parent, pts[i], pts[i + 1], color, thick, 1)
	end
	return pts
end

SCENES.thunderclap = function(st, at, cancelled)
	local rig = actor(st, "yejun")
	if not rig then
		return
	end
	local T = THUNDER_TAKE
	local hand = rig.model:FindFirstChild("RightHand")
	local setter = actor(st, "genji") -- (Isao, setting it up for him)
	local shirt = rig.model:FindFirstChildOfClass("Shirt")
	if shirt then
		shirt.Color3 = Color3.fromRGB(196, 198, 208)
	end
	local saved = {}
	-- (the run-up in a darker, warmer light)
	st.grade.Brightness = -0.03
	st.grade.Contrast = 0.2
	st.grade.TintColor = Color3.fromRGB(230, 214, 176)
	TweenService:Create(st.fade, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	sound("Thunder", 0.4) -- (far off, as it opens)
	sound("CrowdServe", 0.45, { fade = 2 })
	local fired = {}
	local function once(key, t, at0)
		if t >= at0 and not fired[key] then
			fired[key] = true
			return true
		end
		return false
	end
	local streak, swirl
	local nextBolt, nextShard, nextCrack = 0, 0, 0
	local phase = "court"
	local takeoff
	while not cancelled() do
		local t = at()
		if t >= THUNDER.END then
			break
		end
		local root = ORIGIN * takeRoot(T.pose, t)
		mods.AnimationController.poseModel(rig, takeJoints(T.pose, t), root)
		local rp = root.Position
		if setter then
			mods.AnimationController.poseModel(setter, takeJoints(T.setter, t), ORIGIN * takeRoot(T.setter, t))
		end
		st.cam.CFrame = ORIGIN * CFrame.lookAt(takeSpline(T.cam, "pos", t), takeSpline(T.cam, "look", t)) * CFrame.Angles(0, 0, rad(takeLin(T.cam, "roll", t, 0)))
		st.cam.FieldOfView = takeLin(T.cam, "fov", t, 50)
		-- the ball: the set, onto his hand, then gone into the far floor
		local bk = T.ball[(takeSeg(T.ball, t))]
		if phase ~= "back" then
			if bk.hand and hand then
				st.ball.CFrame = hand.CFrame * CFrame.new(0, -bk.hand, bk.front or 0)
			else
				st.ball.CFrame = ORIGIN * CFrame.new(takeSpline(T.ball, "pos", t)) * CFrame.Angles(t * 9, t * 4, 0)
			end
		end
		if once("pass", t, 0.02) then
			sound("Bump", 0.6)
		end
		if once("set", t, 0.7) then
			sound("Set", 0.8)
		end
		if once("sparks", t, 0.6) then
			sound("ScoreTesla", 0.3, { fade = 1.05 }) -- (the sparks crawling over him)
		end
		-- the plant: a shoe squeak for each foot, a scuff of dust off the floor
		for i, at0 in ipairs(THUNDER.SQUEAK) do
			if once("squeak" .. i, t, at0) then
				sound("Squeak", 1.2)
				local foot = Vector3.new(rp.X + (i == 1 and 0.6 or -0.6), ORIGIN.Position.Y + 0.1, rp.Z + 0.4)
				card(st, "FX_Smoke", CFrame.new(foot), Color3.fromRGB(235, 232, 228), 0.12, 0.3, 0.45, { base = true, glow = 1.05, alpha = 0.35, spin = 60 })
			end
		end
		-- the takeoff: the shockwave ring, the cracks, the streak left standing
		if once("takeoff", t, THUNDER.TAKEOFF) then
			takeoff = Vector3.new(rp.X, ORIGIN.Position.Y + 0.06, rp.Z)
			sound("ScoreThunder", 0.7)
			sound("Boom", 0.9) -- (the floor going off under him)
			sound("ScoreShockwave", 0.4)
			card(st, "FX_Ring", CFrame.new(takeoff), WHITE, 0.2, 2.8, 0.75, { glow = 2.2 })
			task.delay(0.12, card, st, "FX_Ring", CFrame.new(takeoff), WHITE, 0.15, 1.9, 0.9, { glow = 1.8, alpha = 0.3 })
			card(st, "FX_Crack", CFrame.new(takeoff) * CFrame.Angles(0, rad(30), 0), Color3.fromRGB(255, 70, 40), 0.5, 0.75, 1.1, { glow = 1.6 })
			streak = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CastShadow = false, Color = Color3.fromRGB(14, 12, 18), Material = Enum.Material.SmoothPlastic, Size = Vector3.new(0.9, 0.1, 0.9) }, st.world)
			st.shakeUntil, st.shakeAmp = t + 0.25, 14
			flashScreen(st, WHITE, 0.18, 0.4)
		end
		if streak then
			-- (from the floor where he left it up to his feet, thinning out after he's gone up)
			local top = rp.Y - 2.6
			local h = math.max(0.1, top - takeoff.Y)
			local fade = math.clamp((t - 2.3) / 0.45, 0, 1)
			local w = 1.0 - 0.7 * fade
			streak.Size = Vector3.new(w, h, w)
			streak.CFrame = CFrame.new(takeoff.X + (rp.X - takeoff.X) * 0.5, takeoff.Y + h / 2, takeoff.Z + (rp.Z - takeoff.Z) * 0.5)
			streak.Transparency = fade
			if fade >= 1 then
				streak:Destroy()
				streak = nil
			end
		end
		-- the bolt climbing from the floor to him as he rises, crackling over him
		if takeoff and t < THUNDER.HIT and t >= nextBolt then
			nextBolt = t + 0.05
			-- (the bolt from the floor while he climbs; just the crackle round him in the hang)
			if t < 2.4 then
				bolt3d(st, takeoff + Vector3.new(0, 0.1, 0), rp - Vector3.new(0, 2.4, 0), YELLOW, 0.35, 0.06, 8)
			end
			if math.random() < (t < 2.4 and 0.6 or 0.35) then
				bolt3d(st, rp + Vector3.new((math.random() - 0.5) * 3, 1.5 + math.random() * 1.5, (math.random() - 0.5) * 2), rp + Vector3.new((math.random() - 0.5) * 3, -1 - math.random(), (math.random() - 0.5) * 2), YELLOW, 0.12, 0.06, 4)
			end
		end
		if t >= 0.6 and t < THUNDER.TAKEOFF and t >= nextCrack then
			-- (sparks crawling over him on the run-up)
			nextCrack = t + 0.09
			bolt3d(st, rp + Vector3.new((math.random() - 0.5) * 2, math.random() * 2, 0), rp + Vector3.new((math.random() - 0.5) * 2, -math.random() * 2, (math.random() - 0.5)), YELLOW, 0.08, 0.05, 3)
		end
		if once("hang", t, 2.4) then
			sound("ScoreTesla", 0.25, { fade = 0.9, speed = 0.9 })
		end
		if once("build", t, THUNDER.HIT - 1.07) then
			sound("BlackHoleSuck", 0.6) -- (swelling to a hard stop on the hit)
		end
		if once("swirl", t, THUNDER.HIT - 0.3) then
			sound("Whoosh", 0.6)
		end
		-- the white swirl round him at the top
		if t >= THUNDER.HIT - 0.3 and t < THUNDER.HIT + 0.02 then
			if not swirl then
				local fxm = ReplicatedStorage:FindFirstChild("FxMeshes")
				local src = fxm and fxm:FindFirstChild("FX_Ring")
				if src then
					swirl = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CastShadow = false, Size = Vector3.one * 0.05, Material = Enum.Material.Neon, Transparency = 0.05 }, st.world)
					local native = src.MeshSize.Magnitude > 0 and src.MeshSize or src.Size
					make("SpecialMesh", { MeshType = Enum.MeshType.FileMesh, MeshId = src.MeshId, TextureId = src.TextureID, VertexColor = Vector3.new(2.2, 2.2, 2.2), Scale = Vector3.new(src.Size.X / native.X, src.Size.Y / native.Y, src.Size.Z / native.Z) * 0.85 }, swirl)
				end
			end
			if swirl then
				swirl.CFrame = CFrame.new(rp + Vector3.new(0.3, 1.4, 0.2)) * CFrame.Angles(rad(62), t * 7, rad(24))
			end
		elseif swirl then
			swirl:Destroy()
			swirl = nil
		end
		-- the hit: white, then black with the sigil and him drawn in yellow light
		if phase == "court" and t >= THUNDER.HIT then
			phase = "clap"
			flashScreen(st, WHITE, 0.08, 0)
			sound("ScoreThunder", 1)
			sound("Spike", 1, { speed = 0.85 }) -- (the crack of the hit, deeper)
			sound("BlackHoleBoom", 0.6)
			sound("ScoreTesla", 0.4, { fade = 0.8 }) -- (the strikes crackling in the black)
			if streak then
				streak:Destroy()
				streak = nil
			end
			local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 3 }, st.gui)
			local glow = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.55, 0.42), Size = UDim2.fromScale(0.9, 1.4), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = YELLOW, ImageTransparency = 0.3, ZIndex = 3 }, st.gui)
			local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = YELLOW, LightColor = YELLOW, LightDirection = Vector3.new(-0.4, -1, 0.3), ZIndex = 4 }, st.gui)
			local vcam = make("Camera", { FieldOfView = st.cam.FieldOfView, CFrame = st.cam.CFrame }, vp)
			vp.CurrentCamera = vcam
			rig.model.Archivable = true
			local copy = rig.model:Clone()
			if copy then
				copy.Parent = vp
				silhouette(copy, true, YELLOW, saved)
			end
			-- the sigil: a jagged lightning mark burned into the black
			-- (where he is on screen, so the strikes come in at him and the mark sits off to his side)
			local cam = workspace.CurrentCamera
			local sp, onScreen = cam:WorldToViewportPoint(rp + Vector3.new(0, 0.5, 0))
			local c = Vector2.new(0.55, 0.5)
			if onScreen and cam.ViewportSize.X > 0 then
				c = Vector2.new(sp.X / cam.ViewportSize.X, sp.Y / cam.ViewportSize.Y)
			end
			-- (the owner: the flash goes on the hand, where it meets the ball)
			glow.Position = UDim2.fromScale(c.X, c.Y - 0.08)
			if hand then
				local hp, handOn = cam:WorldToViewportPoint(hand.Position)
				if handOn and cam.ViewportSize.X > 0 then
					glow.Position = UDim2.fromScale(hp.X / cam.ViewportSize.X, hp.Y / cam.ViewportSize.Y)
					glow.Size = UDim2.fromScale(0.75, 1.2)
					glow.ZIndex = 5 -- (over his arm: the burst at the contact)
				end
			end
			local sigil = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6 }, st.gui)
			local mark = { Vector2.new(0.33, 0.2), Vector2.new(0.42, 0.33), Vector2.new(0.36, 0.36), Vector2.new(0.47, 0.5), Vector2.new(0.4, 0.52), Vector2.new(0.52, 0.7) }
			local shift = c - Vector2.new(0.72, 0.5)
			for i = 1, #mark - 1 do
				bolt(sigil, mark[i] + shift, mark[i + 1] + shift, YELLOW, 14, 1)
			end
			-- (the owner: "add more lightning strikes rather than just the one": strikes from every
			-- side of the frame into him, forking, re-drawn every few frames so they crackle)
			local strikes = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5 }, st.gui)
			st.clap = { black = black, glow = glow, vp = vp, sigil = sigil, strikes = strikes }
			st.clapAt = c
			st.shakeUntil, st.shakeAmp = t + 0.3, 20
		end
		if phase == "clap" then
			st.clap.glow.ImageTransparency = 0.25 + math.random() * 0.25
			if t >= nextBolt then
				nextBolt = t + 0.07
				-- the strikes: six coming in from round the frame, each forking, a few dropping out
				-- each time so they flicker; the arcs crackling right round him
				local c = st.clapAt
				st.clap.strikes:ClearAllChildren()
				for i, deg in ipairs({ -128, -62, -12, 34, 152, 208 }) do
					if math.random() < 0.85 then
						local r = math.rad(deg + (math.random() - 0.5) * 16)
						local dir = Vector2.new(math.cos(r), math.sin(r) * 1.6)
						local from = c + dir * (0.95 + math.random() * 0.2)
						local to = c + dir * (0.08 + math.random() * 0.05)
						local pts = strike(st.clap.strikes, from, to, YELLOW, (i % 2 == 0) and 12 or 8, 11, 0.16)
						-- (two forks off it, thinner, splitting away from the main line)
						for _ = 1, 2 do
							local m = pts[math.random(3, #pts - 2)]
							local fr = r + (math.random() < 0.5 and -1 or 1) * (0.45 + math.random() * 0.5)
							strike(st.clap.strikes, m, m - Vector2.new(math.cos(fr), math.sin(fr) * 1.6) * (0.1 + math.random() * 0.14), YELLOW, 3, 5, 0.25)
						end
					end
				end
				-- (the crackle round his outline, not across him)
				for _ = 1, 4 do
					local ang = math.random() * math.pi * 2
					local a0 = c + Vector2.new(math.cos(ang) * 0.1, math.sin(ang) * 0.2)
					local a1 = c + Vector2.new(math.cos(ang + 0.7) * 0.12, math.sin(ang + 0.7) * 0.24)
					strike(st.clap.strikes, a0, a1, Color3.fromRGB(255, 252, 220), 2, 4, 0.3)
				end
			end
			if t >= THUNDER.HIT + 0.35 and t >= nextShard then
				nextShard = t + 0.08
				shard(st.fx, 0.1 + math.random() * 0.8, -25 + math.random() * 50, 0.35, YELLOW)
				st.shakeUntil, st.shakeAmp = t + 0.1, 18
			end
			if t >= THUNDER.BACK then
				-- the court back, tilted: the beam, the V, the dust, the crater, the ball in the floor
				phase = "back"
				for _, g in pairs(st.clap) do
					g:Destroy()
				end
				st.clap = nil
				st.grade.Brightness = 0.04
				st.grade.Contrast = 0.18
				st.grade.TintColor = Color3.fromRGB(255, 244, 210)
				st.excite = 1
				local land = ORIGIN * THUNDER_LAND
				pancake(st.ball, land)
				local from = ORIGIN * Vector3.new(3.9, 15.8, -2.4)
				local out = ORIGIN * Vector3.new(6.8, 17, 21)
				local function beam(a, b, w, tr)
					make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CastShadow = false, Material = Enum.Material.Neon, Color = YELLOW, Transparency = tr, Size = Vector3.new(w, w, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b) }, st.world)
				end
				beam(from, land, 0.5, 0)
				beam(from, land, 1.4, 0.78)
				beam(land, out, 0.35, 0.05)
				beam(land, out, 1.0, 0.8)
				card(st, "FX_Ring", CFrame.new(land + Vector3.new(0, 0.06, 0)), WHITE, 0.3, 2.4, 0.9, { glow = 2 })
				card(st, "FX_Scorch", CFrame.new(land + Vector3.new(0, 0.04, 0)), Color3.fromRGB(60, 40, 20), 0.5, 0.6, 3, { glow = 1, alpha = 0.1 })
				for i = 1, 9 do
					local ang = i / 9 * math.pi * 2
					card(st, "FX_Smoke", CFrame.new(land + Vector3.new(math.cos(ang) * 2.8, 0.2, math.sin(ang) * 2.8)), Color3.fromRGB(240, 240, 245), 0.2, 0.45 + math.random() * 0.2, 1.2, { base = true, glow = 1.15, alpha = 0.15, spin = 40 })
				end
				sound("ScoreThunder", 0.7)
				sound("FloorHitHeavy", 1)
				sound("ScoreImpact", 0.6)
				sound("ScoreDebris", 0.35)
				sound("CrowdCheer", 0.85)
				st.shakeUntil, st.shakeAmp = t + 0.45, 22
			end
		end
		if phase == "back" and t >= nextShard then
			nextShard = t + 0.1
			shard(st.fx, 0.15 + math.random() * 0.7, -35 + math.random() * 70, 0.3, YELLOW)
		end
		shakeStep(st, t)
		RunService.RenderStepped:Wait()
	end
	-- the cut to black, held a moment
	st.fade.BackgroundTransparency = 0
	local hold = at() + 0.7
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
	-- (the scene's clock: real time added up frame by frame; os.clock counts the script's CPU time
	-- and ran the cutscene in slow motion once the whole court was drawn)
	local elapsed = 0
	local clock = RunService.RenderStepped:Connect(function(dt)
		local slow = RunService:IsStudio() and tonumber(workspace:GetAttribute("CutsceneSlow")) or nil
		elapsed = elapsed + dt * (slow or 1)
	end)
	table.insert(st.undo, function()
		clock:Disconnect()
	end)
	local function at()
		if RunService:IsStudio() then
			-- (CutsceneAt: held at that moment, to look at; CutsceneSlow: a time scale)
			local held = tonumber(workspace:GetAttribute("CutsceneAt"))
			if held then
				return held
			end
		end
		return elapsed
	end
	local ok, err = pcall(scene, st, at, cancelled)
	if not ok then
		warn("[SpikeRush] cutscene " .. tostring(name) .. ": " .. tostring(err))
	end
	-- everything back: the camera, the lighting, the world and the overlay
	for i = #st.undo, 1, -1 do
		pcall(st.undo[i])
	end
	st.grade:Destroy()
	st.world:Destroy()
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
