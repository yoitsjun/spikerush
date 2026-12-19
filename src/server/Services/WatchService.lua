-- What players do and what they ignore (Watch has the sums and what each count means). It listens to
-- the requests the menus already send, the screen each client says it's on, and the matches.
--
-- Where it goes:
--   * the DataStore "VRWatch_v1", keys "<yyyy-mm-dd>/<shard>": counts only, no player is named.
--     tools/watch_report.py reads them. One write a server every FLUSH seconds (and at shutdown),
--     none from AFK Lounge servers: every AFK player has their own server, and writes add up over
--     the whole experience.
--   * Creator Hub > Analytics > Explore: FeatureUsed, ScreenTime, MatchOver, LeftFrom, broken down
--     by device, age and country there.
-- Developers aren't counted, and neither is Studio: a playtest there writes to the live stores.

local AnalyticsService = game:GetService("AnalyticsService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Watch = require(Shared.Watch)

local WatchService = {}
local reg

local STORE = "VRWatch_v1"
local SHARDS = 8
local FLUSH = 600
local MIN_SECONDS = 5 -- a shorter stay on a screen isn't sent to the dashboard
local HOP_TIME = 60 -- leaving this soon after a teleport started is a change of server, not an exit

local people = {} -- player -> { w, screen, since, spent, hop }
local docs = {} -- day -> the counts not stored yet
local match = nil -- { mode, keys, who = { [player] = clock }, over }
local closing = false
local lastScreen = {}

-- (Studio's WatchTest workspace attribute counts a playtest too: in memory, never stored or sent)
local live = not RunService:IsStudio()

local function counting()
	return live or workspace:GetAttribute("WatchTest") == true
end

local function doc()
	local day = Watch.day(os.time())
	docs[day] = docs[day] or Watch.newDoc()
	return docs[day], day
end

local function send(plr, name, value, f1, f2)
	if not live then
		return
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(plr, name, value, {
			[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = f1,
			[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = f2,
		})
	end)
end

-- The player's record, rolled over to today.
local function person(plr)
	local p = people[plr]
	if not p then
		return nil
	end
	local d, day = doc()
	if p.w.d ~= day then
		p.w = Watch.visit(d, p.w, day, false)
		p.profile.watch = p.w
	end
	return p, d
end

local function who(p)
	return p.w.n and "First day" or "Returning"
end

local function touch(plr, p, d, key)
	if Watch.touch(d, p.w, key) then
		reg.ProfileService.markDirty(plr)
		send(plr, "FeatureUsed", 1, key, who(p))
	end
end

-- Bank the time on the screen they're on, up to now.
local function bank(p, d)
	local now = os.clock()
	if p.screen then
		local secs = now - p.since
		Watch.add(d, "time", p.screen, secs)
		p.spent[p.screen] = (p.spent[p.screen] or 0) + secs
	end
	p.since = now
end

local function sendSpent(plr, p)
	for key, secs in pairs(p.spent) do
		if secs >= MIN_SECONDS then
			send(plr, "ScreenTime", math.floor(secs + 0.5), key, who(p))
			p.spent[key] = nil
		end
	end
end

-- A profile that loaded (ProfileService).
function WatchService.loaded(plr, profile)
	if not counting() or (profile.dev and live) or people[plr] or reg.LoungeService.isLoungeServer() then
		return
	end
	local isNew = ((profile.record and profile.record.matches) or 0) == 0 and (profile.playTime or 0) < 60
	local d, day = doc()
	profile.watch = Watch.visit(d, profile.watch, day, isNew)
	people[plr] = { w = profile.watch, profile = profile, since = os.clock(), spent = {} }
end

-- The player did something (a key from Watch.request).
function WatchService.did(plr, key)
	local p, d = person(plr)
	if p and key then
		Watch.add(d, "opens", key)
		touch(plr, p, d, key)
	end
end

-- The player is about to be teleported to another server of the game.
function WatchService.hop(list)
	for _, plr in ipairs(list) do
		if people[plr] then
			people[plr].hop = os.clock()
		end
	end
end

local function onScreen(plr, name)
	local now = os.clock()
	if lastScreen[plr] and now - lastScreen[plr] < 0.4 then
		return
	end
	lastScreen[plr] = now
	local key = Watch.screen(name)
	local p, d = person(plr)
	if not p or not key or key == p.screen then
		return
	end
	bank(p, d)
	touch(plr, p, d, key)
	-- (past a day's MaxSeen keys a name isn't counted: no client fills the store with made-up ones)
	p.screen = p.w.s[key] and key or nil
	if p.screen then
		Watch.add(d, "opens", key)
	end
end

------------------------------------------------------------------------------------------
-- matches
------------------------------------------------------------------------------------------

local function ended(plr, how)
	local t0 = match and match.who[plr]
	if not t0 then
		return
	end
	match.who[plr] = nil
	local p, d = person(plr)
	if not p then
		return
	end
	for _, key in ipairs(match.keys) do
		Watch.add(d, how, key)
		Watch.add(d, "time", key, os.clock() - t0)
	end
	send(plr, "MatchOver", math.floor(os.clock() - t0), match.keys[1], how)
end

-- A match (or a practice) starts on this server's court.
function WatchService.matchStart(lobby)
	match = { keys = { Watch.mode(lobby) }, who = {} }
	if lobby.story and type(lobby.story.key) == "string" then
		table.insert(match.keys, "mode:Story " .. lobby.story.key) -- (where the story loses people)
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local p, d = person(plr)
		if p and reg.LobbyService.isMember(lobby, plr) then
			match.who[plr] = os.clock()
			for _, key in ipairs(match.keys) do
				Watch.add(d, "opens", key)
				touch(plr, p, d, key)
			end
			local char = plr:GetAttribute("CharId")
			if type(char) == "string" and not lobby.practice then
				Watch.add(d, "chars", char)
			end
		end
	end
end

-- It was played to the end (or a team forfeited): leaving from here on isn't quitting.
function WatchService.matchOver(forfeit)
	if match then
		match.over = forfeit and "forfeit" or "done"
	end
end

-- The court is free again: whoever is still here saw it through, if it got to its end.
function WatchService.matchClosed()
	if not match then
		return
	end
	local list = {}
	for plr in pairs(match.who) do
		table.insert(list, plr)
	end
	for _, plr in ipairs(list) do
		ended(plr, match.over or "quit")
	end
	match = nil
end

------------------------------------------------------------------------------------------
-- leaving, and storing it
------------------------------------------------------------------------------------------

local function onLeaving(plr)
	local p, d = person(plr)
	lastScreen[plr] = nil
	if not p then
		return
	end
	local hopped = p.hop and os.clock() - p.hop < HOP_TIME
	local last = p.screen
	if match and match.who[plr] then
		if not match.over then
			last = match.keys[1]
		end
		if hopped or closing then
			match.who[plr] = nil
		else
			ended(plr, match.over or "quit")
		end
	end
	bank(p, d)
	sendSpent(plr, p)
	if last and not hopped and not closing then
		Watch.add(d, "exit", last)
		if p.w.n then
			Watch.add(d, "exitNew", last)
		end
		send(plr, "LeftFrom", 1, last, who(p))
	end
	people[plr] = nil
end

local store
local function flush()
	if not live or reg.LoungeService.isLoungeServer() then
		return
	end
	store = store or DataStoreService:GetDataStore(STORE)
	local ready = docs
	docs = {}
	for day, d in pairs(ready) do
		if not Watch.empty(d) then
			local key = os.date("!%Y-%m-%d", day * 86400) .. "/" .. math.random(SHARDS)
			local ok, err = pcall(function()
				store:UpdateAsync(key, function(old)
					return Watch.merge(old, d)
				end)
			end)
			if not ok then
				warn("[SpikeRush] watch: " .. tostring(err))
				docs[day] = Watch.merge(docs[day], d) -- (next time)
			end
		end
	end
end

-- This server's counts so far (tests).
function WatchService.peek()
	local d = doc()
	return d
end

function WatchService.init(r)
	reg = r
	for _, remote in ipairs({ "Profile", "Lobby", "Clan", "Party", "Lounge" }) do
		Net.get(remote).OnServerEvent:Connect(function(plr, op)
			local p = people[plr]
			if not p then
				return
			end
			-- (a mashed or repeated button is one use a second)
			local key = Watch.request(remote, op)
			p.did = p.did or {}
			if key and os.clock() - (p.did[key] or -10) > 1 then
				p.did[key] = os.clock()
				WatchService.did(plr, key)
			end
		end)
	end
	Net.get("QuickChat").OnServerEvent:Connect(function(plr)
		WatchService.did(plr, Watch.request("QuickChat", "say"))
	end)
	Net.get("Watch").OnServerEvent:Connect(onScreen)
	Players.PlayerRemoving:Connect(onLeaving)
	game:BindToClose(function()
		closing = true
		for _, plr in ipairs(Players:GetPlayers()) do
			onLeaving(plr)
		end
		flush()
	end)
	task.spawn(function()
		task.wait(math.random(60, FLUSH)) -- (servers opened together don't all write together)
		while true do
			for plr in pairs(people) do
				local p, d = person(plr)
				bank(p, d)
				sendSpent(plr, p)
			end
			flush()
			task.wait(FLUSH)
		end
	end)
end

return WatchService
