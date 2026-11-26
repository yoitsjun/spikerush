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
local TSUNAMI_TAKE = --@@TAKE@@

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

