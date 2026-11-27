-- A second check on names players type (the Style tab's character names), on top of Roblox's
-- TextService filter: Studio doesn't run that filter at all, and a slur went straight through there
-- (the owner, 2026-11-26: "you need chat regulations"). Lowercased, look-alike digits and symbols
-- read as letters, separators dropped and repeats collapsed, then checked against words that are
-- blocked anywhere in a name, and words blocked as a whole word (they hide in ordinary ones).
-- (The lists are ROT13 so the source doesn't spell them out.)
local NameGuard = {}

local function rot13(s)
	return (string.gsub(s, "%a", function(ch)
		local b = string.byte(ch)
		local base = b >= 97 and 97 or 65
		return string.char((b - base + 13) % 26 + base)
	end))
end

local ANY, WORD = {}, {}
for _, w in ipairs({ "avtre", "avtn", "avte", "avthe", "avtnu", "snt", "ergneq", "xvxr", "puvax", "genal", "jrgonpx", "uvgyre", "anmv", "cbea", "chfl", "phag", "shpx", "shx", "spx", "fuvg", "ovgpu", "ovngpu", "juber", "fyhg", "cravf", "intvan", "encvfg", "zbyrfg", "crqbcuvy", "qvyqb", "wvm", "ahqr", "anxrq", "obbo", "grfgvpyr", "frzra", "ubeal", "nffubyr", "onfgneq", "gjng", "jnax", "oybjwbo", "unaqwbo", "betnfz", "rerpgvba", "xlf", "xvyylbhefrys", "urvy", "arteb", "ornare", "enturnq", "gbjryurnq", "fnaqavt", "tbyljbt", "tbyyvjbt" }) do
	table.insert(ANY, rot13(w))
end
for _, w in ipairs({ "encr", "encrq", "encvat", "pbpx", "phz", "nany", "nahf", "gvg", "gvgf", "fcvp", "pbba", "tbx", "qlxr", "xzf", "crqb", "nff", "ubr", "xxx", "wrj", "avt", "sntbg", "ubzb", "fynir", "frk", "frkl", "qvpx", "qvpxf" }) do
	WORD[rot13(w)] = true
end

local LEET = { ["0"] = "o", ["1"] = "i", ["3"] = "e", ["4"] = "a", ["5"] = "s", ["7"] = "t", ["8"] = "b", ["9"] = "g", ["@"] = "a", ["$"] = "s", ["!"] = "i", ["|"] = "i", ["+"] = "t", ["("] = "c", ["<"] = "c" }

-- (runs of one letter to one: "niiiga" -> "niga"; Lua patterns can't repeat a backreference)
local function collapse(s)
	local out, last = {}, nil
	for i = 1, #s do
		local ch = string.sub(s, i, i)
		if ch ~= last then
			table.insert(out, ch)
		end
		last = ch
	end
	return table.concat(out)
end

-- Whether `text` is fine as a name (false when a blocked word is in it).
function NameGuard.ok(text)
	if type(text) ~= "string" then
		return false
	end
	local s = string.lower(text)
	s = string.gsub(s, "[%d@%$!|%+%(<]", function(ch)
		return LEET[ch] or ch
	end)
	-- anything that isn't a plain letter splits words (spaces, dots, accents, emoji)
	local words = {}
	for w in string.gmatch(s, "%a+") do
		table.insert(words, w)
	end
	local joined = table.concat(words)
	for _, form in ipairs({ joined, collapse(joined) }) do
		for _, bad in ipairs(ANY) do
			if string.find(form, bad, 1, true) then
				return false
			end
		end
	end
	for _, w in ipairs(words) do
		if WORD[w] or WORD[collapse(w)] then
			return false
		end
	end
	if WORD[joined] or WORD[collapse(joined)] then
		return false
	end
	return true
end

return NameGuard
