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

