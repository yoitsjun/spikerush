-- PatchNotes: what changed in each update, newest first, for the What's New panel (Home's News
-- button). The newest patch opens by itself once for each player the first time they see the menus
-- after it ships, and reading to the end of it (the newest patch, not the older ones under it) pays
-- Reward once (the owner: "maybe a small reward for reading if you scroll to the very bottom", then
-- "only to the bottom of the newest update").
--
-- To ship a patch: add an entry at the top of List with a new Id (a date is fine), a Title, a Date
-- and Sections of Items. Item.Icon is an Assets key (an ability icon) shown beside the line. A
-- patch's own Reward replaces the usual one (PatchNotes.reward).

local PatchNotes = {}

-- what reading the newest patch to the bottom pays, once per patch (Economy.cleanGrant)
PatchNotes.Reward = { Gold = 1000 }

PatchNotes.List = {
	{
		Id = "2026-11-27",
		Title = "Update 4: The Emperor",
		Date = "November 27, 2026",
		Sections = {
			{
				Heading = "Story mode: five new chapters",
				Items = {
					{ Text = "Rui's story goes on, from Garam's training arc to the <b>pro league</b>: <b>The Quiet</b>, <b>The Smile</b>, <b>Skyhawks</b>, <b>The Herons</b> and <b>The Emperor</b>. Over 50 new stages." },
					{ Text = "Nationals, a winter camp with the Seoul Skyhawks, the draft, and a rookie season with the <b>Mokpo Herons</b>. Then the playoffs, and a black card in Rui's locker..." },
					{ Icon = "AbilityTyrant", Text = "Meet <b>Gunwoo, the Emperor</b>: nineteen and zero, and everyone plays the game he decides. Even you." },
					{ Text = "The story's rivals hit close to full strength now, and you can bring your own S tiers into most matches. Only the matches that matter to the story lock your team." },
				},
			},
			{
				Heading = "Entrances and jerseys",
				Items = {
					{ Text = "The story's aces get their own <b>entrances</b> before big matches: YeJun's thunder, Kaien's wave, Hwan's sunrise, Valen's claws, Gunwoo's decree, and Laith and Kaien together." },
					{ Text = "Every team wears its own <b>jersey</b> now, fourteen teams in all, from the Busan Mariners' great wave to the Ulsan Crowns' gold. The scoreboard and the arena show the real team names." },
				},
			},
			{
				Heading = "New: Kaien, the Tidebreaker",
				Items = {
					{ Icon = "AbilityTidebreaker", Text = "<b>Kaien</b>, an <b>S+ tier Wing Spiker</b>. Every clean dig fills his <b>Tide Gauge</b>. At <b>High Tide</b> he soaks the other team and rides a geyser into the air." },
					{ Icon = "AbilityTidebreaker", Text = "Press <b>Q</b> to arm a <b>Tsunami Spike</b>: a wall of water that knocks the receiver flat." },
				},
			},
			{
				Heading = "Style your characters",
				Items = {
					{ Icon = "IconPlayers", Text = "A new <b>Style</b> tab on every character's page: give them your own <b>name</b>, any team's <b>jersey</b>, your own <b>number</b>, a new <b>hair</b> (anyone's from the story, or any from the catalog), or a Roblox player's <b>avatar</b>. Drag the preview to look all around." },
					{ Icon = "IconPlayers", Text = "Your AI teammates look like that when they play the character, and the character you play wears its jersey in matches too." },
				},
			},
			{
				Heading = "Changes and fixes",
				Items = {
					{ Text = "Hwan's ability is now called <b>Sunrise</b>." },
					{ Text = "New players: the intro plays by itself, and the first few Quick Matches are against easier bots." },
					{ Text = "The court picker no longer skips <b>Night Rooftop</b>." },
					{ Text = "Character names are checked by Roblox's text filter and our own." },
				},
			},
		},
	},
	{
		Id = "2026-11-21",
		Title = "Update 3: Winter Rally",
		Date = "November 21, 2026",
		Sections = {
			{
				Heading = "Winter Rally, with Volleyball Evolved",
				Items = {
					{ Icon = "IconSnowflake", Text = "A Christmas event with our friends at <b>Volleyball Evolved</b>, running until <b>January 3</b>. Open it from the <b>Winter Rally</b> card on Home." },
					{ Icon = "IconSnowflake", Text = "Earn <b>Snowflakes</b> from Winter Matches, three daily quests, event missions and the daily check-in. Spend them on the <b>Wild Card banner</b> and in the <b>Snowflake shop</b>." },
					{ Icon = "IconSnowflake", Text = "<b>Winter leaderboard</b>: Winter Match wins count 1 on Normal, 2 on Hard, 4 on Blizzard. When the event ends, #1, the top 10 and the top 100 each get their own player card." },
				},
			},
			{
				Heading = "New: Jaja",
				Items = {
					{ Icon = "AbilityJoker", Text = "<b>Jaja</b>, an <b>S+ tier Wing Spiker</b> on loan from Volleyball Evolved. Only on the Wild Card banner: <b>0.75%</b> a recruit, and <b>certain on the 140th</b> recruit without him." },
					{ Icon = "AbilityJoker", Text = "<b>Joker</b>: every rally he flicks a card. <b>Trickery</b> bends his spikes, <b>Bravery</b> breaks the block, <b>Buffoon</b> makes him weaker, and once in a while <b>Jackpot!</b> does it all." },
					{ Icon = "AbilityJoker", Text = "<b>Sleight of Hand</b>: each rally he also borrows a random S-tier spiker's or blocker's ability. <b>Surprise!</b>: his second-touch spikes hit harder." },
				},
			},
			{
				Heading = "Winter Matches",
				Items = {
					{ Text = "First to 8 against the AI on the new <b>Snowfall Lodge</b> court, on <b>Normal</b>, <b>Hard</b> or <b>Blizzard</b>. On Blizzard you face a new rival team every day." },
					{ Text = "A <b>Christmas card</b> flips before every rally and changes that rally: <b>Snowball Fight</b> (faster spikes), <b>Snowdrift</b> (moon gravity), <b>Candy Cane</b> (the point is worth 2), <b>Gift Exchange</b> (everyone borrows an ability) and more." },
					{ Text = "There's also <b>Snowed In</b>, a five-stage Christmas side story starring Jaja, in the story menu." },
				},
			},
			{
				Heading = "Winter Pass and Advent Calendar",
				Items = {
					{ Text = "The <b>Winter Pass</b>: 30 tiers, free and premium, with Snowflakes, Gold, VP, lucky spins, Christmas emotes, balls and player cards. Premium tier 30 is Horang's <b>Candy Claw</b> skin. You can gift it to a friend." },
					{ Text = "The <b>Advent Calendar</b> opens on <b>December 1</b>: a free door every day until the 25th, each with its own Christmas cosmetic. Missed a day? You can still open it later. Door 25 holds Laith's <b>Star Topper</b> skin." },
					{ Text = "On the Wild Card banner: Kuro's <b>Sleigh Ride</b> and Viktor's <b>Twinkle Lights</b> skins (0.5% each), plus Christmas balls, colours, trails, jumps and score effects." },
				},
			},
			{
				Heading = "Story mode, missions and mastery",
				Items = {
					{ Text = "<b>Story mode</b> (the Story card in Match): Garam Academy's season, chapter by chapter. Stars for every stage, rewards for your first clear." },
					{ Text = "<b>Daily missions</b> in the top bar, and <b>mastery</b> for every character: play them, clear their challenges, unlock rewards." },
				},
			},
			{
				Heading = "Balance",
				Items = {
					{ Icon = "AbilityCorona", Text = "<b>Laith</b> up: Sunfire 14% to 18%, Corona's cooldown 20 s to 17 s, Zenith 22% to 27%." },
					{ Icon = "AbilityZeroPoint", Text = "<b>Jaeil</b> down: Zero Point 228-246 to 218-236 km/h (serves 198-218), a smaller sweet spot and hitbox, and diggers lose less stamina." },
					{ Text = "Block jumps are a little lower, and AI players sometimes mistime them. The weaker the AI, the more often. S+ AI still times every block." },
				},
			},
			{
				Heading = "Codes",
				Items = {
					{ Icon = "IconSnowflake", Text = "<b>JAJA</b>, <b>VOLLEYBALLEVOLVED</b> and <b>MERRYCHRISTMAS</b>: free Snowflakes while the event runs." },
				},
			},
		},
	},
	-- (the owner, 2026-10-29: "the ingame patchnotes are mad short", "purge all other patch notes":
	-- Volleyball Rush starts its history here)
	{
		Id = "2026-11-04",
		Title = "Update 2: Kuro and Byeol",
		Date = "November 4, 2026",
		Sections = {
			{
				Heading = "New: Kuro",
				Items = {
					{ Icon = "AbilityEnflamed", Text = "<b>Kuro</b>, an <b>S+ tier Wing Spiker</b>, joins the roster." },
					{ Icon = "AbilityEnflamed", Text = "<b>Enflamed Dragon</b>: hold Jump and let go in the <b>gold</b> of the meter for your highest jump, or the silver for less. The higher you hit, the more you burn and the harder the spike." },
					{ Icon = "AbilityEnflamed", Text = "<b>Dragon Spike</b>: hit from the very top and a dragon dives from the sky at your spike, with a fire blast from your hand." },
					{ Icon = "AbilityEnflamed", Text = "<b>Inferno</b>: higher still, the ball goes up in flames and the sky turns red. Receive it and your guard breaks at once; touch it at all and you burn. Once every 20 seconds." },
					{ Icon = "AbilityEnflamed", Text = "<b>Conditioned Player</b>: a stronger guard, a wider perfect receive and a bigger spike hitbox." },
				},
			},
			{
				Heading = "New: Fire Dragon",
				Items = {
					{ Icon = "AbilityEnflamed", Text = "<b>Fire Dragon</b>, a new <b>Mythic</b> score effect: a dragon of fire erupts out of the floor where your point lands." },
				},
			},
			{
				Heading = "New: Byeol",
				Items = {
					{ Icon = "AbilityFallingStar", Text = "<b>Byeol</b>, an <b>S tier Setter</b>, joins the roster." },
					{ Icon = "AbilityFallingStar", Text = "<b>Falling Star</b>: press <b>Q</b> and for 6 seconds your open and back sets climb and hang, and a star lights at the top." },
					{ Icon = "AbilityFallingStar", Text = "Hit it while the star burns for a spike <b>28% harder</b>, and your hitter is <b>Starlit</b>: +10 Attack and +4 Jump for 8 seconds." },
					{ Icon = "AbilityFallingStar", Text = "Spike before it lights for a normal spike. Spike it late or let it drop and your hitter is <b>Discouraged</b> for 8 seconds." },
				},
			},
			{
				Heading = "New: Moods",
				Items = {
					{ Text = "Players now have <b>moods</b>. You can only be in one at a time, it wears off after 20 seconds, and a timeout resets everyone." },
					{ Text = "<b>Encouraged</b> (glowing yellow): +5 to every stat. Comes from aces, blocks and scoring." },
					{ Text = "<b>Angry</b> (red): +10 Attack and +8 Speed, but -8 Defense and -6 Jump. Comes from aces and failed attacks." },
					{ Text = "<b>Careless</b> (green): -16 Speed and -16 Defense. Comes from going 5 points or more without touching the ball." },
					{ Text = "<b>Discouraged</b> (purple): -8 to every stat. Comes from failed attacks." },
				},
			},
			{
				Heading = "Abilities, Any Time",
				Items = {
					{ Icon = "AbilityFeral", Text = "Charge and use abilities whenever you like: hold your leap before the serve, or press <b>Q</b> between points." },
				},
			},
			{
				Heading = "New Codes",
				Items = {
					{ Text = "<b>Update2</b>: 1,000 VP, 15,000 Gold and 3 Lucky Spins." },
					{ Text = "<b>EnflamedDragon</b>: 750 VP, 10,000 Gold, 2 Lucky Spins and 15 minutes of 2x Luck." },
				},
			},
		},
	},
	{
		Id = "2026-10-30",
		Title = "Welcome to Volleyball Rush",
		Date = "October 30, 2026",
		Reward = { Gold = 2500, Lucky = 1 },
		Sections = {
			{
				Heading = "A fresh start",
				Items = {
					{ Text = "<b>Spike Rush is now Volleyball Rush</b>: a brand-new game, and a fresh start for everyone. Everybody begins from zero together." },
					{ Text = "A whole new look in <b>orange and magenta</b>: new menus, new icons, a new loading screen and new effects all through the game." },
					{ Text = "Home is now the <b>Rush Arena</b>: a pro court with the crowd in the stands, the big screen, the scoreboard and warm light through the high windows. The old neon night court is a free room in <b>Decorate</b>." },
					{ Icon = "AbilityThunder", Text = "Meet the roster: almost every character has a new name. Their abilities, stats and stories are the same." },
					{ Text = "Your <b>profile chip</b> (top right) shows who you play, your V Points and your Gold on every main screen, with <b>Settings</b> beside it. <b>AFK</b> and <b>Help</b> sit top left, and <b>Party</b> is on Home." },
				},
			},
			{
				Heading = "New: Horang",
				Items = {
					{ Icon = "AbilityTigerClaw", Text = "<b>Horang</b>, an <b>S tier Wing Spiker</b>, joins the roster." },
					{ Icon = "AbilityTigerClaw", Text = "<b>Tiger Claw</b>: receive or dive one of her spikes and a big orange claw marks you (-9 Jump while it's on you). Marked, your <b>next receive of her attack fails</b> and flies out." },
					{ Icon = "AbilityTigerClaw", Text = "A receive the claw breaks can leave you <b>Discouraged</b>: -8 to every stat for 15 seconds." },
					{ Icon = "AbilityTigerClaw", Text = "<b>Fierce Tiger</b>: while the other team's weakest back-row defender is marked, Horang gets +10 Attack and +2 Jump." },
					{ Icon = "AbilityTigerClaw", Text = "<b>RAWR!</b>: on the match's first serve she roars, and each player on the other team may be Discouraged. <b>Hunt</b>: their weakest defender is outlined in red." },
				},
			},
			{
				Heading = "New: Alexis",
				Items = {
					{ Icon = "AbilityFever", Text = "<b>Alexis</b>, an <b>S tier Middle Blocker</b> designed by one of our fans, joins the roster." },
					{ Icon = "AbilityFever", Text = "<b>Fever</b>: every block charges it, 2% a block up to 16%. Press <b>Q</b> and your <b>whole team</b> gets that boost for 8 seconds, and Alexis gets +12 Attack, +22 Defense, +12 Speed and +22 Jump on top." },
					{ Icon = "AbilityFever", Text = "<b>Too cold there</b>: a 1% chance (2% in Fever) to freeze an enemy spike right at their hand and drop it as her block." },
					{ Icon = "AbilityFever", Text = "Breakthroughs make Fever charge faster, go higher and last longer, and raise the Too cold chance." },
				},
			},
			{
				Heading = "Courts",
				Items = {
					{ Text = "Every court has more to look at. <b>Sunset Beach</b>: a sun in a bluer sky, sandy islands with palm trees, a yacht, a sailboat and the lamp-lit pier." },
					{ Text = "<b>Night Rooftop</b>: the next roof over, with an OPEN ALL NIGHT sign, a water tower and a blinking antenna. <b>Haunted Forest</b>: a graveyard hill and a glowing mausoleum." },
					{ Text = "<b>Colosseum</b>: marble warriors in front of the arches and gold standards above. <b>Nationals</b>: a lit ribbon board around the deck. <b>Rush Arena</b>: a glossy orange court in warm late sun." },
					{ Text = "<b>Match point moments</b>: win the match on Sunset Beach and a <b>whale</b> breaches out of the sea; on the Haunted Forest the <b>Headless Horseman</b> rides past; on the Night Rooftop, <b>fireworks</b>." },
					{ Text = "The seats at the ends of the court are gone, so you can see every chase after a ball flying off the court." },
				},
			},
			{
				Heading = "Camera",
				Items = {
					{ Text = "<b>Settings > Camera</b>: sliders for height, zoom and left or right. You see an empty court with your own camera while you set it." },
					{ Text = "The camera <b>zooms out when the ball flies off-screen</b>, so you can always see where it's going." },
				},
			},
			{
				Heading = "Gameplay",
				Items = {
					{ Text = "<b>No more teleporting balls</b>: when someone on another device touches the ball, it now flies on smoothly instead of jumping back." },
					{ Text = "The ball no longer slows down near other players." },
					{ Text = "<b>Air drag</b>: spikes, digs and serves leave the hand fast and slow down at the end, so they fall more steeply than they rose. They still land where the marker says." },
					{ Icon = "AbilityThunder", Text = "YeJun's <b>thunder spike</b> holds the ball on his hand for a split second while his impact frame plays, and he hangs in the air. <b>Double Swing</b> darkens the court around him first." },
					{ Icon = "AbilityPlunge", Text = "A new <b>Plunge Spin</b> icon." },
				},
			},
			{
				Heading = "Players and upgrades",
				Items = {
					{ Text = "A <b>Max</b> button next to x1, x5 and x10 on a player's Growth tab: + upgrades as far as your Gold goes, - takes them back to base with a full refund." },
					{ Text = "<b>Remove breakthrough</b>: take a breakthrough down one level and get that level's fragments back." },
					{ Text = "The roster cards show each player's <b>ability icon</b> and name, and the Info tab's gem shows the ability icon." },
					{ Text = "Menu outlines now wear your <b>spike trail colour</b> (Locker > Color): black on Classic, one colour or a running rainbow on the others." },
				},
			},
			{
				Heading = "Shop",
				Items = {
					{ Text = "New <b>Specials</b> tab: the <b>Relaunch Pack</b> (2,500 VP, 25,000 Gold, 5 Lucky Spins and an S fragment), the <b>Selection Ticket</b> (pick any S player you don't own), the <b>Breakthrough Pack</b> (S+ and S fragments) and the <b>Mega Bundle</b> (12,000 VP, 120,000 Gold, 20 Lucky Spins, 2 hours of 2x VP and S+ fragments)." },
					{ Text = "<b>Private servers</b> are only <b>25 Robux</b>." },
					{ Text = "Bought passes in Spike Rush? Press <b>Restore</b> (top right of the Shop) to bring over VIP, 2x V Points, Lucky, Custom Sound Effects, Custom Score Effect and Clan Founder." },
					{ Text = "Prices now follow your region." },
				},
			},
			{
				Heading = "Halloween Night",
				Items = {
					{ Text = "The <b>Halloween event</b> runs until <b>November 11</b>: Halloween Matches, the Candy shop, the Halloween banner and the Haunted Forest." },
					{ Text = "The <b>Halloween banner is buffed</b>: Legendary 15%, Mythic 0.6%, and every skin 0.3%." },
				},
			},
			{
				Heading = "Codes",
				Items = {
					{ Text = "<b>Release</b>: 1,500 VP, 20,000 Gold, 5 Lucky Spins and 30 minutes of 2x Luck." },
					{ Text = "<b>VolleyballRush</b>: 1,000 VP, 15,000 Gold and 3 Lucky Spins." },
					{ Text = "Codes go in <b>Codes</b> on Home. Join the group, and like and favorite the game, to use them. All the old Spike Rush codes are gone." },
				},
			},
		},
	},
}

-- What reading a patch (the newest) to the bottom pays: its own Reward, else the usual.
function PatchNotes.reward(patch)
	patch = patch or PatchNotes.List[1]
	return (patch and patch.Reward) or PatchNotes.Reward
end

-- The newest patch (nil with none).
function PatchNotes.latest()
	return PatchNotes.List[1]
end

return PatchNotes
