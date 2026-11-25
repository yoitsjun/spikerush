-- Where new players leave (2026-11-25: nothing recorded it): Roblox's onboarding funnel, for a player
-- with no match played yet. Creator Hub > Analytics > Funnels. Nothing is sent from Studio.
-- Steps in order; a step is sent once a player. "intro" and "howto" come from the client.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Funnel = {}

local STEPS = { "joined", "intro", "howto", "tutorial", "drill1", "drill2", "drill3", "drill4", "match", "matchDone" }
local NAMES = {
	joined = "Joined", intro = "Saw the intro through", howto = "How to play opened", tutorial = "Tutorial started",
	drill1 = "Spike drill done", drill2 = "Block drill done", drill3 = "Serve drill done", drill4 = "Dig drill done",
	match = "First match started", matchDone = "First match finished",
}
Funnel.FromClient = { intro = true, howto = true }

local index = {}
for i, key in ipairs(STEPS) do
	index[key] = i
end
local fresh = {} -- players with no match played when they joined
local sent = {}

function Funnel.newPlayer(plr)
	fresh[plr] = true
	Funnel.step(plr, "joined")
end

function Funnel.step(plr, key)
	if not fresh[plr] or not index[key] then
		return
	end
	local mine = sent[plr] or {}
	sent[plr] = mine
	if mine[key] then
		return
	end
	mine[key] = true
	if RunService:IsStudio() then
		return
	end
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(plr, index[key], NAMES[key])
	end)
end

-- left out of the funnel's steps: the ways round it
function Funnel.note(plr, name)
	if fresh[plr] and not RunService:IsStudio() then
		pcall(function()
			AnalyticsService:LogCustomEvent(plr, name)
		end)
	end
end

Players.PlayerRemoving:Connect(function(plr)
	fresh[plr], sent[plr] = nil, nil
end)

return Funnel
