-- One More Quest: item quick search on Shift-Space (decision 986).
-- Shift-Space opens a small search box in the middle of the screen (MadDadVibe). It searches exactly like the
-- History Check (OMQ.PriceHistory H.Search: items with a price history, German and English names) and lists up to
-- 10 matches with the current price behind each (the newest scan price, else the newest day of the history,
-- H.PlanPrice). Without Enter the list only stands there; Enter (or a click on a row) opens the History Check with
-- the marked item, the arrow keys move the mark. Esc closes everything.
-- Mobs (decision 988): under the items up to 5 mobs whose name holds the text (OMQ.MobGold.Find: seen, German and
-- English name), with their average copper per kill instead of a price; Enter / click opens the mob drops window
-- (OMQ.MobDrops:Open(npc)) when it is there. The arrow keys walk over items and mobs alike.
-- More kinds (decision 991), each under its own heading, in this order after items and mobs:
--   * Bosses (OMQ.DungeonWin W.Bosses of every dungeon/raid, English + German name from the WoWkedex data): the level
--     (OMQ.BossLevels) and the dungeon behind; Enter = the mob drops window of the boss (OMQ.MobDrops:Open(npc, dungeon key)).
--     A boss found as a boss is not listed again among the mobs.
--   * Dungeons (OMQ.Dungeons, English name, short name, German names Q.DUNGEON_DE): the zone of the entrance;
--     Enter = the Dungeon Check of that dungeon (OMQ.Ready:Open(key)).
--   * Capitals of my faction a mage can port to (OMQ.MagePort, English + German names): nothing behind; Enter =
--     ask the mages around for a portal there (M.Ask, like the city icons on the world map).
--   * Dads (OMQDB.people: everyone OMQ met in a group, not my own characters): online / offline from my group,
--     guild roster and friends list ("?" when none of them knows); Enter = invite into my group.
--   * Quests (OMQ.QuestPlaces English titles, Data/QuestNames.lua German ones; only quests of my faction, race and
--     class): done / in log / open; Enter = a quest in my log opens the quest log on it, an open one sets the arrow
--     to its quest giver, a done one does nothing.
--   * Places the navigator knows (Guide kinds: class trainer, vendor, repair, auction house, bank, flight master,
--     mailbox, inn, map pin, corpse, every profession trainer, weapon master; English and German words): the
--     distance to the nearest known one; Enter = the navigator arrow to it (OMQ.Guide:Start).
-- The key is an override binding (like the bag key, BagKey.lua): it clicks a hidden button, no protected action.
-- Bindings cannot change in combat; the change waits until the fight is over. In a chat box Shift-Space stays a
-- space (a focused text box takes the keys first). Switch: /omq qol search or the options window.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local Q = {}
OMQ.QuickSearch = Q

Q.KEY = "SHIFT-SPACE"
-- window (decision 997): only the search box, top edge fixed at 2/3 of the screen height (movable, kept in
-- OMQDB.quickSearchPos), grows downward with the hits, scrolls when they reach the bottom of the screen
Q.MIN_CHARS = 3
Q.BOX_H = 34
Q.BOTTOM_GAP = 40
Q.W = 380
Q.ROW = 20
Q.MOB_MAX = 5
Q.MOB_GAP = 16           -- room for a heading above the first row of a kind
Q.CAP = { mob = 5, boss = 5, dungeon = 5, area = 5, quest = 5, place = 40, city = 3, dad = 5 }  -- navigator: no limit (decision 997)
Q.QUEST_ASK = 40         -- quest matches whose state is asked before the 5 are picked
-- capitals first (decision 995): "orgrimmar" + Enter asks the mages for a portal
Q.ORDER = { "city", "item", "mob", "boss", "dungeon", "area", "quest", "place", "dad" }
Q.HEAD = { item = "Items - current price", mob = "Mobs - gold per kill", boss = "Bosses - level", dungeon = "Dungeons - entrance",
           city = "Capitals - Enter asks mages for a portal", dad = "Dads - Enter invites",
           quest = "Quests", place = "Navigator - Enter sets the arrow", area = "Places - Enter sets the arrow" }
Q.ICON = { boss = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", dungeon = "Interface\\Icons\\INV_Misc_Key_14",
           dad = "Interface\\Icons\\INV_Misc_GroupNeedMore", quest = "Interface\\GossipFrame\\AvailableQuestIcon",
           area = "Interface\\Icons\\INV_Misc_Map02" }
Q.AREA_RADIUS = 40      -- yards: arrived at a place
-- the navigator's targets: spec for OMQ.Guide:Start, English + German words
Q.PLACES = {
    { spec = "trainer", words = { "Class trainer", "Klassenlehrer", "Trainer", "Lehrer" } },
    { spec = "vendor", words = { "Vendor", "Händler", "Haendler" } },
    { spec = "repair", words = { "Repair", "Reparieren", "Reparatur" } },
    { spec = "auction", words = { "Auction house", "Auktionshaus", "AH" } },
    { spec = "bank", words = { "Bank" } },
    { spec = "flight", words = { "Flight master", "Flugmeister", "Greifenmeister", "Windreitermeister" } },
    { spec = "mailbox", words = { "Mailbox", "Briefkasten", "Post" } },
    { spec = "inn", words = { "Inn", "Gasthaus", "Gastwirt", "Innkeeper" } },
    { spec = "pin", words = { "Map pin", "Kartenmarkierung", "Wegpunkt" } },
    { spec = "corpse", words = { "My corpse", "Leiche" } },
    { spec = "weaponmaster", words = { "Weapon master", "Waffenmeister" } },
    { spec = "proftrainer:Alchemy", words = { "Alchemy trainer", "Alchemielehrer", "Alchemie" } },
    { spec = "proftrainer:Blacksmithing", words = { "Blacksmithing trainer", "Schmiedekunstlehrer", "Schmiedekunst", "Schmied" } },
    { spec = "proftrainer:Enchanting", words = { "Enchanting trainer", "Verzauberkunstlehrer", "Verzauberkunst" } },
    { spec = "proftrainer:Engineering", words = { "Engineering trainer", "Ingenieurskunstlehrer", "Ingenieurskunst", "Ingenieur" } },
    { spec = "proftrainer:Leatherworking", words = { "Leatherworking trainer", "Lederverarbeitungslehrer", "Lederverarbeitung" } },
    { spec = "proftrainer:Tailoring", words = { "Tailoring trainer", "Schneidereilehrer", "Schneiderei", "Schneider" } },
    { spec = "proftrainer:Herbalism", words = { "Herbalism trainer", "Kräuterkundelehrer", "Kräuterkunde" } },
    { spec = "proftrainer:Mining", words = { "Mining trainer", "Bergbaulehrer", "Bergbau" } },
    { spec = "proftrainer:Skinning", words = { "Skinning trainer", "Kürschnerlehrer", "Kürschnerei", "Kürschner" } },
    { spec = "proftrainer:Cooking", words = { "Cooking trainer", "Kochkunstlehrer", "Kochkunst", "Koch" } },
    { spec = "proftrainer:First Aid", words = { "First Aid trainer", "Erste-Hilfe-Lehrer", "Erste Hilfe" } },
    { spec = "proftrainer:Fishing", words = { "Fishing trainer", "Angellehrer", "Angeln" } },
}
-- German names of the dungeons (the data has English ones); several where the German client changed them
Q.DUNGEON_DE = {
    rfc = { "Ragefireabgrund", "Der Flammenschlund" }, wc = { "Die Höhlen des Wehklagens" }, rol = { "Die Ruinen von Lordaeron" },
    dm = { "Die Todesminen" }, sfk = { "Burg Shadowfang", "Burg Schattenfang" }, bfd = { "Blackfathom-Tiefe", "Tiefschwarze Grotte" },
    stk = { "Das Verlies" }, exc = { "Ausgrabungsstätte: Sumpfland" }, dal = { "Dalaran" }, rfk = { "Der Kral von Razorfen" },
    smg = { "Das Scharlachrote Kloster: Friedhof" }, sml = { "Das Scharlachrote Kloster: Bibliothek" },
    sma = { "Das Scharlachrote Kloster: Waffenkammer" }, smc = { "Das Scharlachrote Kloster: Kathedrale" },
    rfd = { "Die Hügel von Razorfen" }, st = { "Der Tempel von Atal'Hakkar", "Versunkener Tempel" },
    brd = { "Blackrocktiefen", "Schwarzfelstiefen" }, dme = { "Düsterbruch: Ost" }, dmw = { "Düsterbruch: West" },
    dmn = { "Düsterbruch: Nord" }, lbrs = { "Untere Blackrockspitze", "Untere Schwarzfelsspitze" },
    ubrs = { "Obere Blackrockspitze", "Obere Schwarzfelsspitze" }, drown = { "Die Versunkene Stadt" },
    kro = { "Feste Krol'dok" }, bmh = { "Die Schwarzschlundfeste" }, ony = { "Onyxias Hort" }, hys = { "Hyjalgipfel" },
    stl = { "Stratholme: Lebend" }, stu = { "Stratholme: Untot" },
}
Q.CITY_DE = { org = "Orgrimmar", uc = "Unterstadt", tb = "Donnerfels", sw = "Sturmwind", ["if"] = "Eisenschmiede", dar = "Darnassus" }
Q.SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
Q.pending = false

local GOLD = { 0.89, 0.71, 0.29 }
local win, box, rows, hint, scroll, child
local heads = {}
local hits, sel = {}, 1
local applied = false
local fresh = false          -- just opened: the space of the key press must not land in the box

function Q.Enabled()
    local o = OMQ.db and OMQ.db.options and OMQ.db.options.qol
    return not o or o.quickSearch ~= false
end

local owner = CreateFrame("Frame", "OneMoreQuestQuickSearchOwner")
local keyBtn = CreateFrame("Button", "OneMoreQuestQuickSearchKey", UIParent)
keyBtn:SetScript("OnClick", function() Q:Toggle() end)
if keyBtn.Hide then keyBtn:Hide() end

-- (re)sets the override binding; false when it has to wait for the end of the fight
function Q.Apply()
    if InCombatLockdown and InCombatLockdown() then
        Q.pending = true
        return false
    end
    Q.pending = false
    local want = Q.Enabled()
    if want == applied then return true end
    if ClearOverrideBindings then ClearOverrideBindings(owner) end
    applied = false
    if want and SetOverrideBindingClick then
        SetOverrideBindingClick(owner, false, Q.KEY, "OneMoreQuestQuickSearchKey")
        applied = true
    end
    return true
end
function Q.Applied() return applied end

owner:RegisterEvent("PLAYER_LOGIN")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not Q.pending then return end
    local ok, err = pcall(Q.Apply)
    if not ok and OMQ.Error then OMQ:Error("quicksearch", err) end
end)

local function H() return OMQ.PriceHistory end
local function money(c)
    local h = H()
    if h and h.Money then return h.Money(c) end
    return tostring(c)
end

-- the price text behind a match: the current price of one piece, "-" without one
function Q.PriceText(id)
    local h = H()
    local p = id and h and h.PlanPrice and h.PlanPrice(id)
    if type(p) == "number" and p > 0 then return money(p) end
    return "-"
end

-- the value behind a mob: average per kill and the kills it comes from
function Q.MobText(hit)
    local MG = OMQ.MobGold
    if not (hit and hit.avg and MG and MG.Money) then return "-" end
    return MG.Money(hit.avg) .. " |cff9d9d9d(" .. (hit.n or 0) .. ")|r"
end
local function low(t)
    local N = OMQ.ItemNames
    if N and N.Lower then return N.Lower(t) end
    return (string.lower(t or ""))
end
local function query(text) return (low(text):gsub("^%s+", ""):gsub("%s+$", "")) end
-- the first of the names that holds q: its position (1 = starts with it)
local function match(q, names)
    for _, n in ipairs(names) do
        if type(n) == "string" and n ~= "" then
            local at = low(n):find(q, 1, true)
            if at then return at end
        end
    end
end
local function sortHits(list)
    table.sort(list, function(a, b)
        if (a.start and 1 or 0) ~= (b.start and 1 or 0) then return a.start == true end
        if #(a.name or "") ~= #(b.name or "") then return #(a.name or "") < #(b.name or "") end
        return (a.name or "") < (b.name or "")
    end)
end
local function cap(list, n) while #list > n do table.remove(list) end return list end
local function german() return GetLocale and GetLocale() == "deDE" end

-- bosses of all dungeons and raids (built once): { npc, key, names = {...}, name }
local bossIndex
function Q.BossIndex()
    if bossIndex then return bossIndex end
    bossIndex = {}
    local W, X = OMQ.DungeonWin, OMQ.Dex
    if not (W and W.Bosses) then return bossIndex end
    local keys = {}
    for key in pairs(OMQ.DungeonLoot or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    local seen = {}
    for _, key in ipairs(keys) do
        local ok, bosses = pcall(W.Bosses, key)
        for _, b in ipairs(ok and bosses or {}) do
            local npc = b.npc
            local m = npc and X and X.Mob and X.Mob(npc)
            local names = {}
            for _, n in ipairs({ b.name or false, m and m.en or false, m and m.de or false }) do if n then names[#names + 1] = n end end
            local shown = (m and X.Name and X.Name(m)) or b.name or (m and m.en)
            if shown and not (npc and seen[npc]) then
                if npc then seen[npc] = true end
                bossIndex[#bossIndex + 1] = { npc = npc, key = key, names = names, name = shown }
            end
        end
    end
    return bossIndex
end
function Q.BossLevel(npc)
    local L = OMQ.BossLevels
    local lv = npc and L and L[npc]
    if not lv and npc and OMQ.BossNpc then local c = OMQ.BossNpc(npc); lv = c and L and L[c] end
    return lv
end
local function dungeonAbbr(key)
    local d = key and OMQ.DungeonByKey and OMQ:DungeonByKey(key)
    return d and (d.abbr or d.name) or key
end
function Q.FindBosses(q)
    local out = {}
    for _, b in ipairs(Q.BossIndex()) do
        local at = match(q, b.names)
        if at then out[#out + 1] = { kind = "boss", npc = b.npc, key = b.key, name = b.name, start = at == 1 } end
    end
    sortHits(out)
    return cap(out, Q.CAP.boss)
end

-- the zone of a dungeon's entrance (the game's map name), nil when unknown
function Q.DungeonZone(key)
    local list = OMQ.DungeonEntrances and OMQ.DungeonEntrances[key]
    local map = list and list[1] and list[1][1]
    if map and C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, map)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
    end
    return nil
end
function Q.FindDungeons(q)
    local out = {}
    for _, d in ipairs(OMQ.Dungeons or {}) do
        local de = Q.DUNGEON_DE[d.key] or {}
        local names = { d.name, d.abbr or d.name }
        for _, n in ipairs(de) do names[#names + 1] = n end
        local at = match(q, names)
        if at then
            local shown = (german() and de[1]) or d.name
            out[#out + 1] = { kind = "dungeon", key = d.key, name = shown, start = at == 1 }
        end
    end
    sortHits(out)
    return cap(out, Q.CAP.dungeon)
end

function Q.FindCities(q)
    local M, out = OMQ.MagePort, {}
    local list = M and M.Cities and M.Cities() or {}
    for _, c in ipairs(list) do
        local de = Q.CITY_DE[c.key]
        local at = match(q, { c.name, de or c.name })
        if at then out[#out + 1] = { kind = "city", city = c, name = (german() and de) or c.name, icon = c.icon, start = at == 1 } end
    end
    sortHits(out)
    return cap(out, Q.CAP.city)
end

-- is a dad online? true / false, nil when neither my group, the guild nor the friends list knows him
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or nil end
-- Forever names have two parts ("Vorname Nachname", fix 1005): invites, the friends list and the guild roster
-- need the whole name; the first name alone finds nobody. Q.DadFull: the whole name from the hello of this session,
-- else the one saved in OMQDB.people, else the first name (old entries).
function Q.DadFull(guid, p)
    local u = OMQ.users and guid and OMQ.users[guid]
    local f = (u and type(u.fullName) == "string" and u.fullName ~= "" and u.fullName) or (type(p) == "table" and p.full) or nil
    if type(f) == "string" and f ~= "" then return f end
    -- fix 1035: the guild scan share learns the whole name from the guild sender ("Frank Furthbf")
    local d = guid and OMQDB and OMQDB.scanShare and OMQDB.scanShare.dads and OMQDB.scanShare.dads[guid]
    if type(d) == "table" and type(d.n) == "string" and d.n:find(" ", 1, true) then return d.n end
    -- fix 1039: the whole name MadDadVibe typed once and invited with ("lot lizzard"), until the game shows the real one
    if type(p) == "table" and type(p.typed) == "string" and p.typed:find(" ", 1, true) then return p.typed end
    return type(p) == "table" and p.name or nil
end
local function key(n)
    local P = OMQ.Port
    if P and P.Key then return P.Key(n) end
    return type(n) == "string" and n:lower() or nil
end
-- does the name the game shows (roster, unit) belong to this dad: whole name when known, else the first name
local function sameDad(full, raw)
    if type(raw) ~= "string" or raw == "" then return false end
    if type(full) == "string" and full:find(" ", 1, true) then
        if key(raw) == key(full) then return true end
        -- a roster name without the second part: the first names must match and the second must not differ
        return short(raw) == full:match("^(%S+)") and not raw:find("[ %-]")
    end
    -- only the first name known (old entry): the first word of the shown name
    return type(full) == "string" and raw:match("^([^%s%-]+)") == full:match("^([^%s%-]+)")
end
Q.SameDad = sameDad
local function unitFull(u)
    local f, l = UnitName(u)
    if type(f) ~= "string" then return nil end
    if type(l) == "string" and l ~= "" and not l:find("%d") then return f .. " " .. l end
    return f
end
-- second value (fix 1035): the name the guild roster / friends list shows for him (may carry the realm),
-- Q.InviteName makes the invite name from it
function Q.DadOnline(name, full)
    full = full or name
    if not short(full) then return nil end
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists and UnitExists(u) and sameDad(full, unitFull(u)) then
            return not (UnitIsConnected and UnitIsConnected(u) == false), unitFull(u)
        end
    end
    if GetNumGuildMembers and GetGuildRosterInfo then
        local n = GetNumGuildMembers() or 0
        for i = 1, n do
            local gname, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
            if sameDad(full, gname) then return online and true or false, gname end
        end
    end
    if C_FriendList and C_FriendList.GetFriendInfo then
        for _, n in ipairs({ full, name }) do
            local ok, f = pcall(C_FriendList.GetFriendInfo, n)
            if ok and type(f) == "table" then
                return f.connected and true or false, type(f.name) == "string" and f.name ~= "" and f.name or n
            end
        end
    end
    return nil
end
-- fix 1035: a two-part name the game showed is saved, so the dad is found and invited by his whole name later
local function learnFull(guid, shown)
    local p = guid and OMQDB and OMQDB.people and OMQDB.people[guid]
    if type(p) ~= "table" or p.full or type(shown) ~= "string" then return end
    local two = shown:match("^(%S+ [^%s%-]+)")
    if two and two:match("^(%S+)") == p.name then p.full = two end
end
-- the name an invite goes to (fix 1036, MadDadVibe: "/invite Short Iq"): "Vorname Nachname" with a space and WITHOUT
-- the realm; the two-part name the game shows wins (its spelling), else the whole name OMQ knows
local function noRealm(n)
    if type(n) ~= "string" or n == "" then return nil end
    return n:match("^(%S+ [^%s%-]+)") or n:match("^([^%-]+)")
end
function Q.InviteName(guid, full, shown)
    local s = noRealm(shown)
    if s and s:find(" ", 1, true) then return s end
    return noRealm(full) or s
end
-- every dad OMQ knows: the people met in a group + the dads the guild scan share heard (fix 1035)
function Q.DadList()
    local out, seen = {}, {}
    local me = OMQ.GetSelf and OMQ:GetSelf()
    for guid, p in pairs(OMQDB and OMQDB.people or {}) do
        if type(p) == "table" and type(p.name) == "string" and not (me and me.guid == guid) then
            seen[guid] = true
            out[#out + 1] = { guid = guid, p = p }
        end
    end
    local sd = OMQDB and OMQDB.scanShare and OMQDB.scanShare.dads
    for guid, d in pairs(type(sd) == "table" and sd or {}) do
        if not seen[guid] and type(d) == "table" and type(d.n) == "string" and d.n ~= "" and not (me and me.guid == guid) then
            local first = d.n:match("^(%S+)")
            out[#out + 1] = { guid = guid, p = { name = first, full = d.n:find(" ", 1, true) and d.n or nil } }
        end
    end
    return out
end
-- "dads" (decision 996): one row that invites every dad who is online and not in my group yet
Q.ALL_DADS_WORDS = { "dads", "alle dads", "all dads" }
local function inGroup(name)
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists and UnitExists(u) and sameDad(name, unitFull(u)) then return true end
    end
    return false
end
Q.InGroup = inGroup
function Q.DadsToInvite()
    local list = {}
    local seen = {}
    for _, e in ipairs(Q.DadList()) do
        local guid, p = e.guid, e.p
        local full = Q.DadFull(guid, p)
        local k = full and key(full)
        if k and not seen[k] then
            local on, shown = Q.DadOnline(p.name, full)
            if on == true and not inGroup(full) then
                seen[k] = true
                learnFull(guid, shown)
                list[#list + 1] = Q.InviteName(guid, full, shown)
            end
        end
    end
    table.sort(list)
    return list
end
-- fix 1035: "vorname nachname" typed in full finds a dad whose whole name OMQ does not know yet
local function typedFull(q, first)
    local a, b = q:match("^(%S+) (%S+)$")
    if a and b and a == low(first) then return b end
end
function Q.FindDads(q)
    local out = {}
    local all = match(q, Q.ALL_DADS_WORDS) == 1 and #q >= 4
    for _, e in ipairs(Q.DadList()) do
        local guid, p = e.guid, e.p
        local full = Q.DadFull(guid, p)
        local at = match(q, { p.name, full })
        -- fix 1039: a whole name typed before (p.typed) may be wrong, so typing another whole name replaces it
        local guess = not (full and full:find(" ", 1, true)) or (type(p.typed) == "string" and full == p.typed)
        if not at and guess and typedFull(q, p.name) then
            at, full = 1, p.name .. " " .. (q:match("^%S+ (%S+)$"):gsub("^%l", string.upper))
        end
        if at then
            local on, shown = Q.DadOnline(p.name, full)
            learnFull(guid, shown)
            local to = Q.InviteName(guid, full, shown)
            out[#out + 1] = { kind = "dad", guid = guid, name = p.name, full = full, invite = to,
                              class = p.class, online = on, start = at == 1,
                              -- fix 1039: no whole name and neither group, guild nor friends show him: the game finds nobody
                              noLast = shown == nil and not (type(to) == "string" and to:find(" ", 1, true)) }
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.online == true and 0 or 1, b.online == true and 0 or 1
        if x ~= y then return x < y end
        if a.start ~= b.start then return a.start end
        return a.name < b.name
    end)
    cap(out, Q.CAP.dad - (all and 1 or 0))
    if all then table.insert(out, 1, { kind = "dad", all = true, name = german() and "Alle Dads" or "All dads", list = Q.DadsToInvite(), start = true }) end
    return out
end

-- quests: English titles from the quest data, German ones from Data/QuestNames.lua (read once)
local questIdx
local function questIndex()
    if questIdx then return questIdx end
    questIdx = {}
    local de = {}
    local txt = OMQ.QuestNamesDE
    if type(txt) == "string" then
        for id, n in txt:gmatch("(%d+)\t([^\n]+)") do de[tonumber(id)] = n end
    end
    OMQ.QuestNamesDE = nil
    for id, d in pairs(OMQ.QuestPlaces or {}) do
        if type(d) == "table" and type(d[1]) == "string" then
            questIdx[#questIdx + 1] = { id = id, d = d, en = d[1], de = de[id], len = low(d[1]), lde = de[id] and low(de[id]) or nil }
        end
    end
    return questIdx
end
local function has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end
-- may my character take this quest: faction, race and class
function Q.QuestForMe(d)
    local f = UnitFactionGroup and UnitFactionGroup("player")
    local fac = (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
    if d[4] and fac and d[4] ~= fac then return false end
    local race = UnitRace and select(3, UnitRace("player"))
    if d[5] and type(race) == "number" and not has(d[5], race) then return false end
    local class = UnitClass and select(3, UnitClass("player"))
    if d[6] and type(class) == "number" and not has(d[6], class) then return false end
    return true
end
-- "done", "log" (with the log index) or "open"
function Q.QuestState(id)
    local CQ = C_QuestLog
    if CQ and CQ.IsQuestFlaggedCompleted then
        local ok, v = pcall(CQ.IsQuestFlaggedCompleted, id)
        if ok and v == true then return "done" end
    end
    if CQ and CQ.GetLogIndexForQuestID then
        local ok, idx = pcall(CQ.GetLogIndexForQuestID, id)
        if ok and type(idx) == "number" and idx > 0 then return "log", idx end
    end
    return "open"
end
function Q.FindQuests(q)
    local out = {}
    local de = german()
    for _, e in ipairs(questIndex()) do
        local at = e.len:find(q, 1, true)
        if not at and e.lde then at = e.lde:find(q, 1, true) end
        if at and Q.QuestForMe(e.d) then
            out[#out + 1] = { kind = "quest", qid = e.id, name = (de and e.de) or e.en, start = at == 1 }
        end
    end
    -- the game is asked for the state of the best Q.QUEST_ASK matches only (a short text matches thousands)
    sortHits(out)
    cap(out, Q.QUEST_ASK)
    for _, h in ipairs(out) do h.state = Q.QuestState(h.qid) end
    table.sort(out, function(a, b)
        local x, y = a.state == "done" and 1 or 0, b.state == "done" and 1 or 0
        if x ~= y then return x < y end
        if a.start ~= b.start then return a.start end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.qid < b.qid
    end)
    return cap(out, Q.CAP.quest)
end
-- the quest giver of a quest: name and place { map, x, y } (nil when it starts from an item or is unknown)
function Q.QuestGiver(qid)
    local d = OMQ.QuestPlaces and OMQ.QuestPlaces[qid]
    local spot = d and d[7] and d[7][1]
    local g = OMQ.QuestGivers and OMQ.QuestGivers[qid]
    local npc = g and g[1] and g[1][1]
    local X = OMQ.Dex
    local m = npc and X and X.Mob and X.Mob(npc)
    local name = m and X.Name and X.Name(m) or nil
    return name, spot
end

-- the navigator's targets
local function myPos()
    if not UnitPosition then return nil end
    local a, b, _, inst = UnitPosition("player")
    if type(a) ~= "number" or type(b) ~= "number" or (issecretvalue and (issecretvalue(a) or issecretvalue(b))) then return nil end
    return a, b, inst
end
-- yards to the nearest known place of a navigator target, false = none on my continent, nil = none known
function Q.PlaceDistance(spec)
    local G = OMQ.Guide
    if not (G and G.Candidates) then return nil end
    local kind, arg = tostring(spec):match("^([^:]+):?(.*)$")
    if arg == "" then arg = nil end
    local ok, list = pcall(G.Candidates, G, kind, arg)
    if not ok or type(list) ~= "table" or #list == 0 then return nil end
    local a, b, inst = myPos()
    local best
    for _, c in ipairs(list) do
        if a and c.inst == inst and c.a and c.b then
            local d = math.sqrt((c.a - a) ^ 2 + (c.b - b) ^ 2)
            if not best or d < best then best = d end
        end
    end
    return best or false
end
function Q.FindPlaces(q)
    local out = {}
    local de = german()
    for _, p in ipairs(Q.PLACES) do
        local at = match(q, p.words)
        if at then out[#out + 1] = { kind = "place", spec = p.spec, name = (de and p.words[2]) or p.words[1], start = at == 1 } end
    end
    sortHits(out)
    return cap(out, Q.CAP.place)
end

-- places (decision 993): every zone and explorable sub area from Data/AreaPlaces.lua (read once), English + German
-- name plus the name the client shows (C_Map.GetAreaInfo). { map, x, y (nil = whole zone), area, en, de, names }
local areaIdx
local function clientArea(id)
    if not (C_Map and C_Map.GetAreaInfo and id and id > 0) then return nil end
    local ok, n = pcall(C_Map.GetAreaInfo, id)
    if ok and type(n) == "string" and n ~= "" and not (issecretvalue and issecretvalue(n)) then return n end
end
function Q.AreaIndex()
    if areaIdx then return areaIdx end
    areaIdx = {}
    local txt = OMQ.AreaPlaces
    if type(txt) ~= "string" then return areaIdx end
    for line in txt:gmatch("[^\n]+") do
        local m, x, y, a, en, de = line:match("^(%d+)\t([%d%.]*)\t([%d%.]*)\t(%d+)\t([^\t]+)\t?(.*)$")
        if m then
            local e = { map = tonumber(m), x = tonumber(x), y = tonumber(y), area = tonumber(a), en = en, de = de ~= "" and de or nil }
            e.names = { e.en }
            if e.de then e.names[#e.names + 1] = e.de end
            areaIdx[#areaIdx + 1] = e
        end
    end
    OMQ.AreaPlaces = nil
    return areaIdx
end
local function zoneName(map, fallback)
    if C_Map and C_Map.GetMapInfo then
        local ok, i = pcall(C_Map.GetMapInfo, map)
        if ok and type(i) == "table" and type(i.name) == "string" and i.name ~= "" and not (issecretvalue and issecretvalue(i.name)) then return i.name end
    end
    return fallback
end
Q.ZoneName = zoneName
-- capitals are no places (decision 995): their zones and every place named like a capital stay out
Q.CAPITAL_MAPS = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }
Q.CAPITAL_NAMES = { orgrimmar = true, undercity = true, unterstadt = true, ["thunder bluff"] = true, donnerfels = true,
    stormwind = true, ["stormwind city"] = true, sturmwind = true, eisenschmiede = true, ironforge = true, darnassus = true }
local function isCapital(e, shown)
    if Q.CAPITAL_MAPS[e.map] and not e.x then return true end
    for _, n in ipairs({ shown, e.en, e.de }) do
        if type(n) == "string" and Q.CAPITAL_NAMES[low(n)] then return true end
    end
    return false
end
Q.IsCapital = isCapital
function Q.FindAreas(q)
    local out = {}
    local zoneEn = {}
    local idx = Q.AreaIndex()
    for _, e in ipairs(idx) do if not e.x then zoneEn[e.map] = e.en end end
    local de = german()
    for _, e in ipairs(idx) do
        local shown = clientArea(e.area) or (de and e.de) or e.en
        local at = match(q, { shown, e.en, e.de })
        if at and not isCapital(e, shown) then
            out[#out + 1] = { kind = "area", name = shown, map = e.map, x = e.x, y = e.y, zone = not e.x,
                              zoneName = zoneName(e.map, zoneEn[e.map]), start = at == 1 }
        end
    end
    -- whole zones before their sub areas when both fit equally well
    table.sort(out, function(a, b)
        if (a.start and 1 or 0) ~= (b.start and 1 or 0) then return a.start == true end
        if (a.zone and 1 or 0) ~= (b.zone and 1 or 0) then return a.zone == true end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.name < b.name
    end)
    return cap(out, Q.CAP.area)
end
-- where the arrow goes: a sub area's middle; a whole zone: its nearest flight master of my faction, else its middle
function Q.AreaTarget(hit)
    local G = OMQ.Guide
    if not (G and G.WorldOf) then return nil end
    if not hit.zone then
        local w = G.WorldOf({ nil, nil, hit.map, hit.x, hit.y })
        if w then return w, hit.zoneName end
        return nil
    end
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    fac = fac == "Horde" and "H" or (fac == "Alliance" and "A" or nil)
    local a, b, inst = myPos()
    local best, bd, who
    for _, p in ipairs(OMQ.fixedPlaces or {}) do
        if p[1] == "flight" and p[3] == hit.map and (not fac or not p[6] or tostring(p[6]):find(fac, 1, true)) then
            local w = G.WorldOf({ nil, nil, p[3], p[4], p[5] })
            if w then
                local d = (a and w[3] == inst) and ((w[1] - a) ^ 2 + (w[2] - b) ^ 2) or math.huge
                if not best or d < bd then best, bd, who = w, d, p[7] end
            end
        end
    end
    if best then return best, who and ("flight master " .. who) or "flight master" end
    local w = G.WorldOf({ nil, nil, hit.map, 50, 50 })
    return w, "middle of the zone"
end
-- the zone of a quest's start (decision 996): "open, Brachland"
function Q.QuestZone(qid)
    local d = OMQ.QuestPlaces and OMQ.QuestPlaces[qid]
    local spot = d and d[7] and d[7][1]
    local map = spot and spot[1]
    if not map then return nil end
    local en
    for _, e in ipairs(Q.AreaIndex()) do if e.map == map and not e.x then en = e.en; break end end
    return zoneName(map, en)
end
local function placeIcon(spec)
    local G = OMQ.Guide
    local kind, arg = tostring(spec):match("^([^:]+):?(.*)$")
    if kind == "proftrainer" and G and G.profIcons and G.profIcons[arg] then return G.profIcons[arg] end
    for _, list in ipairs({ G and G.kinds or {}, G and G.searchKinds or {} }) do
        for _, k in ipairs(list) do if k.id == kind then return k.icon end end
    end
    return "Interface\\Icons\\INV_Misc_Map_01"
end

-- items first, then mobs, bosses, dungeons, capitals and dads
function Q.Search(text)
    local h = H()
    local q = query(text)
    if #q < Q.MIN_CHARS then return {} end
    local items = (h and h.Search) and h.Search(text or "") or {}
    for _, x in ipairs(items) do x.kind = "item" end
    -- capitals of my faction on top, then the items
    local out = {}
    local okC, cl = pcall(Q.FindCities, q)
    if okC then for _, x in ipairs(cl) do out[#out + 1] = x end end
    for _, x in ipairs(items) do out[#out + 1] = x end
    local bosses = {}
    local okB, bl = pcall(Q.FindBosses, q)
    if okB then bosses = bl end
    local isBoss = {}
    for _, b in ipairs(bosses) do if b.npc then isBoss[b.npc] = true end end
    local MG = OMQ.MobGold
    if MG and MG.Find then
        local ok, mobs = pcall(MG.Find, text or "", Q.CAP.mob + #bosses)
        if ok and type(mobs) == "table" then
            local n = 0
            for _, m in ipairs(mobs) do
                if not isBoss[m.npc] and n < Q.CAP.mob then
                    n = n + 1
                    out[#out + 1] = { kind = "mob", mob = true, npc = m.npc, name = m.name, avg = m.avg, n = m.n, who = m.who }
                end
            end
        end
    end
    for _, b in ipairs(bosses) do out[#out + 1] = b end
    for _, f in ipairs({ Q.FindDungeons, Q.FindAreas, Q.FindQuests, Q.FindPlaces, Q.FindDads }) do
        local ok, l = pcall(f, q)
        if ok then for _, x in ipairs(l) do out[#out + 1] = x end end
    end
    return out
end
-- the text right of a row
function Q.RightText(hit)
    local k = hit.kind
    if k == "mob" then return Q.MobText(hit) end
    if k == "boss" then
        local lv = Q.BossLevel(hit.npc)
        return (lv and ("Level " .. lv) or "Level ?") .. " |cff9d9d9d(" .. tostring(dungeonAbbr(hit.key)) .. ")|r"
    end
    if k == "dungeon" then return Q.DungeonZone(hit.key) or "-" end
    if k == "city" then return "" end
    if k == "area" then
        if hit.zone then return "|cff9d9d9dzone|r" end
        return "|cff9d9d9d" .. tostring(hit.zoneName or "") .. "|r"
    end
    if k == "quest" then
        local z = Q.QuestZone(hit.qid)
        z = z and (", " .. z) or ""
        if hit.state == "done" then return "|cff9d9d9ddone" .. z .. "|r" end
        if hit.state == "log" then return "|cffffffffin log|r" .. z end
        return "|cffffd100open|r" .. z
    end
    if k == "place" then
        local d = Q.PlaceDistance(hit.spec)
        if d then return string.format("%d yd", math.floor(d + 0.5)) end
        if d == false then return "|cff9d9d9dother continent|r" end
        return "|cff9d9d9dnot known yet|r"
    end
    if k == "dad" and hit.all then
        local n = #(hit.list or {})
        if n == 0 then return "|cff9d9d9dnobody to invite|r" end
        return "|cff40ff40" .. n .. " online|r"
    end
    if k == "dad" then
        -- fix 1039: only the first name known: the game finds nobody by it, so no silent invite
        if hit.noLast then return german() and "|cffff9040Nachname fehlt|r" or "|cffff9040last name missing|r" end
        if hit.online == true then return "|cff40ff40online|r" end
        if hit.online == false then return "|cff9d9d9doffline|r" end
        return "|cff9d9d9d?|r"
    end
    return Q.PriceText(hit.id)
end
function Q.Hits() return hits end
function Q.Marked() return sel end

local function headOf(kind)
    if not win then return nil end
    local f = heads[kind]
    if not f then
        f = (child or win):CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        f:SetText(Q.HEAD[kind] or kind)
        heads[kind] = f
    end
    return f
end
local function iconOf(hit)
    if hit.kind == "item" or hit.kind == nil then
        local icon = GetItemIcon and GetItemIcon(hit.id)
        if (not icon) and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(hit.id) end
        return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    if hit.kind == "mob" then return Q.SKULL end
    if hit.kind == "city" then return hit.icon or "Interface\\Icons\\Spell_Arcane_TeleportOrgrimmar" end
    if hit.kind == "place" then return placeIcon(hit.spec) end
    return Q.ICON[hit.kind] or Q.SKULL
end
local function labelOf(hit)
    local h = H()
    if hit.kind == "item" or hit.kind == nil then return h and h.HitLabel and h.HitLabel(hit) or hit.name end
    if hit.kind == "dad" then
        local c = hit.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[hit.class]
        local n = hit.name
        if c and c.r then n = string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, hit.name) end
        if hit.noLast then n = n .. (german() and "  |cff9d9d9dganzen Namen tippen|r" or "  |cff9d9d9dtype the whole name|r") end
        return n
    end
    return hit.name or ("npc " .. tostring(hit.npc))
end

function Q.Render()
    if not rows then return end
    local h = H()
    Q._view = { rows = {}, heads = {} }
    local y, mobs, last = 0, 0, "item"
    Q._view.rowY = {}
    for _, f in pairs(heads) do f:Hide() end
    for i = 1, #rows do
        local r, hit = rows[i], hits[i]
        if hit then
            local kind = hit.kind or (hit.mob and "mob") or "item"
            hit.kind = kind
            r.hit = hit
            if kind == "mob" then mobs = mobs + 1 end
            if kind ~= last and (kind ~= "item" or i > 1) then
                if i > 1 then y = y - 4 end
                local f = headOf(kind)
                if f then f:ClearAllPoints(); f:SetPoint("TOPLEFT", child or win, "TOPLEFT", 4, y - 2); f:Show() end
                Q._view.heads[#Q._view.heads + 1] = kind
                y = y - Q.MOB_GAP
            end
            last = kind
            r.icon:SetTexture(iconOf(hit))
            local label, price = labelOf(hit), Q.RightText(hit)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", child or win, "TOPLEFT", 0, y)
            Q._view.rowY[i] = -y
            y = y - Q.ROW
            r.name:SetText(label)
            r.price:SetText(price)
            if i == sel then r.mark:Show() else r.mark:Hide() end
            r:Show()
            Q._view.rows[i] = { label = label, price = price, marked = i == sel, mob = kind == "mob", kind = kind }
        else
            r.hit = nil
            r:Hide()
        end
    end
    Q._view.mobs = mobs
    local text = box and box.GetText and box:GetText() or ""
    local n = #hits
    local hintText
    if n == 0 then
        local t = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if #t < Q.MIN_CHARS then
            hintText = "Type an item, mob, boss, dungeon, place, quest, capital or dad (German or English) - Enter opens it"
        else
            hintText = "Nothing found"
        end
    elseif #Q._view.heads > 0 then
        hintText = "Enter: open / ask / invite   Up/Down: pick   Esc: close"
    else
        hintText = "Enter: History Check   Up/Down: pick   Esc: close"
    end
    Q._view.hint = hintText          -- kept for the tests; the window shows no help text (decision 997)
    if hint then hint:Hide() end
    Q.Layout(-y)
end

-- window height and scrolling: the list shows as much as fits above the bottom of the screen
local off = 0
local function screenH()
    local h = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    return (type(h) == "number" and h > 0) and h or 768
end
function Q.MaxList()
    local top = win and win.GetTop and win:GetTop()
    if type(top) ~= "number" then top = screenH() * 2 / 3 end
    return math.max(Q.ROW * 3, top - Q.BOX_H - Q.BOTTOM_GAP)
end
function Q.Layout(contentH)
    contentH = contentH or (Q._view and Q._view.content) or 0
    local visible = math.min(contentH, Q.MaxList())
    off = math.max(0, math.min(off, contentH - visible))
    -- keep the marked row in view
    local ry = Q._view and Q._view.rowY and Q._view.rowY[sel]
    if ry then
        if ry < off then off = (sel == 1) and 0 or ry end
        if ry + Q.ROW > off + visible then off = ry + Q.ROW - visible end
    end
    if Q._view then Q._view.content, Q._view.visible, Q._view.offset = contentH, visible, off end
    if child and child.SetHeight then child:SetHeight(math.max(1, contentH)) end
    if scroll then
        if scroll.SetHeight then scroll:SetHeight(math.max(1, visible)) end
        if scroll.SetVerticalScroll then scroll:SetVerticalScroll(off) end
        if visible > 0 then scroll:Show() else scroll:Hide() end
    end
    if win and win.SetHeight then win:SetHeight(Q.BOX_H + (visible > 0 and visible + 6 or 0)) end
end
function Q.Scroll(delta)
    off = off - delta * Q.ROW * 3
    local v = Q._view or {}
    off = math.max(0, math.min(off, (v.content or 0) - (v.visible or 0)))
    if v then v.offset = off end
    if scroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(off) end
end
-- position: saved top-left corner, else top edge at 2/3 of the screen height, centred
function Q.Place()
    if not win then return end
    win:ClearAllPoints()
    local p = OMQDB and OMQDB.quickSearchPos
    if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" then
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
    else
        win:SetPoint("TOP", UIParent, "TOP", 0, -math.floor(screenH() / 3))
    end
end
function Q.SavePos()
    if not win then return end
    local l, t = win.GetLeft and win:GetLeft(), win.GetTop and win:GetTop()
    if type(l) == "number" and type(t) == "number" and OMQDB then
        OMQDB.quickSearchPos = { math.floor(l + 0.5), math.floor(t + 0.5) }
    end
    Q.Place()
end

function Q.Update(text)
    local h = H()
    hits = Q.Search(text)
    sel = 1
    off = 0
    Q.Render()
end

-- arrow keys: move the mark (wraps around)
function Q.Move(step)
    local n = #hits
    if n == 0 then return end
    sel = ((sel - 1 + step) % n) + 1
    Q.Render()
end

-- Enter / click: the History Check with the item (a mob: the mob drops window), the quick search closes
function Q.Pick(i)
    local hit = hits[i or sel]
    local kind = hit and (hit.kind or (hit.mob and "mob"))
    if kind == "boss" then
        local D = OMQ.MobDrops
        if not (D and D.Open and hit.npc) then return false end
        Q:Close()
        D:Open(hit.npc, hit.key)
        return true
    end
    if kind == "dungeon" then
        local R = OMQ.Ready
        if not (R and R.Open) then return false end
        Q:Close()
        R:Open(hit.key)
        return true
    end
    if kind == "city" then
        local M = OMQ.MagePort
        if not (M and M.Ask) then return false end
        Q:Close()
        M.Ask(hit.city)
        return true
    end
    if kind == "quest" then
        local state, idx = Q.QuestState(hit.qid)
        if state == "log" then
            local R = OMQ.Ready
            if not (R and R.OpenQuestLog) then return false end
            Q:Close()
            R.OpenQuestLog(hit.qid, idx)
            return true
        end
        if state == "done" then return false end
        local G = OMQ.Guide
        local giver, spot = Q.QuestGiver(hit.qid)
        local w = spot and G and G.WorldOf and G.WorldOf({ nil, nil, spot[1], spot[2], spot[3] })
        if not w then
            OMQ:Print((hit.name or "Quest") .. ": the quest giver is not known (it may start from an item)")
            return false
        end
        Q:Close()
        G:StartAt(giver or hit.name or "Quest giver", w[1], w[2], w[3], nil, nil, { name = hit.name })
        return true
    end
    if kind == "place" then
        local G = OMQ.Guide
        if not (G and G.Start) then return false end
        Q:Close()
        G:Start(hit.spec)
        return true
    end
    if kind == "area" then
        local G = OMQ.Guide
        if not (G and G.StartAt) then return false end
        local w, sub = Q.AreaTarget(hit)
        if not w then
            OMQ:Print((hit.name or "Place") .. ": no position known")
            return false
        end
        Q:Close()
        G:StartAt(hit.name or "Place", w[1], w[2], w[3], "place", nil, { name = sub, radius = Q.AREA_RADIUS })
        return true
    end
    if kind == "dad" then
        local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
        if not fn then return false end
        if hit.all then
            local list = Q.DadsToInvite()
            if #list == 0 then OMQ:Print("no dad online to invite"); return false end
            Q:Close()
            local done, bad = {}, nil
            for _, n in ipairs(list) do
                local ok, err = pcall(fn, n)
                if ok then done[#done + 1] = n else bad = err end
            end
            if #done > 0 then OMQ:Print("invited: " .. table.concat(done, ", ")) end
            if bad then OMQ:Print("invite failed: " .. tostring(bad)) end
            return true
        end
        if hit.noLast then
            -- fix 1039 (MadDadVibe: "invited lot" but nothing came): the first name alone invites nobody
            OMQ:Print(german() and (tostring(hit.name) .. ": Nachname unbekannt - tippe den ganzen Namen, z. B. \"" .. low(hit.name or "") .. " nachname\"")
                or (tostring(hit.name) .. ": last name unknown - type the whole name, e.g. \"" .. low(hit.name or "") .. " lastname\""))
            return true
        end
        Q:Close()
        local to = hit.invite or hit.full or hit.name
        local ok, err = pcall(fn, to)
        -- fix 1039: the whole name typed for an old first-name entry is kept, so the first name finds it next time
        local p = ok and hit.guid and OMQDB and OMQDB.people and OMQDB.people[hit.guid]
        if type(p) == "table" and not p.full and type(hit.full) == "string" and hit.full:find(" ", 1, true) and hit.full ~= Q.DadFull(hit.guid, nil) then
            p.typed = hit.full
        end
        if ok then OMQ:Print("invited: " .. tostring(to))
        else OMQ:Print("invite failed: " .. tostring(err)) end
        return true
    end
    if hit and hit.mob then
        local D = OMQ.MobDrops
        if not (D and D.Open and hit.npc) then return false end
        Q:Close()
        D:Open(hit.npc)
        return true
    end
    if not (hit and hit.id) then return false end
    Q:Close()
    local h = H()
    if h and h.Open then h:Open(hit.id) end
    return true
end

local function rowTip(self)
    local hit = self.hit
    if not (hit and GameTooltip) then return end
    if hit.kind == "boss" or hit.kind == "dungeon" or hit.kind == "city" or hit.kind == "dad" or hit.kind == "quest" or hit.kind == "place" or hit.kind == "area" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(hit.name or "")
        local line = ({ boss = "Enter / click: drops and loot of the boss", dungeon = "Enter / click: Dungeon Check",
                        city = "Enter / click: ask the mages around for a portal", dad = hit.all and "Enter / click: invite all of them" or "Enter / click: invite into the group",
                        quest = hit.state == "log" and "Enter / click: the quest log" or (hit.state == "done" and "Already done" or "Enter / click: arrow to the quest giver"),
                        place = "Enter / click: navigator arrow to the nearest one",
                        area = hit.zone and "Enter / click: arrow to the zone (its flight master)" or "Enter / click: arrow to this place" })[hit.kind]
        if hit.kind == "area" and not hit.zone and hit.zoneName then GameTooltip:AddLine(hit.zoneName, 1, 1, 1) end
        if hit.kind == "quest" and hit.state == "open" then local g = Q.QuestGiver(hit.qid); if g then GameTooltip:AddLine("Quest giver: " .. g, 1, 1, 1) end end
        if hit.kind == "dad" and hit.all then for _, n in ipairs(hit.list or {}) do GameTooltip:AddLine(n, 1, 1, 1) end end
        if hit.kind == "dungeon" then local z = Q.DungeonZone(hit.key); if z then GameTooltip:AddLine("Entrance: " .. z, 1, 1, 1) end end
        if hit.kind == "boss" then GameTooltip:AddLine(tostring(dungeonAbbr(hit.key)), 1, 1, 1) end
        GameTooltip:AddLine(line, 0.62, 0.62, 0.62)
        GameTooltip:Show()
        return
    end
    if hit.mob then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(hit.name or "")
        local MG = OMQ.MobGold
        local line, ah
        if MG and MG.Line then line, ah = MG.Line(hit.npc) end
        if line then GameTooltip:AddLine(line, 1, 1, 1) end
        if ah then GameTooltip:AddLine(ah, 1, 1, 1) end
        if hit.who and hit.who > 1 then GameTooltip:AddLine("Average over you and the other dads", 0.62, 0.62, 0.62) end
        local D = OMQ.MobDrops
        if D and D.Open then GameTooltip:AddLine("Enter / click: what it dropped", 0.62, 0.62, 0.62) end
        GameTooltip:Show()
        return
    end
    if not hit.id then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(hit.id) end
    GameTooltip:Show()
end

local function build()
    if win then return end
    local h = H()
    local maxHits = h and h.MAX_HITS or 10
    win = CreateFrame("Frame", "OneMoreQuestQuickSearch", UIParent)
    win:SetSize(Q.W, Q.BOX_H)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); Q.SavePos() end)
    Q.Place()
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    box = CreateFrame("EditBox", "OneMoreQuestQuickSearchBox", win, "InputBoxTemplate")
    box:SetSize(Q.W - 34, 20)
    box:SetPoint("TOPLEFT", 20, -7)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        if fresh and t:match("^%s+$") then self:SetText(""); return end
        Q.Update(t)
    end)
    box:SetScript("OnEscapePressed", function() Q:Close() end)
    box:SetScript("OnEnterPressed", function() Q.Pick() end)
    box:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then Q.Move(-1) elseif key == "DOWN" then Q.Move(1) end
    end)
    Q._box = box

    scroll = CreateFrame("ScrollFrame", nil, win)
    scroll:SetPoint("TOPLEFT", 10, -Q.BOX_H)
    scroll:SetSize(Q.W - 20, 1)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) Q.Scroll(delta) end)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(Q.W - 20, 1)
    scroll:SetScrollChild(child)
    scroll:Hide()
    Q._scroll, Q._child = scroll, child

    rows = {}
    local total = maxHits
    for _, k in ipairs(Q.ORDER) do total = total + (Q.CAP[k] or 0) end
    for i = 1, total do
        local r = CreateFrame("Button", nil, child)
        r:SetSize(Q.W - 20, Q.ROW)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * Q.ROW)
        r:RegisterForDrag("LeftButton")
        r:SetScript("OnDragStart", function() win:StartMoving() end)
        r:SetScript("OnDragStop", function() win:StopMovingOrSizing(); Q.SavePos() end)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, delta) Q.Scroll(delta) end)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.1)
        r.mark = r:CreateTexture(nil, "BACKGROUND"); r.mark:SetAllPoints(); r.mark:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.22)
        r.mark:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 22, 0); r.name:SetWidth(Q.W - 140); r.name:SetJustifyH("LEFT")
        r.price = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.price:SetPoint("RIGHT", -4, 0); r.price:SetWidth(96); r.price:SetJustifyH("RIGHT")
        r:SetScript("OnClick", function() Q.Pick(i) end)
        r:SetScript("OnEnter", rowTip)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r:Hide()
        rows[i] = r
    end
    Q._rows = rows
    hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetTextColor(0.55, 0.55, 0.55)

    -- names the game tells later fill the list
    pcall(win.RegisterEvent, win, "GET_ITEM_INFO_RECEIVED")
    local waiting = false
    win:SetScript("OnEvent", function()
        if not win:IsShown() or waiting then return end
        waiting = true
        C_Timer.After(0.5, function()
            waiting = false
            if win:IsShown() and box and box.GetText then
                local items = 0
                for _, x in ipairs(hits) do if not x.mob then items = items + 1 end end
                if items < maxHits then local keep = sel; Q.Update(box:GetText()); if hits[keep] then sel = keep; Q.Render() end end
            end
        end)
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestQuickSearch") end
    win:Hide()
end

function Q:Open()
    build()
    hits, sel = {}, 1
    fresh = true
    if box.SetText then box:SetText("") end
    win:Show()
    if box.SetFocus then box:SetFocus() end
    Q.Render()
    local h = H()
    if h and h.AskNames then h.AskNames() end
    if C_Timer and C_Timer.After then C_Timer.After(0.1, function() fresh = false end) else fresh = false end
end
function Q:Close()
    if not win then return end
    if box and box.ClearFocus then box:ClearFocus() end
    if box and box.SetText then box:SetText("") end
    hits, sel = {}, 1
    win:Hide()
end
function Q:IsOpen() return win and win:IsShown() and true or false end
function Q:Toggle() if Q:IsOpen() then Q:Close() else Q:Open() end end
-- tests only
function Q._Reset() win, box, rows, hint, scroll, child = nil, nil, nil, nil, nil, nil; off = 0; heads = {}; bossIndex = nil; questIdx = nil; areaIdx = nil; hits, sel, applied = {}, 1, false end
function Q._Fresh(v) fresh = v and true or false end
