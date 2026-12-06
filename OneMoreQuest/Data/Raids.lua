-- One More Quest: the raids of the dungeon report (decision 867)
-- Instance id -> key, the encounters (encounter ids of ENCOUNTER_END, the classic ids as DBM uses them), the optional
-- ones (not needed for a full clear) and the end boss (its encounter id, else part of its name in English or German:
-- a raid whose ids differ on Forever still ends at its last boss). A raid not listed here counts the won encounters
-- and has no end boss: its report is only saved (Report Check) when the group leaves it.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

OMQ.Raids = {
    [409] = { key = "mc", enc = { 663, 664, 665, 666, 667, 668, 669, 670, 671, 672 }, final = 672, names = { "ragnaros" } },
    [249] = { key = "ony", enc = { 1084 }, final = 1084, names = { "onyxia" } },
    [469] = { key = "bwl", enc = { 610, 611, 612, 613, 614, 615, 616, 617 }, final = 617, names = { "nefarian" } },
    [309] = { key = "zg", enc = { 784, 785, 786, 787, 788, 789, 790, 791, 792, 793 }, opt = { [787] = true, [788] = true, [790] = true, [792] = true },
        final = 793, names = { "hakkar" } },
    [509] = { key = "aq20", enc = { 718, 719, 720, 721, 722, 723 }, opt = { [720] = true, [721] = true, [722] = true }, final = 723, names = { "ossirian" } },
    [531] = { key = "aq40", enc = { 709, 710, 711, 712, 713, 714, 715, 716, 717 }, opt = { [710] = true, [713] = true, [716] = true },
        final = 717, names = { "c'thun" } },
    [533] = { key = "naxx", enc = { 1107, 1108, 1109, 1110, 1111, 1112, 1113, 1114, 1115, 1116, 1117, 1118, 1119, 1120, 1121 }, final = 1114,
        names = { "kel'thuzad" } },
}
