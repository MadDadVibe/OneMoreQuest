-- One More Quest: battleground tracking (decision 951, MadDadVibe 2026-12-22)
-- Every battleground of a character is kept as one match: the map, won/lost/left, length, damage done and taken,
-- healing, killing blows and honorable kills (kept apart), deaths, honor, marks, rank points and reputation gained,
-- the players I dealt the killing blow to and the players who killed me (with their class).
--
-- Where the numbers come from on WoW Forever (no combat log for addons):
--   * the scoreboard (C_PvP.GetScoreInfoByPlayerGuid) is secret while the match runs; it is read when the match is
--     complete (PVP_MATCH_COMPLETE, again on UPDATE_BATTLEFIELD_SCORE and a few seconds later): damage, healing,
--     killing blows, honorable kills, deaths, honor; winner = C_PvP.GetActiveMatchWinner() vs GetBattlefieldArenaFaction()
--   * damage taken is not on the scoreboard: the game's damage meter (Overall, DamageTaken, my own source) read
--     whenever I am out of a fight inside the battleground; the value at the entry is the base
--   * the rank is the seasonal major faction 2800 (Blizzard's Camelot PVPRankFrame.lua): level, points in the rank,
--     threshold, this week's cap rank; rank points of a match = total before and after
--   * killing blows by class: PARTY_KILL with me (or my pet) as killer and a player victim (player GUIDs are not
--     restricted); who killed me: the newest enemy player who hit me (PvPCount fires PVP_DEATH) - an estimate
--   * marks: bag items whose count went up during the match and that are known marks (ids 20558-20560) or named
--     like one (Mark of Honor / Ehrenabzeichen); reputation: the known battleground factions, else the faction
--     that rose most during the match (learned per map)
-- A match that ends without PVP_MATCH_COMPLETE (left early) counts as a loss, marked "left".
-- Data: OMQDB.bg[charGUID] = { m = { matches newest last, BG.KEEP }, tot = { [map] = sums }, kc = { class = n },
--   dc = { class = n }, p = { [guid] = { n, c, k, d, t } }, cur = running match }, OMQDB.bgLearn = { rep, marks }.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local BG = {}
OMQ.Battlegrounds = BG

BG.KEEP = 400                 -- matches kept per character (the sums keep everything)
BG.PLAYERS = 600              -- players kept per character (oldest go first)
BG.RANK_FACTION = 2800        -- the PvP rank points (major faction, Camelot PVPRankFrame.lua)
BG.WIN_RP, BG.LOSS_RP = 150, 35   -- guide values until enough own matches are known
BG.PACE_GAMES = 20            -- the last games the own pace comes from
BG.PACE_MIN = 3               -- own games needed for the own pace
BG.REREAD = { 1, 3, 6, 12 }   -- seconds after the match end the scoreboard is read again
BG.STALE = 3 * 3600           -- a running match older than this is not continued after a reload
-- the known battlegrounds: instance map id -> English name, short name, reputation (Horde, Alliance), mark item
BG.MAPS = {
    [489] = { name = "Warsong Gulch", short = "WSG", rep = { 889, 890 }, mark = 20558 },
    [529] = { name = "Arathi Basin", short = "AB", rep = { 510, 509 }, mark = 20559 },
    [30] = { name = "Alterac Valley", short = "AV", rep = { 729, 730 }, mark = 20560 },
}
BG.MARK_IDS = { [20558] = true, [20559] = true, [20560] = true }
BG.MARK_NAMES = { "mark of honor", "ehrenabzeichen" }
BG.STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
-- the classes in the order of the class bars
BG.CLASSES = { "WARRIOR", "ROGUE", "MAGE", "PRIEST", "PALADIN", "DRUID", "HUNTER", "WARLOCK", "SHAMAN" }

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return type(v) == "number" and not secret(v) end
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function stamp() return (time and time()) or 0 end
local function myGuid() local me = OMQ:GetSelf(); return me and me.guid end
local function isPlayerGuid(g) return str(g) and g:find("^Player%-") ~= nil end

local log = {}
local function note(text)
    log[#log + 1] = string.format("%s %s", date and date("%H:%M:%S") or "", text)
    if #log > 40 then table.remove(log, 1) end
end
BG.Log = function() return log end

----------------------------------------------------------------------
-- the store
----------------------------------------------------------------------
function BG.Book(guid)
    guid = guid or myGuid()
    if not guid then return nil end
    OMQDB = OMQDB or {}
    OMQDB.bg = OMQDB.bg or {}
    local b = OMQDB.bg[guid]
    if type(b) ~= "table" then b = {}; OMQDB.bg[guid] = b end
    b.m = b.m or {}; b.tot = b.tot or {}; b.kc = b.kc or {}; b.dc = b.dc or {}; b.p = b.p or {}
    return b
end
local function learn()
    OMQDB = OMQDB or {}
    OMQDB.bgLearn = OMQDB.bgLearn or {}
    local l = OMQDB.bgLearn
    l.rep = l.rep or {}; l.marks = l.marks or {}
    return l
end

----------------------------------------------------------------------
-- reading the game
----------------------------------------------------------------------
function BG.InBattleground()
    local inside, kind = call(IsInInstance)
    return inside == true and kind == "pvp"
end
-- the map: instance id (key), the localized name
function BG.MapNow()
    local name, _, _, _, _, _, _, id = call(GetInstanceInfo)
    local key = num(id) and id or (str(name) and name) or "?"
    return key, str(name) and name or nil
end
function BG.MapName(key, fallback)
    local m = BG.MAPS[key]
    return fallback or (m and m.name) or tostring(key)
end
function BG.Faction()
    local f = call(UnitFactionGroup, "player")
    return f == "Alliance" and "Alliance" or "Horde"
end

-- the rank: level, points in the rank, threshold, total, this week's cap, the season's end
function BG.Rank()
    local CM = C_MajorFactions
    if not (CM and CM.GetMajorFactionProgressionInfo) then return nil end
    local p = call(CM.GetMajorFactionProgressionInfo, BG.RANK_FACTION)
    if type(p) ~= "table" or not num(p.renownLevel) then return nil end
    local r = { level = p.renownLevel, earned = num(p.renownReputationEarned) and p.renownReputationEarned or 0,
        threshold = num(p.renownLevelThreshold) and p.renownLevelThreshold or 0, max = num(p.maxLevel) and p.maxLevel or 14,
        capLevel = num(p.currentWeekProgressiveMaxLevel) and p.currentWeekProgressiveMaxLevel or 0 }
    local base = CM.GetTotalReputationForRenownLevel and call(CM.GetTotalReputationForRenownLevel, BG.RANK_FACTION, r.level)
    r.total = (num(base) and base or 0) + r.earned
    if r.capLevel > 0 then
        local cap = call(CM.GetTotalReputationForRenownLevel, BG.RANK_FACTION, r.capLevel)
        if num(cap) and cap > 0 then r.capTotal = cap end
    end
    if C_SeasonInfo and C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd then
        local s = call(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd)
        if num(s) and s > 0 then r.seasonLeft = s end
    end
    r.name = BG.RankName(r.level)
    return r
end
-- the game's own rank title (PVP_RANK_<n>_<0 Horde | 1 Alliance>), else "Rank n"
function BG.RankName(level)
    level = tonumber(level) or 0
    if level <= 0 then return (type(PVP_RANK_0_NAME) == "string" and PVP_RANK_0_NAME) or "No rank" end
    local first = Enum and Enum.PvPRanks and Enum.PvPRanks.Rank_1 or 5
    local key = "PVP_RANK_" .. (first + level - 1) .. "_" .. (BG.Faction() == "Alliance" and 1 or 0)
    local t
    if GetText then t = call(GetText, key, call(UnitSex, "player")) end
    if not str(t) then t = _G[key] end
    return str(t) and t or ("Rank " .. level)
end

-- honor held (classic honor currency)
function BG.Honor()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local c = call(C_CurrencyInfo.GetCurrencyInfo, 1901)
        if type(c) == "table" and num(c.quantity) then return c.quantity end
    end
    local h = call(GetHonorCurrency)
    return num(h) and h or nil
end

-- bag items: id -> count (and the names seen)
local function bagCounts()
    local out, names = {}, {}
    local CC = C_Container
    if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return out, names end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = call(CC.GetContainerNumSlots, bag) or 0
        for slot = 1, n do
            local i = call(CC.GetContainerItemInfo, bag, slot)
            if type(i) == "table" and num(i.itemID) then
                out[i.itemID] = (out[i.itemID] or 0) + (num(i.stackCount) and i.stackCount or 1)
                if str(i.itemName) then names[i.itemID] = i.itemName end
            end
        end
    end
    return out, names
end
BG._BagCounts = bagCounts
local function itemName(id, names)
    if names and names[id] then return names[id] end
    local n = C_Item and C_Item.GetItemInfo and call(C_Item.GetItemInfo, id)
    if not str(n) and GetItemInfo then n = call(GetItemInfo, id) end
    return str(n) and n or nil
end
function BG.IsMark(id, names)
    if BG.MARK_IDS[id] or learn().marks[id] then return true end
    local n = itemName(id, names)
    if not n then return false end
    n = n:lower()
    for _, p in ipairs(BG.MARK_NAMES) do if n:find(p, 1, true) then return true end end
    return false
end
-- all marks in the bags: id -> count
function BG.MarksHeld()
    local c, names = bagCounts()
    local out = {}
    for id, n in pairs(c) do if BG.IsMark(id, names) then out[id] = n end end
    return out
end

-- reputation: factionID -> { v = standing value, r = reaction, name, lo, hi }
local function repOf(id)
    local CR = C_Reputation
    if not (CR and CR.GetFactionDataByID) then return nil end
    local d = call(CR.GetFactionDataByID, id)
    if type(d) ~= "table" or not num(d.currentStanding) then return nil end
    return { v = d.currentStanding, r = d.reaction, name = d.name, lo = d.currentReactionThreshold, hi = d.nextReactionThreshold, id = id }
end
BG.RepOf = repOf
local function allReps()
    local out, CR = {}, C_Reputation
    if not (CR and CR.GetNumFactions and CR.GetFactionDataByIndex) then return out end
    local n = call(CR.GetNumFactions) or 0
    for i = 1, math.min(n, 300) do
        local d = call(CR.GetFactionDataByIndex, i)
        if type(d) == "table" and num(d.factionID) and num(d.currentStanding) and not (d.isHeader and not d.isHeaderWithRep) then
            out[d.factionID] = d.currentStanding
        end
    end
    return out
end
-- the reputation of a map for my faction: known id, else learned
function BG.RepFaction(key)
    local m = BG.MAPS[key]
    if m and m.rep then return m.rep[BG.Faction() == "Alliance" and 2 or 1] end
    return learn().rep[tostring(key) .. ":" .. BG.Faction()]
end

-- the damage meter: my own amount in the Overall view (0 damage done, 7 damage taken); nil in a fight / unreadable
function BG.MeterMine(kind)
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return nil end
    if InCombatLockdown and call(InCombatLockdown) then return nil end
    local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, 0, kind)
    if not ok or type(s) ~= "table" or type(s.combatSources) ~= "table" then return nil end
    for _, src in ipairs(s.combatSources) do
        if type(src) == "table" and src.isLocalPlayer == true and num(src.totalAmount) then return src.totalAmount end
    end
    return 0
end

-- my scoreboard line: only the readable fields
function BG.ReadScore()
    if not (C_PvP and C_PvP.GetScoreInfoByPlayerGuid) then return nil end
    local me = myGuid()
    if not me then return nil end
    local s = call(C_PvP.GetScoreInfoByPlayerGuid, me)
    if type(s) ~= "table" then return nil end
    local out, n = {}, 0
    for k, f in pairs({ dmg = "damageDone", heal = "healingDone", kb = "killingBlows", hk = "honorableKills",
        deaths = "deaths", honor = "honorGained" }) do
        if num(s[f]) then out[k] = s[f]; n = n + 1 end
    end
    return n > 0 and out or nil, n
end

----------------------------------------------------------------------
-- the running match
----------------------------------------------------------------------
local function snapshot(cur)
    local r = BG.Rank()
    cur.rp0 = r and r.total
    cur.honor0 = BG.Honor()
    cur.marks0 = BG.MarksHeld()
    cur.rep0 = allReps()
    local fid = BG.RepFaction(cur.map)
    local x = fid and repOf(fid)
    if x then cur.rep0[fid] = x.v end
    cur.taken0 = BG.MeterMine(7)
    cur.dmg0 = BG.MeterMine(0)
end
function BG.Current() local b = BG.Book(); return b and b.cur end

function BG.Start()
    local b = BG.Book()
    if not b then return nil end
    local key, name = BG.MapNow()
    if b.cur and b.cur.map == key and stamp() - (b.cur.t or 0) < BG.STALE then return b.cur end   -- a reload in the match
    if b.cur then BG.Finish() end
    local cur = { t = stamp(), map = key, name = name, kills = {}, killers = {}, deaths = 0, lvl = call(UnitLevel, "player") }
    snapshot(cur)
    b.cur = cur
    note("start " .. tostring(name or key))
    return cur
end

-- the scoreboard and the winner once the match is complete
function BG.ReadEnd()
    local cur = BG.Current()
    if not cur then return end
    if C_PvP and C_PvP.GetActiveMatchWinner then
        local w = call(C_PvP.GetActiveMatchWinner)
        local mine = call(GetBattlefieldArenaFaction)
        if num(w) and num(mine) then
            if w == mine then cur.res = "W" elseif w == (mine + 1) % 2 then cur.res = "L" else cur.res = "D" end
        end
    end
    if C_PvP and C_PvP.GetActiveMatchDuration then
        local d = call(C_PvP.GetActiveMatchDuration)
        if num(d) and d > 0 then cur.dur = d end
    end
    local s = BG.ReadScore()
    if s then cur.score = cur.score or {}; for k, v in pairs(s) do cur.score[k] = v end end
    local t = BG.MeterMine(7)
    if t then cur.taken1 = t end
    local d = BG.MeterMine(0)
    if d then cur.dmg1 = d end
end
function BG.OnComplete()
    local cur = BG.Current()
    if not cur then return end
    cur.done = true
    if RequestBattlefieldScoreData then call(RequestBattlefieldScoreData) end
    BG.ReadEnd()
    for _, s in ipairs(BG.REREAD) do C_Timer.After(s, function() BG.ReadEnd() end) end
    note("complete " .. tostring(cur.res))
end
-- out of a fight inside: the damage meter values so far
function BG.OnCalm()
    local cur = BG.Current()
    if not cur then return end
    local t = BG.MeterMine(7)
    if t then cur.taken1 = t; if not cur.taken0 then cur.taken0 = 0 end end
    local d = BG.MeterMine(0)
    if d then cur.dmg1 = d; if not cur.dmg0 then cur.dmg0 = 0 end end
end

-- a player: name and class from the GUID
local function playerOf(guid, name)
    local cls, n
    if GetPlayerInfoByGUID then
        local _, c, _, _, _, nm = call(GetPlayerInfoByGUID, guid)
        if str(c) then cls = c end
        if str(nm) then n = nm end
    end
    if not n and OMQ.PvPCount and OMQ.PvPCount.NameOf then n = call(OMQ.PvPCount.NameOf, guid) end
    return n or name or "?", cls
end
local function addPlayer(b, guid, name, cls, field)
    local p = b.p[guid]
    if not p then
        local count = 0
        for _ in pairs(b.p) do count = count + 1 end
        if count >= BG.PLAYERS then
            local oldG, oldT
            for g, e in pairs(b.p) do if not oldT or (e.t or 0) < oldT then oldG, oldT = g, e.t or 0 end end
            if oldG then b.p[oldG] = nil end
        end
        p = { k = 0, d = 0 }
        b.p[guid] = p
    end
    p.n = name or p.n
    p.c = cls or p.c
    p.t = stamp()
    p[field] = (p[field] or 0) + 1
    return p
end

-- PARTY_KILL: my killing blow on a player
function BG.OnPartyKill(killer, victim)
    local cur = BG.Current()
    if not cur or secret(killer) or secret(victim) or not isPlayerGuid(victim) then return false end
    local me = myGuid()
    local pet = call(UnitGUID, "pet")
    if killer ~= me and not (str(pet) and killer == pet) then return false end
    local b = BG.Book()
    local n, cls = playerOf(victim)
    local e = cur.kills[victim] or { n = n, c = cls, x = 0 }
    e.x = e.x + 1; e.n = n; e.c = cls or e.c
    cur.kills[victim] = e
    cur.kbSeen = (cur.kbSeen or 0) + 1
    if cls then b.kc[cls] = (b.kc[cls] or 0) + 1 end
    addPlayer(b, victim, n, cls, "k")
    note("kb " .. tostring(n) .. " " .. tostring(cls))
    return true
end

-- my death in a battleground: the newest enemy player who hit me (PvPCount) is the killer
function BG.OnDeath(killer)
    local cur = BG.Current()
    if not cur then return false end
    cur.deaths = (cur.deaths or 0) + 1
    if not isPlayerGuid(killer) then return false end
    local b = BG.Book()
    local n, cls = playerOf(killer)
    local e = cur.killers[killer] or { n = n, c = cls, x = 0 }
    e.x = e.x + 1; e.n = n; e.c = cls or e.c
    cur.killers[killer] = e
    if cls then b.dc[cls] = (b.dc[cls] or 0) + 1 end
    addPlayer(b, killer, n, cls, "d")
    note("killed by " .. tostring(n) .. " " .. tostring(cls))
    return true
end

local SUMS = { "n", "w", "l", "dr", "left", "dur", "dmg", "heal", "taken", "kb", "hk", "deaths", "honor", "marks", "rp", "rep" }
local function addSums(tot, key, m)
    local t = tot[key] or {}
    tot[key] = t
    for _, k in ipairs(SUMS) do t[k] = t[k] or 0 end
    t.n = t.n + 1
    if m.res == "W" then t.w = t.w + 1 elseif m.res == "D" then t.dr = t.dr + 1 else t.l = t.l + 1 end
    if m.left then t.left = t.left + 1 end
    for _, k in ipairs({ "dur", "dmg", "heal", "taken", "kb", "hk", "deaths", "honor", "marks", "rp", "rep" }) do
        if num(m[k]) then t[k] = t[k] + m[k] end
    end
    t.name = m.name or t.name
end

-- the match ends (left the battleground): the gains and the saved row
function BG.Finish()
    local b = BG.Book()
    local cur = b and b.cur
    if not cur then return nil end
    b.cur = nil
    local m = { t = cur.t, e = stamp(), map = cur.map, name = cur.name, lvl = cur.lvl, kills = cur.kills, killers = cur.killers }
    m.res = cur.done and cur.res or "L"
    if not cur.done then m.left = true end
    m.dur = cur.dur or math.max(0, m.e - m.t)
    local s = cur.score or {}
    m.kb, m.hk, m.heal = s.kb or cur.kbSeen or 0, s.hk, s.heal
    m.deaths = s.deaths or cur.deaths or 0
    m.dmg = s.dmg
    if not m.dmg and cur.dmg1 then m.dmg = math.max(0, cur.dmg1 - ((cur.dmg1 >= (cur.dmg0 or 0)) and (cur.dmg0 or 0) or 0)) end
    if cur.taken1 then m.taken = math.max(0, cur.taken1 - ((cur.taken1 >= (cur.taken0 or 0)) and (cur.taken0 or 0) or 0)) end
    -- honor: the scoreboard, else the currency
    local h1 = BG.Honor()
    m.honor = s.honor
    if not m.honor and h1 and cur.honor0 and h1 >= cur.honor0 then m.honor = h1 - cur.honor0 end
    -- rank points
    local r = BG.Rank()
    if r and cur.rp0 and r.total >= cur.rp0 then m.rp = r.total - cur.rp0 end
    m.rank = r and r.level
    -- marks: what rose in the bags
    local now, names = bagCounts()
    local marks = 0
    for id, n in pairs(now) do
        local was = (cur.marks0 or {})[id] or 0
        if n > was and BG.IsMark(id, names) then
            marks = marks + (n - was)
            learn().marks[id] = true
        end
    end
    m.marks = marks
    -- reputation: the map's faction, else the one that rose most (learned)
    local rep0, rep1 = cur.rep0 or {}, allReps()
    local fid = BG.RepFaction(m.map)
    if not fid then
        local best, gain = nil, 0
        for id, v in pairs(rep1) do
            local g = v - (rep0[id] or v)
            if id ~= BG.RANK_FACTION and g > gain then best, gain = id, g end
        end
        if best then fid = best; learn().rep[tostring(m.map) .. ":" .. BG.Faction()] = best end
    end
    if fid then
        local now1 = rep1[fid] or (repOf(fid) or {}).v
        if num(now1) and num(rep0[fid]) and now1 >= rep0[fid] then m.rep = now1 - rep0[fid] end
        m.repId = fid
    end
    b.m[#b.m + 1] = m
    while #b.m > BG.KEEP do table.remove(b.m, 1) end
    addSums(b.tot, m.map, m)
    note(("saved %s %s kb %s hk %s honor %s rp %s"):format(tostring(m.name or m.map), m.res, tostring(m.kb), tostring(m.hk), tostring(m.honor), tostring(m.rp)))
    OMQ:Fire("BG_MATCH_SAVED", m)
    return m
end

function BG.Check()
    if not OMQ.db then return end
    local inside = BG.InBattleground()
    local cur = BG.Current()
    if inside then
        local key = BG.MapNow()
        if not cur or cur.map ~= key then BG.Start() end
    elseif cur then
        BG.Finish()
    end
end

----------------------------------------------------------------------
-- the numbers for the window
----------------------------------------------------------------------
-- the sums over all maps (or one)
function BG.Totals(guid, key)
    local b = BG.Book(guid)
    local t = {}
    for _, k in ipairs(SUMS) do t[k] = 0 end
    if not b then return t end
    for mk, s in pairs(b.tot) do
        if key == nil or mk == key then for _, k in ipairs(SUMS) do t[k] = t[k] + (s[k] or 0) end end
    end
    t.rate = t.n > 0 and t.w / t.n or nil
    t.kda = t.n > 0 and t.hk / math.max(1, t.deaths) or nil
    t.kbd = t.n > 0 and t.kb / math.max(1, t.deaths) or nil
    return t
end
-- one row per map, most games first
function BG.MapRows(guid)
    local b = BG.Book(guid)
    local rows = {}
    for key, s in pairs(b and b.tot or {}) do
        local r = { key = key, name = BG.MapName(key, s.name) }
        for _, k in ipairs(SUMS) do r[k] = s[k] or 0 end
        rows[#rows + 1] = r
    end
    table.sort(rows, function(a, c) if a.n ~= c.n then return a.n > c.n end return tostring(a.name) < tostring(c.name) end)
    return rows
end
-- the classes: killing blows on them and deaths by them
function BG.ClassRows(guid)
    local b = BG.Book(guid)
    local rows, max = {}, 0
    for _, c in ipairs(BG.CLASSES) do
        local k, d = b and b.kc[c] or 0, b and b.dc[c] or 0
        rows[#rows + 1] = { c = c, k = k, d = d }
        max = math.max(max, k, d)
    end
    return rows, max
end
-- players: field "k" (my killing blows on them) or "d" (they killed me), most first
function BG.TopPlayers(field, n, guid)
    local b = BG.Book(guid)
    local rows = {}
    for g, p in pairs(b and b.p or {}) do
        if (p[field] or 0) > 0 then rows[#rows + 1] = { g = g, n = p.n, c = p.c, x = p[field], k = p.k or 0, d = p.d or 0 } end
    end
    table.sort(rows, function(a, c) if a.x ~= c.x then return a.x > c.x end return tostring(a.n) < tostring(c.n) end)
    while n and #rows > n do table.remove(rows) end
    return rows
end
function BG.Nemesis(guid) return BG.TopPlayers("d", 1, guid)[1] end
-- the matches, newest first
function BG.Matches(guid)
    local b = BG.Book(guid)
    local out = {}
    for i = #(b and b.m or {}), 1, -1 do out[#out + 1] = b.m[i] end
    return out
end
-- the last results as "W"/"L" (oldest first)
function BG.Streak(n, guid)
    local b = BG.Book(guid)
    local out = {}
    local m = b and b.m or {}
    for i = math.max(1, #m - (n or 16) + 1), #m do out[#out + 1] = m[i].res end
    return out
end

-- the way to the next rank: points still needed, the own pace (else the guide values), games, this week's cap
function BG.Projection(r, guid)
    r = r or BG.Rank()
    if not r then return nil end
    local p = { need = math.max(0, r.threshold - r.earned), next = r.level + 1 }
    if r.level >= r.max then p.top = true; return p end
    local b = BG.Book(guid)
    local sum, games = 0, 0
    local m = b and b.m or {}
    for i = #m, math.max(1, #m - BG.PACE_GAMES + 1), -1 do
        if num(m[i].rp) then sum = sum + m[i].rp; games = games + 1 end
    end
    if games >= BG.PACE_MIN then
        p.pace = sum / games; p.own = true
    else
        local t = BG.Totals(guid)
        local rate = t.n >= BG.PACE_MIN and t.rate or 0.5
        p.pace = rate * BG.WIN_RP + (1 - rate) * BG.LOSS_RP
    end
    if p.pace > 0 then p.games = math.ceil(p.need / p.pace) end
    if r.capTotal then
        p.capLeft = math.max(0, r.capTotal - r.total)
        p.capLevel = r.capLevel
        if r.capLevel <= r.level then p.capped = true end
    end
    return p
end

----------------------------------------------------------------------
-- events
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PVP_MATCH_COMPLETE", "UPDATE_BATTLEFIELD_SCORE",
    "PARTY_KILL", "PLAYER_REGEN_ENABLED" }) do
    pcall(frame.RegisterEvent, frame, e)
end
frame:SetScript("OnEvent", function(_, event, a1, a2)
    if not OMQ.db then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        BG.Check()
    elseif event == "PVP_MATCH_COMPLETE" then
        BG.OnComplete()
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        local cur = BG.Current()
        if cur and cur.done then BG.ReadEnd() end
    elseif event == "PARTY_KILL" then
        BG.OnPartyKill(a1, a2)
    elseif event == "PLAYER_REGEN_ENABLED" then
        BG.OnCalm()
    end
end)
-- PvPCount names the newest attacker at my death
OMQ:On("PVP_DEATH", function(killer) if BG.Current() then BG.OnDeath(killer) end end)
