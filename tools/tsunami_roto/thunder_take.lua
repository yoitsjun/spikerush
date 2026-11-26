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
