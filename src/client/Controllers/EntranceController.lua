-- A story rival's entrance (Config.Story.Entrances), after the matchup intro and before the first
-- serve of a stage that names one (its Entrance). Copied from The Spike Cross's Nishikawa (the
-- owner, 2026-11-14: "copy that for yejun", "add lightning sfx and stuff"), as their recording
-- shows it:
--   1. the empty stands, the hall dark and quiet;
--   2. flat yellow bolts flashing all over the screen, a few at a time, faint streaks between;
--   3. the camera drops to the court and one bolt strikes him: a white flash, a ring on the floor,
--      bolts bursting out of the spot;
--   4. dust blowing off him and gold sparks floating up, his Quote over his head;
--   5. his cut-in: letterbox bars, him big on the right sliding in with afterimages, his name huge
--      in italics and his Title under it with his ability's icon.
-- LineupController calls play when its intro ends; MatchService made the pre-match wait longer by
-- the entrance's Time. Heartbeat drives it (a covered window still runs it).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Assets = require(Shared.Assets)
local Util = require(Shared.Util)
local Story = require(Shared.Story)
local Roster = require(Shared.Roster)
local State = require(script.Parent.State)
local Gui = require(script.Parent.Gui)

local EntranceController = {}
local mods

local player = Players.LocalPlayer
local make = Gui.make
local YELLOW = Color3.fromRGB(255, 236, 46)
local WHITE = Color3.new(1, 1, 1)

-- the beats, in seconds from the start (the whole runs inside the entrance's Time)
local T = {
	Bolts = 0.45, -- the flashing starts
	Strike = 2.55, -- the camera drops and the bolt hits him
	Dust = 3.2, -- the burst clears: dust, sparks, his line
	CutIn = 4.7, -- his cut-in
	Out = 6.75, -- it fades
	Done = 7.05,
}

local gui
local run = nil -- { token, root, conn, parts, onDone }
local runToken = 0
local pending = nil -- the stage key of the match that just started

local function tween(obj, time, props, style, dir)
	local t = TweenService:Create(obj, TweenInfo.new(time, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function sound(key, volume)
	if mods.AudioController then
		mods.AudioController.play(key, { volume = volume, minGap = 0 })
	end
end

local function viewport()
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1600, 900)
end

-- the screen's size in a 900-tall frame
local function px(n)
	return n * math.max(0.4, viewport().Y / 900)
end

------------------------------------------------------------------------------------------
-- flat bolts on the screen
------------------------------------------------------------------------------------------

-- One straight piece from a to b, w thick.
local function segment(parent, a, b, w, color, transparency)
	local d = b - a
	local len = d.Magnitude
	if len < 1 then
		return nil
	end
	return make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2),
		Size = UDim2.fromOffset(len + w * 0.4, w),
		Rotation = math.deg(math.atan2(d.Y, d.X)),
		BackgroundColor3 = color,
		BackgroundTransparency = transparency or 0,
		BorderSizePixel = 0,
		ZIndex = parent.ZIndex,
	}, parent)
end

-- A jagged bolt from `from` to `to`: a few kinks, most pieces thin lines and some thick shards
-- that taper (a wedge in three steps), as The Spike Cross draws them. opts: kinks, jag (how far a
-- kink strays, of the length), thick (the widest shard), color.
local function bolt(parent, rng, from, to, opts)
	opts = opts or {}
	local holder = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = parent.ZIndex }, parent)
	local dir = to - from
	local len = dir.Magnitude
	if len < 2 then
		return holder
	end
	local perp = Vector2.new(-dir.Y, dir.X) / len
	local kinks = opts.kinks or rng:NextInteger(2, 5)
	local pts = { from }
	for i = 1, kinks do
		local t = i / (kinks + 1)
		table.insert(pts, from + dir * t + perp * (rng:NextNumber(-1, 1) * len * (opts.jag or 0.28)))
	end
	table.insert(pts, to)
	local color = opts.color or YELLOW
	local thick = opts.thick or px(32)
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		if rng:NextNumber() < 0.5 then
			-- a shard: wide at one end, narrowing to a point
			local w = thick * rng:NextNumber(0.55, 1)
			local flip = rng:NextNumber() < 0.5
			for k = 0, 5 do
				local t0, t1 = k / 6, (k + 1) / 6
				local p0, p1 = a:Lerp(b, t0), a:Lerp(b, t1)
				local f = flip and (k + 1) / 6 or (6 - k) / 6
				segment(holder, p0, p1, math.max(px(2), w * f), color)
			end
		else
			segment(holder, a, b, math.max(px(2), thick * rng:NextNumber(0.12, 0.22)), color)
		end
	end
	return holder
end

-- A faint streak: a long thin line fading at both ends.
local function streak(parent, rng, center, angle, len)
	local d = Vector2.new(math.cos(angle), math.sin(angle)) * len / 2
	local s = segment(parent, center - d, center + d, px(rng:NextNumber(3, 6)), YELLOW, 0.35)
	if s then
		make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }) }, s)
	end
	return s
end

local function later(seconds, inst)
	task.delay(seconds, function()
		if inst and inst.Parent then
			inst:Destroy()
		end
	end)
end

------------------------------------------------------------------------------------------
-- the rival on the court
------------------------------------------------------------------------------------------

-- (on the stage's other team, Away: Story.picks. You may be playing the same character yourself.)
local function findRival(charId)
	for _, e in ipairs(State.roster("Away") or {}) do
		if e.charId == charId then
			return e
		end
	end
	return nil
end

local function rootOf(id)
	local model = id and Util.modelOf(id)
	return model and model:FindFirstChild("HumanoidRootPart"), model
end

-- Where a world point is on the screen (nil behind the camera).
local function onScreen(p)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local v, inFront = cam:WorldToViewportPoint(p)
	if not inFront then
		return nil
	end
	return Vector2.new(v.X, v.Y)
end

-- The shots, by where he stands: the stands high on the far side, then side on at him.
local function standsShot(r)
	return Vector3.new(r.X - 30, 15, r.Z * 0.6), Vector3.new(r.X + 60, 27, r.Z * 0.6), 40
end

local function courtShot(r, push)
	local dist = 30 - push * 6
	return Vector3.new(r.X - dist, r.Y + 4.5, r.Z), Vector3.new(r.X, r.Y + 1.2, r.Z), 34
end

-- A posable copy of his model (LineupController's cloneRig).
local STRIP = { ForceField = true, BillboardGui = true, SurfaceGui = true, Sound = true, ParticleEmitter = true, Highlight = true, Trail = true, Beam = true, Fire = true, Smoke = true, Sparkles = true }
local function cloneRig(model)
	if not model or not model:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local was = model.Archivable
	model.Archivable = true
	local ok, clone = pcall(function()
		return model:Clone()
	end)
	model.Archivable = was
	if not ok or not clone then
		return nil
	end
	for _, d in ipairs(clone:GetDescendants()) do
		if STRIP[d.ClassName] or d:IsA("Light") or (d:IsA("Constraint") and not d:IsA("AnimationConstraint")) then
			d:Destroy()
		end
	end
	return mods.AnimationController.rig(clone)
end

------------------------------------------------------------------------------------------
-- 3D: dust and sparks where he stands
------------------------------------------------------------------------------------------

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local function dustAndSparks(r, parts, run, color)
	local feet = Vector3.new(r.X, r.Y - 2.6, r.Z)
	local p = make("Part", { Name = "EntranceFx", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1, Size = Vector3.new(6, 1, 6), CFrame = CFrame.new(feet) }, workspace)
	table.insert(parts, p)
	local smoke = Assets.id(Assets.Fx.Smoke) or ""
	-- two banks of dust rolling out sideways, along the court
	for _, dir in ipairs({ 1, -1 }) do
		local a = make("Attachment", { CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0.12, dir)) }, p)
		local e = emitter(a, {
			Texture = smoke,
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.new(12, 18),
			Speed = NumberRange.new(10, 22),
			Drag = 2.2,
			Lifetime = NumberRange.new(1.2, 1.9),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(1, 6.5) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(Color3.fromRGB(236, 232, 226), Color3.fromRGB(190, 184, 176)),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-30, 30),
			LightInfluence = 0,
			Acceleration = Vector3.new(0, 1.5, 0),
		})
		e:Emit(dir == 1 and 16 or 10)
		e.Rate = dir == 1 and 10 or 6
		e.Enabled = true
		table.insert(run.dust, e)
	end
	-- gold sparks floating up all around him (their own box, so the dust stays on the floor)
	local box = make("Part", { Name = "EntranceSparks", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1, Size = Vector3.new(4, 9, 16), CFrame = CFrame.new(feet + Vector3.new(0, 4, 0)) }, workspace)
	table.insert(parts, box)
	local sparks = emitter(box, {
		Texture = Assets.id(Assets.Fx.Dot) or "",
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.6, 2.4),
		Lifetime = NumberRange.new(1.4, 2.6),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(0.5, 0.42), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(color or Color3.fromRGB(255, 214, 90)),
		LightEmission = 1,
		LightInfluence = 0,
		Rate = 18,
		Acceleration = Vector3.new(0, 1, 0),
	})
	sparks:Emit(24)
	sparks.Enabled = true
	return sparks
end

------------------------------------------------------------------------------------------
-- running it
------------------------------------------------------------------------------------------

local function stop()
	runToken = runToken + 1
	local r = run
	run = nil
	if mods and mods.CameraController and mods.CameraController.override then
		mods.CameraController.override = nil
	end
	if not r then
		return
	end
	if r.conn then
		r.conn:Disconnect()
	end
	if r.ride and r.ride.root.Parent then
		r.ride.root.CFrame = r.ride.home -- (the wave's rider back on his spot: only ever moved here)
	end
	for _, h in ipairs(r.holds or {}) do
		if h.root.Parent then
			h.root.CFrame = h.home -- (the decree's walker and his kicked teammate back on their spots)
			h.root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	for _, id in ipairs(r.pressed or {}) do
		if mods and mods.AnimationController then
			mods.AnimationController.clearStance(id)
		end
	end
	for _, p in ipairs(r.parts) do
		if p.Parent then
			p:Destroy()
		end
	end
	if r.root then
		r.root:Destroy()
	end
	gui.Enabled = false
	for _, g in ipairs(r.hidden or {}) do
		if g.Parent then
			g.Enabled = true
		end
	end
	if r.onDone then
		task.spawn(r.onDone)
	end
end

local function alive(r)
	return run == r and r.token == runToken
end

-- Wait until `t` seconds into the entrance; false when it was stopped meanwhile.
local function at(r, t)
	local left = r.t0 + t * r.slow - os.clock()
	if left > 0 then
		task.wait(left)
	end
	return alive(r)
end

-- The flashing: bolts all over the screen, two or three at a time, each a blink.
local function flashes(r, layer, rng)
	task.spawn(function()
		local n = 0
		while alive(r) and os.clock() - r.t0 < (T.Strike - 0.05) * r.slow do
			local vs = viewport()
			for _ = 1, rng:NextInteger(1, 3) do
				local c = Vector2.new(rng:NextNumber(0.05, 0.95) * vs.X, rng:NextNumber(0.05, 0.95) * vs.Y)
				local ang = rng:NextNumber(0, math.pi * 2)
				local len = px(rng:NextNumber(220, 520))
				local d = Vector2.new(math.cos(ang), math.sin(ang)) * len / 2
				later(rng:NextNumber(0.08, 0.17), bolt(layer, rng, c - d, c + d))
				if rng:NextNumber() < 0.6 then
					later(0.2, streak(layer, rng, c + Vector2.new(rng:NextNumber(-200, 200), rng:NextNumber(-120, 120)), ang + rng:NextNumber(-0.6, 0.6), px(rng:NextNumber(140, 300))))
				end
			end
			n = n + 1
			if n % 7 == 1 then
				sound("ScoreTesla", 0.45)
			end
			task.wait(rng:NextNumber(0.05, 0.11))
		end
	end)
end

-- The strike and the burst at his spot on the screen.
local function strike(r, layer, rng, at2d, feet2d)
	local vs = viewport()
	-- the one bolt, from above the top edge straight down onto him
	later(0.22, bolt(layer, rng, Vector2.new(at2d.X + rng:NextNumber(-60, 60), -40), at2d, { kinks = 5, jag = 0.12, thick = px(30) }))
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = layer.ZIndex + 3 }, layer)
	task.delay(0.12, function()
		if not alive(r) then
			return
		end
		flash.BackgroundTransparency = 0.15
		tween(flash, 0.5, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		later(0.6, flash)
		-- the ring on the floor
		local ring = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((feet2d or at2d).X, (feet2d or at2d).Y), Size = UDim2.fromOffset(px(60), px(14)), BackgroundTransparency = 1, ZIndex = layer.ZIndex + 1 }, layer)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)
		local stroke = make("UIStroke", { Color = WHITE, Thickness = px(7), Transparency = 0 }, ring)
		tween(ring, 0.55, { Size = UDim2.fromOffset(px(520), px(96)) })
		tween(stroke, 0.9, { Transparency = 1, Thickness = px(2) }, Enum.EasingStyle.Quad)
		later(1, ring)
		-- the burst: bolts thrown out of the spot every way, three waves
		for wave = 0, 2 do
			task.delay(wave * 0.09, function()
				if not alive(r) then
					return
				end
				for _ = 1, 9 do
					local ang = rng:NextNumber(0, math.pi * 2)
					local reach = px(rng:NextNumber(260, 900))
					local from = at2d + Vector2.new(math.cos(ang), math.sin(ang)) * px(rng:NextNumber(0, 60))
					later(rng:NextNumber(0.14, 0.26), bolt(layer, rng, from, from + Vector2.new(math.cos(ang), math.sin(ang)) * reach, { thick = px(26) }))
				end
			end)
		end
		mods.CameraController.shake(0.85)
	end)
	sound("Thunder", 1)
	task.delay(0.1, function()
		sound("ScoreThunder", 0.8)
		sound("FloorHitHeavy", 0.9)
		sound("ScoreShockwave", 0.6)
	end)
	return vs
end

-- His line over his head, following him on the screen: big, in white italics outlined in his
-- colour with a soft glow of it behind (the owner, 2026-11-14: "increase the quote's size because
-- right now its a little small and has no aura to it"), punching in with a little shake.
local function quote(r, layer, text, root, color)
	color = color or YELLOW
	local box = make("CanvasGroup", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(px(1300), px(84)), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = layer.ZIndex + 2 }, layer)
	local glow = Gui.label(box, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = px(46), TextColor3 = color, TextTransparency = 0.5, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = box.ZIndex })
	make("UIStroke", { Color = color, Thickness = px(9), Transparency = 0.72, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, glow)
	local l = Gui.label(box, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = px(46), TextColor3 = WHITE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = box.ZIndex + 1 })
	make("UIStroke", { Color = color:Lerp(Color3.new(0, 0, 0), 0.35), Thickness = px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, l)
	local punch = make("UIScale", { Scale = 1.45 }, box)
	tween(box, 0.18, { GroupTransparency = 0 })
	tween(punch, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	local t0 = os.clock()
	r.follow = function()
		local p = root and root.Parent and onScreen(root.Position + Vector3.new(0, 4.6, 0))
		if p then
			-- a shake as it lands, settling in a third of a second
			local k = math.max(0, 1 - (os.clock() - t0) / 0.35)
			box.Position = UDim2.fromOffset(p.X + math.sin(os.clock() * 70) * px(6) * k, p.Y + math.cos(os.clock() * 55) * px(4) * k)
		end
	end
	return box
end

-- Style "sun" (Hwan's; the owner, 2026-11-26: "the sunlight shines up above and it strikes down,
-- with the sunlight flash he uses"): a column of sunlight drops onto him from the sky, a white-gold
-- flash fills the screen, a ring of light opens on the floor and a flare blooms over him.
local GOLD = Color3.fromRGB(255, 214, 90)
local function sunStrike(r, layer, rp, at2d)
	local ground = rp.Y - 2.9
	local beam = Instance.new("Part")
	beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CastShadow = true, false, false, false
	beam.Material = Enum.Material.Neon
	beam.Color = GOLD
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(90, 7, 7)
	beam.CFrame = CFrame.new(rp.X, ground + 45, rp.Z) * CFrame.Angles(0, 0, math.rad(90))
	beam.Transparency = 0.15
	beam.Parent = workspace
	table.insert(r.parts, beam)
	tween(beam, 0.7 * r.slow, { Size = Vector3.new(90, 1, 1), Transparency = 1 }, Enum.EasingStyle.Quad)
	local ring = Instance.new("Part")
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CastShadow = true, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = GOLD
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.15, 2, 2)
	ring.CFrame = CFrame.new(rp.X, ground + 0.1, rp.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	table.insert(r.parts, ring)
	tween(ring, 0.8 * r.slow, { Size = Vector3.new(0.15, 26, 26), Transparency = 1 })
	-- the flash, white going gold, and the flare over him
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 250, 225), BorderSizePixel = 0, ZIndex = layer.ZIndex + 2 }, layer)
	tween(flash, 0.5 * r.slow, { BackgroundTransparency = 1, BackgroundColor3 = GOLD }, Enum.EasingStyle.Quad)
	later(0.6 * r.slow, flash)
	local p = at2d or viewport() / 2
	local flare = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.X, p.Y), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = GOLD, ZIndex = layer.ZIndex + 3 }, layer)
	tween(flare, 0.25 * r.slow, { Size = UDim2.fromOffset(700, 700) }, Enum.EasingStyle.Back)
	task.delay(0.25 * r.slow, function()
		if flare.Parent then
			tween(flare, 0.8 * r.slow, { ImageTransparency = 1, Rotation = 30 }, Enum.EasingStyle.Quad)
		end
	end)
	later(1.2 * r.slow, flare)
	sound("CoronaFlare", 1)
	sound("ScoreSparkle", 0.6)
end

-- Style "claw" (Valen's, the Skyhawks' ace; the owner, 2026-11-26: entrances for chapter 5's S+;
-- then "valen's color scheme is purple so make his intro purple. and give it more aura"): a double
-- growl under a glow of his colour, flames licking up both screen edges; then three claw marks
-- rake the screen with a second rake crossing them, a flash, a flare bursting over him, two
-- shockwave rings at his feet, a hard shake; and his aura (flames and embers rising off him, a
-- light of his colour) through his line and the cut-in.
local function clawMark(r, layer, p, off, angle, len, color, z)
	-- (a soft glow of his colour under a white blade with his colour's edge)
	local holder = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.X + off.X, p.Y + off.Y), Size = UDim2.fromOffset(0, px(90)), Rotation = angle, BackgroundTransparency = 1, ZIndex = z }, layer)
	local glow = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = z }, holder)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, glow)
	local blade = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, px(30)), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = z + 1 }, holder)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, blade)
	make("UIStroke", { Color = color, Thickness = px(6) }, blade)
	local fade = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.12, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) })
	make("UIGradient", { Transparency = fade }, glow)
	make("UIGradient", { Transparency = fade }, blade)
	tween(holder, 0.12 * r.slow, { Size = UDim2.fromOffset(len, px(90)) }, Enum.EasingStyle.Quart)
	task.delay(0.4 * r.slow, function()
		if holder.Parent then
			tween(glow, 0.6 * r.slow, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
			tween(blade, 0.6 * r.slow, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, px(4)) }, Enum.EasingStyle.Quad)
		end
	end)
	later(1.1 * r.slow, holder)
	sound("ReaperSwing", 0.7)
end

-- flames of his colour licking up the left and right edges of the screen, flickering
local function edgeFlames(r, layer, color)
	local frames = {}
	for _, side in ipairs({ 0, 1 }) do
		local f = make("Frame", { AnchorPoint = Vector2.new(side, 0), Position = UDim2.fromScale(side, 0), Size = UDim2.fromScale(0.16, 1), BackgroundColor3 = color, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = layer.ZIndex - 1 }, layer)
		make("UIGradient", { Rotation = side == 0 and 0 or 180, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) }) }, f)
		table.insert(frames, f)
	end
	task.spawn(function()
		while alive(r) do
			for _, f in ipairs(frames) do
				tween(f, 0.12, { BackgroundTransparency = 0.25 + math.random() * 0.45 }, Enum.EasingStyle.Sine)
			end
			task.wait(0.12)
		end
	end)
	return frames
end

-- his aura: flames and embers of his colour rising off him, and a light
local function aura(r, rp, color)
	local feet = Vector3.new(rp.X, rp.Y - 2.6, rp.Z)
	local box = make("Part", { Name = "EntranceAura", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1, Size = Vector3.new(3.4, 6.5, 3.4), CFrame = CFrame.new(feet + Vector3.new(0, 3.2, 0)) }, workspace)
	table.insert(r.parts, box)
	make("PointLight", { Color = color, Brightness = 3, Range = 16 }, box)
	local flames = emitter(box, {
		Texture = Assets.id(Assets.Fx.FireWhite or Assets.Fx.Fire) or "", -- (the white flames: tinted his colour)
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(4, 8),
		Lifetime = NumberRange.new(0.5, 0.9),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(0.6, 2.4), NumberSequenceKeypoint.new(1, 0.4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.7, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(color:Lerp(WHITE, 0.35), color),
		LightEmission = 0.8,
		LightInfluence = 0,
		Rate = 42,
	})
	local embers = emitter(box, {
		Texture = Assets.id(Assets.Fx.Dot) or "",
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(2, 5),
		Lifetime = NumberRange.new(1, 1.8),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(color:Lerp(WHITE, 0.5)),
		LightEmission = 1,
		LightInfluence = 0,
		Rate = 30,
		Acceleration = Vector3.new(0, 3, 0),
	})
	flames:Emit(30)
	flames.Enabled, embers.Enabled = true, true
	table.insert(r.dust, flames) -- (switched off with the dust as the cut-in fades)
	table.insert(r.dust, embers)
end

local function clawStrike(r, layer, rp, at2d, color)
	local vs = viewport()
	local p = at2d or vs / 2
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color:Lerp(WHITE, 0.75), BorderSizePixel = 0, ZIndex = layer.ZIndex + 2 }, layer)
	tween(flash, 0.6 * r.slow, { BackgroundTransparency = 1, BackgroundColor3 = color }, Enum.EasingStyle.Quad)
	later(0.65 * r.slow, flash)
	-- the rakes: three marks, then three more crossing them
	local len = math.max(vs.X, vs.Y) * 1.4
	for set = 0, 1 do
		local angle = set == 0 and -34 or 30
		local across = set == 0 and Vector2.new(-0.56, 0.83) or Vector2.new(0.5, 0.87)
		for i = -1, 1 do
			task.delay((set * 0.28 + (i + 1) * 0.07) * r.slow, function()
				if alive(r) then
					clawMark(r, layer, p, across * px(120) * i, angle, len, color, layer.ZIndex + 4)
				end
			end)
		end
	end
	-- the flare bursting over him
	local flare = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.X, p.Y), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = color, ZIndex = layer.ZIndex + 3 }, layer)
	tween(flare, 0.28 * r.slow, { Size = UDim2.fromOffset(px(900), px(900)) }, Enum.EasingStyle.Back)
	task.delay(0.3 * r.slow, function()
		if flare.Parent then
			tween(flare, 0.9 * r.slow, { ImageTransparency = 1, Rotation = -40 }, Enum.EasingStyle.Quad)
		end
	end)
	later(1.3 * r.slow, flare)
	-- two shockwave rings at his feet
	local ground = rp.Y - 2.9
	for k = 0, 1 do
		task.delay(k * 0.18 * r.slow, function()
			if not alive(r) then
				return
			end
			local ring = Instance.new("Part")
			ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CastShadow = true, false, false, false
			ring.Material = Enum.Material.Neon
			ring.Color = color
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.15, 2, 2)
			ring.CFrame = CFrame.new(rp.X, ground + 0.1 + k * 0.05, rp.Z) * CFrame.Angles(0, 0, math.rad(90))
			ring.Parent = workspace
			table.insert(r.parts, ring)
			tween(ring, (0.8 + k * 0.3) * r.slow, { Size = Vector3.new(0.15, 30 + k * 14, 30 + k * 14), Transparency = 1 })
		end)
	end
	aura(r, rp, color)
	mods.CameraController.shake(1)
	sound("Bloodlust", 1)
	sound("ScoreImpact", 0.8)
	sound("FloorHitHeavy", 0.9)
	task.delay(0.3, sound, "ScoreShockwave", 0.6)
end

-- Style "decree" (Gunwoo, the Emperor: the owner, 2026-11-26: "thats the exact same as yejun switch it
-- up", then "i like the chains, but then he puts pressure on the entire court, then walks in slowly
-- step by step, then kicks down his teammate", "kind of like raul's entrance"). Gold chains close in
-- from the corners while the court floods gold; his snap brings a gold weight down on the whole court
-- and everyone else drops into a crouch under it; he walks in from behind his spot, one heavy step at
-- a time, each a thud and a gold ring; his last step lands beside his own teammate, and he kicks
-- them flat. Its own clock (DECREE), longer than the others'.
local DECREE = { Walk = 3.35, Kick = 6.15, Dust = 6.9, CutIn = 7.9, Out = 9.8, Done = 10.15 }

local function chain(layer, from, angle, color, z)
	local holder = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(from.X, from.Y), Size = UDim2.fromOffset(px(900), px(34)), Rotation = angle, BackgroundTransparency = 1, ZIndex = z }, layer)
	local n = 22
	for i = 0, n - 1 do
		local tall = i % 2 == 1
		local link = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((i + 0.5) / n, 0.5),
			Size = tall and UDim2.fromOffset(px(40), px(14)) or UDim2.fromOffset(px(48), px(30)),
			BackgroundTransparency = 1,
			ZIndex = z,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, link)
		make("UIStroke", { Color = color, Thickness = px(tall and 5 or 6) }, link)
	end
	return holder
end

local function goldRing(r, pos, color, size, life)
	local ring = Instance.new("Part")
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CastShadow = true, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.15, 2, 2)
	ring.CFrame = CFrame.new(pos.X, pos.Y, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	table.insert(r.parts, ring)
	tween(ring, (life or 0.7) * r.slow, { Size = Vector3.new(0.15, size, size), Transparency = 1 })
end

-- Hold a character where the entrance puts them (every frame: the server's own position would pull
-- them back), and put them back when it ends (stop)
local function hold(r, root, cf)
	r.holds = r.holds or {}
	local h = { root = root, cf = cf, vel = Vector3.zero, home = root.CFrame }
	table.insert(r.holds, h)
	return h
end

-- Before anything shows: him back behind his spot, facing the net; his teammate picked out
local function decreeSetup(r, entityId, rootPart)
	if not rootPart then
		return
	end
	local home = rootPart.CFrame
	local toNet = Vector3.new(0, 0, home.Position.Z >= 0 and -1 or 1)
	-- (from off the court: the back of the free zone behind his end line; the owner, 2026-11-26:
	-- "make gunwoo walk in from behind the court like off of it")
	local backZ = (Config.Court.SideDepth + Config.Court.FreeZoneEnd * 0.9) * -toNet.Z
	local start = Vector3.new(home.Position.X, home.Position.Y, backZ)
	local mate, mroot, best = nil, nil, nil
	for _, e in ipairs(State.roster(State.teamOf(entityId)) or {}) do
		if e.id ~= entityId then
			local rr = rootOf(e.id)
			if rr then
				local d = (rr.Position - home.Position).Magnitude
				if not best or d < best then
					best, mate, mroot = d, e, rr
				end
			end
		end
	end
	-- his walk ends beside the teammate (on the far side from the net), or on his own spot
	local finish = home.Position
	if mroot then
		local side = Vector3.new(mroot.Position.X - start.X, 0, 0)
		side = side.Magnitude > 0.1 and side.Unit or Vector3.new(1, 0, 0)
		finish = Vector3.new(mroot.Position.X, home.Position.Y, mroot.Position.Z) - side * 2.8 - toNet * 0.6
	end
	r.walk = { h = hold(r, rootPart, CFrame.lookAt(start, start + toNet)), start = start, finish = finish, toNet = toNet, mate = mate, mroot = mroot }
end

local function decreeBuild(r, layer, color)
	local vs = viewport()
	local glow = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.75), BackgroundColor3 = color, BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 8 }, layer.Parent)
	make("UIGradient", { Rotation = -90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, glow)
	tween(glow, (T.Strike - T.Bolts) * r.slow, { BackgroundTransparency = 0.3 }, Enum.EasingStyle.Quad)
	r.decreeGlow = glow
	-- four chains from the corners, closing in on the middle
	r.chains = {}
	local corners = { Vector2.new(0, 0), Vector2.new(vs.X, 0), Vector2.new(0, vs.Y), Vector2.new(vs.X, vs.Y) }
	for i, c in ipairs(corners) do
		local mid = vs / 2
		local dir = (mid - c).Unit
		local angle = math.deg(math.atan2(dir.Y, dir.X))
		local start = c - dir * px(520)
		local stopAt = c + dir * px(120)
		local holder = chain(layer, start, angle, color, layer.ZIndex + 2)
		table.insert(r.chains, { holder = holder, dir = dir })
		task.delay((i - 1) * 0.18 * r.slow, function()
			if holder.Parent then
				tween(holder, (T.Strike - T.Bolts - 0.5) * r.slow, { Position = UDim2.fromOffset(stopAt.X, stopAt.Y) }, Enum.EasingStyle.Quart)
				sound("TyrantSnap", 0.25)
			end
		end)
	end
	sound("ScoreHoly", 0.35)
end

-- The snap: the chains thrown off, and the decree pressing down on the whole court
local function decreeStrike(r, layer, entityId, rp, color)
	local vs = viewport()
	if r.decreeGlow then
		tween(r.decreeGlow, 0.5 * r.slow, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		later(0.55 * r.slow, r.decreeGlow)
	end
	sound("TyrantSnap", 1)
	sound("Boom", 0.7)
	sound("FloorHitHeavy", 0.9)
	mods.CameraController.shake(1.3)
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color:Lerp(WHITE, 0.7), BorderSizePixel = 0, ZIndex = layer.ZIndex + 2 }, layer)
	tween(flash, 0.7 * r.slow, { BackgroundTransparency = 1, BackgroundColor3 = color }, Enum.EasingStyle.Quad)
	later(0.75 * r.slow, flash)
	for _, c in ipairs(r.chains or {}) do
		local h = c.holder
		if h.Parent then
			local out = h.AbsolutePosition + h.AbsoluteSize / 2 - c.dir * px(700)
			tween(h, 0.35 * r.slow, { Position = UDim2.fromOffset(out.X, out.Y), Rotation = h.Rotation + (math.random() < 0.5 and -25 or 25) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			later(0.4 * r.slow, h)
		end
	end
	-- the weight: a gold slab the size of the court coming down on it, and rings across the floor
	local ground = rp.Y - 2.9
	local slab = make("Part", { Name = "Decree", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = color, Transparency = 0.55, Size = Vector3.new(44, 0.3, 90), CFrame = CFrame.new(0, ground + 16, 0) }, workspace)
	table.insert(r.parts, slab)
	tween(slab, 0.4 * r.slow, { CFrame = CFrame.new(0, ground + 0.4, 0), Transparency = 0.8 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.45 * r.slow, function()
		if slab.Parent then
			tween(slab, 0.8 * r.slow, { Transparency = 1 }, Enum.EasingStyle.Quad)
		end
	end)
	for k, z in ipairs({ -14, 0, 14 }) do
		task.delay((0.4 + k * 0.06) * r.slow, function()
			if alive(r) then
				goldRing(r, Vector3.new(0, ground + 0.12, z), color, 34, 0.9)
			end
		end)
	end
	-- everyone else on court pressed down where they stand, for the rest of it
	r.pressed = {}
	for _, team in ipairs(Config.TeamOrder) do
		for _, e in ipairs(State.roster(team) or {}) do
			if e.id ~= entityId then
				mods.AnimationController.setStance(e.id, "Crouch", 12)
				table.insert(r.pressed, e.id)
			end
		end
	end
	-- heavy gold lines raining straight down the screen
	task.spawn(function()
		local t0 = os.clock()
		while alive(r) and os.clock() - t0 < 0.9 * r.slow do
			for _ = 1, 3 do
				local x = math.random() * vs.X
				local len = px(math.random(120, 260))
				local line = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(px(math.random(3, 7)), len), BackgroundColor3 = color:Lerp(WHITE, math.random() * 0.5), BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = layer.ZIndex + 1 }, layer)
				tween(line, 0.35 * r.slow, { Position = UDim2.fromOffset(x, vs.Y + len), BackgroundTransparency = 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				later(0.4 * r.slow, line)
			end
			task.wait(0.03)
		end
	end)
end

-- The walk: four slow steps from behind his spot to his teammate, each landing heavy
local function decreeWalk(r, color)
	local w = r.walk
	if not w then
		return
	end
	local from = w.start
	local dir = w.finish - w.start
	-- (short, steady steps however far it is: about 2.7 s of walking)
	local steps = math.clamp(math.ceil(dir.Magnitude / 3.6), 4, 8)
	local pause = math.max(0.08, (2.7 - steps * 0.28) / steps)
	local face = CFrame.lookAt(Vector3.zero, Vector3.new(dir.X, 0, dir.Z).Unit)
	for i = 1, steps do
		if not alive(r) then
			return
		end
		local a, b = from + dir * ((i - 1) / steps), from + dir * (i / steps)
		local t0 = os.clock()
		local dur = 0.28 * r.slow
		w.h.vel = (b - a) / dur
		while alive(r) do
			local k = math.min(1, (os.clock() - t0) / dur)
			w.h.cf = CFrame.new(a:Lerp(b, k)) * face
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		w.h.vel = Vector3.zero
		sound("FloorHitHeavy", 0.4 + (i / steps) * 0.5)
		mods.CameraController.shake(0.3 + (i / steps) * 0.5)
		goldRing(r, Vector3.new(b.X, b.Y - 2.8, b.Z), color, 8 + i * 2, 0.55)
		task.wait(pause * r.slow)
	end
end

-- The kick: he turns on his teammate and kicks them flat
local function decreeKick(r, entityId, color)
	local w = r.walk
	if not w or not w.mroot or not w.mroot.Parent then
		return
	end
	local me = w.h.cf.Position
	local toMate = Vector3.new(w.mroot.Position.X - me.X, 0, w.mroot.Position.Z - me.Z)
	if toMate.Magnitude < 0.1 then
		return
	end
	local dir = toMate.Unit
	w.h.cf = CFrame.new(me) * CFrame.lookAt(Vector3.zero, dir)
	mods.AnimationController.playAction(entityId, "Kick_Front")
	task.wait(0.14 * r.slow)
	if not alive(r) then
		return
	end
	sound("Boom", 0.9)
	sound("ScoreImpact", 0.8)
	mods.CameraController.shake(1.5)
	local mh = hold(r, w.mroot, w.mroot.CFrame)
	local p0 = w.mroot.Position
	local ground = p0.Y - 2.9
	goldRing(r, Vector3.new(p0.X, ground + 0.12, p0.Z), color, 14, 0.5)
	local t0 = os.clock()
	local dur = 0.5 * r.slow
	task.spawn(function()
		while alive(r) do
			local k = math.min(1, (os.clock() - t0) / dur)
			local e = 1 - (1 - k) * (1 - k)
			-- flung back along the kick, a short arc, falling flat on their back
			local p = p0 + dir * 9 * e + Vector3.new(0, math.sin(k * math.pi) * 2 - 2.2 * e, 0)
			mh.cf = CFrame.new(p) * CFrame.lookAt(Vector3.zero, -dir) * CFrame.Angles(math.rad(80 * e), 0, 0)
			if k >= 1 then
				sound("FloorHitHeavy", 1)
				goldRing(r, Vector3.new(p.X, ground + 0.12, p.Z), color:Lerp(WHITE, 0.4), 10, 0.5)
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

-- The cut-in: bars, him big on the right with afterimages, his name and title.
-- (opt.left: the figure on the left, for a pair's first card; opt.bandY: the name band's height)
local function cutIn(r, layer, def, rival, model, school, opt)
	opt = opt or {}
	local vs = viewport()
	local holder = make("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = layer.ZIndex + 5 }, layer)
	r.cutGroup = holder
	r.cutGroups = r.cutGroups or {}
	table.insert(r.cutGroups, holder)
	-- letterbox bars
	local barH = math.floor(vs.Y * 0.1)
	local top = make("Frame", { Size = UDim2.new(1, 0, 0, barH), Position = UDim2.fromOffset(0, -barH), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = holder.ZIndex + 6 }, holder)
	local bottom = make("Frame", { Size = UDim2.new(1, 0, 0, barH), Position = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = holder.ZIndex + 6 }, holder)
	tween(top, 0.3, { Position = UDim2.fromOffset(0, 0) })
	tween(bottom, 0.3, { Position = UDim2.new(0, 0, 1, -barH) })
	-- him: a posed copy in a viewport, waist up, filling the right side
	local rig = cloneRig(model)
	-- (opt.half: a pair's card, each on its own half of the screen; opt.pose / opt.face: a pose of the
	-- pair's own and the turn toward the other, the fist bump; the owner: "the big players fistbump too")
	local w = math.floor(vs.X * (opt.half and 0.5 or 0.58))
	local frames = {}
	if rig then
		local AC = mods.AnimationController
		local vp = make("ViewportFrame", {
			Size = UDim2.fromOffset(w, vs.Y - barH),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(150, 140, 120),
			LightColor = Color3.fromRGB(255, 236, 190),
			LightDirection = Vector3.new(0.5, -0.5, 0.7),
			ZIndex = holder.ZIndex + 3,
		}, holder)
		local cam = make("Camera", { FieldOfView = 30 }, vp)
		vp.CurrentCamera = cam
		local hum = rig.model:FindFirstChildOfClass("Humanoid")
		local standY = (hum and hum.HipHeight or 2) + rig.root.Size.Y / 2
		local poseKey = opt.pose or ("Intro_" .. (def.Pose or "Arms"))
		AC.poseModel(rig, AC.poseJoints(poseKey) or AC.poseJoints("Intro_Ready"), CFrame.new(0, standY, 0) * CFrame.Angles(0, math.rad(opt.face or (opt.left and 16 or -16)), 0))
		rig.model.Parent = vp
		-- (a grin he flashes, Hwan's: his cast's Grin, a classic face on a clear plate over his own)
		local grin = def.Grin and rig.model:FindFirstChild("Head")
		if grin and grin:IsA("MeshPart") then
			grin.TextureID = ""
			local plate = make("Part", { Anchored = true, CanCollide = false, Transparency = 1, Size = Vector3.new(grin.Size.X * 0.9, grin.Size.Y * 0.9, 0.05), CFrame = grin.CFrame * CFrame.new(0, 0, -grin.Size.Z / 2 - 0.02) }, rig.model)
			make("Decal", { Face = Enum.NormalId.Front, Texture = "rbxassetid://" .. tostring(def.Grin) }, plate)
		end
		local head = rig.model:FindFirstChild("Head")
		local hy = head and head.Position.Y or standY + 1.6
		-- a little from below, his head in the upper third
		-- (a pair's: each a little to the outside of its half, the fist reaching the middle)
		local ox = opt.half and (opt.left and -2.1 or 2.1) or 0
		cam.CFrame = CFrame.lookAt(Vector3.new(-0.5 + ox, hy - 1.3, -8.6), Vector3.new(0.25 + ox, hy - 0.75, 0))
		-- afterimages: copies trailing behind as he slides in
		table.insert(frames, { vp = vp, lag = 0, alpha = 0 })
		for i = 1, 3 do
			local ghost = vp:Clone()
			ghost.CurrentCamera = ghost:FindFirstChildOfClass("Camera")
			ghost.ZIndex = holder.ZIndex + 3 - i
			ghost.ImageTransparency = 0.45 + i * 0.15
			ghost.Parent = holder
			table.insert(frames, { vp = ghost, lag = i * 0.05, alpha = 0.45 + i * 0.15 })
		end
		local restX = opt.half and (opt.left and 0 or vs.X - w) or (opt.left and -px(30) or (vs.X - w + px(30)))
		for _, f in ipairs(frames) do
			f.vp.Position = UDim2.fromOffset(opt.left and (-w - px(80)) or (vs.X + px(80)), barH * 0.5)
			task.delay(f.lag, function()
				if alive(r) then
					tween(f.vp, 0.38, { Position = UDim2.fromOffset(restX, barH * 0.5) })
					if f.lag > 0 then
						tween(f.vp, 0.5, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
					end
				end
			end)
		end
	end
	-- his name on a banner, as The Spike's score banners (the owner, 2026-11-14: "maybe an outlined
	-- text like this"): a dark band across the screen under a streak in his colour, the name huge in
	-- white italics outlined and glowing in his colour, then a thin divider and, small, his title
	-- with his role raised beside it and his tier and school under it in his colour
	local color = def.Color or YELLOW
	local bandH = px(150)
	local bandY = opt.bandY or 0.72
	-- (a pair's band covers only its own half)
	local bandX = opt.half and (opt.left and 0 or 0.5) or 0
	local band = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(opt.half and (opt.left and -0.5 or 1) or -1, 0, bandY, 0), Size = UDim2.new(opt.half and 0.5 or 1, 0, 0, bandH), BackgroundColor3 = Color3.fromRGB(12, 10, 16), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = holder.ZIndex + 7 }, holder)
	make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.75, 0.15), NumberSequenceKeypoint.new(1, 0.6) }) }, band)
	local streak = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.18, 0, 0, px(2)), Size = UDim2.new(0.62, 0, 0, px(6)), Rotation = -2, BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = band.ZIndex + 1 }, band)
	make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0), NumberSequenceKeypoint.new(0.8, 0.1), NumberSequenceKeypoint.new(1, 1) }) }, streak)
	tween(band, 0.28, { Position = UDim2.new(bandX, 0, bandY, 0) })
	local nameBox = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(opt.half and 0.5 or 0.56, 0, 0.5, 0), Size = opt.half and UDim2.new(0.46, 0, 0, px(150)) or UDim2.fromOffset(px(700), px(150)), BackgroundTransparency = 1, ZIndex = band.ZIndex + 2 }, band)
	local text = string.upper(rival.name or "YeJun")
	-- the glow: the same word behind, in his colour, with a wide soft outline
	local glow = Gui.label(nameBox, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = px(132), TextColor3 = color, TextTransparency = 0.45, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = nameBox.ZIndex })
	make("UIStroke", { Color = color, Thickness = px(12), Transparency = 0.7, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, glow)
	local nm = Gui.label(nameBox, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = px(132), TextColor3 = WHITE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = nameBox.ZIndex + 1 })
	make("UIStroke", { Color = color, Thickness = px(3.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, nm)
	if opt.half then
		for _, l in ipairs({ glow, nm }) do
			l.TextScaled = true
			make("UITextSizeConstraint", { MaxTextSize = px(120) }, l)
		end
	end
	-- the divider and the small words after it
	local divX = opt.half and 0.52 or 0.575
	make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(divX, 0, 0.5, 0), Size = UDim2.fromOffset(math.max(2, px(3)), px(78)), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = band.ZIndex + 2 }, band)
	local info = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(divX, px(16), 0.5, 0), Size = opt.half and UDim2.new(0.44, 0, 0, px(80)) or UDim2.fromOffset(px(420), px(80)), BackgroundTransparency = 1, ZIndex = band.ZIndex + 2 }, band)
	local title = Gui.label(info, { Text = def.Title or "", display = true, weight = Enum.FontWeight.Bold, TextSize = px(34), TextColor3 = WHITE, Size = UDim2.new(1, 0, 0, px(40)), AutomaticSize = Enum.AutomaticSize.X, ZIndex = info.ZIndex + 1 })
	make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = px(1.5), Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, title)
	local rosterRow = rival.charId and Roster.get(rival.charId)
	local roleTag = Gui.label(info, { Text = (rosterRow and rosterRow.Role) or rival.role or "", display = true, weight = Enum.FontWeight.Bold, TextSize = px(16), TextColor3 = color, Size = UDim2.fromOffset(px(40), px(18)), ZIndex = info.ZIndex + 1 })
	task.defer(function()
		if roleTag.Parent then
			roleTag.Position = UDim2.fromOffset(title.TextBounds.X + px(5), px(2))
		end
	end)
	local icon = Assets.image(def.Icon or "")
	local subX = 0
	if icon and icon ~= "" then
		make("ImageLabel", { Image = icon, ImageColor3 = color, BackgroundTransparency = 1, Size = UDim2.fromOffset(px(22), px(22)), Position = UDim2.fromOffset(0, px(44)), ZIndex = info.ZIndex + 1 }, info)
		subX = px(28)
	end
	Gui.label(info, { Text = string.format("%s   %s", rival.tier or "", school or ""), display = true, weight = Enum.FontWeight.Bold, TextSize = px(20), TextColor3 = color, Position = UDim2.fromOffset(subX, px(44)), Size = UDim2.new(1, -subX, 0, px(24)), ZIndex = info.ZIndex + 1 })
	local punch = make("UIScale", { Scale = 1.5 }, nameBox)
	nameBox.Visible = false
	info.Visible = false
	task.delay(0.16, function()
		if alive(r) then
			nameBox.Visible = true
			tween(punch, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
			sound("ScorePow", 0.5)
		end
	end)
	task.delay(0.3, function()
		if alive(r) then
			info.Visible = true
		end
	end)
	-- gold motes drifting up across the cut-in
	local rng = r.rng
	for _ = 1, 26 do
		local s = px(rng:NextNumber(4, 9))
		local x, y = rng:NextNumber(0.05, 0.95) * vs.X, rng:NextNumber(0.2, 1) * vs.Y
		local mote = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(s, s), BackgroundColor3 = Color3.fromRGB(255, 214, 90), BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = holder.ZIndex + 7 }, holder)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, mote)
		tween(mote, rng:NextNumber(1.6, 2.4), { Position = UDim2.fromOffset(x + rng:NextNumber(-30, 30), y - px(rng:NextNumber(80, 200))), BackgroundTransparency = 1 }, Enum.EasingStyle.Sine)
	end
	sound("SpeedWhoosh", 0.7)
	task.delay(0.12, function()
		sound("ScoreThunder", 0.5)
	end)
end

-- Style "sunsea": Laith and Kaien together, the Busan Mariners (the owner, 2026-11-26: "give laith an
-- intro" with his reference, a dash through the sky and a landing crouched on the court; then "maybe we
-- can do laith and kaien coming in simultaneously, then meeting with a fistbump with the namecards").
-- Up in the sky, Laith flies at the camera wrapped in sunfire and shoots past it; a flash; then the wide
-- shot: he falls out of the sky like the sun as the Tsunami carries Kaien in from behind their end line,
-- and they land together (his sun blast, the wave breaking). They walk to each other and bump fists in a
-- burst of gold and blue, and both name cards come in, Kaien's left and Laith's right.
-- (quick: about as long as the others; the owner, "this should be quick and snappy", "right now its the
-- longest animation by far")
local SUNSEA = { Fly = 0.3, Pass = 1.15, Fall = 1.25, Land = 2.15, Meet = 2.6, Bump = 3.55, CutIn = 4.05, Out = 6.85, Done = 7.15 }
local SEA = Color3.fromRGB(40, 150, 230)

local function sunTrail(r, root, color)
	local fire = Assets.Images.Fire -- (the plain flame; Fx.Fire is a 4x4 flipbook)
	local flames = emitter(root, {
		Texture = fire,
		Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 200)), ColorSequenceKeypoint.new(0.4, color), ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 40, 10)) }),
		LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3.2), NumberSequenceKeypoint.new(1, 0.4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.35, 0.6),
		Rate = 140,
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(30, 30),
		RotSpeed = NumberRange.new(-120, 120),
		Rotation = NumberRange.new(0, 360),
	})
	flames.Enabled = true
	local light = make("PointLight", { Color = color, Brightness = 4, Range = 18 }, root)
	table.insert(r.parts, flames)
	table.insert(r.parts, light)
	return flames, light
end

-- a held character moved along a curve (a quadratic: from a through c to b) over `dur`, facing `face`
local function glide(r, h, a, c, b, dur, faceFn)
	local t0 = os.clock()
	dur = dur * r.slow
	while alive(r) do
		local k = math.min(1, (os.clock() - t0) / dur)
		local p = a:Lerp(c, k):Lerp(c:Lerp(b, k), k)
		h.cf = CFrame.new(p) * faceFn(k, p)
		if k >= 1 then
			return true
		end
		RunService.Heartbeat:Wait()
	end
	return false
end

-- Laith's leap (the owner, 2026-11-26: "when laith is flying in its all gray" (the Arena's indoors),
-- then, with a picture of a player's silhouette rising into a huge sun through the clouds: "he jumps
-- high from the sky into the sun, then he comes back down"): a sky of its own filling the screen, pale
-- blue going white round a huge sun high in the middle, banks of cloud sinking past as we rise with
-- him; him a dark silhouette leaping up from below, tucked, one arm reaching for the sun, a white trail
-- under him, shrinking into the light until the sun blooms over everything. Then the fall (sunSea).
local function skyFlight(r, root, model, color, dur)
	local vs = viewport()
	local sky = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 20 }, root)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(236, 240, 246)), ColorSequenceKeypoint.new(0.45, Color3.fromRGB(170, 192, 214)), ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 150, 180)) }) }, sky)
	-- the sun: a white disc in a wide warm glow, high in the middle
	local sunAt = Vector2.new(vs.X * 0.6, vs.Y * 0.22)
	local halo = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(sunAt.X, sunAt.Y), Size = UDim2.fromOffset(px(900), px(900)), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = color:Lerp(WHITE, 0.65), ImageTransparency = 0.25, ZIndex = 21 }, sky)
	local disc = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(sunAt.X, sunAt.Y), Size = UDim2.fromOffset(px(230), px(230)), BackgroundColor3 = Color3.fromRGB(255, 252, 240), BorderSizePixel = 0, ZIndex = 22 }, sky)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
	tween(halo, dur * r.slow, { Size = UDim2.fromOffset(px(1400), px(1400)), Rotation = 20 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	-- clouds: big soft banks along the bottom and the sides, sinking away as we rise
	local rng = r.rng
	local clouds = {}
	for i = 1, 16 do
		local left = i % 2 == 0
		local x = left and rng:NextNumber(-0.1, 0.35) or rng:NextNumber(0.65, 1.1)
		if i <= 6 then
			x = rng:NextNumber(-0.05, 1.05) -- (the bank along the bottom)
		end
		local y = i <= 6 and rng:NextNumber(0.82, 1.05) or rng:NextNumber(0.35, 1.0)
		local s = px(rng:NextNumber(220, 460))
		local c = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(x, 0, y, 0), Size = UDim2.fromOffset(s * 1.6, s), BackgroundColor3 = WHITE, BackgroundTransparency = rng:NextNumber(0.05, 0.3), BorderSizePixel = 0, ZIndex = 23 }, sky)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, c)
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(WHITE, Color3.fromRGB(200, 210, 225)) }, c)
		table.insert(clouds, c)
		tween(c, dur * r.slow, { Position = UDim2.new(x + (x < 0.5 and -0.08 or 0.08), 0, y + rng:NextNumber(0.5, 0.8), 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	-- the trail under him
	local trail = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 0.1, BorderSizePixel = 0, Size = UDim2.fromOffset(px(10), 0), ZIndex = 24 }, sky)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, trail)
	-- him, a silhouette in a viewport of his own
	local rig = cloneRig(model)
	if not rig then
		return sky
	end
	for _, d in ipairs(rig.model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Color = Color3.new(0, 0, 0) -- (black against the sun: the owner, "outlined in black in contrast to the sun")
			d.Material = Enum.Material.SmoothPlastic
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
		elseif d:IsA("Decal") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") or d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.new(0, 0, 0), LightColor = Color3.new(0, 0, 0), ZIndex = 25 }, sky)
	local cam = make("Camera", { FieldOfView = 50 }, vp)
	vp.CurrentCamera = cam
	cam.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0.35, 1))
	local AC = mods.AnimationController
	AC.poseModel(rig, AC.poseJoints("SunFall") or {}, CFrame.identity)
	rig.model.Parent = vp
	-- where the sun is, in the viewport's world: he leaps for it
	local sunRay = cam:ViewportPointToRay(sunAt.X, sunAt.Y)
	local goal = sunRay.Origin + sunRay.Direction * 90
	-- (from the lower left, arcing up across into the sun: the owner, "make laith fly in from the left";
	-- the camera looks along +Z, so the screen's left is +X)
	local start = Vector3.new(4.6, -4.4, 11)
	local launch = nil
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		if not alive(r) or not vp.Parent then
			conn:Disconnect()
			return
		end
		local k = math.clamp((os.clock() - t0) / (dur * r.slow), 0, 1)
		-- fast off the ground, slowing as he nears the sun
		local e = 1 - (1 - k) ^ 3
		-- an arc: out to the left first, then up and across into the sun
		local via = Vector3.new(start.X + 2, (start.Y + goal.Y) * 0.35, (start.Z + goal.Z) * 0.3)
		local p = start:Lerp(via, e):Lerp(via:Lerp(goal, e), e)
		local ahead = (via:Lerp(goal, e) - start:Lerp(via, e))
		ahead = ahead.Magnitude > 0.01 and ahead.Unit or Vector3.new(0, 1, 0)
		-- head first along the arc, the reaching arm leading
		rig.model:PivotTo(CFrame.lookAt(p, p + ahead) * CFrame.Angles(math.rad(-70), 0, math.rad(10 * math.sin(k * 4))))
		local sp = cam:WorldToViewportPoint(p)
		launch = launch or Vector2.new(sp.X, vs.Y + px(40))
		local d = launch - Vector2.new(sp.X, sp.Y)
		trail.Position = UDim2.fromOffset(sp.X, sp.Y + px(30) * (1 - e))
		trail.Size = UDim2.fromOffset(px(10) * (1 - 0.7 * e), d.Magnitude)
		trail.Rotation = math.deg(math.atan2(-d.X, d.Y))
	end)
	-- the sun takes him: it blooms over everything at the end
	task.delay((dur - 0.45) * r.slow, function()
		if alive(r) and sky.Parent then
			local bloom = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 250, 235), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 26 }, sky)
			tween(bloom, 0.4 * r.slow, { BackgroundTransparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(disc, 0.4 * r.slow, { Size = UDim2.fromOffset(px(1600), px(1600)) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end)
	return sky
end

local function sunSea(r, def, stage, laith, kaien, root, flashLayer)
	local lRoot, lModel = rootOf(laith.id)
	local kRoot, kModel = rootOf(kaien and kaien.id)
	if not lRoot then
		return false
	end
	local gold = def.Color or Color3.fromRGB(255, 150, 40)
	local lHome = lRoot.CFrame
	local L = lHome.Position
	local toNet = Vector3.new(0, 0, L.Z >= 0 and -1 or 1)
	local back = -toNet
	local K = kRoot and kRoot.Position or (L + Vector3.new(6, 0, 0))
	local kHome = kRoot and kRoot.CFrame
	-- both off their spots before anything shows: Laith high in the sky, Kaien off the court behind his end
	-- (up out of the wide shot's view until his fall)
	local lh = hold(r, lRoot, CFrame.new(L + back * 26 + Vector3.new(0, 60, 0)))
	local kStart = Vector3.new(K.X, K.Y + 7, (Config.Court.SideDepth + Config.Court.FreeZoneEnd * 0.8) * back.Z)
	local kh = kRoot and hold(r, kRoot, CFrame.lookAt(kStart, kStart + toNet)) or nil
	r.conn = RunService.Heartbeat:Connect(function()
		for _, h in ipairs(r.holds or {}) do
			if h.root.Parent then
				h.root.CFrame = h.cf
				h.root.AssemblyLinearVelocity = h.vel
			end
		end
	end)
	-- the camera: up in the sky with him, then wide on their side of the court, then the two of them
	local mid = (L + K) / 2
	r.shot = "wide"
	mods.CameraController.override = function(now)
		if r.shot == "wide" then
			local e = math.clamp((now - r.t0 - SUNSEA.Fall * r.slow) / ((SUNSEA.Meet - SUNSEA.Fall) * r.slow), 0, 1)
			return Vector3.new(mid.X - 44 + e * 8, mid.Y + 10 - e * 4, mid.Z + back.Z * 4), mid + Vector3.new(0, 9 - e * 7, 0), 52, true
		end
		-- the two-shot: side on, close, the meeting point between them
		local m = r.meetAt or mid
		local e = math.clamp((now - r.t0 - SUNSEA.Meet * r.slow) / ((SUNSEA.Bump - SUNSEA.Meet) * r.slow), 0, 1)
		return Vector3.new(m.X - 17 + e * 4, m.Y + 2.4, m.Z + back.Z * 3), m + Vector3.new(0, 1, 0), 38, true
	end
	-- sun above, sea below: a gold glow down from the top of the screen, a blue one up from the bottom
	local sunGlow = make("Frame", { Size = UDim2.fromScale(1, 0.55), BackgroundColor3 = gold, BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 8 }, root)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, sunGlow)
	local seaGlow = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.45), BackgroundColor3 = SEA, BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 8 }, root)
	make("UIGradient", { Rotation = -90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, seaGlow)
	tween(sunGlow, 1.4 * r.slow, { BackgroundTransparency = 0.45 }, Enum.EasingStyle.Quad)
	tween(seaGlow, 1.4 * r.slow, { BackgroundTransparency = 0.55 }, Enum.EasingStyle.Quad)
	sound("TsunamiRush", 0.35)
	local flames = sunTrail(r, lRoot, gold)

	task.spawn(function()
		-- 1. the leap: up into the sun (a sky of its own)
		local skyLayer = skyFlight(r, root, lModel, gold, SUNSEA.Pass - SUNSEA.Fly)
		sound("SpeedWhoosh", 0.6)
		task.delay((SUNSEA.Pass - SUNSEA.Fly - 0.5) * r.slow, sound, "SpeedWhoosh", 0.9)
		if not at(r, SUNSEA.Pass) then
			return
		end
		if skyLayer then
			skyLayer:Destroy()
		end
		sound("CoronaFlare", 0.9)
		-- 2. the flash
		local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 250, 230), BorderSizePixel = 0, ZIndex = flashLayer.ZIndex + 2 }, flashLayer)
		tween(flash, 0.45 * r.slow, { BackgroundTransparency = 1, BackgroundColor3 = gold }, Enum.EasingStyle.Quad)
		later(0.5 * r.slow, flash)
		tween(sunGlow, 0.4 * r.slow, { BackgroundTransparency = 0.8 })
		tween(seaGlow, 0.4 * r.slow, { BackgroundTransparency = 0.8 })
		if not at(r, SUNSEA.Fall) then
			return
		end
		-- 3. the fall and the wave, together
		r.shot = "wide"
		-- (under the Arena's roof: it's indoors; down from the screen's left, the net's side, as he went
		-- up across it)
		local fallFrom = L + toNet * 20 + Vector3.new(0, 28, 0)
		local fallVia = L + toNet * 7 + Vector3.new(0, 16, 0)
		lh.cf = CFrame.new(fallFrom)
		mods.AnimationController.playAction(laith.id, "SunFall")
		pcall(mods.VFXController.diveStart, laith.id, fallFrom, fallVia, L)
		local ground = L.Y - 2.9
		if kRoot then
			local kGround = K.Y - 2.9
			mods.VFXController.previewEffect(Vector3.new(K.X, kGround + 0.2, K.Z), "Tsunami", SEA, toNet.Z, 1)
		end
		local spin = 0
		local landed = {}
		task.spawn(function()
			if kh then
				glide(r, kh, kStart, Vector3.new(K.X, K.Y + 9, (kStart.Z + K.Z) / 2), K, SUNSEA.Land - SUNSEA.Fall, function()
					return CFrame.lookAt(Vector3.zero, toNet)
				end)
			end
			landed.k = true
		end)
		glide(r, lh, fallFrom, fallVia, L, SUNSEA.Land - SUNSEA.Fall, function(k)
			-- tumbling a turn and a half, righting himself at the last
			spin = (1 - k) * 540
			return CFrame.lookAt(Vector3.zero, toNet) * CFrame.Angles(math.rad(spin), 0, 0)
		end)
		if not alive(r) then
			return
		end
		flames.Enabled = false
		-- 4. the landing: his sun bursting on the floor, the wave breaking under Kaien
		lh.cf = CFrame.lookAt(L, L + toNet)
		mods.AnimationController.setStance(laith.id, "Crouch", 0.8)
		pcall(mods.VFXController.sunBlast, Vector3.new(L.X, ground, L.Z), 1)
		goldRing(r, Vector3.new(L.X, ground + 0.12, L.Z), gold, 30, 0.8)
		sound("SunBlast", 0.9)
		sound("FloorHitHeavy", 1)
		mods.CameraController.shake(1.4)
		if kRoot then
			kh.cf = CFrame.lookAt(K, K + toNet)
			pcall(mods.VFXController.tide.crash, Vector3.new(K.X, K.Y - 2.9, K.Z), 1.2)
			sound("TsunamiCrash", 0.8)
		end
		local f2 = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = gold:Lerp(WHITE, 0.5), BorderSizePixel = 0, BackgroundTransparency = 0.3, ZIndex = flashLayer.ZIndex + 2 }, flashLayer)
		tween(f2, 0.5 * r.slow, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		later(0.55 * r.slow, f2)
		dustAndSparks(L, r.parts, r, gold)
		if not at(r, SUNSEA.Meet) then
			return
		end
		-- 5. to each other: a few easy steps to the middle, facing
		if kRoot then
			local across = Vector3.new(K.X - L.X, 0, K.Z - L.Z)
			local dir = across.Magnitude > 0.1 and across.Unit or Vector3.new(1, 0, 0)
			local m = (L + K) / 2
			r.meetAt = m
			r.shot = "pair"
			local lTo, kTo = m - dir * 1.35, m + dir * 1.35
			task.spawn(function()
				glide(r, kh, K, (K + kTo) / 2, kTo, 0.75, function()
					return CFrame.lookAt(Vector3.zero, -dir)
				end)
			end)
			glide(r, lh, L, (L + lTo) / 2, lTo, 0.75, function()
				return CFrame.lookAt(Vector3.zero, dir)
			end)
			if not at(r, SUNSEA.Bump - 0.12) then
				return
			end
			-- 6. the fist bump
			mods.AnimationController.playAction(laith.id, "FistBump_R")
			mods.AnimationController.playAction(kaien.id, "FistBump_R")
			if not at(r, SUNSEA.Bump) then
				return
			end
			local hit = m + Vector3.new(0, 1.2, 0)
			goldRing(r, hit, gold, 12, 0.5)
			task.delay(0.06 * r.slow, function()
				if alive(r) then
					goldRing(r, hit, SEA, 16, 0.6)
				end
			end)
			sound("ScorePow", 0.8)
			sound("CoronaFlare", 0.5)
			mods.CameraController.shake(0.7)
			local p2 = onScreen(hit) or viewport() / 2
			local burst = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p2.X, p2.Y), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = gold:Lerp(WHITE, 0.3), ZIndex = flashLayer.ZIndex + 3 }, flashLayer)
			tween(burst, 0.22 * r.slow, { Size = UDim2.fromOffset(px(520), px(520)) }, Enum.EasingStyle.Back)
			task.delay(0.22 * r.slow, function()
				if burst.Parent then
					tween(burst, 0.6 * r.slow, { ImageTransparency = 1, ImageColor3 = SEA }, Enum.EasingStyle.Quad)
				end
			end)
			later(0.9 * r.slow, burst)
		elseif not at(r, SUNSEA.Bump) then
			return
		end
		if not at(r, SUNSEA.CutIn) then
			return
		end
		-- 7. the name cards: Kaien's on the left, Laith's on the right
		local kDef = kaien and Config.Story.Entrances[kaien.charId or "kaien"] or nil
		if kaien and kDef then
			cutIn(r, root, kDef, kaien, kModel, stage.Versus, { left = true, half = true, pose = "FistBump_R", face = 70, bandY = 0.26 })
		end
		task.wait(0.12 * r.slow)
		cutIn(r, root, def, laith, lModel, stage.Versus, { half = true, pose = "FistBump_R", face = -70, bandY = 0.8 })
		-- the big ones' fists meet in the middle: a burst of gold and blue
		task.delay(0.36 * r.slow, function()
			if not alive(r) then
				return
			end
			local vs = viewport()
			local c = Vector2.new(vs.X / 2, vs.Y * 0.47)
			for i, col in ipairs({ gold, SEA }) do
				local b = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(c.X, c.Y), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Flare) or "", ImageColor3 = col:Lerp(WHITE, 0.25), Rotation = i * 30, ZIndex = 60 }, root)
				tween(b, 0.2 * r.slow, { Size = UDim2.fromOffset(px(560 - i * 120), px(560 - i * 120)) }, Enum.EasingStyle.Back)
				task.delay(0.2 * r.slow, function()
					if b.Parent then
						tween(b, 0.55 * r.slow, { ImageTransparency = 1, Rotation = b.Rotation + 40 }, Enum.EasingStyle.Quad)
					end
				end)
				later(0.85 * r.slow, b)
			end
			local fl = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 59 }, root)
			tween(fl, 0.3 * r.slow, { BackgroundTransparency = 1 })
			later(0.35 * r.slow, fl)
			sound("ScorePow", 0.9)
			sound("CoronaFlare", 0.6)
			mods.CameraController.shake(0.6)
		end)
		if not at(r, SUNSEA.Out) then
			return
		end
		for _, g in ipairs(r.cutGroups or {}) do
			tween(g, SUNSEA.Done - SUNSEA.Out, { GroupTransparency = 1 }, Enum.EasingStyle.Quad)
		end
		for _, e in ipairs(r.dust) do
			e.Enabled = false
		end
		if not at(r, SUNSEA.Done) then
			return
		end
		stop()
	end)
	return true
end

-- Plays the entrance of the match that just started, if its stage has one; onDone runs when it
-- ends (at once when it can't play). True when it plays.
function EntranceController.play(onDone)
	local key = pending
	pending = nil
	local stage = key and Story.stage(key)
	local def = stage and stage.Entrance and Config.Story.Entrances[stage.Entrance]
	if not def or not State.isPlaying or State.phase() ~= "PreMatch" then
		return false
	end
	stop()
	local token = runToken
	local root = make("Frame", { Name = "Entrance", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 }, gui)
	-- slow: the beats stretched this many times (ReplicatedStorage's EntranceSlow attribute, set in a
	-- playtest to look at each beat; the server's wait doesn't stretch with it)
	local slow = tonumber(ReplicatedStorage:GetAttribute("EntranceSlow")) or 1
	local r = { token = token, root = root, parts = {}, onDone = onDone, t0 = os.clock(), rng = Random.new(), dust = {}, slow = math.clamp(slow, 1, 20), hidden = {} }
	run = r
	gui.Enabled = true
	-- the match's HUD steps aside while it plays (the scoreboard, the buttons): back in stop()
	for _, g in ipairs(player:WaitForChild("PlayerGui"):GetChildren()) do
		if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
			g.Enabled = false
			table.insert(r.hidden, g)
		end
	end
	local rival = findRival(stage.Entrance) or { name = (Config.Story.Cast[stage.Entrance] or {}).Name }
	local rootPart, model = rootOf(rival.id)
	local spot = rootPart and rootPart.Position or Vector3.new(0, 3, 20)

	-- the camera: the stands, then him
	r.shot = "stands"
	mods.CameraController.override = function(now)
		if r.shot == "stands" then
			local pos, look, fov = standsShot(spot)
			-- a slow drift up the stands
			local e = math.clamp((now - r.t0) / (T.Strike * r.slow), 0, 1)
			return pos + Vector3.new(0, e * 3, 0), look + Vector3.new(0, e * 4, 0), fov, true
		end
		local rp = rootPart and rootPart.Parent and rootPart.Position or spot
		local push = math.clamp((now - r.t0 - T.Strike * r.slow) / (((r.TT or T).Done - T.Strike) * r.slow), 0, 1)
		local pos, look, fov = courtShot(rp, 1 - (1 - push) * (1 - push))
		return pos, look, fov, true
	end

	local flashLayer = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 10 }, root)
	local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 30 }, root)
	tween(black, T.Bolts, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
	later(T.Bolts + 0.05, black)
	-- (Style "wave", Kaien's: the owner, 2026-11-26, "code an intro for kaien, similar to yejun. maybe
	-- a wave sweeps the court and he rides in?": no bolts; the sea rumbling under the stands shot, then
	-- the game's Tsunami sweeps the court from behind his end and he rides its crest onto his spot)
	local wave = def.Style == "wave"
	local sun = def.Style == "sun"
	local claw = def.Style == "claw"
	local decree = def.Style == "decree"
	local TT = decree and DECREE or T
	r.TT = TT
	-- a pair's (Laith and Kaien's): its own beats and camera from here
	if def.Style == "sunsea" then
		local mate = def.With and findRival(def.With) or nil
		if sunSea(r, def, stage, rival, mate, root, flashLayer) then
			return true
		end
	end
	if decree then
		decreeSetup(r, rival.id, rootPart)
	end
	sound(wave and "TsunamiRush" or "ScoreRumble", 0.5)
	-- (sun: the light gathering high over the stands, warm, before it strikes; claw: his colour, a
	-- double growl under it and flames up the screen's edges)
	local glow
	if sun or claw then
		if claw then
			sound("Bloodlust", 0.35)
			task.delay(1.1 * r.slow, sound, "Bloodlust", 0.5)
			edgeFlames(r, flashLayer, def.Color or Color3.fromRGB(150, 70, 255))
		end
		glow = make("Frame", { Size = UDim2.fromScale(1, 0.7), BackgroundColor3 = claw and (def.Color or Color3.fromRGB(150, 70, 255)) or GOLD, BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 8 }, root)
		make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, glow)
		tween(glow, (T.Strike - T.Bolts) * r.slow, { BackgroundTransparency = 0.25 }, Enum.EasingStyle.Quad)
	end
	if decree then
		decreeBuild(r, flashLayer, def.Color or GOLD)
	end

	r.conn = RunService.Heartbeat:Connect(function()
		for _, h in ipairs(r.holds or {}) do
			if h.root.Parent then
				h.root.CFrame = h.cf
				h.root.AssemblyLinearVelocity = h.vel
			end
		end
		if r.follow then
			pcall(r.follow)
		end
	end)

	task.spawn(function()
		if not at(r, T.Bolts) then
			return
		end
		if not wave and not sun and not claw and not decree then
			flashes(r, flashLayer, r.rng)
		end
		if not at(r, wave and T.Strike - 0.9 or T.Strike) then
			return
		end
		local rp = rootPart and rootPart.Parent and rootPart.Position or spot
		if wave then
			-- the wave: from beyond his end line toward the net, through his spot, and him on its crest
			local side = rp.Z >= 0 and 1 or -1
			local dirZ = -side
			local ground = rp.Y - 2.9
			mods.VFXController.previewEffect(Vector3.new(rp.X, ground + 0.2, rp.Z), "Tsunami", def.Color, dirZ, 1)
			if rootPart then
				local home = rootPart.CFrame
				local face = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, dirZ))
				r.ride = { root = rootPart, home = home }
				local t0 = os.clock()
				local dur = 1.5 * r.slow
				r.follow = function()
					local k = math.clamp((os.clock() - t0) / dur, 0, 1)
					local e = 1 - (1 - k) * (1 - k)
					-- from high on the crest behind his end, down onto his spot
					local p = Vector3.new(rp.X, rp.Y + 7 * (1 - e) + math.sin(k * math.pi) * 2, rp.Z - dirZ * 22 * (1 - e))
					rootPart.CFrame = CFrame.new(p) * face
					if k >= 1 then
						r.follow = nil
						rootPart.CFrame = home
						mods.VFXController.tide.crash(Vector3.new(rp.X, ground, rp.Z), 1.2)
						sound("TsunamiCrash", 0.9)
					end
				end
			end
		end
		if not at(r, T.Strike) then
			return
		end
		-- the drop to the court and the strike
		r.shot = "court"
		task.wait() -- (the camera cuts this frame)
		if sun or claw then
			if glow then
				glow:Destroy()
			end
			if claw then
				clawStrike(r, flashLayer, rp, onScreen(rp + Vector3.new(0, 1.5, 0)), def.Color or Color3.fromRGB(150, 70, 255))
			else
				sunStrike(r, flashLayer, rp, onScreen(rp + Vector3.new(0, 1.5, 0)))
			end
		elseif decree then
			decreeStrike(r, flashLayer, rival.id, rp, def.Color or GOLD)
		elseif not wave then
			local p2 = onScreen(rp) or viewport() / 2
			strike(r, flashLayer, r.rng, p2, onScreen(rp - Vector3.new(0, 2.8, 0)))
		end
		if decree then
			if not at(r, DECREE.Walk) then
				return
			end
			decreeWalk(r, def.Color or GOLD)
			if not at(r, DECREE.Kick) then
				return
			end
			decreeKick(r, rival.id, def.Color or GOLD)
			rp = r.walk and r.walk.h.cf.Position or rp
		end
		if not at(r, TT.Dust) then
			return
		end
		local sparks = (not wave) and dustAndSparks(rp, r.parts, r, (claw or decree) and def.Color or nil) or nil
		local line = quote(r, flashLayer, def.Quote or "", rootPart, def.Color)
		sound("ScoreSparkle", 0.4)
		if not at(r, TT.CutIn) then
			return
		end
		tween(line, 0.2, { GroupTransparency = 1 })
		cutIn(r, root, def, rival, model, stage.Versus)
		if not at(r, TT.Out) then
			return
		end
		for _, e in ipairs(r.dust) do
			e.Enabled = false
		end
		if sparks then
			sparks.Enabled = false
		end
		if r.cutGroup then
			tween(r.cutGroup, T.Done - T.Out, { GroupTransparency = 1 }, Enum.EasingStyle.Quad)
		end
		if not at(r, TT.Done) then
			return
		end
		stop()
	end)
	return true
end

function EntranceController.init(m)
	mods = m
	gui = make("ScreenGui", {
		Name = "SpikeRushEntrance",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 31, -- (over the lineup's 30)
		Enabled = false,
	}, player:WaitForChild("PlayerGui"))
	State.signals.Announce:Connect(function(a)
		if a.kind == "MatchStart" then
			pending = a.story
		elseif a.kind == "MatchAbort" or a.kind == "MatchEnd" then
			pending = nil
			if run then
				stop()
			end
		end
	end)
	-- the match moving on (the first serve) or leaving the court ends it
	State.signals.Match:Connect(function(m2)
		if run and (not State.isPlaying or (m2 and m2.phase and m2.phase ~= "PreMatch")) then
			stop()
		end
	end)
end

return EntranceController
