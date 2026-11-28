-- One More Quest: the journey report at level 60 (decision 770+)
-- Everything the counters of Stats/Tally.lua (and the session history, the dungeon XP visits, the auction helper's
-- earnings) know about the way from the first recorded level to 60, put together as chapters of one report.
-- At the ding 60 a snapshot is kept in the book (book.final), so the report stays the story of 1 to 60 and does not
-- grow with the play at 60. Below 60 the same report is built live ("So far").
-- Only ids and numbers are kept; names of zones, spells and items come from the game when the report is drawn, so a
-- German and an English client show the same report in their own language. Mob names stay as the client saw them.
-- A short form (title numbers and three highlights) travels to the dads with the journey card (message J6).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local R = {}
OMQ.JourneyReport = R
R.LEVEL = 60
R.VERSION = 1
R.OPEN_AFTER = 10            -- seconds after the ding before the report opens (out of combat)
R.MIN_FAST = 600             -- fastest level: only levels from 10 on and at least 10 minutes (quest turn-in stacks)
local CAPITALS = { [1454] = true, [1455] = true, [1453] = true, [1458] = true, [1457] = true, [1456] = true }

local function ok(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function num(v) return type(v) == "number" and ok(v) end
local function str(v) return type(v) == "string" and ok(v) and v ~= "" end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
local function pn(t, k) local p = t and t[k]; return type(p) == "table" and (p.n or 0) or 0 end
local function list(t)                -- a saved list may come back with string keys; give it in order
    local out = {}
    if type(t) ~= "table" then return out end
    for i = 1, #t do out[#out + 1] = t[i] end
    if #out == 0 then
        local keys = {}
        for k in pairs(t) do if tonumber(k) then keys[#keys + 1] = tonumber(k) end end
        table.sort(keys)
        for _, k in ipairs(keys) do out[#out + 1] = t[k] or t[tostring(k)] end
    end
    return out
end
local function lvlOf(t, l) return t and (t[l] or t[tostring(l)]) end
R._list = list

local function myGuid() local me = OMQ:GetSelf(); return me and me.guid end

----------------------------------------------------------------------
-- Building the report from a book (pure: everything it needs comes in)
-- extra = { history = { sessions... }, runs = { dungeon xp visits }, ah = { copper, sales }, name, fullName, class,
--           race, level }
----------------------------------------------------------------------
local function sessionsSum(history)
    local s = { n = 0, goldGained = 0, xpGained = 0, xpQuest = 0, xpDisc = 0, nearDeaths = 0, foodSeconds = 0,
                onlineSeconds = 0, fallDmg = 0, dmgMine = 0, fights = 0, greedRolls = 0, needRolls = 0 }
    for _, v in pairs(history or {}) do
        if type(v) == "table" then
            s.n = s.n + 1
            for k in pairs(s) do
                if k ~= "n" and num(v[k]) then s[k] = s[k] + v[k] end
            end
        end
    end
    return s
end
R._SessionsSum = sessionsSum

local function topOf(t, field)
    local bestK, bestV
    for k, v in pairs(t or {}) do
        local x = field and (type(v) == "table" and v[field]) or (not field and v)
        if num(x) and (not bestV or x > bestV or (x == bestV and tostring(k) < tostring(bestK))) then bestK, bestV = k, x end
    end
    return bestK, bestV
end

function R.Build(b, extra)
    if type(b) ~= "table" then return nil end
    extra = extra or {}
    local s = { v = R.VERSION, built = time() }
    local lv = b.levels or {}
    local reached = 0
    for k in pairs(lv) do local n = tonumber(k); if n and n > reached then reached = n end end
    local final = lvlOf(lv, R.LEVEL)
    local endT = final and final.t or time()
    local endSecs = final and final.secs or b.secs or 0

    -- title page
    local since = b.since or {}
    s.name, s.fullName, s.class, s.race = extra.name, extra.fullName, extra.class, extra.race
    s.level = extra.level or reached
    s.done = final and true or false
    s.fromLvl, s.fromT = since.lvl or 1, since.t
    s.endT = endT
    s.realDays = since.t and math.max(1, math.floor((endT - since.t) / 86400 + 0.5)) or nil
    local played = 0
    for _, d in pairs(b.days or {}) do if type(d) == "table" and (d.s or 0) > 0 then played = played + 1 end end
    s.days = played
    s.secs = endSecs
    s.afk = b.afk or 0
    s.city = OMQ.Tally and OMQ.Tally.CitySecs and call(OMQ.Tally.CitySecs, b) or 0
    s.kills = b.kills and b.kills.total or 0
    s.quests = count(b.quests)
    s.deaths = #list(b.deaths)
    s.dungeons = #list(b.dungeons)
    if final then
        s.dingMap = final.m
        s.dingWith = {}
        for _, g in ipairs(list(final.grp)) do
            local p = b.people and b.people[g]
            if p and str(p.nm) then s.dingWith[#s.dingWith + 1] = p.nm end
        end
    end

    -- the way: time per level, milestones, zones in order
    s.perLevel = {}
    local prev = 0
    local fast, slow
    for l = (since.lvl or 1) + 1, R.LEVEL do
        local e = lvlOf(lv, l)
        if e and num(e.secs) then
            local d = e.secs - prev
            s.perLevel[l] = d
            if l >= 10 and d >= R.MIN_FAST and (not fast or d < fast.s) then fast = { l = l, s = d } end
            if not slow or d > slow.s then slow = { l = l, s = d } end
            prev = e.secs
        end
    end
    s.fast, s.slow = fast, slow
    s.miles = {}
    for key, f in pairs(b.firsts or {}) do
        if type(f) == "table" and num(f.l) and not f.late then s.miles[#s.miles + 1] = { k = key, l = f.l, t = f.t, x = f.x } end
    end
    table.sort(s.miles, function(a, c) if a.l ~= c.l then return a.l < c.l end return (a.t or 0) < (c.t or 0) end)
    s.zones = {}
    for id, z in pairs(b.zones or {}) do
        if type(z) == "table" then s.zones[#s.zones + 1] = { id = tonumber(id) or id, l = z.l, t = z.t } end
    end
    table.sort(s.zones, function(a, c) return (a.t or 0) < (c.t or 0) end)

    -- combat
    local k = b.kills or {}
    s.mine, s.solo, s.fullbag = k.mine or 0, k.solo or 0, k.fullbag or 0
    s.color = {}
    for _, c in ipairs({ "gray", "green", "yellow", "orange", "red", "skull" }) do s.color[c] = pn(k.color, c) end
    s.elite = pn(k.rank, "elite") + pn(k.rank, "rareelite")
    s.rare = pn(k.rank, "rare") + pn(k.rank, "rareelite")
    s.boss = pn(k.rank, "boss")
    local bestType, bestTypeN
    for t, p in pairs(k.type or {}) do
        if t ~= "unknown" and t ~= "none" and t ~= "other" and pn(k.type, t) > (bestTypeN or 0) then bestType, bestTypeN = t, pn(k.type, t) end
    end
    s.topType, s.topTypeN = bestType, bestTypeN
    local mobId, mob
    for id, n in pairs(k.npc or {}) do
        if type(n) == "table" and n.rk ~= "boss" and (not mob or (n.n or 0) > (mob.n or 0)) then mobId, mob = id, n end
    end
    if mob then s.topMob = { id = tonumber(mobId) or mobId, nm = mob.nm, n = mob.n } end
    s.bestDay = b.records and b.records.bestDayKills or 0

    -- mishaps
    s.why = {}
    local killers = {}
    for _, d in ipairs(list(b.deaths)) do
        local w = d.why or "unknown"
        s.why[w] = (s.why[w] or 0) + 1
        if w == "npc" and d.id then killers[d.id] = (killers[d.id] or 0) + 1 end
    end
    local nid, nn = topOf(killers)
    if nid and nn >= 2 then
        local n = (k.npc or {})[nid] or (b.npcs or {})[nid] or {}
        s.nemesis = { id = nid, nm = n.nm, n = nn }
    end
    s.noDeath = b.records and b.records.longestNoDeath or 0
    local dm, dmn
    for id, m in pairs(b.maps or {}) do
        if type(m) == "table" and (m.d or 0) > (dmn or 0) then dm, dmn = tonumber(id) or id, m.d end
    end
    if dm then s.deadly = { id = dm, n = dmn } end

    -- dungeons
    local ids = {}
    for _, d in ipairs(list(b.dungeons)) do if d.id then ids[d.id] = (ids[d.id] or 0) + 1 end end
    s.dungeonKinds = count(ids)
    local mid, mn = topOf(ids)
    if mid then s.topDungeon = { id = mid, n = mn } end
    local bosses = 0
    for _, n in pairs(k.npc or {}) do if type(n) == "table" and n.rk == "boss" then bosses = bosses + 1 end end
    s.bosses = bosses
    local fd = b.firsts and b.firsts.dungeon
    if fd then s.firstDungeon = { id = fd.x, l = fd.l } end
    local best
    for _, r in ipairs(list(extra.runs)) do
        if type(r) == "table" and num(r.xph) and (not best or r.xph > best.xph) then best = r end
    end
    if best then s.bestRun = { nm = best.nm, id = best.id, xph = math.floor(best.xph) } end
    local item
    for id, g in pairs(b.gear or {}) do
        if type(g) == "table" and g.src == "boss" and num(g.il) and (not item or g.il > item.il) then
            item = { id = g.id or tonumber(id), nm = g.nm, il = g.il, q = g.q }
        end
    end
    s.bossItem = item

    -- world
    local mv = b.move or {}
    s.foot, s.mount, s.swim = mv.foot or 0, mv.mount or 0, mv.swim or 0
    s.flights, s.jumps = mv.flights or 0, mv.jumps or 0
    s.npcs = count(b.npcs)
    local tm, tms
    for id, m in pairs(b.maps or {}) do
        local n = tonumber(id) or id
        if type(m) == "table" and not CAPITALS[n] and (m.s or 0) > (tms or 0) then tm, tms = n, m.s end
    end
    if tm then s.topMap = { id = tm, s = tms } end

    -- loot and gold
    local hist = sessionsSum(extra.history)
    s.loot = {}
    for q = 0, 5 do s.loot[q] = (b.loot or {})[q] or (b.loot or {})[tostring(q)] or 0 end
    s.goldGained = hist.goldGained
    s.ahCopper = extra.ah and extra.ah.copper or 0
    s.ahSales = extra.ah and extra.ah.sales or 0
    s.repair = b.money and b.money.repair or 0
    s.gear = b.gearN or count(b.gear)
    s.crafted = b.prof and b.prof.crafted or 0
    local gt = b.gather or {}
    s.herb, s.skin, s.mineN, s.fish = gt.herb or 0, gt.skin or 0, gt.mine or 0, gt.fish or 0
    s.goldAt = {}
    for _, l in ipairs({ 10, 20, 30, 40, 50 }) do
        local e = lvlOf(lv, l)
        if e and num(e.gold) then s.goldAt[l] = e.gold end
    end

    -- companions
    s.people = count(b.people)
    local grouped = 0
    for _, d in pairs(b.days or {}) do if type(d) == "table" and next(d.g or {}) then grouped = grouped + 1 end end
    s.groupDays = grouped
    s.dads = {}
    for _, p in pairs(b.people or {}) do
        if type(p) == "table" and p.dad and (p.s or 0) >= 60 then s.dads[#s.dads + 1] = { nm = p.nm, s = p.s, q = p.q or 0 } end
    end
    table.sort(s.dads, function(a, c) return a.s > c.s end)
    while #s.dads > 3 do table.remove(s.dads) end
    local pv = b.pvp or {}
    s.pvp = pv.n or 0
    s.pvpDied = pv.killedBy and pv.killedBy.n or 0
    local rc, rn = topOf(pv.race)
    if rc then s.pvpRace = { r = rc, n = rn } end
    local sp = b.support or {}
    s.heals, s.buffs, s.res = sp.healOthers or 0, sp.buffOthers or 0, sp.res or 0

    -- quirks
    local total, top = 0, {}
    for id, n in pairs(b.spells or {}) do
        if num(n) then
            total = total + n
            local sid = tonumber(id) or id
            local own = not (OMQ.Tally and OMQ.Tally.OwnSpell) or OMQ.Tally.OwnSpell(sid, b)
            if own ~= false then top[#top + 1] = { id = sid, n = n } end
        end
    end
    table.sort(top, function(a, c) if a.n ~= c.n then return a.n > c.n end return a.id < c.id end)
    s.casts = total
    s.spells = {}
    for i = 1, math.min(5, #top) do s.spells[i] = top[i] end        -- the five most cast (decision 776)
    s.food = hist.onlineSeconds > 0 and math.floor(hist.foodSeconds / hist.onlineSeconds * 100 + 0.5) or nil
    if hist.xpGained > 0 then
        s.xpQuest = math.floor(hist.xpQuest / hist.xpGained * 100 + 0.5)
        s.xpDisc = math.floor(hist.xpDisc / hist.xpGained * 100 + 0.5)
        s.xpKill = math.max(0, 100 - s.xpQuest - s.xpDisc)
    end
    s.near = hist.nearDeaths
    s.fallDmg = hist.fallDmg
    s.cards = count(b.cards)
    s.quizBest = b.quiz and b.quiz.best or nil
    s.highlights = R.Highlights(s)
    return s
end

----------------------------------------------------------------------
-- Highlights: the three numbers that stand out most, each against an ordinary value for the way to 60
----------------------------------------------------------------------
local CAND = {
    { "spell",   function(s) return s.spells[1] and s.spells[1].n end, 3000 },
    { "jumps",   function(s) return s.jumps end, 4000 },
    { "foot",    function(s) return s.foot and s.foot / 1000 end, 400 },
    { "bestday", function(s) return s.bestDay end, 300 },
    { "fullbag", function(s) return s.fullbag end, 60 },
    { "nodeath", function(s) return s.noDeath and s.noDeath / 3600 end, 4 },
    { "deaths",  function(s) return s.deaths end, 40 },
    { "flights", function(s) return s.flights end, 80 },
    { "pvp",     function(s) return s.pvp end, 20 },
    { "bosses",  function(s) return s.bosses end, 50 },
    { "crafted", function(s) return s.crafted end, 400 },
    { "near",    function(s) return s.near end, 120 },
    { "heals",   function(s) return s.heals end, 500 },
    { "quests",  function(s) return s.quests end, 500 },
}
function R.Highlights(s)
    local out = {}
    for _, c in ipairs(CAND) do
        local v = c[2](s)
        if num(v) and v > 0 then out[#out + 1] = { k = c[1], v = v, score = v / c[3] } end
    end
    table.sort(out, function(a, c) if a.score ~= c.score then return a.score > c.score end return a.k < c.k end)
    local keep = {}
    for i = 1, math.min(3, #out) do keep[i] = { k = out[i].k, v = math.floor(out[i].v + 0.5) } end
    -- the spell highlight names its spell
    for _, h in ipairs(keep) do if h.k == "spell" and s.spells[1] then h.id = s.spells[1].id end end
    return keep
end

----------------------------------------------------------------------
-- This character
----------------------------------------------------------------------
local function extraFor(guid)
    local db = OMQDB or {}
    local hist = {}
    for _, v in pairs(db.history and db.history[guid] or {}) do hist[#hist + 1] = v end
    local cur = db.sessions and db.sessions[guid]
    if type(cur) == "table" and not cur.endTime then hist[#hist + 1] = cur end
    local dx = db.dungeonXP and db.dungeonXP[guid]
    local me = OMQ:GetSelf() or {}
    local _, race = call(UnitRace, "player")
    local lvl = call(UnitLevel, "player")
    return { history = hist, runs = dx and dx.runs, ah = db.ah and db.ah.earned and db.ah.earned[guid],
             name = me.name, fullName = me.fullName, class = me.class, race = str(race) and race or nil,
             level = num(lvl) and lvl or nil }
end

-- the report of this character: the snapshot at 60, else built now ("So far")
function R:Mine()
    local T = OMQ.Tally
    local b = T and T.Book and T.Book()
    if not b then return nil end
    if type(b.final) == "table" and type(b.final.s) == "table" then return b.final.s, true end
    return R.Build(b, extraFor(myGuid())), false
end

-- the snapshot at the ding: once per book
function R:Freeze()
    local T = OMQ.Tally
    local b = T and T.Book and T.Book()
    if not b or (type(b.final) == "table" and b.final.s) then return false end
    local s = R.Build(b, extraFor(myGuid()))
    if not s then return false end
    s.done = true
    b.final = { t = time(), s = s }
    return true
end

----------------------------------------------------------------------
-- The short form for the dads: J6|guid|name|class|days|minutes|kills|quests|deaths|dungeons|h1|h2|h3|spells
-- (spells: the five most cast as id:count,id:count, decision 776)
-- a highlight travels as key:value[:spell id], the text is made on the client that shows it
----------------------------------------------------------------------
function R.Short(s)
    local h = {}
    for i = 1, 3 do
        local x = s.highlights and s.highlights[i]
        h[i] = x and (x.k .. ":" .. x.v .. (x.id and (":" .. x.id) or "")) or ""
    end
    local sp = {}
    for _, x in ipairs(s.spells or {}) do sp[#sp + 1] = x.id .. ":" .. x.n end
    return s.realDays or 0, math.floor((s.secs or 0) / 60), s.kills or 0, s.quests or 0, s.deaths or 0, s.dungeons or 0, h[1], h[2], h[3],
           table.concat(sp, ",")
end

function R.FromShort(fields)
    local s = { name = fields[2], class = fields[3], realDays = tonumber(fields[4]), secs = (tonumber(fields[5]) or 0) * 60,
                kills = tonumber(fields[6]), quests = tonumber(fields[7]), deaths = tonumber(fields[8]),
                dungeons = tonumber(fields[9]), highlights = {}, short = true, done = true }
    for i = 10, 12 do
        local f = fields[i]
        if str(f) then
            local key, v, id = f:match("^(%a+):(%d+):?(%d*)$")
            if key then s.highlights[#s.highlights + 1] = { k = key, v = tonumber(v), id = tonumber(id) } end
        end
    end
    s.spells = {}
    for id, n in tostring(fields[13] or ""):gmatch("(%d+):(%d+)") do s.spells[#s.spells + 1] = { id = tonumber(id), n = tonumber(n) } end
    return s
end

function R:SendShort()
    local s, frozen = self:Mine()
    local me = OMQ:GetSelf()
    if not (s and frozen and me) then return false end
    return OMQ:Send("J6", me.guid, me.name, me.class or "", R.Short(s))
end

R.shared = {}             -- guid -> short report of a dad, kept for this session
OMQ:RegisterMessage("J6", function(fields)
    local me = OMQ:GetSelf()
    local guid = fields[1]
    if not str(guid) or (me and guid == me.guid) then return end
    R.shared[guid] = R.FromShort(fields)
end)

----------------------------------------------------------------------
-- The ding: snapshot, then the report opens once (10 s later, out of combat)
----------------------------------------------------------------------
function R:OpenSoon(wait)
    C_Timer.After(wait or R.OPEN_AFTER, function()
        if InCombatLockdown and InCombatLockdown() then R:OpenSoon(5); return end
        local T = OMQ.Tally
        local b = T and T.Book and T.Book()
        if not (b and b.final) or b.final.shown then return end
        if OMQ.JourneyReportUI and OMQ.JourneyReportUI:Show(nil, true) then b.final.shown = time() end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event, lvl)
    local okRun, err = pcall(function()
        if event == "PLAYER_LEVEL_UP" then
            if lvl == R.LEVEL then
                -- the counters write the level split on the same event: freeze a moment later
                C_Timer.After(1, function() if R:Freeze() then R:OpenSoon() end end)
            end
        else
            -- a character that turned 60 with an older version gets its snapshot at the next login
            local l = call(UnitLevel, "player")
            local T = OMQ.Tally
            local b = T and T.Book and T.Book()
            if num(l) and l >= R.LEVEL and b and lvlOf(b.levels, R.LEVEL) and not b.final then
                C_Timer.After(3, function() if R:Freeze() then R:OpenSoon() end end)
            elseif b and b.final and not b.final.shown then
                R:OpenSoon()
            end
        end
    end)
    if not okRun then OMQ:Error("journey report " .. event, err) end
end)
