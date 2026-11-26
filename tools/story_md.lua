-- Writes a readable copy of a story chapter from StoryScript.lua (texlua tools/story_md.lua <repo> <chapter>).
local repo, chap = arg[1], arg[2]
local function read(p)
	local f = assert(io.open(p, "rb"))
	local s = f:read("a")
	f:close()
	return s
end
local S = assert(load(read(repo .. "/src/shared/StoryScript.lua"), "StoryScript", "t", {}))()

-- display names: the roster's Id/Name pairs, then the story cast's (id = { Name = "..." })
local names = {}
for id, name in read(repo .. "/src/shared/Roster.lua"):gmatch('Id = "([%w_]+)", Name = "([^"]+)"') do
	names[id] = name
end
local cfg = read(repo .. "/src/shared/Config.lua")
-- (the story cast's names win: they're what the dialogue shows)
local ca = cfg:find("\tCast = {", 1, true)
local cb = cfg:find("\n\t},", ca, true)
for id, name in cfg:sub(ca, cb):gmatch('\n%s*([%w_]+) = { Name = "([^"]+)"') do
	names[id] = name
end

-- the chapter's stages, in order, with what each one is
local stages = {}
for line in cfg:gmatch("[^\n]+") do
	local key = line:match('{ Key = "(' .. chap .. '%-%d+)"')
	if key then
		table.insert(stages, {
			key = key,
			name = line:match('Name = "([^"]+)"'),
			kind = line:match('Kind = "([^"]+)"'),
			versus = line:match('Versus = "([^"]+)"'),
		})
	end
end
local blurb
do
	local a = cfg:find('Key = "' .. chap .. '%-1"')
	local head = cfg:sub(1, a)
	for b in head:gmatch('Blurb = "([^"]+)"') do
		blurb = b
	end
end

local function who(id)
	return names[id] or id
end
local function text(s)
	return (s:gsub("{([^}]*)}", "**%1**"))
end
local out = {}
local function put(s)
	table.insert(out, s)
end
local function scene(steps)
	for _, st in ipairs(steps) do
		if st.bg then
			put("*[" .. st.bg .. "]*")
			put("")
		elseif st.note then
			put("*" .. text(st.note) .. "*")
			put("")
		elseif st.cutscene then
			put("> 🎬 **Cutscene: " .. st.cutscene .. "**")
			put("")
		elseif st.on then
			-- (who's on screen: left out, the lines say it)
		elseif st[1] then
			if st.think then
				put("**" .. who(st[1]) .. "** *(thinking)*: *" .. text(st[2]) .. "*")
			else
				put("**" .. who(st[1]) .. ":** " .. text(st[2]))
			end
			put("")
		end
	end
end

for _, sg in ipairs(stages) do
	local s = S[sg.key] or {}
	local kind = sg.kind == "Match" and ("Match vs " .. (sg.versus or "?")) or "Story only"
	put("## " .. sg.key .. " · " .. (sg.name or "") .. " (" .. kind .. ")")
	put("")
	if s.intro then
		if sg.kind == "Match" then
			put("### Before the match")
			put("")
		end
		scene(s.intro)
	end
	if s.bark then
		put("### As the match starts")
		put("")
		put("**" .. who(s.bark[1]) .. ":** " .. text(s.bark[2]))
		put("")
	end
	if s.outro then
		put("### After the match")
		put("")
		scene(s.outro)
	end
	for k, v in pairs(s) do
		if k ~= "intro" and k ~= "outro" and k ~= "bark" and type(v) == "table" then
			put("### (" .. k .. ")")
			put("")
			scene(v)
		end
	end
end
io.write((blurb and ("> " .. blurb .. "\n\n") or "") .. table.concat(out, "\n") .. "\n")
