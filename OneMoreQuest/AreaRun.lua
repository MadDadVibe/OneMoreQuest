-- One More Quest: Area Run (decision 491)
-- The Area Run icon of the check bar opens a window with the zones: I pick one (my zone first) and OMQ plans one way
-- through every quest of that zone I can do: the quests of my log that belong to the zone, every quest whose giver
-- stands in the zone, and the follow-ups that open on the way. A quest counts when it is turned in; the bar shows
-- "Area Run: 4/23". The tracker card has a green frame.
--   Which quests: giver in the zone (or in my log with giver, objectives or turn-in in the zone), my faction, race and
--   class, never done, at most LEVEL_ABOVE levels above me (a follow-up of a chain LEVEL_FOLLOW, decision 625), NOT grey (a grey pre-quest stays when a quest of the zone
--   needs it), never repeatable, from a profession, reputation or in a dungeon; from an item only when a named mob
--   of the zone drops it (decision 508: the pick up stop is at the mob). Elite quests stay in, also alone. Quests of a higher level join the run when I level up.
--   Quests that start outside the zone are no stops. A quest outside whose follow-ups (or objectives) are in the zone
--   is a hint: as soon as I am in the same zone or city as its giver, a card names it with the number of quests it
--   opens in the run's zone; "Add" puts it (and what it opens) into the run and the main arrow to its giver.
--   Turn-ins outside the zone (a capital city) come at the end, unless a follow-up needs them earlier.
--   The quest log: never more quests picked up than there is room; the next pick up waits for a turn-in.
--   Order (decision 584): whole quests go into the way one by one where they make it least longer (four variants)
--   next to the nearest-stop order, each improved (reversing parts, moving one to three stops, the objective area that
--   lies best on the way); the shortest wins, counted on the ways over the land of Path.lua. The preview shows the
--   quick order at once and the better one after a few frames (A.SLICE ms per frame).
-- In a group the dad who starts plans the route from his log and sends it to the others (as the Quest Run, the RN
-- messages carry the kind "area" and the zone); a quest some dad does not carry gets a pick up stop.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local A = {}
OMQ.AreaRun = A

A.LEVEL_ABOVE = 2
A.LEVEL_FOLLOW = 4        -- a follow-up of a chain (it has pre-quests) joins up to 4 levels above me (decision 625)
A.MAX_DEPTH = 12
A.HINT_TICK = 2           -- seconds between the hint checks
A.HINT_SHOW = 25          -- seconds a hint card stays
A.BUDGET = 120            -- milliseconds the improvement may take at most (while the run goes)
A.BUDGET_PLAN = 400       -- milliseconds of work one improvement of a new plan may take (decision 584)
A.SLICE = 8               -- milliseconds of planning per frame before the next frame goes on (decision 584)
A.ALTS = 4                -- objective areas a stop may switch between

local function R() return OMQ.QuestRun end
local function NQ() return OMQ.NextQuest end
local function data(id) return OMQ.QuestPlaces and OMQ.QuestPlaces[id] end
local function has(flags, b) return flags ~= nil and math.floor(flags / b) % 2 == 1 end
-- the highest quest level the run takes for this quest (decision 625): follow-ups of a chain up to LEVEL_FOLLOW above
-- me, so that the way can take the chain steps before them early (Rumblings of Discontent -> Rise Up! -> Death to the
-- Executioner lies in the middle of Break Their Chains)
function A.MaxLevel(d, level)
    local follow = (d[10] and #d[10] > 0) or (d[11] and #d[11] > 0)
    return level + (follow and A.LEVEL_FOLLOW or A.LEVEL_ABOVE)
end
local function isSecret(v) return issecretvalue and issecretvalue(v) end
local function number(v) return type(v) == "number" and not isSecret(v) end
local function contains(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end
local function ever(id) return NQ().EverDone(id) end

----------------------------------------------------------------------
-- Zones
----------------------------------------------------------------------
local zoneSet
local function zones()
    if not zoneSet then
        zoneSet = {}
        for _, z in ipairs(OMQ.QuestZones or {}) do zoneSet[z[1]] = z end
    end
    return zoneSet
end
A.CITY = { [1453] = "Stormwind City", [1454] = "Orgrimmar", [1455] = "Ironforge", [1456] = "Thunder Bluff",
           [1457] = "Darnassus", [1458] = "Undercity" }

local function mapInfo(map)
    if not (map and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, i = pcall(C_Map.GetMapInfo, map)
    if ok and type(i) == "table" then return i end
    return nil
end

-- the zone (or capital city) a map belongs to: the map itself or the first parent that is one
function A.ZoneOf(map)
    local z = zones()
    local m, guard = map, 0
    while m and guard < 6 do
        if z[m] or A.CITY[m] then return m end
        local i = mapInfo(m)
        local p = i and i.parentMapID
        if not number(p) or p == 0 or p == m then break end
        m, guard = p, guard + 1
    end
    return map
end

function A.MyZone()
    local pos = NQ().MyPos()
    return pos and pos.map and A.ZoneOf(pos.map) or nil
end

function A.ZoneName(zone)
    local i = mapInfo(zone)
    if i and type(i.name) == "string" and i.name ~= "" and not isSecret(i.name) then return i.name end
    local z = zones()[zone]
    return (z and z[5]) or A.CITY[zone] or ("zone " .. tostring(zone))
end

local function inZone(spots, zone)
    for _, s in ipairs(spots or {}) do if s[1] == zone then return true end end
    return false
end
A.InZone = inZone

-- where a quest starts: its giver, else the named mob that drops it (decision 508)
local function starts(id, d) return (d and d[7]) or NQ().Starts(id, true) end
-- does a quest belong to the zone? giver, objectives or turn-in there
local function touches(d, zone) return inZone(d[7], zone) or inZone(d[9], zone) or inZone(d[8], zone) end

----------------------------------------------------------------------
-- Places
----------------------------------------------------------------------
local function placeOf(spot)
    local w = NQ().World(spot)
    if not w then return nil end
    return { a = w[1], b = w[2], inst = w[3], map = spot[1], w = spot[4] or 1 }
end
-- the spots in the zone when there are any
local function local_(spots, zone)
    local inside = {}
    for _, s in ipairs(spots or {}) do if s[1] == zone then inside[#inside + 1] = s end end
    if #inside > 0 then return inside end
    return spots or {}
end
local function bestPlace(spots, from, zone)
    local best, bd
    for _, s in ipairs(local_(spots, zone)) do
        local p = placeOf(s)
        if p then
            local dd = from and R().Dist(from, p) or 0
            if not bd or dd < bd then best, bd = p, dd end
        end
    end
    return best
end
local function objPlace(spots, from, zone)
    local list = {}
    for _, s in ipairs(local_(spots, zone)) do list[#list + 1] = s end
    if #list == 0 then return nil end
    table.sort(list, function(x, y) return (x[4] or 1) > (y[4] or 1) end)
    local top = list[1][4] or 1
    local good = {}
    for _, s in ipairs(list) do if (s[4] or 1) * 2.5 >= top then good[#good + 1] = s end end
    -- the other good areas: the order takes the one that lies best on the way (decision 584)
    local alts = {}
    for _, s in ipairs(good) do
        if #alts >= A.ALTS then break end
        local p = placeOf(s)
        if p then alts[#alts + 1] = p end
    end
    return bestPlace(good, from, zone), (#alts > 1) and alts or nil
end
-- Learned objective places (decision 620): for a quest whose data has no objective place (A Boar's Delight: its plants
-- have no known spots) the game's own point of the quest on the map is saved once the quest is in my log with open
-- objectives, account wide in OMQ.db.learnedObj[qid] = { map, x, y } (map percent). It only fills that gap: data
-- places always win.
local function gamePoint(qid, map)
    if not (map and C_QuestLog and C_QuestLog.GetQuestsOnMap) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
    if not ok or type(list) ~= "table" then return nil end
    for _, q in ipairs(list) do
        if type(q) == "table" and q.questID == qid and number(q.x) and number(q.y) then return q.x * 100, q.y * 100 end
    end
end
function A.Learned(id)
    local l = OMQ.db and OMQ.db.learnedObj and OMQ.db.learnedObj[id]
    if type(l) == "table" and number(l[1]) and number(l[2]) and number(l[3]) then return { { l[1], l[2], l[3], 1 } } end
    return nil
end
-- the objective spots of a quest: the data's, else the learned ones
-- fix 621: a quest with an objective the data has no place for (OMQ.ObjPartial) takes both, the learned one first
function A.ObjSpots(id, d)
    if d and d[9] and OMQ.ObjPartial and OMQ.ObjPartial[id] then
        local l = A.Learned(id)
        if not l then return d[9] end
        local t = { l[1] }
        for _, s in ipairs(d[9]) do t[#t + 1] = s end
        return t
    end
    if d and d[9] then return d[9] end
    return A.Learned(id)
end
-- learns the point of every log quest without objective places that still has open objectives; maps = where to look
-- (the run's zone, the map I stand on). Returns how many were learned now.
function A.Learn(log, maps)
    if not OMQ.db then return 0 end
    local CQ = C_QuestLog
    local n = 0
    for id in pairs(log or {}) do
        local d = data(id)
        if type(id) == "number" and d and (not d[9] or (OMQ.ObjPartial and OMQ.ObjPartial[id])) and not NQ().IsComplete(id) and R().OpenObjective(id) then
            for _, map in ipairs(maps or {}) do
                local x, y = gamePoint(id, map)
                if x then
                    OMQ.db.learnedObj = OMQ.db.learnedObj or {}
                    local old = OMQ.db.learnedObj[id]
                    if not (old and old[1] == map and math.abs(old[2] - x) < 0.5 and math.abs(old[3] - y) < 0.5) then
                        OMQ.db.learnedObj[id] = { map, math.floor(x * 10 + 0.5) / 10, math.floor(y * 10 + 0.5) / 10 }
                        n = n + 1
                    end
                    break
                end
            end
        end
    end
    return n
end

-- the game's own point of a log quest on the zone's map (quests the data does not know)
local function zonePoint(qid, zone)
    if not (zone and C_QuestLog and C_QuestLog.GetQuestsOnMap) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestsOnMap, zone)
    if not ok or type(list) ~= "table" then return nil end
    for _, q in ipairs(list) do
        if type(q) == "table" and q.questID == qid and number(q.x) and number(q.y) then
            return placeOf({ zone, q.x * 100, q.y * 100, 1 })
        end
    end
end

----------------------------------------------------------------------
-- Givers that will not talk to me (decision 649)
----------------------------------------------------------------------
-- Data/QuestGivers.lua names the NPCs that give and take each quest and their reputation faction. A quest whose giver
-- (or turn-in NPC) I am below Neutral with is no pick up (Korsa in Azshara wants Neutral with Timbermaw Hold). NPCs the
-- data knows no faction for are learned: a giver I target, hover or see the nameplate of with a red or orange reaction
-- is closed for this character until I see him yellow or green again (OMQ.db.unfriendly[player GUID][npc id]).
A.NEUTRAL = 4
local standCache = {}
local clanCache, clanAt          -- the clan of the rival pairs (decision 955)
function A.Standing(fid)
    if standCache[fid] then return standCache[fid] end
    local st
    local CR = C_Reputation
    if CR and CR.GetFactionDataByID then
        local ok, f = pcall(CR.GetFactionDataByID, fid)
        if ok and type(f) == "table" and type(f.reaction) == "number" and f.reaction > 0 then st = f.reaction end
    end
    if not st and GetFactionInfoByID then
        local ok, _, _, v = pcall(GetFactionInfoByID, fid)
        if ok and type(v) == "number" and v > 0 then st = v end
    end
    if st then standCache[fid] = st; return st end
    if OMQ.RepLow and OMQ.RepLow[fid] then return A.NEUTRAL - 1 end       -- every race starts below Neutral there
    return nil
end
function A.ForgetStandings() standCache = {}; clanCache = nil end

function A.ClosedNpcs()
    if not OMQ.db then return {} end
    local k = (UnitGUID and UnitGUID("player")) or "?"
    OMQ.db.unfriendly = OMQ.db.unfriendly or {}
    OMQ.db.unfriendly[k] = OMQ.db.unfriendly[k] or {}
    return OMQ.db.unfriendly[k]
end

-- all of these NPCs closed to me: their faction below Neutral, or each one learned red/orange
local function closed(npcs, fid)
    if fid then
        local st = A.Standing(fid)
        if st and st < A.NEUTRAL then return true end
    end
    if not npcs or #npcs == 0 then return false end
    local l = A.ClosedNpcs()
    for _, n in ipairs(npcs) do if not l[n] then return false end end
    return true
end

-- "giver" or "turnin" when that NPC will not talk to me, else false
function A.Unfriendly(id)
    local g = OMQ.QuestGivers and OMQ.QuestGivers[id]
    if not g then return false end
    if g[1] and closed(g[1], g[3]) then return "giver" end
    if g[2] and closed(g[2], g[4]) then return "turnin" end
    return false
end

----------------------------------------------------------------------
-- Rival clans (decision 955)
----------------------------------------------------------------------
-- Desolace's Magram (93) and Gelkis (92): every kill for one costs standing with the other, so a run takes the quests
-- of one clan only (OMQ.ClanQuests from Data/QuestFixes.lua). The clan is the one I already work for (a quest of it in
-- my log or done), else the one I stand higher with, else the Magram (the Gelkis chain sends to Ongeku in the Swamp of
-- Sorrows).
A.CLAN_DEFAULT = 93
local function standValue(fid)
    local CR = C_Reputation
    if CR and CR.GetFactionDataByID then
        local ok, f = pcall(CR.GetFactionDataByID, fid)
        if ok and type(f) == "table" and number(f.currentStanding) then return f.currentStanding end
    end
    if GetFactionInfoByID then
        local ok, _, _, _, _, _, _, v = pcall(GetFactionInfoByID, fid)   -- name, text, standing, min, max, value
        if ok and number(v) then return v end
    end
    return nil
end
A.StandValue = standValue
-- the clan of a rival pair this character goes with, and why ("quest", "standing", "default")
function A.Clan(fid)
    local rivals = OMQ.ClanRivals or {}
    local other = rivals[fid]
    if not other then return fid, "none" end
    local key = math.min(fid, other)
    local t = GetTime and GetTime() or 0
    if clanCache and clanAt and t - clanAt < 1 and clanCache[key] then return clanCache[key][1], clanCache[key][2] end
    if not clanCache or not clanAt or t - clanAt >= 1 then clanCache, clanAt = {}, t end
    local log = R() and R().MyLog and R().MyLog() or {}
    local work = {}
    for q, f in pairs(OMQ.ClanQuests or {}) do
        if (f == fid or f == other) and (log[q] or ever(q)) then work[f] = (work[f] or 0) + 1 end
    end
    local pick, why
    if (work[fid] or 0) ~= (work[other] or 0) then
        pick, why = ((work[fid] or 0) > (work[other] or 0)) and fid or other, "quest"
    else
        local a, b = standValue(fid), standValue(other)
        if a and b and a ~= b then pick, why = (a > b) and fid or other, "standing"
        else
            pick, why = (fid == A.CLAN_DEFAULT or other == A.CLAN_DEFAULT) and A.CLAN_DEFAULT or key, "default"
        end
    end
    clanCache[key] = { pick, why }
    return pick, why
end
-- a quest of the rival clan I do not go with
function A.OtherClan(id)
    local f = OMQ.ClanQuests and OMQ.ClanQuests[id]
    if not f then return false end
    return A.Clan(f) ~= f
end
function A.ForgetClan() clanCache = nil end
-- a clan quest that wants more standing than I have (decision 958: the Valley of Bones wants Honored = 9000); the run's
-- own quests reach Friendly, so only a higher need waits
function A.ClanShort(id)
    local need = OMQ.ClanNeed and OMQ.ClanNeed[id]
    local f = OMQ.ClanQuests and OMQ.ClanQuests[id]
    if not (need and f) then return false end
    return (standValue(f) or 0) < need
end
-- the way to Friendly (958): Carved Centaur Totems from the Kolkar, then Buying Friendship of my clan (+3000 standing)
-- before the kills of "Magram Alliance"/"Gelkis Alliance"; these three go into the run at any level
A.NO_CAP = { [93225] = true, [94872] = true, [94873] = true }
A.CLAN_FIRST = { [1367] = 94872, [1368] = 94873 }       -- its kill stops wait for this turn-in
-- a quest drop to look out for while a run quest is worked on (958): The Burning of Spirits kills the Burning Blade
-- that drop the Flayed Demon Skin, which starts The Corrupter
A.DROP_TIPS = { [1435] = { quest = 1480, item = "Flayed Demon Skin" } }
function A.DropTip(qid)
    local t = A.DROP_TIPS[qid]
    if not t or ever(t.quest) then return nil end
    local log = R() and R().MyLog and R().MyLog() or {}
    if log[t.quest] then return nil end
    return string.format("may drop: %s (starts %s)", t.item, R().Title(t.quest))
end
-- the clan quests of a zone that wait for a higher standing: { n, faction, need }
function A.ClanWaiting(zone)
    local n, fac, need = 0, nil, nil
    for id, f in pairs(OMQ.ClanQuests or {}) do
        local d = data(id)
        if d and inZone(starts(id, d), zone) and not ever(id) and A.ClanShort(id) and not A.OtherClan(id) then
            n, fac, need = n + 1, f, math.max(need or 0, OMQ.ClanNeed[id])
        end
    end
    return n, fac, need
end

----------------------------------------------------------------------
-- Quests
----------------------------------------------------------------------
-- may I take this quest some day? faction, race, class, no excluding quest done (not the level)
function A.ForMe(id, who, log)
    local d = data(id)
    if not d then return true end
    if d[4] and who.fac and d[4] ~= who.fac then return false end
    if d[5] and who.race and not contains(d[5], who.race) then return false end
    if d[6] and who.class and not contains(d[6], who.class) then return false end
    for _, p in ipairs(d[12] or {}) do if ever(p) or (log and log[p]) then return false end end
    return true
end
local function excluded(d, id)
    local clan = id and OMQ.ClanQuests and OMQ.ClanQuests[id]
    if has(d[13], 1) then return true end
    if has(d[13], 2) and not clan then return true end          -- a clan's standing is checked below (958)
    if clan and A.ClanShort(id) then return true end
    if id and OMQ.QuestHidden and OMQ.QuestHidden(id) then return true end    -- removed, or its event is not on (decision 708)
    if id and A.Unfriendly(id) then return true end    -- giver or turn-in NPC will not talk to me (649)
    if id and A.OtherClan(id) then return true end     -- the rival clan's side (955)
    if d[7] then return has(d[13], 4) end
    return not (id and NQ().Drop(id))              -- from an item: only a named mob's drop (508)
end

-- ctx = { zone, pos, log, who, allow, quests = { [id] = entry }, order = { id }, fail = { [id] = blocker | false },
--         later = { [id] = true } }
-- entry = { id, goal = "turnin", pick, obj, turnin, follow, needs = { id }, late = turn-in outside the zone }
local resolve
local function needsOf(ctx, d, visiting, depth)
    local needs = {}
    for _, p in ipairs(d[10] or {}) do                       -- all of them
        if not ever(p) then
            if not resolve(ctx, p, visiting, depth + 1) then return nil, ctx.fail[p] end
            if ctx.quests[p] then needs[#needs + 1] = p end
        end
    end
    if d[11] and #d[11] > 0 then                             -- one of them
        for _, p in ipairs(d[11]) do if ever(p) then return needs end end
        for _, p in ipairs(d[11]) do if ctx.quests[p] then needs[#needs + 1] = p; return needs end end
        local blocker
        for _, p in ipairs(d[11]) do
            if resolve(ctx, p, visiting, depth + 1) then
                if ctx.quests[p] then needs[#needs + 1] = p end
                return needs
            end
            blocker = blocker or ctx.fail[p]
        end
        return nil, blocker
    end
    return needs
end

local function fail(ctx, id, blocker)
    ctx.fail[id] = blocker or false
    return false
end

function resolve(ctx, id, visiting, depth)
    if ctx.quests[id] then return true end
    if ctx.fail[id] ~= nil then return false end
    if ever(id) then return true end
    if ctx.skip[id] then return fail(ctx, id) end                                  -- skipped: what needs it goes too
    if depth > A.MAX_DEPTH or visiting[id] then return false end
    local d = data(id)
    local inLog = ctx.log[id] and true or false
    if not d then return fail(ctx, id) end
    if not inLog then
        if not A.ForMe(id, ctx.who, ctx.log) or excluded(d, id) then return fail(ctx, id) end
        if (d[2] or 0) > ctx.who.level then ctx.later[id] = true; return fail(ctx, id) end
        if not inZone(starts(id, d), ctx.zone) and not ctx.allow[id] then return fail(ctx, id, id) end   -- starts outside the zone
    end
    if has(d[13], 8) and not NQ().IsComplete(id) then return fail(ctx, id) end     -- objectives in a dungeon
    local needs = {}
    if not inLog then
        visiting[id] = true
        local blocker
        needs, blocker = needsOf(ctx, d, visiting, depth)
        visiting[id] = nil
        if not needs then return fail(ctx, id, blocker) end
    end
    local e = { id = id, goal = "turnin", needs = needs }
    local from = ctx.pos
    if not inLog then e.pick = bestPlace(starts(id, d), from, ctx.zone); from = e.pick or from end
    local spots = A.ObjSpots(id, d)
    if not NQ().IsComplete(id) and spots then e.obj, e.alts = objPlace(spots, from, ctx.zone); from = e.obj or from end
    -- objectives that lie apart (663): one stop per open objective, each at its own best area
    if not NQ().IsComplete(id) and not A.IsEscort(id) then
        local at = from
        e.parts = R().PartPlaces(id, function(sp) return objPlace(sp, at, ctx.zone) end)
        if e.parts then e.obj, e.alts = e.parts[1].place, nil; from = e.parts[#e.parts].place end
    end
    -- objectives outside the zone (decision 709): on another continent the quest stays out of the run, in the same
    -- continent its objectives and its turn-in come at the end, like a turn-in outside the zone
    if not NQ().IsComplete(id) and (e.obj or e.parts) then
        local inside, far = false, false
        local function look(p)
            if not p then return end
            if p.map == ctx.zone then inside = true end
            if ctx.inst ~= nil and p.inst ~= nil and p.inst ~= ctx.inst then far = true end
        end
        look(e.obj)
        for _, pt in ipairs(e.parts or {}) do look(pt.place) end
        if far then ctx.far[id] = true; return fail(ctx, id) end
        local all = true
        for _, pt in ipairs(e.parts or {}) do if pt.place and pt.place.map ~= ctx.zone then all = false end end
        if not inside or not all then e.away = true end
    end
    e.turnin = bestPlace(d[8], from, ctx.zone)
    if not e.turnin then
        if inLog then e.follow = e.obj or zonePoint(id, ctx.zone) or ctx.pos; e.obj, e.parts = nil, nil
        else return fail(ctx, id) end
    end
    if e.turnin and e.turnin.map ~= ctx.zone then e.late = true end
    -- decision 958: a turn-in on another continent is no stop of the run - the quest counts once it is picked up and
    -- its objectives are done; the row says where to hand it in
    if e.turnin and ctx.inst ~= nil and e.turnin.inst ~= nil and e.turnin.inst ~= ctx.inst then
        e.farTurnin = e.turnin.map
        e.turnin = nil
        e.goal = (e.obj or e.parts) and "obj" or "pick"
    end
    ctx.quests[id] = e
    ctx.order[#ctx.order + 1] = id
    return true
end
A._resolve = resolve

-- the stops of an entry
local function addStops(ctx, e)
    local function stop(kind, place)
        if not place then return end
        local s = { qid = e.id, kind = kind, place = place, goal = e.goal or "turnin" }
        if kind == "p" and e.needs and #e.needs > 0 then s.needs = e.needs end
        if kind == "t" and (e.late or e.away or A.IsBuy(e.id)) then s.late = true end      -- bought items: at the end (622)
        if kind == "o" and e.away then s.late = true end                          -- objectives outside the zone (709)
        if kind == "o" and e.alts then
            s.alts = {}
            for _, p in ipairs(e.alts) do s.alts[#s.alts + 1] = p end
            local inside = false
            for k, p in ipairs(s.alts) do if p.a == place.a and p.b == place.b then s.alts[k] = place; inside = true end end
            if not inside then table.insert(s.alts, 1, place) end
        end
        ctx.stops[#ctx.stops + 1] = s
    end
    stop("p", e.pick)
    if e.follow then
        local s = { qid = e.id, kind = "w", place = e.follow, goal = "turnin" }
        ctx.stops[#ctx.stops + 1] = s
        return
    end
    if e.parts then                                    -- one stop per open objective (663)
        for _, p in ipairs(e.parts) do
            local s = { qid = e.id, kind = "o", place = p.place, goal = e.goal or "turnin", oi = p.oi, late = e.away or nil }
            if p.alts and #p.alts > 1 then
                s.alts = {}
                for _, x in ipairs(p.alts) do s.alts[#s.alts + 1] = x end
            end
            ctx.stops[#ctx.stops + 1] = s
        end
    else stop("o", e.obj) end
    -- decision 958: the kills for Friendly wait for Buying Friendship when that is in the run
    local first = A.CLAN_FIRST[e.id]
    if first and ctx.quests[first] then
        for _, x in ipairs(ctx.stops) do if x.qid == e.id and x.kind == "o" then x.wait = { first } end end
    end
    stop("t", e.turnin)
end

----------------------------------------------------------------------
-- Escort quests (decision 616)
----------------------------------------------------------------------
-- An escort (Data/EscortQuests.lua) is picked up only when the objectives of the run's quests around it are done:
-- within A.ESCORT_YD of its pick up or of the straight way from there to its turn-in. From the pick up the run goes
-- straight on to the escort's own next stops (its turn-in), nothing in between, unless that turn-in lies outside
-- the zone at the end.
A.ESCORT_YD = 250
-- quests whose items are bought or crafted (Data/BuyQuests.lua, decision 622): the turn-in waits at the end of the run
-- until the items are there
function A.IsBuy(id) return (OMQ.BuyQuests and OMQ.BuyQuests[id]) and true or false end
function A.BuyOpen(id) return A.IsBuy(id) and not NQ().IsComplete(id) end
-- the shopping list of a plan (decision 960): every item of the plan's quests that no mob or object gives
-- (Data/BuyQuests.lua OMQ.BuyItems) with how many the quests want, the same item summed; quests whose objectives are
-- done stay out. Returns { { itemID, n, plan, vendor } } (most expensive first) - plan = price per piece now.
function A.ShopItems(plan)
    local BI = OMQ.BuyItems or {}
    local sum, order, seen = {}, {}, {}
    for _, e in ipairs(plan and plan.quests or {}) do
        local id = e.id
        local lst = id and BI[id]
        if lst and not seen[id] and not NQ().IsComplete(id) then
            seen[id] = true
            for i = 1, #lst - 1, 2 do
                local item, n = lst[i], lst[i + 1] or 1
                if not sum[item] then sum[item] = 0; order[#order + 1] = item end
                sum[item] = sum[item] + n
            end
        end
    end
    local PC = OMQ.ProfCheck
    local out = {}
    for _, item in ipairs(order) do
        local p, from
        if PC and PC.Price then p, from = PC.Price(item) end
        out[#out + 1] = { itemID = item, n = sum[item], plan = p, vendor = (from == "vendor") or nil }
    end
    table.sort(out, function(a, b)
        local va, vb = (a.plan or 0) * a.n, (b.plan or 0) * b.n
        if va ~= vb then return va > vb end
        return a.itemID < b.itemID
    end)
    return out
end
function A.ShopKey(zone) return "arun:" .. tostring(zone) end
-- puts the items on the list "Area Run: <zone>" (the same zone's list is replaced); returns the list or nil
function A.MakeShopList(plan, zone)
    local S = OMQ.Shopping
    zone = zone or (plan and plan.zone)
    local items = A.ShopItems(plan)
    if not (S and S.Add) or #items == 0 then return nil end
    return S.Add({ key = A.ShopKey(zone), title = "Area Run: " .. A.ZoneName(zone), source = "arun", items = items })
end
-- moves the turn-ins of open buy quests, with every stop that waits for them, to the end (if the order stays valid)
function A.BuyLast(stops, free)
    local held, dep = {}, {}
    for _, s in ipairs(stops) do if s.kind == "t" and A.BuyOpen(s.qid) then held[s.qid] = true end end
    if not next(held) then return stops end
    local function waits(q) return held[q] or dep[q] end
    local more = true
    while more do                                        -- a quest that waits for a held turn-in goes along, whole
        more = false
        for _, s in ipairs(stops) do
            if not dep[s.qid] then
                local w = s.after and waits(s.after)
                for _, n in ipairs(s.needs or {}) do if n ~= s.qid and waits(n) then w = true end end
                if w then dep[s.qid] = true; more = true end
            end
        end
    end
    local front, back = {}, {}
    for _, s in ipairs(stops) do
        if dep[s.qid] or (held[s.qid] and s.kind == "t") then back[#back + 1] = s else front[#front + 1] = s end
    end
    for _, s in ipairs(back) do front[#front + 1] = s end
    if A.Valid(front, free) then return front end
    return stops
end

function A.IsEscort(id) return (OMQ.EscortQuests and OMQ.EscortQuests[id]) and true or false end

-- yards from p to the way a-b (a point when b is missing or on another continent)
function A.SegDist(p, a, b)
    if not (p and a) or p.inst ~= a.inst then return math.huge end
    if not b or b.inst ~= a.inst then return math.sqrt((p.a - a.a) ^ 2 + (p.b - a.b) ^ 2) end
    local da, db = b.a - a.a, b.b - a.b
    local len = da * da + db * db
    local t = len > 0 and (((p.a - a.a) * da + (p.b - a.b) * db) / len) or 0
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local x, y = a.a + t * da, a.b + t * db
    return math.sqrt((p.a - x) ^ 2 + (p.b - y) ^ 2)
end

function A.MarkEscorts(stops)
    local byQ = {}
    for _, s in ipairs(stops) do
        byQ[s.qid] = byQ[s.qid] or {}
        byQ[s.qid][s.kind] = s
    end
    for qid, k in pairs(byQ) do
        local p = k.p
        if p and A.IsEscort(qid) then
            local t = k.t
            local stop = t and not t.late and t.place or nil
            local clear, later = {}, { [qid] = true }
            local grew = true                              -- a follow-up of the escort cannot come before it, nor
            while grew do                                  -- the follow-ups of its follow-ups (fix 957, Bloodmaster's Ring)
                grew = false
                for _, s in ipairs(stops) do
                    if not later[s.qid] then
                        local w = s.after and later[s.after]
                        for _, n in ipairs(s.needs or {}) do if later[n] then w = true end end
                        if w then later[s.qid] = true; grew = true end
                    end
                end
            end
            later[qid] = nil
            for _, s in ipairs(stops) do
                if s.qid ~= qid and not later[s.qid] and (s.kind == "o" or s.kind == "w") and s.place then
                    local near = A.SegDist(s.place, p.place, stop or (t and t.place)) <= A.ESCORT_YD
                    for _, alt in ipairs(s.alts or {}) do
                        if not near and A.SegDist(alt, p.place, stop or (t and t.place)) <= A.ESCORT_YD then near = true end
                    end
                    if near then
                        local dup = false
                        for _, c in ipairs(clear) do if c == s.qid then dup = true end end
                        if not dup then clear[#clear + 1] = s.qid end
                    end
                end
            end
            table.sort(clear)
            p.clear = #clear > 0 and clear or nil
            -- straight on: pick up -> objectives -> turn-in, each glued to the next stop of the escort
            p.glue = (k.o or k.w or stop) and true or nil
            local o = k.o or k.w
            if o then o.glue = stop and true or nil end
        end
    end
end

----------------------------------------------------------------------
-- Kill places (decision 1022)
----------------------------------------------------------------------
-- Where a quest of the run kills mobs (Data/KillQuests.lua: kills, or items only mobs drop), the other objectives
-- within A.KILL_YD wait until that quest is picked up: both are done in one visit and the same mobs are not killed
-- twice (Riverglades: the Rotflesh Mushrooms of It Takes Guts lie in the cave of Might Makes Right, which opens only
-- at the end of the Sunnyglade chain). Only for a kill quest the run still picks up, and never when the wait makes a
-- loop (the kill quest needs the other quest first): then that wait goes. s.with = { qid } - after the pick up of those.
A.KILL_YD = 200
function A.Kills(s)
    local k = OMQ.KillQuests and OMQ.KillQuests[s.qid]
    if not k or s.kind ~= "o" then return false end
    if k == true or not s.oi then return true end
    for _, j in ipairs(s.oi) do for _, x in ipairs(k) do if x == j then return true end end end
    return false
end

local function placesOf(s)
    local t = { s.place }
    for _, x in ipairs(s.alts or {}) do t[#t + 1] = x end
    return t
end

-- can the stops be put in any order that keeps every rule and the room in the log (free)? (a loop: false)
function A.Ordered(stops, free)
    local rank = { p = 1, w = 2, o = 2, t = 3 }
    local total, open, left = {}, {}, {}
    for _, s in ipairs(stops) do
        total[s.qid] = (total[s.qid] or 0) + 1
        local o = open[s.qid] or { 0, 0, 0 }; open[s.qid] = o
        o[rank[s.kind]] = o[rank[s.kind]] + 1
        left[#left + 1] = s
    end
    local seen = {}
    local function all(n) return not total[n] or (seen[n] or 0) >= total[n] end
    local function may(s)
        for _, n in ipairs(s.needs or {}) do if not all(n) then return false end end
        for _, n in ipairs(s.wait or {}) do if not all(n) then return false end end
        for _, n in ipairs(s.clear or {}) do if open[n] and open[n][2] > 0 then return false end end
        for _, n in ipairs(s.with or {}) do if open[n] and open[n][1] > 0 then return false end end
        if s.after and open[s.after] and open[s.after][3] > 0 then return false end
        local o = open[s.qid]
        for k = 1, rank[s.kind] - 1 do if o[k] > 0 then return false end end
        return true
    end
    local room = free or math.huge
    while #left > 0 do
        local hit                                        -- what gives room back first, a pick up only with room
        for i, s in ipairs(left) do if s.kind ~= "p" and may(s) then hit = i; break end end
        if not hit and room > 0 then for i, s in ipairs(left) do if may(s) then hit = i; break end end end
        if not hit then return false end
        local s = table.remove(left, hit)
        if s.kind == "p" then room = room - 1 elseif s.kind == "t" then room = room + 1 end
        seen[s.qid] = (seen[s.qid] or 0) + 1
        local o = open[s.qid]; o[rank[s.kind]] = o[rank[s.kind]] - 1
    end
    return true
end

function A.MarkKills(stops, free)
    local picks, kills = {}, {}
    for _, s in ipairs(stops) do
        s.with = nil
        if s.kind == "p" then picks[s.qid] = true end
    end
    for _, s in ipairs(stops) do if picks[s.qid] and A.Kills(s) and s.place then kills[#kills + 1] = s end end
    if #kills == 0 then return end
    local pairs_ = {}                                   -- { stop, kill quest }
    for _, s in ipairs(stops) do
        if s.kind == "o" and s.place and not s.late then
            local mine = placesOf(s)
            for _, k in ipairs(kills) do
                if k.qid ~= s.qid then
                    local near = false
                    for _, a in ipairs(mine) do
                        for _, b in ipairs(placesOf(k)) do
                            if A.SegDist(a, b) <= A.KILL_YD then near = true; break end
                        end
                        if near then break end
                    end
                    if near then
                        local dup = false
                        for _, w in ipairs(s.with or {}) do if w == k.qid then dup = true end end
                        if not dup then s.with = s.with or {}; s.with[#s.with + 1] = k.qid; pairs_[#pairs_ + 1] = { s, k.qid } end
                    end
                end
            end
        end
    end
    if #pairs_ == 0 or A.Ordered(stops, free) then return end
    -- a loop: take the waits one by one and keep those that leave an order
    for _, s in ipairs(stops) do s.with = nil end
    for _, pr in ipairs(pairs_) do
        local s = pr[1]
        s.with = s.with or {}
        s.with[#s.with + 1] = pr[2]
        if not A.Ordered(stops, free) then
            table.remove(s.with)
            if #s.with == 0 then s.with = nil end
        end
    end
end

----------------------------------------------------------------------
-- Order: never more quests than the log holds
----------------------------------------------------------------------
-- free = room in the log now; a pick up takes a place, a turn-in gives one back
function A.Valid(stops, free)
    if not R()._valid(stops) then return false end
    local rest = false                   -- the pick ups outside the zone I chose come first (decision 510)
    for _, s in ipairs(stops) do
        if s.early then if rest then return false end else rest = true end
    end
    if not free then return true end
    local n = free
    for _, s in ipairs(stops) do
        if s.kind == "p" then n = n - 1; if n < 0 then return false end
        elseif s.kind == "t" then n = n + 1 end
    end
    return true
end

local function now() return debugprofilestop and debugprofilestop() or nil end

-- planning in the background (decision 584): a new plan is ordered in a coroutine, A.SLICE ms per frame; the time
-- the plan waits for the next frame does not count as work
local job = nil            -- { co, t0, done }
local waited = 0
local function clock()
    local c = now()
    return c and (c - waited) or nil
end
local function pause()
    if not job or coroutine.running() ~= job.co then return end
    local c = now()
    if not c or c - job.t0 < A.SLICE then return end
    coroutine.yield()
    local back = now() or c
    waited = waited + (back - c)
    job.t0 = back
end

-- ways between places, each counted once per plan
local function ways()
    local memo = {}
    return function(p, q)
        if not (p and q) then return 0 end
        local m = memo[p]
        if not m then m = {}; memo[p] = m end
        local v = m[q]
        if not v then v = R().Dist(p, q); m[q] = v end
        return v
    end
end
local function cost(d, pos, list)
    local c, prev = 0, pos
    for _, s in ipairs(list) do c = c + d(prev, s.place); prev = s.place end
    return c
end
-- every way tried gets its own stops (a stop may change its objective area)
local function clone(stops)
    local out = {}
    for i, s in ipairs(stops) do
        local c = {}
        for k, v in pairs(s) do c[k] = v end
        out[i] = c
    end
    return out
end

-- a pick up outside the zone of a quest I chose to add ("Pick up first", the hint card) comes before the zone
function A.MarkEarly(stops, zone, allow)
    for _, s in ipairs(stops or {}) do
        s.early = (s.kind == "p" and allow and allow[s.qid] and s.place and s.place.map and s.place.map ~= zone) and true or nil
    end
    return stops
end

-- the old first order: the pick ups I chose outside the zone first, then the nearest stop that may come now
-- (turn-ins outside the zone last)
function A.Nearest(pos, stops, free, d)
    d = d or ways()
    local left, out = {}, {}
    for _, s in ipairs(stops) do left[#left + 1] = s end
    local total, seen = {}, {}
    for _, s in ipairs(stops) do total[s.qid] = (total[s.qid] or 0) + 1 end
    local rank = { p = 1, w = 2, o = 2, t = 3 }
    local room = free or math.huge
    local open = {}            -- qid -> { [rank] = stops of that rank still left }
    for _, s in ipairs(stops) do
        local o = open[s.qid]
        if not o then o = { 0, 0, 0 }; open[s.qid] = o end
        o[rank[s.kind]] = o[rank[s.kind]] + 1
    end
    local glued                 -- escort (616): the stop just placed holds on to the next stop of its quest
    local function may(s)
        if glued and s.qid ~= glued then return false end
        for _, n in ipairs(s.clear or {}) do if open[n] and open[n][2] > 0 then return false end end
        for _, n in ipairs(s.needs or {}) do if total[n] and (seen[n] or 0) < total[n] then return false end end
        for _, n in ipairs(s.wait or {}) do if total[n] and (seen[n] or 0) < total[n] then return false end end   -- 630
        for _, n in ipairs(s.with or {}) do if open[n] and open[n][1] > 0 then return false end end    -- 1022
        local o, r = open[s.qid], rank[s.kind]
        for k = 1, r - 1 do if o[k] > 0 then return false end end      -- the quest's own stops in their order: p, o, t
        if s.kind == "p" and room <= 0 then return false end
        return true
    end
    local cur = pos
    while #left > 0 do
        local bi, bd, li, ld, ei, ed
        for i, s in ipairs(left) do
            if may(s) then
                local dd = d(cur, s.place)
                if s.early then
                    if not ed or dd < ed then ei, ed = i, dd end
                elseif s.late then
                    if not ld or dd < ld then li, ld = i, dd end
                elseif not bd or dd < bd then bi, bd = i, dd end
            end
        end
        bi = ei or bi or li
        if not bi and glued then glued = nil else
        if not bi then for i = 1, #left do out[#out + 1] = left[i] end break end   -- a loop in the data: keep the rest
        local s = table.remove(left, bi)
        out[#out + 1] = s
        glued = s.glue and s.qid or nil
        seen[s.qid] = (seen[s.qid] or 0) + 1
        local o = open[s.qid]; o[rank[s.kind]] = o[rank[s.kind]] - 1
        if s.kind == "p" then room = room - 1 elseif s.kind == "t" then room = room + 1 end
        cur = s.place
        end
    end
    return out
end

-- whole quests one after another into the way (decision 584): pick up, objectives and turn-in each at the place where
-- they make the way least longer; key decides which quest goes in first (pre-quests always before their follow-ups);
-- turn-ins outside the zone at the end unless a follow-up needs them. nil when the log room allows no order.
local RANK = { p = 1, w = 2, o = 2, t = 3 }
function A.Insert(pos, stops, free, key, d)
    d = d or ways()
    local byQ, qids, late, needed = {}, {}, {}, {}
    for _, s in ipairs(stops) do for _, n in ipairs(s.needs or {}) do needed[n] = true end; for _, n in ipairs(s.wait or {}) do needed[n] = true end end
    for _, s in ipairs(stops) do for _, n in ipairs(s.with or {}) do needed[n] = true end end
    for _, s in ipairs(stops) do
        if s.late and not needed[s.qid] then late[#late + 1] = s
        else
            if not byQ[s.qid] then byQ[s.qid] = {}; qids[#qids + 1] = s.qid end
            local l = byQ[s.qid]
            l[#l + 1] = s
        end
    end
    local kv = {}
    for _, q in ipairs(qids) do
        local l = byQ[q]
        table.sort(l, function(x, y) return RANK[x.kind] < RANK[y.kind] end)
        kv[q] = key(l, d, pos)
    end
    table.sort(qids, function(x, y) if kv[x] ~= kv[y] then return kv[x] < kv[y] end return x < y end)
    local route, placed = {}, {}
    local function ready(q)
        for _, s in ipairs(byQ[q]) do
            for _, n in ipairs(s.needs or {}) do if byQ[n] and not placed[n] then return false end end
            for _, n in ipairs(s.clear or {}) do if byQ[n] and not placed[n] then return false end end
            for _, n in ipairs(s.wait or {}) do if byQ[n] and not placed[n] then return false end end
            for _, n in ipairs(s.with or {}) do if byQ[n] and not placed[n] then return false end end
        end
        return true
    end
    while #qids > 0 do
        local k = 1
        for i, q in ipairs(qids) do if ready(q) then k = i; break end end
        local q = table.remove(qids, k)
        local lo = 0
        local block = byQ[q][1].glue and byQ[q] or nil       -- an escort (616): its stops as one block
        if block then
            local first, last, inner = block[1].place, block[#block].place, 0
            for i = 2, #block do inner = inner + d(block[i - 1].place, block[i].place) end
            local bj, bc
            for j = 0, #route do
                local a = j == 0 and pos or route[j].place
                local b = route[j + 1] and route[j + 1].place
                local add = d(a, first) + inner + (b and (d(last, b) - d(a, b)) or 0)
                if not bc or add < bc then
                    for i, s in ipairs(block) do table.insert(route, j + i, s) end
                    if A.Valid(route, free) then bj, bc = j, add end
                    for _ = 1, #block do table.remove(route, j + 1) end
                end
            end
            pause()
            if not bj then return nil end
            for i, s in ipairs(block) do table.insert(route, bj + i, s) end
            block = true
        end
        for _, s in ipairs(block and {} or byQ[q]) do
            local bj, bc
            for j = lo, #route do
                local a = j == 0 and pos or route[j].place
                local b = route[j + 1] and route[j + 1].place
                local add = d(a, s.place) + (b and (d(s.place, b) - d(a, b)) or 0)
                if not bc or add < bc then
                    table.insert(route, j + 1, s)
                    if A.Valid(route, free) then bj, bc = j, add end
                    table.remove(route, j + 1)
                end
            end
            pause()
            if not bj then return nil end
            table.insert(route, bj + 1, s)
            lo = bj + 1
        end
        placed[q] = true
    end
    local cur = #route > 0 and route[#route].place or pos
    while #late > 0 do
        local bi, bd
        for i, s in ipairs(late) do
            local first = true                 -- a quest's own stops in their order: objectives before the turn-in (709)
            for _, x in ipairs(late) do if x.qid == s.qid and RANK[x.kind] < RANK[s.kind] then first = false; break end end
            local dd = first and d(cur, s.place)
            if dd and (not bd or dd < bd) then bi, bd = i, dd end
        end
        local s = table.remove(late, bi)
        route[#route + 1] = s
        cur = s.place
    end
    if not A.Valid(route, free) then return nil end
    return route
end

-- which quest goes into the way first: the far ones, the near ones, the long ones, the order of the data
A.KEYS = {
    function(l, d, pos) return -d(pos, l[1].place) end,
    function(l, d, pos) return d(pos, l[1].place) end,
    function(l, d)
        local c = 0
        for i = 2, #l do c = c + d(l[i - 1].place, l[i].place) end
        return -c
    end,
    function() return 0 end,
}

-- the order of a new plan: the nearest-stop order and the ways built quest by quest, each improved; the shortest wins
function A.Order(pos, stops, free)
    local d = ways()
    local best = A.Improve(pos, A.Nearest(pos, clone(stops), free, d), free, 3, A.BUDGET_PLAN, d)
    local bc = cost(d, pos, best)
    for _, key in ipairs(A.KEYS) do
        pause()
        local r = A.Insert(pos, clone(stops), free, key, d)
        if r then
            r = A.Improve(pos, r, free, 3, A.BUDGET_PLAN, d)
            local c = cost(d, pos, r)
            if c < bc - 0.5 then best, bc = r, c end
        end
    end
    return A.BuyLast(best, free)
end

-- the quick order the preview shows at once while A.Order works in the background
function A.Quick(pos, stops, free)
    local d = ways()
    return A.BuyLast(A.Improve(pos, A.Nearest(pos, stops, free, d), free, 2, A.BUDGET, d), free)
end

-- reversing parts, moving one to three stops in a row and taking the objective area that lies best on the way while
-- the way gets shorter; the change is measured on the stops it touches only, within a time budget
-- stops that come before a stop marked for the end although they are not marked (decision 709): an improvement may
-- not make this more, so the stops for the end stay at the end
function A.LateBreaks(list)
    local n, seen = 0, false
    for _, s in ipairs(list) do
        if s.late then seen = true elseif seen then n = n + 1 end
    end
    return n
end
function A.Improve(pos, stops, free, passes, budget, d)
    local n = #stops
    if n < 3 then return stops end
    d = d or ways()
    local breaks = A.LateBreaks(stops)
    local function at(list, i) if i == 0 then return pos end local s = list[i]; return s and s.place end
    local best = cost(d, pos, stops)
    local t0 = clock()
    budget = budget or A.BUDGET
    local function late() return t0 and clock() - t0 > budget end
    for _ = 1, passes or 2 do
        local better = false
        for i = 1, n - 1 do
            if late() then return stops end
            pause()
            for j = i + 1, n do
                local a, b, c, e = at(stops, i - 1), at(stops, i), at(stops, j), at(stops, j + 1)
                local delta = d(a, c) - d(a, b) + (e and (d(b, e) - d(c, e)) or 0)
                if delta < -1 then
                    local t = {}
                    for k = 1, i - 1 do t[#t + 1] = stops[k] end
                    for k = j, i, -1 do t[#t + 1] = stops[k] end
                    for k = j + 1, n do t[#t + 1] = stops[k] end
                    local cc = cost(d, pos, t)
                    if cc < best - 0.5 and A.Valid(t, free) and A.LateBreaks(t) <= breaks then stops, best, better = t, cc, true end
                end
            end
        end
        for len = 1, 3 do
            local i = 1
            while i + len - 1 <= n do
                if late() then return stops end
                pause()
                local first, last = stops[i].place, stops[i + len - 1].place
                local p, q = at(stops, i - 1), at(stops, i + len)
                local gain = d(p, first) + (q and (d(last, q) - d(p, q)) or 0)
                local moved = false
                for j = 0, n do
                    if j < i - 1 or j >= i + len then                -- after stop j, not inside or right before the block
                        local a, b = at(stops, j), at(stops, j + 1)
                        local add = d(a, first) + (b and (d(last, b) - d(a, b)) or 0)
                        if add - gain < -1 then
                            local t = {}
                            for k = 1, j do if k < i or k >= i + len then t[#t + 1] = stops[k] end end
                            for k = i, i + len - 1 do t[#t + 1] = stops[k] end
                            for k = j + 1, n do if k < i or k >= i + len then t[#t + 1] = stops[k] end end
                            local cc = cost(d, pos, t)
                            if cc < best - 0.5 and A.Valid(t, free) and A.LateBreaks(t) <= breaks then stops, best, better, moved = t, cc, true, true; break end
                        end
                    end
                end
                if not moved then i = i + 1 end
            end
        end
        for i = 1, n do                                           -- objective areas (decision 584)
            local s = stops[i]
            if s.alts then
                local p, q = at(stops, i - 1), at(stops, i + 1)
                local cur = d(p, s.place) + (q and d(s.place, q) or 0)
                for _, x in ipairs(s.alts) do
                    local v = d(p, x) + (q and d(x, q) or 0)
                    if v < cur - 1 then s.place, cur, better = x, v, true end
                end
            end
        end
        best = cost(d, pos, stops)
        if not better then break end
    end
    return stops
end

-- the background planning: done(stops) gets the order of A.Order
local driver
function A.Job(pos, stops, free, done, order)
    local co = coroutine.create(function() return (order or A.Order)(pos, stops, free) end)   -- order: the Dungeon Run's (628)
    job = { co = co, t0 = now() or 0, done = done }
    if driver then driver:Show() end
end
local function step()
    local j = job
    if not j then return end
    j.t0 = now() or 0
    local ok, res = coroutine.resume(j.co)
    if not ok then
        if job == j then job = nil end
        OMQ:Error("arearun", res)
        return
    end
    if coroutine.status(j.co) == "dead" then
        if job == j then job = nil end
        j.done(res)
    end
end
A._step = step
function A.FinishJob() local n = 0; while job and n < 100000 do step(); n = n + 1 end end
function A.StopJob() job = nil end
function A.Busy() return job ~= nil end
driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self) if job then step() else self:Hide() end end)

-- the stops that wait for the end (decision 709, also after a /reload, which keeps no marks): a turn-in outside the
-- zone, a buy quest's turn-in, and the objectives and turn-in of a quest whose objectives lie outside the zone
function A.MarkLate(stops, zone)
    if not zone then return stops end
    local away = {}
    for _, s in ipairs(stops or {}) do
        if s.kind == "o" and s.place and s.place.map and s.place.map ~= zone then away[s.qid] = true end
    end
    for _, s in ipairs(stops or {}) do
        if s.kind == "t" then
            s.late = ((s.place and s.place.map and s.place.map ~= zone) or away[s.qid] or A.IsBuy(s.qid)) and true or nil
        elseif s.kind == "o" then
            s.late = away[s.qid] or nil
        end
    end
    return stops
end

-- the open stops of a running Area Run sorted again (QuestRun's clock calls it)
function A.Resort(pos, stops)
    local free = R().FreeSlots((R().MyLog()))
    local r = R():Run()
    if r and r.kind == "area" then A.MarkEarly(stops, r.zone, r.allow); A.MarkLate(stops, r.zone) end
    -- an order that breaks a rule (a stop learned its pre-quest, fix 618) is built anew first
    if not A.Valid(stops, free) then
        local fresh = A.Nearest(pos, stops, free)
        if A.Valid(fresh, free) or not A.Valid(stops) then stops = fresh end
    end
    return A.BuyLast(A.Improve(pos, stops, free, 1), free)
end

----------------------------------------------------------------------
-- The plan of a zone
----------------------------------------------------------------------
-- a quest outside the zone I can take now on the way to blocker (its own pre-quests may be outside too)
local function takeable(ctx, id, depth)
    depth = depth or 0
    if depth > 5 then return nil end
    local d = data(id)
    if not d or ever(id) or ctx.log[id] then return nil end
    if NQ().CanTake(id, ctx.who, ctx.log) then return id end
    for _, p in ipairs(d[10] or {}) do
        if not ever(p) then local t = takeable(ctx, p, depth + 1); if t then return t end end
    end
    for _, p in ipairs(d[11] or {}) do
        local t = takeable(ctx, p, depth + 1)
        if t then return t end
    end
    return nil
end

-- the same quest at several givers (exclusive, e.g. The Ashenvale Hunt in Orgrimmar, Thunder Bluff and the Crossroads):
-- one hint, at the giver nearest to me; none when one of them is in the run, in my log or done (decision 510)
local function sameQuest(id)
    local d = data(id)
    local out = { id }
    for _, x in ipairs(d and d[12] or {}) do
        local dx = data(x)
        if dx and dx[1] == d[1] then out[#out + 1] = x end
    end
    return out
end
-- opens = { [outside quest] = { [zone quest] = true } } -> hints sorted: most quests opened, then the nearest giver
function A.Hints(opens, ctx, pos)
    local taken = {}
    for id in pairs(ctx.quests) do taken[id] = true end
    for id in pairs(ctx.log) do taken[id] = true end
    for id in pairs(ctx.allow or {}) do taken[id] = true end
    local groups, seen = {}, {}
    local ids = {}
    for id in pairs(opens) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not seen[id] then
            local same = sameQuest(id)
            local blocked, set, best, bd, bmap = false, {}, nil, nil, nil
            for _, x in ipairs(same) do
                seen[x] = true
                if taken[x] or ever(x) then blocked = true end
                for q in pairs(opens[x] or {}) do set[q] = true end
            end
            for _, x in ipairs(same) do
                if (opens[x] or x == id) and not blocked then
                    local dx = data(x)
                    for _, g in ipairs(dx and dx[7] or {}) do
                        local p = placeOf(g)
                        -- decision 958: only givers on the run's continent (My Little Friends in the Swamp of Sorrows)
                        if p and ctx.inst ~= nil and p.inst ~= nil and p.inst ~= ctx.inst then p = nil end
                        if p then
                            local dd = pos and R().Dist(pos, p) or 0
                            if not bd or dd < bd then best, bd, bmap = { id = x, place = p }, dd, g[1] end
                        end
                    end
                end
            end
            if best then
                local itself = false
                for _, x in ipairs(same) do if set[x] then set[x] = nil; itself = true end end
                if itself then set[best.id] = true end
                local list = {}
                for q in pairs(set) do list[#list + 1] = q end
                table.sort(list)
                local n = #list
                groups[#groups + 1] = { id = best.id, map = bmap, place = best.place, opens = n, list = list,
                                        title = data(best.id)[1], dist = bd or 0 }
            end
        end
    end
    table.sort(groups, function(x, y)
        if x.opens ~= y.opens then return x.opens > y.opens end
        if math.abs(x.dist - y.dist) > 1 then return x.dist < y.dist end
        return x.id < y.id
    end)
    return groups
end

-- { stops, quests = { entry }, length, info, hints, kind = "area", zone, n }
-- info = { grey, later, unknown, inLog, new, free, logFull, skipped = { id } }
-- hint = { id, map, place, opens = number of quests of the zone it opens, list = { those quests }, title, dist }
function A.Build(zone, pos, log, who, skip, allow, members, noOrder, quick)
    who = who or NQ().Me()
    skip, allow, log = skip or {}, allow or {}, log or {}
    local ctx = { zone = zone, pos = pos, log = log, who = who, allow = allow, skip = skip, quests = {}, order = {}, stops = {},
                  fail = {}, later = {}, far = {} }
    local zp = placeOf({ zone, 50, 50, 1 })                  -- the continent of the zone (709)
    ctx.inst = zp and zp.inst
    local info = { grey = 0, later = 0, unknown = 0, inLog = 0, new = 0, skipped = {}, far = 0 }
    local blocked = {}           -- outside quest -> { zone quest = true }
    local function want(id)
        if skip[id] then info.skipped[#info.skipped + 1] = id; return end
        if resolve(ctx, id, {}, 0) then return true end
        local b = ctx.fail[id]
        if b then blocked[b] = blocked[b] or {}; blocked[b][id] = true end
    end
    -- the quests of my log that belong to the zone
    local ids = {}
    for id in pairs(log) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local d = data(id)
        if d then
            if touches(d, zone) then want(id) end
        elseif not skip[id] then
            local p = zonePoint(id, zone)
            if p then
                ctx.quests[id] = { id = id, goal = "turnin", needs = {}, follow = p }
                ctx.order[#ctx.order + 1] = id
            end
        end
    end
    -- every quest whose giver stands in the zone
    local grey = NQ().GreyBelow(who.level)
    local news = {}
    for id, d in pairs(OMQ.QuestPlaces or {}) do
        if inZone(starts(id, d), zone) and not log[id] then news[#news + 1] = id end
    end
    table.sort(news)
    for _, id in ipairs(news) do
        local d = data(id)
        if not ever(id) and not excluded(d, id) and not has(d[13], 8) and A.ForMe(id, who, log) then
            local ql = d[3] or 0
            if ql > 0 and ql < grey then info.grey = info.grey + 1
            elseif (ql > A.MaxLevel(d, who.level) and not A.NO_CAP[id]) or (d[2] or 0) > who.level then info.later = info.later + 1
            else want(id) end
        end
    end
    -- quests from outside that I chose to add (the hint card)
    local allowed = {}
    for id in pairs(allow) do allowed[#allowed + 1] = id end
    table.sort(allowed)
    for _, id in ipairs(allowed) do if not log[id] then want(id) end end
    -- hints: quests outside the zone that open quests of the zone, or whose objectives are in the zone
    local opens = {}             -- outside quest -> { zone quest = true }
    local function hint(outside, set)
        local id = takeable(ctx, outside)
        if id and not skip[id] and not allow[id] then
            opens[id] = opens[id] or {}
            for q in pairs(set) do opens[id][q] = true end
        end
    end
    for b, set in pairs(blocked) do hint(b, set) end
    for id, d in pairs(OMQ.QuestPlaces or {}) do
        if d[7] and not inZone(d[7], zone) and (inZone(d[9], zone) or inZone(d[8], zone)) and not log[id] and not ctx.quests[id] then
            local ql = d[3] or 0
            if not (ql > 0 and ql < grey) and NQ().CanTake(id, who, log) then hint(id, { [id] = true }) end   -- the quest itself counts
        end
    end
    local hints = A.Hints(opens, ctx, pos)
    for id in pairs(ctx.later) do if not ctx.quests[id] then info.later = info.later + 1 end end
    for id in pairs(ctx.far) do if not ctx.quests[id] then info.far = info.far + 1 end end
    -- in a group: a quest of my log some dad does not carry gets a pick up stop at its giver
    for _, u in ipairs(members or {}) do
        if u.quests then
            for _, id in ipairs(ctx.order) do
                local e = ctx.quests[id]
                local d = data(id)
                if e and not e.pick and not e.follow and not u.quests[id] and d and starts(id, d) then
                    e.pick = bestPlace(starts(id, d), ctx.pos, zone)
                end
            end
        end
    end
    for _, id in ipairs(ctx.order) do
        local e = ctx.quests[id]
        if e.pick then info.new = info.new + 1 else info.inLog = info.inLog + 1 end
        addStops(ctx, e)
    end
    A.MarkEscorts(ctx.stops)
    local free = R().FreeSlots(log)
    A.MarkKills(ctx.stops, free)                               -- decision 1022
    info.free = free
    info.logFull = info.new > free
    A.MarkEarly(ctx.stops, zone, allow)
    local stops                    -- a refresh sorts in the run; the preview shows the quick order until A.Order is done
    if noOrder then stops = ctx.stops elseif quick then stops = A.Quick(pos, ctx.stops, free) else stops = A.Order(pos, ctx.stops, free) end
    local list = {}
    for _, id in ipairs(ctx.order) do list[#list + 1] = ctx.quests[id] end
    return { stops = stops, quests = list, length = noOrder and 0 or R().PathCost(pos, stops), info = info, hints = hints,
             kind = "area", zone = zone, n = #list }
end

----------------------------------------------------------------------
-- The zones for the window
----------------------------------------------------------------------
-- how many quests a zone has for me now (a quick count without the chains): giver in the zone, not done, for me,
-- the level fits and not grey
function A.Count(zone, who, log)
    who = who or NQ().Me()
    log = log or (R().MyLog())
    local grey = NQ().GreyBelow(who.level)
    local n = 0
    for id, d in pairs(OMQ.QuestPlaces or {}) do
        if inZone(starts(id, d), zone) then
            if log[id] then n = n + 1
            elseif not ever(id) and not excluded(d, id) and not has(d[13], 8) and A.ForMe(id, who, log) then
                local ql = d[3] or 0
                if not (ql > 0 and ql < grey) and ql <= A.MaxLevel(d, who.level) and (d[2] or 0) <= who.level then n = n + 1 end
            end
        end
    end
    return n
end

-- { { zone, name, min, max, count, here } }: my zone first, then the zones of my faction that fit my level;
-- all = every zone of my faction
function A.ZoneList(all)
    local who = NQ().Me()
    local log = R().MyLog()
    local here = A.MyZone()
    local out, seen = {}, {}
    local function add(zone, min, max)
        if seen[zone] then return end
        seen[zone] = true
        out[#out + 1] = { zone = zone, name = A.ZoneName(zone), min = min, max = max, count = A.Count(zone, who, log), here = zone == here }
    end
    if here then
        local z = zones()[here]
        add(here, z and z[2], z and z[3])
    end
    local rest = {}
    for _, z in ipairs(NQ().Zones(who.fac)) do
        if all or (z[2] <= who.level + A.LEVEL_ABOVE and z[3] >= who.level - 2) then rest[#rest + 1] = z end
    end
    table.sort(rest, function(x, y) if x[2] ~= y[2] then return x[2] < y[2] end return x[1] < y[1] end)
    for _, z in ipairs(rest) do add(z[1], z[2], z[3]) end
    return out
end

----------------------------------------------------------------------
-- Preparing and starting
----------------------------------------------------------------------
local prep = nil      -- { zone, pos, log, titles, plan, skip, allow, members }
function A:Prep() return prep end

local function members()
    local m = NQ().Members()
    return m
end

-- the preview's plan gets its better order in the background (decision 584); the window shows it when it is done
local function plan()
    A.StopJob()
    prep.plan = A.Build(prep.zone, prep.pos, prep.log, nil, prep.skip, prep.allow, prep.members, nil, true)
    local p, pl = prep, prep.plan
    if #pl.stops < 3 then return pl end
    pl.busy = true
    A.Job(p.pos, pl.stops, pl.info and pl.info.free, function(stops)
        if prep ~= p or p.plan ~= pl then return end
        pl.stops, pl.busy = stops, nil
        pl.length = R().PathCost(p.pos, stops)
        OMQ:Fire("AREA_RUN_PLAN")
    end)
    return pl
end

function A:Prepare(zone)
    if not OMQ.QuestPlaces then OMQ:Print("Area Run: no quest data"); return nil end
    local pos = NQ().MyPos()
    if not pos then OMQ:Print("Area Run: no position here"); return nil end
    local log, titles = R().MyLog()
    prep = { zone = zone, pos = pos, log = log, titles = titles, skip = {}, allow = {}, members = members() }
    plan()
    return prep
end

-- the preview: leave out a quest and every quest that needs it
function A:SkipPlanned(qid)
    if not prep then return nil end
    prep.skip[qid] = true
    return plan()
end

-- the preview's "Pick up first": a quest outside the zone joins the plan, its pick up comes first (decision 510)
function A:AllowPlanned(qid)
    if not prep then return nil end
    prep.allow[qid] = true
    prep.skip[qid] = nil
    return plan()
end

-- the preview rows: one per quest, in the order of the way
function A.Rows(plan)
    local rows, first = {}, {}
    for i, s in ipairs(plan and plan.stops or {}) do if not first[s.qid] then first[s.qid] = i end end
    for _, e in ipairs(plan and plan.quests or {}) do
        local what
        if e.follow then what = "in your log - the game's map point"
        elseif e.pick and plan.zone and e.pick.map and e.pick.map ~= plan.zone then
            what = "pick it up first in " .. A.ZoneName(e.pick.map)
        elseif e.pick and #e.needs > 0 then what = "follow-up of " .. R().Title(e.needs[#e.needs])
        elseif e.pick then what = "pick it up"
        elseif e.obj then what = "in your log"
        else what = "in your log - turn it in" end
        if e.farTurnin then what = what .. ", hand it in later in " .. A.ZoneName(e.farTurnin) .. " (other continent)"
        elseif e.late then what = what .. ", turn-in outside the zone" end
        if e.away then what = what .. ", objectives outside the zone" end
        rows[#rows + 1] = { qid = e.id, what = what, elite = R().IsElite(e.id), new = e.pick ~= nil, first = first[e.id] or 1e9 }
    end
    table.sort(rows, function(a, b) return a.first < b.first end)
    return rows
end

function A:Start(plan)
    if A.Busy() then A.FinishJob() end              -- the better order first (decision 584)
    plan = plan or (prep and prep.plan)
    if not plan then return false end
    plan.members = prep and prep.members or {}
    plan.allow = prep and prep.allow or {}
    local ok = R():Start(plan)
    if ok then
        prep = nil
        A.hints = plan.hints or {}
        A.dismissed, A.shownIn = {}, {}
    end
    return ok
end

----------------------------------------------------------------------
-- While the run goes: new quests (level up, quests picked up outside the plan) and the hints
----------------------------------------------------------------------
A.hints, A.dismissed, A.shownIn = {}, {}, {}

local function areaRun()
    local r = R():Run()
    if r and r.kind == "area" and (not r.group or R():IsLeader()) then return r end
    return nil
end

-- plans the zone again from where I stand and adds what is new to the run (nothing that is in it goes)
function A.Refresh()
    local r = areaRun()
    if not r then return 0 end
    local pos = NQ().MyPos()
    if not pos then return 0 end
    A.DropUnfriendly()                                                          -- closed givers leave (649)
    local log = R().MyLog()
    pcall(A.Learn, log, { r.zone, pos.map ~= r.zone and pos.map or nil })      -- learned places (620)
    local skip = {}
    for id in pairs(r.skip or {}) do skip[id] = true end
    local plan = A.Build(r.zone, pos, log, nil, skip, r.allow or {}, r.members, true)
    A.hints = plan.hints or {}
    local add = {}
    for _, e in ipairs(plan.quests) do
        local q = r.quests[e.id]
        if not q or q.parked then add[e.id] = true end                      -- a parked quest comes back (649)
    end
    -- a new quest keeps every pre-quest it waits for, also one that is in the run already (fix 618), and the
    -- escort rules (616); the stops in the run get what the new plan knows about their pre-quests and escorts
    local stops, repaired = {}, false
    local known = {}
    for _, s in ipairs(plan.stops) do known[s.qid .. s.kind] = s end
    local function same(a, b)
        if #(a or {}) ~= #(b or {}) then return false end
        for i, v in ipairs(a or {}) do if b[i] ~= v then return false end end
        return true
    end
    for _, s in ipairs(r.stops) do
        local k = known[s.qid .. s.kind]
        if k and not r.group then
            if k.needs and #k.needs > 0 and not same(s.needs, k.needs) then s.needs = k.needs; repaired = true end
            if not same(s.clear, k.clear) then s.clear = k.clear; repaired = true end
            if (s.glue or nil) ~= (k.glue or nil) then s.glue = k.glue; repaired = true end
        end
    end
    local kills = {}                                   -- the waits at kill places (1022), per objective stop
    local function okey(s) return s.qid .. s.kind .. table.concat(s.oi or {}, ",") end
    for _, s in ipairs(plan.stops) do if s.kind == "o" then kills[okey(s)] = s end end
    for _, s in ipairs(r.stops) do
        local k = s.kind == "o" and kills[okey(s)]
        if k and not r.group and not same(s.with, k.with) then s.with = k.with; repaired = true end
    end
    -- a quest of the run that had no objective stop gets the one the plan knows now (a learned place, 620)
    local hasObj = {}
    for _, s in ipairs(r.stops) do if s.kind == "o" or s.kind == "w" then hasObj[s.qid] = true end end
    for _, s in ipairs(plan.stops) do
        local q = r.quests[s.qid]
        if s.kind == "o" and q and not q.done and not q.dropped and not q.objDone and not hasObj[s.qid] and not r.group then
            stops[#stops + 1] = { qid = s.qid, kind = "o", place = s.place, goal = s.goal or "turnin", oi = s.oi, wait = s.wait, with = s.with }
        end
    end
    for _, s in ipairs(plan.stops) do
        if add[s.qid] then
            stops[#stops + 1] = { qid = s.qid, kind = s.kind, place = s.place, goal = s.goal or "turnin", needs = s.needs, late = s.late,
                                  clear = s.clear, glue = s.glue, oi = s.oi, wait = s.wait, with = s.with }
        end
    end
    if #stops == 0 and not repaired then return 0 end
    return R():AddStops(stops)
end

-- the hint card's "Add": the quest and what it opens join the run, the main arrow goes to its giver
function A.TakeHint(h)
    local r = areaRun()
    if not (r and h) then return false end
    r.allow = r.allow or {}
    r.allow[h.id] = true
    A.dismissed[h.id] = true
    A.Refresh()
    if OMQ.Guide and h.place then
        OMQ.Guide:StartAt("Area Run: " .. R().Title(h.id), h.place.a, h.place.b, h.place.inst, "run", nil,
            { name = "pick up the quest", radius = R().PICK_RADIUS, qid = h.id })
    end
    return true
end
function A.DismissHint(h) if h then A.dismissed[h.id] = true end end

-- the hint for the zone I am in now: the one that opens the most quests (nil when none, or shown in this visit)
function A.HintHere(pos)
    local r = R():Run()
    if not (r and r.kind == "area") then return nil end
    pos = pos or NQ().MyPos()
    if not (pos and pos.map) then return nil end
    local here = A.ZoneOf(pos.map)
    if here == r.zone then return nil end
    local log
    for _, h in ipairs(A.hints or {}) do
        if not A.dismissed[h.id] and (h.map == here or h.map == pos.map) and not ever(h.id) then
            log = log or R().MyLog()
            if not log[h.id] then return h end
        end
    end
    return nil
end

local lastZone
function A.CheckHints()
    local r = R():Run()
    if not (r and r.kind == "area") then lastZone = nil; return nil end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return nil end
    if UnitOnTaxi and UnitOnTaxi("player") then return nil end
    local pos = NQ().MyPos()
    local here = pos and pos.map and A.ZoneOf(pos.map)
    if here ~= lastZone then lastZone = here; A.shownIn = {} end          -- a new visit: hints may show again
    local h = A.HintHere(pos)
    if not h or A.shownIn[h.id] then return nil end
    A.shownIn[h.id] = true
    if OMQ.AreaRunUI and OMQ.AreaRunUI.ShowHint then OMQ.AreaRunUI:ShowHint(h) end
    return h
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local pending
local function later(secs)
    if pending then return end
    pending = true
    C_Timer.After(secs or 2, function()
        pending = nil
        local ok, err = pcall(A.Refresh)
        if not ok then OMQ:Error("arearun", err) end
    end)
end
A._later = later

-- pick ups of the run whose giver (or turn-in NPC) will not talk to me leave it, with what waits for them (649);
-- they are not skipped: the next refresh brings them back once he talks to me
function A.DropUnfriendly()
    local r = areaRun()
    if not r then return 0 end
    local log = R().MyLog()
    local ids, list = {}, {}
    for _, s in ipairs(r.stops) do
        if s.kind == "p" and not log[s.qid] and not ids[s.qid] and A.Unfriendly(s.qid) then
            ids[s.qid] = true
            list[#list + 1] = s.qid
        end
    end
    if #list == 0 then return 0 end
    table.sort(list)
    return R():Park(list)
end

-- the diagnostics lines (649): quests of the zone left out because their giver or turn-in NPC will not talk to me
function A.ClosedReport(zone, out)
    local n, learnt = 0, 0
    for _ in pairs(A.ClosedNpcs()) do learnt = learnt + 1 end
    local rows = {}
    for id, d in pairs(OMQ.QuestPlaces or {}) do
        if zone and (inZone(starts(id, d), zone) or inZone(d[8], zone)) and not ever(id) then
            local why = A.Unfriendly(id)
            if why then
                n = n + 1
                local g = OMQ.QuestGivers[id]
                local f = g[why == "giver" and 3 or 4]
                rows[#rows + 1] = string.format("  %s (%d): %s%s", R().Title(id), id, why == "giver" and "giver" or "turn-in NPC",
                    f and string.format(" below Neutral with faction %d (standing %s)", f, tostring(A.Standing(f))) or " seen red/orange")
            end
        end
    end
    table.sort(rows)
    out[#out + 1] = string.format("closed givers: %d quests left out, %d NPCs learned red/orange", n, learnt)
    for k = 1, math.min(#rows, 10) do out[#out + 1] = rows[k] end
end

-- a quest NPC I see: learn whether he talks to me (649); true when that changed
local giverIndex
function A.SeeUnit(unit)
    if not (UnitExists and UnitExists(unit)) then return false end
    if UnitIsPlayer and UnitIsPlayer(unit) then return false end
    local g = UnitGUID and UnitGUID(unit)
    if g == nil or (issecretvalue and issecretvalue(g)) or type(g) ~= "string" then return false end
    local kind, n = g:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    n = tonumber(n)
    if kind ~= "Creature" or not n then return false end
    if not giverIndex then
        giverIndex = {}
        for _, q in pairs(OMQ.QuestGivers or {}) do
            for k = 1, 2 do for _, x in ipairs(q[k] or {}) do giverIndex[x] = true end end
        end
    end
    if not giverIndex[n] then return false end
    local rc = UnitReaction and UnitReaction(unit, "player")
    if rc == nil or (issecretvalue and issecretvalue(rc)) or type(rc) ~= "number" then return false end
    local l = A.ClosedNpcs()
    local bad = (rc < A.NEUTRAL) or nil
    if l[n] == bad then return false end
    l[n] = bad
    return true
end

-- my standing with a faction of the data crossed Neutral (649): true when one did
local lastStand
function A.StandingsChanged()
    A.ForgetStandings()
    local now = {}
    for _, q in pairs(OMQ.QuestGivers or {}) do
        for k = 3, 4 do
            local f = q[k]
            if f and now[f] == nil then
                local st = A.Standing(f)
                now[f] = st ~= nil and st < A.NEUTRAL
            end
        end
    end
    local was = lastStand
    lastStand = now
    if not was then return false end
    for f, v in pairs(now) do if was[f] ~= nil and was[f] ~= v then return true end end
    return false
end

local function closedChanged()
    if not areaRun() then return end
    A.DropUnfriendly()
    later(1)
end
A._closedChanged = closedChanged

local seen = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "UPDATE_FACTION" }) do
    pcall(seen.RegisterEvent, seen, e)
end
seen:SetScript("OnEvent", function(_, event, unit)
    local ok, changed
    if event == "UPDATE_FACTION" then ok, changed = pcall(A.StandingsChanged)
    else ok, changed = pcall(A.SeeUnit, event == "PLAYER_TARGET_CHANGED" and "target" or event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or unit) end
    if ok and changed then closedChanged() end
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LEVEL_UP", "QUEST_ACCEPTED", "QUEST_POI_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
    local r = areaRun()
    if not r then return end
    if event == "QUEST_POI_UPDATE" then           -- the map points changed: plan again only when a place was learned (620)
        local pos = NQ().MyPos()
        local ok, n = pcall(A.Learn, R().MyLog(), { r.zone, pos and pos.map ~= r.zone and pos.map or nil })
        if ok and n and n > 0 then later(1) end
        return
    end
    later(event == "PLAYER_LEVEL_UP" and 3 or 2)
end)

OMQ:On("READY", function()
    pcall(A.StandingsChanged)                                            -- the first look at my standings (649)
    C_Timer.After(5, function() if areaRun() then later(1) end end)     -- the hints of a restored run
    C_Timer.NewTicker(A.HINT_TICK, function()
        local ok, err = pcall(A.CheckHints)
        if not ok then OMQ:Error("arearun", err) end
    end)
end)

OMQ:RegisterCommand("arun", function(arg)
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if arg == "off" or arg == "end" then
        local r = R():Run()
        if r and r.kind == "area" then R():End(); OMQ:Print("Area Run ended") else OMQ:Print("Area Run: no run active") end
        return
    end
    if arg == "diag" then
        local out = { "Area Run - diagnostics" }
        local zone = A.MyZone()
        out[#out + 1] = "zone: " .. (zone and (A.ZoneName(zone) .. " (" .. zone .. ")") or "none")
        local r = R():Run()
        if r and r.kind == "area" then
            local d, all = R():Counts()
            out[#out + 1] = string.format("run: %s, %d/%d done, %d stops open, %d hints", A.ZoneName(r.zone), d, all, #r.stops, #(A.hints or {}))
            for _, h in ipairs(A.hints or {}) do
                out[#out + 1] = string.format("  hint: %s in %s, opens %d", R().Title(h.id), A.ZoneName(h.map), h.opens)
            end
        end
        A.ClosedReport(r and r.kind == "area" and r.zone or zone, out)
        local c, why = A.Clan(93)
        out[#out + 1] = string.format("clans: %s (%s; standing Magram %s, Gelkis %s)", c == 93 and "Magram" or "Gelkis", why,
            tostring(standValue(93)), tostring(standValue(92)))
        if OMQ.ShowReport then OMQ:ShowReport(out) else for _, l in ipairs(out) do print(l) end end
        return
    end
    local zone = tonumber(arg)
    if not zone and arg ~= "" then
        for _, z in ipairs(OMQ.QuestZones or {}) do
            if z[5]:lower() == arg or A.ZoneName(z[1]):lower() == arg then zone = z[1] end
        end
    end
    if OMQ.AreaRunUI then OMQ.AreaRunUI:Open(zone) end
end, "Area Run: /omq arun [zone|off|diag] - one way through every quest of a zone")

----------------------------------------------------------------------
-- What turning in a quest opens (decision 656): the Area Run's card shows "opens N" behind the quest's level,
-- the hover lists the follow-ups with level and zone and the chain one step behind them
----------------------------------------------------------------------
A.OPENS_LINES = 10        -- lines of the follow-up hover at most
A.OPENS_CACHE = 2         -- seconds a counted quest is not counted again (the card is drawn four times a second)
local followIdx, opensCache = nil, {}
-- [pre-quest] = { quests that need it (all of the group or one of the single list) }
function A.FollowIndex()
    if followIdx then return followIdx end
    followIdx = {}
    for id, d in pairs(OMQ.QuestPlaces or {}) do
        for k = 10, 11 do
            for _, p in ipairs(d[k] or {}) do
                local l = followIdx[p]
                if not l then l = {}; followIdx[p] = l end
                if not contains(l, id) then l[#l + 1] = id end
            end
        end
    end
    for _, l in pairs(followIdx) do table.sort(l) end
    return followIdx
end
function A.ResetFollow() followIdx = nil; opensCache = {} end

-- the direct follow-ups of id for me: not done, not in my log, my faction, race and class, not repeatable;
-- the same quest at several givers (same name and level) counts once
function A.FollowUps(id, who, log)
    who = who or NQ().Me()
    local out, seen = {}, {}
    for _, f in ipairs(A.FollowIndex()[id] or {}) do
        local d = data(f)
        if d and f ~= id and not has(d[13], 1) and not ever(f) and not (log and log[f]) and A.ForMe(f, who, log) then
            local key = tostring(d[1]) .. "|" .. tostring(d[3])
            if not seen[key] then seen[key] = true; out[#out + 1] = f end
        end
    end
    return out
end

-- how many quests turning in id opens, counted at most every OPENS_CACHE seconds
function A.Opens(id)
    if not number(id) then return 0 end
    local now = GetTime and GetTime() or 0
    local c = opensCache[id]
    if c and now - c.t < A.OPENS_CACHE then return c.n end
    local ok, list = pcall(function() return A.FollowUps(id, nil, R().MyLog()) end)
    local n = ok and #list or 0
    opensCache[id] = { n = n, t = now }
    return n
end

-- the zone a quest starts in (or is turned in, when an item starts it)
local function zoneOfQuest(d)
    local s = (d[7] and d[7][1]) or (d[8] and d[8][1])
    return s and s[1] and A.ZoneName(A.ZoneOf(s[1])) or nil
end
-- what f needs besides pre: the other quests of its pre-quest group I have not done
local function alsoNeeds(f, pre)
    local d, out = data(f), {}
    for _, p in ipairs(d and d[10] or {}) do
        if p ~= pre and not ever(p) then out[#out + 1] = R().Title(p) end
    end
    return out
end
-- the hover's lines: { depth, qid, text = "Name [level]", zone, note, noteKind = "run" | "needs" }, at most OPENS_LINES;
-- more = how many did not fit
function A.OpensLines(id, who, log)
    who = who or NQ().Me()
    log = log or R().MyLog()
    local r = R() and R():Run()
    local inRun = function(f)
        local q = r and r.quests and r.quests[f]
        return q and not q.done and not q.dropped
    end
    local out, more = {}, 0
    local function add(depth, f, pre)
        if #out >= A.OPENS_LINES then more = more + 1; return end
        local d = data(f) or {}
        local line = { depth = depth, qid = f, zone = zoneOfQuest(d),
                       text = R().Title(f) .. (number(d[3]) and (" [" .. d[3] .. "]") or "") }
        local needs = alsoNeeds(f, pre)
        if #needs > 0 then line.note, line.noteKind = "also needs: " .. table.concat(needs, ", "), "needs"
        elseif inRun(f) then line.note, line.noteKind = "in this run", "run" end
        out[#out + 1] = line
    end
    for _, f in ipairs(A.FollowUps(id, who, log)) do
        add(1, f, id)
        for _, g in ipairs(A.FollowUps(f, who, log)) do add(2, g, f) end
    end
    return out, more
end

-- Quest log hover (decision 965): the game's quest log tooltip gets one line "Unlocks N quests" (direct follow-ups
-- for me, counted like the Area Run card's "opens N"), so turning in now or later can be decided at a glance;
-- a quest the data does not know gets no line
function A.UnlocksText(id)
    if not number(id) or not data(id) then return nil end
    local n = A.Opens(id)
    if n == 0 then return "Unlocks no quests", 0.6, 0.6, 0.6 end
    return ("Unlocks %d quest%s"):format(n, n == 1 and "" or "s"), 0.49, 0.78, 0.44
end
-- a quest of my log that is ready to turn in (its map pin is the "?")
function A.PinFinished(questID)
    if not number(questID) then return false end
    local CQ = C_QuestLog
    if CQ and CQ.ReadyForTurnIn then
        local ok, r = pcall(CQ.ReadyForTurnIn, questID)
        if ok and r ~= nil and not isSecret(r) then return r == true end
    end
    if CQ and CQ.IsComplete then
        local ok, r = pcall(CQ.IsComplete, questID)
        if ok and not isSecret(r) then return r == true end
    end
    return false
end
function A.QuestLogTip(button, questID)
    local tip = GameTooltip
    if not tip or (tip.GetOwner and tip:GetOwner() ~= button) then return false end
    local id = questID or (button and button.questID)
    local FM = OMQ.FollowUpMap
    if FM and FM.Show then pcall(FM.Show, button, id) end      -- the follow-ups' givers on the map (decision 968)
    local text, r, g, b = A.UnlocksText(id)
    if not text then return false end
    if FM and FM.ZoneNote and A.Opens(id) > 0 then
        local ok, note = pcall(FM.ZoneNote, id)
        if ok and note then text = text .. note end
    end
    tip:AddLine(text, r, g, b)
    tip:Show()
    return true
end
OMQ:On("READY", function()
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("QuestMapLogTitleButton.OnEnter", function(_, button, questID)
            pcall(A.QuestLogTip, button, questID)
        end, A)
        -- decision 970: the same on the world map's quest pins (Blizzard's QuestDataProvider); fix 971: not only the
        -- "?" of a finished quest, also the pin of a quest still in progress
        EventRegistry:RegisterCallback("MapCanvas.QuestPin.OnEnter", function(_, pin, questID)
            if type(questID) == "number" then pcall(A.QuestLogTip, pin, questID) end
        end, A)
    end
end)
