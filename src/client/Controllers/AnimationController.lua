-- Procedural R15 animation. Every character (players and bots) gets volleyball poses layered
-- over whatever the Animator is doing, by blending Motor6D.Transform in Stepped (which runs
-- after the Animator has posed the rig for the frame).
--
-- Layers, highest first: action (one-shot: bump, set, swing, tip, toss, gather, knockback,
-- celebrate) > stance (held: receive stance, slide, block, crouch, charge, toss ready) >
-- automatic (airborne windup, ready stance, serve hold). Everyone faces along the court, so
-- every pose reads in profile from the side camera.
--
-- Bots have no Animate script. Each client plays Roblox's default R15 idle, run, jump and fall
-- animations on them (Assets.BotAnimations) and falls back to a procedural run cycle until
-- those load, or if the slots are cleared.
--
-- Uploaded action animations (Assets.Animations) replace the procedural pose for that action:
-- your own character plays them (they replicate to everyone), every client plays them on bots,
-- and other players' tracks arrive by replication, so no client doubles them up.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Assets = require(Shared.Assets)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local State = require(script.Parent.State)

local AnimationController = {}
-- name -> fn(dt): joint writes run after this module's every PreSimulation (a cinematic's pose)
AnimationController.after = {}

local player = Players.LocalPlayer
local rad = math.rad
local chars = {}
local tracks = setmetatable({}, { __mode = "k" })

-- degrees; R15 joint frames: +X on shoulders/hips swings the limb forward and up,
-- -X on knees bends them, -X on the waist leans forward, +Z raises the right arm sideways.
local POSE_DEFS = {
	Ready = {
		drop = 0.35,
		Waist = { -16, 0, 0 },
		Neck = { 10, 0, 0 },
		LeftHip = { 28, 0, -4 },
		RightHip = { 28, 0, 4 },
		LeftKnee = { -46, 0, 0 },
		RightKnee = { -46, 0, 0 },
		LeftAnkle = { 14, 0, 0 },
		RightAnkle = { 14, 0, 0 },
		LeftShoulder = { 38, 0, -8 },
		RightShoulder = { 38, 0, 8 },
		LeftElbow = { 34, 0, 0 },
		RightElbow = { 34, 0, 0 },
	},
	Bump = {
		drop = 0.5,
		Waist = { -22, 0, 0 },
		Neck = { 12, 0, 0 },
		LeftHip = { 38, 0, -6 },
		RightHip = { 38, 0, 6 },
		LeftKnee = { -58, 0, 0 },
		RightKnee = { -58, 0, 0 },
		LeftAnkle = { 18, 0, 0 },
		RightAnkle = { 18, 0, 0 },
		LeftShoulder = { 62, 0, 16 },
		RightShoulder = { 62, 0, -16 },
		LeftElbow = { 0, 0, 0 },
		RightElbow = { 0, 0, 0 },
		LeftWrist = { -10, 0, 0 },
		RightWrist = { -10, 0, 0 },
	},
	Set = {
		drop = 0.2,
		Waist = { 8, 0, 0 },
		Neck = { 24, 0, 0 },
		LeftHip = { 14, 0, 0 },
		RightHip = { 14, 0, 0 },
		LeftKnee = { -20, 0, 0 },
		RightKnee = { -20, 0, 0 },
		LeftShoulder = { 152, 0, -20 },
		RightShoulder = { 152, 0, 20 },
		LeftElbow = { 72, 0, 0 },
		RightElbow = { 72, 0, 0 },
		LeftWrist = { 30, 0, 0 },
		RightWrist = { 30, 0, 0 },
	},
	Windup = {
		Waist = { 14, 26, 0 },
		Neck = { 16, -14, 0 },
		LeftHip = { 24, 0, -6 },
		RightHip = { 10, 0, 6 },
		LeftKnee = { -52, 0, 0 },
		RightKnee = { -70, 0, 0 },
		LeftShoulder = { 148, 0, -10 },
		RightShoulder = { 172, -20, 42 },
		LeftElbow = { 18, 0, 0 },
		RightElbow = { 112, 0, 0 },
	},
	Swing = {
		Waist = { -32, -24, 0 },
		Neck = { -8, 10, 0 },
		LeftHip = { 38, 0, -6 },
		RightHip = { 30, 0, 6 },
		LeftKnee = { -48, 0, 0 },
		RightKnee = { -40, 0, 0 },
		LeftShoulder = { 36, 0, -24 },
		RightShoulder = { 70, 0, 12 },
		LeftElbow = { 44, 0, 0 },
		RightElbow = { 8, 0, 0 },
		RightWrist = { -30, 0, 0 },
	},
	Tip = {
		Waist = { -6, 8, 0 },
		Neck = { 18, 0, 0 },
		LeftHip = { 18, 0, 0 },
		RightHip = { 14, 0, 0 },
		LeftKnee = { -36, 0, 0 },
		RightKnee = { -40, 0, 0 },
		LeftShoulder = { 60, 0, -12 },
		RightShoulder = { 166, 0, 10 },
		LeftElbow = { 30, 0, 0 },
		RightElbow = { 24, 0, 0 },
		RightWrist = { 40, 0, 0 },
	},
	Block = {
		Waist = { -6, 0, 0 },
		Neck = { 6, 0, 0 },
		LeftHip = { 6, 0, -3 },
		RightHip = { 6, 0, 3 },
		LeftKnee = { -12, 0, 0 },
		RightKnee = { -12, 0, 0 },
		LeftShoulder = { 172, 0, -8 },
		RightShoulder = { 172, 0, 8 },
		LeftElbow = { 4, 0, 0 },
		RightElbow = { 4, 0, 0 },
		LeftWrist = { 20, 0, 0 },
		RightWrist = { 20, 0, 0 },
	},
	Dive = {
		drop = 1.6,
		Root = { -72, 0, 0 },
		Neck = { 48, 0, 0 },
		LeftHip = { -8, 0, -6 },
		RightHip = { -8, 0, 6 },
		LeftKnee = { -24, 0, 0 },
		RightKnee = { -18, 0, 0 },
		LeftShoulder = { 164, 0, 12 },
		RightShoulder = { 164, 0, -12 },
		LeftElbow = { 0, 0, 0 },
		RightElbow = { 0, 0, 0 },
	},
	-- a run-in: leaning in, both arms swung back; the legs keep the run cycle (no longer the double
	-- approach's: it doesn't move you any more)
	Approach = {
		Waist = { -22, 0, 0 },
		Neck = { 14, 0, 0 },
		LeftShoulder = { -44, 0, -12 },
		RightShoulder = { -44, 0, 12 },
		LeftElbow = { 18, 0, 0 },
		RightElbow = { 18, 0, 0 },
	},
	-- Feral Leap's charge: low over the floor, head up, arms swept back like claws ready to pounce;
	-- the legs keep the run cycle
	Prowl = {
		Waist = { -40, 0, 0 },
		Neck = { 28, 0, 0 },
		LeftShoulder = { -64, 0, -20 },
		RightShoulder = { -64, 0, 20 },
		LeftElbow = { 34, 0, 0 },
		RightElbow = { 34, 0, 0 },
		LeftWrist = { 24, 0, 0 },
		RightWrist = { 24, 0, 0 },
	},
	Gather = {
		drop = 0.75,
		Waist = { -30, 0, 0 },
		Neck = { 18, 0, 0 },
		LeftHip = { 52, 0, -4 },
		RightHip = { 52, 0, 4 },
		LeftKnee = { -78, 0, 0 },
		RightKnee = { -78, 0, 0 },
		LeftAnkle = { 22, 0, 0 },
		RightAnkle = { 22, 0, 0 },
		LeftShoulder = { -48, 0, -10 },
		RightShoulder = { -48, 0, 10 },
		LeftElbow = { 10, 0, 0 },
		RightElbow = { 10, 0, 0 },
	},
	Stance = {
		drop = 0.7,
		Waist = { -26, 0, 0 },
		Neck = { 16, 0, 0 },
		LeftHip = { 46, 0, -8 },
		RightHip = { 46, 0, 8 },
		LeftKnee = { -68, 0, 0 },
		RightKnee = { -68, 0, 0 },
		LeftAnkle = { 20, 0, 0 },
		RightAnkle = { 20, 0, 0 },
		LeftShoulder = { 58, 0, 14 },
		RightShoulder = { 58, 0, -14 },
		LeftElbow = { 4, 0, 0 },
		RightElbow = { 4, 0, 0 },
	},
	Crouch = {
		drop = 0.6,
		Waist = { -12, 0, 0 },
		Neck = { 10, 0, 0 },
		LeftHip = { 40, 0, -4 },
		RightHip = { 40, 0, 4 },
		LeftKnee = { -64, 0, 0 },
		RightKnee = { -64, 0, 0 },
		LeftAnkle = { 18, 0, 0 },
		RightAnkle = { 18, 0, 0 },
		LeftShoulder = { 96, 0, -6 },
		RightShoulder = { 96, 0, 6 },
		LeftElbow = { 70, 0, 0 },
		RightElbow = { 70, 0, 0 },
	},
	Charge = {
		Waist = { 22, 34, 0 },
		Neck = { 18, -20, 0 },
		LeftHip = { 30, 0, -8 },
		RightHip = { 6, 0, 8 },
		LeftKnee = { -58, 0, 0 },
		RightKnee = { -84, 0, 0 },
		LeftShoulder = { 140, 0, -24 },
		RightShoulder = { 176, -30, 58 },
		LeftElbow = { 26, 0, 0 },
		RightElbow = { 128, 0, 0 },
	},
	-- Azure charge, pulsing: the hitting hand pulled higher and further back, the body coiled
	ChargePulse = {
		Waist = { 28, 40, 0 },
		Neck = { 22, -24, 0 },
		LeftHip = { 26, 0, -8 },
		RightHip = { 0, 0, 8 },
		LeftKnee = { -64, 0, 0 },
		RightKnee = { -92, 0, 0 },
		LeftShoulder = { 128, 0, -30 },
		RightShoulder = { 184, -38, 64 },
		LeftElbow = { 34, 0, 0 },
		RightElbow = { 138, 0, 0 },
		RightWrist = { -25, 0, 0 },
	},
	TossReady = {
		Waist = { 4, 6, 0 },
		Neck = { 14, 0, 0 },
		LeftShoulder = { 110, 0, -6 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 60, -10, 20 },
		RightElbow = { 60, 0, 0 },
	},
	-- a front kick (Gunwoo's entrance kicks his own teammate down: EntranceController's decree)
	-- Laith's entrance (EntranceController's "sunsea"): flying in tucked, one arm reaching ahead
	-- (the owner's reference), and the fist bump with Kaien
	SunFall = {
		Waist = { 26, 0, 0 },
		Neck = { -14, 0, 0 },
		LeftHip = { 84, 0, -8 },
		RightHip = { 62, 0, 8 },
		LeftKnee = { -110, 0, 0 },
		RightKnee = { -96, 0, 0 },
		RightShoulder = { 150, 0, 14 },
		RightElbow = { 10, 0, 0 },
		LeftShoulder = { 30, 0, -40 },
		LeftElbow = { 70, 0, 0 },
	},
	FistBump_R = {
		Waist = { 4, -14, 0 },
		Neck = { 4, 10, 0 },
		RightShoulder = { 84, 0, 6 },
		RightElbow = { 14, 0, 0 },
		LeftShoulder = { 6, 0, -12 },
		LeftElbow = { 30, 0, 0 },
		RightHip = { 10, 0, 4 },
		LeftHip = { -6, 0, -4 },
	},
	Kick_Front = {
		Waist = { 16, 0, 0 },
		Neck = { -8, 0, 0 },
		RightHip = { 100, 0, 4 },
		RightKnee = { -6, 0, 0 },
		RightAnkle = { -20, 0, 0 },
		LeftHip = { -8, 0, -3 },
		LeftKnee = { -22, 0, 0 },
		LeftShoulder = { 50, 0, -40 },
		RightShoulder = { -25, 0, 35 },
		LeftElbow = { 30, 0, 0 },
		RightElbow = { 20, 0, 0 },
	},
	Knockback = {
		drop = 0.4,
		Waist = { 26, 0, 0 },
		Neck = { 30, 0, 0 },
		LeftHip = { 8, 0, -8 },
		RightHip = { 8, 0, 8 },
		LeftKnee = { -30, 0, 0 },
		RightKnee = { -30, 0, 0 },
		LeftShoulder = { 30, 0, -40 },
		RightShoulder = { 30, 0, 40 },
		LeftElbow = { 10, 0, 0 },
		RightElbow = { 10, 0, 0 },
	},
	Toss = {
		Waist = { 6, 10, 0 },
		Neck = { 22, 0, 0 },
		LeftShoulder = { 150, 0, -8 },
		RightShoulder = { 110, -10, 34 },
		LeftElbow = { 10, 0, 0 },
		RightElbow = { 70, 0, 0 },
	},
	Hold = {
		LeftShoulder = { 72, 0, 6 },
		LeftElbow = { 38, 0, 0 },
		RightShoulder = { 20, 0, 6 },
		RightElbow = { 20, 0, 0 },
		Neck = { -6, 0, 0 },
	},
	Celebrate = {
		Waist = { 12, 0, 0 },
		Neck = { 18, 0, 0 },
		LeftShoulder = { 160, 0, -38 },
		RightShoulder = { 160, 0, 38 },
		LeftElbow = { 12, 0, 0 },
		RightElbow = { 12, 0, 0 },
		LeftHip = { 8, 0, -8 },
		RightHip = { 8, 0, 8 },
	},
	Burst = {
		Waist = { 16, 0, 0 },
		Neck = { 22, 0, 0 },
		LeftShoulder = { 24, 0, -62 },
		RightShoulder = { 24, 0, 62 },
		LeftElbow = { 26, 0, 0 },
		RightElbow = { 26, 0, 0 },
		LeftHip = { 18, 0, -12 },
		RightHip = { 18, 0, 12 },
		LeftKnee = { -30, 0, 0 },
		RightKnee = { -30, 0, 0 },
	},
	-- spike jump, modelled on The Spike: arms swing up on takeoff...
	Rise = {
		Waist = { 8, 0, 0 },
		Neck = { 12, 0, 0 },
		LeftShoulder = { 165, 0, -10 },
		RightShoulder = { 165, 0, 10 },
		LeftElbow = { 10, 0, 0 },
		RightElbow = { 10, 0, 0 },
		LeftHip = { -6, 0, -4 },
		RightHip = { -14, 0, 4 },
		LeftKnee = { -50, 0, 0 },
		RightKnee = { -70, 0, 0 },
		LeftAnkle = { -20, 0, 0 },
		RightAnkle = { -20, 0, 0 },
	},
	-- ...then the bow-draw at the top: back arched, hitting arm cocked behind the head, the other
	-- arm aiming at the ball, legs kicked back
	Cock = {
		Waist = { 22, 30, 0 },
		Neck = { 14, -18, 0 },
		LeftShoulder = { 150, 0, -14 },
		LeftElbow = { 12, 0, 0 },
		RightShoulder = { 175, -35, 48 },
		RightElbow = { 125, 0, 0 },
		RightWrist = { -20, 0, 0 },
		LeftHip = { -10, 0, -6 },
		RightHip = { -26, 0, 8 },
		LeftKnee = { -78, 0, 0 },
		RightKnee = { -100, 0, 0 },
		LeftAnkle = { -25, 0, 0 },
		RightAnkle = { -25, 0, 0 },
	},
	-- contact: the arm snaps straight up and forward
	SpikeReach = {
		Waist = { -10, -20, 0 },
		Neck = { 0, 10, 0 },
		LeftShoulder = { 90, 0, -20 },
		LeftElbow = { 40, 0, 0 },
		RightShoulder = { 160, 0, 15 },
		RightElbow = { 5, 0, 0 },
		RightWrist = { 10, 0, 0 },
		LeftHip = { -5, 0, -4 },
		RightHip = { -15, 0, 4 },
		LeftKnee = { -70, 0, 0 },
		RightKnee = { -85, 0, 0 },
	},
	-- the whip: arm through the ball, torso jackknifes, legs come forward
	SpikeSnap = {
		Root = { -12, 0, 0 },
		Waist = { -38, -28, 0 },
		Neck = { -10, 10, 0 },
		LeftShoulder = { 20, 0, -30 },
		LeftElbow = { 50, 0, 0 },
		RightShoulder = { 45, 0, 10 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -35, 0, 0 },
		LeftHip = { 48, 0, -6 },
		RightHip = { 40, 0, 6 },
		LeftKnee = { -45, 0, 0 },
		RightKnee = { -35, 0, 0 },
	},
	SpikeFollow = {
		Root = { -6, 0, 0 },
		Waist = { -24, -12, 0 },
		Neck = { 4, 0, 0 },
		LeftShoulder = { 30, 0, -20 },
		LeftElbow = { 40, 0, 0 },
		RightShoulder = { 10, 0, -10 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 40, 0, -6 },
		RightHip = { 34, 0, 6 },
		LeftKnee = { -70, 0, 0 },
		RightKnee = { -60, 0, 0 },
	},
	-- Spike styles (V Points unlocks): each swaps the bow-draw at the top of the jump and the
	-- swing through the ball. Classic is Cock + SpikeSnap above.
	Cock_Bow = {
		Waist = { 40, 18, 0 },
		Neck = { 20, -10, 0 },
		LeftShoulder = { 160, 0, -20 },
		LeftElbow = { 10, 0, 0 },
		RightShoulder = { 185, -30, 55 },
		RightElbow = { 140, 0, 0 },
		RightWrist = { -25, 0, 0 },
		LeftHip = { -30, 0, -6 },
		RightHip = { -40, 0, 8 },
		LeftKnee = { -110, 0, 0 },
		RightKnee = { -122, 0, 0 },
		LeftAnkle = { -30, 0, 0 },
		RightAnkle = { -30, 0, 0 },
	},
	-- Circular Swing (the owner: "yuji nishida's circular arm swing", then "the non hitting arm
	-- drawn straight up, and the hitting arm working its way up from the bottom drawing very far
	-- back then unleashing it"): the off-hand goes straight up and stays there; the hitting arm
	-- stays low and is drawn all the way back, straight, down behind the hip with the chest open;
	-- then it's unleashed back, up and over the top and through.
	-- Its shoulder's X only falls the whole way, each key under 90 degrees from the next, so every
	-- blend keeps going round.
	Rise_Circular = {
		Waist = { 8, 12, 0 },
		Neck = { 12, -6, 0 },
		LeftShoulder = { 178, 0, -6 },
		LeftElbow = { 0, 0, 0 },
		RightShoulder = { -25, 0, 8 },
		RightElbow = { 5, 0, 0 },
		LeftHip = { -6, 0, -4 },
		RightHip = { -14, 0, 4 },
		LeftKnee = { -50, 0, 0 },
		RightKnee = { -70, 0, 0 },
		LeftAnkle = { -20, 0, 0 },
		RightAnkle = { -20, 0, 0 },
	},
	Circ_Back = {
		Waist = { 10, 24, 0 },
		Neck = { 14, -16, 0 },
		LeftShoulder = { 180, 0, -6 },
		LeftElbow = { 0, 0, 0 },
		RightShoulder = { -45, 0, 10 },
		RightElbow = { 0, 0, 0 },
		LeftHip = { -10, 0, -6 },
		RightHip = { -26, 0, 8 },
		LeftKnee = { -78, 0, 0 },
		RightKnee = { -100, 0, 0 },
		LeftAnkle = { -25, 0, 0 },
		RightAnkle = { -25, 0, 0 },
	},
	-- drawn all the way back: the hitting arm straight, low, down and behind the hip (the owner: "i
	-- want the arm low and drawn back, and the other hand held high"), the off-hand straight up
	Cock_Circular = {
		Waist = { 12, 34, 0 },
		Neck = { 14, -22, 0 },
		LeftShoulder = { 182, 0, -4 },
		LeftElbow = { 0, 0, 0 },
		RightShoulder = { -62, 0, 12 },
		RightElbow = { 0, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftHip = { -14, 0, -6 },
		RightHip = { -34, 0, 8 },
		LeftKnee = { -86, 0, 0 },
		RightKnee = { -110, 0, 0 },
		LeftAnkle = { -25, 0, 0 },
		RightAnkle = { -25, 0, 0 },
	},
	Circ_Up = {
		Waist = { 14, 20, 0 },
		Neck = { 10, -10, 0 },
		LeftShoulder = { 130, 0, -14 },
		LeftElbow = { 20, 0, 0 },
		RightShoulder = { -135, 0, 14 },
		RightElbow = { 0, 0, 0 },
		LeftHip = { 0, 0, -6 },
		RightHip = { -10, 0, 6 },
		LeftKnee = { -75, 0, 0 },
		RightKnee = { -90, 0, 0 },
	},
	Circ_Top = {
		Waist = { -10, -10, 0 },
		Neck = { 2, 4, 0 },
		LeftShoulder = { 60, 0, -26 },
		LeftElbow = { 40, 0, 0 },
		RightShoulder = { -215, 0, 8 },
		RightElbow = { 0, 0, 0 },
		RightWrist = { 10, 0, 0 },
		LeftHip = { 20, 0, -6 },
		RightHip = { 10, 0, 6 },
		LeftKnee = { -60, 0, 0 },
		RightKnee = { -70, 0, 0 },
	},
	Circ_Snap = {
		Root = { -18, 0, 0 },
		Waist = { -50, -34, 0 },
		Neck = { -12, 12, 0 },
		LeftShoulder = { 10, 0, -30 },
		LeftElbow = { 50, 0, 0 },
		RightShoulder = { -300, 0, 8 },
		RightElbow = { 8, 0, 0 },
		RightWrist = { -45, 0, 0 },
		LeftHip = { 62, 0, -6 },
		RightHip = { 54, 0, 6 },
		LeftKnee = { -36, 0, 0 },
		RightKnee = { -28, 0, 0 },
	},
	Circ_Through = {
		Root = { -10, 0, 0 },
		Waist = { -34, -22, 0 },
		Neck = { -2, 6, 0 },
		LeftShoulder = { 25, 0, -24 },
		LeftElbow = { 45, 0, 0 },
		RightShoulder = { -342, 0, -6 },
		RightElbow = { 20, 0, 0 },
		LeftHip = { 48, 0, -6 },
		RightHip = { 40, 0, 6 },
		LeftKnee = { -55, 0, 0 },
		RightKnee = { -48, 0, 0 },
	},
	Snap_Bow = {
		Root = { -20, 0, 0 },
		Waist = { -55, -20, 0 },
		Neck = { -14, 10, 0 },
		LeftShoulder = { 10, 0, -30 },
		LeftElbow = { 50, 0, 0 },
		RightShoulder = { 35, 0, 10 },
		RightElbow = { 5, 0, 0 },
		RightWrist = { -45, 0, 0 },
		LeftHip = { 70, 0, -6 },
		RightHip = { 62, 0, 6 },
		LeftKnee = { -30, 0, 0 },
		RightKnee = { -25, 0, 0 },
	},
	Cock_Scissor = {
		Waist = { 18, 34, 0 },
		Neck = { 14, -18, 0 },
		LeftShoulder = { 150, 0, -14 },
		LeftElbow = { 12, 0, 0 },
		RightShoulder = { 175, -35, 48 },
		RightElbow = { 125, 0, 0 },
		RightWrist = { -20, 0, 0 },
		LeftHip = { 55, 0, -6 },
		LeftKnee = { -20, 0, 0 },
		RightHip = { -40, 0, 8 },
		RightKnee = { -95, 0, 0 },
		LeftAnkle = { 10, 0, 0 },
		RightAnkle = { -25, 0, 0 },
	},
	Snap_Scissor = {
		Root = { -10, 0, 0 },
		Waist = { -36, -30, 0 },
		Neck = { -10, 10, 0 },
		LeftShoulder = { 20, 0, -30 },
		LeftElbow = { 50, 0, 0 },
		RightShoulder = { 45, 0, 10 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -35, 0, 0 },
		LeftHip = { -35, 0, -6 },
		LeftKnee = { -90, 0, 0 },
		RightHip = { 70, 0, 6 },
		RightKnee = { -15, 0, 0 },
	},
	Cock_Hammer = {
		Waist = { 26, 0, 0 },
		Neck = { 16, 0, 0 },
		LeftShoulder = { 178, 0, -30 },
		RightShoulder = { 178, 0, 30 },
		LeftElbow = { 120, 0, 0 },
		RightElbow = { 120, 0, 0 },
		LeftHip = { -20, 0, -6 },
		RightHip = { -20, 0, 6 },
		LeftKnee = { -95, 0, 0 },
		RightKnee = { -95, 0, 0 },
		LeftAnkle = { -25, 0, 0 },
		RightAnkle = { -25, 0, 0 },
	},
	Snap_Hammer = {
		Root = { -14, 0, 0 },
		Waist = { -44, 0, 0 },
		Neck = { -10, 0, 0 },
		LeftShoulder = { 40, 0, -10 },
		RightShoulder = { 40, 0, 10 },
		LeftElbow = { 5, 0, 0 },
		RightElbow = { 5, 0, 0 },
		LeftWrist = { -30, 0, 0 },
		RightWrist = { -30, 0, 0 },
		LeftHip = { 45, 0, -6 },
		RightHip = { 45, 0, 6 },
		LeftKnee = { -40, 0, 0 },
		RightKnee = { -40, 0, 0 },
	},
	Cock_Whirl = {
		Waist = { 16, 70, 0 },
		Neck = { 10, -40, 0 },
		LeftShoulder = { 90, 0, -70 },
		LeftElbow = { 20, 0, 0 },
		RightShoulder = { 160, -20, 80 },
		RightElbow = { 90, 0, 0 },
		LeftHip = { 10, 20, -10 },
		RightHip = { -30, 20, 10 },
		LeftKnee = { -60, 0, 0 },
		RightKnee = { -100, 0, 0 },
	},
	Snap_Whirl = {
		Root = { -8, -50, 0 },
		Waist = { -30, -70, 0 },
		Neck = { -6, 30, 0 },
		LeftShoulder = { 20, 0, -80 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 60, 0, 20 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -35, 0, 0 },
		LeftHip = { 40, -20, -6 },
		RightHip = { 30, -20, 6 },
		LeftKnee = { -40, 0, 0 },
		RightKnee = { -40, 0, 0 },
	},
	Spin_Whirl = {
		Root = { -6, -20, 0 },
		Waist = { -24, -30, 0 },
		Neck = { 0, 10, 0 },
		LeftShoulder = { 40, 0, -50 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 20, 0, -20 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 40, 0, -6 },
		RightHip = { 34, 0, 6 },
		LeftKnee = { -60, 0, 0 },
		RightKnee = { -60, 0, 0 },
	},
	-- Tornado 360 (the owner: "a 360 jump"): on the way up the spiker tucks and spins a full turn
	-- (Air_Tornado: keys 120 degrees apart, so every blend turns the same way), opens into the
	-- bow-draw facing the net, and whips through the ball with a twist.
	Tuck_T0 = {
		Root = { 0, 0, 0 },
		Waist = { 10, 0, 0 },
		Neck = { 6, 0, 0 },
		LeftShoulder = { 40, 0, -20 },
		LeftElbow = { 115, 0, 0 },
		RightShoulder = { 40, 0, 20 },
		RightElbow = { 115, 0, 0 },
		LeftHip = { 55, 0, -4 },
		RightHip = { 55, 0, 4 },
		LeftKnee = { -105, 0, 0 },
		RightKnee = { -105, 0, 0 },
		LeftAnkle = { -20, 0, 0 },
		RightAnkle = { -20, 0, 0 },
	},
	Tuck_T120 = {
		Root = { 0, -120, 0 },
		Waist = { 10, 0, 0 },
		Neck = { 6, 0, 0 },
		LeftShoulder = { 40, 0, -20 },
		LeftElbow = { 115, 0, 0 },
		RightShoulder = { 40, 0, 20 },
		RightElbow = { 115, 0, 0 },
		LeftHip = { 55, 0, -4 },
		RightHip = { 55, 0, 4 },
		LeftKnee = { -105, 0, 0 },
		RightKnee = { -105, 0, 0 },
		LeftAnkle = { -20, 0, 0 },
		RightAnkle = { -20, 0, 0 },
	},
	Tuck_T240 = {
		Root = { 0, -240, 0 },
		Waist = { 12, 10, 0 },
		Neck = { 8, -6, 0 },
		LeftShoulder = { 70, 0, -20 },
		LeftElbow = { 80, 0, 0 },
		RightShoulder = { 90, 0, 30 },
		RightElbow = { 100, 0, 0 },
		LeftHip = { 30, 0, -4 },
		RightHip = { 20, 0, 4 },
		LeftKnee = { -90, 0, 0 },
		RightKnee = { -100, 0, 0 },
		LeftAnkle = { -20, 0, 0 },
		RightAnkle = { -20, 0, 0 },
	},
	Cock_Tornado = {
		Root = { 0, -360, 0 },
		Waist = { 24, 36, 0 },
		Neck = { 14, -20, 0 },
		LeftShoulder = { 155, 0, -16 },
		LeftElbow = { 10, 0, 0 },
		RightShoulder = { 180, -35, 50 },
		RightElbow = { 130, 0, 0 },
		RightWrist = { -20, 0, 0 },
		LeftHip = { -10, 0, -8 },
		RightHip = { -30, 0, 10 },
		LeftKnee = { -80, 0, 0 },
		RightKnee = { -105, 0, 0 },
		LeftAnkle = { -25, 0, 0 },
		RightAnkle = { -25, 0, 0 },
	},
	Snap_Tornado = {
		Root = { -14, -40, 0 },
		Waist = { -40, -30, 0 },
		Neck = { -10, 12, 0 },
		LeftShoulder = { 15, 0, -35 },
		LeftElbow = { 50, 0, 0 },
		RightShoulder = { 50, 0, 12 },
		RightElbow = { 5, 0, 0 },
		RightWrist = { -40, 0, 0 },
		LeftHip = { 50, 0, -6 },
		RightHip = { 42, 0, 6 },
		LeftKnee = { -40, 0, 0 },
		RightKnee = { -30, 0, 0 },
	},
	-- Dropkick (the owner, 2026-11-17, a flipbook by Lemonkey-144: "a jump style animation we can
	-- do"): up off both feet with the arms swung high, then tipping back with the knees pulled to
	-- the chest until the spiker lies flat in the air, feet to the net; at the contact both legs
	-- fire out straight together, toes pointed, the arms flung back past the head; then the body
	-- comes back upright to land. (Root X: positive lies back, the feet coming forward to the net;
	-- the legs angle up from the flat body so the feet meet the ball up at hitting height)
	Drop_Start = {
		Root = { 0, 0, 0 },
		Waist = { 6, 0, 0 },
		Neck = { 8, 0, 0 },
		LeftShoulder = { 160, 0, -15 },
		RightShoulder = { 160, 0, 15 },
		LeftElbow = { 8, 0, 0 },
		RightElbow = { 8, 0, 0 },
		LeftHip = { 20, 0, -4 },
		RightHip = { 20, 0, 4 },
		LeftKnee = { -45, 0, 0 },
		RightKnee = { -45, 0, 0 },
	},
	Drop_Tilt = {
		Root = { 40, 0, 0 },
		Waist = { 12, 0, 0 },
		Neck = { 16, 0, 0 },
		LeftShoulder = { 100, 0, -55 },
		RightShoulder = { 100, 0, 55 },
		LeftElbow = { 25, 0, 0 },
		RightElbow = { 25, 0, 0 },
		LeftHip = { 85, 0, -4 },
		RightHip = { 85, 0, 4 },
		LeftKnee = { -100, 0, 0 },
		RightKnee = { -100, 0, 0 },
	},
	Cock_Dropkick = {
		Root = { 66, 0, 0 },
		Waist = { 18, 0, 0 },
		Neck = { 24, 0, 0 },
		LeftShoulder = { 70, 0, -85 },
		RightShoulder = { 70, 0, 85 },
		LeftElbow = { 20, 0, 0 },
		RightElbow = { 20, 0, 0 },
		LeftHip = { 120, 0, -3 },
		RightHip = { 120, 0, 3 },
		LeftKnee = { -120, 0, 0 },
		RightKnee = { -120, 0, 0 },
		LeftAnkle = { -15, 0, 0 },
		RightAnkle = { -15, 0, 0 },
	},
	Kick_Dropkick = {
		Root = { 72, 0, 0 },
		Waist = { -4, 0, 0 },
		Neck = { 20, 0, 0 },
		LeftShoulder = { 165, 0, -35 },
		RightShoulder = { 165, 0, 35 },
		LeftElbow = { 10, 0, 0 },
		RightElbow = { 10, 0, 0 },
		LeftHip = { 55, 0, -2 },
		RightHip = { 55, 0, 2 },
		LeftKnee = { 0, 0, 0 },
		RightKnee = { 0, 0, 0 },
		LeftAnkle = { 30, 0, 0 },
		RightAnkle = { 30, 0, 0 },
	},
	Drop_Fall = {
		Root = { 55, 0, 0 },
		Waist = { 10, 0, 0 },
		Neck = { 14, 0, 0 },
		LeftShoulder = { 90, 0, -70 },
		RightShoulder = { 90, 0, 70 },
		LeftElbow = { 25, 0, 0 },
		RightElbow = { 25, 0, 0 },
		LeftHip = { 60, 0, -4 },
		RightHip = { 60, 0, 4 },
		LeftKnee = { -70, 0, 0 },
		RightKnee = { -70, 0, 0 },
	},
	-- Bicycle Kick (the owner: "a bicycle kick"): back to the net on the way up (a half turn), then
	-- a backflip; at the contact the kicking leg snaps straight over the head (so the ball goes
	-- toward the net), the flip comes round and the spiker turns back to the net as they fall.
	-- Once turned round the root is Rx(180 - p) * Rz(180): p is the flip, backward from their new
	-- facing; keys stay under 180 degrees apart, so every blend goes the right way round.
	Bike_Start = {
		Root = { 0, 0, 0 },
		Waist = { 8, 0, 0 },
		Neck = { 12, 0, 0 },
		LeftShoulder = { 150, 0, -20 },
		RightShoulder = { 150, 0, 20 },
		LeftElbow = { 10, 0, 0 },
		RightElbow = { 10, 0, 0 },
		LeftHip = { -6, 0, -4 },
		RightHip = { -14, 0, 4 },
		LeftKnee = { -50, 0, 0 },
		RightKnee = { -70, 0, 0 },
	},
	Bike_Turn90 = {
		Root = { 0, 90, 0 },
		Waist = { 6, 0, 0 },
		Neck = { 10, 0, 0 },
		LeftShoulder = { 60, 0, -30 },
		LeftElbow = { 40, 0, 0 },
		RightShoulder = { 60, 0, 30 },
		RightElbow = { 40, 0, 0 },
		LeftHip = { 40, 0, -6 },
		RightHip = { 20, 0, 6 },
		LeftKnee = { -80, 0, 0 },
		RightKnee = { -60, 0, 0 },
	},
	Bike_Turn180 = {
		Root = { 0, 180, 0 },
		Waist = { 12, 0, 0 },
		Neck = { 16, 0, 0 },
		LeftShoulder = { 70, 0, -50 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 70, 0, 50 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 80, 0, -6 },
		RightHip = { 10, 0, 6 },
		LeftKnee = { -60, 0, 0 },
		RightKnee = { -50, 0, 0 },
	},
	Bike_Lean = {
		Root = { 90, 0, 180 },
		Waist = { 16, 0, 0 },
		Neck = { 24, 0, 0 },
		LeftShoulder = { 80, 0, -75 },
		LeftElbow = { 20, 0, 0 },
		RightShoulder = { 80, 0, 75 },
		RightElbow = { 20, 0, 0 },
		LeftHip = { 115, 0, -6 },
		LeftKnee = { -20, 0, 0 },
		RightHip = { 10, 0, 6 },
		RightKnee = { -70, 0, 0 },
	},
	Cock_Bicycle = {
		Root = { 30, 0, 180 },
		Waist = { 18, 0, 0 },
		Neck = { 28, 0, 0 },
		LeftShoulder = { 90, 0, -80 },
		LeftElbow = { 15, 0, 0 },
		RightShoulder = { 90, 0, 80 },
		RightElbow = { 15, 0, 0 },
		LeftHip = { 20, 0, -6 },
		LeftKnee = { -40, 0, 0 },
		RightHip = { 105, 0, 6 },
		RightKnee = { -105, 0, 0 },
		RightAnkle = { -20, 0, 0 },
	},
	Kick_Bicycle = {
		Root = { -30, 0, 180 },
		Waist = { 20, 0, 0 },
		Neck = { 30, 0, 0 },
		LeftShoulder = { 70, 0, -95 },
		LeftElbow = { 10, 0, 0 },
		RightShoulder = { 70, 0, 95 },
		RightElbow = { 10, 0, 0 },
		LeftHip = { -35, 0, -6 },
		LeftKnee = { -25, 0, 0 },
		RightHip = { 160, 0, 6 },
		RightKnee = { 0, 0, 0 },
		RightAnkle = { 20, 0, 0 },
	},
	Bike_Over = {
		Root = { -120, 0, 180 },
		Waist = { 10, 0, 0 },
		Neck = { 16, 0, 0 },
		LeftShoulder = { 60, 0, -60 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 60, 0, 60 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 60, 0, -6 },
		LeftKnee = { -90, 0, 0 },
		RightHip = { 70, 0, 6 },
		RightKnee = { -90, 0, 0 },
	},
	Bike_Up = {
		Root = { -180, 0, 180 },
		Waist = { 0, 0, 0 },
		Neck = { 6, 0, 0 },
		LeftShoulder = { 40, 0, -40 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 40, 0, 40 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 30, 0, -6 },
		LeftKnee = { -60, 0, 0 },
		RightHip = { 30, 0, 6 },
		RightKnee = { -60, 0, 0 },
	},
	Bike_Back = {
		Root = { 0, 270, 0 },
		Waist = { -10, 0, 0 },
		Neck = { 4, 0, 0 },
		LeftShoulder = { 30, 0, -30 },
		LeftElbow = { 30, 0, 0 },
		RightShoulder = { 30, 0, 30 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 35, 0, -6 },
		LeftKnee = { -60, 0, 0 },
		RightHip = { 35, 0, 6 },
		RightKnee = { -60, 0, 0 },
	},
	Air = {
		Neck = { 8, 0, 0 },
		LeftShoulder = { 60, 0, -20 },
		RightShoulder = { 60, 0, 20 },
		LeftElbow = { 30, 0, 0 },
		RightElbow = { 30, 0, 0 },
		LeftHip = { 10, 0, -4 },
		RightHip = { 10, 0, 4 },
		LeftKnee = { -35, 0, 0 },
		RightKnee = { -35, 0, 0 },
	},
	-- receive: the platform drives up through the ball with the legs
	BumpLift = {
		drop = 0.25,
		Waist = { -14, 0, 0 },
		Neck = { 8, 0, 0 },
		LeftHip = { 22, 0, -6 },
		RightHip = { 22, 0, 6 },
		LeftKnee = { -30, 0, 0 },
		RightKnee = { -30, 0, 0 },
		LeftAnkle = { 8, 0, 0 },
		RightAnkle = { 8, 0, 0 },
		LeftShoulder = { 86, 0, 16 },
		RightShoulder = { 86, 0, -16 },
		LeftElbow = { 0, 0, 0 },
		RightElbow = { 0, 0, 0 },
		LeftWrist = { -10, 0, 0 },
		RightWrist = { -10, 0, 0 },
	},
	-- set: catch at the forehead, then push up onto the toes
	SetCatch = {
		drop = 0.35,
		Waist = { 6, 0, 0 },
		Neck = { 26, 0, 0 },
		LeftHip = { 24, 0, -4 },
		RightHip = { 24, 0, 4 },
		LeftKnee = { -40, 0, 0 },
		RightKnee = { -40, 0, 0 },
		LeftAnkle = { 10, 0, 0 },
		RightAnkle = { 10, 0, 0 },
		LeftShoulder = { 140, 0, -24 },
		RightShoulder = { 140, 0, 24 },
		LeftElbow = { 95, 0, 0 },
		RightElbow = { 95, 0, 0 },
		LeftWrist = { 45, 0, 0 },
		RightWrist = { 45, 0, 0 },
	},
	SetPush = {
		drop = -0.12,
		Waist = { 2, 0, 0 },
		Neck = { 22, 0, 0 },
		LeftHip = { 4, 0, -3 },
		RightHip = { 4, 0, 3 },
		LeftKnee = { -6, 0, 0 },
		RightKnee = { -6, 0, 0 },
		LeftAnkle = { -18, 0, 0 },
		RightAnkle = { -18, 0, 0 },
		LeftShoulder = { 172, 0, -10 },
		RightShoulder = { 172, 0, 10 },
		LeftElbow = { 8, 0, 0 },
		RightElbow = { 8, 0, 0 },
		LeftWrist = { 10, 0, 0 },
		RightWrist = { 10, 0, 0 },
	},
	SetPushBack = {
		drop = -0.1,
		Waist = { 22, 0, 0 },
		Neck = { 34, 0, 0 },
		LeftHip = { -4, 0, -3 },
		RightHip = { -4, 0, 3 },
		LeftKnee = { -10, 0, 0 },
		RightKnee = { -10, 0, 0 },
		LeftAnkle = { -18, 0, 0 },
		RightAnkle = { -18, 0, 0 },
		LeftShoulder = { 185, 0, -8 },
		RightShoulder = { 185, 0, 8 },
		LeftElbow = { 6, 0, 0 },
		RightElbow = { 6, 0, 0 },
		LeftWrist = { 20, 0, 0 },
		RightWrist = { 20, 0, 0 },
	},
	-- menu showcase poses (static, posed with AnimationController.poseModel)
	ShowCool = {
		Waist = { 0, -12, 0 },
		Neck = { 6, 14, -4 },
		RightShoulder = { 158, 0, 26 },
		RightElbow = { 128, 0, 0 },
		LeftShoulder = { 4, 0, -9 },
		LeftElbow = { 12, 0, 0 },
		LeftHip = { 2, 0, -5 },
		RightHip = { -3, 0, 7 },
		RightKnee = { -10, 0, 0 },
	},
	ShowIdle = {
		Waist = { 0, 8, 0 },
		Neck = { -4, -12, 3 },
		LeftShoulder = { 6, 0, -10 },
		RightShoulder = { -4, 0, 12 },
		LeftElbow = { 14, 0, 0 },
		RightElbow = { 10, 0, 0 },
		LeftHip = { 4, 0, -4 },
		RightHip = { -2, 0, 6 },
		LeftKnee = { -8, 0, 0 },
	},
	ShowReady = {
		Waist = { -14, 0, 0 },
		Neck = { 10, 0, 0 },
		LeftShoulder = { 40, 0, -10 },
		RightShoulder = { 40, 0, 10 },
		LeftElbow = { 40, 0, 0 },
		RightElbow = { 40, 0, 0 },
		LeftHip = { 24, 0, -6 },
		RightHip = { 24, 0, 6 },
		LeftKnee = { -40, 0, 0 },
		RightKnee = { -40, 0, 0 },
		LeftAnkle = { 12, 0, 0 },
		RightAnkle = { 12, 0, 0 },
	},
	-- intro poses (the Pose unlocks: the matchup intro and the winners' showcase), posed facing
	-- the camera; previewed offline from the real rig before they went in
	Intro_Ready = {
		drop = 0.45,
		Waist = { -18, -10, 0 },
		Neck = { 14, 10, 0 },
		LeftShoulder = { 34, 0, -10 },
		RightShoulder = { 34, 0, 10 },
		LeftElbow = { 24, 0, 0 },
		RightElbow = { 24, 0, 0 },
		LeftHip = { 30, 0, -12 },
		RightHip = { 30, 0, 12 },
		LeftKnee = { -48, 0, 0 },
		RightKnee = { -48, 0, 0 },
		LeftAnkle = { 16, 0, 0 },
		RightAnkle = { 16, 0, 0 },
	},
	Intro_Arms = {
		Waist = { 4, 0, 0 },
		Neck = { 10, 0, 6 },
		LeftShoulder = { 12, -75, -4 },
		LeftElbow = { 95, 0, 0 },
		RightShoulder = { 22, 75, 4 },
		RightElbow = { 92, 0, 0 },
		LeftHip = { 0, 0, -10 },
		RightHip = { 0, 0, 10 },
	},
	-- pointing at the other team, the free hand on the hip
	Intro_Point = {
		Waist = { 2, 18, 0 },
		Neck = { 6, -14, 0 },
		RightShoulder = { 115, 0, 12 },
		RightElbow = { 4, 0, 0 },
		LeftShoulder = { -15, -50, -40 },
		LeftElbow = { 95, 0, 0 },
		LeftHip = { 4, 0, -12 },
		RightHip = { 14, 0, 6 },
		RightKnee = { -18, 0, 0 },
	},
	-- Hwan's (the owner's art, 2026-11-26): a hand up on the sunglasses pushed up on his head, the
	-- other on his hip, his head tipped
	Intro_Shades = {
		Waist = { 2, -10, 4 },
		Neck = { 6, 12, -8 },
		RightShoulder = { 150, 0, 34 },
		RightElbow = { 118, 0, 0 },
		LeftShoulder = { 8, -24, -38 },
		LeftElbow = { 82, 0, 0 },
		LeftHip = { 4, 0, -10 },
		RightHip = { 10, 0, 8 },
		RightKnee = { -14, 0, 0 },
	},
	Intro_Fist = {
		Waist = { 6, -8, 0 },
		Neck = { 18, 0, 0 },
		RightShoulder = { 170, 0, 12 },
		RightElbow = { 10, 0, 0 },
		LeftShoulder = { 10, 0, -14 },
		LeftElbow = { 30, 0, 0 },
		RightHip = { 20, 0, 8 },
		RightKnee = { -30, 0, 0 },
		LeftHip = { -4, 0, -8 },
	},
	Intro_Flex = {
		Waist = { 6, 0, 0 },
		Neck = { 8, 0, 0 },
		LeftShoulder = { 90, 0, -90 },
		LeftElbow = { 100, 0, 0 },
		RightShoulder = { 90, 0, 90 },
		RightElbow = { 100, 0, 0 },
		LeftHip = { 0, 0, -12 },
		RightHip = { 0, 0, 12 },
	},
	-- the Winter Pass's poses (Config.Cosmetics.Pose; the owner: "christmas emotes"). Cold Hands:
	-- hunched, hugging yourself against the cold
	Intro_ColdHands = {
		Waist = { -10, 0, 0 },
		Neck = { 6, 0, 0 },
		LeftShoulder = { 40, -80, -4 },
		LeftElbow = { 112, 0, 0 },
		RightShoulder = { 48, 80, 4 },
		RightElbow = { 108, 0, 0 },
		LeftHip = { 2, 0, -3 },
		RightHip = { 2, 0, 3 },
		LeftKnee = { -8, 0, 0 },
		RightKnee = { -8, 0, 0 },
	},
	-- Snow Angel: arms swept up and out, legs apart, chin up
	Intro_SnowAngel = {
		Waist = { 6, 0, 0 },
		Neck = { 12, 0, 0 },
		LeftShoulder = { 10, 0, -128 },
		LeftElbow = { 6, 0, 0 },
		RightShoulder = { 10, 0, 128 },
		RightElbow = { 6, 0, 0 },
		LeftHip = { 0, 0, -22 },
		RightHip = { 0, 0, 22 },
	},
	-- Reindeer Antlers: both hands up at the temples, fingers spread like antlers, a head tilt
	Intro_Reindeer = {
		Waist = { 0, 0, 5 },
		Neck = { 6, 0, -10 },
		LeftShoulder = { 120, 0, -62 },
		LeftElbow = { 118, 0, 0 },
		RightShoulder = { 120, 0, 62 },
		RightElbow = { 118, 0, 0 },
		LeftHip = { 0, 0, -10 },
		RightHip = { 6, 0, 10 },
		RightKnee = { -10, 0, 0 },
	},
	-- Ho Ho Ho: leaning back laughing, both hands on the belly
	Intro_HoHoHo = {
		Waist = { 16, 0, 0 },
		Neck = { 18, 0, 0 },
		LeftShoulder = { 38, -38, -12 },
		LeftElbow = { 96, 0, 0 },
		RightShoulder = { 38, 38, 12 },
		RightElbow = { 96, 0, 0 },
		LeftHip = { -4, 0, -14 },
		RightHip = { -4, 0, 14 },
	},
	-- Ice Skater: gliding on one leg, leaning in, arms out wide, the other leg trailing behind
	Intro_IceSkater = {
		drop = 0.35,
		Waist = { -26, 0, 0 },
		Neck = { 22, 0, 0 },
		LeftShoulder = { 18, 0, -82 },
		LeftElbow = { 10, 0, 0 },
		RightShoulder = { 18, 0, 82 },
		RightElbow = { 10, 0, 0 },
		LeftHip = { 22, 0, -4 },
		LeftKnee = { -32, 0, 0 },
		RightHip = { -55, 0, 6 },
		RightKnee = { -12, 0, 0 },
	},
	-- off the ground in a spike's wind-up (the lineup floats it)
	Intro_Air = {
		drop = -2.5,
		Waist = { 14, 24, 0 },
		Neck = { 14, -16, 0 },
		RightShoulder = { 170, -30, 40 },
		RightElbow = { 120, 0, 0 },
		LeftShoulder = { 150, 0, -20 },
		LeftElbow = { 10, 0, 0 },
		LeftHip = { 40, 0, -8 },
		LeftKnee = { -70, 0, 0 },
		RightHip = { -10, 0, 8 },
		RightKnee = { -60, 0, 0 },
	},
	-- the losing side after a match: hands on the knees
	Intro_Tired = {
		drop = 0.9,
		Waist = { -42, 0, 0 },
		Neck = { 34, 0, 0 },
		LeftShoulder = { 58, 0, -8 },
		RightShoulder = { 58, 0, 8 },
		LeftElbow = { 12, 0, 0 },
		RightElbow = { 12, 0, 0 },
		LeftHip = { 48, 0, -8 },
		RightHip = { 48, 0, 8 },
		LeftKnee = { -52, 0, 0 },
		RightKnee = { -52, 0, 0 },
		LeftAnkle = { 8, 0, 0 },
		RightAnkle = { 8, 0, 0 },
	},
	LandCrouch = {
		drop = 0.7,
		Waist = { -20, 0, 0 },
		Neck = { 12, 0, 0 },
		LeftHip = { 46, 0, -6 },
		RightHip = { 46, 0, 6 },
		LeftKnee = { -80, 0, 0 },
		RightKnee = { -80, 0, 0 },
		LeftAnkle = { 24, 0, 0 },
		RightAnkle = { 24, 0, 0 },
		LeftShoulder = { 30, 0, -14 },
		RightShoulder = { 30, 0, 14 },
		LeftElbow = { 30, 0, 0 },
		RightElbow = { 30, 0, 0 },
	},
}

local DURATION = {
	Kick_Front = 0.6,
	SunFall = 1.7,
	FistBump_R = 1.3,
	Gather = 0.14,
	Knockback = 0.5,
	Bump = 0.32,
	Set = 0.3,
	Swing = 0.34,
	Tip = 0.28,
	Block = 0.42,
	Toss = 0.36,
	Celebrate = 1.4,
	Burst = 0.8,
}

-- precompute CFrames
local POSES = {}
for name, def in pairs(POSE_DEFS) do
	local joints = {}
	for joint, a in pairs(def) do
		if joint ~= "drop" then
			joints[joint] = CFrame.Angles(rad(a[1]), rad(a[2]), rad(a[3]))
		end
	end
	local drop = def.drop or 0
	if drop ~= 0 then
		joints.Root = CFrame.new(0, -drop, 0) * (joints.Root or CFrame.identity)
	end
	POSES[name] = joints
end

-- Keyframed clips: a pose per key, eased between keys. Joints missing from a key hold the
-- nearest key's value, so every key is a full pose for the joints the clip touches.
local EASE = {
	out = function(a)
		return 1 - (1 - a) * (1 - a)
	end,
	inq = function(a)
		return a * a
	end,
	smooth = function(a)
		return a * a * (3 - 2 * a)
	end,
	linear = function(a)
		return a
	end,
}

local CLIP_DEFS = {
	-- spike contact: reach, whip through, follow through into the fall
	Swing = {
		dur = 0.5,
		keys = { { 0, "SpikeReach" }, { 0.05, "SpikeSnap", "out" }, { 0.24, "SpikeFollow", "smooth" } },
	},
	Swing_Bow = {
		dur = 0.55,
		keys = { { 0, "SpikeReach" }, { 0.05, "Snap_Bow", "out" }, { 0.28, "SpikeFollow", "smooth" } },
	},
	Swing_Scissor = {
		dur = 0.5,
		keys = { { 0, "SpikeReach" }, { 0.05, "Snap_Scissor", "out" }, { 0.26, "SpikeFollow", "smooth" } },
	},
	Swing_Hammer = {
		dur = 0.5,
		keys = { { 0, "Cock_Hammer" }, { 0.06, "Snap_Hammer", "out" }, { 0.26, "SpikeFollow", "smooth" } },
	},
	Swing_Whirl = {
		dur = 0.6,
		keys = { { 0, "SpikeReach" }, { 0.06, "Snap_Whirl", "out" }, { 0.16, "Spin_Whirl", "smooth" }, { 0.34, "SpikeFollow", "smooth" } },
	},
	-- Circular Swing: up from the bottom and drawn all the way back after the rise (Air_), then
	-- unleashed over the top and through
	Air_Circular = {
		dur = 0.3,
		keys = { { 0, "Rise_Circular" }, { 0.13, "Circ_Back", "smooth" }, { 0.3, "Cock_Circular", "out" } },
	},
	Swing_Circular = {
		dur = 0.52,
		keys = { { 0, "Cock_Circular" }, { 0.03, "Circ_Up", "linear" }, { 0.06, "Circ_Top", "linear" }, { 0.11, "Circ_Snap", "out" }, { 0.21, "Circ_Through", "smooth" }, { 0.44, "SpikeFollow", "smooth" } },
	},
	-- Tornado 360: the spin on the way up (Air_: pick plays it after the rise, then holds its last
	-- key, the bow-draw, until the swing), and the whip through the ball
	Air_Tornado = {
		dur = 0.34,
		keys = { { 0, "Tuck_T0" }, { 0.1, "Tuck_T120", "linear" }, { 0.2, "Tuck_T240", "linear" }, { 0.34, "Cock_Tornado", "out" } },
	},
	Swing_Tornado = {
		dur = 0.5,
		keys = { { 0, "Cock_Tornado" }, { 0.05, "Snap_Tornado", "out" }, { 0.26, "SpikeFollow", "smooth" } },
	},
	-- Bicycle Kick: the half turn and the lean back on the way up, then the kick at the contact and
	-- the rest of the backflip, turning back to the net
	Air_Bicycle = {
		dur = 0.44,
		keys = { { 0, "Bike_Start" }, { 0.1, "Bike_Turn90", "linear" }, { 0.2, "Bike_Turn180", "linear" }, { 0.32, "Bike_Lean", "smooth" }, { 0.44, "Cock_Bicycle", "smooth" } },
	},
	Swing_Bicycle = {
		dur = 0.64,
		keys = { { 0, "Cock_Bicycle" }, { 0.06, "Kick_Bicycle", "out" }, { 0.18, "Bike_Over", "linear" }, { 0.3, "Bike_Up", "linear" }, { 0.44, "Bike_Back", "smooth" }, { 0.64, "SpikeFollow", "smooth" } },
	},
	-- Dropkick: tipping back to lie flat on the way up, then both feet at the contact and back
	-- upright for the landing
	Air_Dropkick = {
		dur = 0.4,
		keys = { { 0, "Drop_Start" }, { 0.16, "Drop_Tilt", "smooth" }, { 0.4, "Cock_Dropkick", "smooth" } },
	},
	Swing_Dropkick = {
		dur = 0.62,
		keys = { { 0, "Cock_Dropkick" }, { 0.06, "Kick_Dropkick", "out" }, { 0.2, "Kick_Dropkick" }, { 0.4, "Drop_Fall", "smooth" }, { 0.62, "SpikeFollow", "smooth" } },
	},
	Bump = {
		dur = 0.45,
		keys = { { 0, "Bump" }, { 0.09, "BumpLift", "out" }, { 0.45, "BumpLift" } },
	},
	Set = {
		dur = 0.42,
		keys = { { 0, "SetCatch" }, { 0.09, "SetPush", "out" }, { 0.42, "SetPush" } },
	},
	SetBack = {
		dur = 0.45,
		keys = { { 0, "SetCatch" }, { 0.1, "SetPushBack", "out" }, { 0.45, "SetPushBack" } },
	},
	-- looped while a stance of the same name holds ("Charge" plays "ChargeLoop")
	ChargeLoop = {
		dur = 0.6,
		keys = { { 0, "Charge" }, { 0.3, "ChargePulse", "smooth" }, { 0.6, "Charge", "smooth" } },
	},
	Land = {
		dur = 0.34,
		weight = 0.9,
		keys = { { 0, "LandCrouch" }, { 0.12, "LandCrouch" }, { 0.34, "Ready", "smooth" } },
	},
}

-- The attack was drawn left-handed (the owner, 2026-10-15: "just noticed all the character swing
-- animations are left handed"): in the bow-draw the arm drawn back behind the head was the left,
-- and it swept forward through the ball while the right only reached up. Every attacking pose (the
-- spike's draw, contact and follow-through, each style's, the airborne windup, Azure's charge) is
-- mirrored across the body's middle, left and right swapped, so the right arm draws back and
-- swings (and the Reaper's scythe, in the right hand, swings with it). The serve toss stays the
-- left hand's; the tip was already the right's.
local function mirrorCF(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end
local MIRRORED = { Windup = true, Swing = true, Cock = true, SpikeReach = true, SpikeSnap = true, SpikeFollow = true, Charge = true, ChargePulse = true, Spin_Whirl = true, Kick_Bicycle = true }
local MIRROR_PREFIX = { Cock = true, Snap = true, Tuck = true, Bike = true }
-- (the Circular Swing's poses were written right-handed already, the right arm going round: the
-- owner, 2026-10-21, "make circular right handed anim not left hand". Mirroring them made it the left)
local WRITTEN_RIGHT = { Rise_Circular = true, Cock_Circular = true, Circ_Back = true, Circ_Up = true, Circ_Top = true, Circ_Snap = true, Circ_Through = true }
for name, joints in pairs(POSES) do
	if not WRITTEN_RIGHT[name] and (MIRRORED[name] or MIRROR_PREFIX[string.match(name, "^(%a+)_") or ""]) then
		local out = {}
		for joint, cf in pairs(joints) do
			local other = joint
			if string.sub(joint, 1, 4) == "Left" then
				other = "Right" .. string.sub(joint, 5)
			elseif string.sub(joint, 1, 5) == "Right" then
				other = "Left" .. string.sub(joint, 6)
			end
			out[other] = mirrorCF(cf)
		end
		POSES[name] = out
	end
end

local CLIPS = {}
for name, def in pairs(CLIP_DEFS) do
	local union = {}
	for _, k in ipairs(def.keys) do
		for joint in pairs(POSES[k[2]]) do
			union[joint] = true
		end
	end
	local keys = {}
	for i, k in ipairs(def.keys) do
		local joints = {}
		for joint in pairs(union) do
			local cf = POSES[k[2]][joint]
			local j = 1
			while not cf and j < #def.keys do
				-- nearest neighbour key that has this joint (earlier first)
				local before = def.keys[i - j]
				local after = def.keys[i + j]
				cf = (before and POSES[before[2]][joint]) or (after and POSES[after[2]][joint])
				j = j + 1
			end
			joints[joint] = cf or CFrame.identity
		end
		keys[i] = { t = k[1], joints = joints, ease = EASE[k[3] or "smooth"] }
	end
	CLIPS[name] = { dur = def.dur, weight = def.weight or 1, keys = keys, joints = union }
end

-- Sample a clip at time t into `out` (a reused table).
local function sampleClip(clip, t, out)
	local keys = clip.keys
	local i = 1
	while keys[i + 1] and keys[i + 1].t <= t do
		i = i + 1
	end
	local k0, k1 = keys[i], keys[i + 1]
	if not k1 then
		for joint, cf in pairs(k0.joints) do
			out[joint] = cf
		end
		return out
	end
	local a = k1.ease(math.clamp((t - k0.t) / (k1.t - k0.t), 0, 1))
	for joint, cf in pairs(k0.joints) do
		out[joint] = cf:Lerp(k1.joints[joint], a)
	end
	return out
end

-- pose -> Assets.Animations slot
local SLOT = {
	Bump = "Bump",
	Set = "Set",
	Swing = "Swing",
	Tip = "Tip",
	Block = "Block",
	Dive = "Slide",
	Charge = "Charge",
	Toss = "Toss",
	Stance = "Stance",
	Knockback = "Knockback",
	Celebrate = "Celebrate",
	SetBack = "Set",
}

local function slotId(pose)
	local slot = SLOT[pose]
	return slot and Assets.id(Assets.Animations[slot]) or nil
end

------------------------------------------------------------------------------------------
-- character registry
------------------------------------------------------------------------------------------

-- R15 joints by the body part they move. New experiences spawn avatars with AnimationConstraint
-- joints instead of Motor6Ds (Roblox's Avatar Joint Upgrade); both expose Part1 and a Transform
-- that is written in PreSimulation, so joints are found by the part they drive, whatever they
-- are called.
local JOINT_FOR_PART = {
	LowerTorso = "Root",
	UpperTorso = "Waist",
	Head = "Neck",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
}

------------------------------------------------------------------------------------------
-- static posing (menus): solve every part's CFrame from the joints, then anchor it all
------------------------------------------------------------------------------------------

-- A pose's joint rotations (joint name -> CFrame), for posing models outside the game loop.
function AnimationController.poseJoints(name)
	return POSES[name]
end

-- Blend two poses (a, b: joint tables) at t (0..1).
function AnimationController.blendJoints(a, b, t)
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

-- A clip sampled at t (a fresh joint table), or nil for an unknown clip; and a clip's length.
function AnimationController.clipJoints(name, t)
	local clip = CLIPS[name]
	if not clip then
		return nil
	end
	return sampleClip(clip, math.clamp(t, 0, clip.dur), {})
end

function AnimationController.clipDuration(name)
	local clip = CLIPS[name]
	return clip and clip.dur or nil
end

-- Prepare a (cloned) R15 model for static posing: remember its joints (Motor6D or
-- AnimationConstraint) and where each accessory sits on its part, then anchor everything.
function AnimationController.rig(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local joints = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 then
			table.insert(joints, { part0 = d.Part0, part1 = d.Part1, c0 = d.C0, c1 = d.C1 })
		elseif d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1 then
			local p0, p1 = d.Attachment0.Parent, d.Attachment1.Parent
			if p0:IsA("BasePart") and p1:IsA("BasePart") then
				table.insert(joints, { part0 = p0, part1 = p1, c0 = d.Attachment0.CFrame, c1 = d.Attachment1.CFrame })
			end
		end
	end
	local byPart0 = {}
	for _, j in ipairs(joints) do
		byPart0[j.part0] = byPart0[j.part0] or {}
		table.insert(byPart0[j.part0], j)
	end
	-- accessories: keep each handle where it sits relative to the part it's welded to
	local attached = {}
	for _, acc in ipairs(model:GetDescendants()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			local att = handle and handle:FindFirstChildWhichIsA("Attachment")
			local target = nil
			if att then
				local match = model:FindFirstChild(att.Name, true)
				if match and match:IsA("Attachment") and match.Parent ~= handle and match.Parent:IsA("BasePart") then
					target = match.Parent
				end
			end
			target = target or model:FindFirstChild("Head")
			if handle and target then
				table.insert(attached, { part = handle, target = target, rel = target.CFrame:ToObjectSpace(handle.CFrame) })
			end
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	return { model = model, root = root, byPart0 = byPart0, attached = attached }
end

-- The pose of a character's spike at the hand (their spike style's, else the Full Bow's).
function AnimationController.spikePose(model)
	local style = model and model:GetAttribute(Config.Cosmetics.Attribute.Style)
	if style and POSES["Snap_" .. style] then
		return "Snap_" .. style
	end
	return POSES.Snap_Bow and "Snap_Bow" or "Cock"
end

-- The pose a card shows a character in (the owner: "instead of spike pose i think its better for
-- the intro pose to show on the cards"): their equipped intro pose (the Locker's Pose), else Ready.
function AnimationController.cardPose(model)
	local key = model and model:GetAttribute(Config.Cosmetics.Attribute.Pose)
	if key and POSES["Intro_" .. key] then
		return "Intro_" .. key
	end
	return "Intro_Ready"
end

local PORTRAIT_STRIP = { ForceField = true, BillboardGui = true, SurfaceGui = true, Sound = true, ParticleEmitter = true, Highlight = true, Trail = true, Beam = true, VectorForce = true, Fire = true, Smoke = true, Sparkles = true }

-- Fill a ViewportFrame with a posed copy of `model` (a character in the world) facing screen
-- right, framed head to toe (the Content Creator card's avatar, mid-spike). Calling it again
-- replaces the copy; returns the rig, or nil while the model isn't there.
function AnimationController.portrait(viewport, model, poseName)
	for _, c in ipairs(viewport:GetChildren()) do
		if c:IsA("Model") or c:IsA("Camera") then
			c:Destroy()
		end
	end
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
		if PORTRAIT_STRIP[d.ClassName] or d:IsA("Light") then
			d:Destroy()
		end
	end
	local rig = AnimationController.rig(clone)
	if not rig then
		clone:Destroy()
		return nil
	end
	-- an intro pose faces the camera (on -Z, looking +Z), turned a little toward screen right; a
	-- spike is seen side on, facing screen right
	local intro = type(poseName) == "string" and string.sub(poseName, 1, 6) == "Intro_"
	AnimationController.poseModel(rig, POSES[poseName or ""] or POSES.Cock or {}, CFrame.Angles(0, math.rad(intro and 25 or 90), 0))
	rig.model.Parent = viewport
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local box, size = rig.model:GetBoundingBox()
	local half = math.max(size.Y, size.Z, size.X) / 2
	local dist = half / math.tan(math.rad(cam.FieldOfView) / 2) * 1.08
	cam.CFrame = CFrame.lookAt(box.Position + Vector3.new(0, 0, -dist), box.Position)
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	return rig
end

-- Props some poses wear while held (the owner, 2026-11-16: "make reindeer antlers just give them
-- actual antlers"): built from parts on the head, kept on it each time the rig is posed, gone with
-- any other pose. Found by the pose's own table, so every posed rig gets them (the matchup intro,
-- the Locker's preview, entrances, cards) with nothing to change where it's posed.
local POSE_PROPS = { Intro_Reindeer = "Antlers" }
local poseNames = nil
local function poseNameOf(joints)
	if not poseNames then
		poseNames = {}
		for name, t in pairs(POSES) do
			poseNames[t] = name
		end
	end
	return poseNames[joints]
end

local function propPart(model, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = model
	return p
end

-- Reindeer antlers (two branching beams up out of the head) and a red nose, in the head's space
-- scaled to its size: a list of { part, rel }.
local function buildAntlers(model, head)
	local k = head.Size.Y / 1.2
	local list = {}
	local ANTLER = Color3.fromRGB(150, 102, 58)
	local function beam(a, b, w)
		a, b = a * k, b * k
		local len = (b - a).Magnitude
		local part = propPart(model, { Size = Vector3.new(w * k, w * k, len + w * k * 0.6), Color = ANTLER })
		table.insert(list, { part = part, rel = CFrame.lookAt((a + b) / 2, b) })
	end
	for _, x in ipairs({ -1, 1 }) do
		beam(Vector3.new(x * 0.3, 0.5, 0.05), Vector3.new(x * 0.82, 1.35, 0.15), 0.17) -- the main beam
		beam(Vector3.new(x * 0.82, 1.35, 0.15), Vector3.new(x * 0.98, 2.0, 0.05), 0.14)
		beam(Vector3.new(x * 0.58, 0.95, 0.1), Vector3.new(x * 0.36, 1.5, -0.05), 0.12) -- the tines
		beam(Vector3.new(x * 0.82, 1.35, 0.15), Vector3.new(x * 1.38, 1.72, 0.1), 0.12)
		beam(Vector3.new(x * 0.92, 1.75, 0.1), Vector3.new(x * 0.66, 2.15, 0), 0.1)
	end
	local nose = propPart(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(0.26, 0.26, 0.26) * k, Color = Color3.fromRGB(235, 30, 30), Material = Enum.Material.Neon })
	table.insert(list, { part = nose, rel = CFrame.new(0, -0.08 * k, -head.Size.Z / 2 - 0.04 * k) })
	return list
end

local PROP_BUILDERS = { Antlers = buildAntlers }

local function updatePoseProps(rig, joints)
	local name = poseNameOf(joints)
	local want = name and POSE_PROPS[name] or nil
	local cur = rig.prop
	if cur and (cur.kind ~= want or not cur.head.Parent) then
		cur.model:Destroy()
		rig.prop = nil
		cur = nil
	end
	if want and not cur then
		local head = rig.model:FindFirstChild("Head")
		if head and head:IsA("BasePart") and PROP_BUILDERS[want] then
			local m = Instance.new("Model")
			m.Name = "PoseProp"
			cur = { kind = want, model = m, head = head, parts = PROP_BUILDERS[want](m, head) }
			m.Parent = rig.model
			rig.prop = cur
		end
	end
	if cur then
		for _, p in ipairs(cur.parts) do
			p.part.CFrame = cur.head.CFrame * p.rel
		end
	end
end

-- Place the rig at `rootCF` in pose `joints` (joint name -> rotation, as poseJoints returns).
function AnimationController.poseModel(rig, joints, rootCF)
	if not rig then
		return
	end
	joints = joints or {}
	rig.root.CFrame = rootCF
	local queue = { rig.root }
	local seen = { [rig.root] = true }
	local i = 1
	while queue[i] do
		local p0 = queue[i]
		i = i + 1
		for _, j in ipairs(rig.byPart0[p0] or {}) do
			if not seen[j.part1] then
				seen[j.part1] = true
				local name = JOINT_FOR_PART[j.part1.Name]
				local rot = (name and joints[name]) or CFrame.identity
				j.part1.CFrame = p0.CFrame * j.c0 * rot * j.c1:Inverse()
				table.insert(queue, j.part1)
			end
		end
	end
	for _, a in ipairs(rig.attached) do
		a.part.CFrame = a.target.CFrame * a.rel
	end
	updatePoseProps(rig, joints)
end

local function scanMotors(st)
	local motors, n = {}, 0
	for _, d in ipairs(st.model:GetDescendants()) do
		if d:IsA("AnimationConstraint") or d:IsA("Motor6D") then
			local ok, part1 = pcall(function()
				return d.Part1
			end)
			if (not ok or not part1) and d:IsA("AnimationConstraint") and d.Attachment1 then
				part1 = d.Attachment1.Parent
			end
			local name = (part1 and JOINT_FOR_PART[part1.Name]) or d.Name
			-- an AnimationConstraint wins over a leftover Motor6D for the same limb
			if not motors[name] or d:IsA("AnimationConstraint") then
				if not motors[name] then
					n = n + 1
				end
				motors[name] = d
			end
		end
	end
	st.motors = motors
	st.motorCount = n
	st.lastScan = os.clock()
	local hum = st.model:FindFirstChildOfClass("Humanoid")
	st.animator = hum and hum:FindFirstChildOfClass("Animator")
end

local function register(model)
	if chars[model] or not model:IsA("Model") then
		return
	end
	local st = {
		model = model,
		isBot = model:GetAttribute("IsBot") == true,
		w = 0,
		pose = nil,
		prevPose = nil,
		switchT = 0,
		phase = 0,
		joints = {},
		clipBuf = {},
		prevBuf = {},
	}
	scanMotors(st)
	chars[model] = st
end

local function stateFor(entityId)
	local model = Util.modelOf(entityId)
	if not model then
		return nil
	end
	register(model)
	return chars[model]
end

------------------------------------------------------------------------------------------
-- animation tracks (uploaded actions, bot locomotion)
------------------------------------------------------------------------------------------

local function animatorOf(model, create)
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator and create then
		-- bots are server-owned: a client-side Animator plays locally and never replicates
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	return animator
end

-- Cached per Animator and key for as long as the Animator lives (`tracks` has weak keys); a
-- failed load is remembered so it isn't retried every frame. (The live game hit Roblox's limit of
-- 64 tracks on one Animator: the cache used to empty when a rig left the world, and its tracks
-- were loaded again when it came back.)
local function loadTrack(animator, key, id, priority)
	local set = tracks[animator]
	if not set then
		set = {}
		tracks[animator] = set
	end
	local track = set[key]
	if track == nil then
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local ok, t = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		track = ok and t or false
		if track then
			track.Priority = priority
		end
		set[key] = track
	end
	return track or nil
end

-- The uploaded track for a pose on this character, if this client is the one that plays it
-- (your own character, or any bot).
local function uploadedTrack(st, pose, key)
	local id = slotId(pose)
	if not id or not st then
		return nil
	end
	local mine = st.model == player.Character
	if not mine and not st.isBot then
		return nil
	end
	local animator = animatorOf(st.model, st.isBot)
	if not animator then
		return nil
	end
	return loadTrack(animator, key .. pose, id, Enum.AnimationPriority.Action2)
end

-- Another player's uploaded action arrives by replication; don't pose over it.
local function replicatedElsewhere(st, pose)
	return st ~= nil and not st.isBot and st.model ~= player.Character and slotId(pose) ~= nil
end

local function stopStanceTrack(st)
	if st and st.stanceTrack then
		st.stanceTrack:Stop(0.12)
		st.stanceTrack = nil
	end
end

------------------------------------------------------------------------------------------
-- API
------------------------------------------------------------------------------------------

-- The spike style a character has equipped (a V Points unlock, on the model's attributes).
local function styleOf(st)
	local style = st.model and st.model:GetAttribute("SpikeStyle")
	if type(style) == "string" and POSES["Cock_" .. style] then
		return style
	end
	return "Classic"
end

-- Clips that belong together, so a second trigger in the same instant (the hit prediction and
-- the input handler both call this) doesn't restart or replace the first.
local FAMILY = { Set = "Set", SetBack = "Set", Swing = "Swing", Swing_Whirl = "Swing", Tip = "Swing", Bump = "Bump" }

function AnimationController.playAction(entityId, pose)
	if not POSES[pose] and not CLIPS[pose] then
		return
	end
	local st = stateFor(entityId)
	if not st then
		return
	end
	local now = os.clock()
	local cur = st.action
	if cur and now - cur.t0 < 0.06 and FAMILY[pose] and FAMILY[pose] == FAMILY[cur.pose] then
		return
	end
	if FAMILY[pose] == "Swing" then
		st.swung = true -- the rest of this jump falls in the follow-through, not the bow-draw
	end
	local track = uploadedTrack(st, pose, "A_")
	if track then
		stopStanceTrack(st)
		track.Looped = false
		track:Play(0.05)
		return
	end
	if replicatedElsewhere(st, pose) then
		return
	end
	local clip = CLIPS[pose]
	if pose == "Swing" then
		clip = CLIPS["Swing_" .. styleOf(st)] or clip
	end
	st.action = { pose = pose, clip = clip, t0 = now, dur = clip and clip.dur or DURATION[pose] or 0.3 }
end

-- A character left the ground. kind: "Spike" / "Serve" (run-up attack), "Set" (a jump set),
-- "Block" or "Jump". A jump set rises into the setter's catch; a block has its own pose; every
-- other kind plays the rise and the spike wind-up in the air.
-- Ground stances a spike jump leaves behind in the air.
local GROUND_STANCES = { Stance = true, Crouch = true, Slide = true, Dive = true, TossReady = true, Approach = true, Prowl = true }

function AnimationController.jumped(entityId, kind)
	local st = stateFor(entityId)
	if st then
		st.jumpKind = kind
		st.swung = false
		if kind == "Block" or kind == "Set" then
			-- a new jump cuts the last landing's crouch short so its pose starts right away
			if st.action and st.action.pose == "Land" then
				st.action = nil
			end
			return
		end
		-- a spike jump cuts whatever it took off from (a landing's crouch, a pass's follow-through,
		-- an armed receive stance), so the wind-up starts right away: an early jump for a quick,
		-- straight off a pass, still raises the hitting arm
		st.action = nil
		if st.stance and GROUND_STANCES[st.stance.pose] then
			st.stance = nil
		end
		if st.stanceTrack then
			stopStanceTrack(st)
		end
	end
end

function AnimationController.setStance(entityId, pose, duration)
	local st = stateFor(entityId)
	if not st then
		return
	end
	stopStanceTrack(st)
	if pose == nil then
		st.stance = nil
		return
	end
	local untilT = os.clock() + (duration or 1)
	local track = uploadedTrack(st, pose, "S_")
	if track then
		st.stance = nil
		track.Looped = true
		track:Play(0.08)
		st.stanceTrack = track
		st.stanceTrackUntil = untilT
		return
	end
	if replicatedElsewhere(st, pose) then
		st.stance = nil
		return
	end
	st.stance = { pose = pose, untilT = untilT, t0 = os.clock() }
end

local STANCES = { Stance = true, Slide = true, Crouch = true, Block = true, Charge = true, TossReady = true, Dive = true, Approach = true, Prowl = true }

-- One entry point: one-shot actions play once, stances hold for `duration`.
function AnimationController.pose(entityId, kind, duration)
	if kind == "Slide" then
		kind = "Dive"
	end
	if STANCES[kind] then
		AnimationController.setStance(entityId, kind, duration or 0.8)
	else
		AnimationController.playAction(entityId, kind)
	end
end

function AnimationController.clearStance(entityId)
	AnimationController.setStance(entityId, nil)
end

------------------------------------------------------------------------------------------
-- per frame
------------------------------------------------------------------------------------------

local function holdsBall(st)
	local BR = AnimationController.mods and AnimationController.mods.BallRenderer
	if not BR or BR.getState() ~= "Held" then
		return false
	end
	return st.model:GetAttribute("EntityId") == BR.getHolder()
end

-- A spike jump's arms swing up for this long off the floor, then the hitting arm draws back (the
-- owner: the spike pose from the jump on, "one arm in the air", not only once you swing).
local RISE_TIME = 0.12

-- What the character should look like this frame: a key that changes when the pose changes, the
-- target joints (a pose table or a sampled clip) and a weight.
local function pick(st, hum, hrp, now)
	local groundY = hum.HipHeight + hrp.Size.Y / 2
	local airborne = hrp.Position.Y > groundY + 0.9
	if airborne then
		if not st.wasAirborne then
			st.airT = now
		end
		st.wasAirborne = true
	elseif st.wasAirborne then
		-- just landed: a short crouch unless something else is playing
		st.wasAirborne = false
		st.jumpKind = nil
		st.swung = false
		local busy = (st.action and now < st.action.t0 + st.action.dur) or (st.stance and now < st.stance.untilT)
		if not busy then
			st.action = { pose = "Land", clip = CLIPS.Land, t0 = now, dur = CLIPS.Land.dur }
		end
	end
	local action = st.action
	if action and now < action.t0 + action.dur then
		if action.clip then
			return "clip" .. action.pose .. action.t0, sampleClip(action.clip, now - action.t0, st.clipBuf), action.clip.weight
		end
		return action.pose, POSES[action.pose], 1
	end
	if st.stance and now < st.stance.untilT then
		local loop = CLIPS[st.stance.pose .. "Loop"]
		if loop then
			local t = (now - (st.stance.t0 or now)) % loop.dur
			return "loop" .. st.stance.pose, sampleClip(loop, t, st.clipBuf), 1
		end
		return st.stance.pose, POSES[st.stance.pose], 1
	end
	if airborne then
		if st.swung then
			return "SpikeFollow", POSES.SpikeFollow, 0.95
		end
		-- a jump set: hands up over the head, ready for the ball
		if st.jumpKind == "Set" then
			return "SetCatch", POSES.SetCatch, 1
		end
		-- every other jump but a block gets the spike wind-up: the arms swing up off the floor, then
		-- the style's bow-draw for the rest of the flight (it used to wait for the rise to slow, so a
		-- spike on the way up, and every Feral Leap, showed both arms up until the swing)
		if st.jumpKind ~= "Block" then
			local style = styleOf(st)
			if now - st.airT < RISE_TIME then
				-- a style can rise its own way (the Circular Swing: the off-hand straight up, the
				-- hitting arm still low)
				local rise = POSES["Rise_" .. style]
				return rise and ("Rise_" .. style) or "Rise", rise or POSES.Rise, 1
			end
			-- a style with a move of its own on the way up (Tornado's spin, the Bicycle's flip)
			-- plays it, then holds its last key until the swing
			local air = CLIPS["Air_" .. style]
			if air then
				return "air" .. style .. st.airT, sampleClip(air, math.min(now - st.airT - RISE_TIME, air.dur), st.clipBuf), 1
			end
			if style ~= "Classic" then
				return "Cock_" .. style, POSES["Cock_" .. style], 1
			end
			return "Cock", POSES.Cock, 1
		end
		return "Air", POSES.Air, 0.8
	end
	local phase = State.phase()
	if holdsBall(st) then
		return "Hold", POSES.Hold, 0.9
	end
	local v = hrp.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	if (phase == "Rally" or phase == "Serving" or phase == "PreServe") and speed < 3 then
		return "Ready", POSES.Ready, 0.75
	end
	return nil, nil, 0
end

-- Bot locomotion from Roblox's default animations. Returns true while the tracks drive the rig.
local LOCO = { "Idle", "Run", "Jump", "Fall" }

local function botLocomotion(st, hum, hrp)
	if st.loco == nil then
		st.loco = false
		local animator = animatorOf(st.model, true)
		local set, any = {}, false
		if animator then
			for _, key in ipairs(LOCO) do
				local id = Assets.id(Assets.BotAnimations and Assets.BotAnimations[key])
				if id then
					local priority = key == "Idle" and Enum.AnimationPriority.Idle or Enum.AnimationPriority.Movement
					local track = loadTrack(animator, "L_" .. key, id, priority)
					if track then
						track.Looped = key ~= "Jump"
						set[key] = track
						any = true
					end
				end
			end
		end
		if any then
			st.loco = { tracks = set, current = nil, since = os.clock() }
		end
	end
	local loco = st.loco
	if not loco then
		return false
	end
	if not loco.ready then
		for _, track in pairs(loco.tracks) do
			if track.Length > 0 then
				loco.ready = true
			end
		end
		if not loco.ready then
			if os.clock() - loco.since > 8 then
				-- never loaded (moderated or wrong id): keep the procedural cycle for good
				st.loco = false
			end
			return false
		end
	end
	local v = hrp.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local groundY = hum.HipHeight + hrp.Size.Y / 2
	local want = "Idle"
	if hrp.Position.Y > groundY + 0.6 then
		want = v.Y > 2 and "Jump" or "Fall"
	elseif speed > 1.5 then
		want = "Run"
	end
	if not loco.tracks[want] then
		want = loco.tracks.Idle and "Idle" or nil
	end
	if want ~= loco.current then
		local old = loco.current and loco.tracks[loco.current]
		if old then
			old:Stop(0.15)
		end
		local new = want and loco.tracks[want]
		if new then
			new:Play(0.15)
		end
		loco.current = want
	end
	if want == "Run" then
		loco.tracks.Run:AdjustSpeed(math.clamp(speed / 16, 0.6, 1.6))
	end
	return true
end

-- Procedural run cycle for bots whose locomotion tracks aren't available.
local function locomotion(st, hrp, dt, joint)
	local v = hrp.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local k = math.clamp(speed / 16, 0, 1)
	if k < 0.02 then
		return CFrame.identity
	end
	local s = math.sin(st.phase)
	if joint == "LeftHip" then
		return CFrame.Angles(rad(s * 40 * k), 0, 0)
	elseif joint == "RightHip" then
		return CFrame.Angles(rad(-s * 40 * k), 0, 0)
	elseif joint == "LeftKnee" then
		return CFrame.Angles(rad(-(math.max(0, -s) * 60 + 8) * k), 0, 0)
	elseif joint == "RightKnee" then
		return CFrame.Angles(rad(-(math.max(0, s) * 60 + 8) * k), 0, 0)
	elseif joint == "LeftShoulder" then
		return CFrame.Angles(rad(-s * 34 * k), 0, rad(-6 * k))
	elseif joint == "RightShoulder" then
		return CFrame.Angles(rad(s * 34 * k), 0, rad(6 * k))
	elseif joint == "LeftElbow" or joint == "RightElbow" then
		return CFrame.Angles(rad(28 * k), 0, 0)
	elseif joint == "Waist" then
		return CFrame.Angles(rad(-8 * k), rad(s * 8 * k), 0)
	elseif joint == "Root" then
		return CFrame.new(0, math.abs(math.cos(st.phase)) * 0.18 * k, 0)
	end
	return CFrame.identity
end

local BOT_JOINTS = { "LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow", "Waist", "Root" }

local function copyInto(dst, src)
	for k in pairs(dst) do
		dst[k] = nil
	end
	for k, v in pairs(src) do
		dst[k] = v
	end
	return dst
end

local function stepCharacter(st, hum, hrp, now, dt)
	if st.motorCount < 12 and now - st.lastScan > 1 then
		scanMotors(st)
	end
	if st.motorCount > 0 and not st.motors.Waist and now - st.lastScan > 1 then
		scanMotors(st) -- the rig was rebuilt (joints replaced): find them again
	end
	if st.stanceTrack and now > st.stanceTrackUntil then
		stopStanceTrack(st)
	end
	local key, target, weight = pick(st, hum, hrp, now)
	if key ~= st.key and key then
		-- cross-fade from whatever was showing (a sampled clip is copied, its buffer is reused)
		if st.target then
			st.prevTarget = copyInto(st.prevBuf, st.target)
		else
			st.prevTarget = nil
		end
		st.switchT = now
		st.key = key
	end
	if target then
		st.target = target
	end
	st.w = Util.damp(st.w, weight, 16, dt)
	if key == nil and st.w < 0.02 then
		st.key = nil
		st.target = nil
		st.prevTarget = nil
	end

	-- bots: real locomotion tracks when they're loaded, the procedural cycle otherwise
	local procedural = false
	if st.isBot then
		procedural = not botLocomotion(st, hum, hrp)
		if procedural then
			local v = hrp.AssemblyLinearVelocity
			st.phase = st.phase + dt * Vector3.new(v.X, 0, v.Z).Magnitude * 0.55
		end
	end
	local pose = st.target
	if not pose and not procedural then
		return
	end
	-- an Animator that skipped evaluation this frame reuses last frame's pose: layering on top
	-- of it again would compound (Animator.EvaluationThrottled)
	local animator = st.animator
	if animator and animator.Parent and not procedural then
		local ok, throttled = pcall(function()
			return animator.EvaluationThrottled
		end)
		if ok and throttled then
			return
		end
	end

	-- the joints to write this frame (a reused set, so no table per character per frame)
	local joints = st.joints
	for name in pairs(joints) do
		joints[name] = nil
	end
	if pose then
		for name in pairs(pose) do
			joints[name] = true
		end
	end
	local prev = st.prevTarget
	if prev and now - st.switchT < 0.1 then
		for name in pairs(prev) do
			joints[name] = true
		end
	else
		prev = nil
	end
	if procedural then
		for _, name in ipairs(BOT_JOINTS) do
			joints[name] = true
		end
	end

	local a = Util.smoothstep((now - st.switchT) / 0.09)
	for name in pairs(joints) do
		local motor = st.motors[name]
		if motor and motor.Parent then
			local base
			if procedural then
				base = locomotion(st, hrp, dt, name)
			else
				base = motor.Transform
			end
			local goal = base
			if pose then
				goal = pose[name] or base
				if prev and a < 1 then
					goal = (prev[name] or base):Lerp(goal, a)
				end
			end
			motor.Transform = base:Lerp(goal, st.w)
		end
	end
end

local function step(dt)
	local now = os.clock()
	for model, st in pairs(chars) do
		if not model.Parent then
			chars[model] = nil
		else
			local hum = model:FindFirstChildOfClass("Humanoid")
			local hrp = model:FindFirstChild("HumanoidRootPart")
			if hum and hrp then
				stepCharacter(st, hum, hrp, now, dt)
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- triggers
------------------------------------------------------------------------------------------

local HIT_POSE = {
	Bump = "Bump",
	Set = "Set",
	Spike = "Swing",
	JumpServe = "Swing",
	Overhand = "Swing",
	Underhand = "Bump",
	Feint = "Tip",
	Block = "Block",
	Toss = "Toss",
}

function AnimationController.init(m)
	AnimationController.mods = m
	local function watchPlayer(plr)
		if plr.Character then
			register(plr.Character)
		end
		plr.CharacterAdded:Connect(register)
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		watchPlayer(plr)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	local function watchBots(folder)
		for _, b in ipairs(folder:GetChildren()) do
			register(b)
		end
		folder.ChildAdded:Connect(register)
	end
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		watchBots(bots)
	else
		workspace.ChildAdded:Connect(function(c)
			if c.Name == "Bots" then
				watchBots(c)
			end
		end)
	end

	State.signals.Ball:Connect(function(snap, isEcho)
		if isEcho or snap.state ~= "Flight" or not snap.meta or snap.retime then
			return
		end
		local meta = snap.meta
		local pose = HIT_POSE[meta.hitType]
		if meta.hitType == "Free" then
			pose = meta.overhead and "Set" or "Bump"
		elseif meta.hitType == "Set" and meta.underhand then
			pose = "Bump"
		elseif meta.hitType == "Set" and meta.setType == "Back" then
			pose = "SetBack"
		end
		if meta.turnabout and not meta.downBall then
			pose = "Swing_Whirl" -- Turnabout: the set spins into a spike
		end
		if meta.fail or meta.breaks or meta.shank or meta.breakThrough or (meta.knock and meta.knock >= 0.35) then
			pose = "Knockback" -- a heavy ball staggers the receiver (and a blocker it smashed through)
		end
		if pose and meta.id then
			local st = stateFor(meta.id)
			if st then
				st.stance = nil
				stopStanceTrack(st)
			end
			AnimationController.playAction(meta.id, pose)
		end
	end)

	Net.get("ActionFX").OnClientEvent:Connect(function(entityId, kind, extra)
		State.signals.Action:Fire(entityId, kind, extra)
		if kind == "Slide" then
			AnimationController.setStance(entityId, "Dive", 0.9)
		elseif kind == "Block" then
			AnimationController.setStance(entityId, "Block", 1.0)
		elseif kind == "Stance" then
			AnimationController.setStance(entityId, "Stance", 0.8)
		elseif kind == "Charge" then
			AnimationController.setStance(entityId, "Charge", 2.0)
		elseif kind == "ChargeEnd" then
			AnimationController.setStance(entityId, nil)
		elseif (kind == "Prowl" and extra ~= "auto") or kind == "Rush" then
			AnimationController.setStance(entityId, "Prowl", 10) -- Feral Leap's charge, until the leap (Squall's rush too)
		elseif kind == "Hover" then
			AnimationController.setStance(entityId, "Charge", 1.2) -- Squall's hover
		elseif kind == "HoverEnd" then
			AnimationController.setStance(entityId, nil)
		elseif ((kind == "Leap" or kind == "ProwlEnd") and extra ~= "auto") or kind == "RushEnd" or kind == "RushJump" then
			local st = stateFor(entityId)
			if st and st.stance and st.stance.pose == "Prowl" then
				AnimationController.setStance(entityId, nil)
			end
		elseif kind == "Whiff" and type(extra) == "string" then
			AnimationController.playAction(entityId, extra)
		elseif kind == "Jump" then
			AnimationController.jumped(entityId, extra)
		end
	end)

	State.signals.Announce:Connect(function(a)
		if a.kind == "Point" and a.winner then
			for _, e in ipairs(State.roster(a.winner)) do
				task.delay(0.15 + math.random() * 0.25, function()
					AnimationController.playAction(e.id, "Celebrate")
				end)
			end
		elseif a.kind == "Break" and a.id then
			AnimationController.playAction(a.id, "Burst")
		end
	end)

	-- PreSimulation runs after the Animator has written this frame's joint transforms, and is the
	-- last Luau event before they are applied to the parts
	RunService.PreSimulation:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[SpikeRush] animation: " .. tostring(err))
		end
		-- poses that must win this frame (VFXController's First Impact cinematic), after ours
		for key, fn in pairs(AnimationController.after) do
			local okA, errA = pcall(fn, dt)
			if not okA then
				AnimationController.after[key] = nil
				warn("[SpikeRush] animation override: " .. tostring(errA))
			end
		end
	end)
end

return AnimationController
