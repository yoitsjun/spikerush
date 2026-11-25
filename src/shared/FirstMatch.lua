-- A new player's first matches when they skipped the tutorial (the owner, 2026-11-25: "i think most
-- people skip the tutorial and dont know what to do next. maybe make it easier for them to find out
-- what to do"): one line on screen, the next thing to press. This picks the line; FirstMatchGuide
-- shows it. Pure, so the sims cover it.

local FirstMatch = {}

FirstMatch.Matches = 3 -- it shows until you've played this many

-- key: your keys fill {Action} (Tutorial.fill); pad: a controller; touch: the buttons on screen
FirstMatch.Lines = {
	goal = { key = "Land the ball on their floor. Your team gets 3 touches.", pad = "Land the ball on their floor. Your team gets 3 touches.", touch = "Land the ball on their floor. Your team gets 3 touches." },
	serve = { key = "Your serve! Press {EasyServe}.", pad = "Your serve! Press D-pad up.", touch = "Your serve! Tap Basic Serve." },
	toss = { key = "{Spike} to jump, then {Spike} again to hit it.", pad = "A to jump, then A again to hit it.", touch = "Tap Jump, then Spike." },
	receive = { key = "Ball coming! Stand on the marker and press {Receive}.", pad = "Ball coming! Stand on the marker and press B.", touch = "Ball coming! Stand on the marker and tap Bump." },
	set = { key = "Pass it up: press {Set} under the ball.", pad = "Pass it up: press LB under the ball.", touch = "Pass it up: tap Set under the ball." },
	jump = { key = "It's set for you! Go to the white circle and press {Spike} to jump.", pad = "It's set for you! Go to the white circle and press A to jump.", touch = "It's set for you! Go to the white circle and tap Jump." },
	spike = { key = "SPIKE! Press {Spike}!", pad = "SPIKE! Press A!", touch = "SPIKE! Tap it!" },
	block = { key = "They're about to spike. Hold {Block}, let go when they jump.", pad = "They're about to spike. Hold Y, let go when they jump.", touch = "They're about to spike. Hold Block, let go when they jump." },
	team = { key = "Your teammate takes this one. Get ready.", pad = "Your teammate takes this one. Get ready.", touch = "Your teammate takes this one. Get ready." },
}

-- c: { serving, held, phase, live, grounded, inZone, incoming, canSet, nearNet, blocked, last (nil,
-- "mine" or "theirs": whose touch was last), lastMe, hitType }. Returns a Lines key, or nil.
function FirstMatch.pick(c)
	if c.serving then
		return c.held and "serve" or "toss"
	end
	if c.phase == "Serving" then
		return "goal"
	end
	if c.phase ~= "Rally" or not c.live then
		return nil
	end
	if c.last == "mine" and c.blocked then
		return c.lastMe and "team" or nil
	end
	if not c.grounded then
		return c.inZone and not c.blocked and "spike" or nil
	end
	if c.incoming then
		return not c.blocked and "receive" or nil
	end
	if c.last == "mine" then
		if c.hitType == "Set" then
			return "jump"
		end
		return c.canSet and "set" or nil
	end
	if c.last == "theirs" and c.hitType == "Set" and c.nearNet then
		return "block"
	end
	return nil
end

return FirstMatch
