-- The line telling a player who skipped the tutorial what to press, in their first matches
-- (FirstMatch). Not in practice, ranked matches or while spectating. In Studio the workspace
-- attribute ForceGuide shows it to anyone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FirstMatch = require(Shared.FirstMatch)
local Tutorial = require(Shared.Tutorial)
local State = require(script.Parent.State)
local Gui = require(script.Parent.Gui)

local FirstMatchGuide = {}
local mods
local make = Gui.make
local gui, card, text, scale

local HOLD = 0.7 -- seconds a line stays at least (they'd flicker)
local shownKey, shownAt = nil, 0

-- The player needs the guide: skipped (or closed) the tutorial, and few matches played.
function FirstMatchGuide.needed(prof)
	prof = prof or State.profile
	if not prof then
		return false
	end
	if RunService:IsStudio() and workspace:GetAttribute("ForceGuide") == true then
		return true
	end
	local tut = prof.tutorial
	if prof.dev or not tut or (tut.done and not tut.skipped) then
		return false
	end
	return ((prof.record and prof.record.matches) or 0) < FirstMatch.Matches
end

local function now()
	if not State.isPlaying or State.match.inMatch ~= true or type(State.match.practice) == "table" or ReplicatedStorage:GetAttribute("RankedMatch") or not FirstMatchGuide.needed() then
		return nil
	end
	local ctx = State.context or {}
	local BR = mods.BallRenderer
	local meta = BR.getMeta()
	local last = nil
	if meta and meta.team then
		last = meta.team == State.myTeam and "mine" or "theirs"
	end
	return FirstMatch.pick({
		serving = ctx.serving,
		held = BR.getState() == "Held",
		phase = State.phase(),
		live = BR.isLive(),
		grounded = ctx.grounded,
		inZone = ctx.inZone,
		incoming = ctx.incoming,
		canSet = ctx.canSet,
		nearNet = ctx.nearNet,
		blocked = ctx.blockedReason ~= nil,
		last = last,
		lastMe = meta ~= nil and meta.id == State.myId,
		hitType = meta and meta.hitType,
	})
end

local function lineFor(key)
	local l = FirstMatch.Lines[key]
	if State.isMobile then
		return l.touch
	elseif mods.InputController.lastDevice() == "Gamepad" then
		return l.pad
	end
	-- (your first key for it is enough; the rail lists the rest)
	return Tutorial.fill(l.key, function(action)
		local keys = mods.InputController.keysText(action, "/")
		return string.match(keys, "^[^/]+") or keys
	end)
end

local function step()
	local key = now()
	local t = os.clock()
	if key ~= shownKey and t - shownAt >= HOLD then
		shownKey, shownAt = key, t
	end
	if not State.isPlaying or State.match.inMatch ~= true then
		shownKey = nil
	end
	card.Visible = shownKey ~= nil
	if shownKey then
		text.Text = lineFor(shownKey)
		text.TextColor3 = shownKey == "spike" and Gui.SIGNAL or Gui.CHALK
		local cam = workspace.CurrentCamera
		if cam then
			scale.Scale = math.clamp(cam.ViewportSize.Y / 760, 0.62, 1.1)
		end
	end
end

function FirstMatchGuide.init(m)
	mods = m
	gui = make("ScreenGui", { Name = "FirstMatchGuide", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4 }, State.player:WaitForChild("PlayerGui"))
	-- under the score, over the court: clear of the touch buttons and the action rail
	card = Gui.card(gui, { Name = "Tip", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(0, 46), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0.12, Visible = false })
	make("UIPadding", { PaddingLeft = UDim.new(0, 20), PaddingRight = UDim.new(0, 20) }, card)
	scale = make("UIScale", {}, card)
	text = Gui.label(card, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Center })
	RunService.Heartbeat:Connect(step)
end

return FirstMatchGuide
