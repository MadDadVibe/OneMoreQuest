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
-- Extension (MadDadVibe 2026-12-30): the queue (GetBattlefieldStatus / GetBattlefieldTimeWaited, not secret): the wait
--   of every accepted invitation (m.wait, m.est = the game's guess, m.grp = group size when queued), invitations not
--   taken and queues left per queue name (b.qs); at the match end the whole scoreboard (name, class, faction are never
--   secret, numbers only after the match): the classes of my team and the enemy (m.team, m.foe, my team from the raid
--   roster when the board is not readable), healers in my team (more healing than damage, m.heals), every player met
--   (b.seen[name] = { c, w = with me, a = against me, ww = wins with me, t }), my objective stats (m.obj, the game's
--   own stat names); records per map (b.rec: most HK/KB/damage/healing in one game, fastest/slowest game) and the
--   win streak (b.streak, b.bestStreak).
-- Subzones (MadDadVibe 2026-12-30): the seconds spent in each subzone of the battleground (GetSubZoneText, the game's
--   own names, so German and English), counted every second while inside: cur.zones -> m.zones, b.zt[map] = sums.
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
BG.SEEN = 3000                -- players met kept per character (met once and oldest go first)
BG.QWAIT_MAX = 2 * 3600       -- a longer wait is no real queue (a reload, a broken clock)
BG.ZONE_TICK = 1              -- seconds between two subzone samples
BG.PEND = 300                 -- an accepted invitation belongs to a match that starts within this many seconds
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
-- the records of a saved match (per map) and the win streak
local function recordOf(b, m)
    if type(m) ~= "table" or m.map == nil then return end
    local r = b.rec[m.map] or {}
    b.rec[m.map] = r
    for _, k in ipairs({ "hk", "kb", "dmg", "heal" }) do
        if num(m[k]) and m[k] > (r[k] or 0) then r[k] = m[k]; r[k .. "T"] = m.t end
    end
    if not m.left and num(m.dur) and m.dur > 0 then
        if not r.fast or m.dur < r.fast then r.fast = m.dur end
        if not r.slow or m.dur > r.slow then r.slow = m.dur end
    end
    if m.res == "W" then
        b.streak = (b.streak or 0) + 1
        if b.streak > (b.bestStreak or 0) then b.bestStreak = b.streak end
    else b.streak = 0 end
end
BG._RecordOf = recordOf

function BG.Book(guid)
    guid = guid or myGuid()
    if not guid then return nil end
    OMQDB = OMQDB or {}
    OMQDB.bg = OMQDB.bg or {}
    local b = OMQDB.bg[guid]
    if type(b) ~= "table" then b = {}; OMQDB.bg[guid] = b end
    b.m = b.m or {}; b.tot = b.tot or {}; b.kc = b.kc or {}; b.dc = b.dc or {}; b.p = b.p or {}
    b.qs = b.qs or {}; b.seen = b.seen or {}; b.zt = b.zt or {}
    if not b.rec then   -- the records from the matches saved before they existed
        b.rec, b.streak, b.bestStreak = {}, 0, 0
        for _, m in ipairs(b.m) do recordOf(b, m) end
    end
    return b
end
local function learn()
    OMQDB = OMQDB or {}
    OMQDB.bgLearn = OMQDB.bgLearn or {}
    local l = OMQDB.bgLearn
    l.rep = l.rep or {}; l.marks = l.marks or {}; l.qmap = l.qmap or {}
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
    -- my objective stats (flags, bases): the game's names, the values once readable
    if type(s.stats) == "table" then
        for _, st in ipairs(s.stats) do
            if type(st) == "table" and str(st.name) and num(st.pvpStatValue) then
                out.obj = out.obj or {}
                out.obj[st.name] = st.pvpStatValue
            end
        end
    end
    return n > 0 and out or nil, n
end

-- the whole scoreboard at the end: every player but me by name { n, c = class, f = 1 my team / 0 enemy, h = 1 healer }
function BG.ReadBoard(cur)
    cur = cur or BG.Current()
    if not (cur and C_PvP and C_PvP.GetScoreInfo) then return nil end
    local n = call(GetNumBattlefieldScores)
    if not num(n) or n <= 0 then return nil end
    local mine = call(GetBattlefieldArenaFaction)
    if not num(mine) then mine = BG.Faction() == "Alliance" and 1 or 0 end
    local me, myName = myGuid(), call(UnitName, "player")
    local board, count, nums = {}, 0, 0
    for i = 1, math.min(n, 100) do
        local s = call(C_PvP.GetScoreInfo, i)
        if type(s) == "table" and str(s.name) then
            local isMe = (str(s.guid) and s.guid == me) or s.name == myName
            if not isMe then
                local e = { n = s.name, c = str(s.classToken) and s.classToken or nil, f = (num(s.faction) and s.faction == mine) and 1 or 0 }
                if num(s.healingDone) and num(s.damageDone) then e.h = s.healingDone > s.damageDone and 1 or 0; nums = nums + 1 end
                board[s.name] = e
                count = count + 1
            end
        end
    end
    if count == 0 then return nil end
    cur.board = board
    if not cur.boardNoted then cur.boardNoted = true; note(("board %d players, %d with numbers"):format(count, nums)) end
    return board
end

-- my team from the raid roster (while the match runs; the backup when the scoreboard is not readable)
function BG.ReadTeam(cur)
    cur = cur or BG.Current()
    if not cur then return nil end
    local n = call(GetNumGroupMembers)
    if not num(n) or n <= 0 then return nil end
    cur.team = cur.team or {}
    local me = myGuid()
    for i = 1, math.min(n, 40) do
        local u = "raid" .. i
        local g = call(UnitGUID, u)
        if isPlayerGuid(g) and g ~= me then
            local nm, realm = call(UnitName, u)
            local _, c = call(UnitClass, u)
            if str(nm) then
                if str(realm) then nm = nm .. "-" .. realm end
                cur.team[nm] = { n = nm, c = str(c) and c or nil }
            end
        end
    end
    return cur.team
end

-- the subzone I am in now: the game's name (localized), nil when there is none
function BG.SubZone()
    for _, fn in ipairs({ GetSubZoneText, GetMinimapZoneText }) do
        local z = call(fn)
        if str(z) then return z end
    end
    return nil
end
-- one sample: the seconds since the last one go to the subzone I was in
function BG.ZoneTick(now)
    local cur = BG.Current()
    if not cur then return nil end
    now = now or GetTime()
    local z = BG.SubZone()
    if cur.zAt and cur.zLast and now > cur.zAt then
        local dt = math.min(now - cur.zAt, 10)
        cur.zones = cur.zones or {}
        cur.zones[cur.zLast] = (cur.zones[cur.zLast] or 0) + dt
    end
    cur.zAt, cur.zLast = now, z
    return z
end
-- the subzones of a map (or of one match): { name, secs, part } most first
function BG.ZoneRows(t)
    local rows, all = {}, 0
    for name, secs in pairs(t or {}) do rows[#rows + 1] = { name = name, secs = secs }; all = all + secs end
    table.sort(rows, function(a, c) if a.secs ~= c.secs then return a.secs > c.secs end return a.name < c.name end)
    for _, r in ipairs(rows) do r.part = all > 0 and r.secs / all or 0 end
    return rows, all
end
function BG.MapZones(key, guid)
    local b = BG.Book(guid)
    return BG.ZoneRows(b and b.zt[key])
end

----------------------------------------------------------------------
-- the queue
----------------------------------------------------------------------
local queue = {}   -- [index] = { name, s = queued | confirm | active, t0, est, grp, wait }
BG._Queue = function() return queue end
function BG.QueueStats(name, guid)
    local b = BG.Book(guid)
    if not (b and str(name)) then return nil end
    local q = b.qs[name]
    if not q then q = { n = 0, sum = 0, est = 0, estN = 0, no = 0, gone = 0 }; b.qs[name] = q end
    return q
end
local function groupSize()
    if call(IsInGroup) then
        local n = call(GetNumGroupMembers)
        return (num(n) and n > 1) and n or 2
    end
    return 1
end
function BG.TakeQueue(cur, p)
    cur.q, cur.wait, cur.est, cur.grp = p.q, p.wait, p.est, p.grp
    if BG.pending == p then BG.pending = nil end
    if str(p.q) then learn().qmap[p.q] = cur.map end
end
-- an invitation taken: the wait counts for the queue and the match that starts now
function BG.QueueAccepted(st)
    local wait = st.wait
    if not num(wait) or wait < 0 or wait > BG.QWAIT_MAX then wait = nil end
    local p = { q = st.name, wait = wait, est = st.est, grp = st.grp, at = stamp() }
    local q = wait and BG.QueueStats(st.name)
    if q then
        q.n = q.n + 1; q.sum = q.sum + wait
        q.min = q.min and math.min(q.min, wait) or wait
        q.max = q.max and math.max(q.max, wait) or wait
        if num(st.est) and st.est > 0 then q.est = q.est + st.est; q.estN = q.estN + 1 end
    end
    local cur = BG.Current()
    if cur and cur.q == nil and stamp() - (cur.t or 0) <= BG.PEND then BG.TakeQueue(cur, p) else BG.pending = p end
    note(("queue %s waited %s s"):format(tostring(st.name), wait and math.floor(wait) or "?"))
    return p
end
function BG.OnQueueStatus()
    local max = call(GetMaxBattlefieldID)
    if not num(max) then max = MAX_BATTLEFIELD_QUEUES or 3 end
    local now = GetTime()
    for i = 1, math.min(max, 10) do
        local status, name = call(GetBattlefieldStatus, i)
        local st = queue[i]
        if not str(name) then name = st and st.name or nil end
        if status == "queued" and name then
            if not st or st.name ~= name or st.s ~= "queued" then
                local w = call(GetBattlefieldTimeWaited, i)
                st = { name = name, s = "queued", t0 = now - ((num(w) and w > 0) and w / 1000 or 0), grp = groupSize() }
                queue[i] = st
            end
            if not st.est then
                local e = call(GetBattlefieldEstimatedWaitTime, i)
                if num(e) and e > 0 then st.est = e / 1000 end
            end
        elseif status == "confirm" and name then
            if st and st.s == "queued" then st.s = "confirm"; st.wait = now - st.t0
            elseif not st then queue[i] = { name = name, s = "confirm", grp = groupSize() } end
        elseif status == "active" then
            if st and (st.s == "confirm" or st.s == "queued") then
                if st.s == "queued" then st.wait = now - st.t0 end
                st.s = "active"
                BG.QueueAccepted(st)
            end
        else
            if st and st.s == "confirm" then
                local q = BG.QueueStats(st.name); if q then q.no = q.no + 1 end
                note("invitation not taken " .. tostring(st.name))
            elseif st and st.s == "queued" then
                local q = BG.QueueStats(st.name); if q then q.gone = q.gone + 1 end
            end
            queue[i] = nil
        end
    end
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
    local p = BG.pending
    if p and stamp() - (p.at or 0) <= BG.PEND then BG.TakeQueue(cur, p) end
    BG.ReadTeam(cur)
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
    BG.ReadBoard(cur)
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

-- the classes of both teams and the healers of mine (scoreboard, else the raid roster for my team)
local function teamOf(cur, m)
    local team, foe, nt, nf, heals, healKnown = {}, {}, 0, 0, 0, false
    for _, e in pairs(cur.board or {}) do
        if e.f == 1 then
            if e.c then team[e.c] = (team[e.c] or 0) + 1; nt = nt + 1 end
            if e.h ~= nil then healKnown = true; heals = heals + e.h end
        elseif e.c then foe[e.c] = (foe[e.c] or 0) + 1; nf = nf + 1 end
    end
    if nt == 0 then
        for _, e in pairs(cur.team or {}) do if e.c then team[e.c] = (team[e.c] or 0) + 1; nt = nt + 1 end end
    end
    if nt > 0 then m.team = team end
    if nf > 0 then m.foe = foe end
    if healKnown then m.heals = heals end
end
BG._TeamOf = teamOf
-- every player of the match into the players met (with me / against me); the oldest seen once go first
function BG.Remember(b, m, cur)
    local src = cur.board
    if not (src and next(src)) then
        src = {}
        for nm, e in pairs(cur.team or {}) do src[nm] = { n = nm, c = e.c, f = 1 } end
    end
    local now = stamp()
    for key, e in pairs(src) do
        local p = b.seen[key]
        if not p then p = { w = 0, a = 0, ww = 0 }; b.seen[key] = p end
        p.c = e.c or p.c; p.t = now; p.m = m.map
        if e.f == 1 then
            p.w = p.w + 1
            if m.res == "W" then p.ww = p.ww + 1 end
        else p.a = p.a + 1 end
    end
    local all = {}
    for k, p in pairs(b.seen) do all[#all + 1] = { k = k, x = (p.w or 0) + (p.a or 0), t = p.t or 0 } end
    if #all > BG.SEEN then
        table.sort(all, function(a, c) if a.x ~= c.x then return a.x < c.x end return a.t < c.t end)
        for i = 1, #all - math.floor(BG.SEEN * 0.9) do b.seen[all[i].k] = nil end
    end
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
    -- the queue, both teams, the players met, my objectives, the records
    m.q, m.wait, m.est, m.grp = cur.q, cur.wait, cur.est, cur.grp
    if str(cur.q) then learn().qmap[cur.q] = m.map end
    m.obj = s.obj
    if cur.zAt then BG.ZoneTick() end
    if cur.zones and next(cur.zones) then
        m.zones = {}
        local zt = b.zt[m.map] or {}
        b.zt[m.map] = zt
        for z, secs in pairs(cur.zones) do
            local v = math.floor(secs + 0.5)
            if v > 0 then m.zones[z] = v; zt[z] = (zt[z] or 0) + v end
        end
    end
    teamOf(cur, m)
    BG.Remember(b, m, cur)
    recordOf(b, m)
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

-- the map key of a queue name: learned at the match start, else the known or seen map names
function BG.QueueMap(qname, guid)
    if not str(qname) then return nil end
    local k = learn().qmap[qname]
    if k ~= nil then return k end
    for key, m in pairs(BG.MAPS) do if m.name == qname then return key end end
    local b = BG.Book(guid)
    for _, m in ipairs(b and b.m or {}) do if m.name == qname then return m.map end end
    return nil
end
-- per map: queue (wait, shortest, longest, not taken), length (avg, fastest, slowest, won, lost), honor and rank points
-- per hour with the queue time; the last row is the total
function BG.TimeRows(guid)
    local b = BG.Book(guid)
    local by, order = {}, {}
    local function row(key, name)
        local r = by[key]
        if not r then
            r = { key = key, name = name, n = 0, dn = 0, dsum = 0, wn = 0, wsum = 0, ln = 0, lsum = 0, qn = 0, qsum = 0,
                  en = 0, esum = 0, eoff = 0, honor = 0, rp = 0, secs = 0, no = 0, gone = 0 }
            by[key] = r; order[#order + 1] = r
        end
        return r
    end
    local tot = row("__total", "Total")
    for _, m in ipairs(b and b.m or {}) do
        local r = row(m.map, BG.MapName(m.map, m.name))
        for _, x in ipairs({ r, tot }) do
            x.n = x.n + 1
            if not m.left and num(m.dur) and m.dur > 0 then
                x.dn = x.dn + 1; x.dsum = x.dsum + m.dur
                if not x.fast or m.dur < x.fast then x.fast = m.dur end
                if not x.slow or m.dur > x.slow then x.slow = m.dur end
                if m.res == "W" then x.wn = x.wn + 1; x.wsum = x.wsum + m.dur else x.ln = x.ln + 1; x.lsum = x.lsum + m.dur end
            end
            if num(m.wait) then
                x.qn = x.qn + 1; x.qsum = x.qsum + m.wait
                if not x.qmin or m.wait < x.qmin then x.qmin = m.wait end
                if not x.qmax or m.wait > x.qmax then x.qmax = m.wait end
                if num(m.est) and m.est > 0 then x.en = x.en + 1; x.esum = x.esum + m.est; x.eoff = x.eoff + math.abs(m.wait - m.est) end
            end
        end
    end
    -- honor / rank points per hour: game time plus the queue (a game without a known wait takes the map's average)
    for _, m in ipairs(b and b.m or {}) do
        local r = by[m.map]
        local wait = num(m.wait) and m.wait or (r.qn > 0 and r.qsum / r.qn or 0)
        local secs = (num(m.dur) and m.dur or 0) + wait
        for _, x in ipairs({ r, tot }) do
            x.secs = x.secs + secs
            x.honor = x.honor + (num(m.honor) and m.honor or 0)
            x.rp = x.rp + (num(m.rp) and m.rp or 0)
        end
    end
    -- the records kept past the saved matches, the invitations not taken / queues left
    for key, rec in pairs(b and b.rec or {}) do
        local r = by[key]
        if r then
            if rec.fast and (not r.fast or rec.fast < r.fast) then r.fast = rec.fast end
            if rec.slow and (not r.slow or rec.slow > r.slow) then r.slow = rec.slow end
            if r.fast and (not tot.fast or r.fast < tot.fast) then tot.fast = r.fast end
            if r.slow and (not tot.slow or r.slow > tot.slow) then tot.slow = r.slow end
        end
    end
    for qname, q in pairs(b and b.qs or {}) do
        local key = BG.QueueMap(qname, guid)
        local r = key ~= nil and by[key]
        for _, x in ipairs(r and { r, tot } or { tot }) do x.no = x.no + (q.no or 0); x.gone = x.gone + (q.gone or 0) end
    end
    for _, x in ipairs(order) do
        x.qavg = x.qn > 0 and x.qsum / x.qn or nil
        x.davg = x.dn > 0 and x.dsum / x.dn or nil
        x.wavg = x.wn > 0 and x.wsum / x.wn or nil
        x.lavg = x.ln > 0 and x.lsum / x.ln or nil
        x.hph = x.secs > 0 and x.honor * 3600 / x.secs or nil
        x.rph = x.secs > 0 and x.rp * 3600 / x.secs or nil
        x.eavg = x.en > 0 and x.eoff / x.en or nil
    end
    table.remove(order, 1)
    table.sort(order, function(a, c) if a.n ~= c.n then return a.n > c.n end return tostring(a.name) < tostring(c.name) end)
    return order, tot
end
-- the queue tooltip line of a queue name (nil without own numbers)
function BG.QueueLine(qname, guid)
    local b = BG.Book(guid)
    local q = b and b.qs[qname]
    local key = BG.QueueMap(qname, guid)
    local r
    if key ~= nil then for _, x in ipairs((BG.TimeRows(guid))) do if x.key == key then r = x end end end
    local parts = {}
    if q and q.n > 0 then parts[#parts + 1] = ("avg %d min queue (%dx)"):format(math.floor(q.sum / q.n / 60 + 0.5), q.n) end
    if r and r.davg then parts[#parts + 1] = ("avg %d min game"):format(math.floor(r.davg / 60 + 0.5)) end
    if r and r.n > 0 then
        local w = 0
        for _, m in ipairs(b.m) do if m.map == key and m.res == "W" then w = w + 1 end end
        parts[#parts + 1] = ("%d %% won"):format(math.floor(w * 100 / r.n + 0.5))
    end
    if #parts == 0 then return nil end
    return table.concat(parts, " · ")
end
-- the records in one game per map, most games first
function BG.RecordRows(guid)
    local b = BG.Book(guid)
    local rows = {}
    for key, rec in pairs(b and b.rec or {}) do
        local t = b.tot[key]
        rows[#rows + 1] = { key = key, name = BG.MapName(key, t and t.name), n = t and t.n or 0, hk = rec.hk, kb = rec.kb, dmg = rec.dmg, heal = rec.heal }
    end
    table.sort(rows, function(a, c) if a.n ~= c.n then return a.n > c.n end return tostring(a.name) < tostring(c.name) end)
    return rows, b and b.bestStreak or 0, b and b.streak or 0
end
-- my objectives per map: { name, stats = { { name, sum, n, best } } }
function BG.ObjectiveRows(guid)
    local b = BG.Book(guid)
    local by, rows = {}, {}
    for _, m in ipairs(b and b.m or {}) do
        if type(m.obj) == "table" then
            local r = by[m.map]
            if not r then r = { key = m.map, name = BG.MapName(m.map, m.name), stats = {}, idx = {}, n = 0 }; by[m.map] = r; rows[#rows + 1] = r end
            r.n = r.n + 1
            for name, v in pairs(m.obj) do
                local st = r.idx[name]
                if not st then st = { name = name, sum = 0, n = 0, best = 0 }; r.idx[name] = st; r.stats[#r.stats + 1] = st end
                st.sum = st.sum + v; st.n = st.n + 1
                if v > st.best then st.best = v end
            end
        end
    end
    for _, r in ipairs(rows) do table.sort(r.stats, function(a, c) return tostring(a.name) < tostring(c.name) end) end
    table.sort(rows, function(a, c) if a.n ~= c.n then return a.n > c.n end return tostring(a.name) < tostring(c.name) end)
    return rows
end
-- the classes per game in my team and the enemy's: { c, t = avg mine, f = avg enemy, tp = share of games with one }
function BG.TeamClassRows(guid)
    local b = BG.Book(guid)
    local tg, fg, ts, fs, th = 0, 0, {}, {}, {}
    for _, m in ipairs(b and b.m or {}) do
        if type(m.team) == "table" then
            tg = tg + 1
            for c, n in pairs(m.team) do ts[c] = (ts[c] or 0) + n; if n > 0 then th[c] = (th[c] or 0) + 1 end end
        end
        if type(m.foe) == "table" then
            fg = fg + 1
            for c, n in pairs(m.foe) do fs[c] = (fs[c] or 0) + n end
        end
    end
    local rows, max = {}, 0
    for _, c in ipairs(BG.CLASSES) do
        local r = { c = c, t = tg > 0 and (ts[c] or 0) / tg or 0, f = fg > 0 and (fs[c] or 0) / fg or 0, tp = tg > 0 and (th[c] or 0) / tg or nil }
        rows[#rows + 1] = r
        max = math.max(max, r.t, r.f)
    end
    return rows, max, tg, fg
end
BG.HEAL_BUCKETS = { { 0, 1, "0 - 1" }, { 2, 2, "2" }, { 3, 3, "3" }, { 4, 99, "4 +" } }
-- the win rate by the healers in my team
function BG.HealerRows(guid)
    local b = BG.Book(guid)
    local rows = {}
    for i, k in ipairs(BG.HEAL_BUCKETS) do rows[i] = { label = k[3], n = 0, w = 0 } end
    for _, m in ipairs(b and b.m or {}) do
        if num(m.heals) then
            for i, k in ipairs(BG.HEAL_BUCKETS) do
                if m.heals >= k[1] and m.heals <= k[2] then rows[i].n = rows[i].n + 1; if m.res == "W" then rows[i].w = rows[i].w + 1 end end
            end
        end
    end
    for _, r in ipairs(rows) do r.rate = r.n > 0 and r.w / r.n or nil end
    return rows
end
-- the win rate by the time of day, solo or in a group, and by the weekday
BG.DAY_PARTS = { { 6, 11, "Morning (6-12)" }, { 12, 17, "Afternoon (12-18)" }, { 18, 22, "Evening (18-23)" }, { 23, 29, "Night (23-6)" } }
BG.WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
function BG.WhenRows(guid)
    local b = BG.Book(guid)
    local rows = {}
    for i, p in ipairs(BG.DAY_PARTS) do rows[i] = { label = p[3], n = 0, w = 0 } end
    local solo, grp = { label = "Queued alone", n = 0, w = 0 }, { label = "Queued in a group", n = 0, w = 0 }
    rows[#rows + 1] = solo; rows[#rows + 1] = grp
    local days = {}
    for i = 1, 7 do days[i] = { label = BG.WEEKDAYS[i], n = 0, w = 0 } end
    local win = function(x, m) x.n = x.n + 1; if m.res == "W" then x.w = x.w + 1 end end
    for _, m in ipairs(b and b.m or {}) do
        local d = num(m.t) and date and date("*t", m.t)
        if type(d) == "table" and d.hour then
            local h = d.hour < 6 and d.hour + 24 or d.hour
            for i, p in ipairs(BG.DAY_PARTS) do if h >= p[1] and h <= p[2] then win(rows[i], m) end end
            if days[d.wday] then win(days[d.wday], m) end
        end
        if num(m.grp) then win(m.grp > 1 and grp or solo, m) end
    end
    for _, r in ipairs(rows) do r.rate = r.n > 0 and r.w / r.n or nil end
    for _, r in ipairs(days) do r.rate = r.n > 0 and r.w / r.n or nil end
    return rows, days
end
-- players met in more than one battleground, most first: { n, c, w, a, ww }; and how many players were met at all
function BG.Faces(n, guid)
    local b = BG.Book(guid)
    local rows, all = {}, 0
    for k, p in pairs(b and b.seen or {}) do
        all = all + 1
        local x = (p.w or 0) + (p.a or 0)
        if x >= 2 then rows[#rows + 1] = { n = k, c = p.c, w = p.w or 0, a = p.a or 0, ww = p.ww or 0, x = x, t = p.t or 0 } end
    end
    table.sort(rows, function(a, c) if a.x ~= c.x then return a.x > c.x end if a.t ~= c.t then return a.t > c.t end return a.n < c.n end)
    local faces = #rows
    while n and #rows > n do table.remove(rows) end
    return rows, faces, all
end

----------------------------------------------------------------------
-- events
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PVP_MATCH_COMPLETE", "UPDATE_BATTLEFIELD_SCORE",
    "PARTY_KILL", "PLAYER_REGEN_ENABLED", "UPDATE_BATTLEFIELD_STATUS", "GROUP_ROSTER_UPDATE" }) do
    pcall(frame.RegisterEvent, frame, e)
end
-- the subzone clock: one sample a second while a match runs
C_Timer.NewTicker(BG.ZONE_TICK, function() if OMQ.db and BG.Current() and BG.InBattleground() then BG.ZoneTick() end end)
frame:SetScript("OnEvent", function(_, event, a1, a2)
    if not OMQ.db then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        BG.Check()
        if event == "PLAYER_ENTERING_WORLD" then BG.OnQueueStatus() end
    elseif event == "PVP_MATCH_COMPLETE" then
        BG.OnComplete()
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        local cur = BG.Current()
        if cur and cur.done then BG.ReadEnd() end
    elseif event == "PARTY_KILL" then
        BG.OnPartyKill(a1, a2)
    elseif event == "PLAYER_REGEN_ENABLED" then
        BG.OnCalm()
    elseif event == "UPDATE_BATTLEFIELD_STATUS" then
        BG.OnQueueStatus()
    elseif event == "GROUP_ROSTER_UPDATE" then
        if BG.Current() then BG.ReadTeam() end
    end
end)
-- PvPCount names the newest attacker at my death
OMQ:On("PVP_DEATH", function(killer) if BG.Current() then BG.OnDeath(killer) end end)
