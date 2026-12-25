-- One More Quest: Grind Run by level (decision 952, replaces the zone Grind Run of decision 518)
--   The picker (UI/Grind.lua) lists one grind spot per level pair from 20+21 to 58+59 and an alternative
--   (Data/GrindLevels.lua, from the grind spot research): my own pair first. A pick starts the run:
--     go     - a short route over the spot's quests (Horde and neutral, takeable now: NextQuest.CanTake) - the
--              arrow leads to the nearest giver of a quest not yet in my log, then to the spot. Near the spot
--              (G.START_RANGE yards) quests not picked up are left out; the arrow stays until G.ARRIVE.
--     ready  - on the spot the grind window opens (UI/GrindWin.lua) with its Start button; nothing counts yet.
--     run    - Start begins the measuring: kills (PARTY_KILL of me, my pet or a dad whose kill gave me XP, outside
--              dungeons the victim's npc id), kill XP (quest turn-ins are taken off), coins looted (my money rising
--              while a loot window is open) and the vendor value of the items looted from creatures, all per hour
--              and per mob (the corpse of an item / coin from GetLootSourceInfo). Pause and end are buttons.
--     done   - ended (after a question): the window keeps the final numbers until it is closed; the run is saved
--              in the records (OMQDB.grind.records, every character, kept for good).
--     turnin - spot quests in my log whose objectives are fulfilled: the arrow leads to their turn-in places.
--   A zone spot of the Goldgrind Check (decision 695) starts the same run without quests (G:Go).
--   One run at a time: a Chain Run ends it and the other way.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local G = {}
OMQ.Grind = G

G.FIRST = 20                  -- the lowest level pair
G.ARRIVE = 60                 -- yards from the spot's middle: on the spot, the arrow goes
G.START_RANGE = 260           -- yards: near the spot, the window with Start opens (fix 961: 200 yards more)
G.SETTLE = 2                  -- seconds: an XP change and a quest turn-in or a kill belong together
G.LOOT_TTL = 60               -- seconds a loot window's sources are kept for the loot lines
G.RECORD_MIN = 300            -- seconds a run needs to be saved in the records (decision 953: under 5 minutes not)
G.AH_CUT = 0.95
G.ABOVE = 2                   -- mob levels over mine (Goldgrind Check)

local function isSecret(v) return issecretvalue and issecretvalue(v) end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" end
local function call(f, ...)
    if not f then return nil end
    local ok, a, b, c, d = pcall(f, ...)
    if ok then return a, b, c, d end
    return nil
end
local function now() return GetTime() end
local function clock() return time() end
local function me() return OMQ:GetSelf() end
local function myGuid() local m = me(); return m and m.guid end
local function myName() local m = me(); return m and m.name or "?" end
local function fire() OMQ:Fire("GRIND_CHANGED") end
local function NQ() return OMQ.NextQuest end

----------------------------------------------------------------------
-- Saved data: OMQDB.grind = { runs = { guid = run }, records = { record, ... } (newest first),
--   names = { npc = name in the client's language }, hist = { guid = { ... } } (old runs: my pace) }
----------------------------------------------------------------------
local function db()
    OMQDB = OMQDB or {}
    local g = OMQDB.grind or {}
    OMQDB.grind = g
    g.runs = g.runs or {}
    g.records = g.records or {}
    g.names = g.names or {}
    g.hist = g.hist or {}
    return g
end
G.DB = db

----------------------------------------------------------------------
-- Places
----------------------------------------------------------------------
local worlds = {}
-- world position { a, b, inst } of a place on a map (map %, as the data writes it)
function G.World(map, x, y)
    local k = string.format("%s:%.1f:%.1f", tostring(map), x or 0, y or 0)
    local w = worlds[k]
    if w == nil then
        w = false
        if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D and map and x and y then
            local ok, inst, vec = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
            if ok and vec then
                local a, b
                if vec.GetXY then a, b = vec:GetXY() else a, b = vec.x, vec.y end
                if num(a) and num(b) then w = { a = a, b = b, inst = inst } end
            end
        end
        worlds[k] = w
    end
    return w or nil
end

function G.MyPos()
    local a, b, _, inst = call(UnitPosition, "player")
    if not (num(a) and num(b)) then return nil end
    local map = C_Map and call(C_Map.GetBestMapForUnit, "player")
    return { a = a, b = b, inst = inst, map = num(map) and map or nil }
end

-- yards between me and a place { map, x, y }, nil when unknown or on another continent
function G.Dist(spot, pos)
    pos = pos or G.MyPos()
    local w = spot and G.World(spot.map, spot.x, spot.y)
    if not (pos and w) then return nil end
    if pos.inst and w.inst and pos.inst ~= w.inst then return nil end
    return math.sqrt((pos.a - w.a) ^ 2 + (pos.b - w.b) ^ 2)
end

local function mapInfo(map)
    if not (map and C_Map and C_Map.GetMapInfo) then return nil end
    local i = call(C_Map.GetMapInfo, map)
    return type(i) == "table" and i or nil
end
function G.ZoneName(zone)
    local i = mapInfo(zone)
    if i and str(i.name) then return i.name end
    return "zone " .. tostring(zone)
end

-- a mob's name: as the game named it in a kill, else the English name of the data
function G.MobName(id)
    local n = db().names[id]
    if n then return n end
    return (OMQ.GrindLevelMobs and OMQ.GrindLevelMobs[id]) or (OMQ.GrindMobs and OMQ.GrindMobs[id]) or ("Mob " .. tostring(id))
end

-- the level the gold spots are for: mine, in a group the lowest of the dads
function G.Level()
    local lvl = num(UnitLevel and UnitLevel("player")) and UnitLevel("player") or 1
    for guid, u in pairs(OMQ.users or {}) do
        if guid ~= myGuid() and OMQ:IsOnline(u) and num(u.level) and u.level > 0 and u.level < lvl then lvl = u.level end
    end
    return lvl
end
local function myLevel() return num(UnitLevel and UnitLevel("player")) and UnitLevel("player") or 1 end

----------------------------------------------------------------------
-- The level pairs (Data/GrindLevels.lua)
----------------------------------------------------------------------
local function levelSpot(row, alt)
    local d = row and row[alt and 3 or 2]
    if not d then return nil end
    return { key = string.format("L%d%s", row[1], alt and "b" or "a"), name = d[1], map = d[2], x = d[3], y = d[4],
             lo = d[5], hi = d[6], mobs = d[7] or {}, quests = d[8] or {}, pair = row[1], alt = alt and true or false }
end
-- every pair { lo, hi, main = spot, alt = spot } from 20+21 on, in level order
function G.Pairs()
    local out = {}
    for _, row in ipairs(OMQ.GrindLevels or {}) do
        out[#out + 1] = { lo = row[1], hi = row[1] + 1, main = levelSpot(row, false), alt = levelSpot(row, true) }
    end
    return out
end
-- the pair of a level (below the first pair: none)
function G.PairOf(level)
    level = level or myLevel()
    if level < G.FIRST then return nil end
    local lo = level - (level - G.FIRST) % 2
    for _, p in ipairs(G.Pairs()) do if p.lo == lo then return p end end
    return nil
end
-- a spot by its key ("L34a", "L34b")
function G.LevelSpot(key)
    local lo, which = tostring(key or ""):match("^L(%d+)([ab])$")
    lo = tonumber(lo)
    for _, row in ipairs(OMQ.GrindLevels or {}) do
        if row[1] == lo then return levelSpot(row, which == "b") end
    end
    return nil
end

----------------------------------------------------------------------
-- Records
----------------------------------------------------------------------
function G.Records() return db().records end
-- a record goes (right click in the record list, decision 953)
function G.DeleteRecord(id)
    for i, r in ipairs(db().records) do
        if r.id == id then
            table.remove(db().records, i)
            fire()
            return true
        end
    end
    return false
end
-- my last record on a spot (by its key, else its name)
function G.LastOn(spot, guid)
    guid = guid or myGuid()
    for _, r in ipairs(db().records) do
        if r.guid == guid and ((spot.key and r.key == spot.key) or (not spot.key and r.spot == spot.name)) then return r end
    end
    return nil
end

----------------------------------------------------------------------
-- The run
----------------------------------------------------------------------
local function guid() return myGuid() or "?" end
function G:Run() return db().runs[guid()] end
function G:Active() return G:Run() ~= nil end
function G:Phase() local r = G:Run(); return r and r.phase or nil end
function G:Measuring() local r = G:Run(); return r ~= nil and r.phase == "run" end
function G:Paused() local r = G:Run(); return r ~= nil and r.phase == "run" and r.paused ~= nil end

local function xpNow()
    local cur, max, lvl = call(UnitXP, "player"), call(UnitXPMax, "player"), call(UnitLevel, "player")
    if not (num(cur) and num(max) and num(lvl)) then return nil end
    return cur, math.max(max, 1), lvl
end
local function money()
    local m = call(GetMoney)
    return num(m) and m or nil
end
local function b36(n)
    n = math.floor(n)
    local digits, s = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    repeat local r = n % 36; s = digits:sub(r + 1, r + 1) .. s; n = math.floor(n / 36) until n == 0
    return s
end

-- seconds measured (pauses taken off)
function G.Used(r)
    r = r or G:Run()
    if not (r and r.t0) then return 0 end
    local stop = r.t1 or clock()
    local paused = r.paused and (stop - r.paused) or 0
    return math.max(0, stop - r.t0 - (r.pauseSum or 0) - paused)
end
local function perHour(v, r) return (v or 0) / math.max(G.Used(r), 60) * 3600 end
G.PerHour = perHour

-- vendor value of an item (quest items count nothing)
function G.Vendor(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name, _, _, _, _, _, _, _, _, _, sell, classID = pcall(info or function() end, id)
    if ok and classID == 12 then return 0 end
    local v = OMQ.Prices and OMQ.Prices.Vendor and OMQ.Prices.Vendor(id)
    if num(v) and v > 0 then return v end
    if ok and name and num(sell) then return sell end
    if not (ok and name) and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return 0
end
function G.VendorSum(items)
    local sum = 0
    for id, n in pairs(items or {}) do sum = sum + G.Vendor(id) * n end
    return sum
end

-- the numbers of a run (or a record): kills, XP, coins, vendor value, gold = coins + vendor value, all per hour
function G.Stats(r)
    r = r or G:Run()
    if not r then return nil end
    local secs = r.secs or G.Used(r)
    local worth = r.worth or G.VendorSum(r.items)
    local gold = (r.coin or 0) + worth
    local h = math.max(secs, 60) / 3600
    return { secs = secs, kills = r.kills or 0, xp = r.xp or 0, coin = r.coin or 0, worth = worth, gold = gold,
             kph = (r.kills or 0) / h, xph = (r.xp or 0) / h, gph = gold / h, pct = (r.pct or 0) * 100 }
end

-- the killed mobs of a run, most kills first: { npc, name, n, coin, worth, items = { { id, n } } }
function G.MobList(r)
    r = r or G:Run()
    local out = {}
    for npc, m in pairs(r and r.mobs or {}) do
        local items = {}
        for id, n in pairs(m.items or {}) do items[#items + 1] = { id = id, n = n } end
        table.sort(items, function(p, q) if p.n ~= q.n then return p.n > q.n end return p.id < q.id end)
        local worth = m.worth or G.VendorSum(m.items)
        out[#out + 1] = { npc = npc, name = m.name or G.MobName(npc), n = m.n or 0, coin = m.coin or 0, worth = worth,
                          items = items, per = (m.n or 0) > 0 and ((m.coin or 0) + worth) / m.n or 0 }
    end
    table.sort(out, function(p, q) if p.n ~= q.n then return p.n > q.n end return p.npc < q.npc end)
    return out
end

local function newRun(spot)
    return { id = b36(clock()) .. guid():sub(-4), spot = spot, phase = "go", skipped = {}, kills = 0, xp = 0, pct = 0,
             coin = 0, items = {}, mobs = {} }
end

local function endOthers()
    if OMQ.ChainRun and OMQ.ChainRun:Active() then OMQ.ChainRun:End("replaced") end   -- one run at a time (595)
end

-- pick a level spot: the route starts (decision 952)
function G:Choose(key)
    local spot = type(key) == "table" and key or G.LevelSpot(key)
    if not spot then return false end
    if G:Measuring() then G:Finish("replaced") end
    endOthers()
    db().runs[guid()] = newRun(spot)
    G.lastStop = nil
    G.Tick()
    OMQ:Fire("QTRACK_CHANGED")
    fire()
    return true
end

-- a zone spot of the Goldgrind Check (decision 695): the same run, without quests
function G:Go(spot)
    if not spot then return false end
    local mobs = {}
    for i = 1, #(spot.mobs or {}), 2 do mobs[#mobs + 1] = spot.mobs[i] end
    return G:Choose({ key = spot.key, name = spot.name, map = spot.map, x = spot.x, y = spot.y, lo = spot.lo, hi = spot.hi,
                      mobs = mobs, quests = {} })
end

-- Start on the spot: the measuring begins
function G:Start()
    local r = G:Run()
    if not r or (r.phase ~= "ready" and r.phase ~= "go") then return false end
    local cur, max, lvl = xpNow()
    r.phase, r.t0, r.pauseSum, r.paused = "run", clock(), 0, nil
    r.kills, r.xp, r.pct, r.coin, r.items, r.mobs = 0, 0, 0, 0, {}, {}
    r.lvl0, r.xpLast, r.maxLast, r.lvlLast, r.moneyLast = lvl or myLevel(), cur, max, lvl, money()
    G.pending, G.quests, G.kills, G.moneyPend = {}, {}, {}, nil
    -- not on the spot yet: the arrow goes on to the spot (fix 961, the next tick points there)
    G.lastStop = nil
    if r.reached and OMQ.Guide and OMQ.Guide.Kind and OMQ.Guide:Kind() == "grind" then OMQ.Guide:Clear() end
    OMQ:Fire("QTRACK_CHANGED")
    fire()
    return true
end

function G:TogglePause()
    local r = G:Run()
    if not (r and r.phase == "run") then return nil end
    if r.paused then
        r.pauseSum = (r.pauseSum or 0) + (clock() - r.paused)
        r.paused = nil
        -- what came in the pause stays out: start counting from here
        r.xpLast, r.maxLast, r.lvlLast = xpNow()
        r.moneyLast = money()
    else
        G.Settle(true); G.SettleKills(true)
        r.paused = clock()
    end
    fire()
    return r.paused ~= nil
end

----------------------------------------------------------------------
-- Route: quest givers, then the spot; at the end the turn-ins
----------------------------------------------------------------------
local function questLog()
    local log = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local n = call(C_QuestLog.GetNumQuestLogEntries)
        for i = 1, num(n) and n or 0 do
            local info = call(C_QuestLog.GetInfo, i)
            if type(info) == "table" and not info.isHeader and num(info.questID) then log[info.questID] = true end
        end
    end
    return log
end
G.QuestLog = questLog

local function questData(id) return OMQ.QuestPlaces and OMQ.QuestPlaces[id] end
function G.QuestTitle(id)
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local t = call(C_QuestLog.GetTitleForQuestID, id)
        if str(t) then return t end
    end
    local d = questData(id)
    return d and d[1] or ("Quest " .. tostring(id))
end

local function nearestPlace(list, pos)
    local best, bd
    for _, p in ipairs(list or {}) do
        local place = { map = p[1], x = p[2], y = p[3] }
        local d = G.Dist(place, pos) or 1e9
        if not bd or d < bd then best, bd = place, d end
    end
    return best, bd
end

-- the quests of the route: { id, title, state = "pick" | "log" | "skip", place }
function G.RouteQuests(r)
    r = r or G:Run()
    if not r then return {} end
    local log, pos, out = questLog(), G.MyPos(), {}
    local who = NQ() and NQ().Me and NQ().Me() or nil
    for _, id in ipairs(r.spot.quests or {}) do
        local e = { id = id, title = G.QuestTitle(id) }
        local d = questData(id)
        if log[id] then e.state = "log"
        elseif r.skipped[id] then e.state = "skip"
        elseif d and d[7] and NQ() and NQ().CanTake(id, who, log) then
            e.state = "pick"
            e.place, e.dist = nearestPlace(d[7], pos)
        end
        if e.state then out[#out + 1] = e end
    end
    return out
end

-- the turn-ins: spot quests in my log with their objectives fulfilled
function G.TurnIns(r)
    r = r or G:Run()
    if not r then return {} end
    local log, pos, out = questLog(), G.MyPos(), {}
    for _, id in ipairs(r.spot.quests or {}) do
        if log[id] and NQ() and NQ().IsComplete(id) then
            local d = questData(id)
            local place, dist = nearestPlace(d and d[8], pos)
            out[#out + 1] = { id = id, title = G.QuestTitle(id), place = place, dist = dist }
        end
    end
    table.sort(out, function(p, q) return (p.dist or 1e9) < (q.dist or 1e9) end)
    return out
end

-- where the arrow points now: { kind = "pick" | "spot" | "turnin", place, title, id }
function G.Stop(r)
    r = r or G:Run()
    if not r then return nil end
    if r.phase == "go" then
        local best
        for _, e in ipairs(G.RouteQuests(r)) do
            if e.state == "pick" and e.place and (not best or (e.dist or 1e9) < (best.dist or 1e9)) then best = e end
        end
        if best then return { kind = "pick", place = best.place, title = best.title, id = best.id } end
        return { kind = "spot", place = r.spot, title = r.spot.name }
    elseif r.phase == "turnin" then
        local t = G.TurnIns(r)[1]
        if t and t.place then return { kind = "turnin", place = t.place, title = t.title, id = t.id } end
    end
    return nil
end

local function point(stop)
    local key = stop and string.format("%s:%s:%.1f:%.1f", stop.kind, tostring(stop.id), stop.place.x or 0, stop.place.y or 0)
    if key == G.lastStop then return end
    G.lastStop = key
    if not (stop and OMQ.Guide) then return end
    local w = G.World(stop.place.map, stop.place.x, stop.place.y)
    if not w then return end
    local label = stop.kind == "pick" and "Pick up" or stop.kind == "turnin" and "Turn in" or "Grind spot"
    OMQ.Guide:StartAt("Grind Run", w.a, w.b, w.inst, "grind", nil,
        { name = label .. ": " .. (stop.title or "?"), radius = stop.kind == "spot" and G.ARRIVE or 12 })
end

-- leave out a quest of the route (the arrow goes on to the next one)
function G:Skip(id)
    local r = G:Run()
    if not (r and id) then return false end
    r.skipped[id] = true
    G.Tick()
    fire()
    return true
end

----------------------------------------------------------------------
-- Measuring: XP, kills, loot, coins
----------------------------------------------------------------------
-- XP: every change is kept a moment, quest turn-ins next to it are taken off; the rest is kill XP
G.pending, G.quests, G.kills = {}, {}, {}
G.lastXpAt = -100
function G.OnXP()
    local r = G:Run()
    if not (r and r.phase == "run") then return end
    local cur, max, lvl = xpNow()
    if not cur then return end
    local delta, pct = 0, 0
    if r.lvlLast and r.xpLast and r.maxLast then
        if lvl > r.lvlLast then
            delta = (r.maxLast - r.xpLast) + cur
            pct = (r.maxLast - r.xpLast) / r.maxLast + cur / max
        elseif cur > r.xpLast then
            delta = cur - r.xpLast
            pct = delta / max
        end
    end
    r.xpLast, r.maxLast, r.lvlLast = cur, max, lvl
    if delta > 0 and not r.paused then
        G.pending[#G.pending + 1] = { t = now(), x = delta, p = pct }
        G.lastXpAt = now()
    end
end
function G.OnQuest(_, xp)
    if not G:Measuring() then return end
    G.quests[#G.quests + 1] = { t = now(), x = num(xp) and xp or 0 }
end
function G.Settle(all)
    local r = G:Run()
    local keep = {}
    for _, e in ipairs(G.pending) do
        if all or now() - e.t >= G.SETTLE then
            local x = e.x
            for _, q in ipairs(G.quests) do
                if q.x > 0 and math.abs(q.t - e.t) <= G.SETTLE then
                    local take = math.min(q.x, x)
                    q.x, x = q.x - take, x - take
                end
            end
            if r and r.phase == "run" and x > 0 then
                r.xp = r.xp + x
                r.pct = r.pct + e.p * x / e.x
            end
        else
            keep[#keep + 1] = e
        end
    end
    G.pending = keep
    local qs = {}
    for _, q in ipairs(G.quests) do if now() - q.t < G.SETTLE * 3 then qs[#qs + 1] = q end end
    G.quests = qs
end

-- "Creature-0-1-2-3-3100-0000" -> 3100 (players, pets and objects: nil)
function G.NpcOf(g)
    if not str(g) then return nil end
    local kind = g:match("^(%a+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(g:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end

local function mob(r, npc)
    local m = r.mobs[npc]
    if not m then m = { n = 0, coin = 0, items = {} }; r.mobs[npc] = m end
    return m
end

local function unitName(victim)
    for _, u in ipairs({ "target", "mouseover", "focus" }) do
        local g = call(UnitGUID, u)
        if str(g) and g == victim then
            local n = call(UnitName, u)
            if str(n) then return n end
        end
    end
    return nil
end

local function groupMember(killer)
    local n = call(GetNumGroupMembers) or 0
    if not num(n) then return false end
    for i = 1, 4 do
        for _, u in ipairs({ "party" .. i, "party" .. i .. "pet" }) do
            local g = call(UnitGUID, u)
            if str(g) and g == killer then return true end
        end
    end
    return false
end

-- a kill (PARTY_KILL, outside dungeons readable): mine and my pet's count at once, a dad's when it gave me XP
function G.OnKill(killer, victim)
    local r = G:Run()
    if not (r and r.phase == "run") or r.paused then return end
    if not (str(killer) and str(victim)) then return end
    local npc = G.NpcOf(victim)
    if not npc then return end
    local name = unitName(victim)
    if name then db().names[npc] = name end
    local pet = call(UnitGUID, "pet")
    local mine = killer == myGuid() or (str(pet) and killer == pet)
    if not (mine or groupMember(killer)) then return end
    G.kills[#G.kills + 1] = { t = now(), npc = npc, mine = mine }
end
function G.SettleKills(all)
    local r = G:Run()
    local keep = {}
    for _, k in ipairs(G.kills) do
        if all or now() - k.t >= G.SETTLE then
            local xp = math.abs(G.lastXpAt - k.t) <= G.SETTLE
            if r and r.phase == "run" and (k.mine or xp) then
                r.kills = r.kills + 1
                local m = mob(r, k.npc)
                m.n = m.n + 1
                m.name = db().names[k.npc] or m.name
            end
        else
            keep[#keep + 1] = k
        end
    end
    G.kills = keep
end

-- the game's "X dies, you gain N experience": names the last mob in the client's language
local function toPattern(fmt)
    if not str(fmt) then return nil end
    local p = fmt:gsub("%%%d?%$?s", "\001"):gsub("%%%d?%$?d", "\002")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    return "^" .. p
end
G.ToPattern = toPattern
local xpPat
function G.OnKillXP(msg)
    if not (G:Measuring() and str(msg)) then return end
    xpPat = xpPat or toPattern(COMBATLOG_XPGAIN_FIRSTPERSON) or false
    local name = xpPat and msg:match(xpPat)
    local k = G.kills[#G.kills]
    if str(name) and k and now() - k.t <= G.SETTLE then
        db().names[k.npc] = name
        local r = G:Run()
        if r and r.mobs[k.npc] then r.mobs[k.npc].name = name end
    end
end

-- loot: the open loot window's sources (creatures) per item and the coins per corpse
G.lootSrc, G.coinSrc = {}, {}
local lootOpen, moneyAt = false, nil
function G.OnLootOpened()
    lootOpen = true
    if not G:Measuring() then return end
    G.coinSrc = {}
    local n = call(GetNumLootItems)
    for i = 1, num(n) and n or 0 do
        local srcs = { call(GetLootSourceInfo, i) }
        local link = call(GetLootSlotLink, i)
        local id = str(link) and tonumber(link:match("item:(%d+)"))
        for j = 1, #srcs, 2 do
            local npc = G.NpcOf(srcs[j])
            if npc then
                if id then
                    G.lootSrc[id] = G.lootSrc[id] or {}
                    table.insert(G.lootSrc[id], { npc = npc, t = now() })
                elseif num(srcs[j + 1]) then
                    G.coinSrc[#G.coinSrc + 1] = { npc = npc, c = srcs[j + 1] }
                end
            end
        end
    end
end
function G.OnLootClosed() lootOpen = false end
function G.SetLootOpen(v) lootOpen = v and true or false end

local pats
function G.OnLoot(msg)
    local r = G:Run()
    if not (r and r.phase == "run") or r.paused or not str(msg) then return end
    if not pats then
        pats = {}
        for _, f in ipairs({ LOOT_ITEM_SELF_MULTIPLE or "", LOOT_ITEM_SELF or "" }) do
            local p = toPattern(f)
            if p then pats[#pats + 1] = p end
        end
    end
    for _, p in ipairs(pats) do
        local link, n = msg:match(p)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local list = id and G.lootSrc[id]
            -- only drops of creatures count (not quest rewards, purchases or mail)
            while list and list[1] and now() - list[1].t > G.LOOT_TTL do table.remove(list, 1) end
            local src = list and table.remove(list, 1)
            if src then
                n = tonumber(n) or 1
                r.items[id] = (r.items[id] or 0) + n
                local m = mob(r, src.npc)
                m.items[id] = (m.items[id] or 0) + n
            end
            return
        end
    end
end

-- coins: a rise of my money while the loot window is open, or next to the game's "You loot ..." line; each corpse
-- of the loot window gets its part
local function addCoin(r, d)
    r.coin = r.coin + d
    local total = 0
    for _, s in ipairs(G.coinSrc) do total = total + s.c end
    if total > 0 then
        for _, s in ipairs(G.coinSrc) do
            local m = mob(r, s.npc)
            m.coin = m.coin + d * s.c / total
        end
        G.coinSrc = {}
    end
end
function G.OnMoney()
    local r = G:Run()
    local m = money()
    if not (r and m and r.phase == "run") then return end
    local d = m - (r.moneyLast or m)
    r.moneyLast = m
    if d <= 0 or r.paused then return end
    if lootOpen or (moneyAt and now() - moneyAt <= G.SETTLE) then
        addCoin(r, d)
        moneyAt = nil
    else
        G.moneyPend = { t = now(), d = d }
    end
end
function G.OnMoneyMsg()
    local r = G:Run()
    if not (r and r.phase == "run") then return end
    local p = G.moneyPend
    if p and now() - p.t <= G.SETTLE and not r.paused then
        addCoin(r, p.d)
        G.moneyPend = nil
    else
        moneyAt = now()
    end
end

----------------------------------------------------------------------
-- The end and the records
----------------------------------------------------------------------
-- end the measuring: the record is saved, the window keeps the numbers; reason "cancel" / "replaced" drop a run
-- that has not started measuring
function G:Finish(reason)
    local r = G:Run()
    if not r then return nil end
    if r.phase ~= "run" then
        db().runs[guid()] = nil
        if OMQ.Guide and OMQ.Guide.Kind and OMQ.Guide:Kind() == "grind" then OMQ.Guide:Clear() end
        G.lastStop = nil
        OMQ:Fire("QTRACK_CHANGED")
        fire()
        return nil
    end
    G.Settle(true); G.SettleKills(true)
    if r.paused then r.pauseSum = (r.pauseSum or 0) + (clock() - r.paused); r.paused = nil end
    r.t1 = clock()
    local secs = G.Used(r)
    r.secs = secs
    r.worth = G.VendorSum(r.items)
    for _, m in pairs(r.mobs) do m.worth = G.VendorSum(m.items) end
    local _, _, lvl = xpNow()
    local rec
    if secs >= G.RECORD_MIN then
        local m = me() or {}
        rec = { id = r.id, t = r.t0, guid = guid(), char = myName(), class = m.class, realm = call(GetRealmName),
                key = r.spot.key, spot = r.spot.name, map = r.spot.map, pair = r.spot.pair, lvl0 = r.lvl0, lvl1 = lvl or r.lvl0,
                secs = secs, kills = r.kills, xp = r.xp, pct = r.pct, coin = math.floor(r.coin + 0.5), worth = r.worth,
                items = r.items, mobs = r.mobs }
        table.insert(db().records, 1, rec)
        -- my pace for the Goldgrind Check (decision 695)
        local hist = db().hist[guid()] or {}
        db().hist[guid()] = hist
        table.insert(hist, 1, { kph = r.kills / math.max(secs, 60) * 3600, secs = secs, key = r.spot.key, day = date and date("%Y-%m-%d") or "" })
        while #hist > 20 do table.remove(hist) end
    end
    r.phase, r.record = "done", rec and rec.id or nil
    G.lastStop = nil
    OMQ:Fire("QTRACK_CHANGED")
    fire()
    OMQ:Fire("GRIND_DONE", rec)
    return rec
end
function G:Cancel() return G:Finish("cancel") end

-- the window is closed after the end: on to the turn-ins, or the run is over
function G:Close()
    local r = G:Run()
    if not r then return end
    if r.phase == "run" then return end
    if r.phase == "done" and #G.TurnIns(r) > 0 then
        r.phase = "turnin"
        G.lastStop = nil
        G.Tick()
    else
        db().runs[guid()] = nil
        if OMQ.Guide and OMQ.Guide.Kind and OMQ.Guide:Kind() == "grind" then OMQ.Guide:Clear() end
        G.lastStop = nil
    end
    OMQ:Fire("QTRACK_CHANGED")
    fire()
end

-- near the spot (G.START_RANGE) the window offers Start, but the arrow keeps leading to the spot until it is
-- reached (G.ARRIVE, fix 961)
local function toSpot(r)
    if r.reached then return end
    local d = G.Dist(r.spot)
    if d and d <= G.ARRIVE then
        r.reached = true
        G.lastStop = nil
        if OMQ.Guide and OMQ.Guide.Kind and OMQ.Guide:Kind() == "grind" then OMQ.Guide:Clear() end
        return
    end
    point({ kind = "spot", place = r.spot, title = r.spot.name })
end

function G.Tick()
    local r = G:Run()
    if not r then return end
    if r.phase == "run" then
        G.Settle(); G.SettleKills()
        toSpot(r)
        return
    end
    if r.phase == "ready" then toSpot(r); return end
    if r.phase == "go" then
        local d = G.Dist(r.spot)
        if d and d <= G.START_RANGE then
            -- near the spot: quests not picked up are left out, the window offers Start
            for _, e in ipairs(G.RouteQuests(r)) do if e.state == "pick" then r.skipped[e.id] = true end end
            r.phase = "ready"
            G.lastStop = nil
            toSpot(r)
            OMQ:Fire("QTRACK_CHANGED")
            fire()
            return
        end
        point(G.Stop(r))
    elseif r.phase == "turnin" then
        local stop = G.Stop(r)
        if not stop then
            db().runs[guid()] = nil
            if OMQ.Guide and OMQ.Guide.Kind and OMQ.Guide:Kind() == "grind" then OMQ.Guide:Clear() end
            G.lastStop = nil
            OMQ:Fire("QTRACK_CHANGED")
            fire()
            return
        end
        point(stop)
    end
end

-- the map markers of the run: the stop the arrow points at and the spot
function G.Markers()
    local r = G:Run()
    if not r then return {} end
    local out = {}
    local stop = G.Stop(r)
    if stop and stop.kind ~= "spot" then out[#out + 1] = stop end
    if r.phase == "go" or r.phase == "ready" or r.phase == "run" then
        out[#out + 1] = { kind = "spot", place = r.spot, title = r.spot.name }
    end
    return out
end

----------------------------------------------------------------------
-- Worth and the Goldgrind Check (decisions 693, 695, 866)
----------------------------------------------------------------------

-- a zone spot of Data/GrindSpots.lua (the Goldgrind Check, decision 695)
local function dataSpot(zone, d)
    local key = string.format("%d:%d:%d", zone, math.floor(d[1] * 10 + 0.5), math.floor(d[2] * 10 + 0.5))
    local names = {}
    for i = 1, math.min(#d[7], 4), 2 do names[#names + 1] = G.MobName(d[7][i]) end
    return { key = key, map = zone, zone = zone, x = d[1], y = d[2], lo = d[3], hi = d[4], n = d[5], kph = d[6],
             mobs = d[7], name = table.concat(names, ", ") }
end
G.DataSpot = dataSpot

-- worth of an item: auction price minus the cut, or the vendor price when that is higher; grey and bound items
-- the vendor price; quest items nothing
function G.ItemValue(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not info then return 0 end
    local ok, _, _, quality, _, _, _, _, _, _, _, sell, classID, _, bind = pcall(info, id)
    if not ok then return 0 end
    if classID == 12 then return 0 end
    local vendor = (OMQ.Prices and OMQ.Prices.Vendor and OMQ.Prices.Vendor(id)) or (num(sell) and sell) or 0
    if quality == 0 or bind == 1 then return vendor end
    local ah = OMQ.Prices and OMQ.Prices.Auction and OMQ.Prices.Auction(id)
    if num(ah) and ah > 0 then return math.max(math.floor(ah * G.AH_CUT), vendor) end
    return vendor
end
function G.Worth(items)
    local sum = 0
    for id, n in pairs(items or {}) do sum = sum + G.ItemValue(id) * n end
    return sum
end

----------------------------------------------------------------------
-- The gold spot (decision 693): per zone the spot with the most gold per hour, from Data/GrindLoot.lua (loot per
-- kill measured in Forever, else drop chances) and the prices (auction scan, else vendor). Gold per hour = worth of
-- a kill x kills per hour (the lower of the respawn and my own pace from earlier runs, else G.PACE).
----------------------------------------------------------------------
G.PACE = 60                   -- kills per hour without an own run
G.GOLD_BELOW = 6              -- the gold spot's mobs: at most this many levels under mine (decision 695: 6)
G.GOLD_TOP = 5                -- drops on the tooltip
local asked = {}

-- worth of one item for the gold spot; an item the game does not know yet is asked for (counts 0 until then)
local function lootValue(id, vendorOnly)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name, _, _, _, _, _, _, _, _, _, sell = pcall(info or function() end, id)
    if not (ok and name) then
        if not asked[id] and C_Item and C_Item.RequestLoadItemDataByID then
            asked[id] = true
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
        return 0
    end
    if vendorOnly then
        return (OMQ.Prices and OMQ.Prices.Vendor and OMQ.Prices.Vendor(id)) or (num(sell) and sell) or 0
    end
    return G.ItemValue(id)
end

-- worth of one kill of a mob in copper, and its items { id, worth per kill } best first
local kv, kvAt = {}, 0
function G.KillValue(npc)
    local d = OMQ.GrindLoot and OMQ.GrindLoot[npc]
    if not d then return 0, {}, 0, 0 end
    if now() - kvAt > 60 then kv, kvAt = {}, now() end
    local c = kv[npc]
    if c then return c[1], c[2], c[3], c[4] end
    local sum, items = d[1] or 0, {}
    local list = d[3] or {}
    for i = 1, #list, 3 do
        local w = lootValue(list[i], list[i + 2] == 1) * list[i + 1]
        if w > 0 then sum = sum + w; items[#items + 1] = { id = list[i], w = w, e = list[i + 1] } end
    end
    table.sort(items, function(p, q) if p.w ~= q.w then return p.w > q.w end return p.id < q.id end)
    -- decision 987: our own gold per kill (me + the dads) mixed in from MobGold.MIN kills, weighted by its kills
    local MG = OMQ.MobGold
    local avg, n = nil, 0
    if MG and MG.GetAH then avg, n = MG.GetAH(npc) end   -- decision 991: the AH value, like the data value
    if avg and n >= MG.MIN then sum = (avg * n + sum * MG.MIN) / (n + MG.MIN) end
    kv[npc] = { sum, items, d[1] or 0, d[6] or 0 }
    return sum, items, d[1] or 0, d[6] or 0
end
-- the loot line of a tooltip (decision 866): measured in Forever or estimated, and from how many kills
function G.LootSource(measured, kills)
    kills = kills or 0
    if measured then return string.format("Loot measured in Forever (%d kills).", kills) end
    if kills > 0 then return string.format("Loot estimated: %d kills in Forever + classic drop chances.", kills) end
    return "Loot estimated from classic drop chances (no kills counted in Forever yet)."
end
function G.ForgetValues() kv = {}; if G.MobSpotReset then G.MobSpotReset() end end

-- my kills per hour: the median of my runs of 10 minutes or more, else G.PACE
function G.Pace()
    local list = {}
    for _, h in ipairs(db().hist[guid()] or {}) do
        if num(h.kph) and h.kph > 0 and (h.secs or 0) >= 600 then list[#list + 1] = h.kph end
    end
    if #list == 0 then return G.PACE end
    table.sort(list)
    return math.floor(list[math.floor((#list + 1) / 2)])
end

-- a spot's worth: copper per kill (the mobs weighted by how many there are), its best drops, copper per hour;
-- s.lootKills / s.lootMeasured: the kills counted in Forever behind its mobs, all of them measured (decision 866)
function G.SpotGold(s, pace)
    local total, n, coin, drops = 0, 0, 0, {}
    local mobs = s.mobs or {}
    s.lootKills, s.lootMeasured = 0, true
    for i = 1, #mobs, 2 do
        local c = mobs[i + 1] or 1
        local v, items, cp, k = G.KillValue(mobs[i])
        local d = OMQ.GrindLoot and OMQ.GrindLoot[mobs[i]]
        s.lootKills = s.lootKills + (k or 0)
        if not (d and d[2] == 1) then s.lootMeasured = false end
        total = total + v * c; coin = coin + (cp or 0) * c; n = n + c
        for _, it in ipairs(items) do drops[it.id] = (drops[it.id] or 0) + it.w * c end
    end
    if n == 0 then return 0, {}, 0, 0 end
    local top = {}
    for id, w in pairs(drops) do top[#top + 1] = { id = id, w = w / n } end
    table.sort(top, function(p, q) if p.w ~= q.w then return p.w > q.w end return p.id < q.id end)
    while #top > G.GOLD_TOP do table.remove(top) end
    local kph = math.min(s.kph or G.PACE, pace or G.Pace())
    local per = total / n
    return per, top, per * kph, coin / n, kph
end

-- the Goldgrind Check (decision 695): every mob of the data once, its best spot (where most of it stand), copper per
-- kill and per hour at a fixed G.PACE kills; global (all levels) or for my level (G.GOLD_BELOW under to G.ABOVE over)
G.GOLD_LIST = 25
local mobSpot
function G.MobSpot(npc)
    if not mobSpot then
        mobSpot = {}
        for zone, list in pairs(OMQ.GrindSpots or {}) do
            for _, d in ipairs(list) do
                local mobs = d[7] or {}
                for i = 1, #mobs, 2 do
                    local cur = mobSpot[mobs[i]]
                    if not cur or mobs[i + 1] > cur.n or (mobs[i + 1] == cur.n and d[6] > cur.d[6]) then
                        mobSpot[mobs[i]] = { zone = zone, d = d, n = mobs[i + 1] }
                    end
                end
            end
        end
    end
    local m = mobSpot[npc]
    if not m then return nil end
    return dataSpot(m.zone, m.d), m.n
end
function G.MobSpotReset() mobSpot = nil end
function G.GoldMobs(global, level)
    level = level or G.Level()
    local out = {}
    for npc, d in pairs(OMQ.GrindLoot or {}) do
        local lo, hi = d[4] or 0, d[5] or d[4] or 0
        if global or (hi <= level + G.ABOVE and lo >= level - G.GOLD_BELOW) then
            local per, items, coin, kills = G.KillValue(npc)
            local spot = G.MobSpot(npc)
            if per > 0 and spot then
                local top = {}
                for i = 1, math.min(#items, G.GOLD_TOP) do top[i] = items[i] end
                out[#out + 1] = { npc = npc, name = G.MobName(npc), lo = lo, hi = hi, zone = spot.zone, zoneName = G.ZoneName(spot.zone),
                                  spot = spot, per = per, gph = per * G.PACE, coin = coin, top = top, measured = d[2] == 1,
                                  kills = kills or 0 }
            end
        end
    end
    table.sort(out, function(p, q) if p.per ~= q.per then return p.per > q.per end return p.npc < q.npc end)
    while #out > G.GOLD_LIST do table.remove(out) end
    return out
end

-- the game knows an asked item now: the window shows the new worth (once a second at most)
local refreshAt
function G.OnItemInfo(id)
    if not (id and asked[id]) then return end
    if refreshAt then return end
    refreshAt = true
    C_Timer.After(1, function() refreshAt = nil; kv = {}; fire() end)
end


----------------------------------------------------------------------
-- Events, restore, command
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_XP_UPDATE", "QUEST_TURNED_IN", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY",
                     "PLAYER_MONEY", "LOOT_OPENED", "LOOT_CLOSED", "GET_ITEM_INFO_RECEIVED", "PARTY_KILL" }) do frame:RegisterEvent(e) end
local HANDLERS = {
    PLAYER_XP_UPDATE = function() G.OnXP() end,
    QUEST_TURNED_IN = function(_, xp) G.OnQuest(nil, xp) end,
    CHAT_MSG_COMBAT_XP_GAIN = function(msg) G.OnKillXP(msg) end,
    CHAT_MSG_LOOT = function(msg) G.OnLoot(msg) end,
    CHAT_MSG_MONEY = function() G.OnMoneyMsg() end,
    PLAYER_MONEY = function() G.OnMoney() end,
    LOOT_OPENED = function() G.OnLootOpened() end,
    LOOT_CLOSED = function() G.OnLootClosed() end,
    GET_ITEM_INFO_RECEIVED = function(id) G.OnItemInfo(id) end,
    PARTY_KILL = function(killer, victim) G.OnKill(killer, victim) end,
}
frame:SetScript("OnEvent", function(_, event, ...)
    local fn = HANDLERS[event]
    if not fn then return end
    local ok, err = pcall(fn, ...)
    if not ok then OMQ:Error("grind " .. event, err) end
end)

-- runs of the old zone Grind Run (decision 518) have no phase: they are dropped
local function migrate()
    local g = db()
    for k, r in pairs(g.runs) do
        if type(r) ~= "table" or not r.phase or type(r.spot) ~= "table" then g.runs[k] = nil end
    end
    g.spots, g.gone, g.boards = nil, nil, nil
end
G.Migrate = migrate

OMQ:On("READY", function()
    migrate()
    local r = G:Run()
    if r and r.phase == "run" then
        -- after a reload or a new login the clock went on; XP and money count from here
        r.xpLast, r.maxLast, r.lvlLast = xpNow()
        r.moneyLast = money()
    end
    if r then OMQ:Fire("QTRACK_CHANGED"); fire() end
    C_Timer.NewTicker(1, function()
        local ok, err = pcall(G.Tick)
        if not ok then OMQ:Error("grind tick", err) end
    end)
end)

OMQ:RegisterCommand("grind", function(arg)
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if arg == "off" or arg == "end" then
        if G:Measuring() then G:Finish("end") elseif G:Active() then G:Close() else OMQ:Print("Grind Run: no run active") end
        return
    end
    if arg == "pause" then
        if G:Measuring() then G:TogglePause() else OMQ:Print("Grind Run: not measuring") end
        return
    end
    if arg == "start" then
        if not G:Start() then OMQ:Print("Grind Run: pick a spot first and walk there") end
        return
    end
    if arg == "records" or arg == "rekorde" then
        if OMQ.GrindRecordsUI then OMQ.GrindRecordsUI:Toggle() end
        return
    end
    if arg == "diag" then
        local out = { "Grind Run - diagnostics" }
        local p = G.PairOf()
        out[#out + 1] = string.format("level %d, pair %s, %d records", myLevel(), p and (p.lo .. "+" .. p.hi) or "none", #db().records)
        local r = G:Run()
        if r then
            local s = G.Stats(r)
            local d = G.Dist(r.spot)
            out[#out + 1] = string.format("run %s (%s): phase %s, %s yd%s", r.spot.name or "?", tostring(r.spot.key), r.phase,
                d and tostring(math.floor(d)) or "?", r.paused and ", paused" or "")
            out[#out + 1] = string.format("  %d s, %d kills, %d XP, %d copper coins, %d copper vendor value", s.secs, s.kills, s.xp, s.coin, s.worth)
            for _, e in ipairs(G.RouteQuests(r)) do out[#out + 1] = string.format("  quest %d %s: %s", e.id, e.title, e.state) end
            for _, m in ipairs(G.MobList(r)) do out[#out + 1] = string.format("  mob %d %s: %d kills, %d copper", m.npc, m.name, m.n, m.coin + m.worth) end
        end
        if OMQ.ShowReport then OMQ:ShowReport(out) else for _, l in ipairs(out) do print(l) end end
        return
    end
    if OMQ.GrindUI then OMQ.GrindUI:Open() end
end, "Grind Run: /omq grind [start|pause|end|diag]")
