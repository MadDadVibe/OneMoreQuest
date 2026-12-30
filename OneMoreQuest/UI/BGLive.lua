-- One More Quest - live battleground helper (MadDadVibe 2026-12-30).
-- A line under the game's score display (top of the screen) with a forecast of the end: Arathi Basin and Darkspear
-- Islands, from the current score and the ticking flow of the bases held (never from flag deliveries: a delivery only
-- moves the score, so the forecast jumps with it). An OMQ icon left of the line: its tooltip shows
--   * Arathi Basin: every base, who holds it and for how long, the honor it brought me in this game
--   * Alterac Valley: the honor checklist - towers / bunkers, graveyards, mines: held, assaulted (time left until it
--     falls), destroyed / taken, the honor it brought this game and what it usually brings (learned)
-- Where the numbers come from (all readable for addons on WoW Forever, ids as in the Capping addon's Forever modules):
--   * score: UI widget 7467 (double status bar: left Alliance, right Horde, max); bases held: double state icon row
--     1645 (Arathi) / 7860 (Darkspear), iconState 2 = held
--   * ticks: Arathi 10 points every 12 / 9 / 6 / 3 s for 1-4 bases, 30 a second for 5; Darkspear +2 / +3 / +4 / +50
--     every 2 s for 1-4 bases; 2000 points win
--   * bases: the map's area POIs (C_AreaPoiInfo) of the map I am on; Arathi by the POI texture (5 per base: neutral,
--     Alliance assaulted, Alliance, Horde assaulted, Horde), Alterac by the POI ids of the assaulted / destroyed states
--     and the names the game gives (learned per locale)
--   * honor: the honor currency rising within L.HONOR_WINDOW seconds after an objective my faction took counts for
--     that objective; learned per kind in OMQDB.bgLearn.honor (Forever publishes no numbers per objective)
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local L = {}
OMQ.BGLive = L
local function D() return OMQ.Battlegrounds end

L.SCORE_WIDGET = 7467
L.KINDS = {
    ab = { bases = 1645, max = 2000, rate = { 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 } },
    ds = { bases = 7860, max = 2000, rate = { 1, 1.5, 2, 25 } },
}
L.AB_ID, L.AV_ID = 529, 30
L.CAP_SECS = { ab = 60, av = 301 }     -- an assaulted base / tower falls after this many seconds
L.HONOR_WINDOW = 6
L.TICK = 1
L.AB_NAMES = { "Gold Mine", "Lumber Mill", "Blacksmith", "Farm", "Stables" }
-- Alterac Valley: canonical objective -> kind, the side it starts with
L.AV = {
    ["Dun Baldar North Bunker"] = { "tower", "Alliance" }, ["Dun Baldar South Bunker"] = { "tower", "Alliance" },
    ["Icewing Bunker"] = { "tower", "Alliance" }, ["Stonehearth Bunker"] = { "tower", "Alliance" },
    ["Iceblood Tower"] = { "tower", "Horde" }, ["Tower Point"] = { "tower", "Horde" },
    ["West Frostwolf Tower"] = { "tower", "Horde" }, ["East Frostwolf Tower"] = { "tower", "Horde" },
    ["Stormpike Aid Station"] = { "gy", "Alliance" }, ["Stormpike Graveyard"] = { "gy", "Alliance" },
    ["Stonehearth Graveyard"] = { "gy", "Alliance" }, ["Snowfall Graveyard"] = { "gy", nil },
    ["Iceblood Graveyard"] = { "gy", "Horde" }, ["Frostwolf Graveyard"] = { "gy", "Horde" },
    ["Frostwolf Relief Hut"] = { "gy", "Horde" },
    ["Irondeep Mine"] = { "mine", nil }, ["Coldtooth Mine"] = { "mine", nil },
}
L.AV_ORDER = { "Dun Baldar North Bunker", "Dun Baldar South Bunker", "Icewing Bunker", "Stonehearth Bunker",
    "Iceblood Tower", "Tower Point", "West Frostwolf Tower", "East Frostwolf Tower", "Stormpike Aid Station",
    "Stormpike Graveyard", "Stonehearth Graveyard", "Snowfall Graveyard", "Iceblood Graveyard", "Frostwolf Graveyard",
    "Frostwolf Relief Hut", "Irondeep Mine", "Coldtooth Mine" }
-- area POI id -> { canonical, state, faction } (state c = assaulted by faction, d = destroyed, m = mine held by faction)
L.AV_POI = {}
do
    local A, H = "Alliance", "Horde"
    local conflict = {
        [1353] = { "Dun Baldar North Bunker", A }, [1354] = { "Dun Baldar North Bunker", H },
        [1356] = { "Dun Baldar South Bunker", A }, [1357] = { "Dun Baldar South Bunker", H },
        [1381] = { "Icewing Bunker", A }, [1382] = { "Icewing Bunker", H },
        [1390] = { "Stonehearth Bunker", A }, [1391] = { "Stonehearth Bunker", H },
        [1378] = { "Iceblood Tower", H }, [1379] = { "Iceblood Tower", A },
        [1406] = { "Tower Point", H }, [1407] = { "Tower Point", A },
        [1529] = { "West Frostwolf Tower", H }, [1530] = { "West Frostwolf Tower", A },
        [1363] = { "East Frostwolf Tower", A }, [1364] = { "East Frostwolf Tower", H },
        [1396] = { "Stormpike Aid Station", A }, [1397] = { "Stormpike Aid Station", H },
        [1399] = { "Stormpike Graveyard", A }, [1400] = { "Stormpike Graveyard", H },
        [1393] = { "Stonehearth Graveyard", A }, [1394] = { "Stonehearth Graveyard", H },
        [1387] = { "Snowfall Graveyard", H }, [1388] = { "Snowfall Graveyard", A },
        [1375] = { "Iceblood Graveyard", A }, [1376] = { "Iceblood Graveyard", H },
        [1369] = { "Frostwolf Graveyard", A }, [1370] = { "Frostwolf Graveyard", H },
        [1372] = { "Frostwolf Relief Hut", H }, [1373] = { "Frostwolf Relief Hut", A },
    }
    for id, e in pairs(conflict) do L.AV_POI[id] = { e[1], "c", e[2] } end
    for id, n in pairs({ [1352] = "Dun Baldar North Bunker", [1355] = "Dun Baldar South Bunker", [1380] = "Icewing Bunker",
        [1389] = "Stonehearth Bunker", [1362] = "East Frostwolf Tower", [1377] = "Iceblood Tower", [1405] = "Tower Point",
        [1528] = "West Frostwolf Tower" }) do L.AV_POI[id] = { n, "d" } end
    for id, e in pairs({ [1099] = { "Irondeep Mine", A }, [1383] = { "Irondeep Mine", H }, [1358] = { "Coldtooth Mine", A },
        [1102] = { "Coldtooth Mine", H } }) do L.AV_POI[id] = { e[1], "m", e[2] } end
end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return type(v) == "number" and not secret(v) end
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function other(f) return f == "Alliance" and "Horde" or "Alliance" end
local function factionName(f)
    if f == "Alliance" then return (type(FACTION_ALLIANCE) == "string" and FACTION_ALLIANCE) or "Alliance" end
    return (type(FACTION_HORDE) == "string" and FACTION_HORDE) or "Horde"
end
L.FactionName = factionName
function L.Clock(s)
    if not num(s) then return "-" end
    s = math.max(0, math.floor(s + 0.5))
    if s >= 3600 then return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, s % 60) end
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

-- the state of the running match (reset when a new match starts)
local S = { key = nil }
L._State = function() return S end
local function reset(key)
    S = { key = key, obj = {}, events = {}, other = 0, got = 0 }
    S.honor = D().Honor()
end

----------------------------------------------------------------------
-- reading the game
----------------------------------------------------------------------
-- which helper the battleground gets: ab, ds (Darkspear: found by its bases widget), av, or nil
function L.Kind()
    if not D().InBattleground() then return nil end
    local key = D().MapNow()
    if key == L.AB_ID then return "ab" end
    if key == L.AV_ID then return "av" end
    local W = C_UIWidgetManager
    local bw = W and call(W.GetDoubleStateIconRowVisualizationInfo, L.KINDS.ds.bases)
    if type(bw) == "table" and bw.shownState == 1 then return "ds" end
    return nil
end
local function countBases(icons)
    local n = 0
    for _, i in ipairs(type(icons) == "table" and icons or {}) do
        if type(i) == "table" and i.iconState == 2 then n = n + 1 end
    end
    return n
end
-- the score: { a, h = points, max, ba, bh = bases held }
function L.Score(kind)
    local cfg = L.KINDS[kind]
    local W = C_UIWidgetManager
    if not (cfg and W) then return nil end
    local sc = call(W.GetDoubleStatusBarWidgetVisualizationInfo, L.SCORE_WIDGET)
    if type(sc) ~= "table" or not num(sc.leftBarValue) or not num(sc.rightBarValue) then return nil end
    local bw = call(W.GetDoubleStateIconRowVisualizationInfo, cfg.bases)
    local max = (num(sc.leftBarMax) and sc.leftBarMax > 0) and sc.leftBarMax or cfg.max
    return { a = sc.leftBarValue, h = sc.rightBarValue, max = max,
        ba = countBases(type(bw) == "table" and bw.leftIcons), bh = countBases(type(bw) == "table" and bw.rightIcons) }
end
-- the end from the ticks of the bases held now: { win, secs, a, h } (a / h = the score at the end)
function L.Forecast(kind, s)
    local cfg = L.KINDS[kind]
    if not (cfg and s) then return nil end
    local ra, rh = cfg.rate[s.ba] or 0, cfg.rate[s.bh] or 0
    if s.a >= s.max or s.h >= s.max then
        return { win = s.a >= s.max and "Alliance" or "Horde", secs = 0, a = math.min(s.a, s.max), h = math.min(s.h, s.max) }
    end
    local ta = ra > 0 and (s.max - s.a) / ra or nil
    local th = rh > 0 and (s.max - s.h) / rh or nil
    if not ta and not th then return { none = true } end
    local win = (th == nil or (ta and ta <= th)) and "Alliance" or "Horde"
    local t = win == "Alliance" and ta or th
    return { win = win, secs = t, a = math.min(s.max, s.a + ra * t), h = math.min(s.max, s.h + rh * t) }
end
function L.ForecastText(f)
    if not f then return "" end
    if f.none then return "Forecast: nobody holds a base yet" end
    local mine = D().Faction()
    local who = f.win == mine and ("You (" .. factionName(f.win) .. ") win") or (factionName(f.win) .. " wins")
    return string.format("%s in ~%s · %d : %d", who, L.Clock(f.secs), math.floor(f.a), math.floor(f.h))
end

-- the POIs of the map I am on
local function pois()
    local out = {}
    local CA = C_AreaPoiInfo
    local map = C_Map and call(C_Map.GetBestMapForUnit, "player")
    if not (CA and num(map)) then return out end
    local ids = call(CA.GetAreaPOIForMap, map)
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local p = num(id) and call(CA.GetAreaPOIInfo, map, id)
        if type(p) == "table" then p.areaPoiID = p.areaPoiID or id; out[#out + 1] = p end
    end
    return out
end
L._Pois = pois

-- a new state of an objective: the time it changed, an event when my faction took it
local function setState(key, name, kind, owner, contested, destroyed, now)
    local o = S.obj[key]
    if not o then
        o = { key = key, name = name, kind = kind, owner = owner, contested = contested, destroyed = destroyed, since = now, got = 0 }
        S.obj[key] = o
        return o
    end
    o.name = name or o.name
    if o.owner == owner and o.contested == contested and o.destroyed == destroyed then return o end
    local by
    if destroyed and not o.destroyed then by = o.contested or other(o.owner)
    elseif owner and owner ~= o.owner and not contested then by = owner
    elseif o.contested and not contested and owner == o.contested then by = owner end
    o.owner, o.contested, o.destroyed, o.since = owner, contested, destroyed, now
    if by then
        local e = { key = key, kind = kind, by = by, at = now, honor = 0, defend = (by == o.home) }
        S.events[#S.events + 1] = e
        o.lastBy = by
    end
    return o
end
-- Arathi Basin: base by the POI texture (16-40: 5 per base)
function L.ReadAB(now)
    for _, p in ipairs(pois()) do
        local t = p.textureIndex
        if num(t) and t >= 16 and t <= 40 then
            local base, k = math.floor((t - 16) / 5) + 1, (t - 16) % 5
            local owner = (k == 2 and "Alliance") or (k == 4 and "Horde") or nil
            local contested = (k == 1 and "Alliance") or (k == 3 and "Horde") or nil
            if contested then owner = S.obj[base] and S.obj[base].owner or nil end
            setState(base, str(p.name) and p.name or L.AB_NAMES[base], "ab_base", owner, contested, nil, now)
        end
    end
end
-- Alterac Valley: known POI ids, other states by the name learned from them
function L.ReadAV(now)
    OMQDB = OMQDB or {}
    OMQDB.bgLearn = OMQDB.bgLearn or {}
    local names = OMQDB.bgLearn.avNames or {}
    OMQDB.bgLearn.avNames = names
    local seen = {}
    for _, p in ipairs(pois()) do
        local known = L.AV_POI[p.areaPoiID]
        local canon = known and known[1] or (str(p.name) and names[p.name])
        if canon and L.AV[canon] and not seen[canon] then
            seen[canon] = true
            if known and str(p.name) then names[p.name] = canon end
            local def = L.AV[canon]
            local o = S.obj[canon]
            local home = def[2]
            local owner = o and o.owner or home
            local name = str(p.name) and p.name or canon
            if known and known[2] == "c" then
                o = setState(canon, name, "av_" .. def[1], owner, known[3], nil, now)
            elseif known and known[2] == "d" then
                o = setState(canon, name, "av_tower", nil, nil, true, now)
            elseif known and known[2] == "m" then
                o = setState(canon, name, "av_mine", known[3], nil, nil, now)
            else
                local newOwner = (o and o.contested) or owner
                if def[1] == "mine" then newOwner = o and o.owner or nil end
                o = setState(canon, name, "av_" .. def[1], newOwner, nil, o and o.destroyed or nil, now)
            end
            o.home = home
        end
    end
end

-- honor: a rise right after my faction took an objective counts for it; events closed after the window are learned
function L.HonorTick(now)
    local h = D().Honor()
    if not num(h) then return end
    if not num(S.honor) then S.honor = h; return end
    local mine = D().Faction()
    if h > S.honor then
        local d = h - S.honor
        local e
        for i = #S.events, 1, -1 do
            local x = S.events[i]
            if x.by == mine and now - x.at <= L.HONOR_WINDOW and not x.closed then e = x; break end
        end
        if e then
            e.honor = e.honor + d
            S.got = S.got + d
            local o = S.obj[e.key]
            if o then o.got = (o.got or 0) + d end
        else S.other = S.other + d end
    end
    S.honor = h
    OMQDB = OMQDB or {}
    OMQDB.bgLearn = OMQDB.bgLearn or {}
    local learn = OMQDB.bgLearn.honor or {}
    OMQDB.bgLearn.honor = learn
    for _, x in ipairs(S.events) do
        if not x.closed and now - x.at > L.HONOR_WINDOW then
            x.closed = true
            if x.by == mine then
                local k = x.kind .. (x.defend and "_def" or "")
                local l = learn[k] or { n = 0, sum = 0 }
                learn[k] = l
                l.n = l.n + 1; l.sum = l.sum + x.honor
            end
        end
    end
end
-- what an objective of this kind usually brings (nil until learned)
function L.Usual(kind)
    local l = OMQDB and OMQDB.bgLearn and OMQDB.bgLearn.honor and OMQDB.bgLearn.honor[kind]
    if not (l and l.n > 0) then return nil end
    return l.sum / l.n
end

----------------------------------------------------------------------
-- the tooltip rows
----------------------------------------------------------------------
-- Arathi Basin: { name, text, honor } per base
function L.ABRows(now)
    now = now or GetTime()
    local rows, mine = {}, D().Faction()
    for i = 1, #L.AB_NAMES do
        local o = S.obj[i]
        local name = o and o.name or L.AB_NAMES[i]
        local t, c
        if not o or (not o.owner and not o.contested) then t, c = "free", "dim"
        elseif o.contested then
            local left = L.CAP_SECS.ab - (now - o.since)
            t = (o.contested == mine and "we assault" or (factionName(o.contested) .. " assaults")) .. ", falls in " .. L.Clock(left)
            c = o.contested == mine and "win" or "loss"
        elseif o.owner == mine then t, c = "ours for " .. L.Clock(now - o.since), "win"
        else t, c = factionName(o.owner) .. " for " .. L.Clock(now - o.since), "loss" end
        rows[#rows + 1] = { name = name, text = t, c = c, honor = (o and o.got or 0) > 0 and ("+" .. o.got) or "" }
    end
    return rows
end
-- Alterac Valley: the honor checklist { name, text, honor, head }
function L.AVRows(now)
    now = now or GetTime()
    local rows, mine = {}, D().Faction()
    local groups = { { "Enemy towers", function(d) return d[1] == "tower" and d[2] ~= mine end },
        { "Our towers", function(d) return d[1] == "tower" and d[2] == mine end },
        { "Graveyards", function(d) return d[1] == "gy" end }, { "Mines", function(d) return d[1] == "mine" end } }
    for _, g in ipairs(groups) do
        rows[#rows + 1] = { head = g[1] }
        for _, canon in ipairs(L.AV_ORDER) do
            local d = L.AV[canon]
            if g[2](d) then
                local o = S.obj[canon]
                local name = o and o.name or canon
                local t, c, hon
                local kind = "av_" .. d[1]
                if o and o.destroyed then
                    t, c = "destroyed " .. L.Clock(now - o.since) .. " ago", d[2] ~= mine and "win" or "loss"
                elseif o and o.contested then
                    t = (o.contested == mine and "we assault" or (factionName(o.contested) .. " assaults")) .. ", falls in " .. L.Clock(L.CAP_SECS.av - (now - o.since))
                    c = o.contested == mine and "win" or "loss"
                else
                    local owner = o and o.owner or (d[1] ~= "mine" and d[2] or nil)
                    if owner == nil then t, c = "free", "dim"
                    elseif owner == mine then t, c = "ours" .. (o and o.lastBy and (" for " .. L.Clock(now - o.since)) or ""), "win"
                    else t, c = factionName(owner), "loss" end
                end
                if o and (o.got or 0) > 0 then hon = "+" .. o.got
                elseif not (o and o.destroyed) then
                    local u = L.Usual(kind)
                    hon = u and ("~" .. math.floor(u + 0.5)) or "?"
                    if (o and o.owner or (d[1] ~= "mine" and d[2] or nil)) == mine and not (o and o.contested) then hon = "" end
                else hon = "" end
                rows[#rows + 1] = { name = name, text = t, c = c, honor = hon }
            end
        end
    end
    return rows
end

----------------------------------------------------------------------
-- the line under the score and the icon with its tooltip
----------------------------------------------------------------------
local COLORS = { win = { 0.42, 0.71, 1 }, loss = { 0.95, 0.6, 0.32 }, dim = { 0.6, 0.56, 0.5 }, head = { 1, 0.82, 0 } }
local line, tip
local function text(parent, size, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if fs.SetFont then pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, flags or "") end
    fs:SetJustifyH("LEFT")
    return fs
end
local function build()
    line = CreateFrame("Frame", "OneMoreQuestBGLive", UIParent)
    line:SetSize(320, 20)
    line:SetFrameStrata("MEDIUM")
    local anchor = _G.UIWidgetTopCenterContainerFrame
    if anchor then line:SetPoint("TOP", anchor, "BOTTOM", 0, -4) else line:SetPoint("TOP", UIParent, "TOP", 0, -80) end
    line.icon = CreateFrame("Button", nil, line)
    line.icon:SetSize(18, 18); line.icon:SetPoint("LEFT", 0, 0)
    line.icon.tex = line.icon:CreateTexture(nil, "ARTWORK"); line.icon.tex:SetAllPoints()
    line.icon.tex:SetTexture("Interface\\Icons\\Achievement_BG_winAB")
    line.icon:SetScript("OnEnter", function(self) L.ShowTip(self) end)
    line.icon:SetScript("OnLeave", function() if tip then tip:Hide() end end)
    line.text = text(line, 12, "OUTLINE"); line.text:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
    line:Hide()
end
L._Line = function() return line end

function L.ShowTip(owner)
    local kind = S.kind
    local rows = (kind == "ab" and L.ABRows()) or (kind == "av" and L.AVRows()) or nil
    if not rows then if tip then tip:Hide() end return false end
    if not tip then
        tip = CreateFrame("Frame", "OneMoreQuestBGLiveTip", UIParent)
        tip:SetFrameStrata("TOOLTIP")
        local bg = tip:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.07, 0.06, 0.045, 0.94); bg:SetAllPoints()
        tip.title = text(tip, 12); tip.title:SetPoint("TOPLEFT", 10, -8); tip.title:SetTextColor(1, 0.82, 0)
        tip.rows = {}
        for i = 1, 24 do
            local r = {}
            r.n = text(tip, 11); r.n:SetPoint("TOPLEFT", 10, -(28 + (i - 1) * 16)); r.n:SetWidth(170)
            r.t = text(tip, 11); r.t:SetPoint("TOPLEFT", 184, -(28 + (i - 1) * 16)); r.t:SetWidth(200)
            r.h = text(tip, 11); r.h:SetPoint("TOPLEFT", 388, -(28 + (i - 1) * 16)); r.h:SetWidth(50); r.h:SetJustifyH("RIGHT")
            tip.rows[i] = r
        end
        tip.foot = text(tip, 10)
    end
    tip.title:SetText(kind == "ab" and "Bases - who holds them and how long" or "Honor checklist")
    for i, r in ipairs(tip.rows) do
        local d = rows[i]
        if d and d.head then
            r.n:SetText(d.head); r.n:SetTextColor(1, 0.82, 0); r.t:SetText(""); r.h:SetText("")
        elseif d then
            r.n:SetText(d.name); r.n:SetTextColor(0.91, 0.85, 0.69)
            local c = COLORS[d.c] or COLORS.dim
            r.t:SetText(d.text); r.t:SetTextColor(c[1], c[2], c[3])
            r.h:SetText(d.honor or ""); r.h:SetTextColor(1, 0.82, 0)
        else r.n:SetText(""); r.t:SetText(""); r.h:SetText("") end
    end
    local n = math.min(#rows, #tip.rows)
    tip.foot:ClearAllPoints(); tip.foot:SetPoint("TOPLEFT", 10, -(32 + n * 16)); tip.foot:SetTextColor(0.73, 0.68, 0.59)
    tip.foot:SetText(string.format("Honor this game: +%d from objectives, +%d other (kills, bonus). ~ = usual, ? = not learned yet.", S.got or 0, S.other or 0))
    tip:SetSize(450, 50 + n * 16)
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT", owner or line, "BOTTOMLEFT", 0, -4)
    tip:Show()
    return true
end

-- one tick: read the map, the honor, paint the line
function L.Tick(now)
    now = now or GetTime()
    local kind = L.Kind()
    local cur = D().Current()
    if not kind or not cur then
        if line then line:Hide() end
        if tip then tip:Hide() end
        S.kind = nil
        return nil
    end
    if S.key ~= cur.t then reset(cur.t) end
    S.kind = kind
    if kind == "ab" then L.ReadAB(now) elseif kind == "av" then L.ReadAV(now) end
    L.HonorTick(now)
    if not line then build() end
    if kind == "av" then
        line.text:SetText("Honor checklist (hover the icon)")
    else
        local f = L.Forecast(kind, L.Score(kind))
        line.text:SetText(f and L.ForecastText(f) or "Forecast: score not readable")
    end
    line.icon.tex:SetTexture(kind == "av" and "Interface\\Icons\\Achievement_BG_winAV" or "Interface\\Icons\\Achievement_BG_winAB")
    line:Show()
    if tip and tip:IsShown() then L.ShowTip(line.icon) end
    return kind
end

C_Timer.NewTicker(L.TICK, function() if OMQ.db then L.Tick() end end)
