-- The menus, over the 3D scenes (SceneController): everything you do outside a match.
--   Home ......... your profile and currencies, the featured recruit, tips, Recruit Player and
--                  Match. When your AI is standing in for you, a Rejoin banner.
--   Recruit ...... Player and cosmetic banners, the probability table, auto-roll, auto-sell,
--                  Recruit x1 / x10 and the recruit sequence: sparkles on black (gold when an S
--                  is inside), volleyballs under the gym ceiling, the line-up ("Click to
--                  Continue"), a short cinematic of your avatar spiking before an S is unboxed,
--                  the reveal card and the results. Skip jumps straight to the next S.
--   Players ...... your characters: pick who you play, spend Gold on their four stats.
--   Locker ....... equip spike styles, colours, trails and score effects, with a live preview.
--   Shop ......... V Point and Gold packs (each can be a gift), and a big Recruit button.
--   Codes, Daily . Home's buttons down the right edge: codes and the daily reward, for members of
--                  the group who favorited the game (Roblox's join and favorite prompts).
--   Admin ........ developers only: 2x VP and 2x Gold events in every server, announcements, and
--                  VP, Gold, lucky spins and characters for anyone by username (AdminService).
--   Match ........ Quick Match, the lobby list, Create Lobby (public, friends only or private
--                  with a password, fill with bots, bot level) and your lobby.
-- Layout is drawn on a 900-unit-tall canvas scaled to the screen, so it keeps its proportions
-- on every device.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local GroupService = game:GetService("GroupService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Characters = require(Shared.Characters)
local Mutators = require(Shared.Mutators)
local Spins = require(Shared.Spins)
local Roster = require(Shared.Roster)
local Court = require(Shared.Court)
local Tutorial = require(Shared.Tutorial)
local Assets = require(Shared.Assets)
local Economy = require(Shared.Economy)
local Bios = require(Shared.Bios)
local Util = require(Shared.Util)
local Net = require(Shared.Net)
local State = require(script.Parent.State)
local Gui = require(script.Parent.Gui)
local BallSkins = require(script.Parent.BallSkins)

local MenuController = {}
local mods

local player = Players.LocalPlayer
local make, text = Gui.make, Gui.text
local SP, COS = Config.Spins, Config.Cosmetics
local M = 28 -- screen margin (canvas units)

local gui, canvas, canvasScale
local screen = "home"
local shown = false
local ui = {}
local lobbies = { list = {}, mine = nil, court = {} }
local seqActive = nil -- the recruit sequence while it plays
local lastReveal = nil -- the last reveal table handled
local selectedChar = nil -- the Players screen's character
local lockerKind = "Style"
local lockerPick = {} -- kind -> key being previewed
local recruitTab = "Player"
local banner = "Char"
local refreshQueued = false
-- Codes, the daily reward, gifts, the admin panel and the running events keep their pieces in
-- this table rather than in locals: this chunk is close to Luau's 200 locals.
local Extra = {}
-- (Breakthroughs' shared rules, kept on Extra: this chunk is near Luau's 200-local limit)
Extra.BT = require(Shared.Breakthrough)
Extra.HW = require(Shared.Halloween)
Extra.Ranked = require(Shared.Ranked)
-- A chance (0 to 1) as a percent with the digits it needs: 62.495%, 0.185%, 0.0014% (an S+ at
-- 0.01% split seven ways read "0.00%" with two decimals), trailing zeros dropped.
function Extra.pct(x)
	local p = x * 100
	local s = string.format(p >= 0.1 and "%.3f" or "%.4f", p)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	return s .. "%"
end
Extra.Rooms = require(Shared.Rooms)
Extra.profileAt = os.clock() -- when the last profile arrived (its countdowns count from then)
Extra.shopTab = "Deals" -- the Shop's tab: "Deals" (bundles and game passes), "Currency" (VP and Gold), "Lucky", "Boosts" or "Trade"
Extra.Cards = require(Shared.Cards) -- player cards (the Locker's Cards tab)
Extra.SoundCrop = require(Shared.SoundCrop) -- the part of a custom sound that plays (the cropper)
local packPrices = { VP = {}, Gold = {}, Lucky = {}, Boost = {}, LuckBoost = {}, LuckBoost4 = {}, LuckBoost6 = {}, LuckBoost8 = {}, LuckBoost16 = {}, Bundle = {}, Special = {} } -- product prices in Robux, looked up once per pack

local TIPS = {
	"Hold toward the net as you let go of a jump-serve toss to throw it forward, then run into it.",
	"Press receive a little early for a perfect dig: it barely costs your team's stamina.",
	"Boom jumps need a Jump stat of 170 or more. Spend Gold on Jump in Players.",
	"Setters: hold toward the net to set a quick for your middle, away for a back set.",
	"A timeout refills stamina and lets you change who serves next.",
	"Thunder Spiker turns any spike hit above 4.00 m into lightning.",
	"Friends lobbies only show up for the host's friends. Private lobbies need a password.",
	"The match MVP earns 15 extra V Points.",
}

------------------------------------------------------------------------------------------
-- small helpers
------------------------------------------------------------------------------------------

-- The press sound: UIClick, or the button's own ("Sound" attribute: UIConfirm on action plates,
-- UISelect on tabs and toggles). One per press, however many layers of a handler call it, and
-- none when the button already sounded as it went down (Gui.pressSound).
local function click(key)
	Gui.click(key)
end

local function profile()
	return State.profile or { vp = 0, gold = 0, owned = {}, equip = {}, levels = {}, autoSell = {} }
end

-- A character's name as you have it (the Style tab: your own name for it), else its roster name.
function Extra.myName(prof, c)
	local look = c and prof and prof.looks and prof.looks[c.Id]
	return (look and look.n) or (c and c.Name) or ""
end

local function sendProfile(...)
	click()
	Net.get("Profile"):FireServer(...)
end

local function sendLobby(...)
	click()
	Net.get("Lobby"):FireServer(...)
end

local function tween(obj, time, props, style, dir)
	local tw = TweenService:Create(obj, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function roleName(role)
	local r = Config.Roles[role or ""]
	return r and r.Name or tostring(role)
end

local function tierColor(tier)
	if tier == "S+" then
		return Config.Rarity.Colors.Mythic
	end
	return Characters.color(tier)
end

local function owns(prof, kind, key)
	return prof.owned and prof.owned[kind] and prof.owned[kind][key] == true
end

local function ownedCount(prof, kind)
	local n = 0
	for _, item in ipairs(Spins.items(kind)) do
		if owns(prof, kind, item.Key) then
			n = n + 1
		end
	end
	return n, #Spins.items(kind)
end

local function bannerName(kind)
	if kind == "Char" then
		return "Basic Recruit"
	end
	return SP.Banners[kind].Name
end

local function onClick(button, fn)
	Gui.pressSound(button)
	button.MouseButton1Click:Connect(function()
		click(button:GetAttribute("Sound"))
		fn()
	end)
end

-- An icon key (Assets.Images), or `fallback` while its slot is empty.
function Extra.iconKey(key, fallback)
	return Assets.image(key) and key or fallback
end

-- "5h 12m" (the daily reward's wait)
function Extra.waitText(seconds)
	seconds = math.max(0, math.floor(seconds))
	local h = math.floor(seconds / 3600)
	local m = math.floor(seconds % 3600 / 60)
	if h > 0 then
		return string.format("%dh %dm", h, m)
	end
	return string.format("%dm", math.max(1, m))
end

-- "14:32" (an event's time left)
function Extra.clockText(seconds)
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
	end
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- A running event's time left in seconds (the admin panel's; 0 when it's off).
function Extra.eventLeft(kind)
	return math.max(0, (ReplicatedStorage:GetAttribute("Event_" .. kind) or 0) - Util.now())
end

-- The rarity weights a usual recruit on `kind` uses right now (2x Luck's on Characters, while it
-- runs; nil: the usual ones).
function Extra.recruitWeights(kind)
	if kind == "Char" then
		return Spins.luckWeights((Extra.luckMult())) -- (just the multiplier: luckMult returns more)
	end
	return nil
end

-- A lucky spin's on `kind` right now (luck counts on Characters for these too).
function Extra.luckyWeights(kind)
	if kind == "Char" then
		return Spins.luckyAt((Extra.luckMult()))
	end
	return Spins.LuckyWeights
end

-- How lucky your usual recruits are right now: the admin panel's Luck event (2x to 16x) and your
-- own strongest Luck boost (2x to 16x) multiply, and the Lucky game pass on top; whether each is
-- on; and the event's and your own strength.
function Extra.luckMult()
	local prof = profile()
	local event = Extra.eventLeft("Luck") > 0
	local mine = (prof.boostLuck or 0) - (os.clock() - (Extra.profileAt or 0)) > 0
	local pass = Economy.passMult(prof.passes, "Luck")
	local eventMul = event and (ReplicatedStorage:GetAttribute("EventMul_Luck") or Config.Admin.Multiplier) or 1
	local myMul = mine and math.max(prof.boostLuckMul or 2, 2) or 1
	return eventMul * myMul * pass, event, mine, pass > 1, eventMul, myMul
end

-- What earned VP is multiplied by right now (the server's ProfileService.vpMult): the 2x VP event,
-- the player's own 2x VP boost and their passes.
function Extra.vpMult()
	local prof = profile()
	local event = Extra.eventLeft("VP") > 0 and (ReplicatedStorage:GetAttribute("EventMul_VP") or Config.Admin.Multiplier) or 1
	local mine = (prof.boostVP or 0) - (os.clock() - (Extra.profileAt or 0)) > 0 and Config.Boosts.Multiplier or 1
	return event * mine * Economy.passMult(prof.passes, "VP")
end

-- The Shop's luck row's tier (Config.Boosts.LuckTiers) and the pack kind it sells.
Extra.luckTierSel = 2
function Extra.luckKind()
	return Extra.luckTierSel == 2 and "LuckBoost" or ("LuckBoost" .. Extra.luckTierSel)
end

-- A text box in the Shop's style.
function Extra.inputBox(parent, props, placeholder)
	local box = make("TextBox", {
		BackgroundColor3 = Color3.fromRGB(6, 8, 16),
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		TextColor3 = Gui.CHALK,
		PlaceholderColor3 = Gui.DIM,
		PlaceholderText = placeholder or "",
		Text = "",
		FontFace = Gui.body(Enum.FontWeight.Medium),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ZIndex = 22,
	}, parent)
	for k, v in pairs(props or {}) do
		box[k] = v
	end
	make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
	make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, box)
	return box
end

-- Segmented control, as The Spike's toggles: a dark rounded trough, the active segment filled
-- signal yellow. Returns the frame and a setter(activeKey). onPick(key) on a press.
local function segmented(parent, items, props, onPick)
	local f = make("Frame", { BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.2 }, parent)
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	Gui.corner(f, 8)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
	make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, f)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	local buttons = {}
	for i, it in ipairs(items) do
		local b = make("TextButton", {
			Name = tostring(it.key),
			Size = UDim2.new(1 / #items, -4 * (#items - 1) / #items, 1, 0),
			BackgroundColor3 = Gui.SIGNAL,
			BackgroundTransparency = 1,
			Text = it.text,
			FontFace = Gui.display(),
			TextSize = 20,
			TextColor3 = Gui.DIM,
			AutoButtonColor = false,
			LayoutOrder = i,
		}, f)
		Gui.corner(b, 6)
		b:SetAttribute("Sound", "UISelect")
		onClick(b, function()
			onPick(it.key)
		end)
		buttons[it.key] = b
	end
	local mark = Gui.navTabs(f, items, onPick)
	local function set(active)
		mark(active)
		for key, b in pairs(buttons) do
			local on = key == active
			b.BackgroundTransparency = on and 0 or 1
			b.TextColor3 = on and Gui.LINE or Gui.DIM
		end
	end
	return f, set
end

-- Toast: a notice that fades out at the top of the screen.
local function toast(msg)
	local t = ui.toast
	if not t or not msg or msg == "" then
		return
	end
	t.label.Text = msg
	t.frame.Visible = true
	t.frame.BackgroundTransparency = 0.1
	t.label.TextTransparency = 0
	t.edge.Transparency = 0.3
	t.tab.BackgroundTransparency = 0
	t.token = (t.token or 0) + 1
	local token = t.token
	task.delay(3.2, function()
		if t.token == token then
			tween(t.frame, 0.4, { BackgroundTransparency = 1 })
			tween(t.label, 0.4, { TextTransparency = 1 })
			tween(t.edge, 0.4, { Transparency = 1 })
			tween(t.tab, 0.4, { BackgroundTransparency = 1 })
			task.delay(0.45, function()
				if t.token == token then
					t.frame.Visible = false
				end
			end)
		end
	end)
end
MenuController.toast = toast

------------------------------------------------------------------------------------------
-- shared chrome: back + title, currencies, settings
------------------------------------------------------------------------------------------

-- A sub-screen's header, as in The Spike: a back arrow and the title top left (placeHeaders
-- slides them right of Roblox's buttons where they reach into the top bar), the currencies and
-- Settings top right. The pieces it uses (currencyStrip, navItem) come further down, so it looks
-- them up through `chrome` when a screen is built.
local chrome = {}
local function header(page, title)
	local back = make("TextButton", { Name = "Back", Size = UDim2.fromOffset(560, 56), Position = UDim2.fromOffset(M, 64), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, page)
	local arrow = Gui.iconImage(back, "IconBack", 38, Gui.CHALK, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0) })
	Gui.label(back, { Text = title, display = true, weight = Enum.FontWeight.Heavy, TextSize = 46, TextStrokeTransparency = 0.55, Size = UDim2.new(1, -60, 1, 0), Position = UDim2.fromOffset(58, 0) })
	back.MouseEnter:Connect(function()
		arrow.ImageColor3 = Gui.SIGNAL
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	back.MouseLeave:Connect(function()
		arrow.ImageColor3 = Gui.CHALK
	end)
	onClick(back, function()
		MenuController.go("home")
	end)
	-- a controller: B goes back too, and a page starts on its content, not this corner
	back:SetAttribute("NavSkipFirst", true)
	mods.PadNav.set(page, "back", function()
		MenuController.go("home")
	end)
	ui.headers = ui.headers or {}
	table.insert(ui.headers, back)
	local strip = chrome.currencyStrip(page, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M - 112, 0, 70) })
	strip.UIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local gear = chrome.navItem(page, "IconSettings", "Settings", { Name = "Settings", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M + 12, 0, 52) })
	gear:SetAttribute("NavSkipFirst", true)
	onClick(gear, function()
		mods.UIController.toggleSettings(gear.AbsolutePosition.Y + gear.AbsoluteSize.Y + 6)
	end)
	return back
end

local function page(name)
	local f = make("Frame", { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, canvas)
	ui.pages = ui.pages or {}
	ui.pages[name] = f
	mods.PadNav.root(f, { prio = 1 }) -- a controller moves through it (its header gives it B)
	return f
end

-- A signal-yellow plate button and its label (returned so it can be renamed).
local function actionPlate(parent, props, caption, textSize)
	local b = Gui.plateButton(parent, props, Gui.SIGNAL, Gui.SIGNAL_HOT)
	b:SetAttribute("Sound", "UIConfirm")
	local l = Gui.label(b, { Text = caption, display = true, TextSize = textSize or 22, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	return b, l
end

-- A hairline button and its label.
local function hairButton(parent, props, caption, textSize)
	local b = Gui.cardButton(parent, props)
	local l = Gui.label(b, { Text = caption, display = true, TextSize = textSize or 20, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	return b, l
end

-- A modal: a dim backdrop and a centred panel with a title and a Close button. Only Close, or a
-- click on the dim area outside the panel, closes it: the panel is a button of its own laid over
-- the backdrop, so a click anywhere inside it (a label, the gap between two cards) stops there.
-- `broadcast` draws it in Home's kit (a dark hairline card, the display face, a slanted accent
-- under the title); otherwise it's a glass panel.
local function modal(name, title, w, h, broadcast)
	local root = make("Frame", { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, canvas)
	local shade = make("TextButton", { Name = "Shade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, ZIndex = 20 }, root)
	local panel = make("TextButton", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 21 }, root)
	local t, close
	if broadcast then
		panel.BackgroundColor3 = Gui.CARD
		panel.BackgroundTransparency = 0.06
		make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.15, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
		Gui.halftone(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.55, 0, 0, 190), ImageColor3 = Gui.CHALK, ImageTransparency = 0.94 })
		t = Gui.label(panel, { Text = title, display = true, weight = Enum.FontWeight.Heavy, TextSize = 46, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -170, 0, 52), Position = UDim2.fromOffset(26, 12) })
		Gui.plate(panel, { Size = UDim2.fromOffset(64, 6), Position = UDim2.fromOffset(28, 68) }, Gui.SIGNAL)
		close = hairButton(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 18), Size = UDim2.fromOffset(112, 40) }, "Close")
	else
		panel.BackgroundColor3 = Color3.fromRGB(10, 12, 22)
		panel.BackgroundTransparency = 0.08
		Gui.corner(panel, 10)
		Gui.stroke(panel, 1, Gui.WHITE, 0.82, true)
		t = text(panel, { Text = title, Font = Gui.FONT_TITLE, TextSize = 34, Size = UDim2.new(1, -150, 0, 44), Position = UDim2.fromOffset(24, 14), ZIndex = 21 })
		Gui.stroke(t, 2, Gui.INK, 0)
		close = Gui.flat(panel, "Close", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 18), Size = UDim2.fromOffset(96, 36), ZIndex = 21 })
	end
	local function hide()
		root.Visible = false
	end
	onClick(close, hide)
	shade.MouseButton1Click:Connect(hide)
	-- a controller: it stays inside the panel, B closes it, and it starts on the content
	shade:SetAttribute("NoNav", true)
	panel:SetAttribute("NoNav", true)
	close:SetAttribute("NavSkipFirst", true)
	mods.PadNav.root(root, { prio = 28, back = hide })
	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if root.Visible and mods and mods.AudioController then
			mods.AudioController.play("UIOpen", { minGap = 0.1 })
		end
	end)
	return { root = root, panel = panel, title = t, hide = hide }
end

-- The menus' kit for the screens another module draws (HalloweenMenu): the helpers above and
-- below, the canvas, the lobby payload and Home's right edge. Called once the menus are built.
function MenuController.kit()
	return {
		make = make,
		modal = modal,
		actionPlate = actionPlate,
		hairButton = hairButton,
		onClick = onClick,
		navItem = chrome.navItem,
		segmented = segmented,
		toast = toast,
		profile = profile,
		sendProfile = sendProfile,
		sendLobby = sendLobby,
		canvas = canvas,
		lobbies = function()
			return lobbies
		end,
		shown = function()
			return shown
		end,
		extras = ui.home and ui.home.extras,
		-- Home's left column and its tutorial card (WinterMenu's event card takes that spot once the
		-- tutorial is done)
		homeColumn = ui.home and ui.home.column,
		homeTut = ui.home and ui.home.tut,
		homeCorner = Extra.corner, -- (Decorate and Admin's row, bottom left: WinterMenu's Pass button joins it)
		clockText = Extra.clockText,
		iconKey = Extra.iconKey,
		inputBox = Extra.inputBox,
		openMatch = function()
			MenuController.openMatch()
		end,
		-- the gift window for a pack (WinterMenu's Gift buttons)
		openGift = function(kind, index)
			MenuController.openGift(kind, index)
			if ui.gift and ui.gift.modal then
				ui.gift.modal.root.ZIndex = 26 -- (over the Winter window, a sibling on the same canvas)
			end
		end,
		-- a character's page (the Reaper tab's "His page")
		openPlayer = function(id)
			Extra.openPlayer(id)
		end,
		-- a recruit's reveal through the usual sequence (reveal: { banner, items, theme, candy })
		-- a menu page by name (the Missions window's Go buttons)
		go = function(name)
			MenuController.go(name)
		end,
		playRecruit = function(reveal)
			if shown then
				task.spawn(Extra.playSequence, reveal)
			end
		end,
		-- the Characters banner (TrialScreen) and its pity card
		openRecruit = function()
			MenuController.openRecruit()
		end,
		pityCard = function()
			return ui.recruit and ui.recruit.pityCard
		end,
		inMatch = function()
			return State.match and State.match.inMatch == true
		end,
	}
end

------------------------------------------------------------------------------------------
-- Home
------------------------------------------------------------------------------------------

-- A nav item: an icon over a caption. `icon` is a Toolbox image key (Assets.image) or a
-- drawn Gui.icon function. The active one is signal yellow with a slanted bar under it; the
-- rest light up under the pointer.
local function navItem(parent, icon, caption, props, active)
	local b = make("TextButton", { Name = caption, Size = UDim2.fromOffset(96, 74), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, parent)
	b:SetAttribute("NavSkipFirst", true) -- a controller starts a page on its content
	for k, v in pairs(props or {}) do
		b[k] = v
	end
	local rest = active and Gui.SIGNAL or Gui.CHALK
	local img
	if type(icon) == "string" then
		img = Gui.iconImage(b, icon, 30, rest, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6) })
	else
		local drawn = icon(b, 30, rest)
		drawn.AnchorPoint = Vector2.new(0.5, 0)
		drawn.Position = UDim2.new(0.5, 0, 0, 6)
	end
	local cap = Gui.label(b, {
		Text = caption,
		display = true,
		TextSize = 17,
		TextColor3 = rest,
		TextStrokeTransparency = 0.6,
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 40),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local bar = Gui.plate(b, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 66), Size = UDim2.fromOffset(46, 5) }, Gui.SIGNAL)
	bar.Visible = active == true
	b.MouseEnter:Connect(function()
		if img then
			img.ImageColor3 = Gui.SIGNAL
		end
		cap.TextColor3 = Gui.SIGNAL
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	b.MouseLeave:Connect(function()
		if img then
			img.ImageColor3 = rest
		end
		cap.TextColor3 = rest
	end)
	return b
end

-- The recruit screen on its player banner (Home's featured card, the Shop's Recruit button).
local function goRecruit()
	banner = "Char"
	recruitTab = "Player"
	MenuController.go("recruit")
end
function MenuController.openRecruit() -- (TrialScreen's button)
	goRecruit()
end

-- The currencies in a row: icon, amount, and a "+" to the Shop for each (V Points and Gold).
local function currencyStrip(parent, props)
	local cur = make("Frame", { Size = UDim2.fromOffset(460, 40), BackgroundTransparency = 1 }, parent)
	for k, v in pairs(props or {}) do
		cur[k] = v
	end
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, cur)
	local function currency(order, iconFn)
		iconFn(cur, 30).LayoutOrder = order
		local amount = Gui.label(cur, { Text = "0", display = true, TextSize = 26, TextStrokeTransparency = 0.6, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), LayoutOrder = order + 1 })
		local plus = make("TextButton", { Text = "+", FontFace = Gui.display(), TextSize = 32, TextColor3 = Gui.SIGNAL, BackgroundTransparency = 1, Size = UDim2.fromOffset(26, 36), LayoutOrder = order + 2 }, cur)
		plus:SetAttribute("NavSkipFirst", true)
		return amount, plus
	end
	local vp, vpPlus = currency(1, Gui.icon.vp)
	make("Frame", { Size = UDim2.fromOffset(14, 1), BackgroundTransparency = 1, LayoutOrder = 4 }, cur)
	local gold, goldPlus = currency(5, Gui.icon.gold)
	goldPlus:SetAttribute("NavSkipFirst", true)
	onClick(vpPlus, function()
		MenuController.go("shop")
	end)
	onClick(goldPlus, function()
		MenuController.go("shop")
	end)
	ui.currencies = ui.currencies or {}
	table.insert(ui.currencies, { vp = vp, gold = gold })
	return cur
end

-- The profile chip, top right of every main screen in the nav's row (the owner, 2026-10-28: "move
-- the player currency and profile to the top right"): your headshot (it opens your profile), your
-- name, who you play and a line under it (Home fills those in), and your V Points and Gold with a
-- "+" to the shop. placeNav sizes it (Extra.CHIP.W, narrower down to MinW before the nav shrinks).
Extra.CHIP = { W = 400, MinW = 300, H = 74, CUR = 132 }
function Extra.profileChip(p)
	local C = Extra.CHIP
	local chip = make("Frame", { Name = "ProfileChip", AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(C.W, C.H), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.15, BorderSizePixel = 0 }, p)
	make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.15, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, chip)
	local shot = make("ImageLabel", {
		Size = UDim2.fromOffset(C.H - 12, C.H - 12),
		Position = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Gui.NAVY_LIGHT,
		BorderSizePixel = 0,
		Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=150&h=150",
	}, chip)
	make("UIStroke", { Color = Gui.SIGNAL, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, shot)
	local shotBtn = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = shot.ZIndex + 1 }, shot)
	onClick(shotBtn, function()
		MenuController.openPlayerProfile(player.UserId)
	end)
	local textW = C.W - C.H - C.CUR - 10
	local name = Gui.label(chip, { Text = player.DisplayName, display = true, TextSize = 24, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.fromOffset(textW, 26), Position = UDim2.fromOffset(C.H, 5) })
	local sub = Gui.label(chip, { Text = "", TextSize = 14, weight = Enum.FontWeight.Medium, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.fromOffset(textW, 18), Position = UDim2.fromOffset(C.H, 32) })
	local bar = Gui.plate(chip, { Size = UDim2.fromOffset(34, 4), Position = UDim2.fromOffset(C.H, 57) }, Gui.SIGNAL)
	local badge = Gui.label(chip, { Text = "", TextSize = 12, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.fromOffset(textW - 40, 14), Position = UDim2.fromOffset(C.H + 40, 52) })
	make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -C.CUR, 0.5, 0), Size = UDim2.fromOffset(1, C.H - 20), BackgroundColor3 = Gui.DIM, BackgroundTransparency = 0.55, BorderSizePixel = 0 }, chip)
	-- V Points and Gold, one a row, right-aligned
	local amounts = {}
	for i, iconFn in ipairs({ Gui.icon.vp, Gui.icon.gold }) do
		local row = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6 + (i - 1) * 32), Size = UDim2.fromOffset(C.CUR - 12, 30), BackgroundTransparency = 1 }, chip)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		iconFn(row, 24).LayoutOrder = 1
		amounts[i] = Gui.label(row, { Text = "0", display = true, TextSize = 20, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 28), LayoutOrder = 2 })
		local plus = make("TextButton", { Text = "+", FontFace = Gui.display(), TextSize = 26, TextColor3 = Gui.SIGNAL, BackgroundTransparency = 1, Size = UDim2.fromOffset(18, 28), LayoutOrder = 3 }, row)
		plus:SetAttribute("NavSkipFirst", true)
		onClick(plus, function()
			MenuController.go("shop")
		end)
	end
	ui.currencies = ui.currencies or {}
	table.insert(ui.currencies, { vp = amounts[1], gold = amounts[2] })
	return { root = chip, name = name, sub = sub, badge = badge, bar = bar }
end

-- A chip's width: its name lines follow it (the currencies keep theirs).
function Extra.sizeChip(c, w)
	local C = Extra.CHIP
	c.root.Size = UDim2.fromOffset(w, C.H)
	local textW = w - C.H - C.CUR - 10
	c.name.Size = UDim2.fromOffset(textW, 26)
	c.sub.Size = UDim2.fromOffset(textW, 18)
	c.badge.Size = UDim2.fromOffset(math.max(0, textW - 40), 14)
end

-- A small pill (an icon and its name) for the top-left group: AFK, Party, Help, Settings.
function Extra.sidePill(parent, icon, caption, props)
	local b = make("TextButton", { Name = caption, Size = UDim2.fromOffset(112, 40), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.2, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	b:SetAttribute("NavSkipFirst", true)
	for k, v in pairs(props or {}) do
		b[k] = v
	end
	local stroke = make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local img = Gui.iconImage(b, icon, 22, Gui.CHALK, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) })
	local cap = Gui.label(b, { Text = caption, display = true, TextSize = 16, TextColor3 = Gui.CHALK, Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(38, 0) })
	b.MouseEnter:Connect(function()
		img.ImageColor3 = Gui.SIGNAL
		cap.TextColor3 = Gui.SIGNAL
		stroke.Transparency = 0
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	b.MouseLeave:Connect(function()
		img.ImageColor3 = Gui.CHALK
		cap.TextColor3 = Gui.CHALK
		stroke.Transparency = 0.45
	end)
	return b
end

-- The nav across the top of every main screen, Home's too: the screens with this one lit, your
-- profile chip at the top right, and AFK, Party, Help and Settings as pills at the top left under
-- Roblox's own buttons (placeHeaders puts them there, with the strips).
-- `lit` lights another tab than the screen's own (the Match screen lights Home).
-- (Missions opens its window, MissionMenu: the owner, 2026-11-11, "missions should be on the top
-- rack ... move some top bar buttons onto the right side, and fit missions in the top bar". Ranks
-- and Clans, which were here, are down Home's right edge now.)
local MAIN_TABS = { { "IconHome", "Home", "home" }, { "IconJump", "Practice", "practice" }, { "IconShop", "Shop", "shop" }, { "IconPlayers", "Players", "players" }, { "IconLocker", "Locker", "locker" }, { Extra.iconKey("IconMission", "IconStar"), "Missions", "missions" } }

local function navBar(p, active, lit)
	local nav = make("Frame", { Name = "Nav", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 30, 0, 18), Size = UDim2.fromOffset(#MAIN_TABS * 96 + (#MAIN_TABS - 1) * 14, 74), BackgroundTransparency = 1 }, p)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, nav)
	for i, e in ipairs(MAIN_TABS) do
		local b = navItem(nav, e[1], e[2], { LayoutOrder = i }, e[3] == (lit or active))
		onClick(b, function()
			if e[3] == "clans" then
				if mods.ClanMenu then
					mods.ClanMenu.open()
				end
			elseif e[3] == "missions" then
				if mods.MissionMenu then
					mods.MissionMenu.open()
				end
			elseif e[3] ~= active then
				MenuController.go(e[3])
			end
		end)
	end
	-- (AFK, the AFK Lounge (LoungeMenu), and Help: pills at the top left; Party is Home's, beside
	-- Recruit Player; Settings is on the right, by your profile chip)
	local side = make("Frame", { Name = "Side", Position = UDim2.fromOffset(M, 24), Size = UDim2.fromOffset(2 * 112 + 8, 40), BackgroundTransparency = 1 }, p)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, side)
	ui.strips = ui.strips or {}
	table.insert(ui.strips, side)
	for i, e in ipairs({ { Extra.iconKey("IconAfk", Extra.iconKey("IconPlaytime", "IconSpeed")), "AFK", "afk" }, { "IconHelp", "Help", "help" } }) do
		local b = Extra.sidePill(side, e[1], e[2], { LayoutOrder = i })
		onClick(b, function()
			if e[3] == "afk" then
				-- going AFK leaves this server (your own lounge server), so a second press within 3 s
				-- confirms it (the owner, 2026-10-22: "double click afk to confirm u want to leave")
				if Extra.afkArmedAt and os.clock() - Extra.afkArmedAt <= 3 then
					Extra.afkArmedAt = nil
					if mods.LoungeMenu then
						mods.LoungeMenu.open()
					end
				else
					Extra.afkArmedAt = os.clock()
					toast("Press AFK again to go to the AFK Lounge (you'll leave this server).")
				end
			else
				ui.help.root.Visible = true
			end
		end)
	end
	-- Settings on the right (the owner, 2026-10-28: "fit settings somewhere on the right hand
	-- side"): in the nav's row, just left of your profile chip (placeNav)
	local gear = navItem(p, "IconSettings", "Settings", { Name = "SettingsButton" })
	onClick(gear, function()
		mods.UIController.toggleSettings(gear.AbsolutePosition.Y + gear.AbsoluteSize.Y + 6)
	end)
	local chip = Extra.profileChip(p)
	ui.navBars = ui.navBars or {}
	table.insert(ui.navBars, { nav = nav, side = side, chip = chip, gear = gear })
	return nav, side, chip
end

-- The top of the main screens (Practice, Shop, Players, Locker, Ranks, Match): the nav, with the
-- profile chip (your currencies) top right and the pills top left under Roblox's own buttons.
local function mainChrome(p, active, lit)
	return navBar(p, active, lit)
end
chrome.currencyStrip = currencyStrip
chrome.navItem = navItem

-- Home: the club room behind a match-day overlay. Profile and currencies top left, the nav
-- across the top (every main screen's), the featured recruit and your record on the left, a tip
-- at the bottom, and Recruit Player and the big slanted Match plate (the Match screen) bottom
-- right.
local PILLS_H = 40 -- the pills under Roblox's buttons (AFK, Party, Help, Settings)
local NAV_BOTTOM = 92 -- where the nav across the top ends

local function buildHome()
	local p = page("home")

	-- the nav across the top, the same as every main screen's, with your profile chip at its right
	-- (your name, who you play, a line, your currencies) and the pills top left
	local nav, side, chip = navBar(p, "home")

	-- down the right edge (The Spike has its icons there): the daily reward (a dot when one's
	-- waiting), codes, and the admin panel for developers
	local extras = make("Frame", { Name = "Extras", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M + 12, 0, NAV_BOTTOM + 22), Size = UDim2.fromOffset(96, 4 * 84), BackgroundTransparency = 1 }, p)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, extras)
	-- and a short row at the bottom left, over the tip (the owner, 2026-11-11: "move a few buttons
	-- over to the bottom left side, like admin and decorate")
	Extra.corner = make("Frame", { Name = "Corner", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, M - 14, 1, -M - 60), Size = UDim2.fromOffset(2 * 96 + 10, 74), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1 }, p)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, Extra.corner)
	-- What's New (the owner: "should we start adding a patchnotes feature"): a dot while the newest
	-- patch is unread or its reading reward is still there
	local newsBtn = navItem(extras, Extra.iconKey("IconNews", "IconHelp"), "News", { LayoutOrder = 0 })
	local newsDot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 20, 0, 8), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Gui.ALERT, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, newsBtn)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, newsDot)
	onClick(newsBtn, function()
		MenuController.openPatch()
	end)
	local dailyBtn = navItem(extras, Extra.iconKey("IconDaily", "IconStar"), "Daily", { LayoutOrder = 1 })
	local dailyDot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 20, 0, 8), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Gui.ALERT, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, dailyBtn)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dailyDot)
	onClick(dailyBtn, function()
		ui.daily.modal.root.Visible = true
		Extra.onRequirementsOpen(profile())
		MenuController.refresh()
	end)
	onClick(navItem(extras, Extra.iconKey("IconCode", "IconShop"), "Codes", { LayoutOrder = 2 }), function()
		ui.codes.modal.root.Visible = true
		Extra.onRequirementsOpen(profile())
		MenuController.refresh()
	end)
	local adminBtn = navItem(Extra.corner, Extra.iconKey("IconAdmin", "IconSettings"), "Admin", { LayoutOrder = 2, Visible = false })
	onClick(adminBtn, function()
		MenuController.openAdmin()
	end)
	-- Decorate (The Spike's: swap Home's background; the owner, 2026-10-15): the room you stand in
	local decorBtn = navItem(Extra.corner, Extra.iconKey("IconDecorate", "IconHome"), "Decorate", { LayoutOrder = 1 })
	onClick(decorBtn, function()
		Extra.openDecorate()
	end)
	-- Playtime rewards (Config.PlayRewards; the owner: "where can you see playtime rewards"): today's
	-- time and the three tiers it pays, in a window
	local playBtn = navItem(extras, Extra.iconKey("IconPlaytime", "IconSpeed"), "Playtime", { LayoutOrder = 5 })
	extras.Size = UDim2.fromOffset(extras.Size.X.Offset, extras.Size.Y.Offset + 84)
	onClick(playBtn, function()
		ui.playtime.modal.root.Visible = true
		MenuController.refresh()
	end)
	-- Ranks and Clans, off the top bar (Missions took their room there)
	onClick(navItem(extras, "IconRanks", "Ranks", { LayoutOrder = 6 }), function()
		MenuController.go("ranks")
	end)
	onClick(navItem(extras, "IconDefense", "Clans", { LayoutOrder = 7 }), function()
		if mods.ClanMenu then
			mods.ClanMenu.open()
		end
	end)
	extras.Size = UDim2.fromOffset(extras.Size.X.Offset, extras.Size.Y.Offset + 84)

	-- the admin panel's running events (2x VP, 2x Gold) with their time left, under the nav
	local chips = make("Frame", { Name = "Events", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 30, 0, 160), Size = UDim2.fromOffset(620, 40), BackgroundTransparency = 1 }, p)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	local eventChips = {}
	for i, kind in ipairs(Config.Admin.Events) do
		local plate = Gui.plate(chips, { Size = UDim2.fromOffset(230, 38), LayoutOrder = i, Visible = false }, Gui.GOLD)
		local l = Gui.label(plate, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 21, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		eventChips[kind] = { plate = plate, label = l }
	end
	-- your own 2x VP boost (Config.Boosts), in the Shop's signal yellow
	local boostPlate = Gui.plate(chips, { Size = UDim2.fromOffset(260, 38), LayoutOrder = 9, Visible = false }, Gui.SIGNAL)
	local boostChip = { plate = boostPlate, label = Gui.label(boostPlate, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 21, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 }) }
	-- and your own 2x Luck
	local luckPlate = Gui.plate(chips, { Size = UDim2.fromOffset(290, 38), LayoutOrder = 10, Visible = false }, Color3.fromRGB(190, 110, 255))
	Extra.luckChip = { plate = luckPlate, label = Gui.label(luckPlate, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 21, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 }) }

	-- the left column under the profile (placeHome moves the two together)
	local column = make("Frame", { Name = "Column", Size = UDim2.fromOffset(470, 546), Position = UDim2.fromOffset(M, 24 + PILLS_H + 16), BackgroundTransparency = 1 }, p)

	-- the featured recruit, as an event card: the tier as a huge faint watermark (no character
	-- art: the card sells the pull), halftone grain, the ability, quick links along the bottom
	local ev = Gui.card(column, { Size = UDim2.fromOffset(470, 292), ClipsDescendants = true })
	Gui.halftone(ev, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.6, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.93 })
	local evMark = Gui.label(ev, {
		Text = "",
		display = true,
		weight = Enum.FontWeight.Heavy,
		TextSize = 230,
		TextTransparency = 0.92,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 10, 1, 40),
		Size = UDim2.fromOffset(320, 240),
	})
	Gui.label(ev, { Text = "Featured recruit", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.MAGENTA, Size = UDim2.fromOffset(300, 18), Position = UDim2.fromOffset(18, 14) })
	local evName = Gui.label(ev, { Text = "", display = true, TextSize = 50, Size = UDim2.fromOffset(330, 54), Position = UDim2.fromOffset(16, 30) })
	local evTier = Gui.plate(ev, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 18), Size = UDim2.fromOffset(78, 34) }, Gui.SIGNAL)
	local evTierText = Gui.label(evTier, { Text = "", display = true, TextSize = 24, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	local evLine = Gui.label(ev, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, Size = UDim2.fromOffset(434, 20), Position = UDim2.fromOffset(18, 88) })
	-- their story (Bios, The Spike Cross's recruit text; the owner: "i was referencing this"), in a
	-- box that scrolls: a story runs longer than the card; the odds sit right of the links
	local evScroll = make("ScrollingFrame", { Name = "Story", Size = UDim2.fromOffset(440, 86), Position = UDim2.fromOffset(18, 112), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = Gui.DIM, ScrollingDirection = Enum.ScrollingDirection.Y, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, ev)
	local evBlurb = Gui.label(evScroll, { Text = "", TextSize = 14, TextColor3 = Gui.CHALK, TextTransparency = 0.12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -10, 0, 0) })
	local evOdds = Gui.label(ev, { Text = "", TextSize = 13, TextColor3 = Gui.DIM, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Top, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(136, 36), Position = UDim2.new(1, -16, 0, 214) })
	local links = make("Frame", { Size = UDim2.fromOffset(434, 80), Position = UDim2.fromOffset(12, 200), BackgroundTransparency = 1 }, ev)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, links)
	onClick(navItem(links, Gui.icon.recruit, "Recruit", { LayoutOrder = 1 }), goRecruit)
	onClick(navItem(links, "IconRanks", "Odds", { LayoutOrder = 2 }), function()
		MenuController.openTable("Char")
	end)
	onClick(navItem(links, "IconPlayers", "Your team", { LayoutOrder = 3 }), function()
		MenuController.go("players")
	end)

	-- your record: a warm card, the win streak big, the rest in a row
	local stats = Gui.card(column, { Size = UDim2.fromOffset(470, 118), Position = UDim2.fromOffset(0, 304) }, Color3.fromRGB(96, 18, 72))
	Gui.label(stats, { Text = "Win streak", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL_HOT, Size = UDim2.fromOffset(140, 18), Position = UDim2.fromOffset(18, 12) })
	local counters = {}
	counters.streak = {
		value = Gui.label(stats, { Text = "0", display = true, TextSize = 54, Size = UDim2.fromOffset(120, 56), Position = UDim2.fromOffset(16, 30) }),
		sub = Gui.label(stats, { Text = "", TextSize = 13, TextColor3 = Gui.CHALK, TextTransparency = 0.2, Size = UDim2.fromOffset(120, 16), Position = UDim2.fromOffset(18, 88) }),
	}
	make("Frame", { Size = UDim2.fromOffset(1, 86), Position = UDim2.fromOffset(150, 16), BackgroundColor3 = Gui.DIM, BackgroundTransparency = 0.5, BorderSizePixel = 0 }, stats)
	for i, def in ipairs({ { "wins", "Wins" }, { "kills", "Spike kills" }, { "aces", "Aces" }, { "blocks", "Blocks" } }) do
		local x = 164 + (i - 1) * 74
		counters[def[1]] = {
			value = Gui.label(stats, { Text = "0", display = true, TextSize = 30, Size = UDim2.fromOffset(70, 34), Position = UDim2.fromOffset(x, 22) }),
			label = Gui.label(stats, { Text = def[2], TextSize = 13, TextColor3 = Gui.CHALK, TextTransparency = 0.2, Size = UDim2.fromOffset(72, 16), Position = UDim2.fromOffset(x, 60) }),
			sub = Gui.label(stats, { Text = "", TextSize = 12, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(72, 14), Position = UDim2.fromOffset(x, 78) }),
		}
	end

	-- the tutorial, until it's done
	local tut = Gui.card(column, { Size = UDim2.fromOffset(470, 112), Position = UDim2.fromOffset(0, 434), Visible = false })
	Gui.label(tut, { Text = "New here? Play the tutorial", display = true, TextSize = 22, Size = UDim2.fromOffset(434, 26), Position = UDim2.fromOffset(18, 10) })
	local tutLine = Gui.label(tut, { Text = "", TextSize = 14, TextColor3 = Gui.DIM, RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(434, 34), Position = UDim2.fromOffset(18, 38) })
	local tutGo = Gui.plateButton(tut, { Size = UDim2.fromOffset(180, 32), Position = UDim2.fromOffset(12, 72) }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	local tutGoLabel = Gui.label(tutGo, { Text = "Start tutorial", display = true, TextSize = 18, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	local tutProgress = Gui.label(tut, { Text = "", display = true, TextSize = 16, TextColor3 = Gui.SIGNAL_HOT, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 76), Size = UDim2.fromOffset(160, 24) })
	onClick(tutGo, function()
		Extra.openHowTo(Extra.mustTutorial())
	end)

	-- tip, bottom left: plain text over the room
	local tipText = Gui.label(p, {
		Text = TIPS[1],
		TextSize = 18,
		TextStrokeTransparency = 0.5,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, M, 1, -M - 6),
		Size = UDim2.new(1, -(M * 2 + 360 + 14 + 150 + 40), 0, 48),
	})

	-- Match: the one loud thing on the screen, a slanted signal-yellow plate with print grain
	local matchPos = UDim2.new(1, -M, 1, -M)
	local match, matchPlate = Gui.plateButton(p, { Name = "Match", AnchorPoint = Vector2.new(1, 1), Position = matchPos, Size = UDim2.fromOffset(360, 120) }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	match:SetAttribute("NavFirst", true) -- a controller starts Home here
	Gui.halftone(matchPlate.Body, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1) })
	-- two racing stripes at the same 12 degree lean as the plate's ends
	for i = 1, 2 do
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -60 + (i - 1) * 18, 0.5, 0),
			Size = UDim2.fromOffset(10, 124),
			Rotation = 12,
			BackgroundColor3 = Gui.LINE,
			BackgroundTransparency = 0.8,
			BorderSizePixel = 0,
		}, match)
	end
	local inset = Gui.plateInset(matchPlate)
	local ball = Gui.icon.vp(match, 54)
	ball.Position = UDim2.fromOffset(inset, 33)
	Gui.label(match, { Text = "Match", display = true, weight = Enum.FontWeight.Heavy, TextSize = 64, TextColor3 = Gui.LINE, Size = UDim2.fromOffset(220, 70), Position = UDim2.fromOffset(inset + 66, 12) })
	local matchSub = Gui.label(match, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.LINE, Size = UDim2.fromOffset(240, 20), Position = UDim2.fromOffset(inset + 70, 80) })
	onClick(match, function()
		MenuController.go("match")
	end)

	-- Recruit Player: a square hairline button beside it
	local recruit = Gui.cardButton(p, { Name = "RecruitPlayer", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M - 360 - 14, 1, -M), Size = UDim2.fromOffset(150, 120) })
	local rIcon = Gui.icon.recruit(recruit, 40, Gui.MAGENTA)
	rIcon.AnchorPoint = Vector2.new(0.5, 0)
	rIcon.Position = UDim2.new(0.5, 0, 0, 16)
	Gui.label(recruit, { Text = "Recruit Player", display = true, TextSize = 19, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 64), TextXAlignment = Enum.TextXAlignment.Center })
	local rSub = Gui.label(recruit, { Text = "", TextSize = 13, TextColor3 = Gui.DIM, Size = UDim2.new(1, -12, 0, 16), Position = UDim2.fromOffset(6, 90), TextXAlignment = Enum.TextXAlignment.Center })
	onClick(recruit, goRecruit)

	-- Party beside it (the owner, 2026-10-28: "move party near recruitment"): queue up together
	local partyBtn = Gui.cardButton(p, { Name = "Party", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M - 360 - 14 - 150 - 12, 1, -M), Size = UDim2.fromOffset(120, 120) })
	local pIcon = Gui.iconImage(partyBtn, "IconPlayers", 40, Gui.MAGENTA, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16) })
	pIcon.Name = "Icon"
	Gui.label(partyBtn, { Text = "Party", display = true, TextSize = 19, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 64), TextXAlignment = Enum.TextXAlignment.Center })
	Gui.label(partyBtn, { Text = "Queue together", TextSize = 13, TextColor3 = Gui.DIM, Size = UDim2.new(1, -12, 0, 16), Position = UDim2.fromOffset(6, 90), TextXAlignment = Enum.TextXAlignment.Center })
	onClick(partyBtn, function()
		if mods.PartyMenu then
			mods.PartyMenu.open()
		end
	end)

	-- your AI is playing for you: a red-edged card over the buttons, a row above the Story plate (it
	-- sat on top of it: the owner, 2026-11-14, "move one of these 2 bars")
	local rejoin = Gui.card(p, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M, 1, -M - 212), Size = UDim2.fromOffset(524, 64), Visible = false })
	rejoin.UIStroke.Color = Gui.ALERT
	rejoin.UIStroke.Thickness = 2
	Gui.label(rejoin, { Text = "Your AI is playing for you", display = true, TextSize = 22, Size = UDim2.fromOffset(340, 26), Position = UDim2.fromOffset(18, 8) })
	Gui.label(rejoin, { Text = "Jump back in at the next serve.", TextSize = 14, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(340, 18), Position = UDim2.fromOffset(18, 36) })
	local rejoinGo = Gui.plateButton(rejoin, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(130, 40) }, Gui.ALERT, Color3.fromRGB(250, 92, 112))
	Gui.label(rejoinGo, { Text = "Rejoin", display = true, TextSize = 20, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	onClick(rejoinGo, function()
		Net.get("Lobby"):FireServer("rejoin")
	end)

	ui.home = {
		profile = side,
		column = column,
		name = chip.name,
		sub = chip.sub,
		badge = chip.badge,
		evName = evName,
		evTier = evTier,
		evTierText = evTierText,
		evMark = evMark,
		evLine = evLine,
		evBlurb = evBlurb,
		evScroll = evScroll,
		evOdds = evOdds,
		tipText = tipText,
		match = match,
		matchPos = matchPos,
		matchSub = matchSub,
		rSub = rSub,
		recruitBtn = recruit,
		rejoin = rejoin,
		featured = 1,
		stats = stats,
		counters = counters,
		tut = tut,
		tutGoLabel = tutGoLabel,
		tutLine = tutLine,
		tutProgress = tutProgress,
		navWidth = nav.Size.X.Offset,
		dailyDot = dailyDot,
		newsDot = newsDot,
		adminBtn = adminBtn,
		eventChips = eventChips,
		boostChip = boostChip,
		extras = extras,
	}
end

-- Home's running-event chips, the daily reward's dot and the Admin button (every second while
-- Home shows: the chips count down).
function Extra.refreshHome(prof)
	local hm = ui.home
	for kind, chip in pairs(hm.eventChips) do
		local left = Extra.eventLeft(kind)
		chip.plate.Visible = left > 0
		if left > 0 then
			chip.label.Text = string.format("%dx %s  %s", ReplicatedStorage:GetAttribute("EventMul_" .. kind) or Config.Admin.Multiplier, Economy.eventLabel(kind), Extra.clockText(left))
		end
	end
	-- your own 2x VP, 2x Gold and 2x event currency (the adminabuse code), on one chip: the ones
	-- running, and the soonest to end
	local since = os.clock() - Extra.profileAt
	local names, boostLeft = {}, 0
	for _, b in ipairs({ { prof.boostVP, "VP" }, { prof.boostGold, "Gold" }, { prof.boostCur, Economy.eventLabel("Cur") } }) do
		local left = (b[1] or 0) - since
		if left > 0 then
			table.insert(names, b[2])
			boostLeft = boostLeft > 0 and math.min(boostLeft, left) or left
		end
	end
	hm.boostChip.plate.Visible = boostLeft > 0
	if boostLeft > 0 then
		hm.boostChip.label.Text = string.format("Your %dx %s  %s", Config.Boosts.Multiplier, table.concat(names, ", "), Extra.clockText(boostLeft))
		hm.boostChip.plate.Size = UDim2.fromOffset(math.max(260, hm.boostChip.label.TextBounds.X + 36), 38)
	end
	local luckLeft = (prof.boostLuck or 0) - (os.clock() - Extra.profileAt)
	Extra.luckChip.plate.Visible = luckLeft > 0
	if luckLeft > 0 then
		-- with the event on too they stack: say the two together
		local _, _, _, _, eventMul, myMul = Extra.luckMult()
		Extra.luckChip.label.Text = string.format("Your %dx Luck  %s", math.max(myMul, 2) * eventMul, Extra.clockText(luckLeft))
	end
	local d = prof.daily
	hm.dailyDot.Visible = d ~= nil and (d.ready == true or (d.opensIn or 0) - (os.clock() - Extra.profileAt) <= 0)
	hm.adminBtn.Visible = prof.admin == true
end

-- The nav across the top and the profile chip at its right share the top row. Centred, the nav ran
-- into the right of the row on anything narrower than 16:9 and into Roblox's buttons on a square
-- or upright screen (the owner, 2026-10-25: "the top menu is way too crowded, and some buttons
-- overlap"), so where the centred row doesn't clear both, the nav packs up against the chip, the
-- chip narrows (to CHIP.MinW), then the buttons narrow (down to NAV_MIN_W) to fit right of
-- Roblox's buttons. With too little room even then (a phone held upright) the row drops under
-- Roblox's top bar.
-- (no new locals here: this file is at Lua's 200)
Extra.NAV = { W = 96, MinW = 70, Gap = 14, SideGap = 6, GroupGap = 24 }
function Extra.placeNav()
	local NAV_W, NAV_MIN_W, NAV_GAP, GROUP_GAP = Extra.NAV.W, Extra.NAV.MinW, Extra.NAV.Gap, Extra.NAV.GroupGap
	local bars = ui.navBars
	if not bars or #bars == 0 then
		return
	end
	local s = canvasScale.Scale
	local W = canvas.Size.X.Offset
	local right = W - M + 12
	local n1 = #MAIN_TABS
	local CH = Extra.CHIP
	local chipW = CH.W
	local GEAR_GAP = 10 -- between Settings and the chip
	local function width(left)
		return math.min(NAV_W, (right - left - chipW - GEAR_GAP - NAV_GAP * (n1 - 1) - GROUP_GAP) / (n1 + 1))
	end
	local left = math.max(M, GuiService.TopbarInset.Min.X / s + 8)
	local top = 18
	local w = width(left)
	if w < NAV_MIN_W then
		-- the chip gives up its room first (its name narrows), down to MinW
		chipW = math.max(CH.MinW, chipW - (NAV_MIN_W - w) * (n1 + 1))
		w = width(left)
	end
	Extra.navDropped = w < NAV_MIN_W
	if Extra.navDropped then
		top = math.max(18, GuiService:GetGuiInset().Y / s + 6)
		left = M
		chipW = CH.W
		w = width(M)
		if w < 56 then
			chipW = math.max(CH.MinW, chipW - (56 - w) * (n1 + 1))
			w = math.max(width(M), 56)
		end
	end
	local navW = n1 * w + NAV_GAP * (n1 - 1)
	local gearX = right - chipW - GEAR_GAP - w
	local navLeft = W / 2 + 30 - navW / 2
	if navLeft < left or navLeft + navW > gearX - GROUP_GAP then
		navLeft = math.max(left, gearX - GROUP_GAP - navW)
	end
	Extra.navLeft = navLeft
	Extra.navBottom = top + 74
	for _, b in ipairs(bars) do
		b.nav.AnchorPoint = Vector2.new(0, 0)
		b.nav.Position = UDim2.fromOffset(navLeft, top)
		b.nav.Size = UDim2.fromOffset(navW, 74)
		for _, c in ipairs(b.nav:GetChildren()) do
			if c:IsA("GuiButton") then
				c.Size = UDim2.fromOffset(w, 74)
			end
		end
		if b.chip then
			b.chip.root.Position = UDim2.new(1, -M + 12, 0, top)
			Extra.sizeChip(b.chip, chipW)
		end
		if b.gear then
			b.gear.Position = UDim2.fromOffset(gearX, top)
			b.gear.Size = UDim2.fromOffset(w, 74)
		end
	end
end

-- Home's profile sits under Roblox's own buttons at the top left, whatever size they are: the
-- menus ignore the GUI inset, so it starts GetGuiInset's height down (pixels, divided by the
-- canvas scale), and the left column follows it. When the name row still reaches the nav across
-- the top, the name stops short of it.
local function placeHome()
	local hm = ui.home
	if not hm then
		return
	end
	local inset = GuiService:GetGuiInset()
	local top = math.max(24, inset.Y / canvasScale.Scale + 12)
	if Extra.navDropped then
		top = Extra.navBottom + 12 -- (the nav row sits under Roblox's bar: placeNav)
	end
	hm.profile.Position = UDim2.fromOffset(M, top)
	hm.column.Position = UDim2.fromOffset(M, top + PILLS_H + 16)
	hm.extras.Position = UDim2.new(1, -M + 12, 0, (Extra.navBottom or NAV_BOTTOM) + 22)
	-- the row with Decorate and the Winter Pass sat under the event's card on a short screen, so phones
	-- couldn't open the Pass (2026-11-25): there it stands right of the left column
	if Extra.corner then
		local rowTop = canvas.Size.Y.Offset - M - 60 - 74
		local under = rowTop < top + PILLS_H + 16 + 546 + 6
		Extra.corner.Position = under and UDim2.new(0, M + 470 + 14, 1, -M - 14) or UDim2.new(0, M - 14, 1, -M - 60)
	end
end

-- A sub-screen's back button and title reach into the top bar on short screens: there they slide
-- right of Roblox's buttons (TopbarInset is the part of the bar those buttons leave free).
local function placeHeaders()
	local s = canvasScale.Scale
	local x = M
	if 64 * s < GuiService:GetGuiInset().Y then
		x = math.max(M, GuiService.TopbarInset.Min.X / s + 12)
	end
	for _, back in ipairs(ui.headers or {}) do
		back.Position = UDim2.fromOffset(x, 64)
	end
	-- the main screens' currencies (and a player page's back arrow) sit under Roblox's buttons
	-- (under the nav when it dropped under Roblox's bar)
	local top = math.max(24, GuiService:GetGuiInset().Y / s + 12)
	if Extra.navDropped then
		top = Extra.navBottom + 12
	end
	for _, strip in ipairs(ui.strips or {}) do
		strip.Position = UDim2.fromOffset(M, top)
	end
	-- the Players screen's teams panel and the Practice title under the AFK and Help pills (on a
	-- short window, such as Studio's 1445 x 793, the pills reach down past 110 and sat on them)
	local below = top + 40 + 12
	if Extra.teamsPanel then
		local y = math.max(110, below)
		Extra.teamsPanel.Position = UDim2.fromOffset(M, y)
		Extra.teamsPanel.Size = UDim2.new(0, 560, 1, -y - M - 132 - 16)
	end
	if Extra.practiceTitle then
		local y = math.max(112, below - 8)
		Extra.practiceTitle.Position = UDim2.fromOffset(M, y)
		Extra.practiceSub.Position = UDim2.fromOffset(M + 4, y + 64)
	end
	-- the player page's skin card under its currencies (it sat on them: the owner, "slight overlap
	-- move it down")
	if Extra.skinCard then
		Extra.skinCard.Position = UDim2.fromOffset(M, top + 56 + 14)
	end
	-- the Match screen's title under the currencies, and its cards under the title
	local ms = ui.matchScreen
	if ms then
		ms.back.Position = UDim2.fromOffset(M, top + 46)
		ms.row.Position = UDim2.fromOffset(0, top + 46 + 70)
	end
end

local FEATURED = {}
for _, c in ipairs(Roster) do
	-- (not an event's character: Jaja can't come from the Characters banner the card's Recruit
	-- opens, so it read "0% per recruit"; the event's own card and window feature him)
	if c.Tier == "S+" and not c.Limited and not c.Story then
		table.insert(FEATURED, c)
	end
end

local function myStandIn()
	if not State.match or not State.match.inMatch then
		return false
	end
	for _, team in ipairs(Config.TeamOrder) do
		for _, e in ipairs(State.roster(team)) do
			if e.standInFor == player.UserId then
				return true
			end
		end
	end
	return false
end

local function refreshHome(prof)
	local hm = ui.home
	local c = Roster.get(prof.char or player:GetAttribute("CharId")) or Roster.get(Roster.Starters[1])
	hm.sub.Text = string.format('Playing <font color="#%s"><b>%s</b></font>, %s %s', tierColor(c.Tier):ToHex(), Extra.myName(prof, c), c.Tier, string.lower(roleName(c.Role)))
	local have, total = ownedCount(prof, "Char")
	if prof.saving == false then
		-- (in Studio that's the experience's "Enable Studio Access to API Services" being off)
		hm.badge.Text = prof.studio and "Not saving: Studio's API access is off" or "Progress isn't being saved in this session"
	elseif prof.dev then
		hm.badge.Text = "Developer: everything unlocked"
	else
		hm.badge.Text = string.format("%d of %d players recruited", have, total)
	end
	-- every main screen's profile chip says the same as Home's
	for _, bar in ipairs(ui.navBars or {}) do
		if bar.chip and bar.chip.sub ~= hm.sub then
			bar.chip.sub.Text = hm.sub.Text
			bar.chip.badge.Text = hm.badge.Text
		end
	end
	local f = FEATURED[((hm.featured - 1) % math.max(1, #FEATURED)) + 1]
	if f then
		local def = f.Ability and Config.Abilities[f.Ability]
		hm.evName.Text = f.Name
		hm.evTierText.Text = f.Tier
		hm.evMark.Text = f.Tier
		Gui.tint(hm.evTier, tierColor(f.Tier))
		hm.evLine.Text = string.format("%s, %d cm. %s", roleName(f.Role), f.Height, def and def.Name or "")
		hm.evLine.TextColor3 = def and def.Color or Gui.WHITE
		hm.evBlurb.Text = Bios[f.Id] or (def and def.Blurb) or ""
		if hm.evStoryOf ~= f.Id then
			hm.evStoryOf = f.Id
			hm.evScroll.CanvasPosition = Vector2.zero -- a new face starts at the top of their story
		end
		local odds = 0
		for _, row in ipairs(Spins.table("Char")) do
			if row.item.Key == f.Id then
				odds = row.chance
			end
		end
		hm.evOdds.Text = string.format("%s per recruit%s", Extra.pct(odds), owns(prof, "Char", f.Id) and "\nRecruited" or "")
	end
	if (prof.freeSpins or 0) > 0 then
		hm.rSub.Text = string.format("%d free recruit%s", prof.freeSpins, prof.freeSpins == 1 and "" or "s")
	else
		hm.rSub.Text = prof.dev and "Free for developers" or string.format("x1  %d VP", SP.Costs[1])
	end
	-- career counters (below the tutorial card while it's there)
	local rec = prof.record or {}
	local ct = hm.counters
	ct.streak.value.Text = tostring(prof.winStreak or 0)
	ct.streak.value.TextColor3 = (prof.winStreak or 0) >= 2 and Gui.GOLD or Gui.WHITE
	ct.streak.sub.Text = string.format("best %d", prof.bestStreak or 0)
	ct.wins.value.Text = Gui.num(rec.wins or 0)
	ct.wins.sub.Text = string.format("of %s", Gui.num(rec.matches or 0))
	ct.kills.value.Text = Gui.num(rec.kills or 0)
	ct.aces.value.Text = Gui.num(rec.aces or 0)
	ct.blocks.value.Text = Gui.num(rec.blocks or 0)
	-- the tutorial card
	local tut = prof.tutorial
	hm.tut.Visible = tut ~= nil and not tut.done
	if tut and not tut.done then
		local vp, gold, spins = Tutorial.reward()
		local _, n, total = Tutorial.progress(tut.steps)
		hm.tutLine.Text = string.format('Four quick drills: spike, block, serve, dig. Reward: <font color="#FFD35A"><b>%d VP, %s Gold and %d free recruits</b></font>', vp, Gui.num(gold), spins)
		hm.tutProgress.Text = n > 0 and string.format("%d of %d done", n, total) or ""
		hm.tutGoLabel.Text = n > 0 and "Continue tutorial" or "Start tutorial"
	end
	-- Match button: your lobby's state
	local mine = lobbies.mine
	if mine then
		local states = { Open = "In lobby", Queued = "Waiting for the court", Teleporting = "Heading to your server", Arriving = "Waiting for players", Playing = "In a match" }
		hm.matchSub.Text = string.format("%s  %d/%d", states[mine.state] or "In lobby", mine.count, mine.capacity)
	else
		hm.matchSub.Text = "Quick Match or lobbies"
	end
	hm.rejoin.Visible = myStandIn()
	Extra.refreshHome(prof)
end

------------------------------------------------------------------------------------------
-- Help
------------------------------------------------------------------------------------------

-- How to play: one row per action, its keys drawn as keycaps, and what it does.
local HELP_ROWS = {
	{ "Move", { "A", "D" }, "Or the arrow keys. You only ever move along the court." },
	{ "Spike", { "Space", "Z" }, "On the ground your jump (Double approach in Settings: tap once to start your approach, again to jump), in the air the spike. J and left click too." },
	{ "Receive", { "S", "K" }, "Press a little before the ball arrives: early is perfect. Right click works too." },
	{ "Slide / feint", { "C", "Shift" }, "On the ground a diving receive that costs far less stamina, in the air a roll shot." },
	{ "Block", { "W" }, "Hold near the net, then let go to jump. Longer holds jump higher." },
	{ "Set", { "E", "V" }, "Hold toward the net for a quick, away for a back set, nothing for an open set." },
	{ "Serve", { "F", "X" }, "F serves underhand and always goes in. Tap X to serve overhand, hold X to toss for a jump serve." },
	{ "Ability", { "Q" }, "Fires every active ability you have that's ready, your character's and your ability cards'. The rest work on their own." },
	{ "Timeout", { "T" }, "At the next dead ball: refills stamina, opens the rotation and lets you change character. Press again before then to call it off." },
}
-- the same on a controller (shown instead while one is in use), and how the menus work on it
local PAD_HELP_ROWS = {
	{ "Move", { "LS" }, "The left stick. You only ever move along the court." },
	{ "Spike", { "A", "R2" }, "On the ground your run-up jump, in the air the spike." },
	{ "Receive", { "B" }, "Press a little before the ball arrives: early is perfect." },
	{ "Slide / feint", { "RB" }, "On the ground a diving receive that costs far less stamina, in the air a roll shot." },
	{ "Block", { "Y" }, "Hold near the net, then let go to jump. Longer holds jump higher." },
	{ "Set", { "LB" }, "Stick toward the net for a quick, away for a back set. As the setter, aim with the right stick." },
	{ "Serve", { "X", "D-Up" }, "Tap X to serve overhand, hold X to toss for a jump serve. D-pad up serves underhand and always goes in." },
	{ "Ability", { "L2" }, "Fires every active ability you have that's ready, your ability cards' too. D-pad left and right fire your AI teammates'." },
	{ "Timeout", { "Select" }, "At the next dead ball: refills stamina, opens the rotation. D-pad down opens Settings and Forfeit." },
	{ "Menus", { "A", "B" }, "D-pad or left stick moves the yellow outline, A presses, B goes back. LB and RB switch tabs." },
}

local function buildHelp()
	local m = modal("Help", "How to play", 960, 660, true)
	-- the rows: an action, its keys (or buttons) as caps, and what it does
	local function rowsList(rowsDef, rowH)
	local list = make("Frame", { Position = UDim2.fromOffset(24, 96), Size = UDim2.new(1, -48, 0, #rowsDef * (rowH + 6)), BackgroundTransparency = 1, ZIndex = 21 }, m.panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	for i, row in ipairs(rowsDef) do
		local r = make("Frame", { Size = UDim2.new(1, 0, 0, rowH), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 21 }, list)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		Gui.label(r, { Text = row[1], display = true, TextSize = 22, Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(150, 46), ZIndex = 22 })
		local keys = make("Frame", { Position = UDim2.fromOffset(166, 8), Size = UDim2.fromOffset(150, 30), BackgroundTransparency = 1, ZIndex = 22 }, r)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, keys)
		for j, k in ipairs(row[2]) do
			local cap = make("Frame", { Size = UDim2.fromOffset(#k > 1 and 58 or 34, 30), BackgroundColor3 = Gui.CHALK, BorderSizePixel = 0, LayoutOrder = j, ZIndex = 22 }, keys)
			make("UICorner", { CornerRadius = UDim.new(0, 5) }, cap)
			make("UIStroke", { Color = Color3.fromRGB(150, 156, 172), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, cap)
			Gui.label(cap, { Text = k, display = true, weight = Enum.FontWeight.Heavy, TextSize = 18, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
		end
		Gui.label(r, { Text = row[3], TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(320, 0), Size = UDim2.new(1, -332, 1, 0), ZIndex = 22 })
	end
	return list
	end
	local keysList = rowsList(HELP_ROWS, 46)
	local padList = rowsList(PAD_HELP_ROWS, 42)
	-- the controller's rows while one is in use (and the moment one is picked up)
	local function showDevice()
		local onPad = mods.PadNav.usingPad()
		keysList.Visible = not onPad
		padList.Visible = onPad
	end
	m.root:GetPropertyChangedSignal("Visible"):Connect(showDevice)
	mods.PadNav.changed.Event:Connect(showDevice)
	showDevice()
	Gui.label(m.panel, {
		Text = "Recruit players with V Points, then spend Gold on their stats in Players. Every character's stats grow to its own ceiling: higher ranks cost more and go higher.",
		TextSize = 16,
		TextColor3 = Gui.CHALK,
		TextWrapped = true,
		Position = UDim2.new(0, 26, 1, -64),
		Size = UDim2.new(1, -52, 0, 44),
		ZIndex = 21,
	})
	ui.help = m
end

------------------------------------------------------------------------------------------
-- Recruit
------------------------------------------------------------------------------------------

local PLAYER_BANNERS = { "Char" }
local COSMETIC_BANNERS = { "Style", "Color", "Trail", "Jump", "Effect", "Pose", "Ball" }
-- each banner's card stock (a flat colour under halftone and a gloss streak) and its icon
local BANNER_ART = {
	Char = { color = Color3.fromRGB(214, 138, 40), icon = "IconPlayers" },
	Style = { color = Color3.fromRGB(58, 108, 214), icon = "IconJump" },
	Color = { color = Color3.fromRGB(164, 70, 196), icon = "IconStar" },
	Trail = { color = Color3.fromRGB(28, 150, 164), icon = "IconSpeed" },
	Jump = { color = Color3.fromRGB(226, 104, 34), icon = "IconJump" },
	Effect = { color = Color3.fromRGB(206, 62, 62), icon = "IconAttack" },
	Pose = { color = Color3.fromRGB(58, 156, 88), icon = "IconRanks" },
	Ball = { color = Color3.fromRGB(224, 176, 30), icon = "IconStar" },
}

-- Recruit, laid out like The Spike's: the Player / Cosmetic toggle and the banners down the left,
-- the banner's big title, description, odds and tools in the middle over the gym, and Recruit x1
-- (a chalk panel) and x10 (signal yellow) bottom right, each with its cost in a dark pill.
local function buildRecruit()
	local p = page("recruit")
	header(p, "Recruit Player")

	local left = make("Frame", { Name = "Banners", Position = UDim2.fromOffset(M, 136), Size = UDim2.fromOffset(330, 620), BackgroundTransparency = 1 }, p)
	local _, setTab = segmented(left, { { key = "Player", text = "Player" }, { key = "Cosmetic", text = "Cosmetic" } }, { Name = "Tabs", Size = UDim2.new(1, 0, 0, 50) }, function(key)
		recruitTab = key
		banner = key == "Player" and "Char" or "Style"
		MenuController.refresh()
	end)
	local list = make("Frame", { Name = "List", Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 1, -64), BackgroundTransparency = 1 }, left)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local rows = {}
	for i, kind in ipairs(SP.Order) do
		local art = BANNER_ART[kind]
		local b = make("TextButton", { Name = kind, Size = UDim2.new(1, 0, 0, 100), BackgroundColor3 = art.color:Lerp(Color3.new(0, 0, 0), 0.3), BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = i, ClipsDescendants = true }, list)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		Gui.halftone(b, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.75, 1), ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.72 })
		make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.62, 0.5), Size = UDim2.new(0, 46, 2, 0), Rotation = 28, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.88, BorderSizePixel = 0 }, b)
		Gui.iconImage(b, art.icon, 66, Color3.new(1, 1, 1), { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), ImageTransparency = 0.45 })
		Gui.label(b, { Text = bannerName(kind), display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, TextStrokeTransparency = 0.45, Position = UDim2.fromOffset(16, 16), Size = UDim2.new(1, -100, 0, 34) })
		local owned = Gui.label(b, { Text = "", TextSize = 15, weight = Enum.FontWeight.Medium, TextStrokeTransparency = 0.55, Position = UDim2.fromOffset(18, 58), Size = UDim2.new(1, -100, 0, 18) })
		local dim = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, b)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, dim)
		local edge = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 3, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		b.MouseEnter:Connect(function()
			if banner ~= kind then
				dim.BackgroundTransparency = 0.25
				if Gui.onHover then
					Gui.onHover()
				end
			end
		end)
		b.MouseLeave:Connect(function()
			dim.BackgroundTransparency = banner == kind and 1 or 0.45
		end)
		onClick(b, function()
			banner = kind
			MenuController.refresh()
		end)
		rows[kind] = { button = b, edge = edge, dim = dim, owned = owned }
	end
	-- Breakthrough (the owner: "make a breakthrough tab around here"): under the Player banners, the
	-- fragments you hold; it opens Fragments (sell them, or go spend them in Players)
	local btCard = make("TextButton", { Name = "Breakthrough", Size = UDim2.new(1, 0, 0, 100), BackgroundColor3 = Color3.fromRGB(96, 24, 40), BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = 100, ClipsDescendants = true }, list)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, btCard)
	Gui.halftone(btCard, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.75, 1), ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.72 })
	make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.62, 0.5), Size = UDim2.new(0, 46, 2, 0), Rotation = 28, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.88, BorderSizePixel = 0 }, btCard)
	Gui.iconImage(btCard, "IconStar", 62, Color3.new(1, 1, 1), { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), ImageTransparency = 0.45 })
	Gui.label(btCard, { Text = "Breakthrough", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, TextStrokeTransparency = 0.45, Position = UDim2.fromOffset(16, 16), Size = UDim2.new(1, -100, 0, 34) })
	local btHave = Gui.label(btCard, { Text = "", TextSize = 15, weight = Enum.FontWeight.Medium, TextStrokeTransparency = 0.55, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(18, 58), Size = UDim2.new(1, -100, 0, 18) })
	make("UIStroke", { Color = Gui.SIGNAL, Thickness = 2, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btCard)
	btCard.MouseEnter:Connect(function()
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	onClick(btCard, function()
		Extra.openFragments()
	end)
	Extra.recruitBreak = { button = btCard, have = btHave }

	-- centre: the banner's title, description, odds and tools
	local info = make("Frame", { Name = "Info", Position = UDim2.fromOffset(M + 366, 146), Size = UDim2.fromOffset(660, 440), BackgroundTransparency = 1 }, p)
	local title = Gui.label(info, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 80, TextStrokeTransparency = 0.45, Size = UDim2.new(1, 0, 0, 86) })
	Gui.plate(info, { Size = UDim2.fromOffset(100, 7), Position = UDim2.fromOffset(6, 90) }, Gui.SIGNAL)
	local desc = Gui.label(info, { Text = "", TextSize = 20, weight = Enum.FontWeight.Medium, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextStrokeTransparency = 0.55, Size = UDim2.new(1, 0, 0, 56), Position = UDim2.fromOffset(4, 110) })
	local odds = Gui.label(info, { Text = "", TextSize = 18, weight = Enum.FontWeight.Medium, RichText = true, TextWrapped = true, TextStrokeTransparency = 0.55, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(4, 172) })
	local tableBtn = hairButton(info, { Name = "Odds", Size = UDim2.fromOffset(220, 48), Position = UDim2.fromOffset(0, 210) }, "Probability Table", 21)
	onClick(tableBtn, function()
		MenuController.openTable(banner)
	end)
	local autoBtn, autoL = hairButton(info, { Name = "Auto", Size = UDim2.fromOffset(310, 48), Position = UDim2.fromOffset(232, 210) }, "", 21)
	onClick(autoBtn, function()
		if profile().autoRolling then
			Net.get("Profile"):FireServer("stop")
		else
			Net.get("Profile"):FireServer("autoroll", banner)
		end
	end)
	Gui.label(info, { Text = "Auto-sell new pulls on this banner", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, TextStrokeTransparency = 0.6, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(4, 272) })
	local sells = {}
	for i, r in ipairs(SP.AutoSellable) do
		local b, l = hairButton(info, { Name = "Sell" .. r, Size = UDim2.fromOffset(160, 42), Position = UDim2.fromOffset((i - 1) * 170, 298) }, "", 19)
		onClick(b, function()
			local on = Spins.autoSells(profile().autoSell, banner, r)
			Net.get("Profile"):FireServer("autosell", r, not on, banner)
		end)
		sells[r] = { button = b, label = l }
	end
	-- Skip S and Skip S- (the owner, 2026-10-30: "add a skip s and s- recruit feature", then "make s-
	-- and s toggle seperate"): with one on, a character of that tier opens like the rest of the
	-- recruit, no cinematic, quote or card; an S+ always stops it
	local skipCap = Gui.label(info, { Text = "Skip the reveal of new pulls", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, TextStrokeTransparency = 0.6, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(4, 350) })
	local skips = {}
	for i, tier in ipairs({ "S-", "S" }) do
		local key = tier == "S" and "skipS" or "skipSMinus"
		local b, l = hairButton(info, { Name = "Skip" .. (tier == "S" and "S" or "SMinus"), Size = UDim2.fromOffset(160, 42), Position = UDim2.fromOffset((i - 1) * 170, 376) }, "", 19)
		onClick(b, function()
			State.setSetting(key, not State.settings[key])
			MenuController.refresh()
		end)
		skips[i] = { button = b, label = l, tier = tier, key = key }
	end
	local status = Gui.label(info, { Text = "", TextSize = 17, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL_HOT, TextWrapped = true, TextStrokeTransparency = 0.5, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(4, 426) })


	-- bottom right: Recruit x1 and x10
	local function costPill(parent)
		local pill = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(176, 36), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 3 }, parent)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, pill)
		local icon = Gui.icon.vp(pill, 26)
		icon.Position = UDim2.fromOffset(6, 5)
		return Gui.label(pill, { Text = "", display = true, TextSize = 22, Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -42, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 })
	end
	local x10, x10Plate = Gui.plateButton(p, { Name = "Recruit10", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M, 1, -M), Size = UDim2.fromOffset(310, 118) }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	Gui.label(x10, { Text = "Recruit x10", display = true, weight = Enum.FontWeight.Heavy, TextSize = 36, TextColor3 = Gui.LINE, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 42), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	local x10Cost = costPill(x10)
	local x1 = make("TextButton", { Name = "Recruit1", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M - 326, 1, -M), Size = UDim2.fromOffset(256, 118), BackgroundColor3 = Color3.fromRGB(226, 230, 238), BorderSizePixel = 0, Text = "", AutoButtonColor = false }, p)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, x1)
	local x1Scale = make("UIScale", { Scale = 1 }, x1)
	x1.MouseEnter:Connect(function()
		x1.BackgroundColor3 = Color3.fromRGB(246, 248, 252)
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	x1.MouseLeave:Connect(function()
		x1.BackgroundColor3 = Color3.fromRGB(226, 230, 238)
		x1Scale.Scale = 1
	end)
	x1.MouseButton1Down:Connect(function()
		x1Scale.Scale = 0.97
	end)
	x1.MouseButton1Up:Connect(function()
		x1Scale.Scale = 1
	end)
	Gui.label(x1, { Text = "Recruit x1", display = true, weight = Enum.FontWeight.Heavy, TextSize = 34, TextColor3 = Gui.LINE, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 42), TextXAlignment = Enum.TextXAlignment.Center })
	local x1Cost = costPill(x1)
	local freeTag = Gui.plate(p, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M - 330, 1, -M - 124), Size = UDim2.fromOffset(130, 30), Visible = false }, Gui.ALERT)
	local freeL = Gui.label(freeTag, { Text = "", display = true, TextSize = 18, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	local lastSpin = 0
	local function spin(n, lucky)
		if os.clock() - lastSpin < 0.6 or seqActive then
			return
		end
		lastSpin = os.clock()
		sendProfile("spin", banner, n, lucky and "lucky" or nil)
	end
	Gui.pressSound(x1, "UIConfirm")
	Gui.pressSound(x10, "UIConfirm")
	x1.MouseButton1Click:Connect(function()
		spin(1)
	end)
	x10.MouseButton1Click:Connect(function()
		spin(10)
	end)


	-- lucky spins (the owner: "like volleyball legends with enhanced rates"): a gold strip over the
	-- recruit buttons. Each button spends lucky spins, or buys the pack with that many (Robux);
	-- they also come from codes, daily rewards and gifts. Odds opens their table, Gift sends a pack.
	local lucky = Gui.card(p, { Name = "Lucky", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M, 1, -M - 172), Size = UDim2.fromOffset(582, 110), ClipsDescendants = true }, Color3.fromRGB(120, 88, 14))
	Gui.halftone(lucky, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.93 })
	Gui.label(lucky, { Text = "Lucky spins", display = true, weight = Enum.FontWeight.Heavy, TextSize = 28, TextStrokeTransparency = 0.6, Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(250, 32) })
	local luckyHave = Gui.label(lucky, { Text = "", display = true, TextSize = 19, TextColor3 = Gui.GOLD_LIGHT, TextStrokeTransparency = 0.6, Position = UDim2.fromOffset(16, 42), Size = UDim2.fromOffset(250, 22) })
	local luckyOdds = Gui.label(lucky, { Text = "", TextSize = 14, weight = Enum.FontWeight.Medium, RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextStrokeTransparency = 0.6, Position = UDim2.fromOffset(16, 68), Size = UDim2.fromOffset(256, 36) })
	local luckyButtons = {}
	for i, n in ipairs({ 1, 10 }) do
		local x = 282 + (i - 1) * 150
		local b = Gui.plateButton(lucky, { Position = UDim2.fromOffset(x, 10), Size = UDim2.fromOffset(140, 58) }, Gui.GOLD, Gui.GOLD_LIGHT)
		b:SetAttribute("Sound", "UIConfirm")
		Gui.label(b, { Text = "Lucky x" .. n, display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, TextColor3 = Gui.LINE, Position = UDim2.fromOffset(0, 5), Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		local sub = Gui.label(b, { Text = "", display = true, TextSize = 16, TextColor3 = Gui.LINE, Position = UDim2.fromOffset(0, 31), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		-- the pack with exactly that many (Config.Lucky.Packs)
		local packIndex = nil
		for j, pk in ipairs(Config.Lucky.Packs) do
			if pk.Lucky == n then
				packIndex = j
			end
		end
		onClick(b, function()
			local prof = profile()
			if prof.dev or (prof.lucky or 0) >= n then
				spin(n, true)
				return
			end
			-- not enough: buy the pack with that many
			local pack = packIndex and Config.Lucky.Packs[packIndex]
			if pack and pack.Id ~= 0 then
				pcall(function()
					MarketplaceService:PromptProductPurchase(player, pack.Id)
				end)
			elseif pack and prof.studio then
				Net.get("Profile"):FireServer("buy", packIndex, "Lucky")
			else
				toast("Lucky spins go on sale soon.")
			end
		end)
		luckyButtons[i] = { button = b, sub = sub, n = n, packIndex = packIndex }
	end
	-- pity (Config.Spins.Pity), on the Characters banner: how far along each is, and the S+ every
	-- lucky pity gives you
	local pityCard = Gui.card(p, { Name = "Pity", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M, 1, -M - 290), Size = UDim2.fromOffset(582, 62) }, Color3.fromRGB(70, 20, 70))
	local pityL = Gui.label(pityCard, { Text = "", display = true, TextSize = 17, RichText = true, TextWrapped = true, TextScaled = true, TextStrokeTransparency = 0.6, Position = UDim2.fromOffset(16, 4), Size = UDim2.new(1, -170, 1, -8) })
	make("UITextSizeConstraint", { MaxTextSize = 17 }, pityL) -- (the first S+ pity's longer line shrinks to fit)
	local pityBtn = hairButton(pityCard, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(140, 32) }, "Pick S+", 15)
	onClick(pityBtn, function()
		MenuController.openPityPick()
	end)
	local oddsL = hairButton(lucky, { Position = UDim2.fromOffset(282, 74), Size = UDim2.fromOffset(140, 28) }, "Lucky odds", 15)
	onClick(oddsL, function()
		MenuController.openTable(banner, true)
	end)
	local moreL = hairButton(lucky, { Position = UDim2.fromOffset(432, 74), Size = UDim2.fromOffset(140, 28) }, "More lucky spins", 15)
	onClick(moreL, function()
		Extra.shopTab = "Lucky"
		MenuController.go("shop")
	end)
	for i, pack in ipairs(Config.Lucky.Packs) do
		if pack.Id ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(pack.Id, Enum.InfoType.Product)
				end)
				if ok and info and info.PriceInRobux then
					packPrices.Lucky[i] = info.PriceInRobux
					MenuController.refresh()
				end
			end)
		end
	end

	ui.recruit = { setTab = setTab, rows = rows, title = title, desc = desc, odds = odds, autoL = autoL, sells = sells, status = status, x1 = x1, x10 = x10, x1Cost = x1Cost, x10Cost = x10Cost, x10Plate = x10Plate, freeTag = freeTag, freeL = freeL, luckyHave = luckyHave, luckyOdds = luckyOdds, luckyButtons = luckyButtons, pityCard = pityCard, pityL = pityL, skipCap = skipCap, skips = skips }
end

local function refreshRecruit(prof)
	local R = ui.recruit
	R.setTab(recruitTab)
	local visible = recruitTab == "Player" and PLAYER_BANNERS or COSMETIC_BANNERS
	local show = {}
	for _, k in ipairs(visible) do
		show[k] = true
	end
	if not show[banner] then
		banner = visible[1]
	end
	if Extra.recruitBreak then
		Extra.recruitBreak.button.Visible = recruitTab == "Player"
		local n = 0
		for _, v in pairs(prof.fragments or {}) do
			n = n + v
		end
		Extra.recruitBreak.have.Text = n > 0 and string.format("%d fragment%s to spend or sell", n, n == 1 and "" or "s") or "Duplicates become fragments"
	end
	for kind, row in pairs(R.rows) do
		row.button.Visible = show[kind] == true
		local on = kind == banner
		row.edge.Transparency = on and 0 or 1
		row.dim.BackgroundTransparency = on and 1 or 0.45
		local have, total = ownedCount(prof, kind)
		row.owned.Text = string.format("%d of %d unlocked", have, total)
	end
	R.title.Text = bannerName(banner)
	R.desc.Text = banner == "Char" and "Recruit named players: each has a role, a height, stat ceilings and (S and S+) an ability. Upgrade them with Gold in Players." or SP.Banners[banner].Blurb
	local o = Spins.odds(banner, Extra.recruitWeights(banner))
	local parts = {}
	-- 2x Luck in front, and when your own and the event's are both on, that they stack
	local mult, event, mine, pass, eventMul, myMul = Extra.luckMult()
	if banner == "Char" and mult > 1 then
		local whys = {}
		if mine then
			table.insert(whys, string.format("your %dx", myMul))
		end
		if event then
			table.insert(whys, string.format("the event's %dx", eventMul))
		end
		if pass then
			table.insert(whys, "Lucky pass")
		end
		table.insert(parts, string.format('<font color="#BE6EFF"><b>%sx Luck</b> (%s)</font>', tostring(mult), table.concat(whys, " + ")))
	end
	for _, r in ipairs(Config.Rarity.Order) do
		if o[r] > 0 then
			table.insert(parts, string.format('<font color="#%s">%s %s</font>', Spins.rarityColor(r):ToHex(), r, Extra.pct(o[r])))
		end
	end
	R.odds.Text = table.concat(parts, (banner == "Char" and mult > 1) and "   " or "     ")
	if prof.autoRolling then
		local n = prof.reveal and prof.reveal.auto or 0
		R.autoL.Text = string.format("Stop auto-roll (%d)", n)
		R.autoL.TextColor3 = Color3.fromRGB(255, 120, 130)
	else
		R.autoL.Text = "Auto-roll until " .. SP.AutoRollTarget
		R.autoL.TextColor3 = Config.Rarity.Colors.Legendary
	end
	for r, s in pairs(R.sells) do
		local on = Spins.autoSells(prof.autoSell, banner, r)
		s.label.Text = string.format("%s: %s", r, on and "on" or "off")
		s.label.TextColor3 = on and Spins.rarityColor(r) or Gui.DIM
	end
	R.skipCap.Visible = banner == "Char"
	for _, s in ipairs(R.skips) do
		local on = State.settings[s.key] == true
		s.button.Visible = banner == "Char"
		s.label.Text = string.format("Skip %s: %s", s.tier, on and "on" or "off")
		s.label.TextColor3 = on and Config.TierColors[s.tier] or Gui.DIM
	end
	local free = prof.dev == true
	local freeSpins = prof.freeSpins or 0
	R.x1Cost.Text = (free and "Free") or (freeSpins > 0 and "Free") or Gui.num(SP.Costs[1])
	R.x10Cost.Text = free and "Free" or Gui.num(SP.Costs[10])
	R.freeTag.Visible = freeSpins > 0
	R.freeL.Text = string.format("%d free", freeSpins)
	R.x1.BackgroundTransparency = (free or freeSpins > 0 or (prof.vp or 0) >= SP.Costs[1]) and 0 or 0.45
	Gui.fade(R.x10Plate, (free or (prof.vp or 0) >= SP.Costs[10]) and 0 or 0.45)
	-- lucky spins: how many, their odds on this banner, and each button's use or price
	local have = prof.lucky or 0
	R.luckyHave.Text = free and "Free for developers" or string.format("You have %d", have)
	local lo = Spins.odds(banner, Extra.luckyWeights(banner))
	local lparts = {}
	for _, r in ipairs(Config.Rarity.Order) do
		if lo[r] > 0 then
			table.insert(lparts, string.format('<font color="#%s">%s %s%%</font>', Spins.rarityColor(r):ToHex(), r, string.format(lo[r] >= 0.1 and "%.0f" or "%.1f", lo[r] * 100)))
		end
	end
	R.luckyOdds.Text = table.concat(lparts, "  ")
	-- pity: recruits until a random S tier, lucky spins until an S+ (and which)
	R.pityCard.Visible = banner == "Char"
	local pity = prof.pity or {}
	local PT = Config.Spins.Pity
	local pick = pity.pick and Roster.get(pity.pick)
	local nextLucky = pick and pick.Name or "a random one: pick yours"
	local gold, red = Spins.rarityColor("Legendary"):ToHex(), Spins.rarityColor("Mythic"):ToHex()
	-- the S+ pity gives your pick too, and your first comes sooner (2026-12-02: shown loud, struck-out
	-- old number and all, until you've had an S+)
	local topEvery = Spins.topEvery(pity)
	local topText = string.format('<font color="#%s">%d/%d</font>', red, pity.top or 0, topEvery)
	if topEvery < PT.Top.Every then
		topText = string.format('<font color="#%s"><s>%d</s></font> %s <font color="#%s">FIRST S+: %d OFF</font>', Gui.DIM:ToHex(), PT.Top.Every, topText, Gui.GOLD:ToHex(), PT.Top.Every - topEvery)
	end
	R.pityL.Text = string.format('S tier <font color="#%s">%d/%d</font>   S+ %s (%s)\nLucky pity: S+ <font color="#%s">%d/%d</font> (%s)',
		gold, pity.normal or 0, PT.Normal.Every, topText, nextLucky, red, pity.lucky or 0, PT.Lucky.Every, nextLucky)
	if ui.pityPick and ui.pityPick.modal.root.Visible then
		Extra.refreshPityPick(prof)
	end
	for _, lb in ipairs(R.luckyButtons) do
		local pack = lb.packIndex and Config.Lucky.Packs[lb.packIndex]
		if free or have >= lb.n then
			lb.sub.Text = "Use " .. lb.n
		elseif pack and pack.Id ~= 0 then
			lb.sub.Text = packPrices.Lucky[lb.packIndex] and ("R$ " .. packPrices.Lucky[lb.packIndex]) or "..."
		else
			lb.sub.Text = prof.studio and "Free in Studio" or "Soon"
		end
	end
end

------------------------------------------------------------------------------------------
-- Probability table
------------------------------------------------------------------------------------------

-- The lucky pity pick (Config.Spins.Pity): the S+ characters, and the one every lucky pity gives
-- you (a random S+ until you pick).
function Extra.buildPityPick()
	local pool = Spins.pityPool("Lucky")
	local cols = math.min(math.max(#pool, 1), 3)
	local rowsN = math.ceil(math.max(#pool, 1) / cols)
	local m = modal("PityPick", "Your S+ pick", 120 + cols * 250, 240 + rowsN * 150, true)
	local sub = Gui.label(m.panel, { Text = "", TextSize = 17, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -56, 0, 48), Position = UDim2.fromOffset(28, 84), ZIndex = 21 })
	local cards = {}
	for i, key in ipairs(pool) do
		local c = Roster.get(key)
		local x = 40 + ((i - 1) % cols) * 250
		local y = 150 + math.floor((i - 1) / cols) * 150
		local b = make("TextButton", { Name = key, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(230, 130), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.15, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 22 }, m.panel)
		local edge = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 3, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		Gui.label(b, { Text = c.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextColor3 = tierColor(c.Tier), Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 36), ZIndex = 23 })
		local ab = c.Ability and Config.Abilities[c.Ability]
		Gui.label(b, { Text = c.Tier .. "  " .. roleName(c.Role) .. (ab and ("  /  " .. ab.Name) or ""), TextSize = 15, TextColor3 = Gui.CHALK, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(14, 50), Size = UDim2.new(1, -28, 0, 20), ZIndex = 23 })
		local state = Gui.label(b, { Text = "", display = true, TextSize = 18, Position = UDim2.fromOffset(14, 92), Size = UDim2.new(1, -28, 0, 24), ZIndex = 23 })
		onClick(b, function()
			sendProfile("pityPick", key)
		end)
		cards[key] = { edge = edge, state = state }
	end
	ui.pityPick = { modal = m, sub = sub, cards = cards }
end

function Extra.refreshPityPick(prof)
	local PP = ui.pityPick
	if not PP then
		return
	end
	local pity = prof.pity or {}
	local pickName = pity.pick and Roster.get(pity.pick) and Roster.get(pity.pick).Name
	PP.sub.Text = pickName and ("Every S+ pity and every lucky pity gives your pick. Picked: " .. pickName .. ".") or "Every S+ pity and every lucky pity gives your pick. Pick one below (until then it's a random S+)."
	for key, c in pairs(PP.cards) do
		local picked = pity.pick == key
		c.edge.Transparency = picked and 0 or 1
		c.state.Text = picked and "YOUR PICK" or (prof.owned and prof.owned.Char and prof.owned.Char[key] and "Owned: pick" or "Pick")
		c.state.TextColor3 = picked and Gui.SIGNAL or Gui.DIM
	end
end

-- The selection ticket's pick (Config.Retired: compensation for a retired character): every
-- character of the ticket's tier, the ones you have marked; pick one you don't. Home opens it by
-- itself while you hold a ticket.
function Extra.buildTicketPick()
	local pool = {}
	for _, c in ipairs(Roster) do
		if c.Tier == Config.Retired.TicketTier then
			table.insert(pool, c)
		end
	end
	table.sort(pool, function(x, y)
		if x.Role ~= y.Role then
			return x.Role < y.Role
		end
		return x.Name < y.Name
	end)
	local cols = 4
	local rowsN = math.ceil(math.max(#pool, 1) / cols)
	local m = modal("TicketPick", "S-tier selection ticket", 120 + cols * 230, 230 + rowsN * 120, true)
	local sub = Gui.label(m.panel, { Text = "", TextSize = 17, TextColor3 = Gui.SIGNAL, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -56, 0, 48), Position = UDim2.fromOffset(28, 84), ZIndex = 21 })
	local cards = {}
	for i, c in ipairs(pool) do
		local x = 40 + ((i - 1) % cols) * 230
		local y = 145 + math.floor((i - 1) / cols) * 120
		local b = make("TextButton", { Name = c.Id, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(214, 108), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.15, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 22 }, m.panel)
		make("UIStroke", { Color = tierColor(c.Tier), Thickness = 2, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		Gui.label(b, { Text = c.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 28, TextColor3 = tierColor(c.Tier), Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 32), ZIndex = 23 })
		local ab = c.Ability and Config.Abilities[c.Ability]
		Gui.label(b, { Text = roleName(c.Role) .. (ab and ("  /  " .. ab.Name) or ""), TextSize = 14, TextColor3 = Gui.CHALK, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(12, 44), Size = UDim2.new(1, -24, 0, 18), ZIndex = 23 })
		local state = Gui.label(b, { Text = "", display = true, TextSize = 17, Position = UDim2.fromOffset(12, 74), Size = UDim2.new(1, -24, 0, 22), ZIndex = 23 })
		onClick(b, function()
			if owns(profile(), "Char", c.Id) then
				toast("You already have " .. c.Name .. ". Pick someone new.")
				return
			end
			sendProfile("sTicket", c.Id)
		end)
		cards[c.Id] = { button = b, state = state }
	end
	ui.ticketPick = { modal = m, sub = sub, cards = cards }
end

function Extra.refreshTicketPick(prof)
	local TP = ui.ticketPick
	if not TP then
		return
	end
	local n = prof.sTickets or 0
	TP.sub.Text = n > 0 and string.format("A character you owned shared an ability with another and was retired. Thanks for playing: pick any S-tier character you don't have yet (%d ticket%s).", n, n == 1 and "" or "s") or "No tickets left. Enjoy your new player!"
	for id, c in pairs(TP.cards) do
		local have = owns(prof, "Char", id)
		c.state.Text = have and "Owned" or (n > 0 and "Pick" or "")
		c.state.TextColor3 = have and Gui.DIM or Gui.SIGNAL
		c.button.BackgroundTransparency = have and 0.55 or 0.15
	end
end

function MenuController.openPityPick()
	if ui.pityPick then
		Extra.refreshPityPick(profile())
		ui.pityPick.modal.root.Visible = true
	end
end

-- How to play (the owner: "introduce all the controls in the tutorial, and also let them know
-- they can change them at any time in the settings... force new players in to the tutorial"):
-- every control on this device (a keyboard's with your own keys), and Start the tutorial. It
-- opens before every tutorial; a new player (no tutorial finished, no match played, not a
-- developer) gets it by itself, short, and the match modes offer it until it's closed once.
function Extra.mustTutorial(prof)
	prof = prof or profile()
	if RunService:IsStudio() and workspace:GetAttribute("ForceNew") == true then
		return Extra.howToClosed ~= true -- (tests: see it as a new player does)
	end
	return prof.tutorial ~= nil and prof.tutorial.done ~= true and not prof.dev and ((prof.record and prof.record.matches) or 0) == 0
end

function Extra.buildHowTo()
	local m = modal("HowTo", "How to play", 960, 660, true)
	local sub = Gui.label(m.panel, { Text = "", TextSize = 17, TextColor3 = Gui.SIGNAL, TextWrapped = true, Size = UDim2.new(1, -56, 0, 22), Position = UDim2.fromOffset(28, 84), ZIndex = 21 })
	local rows = {}
	for i = 1, 14 do
		local col = (i - 1) % 2
		local line = math.floor((i - 1) / 2)
		local r = make("Frame", { Position = UDim2.fromOffset(28 + col * 458, 120 + line * 58), Size = UDim2.fromOffset(446, 52), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, Visible = false, ZIndex = 21 }, m.panel)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		local name = Gui.label(r, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 19, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(12, 4), Size = UDim2.new(0.48, -12, 0, 24), ZIndex = 22 })
		local keys = Gui.label(r, { Text = "", display = true, TextSize = 17, TextColor3 = Gui.SIGNAL, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 4), Size = UDim2.new(0.52, -12, 0, 24), ZIndex = 22 })
		local help = Gui.label(r, { Text = "", TextSize = 13, TextColor3 = Gui.DIM, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 18), ZIndex = 22 })
		rows[i] = { frame = r, name = name, keys = keys, help = help }
	end
	local note = Gui.label(m.panel, { Text = "", TextSize = 16, TextWrapped = true, Position = UDim2.fromOffset(28, 534), Size = UDim2.new(1, -330, 0, 44), ZIndex = 21 })
	local go = actionPlate(m.panel, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -24), Size = UDim2.fromOffset(270, 56) }, "Start the tutorial", 22)
	onClick(go, function()
		Extra.howToLocked = false
		m.hide()
		sendLobby("tutorial")
	end)
	-- skip it (the owner, 2026-10-16: "add a skip tutorial option"): press twice; no reward then
	local skip, skipL = hairButton(m.panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -30), Size = UDim2.fromOffset(190, 44) }, "Skip tutorial", 18)
	onClick(skip, function()
		if Extra.skipTutArmed and os.clock() - Extra.skipTutArmed < 4 then
			Extra.skipTutArmed = nil
			skipL.Text = "Skip tutorial"
			Extra.howToLocked = false
			m.hide()
			State.setSetting("beginner", true) -- (the jump circle and an easier spike; Settings turns it off)
			Net.get("Profile"):FireServer("skipTutorial")
		else
			Extra.skipTutArmed = os.clock()
			skipL.Text = "Sure? No reward"
			task.delay(4, function()
				if Extra.skipTutArmed and os.clock() - Extra.skipTutArmed >= 4 then
					Extra.skipTutArmed = nil
					skipL.Text = "Skip tutorial"
				end
			end)
		end
	end)
	local edit = hairButton(m.panel, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -314, 1, -30), Size = UDim2.fromOffset(170, 44) }, "Change keys", 18)
	onClick(edit, function()
		if mods.UIController.openControls then
			mods.UIController.openControls()
		end
	end)
	-- closing it lets a new player straight into the game (2026-11-25: Close opened it again, which read
	-- as a broken button; Home's card and Help still offer the tutorial)
	m.root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not m.root.Visible and Extra.howToLocked then
			Extra.howToLocked = false
			Extra.howToClosed = true -- (and the tour's short version points at their first match)
			State.setSetting("beginner", true)
			MenuController.refresh()
		end
	end)
	ui.howTo = { modal = m, sub = sub, rows = rows, note = note, edit = edit, skip = skip }
end

function Extra.refreshHowTo()
	local HT = ui.howTo
	local list = {}
	local CT = Config.Controls
	if State.isMobile then
		for _, e in ipairs(CT.Touch) do
			table.insert(list, { e[1], "", e[2] })
		end
		HT.note.Text = "Move and resize your buttons any time: Settings > Touch controls."
		HT.edit.Visible = false
	elseif mods.InputController.lastDevice() == "Gamepad" then
		-- the controller's own card: every button, what it does, and how the menus work
		for _, e in ipairs(CT.Pad) do
			table.insert(list, { e[1], e[2], e[3] or "" })
		end
		HT.note.Text = "Press A on Start the tutorial. The buttons are fixed; on a keyboard any key can be changed in Settings > Controls."
		HT.edit.Visible = false
	else
		for _, action in ipairs(CT.Order) do
			if action ~= "MoveRight" then
				local name = action == "MoveLeft" and "Move" or CT.Names[action]
				local keys = mods.InputController.keysText(action, " / ")
				if action == "MoveLeft" then
					keys = keys .. "  |  " .. mods.InputController.keysText("MoveRight", " / ")
				elseif action == "Spike" then
					keys = keys .. " / Left click"
				elseif action == "Receive" then
					keys = keys .. " / Right click"
				end
				table.insert(list, { name, keys, CT.Help[action] or "" })
			end
		end
		table.insert(list, { "Teammates' abilities", "1 / 2", "Your AI teammates' active abilities" })
		HT.note.Text = "Change any key in Settings > Controls, any time."
		HT.edit.Visible = true
	end
	-- a new player's is short: the first four, and the two buttons (nine rows of controls was a wall)
	local short = Extra.howToLocked == true
	HT.modal.panel.Size = UDim2.fromOffset(960, short and 400 or 660)
	HT.note.Visible = not short
	HT.edit.Visible = HT.edit.Visible and not short
	for i, r in ipairs(HT.rows) do
		local e = list[i]
		if short and i > 4 then
			e = nil
		end
		r.frame.Visible = e ~= nil
		if e then
			r.name.Text = e[1]
			r.keys.Text = e[2]
			r.help.Text = e[3]
		end
	end
	local tut = profile().tutorial
	HT.skip.Visible = tut ~= nil and tut.done ~= true -- (only while it's still to do)
	HT.sub.Text = Extra.mustTutorial() and "Welcome to Volleyball Rush! The tutorial teaches you to spike, block, serve and dig: 50 VP, 1,000 Gold and 5 free recruits." or "The controls; the tutorial teaches them one at a time."
end

-- forced: a new player's (short; closing it lets them play).
function Extra.openHowTo(forced)
	if not ui.howTo then
		return
	end
	Extra.howToLocked = forced == true
	if forced then
		Net.get("Profile"):FireServer("funnel", "howto")
	end
	Extra.refreshHowTo()
	ui.howTo.modal.root.Visible = true
end

local function buildTable()
	local m = modal("Odds", "Probability Table", 1000, 680, true)
	local sub = Gui.label(m.panel, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, Size = UDim2.new(1, -48, 0, 20), Position = UDim2.fromOffset(28, 82), ZIndex = 21 })
	local list = make("ScrollingFrame", {
		Position = UDim2.fromOffset(20, 112),
		Size = UDim2.new(1, -40, 1, -128),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Gui.DIM,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 21,
	}, m.panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local rows = {}
	local maxRows = 0 -- (a row an item, and one a tier or rarity over its items)
	for _, kind in ipairs(Spins.Kinds) do
		maxRows = math.max(maxRows, #Spins.table(kind) + #Spins.groups(kind))
	end
	for i = 1, maxRows do
		local row = make("Frame", { Size = UDim2.new(1, -10, 0, 46), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, LayoutOrder = i, Visible = false, ZIndex = 21 }, list)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, row)
		local bar = make("Frame", { Size = UDim2.fromOffset(5, 46), BackgroundColor3 = Gui.WHITE, BorderSizePixel = 0, ZIndex = 22 }, row)
		local n = Gui.label(row, { Text = "", display = true, TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(0.28, 0, 1, 0), Position = UDim2.fromOffset(18, 0), ZIndex = 22 })
		local d = Gui.label(row, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(0.27, 0, 1, 0), Position = UDim2.fromScale(0.3, 0), ZIndex = 22 })
		-- Boost and Lower (Config.Spins.Favor), on the Characters banner
		local boost, boostL = hairButton(row, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.58, 0, 0.5, 0), Size = UDim2.fromOffset(76, 32) }, "Boost", 15)
		local lower, lowerL = hairButton(row, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.58, 84, 0.5, 0), Size = UDim2.fromOffset(76, 32) }, "Lower", 15)
		local ch = Gui.label(row, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 21, Size = UDim2.new(0.11, 0, 1, 0), Position = UDim2.fromScale(0.76, 0), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 22 })
		local own = Gui.label(row, { Text = "", display = true, TextSize = 16, TextColor3 = Gui.SIGNAL, Size = UDim2.new(0.12, -12, 1, 0), Position = UDim2.fromScale(0.88, 0), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 22 })
		local r = { frame = row, bar = bar, name = n, desc = d, chance = ch, own = own, boost = boost, boostL = boostL, lower = lower, lowerL = lowerL }
		-- a press toggles it (Boost again, or Lower again, resets it)
		onClick(boost, function()
			if r.key then
				local f = profile().favor or {}
				sendProfile("favor", r.key, f[r.key] ~= "up" and "up" or nil)
			end
		end)
		onClick(lower, function()
			if r.key then
				local f = profile().favor or {}
				sendProfile("favor", r.key, f[r.key] ~= "down" and "down" or nil)
			end
		end)
		rows[i] = r
	end
	ui.odds = { modal = m, sub = sub, rows = rows }
end

function MenuController.openTable(kind, lucky)
	local O = ui.odds
	local prof = profile()
	O.modal.title.Text = bannerName(kind) .. (lucky and ": Lucky Spin Odds" or ": Probability Table")
	O.sub.Text = string.format("Every pull is one of these. Duplicates turn into V Points (%s).", table.concat((function()
		local parts = {}
		for _, r in ipairs(Config.Rarity.Order) do
			table.insert(parts, r .. " " .. Spins.sellValue(r))
		end
		return parts
	end)(), ", "))
	O.kind, O.lucky = kind, lucky
	-- the Characters banner by tier (the owner, 2026-10-15: "make it 0.5% to hit the s+ tier, then
	-- one of the ones in there, that are boosted"): a header a tier with its chance, then its players
	-- with their share of it (Boost and Lower move those); the other banners the same by rarity
	local isChar = kind == "Char"
	local favor = isChar and (prof.favor or {}) or nil
	if isChar then
		local F = Config.Spins.Favor
		local ups, downs = Spins.favorCounts(favor)
		O.sub.Text = string.format("A recruit lands on a tier first, then on one of its players. Boost one (x%.1f) or Lower one (x%.1f) to move your odds inside its tier: %d/%d boosted, %d/%d lowered.", F.Boost, F.Lower, ups, F.MaxBoost, downs, F.MaxLower)
	else
		O.sub.Text = "A pull lands on a rarity first, then on one of its items. " .. O.sub.Text
	end
	local lines, last = {}, nil
	for _, d in ipairs(Spins.table(kind, lucky and Extra.luckyWeights(kind) or Extra.recruitWeights(kind), favor)) do
		if d.group ~= last then
			table.insert(lines, { head = d.group })
			last = d.group
		end
		table.insert(lines, d)
	end
	for i, row in ipairs(O.rows) do
		local d = lines[i]
		row.frame.Visible = d ~= nil
		local g = d and d.head
		row.frame.BackgroundTransparency = g and 0.9 or 0.96
		row.name.Position = UDim2.fromOffset(g and 18 or 36, 0)
		if g then
			-- the tier (or rarity) and its chance of the whole pull
			local color = g.tier and tierColor(g.tier) or Spins.rarityColor(g.rarity)
			row.key = nil
			row.boost.Visible, row.lower.Visible = false, false
			row.bar.BackgroundColor3 = color
			row.name.Text = g.tier and (g.tier .. " tier") or g.rarity
			row.name.TextColor3 = color
			row.desc.Text = string.format("then one of %d%s", #g.items, (isChar and #g.items > 1) and " players" or (#g.items > 1 and " items" or ""))
			row.chance.Text = Extra.pct(g.chance)
			row.chance.TextColor3 = color
			row.own.Text = ""
			d = nil
		end
		local canFavor = isChar and d ~= nil and not Spins.starters("Char")[d.item.Key]
		row.key = canFavor and d.item.Key or nil
		row.boost.Visible, row.lower.Visible = canFavor, canFavor
		if canFavor then
			local f = favor[d.item.Key]
			row.boostL.Text = f == "up" and "Boosted" or "Boost"
			row.boostL.TextColor3 = f == "up" and Gui.SIGNAL or Gui.CHALK
			row.lowerL.Text = f == "down" and "Lowered" or "Lower"
			row.lowerL.TextColor3 = f == "down" and Gui.SIGNAL_HOT or Gui.CHALK
		end
		if d then
			local color = Spins.rarityColor(d.item.Rarity)
			row.bar.BackgroundColor3 = color
			row.name.Text = d.item.Name
			row.name.TextColor3 = color
			if kind == "Char" and d.item.Char then
				local c = d.item.Char
				local def = c.Ability and Config.Abilities[c.Ability]
				row.desc.Text = string.format("%s %s%s", c.Tier, roleName(c.Role), def and (", " .. def.Name) or "")
			else
				row.desc.Text = d.item.Rarity
			end
			row.chance.Text = string.format("%.1f%%", d.share * 100) -- (its share of the tier or rarity above)
			row.chance.TextColor3 = Gui.CHALK
			row.own.Text = owns(prof, kind, d.item.Key) and "Owned" or ""
		end
	end
	O.modal.root.Visible = true
end

------------------------------------------------------------------------------------------
-- The recruit sequence
------------------------------------------------------------------------------------------

local ROLE_POSE = { WS = "Cock", MB = "Block", SE = "SetPush", Solo = "Cock" }

local function rigGround(rig)
	local hum = rig.model:FindFirstChildOfClass("Humanoid")
	return (hum and hum.HipHeight or 2) + rig.root.Size.Y / 2
end

-- Concentric discs fading outward: a soft radial glow (UIGradient is linear only).
local function glowDisc(parent, size, color, z)
	local g = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, ZIndex = z }, parent)
	local rings = {}
	for i = 1, 6 do
		local d = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(i / 6, i / 6),
			BackgroundColor3 = color,
			BackgroundTransparency = 1,
			ZIndex = z,
		}, g)
		Gui.round(d)
		rings[i] = d
	end
	local function set(alpha, c)
		for i, d in ipairs(rings) do
			d.BackgroundTransparency = 1 - alpha * (0.34 - i * 0.045)
			if c then
				d.BackgroundColor3 = c
			end
		end
	end
	set(0)
	return g, set
end

local function trayCard(parent, i)
	local c = make("Frame", { Size = UDim2.fromOffset(104, 138), BackgroundColor3 = Color3.fromRGB(18, 20, 34), BackgroundTransparency = 0.08, LayoutOrder = i, Visible = false, ZIndex = 33 }, parent)
	Gui.corner(c, 8)
	local s = Gui.stroke(c, 2, Gui.WHITE, 0, true)
	local bar = make("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = Gui.WHITE, ZIndex = 34 }, c)
	Gui.corner(bar, 8)
	local rar = text(bar, { Text = "", Font = Gui.FONT_HEAVY, TextSize = 12, TextColor3 = Gui.INK, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 35 })
	local big = text(c, { Text = "", Font = Gui.FONT_TITLE, TextSize = 34, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 26), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 34 })
	Gui.stroke(big, 2, Gui.INK, 0)
	local name = text(c, { Text = "", Font = Gui.FONT_HEAVY, TextSize = 15, TextWrapped = true, TextScaled = true, Size = UDim2.new(1, -8, 0, 36), Position = UDim2.fromOffset(4, 68), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 34 })
	make("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 9 }, name)
	local foot = text(c, { Text = "", TextSize = 12, TextColor3 = Gui.MUTED, Size = UDim2.new(1, -8, 0, 18), Position = UDim2.new(0, 4, 1, -24), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 34 })
	local scale = make("UIScale", { Scale = 1 }, c)
	return { frame = c, stroke = s, bar = bar, rar = rar, big = big, name = name, foot = foot, scale = scale }
end

local function buildSequence()
	local root = make("TextButton", { Name = "Recruiting", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 30 }, canvas)
	root.MouseButton1Click:Connect(function()
		if seqActive and seqActive.stage ~= "results" then
			seqActive.clicked = true
		end
	end)
	local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 30 }, root)
	local sparks = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 31 }, root)
	local glow, setGlow = glowDisc(root, 900, Gui.WHITE, 31)

	local cont = text(root, { Text = "Click to Continue", Font = Gui.FONT_HEAVY, TextSize = 26, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -60), Size = UDim2.fromOffset(500, 40), TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 33 })
	Gui.stroke(cont, 2, Gui.INK, 0.2)
	local skip = Gui.flat(root, "Skip", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M, 0, 64), Size = UDim2.fromOffset(120, 44), TextSize = 18, ZIndex = 36 })
	onClick(skip, function()
		if seqActive then
			seqActive.skipping = true
		end
	end)
	-- a controller: A continues (the whole screen is the button), Y skips
	root:SetAttribute("NoNav", true)
	mods.PadNav.root(root, {
		prio = 40,
		noSelect = true,
		press = function()
			if seqActive then
				seqActive.clicked = true
			end
		end,
		y = function()
			if seqActive then
				seqActive.skipping = true
			end
		end,
	})

	-- the S cinematic: a yellow screen (red for a Mythic), a light beam, your avatar's silhouette
	-- spiking
	local cin = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, ZIndex = 32 }, root)
	local cinGrad = Gui.gradient(cin, Color3.fromRGB(255, 232, 110), Color3.fromRGB(255, 176, 30), 70)
	local cinGlow, setCinGlow = glowDisc(cin, 760, Color3.new(1, 1, 1), 32)
	cinGlow.Position = UDim2.fromScale(0.58, 0.5)
	local beam = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 140, 3, 0), Position = UDim2.fromScale(-0.3, 0.5), Rotation = 24, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 33 }, cin)
	make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }) }, beam)
	local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ImageColor3 = Color3.new(0, 0, 0), Ambient = Color3.new(1, 1, 1), LightColor = Color3.new(1, 1, 1), ZIndex = 34 }, cin)
	local cam = make("Camera", { FieldOfView = 45 }, vp)
	vp.CurrentCamera = cam
	local world = make("WorldModel", {}, vp)
	local ball = make("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3, Anchored = true, CanCollide = false, Color = Color3.new(0, 0, 0) }, world)
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 37 }, root)

	-- the reveal card
	local card = Gui.glass(root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(820, 470), Visible = false, ZIndex = 34 }, 0.05)
	local cardScale = make("UIScale", { Scale = 1 }, card)
	local art = make("Frame", { Size = UDim2.new(0, 330, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 34 }, card)
	Gui.corner(art, 10)
	local artGrad = Gui.gradient(art, Color3.fromRGB(255, 220, 110), Color3.fromRGB(40, 30, 20), 90)
	local cvp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(190, 190, 200), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.4, -1, -0.6), ZIndex = 35 }, art)
	local ccam = make("Camera", { FieldOfView = 38 }, cvp)
	cvp.CurrentCamera = ccam
	local cworld = make("WorldModel", {}, cvp)
	local rarity = text(card, { Text = "", Font = Gui.FONT_HEAVY, TextSize = 18, Size = UDim2.fromOffset(300, 24), Position = UDim2.fromOffset(360, 26), ZIndex = 35 })
	local name = Gui.title(card, { Text = "", TextSize = 60, Size = UDim2.fromOffset(330, 70), Position = UDim2.fromOffset(356, 50), ZIndex = 35 })
	local tier = text(card, { Text = "", Font = Gui.FONT_TITLE, TextSize = 84, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, 26), Size = UDim2.fromOffset(150, 96), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 35 })
	Gui.stroke(tier, 3, Gui.INK, 0)
	local line = text(card, { Text = "", TextSize = 18, Size = UDim2.fromOffset(440, 22), Position = UDim2.fromOffset(360, 124), ZIndex = 35 })
	local ability = text(card, { Text = "", Font = Gui.FONT_HEAVY, TextSize = 20, Size = UDim2.fromOffset(440, 24), Position = UDim2.fromOffset(360, 156), ZIndex = 35 })
	local blurb = text(card, { Text = "", TextSize = 15, TextColor3 = Gui.MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(440, 58), Position = UDim2.fromOffset(360, 182), ZIndex = 35 })
	local bars = {}
	for i, stat in ipairs(Config.Stats.Order) do
		local y = 250 + (i - 1) * 34
		local l = text(card, { Text = stat, Font = Gui.FONT_HEAVY, TextSize = 15, Size = UDim2.fromOffset(80, 22), Position = UDim2.fromOffset(360, y), ZIndex = 35 })
		local track = make("Frame", { Size = UDim2.fromOffset(270, 10), Position = UDim2.fromOffset(446, y + 6), BackgroundColor3 = Color3.fromRGB(40, 44, 66), ZIndex = 35 }, card)
		Gui.round(track)
		local fill = make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = Gui.GOLD, ZIndex = 36 }, track)
		Gui.round(fill)
		local v = text(card, { Text = "", Font = Gui.FONT_NUM, TextSize = 15, Size = UDim2.fromOffset(70, 22), Position = UDim2.fromOffset(726, y), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 35 })
		bars[stat] = { label = l, track = track, fill = fill, value = v }
	end
	local foot = text(card, { Text = "", Font = Gui.FONT_HEAVY, TextSize = 20, Size = UDim2.fromOffset(440, 26), Position = UDim2.new(0, 360, 1, -46), ZIndex = 35 })

	-- the pulls, as they open
	local tray = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -120), Size = UDim2.fromOffset(1140, 140), BackgroundTransparency = 1, ZIndex = 33 }, root)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, tray)
	local cards = {}
	for i = 1, 10 do
		cards[i] = trayCard(tray, i)
	end
	local summary = text(root, { Text = "", Font = Gui.FONT_HEAVY, TextSize = 20, RichText = true, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -272), Size = UDim2.fromOffset(1000, 30), TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 33 })
	Gui.stroke(summary, 2, Gui.INK, 0.2)
	local confirm = Gui.primary(root, "Confirm", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(240, 60), TextSize = 24, Visible = false, ZIndex = 36 })
	onClick(confirm, function()
		if seqActive then
			seqActive.clicked = true
		end
	end)

	ui.seq = {
		root = root,
		black = black,
		sparks = sparks,
		setGlow = setGlow,
		cont = cont,
		skip = skip,
		cin = { root = cin, grad = cinGrad, beam = beam, cam = cam, world = world, ball = ball, setGlow = setCinGlow },
		flash = flash,
		card = { root = card, stroke = card:FindFirstChildOfClass("UIStroke"), scale = cardScale, artGrad = artGrad, cam = ccam, world = cworld, rarity = rarity, name = name, tier = tier, line = line, ability = ability, blurb = blurb, bars = bars, foot = foot },
		tray = cards,
		summary = summary,
		confirm = confirm,
	}
end

local function alive(seq)
	return seqActive == seq and not seq.cancelled
end

-- Wait `t` seconds (a skip cuts it short). False once the sequence is gone.
local function hold(seq, t)
	local t0 = os.clock()
	while os.clock() - t0 < t do
		if not alive(seq) or seq.skipping then
			return alive(seq)
		end
		RunService.RenderStepped:Wait()
	end
	return alive(seq)
end

-- Wait for a click (or, if allowed, a skip).
local function waitClick(seq, allowSkip)
	seq.clicked = false
	while alive(seq) and not seq.clicked and not (allowSkip and seq.skipping) do
		RunService.RenderStepped:Wait()
	end
	return alive(seq)
end

-- The recruit's glow: red when a Mythic is inside, gold for a Legendary, else pale.
local MYTHIC = Config.Rarity.PullGlow.Mythic
local SPARK = { mythic = MYTHIC, gold = Color3.fromRGB(255, 214, 90), green = Config.TierColors["S-"], halloween = Color3.fromRGB(255, 136, 30), winter = Color3.fromRGB(120, 200, 255) }
-- a Winter recruit's pulls are blue (the owner, 2026-11-15: "a christmas recruit pull, thats blue, with
-- snow falling from the sky. maybe leave jaja red"), paler to deeper the rarer; Jaja keeps the
-- Mythic red
Extra.WIN_GLOW = { Common = Color3.fromRGB(214, 238, 255), Rare = Color3.fromRGB(170, 222, 255), Epic = Color3.fromRGB(104, 180, 255), Legendary = Color3.fromRGB(48, 120, 255) }
-- a Halloween recruit's pulls are orange (the owner, 2026-10-15: "i want the recruit pull color to be
-- orange"), hotter and redder the rarer
Extra.HW_GLOW = { Common = Color3.fromRGB(255, 196, 130), Rare = Color3.fromRGB(255, 176, 92), Epic = Color3.fromRGB(255, 142, 40), Legendary = Color3.fromRGB(255, 112, 14), Mythic = Color3.fromRGB(255, 72, 0) }

local function sparkleBurst(tone)
	local S = ui.seq
	S.sparks:ClearAllChildren()
	local color = SPARK[tone] or Color3.fromRGB(220, 236, 255)
	local gold = tone ~= nil
	S.setGlow(0, color)
	local rng = Random.new()
	for i = 1, tone == "mythic" and 46 or 34 do
		local size = rng:NextInteger(18, gold and 90 or 64)
		local s = Gui.sparkle(S.sparks, size, color)
		s.ZIndex = 31
		for _, d in ipairs(s:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.ZIndex = 31
			end
		end
		s.Position = UDim2.fromScale(0.5 + (rng:NextNumber() - 0.5) * 0.9, 0.5 + (rng:NextNumber() - 0.5) * 0.8)
		local scale = make("UIScale", { Scale = 0 }, s)
		local delay = rng:NextNumber() * 0.7
		task.delay(delay, function()
			tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			tween(s, 0.9, { Rotation = rng:NextInteger(-90, 90) })
			task.delay(0.35 + rng:NextNumber() * 0.3, function()
				tween(scale, 0.35, { Scale = 0 })
			end)
		end)
		if i == 1 then
			s.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
	-- the glow swells (red for a Mythic, gold for a Legendary)
	local t0 = os.clock()
	task.spawn(function()
		while os.clock() - t0 < 1.1 and S.root.Visible do
			local a = math.clamp((os.clock() - t0) / 0.8, 0, 1)
			S.setGlow(a * (gold and 1 or 0.55))
			RunService.RenderStepped:Wait()
		end
		S.setGlow(0)
	end)
end

-- A pull's item, rarity, rank and the colour it glows in the recruit (Mythic: red; an S-
-- character: its tier's green, so it reads apart from the S tier's gold).
local function pullInfo(kind, it)
	if it.win and it.kind ~= "Char" then
		-- a Wild Card banner item (WinterMenu passes its name, rarity and kind): the winter's blues
		local rarity = it.rarity or "Rare"
		return { Name = it.name or it.key, Rarity = rarity, Kind = it.kind }, rarity, Spins.rarityRank(rarity), Extra.WIN_GLOW[rarity] or SPARK.winter
	end
	if it.win then
		kind = "Char" -- (Jaja: a real character, in the Mythic red)
	end
	if it.hw then
		-- a Halloween banner item (HalloweenMenu passes its name, rarity and kind: a skin isn't a
		-- Spins item)
		local rarity = it.rarity or "Rare"
		return { Name = it.name or it.key, Rarity = rarity, Kind = it.kind }, rarity, Spins.rarityRank(rarity), Extra.HW_GLOW[rarity] or SPARK.halloween
	end
	local item = Spins.item(kind, it.key)
	local rarity = item and item.Rarity or "Common"
	local glow = Config.Rarity.PullGlow[rarity] or Spins.rarityColor(rarity)
	local tier = kind == "Char" and item and item.Char and item.Char.Tier
	if tier and tier ~= Characters.group(tier) and Config.TierColors[tier] then
		glow = Config.TierColors[tier]
	end
	return item, rarity, Spins.rarityRank(rarity), glow
end

local function fillTray(i, kind, it)
	local card = ui.seq.tray[i]
	if it.win and it.kind == "Char" then
		kind = "Char"
	end
	local item, rarity, rank, color = pullInfo(kind, it)
	card.frame.Visible = true
	card.stroke.Color = color
	card.stroke.Thickness = rank >= 4 and 3 or 2
	card.bar.BackgroundColor3 = color
	card.rar.Text = rarity:upper()
	if kind == "Char" and item and item.Char then
		card.big.Text = item.Char.Tier
		card.big.TextColor3 = tierColor(item.Char.Tier)
		card.name.Text = item.Name .. "\n" .. Config.Roles[item.Char.Role].Short
	elseif it.hw then
		-- (the kind under the name: the Pumpkin ball and the Pumpkin colour read the same)
		local bk = SP.Banners[it.kind]
		card.big.Text = ""
		card.name.Text = (item and item.Name or "?") .. "\n" .. (it.kind == "Skin" and "Skin" or (it.kind == "Room" and "Home room" or (it.kind == "Card" and "Player card" or (bk and bk.Name or it.kind))))
	else
		card.big.Text = ""
		card.name.Text = item and item.Name or "?"
	end
	if it.win then
		card.foot.Text = (it.frag and string.format("+1 %s Fragment", it.frag)) or (it.dup and string.format("+%d %s", it.snow or 0, Config.Winter.Snow.Name)) or "NEW"
	elseif it.hw then
		card.foot.Text = it.dup and string.format("+%d Candy", it.candy or 0) or (it.kind == "Skin" and "SKIN" or "NEW")
	elseif it.dup then
		card.foot.Text = "+" .. Spins.sellValue(rarity) .. " VP"
	elseif it.sold then
		card.foot.Text = "Auto-sold +" .. Spins.sellValue(rarity)
	else
		card.foot.Text = "NEW"
	end
	if it.pity then
		card.foot.Text = (it.pity == "pick" and "PICK " or "PITY ") .. card.foot.Text -- a pity pull
	end
	card.foot.TextColor3 = (it.dup or it.sold) and Gui.MUTED or Gui.GOLD_LIGHT
	card.scale.Scale = 0.3
	tween(card.scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Pose a rig at the origin (feet on y = 0) facing -z.
local function poseAt(rig, joints, up, yaw)
	mods.AnimationController.poseModel(rig, joints, CFrame.new(0, rigGround(rig) + (up or 0), 0) * CFrame.Angles(0, math.rad(yaw or 0), 0))
end

-- The S cinematic: the silhouette leaps, draws back and hammers a black ball down as a beam of
-- light sweeps the screen. Returns false if the sequence was cancelled.
local function cinematic(seq, mythic, theme, green)
	local S = ui.seq
	local C = S.cin
	local AC = mods.AnimationController
	-- (the tray sat over the sky)
	local trayFrame = S.tray[1] and S.tray[1].frame.Parent
	if trayFrame then
		trayFrame.Visible = false
	end
	C.root.Visible = true
	C.root.BackgroundTransparency = 1
	tween(C.root, 0.12, { BackgroundTransparency = 0 })
	local hw = theme == "Halloween"
	local bats = Extra.cinBats(C.root, hw, mythic)
	-- a Winter recruit: snow falls through it (Jaja's stays the Mythic red under the snow)
	local winter = theme == "Winter"
	local snow = winter and Extra.snowLayer(C.root, 40, 35) or nil
	-- a Mythic burns red instead of the yellow screen; a Halloween recruit is an orange moon sky (the
	-- Reaper's: night falling, violet)
	if hw and mythic then
		C.grad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 30)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(120, 40, 120)), ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 6, 30)) })
		C.beam.BackgroundColor3 = Color3.fromRGB(200, 170, 255)
		S.flash.BackgroundColor3 = Color3.fromRGB(190, 150, 255)
		C.setGlow(0, Color3.fromRGB(255, 236, 200))
	elseif hw then
		C.grad.Color = ColorSequence.new(Color3.fromRGB(255, 186, 70), Color3.fromRGB(226, 78, 8))
		C.beam.BackgroundColor3 = Color3.fromRGB(255, 240, 210)
		S.flash.BackgroundColor3 = Color3.fromRGB(255, 220, 170)
		C.setGlow(0, Color3.fromRGB(255, 248, 225))
	elseif winter and not mythic then
		-- a Winter recruit: a pale blue sky falling to deep blue
		C.grad.Color = ColorSequence.new(Color3.fromRGB(206, 238, 255), Color3.fromRGB(34, 104, 226))
		C.beam.BackgroundColor3 = Color3.new(1, 1, 1)
		S.flash.BackgroundColor3 = Color3.fromRGB(220, 240, 255)
		C.setGlow(0, Color3.new(1, 1, 1))
	elseif green then
		-- an S-: green instead of the yellow screen (the owner, 2026-10-22: "on the s- pulls i want the
		-- yellow screen flash to be green not yellow")
		local G = Config.TierColors["S-"]
		C.grad.Color = ColorSequence.new(G:Lerp(Color3.new(1, 1, 1), 0.35), G:Lerp(Color3.new(0, 0.3, 0.1), 0.35))
		C.beam.BackgroundColor3 = G:Lerp(Color3.new(1, 1, 1), 0.75)
		S.flash.BackgroundColor3 = G:Lerp(Color3.new(1, 1, 1), 0.5)
		C.setGlow(0, G:Lerp(Color3.new(1, 1, 1), 0.7))
	elseif mythic then
		C.grad.Color = ColorSequence.new(Color3.fromRGB(255, 96, 84), Color3.fromRGB(150, 0, 16))
		C.beam.BackgroundColor3 = Color3.fromRGB(255, 214, 206)
		S.flash.BackgroundColor3 = MYTHIC
		C.setGlow(0, Color3.fromRGB(255, 190, 180))
	else
		C.grad.Color = ColorSequence.new(Color3.fromRGB(255, 232, 110), Color3.fromRGB(255, 176, 30))
		C.beam.BackgroundColor3 = Color3.new(1, 1, 1)
		S.flash.BackgroundColor3 = Color3.new(1, 1, 1)
		C.setGlow(0, Color3.new(1, 1, 1))
	end
	C.beam.Position = UDim2.fromScale(-0.3, 0.5)
	local rig = mods.SceneController.cloneAvatar(true)
	if rig then
		rig.model.Parent = C.world
	end
	-- the Reaper's silhouette swings the scythe
	local scythe = nil
	if hw and mythic and rig and mods.Skins then
		local ok, sc = pcall(mods.Skins.newScythe)
		if ok and sc then
			scythe = sc
			scythe.Parent = C.world
		end
	end
	C.cam.CFrame = CFrame.lookAt(Vector3.new(-13, 2.5, -1), Vector3.new(0, 6.2, -2.5))
	local style = (profile().equip and profile().equip.Style) or "Classic"
	local cock = AC.poseJoints("Cock_" .. style) or AC.poseJoints("Cock")
	local swing = AC.clipDuration("Swing_" .. style) and ("Swing_" .. style) or "Swing"
	local DUR, CONTACT = 2.2, 1.05
	local t0 = os.clock()
	local snapped = false
	if mods.AudioController then
		mods.AudioController.play("RecruitCharge", { volume = 0.8 })
	end
	while os.clock() - t0 < DUR do
		if not alive(seq) then
			break
		end
		if seq.skipping then
			break
		end
		local t = os.clock() - t0
		local joints, up = AC.poseJoints("Gather"), 0
		if t > 0.2 then
			local a = math.clamp((t - 0.2) / 1.6, 0, 1)
			up = 4 * 6.5 * a * (1 - a)
			if t < 0.45 then
				joints = AC.poseJoints("Rise")
			elseif t < 0.85 then
				joints = AC.blendJoints(AC.poseJoints("Rise"), cock, (t - 0.45) / 0.4)
			elseif t < CONTACT then
				joints = cock
			else
				local st = t - CONTACT
				joints = st < AC.clipDuration(swing) and AC.clipJoints(swing, st) or AC.poseJoints("SpikeFollow")
			end
		end
		local ground = 3
		if rig then
			poseAt(rig, joints, up)
			ground = rigGround(rig)
			if scythe then
				local at = mods.Skins.holdAt(rig.model, t >= CONTACT and (t - CONTACT) or nil)
				if at then
					scythe:PivotTo(at)
				end
			end
		end
		Extra.flyBats(bats, t)
		Extra.fallSnow(snow, t)
		local hand = Vector3.new(0, ground + up + 3.1, -1.4)
		if t < CONTACT then
			local a = math.clamp((t - 0.3) / (CONTACT - 0.3), 0, 1)
			C.ball.Position = hand + Vector3.new(0, 7 * (1 - a), 2.5 * (1 - a))
		else
			local a = math.clamp((t - CONTACT) / 0.22, 0, 1)
			C.ball.Position = hand:Lerp(Vector3.new(0, 0.6, -16), a)
		end
		C.setGlow(math.clamp((t - 0.3) / 0.6, 0, 1) * 0.9)
		if t >= CONTACT and not snapped then
			snapped = true
			if mods.AudioController then
				mods.AudioController.play("RecruitSpike", { volume = 1.2 })
			end
			S.flash.BackgroundTransparency = 0.2
			tween(S.flash, 0.35, { BackgroundTransparency = 1 })
			tween(C.beam, 0.55, { Position = UDim2.fromScale(1.3, 0.5) }, Enum.EasingStyle.Quint)
			if hw and mythic then
				Extra.cinSlash(C.root) -- the scythe's crescent across the screen
			end
		end
		RunService.RenderStepped:Wait()
	end
	-- white out into the reveal
	S.flash.BackgroundTransparency = 0
	tween(S.flash, 0.5, { BackgroundTransparency = 1 })
	C.root.Visible = false
	if rig then
		rig.model:Destroy()
	end
	if scythe then
		scythe:Destroy()
	end
	if bats then
		bats.frame:Destroy()
	end
	if snow then
		snow.frame:Destroy()
	end
	if trayFrame then
		trayFrame.Visible = true
	end
	return alive(seq)
end

-- The Mythic skin's pull (the owner, 2026-10-15: "the mythic skin gets a haunted reaper scythe pull,
-- maybe with a sinister laughing audio. Instead of it auto continue, you click to continue. This
-- can be like the scythe cuts open the screen and its black"): a violet night with a moon and bats,
-- in two halves along a slant; the Reaper's scythe rises turning and whips across, the screen splits
-- open along its cut onto black, a laugh, and the skin's name waits on the black for a click (no
-- skip). Returns false if the sequence was cancelled.
function Extra.scythePull(seq, it)
	local S = ui.seq
	local def = Config.Halloween.Skins[it.key] or {}
	local tint = def.Tint or Color3.fromRGB(150, 90, 255)
	local skipWas = S.skip.Visible
	S.skip.Visible = false
	local root = make("Frame", { Name = "ScythePull", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 40 }, S.root)
	-- the night in two halves, split along the cut's slant through the middle (the canvas is 1600 x
	-- 900; the halves are far bigger, so their edges never show)
	local ANGLE = -24
	local split = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundTransparency = 1, Rotation = ANGLE, ZIndex = 41 }, root)
	local top = make("Frame", { Size = UDim2.fromScale(1, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 41 }, split)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(4, 2, 10)), ColorSequenceKeypoint.new(0.8, Color3.fromRGB(30, 10, 54)), ColorSequenceKeypoint.new(1, tint:Lerp(Color3.new(0, 0, 0), 0.45)) }) }, top)
	local bottom = make("Frame", { Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(1, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 41 }, split)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, tint:Lerp(Color3.new(0, 0, 0), 0.45)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(22, 6, 38)), ColorSequenceKeypoint.new(1, Color3.fromRGB(4, 2, 10)) }) }, bottom)
	-- the moon high on the right, in the top half (a canvas point to the half's own coordinates)
	local function inHalf(px, py)
		local dx, dy = px - 800, py - 450
		local a = math.rad(-ANGLE)
		local lx, ly = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
		return UDim2.fromOffset(2000 + lx, 2000 + ly)
	end
	local moon = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = inHalf(1080, 250), Size = UDim2.fromOffset(330, 330), BackgroundColor3 = Color3.fromRGB(236, 226, 255), ZIndex = 42 }, top)
	Gui.round(moon)
	make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), tint:Lerp(Color3.new(1, 1, 1), 0.5)), Rotation = 60 }, moon)
	make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(2.4, 2.4), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Glow) or "", ImageColor3 = tint, ImageTransparency = 0.35, ZIndex = 41 }, moon)
	local bats = Extra.cinBats(root, true, true)
	if bats then
		bats.frame.ZIndex = 43
		for _, d in ipairs(bats.frame:GetDescendants()) do
			if d:IsA("GuiObject") then
				d.ZIndex = 43
			end
		end
		local m = bats.frame:FindFirstChildWhichIsA("Frame")
		if m then
			m.Visible = false -- (the night has its own moon)
		end
	end
	-- the scythe, turning in the dark
	local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 140, 180), LightColor = Color3.fromRGB(220, 210, 255), LightDirection = Vector3.new(-0.4, -1, -0.6), ZIndex = 44 }, root)
	local cam = make("Camera", { FieldOfView = 40, CFrame = CFrame.lookAt(Vector3.new(0, 0, 24), Vector3.zero) }, vp)
	vp.CurrentCamera = cam
	local scythe = nil
	local okS, sc = pcall(function()
		return mods.Skins and mods.Skins.newPiece("Reaper")
	end)
	if okS and sc then
		scythe = sc
		scythe.Parent = vp
	end
	-- the cut: a line of light along the split, drawn as the blade passes
	local cut = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(0, 0, 0, 10), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 45 }, split)
	make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, tint), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, tint) }) }, cut)
	local glow = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 160), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Glow) or "", ImageColor3 = tint, ImageTransparency = 1, ZIndex = 44 }, cut)
	if mods.AudioController then
		mods.AudioController.play("RecruitCharge", { volume = 0.7, speed = 0.8 })
	end
	-- (the owner, 2026-10-17: "make the scythe on the s+ recruitment do like a million slashes"): at
	-- cutAt the scythe goes berserk for FLURRY seconds, darting and spinning too fast to follow, cuts
	-- flashing all over the screen quicker and quicker, each leaving a scar on the night, the screen
	-- shaking; then the one big cut along the slant that splits it open
	local t0, cutAt, swept = os.clock(), 1.25, false
	local FLURRY = 1.15
	local finalAt = cutAt + FLURRY
	local nextCut, cuts, scars = cutAt, 0, {}
	local alive2 = true
	while os.clock() - t0 < finalAt + 0.3 do
		if not alive(seq) then
			alive2 = false
			break
		end
		local t = os.clock() - t0
		Extra.flyBats(bats, t)
		if scythe then
			if t < cutAt then
				-- rising out of the dark on the left, turning slowly, the blade catching the moon
				local a = math.clamp(t / cutAt, 0, 1)
				local e = 1 - (1 - a) ^ 2
				scythe:PivotTo(CFrame.new(-7 + 3 * e, -9 + 7 * e, 0) * CFrame.Angles(0, math.rad(-30), math.rad(20 - 50 * e)))
			elseif t < finalAt then
				-- berserk: darting about the middle, spinning
				local ft = t - cutAt
				scythe:PivotTo(CFrame.new(math.sin(ft * 19) * 6, math.cos(ft * 27) * 3.2, 2 + math.sin(ft * 11)) * CFrame.Angles(math.rad(math.sin(ft * 31) * 40), math.rad(-30), -ft * 46))
			else
				-- the whip: across the screen along the cut, spinning
				local a = math.clamp((t - finalAt) / 0.22, 0, 1)
				local e = a * a * (3 - 2 * a)
				local x = -9 + 22 * e
				scythe:PivotTo(CFrame.new(x, -x * math.tan(math.rad(-ANGLE)) * 0.55, 2) * CFrame.Angles(0, math.rad(-30), math.rad(-30 - 300 * e)))
			end
		end
		-- the flurry's cuts, quicker and quicker (several a frame by the end)
		while t >= cutAt and t < finalAt and nextCut <= t do
			cuts = cuts + 1
			Extra.flurryCut(root, tint, scars, cuts)
			nextCut = nextCut + math.max(0.012, 0.05 - (t - cutAt) * 0.035)
			if mods.AudioController and cuts % 3 == 1 then
				mods.AudioController.play(cuts % 2 == 0 and "ReaperSlash" or "ScoreSlash", { volume = 0.55, speed = 0.9 + math.random() * 0.5, minGap = 0.04 })
			end
		end
		-- the screen shaking under it
		if t >= cutAt and t < finalAt + 0.15 then
			split.Position = UDim2.new(0.5, math.random(-9, 9), 0.5, math.random(-7, 7))
		else
			split.Position = UDim2.fromScale(0.5, 0.5)
		end
		if t >= finalAt and not swept then
			swept = true
			if mods.AudioController then
				mods.AudioController.play("ScoreSlash", { volume = 1 })
			end
			tween(cut, 0.2, { Size = UDim2.new(1, 0, 0, 10) }, Enum.EasingStyle.Quint)
			glow.ImageTransparency = 0.1
		end
		RunService.RenderStepped:Wait()
	end
	if alive2 then
		-- split open onto black: the halves part along the cut, the light flares and goes, a laugh
		if scythe then
			scythe:Destroy()
			scythe = nil
		end
		if bats then
			bats.frame.Visible = false
		end
		S.flash.BackgroundColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.6)
		S.flash.BackgroundTransparency = 0.35
		tween(S.flash, 0.4, { BackgroundTransparency = 1 })
		local part = TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		TweenService:Create(top, part, { Position = UDim2.fromScale(0, -0.06) }):Play()
		TweenService:Create(bottom, part, { Position = UDim2.fromScale(0, 0.56) }):Play()
		TweenService:Create(cut, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(glow, TweenInfo.new(0.5), { ImageTransparency = 1 }):Play()
		for _, sc in ipairs(scars) do
			TweenService:Create(sc, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		end
		if mods.AudioController then
			mods.AudioController.play("SinisterLaugh", { volume = 1 })
		end
		-- the halves fall away; on the black, the skin's name
		task.delay(0.5, function()
			if root.Parent then
				TweenService:Create(top, TweenInfo.new(0.5), { Position = UDim2.fromScale(0, -0.3) }):Play()
				TweenService:Create(bottom, TweenInfo.new(0.5), { Position = UDim2.fromScale(0, 0.8) }):Play()
			end
		end)
		Extra.mythicTitle(seq, root, it, def, tint, 0.55)
	end
	root:Destroy()
	S.skip.Visible = skipWas
	return alive(seq)
end

-- A Mythic skin's name on the black after its pull, fading in `after` seconds on; it goes on by
-- itself once the name has been up a moment (the owner, 2026-10-16: "auto continue"; it used to
-- wait for a click).
function Extra.mythicTitle(seq, root, it, def, tint, after)
	local title = Gui.label(root, { Text = string.upper(def.Name or it.key), display = true, weight = Enum.FontWeight.Heavy, TextSize = 96, TextColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.35), TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(1400, 110), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 47 })
	local sub = Gui.label(root, { Text = def.Sub or ("MYTHIC SKIN  ·  " .. string.upper(Extra.HW.skinCharNames(it.key))), display = true, TextSize = 26, TextColor3 = MYTHIC, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(1000, 34), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 47 })
	task.delay(after, function()
		if root.Parent then
			tween(title, 0.5, { TextTransparency = 0 })
			tween(sub, 0.5, { TextTransparency = 0 })
		end
	end)
	hold(seq, after + 2.05)
end

-- One cut of the Reaper's flurry: a white-hot line flicked across the screen at any angle, gone in
-- a blink, leaving a dim violet scar (into `scars`, to fade when the screen splits); every few, a
-- crescent too.
function Extra.flurryCut(root, tint, scars, n)
	local ang = math.random(0, 179)
	local len = math.random(500, 1500)
	local at = UDim2.fromScale(0.1 + 0.8 * math.random(), 0.12 + 0.76 * math.random())
	local taper = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
	local line = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromOffset(math.floor(len * 0.15), 8), Rotation = ang, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 46 }, root)
	make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, tint), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, tint) }), Transparency = taper }, line)
	tween(line, 0.07, { Size = UDim2.fromOffset(len, 3) }, Enum.EasingStyle.Quint)
	tween(line, 0.2, { BackgroundTransparency = 1 })
	task.delay(0.22, function()
		line:Destroy()
	end)
	local scar = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromOffset(math.floor(len * 0.8), 2), Rotation = ang, BackgroundColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.25), BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 43 }, root)
	make("UIGradient", { Transparency = taper }, scar)
	table.insert(scars, scar)
	if n % 4 == 0 then
		local cres = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromOffset(520, 520), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Slash) or "", ImageColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.5), Rotation = math.random(0, 359), ZIndex = 45 }, root)
		tween(cres, 0.16, { Rotation = cres.Rotation + 70, ImageTransparency = 1 }, Enum.EasingStyle.Quint)
		task.delay(0.2, function()
			cres:Destroy()
		end)
	end
end

-- A Christmas skin's pull (Config.Halloween.Skins' Pull: Lights, Sleigh, Tree), drawn by
-- WinterSkins over the sequence; it ends on the skin's name like the Halloween ones. Returns false
-- if the sequence was cancelled.
function Extra.winterPull(seq, it, def)
	local S = ui.seq
	local tint = def.Tint or Color3.fromRGB(70, 150, 255)
	local skipWas = S.skip.Visible
	S.skip.Visible = false
	local root = make("Frame", { Name = "WinterPull", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 4, 12), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 40 }, S.root)
	local ctx = {
		root = root,
		flash = S.flash,
		make = make,
		tween = tween,
		alive = function()
			return alive(seq)
		end,
		snow = function(parent)
			return Extra.snowLayer(parent, 50, 48)
		end,
		fallSnow = Extra.fallSnow,
		title = function(after)
			Extra.mythicTitle(seq, root, it, def, tint, after)
		end,
	}
	local ok = mods.WinterSkins.pull(def.Pull, ctx)
	root:Destroy()
	S.skip.Visible = skipWas
	return ok and alive(seq)
end

-- The Fallen Angel's pull (the owner, 2026-10-17: "why does yejun have the same recruitment pull
-- animation as taeho? maybe make it so the screen cracks and hands crawl out"): a violet-black hush,
-- then something knocks on the screen from the other side, three blows, each cracking the glass
-- wider with violet light bleeding through and the screen shaking; the underworld's arms crawl out
-- of the cracks at you, clawing, and lunge; black, a laugh, and the skin's name. Returns false if
-- the sequence was cancelled.
function Extra.crackPull(seq, it)
	local S = ui.seq
	local def = Config.Halloween.Skins[it.key] or {}
	local tint = def.Tint or Color3.fromRGB(120, 60, 220)
	local light = tint:Lerp(Color3.new(1, 1, 1), 0.82)
	local skipWas = S.skip.Visible
	S.skip.Visible = false
	local root = make("Frame", { Name = "CrackPull", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 1, 5), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 40 }, S.root)
	-- the glass: the night behind it and its cracks shake together
	local glass = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.04, 1.04), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 41 }, root)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(5, 2, 10)), ColorSequenceKeypoint.new(0.65, Color3.fromRGB(18, 6, 30)), ColorSequenceKeypoint.new(1, tint:Lerp(Color3.new(0, 0, 0), 0.65)) }) }, glass)
	-- the cracks are drawn on a 1600 x 900 canvas centred on the screen (the menu's root is the whole
	-- screen under a UIScale, so bare offsets would bunch up top left)
	local web = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1600, 900), BackgroundTransparency = 1, ZIndex = 42 }, glass)
	-- one ray of a crack from (x, y): a few kinked segments, thinning, now and then forking; each
	-- segment a line of light with a violet bleed, drawn out in turn from the blow
	local function crackRay(x, y, ang, seg, th, depth, delay)
		local px, py = x, y
		for i = 1, math.random(3, 6) do
			local len = seg * (0.6 + math.random() * 0.7)
			local a = ang + math.rad(math.random(-26, 26))
			local nx, ny = px + math.cos(a) * len, py + math.sin(a) * len
			local w = math.max(1, th - (i - 1) * 0.7)
			local mid = UDim2.fromOffset(math.floor((px + nx) / 2), math.floor((py + ny) / 2))
			local bleed = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(0, math.floor(w + 7)), Rotation = math.deg(a), BackgroundColor3 = tint, BackgroundTransparency = 0.6, BorderSizePixel = 0, ZIndex = 42 }, web)
			local core = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(0, math.floor(w)), Rotation = math.deg(a), BackgroundColor3 = light, BorderSizePixel = 0, ZIndex = 43 }, web)
			local d = delay + i * 0.022
			task.delay(d, function()
				if core.Parent then
					tween(bleed, 0.045, { Size = UDim2.fromOffset(math.floor(len + 2), math.floor(w + 7)) })
					tween(core, 0.045, { Size = UDim2.fromOffset(math.floor(len + 2), math.floor(w)) })
				end
			end)
			if depth < 2 and math.random() < 0.33 then
				crackRay(nx, ny, a + math.rad(math.random(30, 62)) * (math.random() < 0.5 and -1 or 1), seg * 0.6, w, depth + 1, d)
			end
			px, py, ang = nx, ny, a
		end
	end
	-- a blow: the crushed spot, a ring of web around it, its rays, the light through it
	local function blow(x, y, size)
		local bloom = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Glow) or "", ImageColor3 = tint, ImageTransparency = 0.25, ZIndex = 42 }, web)
		tween(bloom, 0.35, { Size = UDim2.fromOffset(math.floor(560 * size), math.floor(560 * size)), ImageTransparency = 0.5 }, Enum.EasingStyle.Quint)
		local hole = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(math.floor(26 * size), math.floor(22 * size)), Rotation = math.random(0, 90), BackgroundColor3 = light, BorderSizePixel = 0, ZIndex = 43 }, web)
		make("UICorner", { CornerRadius = UDim.new(0.3, 0) }, hole)
		local n = math.random(7, 10)
		local angs = {}
		for i = 1, n do
			angs[i] = (i - 1) * (math.pi * 2 / n) + (math.random() - 0.5) * 0.5
			crackRay(x, y, angs[i], 70 * size, 4.5, 0, 0)
		end
		-- the web: chords between neighbouring rays, at two rings
		for _, r in ipairs({ 40 * size, 95 * size }) do
			for i = 1, n do
				local a1, a2 = angs[i], angs[i % n + 1] + (i == n and math.pi * 2 or 0)
				if math.random() < 0.8 then
					local rr = r * (0.85 + math.random() * 0.3)
					local x1, y1 = x + math.cos(a1) * rr, y + math.sin(a1) * rr
					local x2, y2 = x + math.cos(a2) * rr, y + math.sin(a2) * rr
					local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
					local chord = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(math.floor((x1 + x2) / 2), math.floor((y1 + y2) / 2)), Size = UDim2.fromOffset(math.floor(len), 2), Rotation = math.deg(math.atan2(y2 - y1, x2 - x1)), BackgroundColor3 = light, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 43 }, web)
					task.delay(0.08 + r / 900, function()
						if chord.Parent then
							chord.BackgroundTransparency = 0.15
						end
					end)
				end
			end
		end
		S.flash.BackgroundColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.5)
		S.flash.BackgroundTransparency = 0.55
		tween(S.flash, 0.25, { BackgroundTransparency = 1 })
		if mods.AudioController then
			mods.AudioController.play("SquallGlass", { volume = 0.7 + 0.3 * size, minGap = 0 })
			mods.AudioController.play("IronShieldBreak", { volume = 0.6, speed = 0.8, minGap = 0 })
			mods.AudioController.play("ScoreRumble", { volume = 0.5 + 0.3 * size, minGap = 0 })
		end
	end
	-- the arms (the jump's underworld arms, VFXController.newArm) in a viewport over the glass: each
	-- held on the camera's ray through its crack so it stays rooted there as it comes at you,
	-- leaning out from the crack, its palm toward you
	local VW = 2400
	local vp = make("ViewportFrame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(VW, 900), BackgroundTransparency = 1, Ambient = Color3.fromRGB(80, 60, 120), LightColor = light, LightDirection = Vector3.new(-0.3, -0.6, -1), ZIndex = 45 }, root)
	local cam = make("Camera", { FieldOfView = 50, CFrame = CFrame.new() }, vp)
	vp.CurrentCamera = cam
	local tanH = math.tan(math.rad(25))
	local function rayAt(px, py)
		return Vector3.new(((px + (VW - 1600) / 2) / (VW / 2) - 1) * tanH * (VW / 900), -(py / 450 - 1) * tanH, -1).Unit
	end
	local BLOWS = { { 0.65, 800, 430, 1 }, { 1.15, 540, 290, 0.8 }, { 1.6, 1070, 600, 0.9 } }
	local ARMS = { { 1, 200, 0 }, { 1, -20, 0.1 }, { 2, 150, 0.2 }, { 2, 250, 0.28 }, { 3, -40, 0.34 }, { 3, 40, 0.44 } }
	local CRAWL, ARMS_AT, LUNGE_AT = 1.25, 1.85, 3.45
	local arms = {}
	if mods.VFXController and mods.VFXController.newArm then
		for i, spec in ipairs(ARMS) do
			local b = BLOWS[spec[1]]
			local okA, m = pcall(mods.VFXController.newArm, 10.5 + math.random() * 2)
			if okA and m then
				local dir = rayAt(b[2], b[3])
				-- out: across the screen away from the crack (screen up is world +y)
				local oa = math.rad(spec[2] + math.random(-15, 15))
				local out = Vector3.new(math.cos(oa), math.sin(oa), 0)
				local up = (-dir * 0.5 + out * 0.87).Unit
				local palm = -dir - up * (-dir):Dot(up)
				m:PivotTo(CFrame.new(0, 0, 500))
				m.Parent = vp
				table.insert(arms, { m = m, dir = dir, up = up, palm = palm.Magnitude > 1e-3 and palm.Unit or Vector3.zAxis, at = ARMS_AT + spec[3], near = 15 + math.random() * 5, phase = i * 1.7, crawled = false })
			end
		end
	end
	local function placeArm(a, s, t)
		local base = a.dir * s
		local claw = CFrame.Angles(math.sin(t * 9 + a.phase) * 0.22, 0, math.sin(t * 6.5 + a.phase) * 0.18)
		a.m:PivotTo(CFrame.lookAt(base, base + a.palm, a.up) * claw)
	end
	if mods.AudioController then
		mods.AudioController.play("ScoreRumble", { volume = 0.35, speed = 0.7 })
	end
	local t0, struck, lunged = os.clock(), 0, false
	local alive2 = true
	while os.clock() - t0 < LUNGE_AT + 0.3 do
		if not alive(seq) then
			alive2 = false
			break
		end
		local t = os.clock() - t0
		-- the blows, and the shaking after each (and on, lower, while the arms come)
		while struck < #BLOWS and t >= BLOWS[struck + 1][1] do
			struck = struck + 1
			local b = BLOWS[struck]
			blow(b[2], b[3], b[4])
		end
		local since = struck > 0 and (t - BLOWS[struck][1]) or 99
		local shake = math.max(14 * math.max(0, 1 - since / 0.35), t >= ARMS_AT and 3 or 0)
		glass.Position = UDim2.new(0.5, math.random(-1, 1) * shake, 0.5, math.random(-1, 1) * shake * 0.7)
		for _, a in ipairs(arms) do
			if t >= a.at then
				if not a.crawled then
					a.crawled = true
					if mods.AudioController then
						mods.AudioController.play("FallenArms", { volume = 0.7, speed = 0.85 + math.random() * 0.3, minGap = 0.1 })
						mods.AudioController.play("FallenDirt", { volume = 0.5, minGap = 0.1 })
					end
				end
				-- crawling out in jerks, then at the end lunging for you
				local p = math.clamp((t - a.at) / CRAWL, 0, 1)
				local e = 1 - (1 - p) ^ 3 + math.sin(p * 30) * 0.025 * (1 - p)
				local s = 70 + (a.near - 70) * e
				if t >= LUNGE_AT then
					local l = math.clamp((t - LUNGE_AT) / 0.25, 0, 1)
					s = s + (3 - s) * l * l
				end
				placeArm(a, s, t)
			end
		end
		if t >= LUNGE_AT and not lunged then
			lunged = true
			if mods.AudioController then
				mods.AudioController.play("FallenArms", { volume = 1, speed = 0.7, minGap = 0 })
				mods.AudioController.play("Whoosh", { volume = 0.8, speed = 0.6, minGap = 0 })
			end
		end
		RunService.RenderStepped:Wait()
	end
	if alive2 then
		-- they have you: black, the glass gone, a laugh, the name
		S.flash.BackgroundColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.6)
		S.flash.BackgroundTransparency = 0.3
		tween(S.flash, 0.45, { BackgroundTransparency = 1 })
		vp:Destroy()
		glass.Visible = false
		if mods.AudioController then
			mods.AudioController.play("SinisterLaugh", { volume = 1 })
		end
		Extra.mythicTitle(seq, root, it, def, tint, 0.35)
	end
	root:Destroy()
	S.skip.Visible = skipWas
	return alive(seq)
end

-- An S+'s line on its recruit (the owner, 2026-10-15: "a little quote for each s+ recruitment",
-- after The Spike's): black, your avatar posed as them in the dark with their colour behind, and
-- their quote typed out in the middle; a click goes on. Returns false if the sequence was cancelled.
function Extra.quoteScreen(seq, charId, quote)
	local S = ui.seq
	local c = Roster.get(charId)
	local def = c and c.Ability and Config.Abilities[c.Ability]
	local color = (def and def.Color) or tierColor(c and c.Tier or "S+")
	local root = make("Frame", { Name = "Quote", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(4, 4, 8), BorderSizePixel = 0, ZIndex = 40 }, S.root)
	make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(1100, 1100), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Glow) or "", ImageColor3 = color, ImageTransparency = 0.7, ZIndex = 40 }, root)
	-- your avatar in their pose, dark against the glow
	local vp = make("ViewportFrame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), Size = UDim2.fromOffset(900, 900), BackgroundTransparency = 1, Ambient = Color3.fromRGB(40, 40, 52), LightColor = color, LightDirection = Vector3.new(0.6, -0.3, 0.7), ImageTransparency = 1, ZIndex = 41 }, root)
	local rig = mods.SceneController.cloneAvatar(false)
	if rig then
		rig.model.Parent = vp
		local AC = mods.AnimationController
		poseAt(rig, AC.poseJoints(ROLE_POSE[c and c.Role or "WS"] or "Cock") or AC.poseJoints("Cock"), 0, 200)
		local cam = make("Camera", { FieldOfView = 30, CFrame = CFrame.lookAt(Vector3.new(2.5, 3.6, -11.5), Vector3.new(0, 3.1, 0)) }, vp)
		vp.CurrentCamera = cam
	end
	tween(vp, 0.5, { ImageTransparency = 0.35 })
	local line = Gui.label(root, { Text = "", RichText = true, display = true, TextSize = 36, TextColor3 = Gui.CHALK, TextWrapped = true, TextStrokeTransparency = 0.5, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1200, 140), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 43 })
	local who = Gui.label(root, { Text = c and string.upper(c.Name) or "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, TextColor3 = color, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 80), Size = UDim2.fromOffset(600, 30), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 43 })
	local prompt = Gui.label(root, { Text = mods.PadNav.usingPad() and "Press A to continue" or "Click to continue", display = true, TextSize = 22, TextColor3 = Gui.DIM, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -60), Size = UDim2.fromOffset(600, 30), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 43 })
	-- typed out, a letter at a time (a click shows the rest at once)
	local full = '"' .. quote .. '"'
	seq.clicked = false
	local n = 0
	while n < #full and alive(seq) and not seq.clicked do
		n = n + 1
		line.Text = string.sub(full, 1, n)
		local ch = string.sub(full, n, n)
		local t0 = os.clock()
		local pause = (ch == "." or ch == ",") and 0.09 or 0.028
		while os.clock() - t0 < pause and alive(seq) and not seq.clicked do
			RunService.RenderStepped:Wait()
		end
	end
	line.Text = full
	tween(who, 0.35, { TextTransparency = 0 })
	tween(prompt, 0.35, { TextTransparency = 0 })
	if hold(seq, 0.35) then
		waitClick(seq, false)
	end
	root:Destroy()
	return alive(seq)
end

-- The Halloween cinematic's bats: black silhouettes beating across the sky in two flocks (more for
-- the Reaper), and a pale full moon behind the hitter. Returns { frame, list } or nil.
function Extra.cinBats(parent, hw, mythic)
	if not hw then
		return nil
	end
	local frame = make("Frame", { Name = "Bats", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 33 }, parent)
	local moon = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.6, 0.42), Size = UDim2.fromScale(0.36, 0.36), BackgroundColor3 = mythic and Color3.fromRGB(255, 236, 214) or Color3.fromRGB(255, 244, 220), BackgroundTransparency = 0.06, ZIndex = 32 }, frame)
	make("UIAspectRatioConstraint", { AspectRatio = 1 }, moon)
	Gui.round(moon)
	make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 200, 150)), Rotation = 60 }, moon)
	local list = {}
	local rng = Random.new()
	local img = Assets.id(Assets.Fx.Bat) or ""
	for i = 1, mythic and 16 or 11 do
		local size = rng:NextInteger(34, 96)
		local b = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Image = img, ImageColor3 = Color3.fromRGB(10, 6, 14), ZIndex = 33 }, frame)
		local scale = make("UIScale", { Scale = 1 }, b)
		table.insert(list, { image = b, scale = scale, y = 0.12 + rng:NextNumber() * 0.62, speed = 0.22 + rng:NextNumber() * 0.3, delay = (i % 2 == 0 and 0.5 or 0) + rng:NextNumber() * 0.8, flap = 9 + rng:NextNumber() * 5, wob = rng:NextNumber() * 6 })
	end
	return { frame = frame, list = list }
end

function Extra.flyBats(bats, t)
	if not bats then
		return
	end
	for _, b in ipairs(bats.list) do
		local x = -0.1 + (t - b.delay) * b.speed
		b.image.Visible = x > -0.1 and x < 1.15
		b.image.Position = UDim2.fromScale(x, b.y + 0.025 * math.sin(t * 3 + b.wob))
		b.scale.Scale = 0.75 + 0.25 * math.abs(math.sin(t * b.flap + b.wob)) -- the wingbeat
	end
end

-- The Winter recruit's snow (the owner, 2026-11-15: "a christmas recruit pull, thats blue, with snow
-- falling from the sky"): soft dots drifting down the whole screen, one in five a drawn snowflake
-- turning as it falls. Returns { frame, list }; Extra.fallSnow moves it.
function Extra.snowLayer(parent, count, z)
	local frame = make("Frame", { Name = "Snow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z }, parent)
	local img = Assets.image("IconSnowflake")
	local rng = Random.new()
	local list = {}
	for i = 1, count do
		local big = img ~= nil and i % 5 == 0
		local size = big and rng:NextInteger(22, 48) or rng:NextInteger(4, 11)
		local g
		if big then
			g = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Image = img, ImageColor3 = Color3.fromRGB(238, 247, 255), ImageTransparency = 0.1 + rng:NextNumber() * 0.35, ZIndex = z }, frame)
		else
			g = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.05 + rng:NextNumber() * 0.4, BorderSizePixel = 0, ZIndex = z }, frame)
			Gui.round(g)
		end
		table.insert(list, { gui = g, x = rng:NextNumber(), y0 = rng:NextNumber(), speed = (big and 0.07 or 0.1) + rng:NextNumber() * 0.13, sway = 0.008 + rng:NextNumber() * 0.02, phase = rng:NextNumber() * 6.28, spin = big and (rng:NextNumber() - 0.5) * 70 or 0 })
	end
	return { frame = frame, list = list }
end

function Extra.fallSnow(snow, t)
	if not snow then
		return
	end
	for _, s in ipairs(snow.list) do
		s.gui.Position = UDim2.fromScale(s.x + s.sway * math.sin(t * 1.3 + s.phase), (s.y0 + t * s.speed) % 1.1 - 0.05)
		if s.spin ~= 0 then
			s.gui.Rotation = t * s.spin
		end
	end
end

-- The Reaper's crescent: a violet slash sweeping across the screen as the scythe hits.
function Extra.cinSlash(parent)
	local slash = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.52, 0.46), Size = UDim2.fromScale(0.9, 0.9), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Slash) or "", ImageColor3 = Color3.fromRGB(150, 90, 255), Rotation = -60, ZIndex = 36 }, parent)
	make("UIAspectRatioConstraint", { AspectRatio = 1 }, slash)
	local core = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.8), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Slash) or "", ImageColor3 = Color3.fromRGB(235, 225, 255), ZIndex = 37 }, slash)
	tween(slash, 0.22, { Rotation = 20 }, Enum.EasingStyle.Quint)
	task.delay(0.12, function()
		tween(slash, 0.3, { ImageTransparency = 1 })
		tween(core, 0.24, { ImageTransparency = 1 })
	end)
	task.delay(0.5, function()
		slash:Destroy()
	end)
end

local cardRig = nil

local function showCard(kind, it)
	local K = ui.seq.card
	if it.win and it.kind == "Char" then
		kind = "Char"
	end
	local item, rarity, _, color = pullInfo(kind, it)
	K.root.Visible = true
	K.scale.Scale = 0.6
	tween(K.scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	K.rarity.Text = rarity:upper()
	K.rarity.TextColor3 = color
	K.artGrad.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.25), color:Lerp(Color3.new(0, 0, 0), 0.75))
	-- a Mythic card glows red at the edge
	if K.stroke then
		local mythic = rarity == "Mythic"
		K.stroke.Color = mythic and MYTHIC or Gui.WHITE
		K.stroke.Thickness = mythic and 3 or 1
		K.stroke.Transparency = mythic and 0 or 0.82
	end
	local pose = "ShowCool"
	if kind == "Char" and item and item.Char then
		local c = item.Char
		local def = c.Ability and Config.Abilities[c.Ability]
		K.name.Text = c.Name
		K.tier.Text = c.Tier
		K.tier.TextColor3 = tierColor(c.Tier)
		K.line.Text = string.format("%s, %d cm", roleName(c.Role), c.Height)
		K.ability.Text = def and def.Name or "No ability"
		K.ability.TextColor3 = def and def.Color or Gui.MUTED
		K.blurb.Text = def and def.Blurb or "Abilities come with S and S+ players."
		for stat, b in pairs(K.bars) do
			b.label.Visible, b.track.Visible, b.value.Visible = true, true, true
			b.fill.Size = UDim2.fromScale(math.clamp((c[stat] - Config.Stats.Min) / (Config.Stats.Ref - Config.Stats.Min), 0.03, 1), 1)
			b.fill.BackgroundColor3 = tierColor(c.Tier)
			b.value.Text = "max " .. c[stat]
		end
		pose = ROLE_POSE[c.Role] or "ShowCool"
		if pose == "Cock" then
			local style = profile().equip and profile().equip.Style
			if style and mods.AnimationController.poseJoints("Cock_" .. style) then
				pose = "Cock_" .. style
			end
		end
	elseif it.win then
		-- a Wild Card banner item: a grant lands in your profile at once, a winter cosmetic in the Locker
		local bk = SP.Banners[it.kind]
		local wskin = it.kind == "Skin" and Config.Halloween.Skins[it.key] or nil
		K.name.Text = item and item.Name or "?"
		K.tier.Text = ""
		K.line.Text = wskin and "Christmas skin" or (bk and bk.Name or (Config.Winter.Banner.Name .. " banner"))
		K.ability.Text = wskin and (Extra.HW.skinCharNames(it.key) .. "'s skin: swap it on his page") or (bk and "Equip it in the Locker" or "Added to your profile")
		K.ability.TextColor3 = Extra.WIN_GLOW.Rare
		K.blurb.Text = (wskin and wskin.Blurb) or (bk and bk.Blurb) or ("From the " .. Config.Winter.Name .. ".")
		for _, b in pairs(K.bars) do
			b.label.Visible, b.track.Visible, b.value.Visible = false, false, false
		end
	elseif it.hw then
		local skin = it.kind == "Skin" and Config.Halloween.Skins[it.key]
		local bk = SP.Banners[it.kind]
		K.name.Text = item and item.Name or "?"
		K.tier.Text = ""
		K.line.Text = skin and "Skin" or (it.kind == "Room" and "Home room" or (it.kind == "Card" and "Player card" or (bk and bk.Name or it.kind)))
		local roomDef = it.kind == "Room" and Extra.Rooms.get(it.key)
		K.ability.Text = skin and (Extra.HW.skinCharNames(it.key) .. "'s skin: swap it on his page") or (roomDef and "Home's background: put it on with Decorate" or (it.kind == "Card" and "Show it off: Locker > Cards" or "Equip it in the Locker"))
		K.ability.TextColor3 = skin and (skin.Tint or skin.Color) or Gui.GOLD_LIGHT
		K.blurb.Text = skin and skin.Blurb or (roomDef and roomDef.Blurb or (bk and bk.Blurb or ""))
		for _, b in pairs(K.bars) do
			b.label.Visible, b.track.Visible, b.value.Visible = false, false, false
		end
	else
		K.name.Text = item and item.Name or "?"
		K.tier.Text = ""
		K.line.Text = SP.Banners[kind].Name
		K.ability.Text = "Equip it in the Locker"
		K.ability.TextColor3 = Gui.GOLD_LIGHT
		K.blurb.Text = SP.Banners[kind].Blurb
		for _, b in pairs(K.bars) do
			b.label.Visible, b.track.Visible, b.value.Visible = false, false, false
		end
		if kind == "Style" and item and mods.AnimationController.poseJoints("Cock_" .. item.Key) then
			pose = "Cock_" .. item.Key
		end
	end
	local sell = Spins.sellValue(rarity)
	if it.win and not it.frag then
		K.foot.Text = it.dup and string.format("Duplicate: +%d %s", it.snow or 0, Config.Winter.Snow.Name) or "NEW"
		K.foot.TextColor3 = it.dup and Gui.MUTED or Extra.WIN_GLOW.Rare
	elseif it.hw then
		K.foot.Text = it.dup and string.format("Duplicate: +%d Candy", it.candy or 0) or "NEW"
		K.foot.TextColor3 = it.dup and Gui.MUTED or Color3.fromRGB(255, 160, 60)
	elseif it.dup and it.frag then
		K.foot.Text = string.format("Duplicate: +1 %s Fragment", it.frag)
		K.foot.TextColor3 = Gui.GOLD_LIGHT
	elseif it.dup then
		K.foot.Text = string.format("Duplicate: +%d VP", sell)
		K.foot.TextColor3 = Gui.MUTED
	elseif it.sold then
		K.foot.Text = string.format("Auto-sold: +%d VP", sell)
		K.foot.TextColor3 = Gui.MUTED
	else
		K.foot.Text = "NEW"
		K.foot.TextColor3 = Gui.GOLD_LIGHT
	end
	if it.pity then
		K.foot.Text = (it.pity == "pick" and "Your lucky pity pick!  " or "Pity!  ") .. K.foot.Text
	end
	-- your avatar in the pose
	if cardRig then
		cardRig.model:Destroy()
		cardRig = nil
	end
	cardRig = mods.SceneController.cloneAvatar(false)
	if cardRig then
		cardRig.model.Parent = K.world
		poseAt(cardRig, mods.AnimationController.poseJoints(pose), 0, 20)
		K.cam.CFrame = CFrame.lookAt(Vector3.new(4.5, 4.2, -11), Vector3.new(0, 3.2, 0))
		if it.hw and it.kind == "Skin" and mods.Skins then
			mods.Skins.prop(cardRig.model, it.key) -- a skin's card: your avatar with its piece (the scythe, the wing)
		end
	end
	if mods.AudioController then
		mods.AudioController.play(Spins.rarityRank(rarity) >= 4 and "RecruitRevealGold" or "RecruitReveal", { volume = 0.9 })
		if MenuController.recruitTheme == "Winter" then
			mods.AudioController.play("WinterBells", { volume = 0.6 }) -- (a Winter recruit's cards ring in)
		end
	end
end

local function hideCard()
	ui.seq.card.root.Visible = false
	if cardRig then
		cardRig.model:Destroy()
		cardRig = nil
	end
end

local function endSequence(seq)
	local S = ui.seq
	if seq then
		seq.cancelled = true
	end
	if seqActive == seq then
		seqActive = nil
	end
	S.root.Visible = false
	S.cin.root.Visible = false
	hideCard()
	if ui.pages[screen] then
		ui.pages[screen].Visible = true -- the screen comes back once the recruit is over
	end
	S.sparks:ClearAllChildren()
	mods.SceneController.clearBalls()
	MenuController.applyScene() -- back to the screen's own scene and shot
	MenuController.refresh()
end

local function playSequence(reveal)
	if seqActive then
		endSequence(seqActive)
	end
	MenuController.recruitTheme = reveal.theme
	if reveal.theme == "Halloween" and mods.HalloweenMenu and mods.HalloweenMenu.hideWindow then
		mods.HalloweenMenu.hideWindow() -- (back when it's over)
	end
	local seq = { stage = "open" }
	seqActive = seq
	local S = ui.seq
	local kind, items = reveal.banner, reveal.items or {}
	local colors, strength, best = {}, {}, 1
	local realGold = false -- a Legendary inside that isn't an S- (the owner: "change the s- recruit to green")
	for i, it in ipairs(items) do
		local _, _, rank, color = pullInfo(kind, it)
		colors[i] = color
		-- a Mythic glows hardest (and pulses red), a Legendary next
		strength[i] = rank >= 5 and 1.3 or (rank >= 4 and 1 or (rank == 3 and 0.65 or (rank == 2 and 0.4 or 0.2)))
		best = math.max(best, rank)
		if rank == 4 and color ~= Config.TierColors["S-"] then
			realGold = true
		end
	end
	local gold = best >= 4
	-- red for a Mythic, gold for a Legendary, green when the best inside is an S-; a Halloween recruit
	-- is orange whatever's inside (its cinematic tells a Legendary from the Reaper)
	local theme = reveal.theme
	local tone = best >= 5 and "mythic" or (gold and (realGold and "gold" or "green") or nil)
	if theme == "Halloween" then
		tone = "halloween"
	end
	-- a Winter recruit is blue with snow falling the whole way through; Jaja inside keeps it red
	if theme == "Winter" then
		if best < 5 then
			tone = "winter"
		end
		local snow = Extra.snowLayer(S.root, 54, 31)
		task.spawn(function()
			local t0 = os.clock()
			while alive(seq) do -- (until the sequence ends or is cut: endSequence)
				Extra.fallSnow(snow, os.clock() - t0)
				RunService.RenderStepped:Wait()
			end
			snow.frame:Destroy()
		end)
	end
	-- the recruit has the screen to itself: no menus, panels or buttons behind it
	for _, f in pairs(ui.pages) do
		f.Visible = false
	end
	ui.match.modal.root.Visible = false
	ui.odds.modal.root.Visible = false
	ui.help.root.Visible = false
	mods.UIController.closeSettings()
	S.root.Visible = true
	S.black.BackgroundTransparency = 0
	S.cont.Visible = false
	S.skip.Visible = true
	S.summary.Visible = false
	S.confirm.Visible = false
	S.cin.root.Visible = false
	hideCard()
	for _, c in ipairs(S.tray) do
		c.frame.Visible = false
	end

	-- 1. sparkles on black (red when a Mythic is inside, gold for a Legendary)
	sparkleBurst(tone)
	if mods.AudioController then
		mods.AudioController.play(gold and "RecruitOpenGold" or "RecruitOpen", { volume = gold and 0.5 or 0.7 })
		if tone == "mythic" then
			mods.AudioController.play("RecruitOpenMythic", { volume = 0.8 })
		end
		if theme == "Winter" then
			-- a Winter recruit opens on sleigh bells and a sparkle (the owner: "christmas themed")
			mods.AudioController.play("WinterSleigh", { volume = 0.7, seconds = 3 })
			mods.AudioController.play("WinterSparkle", { volume = 0.6, seconds = 3 })
		end
	end
	if not hold(seq, 1.15) then
		return
	end
	-- 2. the balls fall out of the sky into the ball cart (the owner, 2026-10-30: "maybe we can do a
	-- ball cart and the balls fall from the sky inside of it"): up the shaft of light, then down
	-- with them as they land
	mods.SceneController.show("gym")
	mods.SceneController.shot("cartSky")
	local dropTime = mods.SceneController.dropBalls(colors, strength)
	mods.SceneController.shot("cart", 1.1)
	local flySound = mods.AudioController and mods.AudioController.play("RecruitFly")
	tween(S.black, 0.35, { BackgroundTransparency = 1 })
	S.sparks:ClearAllChildren()
	local flew = hold(seq, dropTime)
	-- a skip, or the recruit closing, cuts the flight's sound short
	if flySound and (not flew or seq.skipping) then
		flySound:Destroy()
	end
	if not flew then
		return
	end
	-- 3. up out of the cart, lined up over the stage (in place at once after a skip)
	S.black.BackgroundTransparency = 1
	local rise = seq.skipping and 0 or 0.8
	mods.SceneController.shot("lineup", rise)
	mods.SceneController.lineUp(colors, strength, rise)
	if rise > 0 and not hold(seq, rise + 0.1) then
		return
	end
	S.cont.Text = mods.PadNav.usingPad() and "Press A to continue   (Y to skip)" or "Click to Continue"
	S.cont.Visible = true
	if not waitClick(seq, true) then
		return
	end
	S.cont.Visible = false
	-- 4. open them one by one; an S gets its cinematic and card first
	for i, it in ipairs(items) do
		local _, _, rank, color = pullInfo(kind, it)
		mods.SceneController.popBall(i, color)
		-- (Skip S, Skip S-: a character of that tier opens like the rest)
		local isChar = (kind == "Char" and not it.hw) or (it.win and it.kind == "Char")
		local tier = isChar and Roster.get(it.key) and Roster.get(it.key).Tier
		local skipped = (tier == "S" and State.settings.skipS) or (tier == "S-" and State.settings.skipSMinus)
		local big = (rank >= 5 or (rank == 4 and not skipped)) and not (it.win and it.kind == "Grant") -- (a grant of VP or spins opens like the rest)
		if big then
			seq.skipping = false -- a skip lands here
			local ok
			local sd = it.kind == "Skin" and Config.Halloween.Skins[it.key] or nil
			if sd and mods.WinterSkins and mods.WinterSkins.hasPull(sd.Pull) then
				ok = Extra.winterPull(seq, it, sd) -- (a Christmas skin: its own, WinterSkins)
			elseif isChar and it.key == "jaja" and mods.WinterSkins and mods.WinterSkins.hasPull("Joker") then
				-- Jaja: cards swirl in, circle the middle, and split open on him (WinterSkins' Joker)
				ok = Extra.winterPull(seq, it, { Name = "Jaja", Pull = "Joker", Tint = Color3.fromRGB(214, 30, 44), Sub = "S+ WING SPIKER  ·  FROM VOLLEYBALL EVOLVED" })
			elseif theme == "Halloween" and it.kind == "Skin" then
				if sd and sd.Pull == "Crack" then
					ok = Extra.crackPull(seq, it) -- (the Fallen Angel: the screen cracks, the arms crawl out)
				else
					ok = Extra.scythePull(seq, it) -- (a Mythic skin: the scythe cuts the screen open)
				end
			else
				ok = cinematic(seq, rank >= 5, theme, rank == 4 and color == Config.TierColors["S-"])
			end
			if not ok then
				return
			end
			seq.skipping = false
			local quote = isChar and Config.Quotes[it.key]
			if quote and not Extra.quoteScreen(seq, it.key, quote) then
				return
			end
		end
		fillTray(i, kind, it)
		if big or #items == 1 then
			showCard(kind, it)
			if not waitClick(seq, true) then
				return
			end
			hideCard()
		elseif not seq.skipping then
			if mods.AudioController then
				mods.AudioController.play("RecruitPop", { minGap = 0 })
			end
			if not hold(seq, 0.2) then
				return
			end
		end
	end
	-- 5. the results
	seq.skipping = false
	seq.stage = "results"
	S.skip.Visible = false
	local counts = {}
	for _, it in ipairs(items) do
		local _, rarity = pullInfo(kind, it)
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	local parts = {}
	for r = #Config.Rarity.Order, 1, -1 do
		local name = Config.Rarity.Order[r]
		if counts[name] then
			table.insert(parts, string.format('<font color="#%s">%d %s</font>', (Config.Rarity.PullGlow[name] or Spins.rarityColor(name)):ToHex(), counts[name], name))
		end
	end
	local dups, sold = 0, 0
	for _, it in ipairs(reveal.items or {}) do
		if it.dup then
			dups = dups + 1
		elseif it.sold then
			sold = sold + 1
		end
	end
	local from = (dups > 0 and sold > 0 and "duplicates and auto-sell") or (sold > 0 and "auto-sell") or "duplicates"
	local refund = (reveal.refund or 0) > 0 and not profile().dev and string.format("   +%d VP from %s", reveal.refund, from) or ""
	if theme == "Halloween" then
		refund = (reveal.candy or 0) > 0 and string.format('   <font color="#FF8A1E">+%d Candy from duplicates</font>', reveal.candy) or ""
	end
	if theme == "Winter" then
		refund = (reveal.snow or 0) > 0 and string.format('   <font color="#96DCFF">+%d %s from duplicates</font>', reveal.snow, Config.Winter.Snow.Name) or ""
	end
	S.summary.Text = table.concat(parts, "   ") .. refund
	S.summary.Visible = true
	S.confirm.Visible = true
	waitClick(seq, false)
	endSequence(seq)
	if theme == "Halloween" and mods.HalloweenMenu and mods.HalloweenMenu.open then
		mods.HalloweenMenu.open("Banner") -- back to the banner it came from
	end
	if type(reveal.after) == "function" then
		reveal.after() -- (the window it came from: WinterMenu's banner)
	end
end

Extra.playSequence = playSequence
-- (Studio only: setting workspace attribute TestPull to a Halloween skin key, e.g. "FallenAngel",
-- plays that skin's recruit pull through the real sequence, to check it on screen)
if RunService:IsStudio() then
	workspace:GetAttributeChangedSignal("TestPull"):Connect(function()
		local key = workspace:GetAttribute("TestPull")
		if key == "Winter" or key == "WinterJaja" then
			-- (a sample Wild Card recruit: "Winter" a x10 with a Legendary in it, "WinterJaja" Jaja alone)
			local sample = { { win = true, kind = "Char", key = "jaja", name = "Jaja", rarity = "Mythic" } }
			if key == "Winter" then
				sample = {}
				for i, def in ipairs({ { "60 VP", "Rare" }, { "1,500 Gold", "Rare" }, { "150 VP", "Epic" }, { "3,000 Gold", "Rare" }, { "Snowflake (sample)", "Legendary", "Ball" }, { "60 VP", "Rare" }, { "150 VP", "Epic" }, { "1 lucky spin", "Legendary" }, { "1,500 Gold", "Rare" }, { "60 VP", "Rare" } }) do
					sample[i] = { win = true, kind = def[3] or "Grant", key = "Sample" .. i, name = def[1], rarity = def[2] }
				end
			end
			task.spawn(playSequence, { banner = "Winter", theme = "Winter", items = sample, snow = 0 })
		end
		if type(key) == "string" and Config.Halloween.Skins[key] then
			if Config.Halloween.Skins[key].Limited == "Winter" then
				-- (a Christmas skin: as a Wild Card recruit)
				task.spawn(playSequence, { banner = "Winter", theme = "Winter", items = { { win = true, kind = "Skin", key = key, name = Config.Halloween.Skins[key].Name, rarity = "Mythic" } }, snow = 0 })
			else
				task.spawn(playSequence, { banner = "Halloween", theme = "Halloween", items = { { hw = true, kind = "Skin", key = key, name = Config.Halloween.Skins[key].Name, rarity = "Mythic" } } })
			end
		end
	end)
end

------------------------------------------------------------------------------------------
-- Players: the roster as cards (filter by role, favourites only, sort by tier or name), and a
-- page per player with its Growth (Gold on the four stats) and Information (its ability, its
-- role and its build's numbers). Laid out like The Spike's player screens.
------------------------------------------------------------------------------------------

local rosterRole = "All" -- All, WS, MB, SE
local rosterFav = false -- favourites only
local rosterSort = "Tier" -- Tier or Name
local teamMode = "3v3" -- the Players screen's team tab: 3v3, 2v2 or 1v1
local teamRole = nil -- the slot shown on the team card (nil: the one you play)
local picking = nil -- { mode, role, you } while a card click fills a team slot
local playerTab = "Growth" -- the player page's tab: Growth, Break, Info or Profile
-- A character's page, from outside the Players screen (the Halloween window's Reaper tab).
function Extra.openPlayer(id)
	if Roster.get(id) then
		selectedChar = id
		playerTab = "Growth"
		MenuController.go("player")
	end
end
local statStep = Config.Upgrades.Steps[1] -- the player page's + and - move a stat by this much

local function favs(prof)
	return prof.fav or {}
end

-- Points bought above each stat's starting value, and whether all four sit at their ceilings.
local function upgradeState(c, levels)
	local bought, maxed = 0, true
	for _, stat in ipairs(Config.Stats.Order) do
		local base = Characters.baseStat(c, stat)
		local cur = levels and levels[stat] or base
		bought = bought + math.max(0, cur - base)
		if cur < c[stat] then
			maxed = false
		end
	end
	return bought, maxed
end

local function rosterList(prof)
	local fav = favs(prof)
	local list = {}
	for _, c in ipairs(Roster) do
		-- (only the ones you have: the owner, "instead of showing all them, jus only show the ones
		-- you have")
		if owns(prof, "Char", c.Id) and (rosterRole == "All" or c.Role == rosterRole) and (not rosterFav or fav[c.Id]) then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		local oa, ob = owns(prof, "Char", a.Id), owns(prof, "Char", b.Id)
		if oa ~= ob then
			return oa
		end
		if rosterSort == "Name" then
			return a.Name < b.Name
		end
		local ta, tb = Characters.tierIndex(a.Tier) or 0, Characters.tierIndex(b.Tier) or 0
		if ta ~= tb then
			return ta > tb
		end
		return a.Name < b.Name
	end)
	return list
end

-- Card art: your own avatar in its role's pose (the bow-draw for wing spikers, a block for
-- middles, a set for setters), lit from the side like a trading card, posed once per role and
-- cloned into each card's ViewportFrame. You play every character as yourself, so the cards show
-- you. They exist before your avatar has loaded, so the art comes in on a later refresh.
local function angles(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local PORTRAIT = {
	-- the loading screen's bow-draw: the chest open to a side camera, the left arm pointing up
	WS = { pose = "Cock", joints = { Waist = angles(15, -30, 0), LeftShoulder = angles(150, 0, -10), LeftElbow = angles(4, 0, 0), RightShoulder = angles(120, 0, 70), RightElbow = angles(110, 0, 0) }, look = Vector3.new(1, 0.08, 0) },
	MB = { pose = "Block", look = Vector3.new(0.45, 0.1, -1) },
	SE = { pose = "SetCatch", look = Vector3.new(0.9, 0.1, -0.55) },
	Solo = { pose = "ShowReady", look = Vector3.new(0.5, 0.1, -1) },
}
local portraits = nil -- role -> { model, focus }

local function buildPortraits()
	local AC, SC = mods.AnimationController, mods.SceneController
	local char = player.Character
	if not (AC and SC and char and char:FindFirstChild("HumanoidRootPart") and player:HasAppearanceLoaded()) then
		return nil
	end
	local out = {}
	for role, def in pairs(PORTRAIT) do
		local rig = SC.cloneAvatar(false)
		if not rig then
			return nil
		end
		local joints = {}
		for k, v in pairs(AC.poseJoints(def.pose) or {}) do
			joints[k] = v
		end
		for k, v in pairs(def.joints or {}) do
			joints[k] = v
		end
		local hum = rig.model:FindFirstChildOfClass("Humanoid")
		local standY = (hum and hum.HipHeight or 2) + rig.root.Size.Y / 2
		AC.poseModel(rig, joints, CFrame.new(0, standY, 0))
		out[role] = { model = rig.model, focus = Vector3.new(0, standY + 0.7, 0), look = def.look.Unit }
	end
	return out
end

-- Put a role's silhouette into a card's viewport (upper body, framed from the role's side).
local function fillPortrait(vp, role)
	local art = portraits and (portraits[role] or portraits.WS)
	if not art or vp:FindFirstChildWhichIsA("Model") then
		return
	end
	local model = art.model:Clone()
	model.Parent = vp
	local cam = vp.CurrentCamera or make("Camera", { FieldOfView = 38 }, vp)
	vp.CurrentCamera = cam
	cam.CFrame = CFrame.lookAt(art.focus + art.look * 11, art.focus)
end

-- A character card: tier-coloured card stock with print grain and a glossy diagonal, the
-- silhouette, the tier badge and role top right, the name at the bottom, a star for favourites,
-- a lock over players you haven't recruited.
local function characterCard(parent, c)
	local color = tierColor(c.Tier)
	local b = make("TextButton", { Name = c.Id, BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.52), BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true }, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	Gui.halftone(b, { Size = UDim2.fromScale(1, 1), ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.78 })
	make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.74, 0.12), Size = UDim2.new(0, 56, 1.7, 0), Rotation = 32, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.9, BorderSizePixel = 0 }, b)
	local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 146, 160), LightColor = Color3.fromRGB(255, 244, 228), LightDirection = Vector3.new(-0.7, -0.8, 0.4) }, b)
	local shade = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.45), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, b)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) }) }, shade)
	local _, setBadge = Gui.tierBadge(b, 46, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8) })
	setBadge(c.Tier, color, false)
	Gui.label(b, { Text = c.Role, display = true, TextSize = 21, TextStrokeTransparency = 0.35, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 58), Size = UDim2.fromOffset(70, 24), TextXAlignment = Enum.TextXAlignment.Right })
	local plus = Gui.label(b, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 20, TextStrokeTransparency = 0.3, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 82), Size = UDim2.fromOffset(70, 22), TextXAlignment = Enum.TextXAlignment.Right })
	local tag = Gui.label(b, { Text = "", display = true, TextSize = 17, TextStrokeTransparency = 0.35, Position = UDim2.new(0, 10, 1, -78), Size = UDim2.new(1, -20, 0, 20) })
	local nameL = Gui.label(b, { Text = c.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, TextStrokeTransparency = 0.35, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0, 10, 1, -58), Size = UDim2.new(1, -20, 0, 34) })
	-- their ability under the name, in its colour (the owner, 2026-10-28, after the renames: "display
	-- the abilities below the name. i no longer recognize any of them")
	local ab = c.Ability and Config.Abilities[c.Ability]
	if ab then
		-- its icon on the left, in its colour (the owner, 2026-10-29: "display icons on the left side")
		Gui.iconImage(b, "Ability" .. c.Ability, 20, ab.Color or Gui.CHALK, { Position = UDim2.new(0, 9, 1, -25) })
		Gui.label(b, { Text = ab.Name, display = true, TextSize = 16, TextColor3 = ab.Color or Gui.CHALK, TextStrokeTransparency = 0.3, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0, 33, 1, -24), Size = UDim2.new(1, -43, 0, 18) })
	end
	local star = Gui.iconImage(b, "IconStar", 22, Gui.SIGNAL, { Position = UDim2.fromOffset(8, 8), Visible = false })
	local lock = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.42, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, b)
	Gui.iconImage(lock, "IconLock", 34, Gui.CHALK, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), ImageTransparency = 0.2, ZIndex = 3 })
	local edge = make("UIStroke", { Thickness = 2, Color = color, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	b.MouseEnter:Connect(function()
		edge.Transparency = 0
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	b.MouseLeave:Connect(function()
		edge.Transparency = b:GetAttribute("Playing") and 0 or 0.55
	end)
	return { button = b, vp = vp, edge = edge, tag = tag, plus = plus, star = star, lock = lock, color = color, role = c.Role, nameL = nameL, baseName = c.Name }
end

local function openPlayer(id)
	selectedChar = id
	playerTab = "Growth"
	MenuController.go("player")
end

local function buildPlayers()
	local p = page("players")
	mainChrome(p, "players")

	-- the roster panel on the right: sort, favourites, roles, then the cards
	local panel = make("Frame", {
		Name = "Roster",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -M, 0, 110),
		Size = UDim2.new(0.5, 0, 1, -110 - M),
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.22,
		BorderSizePixel = 0,
	}, p)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	local sortB, sortL = hairButton(panel, { Name = "Sort", Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(176, 46) }, "", 21)
	onClick(sortB, function()
		rosterSort = rosterSort == "Tier" and "Name" or "Tier"
		MenuController.refresh()
	end)
	local favB = Gui.cardButton(panel, { Name = "Favorites", Position = UDim2.fromOffset(202, 14), Size = UDim2.fromOffset(46, 46) })
	local favIcon = Gui.iconImage(favB, "IconStar", 26, Gui.DIM, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	onClick(favB, function()
		rosterFav = not rosterFav
		MenuController.refresh()
	end)
	-- admins: every stat of every player you own to its ceiling (the owner, 2026-10-29: "give me a
	-- max every character button", "admin only"); a second press within 3 s does it
	local maxAllB, maxAllL = hairButton(panel, { Name = "MaxAll", Position = UDim2.fromOffset(258, 14), Size = UDim2.fromOffset(150, 46), Visible = false }, "Max all", 19)
	Extra.maxAll = { button = maxAllB, label = maxAllL }
	onClick(maxAllB, function()
		if Extra.maxAllArmed and os.clock() - Extra.maxAllArmed < 3 then
			Extra.maxAllArmed = nil
			maxAllL.Text = "Max all"
			sendProfile("adminMaxAll")
			return
		end
		Extra.maxAllArmed = os.clock()
		maxAllL.Text = "Press again"
		task.delay(3.1, function()
			if Extra.maxAllArmed and os.clock() - Extra.maxAllArmed >= 3 then
				Extra.maxAllArmed = nil
				maxAllL.Text = "Max all"
			end
		end)
	end)
	local roleItems = { { key = "All", text = "All", width = 76 } }
	for _, r in ipairs({ "WS", "MB", "SE" }) do
		table.insert(roleItems, { key = r, text = Config.Roles[r].Short, width = 76 })
	end
	local _, setRole = Gui.chips(panel, roleItems, { Name = "Roles", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 14), Size = UDim2.fromOffset(4 * 76 + 24, 46) }, function(key)
		click("UISelect")
		rosterRole = key
		MenuController.refresh()
	end)
	local count = Gui.label(panel, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(18, 68), Size = UDim2.new(1, -36, 0, 20) })
	local grid = make("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(12, 96),
		Size = UDim2.new(1, -24, 1, -108),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Gui.DIM,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, panel)
	make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4) }, grid)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(172, 212), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	local cards = {}
	for _, c in ipairs(Roster) do
		local card = characterCard(grid, c)
		onClick(card.button, function()
			local pk = picking
			if not pk then
				openPlayer(c.Id)
				return
			end
			if not owns(profile(), "Char", c.Id) then
				toast("Recruit " .. c.Name .. " first")
				return
			end
			if pk.you then
				picking = nil
				sendProfile("select", c.Id)
			elseif c.Role ~= pk.role then
				toast(string.format("That slot needs a %s", string.lower(Config.Roles[pk.role].Name)))
			else
				picking = nil
				sendProfile("teamPick", pk.mode, pk.role, c.Id)
			end
		end)
		cards[c.Id] = card
	end
	local empty = Gui.label(panel, { Text = "No favourites here yet. Open a player and press Favorite.", TextSize = 18, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(40, 140), Size = UDim2.new(1, -80, 0, 60), TextXAlignment = Enum.TextXAlignment.Center, Visible = false })

	-- while a team slot is being filled: what's being picked, and a way out
	local pickLine = Gui.label(panel, { Text = "", display = true, TextSize = 18, TextColor3 = Gui.SIGNAL, Position = UDim2.fromOffset(18, 64), Size = UDim2.new(1, -150, 0, 26), Visible = false })
	local pickCancel = hairButton(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 62), Size = UDim2.fromOffset(110, 30), Visible = false }, "Cancel", 16)
	onClick(pickCancel, function()
		picking = nil
		MenuController.refresh()
	end)

	-- left: your teams, one per mode. The roles down the side (the one you play marked YOU), and
	-- the chosen slot's card: the character, height, tier, the four stats and the ability. Your
	-- AI teammates play the characters you pick here (a random roster player when you don't).
	local teams = Gui.card(p, { Name = "Teams", Position = UDim2.fromOffset(M, 110), Size = UDim2.new(0, 560, 1, -110 - M - 132 - 16) })
	Extra.teamsPanel = teams -- (placeHeaders keeps it under the AFK and Help pills)
	Gui.label(teams,{ Text = "Your teams", display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, Position = UDim2.fromOffset(18, 10), Size = UDim2.fromOffset(220, 34) })
	local _, setMode = Gui.tabs(teams, { { key = "3v3", text = "3v3" }, { key = "2v2", text = "2v2" }, { key = "1v1", text = "1v1" } }, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 8), Size = UDim2.fromOffset(300, 44) }, function(key)
		click("UISelect")
		teamMode = key
		teamRole = nil
		picking = nil
		MenuController.refresh()
	end)
	local roleButtons = {}
	for i = 1, 3 do
		local b = make("TextButton", { Position = UDim2.fromOffset(12, 60 + (i - 1) * 104), Size = UDim2.fromOffset(92, 96), BackgroundColor3 = Gui.NAVY, BackgroundTransparency = 0.5, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, teams)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
		local bar = make("Frame", { Size = UDim2.new(0, 4, 1, -16), Position = UDim2.fromOffset(0, 8), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, Visible = false }, b)
		local roleL = Gui.label(b, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 18), TextXAlignment = Enum.TextXAlignment.Center })
		local who = Gui.label(b, { Text = "", display = true, TextSize = 14, Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 60), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
		local rb = { button = b, bar = bar, role = roleL, who = who }
		Gui.pressSound(b, "UISelect", function()
			return rb.key ~= nil
		end)
		b.MouseButton1Click:Connect(function()
			if rb.key then
				click("UISelect")
				teamRole = rb.key
				MenuController.refresh()
			end
		end)
		roleButtons[i] = rb
	end
	local card = make("Frame", { Position = UDim2.fromOffset(116, 60), Size = UDim2.new(1, -130, 1, -72), BackgroundTransparency = 1 }, teams)
	local cName = Gui.label(card, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 40, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -96, 0, 46), TextTruncate = Enum.TextTruncate.AtEnd })
	local cRole = Gui.label(card, { Text = "", display = true, TextSize = 18, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(0, 4), Size = UDim2.fromOffset(60, 20) })
	local cLine = Gui.label(card, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, RichText = true, Position = UDim2.fromOffset(2, 48), Size = UDim2.new(1, -96, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	local cBadge, setCBadge = Gui.tierBadge(card, 76, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 0) })
	local statRows = {}
	for i, stat in ipairs(Config.Stats.Order) do
		local row = make("Frame", { Position = UDim2.fromOffset(0, 92 + (i - 1) * 56), Size = UDim2.new(1, -6, 0, 50), BackgroundTransparency = 1 }, card)
		Gui.iconImage(row, "Icon" .. stat, 28, Gui.CHALK, { Position = UDim2.fromOffset(0, 2) })
		Gui.label(row, { Text = stat, display = true, TextSize = 21, Position = UDim2.fromOffset(38, 0), Size = UDim2.fromOffset(140, 30) })
		local value = Gui.label(row, { Text = "", display = true, TextSize = 21, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(140, 30), TextXAlignment = Enum.TextXAlignment.Right })
		local track = make("Frame", { Position = UDim2.fromOffset(38, 34), Size = UDim2.new(1, -38, 0, 8), BackgroundColor3 = Color3.fromRGB(44, 48, 64), BorderSizePixel = 0 }, row)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, track)
		local cap = make("Frame", { Size = UDim2.fromScale(0.8, 1), BackgroundColor3 = Color3.fromRGB(78, 84, 106), BorderSizePixel = 0 }, track)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, cap)
		local fill = make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, track)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)
		make("UIGradient", { Color = ColorSequence.new(Gui.SIGNAL, Color3.fromRGB(255, 150, 30)) }, fill)
		statRows[stat] = { row = row, value = value, cap = cap, fill = fill }
	end
	local cAbility = Gui.label(card, { Text = "", display = true, TextSize = 20, RichText = true, Position = UDim2.fromOffset(0, 92 + 4 * 56 + 4), Size = UDim2.new(1, -6, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd })
	local cNote = Gui.label(card, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(0, 92 + 4 * 56 + 30), Size = UDim2.new(1, -6, 0, 40) })
	local pickB, pickL = actionPlate(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -4), Size = UDim2.fromOffset(170, 46) }, "Pick", 21)
	local clearB = hairButton(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 184, 1, -4), Size = UDim2.fromOffset(110, 46) }, "Clear", 19)
	onClick(pickB, function()
		local slot = ui.players.slot
		if not slot then
			return
		end
		picking = { mode = teamMode, role = slot.role, you = slot.you }
		rosterRole = slot.you and "All" or slot.role
		rosterFav = false
		MenuController.refresh()
	end)
	onClick(clearB, function()
		local slot = ui.players.slot
		if slot and not slot.you then
			picking = nil
			sendProfile("teamPick", teamMode, slot.role, "")
		end
	end)

	-- bottom left, under your avatar: who you play now, and a way into their page
	local now = Gui.card(p, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, M, 1, -M), Size = UDim2.fromOffset(470, 132) })
	Gui.label(now, { Text = "Playing now", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.MAGENTA, Position = UDim2.fromOffset(122, 12), Size = UDim2.fromOffset(200, 18) })
	local _, setNowBadge = Gui.tierBadge(now, 88, { Position = UDim2.fromOffset(18, 22) })
	local nowName = Gui.label(now, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 40, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(120, 30), Size = UDim2.fromOffset(200, 46) })
	local nowLine = Gui.label(now, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(122, 80), Size = UDim2.fromOffset(200, 20) })
	local open = actionPlate(now, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(128, 48) }, "Details", 22)
	onClick(open, function()
		openPlayer(profile().char or player:GetAttribute("CharId"))
	end)

	ui.players = {
		pickLine = pickLine,
		pickCancel = pickCancel,
		setMode = setMode,
		roleButtons = roleButtons,
		cName = cName,
		cRole = cRole,
		cLine = cLine,
		cBadge = cBadge,
		setCBadge = setCBadge,
		statRows = statRows,
		cAbility = cAbility,
		cNote = cNote,
		pickB = pickB,
		pickL = pickL,
		clearB = clearB,
		cards = cards,
		count = count,
		sortL = sortL,
		favIcon = favIcon,
		setRole = setRole,
		empty = empty,
		setNowBadge = setNowBadge,
		nowName = nowName,
		nowLine = nowLine,
	}
end

-- The role you play in a team of `mode`: your character's, if the team has it (else the first
-- slot, the way players claim roles in a match).
local function youRole(prof, mode)
	local roles = Court.roles(Court.teamSize(mode) or 3)
	local c = Roster.get(prof.char or "") or Roster.get(Roster.Starters[1])
	if #roles == 1 then
		return roles[1]
	end
	return table.find(roles, c.Role) and c.Role or roles[1]
end

local function refreshTeams(prof)
	local pl = ui.players
	local roles = Court.roles(Court.teamSize(teamMode) or 3)
	local mine = youRole(prof, teamMode)
	if not teamRole or not table.find(roles, teamRole) then
		teamRole = mine
	end
	pl.setMode(teamMode)
	local picks = (prof.teams and prof.teams[teamMode]) or {}
	local you = Roster.get(prof.char or "") or Roster.get(Roster.Starters[1])
	for i, rb in ipairs(pl.roleButtons) do
		local role = roles[i]
		rb.key = role
		rb.button.Visible = role ~= nil
		if role then
			local on = role == teamRole
			rb.role.Text = role == "Solo" and "1v1" or Config.Roles[role].Short
			rb.role.TextColor3 = on and Gui.SIGNAL or Gui.CHALK
			rb.bar.Visible = on
			rb.button.BackgroundTransparency = on and 0.15 or 0.5
			local pick = Roster.get(picks[role] or "")
			if role == mine then
				rb.who.Text = "YOU"
				rb.who.TextColor3 = Gui.SIGNAL
			else
				rb.who.Text = pick and Extra.myName(prof, pick) or "Random"
				rb.who.TextColor3 = pick and Gui.CHALK or Gui.DIM
			end
		end
	end
	-- the card
	local isYou = teamRole == mine
	local c = isYou and you or Roster.get(picks[teamRole] or "")
	pl.slot = { role = teamRole, you = isYou }
	for _, row in pairs(pl.statRows) do
		row.row.Visible = c ~= nil
	end
	pl.cBadge.Visible = c ~= nil
	pl.clearB.Visible = not isYou and c ~= nil
	pl.pickL.Text = isYou and "Change" or (c and "Swap" or "Pick")
	if not c then
		pl.cName.Text = "Random AI"
		pl.cRole.Visible = false
		pl.cLine.Text = "A roster " .. string.lower(Config.Roles[teamRole].Name) .. " at the lobby's bot level"
		pl.cAbility.Text = ""
		pl.cNote.Text = "Pick one of your players and they take this spot whenever bots fill your " .. teamMode .. " team."
		return
	end
	pl.cName.Text = Extra.myName(prof, c)
	pl.cRole.Visible = true
	pl.cRole.Text = c.Role
	pl.cRole.Position = UDim2.fromOffset(math.min(pl.cName.TextBounds.X + 8, 330), 4)
	local lv = prof.levels and prof.levels[c.Id]
	local _, maxed = upgradeState(c, lv)
	pl.setCBadge(c.Tier, tierColor(c.Tier), maxed)
	local tagText = Extra.breakTag(prof, c.Id)
	pl.cLine.Text = string.format("%d cm   %s%s", c.Height, isYou and '<font color="#FFD21F">You</font>' or "AI teammate", tagText ~= "" and ('   <font color="#FFD21F"><b>' .. tagText .. "</b></font>") or "")
	local span = Config.Stats.Ref - Config.Stats.Min
	for stat, row in pairs(pl.statRows) do
		local cur = lv and lv[stat] or Characters.baseStat(c, stat)
		local ceil = c[stat]
		row.value.Text = cur >= ceil and string.format("MAX / %d", ceil) or string.format("%d / %d", cur, ceil)
		row.value.TextColor3 = cur >= ceil and Gui.SIGNAL or Gui.CHALK
		row.cap.Size = UDim2.fromScale(math.clamp((ceil - Config.Stats.Min) / span, 0, 1), 1)
		row.fill.Size = UDim2.fromScale(math.clamp((cur - Config.Stats.Min) / span, 0, 1), 1)
	end
	local def = c.Ability and Config.Abilities[c.Ability]
	if def then
		pl.cAbility.Text = string.format('<font color="#%s">%s</font>', def.Color:ToHex(), def.Name)
		if isYou then
			pl.cNote.Text = def.Active and (def.Kind and (def.Kind .. ", and Q for " .. (def.ActiveName or "its active")) or "Active: press Q") or def.Kind or "Passive"
		else
			pl.cNote.Text = def.Active and ((def.AiNote and def.ActiveName) and (def.AiNote .. "; you pop " .. def.ActiveName .. " with 1 or 2") or "Active: you pop it with 1 or 2 in a match (your AI never does)") or def.AiNote or "Passive: it works on its own"
		end
	else
		pl.cAbility.Text = ""
		pl.cNote.Text = ""
	end
end

local function refreshPlayers(prof)
	local pl = ui.players
	refreshTeams(prof)
	pl.pickLine.Visible = picking ~= nil
	pl.pickCancel.Visible = picking ~= nil
	pl.count.Visible = picking == nil
	if picking then
		local what = picking.you and "the player you play" or string.format("your %s %s", picking.mode, string.lower(Config.Roles[picking.role].Name))
		pl.pickLine.Text = "Pick " .. what .. ": click a card"
	end
	if not portraits then
		portraits = buildPortraits()
	end
	local current = prof.char or player:GetAttribute("CharId")
	local fav = favs(prof)
	local list = rosterList(prof)
	local shownIds = {}
	for i, c in ipairs(list) do
		shownIds[c.Id] = i
	end
	local have, total = ownedCount(prof, "Char")
	pl.count.Text = string.format("%d of %d recruited. Showing %d.", have, total, #list)
	pl.sortL.Text = "Sort: " .. rosterSort
	pl.favIcon.ImageColor3 = rosterFav and Gui.SIGNAL or Gui.DIM
	Extra.maxAll.button.Visible = prof.admin == true
	pl.setRole(rosterRole)
	pl.empty.Visible = #list == 0
	for id, card in pairs(pl.cards) do
		local c = Roster.get(id)
		local order = shownIds[id]
		card.button.Visible = order ~= nil
		card.button.LayoutOrder = order or 999
		if portraits then
			fillPortrait(card.vp, card.role)
		end
		local mine = owns(prof, "Char", id)
		card.lock.Visible = not mine
		local look = mine and prof.looks and prof.looks[id] or nil
		card.nameL.Text = (look and look.n) or card.baseName
		card.plus.Text, card.plus.TextColor3 = Extra.breakTag(mine and prof or nil, id)
		local playing = id == current
		card.button:SetAttribute("Playing", playing)
		if playing then
			card.tag.Text = "Playing"
			card.tag.TextColor3 = Gui.SIGNAL
		elseif table.find(Roster.Starters, id) then
			card.tag.Text = "Starter"
			card.tag.TextColor3 = Gui.CHALK
		else
			card.tag.Text = ""
		end
		card.edge.Color = playing and Gui.SIGNAL or card.color
		card.edge.Thickness = playing and 3 or 2
		card.edge.Transparency = playing and 0 or 0.55
		card.star.Visible = fav[id] == true
	end
	local c = Roster.get(current) or Roster.get(Roster.Starters[1])
	local def = c.Ability and Config.Abilities[c.Ability]
	local _, maxed = upgradeState(c, prof.levels and prof.levels[c.Id] or nil)
	pl.setNowBadge(c.Tier, tierColor(c.Tier), maxed)
	pl.nowName.Text = Extra.myName(prof, c)
	local nowTag = Extra.breakTag(prof, c.Id)
	pl.nowLine.Text = string.format("%s%s / %d cm%s", c.Role, nowTag ~= "" and (' <font color="#FFD21F"><b>' .. nowTag .. "</b></font>") or "", c.Height, def and string.format(' / <font color="#%s">%s</font>', def.Color:ToHex(), def.Name) or "")
end

-- A player's page: back to the roster top left, your avatar in the room, and the panel on the
-- right with the badge, name, Play and Favorite, and the Growth and Information tabs.
local function buildPlayer()
	local p = page("player")
	local top = make("Frame", { Size = UDim2.fromOffset(560, 56), Position = UDim2.fromOffset(M, 24), BackgroundTransparency = 1 }, p)
	local back = make("TextButton", { Size = UDim2.fromOffset(56, 56), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, top)
	local arrow = Gui.iconImage(back, "IconBack", 38, Gui.CHALK, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	back.MouseEnter:Connect(function()
		arrow.ImageColor3 = Gui.SIGNAL
	end)
	back.MouseLeave:Connect(function()
		arrow.ImageColor3 = Gui.CHALK
	end)
	onClick(back, function()
		MenuController.go("players")
	end)
	back:SetAttribute("NavSkipFirst", true)
	mods.PadNav.set(p, "back", function()
		MenuController.go("players")
	end)
	currencyStrip(top, { Position = UDim2.fromOffset(72, 8) })
	ui.strips = ui.strips or {}
	table.insert(ui.strips, top)

	local panel = make("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -M, 0, 24),
		Size = UDim2.new(0.5, 0, 1, -24 - M),
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.16,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, p)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	Gui.halftone(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.6, 0, 0, 170), ImageColor3 = Gui.CHALK, ImageTransparency = 0.95 })

	-- the character's skins (The Spike's player screen: a skin card on the left with Apply, swapped
	-- at will; the owner, 2026-10-15: "make the skin kind of like this, where you can swap at
	-- will"): Default and each skin that fits (the Reaper is Jaeil's), a picture, its name and Apply
	local skinCard = make("Frame", { Name = "Skins", Position = UDim2.new(0, M, 0, 104), Size = UDim2.fromOffset(372, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.18, BorderSizePixel = 0, Visible = false }, p)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, skinCard)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, skinCard)
	make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12) }, skinCard)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, skinCard)
	local skinHead = make("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, LayoutOrder = 0 }, skinCard)
	Gui.iconImage(skinHead, "IconLocker", 22, Gui.CHALK, { Position = UDim2.fromOffset(0, 2) })
	Gui.label(skinHead, { Text = "SKIN", display = true, weight = Enum.FontWeight.Heavy, TextSize = 20, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -30, 1, 0) })
	local function skinRow(order, key)
		local def = key and Config.Halloween.Skins[key]
		local color = def and def.Tint or Gui.CHALK
		local r = make("Frame", { Size = UDim2.new(1, 0, 0, 68), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, LayoutOrder = order }, skinCard)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		local edge = make("UIStroke", { Color = color, Thickness = 2, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, r)
		-- the picture: your headshot for Default; the skin's own piece in 3D (the scythe)
		local pic = make("Frame", { Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(56, 56), BackgroundColor3 = def and Color3.fromRGB(16, 10, 30) or Color3.fromRGB(30, 34, 48), BorderSizePixel = 0, ClipsDescendants = true }, r)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, pic)
		local lock = nil
		if def then
			make("UIGradient", { Color = ColorSequence.new(color:Lerp(Color3.new(0, 0, 0), 0.45), Color3.fromRGB(8, 6, 14)), Rotation = 90 }, pic)
			local vp = make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 150, 170), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.5, -1, -0.4) }, pic)
			local ok, sc = pcall(function()
				return mods.Skins and mods.Skins.newPiece(key)
			end)
			if ok and sc then
				sc:PivotTo(CFrame.new())
				sc.Parent = vp
				local cf, size = sc:GetBoundingBox()
				local cam = make("Camera", { FieldOfView = 30 }, vp)
				vp.CurrentCamera = cam
				local dist = math.max(size.X, size.Y, size.Z) * 1.9
				cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist, dist * 0.12, 0), cf.Position)
			end
			lock = Gui.iconImage(pic, "IconLock", 24, Gui.CHALK, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
		else
			make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=150&h=150" }, pic)
		end
		local name = Gui.label(r, { Text = def and def.Name or "Default", display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Position = UDim2.fromOffset(72, 8), Size = UDim2.new(1, -72 - 118, 0, 26), TextTruncate = Enum.TextTruncate.AtEnd })
		local sub = Gui.label(r, { Text = "", TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(72, 36), Size = UDim2.new(1, -72 - 118, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
		local apply, applyL = actionPlate(r, { Name = "Apply" .. (key or "Default"), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(108, 44) }, "Apply", 18)
		local row = { frame = r, edge = edge, name = name, sub = sub, apply = apply, applyL = applyL, lock = lock, key = key, color = color }
		onClick(apply, function()
			local c = selectedChar and Roster.get(selectedChar)
			if not c or not apply.Active then
				return
			end
			if row.action == "winter" then
				-- a Christmas skin: to where it's got (the Pass, the calendar, the shop, the missions)
				if mods.WinterMenu then
					mods.WinterMenu.open(row.winterTab)
				end
				return
			end
			if row.action == "get" then
				local hwMenu = mods.HalloweenMenu
				if hwMenu and hwMenu.open then
					hwMenu.open("Banner")
				end
				return
			end
			click("UISelect")
			local on = Extra.HW.skinOf(profile().skins, c.Id)
			if key then
				sendProfile("skin", "on", c.Id, key)
			elseif on then
				sendProfile("skin", "off", c.Id, on)
			end
		end)
		return row
	end
	Extra.skinRows = { skinRow(1, nil) }
	for i, key in ipairs(Config.Halloween.SkinOrder) do
		Extra.skinRows[i + 1] = skinRow(i + 1, key)
	end
	Extra.skinCard = skinCard

	-- header: the badge, the name and its line, Play and Favorite
	local _, setBadge = Gui.tierBadge(panel, 96, { Position = UDim2.fromOffset(22, 18) })
	local name = Gui.label(panel, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 54, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(134, 16), Size = UDim2.new(1, -134 - 206, 0, 60) })
	local line = Gui.label(panel, { Text = "", TextSize = 19, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(136, 78), Size = UDim2.new(1, -136 - 206, 0, 24) })
	local function squareAction(x, iconKey, caption)
		local b = Gui.cardButton(panel, { Name = caption, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, x, 0, 18), Size = UDim2.fromOffset(88, 88) })
		local icon = Gui.iconImage(b, iconKey, 34, Gui.CHALK, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12) })
		local l = Gui.label(b, { Text = caption, display = true, TextSize = 18, Position = UDim2.new(0, 0, 1, -32), Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Center })
		return b, icon, l
	end
	local play, playIcon, playL = squareAction(-112, "IconPlayers", "Play")
	local fav, favIcon, favL = squareAction(-16, "IconStar", "Favorite")
	onClick(play, function()
		local prof = profile()
		if not selectedChar then
			return
		end
		if owns(prof, "Char", selectedChar) then
			Net.get("Profile"):FireServer("select", selectedChar)
		else
			goRecruit()
		end
	end)
	onClick(fav, function()
		if selectedChar then
			Net.get("Profile"):FireServer("favorite", selectedChar, not favs(profile())[selectedChar])
		end
	end)

	local _, setTab = Gui.tabs(panel, { { key = "Growth", text = "Growth" }, { key = "Break", text = "Breakthrough" }, { key = "Info", text = "Information" }, { key = "Profile", text = "Profile" }, { key = "Mastery", text = "Mastery" }, { key = "Style", text = "Style" } }, { Name = "Tabs", Position = UDim2.fromOffset(16, 120), Size = UDim2.new(1, -32, 0, 52) }, function(key)
		click("UISelect")
		playerTab = key
		MenuController.refresh()
	end)

	-- Growth: the four stats with their bars, + and - by the chosen step, and the build's numbers
	local growth = make("Frame", { Position = UDim2.fromOffset(0, 184), Size = UDim2.new(1, 0, 1, -184), BackgroundTransparency = 1 }, panel)
	Gui.label(growth, { Text = "Gold raises each stat up to this player's ceiling.", TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(22, 10), Size = UDim2.new(1, -310, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	local stepItems = {}
	for _, n in ipairs(Config.Upgrades.Steps) do
		table.insert(stepItems, { key = n, text = n == Config.Upgrades.MaxStep and "Max" or ("x" .. n), width = 58 })
	end
	local _, setStep = Gui.chips(growth, stepItems, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 2), Size = UDim2.fromOffset(#stepItems * 66, 36) }, function(key)
		click("UISelect")
		statStep = key
		MenuController.refresh()
	end)
	local rows = {}
	for i, stat in ipairs(Config.Stats.Order) do
		local row = make("Frame", { Position = UDim2.fromOffset(16, 50 + (i - 1) * 76), Size = UDim2.new(1, -32, 0, 68), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0 }, growth)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, row)
		Gui.iconImage(row, "Icon" .. stat, 34, Gui.CHALK, { Position = UDim2.fromOffset(12, 17) })
		Gui.label(row, { Text = stat, display = true, TextSize = 24, Position = UDim2.fromOffset(58, 0), Size = UDim2.fromOffset(110, 68) })
		local cost = Gui.label(row, { Text = "", TextSize = 13, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(170, 10), Size = UDim2.new(1, -170 - 250, 0, 16) })
		local track = make("Frame", { Position = UDim2.fromOffset(170, 34), Size = UDim2.new(1, -170 - 250, 0, 10), BackgroundColor3 = Color3.fromRGB(44, 48, 64), BorderSizePixel = 0 }, row)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, track)
		local cap = make("Frame", { Size = UDim2.fromScale(0.8, 1), BackgroundColor3 = Color3.fromRGB(78, 84, 106), BorderSizePixel = 0 }, track)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, cap)
		local fill = make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, track)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)
		make("UIGradient", { Color = ColorSequence.new(Gui.SIGNAL, Color3.fromRGB(255, 150, 30)) }, fill)
		local value = Gui.label(row, { Text = "", display = true, TextSize = 22, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -124, 0.5, 0), Size = UDim2.fromOffset(116, 30), TextXAlignment = Enum.TextXAlignment.Right })
		local plusB, plusL = Gui.squareButton(row, "+", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -62, 0.5, 0), Size = UDim2.fromOffset(52, 52) })
		local minusB, minusL = Gui.squareButton(row, "-", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(52, 52) })
		Gui.pressSound(plusB, "UITick", function()
			return selectedChar ~= nil and plusB.Active
		end)
		Gui.pressSound(minusB, "UITick", function()
			return selectedChar ~= nil and minusB.Active
		end)
		plusB.MouseButton1Click:Connect(function()
			if selectedChar and plusB.Active then
				click("UITick")
				sendProfile("upgrade", selectedChar, stat, statStep)
			end
		end)
		minusB.MouseButton1Click:Connect(function()
			if selectedChar and minusB.Active then
				click("UITick")
				sendProfile("upgrade", selectedChar, stat, -statStep)
			end
		end)
		rows[stat] = { cost = cost, cap = cap, fill = fill, value = value, plusB = plusB, plusL = plusL, minusB = minusB, minusL = minusL }
	end
	-- the build's numbers, like a stat line under the bars
	local numbers = make("Frame", { Position = UDim2.fromOffset(16, 50 + 4 * 76 + 6), Size = UDim2.new(1, -32, 0, 84), BackgroundTransparency = 1 }, growth)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, numbers)
	local cells = {}
	for i, key in ipairs({ "Hitting point", "Spike speed", "Team stamina", "Run speed" }) do
		local cell = make("Frame", { Size = UDim2.new(0.25, -8, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, LayoutOrder = i }, numbers)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, cell)
		local v = Gui.label(cell, { Text = "", display = true, TextSize = 26, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -20, 0, 32) })
		Gui.label(cell, { Text = key, TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(14, 46), Size = UDim2.new(1, -20, 0, 18) })
		local sub = Gui.label(cell, { Text = "", TextSize = 12, TextColor3 = Gui.DIM, TextTransparency = 0.3, Position = UDim2.fromOffset(14, 62), Size = UDim2.new(1, -20, 0, 16) })
		cells[key] = { value = v, sub = sub }
	end
	local notes = Gui.label(growth, { Text = "", TextSize = 15, TextColor3 = Gui.CHALK, RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(22, 50 + 4 * 76 + 100), Size = UDim2.new(1, -44, 0, 44) })

	-- Information: the ability (for S and S+ players), the role, and the recruit facts
	local info = make("Frame", { Position = UDim2.fromOffset(0, 184), Size = UDim2.new(1, 0, 1, -184), BackgroundTransparency = 1, Visible = false }, panel)
	local ab = make("Frame", { Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 0, 196), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0 }, info)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, ab)
	Gui.label(ab, { Text = "Ability", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.MAGENTA, Position = UDim2.fromOffset(18, 12), Size = UDim2.fromOffset(200, 18) })
	-- the gem holds the ability's icon in its colour (the owner, 2026-10-29: "in the gem rather than
	-- a color")
	local gem = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(46, 72), Size = UDim2.fromOffset(44, 44), Rotation = 45, BackgroundColor3 = Gui.LINE, BorderSizePixel = 0 }, ab)
	local gemEdge = make("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.1, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, gem)
	local gemIcon = Gui.iconImage(gem, "AbilityThunder", 34, Gui.CHALK, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = -45 })
	Extra.gem = { edge = gemEdge, icon = gemIcon }
	local abName = Gui.label(ab, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 34, Position = UDim2.fromOffset(84, 50), Size = UDim2.new(1, -250, 0, 42) })
	local abKind = Gui.plate(ab, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 54), Size = UDim2.fromOffset(170, 34) }, Gui.SIGNAL)
	local abKindL = Gui.label(abKind, { Text = "", display = true, TextSize = 18, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	make("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 11 }, abKindL) -- (when Extra.fitTag has to shrink it)
	local abText = Gui.label(ab, { Text = "", TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(18, 104), Size = UDim2.new(1, -36, 0, 84) })
	local roleBox = make("Frame", { Position = UDim2.fromOffset(16, 220), Size = UDim2.new(1, -32, 0, 110), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0 }, info)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, roleBox)
	Gui.label(roleBox, { Text = "Role", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.MAGENTA, Position = UDim2.fromOffset(18, 12), Size = UDim2.fromOffset(200, 18) })
	local roleName2 = Gui.label(roleBox, { Text = "", display = true, TextSize = 28, Position = UDim2.fromOffset(18, 32), Size = UDim2.new(1, -36, 0, 34) })
	local roleText = Gui.label(roleBox, { Text = "", TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(18, 68), Size = UDim2.new(1, -36, 0, 40) })
	-- an ability's extra passive (Thunder Spiker's Double Swing: the owner, "display the double
	-- swing passive"), in a card of its own under the facts
	local passive = make("Frame", { Position = UDim2.fromOffset(16, 438), Size = UDim2.new(1, -32, 0, 112), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, Visible = false }, info)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, passive)
	Gui.label(passive, { Text = "Passive", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.MAGENTA, Position = UDim2.fromOffset(18, 12), Size = UDim2.fromOffset(200, 18) })
	local passiveName = Gui.label(passive, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, Position = UDim2.fromOffset(18, 32), Size = UDim2.new(1, -230, 0, 36) })
	local passiveTag = Gui.plate(passive, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 34), Size = UDim2.fromOffset(170, 32) }, Gui.SIGNAL)
	Gui.label(passiveTag, { Text = "Passive", display = true, TextSize = 18, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	local passiveText = Gui.label(passive, { Text = "", TextSize = 17, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(18, 72), Size = UDim2.new(1, -36, 0, 36) })
	Extra.passiveCard = { frame = passive, name = passiveName, text = passiveText }
	local facts = make("Frame", { Position = UDim2.fromOffset(16, 342), Size = UDim2.new(1, -32, 0, 84), BackgroundTransparency = 1 }, info)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, facts)
	local factCells = {}
	for i, key in ipairs({ "Height", "Rank", "Per recruit", "Status" }) do
		local cell = make("Frame", { Size = UDim2.new(0.25, -8, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, LayoutOrder = i }, facts)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, cell)
		local v = Gui.label(cell, { Text = "", display = true, TextSize = 26, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -20, 0, 32) })
		Gui.label(cell, { Text = key, TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(14, 50), Size = UDim2.new(1, -20, 0, 18) })
		factCells[key] = v
	end

	-- Breakthrough (Config.Breakthrough): the level, the fragments of its letter, the next step's
	-- button, the five steps side by side (Spike Cross's table: stats, then the ability's numbers at
	-- that level), and Sell for one you don't want
	local bt = make("Frame", { Position = UDim2.fromOffset(0, 184), Size = UDim2.new(1, 0, 1, -184), BackgroundTransparency = 1, Visible = false }, panel)
	local btLevel = Gui.label(bt, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 44, Position = UDim2.fromOffset(22, 2), Size = UDim2.fromOffset(170, 50) })
	local btHave = Gui.label(bt, { Text = "", TextSize = 19, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, RichText = true, Position = UDim2.fromOffset(196, 4), Size = UDim2.new(1, -196 - 290, 0, 50), TextWrapped = true })
	local btGo, btGoL = actionPlate(bt, { Name = "BreakThrough", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 4), Size = UDim2.fromOffset(260, 52) }, "", 20)
	onClick(btGo, function()
		if selectedChar then
			sendProfile("breakthrough", selectedChar)
		end
	end)
	local cols = {}
	local colW = 1 / Config.Breakthrough.Max
	for i = 1, Config.Breakthrough.Max do
		local col = make("Frame", { Position = UDim2.new(colW * (i - 1), 16 - (i - 1) * 32 / Config.Breakthrough.Max + (i - 1) * 6 / Config.Breakthrough.Max, 0, 66), Size = UDim2.new(colW, -32 / Config.Breakthrough.Max - 6, 0, 340), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0 }, bt)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, col)
		local edge = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 2, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, col)
		local head = Gui.plate(col, { Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, 36) }, Gui.LINE)
		local headL = Gui.label(head, { Text = "+" .. i, display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
		-- (big type: the owner, "can we make the text bigger lot of empty space")
		local body = Gui.label(col, { Text = "", TextSize = 21, LineHeight = 1.1, RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(10, 50), Size = UDim2.new(1, -16, 1, -56) })
		cols[i] = { frame = col, edge = edge, head = head, headL = headL, body = body }
	end
	local sellB, sellL = hairButton(bt, { Name = "Sell", Position = UDim2.fromOffset(16, 422), Size = UDim2.fromOffset(200, 48) }, "Sell player", 19)
	local sellNote = Gui.label(bt, { Text = "", TextSize = 17, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(228, 420), Size = UDim2.new(1, -228 - 170, 0, 52) })
	local fragOpen = hairButton(bt, { Name = "Fragments", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 422), Size = UDim2.fromOffset(150, 48) }, "Fragments", 19)
	onClick(fragOpen, function()
		Extra.openFragments()
	end)
	-- Sell takes a second press within 3 s
	onClick(sellB, function()
		if not selectedChar or not sellB.Active then
			return -- (locked: a favourite, or the one you play; Active doesn't stop a click)
		end
		if Extra.sellArmed and Extra.sellArmed.id == selectedChar and os.clock() - Extra.sellArmed.at < 3 then
			Extra.sellArmed = nil
			sendProfile("sellChar", selectedChar)
			selectedChar = nil
			MenuController.go("players")
			return
		end
		Extra.sellArmed = { id = selectedChar, at = os.clock() }
		MenuController.refresh()
		task.delay(3.1, MenuController.refresh)
	end)
	-- the admins' shortcuts (the owner, 2026-10-29: "a seperate breakthrough max button and a remove
	-- breakthrough button"): +Max at once, or every breakthrough taken off; free
	-- (Remove is everyone's: "just make a remove breakthrough button for all people", the fragments
	-- refunded; Max stays the admins')
	local adminRow = make("Frame", { Name = "Admin", Position = UDim2.fromOffset(16, 486), Size = UDim2.new(1, -34, 0, 48), BackgroundTransparency = 1, Visible = false }, bt)
	local adminL = Gui.label(adminRow, { Text = "Admin", display = true, TextSize = 18, TextColor3 = Gui.MAGENTA, Size = UDim2.fromOffset(72, 48) })
	local maxBrk = hairButton(adminRow, { Name = "MaxBreak", Position = UDim2.fromOffset(76, 0), Size = UDim2.fromOffset(220, 48) }, "Max breakthrough", 19)
	local noBrk = hairButton(adminRow, { Name = "RemoveBreak", Position = UDim2.fromOffset(308, 0), Size = UDim2.fromOffset(240, 48) }, "Remove one level", 19)
	onClick(maxBrk, function()
		if selectedChar then
			sendProfile("adminBreak", selectedChar, "max")
		end
	end)
	onClick(noBrk, function()
		if selectedChar then
			sendProfile("adminBreak", selectedChar, "remove")
		end
	end)
	Extra.bt = { frame = bt, level = btLevel, have = btHave, go = btGo, goL = btGoL, cols = cols, sell = sellB, sellL = sellL, sellNote = sellNote, admin = adminRow, adminL = adminL, maxBrk = maxBrk, noBrk = noBrk }

	-- Profile: the character's story (Bios), like The Spike Cross's character pages
	local profPage = make("Frame", { Position = UDim2.fromOffset(0, 184), Size = UDim2.new(1, 0, 1, -184), BackgroundTransparency = 1, Visible = false }, panel)
	local bioBox = make("Frame", { Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 1, -28), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0 }, profPage)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, bioBox)
	Gui.label(bioBox, { Text = "Profile", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.MAGENTA, Position = UDim2.fromOffset(22, 14), Size = UDim2.fromOffset(200, 18) })
	local bioName = Gui.label(bioBox, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 40, Position = UDim2.fromOffset(22, 34), Size = UDim2.new(1, -44, 0, 46) })
	local bioLine = Gui.label(bioBox, { Text = "", TextSize = 17, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, Position = UDim2.fromOffset(22, 82), Size = UDim2.new(1, -44, 0, 20) })
	Gui.plate(bioBox, { Size = UDim2.fromOffset(60, 5), Position = UDim2.fromOffset(22, 112) }, Gui.SIGNAL)
	local bioText = Gui.label(bioBox, { Text = "", TextSize = 20, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.15, Position = UDim2.fromOffset(22, 134), Size = UDim2.new(1, -44, 1, -150) })
	Extra.bio = { frame = profPage, name = bioName, line = bioLine, text = bioText }
	-- Mastery: the character's rank and its next rank's challenges (MissionMenu fills it)
	Extra.masteryPage = make("Frame", { Name = "Mastery", Position = UDim2.fromOffset(0, 184), Size = UDim2.new(1, 0, 1, -184), BackgroundTransparency = 1, Visible = false }, panel)

	-- Style: the character's own look (the owner, 2026-11-26: "in the characters, now allow customizing
	-- jerseys, customizing names, or putting in someones avatar id"). Your AI teammates playing it wear
	-- it; the name shows wherever the character's does (ProfileService.lookFor)
	-- (it scrolls: name, jersey, number, avatar and hair don't all fit)
	local stylePage = make("ScrollingFrame", { Name = "Style", Position = UDim2.fromOffset(0, 184), Size = UDim2.new(1, 0, 1, -184), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = Gui.DIM, ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false }, panel)
	local function styleBox(y, placeholder)
		local box = make("TextBox", {
			Position = UDim2.fromOffset(22, y),
			Size = UDim2.new(1, -22 - 260, 0, 46),
			BackgroundColor3 = Color3.fromRGB(6, 8, 16),
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			TextColor3 = Gui.CHALK,
			PlaceholderColor3 = Gui.DIM,
			PlaceholderText = placeholder,
			Text = "",
			FontFace = Gui.body(Enum.FontWeight.Medium),
			TextSize = 20,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
		}, stylePage)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, box)
		make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
		make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)
		return box
	end
	local function styleHead(y, text)
		return Gui.label(stylePage, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Position = UDim2.fromOffset(22, y), Size = UDim2.new(1, -44, 0, 26) })
	end
	local function lookSend(field, value)
		if selectedChar then
			click("UISelect")
			Net.get("Profile"):FireServer("look", selectedChar, field, value)
		end
	end
	local styleNote = Gui.label(stylePage, { Text = "Your AI teammates look like this when they play this character.", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(22, 6), Size = UDim2.new(1, -44 - 150, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	-- the name
	styleHead(34, "Name")
	local nameBox = styleBox(64, "Their name")
	local nameSave, nameSaveL = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -140, 0, 64), Size = UDim2.fromOffset(110, 46) }, "Save", 19)
	local nameClear = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 64), Size = UDim2.fromOffset(110, 46) }, "Default", 19)
	onClick(nameSave, function()
		lookSend("name", nameBox.Text)
	end)
	nameBox.FocusLost:Connect(function(enter)
		if enter then
			lookSend("name", nameBox.Text)
		end
	end)
	onClick(nameClear, function()
		nameBox.Text = ""
		lookSend("name", "")
	end)
	-- the jersey: every team's kit, its shirt's front on each chip
	styleHead(124, "Jersey")
	local kitRow = make("ScrollingFrame", { Position = UDim2.fromOffset(22, 152), Size = UDim2.new(1, -44, 0, 118), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X, CanvasSize = UDim2.new() }, stylePage)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, kitRow)
	-- (the mouse wheel over a sideways row scrolls it sideways: Roblox's wheel only scrolls up and
	-- down, so the jersey and hair rows ignored it; the owner: "i cant use scroll wheel to move past
	-- jerseys and stuff")
	local function wheelSideways(row)
		row.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				local maxX = math.max(0, row.AbsoluteCanvasSize.X - row.AbsoluteWindowSize.X)
				row.CanvasPosition = Vector2.new(math.clamp(row.CanvasPosition.X - input.Position.Z * 160, 0, maxX), 0)
			end
		end)
	end
	wheelSideways(kitRow)
	local kitKeys = {}
	for key, kit in pairs(Assets.Jerseys or {}) do
		if type(kit) == "table" and kit.WS then
			table.insert(kitKeys, key)
		end
	end
	table.sort(kitKeys)
	table.insert(kitKeys, 1, "")
	local kitChips = {}
	for i, key in ipairs(kitKeys) do
		local b = Gui.cardButton(kitRow, { Name = key == "" and "None" or key, LayoutOrder = i, Size = UDim2.fromOffset(90, 106) })
		local img = make("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(66, 66), ScaleType = Enum.ScaleType.Stretch, Image = "" }, b)
		if key == "" then
			Gui.label(b, { Text = "Own clothes", TextSize = 15, TextWrapped = true, Position = UDim2.fromOffset(6, 24), Size = UDim2.new(1, -12, 0, 40), TextXAlignment = Enum.TextXAlignment.Center })
		end
		Gui.label(b, { Text = key == "" and "None" or key, display = true, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0, 4, 1, -30), Size = UDim2.new(1, -8, 0, 22), TextXAlignment = Enum.TextXAlignment.Center })
		local ring = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 3, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		onClick(b, function()
			lookSend("kit", key)
		end)
		kitChips[key] = { img = img, ring = ring }
	end
	-- the number on the jersey (the owner: "on the jerseys let you choose the number on it")
	styleHead(280, "Number")
	local numBox = styleBox(308, "0-99")
	numBox.Size = UDim2.fromOffset(110, 46)
	local numSave = hairButton(stylePage, { Position = UDim2.fromOffset(142, 308), Size = UDim2.fromOffset(90, 46) }, "Save", 19)
	local numClear = hairButton(stylePage, { Position = UDim2.fromOffset(240, 308), Size = UDim2.fromOffset(100, 46) }, "Default", 19)
	local numNote = Gui.label(stylePage, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(352, 308), Size = UDim2.new(1, -352 - 22, 0, 46) })
	onClick(numSave, function()
		lookSend("number", numBox.Text)
	end)
	numBox.FocusLost:Connect(function(enter)
		if enter then
			lookSend("number", numBox.Text)
		end
	end)
	onClick(numClear, function()
		numBox.Text = ""
		lookSend("number", "")
	end)
	-- the avatar: a Roblox account's whole look
	styleHead(366, "Avatar")
	local avBox = styleBox(394, "A Roblox username or user ID")
	local avUse = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -140, 0, 394), Size = UDim2.fromOffset(110, 46) }, "Use", 19)
	local avClear = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 394), Size = UDim2.fromOffset(110, 46) }, "Default", 19)
	local avNow = Gui.label(stylePage, { Text = "", TextSize = 16, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(22, 444), Size = UDim2.new(1, -44, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	onClick(avUse, function()
		lookSend("avatar", avBox.Text)
	end)
	avBox.FocusLost:Connect(function(enter)
		if enter then
			lookSend("avatar", avBox.Text)
		end
	end)
	onClick(avClear, function()
		avBox.Text = ""
		lookSend("avatar", "")
	end)
	-- the hair (the owner, 2026-11-27: "add hair customization, where you can swap between people, or put
	-- in a hair id"): everyone in the story who has a hair of their own, then any catalog hair by its id
	styleHead(478, "Hair")
	local hairRow = make("ScrollingFrame", { Position = UDim2.fromOffset(22, 506), Size = UDim2.new(1, -44, 0, 118), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X, CanvasSize = UDim2.new() }, stylePage)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, hairRow)
	wheelSideways(hairRow)
	local hairs, seenHair = {}, {}
	for cid, row in pairs(Config.Story.Cast or {}) do
		local hid = type(row) == "table" and tonumber(row.Hair) or nil
		if hid and not seenHair[hid] and row.Name then
			seenHair[hid] = true
			table.insert(hairs, { id = hid, name = row.Name })
		end
	end
	table.sort(hairs, function(a, b)
		return a.name < b.name
	end)
	table.insert(hairs, 1, { id = 0, name = "Own" })
	local hairChips = {}
	for i, hh in ipairs(hairs) do
		local b = Gui.cardButton(hairRow, { Name = hh.name, LayoutOrder = i, Size = UDim2.fromOffset(90, 106) })
		if hh.id > 0 then
			make("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(66, 66), Image = "rbxthumb://type=Asset&id=" .. tostring(hh.id) .. "&w=150&h=150" }, b)
		else
			Gui.label(b, { Text = "Their own", TextSize = 15, TextWrapped = true, Position = UDim2.fromOffset(6, 24), Size = UDim2.new(1, -12, 0, 40), TextXAlignment = Enum.TextXAlignment.Center })
		end
		Gui.label(b, { Text = hh.name, display = true, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0, 4, 1, -30), Size = UDim2.new(1, -8, 0, 22), TextXAlignment = Enum.TextXAlignment.Center })
		local ring = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 3, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		onClick(b, function()
			lookSend("hair", hh.id > 0 and tostring(hh.id) or "")
		end)
		hairChips[hh.id] = ring
	end
	local hairBox = styleBox(636, "A catalog hair's ID (or its link)")
	local hairUse = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -140, 0, 636), Size = UDim2.fromOffset(110, 46) }, "Use", 19)
	local hairClear = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 636), Size = UDim2.fromOffset(110, 46) }, "Default", 19)
	make("Frame", { Position = UDim2.fromOffset(0, 690), Size = UDim2.fromOffset(10, 20), BackgroundTransparency = 1 }, stylePage) -- (room under it to scroll to)
	onClick(hairUse, function()
		lookSend("hair", hairBox.Text)
	end)
	hairBox.FocusLost:Connect(function(enter)
		if enter then
			lookSend("hair", hairBox.Text)
		end
	end)
	onClick(hairClear, function()
		hairBox.Text = ""
		lookSend("hair", "")
	end)
	local styleReset = hairButton(stylePage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 0), Size = UDim2.fromOffset(140, 32) }, "Reset all", 17)
	onClick(styleReset, function()
		lookSend("reset", "")
	end)
	local styleLock = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 5, Visible = false }, stylePage)
	Gui.label(styleLock, { Text = "Recruit this player to style them", display = true, TextSize = 24, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.new(1, -40, 0, 30), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	-- the preview (the owner: "instead of this, show a preview of the character", "make them look
	-- straight ahead", "maybe you can rotate the character to look all around"): the character as your AI
	-- teammates will look, on the page's left in place of your own avatar; drag it to turn it
	local pageRoot = panel.Parent
	local preview = make("ViewportFrame", { Name = "StylePreview", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, M, 1, -M), Size = UDim2.new(0.5, -M * 3, 1, -110 - M), BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 150, 165), LightColor = Color3.fromRGB(255, 246, 232), LightDirection = Vector3.new(-0.4, -0.8, -0.6), Visible = false, Active = true }, pageRoot)
	local pvCam = make("Camera", { FieldOfView = 30 }, preview)
	preview.CurrentCamera = pvCam
	local pvHint = Gui.label(preview, { Text = "Drag to turn", TextSize = 16, TextColor3 = Gui.DIM, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(200, 20), TextXAlignment = Enum.TextXAlignment.Center })
	local pvLoading = Gui.label(preview, { Text = "Dressing...", display = true, TextSize = 22, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(240, 30), TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
	local pv = { key = nil, token = 0, model = nil, yaw = 0, drag = nil, center = Vector3.zero }
	local function pvPose()
		if pv.model then
			pv.model:PivotTo(CFrame.Angles(0, pv.yaw, 0))
		end
	end
	local function pvBuild(c, look)
		pv.token = pv.token + 1
		local token = pv.token
		pvLoading.Visible = true
		task.spawn(function()
			local model
			if look.a then
				local ok, m = pcall(function()
					local d = Players:GetHumanoidDescriptionFromUserId(look.a)
					if look.h then
						d.HairAccessory = tostring(look.h)
					end
					return Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15)
				end)
				model = ok and m or nil
			end
			model = model or require(Shared.StoryLook).buildBare(c.Id, nil, nil, nil, look.h)
			if token ~= pv.token then
				if model then
					model:Destroy()
				end
				return
			end
			pvLoading.Visible = false
			if pv.model then
				pv.model:Destroy()
				pv.model = nil
			end
			if not model then
				return
			end
			-- (joints solved first: a viewport runs no physics, and the number plates weld to the torso)
			require(Shared.StoryLook).solveJoints(model)
			if look.k then
				require(Shared.StoryLook).dressLook(model, look.k, c.Role, look.u)
			end
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				elseif d:IsA("LuaSourceContainer") then
					d:Destroy()
				end
			end
			-- standing on the origin; the camera in front of it (the side its root faces), the whole
			-- figure in frame with room round it
			model:PivotTo(CFrame.identity)
			local SL = require(Shared.StoryLook)
			SL.dropStrays(model)
			local root = model:FindFirstChild("HumanoidRootPart")
			local look = root and root.CFrame.LookVector or Vector3.new(0, 0, -1)
			look = Vector3.new(look.X, 0, look.Z).Unit
			-- (framed on the body, not the bounding box: see StoryLook.bodyBox)
			local mid, bodyH = SL.bodyBox(model)
			pv.center = mid or Vector3.new(0, 3, 0)
			model.Parent = preview
			pv.model = model
			pv.yaw = 0
			pvPose()
			local h = math.clamp((bodyH or 5) + 1.2, 4, 9)
			local aspect = preview.AbsoluteSize.Y > 0 and preview.AbsoluteSize.X / preview.AbsoluteSize.Y or 0.8
			-- (the figure's height over a 30-degree view, with a margin; a narrow frame needs more room)
			local dist = h * 1.25 / (2 * math.tan(math.rad(15))) / math.min(1, aspect * 1.6)
			pvCam.CFrame = CFrame.lookAt(pv.center + look * dist + Vector3.new(0, h * 0.05, 0), pv.center)
		end)
	end
	preview.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pv.drag = { x = input.Position.X, yaw = pv.yaw, input = input }
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local d = pv.drag
		if d and (input.UserInputType == Enum.UserInputType.MouseMovement or input == d.input) then
			pv.yaw = d.yaw + (input.Position.X - d.x) * 0.012
			pvPose()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if pv.drag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input == pv.drag.input) then
			pv.drag = nil
		end
	end)
	-- the menus' posed copy of your avatar hides behind it while the tab is on screen. Only that copy:
	-- hiding your real character too left you invisible in your next match (the owner: "now im
	-- invisible after i character customized"), the menu's page still "visible" under a disabled gui
	local function onScreen(g)
		local x = g
		while x do
			if x:IsA("GuiObject") and not x.Visible then
				return false
			end
			if x:IsA("LayerCollector") then
				return x.Enabled
			end
			x = x.Parent
		end
		return false
	end
	local hidden = nil -- the copy we hid
	local function showHidden()
		if hidden then
			for _, d in ipairs(hidden:GetDescendants()) do
				if d:IsA("BasePart") or d:IsA("Decal") then
					d.LocalTransparencyModifier = 0
				end
			end
			hidden = nil
		end
	end
	RunService.RenderStepped:Connect(function()
		local home = onScreen(preview) and mods.SceneController and mods.SceneController.homeAvatar and mods.SceneController.homeAvatar() or nil
		if hidden and hidden ~= home then
			showHidden()
		end
		if home then
			for _, d in ipairs(home:GetDescendants()) do
				if d:IsA("BasePart") or d:IsA("Decal") then
					d.LocalTransparencyModifier = 1
				end
			end
			hidden = home
		end
	end)

	local avNames = {} -- userId -> username (looked up once)
	local styleFor = nil
	function Extra.refreshStyle(prof, c, mine)
		stylePage.Visible = playerTab == "Style"
		preview.Visible = stylePage.Visible
		if not stylePage.Visible then
			return
		end
		styleLock.Visible = not mine
		local look = prof.looks and prof.looks[c.Id] or {}
		local key = table.concat({ c.Id, tostring(look.a or ""), tostring(look.k or ""), tostring(look.u or ""), tostring(look.h or "") }, "|")
		for hid, ring in pairs(hairChips) do
			ring.Transparency = ((look.h or 0) == hid) and 0 or 1
		end
		if pv.key ~= key then
			pv.key = key
			pvBuild(c, look)
		end
		if styleFor ~= c.Id or not numBox:IsFocused() then
			numBox.Text = look.u and tostring(look.u) or ""
		end
		numNote.Text = look.k and "Your number on the jersey, front and back" or "Pick a jersey first: the number goes on it"
		-- (a box the player is typing in keeps its text)
		if styleFor ~= c.Id or not nameBox:IsFocused() then
			nameBox.Text = look.n or ""
		end
		nameBox.PlaceholderText = c.Name
		for key, chip in pairs(kitChips) do
			local on = (look.k or "") == key
			chip.ring.Transparency = on and 0 or 1
			local kit = key ~= "" and Assets.Jerseys[key]
			local set = kit and (kit[c.Role] or kit.WS)
			if set and chip.img:GetAttribute("For") ~= c.Role then
				-- the shirt template's front (585 x 559; the front of the torso at 231, 74)
				chip.img.Image = "rbxassetid://" .. tostring(set.Shirt)
				chip.img.ImageRectOffset = Vector2.new(231, 74)
				chip.img.ImageRectSize = Vector2.new(128, 128)
				chip.img:SetAttribute("For", c.Role)
			end
		end
		if look.a then
			local uid = look.a
			avNow.Text = avNames[uid] and ("Wearing @" .. avNames[uid] .. "'s avatar") or "Wearing an account's avatar"
			if avNames[uid] == nil then
				avNames[uid] = false
				task.spawn(function()
					local ok, name = pcall(function()
						return Players:GetNameFromUserIdAsync(uid)
					end)
					if ok and name then
						avNames[uid] = name
						MenuController.refresh()
					end
				end)
			end
		else
			avNow.Text = "Wearing their own look"
		end
		if styleFor ~= c.Id then
			avBox.Text = ""
			hairBox.Text = ""
			stylePage.CanvasPosition = Vector2.zero
		end
		styleFor = c.Id
		styleNote.Visible = true
	end

	ui.player = {
		setBadge = setBadge,
		name = name,
		line = line,
		playIcon = playIcon,
		playL = playL,
		favIcon = favIcon,
		favL = favL,
		setTab = setTab,
		growth = growth,
		info = info,
		setStep = setStep,
		rows = rows,
		cells = cells,
		notes = notes,
		gem = gem,
		abName = abName,
		abKind = abKind,
		abKindL = abKindL,
		abText = abText,
		roleName = roleName2,
		roleText = roleText,
		facts = factCells,
	}
end

-- Decorate (The Spike's: swap Home's background; the owner, 2026-10-15, then "this looks way too
-- ai lets fix that"): Home steps aside and a slim bar runs along the bottom, over the room itself.
-- Each room is a tile with its own render (Assets.Images.Room<key>); picking one shows it behind
-- you at once (Extra.decorPreview), Apply puts it on, and Done goes back to the one that's on.
function Extra.buildDecorate()
	local root = make("Frame", { Name = "Decorate", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, canvas)
	local d = { root = root, tiles = {}, pick = nil }
	-- the screen's header top left, as every screen's, and Done top right
	Gui.label(root, { Text = "Decorate", display = true, weight = Enum.FontWeight.Heavy, TextSize = 46, TextStrokeTransparency = 0.6, Position = UDim2.fromOffset(M, 22), Size = UDim2.fromOffset(600, 52) })
	Gui.plate(root, { Size = UDim2.fromOffset(64, 6), Position = UDim2.fromOffset(M + 2, 78) }, Gui.SIGNAL)
	local done = hairButton(root, { Name = "Done", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M, 0, 28), Size = UDim2.fromOffset(112, 40) }, "Done")
	-- the bar: the room picked, where it comes from and Apply on the left; a tile a room on the right
	local H = 200
	local bar = Gui.card(root, { Name = "Bar", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -22), Size = UDim2.new(1, -2 * M, 0, H), BackgroundTransparency = 0.08 })
	d.name = Gui.label(bar, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 34, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(24, 18), Size = UDim2.fromOffset(372, 40) })
	d.tag = Gui.label(bar, { Text = "", display = true, TextSize = 16, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(24, 60), Size = UDim2.fromOffset(372, 20) })
	d.apply, d.applyL = actionPlate(bar, { Name = "Apply", Position = UDim2.fromOffset(24, H - 24 - 52), Size = UDim2.fromOffset(330, 52) }, "Apply", 22)
	make("Frame", { Position = UDim2.fromOffset(420, 20), Size = UDim2.new(0, 1, 1, -40), BackgroundColor3 = Gui.DIM, BackgroundTransparency = 0.55, BorderSizePixel = 0 }, bar)
	local row = make("ScrollingFrame", { Name = "Rooms", Position = UDim2.fromOffset(436, 0), Size = UDim2.new(1, -448, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = Gui.DIM, ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X }, bar)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 16), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, row) -- (room for the picked tile's edge)
	for i, r in ipairs(Extra.Rooms.list()) do
		local tile = make("TextButton", { Name = r.key, LayoutOrder = i, Size = UDim2.fromOffset(256, 170), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.15, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, row)
		local edge = make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tile)
		local thumb = make("ImageLabel", { Size = UDim2.fromOffset(256, 144), BackgroundColor3 = Gui.NAVY, BorderSizePixel = 0, Image = Assets.id(Assets.Images["Room" .. r.key]) or "", ScaleType = Enum.ScaleType.Crop }, tile)
		local shade = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, thumb)
		local lock = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Image = Assets.id(Assets.Images.IconLock) or "", ImageColor3 = Gui.CHALK, Visible = false }, thumb)
		local on = Gui.plate(thumb, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(46, 20), Visible = false }, Gui.SIGNAL)
		Gui.label(on, { Text = "ON", display = true, weight = Enum.FontWeight.Heavy, TextSize = 13, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		Gui.label(tile, { Text = r.def.Name, display = true, TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(10, 145), Size = UDim2.new(1, -20, 0, 24) })
		onClick(tile, function()
			Extra.previewRoom(r.key)
		end)
		table.insert(d.tiles, { key = r.key, edge = edge, shade = shade, lock = lock, on = on })
	end
	onClick(d.apply, function()
		if not d.apply.Active or not d.pick then
			return
		end
		if d.action == "get" then
			Extra.closeDecorate()
			local hwMenu = mods.HalloweenMenu
			if hwMenu and hwMenu.open then
				hwMenu.open("Banner")
			end
			return
		end
		sendProfile("room", d.pick)
	end)
	onClick(done, function()
		Extra.closeDecorate()
	end)
	done:SetAttribute("NavSkipFirst", true)
	mods.PadNav.root(root, { prio = 28, back = function()
		Extra.closeDecorate()
	end })
	Extra.decor = d
end

-- Rest in Peace's gravestone (the owner, 2026-10-15: "Players can customize text and add image URL to
-- the tombstone. Default is just player name"): the stone turning in a viewport with what you've
-- typed, your epitaph (empty: your name) and a picture (a Roblox image or decal: its id or a link),
-- and Save (the server filters the words).
function Extra.buildGraveEditor()
	local m = modal("Grave", "Your gravestone", 900, 560, true)
	local view = make("ViewportFrame", { Position = UDim2.fromOffset(28, 92), Size = UDim2.fromOffset(360, 420), BackgroundColor3 = Color3.fromRGB(16, 14, 24), BorderSizePixel = 0, Ambient = Color3.fromRGB(120, 118, 140), LightColor = Color3.fromRGB(235, 232, 255), LightDirection = Vector3.new(-0.4, -0.8, -0.6), ZIndex = 21 }, m.panel)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, view)
	local world = make("WorldModel", {}, view)
	local cam = make("Camera", { FieldOfView = 34 }, view)
	view.CurrentCamera = cam
	local x = 420
	Gui.label(m.panel, { Text = "Words", display = true, TextSize = 20, Position = UDim2.fromOffset(x, 96), Size = UDim2.fromOffset(440, 24), ZIndex = 21 })
	local words = Extra.inputBox(m.panel, { Position = UDim2.fromOffset(x, 124), Size = UDim2.fromOffset(440, 46), ClearTextOnFocus = false, ZIndex = 21 }, "Empty: your name")
	local count = Gui.label(m.panel, { Text = "", TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(x, 174), Size = UDim2.fromOffset(440, 18), ZIndex = 21 })
	Gui.label(m.panel, { Text = "Picture", display = true, TextSize = 20, Position = UDim2.fromOffset(x, 206), Size = UDim2.fromOffset(440, 24), ZIndex = 21 })
	local pic = Extra.inputBox(m.panel, { Position = UDim2.fromOffset(x, 234), Size = UDim2.fromOffset(440, 46), ClearTextOnFocus = false, ZIndex = 21 }, "A Roblox image or decal: its id or link")
	local note = Gui.label(m.panel, { Text = "Words go through Roblox's filter. Anyone who sees your score sees the stone.", TextSize = 14, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(x, 286), Size = UDim2.fromOffset(440, 40), ZIndex = 21 })
	local save = actionPlate(m.panel, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -26), Size = UDim2.fromOffset(220, 54) }, "Save", 22)
	local clear = hairButton(m.panel, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -262, 1, -32), Size = UDim2.fromOffset(170, 44), ZIndex = 21 }, "No picture", 17)
	local G = { modal = m, view = view, world = world, cam = cam, words = words, pic = pic, count = count, note = note }
	-- the stone as typed, rebuilt a moment after the typing stops
	function G.redraw()
		G.stamp = (G.stamp or 0) + 1
		local stamp = G.stamp
		task.delay(0.25, function()
			if stamp ~= G.stamp or not m.root.Visible then
				return
			end
			world:ClearAllChildren()
			local text = Extra.HW.graveText(words.Text)
			local ok, stone = pcall(function()
				return mods.VFXController.newTombstone(6, text ~= "" and text or player.DisplayName, Extra.HW.graveImage(pic.Text))
			end)
			if ok and stone then
				stone:PivotTo(CFrame.new())
				stone.Parent = world
				cam.CFrame = CFrame.lookAt(Vector3.new(4.5, 3.4, -14), Vector3.new(0, 3, 0))
			end
		end)
	end
	words:GetPropertyChangedSignal("Text"):Connect(function()
		local cut = Extra.HW.graveText(words.Text)
		if #words.Text > #cut + 4 then
			words.Text = cut
		end
		count.Text = string.format("%d / %d", utf8.len(cut) or #cut, Config.Grave.TextMax)
		G.redraw()
	end)
	pic:GetPropertyChangedSignal("Text"):Connect(function()
		local typed = string.match(pic.Text, "%S") ~= nil
		local id = Extra.HW.graveImage(pic.Text)
		note.Text = (typed and not id) and "That needs a Roblox image or decal: its id, or a link to it." or "Words go through Roblox's filter. Anyone who sees your score sees the stone."
		note.TextColor3 = (typed and not id) and Gui.SIGNAL_HOT or Gui.DIM
		G.redraw()
	end)
	onClick(clear, function()
		pic.Text = ""
	end)
	onClick(save, function()
		sendProfile("grave", words.Text, pic.Text)
		m.hide()
	end)
	Extra.grave = G
end

function Extra.openGraveEditor()
	local G = Extra.grave
	if not G then
		return
	end
	local g = profile().grave or {}
	G.words.Text = g.text or ""
	G.pic.Text = (g.image or 0) > 0 and tostring(g.image) or ""
	G.modal.root.Visible = true
	G.redraw()
end

function Extra.openDecorate()
	local d = Extra.decor
	local prof = profile()
	d.pick = (prof.rooms and prof.rooms.on) or Config.Rooms.Default
	Extra.decorPreview = d.pick
	d.root.Visible = true
	if ui.pages.home then
		ui.pages.home.Visible = false -- (the room is the screen; Done brings Home back)
	end
	if mods.AudioController then
		mods.AudioController.play("UIOpen", { minGap = 0.1 })
	end
	MenuController.refresh()
end

-- Done (or leaving Home): back to the room that's on. quiet: the caller refreshes.
function Extra.closeDecorate(quiet)
	local d = Extra.decor
	if not d or not d.root.Visible then
		return
	end
	d.root.Visible = false
	Extra.decorPreview = nil
	if screen == "home" and ui.pages.home and not seqActive then
		ui.pages.home.Visible = true
	end
	if not quiet then
		MenuController.refresh()
	end
end

-- A tile picked: that room behind you at once (on or not, yours or not).
function Extra.previewRoom(key)
	local d = Extra.decor
	d.pick = key
	Extra.decorPreview = key
	mods.SceneController.setRoom(key)
	Extra.refreshDecorate(profile())
end

function Extra.refreshDecorate(prof)
	local d = Extra.decor
	if not d or not d.root.Visible then
		return
	end
	local rooms = prof.rooms or {}
	local on = rooms.on or Config.Rooms.Default
	local pick = d.pick or on
	for _, e in ipairs(d.tiles) do
		local owned = Extra.Rooms.owns(rooms, e.key, prof.dev)
		local picked = e.key == pick
		e.edge.Color = picked and Gui.SIGNAL or Gui.HAIRLINE
		e.edge.Thickness = picked and 3 or 1
		e.edge.Transparency = picked and 0 or 0.5
		e.on.Visible = e.key == on
		e.lock.Visible = not owned
		e.shade.BackgroundTransparency = owned and 1 or 0.45
	end
	local def = Extra.Rooms.get(pick) or {}
	d.name.Text = def.Name or ""
	d.tag.Text = def.Rarity and string.upper(def.Rarity .. (def.Limited and ("  ·  " .. def.Limited) or "")) or "EVERYONE'S"
	d.tag.TextColor3 = def.Rarity and Spins.rarityColor(def.Rarity) or Gui.DIM
	d.action = nil
	if pick == on then
		d.applyL.Text = "Applied"
		Gui.enable(d.apply, d.applyL, false)
	elseif Extra.Rooms.owns(rooms, pick, prof.dev) then
		d.applyL.Text = "Apply"
		Gui.enable(d.apply, d.applyL, true)
	else
		local get = def.Limited == "Halloween" and Extra.HW.active(Util.now())
		d.applyL.Text = get and "Get it on the banner" or "Locked"
		d.action = get and "get" or nil
		Gui.enable(d.apply, d.applyL, get)
	end
end

-- The player page's skin card for roster character `c` (mine: you own it): shown when a skin fits
-- it; each row Applied, Apply, or Get it (to the Halloween banner) / locked.
function Extra.refreshSkins(prof, c, mine)
	local fits = Extra.HW.skinsFor(c.Id)
	Extra.skinCard.Visible = #fits > 0
	local on = mine and Extra.HW.skinOf(prof.skins, c.Id) or nil
	local active = Extra.HW.active(Util.now())
	for _, row in ipairs(Extra.skinRows) do
		local key = row.key
		local fit = key == nil or table.find(fits, key) ~= nil
		row.frame.Visible = fit
		if fit then
			local s = key and prof.skins and prof.skins[key]
			local owned = key == nil or (s ~= nil and (s.copies or 0) > 0)
			local applied = (key == nil and on == nil) or (key ~= nil and on == key)
			row.edge.Transparency = applied and 0.1 or 1
			row.action = nil
			if key then
				local def = Config.Halloween.Skins[key]
				-- (a Christmas skin names its one way: the Winter Pass, an advent door, the shop, a mission)
				local wway, wtab = nil, nil
				if def.Limited == "Winter" then
					local WinterMod = require(game:GetService("ReplicatedStorage").Shared.Winter)
					wway, wtab = WinterMod.skinWay(key)
				end
				row.winterTab = wtab
				row.sub.Text = applied and "On: you spike with it" or (owned and (def.Rarity .. " skin") or (wway or (active and "Halloween banner" or "From the Halloween event")))
				row.sub.TextColor3 = applied and row.color or Gui.DIM
				if row.lock then
					row.lock.Visible = not owned
				end
			else
				row.sub.Text = applied and "On" or "Your usual look"
				row.sub.TextColor3 = applied and Gui.SIGNAL or Gui.DIM
			end
			if not mine then
				row.applyL.Text = "Recruit"
				Gui.enable(row.apply, row.applyL, false)
			elseif applied then
				row.applyL.Text = "Applied"
				Gui.enable(row.apply, row.applyL, false)
			elseif owned or prof.dev then
				row.applyL.Text = "Apply"
				Gui.enable(row.apply, row.applyL, true)
			elseif row.winterTab then
				local wlive = require(game:GetService("ReplicatedStorage").Shared.Winter).active()
				row.applyL.Text = wlive and "Get it" or "Locked"
				row.action = wlive and "winter" or nil
				Gui.enable(row.apply, row.applyL, wlive)
			else
				row.applyL.Text = active and "Get it" or "Locked"
				row.action = active and "get" or nil
				Gui.enable(row.apply, row.applyL, active)
			end
		end
	end
end

-- What the menu room's avatar holds: the skin's piece of the character on show (Jaeil's page) or
-- of the one you play, while it's on (the Reaper's scythe).
function Extra.refreshHomeProp(prof)
	local id = screen == "player" and selectedChar or (prof.char or player:GetAttribute("CharId"))
	local on = id and Extra.HW.skinOf(prof.skins, id) or nil
	if screen == "player" and not owns(prof, "Char", id) then
		on = nil
	end
	mods.SceneController.setHomeProp(on)
end

-- A character's breakthrough as its card shows it, under the role (Spike Cross's grid: "+2"; the
-- owner, 2026-10-15: "display breakthrough like this"): "" before the first, gold at +Max.
function Extra.breakTag(prof, id)
	local lv = Extra.BT.level(prof and prof.breaks and prof.breaks[id])
	if lv <= 0 then
		return "", Gui.CHALK
	end
	return "+" .. lv, lv >= Config.Breakthrough.Max and Gui.SIGNAL or Gui.CHALK
end

-- The Breakthrough tab for roster character `c` (mine: you own it).
function Extra.refreshBreak(prof, c, mine)
	local B = Extra.bt
	B.frame.Visible = playerTab == "Break"
	if not B.frame.Visible then
		return
	end
	local BT = Config.Breakthrough
	local level = mine and Extra.BT.level(prof.breaks and prof.breaks[c.Id]) or 0
	local g = Extra.BT.group(c.Tier)
	local have = (prof.fragments or {})[g] or 0
	local cost = Extra.BT.cost(level)
	B.level.Text = string.format("+%d / %d", level, BT.Max)
	B.level.TextColor3 = level >= BT.Max and Gui.SIGNAL or Gui.CHALK
	B.have.Text = string.format('<font color="#%s"><b>%s Fragments: %d</b></font>   Duplicate %s-tier recruits give them.', tierColor(c.Tier):ToHex(), g, have, g == "S+" and "S+" or g)
	if not mine then
		B.goL.Text = "Recruit first"
	elseif not cost then
		B.goL.Text = "Fully broken through"
	else
		B.goL.Text = string.format("Break through (%d %s)", cost, g)
	end
	Gui.enable(B.go, B.goL, mine and cost ~= nil and (prof.dev or have >= cost))
	local admin = prof.admin == true
	B.admin.Visible = mine and (admin or level > 0)
	B.adminL.Visible = admin
	B.maxBrk.Visible = admin
	B.noBrk.Visible = level > 0
	B.noBrk.Position = UDim2.fromOffset(admin and 308 or 0, 0)
	local def = c.Ability and Config.Abilities[c.Ability]
	for i, col in ipairs(B.cols) do
		local d = Extra.BT.describe(c, i)
		local lines = { "<b>Stats</b>" }
		for _, s in ipairs(d.stats) do
			table.insert(lines, s)
		end
		if def and #d.ability > 0 then
			table.insert(lines, "")
			table.insert(lines, string.format('<font color="#%s"><b>%s</b></font>', def.Color:ToHex(), def.Name))
			for _, a in ipairs(d.ability) do
				table.insert(lines, string.format('%s <font color="#%s">%s</font>', a[1], Gui.SIGNAL:ToHex(), a[2]))
			end
		end
		col.body.Text = table.concat(lines, "\n")
		local reached = i <= level
		local nextUp = mine and i == level + 1
		Gui.tint(col.head, reached and Gui.SIGNAL or Gui.LINE)
		col.headL.TextColor3 = reached and Gui.LINE or Gui.CHALK
		col.body.TextTransparency = (reached or nextUp) and 0 or 0.4
		col.edge.Transparency = nextUp and 0.1 or 1
	end
	-- Sell: what comes back
	local starter = table.find(Roster.Starters, c.Id) ~= nil
	local playing = c.Id == (prof.char or player:GetAttribute("CharId"))
	local locked = favs(prof)[c.Id] == true -- (a favourite can't be sold: the star locks it)
	B.sell.Visible = mine and not starter and not prof.dev
	if B.sell.Visible then
		local armed = Extra.sellArmed and Extra.sellArmed.id == c.Id and os.clock() - Extra.sellArmed.at < 3
		B.sellL.Text = locked and "Locked (favorite)" or (armed and "Press again to sell" or "Sell player")
		Gui.enable(B.sell, B.sellL, not playing and not locked)
		local item = Spins.item("Char", c.Id)
		local gold = 0
		for _, stat in ipairs(Config.Stats.Order) do
			local base = Characters.baseStat(c, stat)
			local cur = Characters.statLevel(c, prof.levels and prof.levels[c.Id], stat)
			if cur > base then
				gold = gold + Characters.upgradeCost(c, base, cur)
			end
		end
		local back = 0
		for i = 1, level do
			back = back + (BT.Cost[i] or 0)
		end
		B.sellNote.Text = (playing and "You can't sell the player you play: pick another first.")
			or (locked and "Favorites are locked from selling. Unfavorite them (the star at the top) to sell.")
			or string.format("Sells for %d VP%s%s. Recruit them again any time.", Spins.sellValue(item and item.Rarity or "Common"), gold > 0 and (", " .. Gui.num(gold) .. " Gold") or "", back > 0 and string.format(" and %d %s Fragment%s", back, g, back == 1 and "" or "s") or "")
	else
		B.sellNote.Text = (mine and starter) and "Starters can't be sold." or ""
	end
end

-- Fragments (Recruit and the Breakthrough tab): what you hold of each letter, what one sells for,
-- and Sell 1 / Sell all.
function Extra.buildFragments()
	local m = modal("Fragments", "Fragments", 760, 620, true)
	Gui.label(m.panel, { Text = "A duplicate character is a fragment of its letter (S- and S give S). Spend them on Breakthroughs in Players, or sell them.", TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(28, 84), Size = UDim2.new(1, -56, 0, 40), ZIndex = 21 })
	local rows = {}
	for i, g in ipairs(Config.Breakthrough.Groups) do
		local r = make("Frame", { Position = UDim2.fromOffset(28, 132 + (i - 1) * 66), Size = UDim2.new(1, -56, 0, 58), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, ZIndex = 21 }, m.panel)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		local _, setBadge = Gui.tierBadge(r, 42, { Position = UDim2.fromOffset(10, 8), ZIndex = 22 })
		setBadge(g, tierColor(g), false)
		Gui.label(r, { Text = g .. " Fragment", display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Position = UDim2.fromOffset(64, 4), Size = UDim2.fromOffset(200, 28), ZIndex = 22 })
		local worth = Gui.label(r, { Text = "", TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(64, 32), Size = UDim2.fromOffset(260, 18), ZIndex = 22 })
		local count = Gui.label(r, { Text = "", display = true, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -262, 0.5, 0), Size = UDim2.fromOffset(110, 34), ZIndex = 22 })
		local one, oneL = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -134, 0.5, 0), Size = UDim2.fromOffset(116, 40), ZIndex = 22 }, "Sell 1", 16)
		local all, allL = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(116, 40), ZIndex = 22 }, "Sell all", 16)
		onClick(one, function()
			sendProfile("sellFragment", g, 1)
		end)
		onClick(all, function()
			sendProfile("sellFragment", g, (profile().fragments or {})[g] or 0)
		end)
		rows[g] = { worth = worth, count = count, one = one, oneL = oneL, all = all, allL = allL }
	end
	local goPlayers = actionPlate(m.panel, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -20), Size = UDim2.fromOffset(300, 50) }, "Break through in Players", 19)
	onClick(goPlayers, function()
		m.hide()
		playerTab = "Break"
		selectedChar = nil -- (the one you play; pick another in Players)
		MenuController.go("player")
	end)
	ui.fragments = { modal = m, rows = rows }
end

function Extra.refreshFragments(prof)
	local F = ui.fragments
	if not F then
		return
	end
	for g, r in pairs(F.rows) do
		local n = (prof.fragments or {})[g] or 0
		local one = Extra.BT.sellGrant(g)
		r.worth.Text = string.format("Sells for %d VP%s", one.VP, one.Lucky > 0 and string.format(" and %d lucky spin%s", one.Lucky, one.Lucky == 1 and "" or "s") or "")
		r.count.Text = "x" .. n
		r.count.TextColor3 = n > 0 and Gui.CHALK or Gui.DIM
		Gui.enable(r.one, r.oneL, n > 0)
		Gui.enable(r.all, r.allL, n > 1)
	end
end

function Extra.openFragments()
	if not ui.fragments then
		return
	end
	Extra.refreshFragments(profile())
	ui.fragments.modal.root.Visible = true
end

local function refreshPlayer(prof)
	local d = ui.player
	local current = prof.char or player:GetAttribute("CharId")
	local c = Roster.get(selectedChar) or Roster.get(current) or Roster.get(Roster.Starters[1])
	selectedChar = c.Id
	local mine = owns(prof, "Char", c.Id)
	local levels = mine and prof.levels and prof.levels[c.Id] or nil
	local _, maxed = upgradeState(c, levels)
	local color = tierColor(c.Tier)
	local def = c.Ability and Config.Abilities[c.Ability]
	d.setBadge(c.Tier, color, mine and maxed)
	local myLook = mine and prof.looks and prof.looks[c.Id] or nil
	d.name.Text = (myLook and myLook.n) or c.Name
	d.line.Text = ((myLook and myLook.n) and (c.Name .. " / ") or "") .. string.format("%s / %d cm%s", c.Role, c.Height, def and string.format(' / <font color="#%s">%s</font>', def.Color:ToHex(), def.Name) or "")
	if not mine then
		d.playL.Text = "Recruit"
		d.playIcon.ImageColor3 = Gui.CHALK
	elseif c.Id == current then
		d.playL.Text = "Playing"
		d.playIcon.ImageColor3 = Gui.SIGNAL
	else
		d.playL.Text = "Play"
		d.playIcon.ImageColor3 = Gui.CHALK
	end
	local isFav = favs(prof)[c.Id] == true
	d.favIcon.ImageColor3 = isFav and Gui.SIGNAL or Gui.CHALK
	d.favL.TextColor3 = isFav and Gui.SIGNAL or Gui.CHALK
	d.setTab(playerTab)
	d.growth.Visible = playerTab == "Growth"
	Extra.refreshBreak(prof, c, mine)
	Extra.refreshSkins(prof, c, mine)
	d.info.Visible = playerTab == "Info"
	Extra.bio.frame.Visible = playerTab == "Profile"
	Extra.masteryPage.Visible = playerTab == "Mastery"
	Extra.refreshStyle(prof, c, mine)
	if mods.MissionMenu and mods.MissionMenu.fillMastery then
		mods.MissionMenu.fillMastery(Extra.masteryPage, c.Id, mine)
	end
	d.setStep(statStep)

	-- Growth
	local gold = prof.gold or 0
	local free = prof.dev == true
	local span = Config.Stats.Ref - Config.Stats.Min
	local built = {}
	-- (breakthroughs add on top of the ceiling: shown after it, and in the numbers below)
	local brk = mine and Extra.BT.stats(c, prof.breaks and prof.breaks[c.Id]) or {}
	for stat, row in pairs(d.rows) do
		local base = Characters.baseStat(c, stat)
		local cur = levels and levels[stat] or base
		local ceil = c[stat]
		built[stat] = cur + (brk[stat] or 0)
		row.value.Text = (cur >= ceil and string.format("MAX / %d", ceil) or string.format("%d / %d", cur, ceil)) .. ((brk[stat] or 0) > 0 and string.format(" +%d", brk[stat]) or "")
		row.value.TextColor3 = cur >= ceil and Gui.SIGNAL or Gui.CHALK
		row.cap.Size = UDim2.fromScale(math.clamp((ceil - Config.Stats.Min) / span, 0, 1), 1)
		row.fill.Size = UDim2.fromScale(math.clamp((cur - Config.Stats.Min) / span, 0, 1), 1)
		if not mine then
			row.cost.Text = "Recruit this player to upgrade them"
		elseif cur >= ceil then
			row.cost.Text = "At the ceiling"
		elseif free then
			row.cost.Text = "Free for developers"
		else
			row.cost.Text = string.format("Next point %s Gold. To max %s Gold", Gui.num(Characters.pointCost(c, cur)), Gui.num(Characters.upgradeCost(c, cur, ceil)))
		end
		Gui.enable(row.plusB, row.plusL, mine and cur < ceil and (free or gold >= Characters.pointCost(c, cur)))
		Gui.enable(row.minusB, row.minusL, mine and cur > base)
	end
	local s = Characters.derive(c.Tier, { Height = c.Height, Attack = built.Attack, Defense = built.Defense, Speed = built.Speed, Jump = built.Jump })
	local maxS = Characters.derive(Characters.fromRoster(c, "max"))
	local H = Config.Hits
	d.cells["Hitting point"].value.Text = string.format("%.2f m", s.ContactMaxM)
	d.cells["Hitting point"].sub.Text = string.format("maxed %.2f m", maxS.ContactMaxM)
	d.cells["Spike speed"].value.Text = string.format("%d-%d", math.floor(H.SpikeKmhMin * s.Power), math.floor(H.SpikeKmhMax * s.Power))
	d.cells["Spike speed"].sub.Text = "km/h"
	d.cells["Team stamina"].value.Text = tostring(math.floor(s.StaminaPool + 0.5))
	d.cells["Team stamina"].sub.Text = "guard pool"
	d.cells["Run speed"].value.Text = string.format("%.1f", s.WalkSpeed)
	d.cells["Run speed"].sub.Text = "studs a second"
	local notes = {}
	if c.Ability == "Thunder" then
		table.insert(notes, s.ContactMaxM >= H.ThunderHeight and '<font color="#FFE14D">Thunder unlocked: spikes above 4.00 m turn into lightning.</font>' or "Thunder needs a 4.00 m hitting point: upgrade Jump.")
	end
	if built.Jump >= Config.Player.BoomJumpMin then
		table.insert(notes, "Boom jumps unlocked.")
	elseif c.Jump >= Config.Player.BoomJumpMin then
		table.insert(notes, string.format("Boom jumps unlock at %d Jump.", Config.Player.BoomJumpMin))
	end
	d.notes.Text = table.concat(notes, "  ")

	-- Information
	if def then
		Extra.gem.edge.Color = def.Color
		Extra.gem.icon.Image = Assets.image("Ability" .. c.Ability) or ""
		Extra.gem.icon.ImageColor3 = def.Color
		d.gem.Visible = true
		d.abName.Text = def.Name
		d.abName.TextColor3 = def.Color
		d.abKind.Visible = true
		local cdS = def.Active and math.floor((Extra.BT.cooldown(c.Ability, mine and prof.breaks and prof.breaks[c.Id]) or def.Cooldown or 0) + 0.5) or 0
		d.abKindL.Text = def.Active and (def.Kind and string.format("%s; Q: %s, %d s cooldown", def.Kind, def.ActiveName or "active", cdS) or string.format("Active: Q, %d s cooldown", cdS)) or def.Kind or "Passive"
		Extra.fitTag(d.abKind, d.abKindL, d.abName, 170)
		d.abText.Text = def.Blurb or ""
		d.abText.TextColor3 = Gui.CHALK
		local pv = def.Passives and def.Passives[1]
		Extra.passiveCard.frame.Visible = pv ~= nil
		if pv then
			Extra.passiveCard.name.Text = pv.Name
			Extra.passiveCard.name.TextColor3 = def.Color
			Extra.passiveCard.text.Text = pv.Blurb
		end
	else
		Extra.passiveCard.frame.Visible = false
		d.gem.Visible = false
		d.abName.Text = "No ability"
		d.abName.TextColor3 = Gui.DIM
		d.abKind.Visible = false
		d.abText.Text = "Abilities come with S and S+ players. Recruit one to see theirs here."
		d.abText.TextColor3 = Gui.DIM
	end
	local role = Config.Roles[c.Role]
	d.roleName.Text = role and role.Name or c.Role
	d.roleText.Text = role and role.Blurb or ""
	local odds = 0
	for _, row in ipairs(Spins.table("Char")) do
		if row.item.Key == c.Id then
			odds = row.chance
		end
	end
	d.facts.Height.Text = string.format("%d cm", c.Height)
	d.facts.Rank.Text = c.Tier
	d.facts.Rank.TextColor3 = color
	d.facts["Per recruit"].Text = table.find(Roster.Starters, c.Id) and "Starter" or Extra.pct(odds)
	d.facts.Status.Text = mine and "Recruited" or "Not yet"
	d.facts.Status.TextColor3 = mine and Gui.CHALK or Gui.DIM

	-- Profile
	local bio = Bios[c.Id]
	Extra.bio.name.Text = c.Name
	Extra.bio.line.Text = string.format("%s  /  %s  /  %d cm", c.Tier, role and role.Name or c.Role, c.Height)
	Extra.bio.line.TextColor3 = color
	Extra.bio.text.Text = bio or (c.Name .. " hasn't shared their story yet.")
	Extra.bio.text.TextColor3 = bio and Gui.CHALK or Gui.DIM
end

------------------------------------------------------------------------------------------
-- Locker: equip unlockables, with a live preview in the gym
------------------------------------------------------------------------------------------

local function lockerOpts(prof)
	local opts = {}
	for _, kind in ipairs(COS.Kinds) do
		local key = lockerPick[kind] or (prof.equip and prof.equip[kind]) or Spins.default(kind)
		opts[kind:lower()] = key
	end
	return opts
end

-- The Locker: the practice spike plays in the gym on the left with whatever you point at (on the
-- Intro pose tab your avatar holds the pose instead), and a panel on the right holds the kinds
-- (tabs) and their items as square equip cards: a dark
-- glossy tile with a thick rarity border, the name in the middle and Equip, Equipped or Locked
-- under it. The picked item's name and the Equip plate sit along the bottom.
local function lockerCard(parent, kind, item)
	local color = Spins.rarityColor(item.Rarity)
	local b = make("TextButton", { Name = item.Key, BackgroundColor3 = Color3.fromRGB(34, 36, 46), BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true, Visible = false }, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, b)
	-- the tile's sheen: darker at the foot, a glossy diagonal across the top
	local foot = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.5), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, b)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.45) }) }, foot)
	make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.7, 0.08), Size = UDim2.new(0, 40, 1.8, 0), Rotation = 40, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.9, BorderSizePixel = 0 }, b)
	local icon = item.Color ~= nil
	if kind == "Ball" then
		-- the ball itself, turning slowly in a little viewport
		icon = true
		local vp = make("ViewportFrame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(64, 64), BackgroundTransparency = 1, LightDirection = Vector3.new(-1, -1, -0.5), Ambient = Color3.fromRGB(170, 170, 180) }, b)
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.6, 5.6), Vector3.zero)
		cam.Parent = vp
		vp.CurrentCamera = cam
		local look = BallSkins.build(item.Key, 1, Players.LocalPlayer.Character)
		if not look then
			local classic = Assets.toolbox("Models.Volleyball")
			look = classic and Assets.sanitize(classic:Clone()) or nil
			if look and look:IsA("Model") then
				local _, size = look:GetBoundingBox()
				look:ScaleTo(look:GetScale() * 2 / math.max(size.X, size.Y, size.Z, 0.01))
				local box = look:GetBoundingBox()
				look:PivotTo(box:Inverse() * look:GetPivot())
			end
		end
		if look then
			look.Parent = vp
		end
	end
	if item.Color then
		local sw = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = item.Color, BorderSizePixel = 0 }, b)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, sw)
		local bands = Spins.swatchSequence(item) -- (a colour with bands shows them, top to bottom)
		if bands then
			sw.BackgroundColor3 = Color3.new(1, 1, 1)
			make("UIGradient", { Rotation = 90, Color = bands }, sw)
		end
		make("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.3, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, sw)
	end
	Gui.label(b, {
		Text = item.Name,
		display = true,
		weight = Enum.FontWeight.Heavy,
		TextSize = 26,
		TextWrapped = true,
		TextStrokeTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, icon and 16 or 0),
		Size = UDim2.new(1, -16, 0, 62),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local state = Gui.label(b, { Text = "", display = true, TextSize = 17, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -12, 0, 20), TextXAlignment = Enum.TextXAlignment.Center })
	local edge = make("UIStroke", { Color = color, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local scale = make("UIScale", { Scale = 1 }, b)
	b.MouseEnter:Connect(function()
		scale.Scale = 1.04
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	b.MouseLeave:Connect(function()
		scale.Scale = 1
	end)
	onClick(b, function()
		lockerPick[kind] = item.Key
		MenuController.refresh()
		if kind == "Effect" then
			mods.SceneController.queuePracticeEffect() -- the effect plays once, on the next landing
		end
	end)
	return { button = b, edge = edge, state = state, item = item, color = color }
end

local function buildLocker()
	local p = page("locker")
	mainChrome(p, "locker")
	local panel = make("Frame", {
		Name = "Locker",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -M, 0, 110),
		Size = UDim2.new(0.46, 0, 1, -110 - M),
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.22,
		BorderSizePixel = 0,
	}, p)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	-- short names, so a sixth tab fits: the player cards (unlocked by achievements, not spins)
	local short = { Style = "Style", Color = "Color", Trail = "Trail", Jump = "Jump", Effect = "Effect", Pose = "Pose", Ball = "Ball" }
	local kinds = {}
	for _, kind in ipairs(COS.Kinds) do
		table.insert(kinds, { key = kind, text = short[kind] or SP.Banners[kind].Name })
	end
	table.insert(kinds, { key = "Card", text = "Cards" })
	local _, setKind = Gui.tabs(panel, kinds, { Name = "Kinds", Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 52) }, function(key)
		click("UISelect")
		lockerKind = key
		ui.locker.grid.CanvasPosition = Vector2.zero -- (each kind starts at its Normal section)
		MenuController.refresh()
	end)
	local grid = make("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(14, 76),
		Size = UDim2.new(1, -28, 1, -76 - 110),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Gui.DIM,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, panel)
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 12) }, grid)
	make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	-- each kind's items in sections (the owner: "separate these by rank, normal, and events"):
	-- Normal (from the banners), Ranked (held while you hold the rank), then one per event
	-- (Limited, under that event's name), each keeping Config's Common-to-Mythic order
	local function section(parent, order, title, note)
		local head = make("Frame", { Name = title, Size = UDim2.new(1, 0, 0, 50), BackgroundTransparency = 1, LayoutOrder = order * 2 }, parent)
		Gui.label(head, { Text = title, display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, TextStrokeTransparency = 0.6, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 28) })
		Gui.label(head, { Text = note, TextSize = 14, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 16), Size = UDim2.new(1, -160, 0, 18) })
		Gui.plate(head, { Size = UDim2.fromOffset(46, 5), Position = UDim2.fromOffset(2, 38) }, Gui.SIGNAL)
		local body = make("Frame", { Name = title .. "Items", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order * 2 + 1 }, parent)
		make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10) }, body)
		make("UIGridLayout", { CellSize = UDim2.fromOffset(150, 150), CellPadding = UDim2.fromOffset(16, 16), SortOrder = Enum.SortOrder.LayoutOrder }, body)
		return body
	end
	local chips = {}
	local kindFrames = {}
	for k, kind in ipairs(COS.Kinds) do
		chips[kind] = {}
		local col = make("Frame", { Name = kind, Size = UDim2.new(1, -14, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = k, Visible = false }, grid)
		make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, col)
		kindFrames[kind] = col
		local bodies, events = {}, {}
		for i, item in ipairs(COS[kind]) do
			if not item.Hidden then -- (the Reaper skin's Souls trail comes with the skin)
				-- (the winter's own split by where they come from: the advent calendar's and the Winter
				-- Pass's apart from the banner's and the shop's; the owner, 2026-11-18, "make sure to
				-- organize everything again")
				local group = item.Ranked and "Ranked" or (item.Advent and "Advent") or ((item.Pass and item.Limited) and (item.Limited .. "Pass")) or (item.Limited or "Normal")
				if not bodies[group] then
					if group == "Normal" then
						bodies[group] = section(col, 1, "Normal", "From the banners")
					elseif group == "Ranked" then
						bodies[group] = section(col, 2, "Ranked", "Reach the rank in its season and it's yours for good")
					elseif group == "Advent" then
						table.insert(events, group)
						bodies[group] = section(col, 2 + #events, "Advent calendar", "Winter  /  A door a day, December 1 to 25")
					elseif group == "WinterPass" then
						table.insert(events, group)
						bodies[group] = section(col, 2 + #events, "Winter Pass", "Winter  /  From the Winter Pass's tiers")
					else
						-- (titled by the season, "Halloween", "Winter": not the event's current name,
						-- which for Halloween is now the Colosseum's)
						table.insert(events, group)
						bodies[group] = section(col, 2 + #events, group, "Event  /  Limited")
					end
				end
				local card = lockerCard(bodies[group], kind, item)
				card.button.LayoutOrder = i
				card.button.Visible = true
				-- another season's ranked effect shows only once you've earned it (the refresh below)
				card.pastSeason = item.Ranked ~= nil and not Extra.Ranked.effectInSeason(item, Extra.Ranked.season(os.time()))
				chips[kind][item.Key] = card
			end
		end
	end
	-- the Cards tab: a list of player cards (each a small copy of the real card, with your numbers)
	local cardList = make("ScrollingFrame", {
		Name = "Cards",
		Position = UDim2.fromOffset(14, 76),
		Size = UDim2.new(1, -28, 1, -76 - 110),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Gui.DIM,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Visible = false,
	}, panel)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 18), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 10) }, cardList)
	make("UIListLayout", { Padding = UDim.new(0, 22), SortOrder = Enum.SortOrder.LayoutOrder }, cardList)
	local cardRows = {}
	for i, def in ipairs(Extra.Cards.list()) do
		local row = make("TextButton", { Name = def.Key, Size = UDim2.new(1, 0, 0, 64), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = i }, cardList)
		local mini = Gui.playerCard(row, { Position = UDim2.fromOffset(6, 4), NoWings = true })
		make("UIScale", { Scale = 0.55 }, mini.root)
		local lock = make("Frame", { Position = UDim2.fromOffset(2, 0), Size = UDim2.fromOffset(274, 64), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, BorderSizePixel = 0, ZIndex = 20 }, row)
		local edge = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 2, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, lock)
		local nm = Gui.label(row, { Text = def.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Position = UDim2.fromOffset(292, 2), Size = UDim2.new(1, -300, 0, 26) })
		Gui.label(row, { Text = def.Goal, TextSize = 14, TextColor3 = Gui.DIM, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(292, 28), Size = UDim2.new(1, -300, 0, 18) })
		local state = Gui.label(row, { Text = "", display = true, TextSize = 16, Position = UDim2.fromOffset(292, 46), Size = UDim2.new(1, -300, 0, 20) })
		onClick(row, function()
			lockerPick.Card = def.Key
			MenuController.refresh()
		end)
		cardRows[def.Key] = { row = row, mini = mini, lock = lock, edge = edge, name = nm, state = state }
	end
	-- the picked card, big over the gym (with a spike's word, as when you score)
	local cardPreview = Gui.playerCard(p, { Position = UDim2.fromOffset(M + 20, 160), Visible = false })
	make("UIScale", { Scale = 1.15 }, cardPreview.root)
	-- the picked item along the bottom, and Equip
	make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -102), Size = UDim2.new(1, -32, 0, 1), BackgroundColor3 = Gui.DIM, BackgroundTransparency = 0.6, BorderSizePixel = 0 }, panel)
	local pickName = Gui.label(panel, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 34, TextTruncate = Enum.TextTruncate.AtEnd, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -46), Size = UDim2.new(1, -260, 0, 40) })
	local pickSub = Gui.label(panel, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, RichText = true, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 22, 1, -22), Size = UDim2.new(1, -260, 0, 20) })
	local equip, equipL = actionPlate(panel, { Name = "Equip", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -22), Size = UDim2.fromOffset(210, 60) }, "", 26)
	onClick(equip, function()
		local key = lockerPick[lockerKind]
		local prof = profile()
		if not key then
			return
		end
		if lockerKind == "Card" then
			local unlocked = prof.cards and prof.cards.unlocked or {}
			local def = Extra.Cards.get(key)
			if unlocked[key] then
				Net.get("Profile"):FireServer("equip", "Card", key)
			elseif def then
				toast(def.Stat == "grant" and "This card is given to content creators." or (def.Goal .. " to wear this card."))
			end
			return
		end
		local rankedItem = Spins.item(lockerKind, key)
		if owns(prof, lockerKind, key) then
			Net.get("Profile"):FireServer("equip", lockerKind, key)
		elseif rankedItem and rankedItem.Ranked then
			-- a ranked score effect: earned by reaching its rank in its season, for good
			toast(string.format("Reach %s in ranked this season and it's yours for good.", rankedItem.Ranked))
		else
			banner = lockerKind
			recruitTab = "Cosmetic"
			MenuController.go("recruit")
		end
	end)
	local caption = Gui.label(p, { Text = "", TextSize = 18, weight = Enum.FontWeight.Medium, RichText = true, TextStrokeTransparency = 0.5, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, M, 1, -M), Size = UDim2.new(0.5, -M, 0, 24) })
	-- Rest in Peace: your gravestone's words and picture (Config.Grave)
	local custom = hairButton(panel, { Name = "Customize", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -240, 1, -30), Size = UDim2.fromOffset(150, 44), Visible = false }, "Customize", 18)
	onClick(custom, function()
		Extra.openGraveEditor()
	end)
	ui.locker = { setKind = setKind, chips = chips, kindFrames = kindFrames, pickName = pickName, pickSub = pickSub, equipL = equipL, caption = caption, grid = grid, cardList = cardList, cardRows = cardRows, cardPreview = cardPreview, custom = custom }
end

-- The Locker's Cards tab: every player card with your own numbers on it (locked ones dimmed, with
-- how far along you are), the picked one big over the gym, and Equip.
-- A card with Avatar (the Content Creator card) shows your own avatar mid-spike: posed again only
-- when your character or spike style changes.
function Extra.cardAvatar(card)
	local c = player.Character
	local key = c and (tostring(c) .. tostring(c:GetAttribute(Config.Cosmetics.Attribute.Style))) or nil
	if card.avatarKey ~= key then
		card.avatarKey = key
		mods.AnimationController.portrait(card.viewport, c, mods.AnimationController.cardPose(c))
	end
end

function Extra.refreshCards(prof)
	local L = ui.locker
	local C = Extra.Cards
	local cs = prof.cards or {}
	local stats = cs.stats or {}
	local unlocked = cs.unlocked or {}
	local equipped = prof.equip and prof.equip.Card or C.default()
	if not C.get(equipped) or not unlocked[equipped] then
		equipped = C.default()
	end
	local picked = C.get(lockerPick.Card) and lockerPick.Card or equipped
	lockerPick.Card = picked
	local char = Roster.get(prof.char or "")
	local tier = char and char.Tier or ""
	local line = char and (char.Name .. "  /  " .. roleName(char.Role)) or ""
	local team = Config.Teams.Home.Color
	local function data(def, withWord)
		local value, label = C.display(def, stats)
		return {
			userId = player.UserId,
			name = player.DisplayName,
			tier = tier,
			tierColor = tierColor(tier),
			line = line,
			value = value,
			label = label,
			word = withWord and (Config.Match.Celebrate.Spike or "KILL!") or nil,
			title = def.Key ~= C.default() and string.upper(def.Name) or nil,
		}
	end
	for key, r in pairs(L.cardRows) do
		local def = C.get(key)
		r.mini.set(C.look(def, team, stats.rank, stats.rankedRp), data(def, false))
		if def.Look.Avatar then
			Extra.cardAvatar(r.mini)
		end
		local have = unlocked[key] == true
		r.lock.Visible = not have
		local got, need = C.progress(def, stats)
		if key == equipped then
			r.state.Text = "EQUIPPED"
			r.state.TextColor3 = Gui.SIGNAL
		elseif have then
			r.state.Text = "EQUIP"
			r.state.TextColor3 = Gui.CHALK
		elseif def.Stat == "rank" or def.Stat == "grant" then
			r.state.Text = def.Stat == "grant" and "GIVEN ONLY" or "LOCKED"
			r.state.TextColor3 = Gui.DIM
		else
			r.state.Text = string.format("LOCKED   %s / %s", Gui.num(got), Gui.num(need))
			r.state.TextColor3 = Gui.DIM
		end
		r.name.TextColor3 = key == picked and Gui.SIGNAL or Gui.CHALK
		r.edge.Transparency = key == picked and 0 or 1
	end
	local def = C.get(picked)
	L.cardPreview.set(C.look(def, team, stats.rank, stats.rankedRp), data(def, true))
	if def.Look.Avatar then
		Extra.cardAvatar(L.cardPreview)
	end
	L.pickName.Text = def.Name
	local got, need = C.progress(def, stats)
	if unlocked[picked] then
		L.pickSub.Text = def.Goal
	elseif def.Stat == "grant" then
		L.pickSub.Text = def.Goal .. " (the developers give it)"
	elseif def.Stat == "rank" then
		L.pickSub.Text = def.Goal .. " to unlock it"
	else
		L.pickSub.Text = string.format("%s to unlock it (%s / %s)", def.Goal, Gui.num(got), Gui.num(need))
	end
	L.equipL.Text = unlocked[picked] and (picked == equipped and "Equipped" or "Equip") or "Locked"
end

local function refreshLocker(prof)
	local L = ui.locker
	L.setKind(lockerKind)
	local isCard = lockerKind == "Card"
	L.custom.Visible = false -- (Rest in Peace's own Customize: below, when it's picked)
	L.grid.Visible = not isCard
	L.cardList.Visible = isCard
	L.cardPreview.root.Visible = isCard
	for kind, list in pairs(L.chips) do
		local equipped = prof.equip and prof.equip[kind] or Spins.default(kind)
		local picked = lockerPick[kind] or equipped
		L.kindFrames[kind].Visible = kind == lockerKind
		for key, card in pairs(list) do
			local have = owns(prof, kind, key)
			if card.pastSeason then
				card.button.Visible = have
			end
			if key == equipped then
				card.state.Text = "EQUIPPED"
				card.state.TextColor3 = card.color
			elseif have then
				card.state.Text = "EQUIP"
				card.state.TextColor3 = Gui.CHALK
			else
				card.state.Text = "LOCKED"
				card.state.TextColor3 = Gui.DIM
			end
			-- the card being previewed glows white; locked ones sit back
			card.edge.Color = key == picked and Color3.new(1, 1, 1) or card.color
			card.edge.Transparency = have and 0 or 0.45
			card.button.BackgroundColor3 = key == picked and Color3.fromRGB(52, 56, 70) or Color3.fromRGB(34, 36, 46)
		end
	end
	if isCard then
		-- the Cards tab: your avatar holds its pose behind the big card
		Extra.refreshCards(prof)
		local o = lockerOpts(prof)
		o.posing = true
		L.caption.Text = "<b>Player card</b>   what everyone sees when you score"
		if shown and screen == "locker" then
			mods.SceneController.setPractice(o)
		end
		return
	end
	local key = lockerPick[lockerKind] or (prof.equip and prof.equip[lockerKind]) or Spins.default(lockerKind)
	lockerPick[lockerKind] = key
	local item = Spins.item(lockerKind, key)
	L.custom.Visible = lockerKind == "Effect" and key == "Grave" and owns(prof, "Effect", "Grave")
	L.pickName.Text = item and item.Name or key
	L.pickSub.Text = item and string.format('<font color="#%s">%s</font>  %s', Spins.rarityColor(item.Rarity):ToHex(), item.Rarity, item.Ranked and string.format("Ranked Season %d: reach %s that season and it's yours for good", item.Season or Extra.Ranked.season(os.time()), item.Ranked) or SP.Banners[lockerKind].Name) or ""
	-- the character you play wears a skin with its own jump (the Fallen Angel): say it takes over
	local skinKey = lockerKind == "Jump" and prof.char and Extra.HW.skinOf(prof.skins, prof.char) or nil
	local skinDef = skinKey and Config.Halloween.Skins[skinKey]
	if skinDef and skinDef.Jump then
		local c = Roster.get(prof.char)
		L.pickSub.Text = L.pickSub.Text .. string.format("   <font color=\"#%s\">%s jumps with the %s skin's own jump while it's on</font>", skinDef.Tint:ToHex(), c and c.Name or "Your player", skinDef.Name)
	end
	local equipped = prof.equip and prof.equip[lockerKind] == key
	if owns(prof, lockerKind, key) then
		L.equipL.Text = equipped and "Equipped" or "Equip"
	else
		L.equipL.Text = (item and item.Ranked) and ("Reach " .. item.Ranked) or "Recruit it"
	end
	local o = lockerOpts(prof)
	local function nm(kind, k)
		local it = Spins.item(kind, k)
		return it and it.Name or k
	end
	-- the Intro pose tab previews the pose: your avatar holds it instead of spiking
	o.posing = lockerKind == "Pose"
	if o.posing then
		L.caption.Text = string.format("<b>Preview</b>   %s  (the matchup intro, and after a win)", nm("Pose", o.pose))
	else
		L.caption.Text = string.format("<b>Preview</b>   %s  /  %s  /  %s  /  %s  /  %s  /  %s", nm("Style", o.style), nm("Color", o.color), nm("Trail", o.trail), nm("Jump", o.jump), nm("Effect", o.effect), nm("Ball", o.ball))
	end
	if shown and screen == "locker" then
		mods.SceneController.setPractice(o)
	end
end

------------------------------------------------------------------------------------------
-- Shop: V Point and Gold packs for Robux, and a big way into Recruit
------------------------------------------------------------------------------------------

-- the Shop's rows, each pack a Developer Product: V Points and Gold (Config.Shop), lucky spins
-- (Config.Lucky), then the boosts: 2x VP and 2x Luck (Config.Boosts). `amount` is what a card shows.
local SHOP_ROWS = {
	{ key = "VP", tab = "Currency", title = "V Points", note = "Recruit players and looks", icon = Gui.icon.vp },
	{ key = "Gold", tab = "Currency", title = "Gold", note = "Upgrade your players' stats", icon = Gui.icon.gold },
	{ key = "Lucky", tab = "Lucky", title = "Lucky spins", note = "Better odds on any banner, no Commons", icon = function(parent, size)
		return Gui.sparkle(parent, size, Gui.GOLD)
	end, amount = function(pack)
		return "x" .. pack.Lucky
	end },
	{ key = "Boost", tab = "Boosts", title = "2x V Points", note = "Double VP from matches, tournaments and dailies", icon = Gui.icon.vp, amount = function(pack)
		return Extra.boostLength(pack.BoostVP)
	end },
	-- (2x only: the 4x-16x picker came off the Shop, the owner, 2026-10-16: "actually remove the 4x
	-- and stuff from the shop"; the admin panel's Luck events keep them, and bought ones still work)
	{ key = "LuckBoost", tab = "Boosts", title = "2x Luck", note = "A- and up twice as likely", icon = function(parent, size)
		return Gui.sparkle(parent, size, Color3.fromRGB(190, 110, 255))
	end, amount = function(pack)
		return Extra.boostLength(pack.BoostLuck)
	end },
	-- (the owner, 2026-10-29: "make some more robux options too. new game, new revenue")
	{ key = "Special", tab = "Specials", title = "Specials", note = "Fragments, a pick of any S player, big bundles", icon = function(parent, size)
		return Gui.sparkle(parent, size, Gui.SIGNAL)
	end, amount = function(pack)
		return pack.Label or pack.Name
	end },
}

-- 900 -> "15 min", 3600 -> "1 hr", 5400 -> "1.5 hr"
function Extra.boostLength(seconds)
	local m = math.floor((seconds or 0) / 60 + 0.5)
	if m < 60 then
		return m .. " min"
	end
	return (m % 60 == 0 and tostring(m / 60) or string.format("%.1f", m / 60)) .. " hr"
end

local function shopPacks(key)
	local lists = { VP = Config.Shop.Packs, Gold = Config.Shop.GoldPacks, Lucky = Config.Lucky.Packs, Boost = Config.Boosts.Packs, LuckBoost = Config.Boosts.LuckPacks, LuckBoost4 = Config.Boosts.LuckPacks4, LuckBoost6 = Config.Boosts.LuckPacks6, LuckBoost8 = Config.Boosts.LuckPacks8, LuckBoost16 = Config.Boosts.LuckPacks16, Bundle = Config.Bundles.Packs, PassGift = Config.Passes.GiftPacks, Special = Config.Specials.Packs }
	return lists[key] or {}
end

-- Each pack's Robux price in a kind, looked up once (the luck tiers' as you first show them).
function Extra.fetchPrices(kind)
	Extra.pricesAsked = Extra.pricesAsked or {}
	if Extra.pricesAsked[kind] then
		return
	end
	Extra.pricesAsked[kind] = true
	for i, pack in ipairs(shopPacks(kind)) do
		if pack.Id ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(pack.Id, Enum.InfoType.Product)
				end)
				if ok and info and info.PriceInRobux then
					packPrices[kind] = packPrices[kind] or {}
					packPrices[kind][i] = info.PriceInRobux
					MenuController.refresh()
				end
			end)
		end
	end
end

-- The Shop's Deals tab: the bundles (Config.Bundles) in a row of two wide cards, then the game
-- passes (Config.Passes) in a row of three. `prices` takes each bundle's price label, which
-- refreshShop fills like the packs'.
Extra.passPrices = {} -- pass key -> its price in Robux, looked up once
function Extra.buildDeals(holder, prices)
	local d = { bundles = {}, passes = {} }
	local function heading(text, note, y)
		Gui.label(holder, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextStrokeTransparency = 0.6, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), Position = UDim2.fromOffset(0, y) })
		Gui.label(holder, { Text = note, TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(420, 20), Position = UDim2.new(1, 0, 0, y + 12) })
		Gui.plate(holder, { Size = UDim2.fromOffset(60, 6), Position = UDim2.fromOffset(2, y + 40) }, Gui.SIGNAL)
	end
	-- a ribbon in a card's top-left corner ("ONE TIME", "BEST VALUE")
	local function ribbon(card, text, color)
		local r = Gui.plate(card, { Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(120, 26) }, color)
		Gui.label(r, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = 15, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 })
		return r
	end

	heading("Bundles", "Way more than the packs bought one by one", 0)
	for i, pack in ipairs(Config.Bundles.Packs) do
		local entry = Economy.pack("Bundle", i)
		local card = Gui.card(holder, { Size = UDim2.fromOffset(414, 224), Position = UDim2.fromOffset((i - 1) * 428, 56), ClipsDescendants = true })
		Gui.halftone(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.6, 1), ImageColor3 = Gui.GOLD, ImageTransparency = 0.88 })
		ribbon(card, pack.Once and "ONE TIME" or "BEST VALUE", pack.Once and Color3.fromRGB(255, 90, 60) or Gui.GOLD)
		local icon = Gui.sparkle(card, 64, Gui.GOLD)
		icon.AnchorPoint = Vector2.new(1, 0)
		icon.Position = UDim2.new(1, -16, 0, 12)
		Gui.label(card, { Text = pack.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 36, Position = UDim2.fromOffset(16, 44), Size = UDim2.new(1, -100, 0, 40) })
		Gui.label(card, { Text = Economy.describe(Economy.packGrant(entry)), TextSize = 17, weight = Enum.FontWeight.Medium, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 88), Size = UDim2.new(1, -32, 0, 44) })
		if pack.Value then
			Gui.label(card, { Text = string.format("Worth R$ %s in packs", Gui.num(pack.Value)), TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.GOLD, Position = UDim2.fromOffset(16, 136), Size = UDim2.new(1, -32, 0, 18) })
		end
		local buy, price = actionPlate(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -16), Size = UDim2.fromOffset(220, 46) }, "", 22)
		onClick(buy, function()
			if Economy.boughtOnce(entry, profile().bundles) then
				return
			end
			if pack.Id ~= 0 then
				pcall(function()
					MarketplaceService:PromptProductPurchase(player, pack.Id)
				end)
			elseif profile().studio then
				Net.get("Profile"):FireServer("buy", i, "Bundle")
			end
		end)
		-- a bundle sold once can't be gifted (it's the buyer's own first boost)
		if not pack.Once then
			local gift = hairButton(card, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(96, 46) }, "Gift", 18)
			onClick(gift, function()
				MenuController.openGift("Bundle", i)
			end)
		end
		prices.Bundle[i] = price
		d.bundles[i] = { entry = entry, buy = buy, price = price }
		if pack.Id ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(pack.Id, Enum.InfoType.Product)
				end)
				if ok and info and info.PriceInRobux then
					packPrices.Bundle[i] = info.PriceInRobux
					MenuController.refresh()
				end
			end)
		end
	end

	heading("Game passes", "Yours for good, in every match", 284)
	-- each pass's own icon (the owner: "make icons for gamepasses and update all of them"; drawn by
	-- tools/generate_pass_icons.py and set on the pass in Creator Hub), read from Roblox
	local n = #Config.Passes.Order
	local w = math.floor((842 - (n - 1) * 14) / n)
	for i, key in ipairs(Config.Passes.Order) do
		local def = Config.Passes[key]
		local card = Gui.card(holder, { Size = UDim2.fromOffset(w, 224), Position = UDim2.fromOffset((i - 1) * (w + 14), 340), ClipsDescendants = true })
		Gui.halftone(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.94 })
		-- (four or more to a row: a smaller name over two lines, the blurb the card's whole width)
		local tight = n >= 4
		Gui.label(card, { Text = def.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = tight and 22 or 30, TextWrapped = tight, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = key == "VIP" and Gui.GOLD or Gui.CHALK, Position = UDim2.fromOffset(16, 14), Size = UDim2.new(1, tight and -76 or -96, 0, tight and 52 or 34) })
		Gui.label(card, { Text = def.Blurb, TextSize = tight and 14 or 15, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, tight and 70 or 54), Size = UDim2.new(1, tight and -32 or -96, 0, tight and 88 or 80) })
		local icon = Extra.passIcon(card, tight and 52 or 64)
		local buy, price = actionPlate(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -16), Size = UDim2.new(1, tight and -108 or -120, 0, 46) }, "", tight and 20 or 22)
		-- buy it for someone else (the owner, 2026-10-21: "Make all the gamepasses giftable")
		local giftAt = Extra.passGiftIndex("Passes", key)
		if giftAt then
			local giftB = hairButton(card, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(tight and 72 or 88, 46) }, "Gift", 18)
			onClick(giftB, function()
				MenuController.openGift("PassGift", giftAt)
			end)
		end
		onClick(buy, function()
			if def.PassId ~= 0 and not (profile().passes and profile().passes[key]) then
				pcall(function()
					MarketplaceService:PromptGamePassPurchase(player, def.PassId)
				end)
			end
		end)
		d.passes[key] = { buy = buy, price = price }
		if def.PassId ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(def.PassId, Enum.InfoType.GamePass)
				end)
				Extra.setPassIcon(icon, ok and info)
				if ok and info and info.PriceInRobux then
					Extra.passPrices[key] = info.PriceInRobux
					MenuController.refresh()
				end
			end)
		end
	end
	Extra.deals = d
end

-- The gift product (Config.Passes.GiftPacks) for a pass or perk key ("Passes" or "Perks"), by index.
function Extra.passGiftIndex(field, key)
	for i, p in ipairs(Config.Passes.GiftPacks) do
		if p[field] and p[field][1] == key then
			return i
		end
	end
	return nil
end

-- A game pass's icon in a shop card's top right corner, round as Roblox shows it (hidden until
-- the pass's info says what it is: Extra.setPassIcon).
function Extra.passIcon(card, size)
	local icon = make("ImageLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false, ZIndex = 3 }, card)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, icon)
	return icon
end

function Extra.setPassIcon(icon, info)
	local id = type(info) == "table" and tonumber(info.IconImageAssetId) or 0
	if id and id > 0 then
		icon.Image = "rbxassetid://" .. id
		icon.Visible = true
	end
end

-- After refreshShop's prices: a bundle bought once and a pass owned say so.
function Extra.refreshDeals(prof)
	local d = Extra.deals
	if not d then
		return
	end
	for _, b in ipairs(d.bundles) do
		if Economy.boughtOnce(b.entry, prof.bundles) then
			b.price.Text = "Bought"
		end
	end
	for key, e in pairs(d.passes) do
		local def = Config.Passes[key]
		if prof.passes and prof.passes[key] then
			e.price.Text = "Owned"
		elseif def.PassId ~= 0 then
			e.price.Text = Extra.passPrices[key] and ("R$ " .. Extra.passPrices[key]) or "..."
		else
			e.price.Text = "Soon"
		end
	end
	Extra.refreshSub(prof)
end

-- The Specials tab's second row: the subscriptions (Config.Subscriptions, the owner, 2026-10-30:
-- "lets make a subscription for more vp and more luck"), a card each side by side: Roblox's icon
-- and monthly price, Subscribe opens Roblox's prompt, Subscribed while it's on. One without an id
-- has no card.
function Extra.buildSub(holder, y)
	local Subs = Config.Subscriptions
	local keys = {}
	for _, key in ipairs(Subs.Order) do
		if Subs[key].Id ~= "" then
			table.insert(keys, key)
		end
	end
	if #keys == 0 then
		return
	end
	Gui.label(holder, { Text = "Subscriptions", display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextStrokeTransparency = 0.6, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), Position = UDim2.fromOffset(0, y) })
	Gui.label(holder, { Text = "Renew every month, cancel any time", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(420, 20), Position = UDim2.new(1, 0, 0, y + 12) })
	Gui.plate(holder, { Size = UDim2.fromOffset(60, 6), Position = UDim2.fromOffset(2, y + 40) }, Gui.SIGNAL)
	Extra.subs = {}
	local w = math.floor((842 - (#keys - 1) * 14) / #keys)
	for i, key in ipairs(keys) do
		local def = Subs[key]
		local card = Gui.card(holder, { Size = UDim2.fromOffset(w, 224), Position = UDim2.fromOffset((i - 1) * (w + 14), y + 56), ClipsDescendants = true })
		Gui.halftone(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.6, 1), ImageColor3 = key == "Luck" and Gui.GOLD or Gui.SIGNAL, ImageTransparency = 0.88 })
		Gui.label(card, { Text = def.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 36, TextColor3 = key == "Luck" and Gui.GOLD or Gui.SIGNAL, Position = UDim2.fromOffset(16, 14), Size = UDim2.new(1, -110, 0, 40) })
		Gui.label(card, { Text = def.Blurb, TextSize = 16, weight = Enum.FontWeight.Medium, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 60), Size = UDim2.new(1, -120, 0, 80) })
		local icon = Extra.passIcon(card, 84)
		local buy, price = actionPlate(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -16), Size = UDim2.new(1, -32, 0, 46) }, "", 20)
		onClick(buy, function()
			local prof = profile()
			if prof.passes and prof.passes["Sub" .. key] then
				return
			end
			pcall(function()
				MarketplaceService:PromptSubscriptionPurchase(player, def.Id)
			end)
		end)
		local entry = { key = key, price = price, display = nil }
		Extra.subs[i] = entry
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetSubscriptionProductInfoAsync(def.Id)
			end)
			if ok and type(info) == "table" then
				Extra.setPassIcon(icon, info)
				-- (priced in Robux, or in the player's own money)
				if tonumber(info.PriceInRobux) and info.PriceInRobux > 0 then
					entry.display = "R$ " .. info.PriceInRobux
				elseif type(info.DisplayPrice) == "string" and info.DisplayPrice ~= "" then
					entry.display = info.DisplayPrice
				end
				MenuController.refresh()
			end
		end)
	end
end

-- The subscription cards' buttons: Subscribed while one's active, else its price a month.
function Extra.refreshSub(prof)
	for _, s in ipairs(Extra.subs or {}) do
		if prof.passes and prof.passes["Sub" .. s.key] then
			s.price.Text = "Subscribed"
		else
			s.price.Text = s.display and ("Subscribe  " .. s.display .. " / month") or "Subscribe"
		end
	end
end

-- The Lucky tab's second row: lucky spins for V Points (Config.Lucky.VPCost each, the owner:
-- "exchange vp for lucky spins rate of 250 vpoints for 1"), one card per Config.Lucky.Trade amount.
-- refreshShop says how much VP you have in its note.
function Extra.buildLuckyTrade(holder, y)
	Gui.label(holder, { Text = "Trade V Points", display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextStrokeTransparency = 0.6, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), Position = UDim2.fromOffset(0, y) })
	Extra.luckyTradeNote = Gui.label(holder, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(420, 20), Position = UDim2.new(1, 0, 0, y + 12) })
	Gui.plate(holder, { Size = UDim2.fromOffset(60, 6), Position = UDim2.fromOffset(2, y + 40) }, Gui.SIGNAL)
	for i, n in ipairs(Config.Lucky.Trade) do
		local card = Gui.card(holder, { Size = UDim2.fromOffset(200, 224), Position = UDim2.fromOffset((i - 1) * 214, y + 56), ClipsDescendants = true })
		Gui.halftone(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.94 })
		local icon = Gui.sparkle(card, 58, Gui.GOLD)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 16)
		Gui.label(card, { Text = "x" .. n, display = true, weight = Enum.FontWeight.Heavy, TextSize = 42, Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 80), TextXAlignment = Enum.TextXAlignment.Center })
		Gui.label(card, { Text = n == 1 and "Lucky Spin" or (n .. " Lucky Spins"), TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 128), TextXAlignment = Enum.TextXAlignment.Center })
		local buy = actionPlate(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(172, 44) }, Gui.num(n * Config.Lucky.VPCost) .. " VP", 20)
		onClick(buy, function()
			Net.get("Profile"):FireServer("luckyTrade", n)
		end)
	end
end

-- The Shop's Trade tab (the owner, 2026-10-21: "50 gold for 1 vp ... and make x2 vp purchasable
-- with coins or vp so coins have a use for late game"): V Points for Gold (Config.Exchange), and 2x
-- VP for Gold or VP (Config.Boosts.CurrencyPacks).
function Extra.buildGoldTrade(holder)
	local function heading(text, note, y)
		Gui.label(holder, { Text = text, display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextStrokeTransparency = 0.6, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), Position = UDim2.fromOffset(0, y) })
		local l = Gui.label(holder, { Text = note, TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(420, 20), Position = UDim2.new(1, 0, 0, y + 12) })
		Gui.plate(holder, { Size = UDim2.fromOffset(60, 6), Position = UDim2.fromOffset(2, y + 40) }, Gui.SIGNAL)
		return l
	end
	local function cardAt(i, y)
		local card = Gui.card(holder, { Size = UDim2.fromOffset(200, 224), Position = UDim2.fromOffset((i - 1) * 214, y + 56), ClipsDescendants = true })
		Gui.halftone(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.94 })
		return card
	end
	heading("V Points for Gold", string.format("%d Gold for each V Point", Config.Exchange.GoldPerVP), 0)
	for i, n in ipairs(Config.Exchange.Amounts) do
		local card = cardAt(i, 0)
		local icon = Gui.icon.vp(card, 58)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 16)
		Gui.label(card, { Text = Gui.num(n), display = true, weight = Enum.FontWeight.Heavy, TextSize = 42, Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 80), TextXAlignment = Enum.TextXAlignment.Center })
		Gui.label(card, { Text = "V Points", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 128), TextXAlignment = Enum.TextXAlignment.Center })
		local buy = actionPlate(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(172, 44) }, Gui.num(Economy.exchangeCost(n)) .. " Gold", 20)
		onClick(buy, function()
			Net.get("Profile"):FireServer("exchange", n)
		end)
	end
	heading("2x V Points", "For Gold or V Points: adds to any you have", 284)
	for i, pack in ipairs(Config.Boosts.CurrencyPacks) do
		local card = cardAt(i, 284)
		local icon = Gui.icon.vp(card, 40)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 10)
		Gui.label(card, { Text = Extra.boostLength(pack.BoostVP), display = true, weight = Enum.FontWeight.Heavy, TextSize = 34, Size = UDim2.new(1, 0, 0, 38), Position = UDim2.fromOffset(0, 52), TextXAlignment = Enum.TextXAlignment.Center })
		Gui.label(card, { Text = "of 2x V Points", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 90), TextXAlignment = Enum.TextXAlignment.Center })
		local byGold = actionPlate(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -58), Size = UDim2.fromOffset(172, 38) }, Gui.num(pack.Gold) .. " Gold", 18)
		local byVP = hairButton(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(172, 38) }, Gui.num(pack.VP) .. " VP", 18)
		onClick(byGold, function()
			Net.get("Profile"):FireServer("boostBuy", i, "Gold")
		end)
		onClick(byVP, function()
			Net.get("Profile"):FireServer("boostBuy", i, "VP")
		end)
	end
end

local function buildShop()
	local p = page("shop")
	mainChrome(p, "shop")
	-- two tabs (the owner added lucky spins and 2x VP boosts to sell), two rows each
	local _, setTab = segmented(p, { { key = "Deals", text = "Deals" }, { key = "Specials", text = "Specials" }, { key = "Currency", text = "V Points & Gold" }, { key = "Lucky", text = "Lucky spins" }, { key = "Boosts", text = "Boosts" }, { key = "Trade", text = "Trade Gold" } }, { Name = "ShopTabs", Position = UDim2.fromOffset(M, 150), Size = UDim2.fromOffset(842, 46) }, function(key)
		Extra.shopTab = key
		MenuController.refresh()
	end)
	-- the original Spike Rush's passes carry over (the owner, 2026-10-29: "add a gamepass check
	-- button ... to transfer over old spike:rush purchases"): the server checks the account
	-- (at the right end of the Perks heading's row: on its title it covered "Perks")
	local restore = hairButton(p, { Name = "RestorePasses", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M, 0, 132), Size = UDim2.fromOffset(280, 40) }, "Restore Spike Rush passes", 17)
	onClick(restore, function()
		toast("Checking your account for Spike Rush passes...")
		sendProfile("restorePasses")
	end)
	-- watch a rewarded video ad for 2x Luck (Config.Boosts.AdPacks): only shown while Roblox has
	-- one ready for this player (checked when the Shop opens and every half minute)
	Extra.adButton = hairButton(p, { Name = "WatchAd", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M - 294, 0, 132), Size = UDim2.fromOffset(330, 40), Visible = false }, "Watch an ad: FREE 2x Luck (10 min)", 17)
	onClick(Extra.adButton, function()
		Extra.adButton.Visible = false
		sendProfile("watchAd")
	end)
	task.spawn(function()
		while Extra.adButton and Extra.adButton.Parent do
			local ok, res = pcall(function()
				return game:GetService("AdService"):GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
			end)
			Extra.adButton.Visible = ok and res ~= nil and res.AdAvailabilityResult == Enum.AdAvailabilityResult.IsAvailable
			task.wait(30)
		end
	end)
	local packs = make("Frame", { Name = "Packs", Position = UDim2.fromOffset(M, 210), Size = UDim2.fromOffset(4 * 200 + 3 * 14, 560), BackgroundTransparency = 1 }, p)
	local tabs = {}
	for _, key in ipairs({ "Deals", "Specials", "Currency", "Lucky", "Boosts", "Trade" }) do
		tabs[key] = make("Frame", { Name = key, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, packs)
	end
	local prices = { VP = {}, Gold = {}, Lucky = {}, Boost = {}, LuckBoost = {}, Bundle = {}, Special = {} }
	local notes = {}
	local rowsIn = { Currency = 0, Lucky = 0, Boosts = 0, Specials = 0 }
	for _, row in ipairs(SHOP_ROWS) do
		rowsIn[row.tab] = rowsIn[row.tab] + 1
		local y = (rowsIn[row.tab] - 1) * 284
		local holder = tabs[row.tab]
		Gui.label(holder, { Text = row.title, display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextStrokeTransparency = 0.6, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), Position = UDim2.fromOffset(0, y) })
		notes[row.key] = Gui.label(holder, { Text = row.note, TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.SIGNAL, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(420, 20), Position = UDim2.new(1, 0, 0, y + 12) })
		Gui.plate(holder, { Size = UDim2.fromOffset(60, 6), Position = UDim2.fromOffset(2, y + 40) }, Gui.SIGNAL)
		if row.tiered then
			-- the luck tiers (the owner, 2026-10-16: "Add 4x 6x 8x and 16x luck ... to the shop"): pick
			-- one, the four lengths below are its packs; the note moves under the cards' row
			notes[row.key].Visible = false
			local items = {}
			for _, m in ipairs(Config.Boosts.LuckTiers) do
				table.insert(items, { key = m, text = m .. "x" })
			end
			local _, setTier = segmented(holder, items, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, y), Size = UDim2.fromOffset(470, 38) }, function(key)
				Extra.luckTierSel = key
				MenuController.refresh()
			end)
			setTier(Extra.luckTierSel)
			Extra.luckCards = {}
		end
		for i, pack in ipairs(shopPacks(row.key)) do
			local card = Gui.card(holder, { Size = UDim2.fromOffset(200, 224), Position = UDim2.fromOffset((i - 1) * 214, y + 56), ClipsDescendants = true })
			Gui.halftone(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.94 })
			local icon = row.icon(card, 58)
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.new(0.5, 0, 0, 16)
			local amountL = Gui.label(card, { Text = row.amount and row.amount(pack) or Gui.num(pack[row.key]), display = true, weight = Enum.FontWeight.Heavy, TextSize = 42, Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 80), TextXAlignment = Enum.TextXAlignment.Center })
			local nameL = Gui.label(card, { Text = pack.Name, TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 128), TextXAlignment = Enum.TextXAlignment.Center })
			if row.key == "Special" then
				-- what's in it, in small type under the name (a Special is several things at once)
				nameL.Text = Economy.describe(Economy.packGrant(Economy.pack("Special", i)))
				nameL.TextSize = 12
				nameL.TextWrapped = true
				nameL.Size = UDim2.new(1, -16, 0, 36)
				nameL.Position = UDim2.fromOffset(8, 124)
			end
			local buy, price = actionPlate(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(172, 44) }, "", 20)
			-- the luck row sells its picked tier's pack in this slot (Extra.luckKind)
			local function current()
				local kind = row.tiered and Extra.luckKind() or row.key
				return kind, shopPacks(kind)[i] or pack
			end
			if row.tiered then
				Extra.luckCards[i] = { amount = amountL, name = nameL }
			end
			-- buy it for someone else (the owner: "add a gifting system")
			local gift = hairButton(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(56, 28) }, "Gift", 15)
			onClick(gift, function()
				MenuController.openGift((current()), i)
			end)
			onClick(buy, function()
				local kind, pk = current()
				if pk.Id ~= 0 then
					pcall(function()
						MarketplaceService:PromptProductPurchase(player, pk.Id)
					end)
				elseif profile().studio then
					Net.get("Profile"):FireServer("buy", i, kind)
				end
			end)
			prices[row.key][i] = price
			if pack.Id ~= 0 then
				task.spawn(function()
					local ok, info = pcall(function()
						return MarketplaceService:GetProductInfo(pack.Id, Enum.InfoType.Product)
					end)
					if ok and info and info.PriceInRobux then
						packPrices[row.key][i] = info.PriceInRobux
						MenuController.refresh()
					end
				end)
			end
		end
	end
	Extra.buildDeals(tabs.Deals, prices)
	Extra.buildSub(tabs.Specials, 284)
	Extra.buildLuckyTrade(tabs.Lucky, 284)
	Extra.buildGoldTrade(tabs.Trade)

	-- Recruit: the big way in, bottom right like Home's Match plate
	local recruit, recruitPlate = Gui.plateButton(p, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -M, 1, -M), Size = UDim2.fromOffset(440, 128) }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	Gui.halftone(recruitPlate.Body, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.7, 1) })
	local inset = Gui.plateInset(recruitPlate)
	local rIcon = Gui.icon.recruit(recruit, 58, Gui.LINE)
	rIcon.Position = UDim2.fromOffset(inset, 34)
	rIcon.ZIndex = 2
	Gui.label(recruit, { Text = "Recruit", display = true, weight = Enum.FontWeight.Heavy, TextSize = 66, TextColor3 = Gui.LINE, Size = UDim2.fromOffset(280, 72), Position = UDim2.fromOffset(inset + 72, 10), ZIndex = 2 })
	Gui.label(recruit, { Text = "Players, spike styles, colours, trails and effects", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.LINE, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(300, 40), Position = UDim2.fromOffset(inset + 76, 82), ZIndex = 2 })
	onClick(recruit, goRecruit)

	-- where Gold also comes from, bottom left like Home's tip line
	local P = Config.Progression
	Gui.label(p, {
		Text = string.format("Gold also comes from matches: %d for a win, %d for a loss and %d for every kill, ace or block. The match MVP earns %d extra V Points.", P.WinGold, P.LossGold, P.PlayGold, P.MvpVP),
		TextSize = 17,
		TextWrapped = true,
		TextStrokeTransparency = 0.5,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, M, 1, -M - 6),
		Size = UDim2.new(1, -(M * 2 + 440 + 40), 0, 48),
	})
	-- Perks, on the right: your own sounds and score image (VP, or a game pass)
	local perkCol = make("Frame", { Name = "Perks", Position = UDim2.fromOffset(M + 4 * 214 + 30, 150), Size = UDim2.new(1, -(M + 4 * 214 + 30 + M), 0, 560), BackgroundTransparency = 1 }, p)
	Gui.label(perkCol, { Text = "Perks", display = true, weight = Enum.FontWeight.Heavy, TextSize = 32, TextStrokeTransparency = 0.6, Size = UDim2.new(1, 0, 0, 36) })
	Gui.plate(perkCol, { Size = UDim2.fromOffset(60, 6), Position = UDim2.fromOffset(2, 40) }, Gui.SIGNAL)
	local perks = {}
	for i, key in ipairs(Config.Perks.Order) do
		local def = Config.Perks[key]
		local card = Gui.card(perkCol, { Position = UDim2.fromOffset(0, 56 + (i - 1) * 252), Size = UDim2.new(1, 0, 0, 236), ClipsDescendants = true })
		Gui.label(card, { Text = def.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -80, 0, 30) })
		Gui.label(card, { Text = def.Blurb, TextSize = 14, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 42), Size = UDim2.new(1, -80, 0, 54) })
		local perkIcon = Extra.passIcon(card, 52)
		-- give it to someone (its gift product: Config.Passes.GiftPacks)
		local perkGift = Extra.passGiftIndex("Perks", key)
		if perkGift then
			local giftB = hairButton(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -72, 0, 12), Size = UDim2.fromOffset(60, 28) }, "Gift", 15)
			onClick(giftB, function()
				MenuController.openGift("PassGift", perkGift)
			end)
		end
		-- not yours yet: buy it
		local buyVP = actionPlate(card, { Position = UDim2.fromOffset(12, 104), Size = UDim2.new(0.5, -18, 0, 46) }, string.format("%s VP", Gui.num(def.VP)), 20)
		local buyPass, buyPassLabel = hairButton(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 104), Size = UDim2.new(0.5, -18, 0, 46) }, "Robux", 18)
		-- yours: which of its sounds you're setting (a perk with Slots), the id, Save and Test
		local slots = def.Slots or { { Key = key, Name = def.Name, Verb = "you score" } }
		local e = { slot = 1 }
		local rowY = 104
		if def.Slots then
			local picker = make("Frame", { Name = "Slot", Position = UDim2.fromOffset(16, 100), Size = UDim2.new(1, -32, 0, 34), BackgroundTransparency = 1 }, card)
			local prev = hairButton(picker, { Size = UDim2.fromOffset(40, 34) }, "<", 20)
			local nxt = hairButton(picker, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(40, 34) }, ">", 20)
			e.slotName = Gui.label(picker, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 20, Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -96, 1, 0), TextXAlignment = Enum.TextXAlignment.Center })
			local function step(d)
				e.slot = (e.slot - 1 + d) % #slots + 1
				e.shownId = nil -- show the new slot's id
				MenuController.refresh()
			end
			onClick(prev, function()
				step(-1)
			end)
			onClick(nxt, function()
				step(1)
			end)
			prev:SetAttribute("Sound", "UITick")
			nxt:SetAttribute("Sound", "UITick")
			e.picker = picker
			rowY = 140
		end
		-- a sound perk also has Crop: which part of the saved sound plays
		local isSound = table.find(def.Types, 3) ~= nil
		local box = make("TextBox", {
			Position = UDim2.fromOffset(16, rowY),
			Size = UDim2.new(1, -32 - 188 - (isSound and 92 or 0), 0, 46),
			BackgroundColor3 = Color3.fromRGB(6, 8, 16),
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			TextColor3 = Gui.CHALK,
			PlaceholderColor3 = Gui.DIM,
			PlaceholderText = key == "ScoreSound" and "Sound id" or "Image or decal id",
			Text = "",
			FontFace = Gui.body(Enum.FontWeight.Medium),
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
		}, card)
		make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
		make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)
		local save = hairButton(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -104, 0, rowY), Size = UDim2.fromOffset(84, 46) }, "Save", 18)
		local test = hairButton(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, rowY), Size = UDim2.fromOffset(84, 46) }, "Test", 18)
		local crop = isSound and hairButton(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -194, 0, rowY), Size = UDim2.fromOffset(84, 46) }, "Crop", 18) or nil
		if crop then
			onClick(crop, function()
				local st = profile().perks and profile().perks[key] or {}
				local slot = slots[e.slot]
				local id = st.ids and st.ids[slot.Key]
				if id then
					MenuController.openCrop(slot, id, st.crops and st.crops[slot.Key])
				end
			end)
		end
		local status = Gui.label(card, { Text = "", TextSize = 14, TextColor3 = Gui.SIGNAL_HOT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, rowY + 56), Size = UDim2.new(1, -32, 0, 226 - rowY - 56) })
		onClick(buyVP, function()
			Net.get("Profile"):FireServer("perkBuy", key)
		end)
		onClick(buyPass, function()
			if def.PassId ~= 0 then
				pcall(function()
					MarketplaceService:PromptGamePassPurchase(player, def.PassId)
				end)
			end
		end)
		onClick(save, function()
			Net.get("Profile"):FireServer("perkSet", slots[e.slot].Key, box.Text)
		end)
		onClick(test, function()
			local id = string.match(box.Text, "%d+")
			if not id then
				return
			end
			if isSound then
				-- the saved sound plays its cropped part
				local c = id == e.savedId and e.savedCrop or nil
				local max = Extra.SoundCrop.max(slots[e.slot].Key)
				mods.AudioController.playId(id, { start = c and c.s, seconds = c and math.min(c.l, max) or max })
			else
				mods.UIController.showScoreImage(id)
			end
		end)
		e.slots, e.buyVP, e.buyPass, e.buyPassLabel, e.box, e.save, e.test, e.status, e.crop = slots, buyVP, buyPass, buyPassLabel, box, save, test, status, crop
		perks[key] = e
		if def.PassId ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(def.PassId, Enum.InfoType.GamePass)
				end)
				Extra.setPassIcon(perkIcon, ok and info)
				if ok and info and info.PriceInRobux then
					buyPassLabel.Text = "R$ " .. info.PriceInRobux
				end
			end)
		end
	end
	ui.shop = { prices = prices, perks = perks, tabs = tabs, setTab = setTab, notes = notes }
end

local function refreshPerks(prof)
	for key, e in pairs(ui.shop.perks) do
		local def = Config.Perks[key]
		local st = prof.perks and prof.perks[key] or {}
		local owned = st.owned == true
		local slot = e.slots[e.slot]
		local id = (st.ids and st.ids[slot.Key]) or (slot.Key == key and st.id) or nil
		local crop = st.crops and st.crops[slot.Key]
		e.savedId, e.savedCrop = id, crop
		e.buyVP.Visible = not owned
		e.buyPass.Visible = not owned and def.PassId ~= 0
		e.box.Visible, e.save.Visible, e.test.Visible = owned, owned, owned
		if e.crop then
			e.crop.Visible = owned and id ~= nil
			e.box.Size = UDim2.new(1, -32 - 188 - (e.crop.Visible and 92 or 0), 0, 46) -- no gap without Crop
		end
		if e.picker then
			e.picker.Visible = owned
			e.slotName.Text = slot.Name
		end
		if owned and not e.box:IsFocused() and e.shownId ~= (id or "") then
			e.box.Text = id or ""
			e.shownId = id or ""
		end
		if owned then
			local sound = table.find(def.Types, 3) ~= nil
			if crop then
				e.status.Text = string.format("Plays %.2f s to %.2f s of it when %s. Crop changes the part.", crop.s, crop.s + crop.l, slot.Verb or "you score")
			else
				e.status.Text = id and (sound and string.format("Plays when %s. Test it, or Crop to pick the part that plays.", slot.Verb or "you score") or "Pops up when you score. Test it here.") or "Paste an id and Save."
			end
		else
			e.status.Text = def.PassId ~= 0 and "" or "The game pass comes soon; VP works now."
		end
	end
end

local function refreshShop(prof)
	refreshPerks(prof)
	ui.shop.setTab(Extra.shopTab)
	for key, f in pairs(ui.shop.tabs) do
		f.Visible = key == Extra.shopTab
	end
	-- the boost row says how long yours has left
	local boostLeft = (prof.boostVP or 0) - (os.clock() - Extra.profileAt)
	ui.shop.notes.Boost.Text = boostLeft > 0 and string.format("Yours: %s left (more adds on top)", Extra.clockText(boostLeft)) or SHOP_ROWS[4].note
	local luckLeft = (prof.boostLuck or 0) - (os.clock() - Extra.profileAt)
	ui.shop.notes.LuckBoost.Text = luckLeft > 0 and string.format("Yours: %s left (more adds on top)", Extra.clockText(luckLeft)) or SHOP_ROWS[5].note
	-- the luck row shows its picked tier's packs
	local luckKind = Extra.luckKind()
	Extra.fetchPrices(luckKind)
	for i, c in ipairs(Extra.luckCards or {}) do
		local pk = shopPacks(luckKind)[i]
		if pk then
			c.amount.Text = Extra.boostLength(pk.BoostLuck)
			c.name.Text = pk.Name
		end
	end
	for key, labels in pairs(ui.shop.prices) do
		local kind = key == "LuckBoost" and luckKind or key
		for i, pack in ipairs(shopPacks(kind)) do
			local label = labels[i]
			if not label then
				-- (no card in this slot)
			elseif pack.Id ~= 0 then
				label.Text = (packPrices[kind] and packPrices[kind][i]) and ("R$ " .. packPrices[kind][i]) or "..."
			elseif prof.studio then
				label.Text = "Free in Studio"
			else
				label.Text = "Soon"
			end
		end
	end
	Extra.refreshDeals(prof)
	if Extra.luckyTradeNote then
		Extra.luckyTradeNote.Text = string.format("%s VP each, you have %s VP", Gui.num(Config.Lucky.VPCost), Gui.num(prof.vp or 0))
	end
end

------------------------------------------------------------------------------------------
-- The lobby window: the lobby list, Create Lobby and your lobby (the Match screen's cards open
-- it; Quick Match starts from the cards)
------------------------------------------------------------------------------------------

local LC = Config.Lobby
local MC = Config.Match.Custom
local form = { mode = 3, privacy = "Public", password = "", fill = true, botTier = Config.Match.DefaultBotTier, court = Config.Courts.Rotate, points = Config.Match.PointsPerSet, winBy = Config.Match.WinBy, sets = 1, timeouts = Config.Timeout.PerSet, mutators = {} }
local matchTab = "Browse"
local editing = false -- the host is changing their lobby's settings
local lobbyPick = nil -- the bot spot the host is picking a character for: { side, spot }
local joinTarget = nil -- a private lobby waiting for its password

local PRIVACY_TEXT = { Public = "Public", Friends = "Friends only", Private = "Private" }
-- the court picker's choices: the rotation first, then every court in rotation order, then the
-- Halloween court (Haunted Forest: not in the rotation)
local COURT_CHOICES = { Config.Courts.Rotate }
for _, id in ipairs(Config.Courts.Rotation) do
	table.insert(COURT_CHOICES, id)
end
-- (only when it isn't in the list already: Config.Halloween.Court became Colosseum, and the second
-- Colosseum made the arrow jump from it straight to the Winter court, past Nationals and Night
-- Rooftop; the owner, 2026-11-26: "THERE IS NO NIGHT ROOFTOP IN THE PICKER")
if Config.Courts.List[Config.Halloween.Court] and not table.find(COURT_CHOICES, Config.Halloween.Court) then
	table.insert(COURT_CHOICES, Config.Halloween.Court)
end
-- and the Winter court (Snowfall Lodge) while the Winter event runs (the owner, 2026-11-18: "add the
-- christmas courts to the custom lobbies"). (No new local: this file is at Lua's limit.)
if Config.Courts.List[Config.Winter.Match.Court] and not table.find(COURT_CHOICES, Config.Winter.Match.Court) and require(game:GetService("ReplicatedStorage").Shared.Winter).active() then
	table.insert(COURT_CHOICES, Config.Winter.Match.Court)
end

local function courtName(id)
	local c = Config.Courts.List[id or ""]
	return c and c.Name or "Rotation"
end

local STATE_TEXT = { Open = "Open", Queued = "Queued", Teleporting = "Starting", Arriving = "Starting", Playing = "Playing", Joining = "Joining" }

-- Broadcast tabs: slanted plates, the picked one signal yellow with dark type, the rest dark with
-- chalk type that turns yellow under the pointer. Returns the row and a setter(activeKey).
local function plateTabs(parent, items, props, onPick)
	local f = make("Frame", { BackgroundTransparency = 1 }, parent)
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	local h = f.Size.Y.Offset
	local w = math.floor((f.Size.X.Offset - (#items - 1) * 6) / #items)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	local tabs = {}
	for i, it in ipairs(items) do
		local b = make("TextButton", { Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = i }, f)
		local rest = Gui.plate(b, { Size = UDim2.fromOffset(w, h) }, Gui.NAVY)
		Gui.fade(rest, 0.3)
		local picked = Gui.plate(b, { Size = UDim2.fromOffset(w, h), Visible = false }, Gui.SIGNAL)
		local label = Gui.label(b, { Text = it.text, display = true, TextSize = math.floor(h * 0.48), Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		local tab = { key = it.key, rest = rest, picked = picked, label = label, on = false }
		tabs[i] = tab
		b:SetAttribute("Sound", "UISelect")
		onClick(b, function()
			onPick(it.key)
		end)
		b.MouseEnter:Connect(function()
			if not tab.on then
				label.TextColor3 = Gui.SIGNAL
				if Gui.onHover then
					Gui.onHover()
				end
			end
		end)
		b.MouseLeave:Connect(function()
			if not tab.on then
				label.TextColor3 = Gui.CHALK
			end
		end)
	end
	local mark = Gui.navTabs(f, items, onPick)
	local function set(active)
		mark(active)
		for _, tab in ipairs(tabs) do
			tab.on = tab.key == active
			tab.picked.Visible = tab.on
			tab.rest.Visible = not tab.on
			tab.label.TextColor3 = tab.on and Gui.LINE or Gui.CHALK
		end
	end
	return f, set
end

-- A text field in the broadcast kit: dark, a hairline edge, body type.
local function field(parent, props)
	local box = make("TextBox", {
		BackgroundColor3 = Color3.fromRGB(6, 8, 16),
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		TextColor3 = Gui.CHALK,
		PlaceholderColor3 = Gui.DIM,
		Text = "",
		FontFace = Gui.body(Enum.FontWeight.Medium),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, parent)
	for k, v in pairs(props or {}) do
		box[k] = v
	end
	make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
	make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)
	return box
end

local function stepper(parent, props, onStep)
	local f = make("Frame", { BackgroundTransparency = 1 }, parent)
	for k, v in pairs(props or {}) do
		f[k] = v
	end
	local down = hairButton(f, { Size = UDim2.fromOffset(44, 42) }, "<", 24)
	local value = Gui.label(f, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, Size = UDim2.new(1, -96, 1, 0), Position = UDim2.fromOffset(48, 0), TextXAlignment = Enum.TextXAlignment.Center })
	local up = hairButton(f, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(44, 42) }, ">", 24)
	down:SetAttribute("Sound", "UITick")
	up:SetAttribute("Sound", "UITick")
	-- a click steps once; held down it keeps stepping (3 to 50 points is a long way)
	local function repeater(b, dir)
		local held, last = nil, nil
		b.MouseButton1Down:Connect(function()
			local token = { repeated = false }
			held, last = token, token
			task.delay(0.4, function()
				while held == token and b.Parent do
					token.repeated = true
					onStep(dir)
					if Gui.play then
						Gui.play("UITick", { minGap = 0.05 })
					end
					task.wait(0.07)
				end
			end)
		end)
		local function stop()
			held = nil
		end
		b.MouseButton1Up:Connect(stop)
		b.MouseLeave:Connect(stop)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				stop()
			end
		end)
		onClick(b, function()
			if not (last and last.repeated) then
				onStep(dir)
			end
			last = nil
		end)
	end
	repeater(down, -1)
	repeater(up, 1)
	return value
end

local function formRow(parent, y, label, x)
	return Gui.label(parent, { Text = label, display = true, TextSize = 21, Size = UDim2.fromOffset(170, 44), Position = UDim2.fromOffset(x or 0, y) })
end

-- A custom lobby's rules in a line: "to 21, win by 2, best of 3, 2 timeouts".
local function rulesLine(r)
	local parts = { string.format("to %d", r.points or Config.Match.PointsPerSet) }
	table.insert(parts, (r.winBy or Config.Match.WinBy) > 1 and "win by 2" or "no deuce")
	table.insert(parts, (r.sets or 1) > 1 and string.format("best of %d", r.sets) or "1 set")
	local n = r.timeouts or Config.Timeout.PerSet
	table.insert(parts, n == 1 and "1 timeout" or string.format("%d timeouts", n))
	return table.concat(parts, ", ")
end

-- The lobby window, in Home's broadcast kit: plate tabs, hairline cards, the display face and a
-- signal-yellow plate for the one action on each page. MODE_LINES name the modes (the Match
-- screen's cards).
local MODE_LINES = {
	{ "Solo", "Spike, set and dig on your own" },
	{ "Pairs", "A wing spiker and a setter" },
	{ "Full team", "Wing spiker, middle and setter" },
}

local function buildMatch()
	local m = modal("Match", "Lobbies", 1100, 620, true)
	local P = m.panel
	local tabs, setTab = plateTabs(P, { { key = "Browse", text = "Lobbies" }, { key = "Create", text = "Create Lobby" } }, { Size = UDim2.fromOffset(400, 46), Position = UDim2.fromOffset(24, 88) }, function(key)
		matchTab = key
		joinTarget = nil
		MenuController.refresh()
	end)
	local body = make("Frame", { Position = UDim2.fromOffset(26, 152), Size = UDim2.new(1, -52, 1, -172), BackgroundTransparency = 1 }, P)

	-- the lobby list
	local browse = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, body)
	local list = make("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, browse)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local empty = Gui.label(browse, { Text = "No lobbies here yet. Create one, or use Quick Match.", TextSize = 18, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 20), TextXAlignment = Enum.TextXAlignment.Center })
	local rows = {}
	for i = 1, math.max(LC.MaxLobbies, LC.Global.ListMax) do
		local r = Gui.card(list, { Size = UDim2.new(1, -10, 0, 72), LayoutOrder = i, Visible = false })
		local host = Gui.label(r, { Text = "", display = true, TextSize = 24, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(0.5, 0, 0, 30), Position = UDim2.fromOffset(18, 8) })
		local detail = Gui.label(r, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.new(0.6, 0, 0, 20), Position = UDim2.fromOffset(18, 42) })
		local count = Gui.label(r, { Text = "", display = true, TextSize = 26, Size = UDim2.fromOffset(80, 72), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -312, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
		local state = Gui.plate(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -170, 0.5, 0), Size = UDim2.fromOffset(100, 26) }, Gui.NAVY_LIGHT)
		local stateLabel = Gui.label(state, { Text = "", display = true, TextSize = 15, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		local join, joinPlate = Gui.plateButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(140, 44) }, Gui.SIGNAL, Gui.SIGNAL_HOT)
		local joinLabel = Gui.label(join, { Text = "Join", display = true, TextSize = 20, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		-- a match being played: Spectate, next to Join, in the state plate's place
		local watch = Gui.plateButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -164, 0.5, 0), Size = UDim2.fromOffset(130, 44), Visible = false }, Gui.NAVY_LIGHT, Gui.SIGNAL_HOT)
		Gui.label(watch, { Text = "Spectate", display = true, TextSize = 19, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
		local entry = { frame = r, host = host, detail = detail, count = count, state = state, stateLabel = stateLabel, join = join, joinPlate = joinPlate, joinLabel = joinLabel, watch = watch }
		onClick(watch, function()
			local l = entry.lobby
			if not l then
				return
			end
			if l.remote then
				Net.get("Lobby"):FireServer("watch", l.id)
			else
				MenuController.spectate(true) -- on this server's court
			end
		end)
		onClick(join, function()
			local l = entry.lobby
			if not l then
				return
			end
			if l.locked and not l.mine then
				joinTarget = l.id
				MenuController.refresh()
			else
				Net.get("Lobby"):FireServer("join", l.id)
			end
		end)
		rows[i] = entry
	end
	-- password prompt (a button of its own, so a click on it never reaches the rows under it)
	local prompt = make("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(480, 200), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 5 }, browse)
	make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.15, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, prompt)
	Gui.label(prompt, { Text = "This lobby is private", display = true, TextSize = 26, Size = UDim2.new(1, -40, 0, 30), Position = UDim2.fromOffset(20, 14) })
	local pwBox = field(prompt, { Size = UDim2.new(1, -40, 0, 46), Position = UDim2.fromOffset(20, 56), PlaceholderText = "Password" })
	local pwJoin = actionPlate(prompt, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -16), Size = UDim2.fromOffset(150, 46) }, "Join")
	local pwCancel = hairButton(prompt, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -184, 1, -16), Size = UDim2.fromOffset(120, 46) }, "Cancel")
	onClick(pwJoin, function()
		if joinTarget then
			Net.get("Lobby"):FireServer("join", joinTarget, pwBox.Text)
		end
		joinTarget = nil
		pwBox.Text = ""
		MenuController.refresh()
	end)
	onClick(pwCancel, function()
		joinTarget = nil
		MenuController.refresh()
	end)

	-- Create Lobby (also the host's settings)
	local create = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, body)
	formRow(create, 0, "Mode")
	local _, setMode = plateTabs(create, { { key = 1, text = "1v1" }, { key = 2, text = "2v2" }, { key = 3, text = "3v3" } }, { Size = UDim2.fromOffset(420, 44), Position = UDim2.fromOffset(180, 0) }, function(k)
		form.mode = k
		MenuController.refresh()
	end)
	formRow(create, 62, "Who can join")
	local _, setPrivacy = plateTabs(create, { { key = "Public", text = "Public" }, { key = "Friends", text = "Friends" }, { key = "Private", text = "Private" } }, { Size = UDim2.fromOffset(420, 44), Position = UDim2.fromOffset(180, 62) }, function(k)
		form.privacy = k
		MenuController.refresh()
	end)
	local privacyNote = Gui.label(create, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(480, 20), Position = UDim2.fromOffset(180, 110) })
	local cpwLabel = formRow(create, 140, "Password")
	local cpw = field(create, { Size = UDim2.fromOffset(420, 44), Position = UDim2.fromOffset(180, 140), PlaceholderText = string.format("%d to %d letters or digits", LC.PasswordMin, LC.PasswordMax) })
	cpw:GetPropertyChangedSignal("Text"):Connect(function()
		form.password = cpw.Text
	end)
	formRow(create, 200, "Fill with bots")
	local _, setFill = plateTabs(create, { { key = true, text = "On" }, { key = false, text = "Off" } }, { Size = UDim2.fromOffset(280, 44), Position = UDim2.fromOffset(180, 200) }, function(k)
		form.fill = k
		MenuController.refresh()
	end)
	local fillNote = Gui.label(create, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(500, 20), Position = UDim2.fromOffset(180, 248) })
	formRow(create, 280, "Bot level")
	local botValue = stepper(create, { Size = UDim2.fromOffset(220, 42), Position = UDim2.fromOffset(180, 280) }, function(d)
		local i = Characters.tierIndex(form.botTier) or 11
		form.botTier = Config.Tiers[math.clamp(i + d, 1, #Config.Tiers)]
		MenuController.refresh()
	end)
	formRow(create, 340, "Court")
	local courtValue = stepper(create, { Size = UDim2.fromOffset(330, 42), Position = UDim2.fromOffset(180, 340) }, function(d)
		local i = 1
		for k, id in ipairs(COURT_CHOICES) do
			if id == form.court then
				i = k
				break
			end
		end
		form.court = COURT_CHOICES[(i - 1 + d) % #COURT_CHOICES + 1]
		MenuController.refresh()
	end)
	courtValue.TextSize = 24
	local courtNote = Gui.label(create, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(400, 20), Position = UDim2.fromOffset(180, 388) })

	-- the match rules, in a column of their own on the right
	local RX = 650
	formRow(create, 0, "Points", RX)
	local pointsValue = stepper(create, { Size = UDim2.fromOffset(200, 42), Position = UDim2.fromOffset(RX + 150, 0) }, function(d)
		form.points = math.clamp(form.points + d, MC.PointsMin, MC.PointsMax)
		MenuController.refresh()
	end)
	local pointsNote = Gui.label(create, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(250, 38), Position = UDim2.fromOffset(RX + 150, 46) })
	formRow(create, 96, "Win by 2", RX)
	local _, setWinBy = plateTabs(create, { { key = 2, text = "On" }, { key = 1, text = "Off" } }, { Size = UDim2.fromOffset(250, 44), Position = UDim2.fromOffset(RX + 150, 96) }, function(k)
		form.winBy = k
		MenuController.refresh()
	end)
	formRow(create, 158, "Sets", RX)
	local _, setSets = plateTabs(create, { { key = 1, text = "1" }, { key = 3, text = "Best of 3" }, { key = 5, text = "Best of 5" } }, { Size = UDim2.fromOffset(250, 44), Position = UDim2.fromOffset(RX + 150, 158) }, function(k)
		form.sets = k
		MenuController.refresh()
	end)
	local setsNote = Gui.label(create, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(250, 20), Position = UDim2.fromOffset(RX + 150, 206) })
	formRow(create, 240, "Timeouts", RX)
	local timeoutsValue = stepper(create, { Size = UDim2.fromOffset(200, 42), Position = UDim2.fromOffset(RX + 150, 240) }, function(d)
		form.timeouts = math.clamp(form.timeouts + d, 0, MC.TimeoutsMax)
		MenuController.refresh()
	end)
	Gui.label(create, { Text = "Per team, every set.", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(250, 20), Position = UDim2.fromOffset(RX + 150, 286) })
	-- match modifiers (Config.Mutators), in a window of their own
	formRow(create, 322, "Modifiers", RX)
	local mutButton = hairButton(create, { Size = UDim2.fromOffset(200, 42), Position = UDim2.fromOffset(RX + 150, 322) }, "Change", 18)
	local mutNote = Gui.label(create, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(250, 60), Position = UDim2.fromOffset(RX + 150, 368) })
	local mutModal = modal("Mutators", "Match modifiers", 820, 660, true)
	Gui.label(mutModal.panel, { Text = "Twist the match like Rocket League's mutators. Everyone in the match plays with them.", TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, Size = UDim2.new(1, -52, 0, 22), Position = UDim2.fromOffset(26, 84) })
	local mutValues = {}
	for i, key in ipairs(Config.Mutators.Order) do
		local def = Config.Mutators.List[key]
		local y = 116 + (i - 1) * 56
		Gui.label(mutModal.panel, { Text = def.Name, display = true, TextSize = 21, Size = UDim2.fromOffset(300, 44), Position = UDim2.fromOffset(30, y) })
		mutValues[key] = stepper(mutModal.panel, { Size = UDim2.fromOffset(420, 42), Position = UDim2.fromOffset(360, y) }, function(d)
			local opts = def.Options
			local at = 1
			for k, o in ipairs(opts) do
				if o.Key == form.mutators[key] then
					at = k
				end
			end
			at = (at - 1 + d) % #opts + 1
			form.mutators[key] = at > 1 and opts[at].Key or nil
			MenuController.refresh()
		end)
		mutValues[key].TextSize = 22
	end
	local mutReset = hairButton(mutModal.panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 26, 1, -18), Size = UDim2.fromOffset(200, 44) }, "All normal", 17)
	onClick(mutReset, function()
		form.mutators = {}
		MenuController.refresh()
	end)
	onClick(mutButton, function()
		mutModal.root.Visible = true
		MenuController.refresh()
	end)
	local submit, submitLabel = actionPlate(create, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), Size = UDim2.fromOffset(250, 58) }, "Create Lobby", 24)
	local cancelEdit = hairButton(create, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -266, 1, 0), Size = UDim2.fromOffset(180, 58), Visible = false }, "Back to lobby")
	onClick(submit, function()
		local s = { mode = form.mode, privacy = form.privacy, password = form.password, fill = form.fill, botTier = form.botTier, court = form.court, points = form.points, winBy = form.winBy, sets = form.sets, timeouts = form.timeouts, mutators = form.mutators }
		if editing then
			Net.get("Lobby"):FireServer("settings", s)
			editing = false
		else
			Net.get("Lobby"):FireServer("create", s)
		end
		MenuController.refresh()
	end)
	onClick(cancelEdit, function()
		editing = false
		MenuController.refresh()
	end)

	-- your lobby: both sides as cards with the team's colour along the top
	local lobby = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, body)
	local info = Gui.label(lobby, { Text = "", TextSize = 16, TextColor3 = Gui.DIM, RichText = true, Size = UDim2.new(1, 0, 0, 22) })
	local status = Gui.label(lobby, { Text = "", display = true, TextSize = 22, TextColor3 = Gui.SIGNAL, Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 26) })
	local sides = {}
	for i, team in ipairs(Config.TeamOrder) do
		local cfg = Config.Teams[team]
		local col = Gui.card(lobby, { Size = UDim2.new(0.5, -8, 0, 256), Position = UDim2.new((i - 1) * 0.5, (i - 1) * 8, 0, 64) })
		make("Frame", { Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = cfg.Color, BorderSizePixel = 0 }, col)
		Gui.label(col, { Text = cfg.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, TextColor3 = cfg.Color, Size = UDim2.new(1, -28, 0, 36), Position = UDim2.fromOffset(14, 12) })
		local slots = {}
		for s = 1, 3 do
			local row = make("Frame", { Size = UDim2.new(1, -24, 0, 54), Position = UDim2.fromOffset(12, 56 + (s - 1) * 62), BackgroundColor3 = Gui.NAVY, BackgroundTransparency = 0.4, BorderSizePixel = 0 }, col)
			make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.7, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, row)
			local nm = Gui.label(row, { Text = "", display = true, TextSize = 21, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -180, 1, 0), Position = UDim2.fromOffset(14, 0) })
			local tag = Gui.plate(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -92, 0.5, 0), Size = UDim2.fromOffset(58, 22), Visible = false }, Gui.SIGNAL)
			Gui.label(tag, { Text = "HOST", display = true, TextSize = 13, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
			local kick = hairButton(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(76, 32), Visible = false }, "Remove", 14)
			-- on a bot spot the host picks the character it plays
			local pickB, pickL = hairButton(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(76, 32), Visible = false }, "Pick", 14)
			-- the host moves a player to the other team (swapping with that spot when it's full)
			local moveB = hairButton(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -90, 0.5, 0), Size = UDim2.fromOffset(76, 32), Visible = false }, "Move", 14)
			local slot = { row = row, name = nm, tag = tag, kick = kick, pick = pickB, pickLabel = pickL, move = moveB }
			onClick(moveB, function()
				if slot.userId then
					Net.get("Lobby"):FireServer("move", slot.userId)
				end
			end)
			onClick(kick, function()
				if slot.userId then
					Net.get("Lobby"):FireServer("kick", slot.userId)
				end
			end)
			onClick(pickB, function()
				lobbyPick = { side = team, spot = s }
				MenuController.refresh()
			end)
			slots[s] = slot
		end
		sides[team] = { col = col, slots = slots }
	end
	local swap = hairButton(lobby, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.fromOffset(160, 56) }, "Switch side")
	local settingsB = hairButton(lobby, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 172, 1, 0), Size = UDim2.fromOffset(140, 56) }, "Settings")
	local leave, leaveLabel = hairButton(lobby, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -266, 1, 0), Size = UDim2.fromOffset(180, 56) }, "Leave lobby")
	local start, startLabel = actionPlate(lobby, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), Size = UDim2.fromOffset(250, 58) }, "Start", 28)
	onClick(swap, function()
		Net.get("Lobby"):FireServer("team")
	end)
	onClick(settingsB, function()
		local mine = lobbies.mine
		if mine then
			form.mode, form.privacy, form.fill, form.botTier, form.court = mine.mode, mine.privacy, mine.fill, mine.botTier, mine.court or Config.Courts.Rotate
			form.points, form.winBy = mine.points or Config.Match.PointsPerSet, mine.winBy or Config.Match.WinBy
			form.sets, form.timeouts = mine.sets or 1, mine.timeouts or Config.Timeout.PerSet
			form.mutators = Mutators.parse(mine.mutators)
			form.password = mine.password or ""
			cpw.Text = form.password
			editing = true
			MenuController.refresh()
		end
	end)
	onClick(leave, function()
		Net.get("Lobby"):FireServer("leave")
	end)
	onClick(start, function()
		-- a Quick Match queue: its first player starts it with bots
		local mine = lobbies.mine
		Net.get("Lobby"):FireServer(mine and mine.quick and "bots" or "start")
	end)

	-- the host's picker for a bot spot: the whole roster, recruited or not (bots play them maxed)
	local picker = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.04, BorderSizePixel = 0, Visible = false }, lobby)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, picker)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, picker)
	local pickTitle = Gui.label(picker, { Text = "", display = true, TextSize = 24, TextColor3 = Gui.SIGNAL, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -330, 0, 32) })
	Gui.label(picker, { Text = "Bots can play anyone, maxed. You still play your own character.", TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(16, 44), Size = UDim2.new(1, -330, 0, 20) })
	local function sendPick(id)
		local pk = lobbyPick
		lobbyPick = nil
		if pk then
			Net.get("Lobby"):FireServer("pick", { side = pk.side, spot = pk.spot, id = id })
		end
		MenuController.refresh()
	end
	local randomB = hairButton(picker, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -136, 0, 14), Size = UDim2.fromOffset(170, 44) }, "Random bot", 17)
	onClick(randomB, function()
		sendPick("")
	end)
	local pickCancel = hairButton(picker, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(110, 44) }, "Cancel", 17)
	onClick(pickCancel, function()
		lobbyPick = nil
		MenuController.refresh()
	end)
	randomB:SetAttribute("NavSkipFirst", true)
	pickCancel:SetAttribute("NavSkipFirst", true)
	mods.PadNav.root(picker, {
		prio = 29,
		back = function()
			lobbyPick = nil
			MenuController.refresh()
		end,
	})
	local pgrid = make("ScrollingFrame", {
		Position = UDim2.fromOffset(10, 74),
		Size = UDim2.new(1, -20, 1, -84),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Gui.DIM,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, picker)
	make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4) }, pgrid)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(150, 186), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }, pgrid)
	local pickList = {}
	for _, c in ipairs(Roster) do
		table.insert(pickList, c)
	end
	table.sort(pickList, function(a, b)
		local ta, tb = Characters.tierIndex(a.Tier) or 0, Characters.tierIndex(b.Tier) or 0
		if ta ~= tb then
			return ta > tb
		end
		return a.Name < b.Name
	end)
	local pickCards = {}
	for i, c in ipairs(pickList) do
		local card = characterCard(pgrid, c)
		card.button.LayoutOrder = i
		onClick(card.button, function()
			sendPick(c.Id)
		end)
		pickCards[c.Id] = card
	end

	ui.match = {
		mutNote = mutNote,
		mutValues = mutValues,
		modal = m,
		tabs = tabs,
		setTab = setTab,
		body = body,
		browse = browse,
		rows = rows,
		empty = empty,
		prompt = prompt,
		pwBox = pwBox,
		create = create,
		setMode = setMode,
		setPrivacy = setPrivacy,
		privacyNote = privacyNote,
		cpw = cpw,
		cpwLabel = cpwLabel,
		setFill = setFill,
		fillNote = fillNote,
		botValue = botValue,
		courtValue = courtValue,
		courtNote = courtNote,
		pointsValue = pointsValue,
		pointsNote = pointsNote,
		setWinBy = setWinBy,
		setSets = setSets,
		setsNote = setsNote,
		timeoutsValue = timeoutsValue,
		submit = submit,
		submitLabel = submitLabel,
		cancelEdit = cancelEdit,
		lobby = lobby,
		info = info,
		status = status,
		sides = sides,
		swap = swap,
		settings = settingsB,
		picker = picker,
		pickTitle = pickTitle,
		pickCards = pickCards,
		leave = leave,
		leaveLabel = leaveLabel,
		start = start,
		startLabel = startLabel,
	}
end

function MenuController.openMatch()
	ui.match.modal.root.Visible = true
	Net.get("Lobby"):FireServer("list")
	MenuController.refresh()
end

local function lobbyStatus(mine)
	if mine.state == "Queued" then
		local pos = mine.queuePos or 1
		return pos <= 1 and "Next up on the court..." or string.format("Waiting for the court (%d ahead)", pos - 1)
	elseif mine.state == "Teleporting" then
		return "Taking you to your own server..."
	elseif mine.state == "Joining" then
		return "Joining a lobby in another server..."
	elseif mine.state == "Arriving" then
		return "Waiting for everyone to arrive..."
	elseif mine.state == "Playing" then
		return "Match in progress"
	elseif mine.quick and mine.isHost then
		return string.format("Waiting for players (%d/%d). It starts when it's full, or start it now with bots.", mine.count or 0, mine.capacity or 0)
	elseif mine.quick then
		return string.format("Waiting for players (%d/%d). It starts when it's full, or when %s (first in the queue) starts it with bots.", mine.count or 0, mine.capacity or 0, mine.hostName or "the first player")
	elseif mine.state == "Picking" then
		return "Picking cards for the next stage..."
	elseif mine.event and mine.isHost then
		return "Your friends in this server can join from Lobbies. Start, then pick your cards."
	elseif mine.event then
		return "Waiting for the host to start the run."
	elseif mine.cup and mine.isHost then
		return "Your friends in this server can join from Lobbies. Start when you're ready."
	elseif mine.cup then
		return "Waiting for the host to start the run."
	elseif mine.isHost then
		if not mine.fill and mine.count < mine.capacity then
			return "Both teams need to be full to start (or turn on Fill with bots)."
		end
		return "Start when you're ready."
	end
	return "Waiting for the host to start."
end

local function refreshMatch()
	local Mt = ui.match
	if not Mt.modal.root.Visible then
		return
	end
	local mine = lobbies.mine
	local inLobby = mine ~= nil and not editing
	if not inLobby then
		lobbyPick = nil
	end
	Mt.tabs.Visible = mine == nil
	-- in a lobby there are no tabs: its page moves up into their place
	Mt.body.Position = UDim2.fromOffset(26, mine and 100 or 152)
	Mt.body.Size = UDim2.new(1, -52, 1, mine and -120 or -172)
	Mt.setTab(matchTab)
	Mt.browse.Visible = mine == nil and matchTab == "Browse"
	Mt.create.Visible = (mine == nil and matchTab == "Create") or (mine ~= nil and editing)
	Mt.lobby.Visible = inLobby
	if mine then
		local ev = mine.event
		Mt.modal.title.Text = (ev and string.format("Colosseum (%s): stage %d of %d", (Extra.HW.difficulty(ev.diff) or { Name = ev.diff }).Name, ev.stage, ev.stages or Config.Halloween.Stages))
			or (mine.cup and string.format("%s: round %d of %d", mine.cup.name, mine.cup.round, Config.Tournament.Rounds))
			or (mine.ranked and string.format("Ranked %dv%d", mine.mode, mine.mode))
			or (mine.quick and string.format("Quick Match %dv%d", mine.mode, mine.mode) or (mine.hostName .. "'s Lobby"))
	else
		Mt.modal.title.Text = "Lobbies"
	end

	-- the list
	local shownRows = 0
	for i, row in ipairs(Mt.rows) do
		local l = lobbies.list and lobbies.list[i]
		row.lobby = l
		row.frame.Visible = l ~= nil
		if l then
			shownRows = shownRows + 1
			row.host.Text = l.cup and (l.cup.name .. ": " .. l.hostName) or (l.ranked and ("Ranked " .. l.mode .. "v" .. l.mode)) or (l.quick and ("Quick Match " .. l.mode .. "v" .. l.mode) or (l.hostName .. "'s Lobby"))
			row.detail.Text = string.format("%dv%d   %s   %s   Bots %s   %s%s%s", l.mode, l.mode, PRIVACY_TEXT[l.privacy] or l.privacy, l.fill and "Bots fill" or "No bots", l.botTier, l.quick and "Rotation" or courtName(l.court), l.quick and "" or ("   " .. rulesLine(l)), l.remote and "   Another server" or "")
			row.count.Text = string.format("%d/%d", l.count, l.capacity)
			row.stateLabel.Text = STATE_TEXT[l.state] or l.state
			Gui.tint(row.state, l.state == "Open" and Color3.fromRGB(34, 150, 96) or Gui.NAVY_LIGHT)
			local can = l.state == "Open" and l.count < l.capacity and not l.mine
			-- spectate: a match here (on this court) or one another server lists as watchable
			local watchable = l.state == "Playing" and not l.mine and not l.locked and (l.watch == true or not l.remote)
			row.watch.Visible = watchable
			row.state.Visible = not watchable
			row.joinLabel.Text = l.mine and "Joined" or (l.locked and "Password" or "Join")
			row.join.Active = can
			Gui.fade(row.joinPlate, can and 0 or 0.55)
			row.joinLabel.TextTransparency = can and 0 or 0.35
		end
	end
	Mt.empty.Visible = shownRows == 0
	Mt.prompt.Visible = joinTarget ~= nil and mine == nil

	-- Create / settings
	Mt.setMode(form.mode)
	Mt.setPrivacy(form.privacy)
	Mt.setFill(form.fill)
	Mt.cpw.Visible = form.privacy == "Private"
	Mt.cpwLabel.Visible = Mt.cpw.Visible
	local anyServer = lobbies.global and "in any server" or "in this server"
	Mt.privacyNote.Text = form.privacy == "Friends" and ("Only your Roblox friends " .. anyServer .. " see and join it.") or (form.privacy == "Private" and "Listed with a lock: players need the password." or ("Anyone " .. anyServer .. " can join."))
	Mt.fillNote.Text = form.fill and "Start any time: bots take the empty spots." or "Both teams must be full before you can start."
	Mt.botValue.Text = form.botTier
	Mt.botValue.TextColor3 = tierColor(form.botTier)
	Mt.courtValue.Text = courtName(form.court)
	local pickedCourt = Config.Courts.List[form.court]
	Mt.courtNote.Text = pickedCourt and pickedCourt.Blurb or "A different court every match."
	Mt.pointsValue.Text = tostring(form.points)
	Mt.pointsNote.Text = form.points < Config.Match.PointsPerSet and string.format("Under %d pays less and doesn't count for your record.", Config.Match.PointsPerSet) or "The points a set is played to."
	Mt.setWinBy(form.winBy)
	Mt.setSets(form.sets)
	Mt.timeoutsValue.Text = tostring(form.timeouts)
	Mt.setsNote.Text = form.sets > 1 and string.format("First to %d sets wins.", math.floor(form.sets / 2) + 1) or "Then a vote to keep playing."
	for key, value in pairs(Mt.mutValues) do
		local picked = form.mutators[key]
		local name = "Normal"
		for _, o in ipairs(Config.Mutators.List[key].Options) do
			if o.Key == picked then
				name = o.Name or o.Key
			end
		end
		if not picked then
			name = Config.Mutators.List[key].Options[1].Key
		end
		value.Text = name
		value.TextColor3 = picked and Gui.SIGNAL or Gui.CHALK
	end
	local mutLines = Mutators.describe(Mutators.clean(form.mutators))
	Mt.mutNote.Text = #mutLines > 0 and table.concat(mutLines, ", ") or "None: the usual game."
	Mt.submitLabel.Text = editing and "Save settings" or "Create Lobby"
	Mt.cancelEdit.Visible = editing

	-- your lobby
	if mine then
		local parts = { string.format("%dv%d", mine.mode, mine.mode), PRIVACY_TEXT[mine.privacy] or mine.privacy }
		if mine.password then
			table.insert(parts, "password <b>" .. mine.password .. "</b>")
		end
		table.insert(parts, mine.fill and ("bots fill empty spots (level " .. mine.botTier .. ")") or "no bots")
		table.insert(parts, mine.quick and "court rotation" or courtName(mine.court))
		if not mine.quick then
			table.insert(parts, rulesLine(mine))
			local mutLines = Mutators.describe(mine.mutators)
			if #mutLines > 0 then
				table.insert(parts, "<font color=\"#FFD34D\">" .. table.concat(mutLines, ", ") .. "</font>")
			end
		end
		if mine.reserved then
			table.insert(parts, "your own server")
		elseif mine.remote then
			table.insert(parts, "in another server (the match gets its own)")
		end
		Mt.info.Text = table.concat(parts, "   ")
		Mt.status.Text = lobbyStatus(mine)
		for _, team in ipairs(Config.TeamOrder) do
			local side = Mt.sides[team]
			local members = mine[team] or {}
			for s, slot in ipairs(side.slots) do
				slot.row.Visible = s <= mine.mode
				local who = members[s]
				slot.userId = who and who.id or nil
				if who then
					slot.name.Text = who.name .. (who.id == player.UserId and "  (you)" or (who.away and "  (other server)" or ""))
					slot.name.TextColor3 = who.id == player.UserId and Gui.SIGNAL or Gui.CHALK
					slot.tag.Visible = who.host == true
					slot.kick.Visible = mine.isHost and who.id ~= player.UserId and mine.state == "Open"
					slot.move.Visible = slot.kick.Visible and not mine.quick and not mine.cup and not mine.event
				else
					local pickId = mine.picks and mine.picks[team] and mine.picks[team][s] or ""
					local pc = pickId ~= "" and Roster.get(pickId) or nil
					if mine.fill and pc then
						slot.name.Text = string.format('Bot  <font color="#%s">%s</font>', tierColor(pc.Tier):ToHex(), pc.Name)
					else
						slot.name.Text = mine.fill and "Bot" or "Open"
					end
					slot.name.TextColor3 = Gui.DIM
					slot.tag.Visible = false
					slot.kick.Visible = false
					slot.move.Visible = false
				end
				slot.pick.Visible = who == nil and mine.isHost and mine.fill and mine.picks ~= nil and mine.state == "Open"
				local picked = mine.picks and mine.picks[team] and mine.picks[team][s] or ""
				slot.pickLabel.Text = picked ~= "" and "Change" or "Pick"
			end
		end
		local open = mine.state == "Open"
		-- the bot spot picker (host only, while the lobby is open)
		if lobbyPick and not (open and mine.isHost and mine.fill and mine.picks and lobbyPick.spot <= mine.mode) then
			lobbyPick = nil
		end
		Mt.picker.Visible = lobbyPick ~= nil
		if lobbyPick then
			Mt.pickTitle.Text = string.format("%s, spot %d: pick who the bot plays", Config.Teams[lobbyPick.side].Name, lobbyPick.spot)
			if not portraits then
				portraits = buildPortraits()
			end
			local current = mine.picks[lobbyPick.side][lobbyPick.spot] or ""
			local elsewhere = {}
			for _, team in ipairs(Config.TeamOrder) do
				for s2, id in ipairs(mine.picks[team] or {}) do
					if id ~= "" and not (team == lobbyPick.side and s2 == lobbyPick.spot) then
						elsewhere[id] = true
					end
				end
			end
			for id, card in pairs(Mt.pickCards) do
				if portraits then
					fillPortrait(card.vp, card.role)
				end
				local on = id == current
				card.edge.Color = on and Gui.SIGNAL or card.color
				card.edge.Thickness = on and 3 or 2
				card.edge.Transparency = on and 0 or 0.55
				card.button:SetAttribute("Playing", on)
				card.tag.Text = on and "Picked" or (elsewhere[id] and "On a spot" or "")
				card.tag.TextColor3 = on and Gui.SIGNAL or Gui.DIM
			end
		end
		Mt.swap.Visible = open and not mine.quick and not mine.cup and not mine.event
		Mt.settings.Visible = open and mine.isHost and not mine.quick and not mine.cup and not mine.event
		Mt.start.Visible = open and mine.isHost == true and not mine.ranked -- (ranked waits for real players)
		Mt.startLabel.Text = mine.quick and "Start with bots" or "Start"
		Mt.startLabel.TextSize = mine.quick and 24 or 28
		Mt.leave.Visible = open or mine.state == "Queued" or mine.state == "Joining"
		Mt.leaveLabel.Text = mine.quick and "Cancel queue" or "Leave lobby"
	end
end

------------------------------------------------------------------------------------------
-- The Match screen, laid out like The Spike's (our own art): a row of tall cards, one per way
-- to play, each over one of our courts: an icon and the name on top, a strip under them, the
-- court, and a status line along the bottom. The quick modes queue you at once (the lobby
-- window opens with the countdown); Lobbies and Custom open the window on their tab; Practice
-- goes to the drills. The row scrolls sideways when it's wider than the screen.
------------------------------------------------------------------------------------------

local MATCH_CARDS = {
	-- story mode first, then the Colosseum after the Tournaments (the owner, 2026-11-14: "why cant i
	-- see story or colloseeum in the play match tab", "story should be first bar in the match play tab")
	{ key = "Story", title = "Story", icon = "IconRanks", art = "MatchArena", strip = "Your team's road to the top" },
	{ key = "3", mode = 3, title = "3v3", icon = "IconPlayers", art = "MatchArena" },
	{ key = "2", mode = 2, title = "2v2", icon = "IconPlayers", art = "MatchBeach" },
	{ key = "1", mode = 1, title = "1v1", icon = "IconAttack", art = "MatchRooftop" },
	-- ranked (the owner, 2026-10-21; RankedMenu): real players only, Bronze to Almighty
	{ key = "Ranked", title = "Ranked", icon = "IconStar", art = "MatchNationals", strip = "Real players: climb the ranks" },
	{ key = "Cups", title = "Tournaments", icon = "IconStar", art = "MatchColosseum", strip = "Pay in, win big" },
	{ key = "Colosseum", title = "Colosseum", icon = "IconStar", art = "MatchColosseum", strip = "5 stages, cards, Laurels" },
	{ key = "Lobbies", title = "Lobbies", icon = "IconHome", art = "MatchNationals", strip = "Public, friends and private" },
	{ key = "Custom", title = "Custom", icon = "IconSettings", art = "MatchColosseum", strip = "Host your own lobby" },
	{ key = "Practice", title = "Practice", icon = "IconJump", art = "MatchPractice", strip = "Drills and the tutorial" },
}
-- the Winter collab's match, second in the row while the event runs (Config.Winter, WinterMenu)
if require(Shared.Winter).active(os.time()) then
	table.insert(MATCH_CARDS, 2, { key = "Winter", title = Config.Winter.Name, icon = "IconSnowflake", art = "MatchWinter", strip = "Beat Jaja for " .. Config.Winter.Snow.Name })
end

-- The Winter Rally card's own look (the owner, 2026-11-18: "make a winter themed button for this"):
-- Snowfall Lodge for its art, an icy blue edge, string lights along the top, snow falling over it,
-- the strip and the foot in deep winter blue.
function Extra.winterMatchCard(b, e)
	local ICE = Config.Winter.Snow.Color
	e.edge.Color = ICE
	e.edge.Thickness = 2
	e.edge.Transparency = 0.1
	e.winterEdge = ICE
	local strip = b:FindFirstChild("Strip")
	if strip then
		strip.BackgroundColor3 = Color3.fromRGB(10, 34, 90)
		strip.BackgroundTransparency = 0.25
	end
	e.foot.BackgroundColor3 = Color3.fromRGB(8, 26, 70)
	e.foot.BackgroundTransparency = 0.2
	-- the lights: a wire in three swags, a bulb in each colour along it
	local LIGHTS = { Color3.fromRGB(255, 92, 92), Color3.fromRGB(255, 216, 112), Color3.fromRGB(104, 228, 136), Color3.fromRGB(120, 196, 255), Color3.fromRGB(255, 255, 255) }
	local n = 0
	for sw = 0, 2 do
		for i = 0, 4 do
			local t = i / 4
			local x = (sw + t) / 3
			local y = 4 + 14 * 4 * t * (1 - t)
			if i > 0 and i < 4 then
				n = n + 1
				local col = LIGHTS[n % #LIGHTS + 1]
				local bulb = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(x, 0, 0, y), Size = UDim2.fromOffset(9, 13), BackgroundColor3 = col, BorderSizePixel = 0, ZIndex = 4 }, b)
				make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, bulb)
				make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Assets.id(Assets.Fx.Glow) or "", ImageColor3 = col, ImageTransparency = 0.45, ZIndex = 3 }, bulb)
				TweenService:Create(bulb, TweenInfo.new(0.9 + (n % 3) * 0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.5 }):Play()
			end
		end
	end
	-- snow falling over the court
	for k = 1, 16 do
		local flake = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new((k * 0.37) % 1, 0, -0.05, 0), Size = UDim2.fromOffset(3 + k % 3, 3 + k % 3), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 2 }, b)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, flake)
		local tween = TweenService:Create(flake, TweenInfo.new(5 + (k % 5), Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Position = UDim2.new((k * 0.37 + 0.08) % 1, 0, 1.05, 0) })
		task.delay((k % 7) * 0.7, function()
			tween:Play()
		end)
	end
end
local CARD_W, CARD_H, CARD_GAP = 290, 490, 18

-- A card's status line: short, for the lobby you're in.
local function lobbyLine(mine)
	if mine.state == "Queued" then
		return "Waiting for the court"
	elseif mine.state == "Teleporting" or mine.state == "Arriving" or mine.state == "Joining" then
		return "Joining..."
	elseif mine.state == "Playing" then
		return "Match in progress"
	elseif mine.quick then
		return string.format("Waiting %d/%d", mine.count or 0, mine.capacity or 0)
	end
	return string.format("%d/%d in the lobby", mine.count, mine.capacity)
end

local function pickMatchCard(c)
	local mine = lobbies.mine
	if mine and (mine.tutorial or mine.practice) then
		mine = nil
	end
	if c.key ~= "Practice" and Extra.mustTutorial() and not Extra.howToClosed then
		toast("Play the tutorial first: it's quick, and it pays.")
		Extra.openHowTo(true)
		return
	end
	if c.key == "Practice" then
		MenuController.go("practice")
	elseif c.key == "Story" then
		if mods.StoryMenu then
			mods.StoryMenu.open(true)
		end
	elseif c.key == "Colosseum" then
		if mods.HalloweenMenu then
			mods.HalloweenMenu.open("Match")
		end
	elseif c.key == "Winter" then
		if mods.WinterMenu then
			mods.WinterMenu.open("Match")
		end
	elseif c.key == "Ranked" then
		if mods.RankedMenu then
			mods.RankedMenu.open()
		end
	elseif c.key == "Cups" then
		if mine and not mine.cup then
			toast("You're already in a lobby: leave it first.")
			MenuController.openMatch()
		elseif mine then
			MenuController.openMatch()
		else
			Extra.openCups()
		end
	elseif c.mode then
		if mine then
			-- your lobby's window: its countdown, or Leave / Cancel queue before another mode
			if not (mine.quick and mine.mode == c.mode) then
				toast("You're already in a lobby: leave it first.")
			end
			MenuController.openMatch()
		else
			Net.get("Lobby"):FireServer("quick", c.mode)
		end
	else
		if not mine then
			matchTab = c.key == "Custom" and "Create" or "Browse"
			joinTarget = nil
		end
		MenuController.openMatch()
	end
end

local function buildMatchScreen()
	local p = page("match")
	-- the club room behind stays blurred (applyScene) and dimmed, as in the reference
	make("Frame", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0 }, p)
	mainChrome(p, "match", "home")
	-- back to Home, and the title, under the currencies
	local back = make("TextButton", { Name = "Back", Size = UDim2.fromOffset(360, 60), Position = UDim2.fromOffset(M, 112), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, p)
	local arrow = Gui.iconImage(back, "IconBack", 40, Gui.SIGNAL, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0) })
	Gui.label(back, { Text = "Match", display = true, weight = Enum.FontWeight.Heavy, TextSize = 54, TextStrokeTransparency = 0.55, Size = UDim2.new(1, -64, 1, 0), Position = UDim2.fromOffset(62, 0) })
	back.MouseEnter:Connect(function()
		arrow.ImageColor3 = Gui.SIGNAL_HOT
		if Gui.onHover then
			Gui.onHover()
		end
	end)
	back.MouseLeave:Connect(function()
		arrow.ImageColor3 = Gui.SIGNAL
	end)
	onClick(back, function()
		MenuController.go("home")
	end)
	back:SetAttribute("NavSkipFirst", true)
	mods.PadNav.set(p, "back", function()
		MenuController.go("home")
	end)

	local row = make("ScrollingFrame", {
		Name = "Cards",
		Position = UDim2.fromOffset(0, 196),
		Size = UDim2.new(1, 0, 0, CARD_H + 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
	}, p)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, CARD_GAP), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, row)
	make("UIPadding", { PaddingLeft = UDim.new(0, M), PaddingRight = UDim.new(0, M) }, row)

	local cards = {}
	for i, c in ipairs(MATCH_CARDS) do
		local b = make("TextButton", { Name = c.key, Size = UDim2.fromOffset(CARD_W, CARD_H), BackgroundColor3 = Gui.NAVY, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true, LayoutOrder = i }, row)
		-- the court (print grain over the card colour until the art loads)
		Gui.halftone(b, { Size = UDim2.fromScale(1, 1), ImageColor3 = Gui.CHALK, ImageTransparency = 0.9 })
		make("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = Assets.image(c.art) or "", ScaleType = Enum.ScaleType.Crop }, b)
		-- dark behind the name and the status line, clear over the court
		local shade = make("Frame", { Name = "Shade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, b)
		make("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.25, 0.62),
				NumberSequenceKeypoint.new(0.45, 1),
				NumberSequenceKeypoint.new(0.72, 0.88),
				NumberSequenceKeypoint.new(1, 0.25),
			}),
		}, shade)
		-- the icon and the name, centred
		local head = make("Frame", { Name = "Head", Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 54), BackgroundTransparency = 1 }, b)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, head)
		if c.key == "Ranked" then
			-- the ranked card's own icon (the owner, 2026-10-21: "a custom icon for the ranked queue
			-- mode, made like a cycle between each rank from bronze to almighty"): the badge in the
			-- head and a big one over the court, flipping through every rank
			local small = make("ImageLabel", { Size = UDim2.fromOffset(46, 46), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, head)
			local big = make("ImageLabel", { Name = "Badge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(200, 200), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 2 }, b)
			Extra.rankedIcons = { small = small, big = big, scale = make("UIScale", { Scale = 1 }, big) }
		else
			Gui.iconImage(head, c.icon, 36, Gui.CHALK, { LayoutOrder = 1 })
		end
		Gui.label(head, { Text = c.title, display = true, weight = Enum.FontWeight.Heavy, TextSize = 44, TextStrokeTransparency = 0.5, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 54), LayoutOrder = 2 })
		-- the strip under it
		local strip = make("Frame", { Name = "Strip", Position = UDim2.fromOffset(0, 76), Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0 }, b)
		local stripText = c.strip or string.format("%s   %d players", MODE_LINES[c.mode][1], c.mode * 2)
		Gui.label(strip, { Text = stripText, TextSize = 17, weight = Enum.FontWeight.Medium, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
		-- the status line along the bottom
		local foot = make("Frame", { Name = "Foot", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0 }, b)
		local footL = Gui.label(foot, { Text = "", display = true, TextSize = 21, Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), TextXAlignment = Enum.TextXAlignment.Center })
		local edge = make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local scale = make("UIScale", { Scale = 1 }, b)
		local e = { button = b, foot = foot, footL = footL, edge = edge, hot = false, over = false }
		if c.key == "Winter" then
			Extra.winterMatchCard(b, e)
		end
		local function look()
			edge.Color = (e.hot or e.over) and (e.winterEdge and Color3.new(1, 1, 1) or Gui.SIGNAL) or (e.winterEdge or Gui.HAIRLINE)
			edge.Thickness = e.hot and 3 or ((e.over or e.winterEdge) and 2 or 1)
			edge.Transparency = (e.hot or e.over or e.winterEdge) and 0 or 0.45
		end
		e.look = look
		b.MouseEnter:Connect(function()
			e.over = true
			look()
			tween(scale, 0.12, { Scale = 1.02 })
			if Gui.onHover then
				Gui.onHover()
			end
		end)
		b.MouseLeave:Connect(function()
			e.over = false
			look()
			tween(scale, 0.12, { Scale = 1 })
		end)
		b.MouseButton1Down:Connect(function()
			scale.Scale = 0.98
		end)
		b.MouseButton1Up:Connect(function()
			scale.Scale = e.over and 1.02 or 1
		end)
		if c.mode then
			b:SetAttribute("Sound", "UIConfirm")
		end
		onClick(b, function()
			pickMatchCard(c)
		end)
		cards[c.key] = e
	end
	ui.matchScreen = { cards = cards, row = row, back = back }
	-- the ranked badge's cycle: each rank for a moment, then a flip (squeezed flat, the next rank
	-- in, out again) and a pulse
	local R = Extra.rankedIcons
	if R then
		-- (every division's own badge, Bronze I to Almighty)
		local keys = {}
		for _, key in ipairs(Extra.Ranked.badgeKeys()) do
			table.insert(keys, Assets.image(key) or Assets.image((string.gsub(key, "%d$", ""))) or "")
		end
		local i = 1
		R.small.Image, R.big.Image = keys[1], keys[1]
		task.spawn(function()
			while R.big.Parent do
				task.wait(0.8)
				if R.big:IsDescendantOf(game) then
					tween(R.big, 0.12, { Size = UDim2.fromOffset(6, 200) })
					task.wait(0.12)
					i = i % #keys + 1
					R.small.Image, R.big.Image = keys[i], keys[i]
					tween(R.big, 0.16, { Size = UDim2.fromOffset(200, 200) }, Enum.EasingStyle.Back)
					R.scale.Scale = 1.12
					tween(R.scale, 0.35, { Scale = 1 })
				end
			end
		end)
	end
end

local function refreshMatchScreen(prof)
	local ms = ui.matchScreen
	local mine = lobbies.mine
	if mine and (mine.tutorial or mine.practice) then
		mine = nil
	end
	local waiting, open = { 0, 0, 0 }, 0
	for _, l in ipairs(lobbies.list or {}) do
		if l.quick and not l.ranked then
			if l.state == "Open" and l.privacy == "Public" and waiting[l.mode] then
				waiting[l.mode] = waiting[l.mode] + l.count
			end
		elseif l.state == "Open" and not l.mine then
			open = open + 1
		end
	end
	local tut = prof.tutorial or {}
	for _, c in ipairs(MATCH_CARDS) do
		local e = ms.cards[c.key]
		local text, hot = "", false
		if c.mode then
			if mine and mine.quick and not mine.ranked and mine.mode == c.mode then
				text, hot = lobbyLine(mine), true
			elseif waiting[c.mode] > 0 then
				text = string.format("%d waiting", waiting[c.mode])
			else
				text = "Bots fill empty spots"
			end
		elseif c.key == "Lobbies" then
			if mine and not mine.quick and not mine.isHost then
				text, hot = lobbyLine(mine), true
			else
				text = open == 0 and "None open yet" or (open == 1 and "1 open" or string.format("%d open", open))
			end
		elseif c.key == "Ranked" then
			if mine and mine.ranked then
				text, hot = lobbyLine(mine), true
			else
				text = Extra.Ranked.name(prof.ranked and prof.ranked.rp or 0)
			end
		elseif c.key == "Cups" then
			if mine and mine.cup then
				text, hot = string.format("%s: round %d of %d", mine.cup.name, mine.cup.round, Config.Tournament.Rounds), true
			else
				text = string.format("%d cups running", #Config.Tournament.Cups)
			end
		elseif c.key == "Story" then
			if mine and mine.story then
				text, hot = lobbyLine(mine), true
			else
				text = "Chapter 1"
			end
		elseif c.key == "Colosseum" then
			if mine and mine.event then
				text, hot = lobbyLine(mine), true
			else
				text = string.format("%d rewarded runs a day", Config.Halloween.RewardedRuns)
			end
		elseif c.key == "Winter" then
			if mine and mine.winter then
				text, hot = lobbyLine(mine), true
			else
				text = "3 difficulties, a first win each a day"
			end
		elseif c.key == "Custom" then
			if mine and not mine.quick and not mine.cup and not mine.event and mine.isHost then
				text, hot = lobbyLine(mine), true
			else
				text = "Your court, your bots"
			end
		else
			if tut.done then
				text = "Tutorial complete"
			else
				local vp, gold = Tutorial.reward()
				text = string.format("Tutorial: %d VP, %s Gold", vp, Gui.num(gold))
			end
		end
		e.footL.Text = text
		e.footL.TextColor3 = hot and Gui.LINE or Gui.CHALK
		e.foot.BackgroundColor3 = hot and Gui.SIGNAL or Color3.new(0, 0, 0)
		e.foot.BackgroundTransparency = hot and 0.05 or 0.35
		e.hot = hot
		e.look()
	end
end

------------------------------------------------------------------------------------------
-- Leaderboards: wins, best win streak, spike kills, aces, blocks
------------------------------------------------------------------------------------------

local Leaderboards = require(Shared.Leaderboards)
local boardData = nil -- the server's last answer
local boardKey = "wins"
local lastBoardAsk = -math.huge
local MEDAL = { Color3.fromRGB(255, 205, 60), Color3.fromRGB(205, 214, 228), Color3.fromRGB(214, 140, 80) }

local function askBoards(force)
	if force or os.clock() - lastBoardAsk > 30 then
		lastBoardAsk = os.clock()
		Net.get("Leaderboard"):FireServer("get")
	end
end

------------------------------------------------------------------------------------------
-- Practice: a card per drill (the ball comes to you, no rallies) and the tutorial
------------------------------------------------------------------------------------------

local DRILL_ICON = { spike = "IconAttack", block = "IconDefense", serve = "IconStar", dig = "IconSpeed" }

-- How to do a drill on the device you're using.
local function drillHow(d)
	if State.isMobile then
		return d.touch
	elseif mods and mods.InputController and mods.InputController.lastDevice() == "Gamepad" then
		return d.pad
	end
	return Tutorial.fill(d.key, function(action)
		return mods and mods.InputController and mods.InputController.keysText(action, " or ") or action
	end)
end

local function buildPractice()
	local p = page("practice")
	mainChrome(p, "practice")
	-- (placeHeaders moves the title and its line down under the AFK and Help pills on short windows)
	Extra.practiceTitle = Gui.label(p, { Text = "Practice", display = true, weight = Enum.FontWeight.Heavy, TextSize = 56, Position = UDim2.fromOffset(M, 112), Size = UDim2.fromOffset(600, 64) })
	Extra.practiceSub = Gui.label(p, { Text = "One ball at a time, no rallies: the court sets you up for each rep.", TextSize = 18, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(M + 4, 176), Size = UDim2.fromOffset(900, 24) })
	local cards = {}
	local w, gap = 358, 20
	for i, d in ipairs(Tutorial.Drills) do
		local card = Gui.card(p, { Position = UDim2.fromOffset(M + (i - 1) * (w + gap), 220), Size = UDim2.fromOffset(w, 420) })
		Gui.plate(card, { Size = UDim2.fromOffset(64, 6), Position = UDim2.fromOffset(20, 20) }, Gui.SIGNAL)
		Gui.iconImage(card, DRILL_ICON[d.id] or "IconStar", 54, Gui.CHALK, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 18) })
		Gui.label(card, { Text = d.title, display = true, weight = Enum.FontWeight.Heavy, TextSize = 44, Position = UDim2.fromOffset(20, 34), Size = UDim2.new(1, -90, 0, 52) })
		Gui.label(card, { Text = "Endless: go until you leave", display = true, TextSize = 20, TextColor3 = Gui.SIGNAL, Position = UDim2.fromOffset(22, 88), Size = UDim2.new(1, -40, 0, 24) })
		Gui.label(card, { Text = d.blurb, TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(22, 124), Size = UDim2.new(1, -44, 0, 76) })
		local how = Gui.label(card, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(22, 210), Size = UDim2.new(1, -44, 0, 110) })
		local go = actionPlate(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -18), Size = UDim2.new(1, -32, 0, 52) }, "Start", 24)
		onClick(go, function()
			sendLobby("practice", d.id, Extra.practiceAs)
		end)
		cards[d.id] = { how = how }
	end
	-- practice as anyone (the owner, 2026-10-17: "make it so in practice mode, any character can be
	-- chosen"): your own by default; the grid lists the whole roster, best first
	local asBtn, asL = hairButton(p, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M, 0, 132), Size = UDim2.fromOffset(380, 52) }, "", 20)
	local grid = make("ScrollingFrame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -M, 0, 190), Size = UDim2.fromOffset(660, 440), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, ZIndex = 40 }, p)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, grid)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) }, grid)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(150, 40), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	local order = {}
	for _, c in ipairs(Roster) do
		table.insert(order, c)
	end
	local rankOf = {}
	for i, t in ipairs(Config.Tiers) do
		rankOf[t] = i
	end
	table.sort(order, function(x, y)
		if x.Tier ~= y.Tier then
			return (rankOf[x.Tier] or 0) > (rankOf[y.Tier] or 0)
		end
		return x.Name < y.Name
	end)
	for i, c in ipairs(order) do
		local color = tierColor(c.Tier)
		local b = make("TextButton", { Text = c.Name .. "  " .. c.Tier, FontFace = Gui.display(), TextSize = 16, TextColor3 = color, BackgroundColor3 = Gui.NAVY, AutoButtonColor = false, LayoutOrder = i, ZIndex = 41 }, grid)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
		make("UIStroke", { Color = color, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		b:SetAttribute("Sound", "UISelect")
		onClick(b, function()
			Extra.practiceAs = c.Id
			grid.Visible = false
			MenuController.refresh()
		end)
	end
	onClick(asBtn, function()
		grid.Visible = not grid.Visible
	end)
	Extra.practiceAsL = asL
	-- the tutorial: the four drills in order, paid once
	local tut = Gui.card(p, { Position = UDim2.fromOffset(M, 660), Size = UDim2.fromOffset(4 * w + 3 * gap, 150) })
	Gui.label(tut, { Text = "Tutorial", display = true, weight = Enum.FontWeight.Heavy, TextSize = 38, Position = UDim2.fromOffset(22, 16), Size = UDim2.fromOffset(400, 46) })
	local tutLine = Gui.label(tut, { Text = "", TextSize = 18, TextColor3 = Gui.DIM, RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(24, 66), Size = UDim2.new(1, -340, 0, 60) })
	local tutGo, tutGoLabel = actionPlate(tut, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -22, 0.5, 0), Size = UDim2.fromOffset(280, 58) }, "Start tutorial", 24)
	onClick(tutGo, function()
		Extra.openHowTo(Extra.mustTutorial())
	end)
	ui.practice = { cards = cards, tutLine = tutLine, tutGoLabel = tutGoLabel }
end

local function refreshPractice(prof)
	local pr = ui.practice
	for _, d in ipairs(Tutorial.Drills) do
		pr.cards[d.id].how.Text = drillHow(d)
	end
	local asId = Extra.practiceAs or prof.char
	local asC = asId and Roster.get(asId)
	if Extra.practiceAsL then
		Extra.practiceAsL.Text = "Practice as: " .. (asC and (asC.Name .. "  " .. asC.Tier) or "you") .. "   v"
	end
	local tut = prof.tutorial or { steps = {} }
	local vp, gold, spins = Tutorial.reward()
	local _, n, total = Tutorial.progress(tut.steps)
	if tut.done then
		pr.tutLine.Text = "All four drills in order. You've finished it: run it again any time."
		pr.tutGoLabel.Text = "Replay tutorial"
	else
		pr.tutLine.Text = string.format('All four drills in order%s. Reward: <font color="#FFD35A"><b>%d VP, %s Gold and %d free recruits</b></font>', n > 0 and string.format(" (%d of %d done)", n, total) or "", vp, Gui.num(gold), spins)
		pr.tutGoLabel.Text = n > 0 and "Continue tutorial" or "Start tutorial"
	end
end

local function buildRanks()
	local p = page("ranks")
	mainChrome(p, "ranks")
	-- the boards down the left, as hairline cards (the one shown edged in gold with a bar)
	-- (eleven boards while the Winter event's is on: a little shorter each, to stay on the page)
	Extra.boardH = #Leaderboards.Boards > 10 and 58 or 64
	local list = make("Frame", { Name = "Boards", Position = UDim2.fromOffset(M, 150), Size = UDim2.fromOffset(310, #Leaderboards.Boards * Extra.boardH + (#Leaderboards.Boards - 1) * 8), BackgroundTransparency = 1 }, p)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local tabs = {}
	-- (a controller: LB and RB step through the boards)
	local boardItems = {}
	for _, b in ipairs(Leaderboards.Boards) do
		table.insert(boardItems, { key = b.Key })
	end
	local markBoard
	local function pickBoard(key)
		boardKey = key
		markBoard(key)
		MenuController.refresh()
	end
	markBoard = Gui.navTabs(list, boardItems, pickBoard)
	markBoard(boardKey)
	for i, b in ipairs(Leaderboards.Boards) do
		local t = Gui.cardButton(list, { Name = b.Key, Size = UDim2.new(1, 0, 0, Extra.boardH), LayoutOrder = i })
		local bar = Gui.plate(t, { Position = UDim2.fromOffset(-2, 0), Size = UDim2.fromOffset(12, Extra.boardH) }, Gui.SIGNAL, { flatLeft = true })
		Gui.label(t, { Text = b.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, Size = UDim2.new(1, -40, 0, 28), Position = UDim2.fromOffset(24, Extra.boardH == 64 and 7 or 4) })
		local mine = Gui.label(t, { Text = "", TextSize = 15, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, Size = UDim2.new(1, -40, 0, 20), Position = UDim2.fromOffset(26, Extra.boardH == 64 and 36 or 32) })
		onClick(t, function()
			pickBoard(b.Key)
		end)
		tabs[b.Key] = { button = t, bar = bar, stroke = t:FindFirstChildWhichIsA("UIStroke"), mine = mine }
	end
	-- the board itself
	local panel = make("Frame", {
		Name = "Board",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -M, 0, 150),
		Size = UDim2.new(1, -M * 2 - 340, 1, -150 - M),
		BackgroundColor3 = Gui.CARD,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	}, p)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	local title = Gui.label(panel, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 46, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -400, 0, 52), Position = UDim2.fromOffset(22, 10) })
	Gui.plate(panel, { Size = UDim2.fromOffset(84, 6), Position = UDim2.fromOffset(24, 64) }, Gui.SIGNAL)
	-- the place that shows over your head in the matchup intro (the owner: "allow players to pick
	-- what stat shows up on the entrance instead of picking the highest")
	local entrance, entranceL = hairButton(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 18), Size = UDim2.fromOffset(350, 44) }, "", 17)
	onClick(entrance, function()
		local cur = profile().equip and profile().equip.Entrance
		sendProfile("entrance", cur ~= boardKey and boardKey or nil)
	end)
	local scope = Gui.label(panel, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.new(1, -40, 0, 18), Position = UDim2.fromOffset(24, 78) })
	local rowsFrame = make("ScrollingFrame", { Position = UDim2.fromOffset(12, 106), Size = UDim2.new(1, -24, 1, -170), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, rowsFrame)
	local rows = {}
	for i = 1, Config.Leaderboards.Top do
		local r = make("Frame", { Size = UDim2.new(1, -10, 0, 58), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, LayoutOrder = i, Visible = false }, rowsFrame)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		local rank = Gui.label(r, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, Size = UDim2.fromOffset(64, 58), Position = UDim2.fromOffset(4, 0), TextXAlignment = Enum.TextXAlignment.Center })
		local shot = make("ImageLabel", { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(74, 7), BackgroundColor3 = Gui.NAVY_LIGHT, BorderSizePixel = 0 }, r)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, shot)
		local name = Gui.label(r, { Text = "", display = true, TextSize = 24, Size = UDim2.new(1, -300, 1, 0), Position = UDim2.fromOffset(132, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local value = Gui.label(r, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, Size = UDim2.fromOffset(170, 58), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
		local rowEntry = { frame = r, rank = rank, shot = shot, name = name, value = value, userId = nil }
		-- a row opens that player's profile
		local open = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = r.ZIndex + 2 }, r)
		onClick(open, function()
			if rowEntry.userId then
				MenuController.openPlayerProfile(rowEntry.userId)
			end
		end)
		rows[i] = rowEntry
	end
	local empty = Gui.label(panel, { Text = "No scores yet. Win matches to get on the board.", TextSize = 18, TextColor3 = Gui.DIM, Size = UDim2.new(1, -40, 0, 30), Position = UDim2.fromOffset(20, 130), TextXAlignment = Enum.TextXAlignment.Center })
	local you = Gui.label(panel, { Text = "", display = true, TextSize = 22, TextColor3 = Gui.SIGNAL_HOT, RichText = true, Size = UDim2.new(1, -40, 0, 40), Position = UDim2.new(0, 22, 1, -54) })
	ui.ranks = { tabs = tabs, title = title, scope = scope, rows = rows, empty = empty, you = you, entranceL = entranceL }
end

local function refreshRanks(prof)
	local R = ui.ranks
	askBoards(false)
	local mineValues = Leaderboards.valuesOf(prof)
	local unit = "wins"
	local emptyText = "No scores yet. Win matches to get on the board."
	for _, b in ipairs(Leaderboards.Boards) do
		local tab = R.tabs[b.Key]
		local on = b.Key == boardKey
		tab.bar.Visible = on
		if tab.stroke then
			tab.stroke.Color = on and Gui.SIGNAL or Gui.HAIRLINE
		end
		local mineV = mineValues[b.Key] or 0
		tab.mine.Text = (b.WinRate and mineV == 0) and string.format("You: %d matches to go", math.max(0, (b.MinMatches or 0) - ((prof.record and prof.record.matches) or 0))) or ("You: " .. Leaderboards.format(b.Key, mineV))
		if on then
			R.title.Text = b.Name
			unit = b.Unit
			emptyText = b.Empty or emptyText
		end
	end
	local rows = boardData and boardData.boards and boardData.boards[boardKey] or {}
	if boardData then
		local mins = math.floor((boardData.refresh or 120) / 60)
		R.scope.Text = boardData.global and string.format("Every server. The top %d, refreshed every %d minutes.", Config.Leaderboards.Top, mins) or "This server only (the global boards need DataStore access)."
	else
		R.scope.Text = "Loading..."
	end
	local myRank = nil
	local isRate = Leaderboards.board(boardKey) ~= nil and Leaderboards.board(boardKey).WinRate == true
	local cur = prof.equip and prof.equip.Entrance
	R.entranceL.Text = cur == boardKey and "At your entrance (tap: your best place)" or "Show this place at my entrance"
	R.entranceL.TextColor3 = cur == boardKey and Gui.SIGNAL or Gui.CHALK
	for i, row in ipairs(R.rows) do
		local d = rows[i]
		row.frame.Visible = d ~= nil
		if d then
			row.rank.Text = tostring(d.rank)
			row.rank.TextColor3 = MEDAL[d.rank] or Gui.CHALK
			row.name.Text = d.name or "Player"
			-- the W/L ratio board shows the share won, the wins and the losses
			row.value.Size = UDim2.fromOffset(isRate and 330 or 170, 58)
			row.name.Size = UDim2.new(1, isRate and -470 or -300, 1, 0)
			row.value.Text = Leaderboards.format(boardKey, d.value)
			if row.userId ~= d.userId then
				row.userId = d.userId
				row.shot.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(d.userId) .. "&w=48&h=48"
			end
			local me = d.userId == player.UserId
			row.frame.BackgroundColor3 = me and Gui.SIGNAL or Color3.new(1, 1, 1)
			row.frame.BackgroundTransparency = me and 0.8 or (d.rank <= 3 and 0.92 or 0.96)
			if me then
				myRank = d.rank
			end
		end
	end
	R.empty.Visible = boardData ~= nil and #rows == 0
	R.empty.Text = emptyText
	local mine = mineValues[boardKey] or 0
	if myRank then
		R.you.Text = string.format("You: <b>#%d</b> with %s", myRank, Leaderboards.format(boardKey, mine))
	elseif mine > 0 then
		R.you.Text = string.format("You: %s (not in the top %d yet)", Leaderboards.format(boardKey, mine), Config.Leaderboards.Top)
	elseif isRate then
		R.you.Text = string.format("You're on this board after %d matches.", Leaderboards.board(boardKey).MinMatches or 0)
	else
		R.you.Text = "You're not on this board yet."
	end
end

-- A player's profile (the owner: "add player profiles that display all that, but also your stats
-- and your leaderboard standings as well. these stats are spikes blocks, etc"): the card they wear,
-- their record (matches, wins, losses and the share won, spike kills, aces, blocks, MVPs, streaks)
-- and their place on every board. Yours from Home's headshot; anyone's from a leaderboard row. The
-- server answers ("profileOf", userId) on the PlayerProfile remote.
Extra.profileStats = {
	{ "matches", "Matches" }, { "wins", "Wins" }, { "losses", "Losses" }, { "winPct", "Win %" }, { "kills", "Spike kills" },
	{ "aces", "Aces" }, { "blocks", "Blocks" }, { "mvps", "MVPs" }, { "bestStreak", "Best streak" }, { "winStreak", "Win streak" },
}

function Extra.buildPlayerProfile()
	local m = modal("PlayerProfile", "Player profile", 1040, 720, true)
	local card = Gui.playerCard(m.panel, { Position = UDim2.fromOffset(40, 112), ZIndex = 22 })
	make("UIScale", { Scale = 1.2 }, card.root)
	local status = Gui.label(m.panel, { Text = "", TextSize = 18, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(640, 120), Size = UDim2.fromOffset(360, 60), TextWrapped = true, ZIndex = 22 })
	local extra = Gui.label(m.panel, { Text = "", TextSize = 17, TextColor3 = Gui.CHALK, RichText = true, TextWrapped = true, Position = UDim2.fromOffset(640, 120), Size = UDim2.fromOffset(360, 110), ZIndex = 22 })
	-- the record: two rows of five
	local tiles = {}
	for i, def in ipairs(Extra.profileStats) do
		local col = (i - 1) % 5
		local row = math.floor((i - 1) / 5)
		local t = make("Frame", { Position = UDim2.fromOffset(28 + col * 198, 262 + row * 98), Size = UDim2.fromOffset(186, 88), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, ZIndex = 21 }, m.panel)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, t)
		local v = Gui.label(t, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 36, Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -28, 0, 44), ZIndex = 22 })
		Gui.label(t, { Text = def[2], TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(14, 54), Size = UDim2.new(1, -28, 0, 20), ZIndex = 22 })
		tiles[def[1]] = v
	end
	-- the leaderboards: two columns
	Gui.label(m.panel, { Text = "Leaderboards", display = true, weight = Enum.FontWeight.Heavy, TextSize = 28, Position = UDim2.fromOffset(28, 468), Size = UDim2.fromOffset(400, 32), ZIndex = 21 })
	Gui.plate(m.panel, { Size = UDim2.fromOffset(46, 5), Position = UDim2.fromOffset(30, 502), ZIndex = 21 }, Gui.SIGNAL)
	local places = {}
	for i, b in ipairs(Leaderboards.Boards) do
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local r = make("Frame", { Position = UDim2.fromOffset(28 + col * 496, 516 + row * 44), Size = UDim2.fromOffset(484, 38), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.96, BorderSizePixel = 0, ZIndex = 21 }, m.panel)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		Gui.label(r, { Text = b.Name, display = true, TextSize = 18, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -150, 1, 0), ZIndex = 22 })
		places[b.Key] = Gui.label(r, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.fromOffset(170, 38), ZIndex = 22 })
	end
	-- an admin resets this player's match stats from here (press twice): no username needed (the
	-- owner: "i cant actually find this persons real username to reset")
	local reset, resetL = hairButton(m.panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -142, 0, 18), Size = UDim2.fromOffset(170, 40), Visible = false }, "Reset stats", 17)
	onClick(reset, function()
		local id = Extra.viewingProfile
		if not id then
			return
		end
		if Extra.profileResetArmed and os.clock() - Extra.profileResetArmed < 4 then
			Extra.profileResetArmed = nil
			resetL.Text = "Reset stats"
			Net.get("Admin"):FireServer("wipe", tostring(id))
		else
			Extra.profileResetArmed = os.clock()
			resetL.Text = "Sure? Again"
			task.delay(4, function()
				if Extra.profileResetArmed and os.clock() - Extra.profileResetArmed >= 4 then
					Extra.profileResetArmed = nil
					resetL.Text = "Reset stats"
				end
			end)
		end
	end)
	-- and their rank (an alt farmer's), beside it: press twice too
	local rankReset, rankResetL = hairButton(m.panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -322, 0, 18), Size = UDim2.fromOffset(170, 40), Visible = false }, "Reset rank", 17)
	onClick(rankReset, function()
		local id = Extra.viewingProfile
		if not id then
			return
		end
		if Extra.profileRankArmed and os.clock() - Extra.profileRankArmed < 4 then
			Extra.profileRankArmed = nil
			rankResetL.Text = "Reset rank"
			Net.get("Admin"):FireServer("rankReset", tostring(id))
		else
			Extra.profileRankArmed = os.clock()
			rankResetL.Text = "Sure? Again"
			task.delay(4, function()
				if Extra.profileRankArmed and os.clock() - Extra.profileRankArmed >= 4 then
					Extra.profileRankArmed = nil
					rankResetL.Text = "Reset rank"
				end
			end)
		end
	end)
	ui.playerProfile = { modal = m, card = card, status = status, extra = extra, tiles = tiles, places = places, reset = reset, rankReset = rankReset }
	Net.get("PlayerProfile").OnClientEvent:Connect(function(data)
		if type(data) == "table" and data.userId == Extra.viewingProfile then
			Extra.fillPlayerProfile(data)
		end
	end)
end

function Extra.fillPlayerProfile(data)
	local PP = ui.playerProfile
	if data.missing then
		PP.status.Text = "No profile to show: they haven't played yet."
		PP.status.Visible = true
		PP.extra.Visible = false
		return
	end
	PP.status.Visible = false
	PP.extra.Visible = true
	local C = Extra.Cards
	local def = C.get(data.card and data.card.key) or C.get(C.default())
	local stats = { rank = data.card and data.card.rank }
	local look = C.look(def, Config.Teams.Home.Color, stats.rank, data.card and data.card.rp)
	local c = Roster.get(data.char or "")
	local tier = c and c.Tier or ""
	if look.Avatar then
		local other = Players:GetPlayerByUserId(data.userId)
		mods.AnimationController.portrait(PP.card.viewport, other and other.Character, mods.AnimationController.cardPose(other and other.Character))
	end
	PP.card.set(look, {
		userId = data.userId,
		name = data.name or "Player",
		tier = tier,
		tierColor = tierColor(tier),
		line = c and (c.Name .. "  /  " .. roleName(c.Role)) or "",
		value = data.card and data.card.value or "",
		label = data.card and data.card.label or "",
		title = def.Key ~= C.default() and string.upper(def.Name) or nil,
	})
	local rec = data.record or {}
	for key, v in pairs(PP.tiles) do
		if key == "winPct" then
			v.Text = (rec.matches or 0) > 0 and string.format("%.1f%%", rec.winPct or 0) or "-"
		else
			v.Text = Gui.num(rec[key] or 0)
		end
	end
	for key, l in pairs(PP.places) do
		local rank = data.places and data.places[key]
		l.Text = rank and ("#" .. rank) or ("Not in the top " .. Config.Leaderboards.Top)
		l.TextColor3 = rank and (MEDAL[rank] or Gui.CHALK) or Gui.DIM
	end
	PP.extra.Text = string.format("<b>%s</b>%s\nPlaying %s\n%d of %d characters recruited, %d player cards", data.name or "Player",
		data.username and string.format('  <font color="#9aa3b5">@%s  (id %d)</font>', data.username, data.userId) or string.format('  <font color="#9aa3b5">(id %d)</font>', data.userId),
		c and (c.Name .. " (" .. c.Tier .. ")") or "nobody yet", data.owned or 0, #Roster, data.cards or 0)
	PP.reset.Visible = profile().admin == true
	PP.rankReset.Visible = PP.reset.Visible
end

-- Open a profile: yours, or anyone's by user id (the server sends it).
function MenuController.openPlayerProfile(userId)
	local PP = ui.playerProfile
	if not PP or not userId then
		return
	end
	Extra.viewingProfile = userId
	PP.status.Text = "Loading..."
	PP.status.Visible = true
	PP.extra.Visible = false
	PP.reset.Visible = false
	PP.rankReset.Visible = false
	PP.modal.root.Visible = true
	Net.get("Profile"):FireServer("profileOf", userId)
end

------------------------------------------------------------------------------------------
-- Codes, the daily reward, gifts and the admin panel
------------------------------------------------------------------------------------------

Extra.groupName = nil -- the group's name, looked up once ("" while it's being asked)

function Extra.lookUpGroup()
	local gid = profile().group or 0
	if gid == 0 or Extra.groupName ~= nil then
		return
	end
	Extra.groupName = ""
	task.spawn(function()
		local ok, info = pcall(function()
			return GroupService:GetGroupInfoAsync(gid)
		end)
		if ok and type(info) == "table" and type(info.Name) == "string" then
			Extra.groupName = info.Name
			MenuController.refresh()
		end
	end)
end

function Extra.groupText()
	return (Extra.groupName and Extra.groupName ~= "") and Extra.groupName or "our group"
end

-- Roblox's own join prompt for the group; the server checks again afterwards either way.
function Extra.joinGroup()
	local gid = profile().group or 0
	if gid == 0 then
		toast("There's no group to join yet.")
		return
	end
	task.spawn(function()
		local ok, status = pcall(function()
			return GroupService:PromptJoinAsync(gid)
		end)
		if not ok then
			toast("Find " .. Extra.groupText() .. " on Roblox and join it.")
		end
		-- Roblox's answer: joined (or already in) counts at once, without rejoining
		local joined = ok and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember)
		Net.get("Profile"):FireServer("group", joined == true)
	end)
end

-- The favorite (the owner: "it doesn't check if you actually liked the game... have a like the
-- game popup and actually check"). Roblox never tells a game who liked it (and doesn't allow
-- trying), so the check is the favorite: Roblox's own prompt, whose result says whether they
-- favorited it (sent to the server, which keeps it). GetFavoriteAsync can check again, but only
-- once a player has allowed inventory access, which isn't asked for; without it, it quietly fails.
-- The window asks for a like too.
Extra.AES = game:GetService("AvatarEditorService")
function Extra.checkFavorite()
	task.spawn(function()
		local ok, fav = pcall(function()
			return Extra.AES:GetFavoriteAsync(game.PlaceId, Enum.AvatarItemType.Asset)
		end)
		if ok then
			Net.get("Profile"):FireServer("favorited", fav == true)
		end
	end)
end
function Extra.promptFavorite()
	if not Extra.favHooked then
		Extra.favHooked = true
		-- Roblox's prompt says whether it went through
		Extra.AES.PromptSetFavoriteCompleted:Connect(function(result)
			if result == Enum.AvatarPromptResult.Success then
				Net.get("Profile"):FireServer("favorited", true)
				toast("Thanks for the favorite! Give it a like too.")
			else
				Extra.checkFavorite()
			end
		end)
	end
	local ok = pcall(function()
		Extra.AES:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
	end)
	if not ok then
		toast("Favorite Volleyball Rush on its Roblox page (the star), and give it a like!")
	end
end
-- Codes or Daily opened: check the favorite, and the first time a player who hasn't favorited
-- opens one this session, Roblox's favorite prompt pops up by itself
function Extra.onRequirementsOpen(prof)
	Extra.checkFavorite()
	if not prof.favorited and not Extra.favPrompted then
		Extra.favPrompted = true
		Extra.promptFavorite()
	end
end

-- The owner's rule for codes and daily rewards: in the group, they've favorited the game, and they
-- liked it. Three rows that tick off: Join (Roblox's prompt; the server checks), Favorite (Roblox's
-- prompt; Roblox says whether they have) and, in a box of its own (the owner: "add a seperate box
-- for liking the game instead of grouping the two"), I liked it (their word: Roblox can't tell).
function Extra.requirements(parent, y)
	local f = make("Frame", { Position = UDim2.fromOffset(26, y), Size = UDim2.new(1, -52, 0, 160), BackgroundTransparency = 1, ZIndex = 21 }, parent)
	local rows = {}
	for i, def in ipairs({ { "group", "Join" }, { "fav", "Favorite" }, { "like", "I liked it" } }) do
		local r = make("Frame", { Position = UDim2.fromOffset(0, (i - 1) * 56), Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, ZIndex = 21 }, f)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		Gui.label(r, { Text = tostring(i), display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, TextColor3 = Gui.SIGNAL, Size = UDim2.fromOffset(36, 48), Position = UDim2.fromOffset(6, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		local t = Gui.label(r, { Text = "", TextSize = 17, weight = Enum.FontWeight.Medium, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -220, 1, 0), Position = UDim2.fromOffset(46, 0), ZIndex = 22 })
		local b = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(150, 38), ZIndex = 22 }, def[2], 18)
		local done = Gui.label(r, { Text = "Done", display = true, TextSize = 20, TextColor3 = Color3.fromRGB(110, 230, 150), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 0), Size = UDim2.fromOffset(120, 48), TextXAlignment = Enum.TextXAlignment.Right, Visible = false, ZIndex = 22 })
		rows[def[1]] = { text = t, button = b, done = done }
	end
	onClick(rows.group.button, Extra.joinGroup)
	onClick(rows.fav.button, Extra.promptFavorite)
	onClick(rows.like.button, function()
		Net.get("Profile"):FireServer("liked")
	end)
	return rows
end

-- All three met, as far as this client knows (the server asks Roblox about the group again).
function Extra.meetsRequirements(prof)
	return prof.member ~= false and prof.favorited == true and prof.liked == true
end

function Extra.refreshRequirements(rows, prof)
	Extra.lookUpGroup()
	local member = prof.member == true
	rows.group.text.Text = member and ("You're in " .. Extra.groupText()) or ("Join " .. Extra.groupText() .. " on Roblox")
	rows.group.button.Visible = not member
	rows.group.done.Visible = member
	rows.fav.text.Text = prof.favorited and "You favorited the game. Thanks!" or "Favorite the game: the star"
	rows.fav.button.Visible = not prof.favorited
	rows.fav.done.Visible = prof.favorited == true
	rows.like.text.Text = prof.liked and "You liked the game. Thanks!" or "Like the game: the thumbs up on its page"
	rows.like.button.Visible = not prof.liked
	rows.like.done.Visible = prof.liked == true
end

-- What's New: the patch notes, newest first, in a scrolling column (a title, the date, then each
-- section's lines with the ability's icon beside them). Scrolling to the very bottom pays the newest
-- patch's reward once (the owner: "maybe a small reward for reading if you scroll to the very
-- bottom"); the server checks it's the newest and not taken.
Extra.PatchNotes = require(Shared.PatchNotes)

function Extra.buildPatch()
	local m = modal("Patch", "What's New", 940, 660, true)
	local scroll = make("ScrollingFrame", {
		Name = "Notes",
		Position = UDim2.fromOffset(26, 92),
		Size = UDim2.new(1, -40, 1, -112),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Gui.SIGNAL,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 21,
	}, m.panel)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
	make("UIPadding", { PaddingRight = UDim.new(0, 18), PaddingBottom = UDim.new(0, 12) }, scroll)
	local order = 0
	local function line(parent, text, size, color, props)
		order = order + 1
		local l = Gui.label(parent, {
			Text = text,
			TextSize = size,
			TextColor3 = color,
			TextWrapped = true,
			RichText = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			LayoutOrder = order,
			ZIndex = 22,
			display = props and props.display,
			weight = props and props.weight,
		})
		return l
	end
	local foot, footText = nil, nil
	for i, patch in ipairs(Extra.PatchNotes.List) do
		if i > 1 then
			order = order + 1
			make("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Gui.DIM, BackgroundTransparency = 0.3, BorderSizePixel = 0, LayoutOrder = order, ZIndex = 22 }, scroll)
		end
		line(scroll, patch.Title, 34, Gui.WHITE, { display = true, weight = Enum.FontWeight.Heavy }) -- (light on the dark panel)
		line(scroll, patch.Date, 16, Gui.DIM)
		for _, section in ipairs(patch.Sections) do
			line(scroll, section.Heading, 24, Gui.SIGNAL, { display = true, weight = Enum.FontWeight.Heavy })
			for _, item in ipairs(section.Items) do
				order = order + 1
				local row = make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 22 }, scroll)
				local indent = 18
				local icon = item.Icon and Assets.image(item.Icon)
				if icon then
					make("ImageLabel", { Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = icon, ZIndex = 22 }, row)
					indent = 54
				else
					Gui.label(row, { Text = "-", TextSize = 18, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(14, 22), ZIndex = 22 })
				end
				local l = Gui.label(row, {
					Text = item.Text,
					TextSize = 18,
					TextColor3 = Gui.CHALK,
					TextWrapped = true,
					RichText = true,
					AutomaticSize = Enum.AutomaticSize.Y,
					Position = UDim2.fromOffset(indent, 0),
					Size = UDim2.new(1, -indent, 0, 0),
					ZIndex = 22,
				})
				l.TextYAlignment = Enum.TextYAlignment.Top
			end
		end
		if i == 1 then
			-- the end of the newest patch: the reading reward (the owner: "only to the bottom of the
			-- newest update. not the very bottom")
			order = order + 1
			foot = Gui.plate(scroll, { Size = UDim2.new(1, 0, 0, 56), LayoutOrder = order }, Gui.SIGNAL)
			footText = Gui.label(foot, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
		end
	end
	local notes = { modal = m, scroll = scroll, foot = foot, footText = footText, claimed = false, asked = false }
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if notes.claimed or notes.asked or not m.root.Visible or not foot then
			return
		end
		-- the reward plate has come all the way into view
		if foot.AbsolutePosition.Y + foot.AbsoluteSize.Y <= scroll.AbsolutePosition.Y + scroll.AbsoluteWindowSize.Y + 2 then
			local latest = Extra.PatchNotes.latest()
			if latest then
				notes.asked = true
				Net.get("Profile"):FireServer("patchClaim", latest.Id)
			end
		end
	end)
	ui.patch = notes
end

function MenuController.openPatch()
	local notes = ui.patch
	if not notes then
		return
	end
	notes.modal.root.Visible = true
	notes.scroll.CanvasPosition = Vector2.zero
	local latest = Extra.PatchNotes.latest()
	if latest then
		Net.get("Profile"):FireServer("patchSeen", latest.Id)
	end
	MenuController.refresh()
end

function Extra.refreshPatch(prof)
	local notes = ui.patch
	local latest = Extra.PatchNotes.latest()
	if not notes or not latest or not prof.patch then
		return
	end
	local unseen = prof.patch.seen ~= latest.Id
	notes.claimed = prof.patch.claimed == true
	if not notes.claimed and notes.asked and not notes.modal.root.Visible then
		notes.asked = false -- (a claim that didn't land can be tried again)
	end
	notes.footText.Text = notes.claimed and "Thanks for reading! Your reward is claimed."
		or ("You read it all: " .. Economy.describe(Economy.cleanGrant(Extra.PatchNotes.reward())) .. "!")
	if ui.home and ui.home.newsDot then
		ui.home.newsDot.Visible = unseen or not notes.claimed
	end
	-- a new patch opens by itself once, on Home, for a player past the tutorial
	if unseen and not Extra.patchShown and shown and screen == "home" and prof.tutorial and prof.tutorial.done then
		Extra.patchShown = true
		MenuController.openPatch()
	end
end

-- Codes (the owner: "add a codes system"): a box and Redeem, under the requirements.
function Extra.buildCodes()
	local m = modal("Codes", "Codes", 660, 392, true)
	-- (the Discord card sits beside it: the owner, "a lot of people are missing the text here. lets
	-- maybe blow it up a bit bigger and put it right on the side of the code menu")
	m.panel.Position = UDim2.new(0.5, -225, 0.5, 0)
	Gui.label(m.panel, { Text = "Codes are for members of the group who favorited and liked the game. Each works once.", TextSize = 16, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(28, 84), Size = UDim2.new(1, -56, 0, 20), ZIndex = 21 })
	local req = Extra.requirements(m.panel, 116)
	local box = Extra.inputBox(m.panel, { Position = UDim2.fromOffset(26, 302), Size = UDim2.new(1, -52 - 190, 0, 54), TextSize = 22 }, "Enter a code")
	local go, goPlate = Gui.plateButton(m.panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, 302), Size = UDim2.fromOffset(176, 54), ZIndex = 22 }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	go:SetAttribute("Sound", "UIConfirm")
	Gui.label(go, { Text = "Redeem", display = true, TextSize = 24, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
	local function redeem()
		if string.match(box.Text, "%w") then
			Net.get("Profile"):FireServer("code", box.Text)
		end
	end
	onClick(go, redeem)
	box.FocusLost:Connect(function(enter)
		if enter then
			redeem()
		end
	end)
	-- the Discord (Config.Discord): their own code as text you can copy, and Verify once the bot has
	-- it (the owner, from BedWars: "they give you a code and you tell a bot in discord that code to
	-- verify your account"). Players Roblox lets see a Discord link get the invite and the word
	-- Discord; everyone else gets BedWars' wording: the Community link on the game page (Roblox shows
	-- that link only to players allowed it), no Discord named
	local dc = make("TextButton", { Name = "Discord", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 125, 0.5, 0), Size = UDim2.fromOffset(440, 430), BackgroundColor3 = Color3.fromRGB(56, 64, 110), BackgroundTransparency = 0.06, BorderSizePixel = 0, Visible = false, ZIndex = 21 }, m.root)
	dc:SetAttribute("NoNav", true)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, dc)
	make("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.6, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, dc)
	Gui.label(dc, { Text = "Free reward", display = true, weight = Enum.FontWeight.Heavy, TextSize = 34, TextColor3 = Gui.CHALK, Position = UDim2.fromOffset(22, 14), Size = UDim2.new(1, -44, 0, 40), ZIndex = 22 })
	local head = Gui.label(dc, { Text = "", TextSize = 20, weight = Enum.FontWeight.Medium, TextColor3 = Gui.CHALK, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(22, 56), Size = UDim2.new(1, -44, 0, 76), ZIndex = 22 })
	local function copyBox(props)
		local b = make("TextBox", { Text = "", TextEditable = false, ClearTextOnFocus = false, FontFace = Gui.display(), TextSize = 24, TextColor3 = Gui.CHALK, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = Color3.fromRGB(10, 12, 34), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 22 }, dc)
		for k, v in pairs(props) do
			b[k] = v
		end
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
		make("UIPadding", { PaddingLeft = UDim.new(0, 8) }, b)
		b.Focused:Connect(function()
			-- select it all so it's one copy away
			b.SelectionStart = 1
			b.CursorPosition = #b.Text + 1
		end)
		return b
	end
	local linkBox = copyBox({ Text = Config.Discord.Invite, Position = UDim2.fromOffset(22, 136), Size = UDim2.new(1, -44, 0, 44), Visible = false })
	-- your code, big: the one thing to type in the Discord
	local codeBox = copyBox({ Text = "", TextSize = 36, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(22, 136), Size = UDim2.new(1, -44, 0, 58) })
	local steps = Gui.label(dc, { Text = "", TextSize = 18, weight = Enum.FontWeight.Medium, TextColor3 = Gui.CHALK, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.1, Position = UDim2.fromOffset(22, 204), Size = UDim2.new(1, -44, 0, 100), ZIndex = 22 })
	local verify, verifyPlate = Gui.plateButton(dc, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -22, 1, -18), Size = UDim2.fromOffset(200, 58), ZIndex = 22 }, Color3.fromRGB(40, 200, 110), Color3.fromRGB(80, 230, 140))
	verify:SetAttribute("Sound", "UIConfirm")
	Gui.label(verify, { Text = "Verify", display = true, TextSize = 28, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
	onClick(verify, function()
		Net.get("Profile"):FireServer("discordVerify")
	end)
	ui.codes = { modal = m, req = req, box = box, goPlate = goPlate, discord = dc, head = head, codeBox = codeBox, steps = steps, verify = verify, asked = false, linkOk = false }
	task.spawn(function()
		local ok, info = pcall(function()
			return game:GetService("PolicyService"):GetPolicyInfoForPlayerAsync(player)
		end)
		local allowed = false
		if ok and type(info) == "table" and type(info.AllowedExternalLinkReferences) == "table" then
			for _, ref in ipairs(info.AllowedExternalLinkReferences) do
				if ref == "Discord" then
					allowed = true
				end
			end
		end
		allowed = allowed and Config.Discord.Invite ~= ""
		ui.codes.linkOk = allowed
		if allowed then
			dc.BackgroundColor3 = Color3.fromRGB(88, 101, 242)
			linkBox.Visible = true
			codeBox.Position = UDim2.fromOffset(22, 188)
			steps.Position = UDim2.fromOffset(22, 254)
		end
		dc.Visible = true
		Extra.refreshCodes(profile())
	end)
end

function Extra.refreshCodes(prof)
	local C = ui.codes
	Extra.refreshRequirements(C.req, prof)
	Gui.fade(C.goPlate, Extra.meetsRequirements(prof) and 0 or 0.45)
	-- the Discord strip: ask for a code the first time it shows; then the code, or verified
	local d = prof.discord or { code = "", done = false }
	if C.discord.Visible and not d.done and d.code == "" and not C.asked then
		C.asked = true
		Net.get("Profile"):FireServer("discordCode")
	end
	C.verify.Visible = not d.done
	local reward = Economy.describe(Economy.cleanGrant(Config.Discord.Reward))
	local code = d.code ~= "" and d.code or "CODE"
	C.head.Text = (C.linkOk and "Verify in the Volleyball Rush Discord for " or "Verify in the Volleyball Rush community server for ") .. reward .. "."
	if d.done then
		C.codeBox.Text = "Verified"
		C.steps.Text = "You're verified. Thanks for joining! The Community Squad card is in your cards."
	elseif C.linkOk then
		C.codeBox.Text = d.code ~= "" and d.code or "..." -- (just the code, so copying it copies only that)
		C.steps.Text = "1. Join the Discord with the link (copy it)\n2. In the Discord, type /discordverify " .. code .. "\n3. Come back here and click Verify"
	else
		C.codeBox.Text = d.code ~= "" and d.code or "..."
		C.steps.Text = "1. Open the Volleyball Rush game page and join from the Community link\n2. There, type /discordverify " .. code .. "\n3. Come back here and click Verify"
	end
end

-- A Gui.plate tag sized to its words, growing out from the side it's anchored on (the ability card's
-- "Hold Jump on the ground; Q: Bloodlust, 13 s cooldown" ran out of a fixed 170 and over the name;
-- the owner: "overlap"): at least `min` wide, never into `name`'s words (a label to its left in the
-- same card); past that the words shrink to fit.
function Extra.fitTag(plate, label, name, min)
	local h = plate.Size.Y.Offset
	local scale = (h > 0 and label.AbsoluteSize.Y > 0) and label.AbsoluteSize.Y / h or 1
	label.TextScaled = false
	local slant = math.floor(h * Gui.SLANT + 0.5)
	local need = math.ceil(label.TextBounds.X / scale) + 2 * slant + 16
	local card = plate.Parent.AbsoluteSize.X / scale
	local room = card - 18 - (name.Position.X.Offset + name.TextBounds.X / scale) - 14
	local w = math.max(min or 0, math.min(need, room))
	plate.Size = UDim2.fromOffset(w, h)
	label.TextScaled = need > w
end

-- A daily reward's lines for its card: "+150 VP" over "1 lucky spin"; with `mult` (Extra.vpMult)
-- over 1 the VP it pays now: "+300 VP (2x)".
function Extra.rewardLines(g, mult)
	local lines = {}
	if g.VP > 0 then
		local boosted = (mult or 1) > 1
		table.insert(lines, "+" .. Gui.num(boosted and Economy.earnedVP(g.VP, mult) or g.VP) .. " VP" .. (boosted and string.format(" (%gx)", mult) or ""))
	end
	if g.Gold > 0 then
		table.insert(lines, "+" .. Gui.num(g.Gold) .. " Gold")
	end
	if g.Lucky > 0 then
		table.insert(lines, g.Lucky == 1 and "1 lucky spin" or (g.Lucky .. " lucky spins"))
	end
	return table.concat(lines, "\n")
end

-- The daily reward (the owner: "daily rewards for group members only"): the requirements, the
-- week's seven days (claimed, today, next) and Claim.
function Extra.buildDaily()
	local m = modal("Daily", "Daily rewards", 960, 616, true)
	Gui.label(m.panel, { Text = "One a day for members of the group who favorited and liked the game. Miss a day and the week starts over.", TextSize = 16, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(28, 84), Size = UDim2.new(1, -56, 0, 20), ZIndex = 21 })
	local req = Extra.requirements(m.panel, 116)
	local week = make("Frame", { Position = UDim2.fromOffset(26, 292), Size = UDim2.new(1, -52, 0, 150), BackgroundTransparency = 1, ZIndex = 21 }, m.panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, week)
	local cards = {}
	local n = #Config.Daily.Rewards
	for i, r in ipairs(Config.Daily.Rewards) do
		local c = make("Frame", { Size = UDim2.new(1 / n, -10 * (n - 1) / n, 1, 0), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.1, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 21 }, week)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, c)
		local st = make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, c)
		Gui.label(c, { Text = "Day " .. i, display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 10), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		local reward = Gui.label(c, { Text = Extra.rewardLines(Economy.cleanGrant(r)), TextSize = 16, weight = Enum.FontWeight.Medium, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -12, 0, 64), Position = UDim2.fromOffset(6, 48), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		local state = Gui.label(c, { Text = "", display = true, TextSize = 17, TextColor3 = Gui.DIM, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -8), Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		cards[i] = { frame = c, stroke = st, state = state, reward = reward, grant = Economy.cleanGrant(r) }
	end
	local when = Gui.label(m.panel, { Text = "", TextSize = 17, TextColor3 = Gui.SIGNAL_HOT, Position = UDim2.fromOffset(28, 454), Size = UDim2.new(1, -56, 0, 22), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21 })
	local claim, claimPlate = Gui.plateButton(m.panel, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -28), Size = UDim2.fromOffset(340, 64), ZIndex = 22 }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	claim:SetAttribute("Sound", "UIConfirm")
	local claimL = Gui.label(claim, { Text = "Claim", display = true, TextSize = 26, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
	onClick(claim, function()
		Net.get("Profile"):FireServer("daily")
	end)
	ui.daily = { modal = m, req = req, cards = cards, when = when, claimPlate = claimPlate, claimL = claimL }
end

function Extra.refreshDaily(prof)
	local Dy = ui.daily
	Extra.refreshRequirements(Dy.req, prof)
	local d = prof.daily or {}
	local day = d.day or 1
	local left = math.max(0, (d.opensIn or 0) - (os.clock() - Extra.profileAt))
	-- a countdown that ran out since the last profile opens it (the server has the last word)
	local ready = d.ready == true or left <= 0
	local mult = Extra.vpMult() -- (the 2x VP event, boost and passes double a day's VP)
	for i, c in ipairs(Dy.cards) do
		c.reward.Text = Extra.rewardLines(c.grant, mult)
		local claimed = i < day and not d.lapsed
		local today = i == day
		c.state.Text = claimed and "Claimed" or (today and (ready and "Today" or "Next") or "")
		c.state.TextColor3 = today and Gui.SIGNAL or Gui.DIM
		c.stroke.Color = today and Gui.SIGNAL or Gui.HAIRLINE
		c.stroke.Thickness = today and 2 or 1
		c.stroke.Transparency = today and 0 or 0.5
		c.frame.BackgroundTransparency = claimed and 0.5 or 0.1
	end
	Dy.claimL.Text = ready and ("Claim day " .. day) or ("Back in " .. Extra.waitText(left))
	Gui.fade(Dy.claimPlate, (ready and Extra.meetsRequirements(prof)) and 0 or 0.45)
	if d.lapsed then
		Dy.when.Text = "You missed a day, so the week starts over."
	elseif ready then
		Dy.when.Text = ""
	else
		Dy.when.Text = "Your next reward opens in " .. Extra.waitText(left) .. "."
	end
end

-- The playtime rewards window (Config.PlayRewards): the time played today, a bar across the tiers,
-- and a card for each with what it pays and whether it's collected. They pay out on their own
-- (ProfileService.tickPlayTime); this only shows them.
-- This device's UTC offset in seconds (clock hours and minutes, local against UTC, so daylight
-- saving counts). The playtime day turns at the player's own midnight: the server is sent this
-- ("tz") and the window below uses it too.
function Extra.localOffset()
	local now = os.time()
	local lt, ut = os.date("*t", now), os.date("!*t", now)
	local mins = (lt.hour * 60 + lt.min) - (ut.hour * 60 + ut.min)
	if mins > 14 * 60 then
		mins = mins - 1440
	elseif mins < -12 * 60 then
		mins = mins + 1440
	end
	return mins * 60
end

function Extra.buildPlaytime()
	local m = modal("Playtime", "Playtime rewards", 900, 520, true)
	Gui.label(m.panel, { Text = "Just play: each reward pays out by itself the moment you reach it, once a day. Today's time starts over at midnight, your local time.", TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(28, 84), Size = UDim2.new(1, -56, 0, 40), ZIndex = 21 })
	local today = Gui.label(m.panel, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 44, Position = UDim2.fromOffset(28, 132), Size = UDim2.new(1, -56, 0, 52), ZIndex = 21 })
	local track = make("Frame", { Position = UDim2.fromOffset(28, 196), Size = UDim2.new(1, -56, 0, 14), BackgroundColor3 = Gui.NAVY, BorderSizePixel = 0, ZIndex = 21 }, m.panel)
	make("UICorner", { CornerRadius = UDim.new(0, 7) }, track)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, ZIndex = 22 }, track)
	make("UICorner", { CornerRadius = UDim.new(0, 7) }, fill)
	local row = make("Frame", { Position = UDim2.fromOffset(26, 232), Size = UDim2.new(1, -52, 0, 200), BackgroundTransparency = 1, ZIndex = 21 }, m.panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local cards = {}
	local tiers = Config.PlayRewards.Tiers
	local n = #tiers
	for i, t in ipairs(tiers) do
		local c = make("Frame", { Size = UDim2.new(1 / n, -10 * (n - 1) / n, 1, 0), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.1, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 21 }, row)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, c)
		local st = make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, c)
		Gui.label(c, { Text = t.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 28, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 12), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		Gui.label(c, { Text = Extra.rewardLines(Economy.cleanGrant(t.Grant)), TextSize = 18, weight = Enum.FontWeight.Medium, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -12, 0, 90), Position = UDim2.fromOffset(6, 58), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		local state = Gui.label(c, { Text = "", display = true, TextSize = 19, TextColor3 = Gui.DIM, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -12), Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
		cards[i] = { frame = c, stroke = st, state = state, tier = t }
	end
	local nextL = Gui.label(m.panel, { Text = "", TextSize = 18, TextColor3 = Gui.SIGNAL_HOT, Position = UDim2.fromOffset(28, 450), Size = UDim2.new(1, -56, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21 })
	ui.playtime = { modal = m, today = today, fill = fill, cards = cards, next = nextL }
end

function Extra.refreshPlaytime(prof)
	local PT = ui.playtime
	local pt = prof.playToday or {}
	local day = math.floor((os.time() + Extra.localOffset()) / 86400)
	local secs, claimed = 0, {}
	if (pt.day or 0) >= day then
		-- the server's count at the last profile, and the time since (it counts every 15 seconds)
		secs = (pt.secs or 0) + math.max(0, os.clock() - Extra.profileAt)
		claimed = pt.claimed or {}
	end
	secs = math.floor(secs)
	local tiers = Config.PlayRewards.Tiers
	local nextTier, paying = nil, false
	for _, c in ipairs(PT.cards) do
		local need = c.tier.Minutes * 60
		local got = claimed[c.tier.Key] == true
		local ready = not got and secs >= need
		if ready then
			paying = true
		elseif not got and not nextTier then
			nextTier = c.tier
		end
		c.state.Text = got and "Collected" or (ready and "Paying out..." or ("In " .. Extra.clockText(need - secs)))
		c.state.TextColor3 = got and Gui.SIGNAL or Gui.DIM
		c.stroke.Color = got and Gui.SIGNAL or Gui.HAIRLINE
		c.stroke.Thickness = got and 2 or 1
		c.stroke.Transparency = got and 0 or 0.5
		c.frame.BackgroundTransparency = got and 0.5 or 0.1
	end
	PT.today.Text = "Played today: " .. Extra.clockText(secs)
	PT.fill.Size = UDim2.fromScale(math.clamp(secs / (tiers[#tiers].Minutes * 60), 0, 1), 1)
	if paying then
		PT.next.Text = "Your reward is on its way..."
	elseif nextTier then
		PT.next.Text = string.format("Next: %s, in %s.", nextTier.Name, Extra.clockText(nextTier.Minutes * 60 - secs))
	else
		PT.next.Text = "You've collected all of today's rewards. Come back tomorrow!"
	end
end

-- Gifting (the owner: "add a gifting system"): a pack for someone else, by username or picked from
-- the players here. The server looks them up and opens the purchase.
Extra.giftPick = { kind = "VP", index = 1 }

function Extra.buildGift()
	local m = modal("Gift", "Send a gift", 660, 560, true)
	local what = Gui.label(m.panel, { Text = "", display = true, TextSize = 26, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(28, 86), Size = UDim2.new(1, -56, 0, 30), ZIndex = 21 })
	Gui.label(m.panel, { Text = "Who is it for? Their Roblox username, or someone here.", TextSize = 16, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(28, 124), Size = UDim2.new(1, -56, 0, 20), ZIndex = 21 })
	local box = Extra.inputBox(m.panel, { Position = UDim2.fromOffset(26, 152), Size = UDim2.new(1, -52, 0, 52), TextSize = 22 }, "Username")
	local list = make("ScrollingFrame", { Position = UDim2.fromOffset(26, 216), Size = UDim2.new(1, -52, 0, 214), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 21 }, m.panel)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(192, 44), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local nobody = Gui.label(m.panel, { Text = "Nobody else is in this server: type their username.", TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(28, 222), Size = UDim2.new(1, -56, 0, 20), Visible = false, ZIndex = 21 })
	local send = Gui.plateButton(m.panel, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.fromOffset(360, 62), ZIndex = 22 }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	send:SetAttribute("Sound", "UIConfirm")
	local sendL = Gui.label(send, { Text = "Buy as a gift", display = true, TextSize = 25, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
	onClick(send, function()
		local name = string.match(box.Text, "^%s*([%w_]+)%s*$")
		if not name then
			toast("Type their username first.")
			return
		end
		Net.get("Profile"):FireServer("gift", Extra.giftPick.kind, Extra.giftPick.index, name)
		m.hide()
	end)
	ui.gift = { modal = m, what = what, box = box, list = list, nobody = nobody, sendL = sendL }
end

-- Opens the gift window for a pack: kind "VP", "Gold" or "Lucky", and its index.
function MenuController.openGift(kind, index)
	local entry = Economy.pack(kind, index)
	if not entry then
		return
	end
	Extra.giftPick.kind, Extra.giftPick.index = kind, index
	local G = ui.gift
	G.what.Text = string.format("%s: %s", entry.pack.Name, Economy.describe(Economy.giftGrant(entry)))
	local price = (packPrices[kind] and packPrices[kind][index]) or tonumber(entry.pack.Price)
	if entry.id == 0 then
		G.sendL.Text = profile().studio and "Send (free in Studio)" or "Soon"
	else
		G.sendL.Text = price and string.format("Buy as a gift   R$ %d", price) or "Buy as a gift"
	end
	G.box.Text = ""
	for _, c in ipairs(G.list:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
	local others = 0
	for i, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			others = others + 1
			local b = hairButton(G.list, { LayoutOrder = i, ZIndex = 22 }, plr.DisplayName, 18)
			onClick(b, function()
				G.box.Text = plr.Name
			end)
		end
	end
	G.nobody.Visible = others == 0
	G.modal.root.Visible = true
end

-- The sound cropper (the owner: "on custom audios, allow an audio cropper"): which part of a
-- Custom sound effects slot's sound plays. The whole sound on top (drag on it to move the part),
-- a close-up under it with the part in yellow (drag its middle to move it, its ends to trim it),
-- nudge buttons for a controller, then Play, Reset and Save (Profile "perkCrop", SoundCrop).
Extra.crop = { full = 0, s = 0, e = 0, a = 0, b = 0, max = 2, min = 0.2, token = 0 }

function Extra.buildCrop()
	local E = Extra.crop
	local m = modal("Crop", "Crop sound", 860, 580, true)
	local what = Gui.label(m.panel, { Text = "", display = true, TextSize = 26, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(28, 86), Size = UDim2.new(1, -56, 0, 30), ZIndex = 21 })
	local hint = Gui.label(m.panel, { Text = "", TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(28, 120), Size = UDim2.new(1, -56, 0, 40), ZIndex = 21 })
	-- a caption over a bar, with a note on its right
	local function caption(y, t)
		Gui.label(m.panel, { Text = t, display = true, TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(28, y), Size = UDim2.fromOffset(300, 18), ZIndex = 21 })
		return Gui.label(m.panel, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, y), Size = UDim2.fromOffset(300, 18), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 21 })
	end
	-- a timeline: the part that plays in yellow, and the playhead while it previews
	local function bar(y, h)
		local b = make("TextButton", { Position = UDim2.fromOffset(28, y), Size = UDim2.new(1, -56, 0, h), BackgroundColor3 = Color3.fromRGB(6, 8, 16), BackgroundTransparency = 0.1, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true, ZIndex = 22 }, m.panel)
		b:SetAttribute("NoNav", true)
		make("UIStroke", { Color = Gui.HAIRLINE, Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local part = make("Frame", { BackgroundColor3 = Gui.SIGNAL, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 23 }, b)
		local head = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Gui.CHALK, BorderSizePixel = 0, Size = UDim2.new(0, 2, 1, 0), Visible = false, ZIndex = 26 }, b)
		return b, part, head
	end
	local fullL = caption(170, "WHOLE SOUND")
	local over, overPart, overHead = bar(192, 34)
	local overView = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(0, 1), ZIndex = 24 }, over)
	make("UIStroke", { Color = Gui.CHALK, Thickness = 1, Transparency = 0.35, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, overView)
	local viewL = caption(244, "CLOSE UP")
	local detail, part, head = bar(266, 92)
	local handles = {}
	for i = 1, 2 do
		local h = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, Size = UDim2.new(0, 8, 1, 0), ZIndex = 24 }, detail)
		make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Gui.LINE, BorderSizePixel = 0, Size = UDim2.new(0, 2, 0, 26), ZIndex = 25 }, h)
		handles[i] = h
	end
	local ticks = {}
	for i = 1, 30 do
		local line = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = Gui.DIM, BackgroundTransparency = 0.4, BorderSizePixel = 0, Visible = false, ZIndex = 23 }, detail)
		local label = Gui.label(detail, { Text = "", TextSize = 13, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(60, 16), Visible = false, ZIndex = 23 })
		ticks[i] = { line = line, label = label }
	end
	local status = Gui.label(m.panel, { Text = "", TextSize = 18, TextColor3 = Gui.SIGNAL_HOT, TextWrapped = true, Position = UDim2.fromOffset(28, 266), Size = UDim2.new(1, -56, 0, 92), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 27 })

	local function draw()
		local ready = E.full > 0
		part.Visible, overPart.Visible, overView.Visible = ready, ready, ready
		handles[1].Visible, handles[2].Visible = ready, ready
		if not ready then
			for _, tk in ipairs(ticks) do
				tk.line.Visible, tk.label.Visible = false, false
			end
			fullL.Text, viewL.Text, E.startV.Text, E.endV.Text, E.lenL.Text = "", "", "-", "-", ""
			return
		end
		local a, b = E.a, E.b
		local function fx(t)
			return math.clamp((t - a) / math.max(b - a, 0.001), 0, 1)
		end
		part.Position = UDim2.fromScale(fx(E.s), 0)
		part.Size = UDim2.fromScale(fx(E.e) - fx(E.s), 1)
		handles[1].Position = UDim2.fromScale(fx(E.s), 0)
		handles[2].Position = UDim2.fromScale(fx(E.e), 0)
		overPart.Position = UDim2.fromScale(E.s / E.full, 0)
		overPart.Size = UDim2.new((E.e - E.s) / E.full, 2, 1, 0) -- at least 2 px on a long sound
		overView.Position = UDim2.fromScale(a / E.full, 0)
		overView.Size = UDim2.fromScale((b - a) / E.full, 1)
		-- a tick every half second (every second on a long close-up), the whole seconds labelled
		local step = (b - a) <= 8 and 0.5 or 1
		local n = 0
		local t = math.ceil(a / step - 0.000001) * step
		while t <= b + 0.000001 and n < #ticks do
			n = n + 1
			local whole = math.abs(t - math.floor(t + 0.5)) < 0.000001
			local tk = ticks[n]
			tk.line.Visible = true
			tk.line.Position = UDim2.new(fx(t), 0, 1, 0)
			tk.line.Size = UDim2.fromOffset(1, whole and 18 or 9)
			tk.label.Visible = whole
			tk.label.Text = string.format("%d s", math.floor(t + 0.5))
			tk.label.Position = UDim2.new(fx(t), 4, 0, 4)
			t = t + step
		end
		for i = n + 1, #ticks do
			ticks[i].line.Visible, ticks[i].label.Visible = false, false
		end
		fullL.Text = string.format("%.1f s long", E.full)
		viewL.Text = string.format("%.1f s to %.1f s", a, b)
		E.startV.Text = string.format("%.2f s", E.s)
		E.endV.Text = string.format("%.2f s", E.e)
		E.lenL.Text = string.format("Plays %.2f s (up to %g s)", E.e - E.s, E.max)
	end
	-- the close-up follows the part when it leaves it (span: three times the longest part)
	local function recenter()
		local span = math.min(E.full, E.max * 3)
		if math.abs((E.b - E.a) - span) > 0.000001 or E.s < E.a or E.e > E.b then
			E.a = math.clamp((E.s + E.e) / 2 - span / 2, 0, E.full - span)
			E.b = E.a + span
		end
	end
	local function timeAt(b, x, t0, t1)
		return t0 + math.clamp((x - b.AbsolutePosition.X) / math.max(1, b.AbsoluteSize.X), 0, 1) * (t1 - t0)
	end
	local function apply(x)
		local d = E.drag
		local L = E.e - E.s
		if d.mode == "over" then
			E.s = math.clamp(timeAt(over, x, 0, E.full) - L / 2, 0, E.full - L)
			E.e = E.s + L
			recenter()
		else
			local t = timeAt(detail, x, E.a, E.b)
			if d.mode == "start" then
				E.s = math.clamp(t, math.max(0, E.e - E.max), E.e - E.min)
			elseif d.mode == "end" then
				E.e = math.clamp(t, E.s + E.min, math.min(E.full, E.s + E.max))
			else
				E.s = math.clamp(t - d.off, 0, E.full - L)
				E.e = E.s + L
			end
		end
		draw()
	end
	local function pressed(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	over.InputBegan:Connect(function(input)
		if E.full > 0 and pressed(input) then
			E.drag = { mode = "over" }
			apply(input.Position.X)
		end
	end)
	detail.InputBegan:Connect(function(input)
		if E.full <= 0 or not pressed(input) then
			return
		end
		local x = input.Position.X
		local function hx(t)
			return detail.AbsolutePosition.X + (t - E.a) / (E.b - E.a) * detail.AbsoluteSize.X
		end
		local ds, de = math.abs(x - hx(E.s)), math.abs(x - hx(E.e))
		local t = timeAt(detail, x, E.a, E.b)
		if math.min(ds, de) <= 16 then
			E.drag = { mode = ds < de and "start" or "end" }
		elseif t > E.s and t < E.e then
			E.drag = { mode = "move", off = t - E.s }
		else
			E.drag = { mode = "move", off = (E.e - E.s) / 2 } -- a click beside it brings it there
		end
		apply(x)
	end)
	UserInputService.InputChanged:Connect(function(input)
		if E.drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			apply(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if E.drag and pressed(input) then
			E.drag = nil
			recenter()
			draw()
		end
	end)

	-- the nudge buttons: the start or the end a step at a time (a controller's way to crop)
	local function nudge(which, d)
		if E.full <= 0 then
			return
		end
		if which == "s" then
			E.s = math.clamp(E.s + d, math.max(0, E.e - E.max), E.e - E.min)
		else
			E.e = math.clamp(E.e + d, E.s + E.min, math.min(E.full, E.s + E.max))
		end
		recenter()
		draw()
	end
	local function nudger(x, name, which)
		Gui.label(m.panel, { Text = name, display = true, TextSize = 20, Position = UDim2.fromOffset(x, 374), Size = UDim2.fromOffset(60, 40), ZIndex = 21 })
		local minus = hairButton(m.panel, { Position = UDim2.fromOffset(x + 62, 374), Size = UDim2.fromOffset(44, 40), ZIndex = 22 }, "-", 22)
		local value = Gui.label(m.panel, { Text = "", display = true, TextSize = 20, Position = UDim2.fromOffset(x + 108, 374), Size = UDim2.fromOffset(92, 40), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21 })
		local plus = hairButton(m.panel, { Position = UDim2.fromOffset(x + 202, 374), Size = UDim2.fromOffset(44, 40), ZIndex = 22 }, "+", 22)
		minus:SetAttribute("Sound", "UITick")
		plus:SetAttribute("Sound", "UITick")
		onClick(minus, function()
			nudge(which, -Config.Perks.CropStep)
		end)
		onClick(plus, function()
			nudge(which, Config.Perks.CropStep)
		end)
		return value
	end
	E.startV = nudger(28, "Start", "s")
	E.endV = nudger(304, "End", "e")
	E.lenL = Gui.label(m.panel, { Text = "", TextSize = 16, TextColor3 = Gui.DIM, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 374), Size = UDim2.fromOffset(250, 40), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 21 })

	-- Play previews the part with a playhead; Reset goes back to the front of the sound
	local function stopPreview()
		local s = E.preview
		E.preview = nil
		if s and s.Parent then
			s:Destroy()
		end
		head.Visible, overHead.Visible = false, false
	end
	local play = hairButton(m.panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -26), Size = UDim2.fromOffset(150, 60), ZIndex = 22 }, "Play", 22)
	local reset = hairButton(m.panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 190, 1, -26), Size = UDim2.fromOffset(150, 60), ZIndex = 22 }, "Reset", 22)
	local save = Gui.plateButton(m.panel, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -26), Size = UDim2.fromOffset(280, 62), ZIndex = 22 }, Gui.SIGNAL, Gui.SIGNAL_HOT)
	save:SetAttribute("Sound", "UIConfirm")
	Gui.label(save, { Text = "Save", display = true, TextSize = 25, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
	onClick(play, function()
		if E.full <= 0 or not mods.AudioController then
			return
		end
		stopPreview()
		local s = mods.AudioController.playId(E.id, { start = E.s, seconds = E.e - E.s })
		E.preview = s
		if not s then
			return
		end
		task.spawn(function()
			while E.preview == s and s.Parent do
				local t = s.TimePosition
				head.Visible = t >= E.a and t <= E.b
				head.Position = UDim2.fromScale((t - E.a) / math.max(E.b - E.a, 0.001), 0)
				overHead.Visible = true
				overHead.Position = UDim2.fromScale(t / E.full, 0)
				task.wait()
			end
			if E.preview == s then
				stopPreview()
			end
		end)
	end)
	onClick(reset, function()
		if E.full > 0 then
			E.s, E.e = 0, math.min(E.full, E.max)
			recenter()
			draw()
		end
	end)
	onClick(save, function()
		if E.full > 0 then
			Net.get("Profile"):FireServer("perkCrop", E.slotKey, { s = E.s, l = E.e - E.s })
			m.hide()
		end
	end)
	m.root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not m.root.Visible then
			stopPreview()
			E.drag = nil
			E.token = E.token + 1 -- a load still running is dropped
		end
	end)

	-- the sound's length: a silent copy loads it (an id that isn't shared with the game never does)
	local function load(id)
		E.token = E.token + 1
		local token = E.token
		E.full = 0
		status.Text = "Loading the sound..."
		draw()
		task.spawn(function()
			local probe = make("Sound", { SoundId = "rbxassetid://" .. id, Volume = 0 }, game:GetService("SoundService"))
			local t0 = os.clock()
			while not probe.IsLoaded and os.clock() - t0 < 8 and E.token == token do
				task.wait(0.1)
			end
			local len = probe.TimeLength
			probe:Destroy()
			if E.token ~= token then
				return
			end
			if len <= 0 then
				status.Text = "That sound wouldn't load. If it's your own upload, share it with Volleyball Rush on its Creator Hub page."
				return
			end
			status.Text = ""
			E.full = len
			E.min = math.min(Config.Perks.CropMin, len)
			local c = E.saved
			E.s = c and math.clamp(c.s, 0, len - E.min) or 0
			E.e = math.clamp(c and c.s + c.l or E.max, E.s + E.min, math.min(len, E.s + E.max))
			E.a, E.b = 0, 0
			recenter()
			draw()
		end)
	end
	ui.crop = { modal = m, what = what, hint = hint, draw = draw, load = load }
	draw()
end

-- Opens the cropper on one sound slot (a Config.Perks slot), its saved id and crop.
function MenuController.openCrop(slot, id, crop)
	local C = ui.crop
	local E = Extra.crop
	E.slotKey, E.id, E.saved = slot.Key, id, crop
	E.max = Extra.SoundCrop.max(slot.Key)
	C.what.Text = string.format("%s: sound %s", slot.Name, id)
	C.hint.Text = string.format("Pick the part that plays when %s, up to %g s of it. Drag the yellow part to move it, or its ends to trim it.", slot.Verb or "you score", E.max)
	C.modal.root.Visible = true
	C.load(id)
end

-- The admin panel (developers): the events' length, 2x VP and 2x Gold, the announcement, and a
-- player's gift. AdminService answers every request with a line and the running events.
Extra.adminMinutes = Config.Admin.Durations[1]
Extra.adminChars = {} -- the characters picked to give
Extra.adminItems = {} -- the cosmetics picked to give ("Kind:Key" -> true)
Extra.adminTab = "Char" -- the grid shows characters ("Char") or one cosmetic kind

------------------------------------------------------------------------------------------
-- Tournaments (Config.Tournament, the shared Cups module): the four cups running now, each a
-- card like Bloons TD 6's: its name in its colour, the mode, the modifiers, the prize, the time
-- left and the entry. Enter pays and starts round 1 (LobbyService.enterCup).
------------------------------------------------------------------------------------------
Extra.Cups = require(Shared.Cups)

function Extra.buildCups()
	local T = Config.Tournament
	local W, GAP = 268, 14
	local m = modal("Cups", "Tournaments", 4 * W + 3 * GAP + 52, 660, true)
	Gui.label(m.panel, { Text = "Three rounds against bot teams that get stronger. Lose and you're out. Win all three for the prize.", TextSize = 17, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(28, 82), Size = UDim2.new(1, -56, 0, 22), ZIndex = 22 })
	local cards = {}
	for i = 1, #T.Cups do
		local card = make("Frame", { Position = UDim2.fromOffset(26 + (i - 1) * (W + GAP), 118), Size = UDim2.fromOffset(W, 520), BackgroundColor3 = Gui.NAVY, BorderSizePixel = 0, ZIndex = 22 }, m.panel)
		Gui.corner(card, 10)
		local stroke = make("UIStroke", { Thickness = 2, Transparency = 0.1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
		local head = make("Frame", { Size = UDim2.new(1, 0, 0, 70), BorderSizePixel = 0, ZIndex = 23 }, card)
		Gui.corner(head, 10)
		local name = Gui.label(head, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, TextColor3 = Color3.new(0.05, 0.05, 0.1), Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 6), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24 })
		local mode = Gui.label(head, { Text = "", display = true, TextSize = 18, TextColor3 = Color3.new(0.05, 0.05, 0.1), Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 44), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24 })
		Gui.label(card, { Text = "PRIZE", display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 82), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
		local prize = Gui.label(card, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, TextColor3 = Gui.SIGNAL, Size = UDim2.new(1, -20, 0, 60), Position = UDim2.fromOffset(10, 108), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
		local consolation = Gui.label(card, { Text = "", TextSize = 14, TextColor3 = Gui.DIM, Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 168), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
		local mods = Gui.label(card, { Text = "", RichText = true, TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -28, 0, 150), Position = UDim2.fromOffset(14, 198), ZIndex = 23 })
		local bots = Gui.label(card, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, TextWrapped = true, Size = UDim2.new(1, -28, 0, 36), Position = UDim2.fromOffset(14, 352), ZIndex = 23 })
		local left = Gui.label(card, { Text = "", TextSize = 16, TextColor3 = Gui.SIGNAL_HOT, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 396), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23 })
		local enter, enterL = actionPlate(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.new(1, -32, 0, 64) }, "Enter", 22)
		local entry = { head = head, stroke = stroke, name = name, mode = mode, prize = prize, consolation = consolation, mods = mods, bots = bots, left = left, enter = enter, enterL = enterL }
		-- a second press to enter: the entry is non-refundable (the owner, 2026-10-17: "just make it say
		-- non-refundable and a confirm entrance")
		onClick(enter, function()
			if not entry.key then
				return
			end
			if entry.armedAt and os.clock() - entry.armedAt < 4 then
				entry.armedAt = nil
				Net.get("Lobby"):FireServer("cup", entry.key)
				ui.cups.modal.root.Visible = false
			else
				entry.armedAt = os.clock()
				Extra.refreshCups()
				task.delay(4.05, function()
					if ui.cups.modal.root.Visible then
						Extra.refreshCups()
					end
				end)
			end
		end)
		cards[i] = entry
	end
	ui.cups = { modal = m, cards = cards }
end

function Extra.refreshCups()
	local T = Config.Tournament
	local now = workspace:GetServerTimeNow()
	for i, run in ipairs(Extra.Cups.current(now)) do
		local e = ui.cups.cards[i]
		local c = run.cup
		e.key = run.key
		e.head.BackgroundColor3 = c.Color
		e.stroke.Color = c.Color
		e.name.Text = string.upper(c.Name)
		e.mode.Text = string.format("%dv%d  ·  %d rounds", run.mode, run.mode, T.Rounds)
		e.prize.Text = string.format("%s VP\n%s Gold", Gui.num(c.PrizeVP), Gui.num(c.PrizeGold))
		e.consolation.Text = string.format("Out in the final: %d VP  ·  entry non-refundable", c.Consolation)
		local lines = {}
		for _, k in ipairs(run.mods) do
			local mod = Extra.Cups.modifier(k)
			table.insert(lines, string.format('<font color="#FFD35A"><b>%s</b></font>\n%s', mod.Name, mod.Blurb))
		end
		e.mods.Text = table.concat(lines, "\n\n")
		e.bots.Text = "Bots: " .. table.concat(c.Bots, ", then ")
		e.left.Text = "Time left: " .. Extra.clockText(run.endsAt - now)
		local armed = e.armedAt and os.clock() - e.armedAt < 4
		e.enterL.Text = armed and string.format("Confirm: %d VP, non-refundable", c.Entry) or string.format("Enter  ·  %d VP", c.Entry)
		e.enterL.TextSize = armed and 17 or 22
	end
end

function Extra.openCups()
	Extra.refreshCups()
	ui.cups.modal.root.Visible = true
end

-- The admin whitelist (the owner, 2026-10-16: "add a whitelist to the admin panel that only i can
-- access"), over the admin panel, for the game's owner alone: the players they let into the panel.
-- Add by username or user id; Remove (pressed twice) takes them off.
function Extra.buildAdminList(m)
	Extra.adminGifts = Extra.adminGifts or {}
	local wl = make("TextButton", { Position = UDim2.fromOffset(16, 84), Size = UDim2.new(1, -32, 1, -160), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 60 }, m.panel)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, wl)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, wl)
	Gui.label(wl, { Text = "Admins", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, Position = UDim2.fromOffset(28, 18), Size = UDim2.new(1, -56, 0, 36) })
	Gui.plate(wl, { Size = UDim2.fromOffset(46, 5), Position = UDim2.fromOffset(30, 56) }, Gui.SIGNAL)
	Gui.label(wl, { Text = "The players you let into this panel. They can use all of it but this list, which only you see.", TextSize = 16, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(28, 70), Size = UDim2.new(1, -56, 0, 22) })
	local box = Extra.inputBox(wl, { Position = UDim2.fromOffset(28, 106), Size = UDim2.new(1, -268, 0, 48) }, "Username or user id")
	local add = actionPlate(wl, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 106), Size = UDim2.fromOffset(212, 48) }, "Add admin", 20)
	onClick(add, function()
		if string.match(box.Text, "%S") then
			Net.get("Admin"):FireServer("adminAdd", box.Text)
		end
	end)
	local list = make("ScrollingFrame", { Position = UDim2.fromOffset(28, 170), Size = UDim2.new(1, -56, 1, -250), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, wl)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local back = hairButton(wl, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -18), Size = UDim2.fromOffset(160, 48) }, "Back", 18)
	onClick(back, function()
		wl.Visible = false
	end)
	-- the gift tracker (the owner, 2026-10-31: "add gift tracker next to admin names"): beside each
	-- name, how many gifts they've sent from the panel and what in all; Gifts opens their latest
	-- (AdminService's log, read as this list opens)
	local function ago(at)
		local s = math.max(0, workspace:GetServerTimeNow() - (at or 0))
		if s < 60 then
			return "just now"
		elseif s < 3600 then
			return math.floor(s / 60) .. "m ago"
		elseif s < 86400 then
			return math.floor(s / 3600) .. "h ago"
		end
		return math.floor(s / 86400) .. "d ago"
	end
	local function giftSummary(g)
		if not g or g.c == 0 then
			return '<font color="#9aa3b5">No gifts sent yet</font>'
		end
		local bits = {}
		for _, f in ipairs({ { "VP", "VP" }, { "Gold", "Gold" }, { "Lucky", "spins" }, { "Cur", "event currency" } }) do
			local v = g.tot and g.tot[f[1]] or 0
			if v > 0 then
				table.insert(bits, Gui.num(v) .. " " .. f[2])
			end
		end
		return string.format('<b>%d gift%s</b>  ·  last %s\n<font color="#9aa3b5">%s</font>', g.c, g.c == 1 and "" or "s", ago(g.t), #bits > 0 and table.concat(bits, "  ·  ") or "items only")
	end
	-- one admin's latest gifts, over the list (above the add box and its button: ZIndex 22, Sibling)
	local detail = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 50 }, wl)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, detail)
	local dTitle = Gui.label(detail, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 30, Position = UDim2.fromOffset(28, 18), Size = UDim2.new(1, -56, 0, 36), ZIndex = 6 })
	Gui.plate(detail, { Size = UDim2.fromOffset(46, 5), Position = UDim2.fromOffset(30, 56), ZIndex = 6 }, Gui.SIGNAL)
	local dSum = Gui.label(detail, { Text = "", RichText = true, TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(28, 70), Size = UDim2.new(1, -56, 0, 44), ZIndex = 6 })
	local dList = make("ScrollingFrame", { Position = UDim2.fromOffset(28, 122), Size = UDim2.new(1, -56, 1, -200), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 6 }, detail)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, dList)
	local dBack = hairButton(detail, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -18), Size = UDim2.fromOffset(160, 48), ZIndex = 6 }, "Back", 18)
	onClick(dBack, function()
		detail.Visible = false
	end)
	local function showGifts(name, g)
		for _, c in ipairs(dList:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		dTitle.Text = name .. "'s gifts"
		dSum.Text = giftSummary(g)
		local entries = g and g.list or {}
		if #entries == 0 then
			Gui.label(dList, { Text = "Nothing sent from the panel yet.", TextSize = 17, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 0, ZIndex = 7 })
		end
		for i, e in ipairs(entries) do
			local r = make("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 7 }, dList)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
			make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, r)
			Gui.label(r, { Text = string.format('<b>To %s</b>  <font color="#9aa3b5">%s</font>\n%s', e.to, ago(e.t), e.w), RichText = true, TextSize = 16, TextWrapped = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 8 })
		end
		detail.Visible = true
	end
	-- one row: the name, its gift tracker, Gifts, and (on the list) Remove
	local function giftRow(row, order, removable)
		local g = Extra.adminGifts[tostring(row.id)]
		local r = make("Frame", { Size = UDim2.new(1, -8, 0, 56), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, LayoutOrder = order }, list)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		Gui.label(r, { Text = string.format('%s  <font color="#9aa3b5">%s</font>', tostring(row.name), tostring(row.id)), RichText = true, display = true, TextSize = 19, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(300, 56) })
		Gui.label(r, { Text = giftSummary(g), RichText = true, TextSize = 15, TextWrapped = true, Position = UDim2.fromOffset(326, 0), Size = UDim2.new(1, -652, 1, 0) })
		local gb = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, removable and -166 or -8, 0.5, 0), Size = UDim2.fromOffset(150, 38) }, "Gifts", 17)
		onClick(gb, function()
			showGifts(tostring(row.name), g)
		end)
		return r
	end
	function Extra.showAdmins(admins)
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		if #admins == 0 then
			Gui.label(list, { Text = "Nobody yet: the panel is yours alone.", TextSize = 17, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 0 })
		end
		local listed = {}
		for i, row in ipairs(admins) do
			listed[tostring(row.id)] = true
			local r = giftRow(row, i, true)
			local rm, rmL = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(150, 38) }, "Remove", 17)
			onClick(rm, function()
				if Extra.adminRmArmed == row.id and os.clock() - (Extra.adminRmAt or 0) < 4 then
					Extra.adminRmArmed = nil
					Net.get("Admin"):FireServer("adminRemove", tostring(row.id))
				else
					Extra.adminRmArmed, Extra.adminRmAt = row.id, os.clock()
					rmL.Text = "Sure? Again"
					task.delay(4, function()
						if rmL.Parent and Extra.adminRmArmed == row.id and os.clock() - (Extra.adminRmAt or 0) >= 4 then
							Extra.adminRmArmed = nil
							rmL.Text = "Remove"
						end
					end)
				end
			end)
		end
		-- who else has given from the panel: you, the developers, admins taken off the list
		local others = {}
		for id, g in pairs(Extra.adminGifts) do
			if not listed[id] then
				table.insert(others, { id = tonumber(id), name = g.n, t = g.t })
			end
		end
		table.sort(others, function(a, b)
			return (a.t or 0) > (b.t or 0)
		end)
		if #others > 0 then
			Gui.label(list, { Text = "Also gave (not on the list)", display = true, TextSize = 17, TextColor3 = Gui.DIM, Size = UDim2.new(1, 0, 0, 34), TextYAlignment = Enum.TextYAlignment.Bottom, LayoutOrder = 1000 })
		end
		for i, row in ipairs(others) do
			giftRow(row, 1000 + i, false)
		end
	end
	Extra.showAdmins({})
	return wl
end

function Extra.buildAdmin()
	local m = modal("Admin", "Admin panel", 1080, 780, true)
	local function heading(parent, t, y)
		Gui.label(parent, { Text = t, display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 30), ZIndex = 22 })
		Gui.plate(parent, { Size = UDim2.fromOffset(46, 5), Position = UDim2.fromOffset(2, y + 32), ZIndex = 22 }, Gui.SIGNAL)
	end
	-- left: the events in every server, then the announcement
	local left = make("Frame", { Position = UDim2.fromOffset(28, 92), Size = UDim2.fromOffset(480, 600), BackgroundTransparency = 1, ZIndex = 21 }, m.panel)
	heading(left, "Events in every server", 0)
	local items = {}
	for _, mins in ipairs(Config.Admin.Durations) do
		table.insert(items, { key = mins, text = mins .. " min" })
	end
	local _, setLen = segmented(left, items, { Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 46), ZIndex = 22 }, function(key)
		Extra.adminMinutes = key
		MenuController.refresh()
	end)
	local evRows = {}
	Extra.adminMuls = Extra.adminMuls or {}
	for i, kind in ipairs(Config.Admin.Events) do
		local r = make("Frame", { Position = UDim2.fromOffset(0, 106 + (i - 1) * 58), Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.95, BorderSizePixel = 0, ZIndex = 22 }, left)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, r)
		-- its strength (the owner, 2026-10-16: "Add 4x 6x 8x and 16x luck to admin panel", then
		-- 2026-10-30: "make gold and vp gain also go up to 16x same as the luck"): a press steps 2x,
		-- 4x, 6x, 8x, 16x
		Extra.adminMuls[kind] = Extra.adminMuls[kind] or Config.Admin.Multiplier
		local mulB, mulL = hairButton(r, { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(104, 40), ZIndex = 23 }, Extra.adminMuls[kind] .. "x " .. Economy.eventLabel(kind), 18)
		onClick(mulB, function()
			local list = kind == "Luck" and Config.Admin.LuckMuls or Config.Admin.EventMuls -- (Luck: up to 128x)
			local at = table.find(list, Extra.adminMuls[kind]) or 1
			Extra.adminMuls[kind] = list[at % #list + 1]
			mulL.Text = Extra.adminMuls[kind] .. "x " .. Economy.eventLabel(kind)
		end)
		local status = Gui.label(r, { Text = "", TextSize = 16, weight = Enum.FontWeight.Medium, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(122, 0), Size = UDim2.fromOffset(150, 52), ZIndex = 23 })
		local start, startL = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -96, 0.5, 0), Size = UDim2.fromOffset(108, 40), ZIndex = 23 }, "Start", 18)
		local stop = hairButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(80, 40), ZIndex = 23 }, "Stop", 18)
		onClick(start, function()
			Net.get("Admin"):FireServer("event", kind, Extra.adminMinutes, Extra.adminMuls[kind])
		end)
		onClick(stop, function()
			Net.get("Admin"):FireServer("stop", kind)
		end)
		evRows[kind] = { status = status, startL = startL, stop = stop }
	end
	heading(left, "Announcement", 342)
	local ann = Extra.inputBox(left, { Position = UDim2.fromOffset(0, 388), Size = UDim2.new(1, 0, 0, 100), TextWrapped = true, MultiLine = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 18 }, "Shown to every player in every server")
	local annCount = Gui.label(left, { Text = "0 / " .. Config.Admin.AnnounceMax, TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(0, 498), Size = UDim2.fromOffset(200, 18), ZIndex = 22 })
	ann:GetPropertyChangedSignal("Text"):Connect(function()
		if #ann.Text > Config.Admin.AnnounceMax then
			ann.Text = string.sub(ann.Text, 1, Config.Admin.AnnounceMax)
		end
		annCount.Text = #ann.Text .. " / " .. Config.Admin.AnnounceMax
	end)
	local send = actionPlate(left, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 496), Size = UDim2.fromOffset(240, 48) }, "Send to everyone", 20)
	onClick(send, function()
		if string.match(ann.Text, "%S") then
			Net.get("Admin"):FireServer("announce", ann.Text)
		end
	end)
	-- testing lobbies across servers: you alone into a new server, whoever's with you stays here
	local newServer, newServerL = hairButton(left, { Position = UDim2.fromOffset(0, 556), Size = UDim2.fromOffset(480, 44), ZIndex = 22 }, "New server: test lobbies across servers", 17)
	onClick(newServer, function()
		Net.get("Admin"):FireServer("server")
	end)
	-- the whitelist (the game's owner alone): who else may use this panel (Extra.buildAdminList)
	local adminsBtn = hairButton(left, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 556), Size = UDim2.fromOffset(150, 44), Visible = false, ZIndex = 22 }, "Admins", 17)
	local adminList = Extra.buildAdminList(m)
	onClick(adminsBtn, function()
		adminList.Visible = true
		Net.get("Admin"):FireServer("admins")
	end)
	-- right: give a player VP, Gold, lucky spins and characters
	local right = make("Frame", { Position = UDim2.fromOffset(544, 92), Size = UDim2.fromOffset(508, 600), BackgroundTransparency = 1, ZIndex = 21 }, m.panel)
	heading(right, "Give a player", 0)
	local user = Extra.inputBox(right, { Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 46) }, "Username")
	local amounts = {}
	-- (Cur: the running event's currency, Config.EventCurrency.Active: Candy for Halloween)
	local _, curRow = Economy.activeCurrency()
	for i, def in ipairs({ { "VP", "VP" }, { "Gold", "Gold" }, { "Lucky", "Lucky spins" }, { "Cur", curRow.Name } }) do
		local x = (i - 1) * 129
		Gui.label(right, { Text = def[2], TextSize = 14, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(x, 104), Size = UDim2.fromOffset(121, 16), ZIndex = 22 })
		amounts[def[1]] = Extra.inputBox(right, { Position = UDim2.fromOffset(x, 122), Size = UDim2.fromOffset(121, 44) }, "0")
	end
	-- the grid's tab: Characters, or a cosmetic kind, picked from a dropdown (the owner: "instead of
	-- a clickthrough make it a dropdown menu")
	local tabBtn, tabL = hairButton(right, { Position = UDim2.fromOffset(0, 168), Size = UDim2.fromOffset(240, 28), ZIndex = 23 }, "", 15)
	local tabDrop = make("Frame", { Position = UDim2.fromOffset(0, 198), Size = UDim2.fromOffset(240, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, Visible = false, ZIndex = 40 }, right)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tabDrop)
	make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, tabDrop)
	local tabOptions = { { "Char", "Characters" }, { "Frag", "Breakthrough fragments" }, { "Skin", "Halloween skins" }, { "Pass", "Game passes, Winter Pass" } }
	for _, k in ipairs(Config.Cosmetics.Kinds) do
		table.insert(tabOptions, { k, "Cosmetics: " .. k })
	end
	for i, opt in ipairs(tabOptions) do
		local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.3, BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = i, ZIndex = 41 }, tabDrop)
		Gui.label(b, { Text = opt[2], display = true, TextSize = 16, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), ZIndex = 42 })
		b:SetAttribute("Sound", "UISelect")
		onClick(b, function()
			Extra.adminTab = opt[1]
			Extra.adminCosKind = nil -- (the cosmetics grid is rebuilt for the new kind)
			tabDrop.Visible = false
			MenuController.refresh()
		end)
	end
	onClick(tabBtn, function()
		tabDrop.Visible = not tabDrop.Visible
		if Extra.adminCardDrop then
			Extra.adminCardDrop.Visible = false
		end
	end)
	-- player cards that are only given (Grant: Content Creator, Almighty...), from a dropdown (the
	-- owner: "make the card menu dropdown aswell")
	local creatorBtn, creatorL = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 168), Size = UDim2.fromOffset(250, 28), ZIndex = 23 }, "", 15)
	local cardDrop = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 198), Size = UDim2.fromOffset(250, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, Visible = false, ZIndex = 40 }, right)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, cardDrop)
	make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, cardDrop)
	local cardOptions = { { false, "No card" } }
	for _, c in ipairs(Config.Cards.List) do
		if c.Grant then
			table.insert(cardOptions, { c.Key, c.Name })
		end
	end
	for i, opt in ipairs(cardOptions) do
		local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.3, BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = i, ZIndex = 41 }, cardDrop)
		Gui.label(b, { Text = opt[2], display = true, TextSize = 16, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), ZIndex = 42 })
		b:SetAttribute("Sound", "UISelect")
		onClick(b, function()
			Extra.adminCard = opt[1] or nil
			cardDrop.Visible = false
			Extra.adminOwners = nil
			if Extra.adminCard then
				Net.get("Admin"):FireServer("cardOwners", Extra.adminCard) -- who has it (shown below)
			end
			MenuController.refresh()
		end)
	end
	Extra.adminCardDrop = cardDrop
	-- who has the picked card (the owner: "a list of those who own it, so i can easily take it
	-- away"): click a name to fill in the username, then Take card
	local ownersList = make("ScrollingFrame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 198), Size = UDim2.fromOffset(250, 230), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, ZIndex = 39 }, right)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ownersList)
	make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, ownersList)
	function Extra.showOwners(owners)
		for _, c in ipairs(ownersList:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		if not owners or owners.card ~= Extra.adminCard then
			ownersList.Visible = false
			return
		end
		local head = #owners.list == 0 and "Nobody has it" or ("Who has it (" .. #owners.list .. "): click to pick")
		Gui.label(ownersList, { Text = head, TextSize = 14, TextColor3 = Gui.DIM, Size = UDim2.new(1, -16, 0, 26), Position = UDim2.fromOffset(8, 0), LayoutOrder = 0, ZIndex = 40 })
		for i, o in ipairs(owners.list) do
			local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.3, BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = i, ZIndex = 40 }, ownersList)
			Gui.label(b, { Text = o.name .. (o.pending and "  (not opened yet)" or ""), display = true, TextSize = 15, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), ZIndex = 41 })
			b:SetAttribute("Sound", "UISelect")
			onClick(b, function()
				user.Text = o.name
				ownersList.Visible = false
			end)
		end
		ownersList.Visible = true
	end
	onClick(creatorBtn, function()
		cardDrop.Visible = not cardDrop.Visible
		tabDrop.Visible = false
		ownersList.Visible = false
	end)
	local grid = make("ScrollingFrame", { Position = UDim2.fromOffset(0, 198), Size = UDim2.new(1, 0, 0, 300), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 22 }, right)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(158, 36), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	-- best first: S+ down to D-
	local order = {}
	for _, c in ipairs(Roster) do
		table.insert(order, c)
	end
	local rank = {}
	for i, t in ipairs(Config.Tiers) do
		rank[t] = i
	end
	table.sort(order, function(x, y)
		if x.Tier ~= y.Tier then
			return (rank[x.Tier] or 0) > (rank[y.Tier] or 0)
		end
		return x.Name < y.Name
	end)
	local charButtons = {}
	for i, c in ipairs(order) do
		local color = tierColor(c.Tier)
		local b = make("TextButton", { Text = c.Name .. "  " .. c.Tier, FontFace = Gui.display(), TextSize = 17, TextColor3 = color, BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.2, AutoButtonColor = false, LayoutOrder = i, ZIndex = 23 }, grid)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
		make("UIStroke", { Color = color, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		b:SetAttribute("Sound", "UISelect")
		onClick(b, function()
			Extra.adminChars[c.Id] = not Extra.adminChars[c.Id] or nil
			MenuController.refresh()
		end)
		charButtons[c.Id] = { button = b, color = color }
	end
	-- the cosmetics grid (one kind at a time), in the characters' place
	local cosGrid = make("ScrollingFrame", { Position = UDim2.fromOffset(0, 198), Size = UDim2.new(1, 0, 0, 300), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, ZIndex = 22 }, right)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(158, 36), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, cosGrid)
	-- breakthrough fragments (the owner: "add breakthrough fragments to the admin panel"): an amount
	-- for each letter, best first, in the grid's place
	local fragGrid = make("Frame", { Position = UDim2.fromOffset(0, 206), Size = UDim2.new(1, 0, 0, 292), BackgroundTransparency = 1, Visible = false, ZIndex = 22 }, right)
	local fragBoxes = {}
	local groups = Config.Breakthrough.Groups
	for i = #groups, 1, -1 do
		local g = groups[i]
		local slot = #groups - i
		local x, y = (slot % 2) * 256, math.floor(slot / 2) * 64
		local color = tierColor(g == "S+" and "S+" or g)
		local tag = Gui.plate(fragGrid, { Position = UDim2.fromOffset(x, y + 6), Size = UDim2.fromOffset(64, 44), ZIndex = 23 }, color)
		Gui.label(tag, { Text = g, display = true, weight = Enum.FontWeight.Heavy, TextSize = 24, TextColor3 = Gui.LINE, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24 })
		fragBoxes[g] = Extra.inputBox(fragGrid, { Position = UDim2.fromOffset(x + 72, y + 6), Size = UDim2.fromOffset(160, 44) }, "0")
	end
	Gui.label(fragGrid, { Text = "Fragments of each letter (S+ on its own); up to " .. Config.Admin.GiveMax.Fragments .. " each.", TextSize = 14, TextColor3 = Gui.DIM, TextWrapped = true, Position = UDim2.fromOffset(0, 200), Size = UDim2.new(1, 0, 0, 36), ZIndex = 23 })
	local picked = Gui.label(right, { Text = "", TextSize = 15, TextColor3 = Gui.DIM, Position = UDim2.fromOffset(0, 512), Size = UDim2.new(1, -384, 0, 48), ZIndex = 22 })
	-- take the card picked above back from the username (press twice within 4 s)
	local takeBtn, takeL = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -212, 0, 512), Size = UDim2.fromOffset(160, 48) }, "Take card", 18)
	onClick(takeBtn, function()
		if not Extra.adminCard then
			takeL.Text = "Pick a card"
			task.delay(2, function()
				takeL.Text = "Take card"
			end)
			return
		end
		if Extra.adminTakeArmed and os.clock() - Extra.adminTakeArmed < 4 then
			Extra.adminTakeArmed = nil
			takeL.Text = "Take card"
			Net.get("Admin"):FireServer("takeCard", user.Text, Extra.adminCard)
		else
			Extra.adminTakeArmed = os.clock()
			takeL.Text = "Sure? Again"
			task.delay(4, function()
				if Extra.adminTakeArmed and os.clock() - Extra.adminTakeArmed >= 4 then
					Extra.adminTakeArmed = nil
					takeL.Text = "Take card"
				end
			end)
		end
	end)
	local give = actionPlate(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 512), Size = UDim2.fromOffset(200, 48) }, "Give", 22)
	onClick(give, function()
		local chars = {}
		for id in pairs(Extra.adminChars) do
			table.insert(chars, id)
		end
		local items, skins, passes, perks = {}, {}, {}, {}
		local winterPass, passTiers = nil, 0
		for k in pairs(Extra.adminItems) do
			local kind, key = string.match(k, "^(%a+):(.+)$")
			if kind == "WPass" then
				-- (the Winter Pass: its premium track, or tiers; Economy.cleanGrant caps the tiers)
				if key == "premium" then
					winterPass = true
				else
					passTiers = passTiers + (tonumber(key) or 0)
				end
			elseif kind == "Skin" then
				table.insert(skins, key) -- (a Halloween skin, not a cosmetic)
			elseif kind == "Pass" then
				table.insert(passes, key) -- (a game pass, kept on their profile for good)
			elseif kind == "Perk" then
				table.insert(perks, key) -- (Custom sound effects, Custom score effect)
			elseif kind then
				table.insert(items, { Kind = kind, Key = key })
			end
		end
		local frags = {}
		for g, box in pairs(fragBoxes) do
			frags[g] = tonumber(box.Text) or 0
		end
		Net.get("Admin"):FireServer("give", user.Text, {
			Skins = skins,
			VP = tonumber(amounts.VP.Text) or 0,
			Gold = tonumber(amounts.Gold.Text) or 0,
			Lucky = tonumber(amounts.Lucky.Text) or 0,
			EventCur = { [Config.EventCurrency.Active] = tonumber(amounts.Cur.Text) or 0 },
			Chars = chars,
			Items = items,
			Passes = passes,
			Perks = perks,
			Cards = Extra.adminCard and { Extra.adminCard } or nil,
			Fragments = frags,
			WinterPass = winterPass,
			PassTiers = passTiers > 0 and passTiers or nil,
		})
	end)
	-- the same VP, Gold, lucky spins (and picks) to everyone online in every server (the owner,
	-- 2026-10-16: "add global +lucky spins, vpoints, gold, and such only for those online"): press
	-- twice within 4 s
	local giveAllB, giveAllL = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 566), Size = UDim2.fromOffset(250, 34) }, "Give everyone online", 15)
	onClick(giveAllB, function()
		if Extra.giveAllArmed and os.clock() - Extra.giveAllArmed < 4 then
			Extra.giveAllArmed = nil
			giveAllL.Text = "Give everyone online"
			local chars = {}
			for id in pairs(Extra.adminChars) do
				table.insert(chars, id)
			end
			local frags = {}
			for g, box in pairs(fragBoxes) do
				frags[g] = tonumber(box.Text) or 0
			end
			-- skins and cosmetics (the owner, 2026-11-07: "global gifting cosmetics doesnt work": they were never
			-- sent); game passes and perks stay off this button, so a misclick can't hand paid passes to everyone
			local skins, items = {}, {}
			for k in pairs(Extra.adminItems) do
				local kind, key = string.match(k, "^(%a+):(.+)$")
				if kind == "Skin" then
					table.insert(skins, key)
				elseif kind and kind ~= "Pass" and kind ~= "Perk" and kind ~= "WPass" then
					table.insert(items, { Kind = kind, Key = key })
				end
			end
			Net.get("Admin"):FireServer("giveAll", {
				Skins = skins,
				Items = items,
				VP = tonumber(amounts.VP.Text) or 0,
				Gold = tonumber(amounts.Gold.Text) or 0,
				Lucky = tonumber(amounts.Lucky.Text) or 0,
				EventCur = { [Config.EventCurrency.Active] = tonumber(amounts.Cur.Text) or 0 },
				Chars = chars,
				Fragments = frags,
			})
		else
			Extra.giveAllArmed = os.clock()
			giveAllL.Text = "Sure? Everyone online"
			task.delay(4, function()
				if Extra.giveAllArmed and os.clock() - Extra.giveAllArmed >= 4 then
					Extra.giveAllArmed = nil
					giveAllL.Text = "Give everyone online"
				end
			end)
		end
	end)
	-- reset the username's match stats (a faked record): press four times (the count shows)
	local wipe, wipeL = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 48), Size = UDim2.fromOffset(170, 46) }, "Reset stats", 18)
	user.Size = UDim2.new(1, -244, 0, 46) -- room for the players list and Reset stats beside it
	-- the players in this server: a dropdown that fills in the username
	local here = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -182, 0, 48), Size = UDim2.fromOffset(56, 46) }, "v", 20)
	local drop = make("ScrollingFrame", { Position = UDim2.fromOffset(0, 98), Size = UDim2.new(1, -182, 0, 220), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.02, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, ZIndex = 40 }, right)
	make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, drop)
	make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, drop)
	onClick(here, function()
		drop.Visible = not drop.Visible
		if not drop.Visible then
			return
		end
		for _, c in ipairs(drop:GetChildren()) do
			if c:IsA("GuiButton") then
				c:Destroy()
			end
		end
		for i, plr in ipairs(Players:GetPlayers()) do
			local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = Gui.LINE, BackgroundTransparency = 0.3, BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = i, ZIndex = 41 }, drop)
			Gui.label(b, { Text = string.format('%s  <font color="#9aa3b5">@%s</font>', plr.DisplayName, plr.Name), RichText = true, display = true, TextSize = 18, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), ZIndex = 42 })
			onClick(b, function()
				user.Text = plr.Name
				drop.Visible = false
			end)
		end
	end)
	-- four presses, each within 4 s of the last, for the same username (the owner, 2026-10-21: "add a
	-- 4x confirm to reset stats"; it was two)
	onClick(wipe, function()
		local fresh = Extra.wipeArmed and os.clock() - Extra.wipeArmed < 4 and Extra.wipeName == user.Text
		Extra.wipePresses = fresh and (Extra.wipePresses or 0) + 1 or 1
		Extra.wipeName = user.Text
		if Extra.wipePresses >= 4 then
			Extra.wipeArmed, Extra.wipePresses = nil, 0
			wipeL.Text = "Reset stats"
			Net.get("Admin"):FireServer("wipe", user.Text)
			return
		end
		Extra.wipeArmed = os.clock()
		wipeL.Text = string.format("Sure? %d more", 4 - Extra.wipePresses)
		local at = Extra.wipeArmed
		task.delay(4, function()
			if Extra.wipeArmed == at then
				Extra.wipeArmed, Extra.wipePresses = nil, 0
				wipeL.Text = "Reset stats"
			end
		end)
	end)
	-- every story stage cleared for the username (or yourself, with the box empty): the owner,
	-- 2026-11-27, "give me full story mode completion so i dont have to grind it all to see the cutscenes"
	local storyBtn = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -180, 0, 4), Size = UDim2.fromOffset(170, 38) }, "Complete story", 17)
	onClick(storyBtn, function()
		Net.get("Admin"):FireServer("storyAll", user.Text)
	end)
	-- reset the username's rank (an alt farmer's climb: the owner, 2026-10-25): four presses too
	local rankBtn, rankL = hairButton(right, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(170, 38) }, "Reset rank", 17)
	onClick(rankBtn, function()
		local fresh = Extra.rankArmed and os.clock() - Extra.rankArmed < 4 and Extra.rankName == user.Text
		Extra.rankPresses = fresh and (Extra.rankPresses or 0) + 1 or 1
		Extra.rankName = user.Text
		if Extra.rankPresses >= 4 then
			Extra.rankArmed, Extra.rankPresses = nil, 0
			rankL.Text = "Reset rank"
			Net.get("Admin"):FireServer("rankReset", user.Text)
			return
		end
		Extra.rankArmed = os.clock()
		rankL.Text = string.format("Sure? %d more", 4 - Extra.rankPresses)
		local at = Extra.rankArmed
		task.delay(4, function()
			if Extra.rankArmed == at then
				Extra.rankArmed, Extra.rankPresses = nil, 0
				rankL.Text = "Reset rank"
			end
		end)
	end)
	local status = Gui.label(m.panel, { Text = "", TextSize = 17, TextColor3 = Gui.SIGNAL_HOT, TextWrapped = true, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -20), Size = UDim2.new(1, -56, 0, 44), ZIndex = 21 })
	ui.admin = { modal = m, setLen = setLen, evRows = evRows, charButtons = charButtons, picked = picked, status = status, creatorL = creatorL, grid = grid, cosGrid = cosGrid, fragGrid = fragGrid, fragBoxes = fragBoxes, tabL = tabL, cosButtons = {}, newServer = newServer, newServerL = newServerL, adminsBtn = adminsBtn, adminList = adminList }
end

function Extra.refreshAdmin()
	local A = ui.admin
	local prof = profile()
	if not prof.admin then
		A.modal.root.Visible = false -- (taken off the whitelist while it was open)
		return
	end
	-- the whitelist's button, for the game's owner alone (New server makes room for it)
	local owner = prof.adminOwner == true
	A.adminsBtn.Visible = owner
	A.newServer.Size = UDim2.fromOffset(owner and 318 or 480, 44)
	A.newServerL.Text = owner and "New server: test lobbies" or "New server: test lobbies across servers"
	if not owner then
		A.adminList.Visible = false
	end
	A.setLen(Extra.adminMinutes)
	local cardName = nil
	for _, c in ipairs(Config.Cards.List) do
		if c.Key == Extra.adminCard then
			cardName = c.Name
		end
	end
	A.creatorL.Text = cardName and ("Card: " .. cardName .. "  v") or "Card: none  v"
	A.creatorL.TextColor3 = cardName and Gui.SIGNAL or Gui.CHALK
	for kind, r in pairs(A.evRows) do
		local left = Extra.eventLeft(kind)
		r.status.Text = left > 0 and ("On, " .. Extra.clockText(left) .. " left") or "Off"
		r.status.TextColor3 = left > 0 and Gui.SIGNAL or Gui.DIM
		r.startL.Text = left > 0 and "Restart" or "Start"
		r.stop.Visible = left > 0
	end
	local n = 0
	for id, b in pairs(A.charButtons) do
		local on = Extra.adminChars[id] == true
		if on then
			n = n + 1
		end
		b.button.BackgroundColor3 = on and b.color or Gui.CARD
		b.button.BackgroundTransparency = on and 0.05 or 0.2
		b.button.TextColor3 = on and Gui.LINE or b.color
	end
	-- the tab: characters, or one cosmetic kind (its grid built when the kind changes)
	local tab = Extra.adminTab
	A.grid.Visible = tab == "Char"
	A.fragGrid.Visible = tab == "Frag"
	A.cosGrid.Visible = tab ~= "Char" and tab ~= "Frag"
	A.tabL.Text = (tab == "Char" and "Characters" or (tab == "Frag" and "Breakthrough fragments" or (tab == "Skin" and "Halloween skins" or (tab == "Pass" and "Game passes, Winter Pass" or ("Cosmetics: " .. tab))))) .. "   v"
	if A.cosGrid.Visible and Extra.adminCosKind ~= tab then
		Extra.adminCosKind = tab
		for _, c in ipairs(A.cosGrid:GetChildren()) do
			if c:IsA("GuiButton") then
				c:Destroy()
			end
		end
		A.cosButtons = {}
		local list = tab ~= "Pass" and Spins.items(tab) or {}
		if tab == "Pass" then
			-- every game pass and perk (the owner: "add gamepass sending, like pick sfx and pick vfx")
			for _, key in ipairs(Config.Passes.Order) do
				table.insert(list, { Key = key, Name = Config.Passes[key].Name, Rarity = "Legendary", Pick = "Pass:" .. key })
			end
			for _, key in ipairs(Config.Perks.Order) do
				table.insert(list, { Key = key, Name = Config.Perks[key].Name, Rarity = "Mythic", Pick = "Perk:" .. key })
			end
			-- the Winter Pass (the owner, 2026-11-21: "add the battlepass to admin panel"): its premium
			-- track, and tiers (picks add up, to the last tier)
			local WP = Config.Winter and Config.Winter.Pass
			if WP then
				table.insert(list, { Key = "premium", Name = WP.Name .. ": premium", Rarity = "Mythic", Pick = "WPass:premium" })
				for _, t in ipairs({ 1, 5, 10, WP.Tiers }) do
					table.insert(list, { Key = tostring(t), Name = string.format("%s: +%d tier%s", WP.Name, t, t == 1 and "" or "s"), Rarity = "Legendary", Pick = "WPass:" .. t })
				end
			end
		end
		if tab == "Skin" then
			list = {}
			for _, key in ipairs(Config.Halloween.SkinOrder) do
				local s = Config.Halloween.Skins[key]
				table.insert(list, { Key = key, Name = s.Name .. " (" .. Extra.HW.skinCharNames(key) .. ")", Rarity = s.Rarity or "Mythic" })
			end
		end
		for i, item in ipairs(list) do
			local color = Spins.rarityColor(item.Rarity)
			local b = make("TextButton", { Text = item.Name, FontFace = Gui.display(), TextSize = 16, TextColor3 = color, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.2, AutoButtonColor = false, LayoutOrder = i, ZIndex = 23 }, A.cosGrid)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
			make("UIStroke", { Color = color, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
			b:SetAttribute("Sound", "UISelect")
			local k = item.Pick or (tab .. ":" .. item.Key)
			onClick(b, function()
				Extra.adminItems[k] = not Extra.adminItems[k] or nil
				MenuController.refresh()
			end)
			A.cosButtons[k] = { button = b, color = color }
		end
	end
	local nItems, nSkins, nPasses = 0, 0, 0
	for k in pairs(Extra.adminItems) do
		if string.sub(k, 1, 5) == "Skin:" then
			nSkins = nSkins + 1
		elseif string.sub(k, 1, 5) == "Pass:" or string.sub(k, 1, 5) == "Perk:" or string.sub(k, 1, 6) == "WPass:" then
			nPasses = nPasses + 1
		else
			nItems = nItems + 1
		end
	end
	for k, b in pairs(A.cosButtons) do
		local on = Extra.adminItems[k] == true
		b.button.BackgroundColor3 = on and b.color or Gui.CARD
		b.button.BackgroundTransparency = on and 0.05 or 0.2
		b.button.TextColor3 = on and Gui.LINE or b.color
	end
	local bits = {}
	if n > 0 then
		table.insert(bits, string.format("%d character%s", n, n == 1 and "" or "s"))
	end
	if nItems > 0 then
		table.insert(bits, string.format("%d cosmetic%s", nItems, nItems == 1 and "" or "s"))
	end
	if nSkins > 0 then
		table.insert(bits, string.format("%d skin%s", nSkins, nSkins == 1 and "" or "s"))
	end
	if nPasses > 0 then
		table.insert(bits, string.format("%d game pass%s", nPasses, nPasses == 1 and "" or "es"))
	end
	local nFrags = 0
	for _, box in pairs(A.fragBoxes) do
		nFrags = nFrags + math.max(0, math.floor(tonumber(box.Text) or 0))
	end
	if nFrags > 0 then
		table.insert(bits, string.format("%d fragment%s", nFrags, nFrags == 1 and "" or "s"))
	end
	A.picked.Text = #bits > 0 and (table.concat(bits, " and ") .. " picked") or ""
end

function MenuController.openAdmin()
	if not profile().admin then
		return
	end
	ui.admin.modal.root.Visible = true
	Net.get("Admin"):FireServer("state")
	MenuController.refresh()
end

------------------------------------------------------------------------------------------
-- Timeout: change your character or your look (the menus open over the match for it)
------------------------------------------------------------------------------------------

local swapMode = false
local swapKind = "Style"

local function buildSwap()
	local m = modal("Swap", "Timeout: character and look", 1040, 600, true)
	local P = m.panel
	Gui.label(P, { Text = "Your characters. You keep your spot and role on court.", TextSize = 15, TextColor3 = Gui.DIM, Size = UDim2.fromOffset(460, 20), Position = UDim2.fromOffset(28, 84), ZIndex = 21 })
	local chars = make("ScrollingFrame", { Position = UDim2.fromOffset(20, 112), Size = UDim2.fromOffset(490, 468), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 21 }, P)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(154, 84), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, chars)
	local cards = {}
	for i, c in ipairs(Roster) do
		local b = make("TextButton", { BackgroundColor3 = tierColor(c.Tier):Lerp(Color3.new(0, 0, 0), 0.6), BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = i, Visible = false, ZIndex = 21 }, chars)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
		local s = make("UIStroke", { Color = tierColor(c.Tier), Thickness = 1.5, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local _, setBadge = Gui.tierBadge(b, 40, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), ZIndex = 22 })
		setBadge(c.Tier, tierColor(c.Tier), false)
		Gui.label(b, { Text = c.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 22, Size = UDim2.new(1, -60, 0, 26), Position = UDim2.fromOffset(10, 8), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 22 })
		local def = c.Ability and Config.Abilities[c.Ability]
		Gui.label(b, { Text = c.Role, display = true, TextSize = 16, Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(10, 36), ZIndex = 22 })
		Gui.label(b, { Text = def and def.Name or "", TextSize = 13, TextColor3 = def and def.Color or Gui.DIM, Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(10, 58), ZIndex = 22 })
		local star = Gui.label(b, { Text = "★", TextSize = 16, TextColor3 = Gui.SIGNAL, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -6), Size = UDim2.fromOffset(20, 18), TextXAlignment = Enum.TextXAlignment.Right, Visible = false, ZIndex = 22 })
		onClick(b, function()
			Net.get("Profile"):FireServer("select", c.Id)
		end)
		cards[c.Id] = { button = b, stroke = s, index = i, star = star }
	end
	local kinds = {}
	for _, kind in ipairs(COS.Kinds) do
		table.insert(kinds, { key = kind, text = SP.Banners[kind].Name })
	end
	local _, setKind = segmented(P, kinds, { Size = UDim2.fromOffset(490, 44), Position = UDim2.fromOffset(528, 80), ZIndex = 21 }, function(key)
		swapKind = key
		MenuController.refresh()
	end)
	local looks = make("ScrollingFrame", { Position = UDim2.fromOffset(528, 136), Size = UDim2.fromOffset(490, 444), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Gui.DIM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 21 }, P)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(154, 62), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, looks)
	local chips = {}
	for _, kind in ipairs(COS.Kinds) do
		chips[kind] = {}
		for i, item in ipairs(COS[kind]) do
			if not item.Hidden then -- (the Reaper skin's Souls trail comes with the skin)
				local b = make("TextButton", { BackgroundColor3 = Color3.fromRGB(34, 36, 46), BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = i, Visible = false, ZIndex = 21 }, looks)
				make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
				local s = make("UIStroke", { Color = Spins.rarityColor(item.Rarity), Thickness = 2, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
				Gui.label(b, { Text = item.Name, display = true, weight = Enum.FontWeight.Heavy, TextSize = 19, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(10, 8), ZIndex = 22 })
				local tag = Gui.label(b, { Text = "", display = true, TextSize = 14, TextColor3 = Spins.rarityColor(item.Rarity), Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(10, 36), ZIndex = 22 })
				onClick(b, function()
					Net.get("Profile"):FireServer("equip", kind, item.Key)
				end)
				chips[kind][item.Key] = { button = b, stroke = s, tag = tag, item = item }
			end
		end
	end
	ui.swap = { modal = m, cards = cards, setKind = setKind, chips = chips }
end

local function refreshSwap(prof)
	local S = ui.swap
	local current = prof.char or player:GetAttribute("CharId")
	-- favourites first (the owner, 2026-10-16: "show favorited characters towards the top on timeouts
	-- for character switching"), each group in roster order
	local fav = favs(prof)
	for id, card in pairs(S.cards) do
		card.button.Visible = owns(prof, "Char", id)
		card.button.LayoutOrder = (fav[id] and 0 or 10000) + card.index
		card.star.Visible = fav[id] == true
		local on = id == current
		card.stroke.Thickness = on and 3 or 1.5
		card.stroke.Color = on and Gui.SIGNAL or tierColor(Roster.get(id).Tier)
		card.stroke.Transparency = on and 0 or 0.4
	end
	S.setKind(swapKind)
	for kind, list in pairs(S.chips) do
		local equipped = prof.equip and prof.equip[kind] or Spins.default(kind)
		for key, chip in pairs(list) do
			chip.button.Visible = kind == swapKind and owns(prof, kind, key)
			local on = key == equipped
			chip.stroke.Thickness = on and 3 or 2
			chip.stroke.Color = on and Color3.new(1, 1, 1) or Spins.rarityColor(chip.item.Rarity)
			chip.tag.Text = on and "EQUIPPED" or chip.item.Rarity
			chip.tag.TextColor3 = on and Gui.SIGNAL or Spins.rarityColor(chip.item.Rarity)
		end
	end
end

local function closeSwap()
	if not swapMode then
		return
	end
	swapMode = false
	ui.swap.modal.root.Visible = false
	gui.Enabled = shown
	for _, v in ipairs(ui.vignettes) do
		v.Visible = true
	end
	if ui.pages[screen] then
		ui.pages[screen].Visible = true
	end
end

-- Opened from the timeout panel: just this window over the match.
function MenuController.openSwap()
	if not (State.isPlaying and State.phase() == "Timeout") then
		return
	end
	swapMode = true
	gui.Enabled = true
	for _, f in pairs(ui.pages) do
		f.Visible = false
	end
	for _, v in ipairs(ui.vignettes) do
		v.Visible = false
	end
	ui.swap.modal.root.Visible = true
	refreshSwap(profile())
end

------------------------------------------------------------------------------------------
-- screens, scenes, refresh
------------------------------------------------------------------------------------------

local SCENE = { home = "home", match = "home", practice = "home", players = "home", player = "home", shop = "home", ranks = "home", recruit = "gym", locker = "gym" }
local autoLine = ""

-- The Match screen blurs the room behind its cards.
local menuBlur = nil
local function setMenuBlur(on)
	if not menuBlur then
		if not on then
			return
		end
		menuBlur = Instance.new("BlurEffect")
		menuBlur.Name = "SpikeRushMenuBlur"
		menuBlur.Size = 0
		menuBlur.Parent = Lighting
	end
	tween(menuBlur, 0.25, { Size = on and 14 or 0 })
end

function MenuController.applyScene()
	if not shown or seqActive or MenuController.covered then
		return -- (covered: story mode has the screen and the scene, MenuController.cover)
	end
	setMenuBlur(screen == "match")
	local SC = mods.SceneController
	SC.show(SCENE[screen] or "home")
	if screen == "locker" then
		SC.shot("practice", 0.6)
		local o = lockerOpts(profile())
		o.posing = lockerKind == "Pose"
		SC.setPractice(o)
	else
		SC.setPractice(nil)
		if screen == "recruit" then
			SC.shot("recruit", 0.6)
		elseif screen == "players" or screen == "player" then
			SC.shot("roster", 0.6) -- your avatar in the left third, clear of the panel
		else
			SC.shot("home", 0.6)
		end
	end
end

function MenuController.go(name)
	if seqActive or not ui.pages[name] then
		return
	end
	Extra.closeDecorate(true) -- (leaving Home's Decorate: the room that's on comes back)
	if name ~= "locker" then
		lockerPick = {}
	end
	local changed = name ~= screen
	screen = name
	if name == "ranks" then
		askBoards(true)
	end
	for n, f in pairs(ui.pages) do
		f.Visible = n == name
	end
	MenuController.applyScene()
	MenuController.refresh()
	if changed and shown then
		if mods.AudioController then
			mods.AudioController.play("UIOpenLong", { minGap = 0.1, volume = 0.6 })
		end
		if name == "home" then
			-- the screen's one entrance: the Match plate slides back in
			local hm = ui.home
			hm.match.Position = hm.matchPos + UDim2.fromOffset(70, 0)
			tween(hm.match, 0.34, { Position = hm.matchPos }, Enum.EasingStyle.Quint)
		end
	end
end

local function doRefresh()
	refreshQueued = false
	if not ui.home then
		return
	end
	local prof = profile()
	for _, c in ipairs(ui.currencies) do
		c.vp.Text = Gui.num(prof.vp or 0)
		c.gold.Text = Gui.num(prof.gold or 0)
	end
	if screen == "home" then
		refreshHome(prof) -- go("home") refreshes, so other screens needn't keep Home current
	elseif screen == "recruit" then
		refreshRecruit(prof)
		ui.recruit.status.Text = prof.autoRolling and autoLine or ""
	elseif screen == "players" then
		refreshPlayers(prof)
	elseif screen == "player" then
		refreshPlayer(prof)
	elseif screen == "locker" then
		refreshLocker(prof)
	elseif screen == "shop" then
		refreshShop(prof)
	elseif screen == "ranks" then
		refreshRanks(prof)
	elseif screen == "practice" then
		refreshPractice(prof)
	elseif screen == "match" then
		refreshMatchScreen(prof)
	end
	refreshMatch()
	Extra.refreshHomeProp(prof)
	Extra.refreshDecorate(prof)
	mods.SceneController.setRoom(Extra.decorPreview or (prof.rooms and prof.rooms.on) or Config.Rooms.Default) -- (Decorate's pick while it's open)
	if ui.fragments and ui.fragments.modal.root.Visible then
		Extra.refreshFragments(prof)
	end
	if swapMode then
		refreshSwap(prof)
	end
	if ui.codes.modal.root.Visible then
		Extra.refreshCodes(prof)
	end
	Extra.refreshPatch(prof)
	if ui.daily.modal.root.Visible then
		Extra.refreshDaily(prof)
	end
	if ui.playtime and ui.playtime.modal.root.Visible then
		Extra.refreshPlaytime(prof)
	end
	if ui.admin.modal.root.Visible then
		Extra.refreshAdmin()
	end
	if shown and not Extra.howToShown and Extra.mustTutorial(prof) then
		Extra.howToShown = true
		Extra.openHowTo(true)
	elseif Extra.howToLocked and not Extra.mustTutorial(prof) then
		Extra.howToLocked = false -- the tutorial's done (or a match played): free to close
	end
	if ui.ticketPick then
		Extra.refreshTicketPick(prof)
		local n = prof.sTickets or 0
		if n > 0 and shown and screen == "home" and not Extra.howToLocked and not ui.ticketPick.modal.root.Visible and Extra.ticketShownFor ~= n then
			Extra.ticketShownFor = n
			ui.ticketPick.modal.root.Visible = true
		elseif n == 0 then
			Extra.ticketShownFor = nil
		end
	end
	if ui.odds and ui.odds.kind and ui.odds.modal.root.Visible then
		MenuController.openTable(ui.odds.kind, ui.odds.lucky) -- Boost and Lower change the odds
	end
end

function MenuController.refresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		local ok, err = pcall(doRefresh)
		if not ok then
			refreshQueued = false
			warn("[SpikeRush] menu: " .. tostring(err))
		end
	end)
end

local function setShown(on)
	if on == shown then
		return
	end
	if swapMode then
		closeSwap()
	end
	shown = on
	gui.Enabled = on and not MenuController.covered
	if on then
		MenuController.applyScene()
		MenuController.refresh()
	else
		if seqActive then
			endSequence(seqActive)
		end
		mods.SceneController.setPractice(nil)
		mods.SceneController.show(nil)
		setMenuBlur(false)
		ui.match.modal.root.Visible = false
		ui.odds.modal.root.Visible = false
		ui.help.root.Visible = false
		ui.codes.modal.root.Visible = false
		ui.daily.modal.root.Visible = false
		if ui.playtime then
			ui.playtime.modal.root.Visible = false
		end
		ui.gift.modal.root.Visible = false
		ui.admin.modal.root.Visible = false
	end
end

function MenuController.shown()
	return shown
end

-- Story mode takes the screen (StoryMenu's screens, StoryDialogue's scenes): the menus hide
-- behind it, and come back with their own scene and shot when it lets go.
function MenuController.cover(on)
	MenuController.covered = on == true
	gui.Enabled = shown and not MenuController.covered
	if shown and not MenuController.covered then
		MenuController.applyScene()
		MenuController.refresh()
	end
end

-- Spectate the match on this server's court (on), or stop (off): the menus hide and the match
-- plays out on screen; back to the menus when it ends. From Lobbies' Spectate buttons; a match in
-- another server takes you to its server first (LobbyService "watch"), and stopping there takes
-- you back to a public server ("home").
function MenuController.spectate(on)
	if on then
		local m = State.match
		if State.isPlaying then
			return
		end
		if not m.inMatch or m.practice then
			toast("That match has finished.")
			return
		end
		State.spectating = true
		setShown(false)
	else
		State.spectating = false
		setShown(not State.isPlaying)
		if player:GetAttribute("Watching") then
			Net.get("Lobby"):FireServer("home")
		end
	end
	State.signals.Match:Fire()
end

local function onProfile(prof)
	Extra.profileAt = os.clock()
	local r = prof.reveal
	if r and r ~= lastReveal and r.items and r.items[1] then
		lastReveal = r
		if prof.autoRolling then
			-- mid auto-roll: a running line instead of the full sequence
			local item = Spins.item(r.banner, r.items[1].key)
			autoLine = string.format("Auto-rolling: %d spins. Last pull: %s (%s)", r.auto or 0, item and item.Name or "?", item and item.Rarity or "?")
		elseif shown then
			task.spawn(playSequence, r)
		end
	end
	if prof.notice then
		toast(prof.notice)
	end
	MenuController.refresh()
end

------------------------------------------------------------------------------------------
-- The menu tour (the owner: "in the tutorial after the playing, continue it forward in the home
-- menu. this should guide you through recruiting, settings menu, and playing your first match"):
-- after the drills, a coach card walks you through three steps, a pulsing ring on the button to
-- press. Settings' `tour` keeps the step (0: not started, 1 Recruit, 2 Settings, 3 Match, 4
-- done), so it picks up where you left it; Skip ends it, and so does your first match.
------------------------------------------------------------------------------------------

local TOUR_DONE = 4

function Extra.setTour(n)
	if RunService:IsStudio() and workspace:GetAttribute("ForceTour") ~= nil then
		Extra.tourForced = n -- (a test leaves the saved step alone)
		return
	end
	State.setSetting("tour", n)
end

function Extra.tourStep()
	if RunService:IsStudio() and workspace:GetAttribute("ForceTour") ~= nil then
		return Extra.tourForced or 0
	end
	return math.floor(State.settings.tour or 0)
end

-- The tour runs for a player who finished the tutorial and hasn't played a match yet (or, for
-- tests, with Studio's ForceTour workspace attribute).
-- Skipped the tutorial, or closed How to play (the owner, 2026-11-25: "most people skip the tutorial
-- and dont know what to do next"): a short tour. Straight to a first match (FirstMatchGuide says what to
-- press in it), then a recruit. The long one's first step was recruits they don't have.
function Extra.tourShort(prof)
	local tut = prof.tutorial
	if not tut then
		return false
	elseif RunService:IsStudio() and workspace:GetAttribute("ForceTour") == "short" then
		return true
	end
	return not prof.dev and (tut.skipped == true or (tut.done ~= true and Extra.howToClosed == true))
end

function Extra.tourOn(prof)
	prof = prof or profile()
	local n = Extra.tourStep()
	if n >= TOUR_DONE then
		return false
	elseif workspace:GetAttribute("ForceTour") == "short" and RunService:IsStudio() then
		return true
	elseif Extra.tourShort(prof) then
		return ((prof.record and prof.record.matches) or 0) < 3
	elseif workspace:GetAttribute("ForceTour") == true and RunService:IsStudio() then
		return true
	elseif not prof.tutorial or prof.tutorial.done ~= true then
		return false
	end
	return ((prof.record and prof.record.matches) or 0) == 0
end

function Extra.buildTour()
	local tg = make("ScreenGui", { Name = "SpikeRushTour", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 30 }, player:WaitForChild("PlayerGui"))
	local tc = make("Frame", { Name = "Canvas", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1600, 900), BackgroundTransparency = 1 }, tg)
	local tcScale = make("UIScale", {}, tc)
	-- the coach card: a dark hairline card with a signal-yellow tab
	local card = Gui.card(tc, { Name = "TourCard", AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(520, 150), Visible = false, BackgroundTransparency = 0.04 })
	make("Frame", { Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0 }, card)
	local step = Gui.label(card, { Text = "", display = true, TextSize = 15, TextColor3 = Gui.SIGNAL, Position = UDim2.fromOffset(22, 10), Size = UDim2.fromOffset(300, 18) })
	local title = Gui.label(card, { Text = "", display = true, weight = Enum.FontWeight.Heavy, TextSize = 26, Position = UDim2.fromOffset(22, 28), Size = UDim2.new(1, -44, 0, 30) })
	local body = Gui.label(card, { Text = "", TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Gui.CHALK, Position = UDim2.fromOffset(22, 62), Size = UDim2.new(1, -44, 0, 44) })
	local nextB, nextL = actionPlate(card, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -12), Size = UDim2.fromOffset(130, 34) }, "Next", 18)
	local skip = make("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 22, 1, -12), Size = UDim2.fromOffset(110, 30), BackgroundTransparency = 1, Text = "Skip tour", FontFace = Gui.body(), TextSize = 15, TextColor3 = Gui.DIM, TextXAlignment = Enum.TextXAlignment.Left }, card)
	-- up to three pulsing rings round the buttons to press (in screen pixels, over everything)
	local rings = {}
	for i = 1, 3 do
		local r = make("Frame", { Name = "TourRing" .. i, BackgroundTransparency = 1, Visible = false }, tg)
		make("UICorner", { CornerRadius = UDim.new(0, 12) }, r)
		local s = make("UIStroke", { Color = Gui.SIGNAL, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, r)
		rings[i] = { frame = r, stroke = s }
	end
	ui.tour = { gui = tg, canvas = tc, scale = tcScale, card = card, step = step, title = title, body = body, nextB = nextB, nextL = nextL, skip = skip, rings = rings, onNext = nil }
	onClick(nextB, function()
		local fn = ui.tour.onNext
		if fn then
			fn()
		end
	end)
	onClick(skip, function()
		Extra.setTour(TOUR_DONE)
		if mods.UIController.settingsOpen() then
			mods.UIController.toggleSettings()
		end
		toast("Tour skipped. Help (top left) has the controls any time.")
	end)
	-- your first match ends the tour
	State.signals.Match:Connect(function()
		if State.isPlaying and State.match.inMatch and type(State.match.practice) ~= "table" and State.profile and Extra.tourOn() then
			-- (the short tour goes on to a recruit)
			if not Extra.tourShort(State.profile) then
				Extra.setTour(TOUR_DONE)
			elseif Extra.tourStep() < 2 then
				Extra.setTour(2)
			end
		end
	end)
end

-- What the tour shows right now: { n, title, body, targets, next = fn | nil, at = "right" |
-- "center" | "left" }, or nil when it's hidden.
function Extra.tourNow()
	if not shown or seqActive or Extra.howToLocked or not State.profile or not Extra.tourOn() then
		return nil
	end
	local n = math.max(1, Extra.tourStep())
	local mine = lobbies.mine
	if mine and (mine.tutorial or mine.practice) then
		mine = nil
	end
	local function homeTab()
		local pg = ui.pages[screen]
		local nav = pg and pg:FindFirstChild("Nav")
		return nav and nav:FindFirstChild("Home")
	end
	if Extra.tourShort(profile()) then
		if ui.match.modal.root.Visible then
			return nil -- (it sat over the lobby window's Start with bots)
		end
		if n == 1 then
			local s = { n = 1, of = 2, title = "Play your first match" }
			if mine then
				s.body = "You're in! The match starts in a moment."
			else
				s.body = "2v2 against easy bots. The screen tells you what to press as you play."
				s.nextText = "Play now"
				s.next = function()
					Net.get("Lobby"):FireServer("quick", 2)
				end
				if screen == "home" then
					s.targets = { ui.home.match }
				end
			end
			return s
		end
		local prof = profile()
		if (prof.freeSpins or 0) == 0 and (prof.vp or 0) < Spins.cost(1) then
			return nil
		end
		local s = { n = 2, of = 2, title = "Get a better player" }
		if screen == "home" then
			s.body = "You can afford a recruit. Press Recruit Player to pull a new character."
			s.targets = { ui.home.recruitBtn }
		elseif screen == "recruit" then
			s.body = "Press Recruit x1. Who you pull joins your team in Players."
			s.targets = { ui.recruit.x1 }
			s.at = "left"
			s.nextText = "Done"
			s.next = function()
				Extra.setTour(TOUR_DONE)
				MenuController.go("home")
			end
		else
			return nil
		end
		return s
	end
	if n == 1 then
		local s = { n = 1, title = "Recruit players" }
		if screen == "home" then
			s.body = "Your tutorial reward came with free recruits. Press Recruit Player."
			s.targets = { ui.home.recruitBtn }
		elseif screen == "recruit" then
			s.body = "Press Recruit x1: free recruits go first. Who you pull joins your team in Players."
			s.targets = { ui.recruit.x1 }
			s.at = "left" -- clear of the pity and Lucky panels over the recruit buttons
			s.next = function()
				Extra.setTour(2)
				MenuController.go("home")
			end
		else
			s.body = "Head back Home, then press Recruit Player."
			s.targets = { homeTab() }
		end
		return s
	elseif n == 2 then
		local s = { n = 2, title = "Settings" }
		if mods.UIController.settingsOpen() then
			s.body = "Edit (by Controls) changes any key. The switches turn the landing marker, camera shake and more on or off."
			s.at = "left"
			s.next = function()
				mods.UIController.toggleSettings()
				Extra.setTour(3)
			end
		else
			local pg = ui.pages[screen]
			s.body = "Open Settings (top right, by your profile) to change your keys and the camera, any time."
			s.targets = { pg and pg:FindFirstChild("SettingsButton") }
		end
		return s
	end
	local s = { n = 3, title = "Your first match" }
	if mine then
		s.body = "You're in! The match starts in a moment; bots fill any empty spots."
	elseif screen == "match" then
		local cards = ui.matchScreen.cards
		s.body = "Pick 1v1, 2v2 or 3v3 for a quick match. Bots fill any empty spots."
		s.targets = { cards["1"].button, cards["2"].button, cards["3"].button }
		s.at = "center"
	elseif screen == "home" then
		s.body = "Press Match to play. Matches pay Gold and V Points."
		s.targets = { ui.home.match }
	else
		s.body = "Head back Home, then press Match."
		s.targets = { homeTab() }
	end
	return s
end

-- Every frame: the card's text and place, and the rings on their buttons.
function Extra.updateTour()
	local t = ui.tour
	if not t then
		return
	end
	local s = Extra.tourNow()
	t.card.Visible = s ~= nil
	t.onNext = s and s.next or nil
	local targets = (s and s.targets) or {}
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 6)
	local origin = t.gui.AbsolutePosition
	for i, r in ipairs(t.rings) do
		local target = targets[i]
		local on = target ~= nil and target.Visible and target.AbsoluteSize.X > 0
		r.frame.Visible = on
		if on then
			local pad = 6 + 4 * pulse
			r.frame.Position = UDim2.fromOffset(target.AbsolutePosition.X - origin.X - pad, target.AbsolutePosition.Y - origin.Y - pad)
			r.frame.Size = UDim2.fromOffset(target.AbsoluteSize.X + pad * 2, target.AbsoluteSize.Y + pad * 2)
			r.stroke.Transparency = 0.35 * pulse
		end
	end
	if not s then
		return
	end
	t.step.Text = string.format("GETTING STARTED  %d / %d", s.n, s.of or 3)
	t.title.Text = s.title
	t.body.Text = s.body
	t.nextB.Visible = s.next ~= nil
	t.nextL.Text = s.nextText or "Next"
	local at = s.at or "right"
	if at == "center" then
		t.card.AnchorPoint = Vector2.new(0.5, 1)
		t.card.Position = UDim2.new(0.5, 0, 1, -M)
	elseif at == "left" then
		t.card.AnchorPoint = Vector2.new(0, 1)
		t.card.Position = UDim2.new(0, M, 1, -M)
	else
		-- above the bottom-right buttons (Recruit Player and Match; Recruit x1 and x10)
		t.card.AnchorPoint = Vector2.new(1, 1)
		t.card.Position = UDim2.new(1, -M, 1, -M - 136)
	end
end

local function layout()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vs = cam.ViewportSize
	if vs.X < 2 or vs.Y < 2 then
		return
	end
	local s = math.clamp(vs.Y / 900, 0.45, 1.6)
	if vs.X / s < 1180 then
		s = vs.X / 1180 -- narrow screens: keep room for the side panels
	end
	canvasScale.Scale = s
	canvas.Size = UDim2.fromOffset(vs.X / s, vs.Y / s)
	if ui.tour then
		ui.tour.scale.Scale = s
		ui.tour.canvas.Size = canvas.Size
	end
	Extra.placeNav()
	placeHome()
	placeHeaders()
end

function MenuController.init(m)
	mods = m
	Gui.play = function(key, opts)
		if mods.AudioController then
			mods.AudioController.play(key, opts)
		end
	end
	Gui.onHover = function()
		if mods.AudioController then
			mods.AudioController.play("UIHover", { minGap = 0.06, volume = 0.45 })
		end
	end
	gui = make("ScreenGui", {
		Name = "SpikeRushMenu",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
		Enabled = false,
	}, player:WaitForChild("PlayerGui"))
	canvas = make("Frame", { Name = "Canvas", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1600, 900), BackgroundTransparency = 1 }, gui)
	canvasScale = make("UIScale", {}, canvas)
	-- soft shade at the top and bottom so text reads over any scene
	local top = make("Frame", { Size = UDim2.new(1, 0, 0, 220), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 0 }, canvas)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }) }, top)
	local bottom = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 260), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 0 }, canvas)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.4) }) }, bottom)
	ui.vignettes = { top, bottom }

	buildHome()
	buildRecruit()
	buildPlayers()
	buildPlayer()
	buildLocker()
	buildShop()
	buildRanks()
	buildPractice()
	buildHelp()
	buildTable()
	Extra.buildPityPick()
	Extra.buildTicketPick()
	Extra.buildHowTo()
	Extra.buildFragments()
	Extra.buildPlayerProfile()
	buildMatch()
	buildMatchScreen()
	buildSequence()
	buildSwap()
	Extra.buildCodes()
	Extra.buildPatch()
	Extra.buildDaily()
	Extra.buildPlaytime()
	Extra.buildGift()
	Extra.buildCrop()
	Extra.buildAdmin()
	Extra.buildDecorate()
	Extra.buildGraveEditor()
	Extra.buildCups()
	Extra.buildTour()

	-- the toast: a dark hairline card with a signal-yellow tab, under the nav
	local tf = make("Frame", { Name = "Toast", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 30, 0, 100), Size = UDim2.fromOffset(660, 50), BackgroundColor3 = Gui.CARD, BackgroundTransparency = 0.1, BorderSizePixel = 0, Visible = false, ZIndex = 40 }, canvas)
	local edge = make("UIStroke", { Color = Gui.HAIRLINE, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tf)
	local tab = make("Frame", { Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = Gui.SIGNAL, BorderSizePixel = 0, ZIndex = 41 }, tf)
	local tl = Gui.label(tf, { Text = "", display = true, TextSize = 21, TextWrapped = true, Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(24, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 41 })
	ui.toast = { frame = tf, label = tl, edge = edge, tab = tab }

	layout()
	local function watchCamera()
		local cam = workspace.CurrentCamera
		if cam then
			cam:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
		end
		layout()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()
	-- Roblox's top bar can change size (and may still be settling on the first frames)
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(layout)
	end)
	task.delay(1, layout)

	State.signals.Profile:Connect(onProfile)
	State.signals.Match:Connect(function()
		-- a spectator goes back to the menus when the match ends (or when they're put in one)
		if State.spectating and (not State.match.inMatch or State.isPlaying) then
			State.spectating = false
			if player:GetAttribute("Watching") and not State.isPlaying then
				Net.get("Lobby"):FireServer("home")
			end
		end
		-- sent here to spectate (from another server's Lobbies): watch as soon as the match is on
		if player:GetAttribute("Watching") and not State.spectating and not State.isPlaying and State.match.inMatch and not State.match.practice then
			State.spectating = true
		end
		setShown(not State.isPlaying and not State.spectating)
		MenuController.refresh()
	end)
	State.signals.Announce:Connect(function(a)
		if a.kind == "StandIn" and a.userId == player.UserId and a.reason == "afk" then
			toast("You were away, so your AI took over. Rejoin from Home.")
		end
	end)
	Net.get("Lobbies").OnClientEvent:Connect(function(data)
		if type(data) ~= "table" then
			return
		end
		if data.notice then
			toast(data.notice)
		end
		if data.list then
			local had = lobbies.mine ~= nil
			lobbies = data
			if not data.mine then
				editing = false
			elseif not had and shown and not data.mine.tutorial and not data.mine.practice then
				ui.match.modal.root.Visible = true -- you just joined or made one
			end
			MenuController.refresh()
		end
	end)
	player:GetAttributeChangedSignal("CharId"):Connect(MenuController.refresh)
	Net.get("Leaderboard").OnClientEvent:Connect(function(data)
		if type(data) == "table" and type(data.boards) == "table" then
			boardData = data
			MenuController.refresh()
		end
	end)
	-- the admin panel's answers
	Net.get("Admin").OnClientEvent:Connect(function(data)
		if type(data) == "table" and type(data.owners) == "table" and type(data.owners.list) == "table" and Extra.showOwners then
			Extra.showOwners(data.owners)
		end
		if type(data) == "table" and type(data.gifts) == "table" then
			Extra.adminGifts = data.gifts -- (the gift tracker: AdminService's log, by sender)
		end
		if type(data) == "table" and type(data.admins) == "table" and Extra.showAdmins then
			Extra.showAdmins(data.admins)
		end
		if type(data) == "table" and type(data.msg) == "string" then
			ui.admin.status.Text = data.msg
			if not ui.admin.modal.root.Visible then
				toast(data.msg)
			end
		end
		MenuController.refresh()
	end)
	-- an event starting or ending changes Home's chips
	for _, kind in ipairs(Config.Admin.Events) do
		ReplicatedStorage:GetAttributeChangedSignal("Event_" .. kind):Connect(MenuController.refresh)
	end

	MenuController.go("home")
	setShown(not State.isPlaying)
	-- every edge wears your spike trail's colour (Gui.setEdge), and changes with it
	local function wearTrail()
		Gui.setEdge(player:GetAttribute(COS.Attribute.Color), player:WaitForChild("PlayerGui"))
	end
	wearTrail()
	player:GetAttributeChangedSignal(COS.Attribute.Color):Connect(wearTrail)
	-- tell the server this device's UTC offset (the playtime day turns at the player's midnight),
	-- and again now and then in case daylight saving changes mid-session
	task.spawn(function()
		while true do
			Net.get("Profile"):FireServer("tz", Extra.localOffset())
			task.wait(600)
		end
	end)

	-- slow ticks: countdowns, the featured recruit and tips rotating
	local acc, tick = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		Extra.updateTour()
		-- the timeout window closes with the timeout (or its Close button)
		if swapMode and (not ui.swap.modal.root.Visible or not State.isPlaying or State.phase() ~= "Timeout") then
			closeSwap()
		end
		acc = acc + dt
		if acc < 0.25 or not shown then
			return
		end
		acc = 0
		tick = tick + 1
		if tick % 36 == 0 then
			ui.home.featured = ui.home.featured + 1
		end
		if tick % 40 == 0 then
			ui.home.tipText.Text = TIPS[(math.floor(tick / 40) % #TIPS) + 1]
		end
		if ui.match.modal.root.Visible and lobbies.mine then
			ui.match.status.Text = lobbyStatus(lobbies.mine)
		end
		if ui.cups and ui.cups.modal.root.Visible then
			Extra.refreshCups() -- the time left on each cup, and the next set when they change
		end
		if screen == "match" and lobbies.mine then
			refreshMatchScreen(profile()) -- the countdown on your queue's card
		end
		-- countdowns: the events on Home and in the admin panel, the daily reward's wait
		if tick % 4 == 0 then
			if screen == "home" then
				Extra.refreshHome(profile())
			end
			if ui.daily.modal.root.Visible then
				Extra.refreshDaily(profile())
			end
			if ui.playtime and ui.playtime.modal.root.Visible then
				Extra.refreshPlaytime(profile())
			end
			if ui.admin.modal.root.Visible then
				Extra.refreshAdmin()
			end
		end
		if tick % 36 == 0 then
			MenuController.refresh()
		end
	end)
end

return MenuController
