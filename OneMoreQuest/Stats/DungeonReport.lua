-- One More Quest: End-of-Dungeon Report, the numbers (decision 828)
-- While I am in a 5-player dungeon (the visit of Stats/DungeonWin.lua) OMQ collects numbers about EVERY member of the
-- group, also players without the addon:
--   * the game's damage meter (C_DamageMeter): damage, healing, absorbs, interrupts, dispels, damage taken, avoidable
--     damage taken, deaths, and the spells of each damage dealer. It is secret only while I am in combat, so every
--     finished fight is read after the fight (again for 30 s, it may still grow) and kept here: a reset of the meter
--     loses nothing. Fights inside an encounter are boss fights.
--   * the group units: deaths (dead -> alive changes, in case the meter gives none) and who was in combat first
--     when the group was not fighting (the puller).
-- Dads add what only their own client knows (message ES): coins looted, yards walked, jumps.
-- When the last boss is dead (the visit is done) the report waits 10 s, until nobody is in combat and everybody is
-- alive (at most 60 s more), builds one title per player (each title once, the best score first) and fires
-- DUNGEON_REPORT; UI/DungeonReport.lua shows it full screen. The dad with the lowest GUID sends his whole report
-- (EH + ET, decision 829), so every dad sees the same titles and numbers; without it after 8 s each shows his own.
-- Loot (decision 852): blue and better items won by each player (loot chat + EL from every dad) and dropped in the run
-- (group rolls, my loot windows, every item won); titles are picked at random among those a player earned.
-- Saved: OMQDB.dreport = { cur = { [guid] = run }, last = { [guid] = report }, diag = { counters } }
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local R = {}
OMQ.DungeonReport = R

R.DELAY = 10            -- seconds after the last boss
R.WAIT_ALIVE = 60       -- longest wait for dead members to be back on their feet
R.RECOUNT = 30          -- a fight is read again for this long after its first reading
R.PULL_TICK = 0.2

local function call(f, ...)
    if not f then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function num(v) return type(v) == "number" and plain(v) and v == v end
local function str(v) return type(v) == "string" and plain(v) and v ~= "" end

-- the damage meter types (names of Enum.DamageMeterType, numbers of the Forever API as fallback)
R.TYPES = {
    { "dmg", "DamageDone", 0 }, { "heal", "HealingDone", 2 }, { "absorb", "Absorbs", 4 },
    { "kick", "Interrupts", 5 }, { "dispel", "Dispels", 6 }, { "taken", "DamageTaken", 7 },
    { "avoid", "AvoidableDamageTaken", 8 }, { "deaths", "Deaths", 9 },
}
local function typeId(t)
    local e = Enum and Enum.DamageMeterType
    return (e and num(e[t[2]]) and e[t[2]]) or t[3]
end

function R.On() return not (OMQ.db and OMQ.db.options and OMQ.db.options.dungeonReport == false) end

function R.Saved()
    if not OMQDB then return nil end
    local s = OMQDB.dreport
    if type(s) ~= "table" then s = {}; OMQDB.dreport = s end
    s.cur = s.cur or {}
    s.last = s.last or {}
    s.diag = s.diag or {}
    s.arch = s.arch or {}
    return s
end

local function me()
    local g = call(UnitGUID, "player")
    return plain(g) and g or nil
end

local function diag(k, n)
    local s = R.Saved()
    if s then s.diag[k] = (s.diag[k] or 0) + (n or 1) end
end

----------------------------------------------------------------------
-- The group
----------------------------------------------------------------------
R.UNITS = { "player", "party1", "party2", "party3", "party4" }
R.MAX_RAID = 40

-- the unit tokens of the group now: in a raid raid1..raidN (decision 867), else me and party1-4
function R.UnitList()
    if IsInRaid and call(IsInRaid) then
        local n = call(GetNumGroupMembers)
        n = num(n) and math.min(n, R.MAX_RAID) or 0
        local out = {}
        for i = 1, n do out[i] = "raid" .. i end
        if n > 0 then return out end
    end
    return R.UNITS
end

-- the raid group (1-8) of a raid unit, nil outside a raid
function R.Subgroup(u)
    local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
    if not (i and GetRaidRosterInfo) then return nil end
    local sg = select(3, call(GetRaidRosterInfo, i))
    return num(sg) and sg or nil
end

-- guid -> unit of everybody in the group now
function R.Units()
    local out = {}
    for _, u in ipairs(R.UnitList()) do
        if u == "player" or call(UnitExists, u) then
            local g = call(UnitGUID, u)
            if str(g) then out[g] = u end
        end
    end
    return out
end

-- fix 870: also without the " (*)" the game puts after players of another realm, and without spaces
local function shortName(n)
    if not str(n) then return nil end
    return n:match("^[^%-%s%(]+") or n
end

----------------------------------------------------------------------
-- The run (one per dungeon visit)
----------------------------------------------------------------------
local function run()
    local s, g = R.Saved(), me()
    return s and g and s.cur[g] or nil
end
R.Run = run

local function listFights()
    if not (C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions) then return {} end
    local list = call(C_DamageMeter.GetAvailableCombatSessions)
    return type(list) == "table" and list or {}
end
local function fightId(f)
    local id = type(f) == "table" and (f.sessionID or f.id) or f
    return num(id) and id or nil
end

-- the boss kill statistics (statistics tab, "boss" categories): id -> count (decision 831)
function R.StatSnap()
    local list = OMQ.Tally and OMQ.Tally._BossStats and OMQ.Tally._BossStats()
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, e in ipairs(list) do
        if num(e.id) then out[e.id] = { v = num(e.v) and e.v or 0, nm = e.name } end
    end
    return out
end

-- a known boss of this dungeon that is not its final boss (its statistic never means "clear")
local function minorBoss(key, name)
    local W = OMQ.DungeonWin
    if not (W and key and str(name)) then return false end
    local low = name:lower()
    for _, b in ipairs((W.Bosses(key))) do
        local bn = W.Name and W.Name(b.npc)
        if not W.IsFinal(key, b.npc) and str(bn) and low:find(bn:lower(), 1, true) then return true end
    end
    return false
end

-- compare the statistics with the snapshot of the run start: a boss kill count that went up while I am in
-- this dungeon is the end boss (Forever counts the dungeon bosses there) -> the dungeon is clear
function R.CheckStats(r)
    r = r or run()
    -- decision 867: in a raid every boss has its own statistic; the end boss comes from its encounter
    if not (r and r.st0) or r.clear or r.raid then return false end
    local now = R.StatSnap()
    if not now then return false end
    for id, e in pairs(now) do
        local was = r.st0[id]
        if was and e.v > was.v and not minorBoss(r.key, e.nm) then
            r.clear, r.clearBy = true, e.nm
            diag("stat clear")
            return true
        end
        if not was then r.st0[id] = { v = e.v, nm = e.nm } end
    end
    return false
end

local function newRun(v)
    local s, g = R.Saved(), me()
    if not (s and g) then return nil end
    local r = { vt = v.t, id = v.id, key = v.key, nm = v.nm, m = {}, f = {}, known = {}, pulls = {}, fights = 0,
        dp = {}, dad = {}, jumps = 0, wipes = 0, raid = v.raid or nil }
    -- fights that were there before the dungeon never count
    for _, f in ipairs(listFights()) do local id = fightId(f); if id then r.known[id] = true end end
    local M = OMQ.Measure and OMQ.Measure:Session()
    r.y0 = M and num(M.yards) and M.yards or 0
    r.enc, r.st0 = {}, R.StatSnap()
    s.cur[g] = r
    return r
end

----------------------------------------------------------------------
-- Raids (decision 867): bosses from the encounters, the end boss by encounter id or name (Data/Raids.lua)
----------------------------------------------------------------------
function R.RaidInfo(inst) return OMQ.Raids and OMQ.Raids[inst] or nil end

function R.IsRaidFinal(inst, encId, name)
    local x = R.RaidInfo(inst)
    if not x then return false end
    if num(encId) and encId == x.final then return true end
    if str(name) then
        local low = name:lower()
        for _, n in ipairs(x.names or {}) do if low:find(n, 1, true) then return true end end
    end
    return false
end

-- bosses down and bosses of a raid run (all = 0: unknown raid, down = the won encounters)
function R.RaidBosses(r)
    local x = R.RaidInfo(r.id)
    local won = 0
    for _ in pairs(r.enc or {}) do won = won + 1 end
    if not x then return won, 0 end
    local known, down, all = {}, 0, 0
    for _, e in ipairs(x.enc) do
        known[e] = true
        if not (x.opt and x.opt[e]) then all = all + 1 end
        if r.enc and r.enc[e] then down = down + 1 end
    end
    -- other encounter ids on this server: count what was won, the end boss by its name
    if down == 0 and won > 0 then down = won end
    return down, math.max(all, down)
end

-- the run of the visit I am in now (a new visit = a new run)
function R.Current(create)
    local W = OMQ.DungeonWin
    local v = W and W.Inside()
    if not v then return nil end
    local r = run()
    if r and r.vt == v.t and r.id == v.id then
        r.key, r.nm = v.key or r.key, v.nm or r.nm
        r.leftSaved = nil
        return r, v
    end
    if not create then return nil end
    return newRun(v), v
end

-- everybody seen in the group during the run
function R.Roster(r)
    r = r or R.Current(true)
    if not r then return end
    for g, u in pairs(R.Units()) do
        local m = r.m[g] or {}
        local n = call(UnitName, u)
        if str(n) then m.n = n end
        local _, c = call(UnitClass, u)
        if str(c) then m.c = c end
        local role = call(UnitGroupRolesAssigned, u)
        if str(role) and role ~= "NONE" then m.r = role end
        local lvl = call(UnitLevel, u)
        if num(lvl) and lvl > 0 then m.l = lvl end
        m.sg = R.Subgroup(u) or m.sg
        r.m[g] = m
    end
end

-- the member of a damage meter source: its GUID, else me, else a member of the same name
local function sourceGuid(r, src)
    local g = src.sourceGUID or src.GUID or src.guid
    if str(g) then return g end
    if plain(src.isLocalPlayer) and src.isLocalPlayer then return me() end
    local n = shortName(src.name)
    if n then
        for mg, m in pairs(r.m) do if shortName(m.n) == n then return mg end end
    end
    diag("secretSource")
    return nil
end

local function readType(r, id, t, fight)
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromID, id, typeId(t))
    if not ok or type(session) ~= "table" or type(session.combatSources) ~= "table" then diag("unreadable"); return false end
    local v, ps = {}, {}
    for _, src in ipairs(session.combatSources) do
        if type(src) == "table" then
            local g = sourceGuid(r, src)
            local a = src.totalAmount
            if g and r.m[g] then
                if num(a) then v[g] = a else diag("secretAmount") end
                -- the game's own DPS / HPS of the fight (decision 835)
                if num(src.amountPerSecond) then ps[g] = src.amountPerSecond end
            end
        end
    end
    fight.v[t[1]] = v
    if t[1] == "dmg" or t[1] == "heal" then fight.ps = fight.ps or {}; fight.ps[t[1]] = ps end
    -- the length of the fight (decision 835: DPS and HPS over the time in combat)
    if num(session.durationSeconds) and session.durationSeconds > 0 then fight.d = session.durationSeconds end
    return true
end

-- the spells of one damage dealer in one fight: { [spellID] = amount }, overkill
local function readSpells(id, g)
    if not C_DamageMeter.GetCombatSessionSourceFromID then return nil end
    local ok, src = pcall(C_DamageMeter.GetCombatSessionSourceFromID, id, typeId(R.TYPES[1]), g)
    if not ok or type(src) ~= "table" or type(src.combatSpells) ~= "table" then return nil end
    local out, over = {}, 0
    for _, sp in ipairs(src.combatSpells) do
        if type(sp) == "table" and num(sp.spellID) and num(sp.totalAmount) then
            out[sp.spellID] = (out[sp.spellID] or 0) + sp.totalAmount
            if num(sp.overkillAmount) then over = over + sp.overkillAmount end
        end
    end
    return out, over
end

-- read every finished fight of the run (never in combat: then the meter is secret)
function R.ReadFights()
    local r = R.Current(true)
    if not (r and C_DamageMeter and C_DamageMeter.GetCombatSessionFromID) then return 0 end
    if call(UnitAffectingCombat, "player") or call(InCombatLockdown) then return 0 end
    R.Roster(r)
    local now, n = time(), 0
    for _, f in ipairs(listFights()) do
        local id = fightId(f)
        if id and not r.known[id] then
            local fight = r.f[id]
            local listD = type(f) == "table" and num(f.durationSeconds) and f.durationSeconds > 0 and f.durationSeconds or nil
            if not (fight and fight.at and now - fight.at > R.RECOUNT) then
                fight = fight or { v = {} }
                fight.v = fight.v or {}
                local any = false
                for _, t in ipairs(R.TYPES) do if readType(r, id, t, fight) then any = true end end
                if any then
                    fight.sp, fight.ok = {}, {}
                    for g in pairs(fight.v.dmg or {}) do
                        local sp, over = readSpells(id, g)
                        if sp then fight.sp[g] = sp; fight.ok[g] = over end
                    end
                    fight.at = fight.at or now
                    if listD then fight.d = listD end
                    -- the meter names an encounter "(!) <boss>" (decision 837)
                    local nm = type(f) == "table" and f.name
                    if str(nm) then
                        fight.nm = nm
                        if nm:sub(1, 3) == "(!)" then fight.b = true; fight.enc = fight.enc or strtrim and strtrim(nm:sub(4)) or nm:sub(5) end
                    end
                    r.f[id] = fight
                    n = n + 1
                end
            end
        end
    end
    if n > 0 then diag("read", n) end
    return n
end

----------------------------------------------------------------------
-- Encounters, deaths, pulls, jumps
----------------------------------------------------------------------
local encBefore
local encAt
function R.OnEncounterStart()
    encAt = GetTime()
    encBefore = {}
    for _, f in ipairs(listFights()) do local id = fightId(f); if id then encBefore[id] = true end end
end

function R.OnEncounterEnd(...)
    local _, name, _, _, success = ...
    local r = R.Current(true)
    if not r then return end
    if num(success) and success == 0 then r.wipes = (r.wipes or 0) + 1 end
    local encDur = encAt and math.max(0, GetTime() - encAt) or nil
    if encAt then r.bt = (r.bt or 0) + encDur; encAt = nil end
    if num(success) and success == 1 then
        r.enc = r.enc or {}
        local id = select(1, ...)
        r.enc[(num(id) and id) or (str(name) and name) or (#r.enc + 1)] = str(name) and name or true
        -- decision 867: the end boss of a raid ends the run
        if r.raid and R.IsRaidFinal(r.id, id, name) then r.clear, r.clearBy = true, str(name) and name or tostring(id) end
        for _, d in ipairs({ 3, 10 }) do
            C_Timer.After(d, function()
                local ok, err = pcall(R.CheckStats, r)
                if not ok then OMQ:Error("dungeonreport", err) end
            end)
        end
    end
    for _, f in ipairs(listFights()) do
        local id = fightId(f)
        if id and not r.known[id] and not (encBefore and encBefore[id]) then
            r.f[id] = r.f[id] or { v = {} }
            r.f[id].b = true
            if str(name) then r.f[id].enc = name end
        end
    end
    if num(success) and success == 1 then R.RecordStart(r, select(1, ...), name, encBefore, encDur) end
    encBefore = nil
end

----------------------------------------------------------------------
-- DPS record per boss (decision 889): after a won boss fight (dungeon or raid) my DPS of that fight is compared with
-- my best one on this boss (per character, key = encounter id, the same on German and English clients). A new best
-- prints one chat line; the first kill of a boss only sets the record. The fight is read after combat (the meter is
-- secret in combat), at the earliest R.REC_WAIT seconds after the kill, again every R.REC_WAIT s up to R.REC_GIVEUP s.
-- Saved: OMQDB.dreport.rec = { [my guid] = { [key] = { v = dps, nm = boss name, t = time } } }
----------------------------------------------------------------------
R.REC_WAIT, R.REC_GIVEUP = 5, 60
R.recPend = {}

function R.RecOn() return not (OMQ.db and OMQ.db.options and OMQ.db.options.dpsRecord == false) end

function R.RecordStart(r, encId, name, before, dur)
    if not R.RecOn() then return end
    local key = (num(encId) and ("e" .. encId)) or (str(name) and ("n" .. name:lower())) or nil
    if not key then return end
    local ids, b = {}, {}
    for id in pairs(before or {}) do b[id] = true end
    for _, f in ipairs(listFights()) do
        local id = fightId(f)
        if id and not r.known[id] and not b[id] then ids[id] = true end
    end
    R.recPend[#R.recPend + 1] = { r = r, key = key, nm = str(name) and name or "?", ids = ids, at = GetTime(), dur = dur }
end

-- my DPS of the boss fight: the game's per second weighted by the fight length; without a length amount / the
-- encounter's length; nil while the fight is not readable yet
function R.BossDps(p)
    local g, r = me(), p.r
    if not (g and r and r.f) then return nil end
    local list = {}
    for id in pairs(p.ids) do if r.f[id] then list[#list + 1] = r.f[id] end end
    -- the meter's fight began before ENCOUNTER_START: the newest boss fight of that name
    if #list == 0 then
        local best
        for id, fight in pairs(r.f) do
            if fight.b and fight.enc and p.nm and fight.enc:lower() == p.nm:lower() and (not best or id > best) then best = id end
        end
        if best then list[1] = r.f[best] end
    end
    local sum, len, amount, read = 0, 0, 0, false
    for _, fight in ipairs(list) do
        local v = fight.v and fight.v.dmg
        if v and (next(v) or (fight.v.heal and next(fight.v.heal))) then
            read = true
            local a = v[g] or 0
            local ps = fight.ps and fight.ps.dmg and fight.ps.dmg[g]
            local d = num(fight.d) and fight.d > 0 and fight.d or nil
            amount = amount + a
            if d then sum = sum + ((num(ps) and ps) or a / d) * d; len = len + d end
        end
    end
    if not read then return nil end
    if len > 0 then return math.floor(sum / len + 0.5) end
    if num(p.dur) and p.dur > 0 then return math.floor(amount / p.dur + 0.5) end
    return nil
end

R.GREEN, R.RED = "|cff00ff00", "|cffff2020"
function R.RecordText(nm, new, old)
    return string.format("New DPS Rekord for [%s]: %s%d DPS|r - Old record was %s%d|r", nm, R.GREEN, new, R.RED, old)
end

-- compare with the saved best: true when it is a new record (a chat line), false otherwise
function R.Record(key, nm, dps)
    local s, g = R.Saved(), me()
    if not (s and g and num(dps) and dps > 0) then return false end
    s.rec = s.rec or {}
    local mine = s.rec[g] or {}
    s.rec[g] = mine
    local old = mine[key]
    if not old then
        mine[key] = { v = dps, nm = nm, t = time() }
        diag("rec first")
        return false
    end
    old.nm = nm or old.nm
    if dps <= (old.v or 0) then return false end
    print(R.RecordText(nm or old.nm or "?", dps, old.v or 0))
    old.v, old.t = dps, time()
    diag("rec new")
    return true
end

function R.RecordCheck()
    if #R.recPend == 0 then return end
    if call(UnitAffectingCombat, "player") or call(InCombatLockdown) then return end
    local now = GetTime()
    for i = #R.recPend, 1, -1 do
        local p = R.recPend[i]
        if now - p.at >= R.REC_WAIT and now >= (p.next or 0) then
            p.next = now + R.REC_WAIT
            R.ReadFights()
            R.RefreshList(p.r)
            local dps = R.BossDps(p)
            if dps then
                table.remove(R.recPend, i)
                R.Record(p.key, p.nm, dps)
            elseif now - p.at >= R.REC_GIVEUP then
                table.remove(R.recPend, i)
                diag("rec unreadable")
            end
        end
    end
end

-- my records, best first (/omq report records)
function R.Records()
    local s, g = R.Saved(), me()
    local out = {}
    for _, x in pairs(s and g and s.rec and s.rec[g] or {}) do out[#out + 1] = x end
    table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return (a.nm or "") < (b.nm or "") end)
    return out
end

local wasDead, groupFighting = {}, false
function R.Watch()
    local r = R.Current(true)
    if not r then groupFighting = false; return end
    local units = R.Units()
    local fighting = {}
    for g, u in pairs(units) do
        local dead = call(UnitIsDeadOrGhost, u)
        if plain(dead) then
            if dead and not wasDead[g] then r.dp[g] = (r.dp[g] or 0) + 1 end
            wasDead[g] = dead and true or nil
        end
        local c = call(UnitAffectingCombat, u)
        if plain(c) and c and not (plain(dead) and dead) then fighting[#fighting + 1] = g end
    end
    if #fighting > 0 and not groupFighting then
        r.fights = (r.fights or 0) + 1
        if #fighting == 1 then r.pulls[fighting[1]] = (r.pulls[fighting[1]] or 0) + 1 end
    end
    groupFighting = #fighting > 0
    -- my own clock of the time in combat (decision 836: the meter may give no fight length)
    if groupFighting then r.ct = (r.ct or 0) + R.PULL_TICK end
end

function R.OnJump()
    local r = R.Current(false)
    if r then r.jumps = (r.jumps or 0) + 1 end
end

----------------------------------------------------------------------
-- Dad numbers (message ES): instance id, guid, coins, yards, jumps
----------------------------------------------------------------------
function R.MyDadStats(r, v)
    local M = OMQ.Measure and OMQ.Measure:Session()
    local y = M and num(M.yards) and math.max(0, M.yards - (r.y0 or 0)) or 0
    return { gold = v and v.gold or 0, yards = math.floor(y), jumps = r.jumps or 0 }
end

function R.SendDadStats(r, v)
    local g = me()
    if not (g and OMQ.ReportChannel and OMQ:ReportChannel()) then return end
    local d = R.MyDadStats(r, v)
    OMQ:SendReport("ES", r.id, g, d.gold, d.yards, d.jumps)
end

OMQ:RegisterMessage("ES", function(f)
    local r = R.Current(false) or run()
    local inst, g = tonumber(f[1]), f[2]
    if not (r and inst == r.id and str(g)) then return end
    r.dad[g] = { gold = tonumber(f[3]) or 0, yards = tonumber(f[4]) or 0, jumps = tonumber(f[5]) or 0 }
end)

----------------------------------------------------------------------
-- Loot (decision 852): only blue and better items count.
--   won:     the loot chat ("Bob receives loot: [x]", "You receive loot: [x]") and every dad's own items (message EL),
--            per player and item the higher of both counts (a dad's item comes in both ways)
--   dropped: per item the most of the group rolls, my loot windows and the items won (an item in a loot window
--            that is then rolled for counts once)
----------------------------------------------------------------------
R.MIN_QUALITY = 3
R.MAX_ITEMS, R.MAX_DROPS = 20, 60
R.QCOLOR = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5, e6cc80 = 6 }

function R.Cap(list, n)
    local out = {}
    for i, v in ipairs(list or {}) do if i > n then break end out[i] = v end
    return out
end
function R.Ids(text)
    local out = {}
    if type(text) ~= "string" then return out end
    for id in text:gmatch("%d+") do out[#out + 1] = tonumber(id) end
    return out
end

-- item id and quality of a link (quality from the colour: "|cnIQ4:" of the new links, "|cffa335ee" of the old ones,
-- else from the item data)
function R.ItemOf(link)
    if not str(link) then return nil end
    local id = tonumber(link:match("|Hitem:(%d+)") or link:match("^item:(%d+)"))
    if not id then return nil end
    local q = tonumber(link:match("|cnIQ(%d+)"))
    if not q then
        local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
        q = hex and R.QCOLOR[hex:lower()]
    end
    if not q then
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local x = get and select(3, pcall(get, link))
        if num(x) then q = x end
    end
    return id, q
end
local function blue(link)
    local id, q = R.ItemOf(link)
    if id and num(q) and q >= R.MIN_QUALITY then return id end
    return nil
end

local function toPattern(fmt)
    if not str(fmt) then return nil end
    local p = fmt:gsub("%%%d?%$?s", "\001"):gsub("%%%d?%$?d", "\002")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    return "^" .. p
end
local lootPats
local function lootPatterns()
    if lootPats then return lootPats end
    local function list(...)
        local out = {}
        for i = 1, select("#", ...) do local p = toPattern((select(i, ...))); if p then out[#out + 1] = p end end
        return out
    end
    lootPats = { self = list(LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF), other = list(LOOT_ITEM_MULTIPLE, LOOT_ITEM) }
    return lootPats
end

function R._resetPats() lootPats = nil end

-- a name in a chat line without colour, player link and brackets (fix 855: most loot lines of others had none of
-- the group's names)
function R.CleanName(name)
    if not str(name) then return name end
    local n = name:match("|Hplayer:([^|:]+)") or name
    n = n:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    n = n:gsub("^%s*%[", ""):gsub("%]%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return n
end

-- the member GUID of a looter: the GUID the event gives (fix 870), else the name the event gives, else the name in the line
local function looter(r, name, sender, guid)
    local units = R.Units()
    if str(guid) and guid:find("^Player%-") and ((r and r.m and r.m[guid]) or units[guid]) then return guid end
    for i = 1, 2 do
        local raw = (i == 1) and sender or name
        local n = str(raw) and shortName(R.CleanName(raw))
        if n then
            for g, m in pairs(r and r.m or {}) do if shortName(m.n) == n then return g end end
            for g, u in pairs(units) do if shortName(call(UnitName, u)) == n then return g end end
        end
    end
    return nil
end

-- one loot chat line -> the GUID of who got it (nil: not in the run), the item link; nil when it is no loot line.
-- sender and guid: the looter's name and GUID the CHAT_MSG_LOOT event gives (arguments 2 and 12), when plain
function R.ParseLoot(msg, r, sender, guid)
    if not str(msg) then return nil end
    local P = lootPatterns()
    for _, p in ipairs(P.self) do
        local a, b = msg:match(p)
        local link = (a and a:find("|Hitem:", 1, true) and a) or (b and b:find("|Hitem:", 1, true) and b)
        if link then return me(), link end
    end
    for _, p in ipairs(P.other) do
        local a, b = msg:match(p)
        if a and b then
            local name, link
            if a:find("|Hitem:", 1, true) then link, name = a, b else name, link = a, b end   -- German puts the name first too
            if link:find("|Hitem:", 1, true) then return looter(r, name, sender, guid), link end
        end
    end
    return nil
end

local function addWon(r, g, id, how)
    r.won = r.won or {}
    local w = r.won[g] or { c = {}, s = {} }
    r.won[g] = w
    w[how][id] = (w[how][id] or 0) + 1
end

function R.OnLootMsg(msg, sender, guid)
    local r = R.Current(false)
    if not r then return end
    if not str(msg) then diag("loot.secret"); return end
    local g, link = R.ParseLoot(msg, r, str(sender) and sender or nil, str(guid) and guid or nil)
    local id = link and blue(link)
    if not id then return end
    diag("loot.chat")
    if not g then
        diag("loot.who")
        -- fix 870: the last unmatched lines, to see their form in the SavedVariables
        local s = R.Saved()
        if s then
            s.lootMiss = s.lootMiss or {}
            table.insert(s.lootMiss, 1, (msg:gsub("|", "||")) .. " / " .. tostring(str(sender) and sender or "-") .. " / " .. tostring(str(guid) and guid or "-"))
            while #s.lootMiss > 5 do table.remove(s.lootMiss) end
        end
        return
    end
    addWon(r, g, id, "c")
    if g == me() and OMQ.GetChannel and OMQ:GetChannel() then OMQ:Send("EL", r.id, g, id) end
    R.LootChanged(r)
end

-- a dad's own item (EL): instance id, his GUID, item id
OMQ:RegisterMessage("EL", function(f)
    local r = R.Current(false) or run()
    local inst, g, id = tonumber(f[1]), f[2], tonumber(f[3])
    if not (r and inst == r.id and str(g) and id) or g == me() then return end
    diag("loot.sync")
    addWon(r, g, id, "s")
    R.LootChanged(r)
end)

-- a group roll starts: the item dropped
function R.OnRoll(rollID)
    local r = R.Current(false)
    if not (r and num(rollID)) then return end
    local id = blue(call(GetLootRollItemLink, rollID))
    if not id then return end
    diag("loot.roll")
    r.dropR = r.dropR or {}
    r.dropR["r" .. rollID] = id
    R.LootChanged(r)
end

-- my loot window: every blue item in it, per corpse (GetLootSourceInfo) once
function R.OnLootOpened()
    local r = R.Current(false)
    if not (r and GetNumLootItems and GetLootSlotLink) then return end
    local n = call(GetNumLootItems)
    if not num(n) then return end
    for i = 1, n do
        local id = blue(call(GetLootSlotLink, i))
        if id then
            local src = GetLootSourceInfo and call(GetLootSourceInfo, i)
            r.dropW = r.dropW or {}
            r.dropW[(str(src) and src or ("slot" .. i)) .. ":" .. id] = id
            diag("loot.window")
        end
    end
    R.LootChanged(r)
end

-- fix 855: the loot of the last boss is rolled after the report is up: items won and dropped later go into the saved
-- report of the run (and the screen) as long as I am in the dungeon
function R.LootChanged(r)
    if not r then return false end
    local s, g = R.Saved(), me()
    if not (s and g) then return false end
    local items, drops = R.Loot(r)
    local changed
    for _, x in ipairs(s.arch) do
        if x.me == g and x.vt == r.vt and x.id == r.id then
            for _, p in ipairs(x.p or {}) do
                local l = items[p.g]
                if l and #l > #(p.items or {}) then
                    p.items = R.Cap(l, R.MAX_ITEMS)
                    if type(p.m) == "table" then p.m[12] = #l end
                    changed = x
                end
            end
            if #drops > #(x.drops or {}) then x.drops = R.Cap(drops, R.MAX_DROPS); changed = x end
        end
    end
    if changed then OMQ:Fire("DUNGEON_REPORT_UPDATED", changed) end
    return changed ~= nil
end

-- won items per player { [g] = { ids } } and the dropped items { ids }
function R.Loot(r)
    local items, wonN = {}, {}
    for g, w in pairs(r and r.won or {}) do
        local all, ids = {}, {}
        for id in pairs(w.c or {}) do all[id] = true end
        for id in pairs(w.s or {}) do all[id] = true end
        for id in pairs(all) do
            local n = math.max((w.c or {})[id] or 0, (w.s or {})[id] or 0)
            for _ = 1, n do ids[#ids + 1] = id end
            wonN[id] = (wonN[id] or 0) + n
        end
        table.sort(ids)
        items[g] = ids
    end
    local rollN, winN, all = {}, {}, {}
    for _, id in pairs(r and r.dropR or {}) do rollN[id] = (rollN[id] or 0) + 1; all[id] = true end
    for _, id in pairs(r and r.dropW or {}) do winN[id] = (winN[id] or 0) + 1; all[id] = true end
    for id in pairs(wonN) do all[id] = true end
    local drops = {}
    for id in pairs(all) do
        for _ = 1, math.max(rollN[id] or 0, winN[id] or 0, wonN[id] or 0) do drops[#drops + 1] = id end
    end
    table.sort(drops)
    return items, drops
end

----------------------------------------------------------------------
-- Building the report
----------------------------------------------------------------------
local function spellName(id)
    local n = C_Spell and C_Spell.GetSpellName and call(C_Spell.GetSpellName, id)
    if not str(n) and GetSpellInfo then n = call(GetSpellInfo, id) end
    return str(n) and n or ("Spell " .. tostring(id))
end

function R.Short(n)
    n = n or 0
    if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    if n >= 1000 then return string.format("%.1fk", n / 1000) end
    return tostring(math.floor(n + 0.5))
end
local function pct(x) return string.format("%d%%", math.floor(x * 100 + 0.5)) end

-- the sums of the run per player
function R.Sum(r)
    local P = {}
    for g, m in pairs(r.m) do
        P[g] = { g = g, n = m.n or "?", c = m.c, r = m.r, l = m.l, sg = m.sg, spells = {}, over = 0, bossDmg = 0, bossHeal = 0, bossDeaths = {} }
        for _, t in ipairs(R.TYPES) do P[g][t[1]] = 0 end
    end
    for _, fight in pairs(r.f) do
        local died = {}
        for g, a in pairs(fight.v and fight.v.deaths or {}) do if P[g] and a > 0 then died[g] = true end end
        for _, t in ipairs(R.TYPES) do
            for g, a in pairs(fight.v and fight.v[t[1]] or {}) do
                -- deaths: one per fight at most (the meter's number is not proven to be a count)
                if P[g] then P[g][t[1]] = P[g][t[1]] + (t[1] == "deaths" and (a > 0 and 1 or 0) or a) end
            end
        end
        if fight.b then
            for g, a in pairs(fight.v and fight.v.dmg or {}) do if P[g] then P[g].bossDmg = P[g].bossDmg + a end end
            for g, a in pairs(fight.v and fight.v.heal or {}) do if P[g] then P[g].bossHeal = P[g].bossHeal + a end end
        end
        -- Last One Standing: any fight in which others fell (decision 852; before only boss fights)
        if next(died) ~= nil then
            for g, p in pairs(P) do
                if not died[g] and (fight.v.dmg and fight.v.dmg[g] or fight.v.heal and fight.v.heal[g]) then
                    local others = 0
                    for _ in pairs(died) do others = others + 1 end
                    p.stood = p.stood or {}
                    p.stood[#p.stood + 1] = { enc = fight.b and fight.enc or nil, n = others }
                end
            end
        end
        for g, sp in pairs(fight.sp or {}) do
            if P[g] then for id, a in pairs(sp) do P[g].spells[id] = (P[g].spells[id] or 0) + a end end
        end
        for g, o in pairs(fight.ok or {}) do if P[g] then P[g].over = P[g].over + o end end
    end
    local items = R.Loot(r)
    for g, p in pairs(P) do
        p.items = items[g] or {}
        p.nItems = #p.items
        p.deaths = math.max(p.deaths or 0, r.dp[g] or 0)
        p.pulls = r.pulls[g] or 0
        local d = r.dad[g]
        if d then p.dad = true; p.gold, p.yards, p.jumps = d.gold, d.yards, d.jumps end
        -- a dad = a player with One More Quest (his numbers came, he is me, or he greeted the group) (decision 840)
        if d or g == me() or (OMQ.users and OMQ.users[g]) then p.omq = true end
        local best, bestA = nil, 0
        for id, a in pairs(p.spells) do if a > bestA or (a == bestA and best and id < best) then best, bestA = id, a end end
        p.top, p.topA = best, bestA
    end
    return P
end

-- roles: the game's role, else from the numbers (most damage taken = tank, most of the healing = healer)
local function roles(P, tot, n)
    -- decision 867: a raid has several tanks and healers: healer = more healing than damage (and 2 % of all healing),
    -- tank = at least 2.5 times the average damage taken
    if (n or 0) > 5 then
        local avgTaken = tot.taken / n
        for _, p in pairs(P) do
            local role = (p.r == "TANK" or p.r == "HEALER") and p.r or nil
            if not role and p.heal > p.dmg and tot.heal > 0 and p.heal / tot.heal >= 0.02 then role = "HEALER" end
            if not role and avgTaken > 0 and p.taken >= avgTaken * 2.5 then role = "TANK" end
            p.role = role or "DAMAGER"
        end
        return
    end
    local tank, healer
    for g, p in pairs(P) do
        if p.r == "TANK" then tank = g elseif p.r == "HEALER" then healer = g end
    end
    if not tank and tot.taken > 0 then
        local best
        for g, p in pairs(P) do if not best or p.taken > P[best].taken then best = g end end
        if best and P[best].taken / tot.taken >= 0.4 then tank = best end
    end
    if not healer and tot.heal > 0 then
        local best
        for g, p in pairs(P) do if not best or p.heal > P[best].heal then best = g end end
        if best and best ~= tank and P[best].heal / tot.heal >= 0.5 then healer = best end
    end
    for g, p in pairs(P) do p.role = (g == tank and "TANK") or (g == healer and "HEALER") or "DAMAGER" end
end

-- the catalog: test(p, ctx) returns a score (1 = just enough) or nil, the stat text and a small line under it.
-- Every title is meant to be funny or cool; none says that somebody was bad (as in Titles.lua).
R.CATALOG = {
    { id = "wreck", text = "the Wrecking Ball", test = function(p, c)
        local s = c.tot.dmg > 0 and p.dmg / c.tot.dmg or 0
        if s > 0 and s >= 0.30 * c.k * c.sh then return s * c.n, pct(s) .. " of all damage", R.Short(p.dmg) .. " damage" end
    end },
    { id = "boss", text = "the Boss Slayer", test = function(p, c)
        local s = c.tot.bossDmg > 0 and p.bossDmg / c.tot.bossDmg or 0
        if s > 0 and s >= 0.30 * c.k * c.sh then return s * c.n * 1.05, pct(s) .. " of boss damage", R.Short(p.bossDmg) .. " on bosses" end
    end },
    { id = "trick", text = "One-Trick Hero", test = function(p, c)
        if not p.top or p.dmg <= 0 or c.tot.dmg <= 0 or p.dmg / c.tot.dmg < 0.10 * c.k * c.sh then return nil end
        local s = p.topA / p.dmg
        if s >= 0.40 * c.k then return math.max(0.05, 1 + (s - 0.4) * 5), spellName(p.top) .. ": " .. pct(s) .. " of the damage", R.Short(p.topA) .. " damage" end
    end },
    { id = "over", text = "the Overkiller", test = function(p, c)
        if p.over > 0 and p.over >= 1000 * c.k and c.avg.over > 0 then return p.over / c.avg.over * 0.8, R.Short(p.over) .. " overkill damage", "more than needed" end
    end },
    { id = "wall", text = "the Brick Wall", test = function(p, c)
        local s = c.tot.taken > 0 and p.taken / c.tot.taken or 0
        if p.role == "TANK" and s > 0 and s >= 0.35 * c.k * c.sh then return s * c.n, pct(s) .. " of all damage taken", "Tank" end
    end },
    { id = "angel", text = "the Guardian Angel", test = function(p, c)
        local s = c.tot.heal > 0 and p.heal / c.tot.heal or 0
        if p.role == "HEALER" and p.heal > 0 then return 1 + s * c.n, R.Short(p.heal) .. " healing", pct(s) .. " of all healing" end
    end },
    { id = "bubble", text = "Bubble Wrap", test = function(p, c)
        local s = c.tot.absorb > 0 and p.absorb / c.tot.absorb or 0
        if p.absorb > 0 and p.absorb >= 500 * c.k and s >= 0.4 * c.k * c.sh then return s * c.n * 0.9, R.Short(p.absorb) .. " absorbed", "shields up" end
    end },
    { id = "medic", text = "Self-Made Medic", test = function(p, c)
        local s = c.tot.heal > 0 and p.heal / c.tot.heal or 0
        if p.role ~= "HEALER" and s > 0 and s >= 0.10 * c.k * c.sh then return s * 10 / c.sh, R.Short(p.heal) .. " healing on the side", pct(s) .. " of all healing" end
    end },
    { id = "kick", text = "the Silencer", test = function(p, c)
        if p.kick > 0 and p.kick >= 3 * c.k and c.avg.kick > 0 then return p.kick / c.avg.kick, p.kick .. " interrupts", "" end
    end },
    { id = "dispel", text = "the Cleanser", test = function(p, c)
        if p.dispel > 0 and p.dispel >= 3 * c.k and c.avg.dispel > 0 then return p.dispel / c.avg.dispel, p.dispel .. " dispels", "" end
    end },
    { id = "dodge", text = "the Dodger", test = function(p, c)
        if p.role == "TANK" or c.n < 3 or c.tot.avoid <= 0 then return nil end
        local s = p.avoid / c.tot.avoid
        if s <= 0.05 * c.sh / c.k then return 1.2 + (0.05 * c.sh - s) * 4, "only " .. pct(s) .. " of the avoidable damage", "light on the feet" end
    end },
    { id = "stand", text = "Last One Standing", test = function(p, c)
        if not p.stood then return nil end
        local best
        for _, s in ipairs(p.stood) do if not best or s.n > best.n then best = s end end
        return 1.5 + best.n * 0.2, best.enc and ("survived " .. best.enc) or "survived a fight", best.n == 1 and "1 other fell" or (best.n .. " others fell")
    end },
    { id = "untouch", text = "the Untouchable", test = function(p, c)
        if p.deaths == 0 and c.deaths > 0 then return 1.3, "0 deaths, group had " .. c.deaths, "" end
        if p.deaths == 0 and c.k < 1 then return 0.5, "0 deaths", "" end
    end },
    { id = "phoenix", text = "the Phoenix", test = function(p, c)
        if p.deaths > 0 and p.deaths >= 2 * c.k then return p.deaths * 0.6, "fell " .. p.deaths .. "x, got up " .. p.deaths .. "x", "" end
    end },
    { id = "pull", text = "the Pull Magnet", test = function(p, c)
        if p.pulls > 0 and p.pulls >= 3 * c.k and c.fights > 0 and p.pulls / c.fights >= 0.25 * c.k and c.avg.pulls > 0 then
            return p.pulls / c.avg.pulls * 0.9, "first in " .. p.pulls .. " of " .. c.fights .. " fights", ""
        end
    end },
    { id = "gold", text = "Gold Digger", test = function(p, c)
        if p.dad and (p.gold or 0) > 0 and p.gold >= 100 * c.k and c.avg.gold > 0 then
            return p.gold / c.avg.gold * 0.8, (OMQ.DungeonWin and OMQ.DungeonWin.Gold(p.gold) or tostring(p.gold)) .. " looted", ""
        end
    end },
    { id = "legs", text = "Marathon Legs", test = function(p, c)
        if p.dad and (p.yards or 0) > 0 and p.yards >= 500 * c.k and c.avg.yards > 0 then return p.yards / c.avg.yards * 0.8, R.Short(p.yards) .. " yards walked", "" end
    end },
    { id = "bunny", text = "the Bunny", test = function(p, c)
        if p.dad and (p.jumps or 0) > 0 and p.jumps >= 30 * c.k and c.avg.jumps > 0 then return p.jumps / c.avg.jumps * 0.8, p.jumps .. " jumps", "" end
    end },
    -- decision 852: the most blue and better items won
    { id = "loot", text = "the Loot Goblin", test = function(p, c)
        local n = p.nItems or 0
        if n > 0 and n >= 2 * c.k and (c.avg.items or 0) > 0 then return n / c.avg.items * 0.9, n .. (n == 1 and " item won" or " items won"), "blue or better" end
    end },
}
-- the emote in the full screen view (animation ids of the game's AnimationData; decision 829): every player cheers,
-- whatever his title (MadDadVibe, 2026-12-01); /omq report anim tries the others
R.ANIM = { STAND = 0, BOW = 66, WAVE = 67, CHEER = 68, DANCE = 69, LAUGH = 70, RUDE = 73, ROAR = 74, KNEEL = 75,
    CHICKEN = 78, APPLAUD = 80, SHOUT = 81, FLEX = 82, SHY = 83, POINT = 84, SALUTE = 113 }
function R.Anim() return R.ANIM.CHEER end
-- no title (decision 852: "the Companion" is gone); old reports with "mate" show no title either
R.NONE = { id = "none", text = "" }
local BY_ID = { none = R.NONE, mate = { id = "mate", text = "" } }
for i, t in ipairs(R.CATALOG) do t.order = i; BY_ID[t.id] = t end
R.ById = BY_ID
R.LOOSE = 0.5          -- the bar for a player without a title: half of every threshold
R.RAID_TITLES = 8      -- decision 867: in a group of more than 10 titles only for the dads and the 8 best others

-- the titles a player earns: { t, s, a, b }; k = 1 the normal bar, R.LOOSE the lower one (any score above 0)
function R.Candidates(p, ctx, k)
    -- sh: shares of a raid are smaller (decision 867), 1 in a party
    local c = setmetatable({ k = k or 1, sh = ctx.sh or 1 }, { __index = ctx })
    local out = {}
    for _, t in ipairs(R.CATALOG) do
        local ok, score, a, b = pcall(t.test, p, c)
        if ok and num(score) and ((c.k >= 1 and score >= 1) or (c.k < 1 and score > 0)) then
            out[#out + 1] = { t = t, s = score, a = a, b = b }
        end
    end
    return out
end

-- one title per player, each title once (decision 852): a player who earned several gets one of them at random;
-- the players with fewer titles choose first so that everybody gets one where possible. A player without one gets
-- the best title still free at half the bar; if there is none, no title. The dice are seeded with the run, so a
-- dad who builds the same run gets the same titles.
function R.Assign(P, ctx)
    local seed = math.floor(math.abs(tonumber(ctx.seed) or 1)) % 2147483646 + 1
    local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
    local gs = {}
    for g in pairs(P) do gs[#gs + 1] = g end
    table.sort(gs)
    local opts, order = {}, {}
    for _, g in ipairs(gs) do
        opts[g] = R.Candidates(P[g], ctx, 1)
        order[#order + 1] = { g = g, r = rnd(1000000), dad = ctx.limit and P[g].omq and 1 or 0 }
    end
    -- decision 867: in a raid only the dads and the ctx.limit best others get a title
    local allowed
    if ctx.limit then
        allowed = {}
        local others = {}
        for _, g in ipairs(gs) do
            if P[g].omq then allowed[g] = true
            else
                local best = 0
                for _, c in ipairs(opts[g]) do if c.s > best then best = c.s end end
                if best <= 0 then for _, c in ipairs(R.Candidates(P[g], ctx, R.LOOSE)) do if c.s / 2 > best then best = c.s / 2 end end end
                if best > 0 then others[#others + 1] = { g = g, s = best } end
            end
        end
        table.sort(others, function(x, y) if x.s ~= y.s then return x.s > y.s end return x.g < y.g end)
        for i = 1, math.min(ctx.limit, #others) do allowed[others[i].g] = true end
        for _, g in ipairs(gs) do if not allowed[g] then opts[g] = {} end end
    end
    table.sort(order, function(x, y)
        if x.dad ~= y.dad then return x.dad > y.dad end
        local a, b = #opts[x.g], #opts[y.g]
        if a ~= b then return a < b end
        if x.r ~= y.r then return x.r < y.r end
        return x.g < y.g
    end)
    local used, out = {}, {}
    for _, o in ipairs(order) do
        local free = {}
        for _, c in ipairs(opts[o.g]) do if not used[c.t.id] then free[#free + 1] = c end end
        if #free > 0 then
            local c = free[rnd(#free)]
            used[c.t.id] = true
            out[o.g] = { id = c.t.id, a = c.a, b = c.b or "" }
        end
    end
    local rest = {}
    for _, g in ipairs(gs) do
        if not out[g] and (not allowed or allowed[g]) then for _, c in ipairs(R.Candidates(P[g], ctx, R.LOOSE)) do rest[#rest + 1] = { g = g, c = c } end end
    end
    table.sort(rest, function(x, y)
        if x.c.s ~= y.c.s then return x.c.s > y.c.s end
        if x.c.t.order ~= y.c.t.order then return x.c.t.order < y.c.t.order end
        return x.g < y.g
    end)
    for _, x in ipairs(rest) do
        if not out[x.g] and not used[x.c.t.id] then
            used[x.c.t.id] = true
            out[x.g] = { id = x.c.t.id, a = x.c.a, b = x.c.b or "" }
        end
    end
    for g in pairs(P) do if not out[g] then out[g] = { id = "none", a = "", b = "" } end end
    return out
end

-- the report of a run: header numbers, players in group order (tank, healer, then the rest by damage)
-- the time in combat of the run and of its boss fights (seconds)
function R.Times(r)
    local all, boss = 0, 0
    for _, fight in pairs(r.f or {}) do
        local d = num(fight.d) and fight.d or 0
        all = all + d
        if fight.b then boss = boss + d end
    end
    return all, boss
end

-- the meter rows under a player (decision 835): DPS / HPS over the time in combat, share of the group, kicks
-- the game's DPS / HPS per fight (amountPerSecond), over several fights weighted by the fight length like the
-- meter's overall view; a fight without a length counts as one second, without a game value amount / length
function R.PerSecond(r, g, k, bossOnly)
    -- every fight with numbers has its length: the game's per-second values weighted by length (= meter overall);
    -- else (decision 836) the amount over my own clock of the time in combat (r.ct, boss fights r.bt)
    local sum, time, amount, missing = 0, 0, 0, false
    for _, fight in pairs(r.f or {}) do
        if not bossOnly or fight.b then
            local any = fight.v and (next(fight.v.dmg or {}) or next(fight.v.heal or {}))
            if any then
                local a = fight.v[k] and fight.v[k][g] or 0
                local ps = fight.ps and fight.ps[k] and fight.ps[k][g]
                local d = num(fight.d) and fight.d > 0 and fight.d or nil
                amount = amount + a
                if d then
                    sum = sum + ((num(ps) and ps) or a / d) * d
                    time = time + d
                else missing = true end
            end
        end
    end
    -- fights without a length (the meter's list keeps only the newest ones) are left out (decision 839); only
    -- when no fight has one, my own clock
    if time <= 0 then
        local own = bossOnly and r.bt or r.ct
        if not (num(own) and own > 0) then return 0 end
        return math.floor(amount / own + 0.5)
    end
    return math.floor(sum / time + 0.5)
end

-- the meter's "Overall" view (decision 837): with damageMeterResetOnNewInstance it is exactly this dungeon run.
-- g -> { a = amount, ps = the game's per second }, dur = its length; nil when unreadable or older than the run
R.OVERALL = 0
function R.ReadOverall(r, runDur)
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return nil end
    local dur = C_DamageMeter.GetSessionDurationSeconds and call(C_DamageMeter.GetSessionDurationSeconds, R.OVERALL)
    local out = { dur = num(dur) and dur > 0 and dur or nil }
    for _, k in ipairs({ { "dmg", 0 }, { "heal", 2 } }) do
        local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, R.OVERALL, k[2])
        if not ok or type(session) ~= "table" or type(session.combatSources) ~= "table" then diag("overall.unreadable"); return nil end
        if not out.dur and num(session.durationSeconds) and session.durationSeconds > 0 then out.dur = session.durationSeconds end
        local t, left = {}, {}
        for _, src in ipairs(session.combatSources) do
            if type(src) == "table" and num(src.totalAmount) then
                local g = sourceGuid(r, src)
                local x = { a = src.totalAmount, ps = num(src.amountPerSecond) and src.amountPerSecond or nil, c = src.classFilename }
                if g and r.m[g] and not t[g] then t[g] = x else left[#left + 1] = x end
            end
        end
        -- GUID and name can be secret (or the group is gone): the class (never secret), with several of one class the
        -- member whose own fight sum is nearest (decision 838)
        if #left > 0 then
            local sums = {}
            for _, fight in pairs(r.f or {}) do
                for g, a in pairs(fight.v and fight.v[k[1]] or {}) do sums[g] = (sums[g] or 0) + a end
            end
            table.sort(left, function(a, b) return a.a > b.a end)
            for _, x in ipairs(left) do
                local best, gap
                for g, m in pairs(r.m) do
                    if not t[g] and m.c and m.c == x.c then
                        local d = math.abs((sums[g] or 0) - x.a)
                        if not gap or d < gap then best, gap = g, d end
                    end
                end
                if best then t[best] = x; diag("overall.byClass") else diag("overall.unmatched") end
            end
        end
        out[k[1]] = t
    end
    -- the overall view began before this run (no reset on entering): never take it
    if out.dur and num(runDur) and out.dur > runDur + 30 then diag("overall.older"); return nil end
    return out
end

-- one row value from the overall view: the game's per second, else amount / overall length
local function overallPS(x, dur)
    if not x then return 0 end
    if num(x.ps) then return math.floor(x.ps + 0.5) end
    if dur then return math.floor(x.a / dur + 0.5) end
    return nil
end

function R.Meter(P, r, o)
    local sum = { dmg = 0, bossDmg = 0, heal = 0, bossHeal = 0 }
    for _, p in pairs(P) do for k in pairs(sum) do sum[k] = sum[k] + (p[k] or 0) end end
    local function share(a, k) return sum[k] > 0 and math.floor(a / sum[k] * 100 + 0.5) or 0 end
    local out = {}
    for g, p in pairs(P) do
        out[g] = { R.PerSecond(r, g, "dmg"), share(p.dmg, "dmg"), R.PerSecond(r, g, "dmg", true), share(p.bossDmg, "bossDmg"),
                   R.PerSecond(r, g, "heal"), share(p.heal, "heal"), R.PerSecond(r, g, "heal", true), share(p.bossHeal, "bossHeal"), p.kick or 0,
                   math.floor((p.taken or 0) + 0.5), p.deaths or 0, p.nItems or 0 }      -- decision 852: damage taken, deaths, items won
    end
    -- the whole run straight from the meter's overall view (decision 837)
    if o then
        for _, k in ipairs({ { "dmg", 1 }, { "heal", 5 } }) do
            local all, complete = 0, true
            for _, x in pairs(o[k[1]] or {}) do all = all + x.a end
            for g, p in pairs(P) do
                if (p[k[1]] or 0) > 0 and not (o[k[1]] and o[k[1]][g]) then complete = false end
            end
            for g, row in pairs(out) do
                local x = o[k[1]] and o[k[1]][g]
                local ps = x and overallPS(x, o.dur)
                if ps then row[k[2]] = ps end
                -- the share from the overall view only when every member with numbers is in it
                if complete and all > 0 then row[k[2] + 1] = x and math.floor(x.a / all * 100 + 0.5) or 0 end
            end
        end
        r.overall = true
    end
    return out
end

-- lengths and names of all fights of the run from the meter's list (decision 838: fights read before a length
-- was known, or read after the 30 s, still get it); "(!) <boss>" marks a boss fight
function R.RefreshList(r)
    for _, f in ipairs(listFights()) do
        local id = fightId(f)
        local fight = id and r.f[id]
        if fight and type(f) == "table" then
            if num(f.durationSeconds) and f.durationSeconds > 0 then fight.d = f.durationSeconds end
            if str(f.name) then
                fight.nm = f.name
                if f.name:sub(1, 3) == "(!)" then fight.b = true; fight.enc = fight.enc or f.name:sub(4):gsub("^%s+", "") end
            end
        end
    end
end

-- the length of the run: entering the dungeon until the clear (or now)
function R.Duration(r, v)
    local t0 = (v and v.t) or r.vt
    if not num(t0) then return nil end
    local t1 = num(r.doneT) and r.doneT or time()
    return t1 >= t0 and math.floor(t1 - t0 + 0.5) or nil
end

function R.Build(r, v)
    r = r or run()
    if not r then return nil end
    local W = OMQ.DungeonWin
    v = v or (W and W.Visit())
    local P = R.Sum(r)
    local tot, n = { bossDmg = 0 }, 0
    for _, t in ipairs(R.TYPES) do tot[t[1]] = 0 end
    local extra = { over = 0, pulls = 0, gold = 0, yards = 0, jumps = 0, items = 0 }
    local dads = 0
    for _, p in pairs(P) do
        n = n + 1
        for k in pairs(tot) do tot[k] = tot[k] + (p[k] or 0) end
        extra.over, extra.pulls, extra.items = extra.over + p.over, extra.pulls + p.pulls, extra.items + (p.nItems or 0)
        if p.dad then dads = dads + 1; extra.gold = extra.gold + (p.gold or 0); extra.yards = extra.yards + (p.yards or 0); extra.jumps = extra.jumps + (p.jumps or 0) end
    end
    if n == 0 then return nil end
    roles(P, tot, n)
    local deaths = 0
    for _, p in pairs(P) do deaths = deaths + p.deaths end
    local down, all = 0, 0
    if r.raid then down, all = R.RaidBosses(r) end
    if W and v and v.key and not r.raid then
        for _, b in ipairs((W.Bosses(v.key))) do
            if v.dead and v.dead[b.npc] then down = down + 1 end
            if not b.opt then all = all + 1 end
        end
    end
    -- no boss list for this dungeon: the boss fights the game reported as won (decision 831)
    local encN = 0
    for _ in pairs(r.enc or {}) do encN = encN + 1 end
    if all == 0 and not r.raid then down = math.max(down, encN) end
    if all > 0 then all = math.max(all, down) end
    local avg = { over = extra.over / n, pulls = extra.pulls / n, items = extra.items / n, kick = tot.kick / n, dispel = tot.dispel / n,
        gold = dads > 0 and extra.gold / dads or 0, yards = dads > 0 and extra.yards / dads or 0, jumps = dads > 0 and extra.jumps / dads or 0 }
    local ctx = { tot = tot, n = n, avg = avg, deaths = deaths, fights = r.fights or 0, bossText = all > 0 and (down .. "/" .. all) or tostring(down),
        k = 1, seed = (tonumber(r.id) or 0) * 7919 + (tonumber(r.vt) or 0),
        sh = n > 5 and 5 / n or 1, limit = n > 10 and R.RAID_TITLES or nil }
    local titles = R.Assign(P, ctx)
    R.RefreshList(r)
    local meter = R.Meter(P, r, R.ReadOverall(r, R.Duration(r, v)))
    local list = {}
    for g, p in pairs(P) do
        local t = titles[g]
        list[#list + 1] = { g = g, n = p.n, c = p.c, l = p.l, role = p.role, dad = p.omq, title = t.id, a = t.a, b = t.b, dmg = p.dmg, m = meter[g], items = R.Cap(p.items, R.MAX_ITEMS), sg = p.sg }
    end
    local rank = { TANK = 1, HEALER = 2, DAMAGER = 3 }
    table.sort(list, function(x, y)
        if rank[x.role] ~= rank[y.role] then return rank[x.role] < rank[y.role] end
        if x.dmg ~= y.dmg then return x.dmg > y.dmg end
        return x.g < y.g
    end)
    return { id = r.id, vt = r.vt, nm = (v and v.nm) or r.nm or "Dungeon", down = down, all = all, deaths = deaths,
        wipes = r.wipes or 0, clear = (r.clear or (v and v.done)) and true or nil, s = v and v.s or 0,
        dur = R.Duration(r, v), who = call(UnitName, "player"), key = r.key, t = time(), p = list, fights = r.fights or 0,
        drops = R.Cap(select(2, R.Loot(r)), R.MAX_DROPS), raid = r.raid or nil, mysg = R.MySubgroup(r) }
end

-- my raid group (1-8) in a run with a raid group, nil in a party
function R.MySubgroup(r)
    local g = me()
    local m = g and r.m and r.m[g]
    return m and m.sg or nil
end

function R.TitleText(id) local t = BY_ID[id or "none"]; return t and t.text or "" end

----------------------------------------------------------------------
-- The leader's report (decision 829): the dad with the lowest GUID sends his whole report, the others show exactly
-- that one. EH: instance id, bosses down, bosses, deaths, wipes, number of players.
-- ET: instance id, column, guid, title id, stat text, small line, name, class. Sent three times (0, 2, 4 s: a message
-- can be locked in an instance); the others wait up to 8 s for a complete one, else they show their own.
----------------------------------------------------------------------
function R.Leader(r)
    local mine = me()
    if not mine then return false end
    local units = R.Units()
    for g in pairs(OMQ.users or {}) do
        if units[g] and g < mine then return false end
    end
    -- decision 867: in a raid the dads are known from their numbers (ES) too
    for g in pairs(r and r.dad or {}) do
        if units[g] and g < mine then return false end
    end
    return true
end

-- decision 867: a report of more than 5 players syncs only the titles (the numbers are the same in every dad's
-- damage meter; 40 rows of numbers would take the game's message budget for half a minute)
function R.TitlesOnly(rep) return rep ~= nil and rep.p ~= nil and #rep.p > 5 end

local fromLeader = {}          -- inst -> { head = {...}, rows = { [i] = row }, at }
local function leaderOf(inst)
    local x = fromLeader[inst]
    if not x then x = { rows = {} }; fromLeader[inst] = x end
    x.at = GetTime()
    return x
end

OMQ:RegisterMessage("EH", function(f)
    local inst = tonumber(f[1])
    if not inst then return end
    leaderOf(inst).head = { down = tonumber(f[2]) or 0, all = tonumber(f[3]) or 0, deaths = tonumber(f[4]) or 0,
        wipes = tonumber(f[5]) or 0, n = tonumber(f[6]) or 0, dur = tonumber(f[7]), titles = f[8] == "T" or nil }
end)

OMQ:RegisterMessage("ET", function(f)
    local inst, i, g, id = tonumber(f[1]), tonumber(f[2]), f[3], f[4]
    if not (inst and i and i >= 1 and i <= R.MAX_RAID and str(g) and str(id) and BY_ID[id]) then return end
    leaderOf(inst).rows[i] = { g = g, title = id, a = f[5] or "", b = f[6] or "", n = f[7] ~= "" and f[7] or "?",
        c = f[8] ~= "" and f[8] or nil, l = tonumber(f[9]), role = f[10] ~= "" and f[10] or nil, dad = f[11] == "1" or nil }
end)

-- the meter numbers of a column (decision 835): inst, column, then the nine numbers of R.Meter
OMQ:RegisterMessage("EM", function(f)
    local inst, i = tonumber(f[1]), tonumber(f[2])
    if not (inst and i and i >= 1 and i <= 5) then return end
    local m = {}
    for k = 1, 9 do m[k] = tonumber(f[k + 2]) or 0 end
    -- damage taken, deaths, items (decision 852); a leader with an older version sends only nine (fix 855)
    for k = 10, 12 do m[k] = tonumber(f[k + 2]) end
    leaderOf(inst).meter = leaderOf(inst).meter or {}
    fromLeader[inst].meter[i] = m
end)

-- the items a column won (decision 852): inst, column, item ids "id:id:..."
OMQ:RegisterMessage("EI", function(f)
    local inst, i = tonumber(f[1]), tonumber(f[2])
    if not (inst and i and i >= 1 and i <= 5) then return end
    local x = leaderOf(inst)
    x.items = x.items or {}
    x.items[i] = R.Ids(f[3])
end)
-- the items that dropped (decision 852): inst, part, item ids (20 per part)
OMQ:RegisterMessage("ED", function(f)
    local inst, part = tonumber(f[1]), tonumber(f[2])
    if not (inst and part and part >= 1 and part <= 5) then return end
    local x = leaderOf(inst)
    x.drops = x.drops or {}
    x.drops[part] = R.Ids(f[3])
end)

-- the leader's report for my report rep, when it came complete (nil otherwise)
function R.LeaderReport(rep)
    local x = rep and fromLeader[rep.id]
    if not (x and x.head and GetTime() - x.at < 300) then return nil end
    if x.head.titles then return R.LeaderTitles(rep, x) end
    if x.head.n <= 0 then return nil end
    local list = {}
    for i = 1, x.head.n do
        local row = x.rows[i]
        if not row then return nil end
        list[i] = { g = row.g, n = row.n, c = row.c, l = row.l, role = row.role, dad = row.dad, title = row.title, a = row.a, b = row.b, m = x.meter and x.meter[i],
            items = x.items and x.items[i] or {} }
        -- fix 855: the leader's version knows no damage taken / deaths / items: my own numbers of that player
        local m = list[i].m
        if m and m[10] == nil then
            local own
            for _, p in ipairs(rep.p or {}) do if p.g == row.g then own = p end end
            if own and own.m then
                for k = 10, 12 do m[k] = own.m[k] end
                if not (x.items and x.items[i]) then list[i].items = own.items or {} end
            end
        end
    end
    local drops
    if x.drops then
        drops = {}
        for part = 1, 5 do for _, id in ipairs(x.drops[part] or {}) do drops[#drops + 1] = id end end
    end
    return { id = rep.id, vt = rep.vt, nm = rep.nm, s = rep.s, t = rep.t, fights = rep.fights, down = x.head.down,
        all = x.head.all, deaths = x.head.deaths, wipes = x.head.wipes, p = list, synced = true, dur = x.head.dur or rep.dur,
        who = rep.who, key = rep.key, clear = rep.clear, drops = drops or rep.drops }
end

-- decision 867: my own report with the leader's titles (header and rows "T"), nil while rows are missing
function R.LeaderTitles(rep, x)
    local rows = {}
    for i = 1, x.head.n do
        local row = x.rows[i]
        if not row then return nil end
        rows[row.g] = row
    end
    local out = {}
    for k, v in pairs(rep) do out[k] = v end
    out.p = {}
    for i, p in ipairs(rep.p or {}) do
        local q = {}
        for k, v in pairs(p) do q[k] = v end
        local row = rows[p.g]
        if row then q.title, q.a, q.b = row.title, row.a, row.b
        else q.title, q.a, q.b = "none", "", "" end
        out.p[i] = q
    end
    out.down, out.all, out.deaths, out.wipes = x.head.down, x.head.all, x.head.deaths, x.head.wipes
    out.synced, out.own, out.leader, out.sent, out.showed = true, nil, nil, nil, nil
    return out
end

function R.SendReport(rep)
    if not (OMQ.ReportChannel and OMQ:ReportChannel()) then return end
    if R.TitlesOnly(rep) then
        local rows = {}
        for _, p in ipairs(rep.p) do if p.title and p.title ~= "none" then rows[#rows + 1] = p end end
        OMQ:SendReport("EH", rep.id, rep.down, rep.all, rep.deaths, rep.wipes or 0, #rows, rep.dur or "", "T")
        for i, p in ipairs(rows) do
            OMQ:SendReport("ET", rep.id, i, p.g, p.title, (p.a or ""):sub(1, 70), (p.b or ""):sub(1, 50), (p.n or ""):sub(1, 40), p.c or "", p.l or "", p.role or "", p.dad and 1 or "")
        end
        return
    end
    OMQ:SendReport("EH", rep.id, rep.down, rep.all, rep.deaths, rep.wipes or 0, #rep.p, rep.dur or "")
    for i, p in ipairs(rep.p) do
        OMQ:SendReport("ET", rep.id, i, p.g, p.title, (p.a or ""):sub(1, 70), (p.b or ""):sub(1, 50), (p.n or ""):sub(1, 40), p.c or "", p.l or "", p.role or "", p.dad and 1 or "")
        if p.m then OMQ:SendReport("EM", rep.id, i, unpack(p.m)) end
        if p.items and #p.items > 0 then OMQ:SendReport("EI", rep.id, i, table.concat(p.items, ":")) end
    end
    local drops = rep.drops or {}
    for part = 1, math.min(5, math.ceil(#drops / 20)) do
        OMQ:SendReport("ED", rep.id, part, table.concat(drops, ":", (part - 1) * 20 + 1, math.min(#drops, part * 20)))
    end
end

----------------------------------------------------------------------
-- When to show it
----------------------------------------------------------------------
local doneAt, builtAt
-- every report of every character is kept (decision 835); a run only once (the synced one replaces mine)
function R.Archive(rep)
    local s = R.Saved()
    if not (s and rep and not rep.sample and rep.p and #rep.p > 0) then return false end
    local g = me()
    rep.me = rep.me or g
    rep.who = rep.who or call(UnitName, "player")
    for i, x in ipairs(s.arch) do
        if x.me == rep.me and x.vt == rep.vt and x.id == rep.id then s.arch[i] = rep; return true end
    end
    table.insert(s.arch, rep)
    return true
end

-- the archive, newest first
function R.List()
    local s = R.Saved()
    local out = {}
    for _, x in ipairs(s and s.arch or {}) do out[#out + 1] = x end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

-- the visit of a shown report is finished: entering again starts a new run (fix 855)
local function finishVisit(rep)
    local v = OMQ.DungeonWin and OMQ.DungeonWin.Visit()
    if v and rep and v.id == rep.id and v.t == rep.vt then v.fin = true end
end

function R.Show(rep, keep)
    finishVisit(rep)
    local s = R.Saved()
    local g = me()
    if s and g then s.last[g] = rep end
    R.Archive(rep)
    if not keep then R.pending = nil end
    OMQ:Fire("DUNGEON_REPORT", rep)
end

local function everybodyAlive()
    for _, u in pairs(R.Units()) do
        local d = call(UnitIsDeadOrGhost, u)
        if plain(d) and d then return false end
    end
    return true
end

local function anyFighting()
    for _, u in pairs(R.Units()) do
        local c = call(UnitAffectingCombat, u)
        if plain(c) and c then return true end
    end
    return false
end

R.LEADER_WAIT = 8
R.RESEND = { 2, 4 }            -- the leader sends his report again after these seconds
R.LEADER_WAIT_BIG, R.RESEND_BIG = 15, { 6 }   -- decision 867: more than 5 players (only titles, once more after 6 s)
R.ES_AGAIN = { 3, 6 }          -- the dad numbers are sent again after these seconds

-- decision 867: a raid left before its end boss is saved for the Report Check (no full screen); back inside, the run
-- goes on and its saved report is replaced later
function R.SaveLeft()
    local r = run()
    if not (r and r.raid and not r.shown and not r.leftSaved) then return false end
    local v = OMQ.DungeonWin and OMQ.DungeonWin.Visit()
    if not (v and v.left and v.t == r.vt and v.id == r.id) then return false end
    r.leftSaved = true
    if R.RaidBosses(r) == 0 then return false end
    local rep = R.Build(r, v)
    if not rep then return false end
    rep.partial = true
    R.Archive(rep)
    diag("raid saved on leaving")
    return true
end

function R.Tick()
    local r, v = R.Current(true)
    if not r then R.SaveLeft(); return end
    R.Roster(r)
    if not (v.done or r.clear) or r.shown then return end
    local now = GetTime()
    if not doneAt or r.doneVt ~= r.vt then
        doneAt, builtAt, r.doneVt, r.esN = now, nil, r.vt, 0
        r.doneT = r.doneT or time()
        R.SendDadStats(r, v)
        return
    end
    local n = r.esN or 0
    if R.ES_AGAIN[n + 1] and now - doneAt >= R.ES_AGAIN[n + 1] then r.esN = n + 1; R.SendDadStats(r, v) end
    if builtAt then
        local rep = R.pending
        if not rep then return end
        local big = R.TitlesOnly(rep)
        local resend = big and R.RESEND_BIG or R.RESEND
        if rep.leader then
            local k = rep.sent or 1
            if resend[k] and now - builtAt >= resend[k] then rep.sent = k + 1; R.SendReport(rep) end
            if not rep.showed then rep.showed = true; R.Show(rep, true) end
            if not resend[rep.sent or 1] then r.shown = true; R.pending = nil end
            return
        end
        local synced = R.LeaderReport(rep)
        if synced then r.shown = true; R.Show(synced); return end
        if now - builtAt >= (big and R.LEADER_WAIT_BIG or R.LEADER_WAIT) then
            rep.own = true
            r.shown = true
            R.Show(rep)
        end
        return
    end
    if now - doneAt < R.DELAY or anyFighting() or call(InCombatLockdown) then return end
    if not everybodyAlive() and now - doneAt < R.DELAY + R.WAIT_ALIVE then return end
    R.ReadFights()
    local rep = R.Build(r, v)
    if not rep then
        r.shown = true
        if v then v.fin = true end
        return
    end
    builtAt = now
    R.pending = rep
    if R.Leader(r) then
        rep.leader = true
        rep.synced = next(OMQ.users or {}) ~= nil or nil
        rep.sent = 1
        R.SendReport(rep)
    end
end

-- after a fight: read it a few times while the meter may still add to it
local lastStat = 0
local function afterFight()
    -- the statistics once more after a fight (an end boss without ENCOUNTER_END), at most every 20 s
    local r = run()
    if r and not r.clear and GetTime() - lastStat >= 20 then
        lastStat = GetTime()
        C_Timer.After(3, function()
            local ok, err = pcall(R.CheckStats, r)
            if not ok then OMQ:Error("dungeonreport", err) end
        end)
    end
    for _, d in ipairs({ 1, 5, 15, R.RECOUNT }) do
        C_Timer.After(d, function()
            local ok, err = pcall(R.ReadFights)
            if not ok then OMQ:Error("dungeonreport", err) end
        end)
    end
end

----------------------------------------------------------------------
-- Commands
----------------------------------------------------------------------
-- what the damage meter gives now (to check in the game what is secret)
function R.Probe()
    local out = {}
    local avail = C_DamageMeter and C_DamageMeter.IsDamageMeterAvailable and call(C_DamageMeter.IsDamageMeterAvailable)
    out[#out + 1] = "damage meter: " .. (C_DamageMeter and ("there, available " .. tostring(avail)) or "missing")
    local list = listFights()
    out[#out + 1] = "fights in the meter: " .. #list .. (call(UnitAffectingCombat, "player") and " (in combat: secret now)" or "")
    local f = list[#list]
    local id = fightId(f)
    if id and C_DamageMeter.GetCombatSessionFromID then
        local units = R.Units()
        for _, t in ipairs(R.TYPES) do
            local ok, session = pcall(C_DamageMeter.GetCombatSessionFromID, id, typeId(t))
            if ok and type(session) == "table" and type(session.combatSources) == "table" then
                local src, sg, sn, sa, known = 0, 0, 0, 0, 0
                for _, s in ipairs(session.combatSources) do
                    src = src + 1
                    local g = s.sourceGUID or s.GUID or s.guid
                    if not plain(g) then sg = sg + 1 elseif units[g] then known = known + 1 end
                    if not plain(s.name) then sn = sn + 1 end
                    if not num(s.totalAmount) then sa = sa + 1 end
                end
                local aps = 0
                for _, x in ipairs(session.combatSources) do if num(x.amountPerSecond) then aps = aps + 1 end end
                out[#out + 1] = string.format("  %s: %d sources, %d group members, secret guid %d, name %d, amount %d, per second %d, length %s/%s", t[1], src, known, sg, sn, sa, aps,
                    tostring(session.durationSeconds), tostring(type(f) == "table" and f.durationSeconds))
            else
                out[#out + 1] = "  " .. t[1] .. ": not readable"
            end
        end
    end
    if C_DamageMeter and C_DamageMeter.GetCombatSessionFromType then
        local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, R.OVERALL, 0)
        if ok and type(session) == "table" and type(session.combatSources) == "table" then
            local n, sg, sn, aps = 0, 0, 0, 0
            for _, x in ipairs(session.combatSources) do
                n = n + 1
                if not str(x.sourceGUID) then sg = sg + 1 end
                if not str(x.name) then sn = sn + 1 end
                if num(x.amountPerSecond) then aps = aps + 1 end
            end
            out[#out + 1] = string.format("overall: %d sources, no guid %d, no name %d, per second %d, length %s", n, sg, sn, aps,
                tostring(C_DamageMeter.GetSessionDurationSeconds and call(C_DamageMeter.GetSessionDurationSeconds, R.OVERALL)))
        else
            out[#out + 1] = "overall: not readable"
        end
    end
    local r = run()
    if r then
        local fights, boss = 0, 0
        for _, x in pairs(r.f) do fights = fights + 1; if x.b then boss = boss + 1 end end
        out[#out + 1] = string.format("this run: %d fights read (%d boss), %d group fights, %d members, %d wipes", fights, boss, r.fights or 0,
            (function() local k = 0 for _ in pairs(r.m) do k = k + 1 end return k end)(), r.wipes or 0)
        local withD, withPs = 0, 0
        for _, x in pairs(r.f) do
            if num(x.d) then withD = withD + 1 end
            if x.ps and x.ps.dmg and next(x.ps.dmg) then withPs = withPs + 1 end
        end
        out[#out + 1] = string.format("  fight length %d, game per second %d, my combat clock %ds, bosses %ds", withD, withPs,
            math.floor(r.ct or 0), math.floor(r.bt or 0))
        local items, drops = R.Loot(r)
        local won = 0
        for _, l in pairs(items) do won = won + #l end
        out[#out + 1] = string.format("  loot (blue+): %d won, %d dropped", won, #drops)
    end
    local s = R.Saved()
    if s then
        local d = {}
        for k, n in pairs(s.diag) do d[#d + 1] = k .. " " .. n end
        table.sort(d)
        out[#out + 1] = "counters: " .. (#d > 0 and table.concat(d, ", ") or "none")
    end
    return out
end

-- a sample report with the own character in every column
function R.Sample()
    local g = me() or "Player-0"
    local _, c = call(UnitClass, "player")
    local n = call(UnitName, "player") or "Dad"
    local rows = {
        { "wall", "61% of all damage taken", "Tank", "TANK" }, { "angel", "48.2k healing", "34% of all healing", "HEALER" },
        { "wreck", "34% of all damage", "142.8k damage" }, { "kick", "14 interrupts", "" }, { "pull", "first in 9 of 31 fights", "" } }
    local p = {}
    for i, x in ipairs(rows) do
        p[i] = { g = (i == 1) and g or (g .. "-" .. i), sample = true, dad = (i <= 2) or nil, n = n, c = str(c) and c or "WARRIOR", role = x[4] or "DAMAGER", title = x[1], a = x[2], b = x[3] }
    end
    p[3].items = { 9379, 9378 }
    p[1].items = { 9372 }
    for i = 1, 5 do p[i].m = { 210 * i, 20, 300 * i, 20, 0, 0, 0, 0, i, 12000 * i, i - 1, p[i].items and #p[i].items or 0 } end
    return { nm = "Zul'Farrak", down = 8, all = 8, deaths = 0, wipes = 0, s = 3900, t = time(), p = p, sample = true, drops = { 9372, 9378, 9379, 9640 } }
end

-- decision 867: a sample raid of n players (my own character in my group 1, the others named by class)
function R.SampleRaid(n)
    n = math.max(6, math.min(R.MAX_RAID, tonumber(n) or 20))
    local g = me() or "Player-0"
    local _, mc = call(UnitClass, "player")
    local myName = call(UnitName, "player") or "Dad"
    local classes = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "HUNTER", "WARLOCK", "DRUID", "PALADIN", "SHAMAN" }
    local titles = { { "wall", "38% of all damage taken", "Tank" }, { "angel", "212.4k healing", "11% of all healing" },
        { "wreck", "9% of all damage", "318.2k damage" }, { "kick", "21 interrupts", "" }, { "boss", "8% of boss damage", "141.0k on bosses" },
        { "loot", "3 items won", "blue or better" }, { "dispel", "17 dispels", "" }, { "untouch", "0 deaths, group had 9", "" } }
    local p = {}
    for i = 1, n do
        local c = (i == 1 and str(mc) and mc) or classes[(i * 4) % #classes + 1]
        local role = (i == 1 or i == 9) and "TANK" or ((i % 5 == 2) and "HEALER" or "DAMAGER")
        local t = titles[i] or (i <= 12 and { "none", "", "" }) or { "none", "", "" }
        p[i] = { g = i == 1 and g or (g .. "-" .. i), sample = i <= 5 or nil, n = i == 1 and myName or (c:sub(1, 1) .. c:sub(2):lower() .. i),
            c = c, l = 60, role = role, dad = (i <= 3 or i == 14) or nil, title = t[1], a = t[2], b = t[3], sg = math.floor((i - 1) / 5) + 1,
            m = { role == "HEALER" and 40 or (400 - i * 7), 3, role == "HEALER" and 20 or (520 - i * 9), 3, role == "HEALER" and (480 - i * 3) or 0, 0, 0, 0,
                i % 4, role == "TANK" and 410000 or 26000 + i * 900, i % 3 == 0 and 1 or 0, i % 6 == 0 and 1 or 0 } }
    end
    p[3].items = { 16800 }
    return { nm = "Molten Core", raid = true, down = 10, all = 10, deaths = 9, wipes = 1, dur = 9620, t = time(), p = p, sample = true, mysg = 1,
        drops = { 16800, 16805, 17069, 18820 } }
end

OMQ:RegisterCommand("report", function(arg)
    if arg == "probe" then
        OMQ:Print("dungeon report probe")
        for _, l in ipairs(R.Probe()) do print("  " .. l) end
        return
    end
    if arg == "test" then OMQ:Fire("DUNGEON_REPORT", R.Sample()); return end
    if arg == "records" then
        local list = R.Records()
        OMQ:Print("DPS records of this character: " .. (#list > 0 and #list or "none yet"))
        for _, x in ipairs(list) do print(string.format("  %s: %d DPS%s", x.nm or "?", x.v or 0, date and x.t and (" (" .. date("%Y-%m-%d", x.t) .. ")") or "")) end
        return
    end
    local rn = arg and arg:match("^test raid%s*(%d*)$")
    if rn then OMQ:Fire("DUNGEON_REPORT", R.SampleRaid(tonumber(rn) or 20)); return end
    local a = arg and arg:match("^anim%s*(%S*)")
    if a then
        local id = tonumber(a) or R.ANIM[a:upper()]
        if not id then
            local names = {}
            for k, n in pairs(R.ANIM) do names[#names + 1] = k:lower() .. " " .. n end
            table.sort(names)
            OMQ:Print("dungeon report: /omq report anim <id or name>, " .. table.concat(names, ", "))
            return
        end
        local rep = R.Sample()
        rep.anim = id
        OMQ:Fire("DUNGEON_REPORT", rep)
        return
    end
    if arg == "now" then
        R.ReadFights()
        local rep = R.Build()
        if rep then OMQ:Fire("DUNGEON_REPORT", rep) else OMQ:Print("dungeon report: no dungeon run yet") end
        return
    end
    local s, g = R.Saved(), me()
    local rep = s and g and s.last[g]
    if rep then OMQ:Fire("DUNGEON_REPORT", rep) else OMQ:Print("dungeon report: none yet ('now' builds one of the current run, 'test' a sample)") end
end, "dungeon report: the last one again ('now': of the current run, 'test': a sample, 'test raid 20': a raid sample of 6-40, 'anim <id>': the sample with one emote, 'records': my DPS record per boss, 'probe': what the damage meter gives)")

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "CHAT_MSG_LOOT", "START_LOOT_ROLL", "LOOT_OPENED" }) do frame:RegisterEvent(e) end
frame:SetScript("OnEvent", function(_, event, ...)
    if not R.ready then return end
    local ok, err = pcall(function(...)
        if event == "ENCOUNTER_START" then R.OnEncounterStart(...)
        elseif event == "ENCOUNTER_END" then R.OnEncounterEnd(...)
        elseif event == "PLAYER_REGEN_ENABLED" then if R.Current(true) then afterFight() end
        elseif event == "CHAT_MSG_LOOT" then local a = { ... }; R.OnLootMsg(a[1], a[2], a[12])
        elseif event == "START_LOOT_ROLL" then R.OnRoll((...))
        elseif event == "LOOT_OPENED" then R.OnLootOpened()
        else local r = R.Current(false); if r then R.Roster(r) end end
    end, ...)
    if not ok then OMQ:Error("dungeonreport", err) end
end)

-- the meter starts anew in every dungeon, so its overall view is the run (decision 837); once per account, a dad
-- who turns it off again later keeps it off
function R.MeterReset()
    local s = R.Saved()
    if not (s and R.On() and GetCVar and SetCVar) or s.resetSet then return false end
    s.resetSet = true
    if tostring(call(GetCVar, "damageMeterResetOnNewInstance")) == "0" then
        call(SetCVar, "damageMeterResetOnNewInstance", "1")
        return true
    end
    return false
end

OMQ:On("READY", function()
    R.ready = true
    pcall(R.MeterReset)
    if hooksecurefunc and type(_G.JumpOrAscendStart) == "function" then
        hooksecurefunc("JumpOrAscendStart", function() pcall(R.OnJump) end)
    end
    C_Timer.NewTicker(R.PULL_TICK, function()
        local ok, err = pcall(R.Watch)
        if not ok then OMQ:Error("dungeonreport", err) end
    end)
    C_Timer.NewTicker(1, function()
        local ok, err = pcall(R.Tick)
        if not ok then OMQ:Error("dungeonreport", err) end
        ok, err = pcall(R.RecordCheck)
        if not ok then OMQ:Error("dungeonreport", err) end
    end)
end)
