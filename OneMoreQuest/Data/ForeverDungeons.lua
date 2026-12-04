-- One More Quest: WoW Forever dungeon data (decision 254).
-- Boss loot replaces the AtlasLoot classic lists for these dungeons (WoW Forever changed their loot and
-- added four new dungeons); trash drops and items without a known ID are left out. Quest starts only fill gaps of
-- Data/DungeonGuide.lua. kind "inside" = the quest giver stands inside the dungeon (no arrow).
-- v1.3.26: quest starts of the new dungeons follow Wowhead "Every dungeon quest location" of 2026-11-05 (new prerequisite
-- chains on live servers); coordinates of classic quest givers from QuestieDB.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest
OMQ.DungeonLoot = OMQ.DungeonLoot or {}
OMQ.DungeonLoot.rol = { { 250660, 271204, 271205, 271206 }, { 250483, 271201, 271202, 271203 }, { 250631, 271207, 271208, 271216 }, { 256097, 271209, 271210, 271217 }, { 250657, 271213, 271214, 271215, 273085, 273103 }, { 256035, 271211, 271212, 271218 }, { 0, 6641, 6642 } }
OMQ.DungeonLoot.sfk = { { 3914, 5254, 273457, 273456 }, { 3864, 6341, 932, 251341, 251362, 251363, 251364, 252781, 252782, 253902, 253904, 253906, 253908, 253910, 253912, 251381, 251382, 252799, 252801, 252803, 253940, 253946, 253948 }, { 3886, 1292, 6226, 6633 }, { 3887, 6321, 6323, 273637 }, { 4278, 6320, 3191, 273643, 273105, 6341 }, { 4279, 6318, 6319, 273645 }, { 3872, 6642, 6641 }, { 4627, 5943 }, { 4274, 6340, 3230, 273646, 251380 }, { 3927, 3748, 6314, 273647 }, { 4275, 6324, 6392, 6220 } }
OMQ.DungeonLoot.bfd = { { 4887, 6907, 6908, 273839, 251382, 252801, 253940, 253942 }, { 4831, 888, 3078, 11121, 252798, 251382, 251383, 253944 }, { 6243, 6906, 6905, 1470, 273840, 251375, 251377, 252820, 252821, 252825, 253978, 253980, 273141 }, { 12902, 273843, 273841, 273842, 253978, 253982, 251377 }, { 4830, 6901, 6904, 6902, 251375, 252825, 253978, 253982 }, { 4832, 1155, 6903, 273846, 252820, 252821, 252822, 252823, 252825, 253982 }, { 4829, 6911, 6910, 6909, 251376, 251377, 251378, 252821, 252824, 253980, 253984 } }
OMQ.DungeonLoot.wc = { { 3669, 6460, 10410, 6465 }, { 3671, 10412, 5404, 6446, 273088 }, { 3653, 13245, 6447, 273084 }, { 3670, 6472, 6473, 273089 }, { 3674, 6449, 6448, 273137 }, { 3673, 6469, 5970, 10411, 6459 }, { 5775, 6630, 6631, 6629 }, { 3654, 6461, 6627, 6463, 10441 }, { 5912, 5243, 6632, 252781 } }
OMQ.DungeonLoot.rfc = { { 11517, 272999, 272996, 272998, 252781, 252782 }, { 11520, 14149, 14148, 14145, 251361, 251362, 251363, 252782 }, { 11518, 14150, 14147, 14151, 251360, 253906 }, { 11519, 273003, 273007, 273005, 252780, 252782, 253908, 253910 } }
OMQ.DungeonLoot.stk = { { 1696, 273805, 273804, 273806, 251380, 251382, 253942 }, { 1666, 2280, 273807, 273808, 251379, 252825 }, { 1717, 273809, 273810, 273811, 251377 }, { 1663, 273817, 273819, 273820, 251375, 251376, 252820, 252821 }, { 1716, 273827, 273824, 273825, 273829, 252824, 253976, 253986 }, { 1720, 3228, 2941, 2942 } }
OMQ.DungeonLoot.sml = { { 3974, 7756, 3456, 7710 }, { 6487, 7714, 7713, 274293, 7712, 7711, 7146 } }
OMQ.DungeonLoot.hot = { { 261306, 270227, 271096, 271097 }, { 0, 270230, 270231, 271095 }, { 261311, 270228, 271098, 270229 }, { 261319, 270256, 270260, 270261, 274286 } }
OMQ.DungeonLoot.smg = { { 3983, 7682, 7683, 274290 }, { 6490, 7709, 7708, 7731 }, { 6488, 7691, 7690, 7689 }, { 6489, 7688, 7687, 7686 }, { 4543, 7685, 7684, 274291, 252822 } }
OMQ.DungeonLoot.exc = { { 260322, 273024, 273022, 273023 }, { 260325, 273025, 273026, 273027, 273106 }, { 260326, 273028, 273029, 273030, 270866, 273097 } }
OMQ.DungeonLoot.dal = { { 247126, 273032 }, { 245999, 273031 }, { 246017, 273046, 273099 }, { 246008, 273041 }, { 246016, 273045 }, { 246020, 273052, 273103 } }
OMQ.DungeonLoot.gnom = { { 7361, 9445, 274043, 274042 }, { 7079, 9452, 9453, 9454 }, { 6235, 9446, 9447, 9448 }, { 6229, 9449, 9450, 274068 }, { 7800, 9458, 9459, 9461, 9492 }, { 6228, 9455, 9456, 9457 } }
OMQ.DungeonLoot.rfk = { { 6168, 274155, 274149, 274152 }, { 4424, 6681, 274158, 274159, 252820 }, { 4428, 2816, 6685, 6682 }, { 4420, 6687, 6686, 274161, 251379, 252821 }, { 4422, 6691, 6690, 274160, 251378 }, { 4421, 6693, 6694, 6692, 273103 }, { 4425, 6695, 6697, 6696 }, { 4842, 6689, 6688 } }
OMQ.DungeonLoot.dm = { { 644, 872, 5187, 273289, 251362, 251364, 253906 }, { 3586, 5443, 5444 }, { 642, 1937, 2169, 285292 }, { 643, 5194, 5195, 273293, 273092, 251360, 251364, 253902 }, { 1763, 1156, 5199, 273297, 252777, 252778, 252780, 252782, 253904, 253906, 273086 }, { 646, 7230, 5192, 5196, 284715, 251362, 252779, 252780, 252781, 252782 }, { 647, 5201, 10403, 5200 }, { 639, 5193, 5202, 10399, 5191, 2874, 252799, 252800, 252801, 252803, 253938, 253948 }, { 645, 5198, 5197, 273298, 251360, 252778, 252779, 253910, 253912, 273102 } }
-- Blackmaw Hold and Shaper's Terrace (decision 831): bosses, NPC ids and boss loot after the Wowhead Forever dungeon
-- guides and Warcraft Tavern, 2026-12-01 (order as Wowhead lists them; the last boss ends the dungeon, see final below)
OMQ.DungeonLoot.bmh = { { 247195, 280064, 280062, 280063 }, { 247206, 280058, 280057, 280056 }, { 247198, 280061, 280059, 280060 },
    { 247231, 280072, 280073, 280071 }, { 247207, 280067, 280066, 280065 }, { 247209, 280070, 280069, 280068 },
    { 247234, 280076, 280075, 280074 }, { 269104, 280079, 280080 }, { 247412, 280081, 280082 }, { 269111, 280078, 280077 } }
OMQ.DungeonLoot.shp = { { 253201, 280010, 280011, 280009 }, { 262297, 280026, 280027 }, { 261974, 280028, 280029 },
    { 261813, 280016, 280017, 280015 }, { 262081, 280031, 280032 }, { 261812, 280019, 280018, 280020 }, { 272561 },
    { 261811, 280013, 280014, 280012 }, { 262127, 280045, 280022, 280021 }, { 261809, 280024, 280025, 280023, 273116, 273128 } }
OMQ.QuestStarts = OMQ.QuestStarts or {}
local S = OMQ.QuestStarts
S[5724] = { 5724, "Returning the Lost Satchel", "Grimtotem Satchel", nil, 0, 0.0, 0.0, "inside" }
S[96393] = { 96391, "Underground Map", "Dark Iron Spies", nil, 1426, 77.0, 60.0, "npc" }
S[98423] = { 98423, "The Treaty of Understanding", "Stone Tablet", nil, 0, 0.0, 0.0, "inside" }
S[96395] = { 96395, "An Ancient Grudge", "Ghostly Attendant", nil, 0, 0.0, 0.0, "inside" }
S[92401] = { 92401, "A Frightened Request", "Tabitha Heartweaver", nil, 1421, 44.5, 43.0, "npc" }
S[92422] = { 356, "Rear Guard Patrol", "Deathguard Linnea", nil, 1420, 65.5, 60.3, "npc" }
S[95216] = { 447, "A Recipe For Death", "Apothecary Renferrel", nil, 1421, 42.8, 40.9, "npc" }
S[92421] = { 92421, "Light's Justice", "Morbin Lightbane", nil, 1458, 57.9, 89.5, "npc" }
S[97288] = { 97288, "Unending Torment", "", nil, 0, 0.0, 0.0, "item" }
S[95250] = { 95250, "Abominable Creatures", "Captain Truman", nil, 0, 0.0, 0.0, "inside" }
S[95195] = { 95195, "Bloodied Insignia", "", nil, 0, 0.0, 0.0, "item" }
S[92415] = { 92415, "Remember That I Love You", "", nil, 0, 0.0, 0.0, "item" }
S[95189] = { 95189, "Crest of Lordaeron", "", nil, 0, 0.0, 0.0, "item" }
S[95204] = { 95204, "Crest of Lordaeron", "", nil, 0, 0.0, 0.0, "item" }
S[92753] = { 92742, "Testing the Wells", "Alba Fairmoon", nil, 1436, 53.0, 53.3, "npc" }
S[6562] = { 6562, "Trouble in the Deeps", "Tsunaman", nil, 1442, 47.2, 64.2, "npc" }
S[98815] = { 469, "Daily Delivery", "Einar Stonegrip", nil, 1437, 49.9, 39.4, "npc" }
S[95772] = { 95772, "Songblade Search", "Dorin Songblade", nil, 1433, 25.6, 46.6, "npc" }
S[95646] = { 95646, "Horrors in the Highland", "Rethiel the Greenwarden", nil, 1437, 56.4, 40.4, "npc" }
S[95647] = { 95737, "Seeking Caitlin", "Llana", nil, 1440, 35.0, 48.5, "npc" }
S[95809] = { 95737, "Seeking Caitlin", "Llana", nil, 1440, 35.0, 48.5, "npc" }
S[95810] = { 95810, "Lost Relic Carry", "Titan Relic", nil, 0, 0.0, 0.0, "item" }
S[98824] = { 95810, "Lost Relic Carry", "Titan Relic", nil, 0, 0.0, 0.0, "item" }
S[95664] = { 95664, "Elder Knowledge", "Titan Relic", nil, 0, 0.0, 0.0, "item" }
S[95697] = { 95697, "Changing Tastes", "Borstan", nil, 1454, 57.2, 53.3, "npc" }
S[98823] = { 95664, "Elder Knowledge", "Titan Relic", nil, 0, 0.0, 0.0, "item" }
S[95682] = { 95663, "Dragonmaw Rumors", "Zaruk", nil, 1417, 74.0, 36.0, "npc" }
S[95795] = { 95795, "Fallen in the Fen", "Daewyn Songblade", nil, 0, 0.0, 0.0, "inside" }
S[2948] = { 2948, "Gnome Improvement", "Talvash del Kissel", nil, 1455, 35.7, 4.0, "npc" }
S[2950] = { 2950, "Nogg's Ring Redo", "Nogg", nil, 1454, 76.0, 25.0, "npc" }
S[96986] = { 96986, "The Grave Knight", "Melisara", nil, 1424, 62.6, 20.6, "npc" }
S[96988] = { 96988, "Source of Power", "Doctor Martin Felben", nil, 1458, 46.6, 74.1, "npc" }
S[96987] = { 96987, "Opportunistic Education", "Rexxie Copperclutch", nil, 0, 0.0, 0.0, "inside" }
S[96984] = { 96984, "Heart of Disruption", "Image of Archmage Modera", nil, 1416, 9.2, 60.0, "npc" }
S[92489] = { 92489, "Power Overwhelming", "High Sorcerer Andromath", nil, 1453, 48.8, 87.6, "npc" }
S[92458] = { 92458, "Heart of Disruption", "Image of Archmage Modera", nil, 1416, 9.2, 60.0, "npc" }
S[92456] = { 92456, "A Green Sample", "Shylamiir", nil, 1453, 31.4, 62.8, "npc" }
S[92457] = { 92457, "Starving Arcane", "Image of Archmage Modera", nil, 1416, 9.2, 60.0, "npc" }
S[96800] = { 96800, "Past Due", "Magus Olvek", nil, 1416, 9.7, 61.9, "npc" }
OMQ.DungeonEntrances = OMQ.DungeonEntrances or {}
OMQ.DungeonEntranceNotes = {}
OMQ.DungeonEntrances.rol = OMQ.DungeonEntrances.rol or { { 1420, 63.4, 67.4 } }
OMQ.DungeonEntranceNotes.rol = "Dungeon entrance in the Ruins of Lordaeron"
OMQ.DungeonEntrances.sfk = OMQ.DungeonEntrances.sfk or { { 1421, 44.8, 67.8 } }
OMQ.DungeonEntranceNotes.sfk = "Dungeon entrance north of Pyrewood Village"
OMQ.DungeonEntrances.bfd = OMQ.DungeonEntrances.bfd or { { 1440, 14.5, 14.2 } }
OMQ.DungeonEntranceNotes.bfd = "Dungeon entrance on the Zoram Strand"
OMQ.DungeonEntrances.wc = OMQ.DungeonEntrances.wc or { { 1413, 46.0, 36.4 } }
OMQ.DungeonEntranceNotes.wc = "Cave entrance at Lushwater Oasis"
OMQ.DungeonEntrances.rfc = OMQ.DungeonEntrances.rfc or { { 1454, 52.6, 49.0 } }
OMQ.DungeonEntranceNotes.rfc = "Dungeon entrance in the Cleft of Shadow"
OMQ.DungeonEntrances.stk = OMQ.DungeonEntrances.stk or { { 1453, 52.4, 70.0 } }
OMQ.DungeonEntranceNotes.stk = "Dungeon entrance in Stormwind's Canal District"
OMQ.DungeonEntrances.sml = OMQ.DungeonEntrances.sml or { { 1420, 82.6, 33.8 } }
OMQ.DungeonEntranceNotes.sml = "Inside the Scarlet Monastery; the Library has its own portal door"
OMQ.DungeonEntrances.hot = OMQ.DungeonEntrances.hot or { { 1455, 43.5, 52.0 } }
OMQ.DungeonEntranceNotes.hot = "Dungeon entrance beneath Ironforge"
OMQ.DungeonEntrances.smg = OMQ.DungeonEntrances.smg or { { 1420, 82.6, 33.8 } }
OMQ.DungeonEntranceNotes.smg = "Inside the Scarlet Monastery courtyard; the Graveyard is the portal on the right"
OMQ.DungeonEntrances.exc = OMQ.DungeonEntrances.exc or { { 1437, 47.7, 56.2 } }
OMQ.DungeonEntranceNotes.exc = "Blue mist portal under a large tree, in the hills southeast of Whelgar's Excavation, reached from Thelgen Rock"
OMQ.DungeonEntrances.dal = OMQ.DungeonEntrances.dal or { { 1416, 8.5, 59.3 } }
OMQ.DungeonEntranceNotes.dal = "Enter through the city's sewers: drop through a grate in the streets and follow the Underbelly pipe to the portal"
OMQ.DungeonEntrances.gnom = OMQ.DungeonEntrances.gnom or { { 1426, 24.3, 39.8 } }
OMQ.DungeonEntranceNotes.gnom = "Take the elevator down in north-west Dun Morogh, then keep left through the tunnels to the portal"
OMQ.DungeonEntrances.rfk = OMQ.DungeonEntrances.rfk or { { 1413, 42.9, 90.2 } }
OMQ.DungeonEntranceNotes.rfk = "Southern Barrens, at the end of the thorny corridor"
OMQ.DungeonEntrances.dm = OMQ.DungeonEntrances.dm or { { 1436, 42.5, 71.7 } }
OMQ.DungeonEntranceNotes.dm = "Dungeon entrance in Moonbrook"

-- The Drowned City (decision 594). Quest givers, chains and creature ids: Factoruide's WoW Forever data of 2026-11-13
-- (GPL-3.0, https://github.com/brouznouf/factoruide). Boss loot: item ids as published on mmonster.co and the Warcraft Wiki
-- (unverified in the game). Every quest of the chains gets its own giver, so the Dungeon Run has a stop for each.
S[95748] = { 95748, "The Gurubashi Legends of Old", "Kin'weelay", nil, 1434, 32.3, 27.7, "npc" }
S[95770] = { 95770, "Locating the Lost City", "Kin'weelay", nil, 1434, 32.3, 27.7, "npc" }
S[95773] = { 95773, "Enemies in the Water", "Commander Aggro'gosh", "Kommandant Aggro'gosh", 1434, 32.2, 28.9, "npc" }
S[95775] = { 95775, "The Drowned City", "Kin'weelay", nil, 1434, 32.3, 27.7, "npc" }
S[95776] = { 95776, "The Only Good Brinescale...", "Commander Aggro'gosh", "Kommandant Aggro'gosh", 1434, 32.2, 28.9, "npc" }
S[96774] = { 96774, "Ancient Gurubashi Idol", "Mazu'kon", nil, 1412, 32.5, 20.7, "npc" }
S[95786] = { 95786, "An Acquaintance in Southshore", "Brother Nimetz", "Bruder Nimetz", 1434, 37.8, 3.6, "npc" }
S[95787] = { 95787, "Take Two With Water", "Loremaster Dibbs", "Meister der Lehren Dibbs", 1424, 50.0, 58.0, "npc" }
S[95788] = { 95788, "Magics of the Drowned City", "Loremaster Dibbs", "Meister der Lehren Dibbs", 1424, 50.0, 58.0, "npc" }
S[97130] = { 97130, "Ancient Gurubashi Secrets", "Archmage Timear", nil, 1416, 15.4, 74.1, "npc" }
S[95789] = { 95789, "Shady Saltseers", "Krazek", nil, 1434, 27.0, 77.2, "npc" }
S[95791] = { 95791, "The Saltseer Captain", "Krazek", nil, 1434, 27.0, 77.2, "npc" }
OMQ.DungeonEntrances.drown = OMQ.DungeonEntrances.drown or { { 1434, 21.4, 27.9 } }
OMQ.DungeonEntranceNotes.drown = "Under water off the west coast of Stranglethorn, west of Grom'gol: swim past the Vile Reef to the Sunken Hollow cave with a large stone tablet; its portal takes you inside"
-- bosses in their usual order, then the Primeval Elemental (only some runs), then the rares Gill and Umbra
OMQ.DungeonLoot.drown = {
    { 258905, 274598, 274599, 274600 },           -- Zul'Alai
    { 258924, 274601, 274602, 274613 },           -- Var'Taka
    { 260042, 274603, 274604, 274605 },           -- Captain Dreadrise
    { 260202, 274606, 274607, 274614 },           -- Deathless Marrow
    { 260243, 274608, 274609, 274610 },           -- Min'loth the Serpent
    { 270887, 274611, 274612, 274615 },           -- Primeval Elemental
    { 264177, 286646, 286649 },                   -- Gill
    { 264172, 286662, 286658 },                   -- Umbra
}
OMQ.QuestRewards = OMQ.QuestRewards or {}
OMQ.QuestRewards[95776] = { 279888, 279889 }
OMQ.QuestRewards[95789] = { 279882, 279930 }
OMQ.QuestRewards[95791] = { 279883, 279884 }
-- Krol'dok Stronghold (Riverglades). The quests and their chains are in Data/ForeverQuests.lua (Factoruide data,
-- decision 610); here only what that file does not have: the Dalaran giver, the moulding that Tunk drops inside, the
-- entrance, quest rewards and boss loot. Boss creature ids: Factoruide; boss loot item ids: method.gg and mmonster.co
-- guides of 2026-11-15 (unverified in the game). Bossman Toof counts as optional (not on every guide).
S[96771] = { 96771, "Vengeance of the Highborne", "Ranath Nightstride", nil, 1416, 17.9, 66.0, "npc" }
S[94973] = { 94973, "Krol'dok Moulding", "Tunk", nil, 0, 0.0, 0.0, "item" }
S[94980] = { 94980, "Krol'dok Moulding", "Tunk", nil, 0, 0.0, 0.0, "item" }
OMQ.DungeonEntrances.kro = OMQ.DungeonEntrances.kro or { { 2548, 37.5, 37.5 } }
OMQ.DungeonEntranceNotes.kro = "North-central Riverglades: the front gates of the fortress stay shut, the way in is the cave west of the large gates"
OMQ.DungeonLoot.kro = {
    { 258966, 274995, 274996, 274997 },           -- Slavecrusher Grox
    { 258972, 274998, 274999, 275000 },           -- Twilight Commander Zarmok
    { 259281, 275001, 275002, 275003 },           -- War Handler Ashka
    { 258964, 275004, 275005, 275006 },           -- Nar'gurk
    { 264773, 286428, 286429, 286430 },           -- Bossman Toof
    { 258968, 275007, 275008, 275009, 275010 },   -- Overlord Mugg
}
OMQ.QuestRewards[94968] = { 279852, 279853, 279480 }
OMQ.QuestRewards[94982] = { 279852, 279853, 279480 }
OMQ.QuestRewards[94972] = { 279859, 279860 }
OMQ.QuestRewards[94984] = { 279854, 279855 }
OMQ.QuestRewards[94975] = { 267090 }
-- Alcaz Island Prison (Dustwallow Marsh). Quest chains and outside givers are in Data/ForeverQuests.lua (Factoruide data);
-- here the two givers inside (Commander Folkar, Mason Connery), the entrance, quest rewards and boss loot. Boss creature
-- ids: Factoruide; boss loot item ids: forever.warcraftdb.com of 2026-11-23 (unverified in the game). The last boss is
-- Zarla Ober, who turns into Blazeroar (the game statistic counts Blazeroar).
S[95454] = { 95454, "The Honor of the Kor'kron", "Commander Folkar", nil, 0, 0.0, 0.0, "inside" }
S[96335] = { 96335, "The Man in the Iron Chains", "Mason Connery", nil, 0, 0.0, 0.0, "inside" }
OMQ.DungeonEntrances.alc = OMQ.DungeonEntrances.alc or { { 1445, 75.0, 15.0 } }
OMQ.DungeonEntranceNotes.alc = "Alcaz Island off the north-east coast of Dustwallow Marsh: swim over, the way in is the basement of the keep on the island"
OMQ.DungeonLoot.alc = {
    { 255997, 276737, 276735, 276736 },           -- Tidemistress Ca'zass
    { 255391, 276732, 276733, 276734 },           -- Overseer Wrex
    { 256236, 276741, 276742, 276743 },           -- The Questioner
    { 257016, 276738, 276739, 276740 },           -- Katerina the Cleaner
    { 255702, 276745, 276746, 276744 },           -- Zarla Ober / Blazeroar
}
OMQ.QuestRewards[96332] = { 279824, 279826, 279829 }
OMQ.QuestRewards[96381] = { 279825, 279826, 279829 }
OMQ.QuestRewards[96334] = { 279448, 279473 }
-- extra facts for the dungeon window and the boss kills (Stats/DungeonWin.lua, Stats/Tally.lua)
-- names: English boss names; rare: rares (not needed for a full clear); opt: bosses only some runs meet (not needed either);
-- alias: further creature ids the game has for a boss (staging copies, a second form) -> the id of the loot list
OMQ.DungeonWinExtra = {
    names = { [258905] = "Zul'Alai", [258924] = "Var'Taka", [260042] = "Captain Dreadrise", [260202] = "Deathless Marrow",
              [260243] = "Min'loth the Serpent", [270887] = "Primeval Elemental", [264177] = "Gill", [264172] = "Umbra",
              [258966] = "Slavecrusher Grox", [258972] = "Twilight Commander Zarmok", [259281] = "War Handler Ashka",
              [258964] = "Nar'gurk", [264773] = "Bossman Toof", [258968] = "Overlord Mugg",
              [255997] = "Tidemistress Ca'zass", [255391] = "Overseer Wrex", [256236] = "The Questioner",
              [257016] = "Katerina the Cleaner", [255702] = "Blazeroar", [255707] = "Zarla Ober",
              [247195] = "Withermaw", [247206] = "Impaan the Imprisoner", [247198] = "Bonesnout the Unbroken",
              [247231] = "Unbound Spirit", [247207] = "Blackmaw Behemoth", [247209] = "Elder Shaman Bloodmane",
              [247234] = "Varrox Bleakhoof", [269104] = "Moontouched Wanderer", [247412] = "Mopes", [269111] = "Gortek the Apprentice",
              [253201] = "Titanosaur", [262297] = "Snowtalon", [261974] = "Cinder", [261813] = "Venomridge", [262081] = "Bolt",
              [261812] = "Thunderhoof", [272561] = "Vitrix", [261811] = "Tor'Rel", [262127] = "Direhorn Matriarch", [261809] = "Nanaya" },
    rare = { [264177] = true, [264172] = true, [269104] = true, [247412] = true, [269111] = true },
    opt = { [270887] = true, [264773] = true, [272561] = true },
    -- the end boss of a dungeon whose other bosses may be skipped: its death ends the dungeon (decision 831)
    -- fix 855: also the classic dungeons with wings or optional bosses (a list = any of them ends it: Stratholme
    -- has two ends, Baron Rivendare and Balnazzar / Grand Crusader Dathrohan)
    final = { bmh = 247234, shp = 261809, stl = { 10440, 10812 }, smg = 4543, sml = 6487, sma = 3975, smc = 3977,
              dme = 11492, dmw = 11486, dmn = 11501, lbrs = 9568, ubrs = 10363, mara = 12201, brd = 9019 },
    -- dungeon names of a German client (the English ones come from OMQ.Dungeons)
    dnames = { ["die schwarzschlundfeste"] = "bmh", ["schwarzschlundfeste"] = "bmh" },
    alias = { [270882] = 258905, [270883] = 258924, [270884] = 260042, [270885] = 260202, [269586] = 260202,
              [260274] = 260243, [267852] = 260243, [269466] = 260243, [270886] = 260243,
              [263886] = 270887, [273738] = 270887, [270888] = 264177, [255707] = 255702,
              [247996] = 247207, [253218] = 261811 },
}
-- the creature id a boss is counted under (its alias resolved)
function OMQ.BossNpc(id)
    local a = OMQ.DungeonWinExtra and OMQ.DungeonWinExtra.alias
    return a and id and a[id] or id
end

-- The Temple of Atal'Hakkar (Sunken Temple), revised 2026-11-19 from Factoruide's WoW Forever data (quest givers,
-- chains, German names). The chain of "Into the Depths" / "Secret of the Circle" starts for the Horde at Witch Doctor
-- Uzer'i and for the Alliance at Angelas Moonbreeze (A = the start for the Alliance; UI/Ready.lua and DungeonRun.lua take it). Class
-- quests: the first giver of the chain after the class trainer.
local ST_CIRCLE = { 3380, "The Sunken Temple", "Witch Doctor Uzer'i", "Hexendoktor Uzer'i", 1444, 74.4, 43.4, "npc",
    A = { 3445, "The Sunken Temple", "Angelas Moonbreeze", "Angelas Moonbreeze", 1444, 31.8, 45.6, "npc" } }
S[3446] = ST_CIRCLE
S[3447] = ST_CIRCLE
S[8232] = { 8153, "Courser Antlers", "Ogtinc", "Ogtinc", 1447, 42.4, 42.6, "npc" }                           -- hunter
S[8236] = { 8234, "Sealed Azure Bag", "Lord Jorach Ravenholdt", "Lord Jorach Ravenholdt", 1416, 86.0, 78.9, "npc" }  -- rogue
S[8253] = { 8251, "Magic Dust", "Archmage Xylem", "Erzmagier Xylem", 1447, 29.2, 40.2, "npc" }                -- mage
S[8257] = { 8255, "Of Coursers We Know", "Ogtinc", "Ogtinc", 1447, 42.4, 42.6, "npc" }                       -- priest
S[8418] = { 8414, "Dispelling Evil", "Commander Ashlam Valorfist", "Kommandant Ashlam Valorfist", 1422, 42.7, 84.0, "npc" }  -- paladin
S[8413] = { 8411, "Mastering the Elements", "Bath'rah the Windwatcher", "Bath'rah der Windbehüter", 1416, 80.5, 66.9, "npc" } -- shaman
S[8422] = { 8420, "Hot and Itchy", "Impsy", "Impsy", 1448, 41.4, 45.0, "npc" }                               -- warlock
S[8425] = { 8423, "Warrior Kinship", "Fallen Hero of the Horde", "Gefallener Held der Horde", 1435, 34.3, 66.1, "npc" }  -- warrior
S[9053] = { 9052, "Bloodpetal Poison", "Torwa Pathfinder", "Torwa Pathfinder", 1449, 71.6, 76.0, "npc" }      -- druid


-- Blackrock Depths (decision 714): quest starts after Factoruide (5fee9bc) and Wowhead Forever, 2026-11-26. Hint quests
-- (breadcrumbs) are no chain start; quests that start inside the dungeon have no stop; Franclorn only shows to ghosts.
local FRANCLORN = { 3801, "Dark Iron Legacy", "Franclorn Forgewright", "Franclorn Forgewright", 1428, 29.0, 28.9, "npc" }
S[3801] = FRANCLORN
S[3802] = FRANCLORN
S[4024] = { 4023, "A Taste of Flame", "Cyrus Therepentous", "Cyrus Therepentous", 1428, 95.1, 31.6, "npc" }
S[4126] = { 4126, "Hurley Blackbreath", "Ragnar Thunderbrew", "Ragnar Donnerbräu", 1426, 46.8, 52.5, "npc" }
S[4132] = { 4081, "KILL ON SIGHT: Dark Iron Dwarves", "WANTED", nil, 1418, 3.7, 47.4, "object" }
S[4134] = { 4134, "Lost Thunderbrew Recipe", "Shadowmage Vivian Lagrave", "Schattenmagierin Vivian Lagrave", 1418, 2.9, 47.8, "npc" }
S[4136] = { 4136, "Ribbly Screwspigot", "Yuka Screwspigot", "Yuka Screwspigot", 1428, 66.1, 21.9, "npc" }
S[4083] = { 4083, "The Spectral Chalice", "Spectral Chalice", "Spektraler Kelch", 0, 0.0, 0.0, "inside" }
S[4201] = { 4201, "The Love Potion", "Mistress Nagmara", "Herrin Nagmara", 0, 0.0, 0.0, "inside" }
S[4282] = { 4282, "A Shred of Hope", "Marshal Windsor", "Marshal Windsor", 0, 0.0, 0.0, "inside" }
S[4295] = { 4295, "Rocknot's Ale", "Private Rocknot", "Gefreiter Rocknot", 0, 0.0, 0.0, "inside" }
S[4322] = { 4322, "Jail Break!", "Marshal Windsor", "Marshal Windsor", 0, 0.0, 0.0, "inside" }
S[7604] = { 7604, "A Binding Contract", "Thorium Brotherhood Contract", nil, 0, 0.0, 0.0, "item" }
S[7848] = { 7848, "Attunement to the Core", "Lothos Riftwaker", "Lothos Riftwaker", 1428, 26.6, 24.6, "npc" }
S[9015] = { 9015, "The Challenge", "Falrin Treeshaper", "Falrin Treeshaper", 0, 0.0, 0.0, "item" }
S[97197] = { 97197, "Fragment of the Firelands", "Alaana Stormwalker", nil, 1412, 33.4, 22.6, "npc" }
