-- Custom lobbies: the rules, shared so the headless tests run them. The server (LobbyService)
-- holds the lobbies and the menus draw them; neither decides anything this module doesn't.
--   * a lobby has a host, a mode (1v1 to 3v3), a privacy, "fill with bots", a bot level and two
--     sides (Home, Away) of up to `mode` players each
--   * Public lobbies are open to anyone (in any server, Config.Lobby.Global); Friends lobbies
--     are only seen and joined by the host's Roblox friends; Private lobbies are listed with a
--     lock and need the password
--   * other servers see a lobby as its view (Lobbies.view: no password) and list it, and Quick
--     Match goes to a fuller queue in another server (Lobbies.pickQuickRemote)
--   * with "fill with bots" the host can start any time (bots take the empty spots); without it
--     both sides have to be full
--   * a lobby plays on the court it picked, or on the next court in the rotation
--   * Quick Match joins the fullest open public quick lobby of that mode, or opens one; it starts
--     when it's full, or when its first player presses Start with bots
--   * the host of a custom lobby can pick the character each bot spot plays, on both teams, from
--     the whole roster (owned or not; the owner: "you can now pick what characters you want each
--     team to have even if you dont have them. only thing is that you cannot pick your own
--     character. you need to own it"): every player still plays their own character
-- It also holds the AFK rule: idle time only counts while the ball is live.

local Config = require(script.Parent.Config)
local Characters = require(script.Parent.Characters)
local Cups = require(script.Parent.Cups)
local Halloween = require(script.Parent.Halloween)
local Roster = require(script.Parent.Roster)
local Mutators = require(script.Parent.Mutators)
local Story = require(script.Parent.Story)
local Winter = require(script.Parent.Winter)

local Lobbies = {}
local L = Config.Lobby
local SIDES = { "Home", "Away" }

local PRIVACY = {}
for _, p in ipairs(L.Privacy) do
	PRIVACY[p] = true
end

-- Passwords are letters and digits only, never shown to anyone but the host.
function Lobbies.cleanPassword(raw)
	if type(raw) ~= "string" then
		return ""
	end
	return (raw:gsub("[^%w]", "")):sub(1, L.PasswordMax)
end

-- A lobby's match rules, made safe (Config.Match.Custom): the points a set is played to, win
-- by 2 or 1, the sets (1, or best of 3 or 5) and the timeouts per set. Anything missing or bad
-- is the default Quick Match plays.
function Lobbies.rules(raw)
	raw = type(raw) == "table" and raw or {}
	local M, MC = Config.Match, Config.Match.Custom
	local points = tonumber(raw.points)
	if not points or points ~= points then
		points = M.PointsPerSet
	end
	local timeouts = tonumber(raw.timeouts)
	if not timeouts or timeouts ~= timeouts then
		timeouts = Config.Timeout.PerSet
	end
	local sets = 1
	for _, n in ipairs(MC.Sets) do
		if tonumber(raw.sets) == n then
			sets = n
		end
	end
	return {
		points = math.clamp(math.floor(points), MC.PointsMin, MC.PointsMax),
		winBy = tonumber(raw.winBy) == 1 and 1 or M.WinBy,
		sets = sets,
		timeouts = math.clamp(math.floor(timeouts), 0, MC.TimeoutsMax),
	}
end

-- Settings from a client, made safe. Returns the settings, or nil and a reason ("password").
function Lobbies.settings(raw)
	raw = type(raw) == "table" and raw or {}
	local mode = tonumber(raw.mode)
	if mode ~= 1 and mode ~= 2 and mode ~= 3 then
		mode = Config.Match.DefaultTeamSize
	end
	local s = {
		mode = mode,
		privacy = PRIVACY[raw.privacy] and raw.privacy or "Public",
		fill = raw.fill ~= false,
		botTier = Characters.isTier(raw.botTier) and raw.botTier or Config.Match.DefaultBotTier,
		court = Config.Courts.List[raw.court] and raw.court or Config.Courts.Rotate,
	}
	local rules = Lobbies.rules(raw)
	s.points, s.winBy, s.sets, s.timeouts = rules.points, rules.winBy, rules.sets, rules.timeouts
	s.mutators = Mutators.clean(raw.mutators) -- (match modifiers: "" for the usual game)
	if s.privacy == "Private" then
		local pw = Lobbies.cleanPassword(raw.password)
		if #pw < L.PasswordMin then
			return nil, "password"
		end
		s.password = pw
	end
	return s
end

function Lobbies.new(id, hostId, hostName, settings)
	local l = { id = id, host = hostId, hostName = hostName, Home = {}, Away = {}, state = "Open" }
	l.picks = Lobbies.cleanPicks(nil)
	Lobbies.configure(l, settings)
	return l
end

------------------------------------------------------------------------------------------
-- the host's character picks for the bot spots
------------------------------------------------------------------------------------------

-- Picks by spot: picks.Home[3] is the character the third Home spot plays when a bot fills it
-- ("" for a random one). Anything that isn't a roster character is dropped.
function Lobbies.cleanPicks(raw)
	raw = type(raw) == "table" and raw or {}
	local out = {}
	for _, side in ipairs(SIDES) do
		local list = type(raw[side]) == "table" and raw[side] or {}
		out[side] = {}
		for i = 1, 3 do
			local id = list[i]
			out[side][i] = (type(id) == "string" and Roster.get(id)) and id or ""
		end
	end
	return out
end

-- Whether this lobby takes picks: a custom lobby (not Quick Match, a tournament, a Halloween Match
-- or practice).
function Lobbies.canPick(l)
	return not l.quick and not l.cup and not l.event and not l.practice and not l.tutorial and not l.story and not l.winter
end

-- The host sets one spot (id "" or nil for a random bot). Returns whether it changed anything.
function Lobbies.setPick(l, side, spot, id)
	if not Lobbies.canPick(l) or l.state ~= "Open" or (side ~= "Home" and side ~= "Away") then
		return false
	end
	spot = tonumber(spot)
	if not spot or spot ~= math.floor(spot) or spot < 1 or spot > l.mode then
		return false
	end
	if id == nil or id == "" then
		id = ""
	elseif type(id) ~= "string" or not Roster.get(id) then
		return false
	end
	l.picks = l.picks or Lobbies.cleanPicks(nil)
	if l.picks[side][spot] == id then
		return false
	end
	l.picks[side][spot] = id
	return true
end

-- The characters the bots on each side play, in spot order: the picks of the spots past the
-- players on it (players fill a side from the top, so a player joining covers that spot's pick).
function Lobbies.botPicks(l)
	local out = { Home = {}, Away = {} }
	if l.story then
		-- a story stage's own teams: your teammates and the other side (Story.picks)
		return Story.picks(Story.stage(l.story.key))
	end
	if l.winter then
		-- a Winter Match: Jaja and the rival of the day it was made across the net (Winter.picks)
		return Winter.picks(l.winter.rival, l.winter.diff)
	end
	if not Lobbies.canPick(l) or not l.picks then
		return out
	end
	out.host = l.host -- (whose skins the picked bots wear: TeamService.assign)
	for _, side in ipairs(SIDES) do
		for i = #l[side] + 1, l.mode do
			local id = l.picks[side][i]
			if id and id ~= "" then
				table.insert(out[side], id)
			end
		end
	end
	return out
end

-- Which of `picks` (character ids, in order) a bot playing `role` takes: the first one not in
-- `used` made for that role, else the first one not in `used` at all. Returns the id or nil.
function Lobbies.pickFor(picks, role, used)
	local want = role == "Solo" and "WS" or role
	local first = nil
	for _, id in ipairs(picks or {}) do
		if not used[id] then
			local c = Roster.get(id)
			if c and c.Role == want then
				return id
			end
			first = first or id
		end
	end
	return first
end

function Lobbies.count(l)
	return #l.Home + #l.Away
end

function Lobbies.capacity(l)
	return l.mode * 2
end

-- The side a player is on (and their slot), or nil.
function Lobbies.teamOf(l, userId)
	for _, side in ipairs(SIDES) do
		for i, u in ipairs(l[side]) do
			if u == userId then
				return side, i
			end
		end
	end
	return nil, nil
end

-- Whether this player sees the lobby in the list (its members always do; nobody else sees a
-- hidden one, like a tutorial).
function Lobbies.visible(l, userId, isFriend)
	if l.host == userId or Lobbies.teamOf(l, userId) then
		return true
	end
	if l.hidden then
		return false
	end
	if l.privacy == "Friends" then
		return isFriend == true
	end
	return true
end

-- Whether this player may join now. Returns ok and, if not, why: "started", "full", "friends"
-- or "password".
function Lobbies.canJoin(l, userId, password, isFriend)
	if Lobbies.teamOf(l, userId) then
		return true
	end
	if l.state ~= "Open" or l.hidden then
		return false, "started"
	end
	if Lobbies.count(l) >= Lobbies.capacity(l) then
		return false, "full"
	end
	if l.privacy == "Friends" and not isFriend then
		return false, "friends"
	end
	if l.privacy == "Private" and Lobbies.cleanPassword(password) ~= l.password then
		return false, "password"
	end
	return true
end

-- Seat a player: on `want` if it has room, else on the emptier side. Returns the side or nil.
function Lobbies.seat(l, userId, want)
	local cur = Lobbies.teamOf(l, userId)
	if cur then
		return cur
	end
	if (want == "Home" or want == "Away") and #l[want] < l.mode then
		table.insert(l[want], userId)
		return want
	end
	local order = SIDES
	if #l.Away < #l.Home then
		order = { "Away", "Home" }
	end
	for _, side in ipairs(order) do
		if #l[side] < l.mode then
			table.insert(l[side], userId)
			return side
		end
	end
	return nil
end

-- Move a player to the other side if it has room.
function Lobbies.swap(l, userId)
	local side, i = Lobbies.teamOf(l, userId)
	if not side then
		return false
	end
	local other = side == "Home" and "Away" or "Home"
	if #l[other] >= l.mode then
		return false
	end
	table.remove(l[side], i)
	table.insert(l[other], userId)
	return true
end

-- The host moves a player to the other team (the owner: "custom match host can switch around
-- player teams"): into the other team when it has room, else swapped with the player in the same
-- spot there (or its last one). Returns whether anything moved.
function Lobbies.hostMove(l, userId)
	local side, i = Lobbies.teamOf(l, userId)
	if not side or l.state ~= "Open" or l.quick or l.cup or l.event then
		return false
	end
	local other = side == "Home" and "Away" or "Home"
	if #l[other] < l.mode then
		table.remove(l[side], i)
		table.insert(l[other], userId)
		return true
	end
	local j = math.min(i, #l[other])
	if j < 1 then
		return false
	end
	l[side][i], l[other][j] = l[other][j], l[side][i]
	return true
end

-- Take a player out; the host passes to the next member. Returns true when nobody is left.
function Lobbies.remove(l, userId)
	local side, i = Lobbies.teamOf(l, userId)
	if side then
		table.remove(l[side], i)
	end
	if l.host == userId then
		l.host = l.Home[1] or l.Away[1]
	end
	return Lobbies.count(l) == 0
end

-- Apply new settings. A smaller mode keeps whoever still fits (anyone who doesn't, newest first,
-- moves to the other side if there's room, else is dropped; never the host). Returns the
-- dropped players.
function Lobbies.configure(l, s)
	l.mode, l.privacy, l.password, l.fill, l.botTier, l.court = s.mode, s.privacy, s.password, s.fill, s.botTier, s.court
	l.points, l.winBy, l.sets, l.timeouts = s.points, s.winBy, s.sets, s.timeouts
	l.mutators = s.mutators or ""
	local out = {}
	for _, side in ipairs(SIDES) do
		local i = #l[side]
		while #l[side] > l.mode and i >= 1 do
			if l[side][i] ~= l.host then
				table.insert(out, table.remove(l[side], i))
			end
			i = i - 1
		end
	end
	local dropped = {}
	for _, u in ipairs(out) do
		if not Lobbies.seat(l, u) then
			table.insert(dropped, u)
		end
	end
	return dropped
end

-- Whether the host can start. Returns ok and, if not, why: "started", "empty" or "teams".
function Lobbies.canStart(l)
	if l.state ~= "Open" then
		return false, "started"
	end
	if Lobbies.count(l) == 0 then
		return false, "empty"
	end
	if not l.fill and (#l.Home < l.mode or #l.Away < l.mode) then
		return false, "teams"
	end
	return true
end

-- The court a lobby plays on: its pick, or (Rotate, and every Quick Match) the court after
-- `last` in Config.Courts.Rotation (the first when `last` isn't in it).
function Lobbies.courtFor(l, last)
	local C = Config.Courts
	if not l.quick and C.List[l.court] then
		return l.court
	end
	local n = #C.Rotation
	for i, id in ipairs(C.Rotation) do
		if id == last then
			return C.Rotation[i % n + 1]
		end
	end
	return C.Rotation[1]
end

-- The bot tier of a new player's next Quick Match (Match.NewPlayerTiers), by the matches they've
-- played; nil once they're past them. A party: the matches of each, new only when all of them are, at
-- the newest one's tier.
function Lobbies.newPlayerTier(played)
	local tiers = Config.Match.NewPlayerTiers
	local least = nil
	for _, n in ipairs(played) do
		if n >= #tiers then
			return nil
		end
		least = math.min(least or n, n)
	end
	return least and tiers[least + 1] or nil
end

-- A Quick Match's bot level: the strongest of its players' character tiers, kept between
-- Match.QuickBotFloor and QuickBotCeiling.
function Lobbies.quickBotTier(tiers)
	local M = Config.Match
	local lo = Characters.tierIndex(M.QuickBotFloor) or 1
	local hi = Characters.tierIndex(M.QuickBotCeiling) or #Config.Tiers
	local best = lo
	for _, t in ipairs(tiers) do
		local i = Characters.tierIndex(t)
		if i and i > best then
			best = i
		end
	end
	return Config.Tiers[math.clamp(best, lo, hi)]
end

-- The side with room for `need` players together (a party: Party), the emptier first; or nil.
function Lobbies.roomFor(l, need)
	need = need or 1
	local order = #l.Away < #l.Home and { "Away", "Home" } or SIDES
	for _, side in ipairs(order) do
		if #l[side] + need <= l.mode then
			return side
		end
	end
	return nil
end

-- The Quick Match lobby to join for a mode: the fullest open public quick lobby with room
-- (oldest first on a tie), or nil. ranked: only ranked queues (or only unranked); need: a party's
-- size, all on one side. Returns the lobby and that side.
function Lobbies.pickQuick(list, mode, ranked, need)
	local best, bestSide = nil, nil
	for _, l in ipairs(list) do
		local side = l.quick and l.state == "Open" and l.mode == mode and l.privacy == "Public" and (l.ranked == true) == (ranked == true) and Lobbies.roomFor(l, need) or nil
		if side then
			if not best or Lobbies.count(l) > Lobbies.count(best) or (Lobbies.count(l) == Lobbies.count(best) and l.id < best.id) then
				best, bestSide = l, side
			end
		end
	end
	return best, bestSide
end

-- What a player sees of a lobby in the list.
function Lobbies.summary(l, viewerId)
	return {
		id = l.id,
		host = l.host,
		hostName = l.hostName,
		cup = l.cup and { key = l.cup.key, name = l.cup.name, round = l.cup.round } or nil,
		event = l.event and { diff = l.event.diff, stage = l.event.stage } or nil,
		story = l.story and l.story.key or nil,
		winter = l.winter and l.winter.diff or nil,
		mode = l.mode,
		privacy = l.privacy,
		locked = l.privacy == "Private",
		fill = l.fill,
		botTier = l.botTier,
		court = l.court,
		points = l.points,
		winBy = l.winBy,
		sets = l.sets,
		timeouts = l.timeouts,
		mutators = l.mutators,
		count = Lobbies.count(l),
		capacity = Lobbies.capacity(l),
		picks = Lobbies.canPick(l) and l.picks or nil,
		state = l.state,
		quick = l.quick == true,
		ranked = l.ranked == true,
		mine = Lobbies.teamOf(l, viewerId) ~= nil,
	}
end

-- A Halloween Match run as plain data (teleport data: string keys), or nil.
function Lobbies.exportEvent(ev)
	if not ev then
		return nil
	end
	local hands = {}
	for u, cards in pairs(ev.hands or {}) do
		hands[tostring(u)] = Halloween.encode(cards)
	end
	return { diff = ev.diff, stage = ev.stage, hands = hands, ai = Halloween.encode(ev.ai) }
end

-- A run back from teleport data (it passes through the client: everything is checked), its picks
-- for this stage done.
function Lobbies.importEvent(data)
	if type(data) ~= "table" or not Halloween.difficulty(data.diff) then
		return nil
	end
	local ev = { diff = data.diff, stage = math.clamp(math.floor(tonumber(data.stage) or 1), 1, Config.Halloween.Stages), hands = {}, ai = Halloween.cleanHand(Halloween.parse(data.ai)), ready = true }
	if type(data.hands) == "table" then
		for u, s in pairs(data.hands) do
			local id = tonumber(u)
			if id then
				ev.hands[id] = Halloween.cleanHand(Halloween.parse(s))
			end
		end
	end
	return ev
end

-- The lobby as plain data for a teleport to its own server.
function Lobbies.export(l)
	local out = { mode = l.mode, privacy = l.privacy, password = l.password, fill = l.fill, botTier = l.botTier, court = l.court, points = l.points, winBy = l.winBy, sets = l.sets, timeouts = l.timeouts, mutators = l.mutators, host = l.host, hostName = l.hostName, quick = l.quick == true, ranked = l.ranked == true, practice = l.practice == true, tutorial = l.tutorial == true, drill = l.drill, cup = l.cup and { key = l.cup.key, round = l.cup.round, mods = l.cup.mods } or nil, event = Lobbies.exportEvent(l.event), story = l.story and { key = l.story.key } or nil, trial = l.trial == true or nil, winter = l.winter and { diff = l.winter.diff, rival = l.winter.rival } or nil, picks = l.picks, Home = {}, Away = {} }
	for _, side in ipairs(SIDES) do
		for _, u in ipairs(l[side]) do
			table.insert(out[side], u)
		end
	end
	return out
end

-- Rebuild an exported lobby (teleport data passes through the client, so check everything).
-- The sides come back empty with `expected` listing who should arrive and on which side.
function Lobbies.import(data, id)
	if type(data) ~= "table" then
		return nil
	end
	local raw = { mode = data.mode, privacy = data.privacy, fill = data.fill, botTier = data.botTier, court = data.court, password = data.password, points = data.points, winBy = data.winBy, sets = data.sets, timeouts = data.timeouts, mutators = data.mutators }
	local s = Lobbies.settings(raw)
	if not s then
		raw.privacy = "Public"
		s = Lobbies.settings(raw)
	end
	local l = Lobbies.new(id, tonumber(data.host), type(data.hostName) == "string" and data.hostName:sub(1, 40) or "Host", s)
	l.quick = data.quick == true
	-- the first-match trial (each player is checked again as it starts: ProfileService.trialDue)
	l.trial = data.trial == true or nil
	if l.trial then
		l.hidden = true
	end
	l.ranked = data.ranked == true or nil -- (no bots in a ranked match: its fill stays off)
	if l.ranked then
		l.fill = false
	end
	l.picks = Lobbies.cleanPicks(data.picks)
	-- a practice lobby (a drill, or the tutorial's four) stays hidden on its own server too
	if data.practice == true then
		l.practice = true
		l.hidden = true
		l.tutorial = data.tutorial == true or nil
		l.drill = type(data.drill) == "string" and data.drill:sub(1, 16) or nil
	end
	-- a tournament run (Cups) goes on in the new server: hidden like practice
	if type(data.cup) == "table" and Cups.cup(data.cup.key) then
		local c = Cups.cup(data.cup.key)
		l.cup = { key = c.Key, name = c.Name, round = math.clamp(math.floor(tonumber(data.cup.round) or 1), 1, Config.Tournament.Rounds), mods = Cups.encode(Cups.parse(data.cup.mods)) }
		l.hidden = true
	end
	-- a Halloween Match run (its hands and stage) too
	l.event = Lobbies.importEvent(data.event)
	if l.event then
		l.hidden = true
	end
	-- a story stage too (the reward still checks the stage is open to that player: Story.record)
	if type(data.story) == "table" and Story.isMatch(Story.stage(data.story.key)) then
		l.story = { key = data.story.key }
		l.hidden = true
	end
	-- a Winter Match too (what it pays is the arriving server's to work out: ProfileService.winterMatch)
	if type(data.winter) == "table" and Winter.difficulty(data.winter.diff) then
		l.winter = { diff = data.winter.diff, rival = Config.Winter.Rivals[tonumber(data.winter.rival) or 0] and tonumber(data.winter.rival) or nil }
		l.hidden = true
	end
	l.expected = {}
	for _, side in ipairs(SIDES) do
		local list = type(data[side]) == "table" and data[side] or {}
		for i = 1, math.min(#list, s.mode) do
			local u = tonumber(list[i])
			if u then
				l.expected[u] = side
			end
		end
	end
	return l
end

------------------------------------------------------------------------------------------
-- across servers (Config.Lobby.Global): a lobby as the other servers see it
------------------------------------------------------------------------------------------

-- The lobby as plain data for the other servers (the shared list and its host's messages): the
-- settings, state, countdown and members with their names (nameOf(userId)). Never the password.
-- The server adds `v`, its version (it counts up with every change).
function Lobbies.view(l, nameOf)
	local v = { mode = l.mode, privacy = l.privacy, fill = l.fill, botTier = l.botTier, court = l.court, points = l.points, winBy = l.winBy, sets = l.sets, timeouts = l.timeouts, mutators = l.mutators, quick = l.quick == true, ranked = l.ranked == true, state = l.state, host = l.host, hostName = l.hostName, startsAt = l.startsAt, Home = {}, Away = {} }
	for _, side in ipairs(SIDES) do
		for _, u in ipairs(l[side]) do
			table.insert(v[side], { id = u, name = nameOf(u) })
		end
	end
	return v
end

local function viewList(view, side)
	local list = type(view) == "table" and view[side]
	return type(list) == "table" and list or {}
end

-- A view as one string in a fixed order: the same lobby gives the same string (JSON's key order
-- isn't promised), so a server knows when it changed.
function Lobbies.viewKey(view)
	local parts = {}
	for _, k in ipairs({ "mode", "privacy", "fill", "botTier", "court", "points", "winBy", "sets", "timeouts", "mutators", "quick", "ranked", "state", "host", "hostName", "startsAt" }) do
		table.insert(parts, tostring(view[k]))
	end
	for _, side in ipairs(SIDES) do
		table.insert(parts, side)
		for _, m in ipairs(viewList(view, side)) do
			table.insert(parts, tostring(m.id) .. "=" .. tostring(m.name))
		end
	end
	return table.concat(parts, "|")
end

-- The side a player sits on in a view, or nil.
function Lobbies.viewSide(view, userId)
	for _, side in ipairs(SIDES) do
		for _, m in ipairs(viewList(view, side)) do
			if type(m) == "table" and m.id == userId then
				return side
			end
		end
	end
	return nil
end

function Lobbies.viewCount(view)
	return #viewList(view, "Home") + #viewList(view, "Away")
end

-- What a player sees of another server's lobby in the list (Lobbies.summary of a view); `id` is
-- its global id.
function Lobbies.remoteSummary(view, gid, viewerId)
	local mode = tonumber(view.mode) or 1
	return {
		id = gid,
		host = view.host,
		hostName = type(view.hostName) == "string" and view.hostName or "Host",
		mode = mode,
		privacy = view.privacy,
		locked = view.privacy == "Private",
		fill = view.fill == true,
		botTier = view.botTier,
		court = view.court,
		points = view.points,
		winBy = view.winBy,
		sets = view.sets,
		timeouts = view.timeouts,
		mutators = type(view.mutators) == "string" and Mutators.clean(view.mutators) or "",
		count = Lobbies.viewCount(view),
		capacity = mode * 2,
		state = view.state,
		quick = view.quick == true,
		ranked = view.ranked == true,
		mine = Lobbies.viewSide(view, viewerId) ~= nil,
		remote = true,
	}
end

-- Your lobby when it's another server's (the list's `mine`): "Joining" until its host's server
-- says yes. Never yours to host: a lobby's host is always in its own server.
function Lobbies.remoteMine(view, gid, viewerId, pending)
	local s = Lobbies.remoteSummary(view, gid, viewerId)
	s.isHost = false
	s.side = Lobbies.viewSide(view, viewerId)
	s.startsAt = tonumber(view.startsAt)
	if pending then
		s.state = "Joining"
	end
	for _, side in ipairs(SIDES) do
		s[side] = {}
		for _, m in ipairs(viewList(view, side)) do
			if type(m) == "table" then
				table.insert(s[side], { id = m.id, name = type(m.name) == "string" and m.name or "...", host = m.id == view.host })
			end
		end
	end
	return s
end

-- Quick Match across servers. `best` is this server's own pick (Lobbies.pickQuick, or nil) and
-- `others` the other servers' lobbies ({ gid, view }). Returns the gid of a quick lobby elsewhere
-- that has more players than `best` (the fullest; on a tie the one starting first) and at least
-- `lead` seconds before it starts, or nil to stay in this server.
function Lobbies.pickQuickRemote(best, others, mode, now, lead, ranked)
	local pick, pickN, pickAt = nil, best and Lobbies.count(best) or 0, math.huge
	for _, o in ipairs(others) do
		local v = o.view
		if type(v) == "table" and v.quick == true and (v.ranked == true) == (ranked == true) and v.state == "Open" and tonumber(v.mode) == mode and v.privacy == "Public" then
			local n = Lobbies.viewCount(v)
			local at = tonumber(v.startsAt) or math.huge -- (no countdown: it waits until it's full)
			if n < mode * 2 and at - now >= lead and (n > pickN or (pick ~= nil and n == pickN and at < pickAt)) then
				pick, pickN, pickAt = o.gid, n, at
			end
		end
	end
	return pick
end

-- AFK: add `dt` of idle time. Input resets it; it only builds while the ball is live. Returns
-- the new idle time and whether the player is now AFK.
-- Whether a match is called off: no human on court and none about to join, and either nobody
-- who could come back (benched: AFK but still in the server) or someone waiting for the court
-- (the owner: "sometimes i get stuck here", "it gets stuck in queue": players who went AFK and
-- queued again waited behind their own match, played out by their AIs to the end of the set).
-- A character change in a timeout: does the player move to the new character's role? (the owner:
-- "when i switch characters to setter and such in the matches, it doesnt update my roles"). mine:
-- their role now; want: the new character's; holder: "bot", "player" or nil (nobody on the team
-- plays it, e.g. 1v1's Solo). "same", "swap" (trade spots with the AI there), "taken" (a player
-- has it: they stay) or "none".
function Lobbies.roleTrade(mine, want, holder)
	if mine == want then
		return "same"
	elseif holder == "bot" then
		return "swap"
	elseif holder == "player" then
		return "taken"
	end
	return "none"
end

function Lobbies.shouldAbort(humans, pending, benched, waiting)
	if humans > 0 or pending > 0 then
		return false
	end
	return benched == 0 or waiting > 0
end

function Lobbies.idle(idle, dt, phase, active)
	if active then
		return 0, false
	end
	if not Config.Afk.Phases[phase] then
		return idle, false
	end
	idle = idle + dt
	return idle, idle >= Config.Afk.Timeout
end

-- Timeout pressed (T, Select or the corner button) by entity `id`, whose team has `left`
-- timeouts this set; `pending` is the call waiting for the next dead ball ({ team, name, id }) or
-- nil. Returns what the press does: "call" one for the next dead ball, "cancel" your own call
-- (pressed again before it starts: called off, and not used up), or "ready" (in the timeout
-- itself: the same as its Ready button); or nil and why not ("taken": someone else's call is
-- waiting, "none": no timeouts left).
function Lobbies.timeoutPress(pending, phase, id, left)
	if phase == "Intermission" or phase == "PreMatch" or phase == "MatchEnd" then
		return nil
	end
	if pending then
		if pending.id == id then
			return "cancel"
		end
		return nil, "taken"
	end
	if phase == "Timeout" then
		return "ready"
	end
	if (left or 0) <= 0 then
		return nil, "none"
	end
	return "call"
end

return Lobbies
