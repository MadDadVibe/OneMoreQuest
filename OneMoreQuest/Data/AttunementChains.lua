-- One More Quest: the Onyxia attunement as a Chain Run (decision 857). Alliance: Dragonkin Menace to the Drakefire
-- Amulet (16 steps); Horde: Blood and Thunder (new in Forever) to Blood of the Black Dragon Champion (15 steps). Quest
-- ids, givers, turn-ins and places come from the WoW Forever data of Factoruide (GPL-3.0,
-- https://github.com/brouznouf/factoruide, 2026-12-04) and Data/QuestPlaces.lua; the attunement is not account-wide
-- in Forever (every character does it). Matched by quest id, so German and English clients work alike.
-- New step fields: obj = place of the objectives (a dungeon entrance) with doText, used while the quest is in the log
-- and not complete; hint = an extra line on the tracker card and in the window; own = never counted as done only
-- because a later step is (the three Tests of Skulls go side by side).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest
OMQ.QuestChains = OMQ.QuestChains or {}
local T = OMQ.QuestChains

local BS, RR, SW, WS, KARGATH, ORG, DESO, FERALAS, WPL, DWM, SOS, TAN, WET =
    1428, 1433, 1453, 1452, 1418, 1454, 1443, 1444, 1422, 1445, 1435, 1446, 1437
local BRM = { { 1427, 34.8, 85.3 }, { 1428, 29.4, 38.3 } }          -- Blackrock Mountain (BRD, LBRS and UBRS)
local HELENDIS, SOLOMON, BOLVAR, MAXWELL = { BS, 85.8, 69.0 }, { RR, 24.3, 44.4 }, { SW, 80.2, 38.4 }, { BS, 84.7, 69.0 }
local HALEH, GORETOOTH, THRALL, MYRANDA, EMBER = { WS, 54.5, 51.2 }, { KARGATH, 5.8, 47.5 }, { ORG, 31.7, 37.8 },
    { WPL, 50.8, 77.8 }, { DWM, 56.7, 87.7 }
local REXXAR = { { DESO, 40.8, 78.6 }, { FERALAS, 46.4, 18.2 } }    -- he walks the road between Desolace and Feralas
local SEAL = "Upper Blackrock Spire: someone in the group may need the Seal of Ascension (key)"

T[#T + 1] = { key = "onyxia", name = "Onyxia Attunement", minLevel = 48, rewards = { 16309 }, variants = {
    { faction = "Alliance", minLevel = 48, steps = {
        { title = "Dragonkin Menace", quests = { both = { 4182 } }, from = HELENDIS, to = HELENDIS,
          fromText = "talk to Helendis Riverhorn", toText = "turn it in at Helendis Riverhorn" },
        { title = "The True Masters", quests = { both = { 4183 } }, from = HELENDIS, to = SOLOMON,
          fromText = "talk to Helendis Riverhorn", toText = "turn it in at Magistrate Solomon in Lakeshire" },
        { title = "The True Masters", quests = { both = { 4184 } }, from = SOLOMON, to = BOLVAR,
          fromText = "talk to Magistrate Solomon", toText = "turn it in at Highlord Bolvar Fordragon" },
        { title = "The True Masters", quests = { both = { 4185 } }, from = BOLVAR, to = BOLVAR,
          fromText = "talk to Highlord Bolvar Fordragon", toText = "speak with Lady Prestor, then Bolvar" },
        { title = "The True Masters", quests = { both = { 4186 } }, from = BOLVAR, to = SOLOMON,
          fromText = "talk to Highlord Bolvar Fordragon", toText = "turn it in at Magistrate Solomon" },
        { title = "The True Masters", quests = { both = { 4223 } }, from = SOLOMON, to = MAXWELL,
          fromText = "talk to Magistrate Solomon", toText = "turn it in at Marshal Maxwell" },
        { title = "The True Masters", quests = { both = { 4224 } }, from = MAXWELL, to = MAXWELL,
          obj = { BS, 65.0, 23.8 }, doText = "find Ragged John and listen to his story",
          fromText = "talk to Marshal Maxwell", toText = "turn it in at Marshal Maxwell" },
        { title = "Marshal Windsor", quests = { both = { 4241 } }, from = MAXWELL, to = BRM, dungeon = true,
          fromText = "talk to Marshal Maxwell", toText = "Blackrock Depths: find Marshal Windsor in his cell (group)" },
        { title = "Abandoned Hope", quests = { both = { 4242 } }, from = BRM, to = MAXWELL, dungeon = true,
          fromText = "Blackrock Depths: talk to Marshal Windsor", toText = "turn it in at Marshal Maxwell" },
        { title = "A Crumpled Up Note", quests = { both = { 4264 } }, from = BRM, to = BRM, dungeon = true,
          fromText = "Blackrock Depths: loot A Crumpled Up Note from the Dark Iron dwarves and right click it",
          toText = "Blackrock Depths: bring it to Marshal Windsor" },
        { title = "A Shred of Hope", quests = { both = { 4282 } }, from = BRM, to = BRM, dungeon = true,
          obj = BRM, doText = "Blackrock Depths: kill General Angerforge and Golem Lord Argelmach",
          fromText = "Blackrock Depths: talk to Marshal Windsor", toText = "Blackrock Depths: back to Marshal Windsor" },
        { title = "Jail Break!", quests = { both = { 4322 } }, from = BRM, to = MAXWELL, dungeon = true,
          obj = BRM, doText = "Blackrock Depths: escort Marshal Windsor out (group)",
          fromText = "Blackrock Depths: talk to Marshal Windsor", toText = "turn it in at Marshal Maxwell" },
        { title = "Stormwind Rendezvous", quests = { both = { 6402 } }, from = MAXWELL, to = { SW, 64.2, 75.4 },
          fromText = "talk to Marshal Maxwell", toText = "meet Reginald Windsor at the gate of Stormwind" },
        { title = "The Great Masquerade", quests = { both = { 6403, 99435 } }, from = { SW, 64.2, 75.4 }, to = BOLVAR,
          fromText = "talk to Reginald Windsor (gone? ask Squire Rowe at the gate)",
          toText = "follow Reginald Windsor to Bolvar and turn it in", hint = "Reginald gone? Squire Rowe calls him back" },
        { title = "The Dragon's Eye", quests = { both = { 6501 } }, from = BOLVAR, to = HALEH, dungeon = true,
          obj = BRM, doText = "Upper Blackrock Spire: kill General Drakkisath for the Blood of the Black Dragon Champion",
          fromText = "talk to Highlord Bolvar Fordragon", toText = "turn it in at Haleh in Winterspring", hint = SEAL },
        { title = "Drakefire Amulet", quests = { both = { 6502 } }, from = HALEH, to = HALEH, item = 16309,
          fromText = "talk to Haleh", toText = "turn it in at Haleh" },
    } },
    { faction = "Horde", minLevel = 55, steps = {
        { title = "Blood and Thunder", quests = { both = { 98325 } }, from = GORETOOTH, to = GORETOOTH,
          fromText = "talk to Warlord Goretooth in Kargath", toText = "turn it in at Warlord Goretooth" },
        { title = "Warlord's Command", quests = { both = { 4903 } }, from = GORETOOTH, to = GORETOOTH, dungeon = true,
          obj = BRM, doText = "Lower Blackrock Spire: kill Omokk, Voone and Wyrmthalak, take the Important Blackrock Documents",
          fromText = "talk to Warlord Goretooth", toText = "turn it in at Warlord Goretooth" },
        { title = "Eitrigg's Wisdom", quests = { both = { 4941 } }, from = GORETOOTH, to = THRALL,
          fromText = "talk to Warlord Goretooth", toText = "talk to Eitrigg, then turn it in at Thrall" },
        { title = "For The Horde!", quests = { both = { 4974 } }, from = THRALL, to = THRALL, dungeon = true,
          obj = BRM, doText = "Upper Blackrock Spire: kill Warchief Rend Blackhand",
          fromText = "talk to Thrall", toText = "turn it in at Thrall", hint = SEAL },
        { title = "What the Wind Carries", quests = { both = { 6566 } }, from = THRALL, to = THRALL,
          fromText = "talk to Thrall", toText = "listen to Thrall's story" },
        { title = "The Champion of the Horde", quests = { both = { 6567 } }, from = THRALL, to = REXXAR,
          fromText = "talk to Thrall", toText = "find Rexxar on the road between Desolace and Feralas" },
        { title = "The Testament of Rexxar", quests = { both = { 6568 } }, from = REXXAR, to = MYRANDA,
          fromText = "talk to Rexxar", toText = "turn it in at Myranda the Hag" },
        { title = "Oculus Illusions", quests = { both = { 6569 } }, from = MYRANDA, to = MYRANDA, dungeon = true,
          obj = BRM, doText = "Blackrock Spire: loot 20 Black Dragonspawn Eyes",
          fromText = "talk to Myranda the Hag", toText = "turn it in at Myranda the Hag" },
        { title = "Emberstrife", quests = { both = { 6570 } }, from = MYRANDA, to = EMBER,
          fromText = "talk to Myranda the Hag", toText = "wear the Dragonspawn Disguise and talk to Emberstrife" },
        { title = "The Test of Skulls, Scryer", quests = { both = { 6582 } }, own = true, from = EMBER, to = EMBER,
          fromText = "talk to Emberstrife", toText = "turn it in at Emberstrife" },
        { title = "The Test of Skulls, Somnus", quests = { both = { 6583 } }, own = true, from = EMBER, to = EMBER,
          fromText = "talk to Emberstrife", toText = "turn it in at Emberstrife" },
        { title = "The Test of Skulls, Chronalis", quests = { both = { 6584 } }, own = true, from = EMBER, to = EMBER,
          fromText = "talk to Emberstrife", toText = "turn it in at Emberstrife" },
        { title = "The Test of Skulls, Axtroz", quests = { both = { 6585 } }, from = EMBER, to = EMBER,
          fromText = "talk to Emberstrife", toText = "turn it in at Emberstrife" },
        { title = "Ascension...", quests = { both = { 6601 } }, from = EMBER, to = REXXAR,
          fromText = "talk to Emberstrife", toText = "turn it in at Rexxar" },
        { title = "Blood of the Black Dragon Champion", quests = { both = { 6602 } }, from = REXXAR, to = REXXAR,
          dungeon = true, item = 16309,
          obj = BRM, doText = "Upper Blackrock Spire: kill General Drakkisath for his blood",
          fromText = "talk to Rexxar", toText = "turn it in at Rexxar", hint = SEAL },
    } },
} }
