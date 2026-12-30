-- One More Quest: goals with a time limit (decision 1029, MadDadVibe)
-- The dad sets himself a goal and a time: farm an amount of gold, reach the next level, or kill the end boss of a
-- dungeon. One goal of each kind at a time (so at most three). The time is wall clock time (time()): it runs on while
-- the character is logged out. A goal ends when it is reached (GOAL_DONE with won = true) or when its time is over
-- (won = false); UI/Goals.lua shows the cards.
--   * Gold: only farmed gold counts (MadDadVibe's choice): every rise of the money while no auction house, mailbox or
--     trade window is open (and not within 1.5 s after one closed) - looted coins, vendor sales, quest gold. Spending
--     never lowers the progress.
--   * Level-up: reached when the level is above the level at the start; the progress is the XP of that level.
--   * Dungeon: reached when the END boss is dead (MadDadVibe: only the end boss matters, not all bosses). Set inside a
--     dungeon the clock counts from entering it (the visit of Stats/DungeonWin.lua); set outside it waits and starts when
--     the next dungeon is entered. End boss = the hand-kept end bosses (W.IsFinal, G.END), the dungeon report's clear
--     (the game's boss statistic went up: Forever counts only end bosses there), all bosses dead, or for a dungeon
--     without any of these the last boss of its list (Forever dungeons are listed in Wowhead's order).
-- Saved: OMQDB.goals = { pos = {l, t}, [guid] = { cur = { [kind] = goal }, hist = { entry, ... }, won = n, lost = n } }
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local G = {}
OMQ.Goals = G

G.KINDS = { "gold", "level", "dungeon" }
G.TIMES = { 15, 30, 60, 90, 120 }              -- the time buttons, minutes
G.MAX_MIN = 24 * 60
G.GAP = 1.5                                    -- seconds after an AH, mail or trade window closed
G.HIST = 200
G.MAX_LEVEL = 60
-- end bosses of the classic dungeons that the dungeon data does not mark (Stats/DungeonWin.lua W.IsFinal has the rest)
G.END = { rfc = { 11519, 11520 }, wc = 3654, dm = 639, sfk = 4275, bfd = 4829, stk = 1716, gnom = 7800, rfk = 4421,
          rfd = 7358, uld = 2748, zf = 7267, mara = 12201, st = 5709, sch = 1853 }

local function call(f, ...)
    if not f then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function num(v) return type(v) == "number" and plain(v) end

local function me()
    local g = call(UnitGUID, "player")
    return plain(g) and g or nil
end

function G.Saved()
    if not OMQDB then return nil end
    OMQDB.goals = OMQDB.goals or {}
    local s, g = OMQDB.goals, me()
    if not g then return nil end
    s[g] = s[g] or { cur = {}, hist = {}, won = 0, lost = 0 }
    local c = s[g]
    c.cur, c.hist = c.cur or {}, c.hist or {}
    return c
end
function G.Pos() return OMQDB and OMQDB.goals and OMQDB.goals.pos end
function G.SetPos(l, t) if OMQDB then OMQDB.goals = OMQDB.goals or {}; OMQDB.goals.pos = { l, t } end end

function G.Get(kind) local s = G.Saved(); return s and s.cur[kind] or nil end
-- the running goals in the fixed order gold, level, dungeon
function G.List()
    local s, out = G.Saved(), {}
    if not s then return out end
    for _, k in ipairs(G.KINDS) do if s.cur[k] then out[#out + 1] = s.cur[k] end end
    return out
end

----------------------------------------------------------------------
-- Texts
----------------------------------------------------------------------
function G.Gold(c)
    c = math.floor(c or 0)
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return s > 0 and string.format("%dg %ds", g, s) or string.format("%dg", g) end
    if s > 0 then return cp > 0 and string.format("%ds %dc", s, cp) or string.format("%ds", s) end
    return string.format("%dc", cp)
end
-- "1:23 h", "45 min", "40 s"
function G.Span(secs)
    secs = math.max(0, math.floor((secs or 0) + 0.5))
    if secs >= 3600 then return string.format("%d:%02d h", math.floor(secs / 3600), math.floor(secs / 60) % 60) end
    if secs >= 60 then return string.format("%d min", math.floor(secs / 60)) end
    return string.format("%d s", secs)
end
-- the clock that counts down: "1:23:05" / "23:05"
function G.Clock(secs)
    secs = math.max(0, math.floor((secs or 0) + 0.5))
    local h, m, s = math.floor(secs / 3600), math.floor(secs / 60) % 60, secs % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end
local function num3(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
G.Num = num3

-- "2h", "30m", "90", "1h30", "1:30" -> minutes
function G.ParseTime(text)
    if type(text) ~= "string" then return nil end
    local t = text:lower():gsub("%s", "")
    if t == "" then return nil end
    local h, m = t:match("^(%d+):(%d%d)$")
    if h then return tonumber(h) * 60 + tonumber(m) end
    h, m = t:match("^(%d+)h(%d*)m?i?n?$")
    if h then return tonumber(h) * 60 + (tonumber(m) or 0) end
    local n = t:match("^(%d+)m?i?n?$")
    if n then return tonumber(n) end
    h = t:match("^(%d+[%.,]?%d*)h$")
    if h then return math.floor(tonumber((h:gsub(",", "."))) * 60 + 0.5) end
    return nil
end
-- "20", "20g", "20g 50s", "2.5" -> copper
function G.ParseGold(text)
    if type(text) ~= "string" then return nil end
    local t = text:lower():gsub("%s", ""):gsub(",", ".")
    if t == "" then return nil end
    local plainNum = t:match("^(%d+%.?%d*)$")
    if plainNum then return math.floor(tonumber(plainNum) * 10000 + 0.5) end
    local g = tonumber(t:match("(%d+)g") or "0")
    local s = tonumber(t:match("(%d+)s") or "0")
    local c = tonumber(t:match("(%d+)c") or "0")
    if not (t:find("[gsc]") and t:gsub("%d+[gsc]", "") == "") then return nil end
    return g * 10000 + s * 100 + c
end

function G.Title(g)
    if not g then return "" end
    local lim = G.Span(g.lim)
    if g.kind == "gold" then return string.format("Farm %s in %s", G.Gold(g.target), lim) end
    if g.kind == "level" then return string.format("Level %d in %s", (g.lvl0 or 0) + 1, lim) end
    return string.format("%s in %s", g.nm or "Next dungeon", lim)
end

----------------------------------------------------------------------
-- Level
----------------------------------------------------------------------
local function levelNow()
    local l, xp, mx = call(UnitLevel, "player"), call(UnitXP, "player"), call(UnitXPMax, "player")
    return num(l) and l or nil, num(xp) and xp or 0, num(mx) and mx > 0 and mx or 1
end
G.PendingLevel = nil                       -- PLAYER_LEVEL_UP gives the new level before UnitLevel has it

----------------------------------------------------------------------
-- Dungeon
----------------------------------------------------------------------
local function DW() return OMQ.DungeonWin end
local function isEnd(key, npc)
    local W = DW()
    if W and W.IsFinal and W.IsFinal(key, npc) then return true end
    local e = G.END[key]
    if type(e) == "table" then
        for _, x in ipairs(e) do if x == npc then return true end end
        return false
    end
    return e ~= nil and e == npc
end
G.IsEnd = isEnd
-- does the dungeon know its end boss in the data?
local function knowsEnd(key)
    local W = DW()
    local X = OMQ.DungeonWinExtra
    return G.END[key] ~= nil or (X and X.final and X.final[key] ~= nil) or false
end
-- the bosses that count for the progress (no rares, no optional ones), and the end boss
function G.Bosses(key)
    local W = DW()
    if not (W and W.Bosses and key) then return {}, nil end
    local list, out = W.Bosses(key), {}
    for _, b in ipairs(list or {}) do if b.npc and not b.opt then out[#out + 1] = b end end
    local last = not knowsEnd(key) and out[#out] and out[#out].npc or nil
    return out, last
end

-- the visit of the goal (also after leaving the dungeon)
local function goalVisit(g)
    local W = DW()
    local v = W and W.Visit and W.Visit()
    if v and g.vt and v.t == g.vt then return v end
    return nil
end

function G.DungeonDone(g)
    local v = goalVisit(g)
    if not v then return false end
    if v.done then return true end
    local _, last = G.Bosses(v.key)
    for npc in pairs(v.dead or {}) do
        if v.key and (isEnd(v.key, npc) or (last and npc == last)) then return true end
    end
    local R = OMQ.DungeonReport
    local r = R and R.Run and R.Run()
    if r and r.vt == v.t and r.clear then return true end
    return false
end

-- a waiting dungeon goal starts when a dungeon is entered; set inside, the clock counts from entering
local function bindVisit(g)
    local W = DW()
    local v = W and W.Inside and W.Inside()
    if not v or v.raid then return false end
    if v.done then return false end                  -- a finished visit: wait for the next run
    g.vt, g.key, g.nm = v.t, v.key, v.nm
    g.wait = nil
    g.start = time()
    g.dl = g.start + g.lim
    return true
end

----------------------------------------------------------------------
-- Progress
----------------------------------------------------------------------
-- share 0..1, the progress text, the pace text and its state ("good", "close", "bad" or nil)
function G.Progress(g)
    local now = time()
    local share, text = 0, ""
    if g.kind == "gold" then
        share = (g.got or 0) / math.max(1, g.target or 1)
        text = G.Gold(g.got) .. " / " .. G.Gold(g.target)
    elseif g.kind == "level" then
        local l, xp, mx = levelNow()
        if l and g.lvl0 and (l > g.lvl0 or (G.PendingLevel or 0) > g.lvl0) then
            share, text = 1, "Level " .. ((g.lvl0 or 0) + 1)
        else
            local need = math.max(1, (g.max0 or mx) - (g.xp0 or 0))
            share = math.max(0, xp - (g.xp0 or 0)) / need
            text = num3(math.max(0, mx - xp)) .. " XP to go"
        end
    else
        if g.wait then return 0, "Starts when you enter a dungeon", nil, nil end
        local v = goalVisit(g)
        local list = G.Bosses(v and v.key or g.key)
        local dead = 0
        for _, b in ipairs(list) do if v and v.dead and v.dead[b.npc] then dead = dead + 1 end end
        share = #list > 0 and dead / #list or 0
        text = #list > 0 and string.format("Bosses %d/%d", dead, #list) or "End boss not down yet"
        return math.min(1, share), text, nil, nil
    end
    share = math.max(0, math.min(1, share))
    local t0 = g.start or g.t0 or now
    local el = now - t0
    if share >= 1 or el < 120 then return share, text, nil, nil end
    local expected = el / math.max(1, g.lim)
    if share >= expected then return share, text, "on track", "good" end
    if share <= 0 then return share, text, "no progress yet", "bad" end
    local needed = el / share
    local behind = math.max(1, math.ceil((needed - g.lim) / 60))
    return share, text, string.format("%d min behind", behind), share >= expected * 0.8 and "close" or "bad"
end

-- seconds left (nil while a dungeon goal waits for the dungeon)
function G.Left(g)
    if not g.dl then return nil end
    return math.max(0, g.dl - time())
end

----------------------------------------------------------------------
-- Setting and ending goals
----------------------------------------------------------------------
-- kind, minutes, copper (gold only) -> goal, or nil + the reason
function G.Add(kind, minutes, copper)
    local s = G.Saved()
    if not s then return nil, "not ready" end
    if kind ~= "gold" and kind ~= "level" and kind ~= "dungeon" then return nil, "unknown goal" end
    if s.cur[kind] then return nil, "a goal of this kind is already running" end
    minutes = tonumber(minutes)
    if not minutes or minutes < 1 or minutes > G.MAX_MIN then return nil, "time: 1 minute to 24 hours" end
    local lim = math.floor(minutes * 60 + 0.5)
    local now = time()
    local g = { kind = kind, t0 = now, start = now, lim = lim, dl = now + lim }
    if kind == "gold" then
        copper = tonumber(copper)
        if not copper or copper < 1 then return nil, "how much gold?" end
        g.target, g.got = math.floor(copper), 0
    elseif kind == "level" then
        local l, xp, mx = levelNow()
        if not l then return nil, "level unknown" end
        if l >= G.MAX_LEVEL then return nil, "you are at the highest level" end
        g.lvl0, g.xp0, g.max0 = l, xp, mx
    else
        g.wait, g.dl, g.start = true, nil, nil
        local W = DW()
        local v = W and W.Inside and W.Inside()
        if v and not v.raid then
            if v.done then return nil, "this dungeon is already done" end
            if now - (v.t or now) >= lim then return nil, "you are already longer in this dungeon" end
            g.vt, g.key, g.nm, g.wait = v.t, v.key, v.nm, nil
            g.start = v.t
            g.dl = v.t + lim
        end
    end
    s.cur[kind] = g
    OMQ:Fire("GOALS_CHANGED")
    return g
end

function G.Cancel(kind)
    local s = G.Saved()
    if not (s and s.cur[kind]) then return false end
    s.cur[kind] = nil
    OMQ:Fire("GOALS_CHANGED")
    return true
end

local function finish(g, won)
    local s = G.Saved()
    if not s then return end
    s.cur[g.kind] = nil
    local share, text = G.Progress(g)
    local now = time()
    local e = { kind = g.kind, won = won, t0 = g.t0, start = g.start, t1 = now, lim = g.lim, target = g.target,
                got = g.got, lvl0 = g.lvl0, nm = g.nm, share = share, text = text,
                used = math.max(0, now - (g.start or g.t0 or now)) }
    if g.kind == "level" and not won then
        local l, xp, mx = levelNow()
        if l == g.lvl0 then e.miss = math.max(0, mx - xp) end
    end
    if won then s.won = (s.won or 0) + 1 else s.lost = (s.lost or 0) + 1 end
    table.insert(s.hist, e)
    while #s.hist > G.HIST do table.remove(s.hist, 1) end
    OMQ:Fire("GOAL_DONE", e)
    OMQ:Fire("GOALS_CHANGED")
    return e
end
G.Finish = finish

function G.Reached(g)
    if g.kind == "gold" then return (g.got or 0) >= (g.target or 1) end
    if g.kind == "level" then
        local l = levelNow()
        return (l and g.lvl0 and l > g.lvl0) or ((G.PendingLevel or 0) > (g.lvl0 or 999)) or false
    end
    if g.wait then return false end
    return G.DungeonDone(g)
end

-- once a second (and on events): reached -> won, time over -> missed
function G.Check()
    local s = G.Saved()
    if not s then return end
    local now = time()
    for _, k in ipairs(G.KINDS) do
        local g = s.cur[k]
        if g then
            if g.wait then bindVisit(g) end
            if G.Reached(g) then finish(g, true)
            elseif g.dl and now >= g.dl then finish(g, false) end
        end
    end
end

----------------------------------------------------------------------
-- Farmed gold
----------------------------------------------------------------------
local money
local blocked = { ah = false, mail = false, trade = false }
local closedAt = -100
G.log = {}
local function log(text)
    local l = G.log
    l[#l + 1] = string.format("%.1f %s", GetTime and GetTime() or 0, text)
    if #l > 30 then table.remove(l, 1) end
end
function G.Blocked()
    if blocked.ah or blocked.mail or blocked.trade then return true end
    return (GetTime() - closedAt) < G.GAP
end
function G.OnMoney()
    local m = call(GetMoney)
    if not num(m) then return end
    local d = money and (m - money) or 0
    money = m
    if d <= 0 then return end
    if G.Blocked() then log("not counted +" .. d); return end
    local g = G.Get("gold")
    if g then g.got = (g.got or 0) + d; log("farmed +" .. d); G.Check(); OMQ:Fire("GOALS_CHANGED") end
end
local WINDOWS = { AUCTION_HOUSE_SHOW = { "ah", true }, AUCTION_HOUSE_CLOSED = { "ah", false },
                  MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail", false },
                  TRADE_SHOW = { "trade", true }, TRADE_CLOSED = { "trade", false } }

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_MONEY", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
                     "MAIL_SHOW", "MAIL_CLOSED", "TRADE_SHOW", "TRADE_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a)
    local ok, err = pcall(function()
        if e == "PLAYER_MONEY" then G.OnMoney()
        elseif e == "PLAYER_ENTERING_WORLD" then money = call(GetMoney); G.PendingLevel = nil
        elseif e == "PLAYER_LEVEL_UP" then G.PendingLevel = tonumber(a); G.Check()
        else
            local w = WINDOWS[e]
            if w then
                blocked[w[1]] = w[2]
                if not w[2] then closedAt = GetTime() end
            end
        end
    end)
    if not ok then OMQ:Error("goals", err) end
end)

OMQ:On("DUNGEON_WIN_CHANGED", function() local ok, err = pcall(G.Check); if not ok then OMQ:Error("goals", err) end end)
OMQ:On("READY", function()
    money = call(GetMoney)
    C_Timer.NewTicker(1, function()
        local ok, err = pcall(G.Check)
        if not ok then OMQ:Error("goals", err) end
        OMQ:Fire("GOALS_TICK")
    end)
end)

----------------------------------------------------------------------
-- Commands
----------------------------------------------------------------------
local USAGE = "goal: /omq goal (window) | gold <amount> <time> | level <time> | dungeon <time> | cancel <gold|level|dungeon> | log"
OMQ:RegisterCommand("goal", function(arg)
    arg = type(arg) == "string" and arg or ""
    local words = {}
    for w in arg:gmatch("%S+") do words[#words + 1] = w end
    local kind = (words[1] or ""):lower()
    if kind == "" then
        if OMQ.GoalsUI then OMQ.GoalsUI.Toggle() end
        return
    end
    if kind == "log" then
        for _, l in ipairs(G.log) do OMQ:Print("goal: " .. l) end
        if #G.log == 0 then OMQ:Print("goal: no money changes yet") end
        return
    end
    if kind == "cancel" then
        local k = (words[2] or ""):lower()
        OMQ:Print(G.Cancel(k) and ("goal: " .. k .. " goal given up") or "goal: no such goal running")
        return
    end
    local g, why
    if kind == "gold" then
        g, why = G.Add("gold", G.ParseTime(words[3] or ""), G.ParseGold(words[2] or ""))
    elseif kind == "level" or kind == "dungeon" then
        g, why = G.Add(kind, G.ParseTime(words[2] or ""))
    else
        OMQ:Print(USAGE)
        return
    end
    if g then OMQ:Print("goal set: " .. G.Title(g)) else OMQ:Print("goal: " .. tostring(why)) end
end, "set a goal with a time limit (gold, level-up, dungeon end boss)")

OMQ:RegisterCommand("goals", function()
    local s = G.Saved()
    if not s then return end
    OMQ:Print(string.format("goals: %d reached, %d missed", s.won or 0, s.lost or 0))
    for _, g in ipairs(G.List()) do
        local left = G.Left(g)
        OMQ:Print("  running: " .. G.Title(g) .. (left and (", " .. G.Clock(left) .. " left") or ", waiting for a dungeon"))
    end
    local n = #s.hist
    for i = n, math.max(1, n - 9), -1 do
        local e = s.hist[i]
        OMQ:Print(string.format("  %s %s - %s (%s)", e.won and "reached" or "missed", G.Title(e), e.text or "",
            date and date("%d.%m. %H:%M", e.t1) or tostring(e.t1)))
    end
end, "the goals you reached and missed")
