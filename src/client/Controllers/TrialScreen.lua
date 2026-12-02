-- The first-match trial's ending (Config.Trial; the owner, 2026-12-02: "implement a trial on like
-- yejun to really snatch their attention, and then take it away", "really let them know", "guide
-- them to that screen and maybe slash it in half"):
--   * after a new player's first match (played as the trial's character), a full screen: TRIAL
--     OVER, the character back to the banner, and the way to get him for good: your first S+
--     pity comes sooner and it's the S+ you pick (he's picked for you);
--   * its button takes them to Recruit, where the old pity number is slashed in half by a
--     lightning bolt, falls apart, and the new one slams in with "75 ROLLS OFF" on a stamp, then
--     shrinks into the pity card.
-- The server says when the screen is owed (profile.trialShow) and is told once it's been seen
-- ("trialSeen"). The slash also plays the first time Recruit opens after a "Later".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Roster = require(Shared.Roster)
local Spins = require(Shared.Spins)
local State = require(script.Parent.State)
local Gui = require(script.Parent.Gui)

local TrialScreen = {}
local mods, kit
local gui -- this module's own ScreenGui (over the menus)
local opened = false -- the trial screen has been up this session
local slashDue = false -- the slash still owes its one showing (after the trial)
local slashing = false
local BOLT = Color3.fromRGB(255, 225, 77) -- Thunder's colour (Config.Abilities.Thunder.Color)

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function tween(inst, t, props, style, dir)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function sound(key, volume)
	if mods.AudioController then
		pcall(mods.AudioController.play, key, { volume = volume or 0.7, minGap = 0.05 })
	end
end

local function trialChar()
	return Roster.get(Config.Trial.Char)
end

-- The S+ pity's numbers for this profile: the usual, this one (smaller before your first S+), the pick.
local function pityNumbers(prof)
	local pity = (prof and prof.pity) or {}
	local usual = Config.Spins.Pity.Top.Every
	local now = Spins.topEvery(pity)
	local pick = pity.pick and Roster.get(pity.pick)
	return usual, now, pick, pity
end

-- Fits a w x h design onto the screen (phones too).
local function fit(frame, w, h)
	local s = make("UIScale", { Scale = 1 }, frame)
	local function update()
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
		s.Scale = math.min(1, (vp.X - 32) / w, (vp.Y - 32) / h)
	end
	update()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return s
end

-- A jagged lightning bolt from a to b (offsets in `parent`), as thick segments.
local function bolt(parent, a, b, thick, z)
	local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z }, parent)
	local n = 7
	local prev = a
	local dir = b - a
	local side = Vector2.new(-dir.Y, dir.X).Unit
	for i = 1, n do
		local t = i / n
		local p = a + dir * t
		if i < n then
			p = p + side * ((i % 2 == 0) and 1 or -1) * math.random(10, 26)
		end
		local d = p - prev
		local seg = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset((prev.X + p.X) / 2, (prev.Y + p.Y) / 2),
			Size = UDim2.fromOffset(d.Magnitude + thick * 0.6, thick),
			Rotation = math.deg(math.atan2(d.Y, d.X)),
			BackgroundColor3 = BOLT,
			BorderSizePixel = 0,
			ZIndex = z,
		}, holder)
		make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Transparency = 0.2 }, seg)
		prev = p
	end
	return holder
end

local function fadeAll(root, t)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			tween(d, t, { TextTransparency = 1, TextStrokeTransparency = 1, BackgroundTransparency = 1 })
		elseif d:IsA("ImageLabel") then
			tween(d, t, { ImageTransparency = 1, BackgroundTransparency = 1 })
		elseif d:IsA("Frame") then
			tween(d, t, { BackgroundTransparency = 1 })
		elseif d:IsA("UIStroke") then
			tween(d, t, { Transparency = 1 })
		end
	end
	if root:IsA("Frame") then
		tween(root, t, { BackgroundTransparency = 1 })
	end
end

------------------------------------------------------------------------------------------
-- the slash on the Recruit screen's pity card
------------------------------------------------------------------------------------------

function TrialScreen.slash()
	local prof = kit.profile()
	local usual, now, pick = pityNumbers(prof)
	if slashing or now >= usual then
		return
	end
	slashing = true
	slashDue = false
	local card = kit.pityCard()
	local W, H = 560, 300
	local root = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(W, H), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.05, BorderSizePixel = 0, ZIndex = 10 }, gui)
	make("UIStroke", { Color = Gui.MAGENTA, Thickness = 3 }, root)
	fit(root, W, H)
	Gui.label(root, { Text = "YOUR FIRST S+ PITY", display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 16), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11 })
	-- the old number in two halves (each clips its half of the same label)
	local numY, numH = 58, 130
	local halves = {}
	for i = 1, 2 do
		local clip = make("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Position = UDim2.fromOffset(0, numY + (i - 1) * numH / 2), Size = UDim2.new(1, 0, 0, numH / 2), ZIndex = 11 }, root)
		Gui.label(clip, { Text = tostring(usual), display = true, weight = Enum.FontWeight.Heavy, TextSize = 128, TextColor3 = Gui.CHALK, Size = UDim2.new(1, 0, 0, numH), Position = UDim2.fromOffset(0, -(i - 1) * numH / 2), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12 })
		halves[i] = clip
	end
	local under = Gui.label(root, { Text = "recruits to a guaranteed S+", TextSize = 20, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, numY + numH + 4), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11 })
	root.Size = UDim2.fromOffset(W * 0.6, H * 0.6)
	tween(root, 0.25, { Size = UDim2.fromOffset(W, H) }, Enum.EasingStyle.Back)
	task.wait(0.9)
	-- the bolt slashes through it
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 30 }, gui)
	tween(flash, 0.35, { BackgroundTransparency = 1 })
	local strike = bolt(root, Vector2.new(-20, numY + numH / 2 + 18), Vector2.new(W + 20, numY + numH / 2 - 14), 10, 20)
	sound("ScoreThunder", 0.8)
	sound("ScoreSlash", 0.7)
	task.wait(0.12)
	-- the halves fall apart
	tween(halves[1], 0.55, { Position = halves[1].Position + UDim2.fromOffset(-40, -30), Rotation = -8 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(halves[2], 0.55, { Position = halves[2].Position + UDim2.fromOffset(46, 70), Rotation = 10 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, h in ipairs(halves) do
		for _, d in ipairs(h:GetDescendants()) do
			if d:IsA("TextLabel") then
				tween(d, 0.55, { TextTransparency = 1 })
			end
		end
	end
	task.delay(0.25, function()
		fadeAll(strike, 0.3)
	end)
	task.wait(0.5)
	-- the new number slams in, gold
	local newL = Gui.label(root, { Text = tostring(now), display = true, weight = Enum.FontWeight.Heavy, TextSize = 128, TextColor3 = Gui.GOLD, TextStrokeTransparency = 0, TextStrokeColor3 = Gui.LINE, Size = UDim2.new(1, 0, 0, numH), Position = UDim2.fromOffset(0, numY), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 13 })
	local ns = make("UIScale", { Scale = 2.2 }, newL)
	newL.TextTransparency = 1
	tween(newL, 0.18, { TextTransparency = 0 })
	tween(ns, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	sound("StuffSlam", 0.6)
	task.wait(0.3)
	-- the stamp
	local stamp = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -96, 0, numY + 22), Size = UDim2.fromOffset(190, 64), Rotation = 12, BackgroundColor3 = Gui.ALERT, BorderSizePixel = 0, ZIndex = 15 }, root)
	make("UIStroke", { Color = Gui.CHALK, Thickness = 3 }, stamp)
	Gui.label(stamp, { Text = string.format("%d ROLLS OFF", usual - now), display = true, weight = Enum.FontWeight.Heavy, TextSize = 28, TextColor3 = Gui.CHALK, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 4), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 16 })
	Gui.label(stamp, { Text = "YOUR FIRST S+", display = true, TextSize = 16, TextColor3 = Gui.CHALK, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 38), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 16 })
	local ss = make("UIScale", { Scale = 2.6 }, stamp)
	tween(ss, 0.16, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.wait(0.16)
	sound("ImpactFrame", 0.6)
	under.Text = pick and string.format("recruits, and it's the S+ you picked: %s", pick.Name) or "recruits, and it's the S+ you pick (Pick S+ below)"
	under.TextColor3 = Gui.CHALK
	task.wait(2.6)
	-- into the pity card
	if card and card.Parent then
		local cp, cs = card.AbsolutePosition, card.AbsoluteSize
		local gp = gui.AbsolutePosition
		local target = cp + cs / 2 - gp
		tween(root, 0.4, { Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(cs.X, cs.Y) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		fadeAll(root, 0.4)
		task.wait(0.4)
		-- the card glows
		local glow = make("UIStroke", { Color = Gui.GOLD, Thickness = 4, Transparency = 0 }, card)
		tween(glow, 1.6, { Transparency = 1 })
		task.delay(1.7, function()
			glow:Destroy()
		end)
	else
		fadeAll(root, 0.4)
		task.wait(0.4)
	end
	root:Destroy()
	flash:Destroy()
	slashing = false
end

------------------------------------------------------------------------------------------
-- the trial screen
------------------------------------------------------------------------------------------

local function close(goRecruit)
	kit.sendProfile("trialSeen")
	local root = gui:FindFirstChild("Trial")
	if root then
		fadeAll(root, 0.25)
		task.delay(0.3, function()
			root:Destroy()
		end)
	end
	if goRecruit then
		kit.openRecruit()
		task.delay(0.45, function()
			task.spawn(TrialScreen.slash)
		end)
	end
end

function TrialScreen.open()
	local c = trialChar()
	if not c or gui:FindFirstChild("Trial") then
		return
	end
	opened = true
	slashDue = true
	local prof = kit.profile()
	local usual, now, pick = pityNumbers(prof)
	local root = make("Frame", { Name = "Trial", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(4, 6, 18), BackgroundTransparency = 0.08, BorderSizePixel = 0, ZIndex = 1, Active = true }, gui)
	local W, H = 760, 560
	local panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, ZIndex = 2 }, root)
	fit(panel, W, H)
	-- lightning behind it all
	for i = 1, 3 do
		local x = 120 + (i - 1) * 260 + math.random(-40, 40)
		bolt(panel, Vector2.new(x, -40), Vector2.new(x + math.random(-80, 80), H * 0.55), 6, 2)
	end
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 40 }, root)
	tween(flash, 0.5, { BackgroundTransparency = 1 })
	sound("Thunder", 0.8)
	-- TRIAL OVER on a red stamp
	local stamp = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(330, 76), Rotation = -5, BackgroundColor3 = Gui.ALERT, BorderSizePixel = 0, ZIndex = 5 }, panel)
	make("UIStroke", { Color = Gui.CHALK, Thickness = 3 }, stamp)
	Gui.label(stamp, { Text = "TRIAL OVER", display = true, weight = Enum.FontWeight.Heavy, TextSize = 52, TextColor3 = Gui.CHALK, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	local ss = make("UIScale", { Scale = 2.4 }, stamp)
	task.delay(0.35, function()
		tween(ss, 0.16, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.16)
		sound("StuffSlam", 0.6)
	end)
	-- the character
	local ab = c.Ability and Config.Abilities[c.Ability]
	Gui.iconImage(panel, "Ability" .. tostring(c.Ability), 84, BOLT, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.5, -170, 0, 180), ZIndex = 5 })
	Gui.label(panel, { Text = string.upper(c.Name), display = true, weight = Enum.FontWeight.Heavy, TextSize = 96, TextColor3 = BOLT, TextStrokeTransparency = 0, TextStrokeColor3 = Gui.LINE, Size = UDim2.new(1, 0, 0, 100), Position = UDim2.fromOffset(0, 130), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	Gui.label(panel, { Text = string.format("%s  /  %s", c.Tier, ab and ab.Name or ""), display = true, TextSize = 24, TextColor3 = Gui.CHALK, Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 230), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	Gui.label(panel, { Text = string.format("%s goes back to the banner.", c.Name), TextSize = 24, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 272), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
	-- how to get him back, said plainly
	local deal = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 318), Size = UDim2.fromOffset(620, 112), BackgroundColor3 = Color3.fromRGB(70, 20, 70), BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 4 }, panel)
	make("UIStroke", { Color = Gui.MAGENTA, Thickness = 2 }, deal)
	local pickName = pick and pick.Name or c.Name
	local cut = now < usual and string.format('Your first S+ is guaranteed by recruit <font color="#%s"><b>%d</b></font> <font color="#%s"><s>%d</s></font>', Gui.GOLD:ToHex(), now, Gui.DIM:ToHex(), usual)
		or string.format('An S+ is guaranteed by recruit <font color="#%s"><b>%d</b></font>', Gui.GOLD:ToHex(), now)
	Gui.label(deal, {
		Text = string.format('%s\nand it\'s the S+ <b>you</b> choose. <font color="#%s">%s</font> is picked for you.', cut, BOLT:ToHex(), pickName),
		RichText = true,
		TextWrapped = true,
		TextSize = 24,
		TextColor3 = Gui.CHALK,
		Size = UDim2.new(1, -40, 1, -16),
		Position = UDim2.fromOffset(20, 8),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 5,
	})
	-- the way there
	local go = Gui.plateButton(panel, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 452), Size = UDim2.fromOffset(340, 64), ZIndex = 5 }, Gui.SIGNAL)
	Gui.label(go, { Text = string.format("GET %s BACK", string.upper(c.Name)), display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
	go.Activated:Connect(function()
		sound("UIClick", 0.6)
		close(true)
	end)
	local later = make("TextButton", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 522), Size = UDim2.fromOffset(160, 30), BackgroundTransparency = 1, Text = "Later", TextSize = 18, TextColor3 = Gui.DIM, ZIndex = 5 }, panel)
	later.FontFace = Gui.body()
	later.Activated:Connect(function()
		sound("UIClick", 0.4)
		close(false)
	end)
end

------------------------------------------------------------------------------------------

-- Whether `inst` and every frame above it shows.
local function onScreen(inst)
	while inst and inst:IsA("GuiObject") do
		if not inst.Visible then
			return false
		end
		inst = inst.Parent
	end
	return inst ~= nil
end

function TrialScreen.init(m)
	mods = m
	kit = mods.MenuController.kit()
	gui = make("ScreenGui", { Name = "TrialScreen", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 30, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, Players.LocalPlayer:WaitForChild("PlayerGui"))
	-- (Studio tests: set the ScreenGui's TestPress attribute to "go" or "later" to press a button)
	if RunService:IsStudio() then
		gui:GetAttributeChangedSignal("TestPress"):Connect(function()
			local press = gui:GetAttribute("TestPress")
			gui:SetAttribute("TestPress", nil)
			if gui:FindFirstChild("Trial") and (press == "go" or press == "later") then
				close(press == "go")
			end
		end)
	end
	local readyAt = nil
	local last = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - last < 0.5 then
			return
		end
		last = now
		local prof = kit.profile()
		local inMenu = kit.shown() and not kit.inMatch()
		-- the trial screen, a moment after they're back in the menus
		if not opened and prof and prof.trialShow and inMenu then
			readyAt = readyAt or now + 1.2
			if now >= readyAt then
				TrialScreen.open()
			end
		else
			readyAt = nil
		end
		-- the slash, the first time Recruit shows after a "Later"
		if slashDue and not slashing and inMenu and not gui:FindFirstChild("Trial") then
			local card = kit.pityCard()
			if card and onScreen(card) then
				task.spawn(TrialScreen.slash)
			end
		end
	end)
end

return TrialScreen
