-- The story's faces as Roblox avatars (Config.Story.Cast): a HumanoidDescription for a cast
-- member, and a rig built from it. The dialogue's portraits (StoryDialogue) and a story match's
-- bots (BotService) both dress from here, so a character looks the same talking and playing.
-- A cast row with a UserId wears that account's whole avatar; otherwise a plain rig takes the
-- row's skin, hair and kit colours (and any Accessories the owner lists).

local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local Assets = require(script.Parent.Assets)
local Roster = require(script.Parent.Roster)

local StoryLook = {}
local ST = Config.Story
local SKIN = Color3.fromRGB(234, 184, 146)
local byUser = {} -- UserId -> HumanoidDescription, or false when it wouldn't load

local function fromUser(userId)
	if byUser[userId] == nil then
		local ok, desc = pcall(function()
			return Players:GetHumanoidDescriptionFromUserId(userId)
		end)
		byUser[userId] = (ok and desc) or false
	end
	local d = byUser[userId]
	return d and d:Clone() or nil
end

-- A cast member's look. `shirt` and `shorts` (colours) replace the kit's: a match dresses its
-- bots in their side's colours. Yields the first time a UserId is asked for.
function StoryLook.describe(id, shirt, shorts)
	local c = ST.Cast[id] or {}
	if c.UserId then
		local d = fromUser(c.UserId)
		if d then
			return d
		end
	end
	local d = Instance.new("HumanoidDescription")
	-- (a character without a row of its own: a skin and a hair picked by its id, always the same)
	local hash = 0
	for i = 1, #tostring(id) do
		hash = (hash * 31 + string.byte(tostring(id), i)) % 9973
	end
	local skin = c.Skin or ST.DefaultSkin[hash % #ST.DefaultSkin + 1] or SKIN
	d.HeadColor = skin
	d.LeftArmColor = skin
	d.RightArmColor = skin
	local kit = c.Kit and ST.Kits[c.Kit] or nil
	d.TorsoColor = shirt or c.Shirt or (kit and kit[1]) or Color3.fromRGB(120, 124, 140) -- (Shirt/Shorts: a portrait's own, over its kit)
	local legs = shorts or c.Shorts or (kit and kit[2]) or Color3.fromRGB(40, 44, 60)
	d.LeftLegColor = legs
	d.RightLegColor = legs
	local hair = c.Hair or (not c.Bald and ST.DefaultHair[hash % #ST.DefaultHair + 1]) or nil
	if hair then
		d.HairAccessory = tostring(hair)
	end
	for field, value in pairs(c.Accessories or {}) do
		pcall(function()
			d[field] = value
		end)
	end
	if c.Scale then
		pcall(function()
			d.HeightScale = math.clamp(c.Scale, 0.9, 1.05)
		end)
	end
	return d
end

-- A model that has never been in the world has its accessories wherever they were made (hair
-- hung at the chest): sit each handle on the body by its attachments, as its weld would.
local function seatAccessories(model)
	for _, acc in ipairs(model:GetDescendants()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			local att = handle and handle:FindFirstChildWhichIsA("Attachment")
			if att then
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("Attachment") and d.Name == att.Name and d.Parent ~= handle and d.Parent:IsA("BasePart") and not d.Parent:FindFirstAncestorWhichIsA("Accessory") then
						handle.CFrame = d.Parent.CFrame * d.CFrame * att.CFrame:Inverse()
						break
					end
				end
			end
		end
	end
	return model
end

-- A face's team jersey over its clothes (Assets.Jerseys[kitKey][role]: a classic shirt and pants
-- drawn for the story; the owner, 2026-11-26, "try to make your own jerseys"). Nothing for a kit
-- without jerseys (the camp's bibs, the one-off teams). `role` defaults to the roster's.
function StoryLook.dress(model, kitKey, id, role)
	local kit = model and kitKey and Assets.Jerseys and Assets.Jerseys[kitKey]
	if not kit then
		return false
	end
	local r = Roster.get and id and Roster.get(id)
	local row = id and ST.Cast[id] or {}
	-- a set of their own (the camp: a number each), a coach's track jacket (Cast's Coach), else their
	-- role's jersey; anyone else (a scout) wears their own clothes (Coach Ryu came out in the Skyhawks' #7)
	local set = (id and kit[id]) or (row.Coach and kit.Coach) or nil
	if not set then
		if not r and not role then
			return false
		end
		set = kit[role or (r and r.Role) or "WS"]
	end
	if not set then
		return false
	end
	for _, c in ipairs(model:GetChildren()) do
		if c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") then
			c:Destroy()
		end
	end
	local shirt = Instance.new("Shirt")
	shirt.ShirtTemplate = "rbxassetid://" .. tostring(set.Shirt)
	shirt:SetAttribute("LookKit", true)
	shirt.Parent = model
	local pants = Instance.new("Pants")
	pants.PantsTemplate = "rbxassetid://" .. tostring(set.Pants)
	pants:SetAttribute("LookKit", true)
	pants.Parent = model
	-- bare legs under the shorts, in the face's skin (a match bot's legs were its side's colour,
	-- which read as long trousers)
	local head = model:FindFirstChild("Head")
	local skin = head and head:IsA("BasePart") and head.Color or nil
	if skin then
		for _, n in ipairs({ "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
			local part = model:FindFirstChild(n)
			if part and part:IsA("BasePart") then
				part.Color = skin
			end
		end
		local bc = model:FindFirstChildOfClass("BodyColors")
		if bc then
			bc.LeftLegColor3, bc.RightLegColor3 = skin, skin
		end
	end
	return true
end

-- Accessories that didn't attach to the body (an avatar's item with no matching attachment lands
-- where its asset was made, hundreds of studs off: the owner's "8bxf" had one, and the Style tab's
-- preview framed it and showed nothing). Gone, so a model is only its body and what's on it.
-- Every part put where its joints say, out from the root (Motor6Ds and welds, either way round).
-- Physics does this in the world; a ViewportFrame runs none, and an avatar's head can be built
-- hundreds of studs from its neck (the owner's "8bxf": the preview framed it and showed nothing).
function StoryLook.solveJoints(model)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:BuildRigFromAttachments()
		end)
	end
	local joints, jointed = {}, { [root] = true }
	for _, j in ipairs(model:GetDescendants()) do
		if (j:IsA("Motor6D") or j:IsA("Weld")) and j.Part0 and j.Part1 then
			table.insert(joints, j)
			jointed[j.Part0], jointed[j.Part1] = true, true
		end
	end
	-- a body part joined to nothing (8bxf's head had no neck, even after BuildRigFromAttachments):
	-- joined by the rig attachment it shares with a part that is, with a Motor6D of its own
	local added = true
	while added do
		added = false
		for _, part in ipairs(model:GetChildren()) do
			if part:IsA("BasePart") and not jointed[part] then
				for _, att in ipairs(part:GetChildren()) do
					if att:IsA("Attachment") and string.find(att.Name, "RigAttachment$") then
						for _, other in ipairs(model:GetChildren()) do
							local oa = other ~= part and other:IsA("BasePart") and jointed[other] and other:FindFirstChild(att.Name)
							if oa and oa:IsA("Attachment") then
								local m6 = Instance.new("Motor6D")
								m6.Name = (string.gsub(att.Name, "RigAttachment$", ""))
								m6.Part0, m6.Part1 = other, part
								m6.C0, m6.C1 = oa.CFrame, att.CFrame
								m6.Parent = part
								table.insert(joints, m6)
								jointed[part] = true
								added = true
								break
							end
						end
					end
					if jointed[part] then
						break
					end
				end
			end
		end
	end
	local placed = { [root] = true }
	local moved = true
	while moved do
		moved = false
		for _, j in ipairs(joints) do
			local a, b = j.Part0, j.Part1
			if placed[a] and not placed[b] then
				b.CFrame = a.CFrame * j.C0 * j.C1:Inverse()
				placed[b] = true
				moved = true
			elseif placed[b] and not placed[a] then
				a.CFrame = b.CFrame * j.C1 * j.C0:Inverse()
				placed[a] = true
				moved = true
			end
		end
	end
end

function StoryLook.dropStrays(model)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	StoryLook.solveJoints(model)
	for _, acc in ipairs(model:GetChildren()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") and (handle.Position - root.Position).Magnitude > 9 then
				acc:Destroy()
			end
		end
	end
end

-- The body's height and middle (head top to feet, from the root), not the bounding box: an odd
-- accessory can stretch that far past the figure.
function StoryLook.bodyBox(model)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local top, bottom = -math.huge, math.huge
	for _, n in ipairs({ "Head", "LeftFoot", "RightFoot", "UpperTorso", "LowerTorso" }) do
		local p = model:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			top = math.max(top, p.Position.Y + p.Size.Y / 2)
			bottom = math.min(bottom, p.Position.Y - p.Size.Y / 2)
		end
	end
	if top == -math.huge then
		return Vector3.new(root.Position.X, root.Position.Y, root.Position.Z), 5
	end
	return Vector3.new(root.Position.X, (top + bottom) / 2, root.Position.Z), top - bottom
end

-- A player's own look for a character (the Style tab): the team's jersey, and their own number on it
-- (the kit with no number, Blank, and the number laid over the torso in the kit's colours). Without a
-- number, the role's own kit.
function StoryLook.dressLook(model, kitKey, role, num)
	local kit = model and kitKey and Assets.Jerseys and Assets.Jerseys[kitKey]
	if not kit then
		return false
	end
	num = tonumber(num)
	if not (num and kit.Blank and kit.Blank.Num) then
		return StoryLook.dress(model, kitKey, nil, role or "WS")
	end
	for _, c in ipairs(model:GetChildren()) do
		if c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") then
			c:Destroy()
		end
	end
	local shirt = Instance.new("Shirt")
	shirt.ShirtTemplate = "rbxassetid://" .. tostring(kit.Blank.Shirt)
	shirt:SetAttribute("LookKit", true)
	shirt.Parent = model
	local pants = Instance.new("Pants")
	pants.PantsTemplate = "rbxassetid://" .. tostring(kit.Blank.Pants)
	pants:SetAttribute("LookKit", true)
	pants.Parent = model
	StoryLook.numberOn(model, math.floor(num), kit.Blank.Num)
	return true
end

-- The number on the torso, front and back: a thin clear plate per digit just off the torso, a stroke
-- decal under a fill decal, tinted with the kit's colours. (Decals, not a SurfaceGui's text: that
-- doesn't draw inside a ViewportFrame, the Style tab's preview; the owner: "putting a number also
-- doesn't actually show up".) R15 only: the shirt's torso is the upper torso's top ~80%.
function StoryLook.numberOn(model, num, spec)
	local torso = model:FindFirstChild("UpperTorso")
	local digits = Assets.JerseyDigits
	if not torso or not torso:IsA("BasePart") or not digits then
		return
	end
	for _, g in ipairs(torso:GetChildren()) do
		if g.Name == "LookNumber" then
			g:Destroy()
		end
	end
	local fill = Color3.fromRGB(spec.Fill[1], spec.Fill[2], spec.Fill[3])
	local stroke = Color3.fromRGB(spec.Stroke[1], spec.Stroke[2], spec.Stroke[3])
	local text = tostring(num)
	local sx, sy, sz = torso.Size.X, torso.Size.Y, torso.Size.Z
	local upper = 0.8
	for _, side in ipairs({ { front = true, fx = spec.FX, fy = spec.FY, fs = spec.FS }, { front = false, fx = 0.5, fy = spec.BY, fs = spec.BS } }) do
		local h = math.min(side.fs / upper, 0.85) * sy * 1.05
		local w = h * 128 / 192
		-- (packed like a printed number: a digit's glyph fills only ~60% of its image's width, so the
		-- next one steps in by that, not the whole image; the owner: "looks off and seperated", the 6 of
		-- a 67 had landed past the torso's edge, behind the arm)
		local step = w * 0.6
		local glyphs = step * (#text - 1) + w * 0.66
		-- (a wide number shrinks to fit the torso)
		local fit = math.min(1, (sx * 0.74) / glyphs)
		h, w, step = h * fit, w * fit, step * fit
		glyphs = glyphs * fit
		local total = step * (#text - 1) + w
		local y = sy / 2 - math.clamp(side.fy / upper, 0.15, 0.9) * sy
		-- (centred where the kit puts its number, kept inside the torso)
		local cx = math.clamp((0.5 - side.fx) * sx, -(sx / 2 - glyphs / 2), sx / 2 - glyphs / 2)
		-- (the viewer's left is the torso's +X from the front, its -X from the back; on a part turned
		-- round, its own +X again)
		local frame = side.front and (torso.CFrame * CFrame.new(cx, y, -sz / 2 - 0.02)) or (torso.CFrame * CFrame.new(0, y, sz / 2 + 0.02) * CFrame.Angles(0, math.pi, 0))
		for i = 1, #text do
			local n = tonumber(string.sub(text, i, i))
			local plate = Instance.new("Part")
			plate.Name = "LookNumber"
			plate.Transparency = 1
			plate.CanCollide, plate.CanQuery, plate.CanTouch, plate.Massless = false, false, false, true
			plate.Size = Vector3.new(w, h, 0.05)
			plate.CFrame = frame * CFrame.new(total / 2 - w / 2 - (i - 1) * step, 0, 0)
			plate.Anchored = torso.Anchored
			for _, layer in ipairs({ { digits.Stroke[n + 1], stroke, 1 }, { digits.Fill[n + 1], fill, 2 } }) do
				local d = Instance.new("Decal")
				d.Face = Enum.NormalId.Front
				d.Texture = "rbxassetid://" .. tostring(layer[1])
				d.Color3 = layer[2]
				d.ZIndex = layer[3]
				d.Parent = plate
			end
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = torso, plate
			weld.Parent = plate
			plate.Parent = torso
		end
	end
end

-- The kits faces wear in the scenes being played, over their cast rows' (a chapter's CastKits:
-- Rui a Heron in chapter 6). StoryMenu sets it before a stage's scenes.
StoryLook.castKits = {}

-- A rig of a cast member (R15), or nil when it wouldn't build. `shirt` and `shorts` as
-- StoryLook.describe's; `kitKey`, a team whose jersey it wears (else the chapter's or its own
-- cast row's Kit). Yields.
-- (plainBody: the usual R15 body and head in place of the avatar's own: a cutscene that needs a
-- whole figure, from a headless avatar too; its clothes and accessories stay)
function StoryLook.build(id, shirt, shorts, plainBody, kitKey)
	local model = StoryLook.buildBare(id, shirt, shorts, plainBody)
	if model then
		local c = ST.Cast[id] or {}
		StoryLook.dress(model, kitKey or StoryLook.castKits[id] or c.Kit, id)
	end
	return model
end

-- (hair: a catalog hair's id in place of the face's own: the Style tab's)
function StoryLook.buildBare(id, shirt, shorts, plainBody, hair)
	local ok, model = pcall(function()
		local d = StoryLook.describe(id, shirt, shorts)
		if hair then
			d.HairAccessory = tostring(hair)
		end
		if plainBody then
			for _, k in ipairs({ "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }) do
				d[k] = 0
			end
		end
		return Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15)
	end)
	if ok and model then
		return seatAccessories(model)
	end
	-- (hair that won't load shouldn't cost the whole face)
	ok, model = pcall(function()
		local d = StoryLook.describe(id, shirt, shorts)
		d.HairAccessory = ""
		return Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15)
	end)
	return ok and model or nil
end

return StoryLook
