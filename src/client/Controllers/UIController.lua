-- The match HUD, in the menus' broadcast kit (Gui): dark hairline cards, heavy italic
-- condensed type for names and numbers, slanted plates, signal yellow for the one thing that
-- matters. Team, stamina and ability colours carry the energy.
--
-- In play (laid out like The Spike's): a slanted scoreboard across the top (each team's name over
-- its stamina bar and timeout ticks, an orange VS plate with the points played to over it
-- and a white score box under each side); the attack readout under it (the km/h with small
-- decimals, and the hitting height); a point banner with gold edges and the reason; name tags
-- with tier badges and a marker over the player you control; the abilities as round badges at
-- the sides (your team's on the left, the other team's on the right, a ring
-- around each filling with its charge or cooldown); round Timeout, Forfeit and Settings buttons
-- top right; the control pills bottom left, each with its key.
-- Out of a match the menus (MenuController) take over; this controller only lends them the
-- settings panel. The matchup intro and the showcase after a match are LineupController's.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Settings = require(Shared.Settings)
local Assets = require(Shared.Assets)
local Characters = require(Shared.Characters)
local Clans = require(Shared.Clans)
local Court = require(Shared.Court)
local Util = require(Shared.Util)
local Tutorial = require(Shared.Tutorial)
local HitLogic = require(Shared.HitLogic)
local Breakthrough = require(Shared.Breakthrough)
local Cards = require(Shared.Cards)
local Net = require(Shared.Net)
local State = require(script.Parent.State)
local Gui = require(script.Parent.Gui)
local HudLayout = require(script.Parent.HudLayout)

local UIController = {}
local mods

local player = Players.LocalPlayer
local UI = Config.UI
local ST = Config.Stamina
local THUNDER = Color3.fromRGB(255, 226, 60)
local AZURE = Color3.fromRGB(70, 210, 255)
local HOT = Color3.fromRGB(255, 50, 90)
local gui
local ui = {}
local tags = {}

------------------------------------------------------------------------------------------
-- builders
------------------------------------------------------------------------------------------

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

local function corner(parent, r)
	return make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, parent)
end

local function stroke(parent, thickness, color, transparency)
	return make("UIStroke", {
		Thickness = thickness or 2,
		Color = color or UI.Ink,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	}, parent)
end

-- A dark hairline card (edge() adds the hairline, or a coloured one).
local function panel(parent, props)
	local f = make("Frame", {
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
	}, parent)
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	corner(f, 6)
	return f
end

local function edge(f, color, transparency)
	return make("UIStroke", { Color = color or Gui.HAIRLINE, Thickness = 1, Transparency = transparency or 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
end

-- The old Gotham and Bangers faces map onto the kit's: Gotham Black and Bangers to the display
-- face (heavy italic condensed), Gotham Bold to the body face.
local function faceFor(font)
	if font == Enum.Font.GothamBlack or font == Enum.Font.Bangers then
		return Gui.display(Enum.FontWeight.Heavy)
	elseif font == Enum.Font.GothamBold then
		return Gui.body(Enum.FontWeight.Medium)
	end
	return nil
end

local function label(parent, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = UI.Chalk,
		FontFace = Gui.body(Enum.FontWeight.Medium),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	for k, v in pairs(props or {}) do
		if k == "Font" then
			l.FontFace = faceFor(v) or l.FontFace
		else
			l[k] = v
		end
	end
	return l
end

local function button(parent, text, props)
	local b = make("TextButton", {
		BackgroundColor3 = Color3.fromRGB(38, 42, 58),
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Text = text,
		TextColor3 = UI.Chalk,
		FontFace = Gui.display(),
		TextSize = 18,
	}, parent)
	for k, v in pairs(props or {}) do
		if k == "Font" then
			b.FontFace = faceFor(v) or b.FontFace
		else
			b[k] = v
		end
	end
	corner(b, 6)
	return b
end

-- The press sound (none when the button already sounded as it went down: Gui.pressSound).
local function click()
	Gui.click("UIClick")
end

local function teamColor(team)
	local t = Config.Teams[team or ""]
	return t and t.Color or UI.Chalk
end

local function teamName(team)
	return State.teamName(team) -- (a clan's name when most of the team is in it)
end

local function fmt2(x)
	return string.format("%.2f", x or 0)
end

------------------------------------------------------------------------------------------
-- top bar: team names, stamina, score, sets, timeouts
------------------------------------------------------------------------------------------

-- A team's wing of the scoreboard: a slanted dark plate, the name toward the VS plate, the stamina
-- bar under it and a tick per timeout left.
local function buildTeamBlock(parent, team, align)
	local right = align == "Right"
	local f = Gui.plate(parent, { Name = team, AnchorPoint = Vector2.new(right and 1 or 0, 0), Position = right and UDim2.fromScale(1, 0) or UDim2.new(), Size = UDim2.fromOffset(330, 60) }, Gui.CARD)
	Gui.fade(f, 0.16)
	local name = label(f, {
		Text = teamName(team),
		Font = Enum.Font.GothamBlack,
		TextSize = 21,
		TextColor3 = teamColor(team),
		Size = UDim2.new(1, -64, 0, 24),
		Position = UDim2.fromOffset(right and 26 or 38, 4),
		TextXAlignment = right and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
		ZIndex = 2,
	})
	stroke(name, 1.5, UI.Ink)
	name.TextScaled = true -- (a clan's name can be long)
	make("UITextSizeConstraint", { MaxTextSize = 21 }, name)
	local barX, barY = right and 22 or 34, 32
	local bar = make("Frame", {
		Size = UDim2.new(1, -56, 0, 10),
		Position = UDim2.fromOffset(barX, barY),
		BackgroundColor3 = Color3.fromRGB(10, 12, 26),
		BorderSizePixel = 0,
		ZIndex = 2,
	}, f)
	local barStroke = make("UIStroke", { Thickness = 1, Color = UI.Fog, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, bar)
	-- (in the team's colour, red when it runs low: 2026-10-28, was white)
	local fill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = teamColor(team), BorderSizePixel = 0, ZIndex = 2 }, bar)
	if right then
		fill.AnchorPoint = Vector2.new(1, 0)
		fill.Position = UDim2.fromScale(1, 0)
	end
	local broken = label(bar, {
		Text = "Broken",
		Font = Enum.Font.GothamBlack,
		TextSize = 12,
		TextColor3 = HOT,
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		ZIndex = 3,
	})
	local pips = make("Frame", { Size = UDim2.new(1, -56, 0, 5), Position = UDim2.fromOffset(barX, 48), BackgroundTransparency = 1, ZIndex = 2 }, f)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = right and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 5),
	}, pips)
	local pipList = {}
	for i = 1, math.max(Config.Timeout.PerSet, Config.Match.Custom.TimeoutsMax) do
		table.insert(pipList, make("Frame", { Size = UDim2.fromOffset(18, 5), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 2 }, pips))
	end
	return { team = team, frame = f, name = name, bar = bar, fill = fill, barStroke = barStroke, broken = broken, pips = pipList, barX = barX, barY = barY }
end

local function buildTopBar()
	local bar = make("Frame", { Name = "TopBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(820, 84), BackgroundTransparency = 1 }, gui)
	local home = buildTeamBlock(bar, "Home", "Left")
	local away = buildTeamBlock(bar, "Away", "Right")
	-- the centre: an orange VS plate with the points played to on a dark tag over it (it
	-- rises in a deuce), and a white score box under each side
	local mid = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(170, 84), BackgroundTransparency = 1, ZIndex = 3 }, bar)
	local vs = Gui.plate(mid, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(122, 42), ZIndex = 3 }, Gui.SIGNAL)
	label(vs, { Text = "VS", Font = Enum.Font.GothamBlack, TextSize = 30, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	local tag = Gui.plate(mid, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(58, 20), ZIndex = 4 }, Gui.LINE)
	local target = label(tag, { Text = "15", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Gui.SIGNAL, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5 })
	local function scoreBox(x)
		local box = Gui.plate(mid, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, x, 0, 54), Size = UDim2.fromOffset(64, 30), ZIndex = 3 }, Gui.CHALK)
		return label(box, { Text = "0", Font = Enum.Font.GothamBlack, TextSize = 24, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	end
	local sHome = scoreBox(-36)
	local sAway = scoreBox(36)
	-- (the set line and the serve ball sit in the centre, so they move with the score)
	local setLine = label(mid, { Text = "", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = UI.Fog, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(400, 16), Position = UDim2.new(0.5, 0, 0, 88), TextXAlignment = Enum.TextXAlignment.Center })
	stroke(setLine, 1, UI.Ink, 0.4)
	-- who serves: a small ball beside that team's score box
	local serveDot = Gui.icon.vp(mid, 20)
	serveDot.ZIndex = 5
	-- the attack readout under the scoreboard: "129.75 km/h   3.85 m"
	local readout = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 108), Size = UDim2.fromOffset(440, 42), BackgroundTransparency = 1 }, gui)
	-- (its words in a frame of their own that shrinks on a narrow touch screen: fitTop; the
	-- readout's own scale is the layout editor's)
	local readoutIn = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, readout)
	local readoutFit = make("UIScale", {}, readoutIn)
	local kmh = label(readoutIn, { Text = "", Font = Enum.Font.GothamBlack, TextSize = 36, RichText = true, Size = UDim2.new(0.6, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
	stroke(kmh, 2, UI.Ink)
	local height = label(readoutIn, { Text = "", Font = Enum.Font.GothamBlack, TextSize = 32, RichText = true, TextColor3 = UI.Fog, Size = UDim2.new(0.38, 0, 1, 0), Position = UDim2.fromScale(0.62, 0) })
	stroke(height, 2, UI.Ink)
	ui.top = { bar = bar, mid = mid, Home = home, Away = away, sHome = sHome, sAway = sAway, setLine = setLine, serveDot = serveDot, readout = readout, readoutFit = readoutFit, kmh = kmh, height = height, shownAt = -10, target = target, diamond = vs, tag = tag }
end

local function refreshTopBar()
	local m = State.match
	local t = ui.top
	local scores = m.scores or { Home = 0, Away = 0 }
	local sets = m.sets or { Home = 0, Away = 0 }
	t.sHome.Text = tostring(scores.Home or 0)
	t.sAway.Text = tostring(scores.Away or 0)
	t.sHome.TextColor3 = teamColor("Home")
	t.sAway.TextColor3 = teamColor("Away")
	local playTo, deuce = Court.playTo(scores.Home or 0, scores.Away or 0, m.target or Config.Match.PointsPerSet, m.winBy)
	t.target.Text = tostring(playTo)
	if deuce then
		t.setLine.Text = string.format("DEUCE, win by %d   set %d", m.winBy or Config.Match.WinBy, m.setNumber or 1)
		t.setLine.TextColor3 = UI.Whistle
		Gui.tint(t.diamond, UI.Whistle)
	else
		t.setLine.Text = string.format("Set %d   sets %d-%d", m.setNumber or 1, sets.Home or 0, sets.Away or 0)
		t.setLine.TextColor3 = UI.Fog
		Gui.tint(t.diamond, Gui.SIGNAL)
	end
	if m.servingTeam == "Away" then
		t.serveDot.Position = UDim2.fromOffset(85 + 36 + 38, 59)
	else
		t.serveDot.Position = UDim2.fromOffset(85 - 36 - 38 - 20, 59)
	end
	-- someone else's match on this court stays out of the menus
	local mine = m.inMatch == true and State.watching()
	t.serveDot.Visible = mine
	t.bar.Visible = mine
	t.readout.Visible = mine -- the last attack stays off the menus (benched, or someone else's match)
end

local function updateStamina()
	local now = os.clock()
	for _, team in ipairs(Config.TeamOrder) do
		local block = ui.top[team]
		local s = State.stamina(team)
		local pct = s.max > 0 and math.clamp(s.value / s.max, 0, 1) or 0
		block.fill.Size = UDim2.fromScale(pct, 1)
		-- a guard hit shakes the bar for a moment
		local hit = block.hitAt and now - block.hitAt < 0.4
		if hit then
			local k = 1 - (now - block.hitAt) / 0.4
			block.bar.Position = UDim2.fromOffset(block.barX + math.sin(now * 90) * 4 * k * block.hitSize, block.barY)
		else
			block.bar.Position = UDim2.fromOffset(block.barX, block.barY)
		end
		local broken = s.value <= 0
		block.broken.Visible = broken
		if broken then
			block.barStroke.Color = HOT
			block.barStroke.Transparency = 0.5 + 0.5 * math.sin(now * 10)
		elseif pct < ST.RedAt then
			block.fill.BackgroundColor3 = HOT
			block.barStroke.Color = HOT
			block.barStroke.Transparency = 0.3
		else
			block.fill.BackgroundColor3 = teamColor(block.team)
			block.barStroke.Color = UI.Fog
			block.barStroke.Transparency = 0.4
		end
		block.name.Text = teamName(team)
		local left = State.timeouts(team)
		local allowed = State.match.timeouts or Config.Timeout.PerSet
		for i, p in ipairs(block.pips) do
			p.Visible = i <= allowed
			p.BackgroundTransparency = i <= left and 0 or 0.8
		end
	end
end

local function showReadout(meta)
	local t = ui.top
	local color = UI.Chalk
	if meta.thunder then
		-- (a skin's thunder in its own colour: the Fallen Angel's violet)
		local m = meta.id and Util.modelOf(meta.id)
		local skin = m and Config.Halloween.Skins[m:GetAttribute("Skin") or ""]
		color = (skin and skin.Thunder) or THUNDER
	elseif meta.energy then
		color = AZURE
	elseif meta.gauge then
		color = Color3.fromRGB(255, 80, 210) -- Feral Leap
	elseif (meta.kmh or 0) >= 120 then
		color = HOT
	end
	local function split(x, unit, small)
		local whole, dec = string.match(fmt2(x), "^(%d+)%.(%d+)$")
		return string.format('%s<font size="%d">.%s %s</font>', whole or "0", small, dec or "00", unit)
	end
	t.kmh.Text = split(meta.kmh, "km/h", 22)
	t.zeroToken = nil
	if meta.zero then
		-- Zero Point: too fast to read. The digits scramble for a moment and settle on "???"
		color = Color3.new(1, 1, 1)
		local token = {}
		t.zeroToken = token
		task.spawn(function()
			for _ = 1, 7 do
				if t.zeroToken ~= token then
					return
				end
				local s = ""
				for _ = 1, 3 do
					local n = math.random(0, 10)
					s = s .. (n == 10 and "?" or tostring(n))
				end
				t.kmh.Text = s .. '<font size="22"> km/h</font>'
				task.wait(0.04)
			end
			if t.zeroToken == token then
				t.kmh.Text = '???<font size="22"> km/h</font>'
			end
		end)
	end
	t.kmh.TextColor3 = color
	t.kmh.TextTransparency = 0
	t.height.Text = meta.height and split(meta.height, "m", 20) or ""
	t.height.TextColor3 = meta.thunder and THUNDER or UI.Fog
	t.height.TextTransparency = 0
	t.shownAt = os.clock()
	local s = make("UIScale", { Scale = 1.35 }, t.kmh)
	TweenService:Create(s, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(0.25, function()
		s:Destroy()
	end)
end

local function updateReadout()
	local t = ui.top
	local age = os.clock() - t.shownAt
	-- stays readable for a few seconds, then settles to a dim "last attack"
	local a = math.clamp((age - 3) / 0.6, 0, 1) * 0.55
	t.kmh.TextTransparency = a
	t.height.TextTransparency = a
end

------------------------------------------------------------------------------------------
-- banner, callouts, hints
------------------------------------------------------------------------------------------

local REASON = {
	Spike = "Spike",
	Feint = "Feint",
	Ace = "Service ace",
	Stuff = "Stuff block",
	Block = "Block",
	Tooled = "Block out",
	["Free ball"] = "Free ball",
	Break = "Guard break",
	Out = "Out",
	Net = "Net",
	Drop = "Drop",
	ServiceFault = "Service fault",
	ServeClock = "Serve clock",
	FourTouches = "Four touches",
	Fault = "Fault",
	Point = "Point",
}

-- "Home (Rui) scored" on a dark bar with a gold edge, and the reason on a tag in the scorer's
-- colour, like a broadcast lower third.
local function buildBanner()
	local f = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 156),
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	edge(f, Gui.HAIRLINE, 0.1)
	make("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 8) }, f)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, f)
	local text = make("TextLabel", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 46),
		RichText = true,
		FontFace = Gui.display(Enum.FontWeight.Heavy),
		TextSize = 24,
		TextColor3 = UI.Chalk,
		LayoutOrder = 1,
	}, f)
	local tag = make("TextLabel", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 30),
		BackgroundColor3 = UI.Chalk,
		BorderSizePixel = 0,
		TextColor3 = UI.Ink,
		FontFace = Gui.display(Enum.FontWeight.Heavy),
		TextSize = 18,
		LayoutOrder = 2,
	}, f)
	make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, tag)
	ui.banner = { frame = f, text = text, tag = tag, token = 0 }
end

local function hex(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

-- The serve clock (the owner, 2026-10-22: "add a clear serve time limit indicator"): under the point
-- banner while the server holds the ball, the seconds left of Config.Match.ServeClock and a bar
-- running down, "YOUR SERVE" when it's yours; the last 3 seconds red, pulsing, with a tick each.
local function buildServeClock()
	local f = Gui.plate(gui, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 210), Size = UDim2.fromOffset(300, 52), Visible = false }, Gui.CARD)
	local scale = make("UIScale", { Scale = 1 }, f)
	local who = label(f, { Text = "", FontFace = Gui.display(Enum.FontWeight.Heavy), TextSize = 20, TextColor3 = UI.Chalk, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(22, 4), Size = UDim2.new(1, -104, 0, 26), ZIndex = 3 })
	local secs = label(f, { Text = "", FontFace = Gui.display(Enum.FontWeight.Heavy), TextSize = 40, TextColor3 = Gui.SIGNAL, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 2), Size = UDim2.fromOffset(80, 46), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 })
	local back = make("Frame", { Position = UDim2.fromOffset(22, 34), Size = UDim2.new(1, -110, 0, 8), BackgroundColor3 = Color3.fromRGB(10, 12, 26), BorderSizePixel = 0, ZIndex = 3 }, f)
	local fill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, ZIndex = 4 }, back)
	ui.serveClock = { frame = f, scale = scale, who = who, secs = secs, fill = fill, lastSec = nil }
end

local function updateServeClock()
	local S = ui.serveClock
	local m = State.match
	local left = (m.phaseEnd or 0) - Util.now()
	local BR = mods.BallRenderer
	-- (only for players in or watching the match: the owner, 2026-10-22, "this shows for everyone even
	-- if you're not playing")
	local show = m.inMatch and State.watching() and State.phase() == "Serving" and left > 0 and left <= Config.Match.ServeClock + 0.5 and BR and BR.getState() == "Held"
	S.frame.Visible = show == true
	if not show then
		S.lastSec = nil
		return
	end
	local mine = State.isServer()
	local entry = State.entry(m.serverId)
	S.who.Text = mine and "YOUR SERVE" or string.upper((entry and entry.name or "Serve") .. " serving")
	local sec = math.max(0, math.ceil(left))
	S.secs.Text = tostring(sec)
	S.fill.Size = UDim2.fromScale(math.clamp(left / Config.Match.ServeClock, 0, 1), 1)
	local urgent = left <= 3
	local col = urgent and HOT or Gui.SIGNAL
	S.secs.TextColor3 = col
	S.fill.BackgroundColor3 = col
	S.who.TextColor3 = mine and Gui.SIGNAL or UI.Chalk
	S.scale.Scale = (mine and 1.15 or 1) * (urgent and (1 + 0.06 * math.abs(math.sin(Util.now() * 6))) or 1)
	if urgent and mine and S.lastSec ~= sec and sec > 0 then
		if mods.AudioController then
			mods.AudioController.play("UITick", { volume = 0.9 })
		end
	end
	S.lastSec = sec
end

local function showBanner(a)
	local b = ui.banner
	b.token = b.token + 1
	local token = b.token
	local who = ""
	if a.scorerName then
		who = " (" .. a.scorerName .. ")"
	end
	b.text.Text = string.format('<font color="%s">%s</font>%s scored', hex(teamColor(a.winner)), teamName(a.winner), who)
	b.tag.Text = REASON[a.reason] or tostring(a.reason or "Point")
	b.tag.BackgroundColor3 = a.error and UI.Fog or teamColor(a.winner)
	b.tag.TextColor3 = a.error and UI.Ink or UI.Chalk
	b.frame.Visible = true
	b.frame.Position = UDim2.new(0.5, 0, 0, 144)
	TweenService:Create(b.frame, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 156) }):Play()
	task.delay(Config.Match.PointPauseTime - 0.3, function()
		if token == b.token then
			b.frame.Visible = false
		end
	end)
end

local calloutToken = 0

function UIController.callout(text, color, sub, duration)
	calloutToken = calloutToken + 1
	local token = calloutToken
	local c = ui.callout
	c.main.Text = text
	c.main.TextColor3 = color or UI.Chalk
	c.main.TextTransparency = 0
	c.mainStroke.Transparency = 0
	c.sub.Text = sub or ""
	c.sub.TextTransparency = 0
	c.scale.Scale = 1.7
	c.frame.Rotation = -4
	c.frame.Visible = true
	TweenService:Create(c.scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(c.frame, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Rotation = -2 }):Play()
	task.delay(duration or 1.35, function()
		if token ~= calloutToken then
			return
		end
		local fade = TweenInfo.new(0.25)
		TweenService:Create(c.main, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(c.mainStroke, fade, { Transparency = 1 }):Play()
		TweenService:Create(c.sub, fade, { TextTransparency = 1 }):Play()
		task.delay(0.26, function()
			if token == calloutToken then
				c.frame.Visible = false
			end
		end)
	end)
end

local function buildCallout()
	local frame = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(700, 130),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	local scale = make("UIScale", {}, frame)
	local main = label(frame, {
		Text = "",
		Font = Enum.Font.Bangers,
		TextSize = 80,
		Size = UDim2.new(1, 0, 0, 90),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local mainStroke = stroke(main, 5, UI.Ink)
	local sub = label(frame, {
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, 90),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	stroke(sub, 2.5, UI.Ink)
	ui.callout = { frame = frame, scale = scale, main = main, mainStroke = mainStroke, sub = sub }
end

local hintToken = 0
local function showHint(text)
	hintToken = hintToken + 1
	local token = hintToken
	ui.hint.Text = "  " .. text .. "  "
	ui.hint.Visible = true
	ui.hint.TextTransparency = 0
	ui.hint.BackgroundTransparency = 0.15
	task.delay(1.8, function()
		if token ~= hintToken then
			return
		end
		TweenService:Create(ui.hint, TweenInfo.new(0.3), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
	end)
end

-- how you press Timeout on the device you're playing with, for hints
local function timeoutKey()
	if State.isMobile then
		return "Tap Timeout"
	end
	return mods.InputController.lastDevice() == "Gamepad" and "Press Select" or "Press T"
end

local function buildHint()
	ui.hint = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -150),
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		TextColor3 = UI.Chalk,
		FontFace = Gui.display(),
		TextSize = 19,
		Visible = false,
	}, gui)
	corner(ui.hint, 6)
end

------------------------------------------------------------------------------------------
-- name tags: tier badge, height, and a marker over the player you control
------------------------------------------------------------------------------------------

local function tagFor(model)
	local head = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
	if not head then
		return nil
	end
	local bb = make("BillboardGui", {
		Name = "SpikeRushTag",
		Size = UDim2.fromOffset(150, 58),
		StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 220,
		Adornee = head,
	}, head)
	local mark = label(bb, {
		Text = "▼",
		Font = Enum.Font.GothamBlack,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(70, 150, 255),
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 38),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
	})
	stroke(mark, 2, UI.Ink)
	local row = make("Frame", { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 16), BackgroundTransparency = 1 }, bb)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	local badge = make("TextLabel", {
		Size = UDim2.fromOffset(28, 18),
		BackgroundColor3 = UI.Chalk,
		TextColor3 = UI.Ink,
		FontFace = Gui.display(Enum.FontWeight.Heavy),
		TextSize = 14,
		LayoutOrder = 1,
	}, row)
	corner(badge, 4)
	local name = make("TextLabel", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 18),
		BackgroundTransparency = 1,
		TextColor3 = UI.Chalk,
		FontFace = Gui.display(Enum.FontWeight.Heavy),
		TextSize = 16,
		LayoutOrder = 2,
	}, row)
	stroke(name, 1.5, UI.Ink)
	local sub = label(bb, {
		Text = "",
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = UI.Fog,
		Size = UDim2.new(1, 0, 0, 14),
		Position = UDim2.fromOffset(0, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	stroke(sub, 1, UI.Ink)
	if State.isMobile then
		make("UIScale", { Scale = 0.8 }, bb)
	end
	return { bb = bb, mark = mark, badge = badge, name = name, sub = sub, model = model }
end

local function allModels()
	local list = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(list, { model = plr.Character, name = plr.DisplayName, me = plr == player, plr = plr })
		end
	end
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		for _, m in ipairs(bots:GetChildren()) do
			local hum = m:FindFirstChildOfClass("Humanoid")
			table.insert(list, { model = m, name = hum and hum.DisplayName or m.Name, bot = true })
		end
	end
	return list
end

-- People who aren't in this match (in the menus, or benched) stand at the lobby spawn behind the
-- court (the owner: "people in the lobby appear off to the side"): while you play, they're hidden
-- on your screen, and their name tags too.
local function setHidden(m, on)
	ui.hidden = ui.hidden or {}
	ui.hidden[m] = on or nil
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = on and 1 or 0
		end
	end
end

-- A character's abilities in a short line: the first one's name, and "+N" for the rest (the
-- Halloween Match's ability cards stack beside its own); "" for none.
local function abilitiesText(list)
	local def = list[1] and Config.Abilities[list[1]]
	if not def then
		return ""
	end
	return #list > 1 and string.format("%s +%d", def.Name, #list - 1) or def.Name
end

local function refreshTags()
	local seen = {}
	for _, info in ipairs(allModels()) do
		local m = info.model
		seen[m] = true
		-- players who aren't on court are hidden while you watch it (a spectator hides too)
		local away = info.plr ~= nil and State.entry("P_" .. tostring(info.plr.UserId)) == nil
			and ((State.isPlaying and info.plr ~= player) or State.spectating)
		if away or (ui.hidden or {})[m] then
			setHidden(m, away) -- again every refresh while away: accessories load in late
		end
		local t = tags[m]
		if not t or not t.bb.Parent then
			t = tagFor(m)
			tags[m] = t
		end
		if t then
			local tier = m:GetAttribute("Tier")
			local team = m:GetAttribute("Team")
			t.badge.Text = tier or "?"
			t.badge.BackgroundColor3 = Characters.color(tier)
			-- their clan's tag before the name, in their tag colour (Clans.tagText)
			local clanTag = info.plr and info.plr:GetAttribute("ClanTag")
			t.name.RichText = true
			t.name.Text = (clanTag and (Clans.tagText(clanTag, info.plr:GetAttribute("ClanColor")) .. " ") or "") .. info.name
			t.name.TextColor3 = team and teamColor(team) or UI.Chalk
			local h = m:GetAttribute("Height")
			local abilityName = abilitiesText(Characters.abilitiesOf(m)) -- (its own, "+N" for its cards')
			local charName = m:GetAttribute("CharName")
			local who = (charName and charName ~= info.name) and (charName .. "   ") or ""
			if h then
				t.sub.Text = string.format("%s%d cm   %s", who, h, abilityName)
			else
				t.sub.Text = who .. abilityName
			end
			t.mark.Visible = info.me == true and State.isPlaying
			-- (on a phone the others' character, height and ability lines piled up over the court)
			t.sub.Visible = not State.isMobile or info.me == true
			t.bb.Enabled = not away
		end
	end
	for m, t in pairs(tags) do
		if not seen[m] then
			if t and t.bb then
				t.bb:Destroy()
			end
			tags[m] = nil
		end
	end
end

------------------------------------------------------------------------------------------
-- ability badges (the owner's reference: The Spike's layout): each ability a round icon at the
-- side of the screen, named underneath. Your team's on the left: yours, then your teammates'
-- beside it (1 and 2 on your AI teammates' actives, a key or a click); the other team's on the
-- right. A ring around the icon fills clockwise with the ability's charge, meter, level or
-- cooldown (the owner: "with charged up abilities, they wrap around in a circle"), and throbs
-- when it's full or ready. The Halloween Match's ability cards stack with a character's own (the
-- owner: "i want them to stack"): its first ability keeps the badge, and each further one gets a
-- smaller badge beside it with a ring of its own (yours named, a teammate's or foe's a mini).
------------------------------------------------------------------------------------------

local FERAL = Config.Abilities.Feral
local ICON_FILL = { RisingSun = 0.92 } -- icons drawn with padding of their own get more room
local BADGE_BIG, BADGE_MATE, BADGE_FOE = 100, 70, 80
local BADGE_CARD, BADGE_MINI = 64, 34 -- your further abilities; a teammate's or foe's
local CARD_STEP, MINI_STEP = BADGE_CARD + 30, BADGE_MINI + 6

-- the badges keep their places (a roster is in rotation order, so a side-out would shuffle them)
local function byId(a, b)
	return a.id < b.id
end

local function circle(parent, inset)
	local c = make("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -2 * inset, 1, -2 * inset),
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, c)
	return c
end

-- A progress ring `t` px thick: two halves, each clipping a whole circle (inset by the stroke so
-- none of it pokes past the clip) whose stroke a gradient cuts at the fill's angle, clockwise
-- from the top. ring.set(p, color).
local CUT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.501, 1),
	NumberSequenceKeypoint.new(1, 1),
})
local function progressRing(parent, t)
	local r = { strokes = {}, p = -1 }
	local grads = {}
	for _, side in ipairs({ "R", "L" }) do
		local clip = make("Frame", {
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Size = UDim2.fromScale(0.5, 1),
			Position = UDim2.fromScale(side == "R" and 0.5 or 0, 0),
		}, parent)
		local circ = make("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(2, -2 * t, 1, -2 * t),
			Position = UDim2.new(side == "R" and -1 or 0, t, 0, t),
		}, clip)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, circ)
		local st = make("UIStroke", { Color = UI.Chalk, Thickness = t }, circ)
		grads[side] = make("UIGradient", { Transparency = CUT }, st)
		table.insert(r.strokes, st)
	end
	function r.set(p, color)
		p = math.clamp(p, 0, 1)
		if math.abs(p - r.p) > 0.002 then
			r.p = p
			local deg = p * 360
			grads.R.Rotation = math.min(deg, 180)
			grads.L.Rotation = math.max(deg, 180)
		end
		if color ~= r.color then
			r.color = color
			for _, st in ipairs(r.strokes) do
				st.Color = color
			end
		end
	end
	return r
end

-- A badge `size` px across: the dim track and the ring, a dark disc with the icon, a count over
-- it (a cooldown's seconds), the name and a line under it, and a key tag for actives. A `mini` one
-- is the ring and the icon (its name and line are there, hidden); `nameW` narrows the name and line
-- (their text shrinks to fit), for badges side by side.
local function newBadge(parent, size, clickable, mini, nameW)
	local t = math.max(3, math.floor(size * 0.06 + 0.5))
	local f = make(clickable and "TextButton" or "Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size, size),
		Visible = false,
	}, parent)
	if clickable then
		f.Text = ""
		f.AutoButtonColor = false
	end
	local track = circle(f, t)
	make("UIStroke", { Color = UI.Chalk, Thickness = t, Transparency = 0.72 }, track)
	local ring = progressRing(make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, f), t)
	local disc = circle(f, t + math.max(2, math.floor(size * 0.04)))
	disc.BackgroundColor3 = UI.Ink
	disc.BackgroundTransparency = 0.18
	local icon = make("ImageLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		ScaleType = Enum.ScaleType.Fit,
	}, disc)
	local count = label(f, {
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = math.floor(size * 0.36),
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
	})
	stroke(count, 2, UI.Ink)
	local name = label(f, {
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = math.max(13, math.floor(size * 0.2)),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 2),
		Size = UDim2.fromOffset(nameW or 220, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = not mini,
	})
	stroke(name, 1.5, UI.Ink)
	local sub = label(f, {
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = math.max(11, math.floor(size * 0.15)),
		TextColor3 = UI.Fog,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 20),
		Size = UDim2.fromOffset(nameW or 220, 14),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = not mini,
	})
	stroke(sub, 1.5, UI.Ink)
	if nameW then
		for _, l in ipairs({ name, sub }) do
			make("UITextSizeConstraint", { MaxTextSize = l.TextSize, MinTextSize = 8 }, l)
			l.TextScaled = true
		end
	end
	local ks = mini and 16 or 22
	local key = make("TextLabel", {
		BackgroundColor3 = UI.Chalk,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(-2, -2),
		Size = UDim2.fromOffset(ks, ks),
		Text = "",
		TextColor3 = UI.Ink,
		TextSize = mini and 11 or 14,
		FontFace = Gui.display(Enum.FontWeight.Heavy),
		ZIndex = 4,
		Visible = false,
	}, f)
	corner(key, 4)
	return { frame = f, ring = ring, icon = icon, count = count, name = name, sub = sub, key = key, ability = nil }
end

local function buildAbility()
	-- the two sides; each scales with the screen's height (UIScale)
	local left = make("Frame", { Name = "AbilitiesOurs", BackgroundTransparency = 1, Size = UDim2.fromOffset(BADGE_BIG + 30 + 2 * (BADGE_MATE + 26) + 20, BADGE_BIG + 60), Visible = false }, gui)
	local right = make("Frame", { Name = "AbilitiesTheirs", BackgroundTransparency = 1, Size = UDim2.fromOffset(BADGE_FOE + 40, 3 * (BADGE_FOE + 44)), Visible = false }, gui)
	local leftScale = make("UIScale", {}, left)
	local rightScale = make("UIScale", {}, right)
	-- yours: your first ability (your character's own, or with none your first card's); each
	-- further one a smaller badge (mineExtra, made as they're needed)
	local mine = newBadge(left, BADGE_BIG, false)
	mine.frame.Position = UDim2.fromOffset(0, 0)
	local mates = {}
	for i = 1, 2 do
		local b = newBadge(left, BADGE_MATE, true) -- placed by updateAbility
		b.frame:SetAttribute("NoNav", true) -- (a controller: D-pad left and right)
		b.frame.MouseButton1Click:Connect(function()
			if b.press then
				mods.ActionController.press("Team" .. b.press)
			end
		end)
		b.minis = {} -- their further abilities, a row under the badge
		mates[i] = b
	end
	local foes = {}
	for i = 1, 3 do
		local b = newBadge(right, BADGE_FOE, false)
		b.frame.AnchorPoint = Vector2.new(1, 0)
		b.frame.Position = UDim2.new(1, -8, 0, (i - 1) * (BADGE_FOE + 44))
		b.minis = {} -- (the AI takes no ability cards, so these stay empty in a Halloween Match)
		foes[i] = b
	end
	-- a Rally Cry on your team: a gold tag under your badges while it lasts (and the Tyrant's
	-- Emperor's Dictate, either side's, and Sovereign's Guard grounding you: a line each)
	local rally = label(left, {
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 13,
		TextColor3 = Config.Abilities.RallyCry.Color,
		RichText = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromOffset(360, 54),
		Position = UDim2.fromOffset(0, BADGE_BIG + 38),
		Visible = false,
	})
	stroke(rally, 1.5, UI.Ink)
	ui.badges = { left = left, right = right, leftScale = leftScale, rightScale = rightScale, mine = mine, mineExtra = {}, mates = mates, foes = foes, rally = rally }
	-- Azure Dragon's charge, from ActionController (the arc shows it on the court too)
	ui.charge = { e = 0, g = 1, st = "idle" }

	-- overhead bar for the serve toss's height and the block's charge
	-- a BillboardGui only renders straight under PlayerGui (or in the world), never inside a ScreenGui
	ui.overhead = make("BillboardGui", {
		Name = "SpikeRushCharge",
		Size = UDim2.fromOffset(110, 26),
		StudsOffsetWorldSpace = Vector3.new(0, 5.6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
	}, player:WaitForChild("PlayerGui"))
	local ob = make("Frame", {
		Size = UDim2.new(1, 0, 0, 10),
		Position = UDim2.fromOffset(0, 14),
		BackgroundColor3 = UI.Ink,
		BorderSizePixel = 0,
	}, ui.overhead)
	corner(ob, 5)
	stroke(ob, 1.5, UI.Chalk, 0.3)
	ui.overFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = UI.Chalk, BorderSizePixel = 0 }, ob)
	corner(ui.overFill, 5)
	ui.overText = label(ui.overhead, {
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 12,
		Size = UDim2.new(1, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	stroke(ui.overText, 1.5, UI.Ink)
end

-- What a badge shows for an ability: the ring's fill (0..1), the count over the icon (a
-- cooldown's seconds, or ""), the line under the name, whether it throbs (full, ready, on) and
-- whether it's dimmed (cooling down, or not charged). `id` / `model` are the entity's; `mine` is
-- your own character (its exact local state). Each ability has its own window and cooldown
-- ("AbilityUntil_<Name>", "AbilityReadyAt_<Name>"), and breakthroughs grow only the character's
-- own ability (a card's plays at +0).
local function badgeState(ability, id, model, team, mine)
	local def = Config.Abilities[ability]
	local now = Util.now()
	local p, count, sub, hot, dim = 0, "", "", false, false
	local AC = mods.ActionController
	local inst = mine and player or model
	local lvl = (inst and inst:GetAttribute("Ability") == ability) and inst:GetAttribute("Break") or 0
	if def.Active then
		local untilT = (inst and inst:GetAttribute("AbilityUntil_" .. ability)) or -1
		local readyAt = (inst and inst:GetAttribute("AbilityReadyAt_" .. ability)) or 0
		local on = untilT >= now
		local left = math.max(0, readyAt - now)
		if mine then
			on = AC.abilityActive(ability)
			left = AC.abilityCooldown(ability)
		end
		if on then
			local dur = Breakthrough.ab(ability, "Duration", lvl) or def.Duration -- (Iron Wall and Rally Cry last longer with breakthroughs)
			p, hot, sub = math.clamp((untilT - now) / math.max(dur, 0.1), 0.05, 1), true, "ON"
			if mine and untilT < now then
				p = 1 -- pressed, the server's window on its way
			end
		elseif left > 0 then
			local cd = Breakthrough.cooldown(ability, lvl) or def.Cooldown -- (shorter with breakthroughs)
			p, count, dim = 1 - left / math.max(cd, 0.1), tostring(math.ceil(left)), true
		else
			p, hot, sub = 1, true, "READY"
		end
		if ability == "Fever" then
			-- the charge Q would give the team
			local f = (inst and inst:GetAttribute("Fever")) or 0
			local tag = string.format("FEVER %d%%", math.floor(f * 100 + 0.5))
			sub = sub == "" and tag or (sub .. "  " .. tag)
		end
		if ability == "Thunder" then
			-- Static Charge this rally
			local st = (mine and player:GetAttribute("Static")) or (model and model:GetAttribute("Static")) or 0
			if st > 0 then
				local tag = string.format("STATIC %d", st)
				sub = sub == "" and tag or (sub .. "  " .. tag)
			end
		end
		if ability == "Feral" then
			-- Feral Leap's charge (or the leap's gauge) shows over Bloodlust's window and cooldown
			-- while there is one; past full, its percent
			local v = 0
			if mine then
				v = AC.prowlCharge() or AC.leapGauge()
			elseif model then
				v = mods.VFXController.chargeOf(model, "feral") or 0
			end
			if v > 0 then
				p, hot, count, dim = math.min(v, 1), v >= FERAL.FullAt, "", false
				sub = v > 1.005 and string.format("%d%%", math.floor(v * 100 + 0.5)) or (on and "BLOODLUST" or "")
			end
		end
		if ability == "Corona" and not on then
			-- his penalty while the flare is off: 1.5% for every use (a timeout clears it)
			local stacks = (mine and player:GetAttribute("CoronaStacks")) or (model and model:GetAttribute("CoronaStacks")) or 0
			if stacks > 0 then
				local pen = string.format("-%g%%", stacks * def.PenaltyPer * 100)
				sub = sub == "" and pen or (sub .. "  " .. pen)
			end
		end
	elseif ability == "Azure" then
		if mine then
			local c = ui.charge
			if c.st ~= "idle" then
				p, hot = c.e, c.st == "full" or c.st == "over"
				sub = c.st == "over" and "RELEASE!" or (c.st == "full" and "FULL" or "")
			else
				p, dim = c.g, c.g < 1 -- the gauge refilling on the ground
			end
		else
			p = model and mods.VFXController.chargeOf(model, "azure") or 0
			hot = p >= 1
		end
	elseif ability == "Enflamed" then
		-- the timing meter on the badge too: GOLD / SILVER while he holds Jump
		local v = (mine and AC.prowlCharge()) or 0
		if v > 0 then
			local zone = HitLogic.enflamedZone(v)
			p, hot = v, zone == "gold"
			sub = zone == "gold" and "GOLD" or (zone == "silver" and "SILVER" or "")
		end
	elseif ability == "Thunder" then
		local stats = mine and State.myStats() or (model and Characters.fromAttributes(model))
		local m = stats and stats.ContactMaxM or 0
		p, hot = math.clamp(m / Config.Hits.ThunderHeight, 0, 1), m >= Config.Hits.ThunderHeight
		sub = string.format("%.2f m", m)
	elseif ability == "Skyward" then
		-- her climb this set, and the top of her jump it gives her now
		local stats = mine and State.myStats() or (model and Characters.fromAttributes(model))
		local brk = (mine and player:GetAttribute("Break")) or (model and model:GetAttribute("Break")) or 0
		local top = HitLogic.skyMax(brk) -- (breakthroughs raise her highest lift)
		local lift = HitLogic.skyLift((mine and player:GetAttribute("Lift")) or (model and model:GetAttribute("Lift")), brk)
		p = (lift - def.StartLift) / (top - def.StartLift)
		hot = lift >= top - 0.001
		sub = stats and string.format("%.2f m", stats.ContactMaxM - (stats.Lift or 0) + lift) or ""
	elseif ability == "Joker" then
		-- his card this rally (Config.Abilities.Joker's Cards): a Block Break card throbs, the
		-- Buffoon dims
		local key = (mine and player:GetAttribute("Joker")) or (model and model:GetAttribute("Joker"))
		local card = key and def.Cards[key]
		p = card and 1 or 0
		hot = card ~= nil and card.Break == true
		dim = key == "Buffoon"
		sub = card and string.upper(card.Name) or ""
	elseif ability == "Adrenaline" then
		local s = State.stamina(team)
		local pct = (s and s.max and s.max > 0) and s.value / s.max or 1
		local on = model and model:GetAttribute("Adrenaline")
		p = on and 1 or math.clamp((1 - pct) / (1 - def.StaminaBelow), 0, 1)
		hot = on == true
		sub = on and "ON" or ""
	elseif ability == "RisingSun" then
		local lvl = model and model:GetAttribute("SunLevel") or 0
		if mine then
			local pts = State.enemyPoints(State.myTeam)
			lvl = HitLogic.sunLevel(pts)
			p = math.min(pts, def.Every * def.MaxLevel) / (def.Every * def.MaxLevel)
		else
			p = lvl / def.MaxLevel
		end
		hot = lvl >= def.MaxLevel
		sub = "LV " .. lvl
	elseif ability == "Ironclad" then
		-- his shields while he has them; awakened, the Intimidation meter that brings them back
		local inst = mine and player or model
		local lives = HitLogic.ironLives(inst and inst:GetAttribute("IronLives"))
		if lives > 0 then
			-- (the meter only fills once they're all broken: HitLogic.ironFills)
			p, hot = lives / def.Lives, false
			sub = string.format("SHIELDS %d/%d", lives, def.Lives)
		else
			local m = (inst and inst:GetAttribute("Intimidation")) or 0
			p, hot = math.clamp(m / 100, 0, 1), true
			sub = string.format("AWAKENED %d%%", m)
		end
	elseif ability == "Sunshine" then
		-- lit: the seconds left, the ring emptying
		local inst = mine and player or model
		local left = ((inst and inst:GetAttribute("SunshineUntil")) or -1) - Util.now()
		if left > 0 then
			p, hot = math.clamp(left / def.SunDuration, 0, 1), true
			sub = string.format("LIT %d s", math.ceil(left))
		else
			p, dim = 1, true
			sub = ""
		end
	elseif ability == "Counter" then
		local c = (mine and player:GetAttribute("Counter")) or (model and model:GetAttribute("Counter")) or 0
		p, hot = math.clamp(c / 100, 0, 1), c >= 100
		sub = c > 0 and (math.floor(c + 0.5) .. "%") or ""
	elseif ability == "Tidebreaker" then
		-- the Tide Gauge: full, the next spike is a Tsunami
		local c = (mine and player:GetAttribute("Tide")) or (model and model:GetAttribute("Tide")) or 0
		p, hot = math.clamp(c / def.Max, 0, 1), c >= def.Max
		sub = c >= def.Max and "TSUNAMI" or (c > 0 and (math.floor(c / def.Max * 100 + 0.5) .. "%") or "")
	else
		-- always on (Chain Reaction, Vector Set)
		p = 1
	end
	return p, count, sub, hot, dim
end

local function showBadge(b, ability, id, model, team, mine)
	local def = ability and Config.Abilities[ability]
	b.frame.Visible = def ~= nil
	if not def then
		return
	end
	if b.ability ~= ability then
		b.ability = ability
		b.icon.Image = Assets.image("Ability" .. ability) or ""
		local fill = ICON_FILL[ability] or 0.62
		b.icon.Size = UDim2.fromScale(fill, fill)
		b.name.Text = def.Name
	end
	local p, count, sub, hot, dim = badgeState(ability, id, model, team, mine)
	-- (Feral Leap in Bloodlust: its bar in blood red)
	local tone = def.Color
	if ability == "Feral" then
		local on = (mine and mods.ActionController.abilityActive("Feral")) or (not mine and model ~= nil and (model:GetAttribute("AbilityUntil_Feral") or -1) >= Util.now())
		if on then
			tone = def.BloodColor
		end
	end
	local color = tone
	if hot then
		color = tone:Lerp(UI.Chalk, 0.25 + 0.25 * math.sin(os.clock() * 9))
	elseif dim then
		color = tone:Lerp(UI.Fog, 0.55)
	end
	b.ring.set(p, color)
	b.count.Text = count
	b.sub.Text = sub
	b.sub.TextColor3 = hot and tone or UI.Fog
	b.icon.ImageTransparency = count ~= "" and 0.55 or 0
	b.name.TextColor3 = hot and tone or UI.Chalk
end

-- On touch the scoreboard fits between the screen's left edge and the corner buttons (Forfeit,
-- Timeout, Settings: CORNER_W from the right): a phone held sideways is narrower than it is wide
-- (the owner's phone: the scoreboard ran under your ability badge and the corner buttons; touch has
-- a fourth, Stats, for the Tab scoreboard), so
-- it shrinks and sits left of centre when it has to, with the attack readout under it. Returns
-- the y under the scoreboard (its set line) and its centre's x on touch.
local CORNER_W, TOP_W = 226 + 8 + (State.isMobile and 72 or 0), 820
local function fitTop(touch)
	local t = ui.top
	if not t.scale then
		t.scale = make("UIScale", {}, t.bar)
	end
	local s, cx = 1, nil
	if touch then
		local w = gui.AbsoluteSize.X
		s = math.clamp((w - 12 - CORNER_W) / TOP_W, 0.5, 1)
		cx = math.floor(math.min(w / 2, w - CORNER_W - TOP_W * s / 2))
	end
	t.scale.Scale = s
	t.bar.Position = cx and UDim2.fromOffset(cx, 6) or UDim2.new(0.5, 0, 0, 6)
	if not touch then
		-- (on touch updateAbility places it, the one writer: two writes a frame from two places, with
		-- two answers, made it flash between them on a phone: the owner's recording)
		t.readout.Position = UDim2.new(0.5, 0, 0, 108)
	end
	return 6 + math.floor(106 * s), cx
end

-- The readout's place on touch: under the scoreboard, pushed right of your badge when they'd meet
-- (and smaller when there's no room), never under the corner buttons. Written only when it moves
-- by a pixel or more.
local function placeReadout(underY, topX, left)
	local t = ui.top
	local w = gui.AbsoluteSize.X
	local r = math.clamp((w - CORNER_W - left) / 440, 0.55, 1)
	local x = math.floor(math.clamp(topX, left + 220 * r, math.max(left + 220 * r, w - CORNER_W - 220 * r)))
	local y = underY - 4
	if math.abs(t.readoutFit.Scale - r) > 0.005 then
		t.readoutFit.Scale = r
	end
	local cur = t.readout.Position
	if cur.X.Scale ~= 0 or cur.Y.Scale ~= 0 or math.abs(cur.X.Offset - x) >= 1 or math.abs(cur.Y.Offset - y) >= 1 then
		t.readout.Position = UDim2.fromOffset(x, y)
	end
end

-- A badge's key tag: `text` ("Q", or 1 and 2 for an AI teammate's) on an ability you press.
local function keyTag(b, ability, text)
	local def = ability and Config.Abilities[ability]
	b.key.Visible = text ~= nil and def ~= nil and def.Active == true
	b.key.Text = text or ""
end

local function updateAbility()
	local B = ui.badges
	local playing = State.isPlaying and State.match.inMatch == true
	B.left.Visible = playing
	-- (a drill's coach card sits top right, and the other side is only there to feed you)
	B.right.Visible = playing and type(State.match.practice) ~= "table"
	-- where the sides go: halfway down each edge (The Spike's), or on touch, clear of the skill
	-- column and the big buttons: yours under the scoreboard (the skill buttons hold your AI teammates'),
	-- theirs top right under the corner buttons. Placed out of a match too, so the touch layout
	-- editor finds them where they'll be; on touch each side's size is yours too (HudLayout).
	local cam = workspace.CurrentCamera
	local h = cam and cam.ViewportSize.Y or 720
	local k = math.clamp(h / 760, 0.6, 1.2)
	B.leftScale.Scale, B.rightScale.Scale = k * HudLayout.size("Ability"), k * HudLayout.size("Foes")
	local touch = State.isMobile == true
	local underTop, topX = fitTop(touch)
	if touch then
		-- yours under the scoreboard's left end, right of the skill column (MobileControls: the
		-- skills' centres 70 px in, 76 across with their labels 1.6 times that, all scaled with
		-- the screen's height); in the corner it sat on the scoreboard and its line ran into the
		-- skill under it. Theirs clear of the quick chat button (under Settings).
		local ts = math.clamp((cam and cam.ViewportSize.Y or 720) / 720, 0.7, 1.1)
		local x = math.floor((70 + 76 * 0.8) * ts) + 16
		B.left.AnchorPoint, B.left.Position = Vector2.new(0, 0), UDim2.fromOffset(x, underTop + 8)
		-- the attack readout (440 across) between your badge and the corner buttons, smaller
		-- when it has to be
		placeReadout(underTop, topX, x + math.floor(BADGE_BIG * B.leftScale.Scale) + 8)
		B.right.AnchorPoint, B.right.Position = Vector2.new(1, 0), UDim2.new(1, -84, 0, 128)
	else
		ui.top.readoutFit.Scale = 1
		B.left.AnchorPoint, B.left.Position = Vector2.new(0, 0.5), UDim2.new(0, 18, 0.44, 0)
		B.right.AnchorPoint, B.right.Position = Vector2.new(1, 0.5), UDim2.new(1, -10, 0.5, 0)
	end
	if B.touch ~= touch then
		-- theirs: a column down the right edge, or on touch a row (the big buttons are below)
		B.touch = touch
		for i, b in ipairs(B.foes) do
			if touch then
				b.frame.Position = UDim2.new(1, -8 - (i - 1) * (BADGE_FOE + 40), 0, 0)
			else
				b.frame.Position = UDim2.new(1, -8, 0, (i - 1) * (BADGE_FOE + 44))
			end
		end
	end
	-- each side is as big as the badges in it (the touch layout editor draws its box from that):
	-- yours and two teammates', their three, and more where cards add badges (below)
	local leftW, leftH = BADGE_BIG + 30 + 2 * (BADGE_MATE + 26) + 20, BADGE_BIG + 60
	local rightW, rightH = BADGE_FOE + 40, 3 * (BADGE_FOE + 44)
	if touch then
		rightW, rightH = 3 * (BADGE_FOE + 40), BADGE_FOE + 40
	end
	if not playing then
		B.left.Size, B.right.Size = UDim2.fromOffset(leftW, leftH), UDim2.fromOffset(rightW, rightH)
		return
	end
	-- yours, with Q on each one you press (Q fires every one that's ready); your further abilities
	-- (your Halloween cards') right of it, or on touch in a row under it
	local myModel = player.Character
	local myList = State.myAbilities()
	keyTag(B.mine, myList[1], not touch and "Q" or nil)
	showBadge(B.mine, myList[1], State.myId, myModel, State.myTeam, true)
	local extras = math.max(0, #myList - 1)
	for i = 1, math.max(extras, #B.mineExtra) do
		local b = B.mineExtra[i]
		if not b then
			b = newBadge(B.left, BADGE_CARD, false, false, CARD_STEP - 4)
			B.mineExtra[i] = b
		end
		if touch then
			b.frame.Position = UDim2.fromOffset((i - 1) * CARD_STEP, BADGE_BIG + 40)
		else
			b.frame.Position = UDim2.fromOffset(BADGE_BIG + 30 + (i - 1) * CARD_STEP, (BADGE_BIG - BADGE_CARD) / 2)
		end
		keyTag(b, myList[i + 1], not touch and "Q" or nil)
		showBadge(b, myList[i + 1], State.myId, myModel, State.myTeam, true)
	end
	if touch and extras > 0 then
		leftW = math.max(leftW, extras * CARD_STEP)
		leftH = math.max(leftH, BADGE_BIG + 40 + BADGE_CARD + 40)
	end
	-- your teammates', with 1 and 2 on your AI teammates' actives (the keys, or a click); not on
	-- touch, where the skill buttons hold those. Each one's further abilities are minis in a row
	-- under it, its slot as wide as the row.
	local keys = {}
	for j, m in ipairs(mods.ActionController.teamAbilities()) do
		keys[m.id] = j
	end
	local mates = {}
	for _, e in ipairs(State.myTeam and State.roster(State.myTeam) or {}) do
		local list = Characters.abilityList(nil, e.abilities or { e.ability })
		if e.id ~= State.myId and list[1] then
			table.insert(mates, { id = e.id, list = list })
		end
	end
	table.sort(mates, byId)
	-- (with no ability of your own, theirs start at the edge)
	local x = (B.mine.frame.Visible and BADGE_BIG + 30 or 0) + (not touch and extras * CARD_STEP or 0)
	local miniY = (BADGE_BIG - BADGE_MATE) / 2 + BADGE_MATE + 36
	local mateMinis = false
	for i, b in ipairs(B.mates) do
		local m = not touch and mates[i] or nil
		local list = m and m.list or {}
		local model = m and Util.modelOf(m.id)
		local n = math.max(0, #list - 1)
		local row = n * MINI_STEP - 6
		local slotW = math.max(BADGE_MATE + 26, row + 26)
		b.frame.Position = UDim2.fromOffset(x + (slotW - 26 - BADGE_MATE) / 2, (BADGE_BIG - BADGE_MATE) / 2)
		b.press = m and keys[m.id] or nil
		keyTag(b, list[1], b.press and tostring(b.press) or nil)
		showBadge(b, list[1], m and m.id, model, State.myTeam, false)
		for k = 1, math.max(n, #b.minis) do
			local mb = b.minis[k]
			if not mb then
				mb = newBadge(B.left, BADGE_MINI, true, true)
				mb.frame:SetAttribute("NoNav", true)
				mb.frame.MouseButton1Click:Connect(function()
					if b.press then
						mods.ActionController.press("Team" .. b.press)
					end
				end)
				b.minis[k] = mb
			end
			mb.frame.Position = UDim2.fromOffset(x + (slotW - 26 - row) / 2 + (k - 1) * MINI_STEP, miniY)
			keyTag(mb, list[k + 1], b.press and tostring(b.press) or nil)
			showBadge(mb, list[k + 1], m and m.id, model, State.myTeam, false)
		end
		if m then
			x = x + slotW
			mateMinis = mateMinis or n > 0
		end
	end
	if not touch then
		leftW = math.max(leftW, x + 20)
	end
	-- the other team's, top to bottom (on touch a row); their further abilities as minis left of
	-- each (on touch, under it)
	local foes = {}
	local other = State.myTeam and Court.other(State.myTeam)
	for _, e in ipairs(other and State.roster(other) or {}) do
		local list = Characters.abilityList(nil, e.abilities or { e.ability })
		if list[1] then
			table.insert(foes, { id = e.id, list = list })
		end
	end
	table.sort(foes, byId)
	local foeMinis = 0
	for i, b in ipairs(B.foes) do
		local e = foes[i]
		local list = e and e.list or {}
		local model = e and Util.modelOf(e.id)
		local n = math.max(0, #list - 1)
		local row = n * MINI_STEP - 6
		showBadge(b, list[1], e and e.id, model, other, false)
		for k = 1, math.max(n, #b.minis) do
			local mb = b.minis[k]
			if not mb then
				mb = newBadge(B.right, BADGE_MINI, false, true)
				mb.frame.AnchorPoint = Vector2.new(1, 0)
				b.minis[k] = mb
			end
			if touch then
				mb.frame.Position = UDim2.new(1, -8 - (i - 1) * (BADGE_FOE + 40) - (BADGE_FOE + row) / 2 + (k - 1) * MINI_STEP + BADGE_MINI, 0, BADGE_FOE + 40)
			else
				mb.frame.Position = UDim2.new(1, -8 - BADGE_FOE - 16 - (k - 1) * MINI_STEP, 0, (i - 1) * (BADGE_FOE + 44) + (BADGE_FOE - BADGE_MINI) / 2)
			end
			showBadge(mb, list[k + 1], e and e.id, model, other, false)
		end
		if e then
			foeMinis = math.max(foeMinis, n)
		end
	end
	if foeMinis > 0 then
		if touch then
			rightH = rightH + BADGE_MINI + 6
		else
			rightW = rightW + 16 + foeMinis * MINI_STEP
		end
	end
	-- your team's Rally Cry, under everything on your side
	local rallyY = BADGE_BIG + 38
	if touch and extras > 0 then
		rallyY = BADGE_BIG + 40 + BADGE_CARD + 40
	end
	if mateMinis then
		rallyY = math.max(rallyY, miniY + BADGE_MINI + 8)
	end
	B.rally.Position = UDim2.fromOffset(0, rallyY)
	leftH = math.max(leftH, rallyY + 58)
	B.left.Size, B.right.Size = UDim2.fromOffset(leftW, leftH), UDim2.fromOffset(rightW, rightH)
	local now = Util.now()
	local lines = {}
	local function line(color, text)
		table.insert(lines, string.format('<font color="#%s">%s</font>', color:ToHex(), text))
	end
	local rallyLeft = (ReplicatedStorage:GetAttribute("RallyUntil_" .. tostring(State.myTeam)) or -1) - now
	if rallyLeft > 0 then
		line(Config.Abilities.RallyCry.Color, string.format("RALLY CRY  +%d%% all stats  %d s", math.floor(State.rallyBoost(State.myTeam) * 100 + 0.5), math.ceil(rallyLeft)))
	end
	local TY = Config.Abilities.Tyrant
	local foe = State.myTeam == "Home" and "Away" or "Home"
	local ours = (ReplicatedStorage:GetAttribute("DictateUntil_" .. tostring(State.myTeam)) or -1) - now
	local theirs = (ReplicatedStorage:GetAttribute("DictateUntil_" .. foe) or -1) - now
	if ours > 0 then
		line(TY.Color, string.format("EMPEROR'S DICTATE  +%d ATK +%d JMP +%d SPD  %d s", TY.TeamAdd.Attack, TY.TeamAdd.Jump, TY.TeamAdd.Speed, math.ceil(ours)))
	end
	if theirs > 0 then
		line(Color3.fromRGB(255, 120, 90), string.format("LOCKED  -%d%% JMP SPD, no slides, block halved  %d s", math.floor(State.dictateSteal(foe) * 100 + 0.5), math.ceil(theirs)))
	end
	if player:GetAttribute("Grounded") then
		line(Color3.fromRGB(200, 170, 120), string.format("GROUNDED  -%d%% Jump and Attack next attack", TY.GroundedCut * 100))
	end
	B.rally.Visible = #lines > 0
	if B.rally.Visible then
		B.rally.Text = table.concat(lines, "\n")
	end
end

local function updateOverhead()
	local c = player.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart")
	local AC = mods.ActionController
	local toss = AC.tossCharge()
	local blockC = AC.blockCharge()
	local value, text, color = nil, "", UI.Chalk
	-- (the Azure and Feral Leap charges show as their arcs on the court and on the badge)
	if toss then
		value, text, color = toss, toss <= 0 and "Overhand" or "Toss height", UI.Spark
	elseif blockC then
		value, text, color = blockC, "Block", UI.Chalk
	end
	if value and hrp then
		ui.overhead.Adornee = hrp
		ui.overhead.Enabled = true
		ui.overFill.Size = UDim2.fromScale(math.clamp(value, 0.02, 1), 1)
		ui.overFill.BackgroundColor3 = color
		ui.overText.Text = text
		ui.overText.TextColor3 = color
	else
		ui.overhead.Enabled = false
	end
end

------------------------------------------------------------------------------------------
-- control rail (left edge): every action as a round button with its key, lit when it's live
------------------------------------------------------------------------------------------

local RAIL = {
	{ action = "Spike", key = "Z", pad = "A", color = Color3.fromRGB(235, 70, 60) },
	{ action = "Receive", key = "S", pad = "B", color = Color3.fromRGB(50, 130, 235) },
	{ action = "SlideFeint", key = "C", pad = "RB", color = Color3.fromRGB(70, 180, 140) },
	{ action = "Block", key = "W", pad = "Y", color = Color3.fromRGB(120, 110, 220) },
	{ action = "Set", key = "E", pad = "LB", color = Color3.fromRGB(240, 170, 60) },
	{ action = "Serve", key = "X", pad = "X", color = Color3.fromRGB(245, 200, 40) },
	{ action = "EasyServe", key = "F", pad = "Up", color = Color3.fromRGB(255, 232, 150) },
	{ action = "Ability", key = "Q", pad = "L2", color = Color3.fromRGB(150, 205, 255) },
}

local function buildRail()
	local rail = make("Frame", {
		Name = "ControlRail",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -12),
		Size = UDim2.fromOffset(150, #RAIL * 38),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	ui.railScale = make("UIScale", {}, rail)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, rail)
	local slots = {}
	for i, def in ipairs(RAIL) do
		-- a compact pill: key badge + action name
		local b = make("TextButton", {
			Name = def.action,
			Size = UDim2.fromOffset(150, 33),
			BackgroundColor3 = UI.Ink,
			BackgroundTransparency = 0.3,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = i,
		}, rail)
		corner(b, 6)
		local ring = make("UIStroke", { Thickness = 1, Color = UI.Chalk, Transparency = 0.7, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local badge = make("TextLabel", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -5, 0.5, 0),
			Size = UDim2.fromOffset(36, 23),
			BackgroundColor3 = UI.Chalk,
			TextColor3 = UI.Ink,
			FontFace = Gui.display(Enum.FontWeight.Heavy),
			TextSize = 14,
			Text = def.key,
		}, b)
		corner(badge, 4)
		local name = label(b, {
			Text = def.action,
			Font = Enum.Font.GothamBlack,
			TextSize = 17,
			Size = UDim2.new(1, -52, 1, 0),
			Position = UDim2.fromOffset(12, 0),
		})
		-- mouse users can click the rail too (a controller has its own buttons for these)
		b:SetAttribute("NoNav", true)
		b.MouseButton1Down:Connect(function()
			mods.ActionController.press(def.action)
		end)
		local function up()
			mods.ActionController.release(def.action)
		end
		b.MouseButton1Up:Connect(up)
		b.MouseLeave:Connect(up)
		slots[def.action] = { slot = b, button = b, ring = ring, badge = badge, name = name, def = def }
	end
	ui.rail = { frame = rail, slots = slots }
end

local RAIL_NAMES = {
	SlideFeint = function(ctx)
		return ctx.grounded == false and "Feint" or "Slide"
	end,
	Spike = function(ctx)
		return ctx.spikeLabel or "Spike"
	end,
	EasyServe = function()
		return "Easy serve"
	end,
}

local function updateRail()
	local r = ui.rail
	local show = not State.isMobile and State.isPlaying and State.match.inMatch == true
	r.frame.Visible = show
	if not show then
		return
	end
	local cam = workspace.CurrentCamera
	if cam then
		ui.railScale.Scale = math.clamp(cam.ViewportSize.Y / 760, 0.62, 1.1)
	end
	local ctx = State.context or {}
	local pad = mods.InputController.lastDevice() == "Gamepad"
	local live = {
		Spike = ctx.inZone == true or ctx.dive ~= nil or ctx.running == true or (ctx.serving == true and ctx.spikeLabel ~= nil),
		Receive = ctx.incoming == true and ctx.grounded == true,
		SlideFeint = (ctx.incoming == true and ctx.grounded == true) or (ctx.grounded == false and ctx.inZone == true),
		Block = ctx.nearNet == true and ctx.grounded == true and not ctx.serving,
		Set = ctx.canSet == true,
		Serve = ctx.serving == true,
		EasyServe = ctx.serving == true and ctx.spikeLabel == "Toss",
		Ability = false,
	}
	-- the Ability pill: there with any active you play (your own or a card's), lit while one of
	-- them is ready and not already on (the key fires every ready one)
	local hasActive = false
	for _, a in ipairs(State.myAbilities()) do
		if Config.Abilities[a].Active then
			hasActive = true
			if mods.ActionController.abilityCooldown(a) <= 0 and not mods.ActionController.abilityActive(a) then
				live.Ability = true
			end
		end
	end
	for action, sl in pairs(r.slots) do
		local def = sl.def
		sl.slot.Visible = ((action ~= "Serve" and action ~= "EasyServe") or ctx.serving == true) and (action ~= "Ability" or hasActive)
		sl.badge.Text = pad and def.pad or def.key
		local namer = RAIL_NAMES[action]
		sl.name.Text = namer and namer(ctx) or (action == "SlideFeint" and "Slide" or action)
		if live[action] then
			sl.ring.Color = def.color
			sl.ring.Thickness = 2
			sl.ring.Transparency = 0
			sl.button.BackgroundColor3 = def.color:Lerp(UI.Ink, 0.6)
			sl.badge.BackgroundColor3 = def.color
			sl.name.TextColor3 = UI.Chalk
		else
			sl.ring.Color = UI.Chalk
			sl.ring.Thickness = 1
			sl.ring.Transparency = 0.7
			sl.button.BackgroundColor3 = UI.Ink
			sl.badge.BackgroundColor3 = UI.Chalk
			sl.name.TextColor3 = UI.Fog
		end
	end
end

------------------------------------------------------------------------------------------
-- after a set: keep playing for the extra set rewards, or end the match
------------------------------------------------------------------------------------------

-- Spectating: a bar along the bottom with Leave (a controller: A or B).
local function buildSpectate()
	local f = panel(gui, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(330, 46), Visible = false }) -- (bottom: the speed readout sits under the score)
	edge(f, Gui.SIGNAL, 0.2)
	label(f, { Text = "SPECTATING", Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = UI.Spark, Size = UDim2.new(1, -150, 1, 0), Position = UDim2.fromOffset(16, 0) })
	local leave = button(f, "Leave", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(120, 32), TextSize = 15 })
	Gui.pressSound(leave)
	local function stop()
		click()
		mods.MenuController.spectate(false)
	end
	leave.MouseButton1Click:Connect(stop)
	mods.PadNav.root(f, { prio = 22, first = leave, back = stop })
	ui.spectate = f
end

local function buildContinue()
	local f = panel(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.58), Size = UDim2.fromOffset(540, 200), Visible = false })
	edge(f, Gui.SIGNAL, 0.1)
	ui.againScale = make("UIScale", {}, f)
	local title = label(f, { Text = "Keep playing?", Font = Enum.Font.GothamBlack, TextSize = 24, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 10), TextXAlignment = Enum.TextXAlignment.Center })
	local offer = label(f, { Text = "", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = UI.Fog, TextWrapped = true, RichText = true, Size = UDim2.new(1, -32, 0, 40), Position = UDim2.fromOffset(16, 44), TextXAlignment = Enum.TextXAlignment.Center })
	local keep = button(f, "Keep playing", { Size = UDim2.fromOffset(230, 46), Position = UDim2.new(0.5, -238, 0, 94), BackgroundColor3 = UI.Spark, TextColor3 = UI.Ink, TextSize = 17 })
	local stop = button(f, "End match", { Size = UDim2.fromOffset(230, 46), Position = UDim2.new(0.5, 8, 0, 94), TextSize = 17 })
	local status = label(f, { Text = "", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = UI.Fog, Size = UDim2.new(1, -24, 0, 18), Position = UDim2.new(0, 12, 1, -28), TextXAlignment = Enum.TextXAlignment.Center })
	Gui.pressSound(keep)
	Gui.pressSound(stop)
	keep.MouseButton1Click:Connect(function()
		click()
		ui.again.voted = true
		Net.get("Continue"):FireServer(true)
	end)
	stop.MouseButton1Click:Connect(function()
		click()
		ui.again.voted = false
		Net.get("Continue"):FireServer(false)
	end)
	ui.again = { frame = f, title = title, offer = nil, offerLabel = offer, keep = keep, stop = stop, status = status }
	mods.PadNav.root(f, { prio = 24, first = keep })
end

local function updateContinue()
	ui.spectate.Visible = State.spectating == true
	local c = ui.again
	local show = State.isPlaying and State.phase() == "Continue"
	c.frame.Visible = show
	if not show then
		return
	end
	local cam = workspace.CurrentCamera
	if cam then
		ui.againScale.Scale = math.clamp(cam.ViewportSize.Y / 760, 0.62, 1.1)
	end
	local o = c.offer or {}
	c.offerLabel.Text = string.format("Another set pays <b>+%d VP, +%d Gold</b> if you win it (+%d VP, +%d Gold if you lose), on top of the match reward.", o.winVP or 0, o.winGold or 0, o.lossVP or 0, o.lossGold or 0)
	local left = math.max(0, math.ceil((State.match.phaseEnd or 0) - Util.now()))
	local v = State.match.continueVote
	local tally = v and string.format("   Keep playing %d, end %d (of %d)", v[1] or 0, v[2] or 0, v[3] or 0) or ""
	c.status.Text = string.format("%ds%s", left, tally)
	c.keep.BackgroundColor3 = c.voted == true and UI.Mint or UI.Spark
	c.stop.BackgroundColor3 = c.voted == false and UI.Whistle or UI.InkSoft
end

------------------------------------------------------------------------------------------
-- the tutorial coach: the current step, how to do it, and the checklist
------------------------------------------------------------------------------------------

-- The coach, top right while you practise (a drill, or the tutorial's four): what the drill is,
-- how to do it on your device, and a dot per rep of the goal (for an in-a-row drill a miss
-- empties them). "Back to the menu" ends practice (the forfeit request). It sits in the corner
-- where Forfeit and Timeout go in a match (the owner: "the tutorial window is completely in the
-- way... make towards where forfeit is"); practice has neither, so it stays clear of the touch
-- buttons below.
local function buildCoach()
	local f = panel(gui, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -88, 0, 6), Size = UDim2.fromOffset(360, 214), Visible = false })
	edge(f, Gui.SIGNAL, 0.1)
	ui.coachScale = make("UIScale", {}, f)
	local head = label(f, { Text = "", Font = Enum.Font.GothamBlack, TextSize = 13, TextColor3 = UI.Spark, Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 10) })
	local title = label(f, { Text = "", Font = Enum.Font.GothamBlack, TextSize = 24, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 28) })
	local body = label(f, { Text = "", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = UI.Fog, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -24, 0, 60), Position = UDim2.fromOffset(12, 60) })
	local row = make("Frame", { Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 128), BackgroundTransparency = 1 }, f)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local dots = {}
	for i = 1, 5 do
		local d = make("Frame", { Size = UDim2.fromOffset(20, 20), BackgroundColor3 = UI.InkSoft, BorderSizePixel = 0, LayoutOrder = i }, row)
		corner(d, 10)
		dots[i] = d
	end
	local streak = label(row, { Text = "", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = UI.Fog, Size = UDim2.fromOffset(120, 20), LayoutOrder = 10 })
	local leave = button(f, "Back to the menu", { Size = UDim2.new(1, -24, 0, 34), Position = UDim2.new(0, 12, 1, -44), BackgroundColor3 = UI.InkSoft, TextColor3 = UI.Chalk, TextSize = 15 })
	Gui.pressSound(leave)
	leave.MouseButton1Click:Connect(function()
		click()
		Net.get("Forfeit"):FireServer()
	end)
	-- skip the tutorial from inside it (the owner, 2026-10-17: "allow tutorial skipping"): press
	-- twice; it's marked done (no reward) and you're back on the menu
	local skip = button(f, "Skip tutorial", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8), Size = UDim2.fromOffset(110, 24), BackgroundColor3 = UI.InkSoft, TextColor3 = UI.Fog, TextSize = 12, Visible = false })
	Gui.pressSound(skip)
	local armedAt = nil
	skip.MouseButton1Click:Connect(function()
		click()
		if armedAt and os.clock() - armedAt < 4 then
			armedAt = nil
			skip.Text = "Skip tutorial"
			State.setSetting("beginner", true) -- (the jump circle and an easier spike; Settings turns it off)
			Net.get("Profile"):FireServer("skipTutorial")
			Net.get("Forfeit"):FireServer()
		else
			armedAt = os.clock()
			skip.Text = "Sure? No reward"
			task.delay(4, function()
				if armedAt and os.clock() - armedAt >= 4 then
					armedAt = nil
					skip.Text = "Skip tutorial"
				end
			end)
		end
	end)
	-- Beginner mode, introduced in the tutorial (the owner, 2026-10-25: "add a portion of the tutorial
	-- that introduces it, and lets you turn it either on or off"; Config.Beginner): what it does, and
	-- a switch (Settings has it too)
	local begL = label(f, { Text = "Beginner mode: a little help with your jump, a white circle where to take off, and every spike goes to midcourt.", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = UI.Fog, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -24, 0, 32), Position = UDim2.new(0, 12, 1, -122), Visible = false })
	local begB = button(f, "Beginner mode: OFF", { Size = UDim2.new(1, -24, 0, 30), Position = UDim2.new(0, 12, 1, -84), BackgroundColor3 = UI.InkSoft, TextColor3 = UI.Chalk, TextSize = 14, Visible = false })
	Gui.pressSound(begB)
	begB.MouseButton1Click:Connect(function()
		click()
		State.setSetting("beginner", not State.settings.beginner)
	end)
	ui.coach = { frame = f, head = head, title = title, body = body, dots = dots, streak = streak, leave = leave, skip = skip, begL = begL, begB = begB }
end

local function updateCoach()
	local c = ui.coach
	local pr = State.isPlaying and State.match.practice
	c.frame.Visible = type(pr) == "table"
	if type(pr) ~= "table" then
		return
	end
	local cam = workspace.CurrentCamera
	if cam then
		ui.coachScale.Scale = math.clamp(cam.ViewportSize.Y / 760, 0.62, 1.1)
	end
	local d = Tutorial.drill(pr.drill)
	-- (the Beginner mode switch, through the tutorial's drills)
	local beg = pr.tutorial == true and not pr.finished and d ~= nil
	c.begL.Visible, c.begB.Visible = beg, beg
	c.frame.Size = UDim2.fromOffset(360, beg and 294 or 214)
	if beg then
		local on = State.settings.beginner == true
		c.begB.Text = on and "Beginner mode: ON" or "Beginner mode: OFF"
		c.begB.BackgroundColor3 = on and UI.Mint or UI.InkSoft
		c.begB.TextColor3 = on and UI.Ink or UI.Chalk
	end
	if pr.finished or not d then
		c.head.Text = pr.tutorial and "TUTORIAL COMPLETE" or "DRILL COMPLETE"
		c.title.Text = "Nice work!"
		if pr.tutorial then
			-- and the last lesson, for matches: what a timeout does (the owner: "add a short tutorial
			-- on what the timeout does")
			local vp, gold, spins = Tutorial.reward()
			local key = State.isMobile and "the hourglass" or (mods.PadNav.usingPad() and "Select, or the hourglass" or "T or the hourglass")
			c.body.Text = string.format("+%d VP, +%d Gold and %d free recruits the first time.\nIn matches, a timeout (%s) pauses play for %d s, refills both teams' stamina and lets you change who serves next.\nNext: a quick match to %d against bots.",
				vp, gold, spins, key, Config.Timeout.Duration, Config.Tutorial.MatchPoints)
			c.leave.Text = "Play the match"
		else
			c.body.Text = "Pick another drill from Practice, or run this one again."
		end
		c.body.Size = UDim2.new(1, -24, 0, 112)
		for _, dot in ipairs(c.dots) do
			dot.Visible = false
		end
		c.streak.Text = ""
		c.leave.BackgroundColor3 = UI.Spark
		c.leave.TextColor3 = UI.Ink
		return
	end
	c.leave.Text = "Back to the menu"
	c.leave.BackgroundColor3 = UI.InkSoft
	c.leave.TextColor3 = UI.Chalk
	c.body.Size = UDim2.new(1, -24, 0, 60)
	c.head.Text = pr.tutorial and string.format("TUTORIAL  %d / %d", pr.index or 1, pr.total or #Tutorial.Drills) or "PRACTICE"
	c.title.Text = d.title
	local how = Tutorial.fill(d.key, function(action)
		return mods.InputController.keysText(action, " or ")
	end)
	if State.isMobile then
		how = d.touch
	elseif mods.InputController.lastDevice() == "Gamepad" then
		how = d.pad
	end
	c.body.Text = d.blurb .. " " .. how
	for i, dot in ipairs(c.dots) do
		dot.Visible = not pr.endless and i <= (pr.goal or d.goal)
		dot.BackgroundColor3 = i <= (pr.count or 0) and UI.Mint or UI.InkSoft
	end
	if pr.endless then
		-- endless practice: the streak, the best one, the misses
		c.streak.Size = UDim2.fromOffset(260, 20)
		c.streak.Text = string.format("%d in a row  ·  best %d  ·  %d missed", pr.count or 0, pr.best or 0, pr.misses or 0)
	else
		c.streak.Size = UDim2.fromOffset(120, 20)
		c.streak.Text = d.inARow and "in a row" or ""
	end
	c.skip.Visible = pr.tutorial == true
end

------------------------------------------------------------------------------------------
-- timeout and settings buttons
------------------------------------------------------------------------------------------

-- One row per setting: a switch (key), or a button (press) that opens something. `sub` is a
-- line under the name; `touch` rows show on touch devices only, `keyboard` rows everywhere else.
local Keys = {} -- Settings > Controls (Keys.build)
local CamAdjust = {} -- Settings > Camera (CamAdjust.build)
local SETTINGS = {
	{ key = "doubleApproach", text = "Double approach", sub = "Tap Jump once to start your approach, again to jump" },
	{ key = "setterAim", text = "Setter aim", sub = "Playing a setter character, aim your sets (your team sees it)" },
	{ key = "beginner", text = "Beginner mode", sub = "Jump help, a jump circle, spikes to midcourt" },
	{ key = "landingMarker", text = "Landing marker" },
	{ key = "dramatic", text = "Impact frames and speed lines" },
	{ key = "assist", text = "Receive assist" },
	{ key = "followCam", text = "Follow camera (zoomed in)" },
	{
		key = "controls",
		text = "Controls",
		sub = "Change your keys",
		keyboard = true,
		button = "Edit",
		press = function()
			UIController.closeSettings()
			Keys.open()
		end,
	},
	{ key = "shake", text = "Camera shake" },
	{
		key = "camera",
		text = "Camera",
		sub = "Higher or lower, closer or wider, left or right",
		button = "Adjust",
		press = function()
			UIController.closeSettings()
			CamAdjust.open()
		end,
	},
	{
		key = "touchLayout",
		text = "Touch controls",
		sub = "Move and resize your buttons, the scoreboard and the rest of the HUD",
		touch = true,
		button = "Edit",
		press = function()
			UIController.closeSettings()
			mods.MobileControls.editLayout()
		end,
	},
}

-- A round button with a Toolbox icon and a caption under it, top right (The Spike's corner).
local function roundButton(name, iconKey, x)
	local b = make("TextButton", { Name = name, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, x, 0, 6), Size = UDim2.fromOffset(70, 80), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, gui)
	local disc = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(54, 54), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, b)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
	local ring = make("UIStroke", { Color = UI.Chalk, Thickness = 2, Transparency = 0.15, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, disc)
	Gui.iconImage(disc, iconKey, 28, UI.Chalk, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	local cap = label(b, { Text = name, Font = Enum.Font.GothamBlack, TextSize = 15, Size = UDim2.new(1, 30, 0, 18), Position = UDim2.new(0, -15, 0, 58), TextXAlignment = Enum.TextXAlignment.Center })
	stroke(cap, 1.5, UI.Ink)
	b.MouseEnter:Connect(function()
		ring.Color = Gui.SIGNAL
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	b.MouseLeave:Connect(function()
		ring.Color = UI.Chalk
	end)
	return b, cap
end

-- The settings panel shrinks to fit below wherever it opened (a phone held sideways is short).
local function fitSettings()
	local sp = ui.settings
	if not sp or not ui.settingsScale then
		return
	end
	local room = gui.AbsoluteSize.Y - sp.Position.Y.Offset - 8
	ui.settingsScale.Scale = math.clamp(room / sp.Size.Y.Offset, 0.45, 1)
end

-- Settings > Controls (the owner: "in the settings, allows keybinds to be changed"): a row per
-- action (Config.Controls) with the keys it's on. Change waits for the next key, which becomes
-- that action's one key (taken from any other action that had it); Reset all puts the defaults
-- back. The mouse buttons and a controller don't change.
function Keys.build()
	local CT = Config.Controls
	local rowH, top = 38, 98
	local h = top + #CT.Order * (rowH + 4) + 62
	local f = panel(gui, { Name = "Controls", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(540, h), Visible = false, ZIndex = 8 })
	f.BackgroundTransparency = 0.04
	edge(f, Gui.HAIRLINE, 0.3)
	Keys.scale = make("UIScale", {}, f)
	label(f, { Text = "Controls", Font = Enum.Font.GothamBlack, TextSize = 26, Size = UDim2.new(1, -32, 0, 30), Position = UDim2.fromOffset(16, 10), ZIndex = 8 })
	Gui.plate(f, { Size = UDim2.fromOffset(56, 5), Position = UDim2.fromOffset(18, 44), ZIndex = 8 }, Gui.SIGNAL)
	Keys.hint = label(f, { Text = "", TextSize = 14, TextColor3 = UI.Fog, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -32, 0, 36), Position = UDim2.fromOffset(16, 56), ZIndex = 8 })
	Keys.rows = {}
	for i, action in ipairs(CT.Order) do
		local r = make("Frame", { Size = UDim2.new(1, -24, 0, rowH), Position = UDim2.fromOffset(12, top + (i - 1) * (rowH + 4)), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, ZIndex = 8 }, f)
		corner(r, 6)
		label(r, { Text = CT.Names[action], Font = Enum.Font.GothamBlack, TextSize = 17, Size = UDim2.new(0.42, 0, 1, 0), Position = UDim2.fromOffset(12, 0), ZIndex = 8 })
		local keysL = label(r, { Text = "", Font = Enum.Font.GothamBold, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(0.58, -116, 1, 0), Position = UDim2.new(0.42, 4, 0, 0), ZIndex = 8 })
		local b = button(r, "Change", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(96, 28), TextSize = 14, ZIndex = 9 })
		Gui.pressSound(b)
		b.MouseButton1Click:Connect(function()
			click()
			Keys.listen(action)
		end)
		Keys.rows[action] = { keys = keysL }
	end
	local reset = button(f, "Reset all", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.fromOffset(150, 40), TextSize = 16, ZIndex = 9 })
	local done = button(f, "Done", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(150, 40), BackgroundColor3 = UI.Spark, TextColor3 = UI.Ink, TextSize = 16, ZIndex = 9 })
	Gui.pressSound(reset)
	Gui.pressSound(done)
	reset.MouseButton1Click:Connect(function()
		click()
		Keys.stopListening()
		State.setSetting("keys", {})
		Keys.refresh()
	end)
	done.MouseButton1Click:Connect(function()
		click()
		Keys.close()
	end)
	ui.keys = f
	mods.PadNav.root(f, { prio = 35, back = Keys.close })
	State.signals.Settings:Connect(function(key)
		if key == "keys" and f.Visible then
			Keys.refresh()
		end
	end)
end

function Keys.refresh()
	local CT = Config.Controls
	if Keys.listening then
		Keys.hint.Text = string.format("Press the key you want for %s now (Done stops).", string.lower(CT.Names[Keys.listening]))
	else
		Keys.hint.Text = Keys.note or "Change a key, then press the one you want: it replaces that action's others. The mouse buttons and a controller stay as they are."
	end
	Keys.note = nil
	for action, r in pairs(Keys.rows) do
		if Keys.listening == action then
			r.keys.Text = "Press a key..."
			r.keys.TextColor3 = UI.Spark
		else
			r.keys.Text = Settings.keysText(State.settings.keys, action)
			r.keys.TextColor3 = UI.Chalk
		end
	end
end

function Keys.stopListening()
	Keys.listening = nil
	mods.InputController.cancelCapture()
end

function Keys.listen(action)
	Keys.listening = action
	Keys.refresh()
	mods.InputController.capture(function(name)
		Keys.listening = nil
		if Settings.allowedKey(name) then
			local keys = {}
			for a, k in pairs(State.settings.keys or {}) do
				if k ~= name then
					keys[a] = k -- the key moves here from whatever had it
				end
			end
			keys[action] = name
			State.setSetting("keys", keys)
		else
			Keys.note = Settings.keyLabel(name) .. " can't be used (Roblox needs it, or it's a teammate's ability): pick another."
		end
		Keys.refresh()
	end)
end

-- Settings > Camera (the owner, 2026-10-29: "a dynamic fov setter. you have a set screen and you
-- can adjust how high or low it is, and how zoomed in or zoomed out you are. also left or right"):
-- a small panel low on the screen, so the shot it changes stays in view; a slider each ("make it a
-- slider not button"), snapping to Config.Settings.CamStep, the camera following as you drag.
function CamAdjust.build()
	local rows = { { "camHeight", "Height", "Low", "High" }, { "camZoom", "Zoom", "Wide", "Close" }, { "camPan", "Left / right", "Left", "Right" } }
	local f = panel(gui, { Name = "CameraAdjust", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(460, 72 + #rows * 50 + 58), Visible = false, ZIndex = 8 })
	f.BackgroundTransparency = 0.08
	edge(f, Gui.HAIRLINE, 0.3)
	label(f, { Text = "Camera", Font = Enum.Font.GothamBlack, TextSize = 24, Size = UDim2.new(1, -32, 0, 28), Position = UDim2.fromOffset(16, 10), ZIndex = 8 })
	Gui.plate(f, { Size = UDim2.fromOffset(56, 5), Position = UDim2.fromOffset(18, 42), ZIndex = 8 }, Gui.SIGNAL)
	local values, knobs = {}, {}
	local step = Config.Settings.CamStep
	local dragging = nil -- { key, track }
	local function setFrom(key, track, x)
		local f = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		local v = math.clamp(math.floor((f * 2 - 1) / step + 0.5) * step, -1, 1)
		if v ~= (State.settings[key] or 0) then
			State.setSetting(key, v)
		end
	end
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFrom(dragging.key, dragging.track, input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = nil
		end
	end)
	local function button(parent, text, x, w, onPress)
		local b = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, x, 0.5, 0), Size = UDim2.fromOffset(w, 34), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, AutoButtonColor = true, Text = text, Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Gui.LINE, ZIndex = 9 }, parent)
		corner(b, 6)
		Gui.pressSound(b)
		b.MouseButton1Click:Connect(onPress)
		return b
	end
	for i, r in ipairs(rows) do
		local row = make("Frame", { Position = UDim2.fromOffset(12, 56 + (i - 1) * 50), Size = UDim2.new(1, -24, 0, 44), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, ZIndex = 8 }, f)
		corner(row, 6)
		label(row, { Text = r[2], Font = Enum.Font.GothamBlack, TextSize = 17, Size = UDim2.fromOffset(130, 44), Position = UDim2.fromOffset(12, 0), ZIndex = 9 })
		values[r[1]] = label(row, { Text = "0", Font = Enum.Font.GothamBlack, TextSize = 17, TextColor3 = Gui.SIGNAL, Size = UDim2.fromOffset(40, 44), Position = UDim2.fromOffset(118, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 9 })
		label(row, { Text = r[3], TextSize = 12, TextColor3 = UI.Fog, Size = UDim2.fromOffset(40, 14), Position = UDim2.fromOffset(166, 30), ZIndex = 9 })
		label(row, { Text = r[4], TextSize = 12, TextColor3 = UI.Fog, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(40, 14), Position = UDim2.new(1, -12, 0, 30), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 9 })
		-- the track (a button, so a press anywhere on it jumps there and starts the drag)
		local track = make("TextButton", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 170, 0, 18), Size = UDim2.new(1, -186, 0, 8), BackgroundColor3 = Color3.fromRGB(64, 68, 86), BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 9 }, row)
		corner(track, 4)
		make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 0, 14), BackgroundColor3 = UI.Fog, BorderSizePixel = 0, ZIndex = 9 }, track)
		local knob = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, ZIndex = 10 }, track)
		corner(knob, 10)
		knobs[r[1]] = knob
		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = { key = r[1], track = track }
				setFrom(r[1], track, input.Position.X)
			end
		end)
	end
	local foot = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -10), Size = UDim2.new(1, -24, 0, 40), BackgroundTransparency = 1, ZIndex = 8 }, f)
	button(foot, "Done", 0, 100, function()
		click()
		CamAdjust.close()
	end)
	button(foot, "Reset", -110, 100, function()
		click()
		for _, r in ipairs(rows) do
			State.setSetting(r[1], 0)
		end
	end)
	local function refresh()
		for key, l in pairs(values) do
			local v = State.settings[key] or 0
			l.Text = (v > 0 and "+" or "") .. tostring(math.floor(v * 10 + (v >= 0 and 0.5 or -0.5)))
			knobs[key].Position = UDim2.fromScale((v + 1) / 2, 0.5)
		end
	end
	State.signals.Settings:Connect(refresh)
	refresh()
	CamAdjust.frame = f
end

-- Opened from the menus (not playing), it shows you the shot it changes ("allow people to see a
-- reference of their screen... an empty court with just their camera"): the menus step aside and
-- the camera goes to the court through your match camera until Done.
function CamAdjust.open()
	if not CamAdjust.frame then
		return
	end
	CamAdjust.frame.Visible = true
	if not State.watching() then
		State.camPreview = true
		local menu = player.PlayerGui:FindFirstChild("SpikeRushMenu")
		CamAdjust.hidMenu = menu and menu.Enabled and menu or nil
		if CamAdjust.hidMenu then
			CamAdjust.hidMenu.Enabled = false
		end
		gui.Enabled = true
	end
end

function CamAdjust.close()
	if CamAdjust.frame then
		CamAdjust.frame.Visible = false
	end
	if State.camPreview then
		State.camPreview = nil
		if CamAdjust.hidMenu then
			CamAdjust.hidMenu.Enabled = true
			CamAdjust.hidMenu = nil
		end
	end
end

function Keys.open()
	if not ui.keys then
		return
	end
	Keys.stopListening()
	Keys.refresh()
	ui.keys.Visible = true
	gui.DisplayOrder = 25 -- over the menus too
	local size = gui.AbsoluteSize
	Keys.scale.Scale = math.clamp(math.min((size.Y - 24) / ui.keys.Size.Y.Offset, (size.X - 24) / ui.keys.Size.X.Offset), 0.45, 1)
end

function Keys.close()
	Keys.stopListening()
	if ui.keys then
		ui.keys.Visible = false
	end
	gui.DisplayOrder = 10
end

-- Settings > Controls, from anywhere (the tutorial's controls card opens it too).
function UIController.openControls()
	Keys.open()
end

local function buildCorner()
	local timeout, timeoutCap = roundButton("Timeout", "IconTimeout", -84)
	timeout.Visible = false
	Gui.pressSound(timeout)
	timeout.MouseButton1Click:Connect(function()
		click()
		mods.ActionController.press("Timeout")
	end)
	-- forfeit: tap once to arm, again within 3 seconds to give up the match
	local forfeit, forfeitCap = roundButton("Forfeit", "IconForfeit", -156)
	forfeit.Visible = false
	Gui.pressSound(forfeit)
	forfeit.MouseButton1Click:Connect(function()
		click()
		if ui.forfeitArmed and os.clock() - ui.forfeitArmed < 3 then
			ui.forfeitArmed = nil
			Net.get("Forfeit"):FireServer()
		else
			ui.forfeitArmed = os.clock()
		end
	end)
	ui.forfeit = forfeit
	ui.forfeitCap = forfeitCap
	-- Stats: touch's way to the match scoreboard (Tab on a keyboard); a tap anywhere closes it
	local stats = roundButton("Stats", "IconRanks", -228)
	stats.Visible = false
	Gui.pressSound(stats)
	stats.MouseButton1Click:Connect(function()
		click()
		mods.ScoreboardController.toggle()
	end)
	ui.stats = stats
	local gear = roundButton("Settings", "IconSettings", -12)

	-- the settings panel: a dark hairline card, one row per setting
	local rows, tops = {}, {}
	local y = 60
	for _, s in ipairs(SETTINGS) do
		if (not s.touch or State.isMobile) and not (s.keyboard and State.isMobile) then
			table.insert(rows, s)
			table.insert(tops, y)
			y = y + (s.sub and 58 or 44) + 6
		end
	end
	local sp = panel(gui, {
		Name = "Settings",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 92),
		Size = UDim2.fromOffset(360, y + 6),
		Visible = false,
		ZIndex = 5,
	})
	sp.BackgroundTransparency = 0.05
	edge(sp, Gui.HAIRLINE, 0.3)
	ui.settingsScale = make("UIScale", {}, sp)
	label(sp, { Text = "Settings", Font = Enum.Font.GothamBlack, TextSize = 26, Size = UDim2.new(1, -32, 0, 30), Position = UDim2.fromOffset(16, 10), ZIndex = 5 })
	Gui.plate(sp, { Size = UDim2.fromOffset(56, 5), Position = UDim2.fromOffset(18, 44), ZIndex = 5 }, Gui.SIGNAL)
	local toggles = {}
	for i, s in ipairs(rows) do
		local h = s.sub and 58 or 44
		local b = make("TextButton", {
			Name = s.key,
			Size = UDim2.new(1, -24, 0, h),
			Position = UDim2.fromOffset(12, tops[i]),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.95,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 5,
		}, sp)
		corner(b, 6)
		label(b, { Text = s.text, Font = Enum.Font.GothamBlack, TextSize = 18, Size = UDim2.new(1, -96, 0, s.sub and 30 or h), Position = UDim2.fromOffset(12, s.sub and 4 or 0), ZIndex = 5 })
		if s.sub then
			label(b, { Text = s.sub, TextSize = 14, TextColor3 = UI.Fog, TextWrapped = true, Size = UDim2.new(1, -96, 0, 20), Position = UDim2.fromOffset(12, 32), ZIndex = 5 })
		end
		if s.press then
			-- a button row: a signal-yellow plate on the right
			local plate = Gui.plate(b, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(78, 34), ZIndex = 5 }, Gui.SIGNAL)
			label(plate, { Text = s.button, Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
			Gui.pressSound(b)
			b.MouseButton1Click:Connect(function()
				click()
				s.press()
			end)
		else
			-- a switch: signal yellow with the knob right when on
			local track = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(54, 28), BorderSizePixel = 0, ZIndex = 5 }, b)
			corner(track, 14)
			local knob = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 6 }, track)
			corner(knob, 11)
			local function refresh()
				local v = State.settings[s.key]
				local on = v == true or (type(v) == "number" and v > 0)
				track.BackgroundColor3 = on and Gui.SIGNAL or Color3.fromRGB(64, 68, 86)
				knob.Position = on and UDim2.new(1, -25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
			end
			Gui.pressSound(b)
			b.MouseButton1Click:Connect(function()
				click()
				local v = State.settings[s.key]
				if type(v) == "number" then
					State.setSetting(s.key, v > 0 and 0 or 1)
				else
					State.setSetting(s.key, not v)
				end
			end)
			refresh()
			table.insert(toggles, refresh)
		end
	end
	-- a change from anywhere (a click here, or the saved settings arriving with the profile)
	State.signals.Settings:Connect(function()
		for _, refresh in ipairs(toggles) do
			refresh()
		end
	end)
	Gui.pressSound(gear)
	gear.MouseButton1Click:Connect(function()
		click()
		sp.Visible = not sp.Visible
		sp.Position = UDim2.new(1, -12, 0, 92)
		gui.DisplayOrder = 10
		fitSettings()
	end)
	ui.timeout = timeout
	ui.timeoutCap = timeoutCap
	ui.gear = gear
	ui.settings = sp
	-- a controller: while the panel's open it has the whole HUD (Timeout, Forfeit and the coach's
	-- way out are around it); D-pad down opens it in a match (PadNav), B closes it
	mods.PadNav.root(gui, {
		prio = 30,
		when = function()
			return sp.Visible
		end,
		first = function()
			return sp:FindFirstChildWhichIsA("TextButton")
		end,
		back = UIController.closeSettings,
	})
end

function UIController.closeSettings()
	if ui.settings then
		ui.settings.Visible = false
		gui.DisplayOrder = 10
	end
end

-- The settings panel, opened from the menus' own Settings button: it shows just under that
-- button (belowY, a screen position from the very top) and above the menus.
function UIController.toggleSettings(belowY)
	local sp = ui.settings
	if not sp then
		return
	end
	sp.Visible = not sp.Visible
	if not sp.Visible and ui.keys and ui.keys.Visible then
		Keys.close() -- Controls closes with it (it stayed open behind the menus)
	end
	gui.DisplayOrder = sp.Visible and 25 or 10
	if belowY then
		local inset = GuiService:GetGuiInset()
		sp.Position = UDim2.new(1, -12, 0, math.max(8, belowY - inset.Y))
	end
	fitSettings()
end

-- Whether the settings panel is open (the menu tour's Settings step).
function UIController.settingsOpen()
	return ui.settings ~= nil and ui.settings.Visible
end

local function updateTimeout()
	local b = ui.timeout
	-- practice has no timeouts, and the coach's "Back to the menu" leaves it (the coach sits here)
	local show = State.isPlaying and State.match.inMatch == true and type(State.match.practice) ~= "table"
	ui.gear.Visible = State.isPlaying
	b.Visible = show
	ui.stats.Visible = State.isMobile and State.watching()
	local f = ui.forfeit
	f.Visible = show and State.phase() ~= "MatchEnd"
	local fv = State.match.forfeitVote and State.match.forfeitVote[State.myTeam or ""]
	if ui.forfeitArmed and os.clock() - ui.forfeitArmed < 3 then
		ui.forfeitCap.Text = "Sure?"
		ui.forfeitCap.TextColor3 = UI.Whistle
	elseif fv then
		ui.forfeitArmed = nil
		ui.forfeitCap.Text = string.format("Forfeit %d/%d", fv[1], fv[2]) -- your team's vote so far
		ui.forfeitCap.TextColor3 = UI.Whistle
	else
		ui.forfeitArmed = nil
		ui.forfeitCap.Text = "Forfeit"
		ui.forfeitCap.TextColor3 = UI.Chalk
	end
	if show then
		local left = State.timeouts(State.myTeam)
		local pending = State.match.timeoutPending
		if pending and pending.team == State.myTeam then
			ui.timeoutCap.Text = "Called" -- the caller presses again to call it off
			ui.timeoutCap.TextColor3 = Gui.SIGNAL
		else
			ui.timeoutCap.Text = "Timeout " .. left
			ui.timeoutCap.TextColor3 = (left > 0 and not pending) and UI.Chalk or UI.Fog
		end
	end
end

------------------------------------------------------------------------------------------
-- wiring
------------------------------------------------------------------------------------------

-- The scorer's card: the player card they wear (Config.Cards, unlocked by achievements; Gui.
-- playerCard draws it): their Roblox headshot, their name and the character they play (tier, role,
-- ability), the card's number (their wins, win streak, spike kills, leaderboard place...) and the
-- point's word on a tag. It slides in while the camera holds on them after a point they earned
-- (Config.Match.Celebrate). Bots, and players who wear none, show the Rookie card.
local CARD_W, CARD_H = 480, 104
local CARD_Y = 0.6
local ROLE_NAME = {}
for key, r in pairs(Config.Roles) do
	ROLE_NAME[key] = r.Name
end

local function buildScoreCard()
	local card = Gui.playerCard(gui, {
		Name = "ScoreCard",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -CARD_W - 60, CARD_Y, 0),
		W = CARD_W,
		H = CARD_H,
		Visible = false,
		ZIndex = 1,
	})
	ui.scoreCard = { root = card.root, card = card, token = 0 }
end

local function showScoreCard(a)
	local word = Config.Match.Celebrate[a.reason or ""]
	local C = ui.scoreCard
	if not word or a.error or not a.scorerId or not C then
		return
	end
	C.token = C.token + 1
	local token = C.token
	local m = Util.modelOf(a.scorerId)
	local userId = m and tonumber(m:GetAttribute("AvatarUserId")) or 0
	local tier = m and m:GetAttribute("Tier") or ""
	local parts = {}
	local charName = m and m:GetAttribute("CharName")
	if charName and charName ~= "" then
		table.insert(parts, charName)
	end
	local role = m and ROLE_NAME[m:GetAttribute("Role") or ""]
	if role then
		table.insert(parts, role)
	end
	local abilities = abilitiesText(Characters.abilitiesOf(m)) -- (its own, "+N" for its cards')
	if abilities ~= "" then
		table.insert(parts, abilities)
	end
	-- the card they wear, and the number it shows (the server keeps these on their character)
	local def = Cards.get(m and m:GetAttribute("PlayerCard")) or Cards.get(Cards.default())
	local rank = m and tonumber(m:GetAttribute("CardRank")) or 0
	local look = Cards.look(def, teamColor(a.winner), rank > 0 and rank or nil, m and tonumber(m:GetAttribute("CardRp")))
	if look.Avatar and m then
		-- the Content Creator card: their own avatar, mid-spike, across it
		mods.AnimationController.portrait(C.card.viewport, m, mods.AnimationController.cardPose(m))
	end
	C.card.set(look, {
		userId = userId,
		name = a.scorerName or "",
		tier = tier,
		tierColor = Characters.color(tier),
		line = table.concat(parts, "  /  "),
		value = m and m:GetAttribute("CardValue") or "",
		label = m and m:GetAttribute("CardLabel") or "",
		word = word,
		title = def.Key ~= Cards.default() and string.upper(def.Name) or nil,
	})
	local away = UDim2.new(0, -CARD_W - 60, CARD_Y, 0)
	C.root.Visible = true
	C.root.Position = away
	TweenService:Create(C.root, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0, 28, CARD_Y, 0) }):Play()
	task.delay(Config.Match.PointPauseTime - 0.55, function()
		if token ~= C.token then
			return
		end
		local out = TweenService:Create(C.root, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = away })
		out.Completed:Connect(function()
			if token == C.token then
				C.root.Visible = false
			end
		end)
		out:Play()
	end)
end

-- A player's own score image (the Custom score effect perk): it pops up big over the court,
-- holds, and fades away. Any image or decal id (its thumbnail, so decals work too).
function UIController.showScoreImage(id)
	if type(id) ~= "string" or not string.match(id, "^%d+$") then
		return
	end
	local S = ui.scoreImage
	if not S then
		local img = make("ImageLabel", {
			Name = "ScoreImage",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.3, 0.3),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Visible = false,
			ZIndex = 40,
		}, gui)
		make("UIAspectRatioConstraint", { AspectRatio = 1 }, img)
		S = { img = img, scale = make("UIScale", { Scale = 1 }, img), token = 0 }
		ui.scoreImage = S
	end
	S.token = S.token + 1
	local token = S.token
	S.img.Image = string.format("rbxthumb://type=Asset&id=%s&w=420&h=420", id)
	S.img.ImageTransparency = 0
	S.img.Visible = true
	S.scale.Scale = 0.3
	TweenService:Create(S.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(0.35 + Config.Perks.ImageSeconds, function()
		if S.token ~= token then
			return
		end
		TweenService:Create(S.img, TweenInfo.new(0.5), { ImageTransparency = 1 }):Play()
		TweenService:Create(S.scale, TweenInfo.new(0.5), { Scale = 1.15 }):Play()
		task.delay(0.5, function()
			if S.token == token then
				S.img.Visible = false
			end
		end)
	end)
end

-- The scorer's own sound and image, if they have the perks (a point they earned).
local function scorerPerks(a)
	if a.error or not a.scorerId or not Config.Match.Celebrate[a.reason or ""] then
		return
	end
	local m = Util.modelOf(a.scorerId)
	if not m then
		return
	end
	local image = m:GetAttribute("ScoreImage")
	if mods.AudioController then
		mods.AudioController.playSlot(m, "ScoreSound")
	end
	if type(image) == "string" and image ~= "" then
		UIController.showScoreImage(image)
	end
end

local function onAnnounce(a)
	if not State.watching() and a.kind ~= "StandIn" then
		return -- a match you're not in (you're in the menus)
	end
	if a.kind == "Point" then
		showBanner(a)
		showScoreCard(a)
		scorerPerks(a)
		if a.deuce then
			UIController.callout("Deuce!", UI.Whistle, "Play to " .. tostring(a.playTo), 1.2)
		elseif a.matchPoint then
			UIController.callout("Match point", teamColor(a.setPoint), teamName(a.setPoint), 1.2)
		elseif a.setPoint then
			UIController.callout("Set point", teamColor(a.setPoint), teamName(a.setPoint), 1.2)
		end
	elseif a.kind == "Drill" then
		local d = Tutorial.drill(a.drill)
		if a.cue == "Jump" then
			UIController.callout("Jump!", UI.Spark, "Let go of Block now", 0.6)
		elseif a.finished then
			UIController.callout("Done!", UI.Spark, a.tutorial and "Tutorial complete" or "Drill complete", 2)
		elseif a.start and d then
			UIController.callout(d.title, UI.Spark, a.endless and "As many as you like" or (d.inARow and string.format("%d in a row", d.goal) or string.format("%d to finish", d.goal)), 1.4)
		elseif a.success == true then
			UIController.callout("Nice!", UI.Mint, a.endless and string.format("%d in a row", a.count or 0) or string.format("%d / %d", a.count or 0, a.goal or 3), 0.9)
		elseif a.success == false then
			UIController.callout("Miss", UI.Fog, (a.endless or (d and d.inARow)) and "Back to 0" or "Go again", 0.9)
		end
	elseif a.kind == "SetStart" then
		if (a.setNumber or 1) > 1 then
			UIController.callout("Set " .. tostring(a.setNumber), UI.Chalk, "First to " .. tostring(a.target), 1.4)
		end
	elseif a.kind == "SetEnd" then
		UIController.callout("Set to " .. teamName(a.winner), teamColor(a.winner), string.format("Sets %d-%d", a.sets.Home or 0, a.sets.Away or 0), 2.4)
		if a.offer then
			ui.again.offer = a.offer
			ui.again.voted = nil
		end
	elseif a.kind == "Serve" then
		if a.id == State.myId then
			showHint("Your serve: F for an easy underhand serve, tap X for an overhand serve, hold X to toss for a jump serve (hold toward the net to toss it forward)")
		end
	elseif a.kind == "Forfeit" then
		UIController.callout("Forfeit", teamColor(a.team), teamName(a.team) .. " gave up the match", 1.6)
	elseif a.kind == "ForfeitVote" and a.team == State.myTeam then
		-- your team's forfeit vote: everyone on it has to press Forfeit for it to count
		local t = a.tally or { 0, 1 }
		if a.off then
			showHint(string.format("%s took back their forfeit vote (%d/%d)", a.name or "A teammate", t[1], t[2]))
		else
			showHint(string.format("%s votes to forfeit: %d/%d. Everyone on the team has to press Forfeit", a.name or "A teammate", t[1], t[2]))
		end
	elseif a.kind == "TimeoutCalled" then
		if a.id == State.myId then
			showHint("Timeout called for the next dead ball. " .. timeoutKey() .. " again to call it off")
		else
			showHint(teamName(a.team) .. " called a timeout (next dead ball)")
		end
	elseif a.kind == "TimeoutCancelled" then
		showHint(a.id == State.myId and "Timeout called off" or (teamName(a.team) .. " called off their timeout"))
	elseif a.kind == "Timeout" then
		UIController.callout("Timeout", teamColor(a.team), "Stamina refilled. Rearrange your rotation", 1.6)
	elseif a.kind == "Break" then
		if a.team == State.myTeam then
			showHint("Guard broken! Slide to receive (C) or call a timeout (T)")
		end
	elseif a.kind == "StandIn" then
		local why = a.reason == "afk" and "is away" or "left"
		showHint(string.format("%s %s. Their AI plays %s for now", a.name or "A player", why, a.char or "their character"))
	end
end

local function onBall(snap, isEcho)
	if isEcho or snap.state ~= "Flight" or not snap.meta then
		return
	end
	local meta = snap.meta
	local ht = meta.hitType
	if (ht == "Spike" or ht == "JumpServe" or ht == "Overhand") and meta.kmh then
		showReadout(meta)
	end
	if meta.drain and meta.team and ui.top[meta.team] then
		ui.top[meta.team].hitAt = os.clock()
		ui.top[meta.team].hitSize = math.clamp(meta.drain / 25, 0.4, 1.5)
	end
end

-- Every frame: only what animates smoothly. The panels below change a few times a second at
-- most, so they refresh at 20 Hz; the top bar only changes with the match state.
local function updateFast()
	updateReadout()
	updateServeClock()
	updateOverhead()
	updateRail()
end

------------------------------------------------------------------------------------------
-- timeout: rearrange your rotation and pick the next server
------------------------------------------------------------------------------------------

local ROLE_NAME = { WS = "Wing spiker", MB = "Middle blocker", SE = "Setter", Solo = "Solo" }

-- Ready (the panel's button, or Timeout pressed again): once everyone on court is, it ends early
function UIController.timeoutReady()
	if ui.rotation then
		ui.rotation.ready = true
	end
	Net.get("Timeout"):FireServer("ready")
end

local function buildRotation()
	local f = panel(gui, {
		Name = "Rotation",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 130),
		Size = UDim2.fromOffset(460, 64 + 3 * 46),
		Visible = false,
	})
	edge(f)
	local title = label(f, { Text = "", Font = Enum.Font.GothamBlack, TextSize = 16, Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 8) })
	label(f, {
		Text = "Rotation order. Serve picks who serves next; Up and Down change the order.",
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = UI.Fog,
		Size = UDim2.new(1, -24, 0, 16),
		Position = UDim2.fromOffset(12, 32),
	})
	local rows = {}
	for i = 1, 3 do
		local y = 56 + (i - 1) * 46
		local row = make("Frame", { Size = UDim2.new(1, -24, 0, 40), Position = UDim2.fromOffset(12, y), BackgroundColor3 = UI.InkSoft, BorderSizePixel = 0 }, f)
		corner(row, 8)
		local name = label(row, { Text = "", Font = Enum.Font.GothamBlack, TextSize = 14, Size = UDim2.new(1, -200, 0, 20), Position = UDim2.fromOffset(10, 3) })
		local sub = label(row, { Text = "", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = UI.Fog, Size = UDim2.new(1, -200, 0, 14), Position = UDim2.fromOffset(10, 22) })
		local r = { frame = row, name = name, sub = sub }
		local function op(kind)
			return function()
				if r.id then
					click()
					Net.get("Rotation"):FireServer(kind, r.id)
				end
			end
		end
		r.serve = button(row, "Serve", { Size = UDim2.fromOffset(64, 30), Position = UDim2.new(1, -186, 0, 5), TextSize = 12 })
		r.up = button(row, "Up", { Size = UDim2.fromOffset(54, 30), Position = UDim2.new(1, -118, 0, 5), TextSize = 12 })
		r.down = button(row, "Down", { Size = UDim2.fromOffset(58, 30), Position = UDim2.new(1, -60, 0, 5), TextSize = 12 })
		local function hasId()
			return r.id ~= nil
		end
		Gui.pressSound(r.serve, nil, hasId)
		Gui.pressSound(r.up, nil, hasId)
		Gui.pressSound(r.down, nil, hasId)
		r.serve.MouseButton1Click:Connect(op("serve"))
		r.up.MouseButton1Click:Connect(op("up"))
		r.down.MouseButton1Click:Connect(op("down"))
		rows[i] = r
	end
	local ready = button(f, "Ready", { Size = UDim2.fromOffset(150, 34), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -10), BackgroundColor3 = UI.Spark, TextColor3 = UI.Ink, TextSize = 14 })
	Gui.pressSound(ready)
	ready.MouseButton1Click:Connect(function()
		click()
		UIController.timeoutReady()
	end)
	local swap = button(f, "Character and look", { Size = UDim2.fromOffset(200, 34), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -10), TextSize = 13 })
	Gui.pressSound(swap)
	swap.MouseButton1Click:Connect(function()
		click()
		mods.MenuController.openSwap()
	end)
	ui.rotation = { frame = f, title = title, rows = rows, readyButton = ready, swap = swap, scale = make("UIScale", {}, f) }
	mods.PadNav.root(f, { prio = 23, first = ready })
end

local function updateRotation()
	local R = ui.rotation
	local show = State.isPlaying and State.match.inMatch == true and State.phase() == "Timeout" and State.myTeam ~= nil
	R.frame.Visible = show
	if not show then
		R.ready = nil
		return
	end
	local tr = State.match.timeoutReady
	-- (you count at once: the server's tally catches up a moment later)
	R.readyButton.Text = R.ready and string.format("Ready %d/%d", math.max(tr and tr[1] or 1, 1), tr and tr[2] or 1) or "Ready"
	R.readyButton.BackgroundColor3 = R.ready and UI.Mint or UI.Spark
	local left = math.max(0, math.ceil((State.match.phaseEnd or 0) - Util.now()))
	R.title.Text = "Timeout " .. left .. "   " .. teamName(State.myTeam) .. " rotation"
	local roster = State.roster(State.myTeam)
	local serving = State.match.servingTeam == State.myTeam
	local nextServer = serving and 1 or math.min(2, #roster)
	for i, r in ipairs(R.rows) do
		local e = roster[i]
		r.frame.Visible = e ~= nil
		r.id = e and e.id
		if e then
			r.name.Text = i .. ".  " .. e.name .. (e.id == State.myId and "  (you)" or "")
			r.name.TextColor3 = e.id == State.myId and UI.Spark or UI.Chalk
			r.sub.Text = (ROLE_NAME[e.role] or e.role or "") .. (i == nextServer and "   serves next" or "")
			r.sub.TextColor3 = i == nextServer and UI.Mint or UI.Fog
			r.up.TextColor3 = i > 1 and UI.Chalk or UI.Fog
			r.down.TextColor3 = i < #roster and UI.Chalk or UI.Fog
			r.serve.Visible = #roster > 1
		end
	end
	local h = 64 + #roster * 46 + 48
	R.frame.Size = UDim2.fromOffset(460, h)
	-- a short phone held sideways: it ran off the bottom, Ready and all (the owner, 2026-10-25:
	-- "timeout menu glitches off screen"), so it rises a little and shrinks to fit under the bar
	local H = gui.AbsoluteSize.Y
	local top = math.clamp(H * 0.3, 96, 130)
	R.frame.Position = UDim2.new(0.5, 0, 0, top)
	R.scale.Scale = math.clamp(math.min((H - top - 8) / h, (gui.AbsoluteSize.X - 16) / 460), 0.5, 1)
end

local function updateSlow()
	updateStamina()
	updateAbility()
	updateTimeout()
	updateRotation()
	updateCoach()
	updateContinue()
end

------------------------------------------------------------------------------------------
-- notices: the admin panel's announcements and events, shown to everyone in every server, over
-- the menus and the match alike (a ScreenGui of their own, above both)
------------------------------------------------------------------------------------------

local noticeQueue = {}
local noticeBusy = false

local function buildNotice()
	local ng = make("ScreenGui", {
		Name = "SpikeRushNotice",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 45,
	}, player:WaitForChild("PlayerGui"))
	local f = make("Frame", {
		Name = "Notice",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -10),
		Size = UDim2.fromOffset(760, 84),
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Visible = false,
	}, ng)
	local edgeStroke = make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1.5, Transparency = 0.1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
	local tab = make("Frame", { Size = UDim2.new(0, 8, 1, 0), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0 }, f)
	local kind = label(f, {
		Text = "",
		FontFace = Gui.display(Enum.FontWeight.Heavy),
		TextSize = 16,
		TextColor3 = Gui.SIGNAL,
		Position = UDim2.fromOffset(26, 8),
		Size = UDim2.new(1, -40, 0, 18),
	})
	local text = label(f, {
		Text = "",
		FontFace = Gui.display(Enum.FontWeight.Bold),
		TextSize = 24,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(26, 28),
		Size = UDim2.new(1, -44, 1, -34),
	})
	local scale = make("UIScale", {}, f)
	ui.notice = { frame = f, kind = kind, text = text, tab = tab, edge = edgeStroke, scale = scale }
end

local function nextNotice()
	local n = table.remove(noticeQueue, 1)
	if not n then
		noticeBusy = false
		return
	end
	noticeBusy = true
	local N = ui.notice
	local cam = workspace.CurrentCamera
	N.scale.Scale = math.clamp((cam and cam.ViewportSize.Y or 720) / 760, 0.6, 1.1)
	local event = n.kind == "event"
	local accent = event and Gui.GOLD or Gui.SIGNAL
	N.tab.BackgroundColor3 = accent
	N.kind.TextColor3 = accent
	N.kind.Text = event and "EVENT" or ("ANNOUNCEMENT" .. (n.from and ("  FROM " .. string.upper(n.from)) or ""))
	N.text.Text = n.text
	N.frame.Position = UDim2.new(0.5, 0, 0, -10)
	N.frame.Visible = true
	if mods and mods.AudioController then
		mods.AudioController.play("UIOpenLong", { minGap = 0.2 })
	end
	TweenService:Create(N.frame, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 100) }):Play()
	task.delay(math.clamp(tonumber(n.seconds) or 10, 3, 30), function()
		local out = TweenService:Create(N.frame, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 0, -10) })
		out:Play()
		out.Completed:Wait()
		N.frame.Visible = false
		nextNotice()
	end)
end

-- Queues a notice: { kind = "announce" | "event", text, from, seconds }.
function UIController.notice(n)
	if type(n) ~= "table" or type(n.text) ~= "string" or n.text == "" then
		return
	end
	table.insert(noticeQueue, n)
	if not noticeBusy then
		nextNotice()
	end
end

function UIController.init(m)
	mods = m
	gui = make("ScreenGui", {
		Name = "SpikeRushUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10,
	}, player:WaitForChild("PlayerGui"))
	buildTopBar()
	buildBanner()
	buildServeClock()
	buildScoreCard()
	buildCallout()
	buildHint()
	buildAbility()
	buildRail()
	buildCorner()
	Keys.build()
	CamAdjust.build()
	buildRotation()
	buildCoach()
	buildContinue()
	buildSpectate()
	buildNotice()
	-- the pieces the touch layout editor moves and sizes (HudLayout); the badges set their own scale
	-- (the practice card stays put: the owner, "dont really need to move that one")
	HudLayout.register("TeamLeft", ui.top.Home.frame)
	HudLayout.register("TeamRight", ui.top.Away.frame)
	HudLayout.register("Score", ui.top.mid)
	HudLayout.register("Readout", ui.top.readout)
	HudLayout.register("Stats", ui.stats)
	HudLayout.register("Forfeit", ui.forfeit)
	HudLayout.register("Timeout", ui.timeout)
	HudLayout.register("Settings", ui.gear)
	HudLayout.register("Ability", ui.badges.left, true)
	HudLayout.register("Foes", ui.badges.right, true)
	Net.get("Notice").OnClientEvent:Connect(UIController.notice)

	State.signals.Announce:Connect(function(a)
		if a.kind == "Point" then
			refreshTopBar()
		end
		onAnnounce(a)
	end)
	State.signals.Ball:Connect(onBall)
	State.signals.Hint:Connect(showHint)
	State.signals.Match:Connect(function()
		refreshTopBar()
	end)
	State.signals.Charge:Connect(function(energy, gauge, st)
		ui.charge.e = energy
		ui.charge.g = gauge
		ui.charge.st = st
	end)
	refreshTopBar()
	pcall(updateSlow)

	local slowAcc, tagAcc = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(updateFast)
		slowAcc = slowAcc + dt
		if ok and slowAcc >= 0.05 then
			slowAcc = 0
			ok, err = pcall(updateSlow)
		end
		if not ok then
			warn("[SpikeRush] ui: " .. tostring(err))
		end
		tagAcc = tagAcc + dt
		if tagAcc > 0.5 then
			tagAcc = 0
			refreshTags()
		end
	end)
end

return UIController
