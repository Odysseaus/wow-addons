-- Valhalla Gold Farm tab (1.2.131): curated gold-farming strategies for WoW Forever.
-- Sources (read 2026-12-21):
--   Wowhead Forever news "100+ Gold Per Hour Farm Nerfed in WoW: Forever" (2026-11-16)
--   Wowhead Forever news "Take Advantage of Profession Cooldowns for Goldmaking in WoW: Forever"
--   wowforever.be "Gold farming in WoW Forever: farms from level 16 to 60"
--   khorium.pro "WoW Forever Gold Farming Spots by Level" (2026-12-12; drop rates from Wowhead Forever loot data)
--   conquestcapped.com "WoW Forever Fishing Gold Farm" (2026-12-17)
-- Item IDs, names, quality, icons and vendor sell prices: Wowhead Forever item tooltips
-- (nether.wowhead.com/forever/tooltip/item/<id>), checked 2026-12-22.
-- Map coordinates are only given where a source lists a /way point; other farms open their zone's map.
-- Value tiers (High / Medium / Low / Varies) are relative guides, not gold-per-hour promises.
-- A gold-per-hour range is only stored where a source gives one (Solo Zul'Farrak).
-- Blackmaw Hold is left out on purpose: its farm was hotfixed (mobs no longer drop loot).
-- To refresh: edit this file only, then update LAST_VERIFIED.

local _, ns = ...
local G = {}
ns.GoldFarms = G

G.LAST_VERIFIED = "2026-12-21"
G.GAME = "WoW Forever"
G.BUILD = "1.60.1"
G.SOURCES = "Wowhead Forever loot data, Forever gold-farming guides (Dec 2026)"

-- level brackets (player level)
G.BRACKETS = {
	{ key = "10-20", label = "10-20", min = 1,  max = 20 },
	{ key = "20-30", label = "20-30", min = 21, max = 30 },
	{ key = "30-40", label = "30-40", min = 31, max = 40 },
	{ key = "40-50", label = "40-50", min = 41, max = 50 },
	{ key = "50-60", label = "50-60", min = 51, max = 59 },
	{ key = "60",    label = "60",    min = 60, max = 60 },
}

-- professions: skill line ID (WoW Forever's SkillLine table), name, icon (Valhalla's own profession art)
local P = "Interface\\AddOns\\Valhalla\\Media\\Townsfolk\\"
G.PROFESSIONS = {
	{ id = 171, key = "alchemy",        name = "Alchemy",        icon = P .. "alchemy" },
	{ id = 164, key = "blacksmithing",  name = "Blacksmithing",  icon = P .. "blacksmithing" },
	{ id = 333, key = "enchanting",     name = "Enchanting",     icon = P .. "enchanting" },
	{ id = 202, key = "engineering",    name = "Engineering",    icon = P .. "engineering" },
	{ id = 182, key = "herbalism",      name = "Herbalism",      icon = P .. "herbalism" },
	{ id = 165, key = "leatherworking", name = "Leatherworking", icon = P .. "leatherworking" },
	{ id = 186, key = "mining",         name = "Mining",         icon = P .. "mining" },
	{ id = 393, key = "skinning",       name = "Skinning",       icon = P .. "skinning" },
	{ id = 197, key = "tailoring",      name = "Tailoring",      icon = P .. "tailoring" },
	{ id = 185, key = "cooking",        name = "Cooking",        icon = P .. "cooking" },
	{ id = 129, key = "firstaid",       name = "First Aid",      icon = P .. "firstaid" },
	{ id = 356, key = "fishing",        name = "Fishing",        icon = P .. "fishing" },
}

-- items: [itemID] = { n = name, q = quality, ic = icon, sell = vendor sell price in copper (nil: none listed) }
G.ITEMS = {
	[2589]   = { n = "Linen Cloth", q = 1, ic = "inv_fabric_linen_01", sell = 13 },
	[2592]   = { n = "Wool Cloth", q = 1, ic = "inv_fabric_wool_01", sell = 33 },
	[4306]   = { n = "Silk Cloth", q = 1, ic = "inv_fabric_silk_01", sell = 150 },
	[4338]   = { n = "Mageweave Cloth", q = 1, ic = "inv_fabric_mageweave_01", sell = 250 },
	[14047]  = { n = "Runecloth", q = 1, ic = "inv_fabric_purplefire_01", sell = 400 },
	[3182]   = { n = "Spider's Silk", q = 1, ic = "spell_nature_web", sell = 387 },
	[1080]   = { n = "Tough Condor Meat", q = 1, ic = "inv_misc_food_72", sell = 78 },
	[7068]   = { n = "Elemental Fire", q = 1, ic = "spell_fire_fire", sell = 400 },
	[7067]   = { n = "Elemental Earth", q = 1, ic = "inv_ore_iron_01", sell = 400 },
	[7069]   = { n = "Elemental Air", q = 1, ic = "spell_nature_tranquility", sell = 400 },
	[7070]   = { n = "Elemental Water", q = 1, ic = "inv_potion_03", sell = 400 },
	[12820]  = { n = "Winterfall Firewater", q = 1, ic = "inv_potion_92" },
	[7972]   = { n = "Ichor of Undeath", q = 1, ic = "inv_misc_slime_01", sell = 400 },
	[16223]  = { n = "Formula: Enchant Weapon - Icy Chill", q = 2, ic = "inv_misc_note_01", sell = 5000 },
	[13422]  = { n = "Stonescale Eel", q = 1, ic = "inv_misc_fish_11", sell = 10 },
	[6358]   = { n = "Oily Blackmouth", q = 1, ic = "inv_misc_monsterhead_04", sell = 4 },
	[7080]   = { n = "Essence of Water", q = 2, ic = "spell_nature_acid_01", sell = 400 },
	[21228]  = { n = "Mithril Bound Trunk", q = 1, ic = "inv_box_02", sell = 2 },
	[21150]  = { n = "Iron Bound Trunk", q = 1, ic = "inv_box_01", sell = 2 },
	[21113]  = { n = "Watertight Trunk", q = 1, ic = "inv_box_01", sell = 2 },
	[14342]  = { n = "Mooncloth", q = 1, ic = "inv_fabric_moonrag_01", sell = 4000 },
	[14256]  = { n = "Felcloth", q = 1, ic = "inv_fabric_felrag", sell = 2000 },
	[12360]  = { n = "Arcanite Bar", q = 2, ic = "inv_misc_stonetablet_05", sell = 5000 },
	[12363]  = { n = "Arcane Crystal", q = 2, ic = "inv_misc_gem_topaz_01", sell = 2000 },
	[251290] = { n = "Legionite Bar", q = 2, ic = "inv_blacksmithing_70_demonsteelbar", sell = 5000 },
	[251291] = { n = "Heavy Thorium Bar", q = 2, ic = "item_elementiumbar", sell = 1500 },
	[248819] = { n = "Fel Crystal", q = 2, ic = "inv_misc_uncutgemnormal1", sell = 3000 },
	[12359]  = { n = "Thorium Bar", q = 1, ic = "inv_ingot_07" },
	[15409]  = { n = "Refined Deeprock Salt", q = 1, ic = "inv_misc_dust_01", sell = 1000 },
	[8150]   = { n = "Deeprock Salt", q = 1, ic = "inv_misc_dust_02", sell = 250 },
	[15846]  = { n = "Salt Shaker", q = 1, ic = "inv_egg_05", sell = 7500 },
	[271994] = { n = "Undermine Satchel", q = 1, ic = "inv_misc_bag_31" },
	[272016] = { n = "Gold Nugget", q = 1, ic = "inv_ore_gold_01", sell = 100000 },
	[272015] = { n = "Huge Quartz Gem", q = 1, ic = "inv_misc_gem_diamond_02", sell = 200000 },
	[272014] = { n = "Silver Necklace", q = 2, ic = "inv_jewelry_necklace_03", sell = 400000 },
	[272001] = { n = "Gold Ring", q = 2, ic = "inv_jewelry_ring_38", sell = 1000000 },
	[2447]   = { n = "Peacebloom", q = 1, ic = "inv_misc_flower_02", sell = 10 },
	[2770]   = { n = "Copper Ore", q = 1, ic = "inv_ore_copper_01", sell = 5 },
	[2318]   = { n = "Light Leather", q = 1, ic = "inv_misc_leatherscrap_03", sell = 15 },
	[4234]   = { n = "Heavy Leather", q = 1, ic = "inv_misc_leatherscrap_07", sell = 150 },
	[4304]   = { n = "Thick Leather", q = 1, ic = "inv_misc_leatherscrap_08", sell = 300 },
	[8170]   = { n = "Rugged Leather", q = 1, ic = "inv_misc_leatherscrap_02", sell = 500 },
}

-- zone uiMapIDs (Valhalla's Data/Forever/Levels.lua)
local BARRENS, WESTFALL, SILVERPINE, WETLANDS, HILLSBRAD, REDRIDGE = 1413, 1436, 1421, 1437, 1424, 1433
local STONETALON, ASHENVALE, RIVERGLADES, DESOLACE, ARATHI = 1442, 1440, 2548, 1443, 1417
local BLASTED, DUSKWOOD, TANARIS, SEARING = 1419, 1431, 1446, 1427
local DARKSHORE, HYJAL, SILITHUS, WPL, WINTERSPRING, STV, AZSHARA = 1439, 2482, 1451, 1422, 1452, 1434, 1447

local CLOTH_STEPS_TAIL = "Sell cloth in stacks on the Auction House, and do not vendor anything that crafters buy."

-- farms. Fields:
--   key, name, zone (short), place (detail line), map (uiMapID), x, y (0..1, only from a listed /way)
--   pins = extra listed /way points { {x, y, label}, ... }
--   kind = "open" | "dungeon" | "profession" | "weekly"
--   bracket = level bracket key; pmin, pmax = player levels it suits
--   mobs = mob level text; profs = professions it uses; profReq = profession needed; skill = profession skill needed
--   tier = "high" | "medium" | "low" | "varies"; sale = "ah" | "vendor" | "mixed"
--   gph = { min, max, note } only where a source gives gold per hour
--   icon = item ID whose icon shows, or a texture path
--   drops = { { id, note } }; steps = strategy; alt = { name, text, farm = key }
--   faction = "Alliance" | "Horde" | nil (any); gathering = helps with Herbalism/Mining/Skinning
G.FARMS = {
	--------------------------------------------------------------------------
	-- Level 10-20: Linen Cloth
	--------------------------------------------------------------------------
	{ key = "southsea", name = "Southsea pirates", zone = "The Barrens", place = "Merchant Coast, south of Ratchet", map = BARRENS,
	  kind = "open", bracket = "10-20", pmin = 10, pmax = 20, mobs = "12-15", icon = 2589, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2589, "Southsea Brigand 35.1%, Cutthroat 35.1%, Privateer 35.6%" } },
	  steps = { "Go to the pirate camp on the Merchant Coast south of Ratchet.", "Pull the pirates steadily: the camp is dense, respawns quickly, and every pirate is a humanoid that drops cloth.", CLOTH_STEPS_TAIL },
	  note = "Linen Cloth camp" },
	{ key = "razormane", name = "Razormane quilboar", zone = "The Barrens", place = "Northern Barrens quilboar camps", map = BARRENS,
	  kind = "open", bracket = "10-20", pmin = 10, pmax = 20, mobs = "10-13", icon = 2589, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2589, "Thornweaver 35.6%, Water Seeker 35%, Geomancer 34.9%, Defender 34.7%" } },
	  steps = { "Find the Razormane quilboar camps in the northern Barrens.", "Chain-pull: the camps are low level, packed together and easy to pull one after another.", CLOTH_STEPS_TAIL } },
	{ key = "defias", name = "Defias farms", zone = "Westfall", place = "Defias farms of Westfall", map = WESTFALL, faction = "Alliance",
	  kind = "open", bracket = "10-20", pmin = 10, pmax = 20, mobs = "10-18", icon = 2589, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2589, "Defias Footpad 36%, Defias Raider 35.2%" } },
	  steps = { "Farm the Defias on the Westfall farms.", "Move between the groups: there are many humanoids and short walks between them.", CLOTH_STEPS_TAIL },
	  note = "The Alliance answer for Linen" },
	{ key = "ravenclaw", name = "Ravenclaw undead", zone = "Silverpine Forest", place = "Ravenclaw undead camps", map = SILVERPINE, faction = "Horde",
	  kind = "open", bracket = "10-20", pmin = 10, pmax = 20, mobs = "11-16", icon = 2589, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2589, "Ravenclaw Slave 34.8%, Hand of Ravenclaw 36%, Ravenclaw Champion 35.6%" } },
	  steps = { "Farm the Ravenclaw undead camps of Silverpine Forest.", "Undead drop cloth like humanoids do.", CLOTH_STEPS_TAIL },
	  note = "Handy for Horde players leaving Tirisfal" },

	--------------------------------------------------------------------------
	-- Level 20-30: Wool Cloth, spiders, condors
	--------------------------------------------------------------------------
	{ key = "mosshide", name = "Mosshide Gnolls", zone = "Wetlands", place = "Thelgen Rock, Wetlands", map = WETLANDS, x = 0.575, y = 0.735,
	  kind = "open", bracket = "20-30", pmin = 16, pmax = 24, mobs = "20-24", icon = 2592, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2592, "Mosshide Gnoll 25.1%, Mosshide Trapper 24.9%" }, { 2589, "also drops" } },
	  steps = { "Go to Thelgen Rock in the Wetlands (/way 57.5 73.5), close to Menethil Harbor.", "Kill the gnolls: they drop Wool Cloth in numbers and need no special gear.", CLOTH_STEPS_TAIL } },
	{ key = "mossspider", name = "Forest Moss Creepers", zone = "Hillsbrad Foothills", place = "Hillsbrad Foothills", map = HILLSBRAD, x = 0.536, y = 0.664,
	  pins = { { 0.502, 0.750, "second spot" } },
	  kind = "open", bracket = "20-30", pmin = 20, pmax = 24, mobs = "20-21", icon = 3182, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 3182, "Spider's Silk" } },
	  steps = { "Go to the spiders at /way 53.6 66.4 or /way 50.2 75.0 in Hillsbrad Foothills.", "The spiders die fast, so the farm needs no special gear.", "Sell Spider's Silk on the Auction House." } },
	{ key = "condor", name = "Dire Condors", zone = "Redridge Mountains", place = "Redridge Mountains", map = REDRIDGE, x = 0.415, y = 0.345,
	  kind = "open", bracket = "20-30", pmin = 18, pmax = 25, mobs = "around 20", icon = 1080, tier = "medium", sale = "mixed", gathering = true,
	  drops = { { 1080, "Tough Condor Meat" } },
	  steps = { "Go to the Dire Condors at /way 41.5 34.5 in Redridge Mountains.", "Kill the condors and loot the meat.", "Tough Condor Meat always sells." } },
	{ key = "windshear", name = "Windshear Mine kobolds", zone = "Stonetalon Mountains", place = "Windshear Mine, Stonetalon Mountains", map = STONETALON,
	  kind = "open", bracket = "20-30", pmin = 20, pmax = 30, mobs = "20-23", icon = 2592, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2592, "Windshear Stonecutter 46.8%, Vermin 46.3%, Digger 25.3%" } },
	  steps = { "Enter the Windshear Mine in the Stonetalon Mountains.", "Kill the kobolds inside: they drop Wool almost every other kill, the best Wool rate in the open world.", "Gather on the way and sell the Wool; it is the cloth players run short of." } },
	{ key = "foulweald", name = "Foulweald furbolgs", zone = "Ashenvale", place = "Foulweald furbolg village, Ashenvale", map = ASHENVALE,
	  kind = "open", bracket = "20-30", pmin = 22, pmax = 30, mobs = "23-25", icon = 2592, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 2592, "Foulweald Totemic 26.4%, Shaman 26.8%, Ursa 25.1%" } },
	  steps = { "Go to the Foulweald furbolg village in Ashenvale.", "The camps are packed, with many casters, and drop one Wool in four kills.", CLOTH_STEPS_TAIL } },

	--------------------------------------------------------------------------
	-- Level 30-40: Silk Cloth, elementals
	--------------------------------------------------------------------------
	{ key = "riverglades", name = "Riverglades humanoids", zone = "Riverglades", place = "Riverglades, between Redridge and the Burning Steppes", map = RIVERGLADES,
	  kind = "open", bracket = "30-40", pmin = 35, pmax = 42, mobs = "36-39", icon = 4306, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 4306, "Rog'mar Trainee 31%, Poacher 30.6%, Empowered Brute 30.5%, Harvest Sentry 51.9%" } },
	  steps = { "Go to the new Forever zone Riverglades, between Redridge and the Burning Steppes.", "Farm the busy humanoid camps: they are the right level for Silk.", CLOTH_STEPS_TAIL } },
	{ key = "desolace", name = "Burning Blade & Hatefury camps", zone = "Desolace", place = "Thunder Axe Fortress and the Hatefury satyr camps", map = DESOLACE,
	  kind = "open", bracket = "30-40", pmin = 30, pmax = 40, mobs = "30-33", icon = 4306, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 4306, "Burning Blade Felsworn 30.3%, Augur 30.8%, Adept 30.7%, Hatefury Betrayer 30.7%" } },
	  steps = { "Go to Thunder Axe Fortress or the Hatefury satyr camps in Desolace.", "The camps are dense and mostly casters, with about 30% Silk.", CLOTH_STEPS_TAIL } },
	{ key = "arathi_silk", name = "Arathi kobolds, ogres & farmhands", zone = "Arathi Highlands", place = "Drywhisker Gorge, Boulderfist Hall, Dabyrie farmstead", map = ARATHI,
	  kind = "open", bracket = "30-40", pmin = 30, pmax = 40, mobs = "30-38", icon = 4306, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 4306, "Drywhisker Surveyor 30.3%, Boulderfist Brute 30.5%, Dabyrie Laborer 31.1%" } },
	  steps = { "Farm the kobolds at Drywhisker Gorge, the ogres at Boulderfist Hall or the Dabyrie farm.", "All three are close to Refuge Pointe and Hammerfall.", CLOTH_STEPS_TAIL } },
	{ key = "arathi_exiles", name = "Arathi elemental Exiles", zone = "Arathi Highlands", place = "Four Circles of Binding, Arathi Highlands", map = ARATHI, x = 0.25, y = 0.30,
	  pins = { { 0.36, 0.58, "earth" }, { 0.52, 0.50, "air" }, { 0.66, 0.29, "water" } },
	  kind = "open", bracket = "30-40", pmin = 38, pmax = 45, mobs = "38+", icon = 7068, tier = "medium", sale = "ah",
	  drops = { { 7068, "fire, west circle" }, { 7067, "earth, middle circle" }, { 7069, "air, south circle" }, { 7070, "water, east circle" } },
	  steps = { "Each of the four Circles of Binding holds one kind of elemental.", "Fire is in the west (/way 25 30), earth in the middle (/way 36 58), air in the south (/way 52 50) and water in the east (/way 66 29).", "Expect competition on every layer." } },

	--------------------------------------------------------------------------
	-- Level 40-50: Mageweave Cloth
	--------------------------------------------------------------------------
	{ key = "nethergarde", name = "Nethergarde mobs", zone = "Blasted Lands", place = "Nethergarde, Blasted Lands", map = BLASTED,
	  kind = "open", bracket = "40-50", pmin = 45, pmax = 52, mobs = "46-50", icon = 4338, tier = "high", sale = "ah", gathering = true,
	  drops = { { 4338, "Nethergarde Engineer 77%, Foreman 75.7%, Soldier 73.4%" } },
	  steps = { "Go to the Nethergarde mobs in the Blasted Lands.", "They drop Mageweave on about three kills in four, the top Mageweave rate in the database.", "Check that they are hostile to your faction before you travel." } },
	{ key = "unseen", name = "The Unseen", zone = "Duskwood", place = "Duskwood", map = DUSKWOOD,
	  kind = "open", bracket = "40-50", pmin = 48, pmax = 54, mobs = "49-51", icon = 4338, tier = "high", sale = "ah", gathering = true,
	  drops = { { 4338, "The Unseen 73.4%" } },
	  steps = { "Find the Unseen in Duskwood.", "These level 49-51 undead drop Mageweave about 73% of the time.", CLOTH_STEPS_TAIL } },
	{ key = "tanaris_mageweave", name = "Dunemaul ogres & Southsea pirates", zone = "Tanaris", place = "Near Gadgetzan and the coast, Tanaris", map = TANARIS,
	  kind = "open", bracket = "40-50", pmin = 44, pmax = 50, mobs = "45-48", icon = 4338, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 4338, "Dunemaul Brute 35.7%, Enforcer 35.4%, Southsea Kidnapper 40.5%" } },
	  steps = { "Farm the Dunemaul ogres or the Southsea pirates on the coast near Gadgetzan.", CLOTH_STEPS_TAIL } },
	{ key = "darkiron", name = "Dark Iron dwarves", zone = "Searing Gorge", place = "Dark Iron camps all over Searing Gorge", map = SEARING,
	  kind = "open", bracket = "40-50", pmin = 44, pmax = 50, mobs = "45-48", icon = 4338, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 4338, "Dark Iron Kidnapper 62.4%, Slaver 33.4%, Taskmaster 34.8%" } },
	  steps = { "Farm the Dark Iron camps all over Searing Gorge.", "The Dark Iron Kidnappers drop Mageweave on 62% of kills.", CLOTH_STEPS_TAIL } },

	--------------------------------------------------------------------------
	-- Level 50-60: Runecloth
	--------------------------------------------------------------------------
	{ key = "shatterspear", name = "Shatterspear trolls", zone = "Darkshore", place = "Darkshore coast", map = DARKSHORE,
	  kind = "open", bracket = "50-60", pmin = 51, pmax = 60, mobs = "52-58", icon = 14047, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 14047, "Shatterspear Troll 37.5%, Drummer 37.4%" } },
	  steps = { "Go to the Shatterspear trolls on the Darkshore coast.", "This is the most-farmed Runecloth spot on Wowhead, with over 25,000 recorded kills.", CLOTH_STEPS_TAIL } },
	{ key = "hyjal", name = "Deadwood furbolgs & Ashen cultists", zone = "Mount Hyjal", place = "Mount Hyjal, close to the new quest hubs", map = HYJAL,
	  kind = "open", bracket = "50-60", pmin = 55, pmax = 60, mobs = "56-58", icon = 14047, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 14047, "Ashen Acolyte 33.4%, Deadwood Den Guardian 30.2%, Fel-Tender 31%, Fleshflay Ravener 35%" } },
	  steps = { "Go to the new Mount Hyjal zone.", "Farm the Deadwood furbolgs, Ashen cultists and undead: 30-35% Runecloth, close to the new quest hubs.", CLOTH_STEPS_TAIL } },
	{ key = "twilight", name = "Twilight Marauders", zone = "Silithus", place = "Twilight camps, Silithus", map = SILITHUS,
	  kind = "open", bracket = "50-60", pmin = 57, pmax = 60, mobs = "58-59", icon = 14047, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 14047, "Twilight Marauder 49%" } },
	  steps = { "Go to the Twilight camps in Silithus.", "Almost half of the Twilight Marauders drop Runecloth.", CLOTH_STEPS_TAIL } },
	{ key = "wpl", name = "Western Plaguelands undead", zone = "Western Plaguelands", place = "Western Plaguelands farms", map = WPL,
	  kind = "open", bracket = "50-60", pmin = 50, pmax = 58, mobs = "50-52", icon = 14047, tier = "low", sale = "ah", gathering = true,
	  drops = { { 14047, "Skeletal Flayer 29.9%, Slavering Ghoul 25.8%" } },
	  steps = { "Farm the undead at the Western Plaguelands farms.", "Slower than Darkshore, but many quests overlap here.", CLOTH_STEPS_TAIL } },

	--------------------------------------------------------------------------
	-- Level 60
	--------------------------------------------------------------------------
	{ key = "winterfall", name = "Winterfall furbolgs", zone = "Winterspring", place = "Winterfall Village, Winterspring, east of Everlook", map = WINTERSPRING,
	  kind = "open", bracket = "60", pmin = 58, pmax = 60, mobs = "56-58", icon = 14047, tier = "high", sale = "ah", gathering = true,
	  drops = { { 14047, "Winterfall Ursa 34.2%, Shaman 34.7%" }, { 12820, "about 10% of kills" } },
	  steps = { "Fly to Everlook and ride east to Winterfall Village.", "Circle the village, pulling the furbolgs in small groups; they drop Runecloth about one kill in three.", "Use this camp when Lake Kel'Theril is busy; the furbolgs are a level or two higher, so come at 58-60.", "Pick herbs and skin beasts between pulls if you have the profession.", "Sell Runecloth in stacks on the Auction House; keep Winterfall Firewater for the Auction House too." },
	  alt = { name = "Lake Kel'Theril Highborne", farm = "keltheril", text = "Anguished and Suffering Highborne share spawns; loop around the lake. Rare bonus: Formula: Enchant Weapon - Icy Chill (0.7%)." } },
	{ key = "keltheril", name = "Highborne at Lake Kel'Theril", zone = "Winterspring", place = "Lake Kel'Theril, Winterspring", map = WINTERSPRING, x = 0.503, y = 0.427,
	  kind = "open", bracket = "60", pmin = 55, pmax = 60, mobs = "54-56", icon = 14047, tier = "medium", sale = "ah", gathering = true,
	  drops = { { 14047, "Anguished and Suffering Highborne 24.6%" }, { 7972, "5.8-6.1%: vendor 4 silver, check the Auction House first" }, { 16223, "rare, 0.7%" } },
	  steps = { "Go to Lake Kel'Theril in Winterspring (/way 50.3 42.7).", "The two kinds of ghost share one respawn timer, so a loop around the water keeps enough mobs up.", "Other players may be camping them for Tears of Anguish (a secret questline)." },
	  alt = { name = "Winterfall furbolgs", farm = "winterfall", text = "When the lake is busy, the furbolgs near Everlook are the alternative; they drop Runecloth about one kill in three." } },
	{ key = "zf", name = "Solo Zul'Farrak", zone = "Zul'Farrak", place = "Zul'Farrak dungeon, Tanaris", map = TANARIS,
	  kind = "dungeon", bracket = "60", pmin = 60, pmax = 60, mobs = "44-54", icon = 272016, tier = "high", sale = "vendor",
	  gph = { min = 60, max = 70, note = "vendor prices only, solo Balance Druid with world buffs" },
	  drops = {}, dropsText = "Raw gold, vendor items and greens",
	  steps = { "Antu'sul: sneak past the first groups and kill the healing totem first.", "Witch Doctor Zum'rah: kill his ward at once, otherwise it raises zombies.", "The jump: back against the wall, jump first and only then press backwards.", "The stairs: break line of sight, kite the trolls until they talk, then kill Ruuzlu and Chief Ukorz Sandscalp.", "Hydromancer Velratha and Gahz'rilla: for Gahz'rilla you need the Mallet of Zul'Farrak.", "One run takes about 30 minutes. World buffs make the difference; the dungeon limit is 5 instances per hour." },
	  req = "Level 60, world buffs and decent gear" },
	{ key = "weekly", name = "Weekly: Pix Xizzix (Booty Bay)", zone = "Booty Bay", place = "Booty Bay, one of 4 dungeon quests", map = STV,
	  kind = "weekly", bracket = "60", pmin = 60, pmax = 60, mobs = "dungeon bosses", icon = 272001, tier = "varies", sale = "vendor",
	  drops = { { 271994, "reward: materials plus one vendor item" }, { 272016, "sells for 10 gold (about half of satchels)" }, { 272015, "sells for 20 gold" }, { 272014, "sells for 40 gold" }, { 272001, "sells for 100 gold" } },
	  steps = { "At level 60, pick up the weekly quest from Pix Xizzix in Booty Bay.", "Each version asks for one item from a boss in each of three dungeons: Blackrock Spire and Blackrock Depths; Dire Maul; Stratholme and Scholomance; or the Sunken Temple, Blackmaw Hold and Shaper's Terrace.", "The reward is an Undermine Satchel with materials and one item that sells to a vendor for 10 to 100 gold.", "Worth it when the week's dungeons are ones you run anyway for gear." } },

	--------------------------------------------------------------------------
	-- Profession farms
	--------------------------------------------------------------------------
	{ key = "herbalism", name = "Herb routes while farming", zone = "Any zone", place = "Any zone at your level, along a farm route",
	  kind = "profession", bracket = "all", profs = { "herbalism" }, profReq = "herbalism", icon = P .. "herbalism", tier = "ah", sale = "ah",
	  drops = { { 2447, "herbs of the zone" } },
	  steps = { "Take Herbalism and pick up herb nodes between pulls on any farm route.", "Cloth is only half of a farm: gathering on the way adds to it.", "Sell herbs in stacks on the Auction House." } },
	{ key = "mining", name = "Ore routes while farming", zone = "Any zone", place = "Any zone at your level, along a farm route",
	  kind = "profession", bracket = "all", profs = { "mining" }, profReq = "mining", icon = P .. "mining", tier = "ah", sale = "ah",
	  drops = { { 2770, "ore and stone of the zone" } },
	  steps = { "Take Mining and mine ore nodes between pulls on any farm route.", "Sell ore, stone and gems in stacks on the Auction House." } },
	{ key = "skinning", name = "Skinning beasts", zone = "Any zone", place = "Beast camps at your level",
	  kind = "profession", bracket = "all", profs = { "skinning" }, profReq = "skinning", icon = P .. "skinning", tier = "ah", sale = "ah",
	  drops = { { 2318, "low level" }, { 4234, "" }, { 4304, "" }, { 8170, "high level" } },
	  steps = { "Skin beasts between pulls; a hunter with Skinning earns from beasts as well.", "Sell leather on the Auction House." } },
	{ key = "fishing_trunks", name = "Mithril Bound Trunk fishing", zone = "Tanaris, Stranglethorn, Riverglades", place = "Tanaris coast, southern Stranglethorn Vale, Riverglades", map = TANARIS,
	  kind = "profession", bracket = "60", pmin = 45, pmax = 60, profs = { "fishing" }, profReq = "fishing", skill = 300, icon = P .. "fishing", tier = "medium", sale = "mixed",
	  gphNote = "about 10 gold an hour at vendor prices only (Fishing 300)",
	  drops = { { 21228, "holds cloth, leather, potions, greens and bags" }, { 13422, "Stonescale Eel swarms" }, { 6358, "Oily Blackmouth schools" } },
	  steps = { "Fish the Tanaris coast, southern Stranglethorn Vale or the Riverglades for Mithril Bound Trunks.", "Almost all of the money comes from trunks, not from the fish themselves.", "Open the trunks: they hold cloth, leather, potions, greens, bags and vendor items.", "Sell the cloth, potions and greens from trunks on the Auction House rather than vendoring them." } },
	{ key = "fishing_leveling", name = "Fishing while leveling", zone = "Stonetalon, Hillsbrad, Barrens", place = "Stonetalon, Lordamere Lake, the Barrens", map = STONETALON,
	  kind = "profession", bracket = "20-30", pmin = 10, pmax = 40, profs = { "fishing" }, profReq = "fishing", icon = P .. "fishing", tier = "low", sale = "mixed",
	  drops = { { 21113, "Watertight Trunk" }, { 21150, "Iron Bound Trunk" } },
	  steps = { "Fish while you level for Watertight and Iron Bound Trunks and vendor fish.", "It pays very little and is mainly worth it for the skill points." } },
	{ key = "fishing_azshara", name = "Azshara elemental water pools", zone = "Azshara", place = "Elemental water pools, Azshara", map = AZSHARA,
	  kind = "profession", bracket = "50-60", pmin = 50, pmax = 60, profs = { "fishing" }, profReq = "fishing", skill = 300, icon = P .. "fishing", tier = "medium", sale = "ah",
	  drops = { { 7080, "Essence of Water: alchemists buy it" } },
	  steps = { "Fish the elemental water pools in Azshara.", "Essence of Water is bought by alchemists for Frost Protection potions and transmutes." } },
	{ key = "cooking", name = "Cooking fish", zone = "Any city", place = "Cook fish from fishing",
	  kind = "profession", bracket = "all", profs = { "cooking", "fishing" }, profReq = "cooking", icon = P .. "cooking", tier = "ah", sale = "ah",
	  drops = { { 13422, "alchemists use it for Stonescale Oil" }, { 6358, "alchemists use it for Blackmouth Oil" } },
	  steps = { "Raw fish sell cheap because many players and bots fish them.", "Cook fish you catch, or use Stonescale Eel and Oily Blackmouth with Alchemy, which earns more than selling them raw.", "List fish in small stacks and keep the rest in the bank." } },

	--------------------------------------------------------------------------
	-- Profession cooldowns
	--------------------------------------------------------------------------
	{ key = "cd_arcanite", name = "Transmute: Arcanite", zone = "Alchemy cooldown", place = "Alchemy cooldown, every 47 hours (shared with other transmutes)",
	  kind = "profession", bracket = "all", cooldown = true, profs = { "alchemy" }, profReq = "alchemy", skill = 275, icon = 12360, tier = "ah", sale = "ah",
	  drops = { { 12360, "made from Thorium Bar and Arcane Crystal" }, { 12363, "reagent" } },
	  steps = { "Learn Transmute: Arcanite from Alchemist Pestlezugg in Gadgetzan, or buy it on the Auction House.", "Use it every 47 hours; transmutes share a cooldown, so you can't make both Arcanite and Legionite.", "Profit is the price of the bar minus the materials, and differs on every server and faction." } },
	{ key = "cd_legionite", name = "Transmute: Legionite", zone = "Alchemy cooldown", place = "Alchemy cooldown, every 47 hours (shared with other transmutes)",
	  kind = "profession", bracket = "all", cooldown = true, profs = { "alchemy" }, profReq = "alchemy", skill = 275, icon = 251290, tier = "ah", sale = "ah",
	  drops = { { 251290, "made from Heavy Thorium Bar and Fel Crystal" }, { 251291, "reagent" }, { 248819, "reagent" } },
	  steps = { "The recipe is a rare drop from Felguard Sentinel and Mazzogore in Hyjal, or can be bought on the Auction House.", "Use it every 47 hours; transmutes share a cooldown.", "Profit differs on every server and faction, so check your Auction House." } },
	{ key = "cd_mooncloth", name = "Mooncloth", zone = "Tailoring cooldown", place = "Tailoring cooldown, every 95 hours, only at a moonwell",
	  kind = "profession", bracket = "all", cooldown = true, profs = { "tailoring" }, profReq = "tailoring", skill = 230, icon = 14342, tier = "ah", sale = "ah",
	  drops = { { 14342, "made from 2 Felcloth" }, { 14256, "reagent" } },
	  steps = { "Learn Pattern: Mooncloth from Qia in Everlook at Tailoring 230.", "Use it every 95 hours, only at a moonwell.", "Profit differs on every server and faction." } },
	{ key = "cd_salt", name = "Salt Shaker", zone = "Leatherworking cooldown", place = "Leatherworking cooldown, every 71 hours",
	  kind = "profession", bracket = "all", cooldown = true, profs = { "leatherworking" }, profReq = "leatherworking", skill = 250, icon = 15409, tier = "ah", sale = "ah",
	  drops = { { 15409, "made from Deeprock Salt" }, { 8150, "reagent" }, { 15846, "needed to craft it" } },
	  steps = { "Get a Salt Shaker from an Engineer or the Auction House at Leatherworking 250.", "Use it every 71 hours to make Refined Deeprock Salt.", "Profit differs on every server and faction." } },
}

G.TIPS = {
	class = "Druids, Paladins and Shamans heal between pulls, so a long farm stays steady. Hunters and Warlocks let the pet take hits, with little downtime. Mages suit dense camps they can pull together.",
	gather = "Cloth is only half of a farm: with Herbalism, Mining or Skinning, pick up nodes and skin beasts between pulls.",
	sell = "Sell cloth and herbs in stacks, and do not vendor anything that crafters buy. Sell greens on the Auction House. Keep recipes and formulas that drop.",
}

-- retired farms (shown nowhere; kept so a refresh doesn't add them back by mistake)
G.RETIRED = {
	{ name = "Blackmaw Hold devotees", why = "Hotfixed: the Blackmaw Devotees no longer drop loot (Wowhead Forever news, 2026-11-16)." },
}

--------------------------------------------------------------------------
-- (1.2.134) Gold per hour estimates. Inputs only; the math is in GoldFarm/Core.lua (C.Estimate).
--   kind = "live"   : mobs = { { name, kph = timed kills/hr, coin = coin per kill (copper),
--                    drops = { { itemID, chance % per kill, average stack, vendor price (copper) }, ... } } }
--                    gear (weapons, armor) and drops under 1 % are left out
--   kind = "fixed"  : min, max (gold/hr) from a source; basis = "fixed" | "reported"
--   kind = "week"   : gold per week, average
--   kind = "craft"  : out = { itemID, count }, mats = { { itemID, count }, ... }; profit per craft
--   kind = "none"   : no reliable estimate; missing = what is missing
--   reported = { min, max, text } : a player-reported figure with a source, shown in small text under the estimate
--------------------------------------------------------------------------
G.EST = {
	southsea = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Southsea Brigand", kph = 71.7, coin = 13, drops = { {2589, 31.3, 1.98, 13}, {414, 3.9, 1, 6}, {1179, 2.3, 1, 6}, {5498, 2, 1, 200}, {858, 1.2, 1, 25} } },
	    { name = "Southsea Cannoneer", kph = 80.3, coin = 14, drops = { {2589, 32.5, 2.02, 13}, {414, 3.9, 1, 6}, {1179, 2.3, 1, 6}, {5498, 1.5, 1, 200}, {858, 1, 1, 25} } },
	    { name = "Southsea Cutthroat", kph = 74.7, coin = 15, drops = { {2589, 30.7, 2.04, 13}, {414, 3.2, 1, 6}, {5498, 1.8, 1, 200}, {1179, 1.7, 1, 6}, {858, 1.3, 1, 25}, {2455, 1, 1, 10} } },
	    { name = "Southsea Privateer", kph = 91.2, coin = 16, drops = { {2589, 31.9, 1.96, 13}, {414, 4.7, 1, 6}, {1179, 2.2, 1, 6}, {5498, 2, 1, 200}, {858, 1, 1, 25} } },
	  } },
	razormane = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Razormane Hunter", kph = 156.8, coin = 12, drops = { {2589, 31.1, 2, 13}, {4537, 4.1, 1, 6}, {1179, 2.3, 1, 6} } },
	    { name = "Razormane Defender", kph = 80.3, coin = 13, drops = { {2589, 30.6, 2.03, 13}, {4537, 3.9, 1, 6}, {1179, 1.7, 1, 6}, {858, 1.2, 1, 25} } },
	    { name = "Razormane Water Seeker", kph = 122.1, coin = 8, drops = { {2589, 29.2, 2, 13}, {4537, 4.4, 1, 6}, {1179, 2, 1, 6}, {858, 1.4, 1, 25} } },
	    { name = "Razormane Thornweaver", kph = 122.9, coin = 8, drops = { {2589, 31.4, 2, 13}, {4537, 4.1, 1, 6}, {1179, 2.2, 1, 6}, {858, 1.3, 1, 25} } },
	    { name = "Razormane Geomancer", kph = 92, coin = 15, drops = { {2589, 33.4, 2.01, 13}, {4537, 4.2, 1, 6}, {1179, 2.2, 1, 6}, {818, 1.9, 1, 100}, {2455, 1, 1, 10} } },
	  } },
	defias = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Defias Smuggler", kph = 104.1, coin = 11, drops = { {2589, 32, 2.01, 13}, {414, 4.3, 1, 6}, {1179, 2.3, 1, 6}, {858, 1.4, 1, 25} } },
	    { name = "Defias Trapper", kph = 98.8, coin = 12, drops = { {2589, 30.1, 2.01, 13}, {414, 3.9, 1, 6}, {1179, 2.1, 1, 6}, {858, 1.2, 1, 25} } },
	    { name = "Defias Pillager", kph = 69.8, coin = 16, drops = { {2589, 31.7, 2.03, 13}, {414, 4.2, 1, 6}, {1179, 2.1, 1, 6}, {858, 1.2, 1, 25} } },
	    { name = "Defias Looter", kph = 67.7, coin = 15, drops = { {2589, 31.6, 2.01, 13}, {414, 4, 1, 6}, {1179, 1.8, 1, 6}, {858, 1.5, 1, 25} } },
	    { name = "Defias Raider", kph = 136.5, coin = 23, drops = { {2589, 27.7, 2.09, 13}, {414, 3.3, 1, 6} } },
	    { name = "Defias Knuckleduster", kph = 74.3, coin = 20, drops = { {2592, 16.9, 1.5, 33}, {2589, 13.2, 2.06, 13}, {414, 3.6, 1, 6}, {858, 1.6, 1, 25}, {1179, 1.4, 1, 6} } },
	    { name = "Defias Pathstalker", kph = 75.3, coin = 18, drops = { {2589, 30.1, 2.05, 13}, {414, 4, 1, 6}, {1179, 1.5, 1, 6}, {858, 1, 1, 25} } },
	    { name = "Defias Highwayman", kph = 81.2, coin = 25, drops = { {2592, 18.8, 1.5, 33}, {2589, 14.8, 2.07, 13}, {414, 4.2, 1, 6}, {1179, 2, 1, 6}, {858, 1.5, 1, 25} } },
	  } },
	ravenclaw = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Ravenclaw Slave", kph = 72.4, coin = 11, drops = { {2589, 30, 2.01, 13}, {4605, 4, 1, 6}, {1179, 1.9, 1, 6}, {858, 1, 1, 25} } },
	  } },
	mosshide = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Mosshide Gnoll", kph = 88, coin = 34, drops = { {2592, 21.6, 1.5, 33}, {4306, 4.4, 1, 150}, {3770, 4.3, 1, 25}, {2589, 4.1, 1.95, 13}, {1205, 2.1, 1, 25}, {929, 1.3, 1, 75} } },
	    { name = "Mosshide Mongrel", kph = 83.7, coin = 43, drops = { {2592, 22.3, 1.52, 33}, {4306, 4.4, 1, 150}, {2589, 4.2, 2.03, 13}, {3770, 3.7, 1, 25}, {1205, 2.4, 1, 25}, {929, 1.3, 1, 75} } },
	    { name = "Mosshide Mistweaver", kph = 130.8, coin = 45, drops = { {2592, 21.4, 1.46, 33}, {2589, 4, 1.95, 13}, {4306, 4, 1, 150}, {3770, 3.9, 1, 25}, {1205, 1.9, 1, 25}, {929, 1.3, 1, 75} } },
	    { name = "Mosshide Fenrunner", kph = 70.4, coin = 51, drops = { {2592, 22.9, 1.51, 33}, {2589, 4.7, 1.99, 13}, {4306, 4.4, 1, 150}, {3770, 4, 1, 25}, {1205, 1.9, 1, 25}, {929, 1.6, 1, 75} } },
	    { name = "Mosshide Trapper", kph = 69.2, coin = 50, drops = { {2592, 21.2, 1.51, 33}, {2589, 4.3, 1.81, 13}, {4306, 4.1, 1, 150}, {3770, 3.2, 1, 25}, {1205, 2.1, 1, 25}, {929, 1, 1, 75} } },
	    { name = "Mosshide Brute", kph = 81.1, coin = 76, drops = { {2592, 21.3, 1.52, 33}, {3770, 4.1, 1, 25}, {2589, 4, 1.98, 13}, {4306, 3.8, 1, 150}, {1205, 1.9, 1, 25}, {929, 1.2, 1, 75} } },
	  } },
	mossspider = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Forest Moss Creeper", kph = 42.9, coin = 0, drops = { {1081, 26.9, 1, 50}, {2251, 22.6, 1, 12}, {4428, 16.2, 1, 331}, {878, 7.5, 1, 56}, {1288, 4, 1, 185}, {3182, 4, 1, 387} } },
	  } },
	condor = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Dire Condor", kph = 65.6, coin = 0, drops = { {6889, 56.2, 1, 4}, {4775, 33.5, 1, 28}, {1080, 30.8, 1, 78}, {17056, 26.7, 1, 7}, {4776, 11.3, 1, 41}, {556, 9.4, 1, 106}, {1464, 8.6, 1, 71}, {5114, 6.7, 1, 96}, {250188, 4.5, 1, 0}, {5115, 2.1, 1, 101} } },
	  } },
	windshear = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Windshear Digger", kph = 93.8, coin = 40, drops = { {2592, 19.1, 1.52, 33}, {2589, 3.8, 1.95, 13}, {4306, 3.5, 1, 150}, {4538, 3.4, 1, 25}, {1205, 1.9, 1, 25}, {929, 1.1, 1, 75} } },
	    { name = "Windshear Stonecutter", kph = 81, coin = 42, drops = {  } },
	    { name = "Windshear Geomancer", kph = 98, coin = 35, drops = { {2592, 16.3, 1.53, 33}, {2589, 11.6, 2.02, 13}, {249880, 3.7, 1, 1875}, {4537, 3.3, 1, 6}, {1179, 1.4, 1, 6} } },
	    { name = "Windshear Overlord", kph = 82.8, coin = 38, drops = { {2592, 18.3, 1.5, 33}, {4306, 6.6, 1, 150}, {2589, 3.9, 2.1, 13}, {4538, 3.1, 1, 25}, {929, 1.7, 1, 75}, {3385, 1.5, 1, 30} } },
	  } },
	foulweald = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Foulweald Warrior", kph = 68.1, coin = 46, drops = { {2592, 20.7, 1.49, 33}, {2589, 4.1, 2.06, 13}, {4306, 3.7, 1, 150}, {4538, 2.9, 1, 25}, {1205, 2.1, 1, 25}, {929, 1.3, 1, 75} } },
	    { name = "Foulweald Totemic", kph = 70.2, coin = 47, drops = { {2592, 21.2, 1.49, 33}, {4306, 4.2, 1, 150}, {4538, 3.9, 1, 25}, {2589, 3.8, 2.03, 13}, {1205, 2.3, 1, 25}, {929, 1.4, 1, 75} } },
	    { name = "Enraged Foulweald", kph = 91.2, coin = 29, drops = {  } },
	  } },
	riverglades = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Rog'mar Trainee", kph = 76.7, coin = 166, drops = { {4306, 25.7, 2.01, 150}, {4338, 4.4, 1, 250} } },
	    { name = "Rog'mar Poacher", kph = 64.6, coin = 159, drops = { {4306, 26.4, 1.98, 150}, {4338, 4.1, 1, 250} } },
	  } },
	desolace = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Burning Blade Augur", kph = 60.7, coin = 88, drops = { {4306, 25.3, 1.47, 150}, {3771, 4.3, 1, 50}, {2592, 3.6, 2.06, 33}, {6986, 2.6, 1, 50}, {1708, 2, 1, 50} } },
	    { name = "Burning Blade Reaver", kph = 58.9, coin = 82, drops = { {4306, 23.9, 1.49, 150}, {2592, 3.5, 1.93, 33}, {3771, 3.5, 1, 50}, {6986, 2.8, 1, 50}, {1708, 1.9, 1, 50}, {1710, 1.3, 1, 125}, {4338, 1, 1, 250} } },
	    { name = "Burning Blade Adept", kph = 62, coin = 97, drops = { {4306, 24.9, 1.47, 150}, {2592, 3.4, 2.02, 33}, {3771, 3.3, 1, 50}, {6986, 3.1, 1, 50}, {1708, 2.1, 1, 50}, {1710, 1, 1, 125} } },
	    { name = "Burning Blade Felsworn", kph = 64.6, coin = 86, drops = { {4306, 25.4, 1.5, 150}, {3771, 3.7, 1, 50}, {2592, 3.3, 1.97, 33}, {1708, 2.1, 1, 50}, {6986, 2.1, 1, 50}, {1710, 1.1, 1, 125} } },
	    { name = "Hatefury Rogue", kph = 69.5, coin = 85, drops = { {4306, 25, 1.49, 150}, {3771, 3.4, 1, 50}, {2592, 3.1, 1.87, 33}, {1708, 1.5, 1, 50}, {4338, 1.2, 1, 250}, {1710, 1, 1, 125} } },
	    { name = "Hatefury Trickster", kph = 70.4, coin = 93, drops = { {4306, 23, 1.49, 150}, {3771, 3.9, 1, 50}, {2592, 3.5, 2.08, 33}, {1708, 2.2, 1, 50}, {1710, 1.2, 1, 125} } },
	    { name = "Hatefury Felsworn", kph = 65.2, coin = 96, drops = { {4306, 26, 1.5, 150}, {2592, 3.8, 1.96, 33}, {3771, 3.6, 1, 50}, {1708, 2.4, 1, 50}, {1710, 1.3, 1, 125}, {3385, 1, 1, 30} } },
	    { name = "Hatefury Betrayer", kph = 83.6, coin = 95, drops = { {4306, 25.3, 1.52, 150}, {3771, 4.2, 1, 50}, {2592, 3.3, 2, 33}, {1708, 1.7, 1, 50}, {1710, 1.1, 1, 125} } },
	    { name = "Hatefury Shadowstalker", kph = 82.2, coin = 87, drops = { {4306, 23, 1.48, 150}, {3771, 3.6, 1, 50}, {2592, 2.6, 2.14, 33}, {1708, 1.5, 1, 50}, {1710, 1.2, 1, 125} } },
	    { name = "Hatefury Hellcaller", kph = 85.1, coin = 103, drops = { {4306, 24.7, 1.52, 150}, {3771, 3.9, 1, 50}, {2592, 3.8, 2.03, 33}, {1708, 2.4, 1, 50}, {1710, 1.4, 1, 125} } },
	  } },
	arathi_silk = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Drywhisker Kobold", kph = 56.6, coin = 126, drops = { {4306, 26.5, 1.49, 150}, {4539, 3.7, 1, 50}, {2592, 3.2, 1.97, 33}, {1708, 2, 1, 50}, {1710, 1.3, 1, 125} } },
	    { name = "Drywhisker Surveyor", kph = 73.7, coin = 157, drops = { {4306, 27.5, 2, 150}, {4338, 4.6, 1, 250}, {4539, 4.1, 1, 50}, {1708, 2.3, 1, 50}, {1710, 1.3, 1, 125} } },
	    { name = "Drywhisker Digger", kph = 66.8, coin = 149, drops = { {4306, 27.4, 2.02, 150}, {4338, 4.4, 1, 250}, {4539, 4.2, 1, 50}, {1708, 2.1, 1, 50}, {1710, 1.5, 1, 125} } },
	    { name = "Boulderfist Ogre", kph = 61.9, coin = 86, drops = { {4306, 23.7, 1.47, 150}, {213422, 7.1, 1, 0}, {3771, 3.2, 1, 50}, {2592, 3.2, 2.01, 33}, {1708, 1.7, 1, 50}, {1710, 1.2, 1, 125} } },
	    { name = "Boulderfist Enforcer", kph = 81, coin = 118, drops = { {4306, 26.7, 1.49, 150}, {213422, 7.7, 1, 0}, {3771, 3.9, 1, 50}, {2592, 3.2, 2.12, 33}, {1708, 1.9, 1, 50} } },
	    { name = "Boulderfist Brute", kph = 61.5, coin = 121, drops = { {4306, 26.3, 1.51, 150}, {3771, 4.2, 1, 50}, {213422, 4, 1, 0}, {2592, 3.6, 2.05, 33}, {1708, 2.4, 1, 50}, {1710, 1.4, 1, 125} } },
	    { name = "Boulderfist Magus", kph = 60.4, coin = 130, drops = { {4306, 23, 2.03, 150}, {4338, 5.3, 1, 250}, {3771, 4.4, 1, 50}, {213422, 3.7, 1, 0}, {1708, 1.8, 1, 50}, {1710, 1.6, 1, 125} } },
	    { name = "Dabyrie Laborer", kph = 122.4, coin = 88, drops = { {4306, 25.7, 1.5, 150}, {1707, 3.9, 1, 62}, {2592, 3.8, 1.98, 33}, {1708, 1.7, 1, 50}, {1710, 1.5, 1, 125} } },
	  } },
	arathi_exiles = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Burning Exile", kph = 46.1, coin = 0, drops = { {4479, 34.4, 1, 178}, {4787, 33.3, 1, 577}, {3857, 13.3, 1, 125}, {7068, 12.1, 1, 400} } },
	    { name = "Cresting Exile", kph = 39.5, coin = 0, drops = { {4791, 30.8, 2.95, 133}, {4481, 26.4, 1, 176}, {7070, 8.6, 1, 400} } },
	  } },
	tanaris_mageweave = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Dunemaul Enforcer", kph = 73.7, coin = 238, drops = { {4338, 28.6, 2.01, 250}, {4599, 3.8, 1, 100}, {1645, 1.9, 1, 100}, {3928, 1.2, 1, 250} } },
	    { name = "Dunemaul Brute", kph = 73.2, coin = 255, drops = { {4338, 29.5, 2.02, 250}, {4599, 3.7, 1, 100}, {1645, 1.9, 1, 100}, {3928, 1.1, 1, 250} } },
	    { name = "Southsea Pirate", kph = 69.6, coin = 239, drops = { {4338, 22.7, 1.5, 250}, {4306, 8.5, 1.52, 150}, {9260, 5.8, 1, 400}, {9276, 4.4, 1, 100}, {3927, 4.2, 1, 150}, {1645, 2, 1, 100}, {3928, 1.2, 1, 250}, {251397, 1.1, 1, 2500} } },
	    { name = "Southsea Freebooter", kph = 74.9, coin = 227, drops = { {4338, 22.6, 1.49, 250}, {4306, 9.1, 1.49, 150}, {9260, 6.3, 1, 400}, {9276, 4.3, 1, 100}, {3927, 4, 1, 150}, {1645, 2, 1, 100}, {3928, 1.3, 1, 250} } },
	    { name = "Southsea Dock Worker", kph = 81.8, coin = 214, drops = { {4338, 22, 1.51, 250}, {4306, 9.2, 1.49, 150}, {9260, 6.1, 1, 400}, {3927, 4.1, 1, 150}, {9276, 4.1, 1, 100}, {1645, 2, 1, 100}, {3928, 1.2, 1, 250} } },
	    { name = "Southsea Swashbuckler", kph = 78.4, coin = 236, drops = { {4338, 22.7, 1.49, 250}, {4306, 8.4, 1.51, 150}, {9260, 6.6, 1, 400}, {9276, 4.5, 1, 100}, {3927, 4.2, 1, 150}, {1645, 2.2, 1, 100}, {3928, 1.3, 1, 250} } },
	    { name = "Southsea Kidnapper", kph = 85.8, coin = 194, drops = { {4338, 18.3, 1.57, 250}, {4306, 7.4, 1.51, 150}, {9260, 5.5, 1, 400}, {9276, 4.1, 1, 100}, {3927, 3.3, 1, 150}, {1645, 1.2, 1, 100}, {6149, 1.2, 1, 120}, {3928, 1.1, 1, 250} } },
	  } },
	darkiron = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Dark Iron Geologist", kph = 52.2, coin = 212, drops = { {4338, 21, 1.53, 250}, {4306, 8.4, 1.54, 150}, {4601, 3.5, 1, 100}, {1645, 1.9, 1, 100}, {3928, 1.1, 1, 250} } },
	    { name = "Dark Iron Steamsmith", kph = 63.4, coin = 249, drops = { {4338, 29.8, 2.07, 250}, {4601, 3.5, 1, 100}, {1645, 2.3, 1, 100} } },
	    { name = "Dark Iron Slaver", kph = 51.4, coin = 213, drops = { {4338, 29.6, 2, 250}, {4601, 3.9, 1, 100}, {1645, 1.9, 1, 100}, {3928, 1.2, 1, 250} } },
	    { name = "Dark Iron Taskmaster", kph = 53.3, coin = 240, drops = { {4338, 28.2, 2.01, 250}, {4601, 4.1, 1, 100}, {1645, 2.1, 1, 100}, {21547, 1, 1, 2500}, {3928, 1, 1, 250}, {252859, 1, 1, 3000} } },
	    { name = "Dark Iron Lookout", kph = 51.6, coin = 226, drops = { {4338, 28.7, 2.04, 250}, {4601, 3.6, 1, 100}, {1645, 2.1, 1, 100}, {3928, 1.2, 1, 250} } },
	    { name = "Dark Iron Watchman", kph = 57.5, coin = 243, drops = { {4338, 21.5, 1.5, 250}, {4306, 9.7, 1.52, 150}, {4601, 4.1, 1, 100}, {1645, 2.2, 1, 100} } },
	    { name = "Dark Iron Kidnapper", kph = 69.5, coin = 0, drops = { {4338, 27.4, 1.97, 250}, {4601, 4.5, 1, 100}, {1645, 3.5, 1, 100}, {3928, 1.7, 1, 250} } },
	    { name = "Dark Iron Steelshifter", kph = 66.1, coin = 206, drops = { {4338, 23.2, 1.5, 250}, {4306, 9.7, 1.47, 150}, {4601, 3.7, 1, 100}, {1645, 2.3, 1, 100}, {6149, 1, 1, 120} } },
	  } },
	hyjal = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Deadwood Den Guardian", kph = 63.9, coin = 145, drops = { {263439, 42.9, 1, 200}, {14047, 31.5, 2.02, 400}, {8952, 4, 1, 200}, {8766, 2.2, 1, 200}, {249796, 1.5, 1, 100}, {13446, 1.2, 1, 1000} } },
	    { name = "Deadwood Fel-Tender", kph = 70.2, coin = 152, drops = { {263439, 43.7, 1, 200}, {14047, 31.5, 2, 400}, {8952, 4, 1, 200}, {8766, 2.3, 1, 200}, {249796, 1.3, 1, 100}, {13446, 1.1, 1, 1000} } },
	    { name = "Deadwood Totemic", kph = 83, coin = 151, drops = { {263439, 42.7, 1, 200}, {14047, 31.7, 1.99, 400}, {8952, 4, 1, 200}, {8766, 2.1, 1, 200}, {249796, 1.3, 1, 100}, {13446, 1, 1, 1000} } },
	    { name = "Ashen Acolyte", kph = 72.9, coin = 245, drops = { {14047, 30.2, 2.01, 400}, {8952, 3.7, 1, 200}, {8766, 2, 1, 200}, {13446, 1.2, 1, 1000} } },
	    { name = "Fleshflay Ravener", kph = 61.1, coin = 534, drops = { {14047, 32.7, 1.99, 400}, {6530, 18.1, 1, 25}, {7972, 5.9, 1, 400}, {8948, 4.4, 1, 200}, {8766, 2.3, 1, 200}, {13446, 1.4, 1, 1000}, {12808, 1.1, 1, 1000} } },
	  } },
	wpl = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Skeletal Flayer", kph = 81, coin = 330, drops = { {14047, 23.5, 1.49, 400}, {7972, 4.8, 1, 400}, {8948, 4.3, 1, 200}, {8766, 2.2, 1, 200}, {13446, 1.5, 1, 1000} } },
	    { name = "Slavering Ghoul", kph = 81.2, coin = 309, drops = { {14047, 22.2, 1.49, 400}, {6530, 18.3, 1, 25}, {7972, 4.4, 1, 400}, {8948, 4.2, 1, 200}, {8766, 2.2, 1, 200}, {13446, 1.2, 1, 1000} } },
	  } },
	winterfall = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Winterfall Ursa", kph = 66.1, coin = 375, drops = { {14047, 31, 2, 400}, {21383, 13.3, 1, 200}, {12820, 9.1, 1, 0}, {8953, 4.5, 1, 200}, {8766, 2.1, 1, 200}, {20742, 1.7, 1, 0}, {13446, 1.3, 1, 1000}, {15779, 1.2, 1, 15000} } },
	    { name = "Winterfall Shaman", kph = 64.4, coin = 479, drops = { {14047, 31.2, 2.04, 400}, {21383, 11.6, 1, 200}, {12820, 9.1, 1, 0}, {8953, 4.5, 1, 200}, {20742, 2.3, 1, 0}, {8766, 2.3, 1, 200}, {13446, 1.4, 1, 1000} } },
	  } },
	keltheril = { kind = "live", source = "ForeverGuideHub Gold Hunt loot recorded in game on WoW Forever (drop chances, coin per kill) and its timed kills per hour (at least 30 timed kills per mob); prices: vendor price or your own scan",
	  mobs = {
	    { name = "Suffering Highborne", kph = 72.2, coin = 341, drops = { {14047, 20.9, 1.48, 400}, {7972, 4.7, 1, 400}, {8948, 3.6, 1, 200}, {8766, 1.5, 1, 200}, {254122, 1, 1, 6250} } },
	    { name = "Anguished Highborne", kph = 77.3, coin = 333, drops = { {14047, 20, 1.48, 400}, {7972, 3.9, 1, 400}, {8948, 3.4, 1, 200}, {8766, 1.9, 1, 200}, {13446, 1.1, 1, 1000} } },
	  } },
	zf = { kind = "fixed", basis = "fixed", min = 60, max = 70, note = "vendor prices only, solo Balance Druid with world buffs",
	  source = "stored Zul'Farrak figure (Nutri, Balance Druid, vendor prices only)" },
	fishing_trunks = { kind = "fixed", basis = "reported", min = 12, max = 25,
	  source = "Forever Stacks fishing gold: players report 12-25 g/hr (Fishing 300)" },
	fishing_azshara = { kind = "fixed", basis = "reported", min = 20, max = 25, note = "with a Fishing Hut in the pools",
	  source = "ConquestCapped WoW Forever fishing gold: Fishing Hut in the elemental water pools, Azshara, 20-25 g/hr" },
	weekly = { kind = "week", gold = 31, source = "Vi.ki Gold Guide: about 31 g per week average (Nov 15-22 readings)" },
	cd_arcanite = { kind = "craft", out = { 12360, 1 }, mats = { { 12359, 1 }, { 12363, 1 } }, source = "Wowhead Forever Transmute: Arcanite: 1 Thorium Bar + 1 Arcane Crystal" },
	cd_legionite = { kind = "craft", out = { 251290, 1 }, mats = { { 251291, 1 }, { 248819, 1 } }, source = "Wowhead Forever Transmute: Legionite: 1 Heavy Thorium Bar + 1 Fel Crystal" },
	cd_mooncloth = { kind = "craft", out = { 14342, 1 }, mats = { { 14256, 2 } }, source = "wowforever.be profession cooldowns: Mooncloth from 2 Felcloth" },
	cd_salt = { kind = "craft", out = { 15409, 1 }, mats = { { 8150, 1 } }, tool = 15846, source = "Forever Atlas, live client SpellReagents: Salt Shaker turns 1 Deeprock Salt into Refined Deeprock Salt" },
	nethergarde = { kind = "none", missing = "no Forever drop table for the Nethergarde Engineer, Foreman and Soldier (ForeverGuideHub has none; Wowhead Forever shows Classic Era loot), so no drop chances to calculate from" },
	unseen = { kind = "none", missing = "no Forever drop table for The Unseen in Duskwood (not in the ForeverGuideHub loot data), so no drop chances to calculate from" },
	shatterspear = { kind = "none", missing = "no Forever drop table for the Shatterspear trolls (not in the ForeverGuideHub loot data; other sites list Classic Era drops), so no drop chances to calculate from" },
	twilight = { kind = "none", missing = "no Forever drop table for the Twilight Marauders (Wowhead Forever says its numbers are from Classic Era), so no drop chances to calculate from" },
	herbalism = { kind = "none", missing = "no timed nodes per hour for herb routes (the only nodes/hr found is an untimed estimate of about 50 an hour with Classic node loot), and the route covers any zone" },
	mining = { kind = "none", missing = "no sourced nodes per hour for ore routes, and the route covers any zone" },
	skinning = { kind = "none", missing = "no sourced skins per hour for general beast camps, and the farm covers any zone" },
	fishing_leveling = { kind = "none", missing = "no sourced gold per hour or casts per hour for fishing while leveling" },
	cooking = { kind = "none", missing = "no sourced crafts per hour for cooking fish; profit is only known per dish" },
}
	G.EST.arathi_exiles.reported = { min = 14, max = 14, text = "Reported 14 gold/hr (Thundering and Rumbling Exiles, Nov 30 four-hour test, Forever Stacks)" }
	G.EST.tanaris_mageweave.reported = { min = 14, max = 17, text = "Reported 14-17 gold/hr (Southsea Lost Rigger Cove, Nov, Forever Stacks; at launch-week prices)" }
	G.EST.winterfall.reported = { min = 25, max = 45, text = "Reported 25-45 gold/hr (ConquestCapped level 60 gold farms)" }
