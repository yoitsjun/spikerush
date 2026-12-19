-- What players do, as counts (the owner, 2026-12-19: "monitors player actions, so you can see what
-- players like and what they ignore"). This module is the sums; WatchService feeds it.
--
-- Everything is a key: "screen:Shop", "mode:Ranked", "do:Recruit". A day's document holds, per key:
--   reach / reachNew   players who touched it that day (New: on their first day in the game)
--   back / backNew     of the players who touched it the day before, how many are back today
--   time               seconds spent on it (screens and modes)
--   opens              times it was opened, done or started
--   exit / exitNew     times it was the last thing before leaving the game
--   done / quit / forfeit   how a mode's matches ended for each player in them
--   chars              matches started as each character
-- and players / playersNew / returned / returnedNew, the day's totals. No player is named anywhere:
-- the only thing kept for a player is today's list of keys, in their own profile (profile.watch).

local Watch = {}

Watch.Groups = { "reach", "reachNew", "back", "backNew", "time", "opens", "exit", "exitNew", "done", "quit", "forfeit", "chars" }
Watch.Totals = { "players", "playersNew", "returned", "returnedNew" }
Watch.MaxKeys = 400 -- keys a group holds (a client names its own screens: no flooding the store)
Watch.MaxSeen = 120 -- keys a profile's day holds

-- Requests that aren't a player choosing something: never counted.
local IGNORE = {
	Profile = { get = true, funnel = true, tz = true, settings = true, patchSeen = true, trialSeen = true, stop = true, restorePasses = true, adminMaxAll = true, adminBreak = true, discordCode = true, profileOf = true },
	Lobby = { list = true, rejoin = true, home = true, move = true, settings = true, pickReady = true, banLock = true, forgetRanked = true },
	Clan = { get = true, list = true },
	Party = { get = true, list = true },
	Lounge = { get = true, leave = true },
}

-- What a request is called in the report; one that isn't here goes by its own name.
local NAMES = {
	["Profile.spin"] = "Recruit", ["Profile.autoroll"] = "Auto recruit", ["Profile.autosell"] = "Auto sell",
	["Profile.upgrade"] = "Level up a character", ["Profile.breakthrough"] = "Breakthrough",
	["Profile.select"] = "Change character", ["Profile.teamPick"] = "Team character", ["Profile.favorite"] = "Favorite a character",
	["Profile.equip"] = "Equip a cosmetic", ["Profile.look"] = "Style a character", ["Profile.skin"] = "Put on a skin",
	["Profile.sellChar"] = "Sell a character", ["Profile.sellFragment"] = "Sell fragments", ["Profile.favor"] = "Favor exchange",
	["Profile.sTicket"] = "Use an S ticket", ["Profile.pityPick"] = "Pick the S+ pity", ["Profile.entrance"] = "Pick an entrance rank",
	["Profile.missionCheckin"] = "Mission check-in", ["Profile.missionClaim"] = "Claim a mission", ["Profile.masteryClaim"] = "Claim mastery",
	["Profile.code"] = "Use a code", ["Profile.daily"] = "Daily reward", ["Profile.gift"] = "Playtime gift", ["Profile.group"] = "Group reward",
	["Profile.liked"] = "Like reward", ["Profile.favorited"] = "Favorite reward", ["Profile.discordVerify"] = "Discord reward",
	["Profile.patchClaim"] = "Patch notes reward", ["Profile.watchAd"] = "Watch an ad", ["Profile.skipTutorial"] = "Skip the tutorial",
	["Profile.room"] = "Decorate the room", ["Profile.grave"] = "Edit the gravestone", ["Profile.exchange"] = "Exchange currency",
	["Profile.boostBuy"] = "Buy a boost with Gold", ["Profile.luckyTrade"] = "Trade for Lucky spins", ["Profile.buy"] = "Open a Robux purchase",
	["Profile.perkBuy"] = "Open a custom perk purchase", ["Profile.perkSet"] = "Set a custom perk", ["Profile.perkCrop"] = "Crop a custom sound",
	["Profile.winLogin"] = "Winter login", ["Profile.winQuest"] = "Winter quest", ["Profile.winMission"] = "Winter mission",
	["Profile.winShop"] = "Winter shop", ["Profile.winSpin"] = "Winter recruit", ["Profile.winAdvent"] = "Advent calendar",
	["Profile.winAdventPick"] = "Advent pick", ["Profile.winPass"] = "Battle pass reward",
	["Profile.hwSpin"] = "Halloween recruit", ["Profile.hwScout"] = "Halloween scout", ["Profile.hwShop"] = "Halloween shop",
	["Lobby.create"] = "Create a lobby", ["Lobby.join"] = "Join a lobby", ["Lobby.leave"] = "Leave a lobby", ["Lobby.quick"] = "Queue quick match",
	["Lobby.ranked"] = "Queue ranked", ["Lobby.practice"] = "Start practice", ["Lobby.tutorial"] = "Start the tutorial", ["Lobby.cup"] = "Enter a tournament",
	["Lobby.story"] = "Play a story stage", ["Lobby.storyRead"] = "Read a story stage", ["Lobby.winter"] = "Enter a winter match",
	["Lobby.halloween"] = "Enter the Halloween match", ["Lobby.colosseumPath"] = "Pick a Colosseum path", ["Lobby.watch"] = "Spectate a match",
	["Lobby.rejoinRanked"] = "Rejoin a ranked match", ["Lobby.pick"] = "Pick in a lobby", ["Lobby.team"] = "Switch team", ["Lobby.start"] = "Start a lobby",
	["Lobby.bots"] = "Fill with bots", ["Lobby.kick"] = "Kick from a lobby", ["Lobby.ban"] = "Ban a character",
	["Lounge.enter"] = "Enter the AFK Lounge", ["QuickChat.say"] = "Quick chat",
}

-- A request as a key, or nil when it isn't counted. `op` comes from the client: only a short plain
-- word passes, and WatchService only asks about remotes it listens to.
function Watch.request(remote, op)
	if type(op) ~= "string" or #op > 24 or string.find(op, "^%a+$") == nil then
		return nil
	end
	local skip = IGNORE[remote]
	if skip and skip[op] then
		return nil
	end
	return "do:" .. (NAMES[remote .. "." .. op] or (remote .. " " .. op))
end

-- Whether a request has a name of its own here (the sim checks the server's requests all do).
function Watch.known(remote, op)
	return NAMES[remote .. "." .. op] ~= nil or (IGNORE[remote] ~= nil and IGNORE[remote][op] == true)
end

-- A screen's name from the client as a key, or nil.
function Watch.screen(name)
	if type(name) ~= "string" or #name < 2 or #name > 32 or string.find(name, "^[%a][%w ]*$") == nil then
		return nil
	end
	return "screen:" .. string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
end

-- The mode a lobby plays.
function Watch.mode(l)
	if l.practice then
		return l.tutorial and "mode:Tutorial drills" or "mode:Practice"
	elseif l.tutorial then
		return "mode:Tutorial match"
	elseif l.trial then
		return "mode:Trial match"
	elseif l.cup then
		return "mode:Tournament"
	elseif l.story then
		return "mode:Story"
	elseif l.winter then
		return "mode:Winter match"
	elseif l.event then
		return "mode:Halloween match"
	elseif l.ranked then
		return "mode:Ranked"
	elseif l.quick then
		return "mode:Quick match"
	end
	return "mode:Custom lobby"
end

function Watch.newDoc()
	local d = { v = 1, n = {} }
	for _, g in ipairs(Watch.Groups) do
		d[g] = {}
	end
	for _, k in ipairs(Watch.Totals) do
		d.n[k] = 0
	end
	return d
end

local function size(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

function Watch.add(doc, group, key, n)
	local g = doc[group]
	if g[key] == nil and size(g) >= Watch.MaxKeys then
		return
	end
	g[key] = (g[key] or 0) + (n or 1)
end

function Watch.total(doc, key, n)
	doc.n[key] = (doc.n[key] or 0) + (n or 1)
end

-- Whether a document has anything in it.
function Watch.empty(doc)
	for _, g in ipairs(Watch.Groups) do
		if next(doc[g]) ~= nil then
			return false
		end
	end
	for _, k in ipairs(Watch.Totals) do
		if (doc.n[k] or 0) > 0 then
			return false
		end
	end
	return true
end

-- `into` (what the store holds, or nil) with `from` added: a new document, whole numbers only.
function Watch.merge(into, from)
	local out = Watch.newDoc()
	for _, d in ipairs({ type(into) == "table" and into or {}, from }) do
		for _, g in ipairs(Watch.Groups) do
			for key, v in pairs(type(d[g]) == "table" and d[g] or {}) do
				if type(key) == "string" and type(v) == "number" and v == v then
					Watch.add(out, g, key, math.floor(v + 0.5))
				end
			end
		end
		for _, k in ipairs(Watch.Totals) do
			local v = type(d.n) == "table" and d.n[k] or 0
			Watch.total(out, k, type(v) == "number" and v or 0)
		end
	end
	return out
end

-- The day turns at 10:00 UTC (early morning in the Americas): at UTC midnight the evening crowd is
-- still on, and all of them would count as having come back the next day.
Watch.DayStart = 10 * 3600
function Watch.day(t)
	return math.floor((t - Watch.DayStart) / 86400)
end

-- The part a profile keeps: { d = day, s = { key = true }, n = true on their first day }, or nil.
function Watch.clean(data)
	if type(data) ~= "table" or type(data.d) ~= "number" or type(data.s) ~= "table" then
		return nil
	end
	local out, count = { d = math.floor(data.d), s = {}, n = data.n == true or nil }, 0
	for key, v in pairs(data.s) do
		if type(key) == "string" and v == true and count < Watch.MaxSeen then
			out.s[key] = true
			count = count + 1
		end
	end
	return out
end

-- A player here on `day`: the watch to keep for them. A new day counts them in `doc`, and, if they
-- played the day before, credits what they touched then with bringing them back.
function Watch.visit(doc, w, day, isNew)
	if w and w.d == day then
		return w
	end
	Watch.total(doc, "players")
	if isNew then
		Watch.total(doc, "playersNew")
	end
	if w and w.d == day - 1 then
		Watch.total(doc, "returned")
		if w.n then
			Watch.total(doc, "returnedNew")
		end
		for key in pairs(w.s) do
			Watch.add(doc, "back", key)
			if w.n then
				Watch.add(doc, "backNew", key)
			end
		end
	end
	return { d = day, s = {}, n = isNew and true or nil }
end

-- The player touched `key` today. True the first time today.
function Watch.touch(doc, w, key)
	if w.s[key] or size(w.s) >= Watch.MaxSeen then
		return false
	end
	w.s[key] = true
	Watch.add(doc, "reach", key)
	if w.n then
		Watch.add(doc, "reachNew", key)
	end
	return true
end

return Watch
