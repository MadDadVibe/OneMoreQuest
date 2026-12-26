-- One More Quest: statistics window (section 7.3, look of decision 1020, MadDadVibe)
-- One window for both views: a Session | Lifetime switch in the head strip, tabs below it (Overview and one tab per
-- section of Stats/Ranking.lua). Every statistic is a tile: its drawn icon (Media/Stats), my value big with my medal,
-- and below the ranking of all dads (place, name in class colour, value, crown for the best). Overview: one card per
-- dad sorted by first places, then eight highlight tiles. Left click on the minimap icon opens it on Lifetime.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local W = {}
OMQ.LifetimeWindow = W

local MEDIA = "Interface\\AddOns\\OneMoreQuest\\Media\\Stats\\"
local TILE_W, GAP, COLS, PAD = 216, 10, 4, 14
local WIDTH = PAD * 2 + COLS * TILE_W + (COLS - 1) * GAP
local STRIP_H, TABS_H, FOOT_H, CARD_H = 30, 34, 26, 74
local ROW_H = 16
local MEDAL = { { 0.89, 0.71, 0.29 }, { 0.76, 0.79, 0.82 }, { 0.79, 0.51, 0.31 } }
local MEDAL_OTHER = { 0.42, 0.45, 0.51 }
W.WIDTH = WIDTH
W.TOP = -90 -- default place: top edge 90 px below the screen top

-- tab icons per section heading (Stats/Ranking.lua); Overview first
W.TAB_ICON = { ["Overview"] = "Tab_crown", ["Time and gold"] = "Tab_clock", ["Experience"] = "Tab_orb",
               ["Money talks"] = "Tab_coin", ["Legendary stuff"] = "Tab_skull", ["Records"] = "Tab_trophy" }
-- the eight tiles of the Overview tab
W.HIGHLIGHTS = {
    life = { "ptime", "gold", "xp", "quests", "kb", "deaths", "hit", "longest" },
    session = { "ptime", "gold", "xph", "xp", "quests", "kb", "deaths", "hit" },
}

W.mode = "life"     -- "life" or "session"
W.tab = 1           -- 1 = Overview, 2.. = the sections in list order

local function skin() return OMQ.Skin end
local function col(name, fallback) local S = skin(); return (S and S[name]) or fallback end
local GOLD = function() return col("GOLD", { 1, 0.82, 0 }) end
local SAND = function() return col("SAND", { 0.91, 0.85, 0.69 }) end
local DIM = function() return col("DIM", { 0.73, 0.68, 0.59 }) end
local FAINT = function() return col("FAINT", { 0.55, 0.52, 0.46 }) end

local function classColor(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b } end
    return { 1, 1, 1 }
end

local function setColor(fs, c, a)
    if fs and fs.SetTextColor then fs:SetTextColor(c[1], c[2], c[3], a or 1) end
end

----------------------------------------------------------------------
-- Data (no frames): sections, people, one tile, first places
----------------------------------------------------------------------
function W.List(mode)
    return mode == "session" and OMQ.Ranking.sessionStats or OMQ.Ranking.lifetimeStats
end

-- { { name = heading, rows = { def, ... } }, ... }
function W.Sections(mode)
    local out, cur = {}, nil
    for _, d in ipairs(W.List(mode)) do
        if d.heading then cur = { name = d.heading, rows = {} }; out[#out + 1] = cur
        elseif cur then d.section = cur.name; cur.rows[#cur.rows + 1] = d end
    end
    return out
end

function W.Tabs(mode)
    local tabs = { { name = "Overview" } }
    for _, s in ipairs(W.Sections(mode)) do tabs[#tabs + 1] = { name = s.name, rows = s.rows } end
    return tabs
end

-- people of the view; dim = offline (lifetime) or left the group (session)
function W.People(mode)
    local list
    if mode == "session" then list = OMQ:GetSessionTable() or {}
    else list = OMQ.Lifetime:GetPeople() or {} end
    for _, p in ipairs(list) do
        if mode == "session" then p.dim = p.away and true or false
        else p.dim = not p.online end
    end
    return list
end

local function find(mode, key)
    for _, d in ipairs(W.List(mode)) do if d.key == key then return d end end
end

-- one tile: my value and place, and every dad's row sorted by place (no data last)
function W.Tile(def, people)
    local entries, distinct, n = {}, {}, 0
    for _, p in ipairs(people) do
        local v = p.values and p.values[def.key]
        entries[#entries + 1] = { id = p.guid, value = v }
        if type(v) == "number" and not distinct[v] then distinct[v] = true; n = n + 1 end
    end
    local places = OMQ.Ranking.Rank(entries, def.best)
    local allSame = n <= 1
    local t = { def = def, allSame = allSame, rows = {} }
    for i, p in ipairs(people) do
        local v = p.values and p.values[def.key]
        local approx = def.approx or (def.key == "hit" and p.values and p.values.hitApprox)
        local r = { guid = p.guid, name = p.name or "?", class = p.class, dim = p.dim and true or false, value = v,
                    text = OMQ.Ranking.Format(def, v, approx), place = places[p.guid] or false, order = i }
        r.first = (r.place == 1 and not allSame) and true or false
        t.rows[#t.rows + 1] = r
        if p.isSelf then t.me = r end
    end
    table.sort(t.rows, function(a, b)
        local pa, pb = a.place or 99, b.place or 99
        if pa ~= pb then return pa < pb end
        return a.order < b.order
    end)
    t.me = t.me or t.rows[1]
    return t
end

-- first, second and third places per dad over all rows of the view; ties count for each, all-same rows count for nobody
function W.Medals(mode, people)
    local m = {}
    for _, p in ipairs(people) do m[p.guid] = { 0, 0, 0 } end
    for _, d in ipairs(W.List(mode)) do
        if d.key then
            local t = W.Tile(d, people)
            if not t.allSame then
                for _, r in ipairs(t.rows) do
                    if r.place and r.place <= 3 and m[r.guid] then m[r.guid][r.place] = m[r.guid][r.place] + 1 end
                end
            end
        end
    end
    return m
end

-- dads ordered by first places, then second places
function W.Leaders(mode, people)
    local m = W.Medals(mode, people)
    local list = {}
    for i, p in ipairs(people) do list[#list + 1] = { p = p, m = m[p.guid], order = i } end
    table.sort(list, function(a, b)
        if a.m[1] ~= b.m[1] then return a.m[1] > b.m[1] end
        if a.m[2] ~= b.m[2] then return a.m[2] > b.m[2] end
        return a.order < b.order
    end)
    return list, m
end

----------------------------------------------------------------------
-- Frames
----------------------------------------------------------------------
local frame

-- the top edge never moves: hang the window by its top left corner before it changes height
local function pinTop()
    local S = skin()
    if S and S.PinTop then return S.PinTop(frame) end
end
local tiles, cards, tabBtns = {}, {}, {}
W._ui = { tiles = tiles, cards = cards, tabs = tabBtns }

local function text(parent, size, c, title)
    local S = skin()
    local fs
    if S then fs = title and S.Title(parent, size, c) or S.Text(parent, size, c)
    else
        fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        if c then setColor(fs, c) end
    end
    return fs
end

local function tex(parent, layer, file)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    if file then t:SetTexture(MEDIA .. file) end
    return t
end

local function box(parent)
    local S = skin()
    if S and S.Box then return S.Box(parent) end
    local b = CreateFrame("Frame", nil, parent)
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.09, 0.067, 0.04, 1)
    return b
end

-- a medal: tinted disc with the place in it
local function medal(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.disc = tex(f, "ARTWORK", "Disc"); f.disc:SetAllPoints()
    f.num = text(f, size - 6, { 0.1, 0.07, 0.03 })
    if f.num.SetJustifyH then f.num:SetJustifyH("CENTER") end
    f.num:SetPoint("CENTER", 0, 0)
    return f
end
local function setMedal(f, place)
    if not place then f:Hide(); return end
    local c = MEDAL[place] or MEDAL_OTHER
    if f.disc.SetVertexColor then f.disc:SetVertexColor(c[1], c[2], c[3], 1) end
    f.num:SetText(tostring(place))
    f.place = place
    f:Show()
end

local function newTile()
    local t = box(frame.body)
    t:SetWidth(TILE_W)
    t.icon = tex(t, "ARTWORK"); t.icon:SetSize(44, 44); t.icon:SetPoint("TOPLEFT", 10, -10)
    t.label = text(t, 11, DIM()); t.label:SetPoint("TOPLEFT", 64, -13); t.label:SetWidth(TILE_W - 74)
    t.value = text(t, 19, SAND(), true); t.value:SetPoint("TOPLEFT", 64, -29)
    t.medal = medal(t, 16); t.medal:SetPoint("LEFT", t.value, "RIGHT", 6, 0)
    t.sep = t:CreateTexture(nil, "ARTWORK"); t.sep:SetHeight(1)
    t.sep:SetPoint("TOPLEFT", 10, -63); t.sep:SetPoint("TOPRIGHT", -10, -63)
    local ln = col("LINE", { 0.29, 0.23, 0.1 }); t.sep:SetColorTexture(ln[1], ln[2], ln[3], 1)
    t.rows = {}
    return t
end

local function tileRow(t, i)
    local r = t.rows[i]
    if r then return r end
    r = {}
    local y = -69 - (i - 1) * ROW_H
    r.rank = text(t, 10, FAINT()); r.rank:SetPoint("TOPLEFT", 10, y); r.rank:SetWidth(12)
    r.name = text(t, 11, SAND()); r.name:SetPoint("TOPLEFT", 26, y); r.name:SetWidth(100)
    r.value = text(t, 11, SAND()); r.value:SetPoint("TOPRIGHT", -10, y)
    if r.value.SetJustifyH then r.value:SetJustifyH("RIGHT") end
    r.crown = tex(t, "ARTWORK", "Crown"); r.crown:SetSize(13, 13); r.crown:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
    local g = GOLD(); if r.crown.SetVertexColor then r.crown:SetVertexColor(g[1], g[2], g[3], 1) end
    t.rows[i] = r
    return r
end

local function fillTile(t, data)
    local def = data.def
    t.key = def.key
    t.icon:SetTexture(MEDIA .. "Stat_" .. def.key)
    t.label:SetText(def.label)
    local me = data.me
    t.value:SetText(me and me.text or "no data")
    if not me or type(me.value) ~= "number" then setColor(t.value, FAINT())
    elseif me.first then setColor(t.value, GOLD()) else setColor(t.value, SAND()) end
    setMedal(t.medal, (me and not data.allSame and type(me.value) == "number") and me.place or nil)
    for i, r in ipairs(data.rows) do
        local row = tileRow(t, i)
        local a = r.dim and 0.5 or 1
        row.rank:SetText(r.place and tostring(r.place) or "-")
        setColor(row.rank, (r.place and MEDAL[r.place]) or FAINT(), a)
        row.name:SetText(r.name)
        setColor(row.name, classColor(r.class), a)
        row.value:SetText(r.text)
        setColor(row.value, type(r.value) ~= "number" and FAINT() or (r.first and GOLD() or SAND()), a)
        if r.first then row.crown:Show() else row.crown:Hide() end
        row.rank:Show(); row.name:Show(); row.value:Show()
    end
    for i = #data.rows + 1, #t.rows do
        local row = t.rows[i]
        row.rank:Hide(); row.name:Hide(); row.value:Hide(); row.crown:Hide()
    end
    t.data = data
    t:SetHeight(75 + #data.rows * ROW_H)
end

local function newCard()
    local c = box(frame.body)
    c:SetHeight(CARD_H)
    c.ring = tex(c, "ARTWORK", "Disc"); c.ring:SetSize(46, 46); c.ring:SetPoint("TOPLEFT", 10, -9)
    c.disc = tex(c, "ARTWORK", "Disc"); c.disc:SetSize(40, 40); c.disc:SetPoint("CENTER", c.ring, "CENTER", 0, 0)
    if c.disc.SetDrawLayer then c.disc:SetDrawLayer("ARTWORK", 2) end
    c.init = text(c, 20, { 0.07, 0.05, 0.03 }, true); c.init:SetPoint("CENTER", c.ring, "CENTER", 0, 0)
    if c.init.SetJustifyH then c.init:SetJustifyH("CENTER") end
    c.name = text(c, 15, SAND(), true); c.name:SetPoint("TOPLEFT", 64, -13)
    c.crown = tex(c, "ARTWORK", "Crown"); c.crown:SetSize(13, 13); c.crown:SetPoint("LEFT", c.name, "RIGHT", 5, 0)
    local g = GOLD(); if c.crown.SetVertexColor then c.crown:SetVertexColor(g[1], g[2], g[3], 1) end
    c.title = text(c, 10, FAINT()); c.title:SetPoint("TOPLEFT", 64, -32)
    c.place = text(c, 22, FAINT(), true); c.place:SetPoint("TOPRIGHT", -10, -12)
    if c.place.SetJustifyH then c.place:SetJustifyH("RIGHT") end
    c.medals = {}
    for k = 1, 3 do
        local m = medal(c, 15); m:SetPoint("BOTTOMLEFT", 10 + (k - 1) * 40, 8); setMedal(m, k)
        m.count = text(c, 12, SAND()); m.count:SetPoint("LEFT", m, "RIGHT", 4, 0)
        c.medals[k] = m
    end
    c.foot = text(c, 10, DIM()); c.foot:SetPoint("BOTTOMRIGHT", -10, 10); c.foot:SetText("first places")
    return c
end

local function fillCard(c, entry, n, w)
    local p = entry.p
    c:SetWidth(w)
    local cc = classColor(p.class)
    if c.disc.SetVertexColor then c.disc:SetVertexColor(cc[1], cc[2], cc[3], 1) end
    local ring = n == 1 and GOLD() or col("EDGE", { 0.54, 0.43, 0.17 })
    if c.ring.SetVertexColor then c.ring:SetVertexColor(ring[1], ring[2], ring[3], 1) end
    c.init:SetText(string.upper(string.sub(p.name or "?", 1, 1)))
    c.name:SetText(p.name or "?"); setColor(c.name, cc)
    if n == 1 then c.crown:Show() else c.crown:Hide() end
    local title = OMQ.Titles and OMQ.Titles.Get and OMQ.Titles:Get(p.guid)
    local sub = (p.dim and (W.mode == "life" and "OFFLINE" or "left the group")) or title or (p.isSelf and "YOU") or ""
    c.title:SetText(sub)
    setColor(c.title, (title and not p.dim) and GOLD() or FAINT())
    c.place:SetText(tostring(n)); setColor(c.place, MEDAL[n] or FAINT())
    for k = 1, 3 do c.medals[k].count:SetText(tostring(entry.m[k])) end
    c:SetAlpha(p.dim and 0.55 or 1)
    if c.SetBackdropBorderColor then c:SetBackdropBorderColor(ring[1], ring[2], ring[3], 1) end
    local S = skin()
    if S and S.EdgeColor and c.edges then S.EdgeColor(c.edges, n == 1 and GOLD() or col("LINE", { 0.29, 0.23, 0.1 })) end
    c.guid = p.guid
end

function W:Render()
    if not frame then return end
    local mode = W.mode
    local tabs = W.Tabs(mode)
    if W.tab > #tabs then W.tab = 1 end
    local people = W.People(mode)

    -- head strip
    local S = skin()
    if S and S.Paint then S.Paint(frame.segLife, mode == "life"); S.Paint(frame.segSession, mode == "session") end
    if mode == "session" then
        local info = OMQ.Measure and OMQ.Measure.GetSessionInfo and OMQ.Measure:GetSessionInfo()
        if info then
            local m = math.floor((info.elapsed or 0) / 60)
            frame.info:SetText(string.format("Session %s  ·  Levels %d-%d",
                m >= 60 and string.format("%dh %dm", math.floor(m / 60), m % 60) or string.format("%dm", m),
                info.startLevel or 0, info.level or 0))
        else frame.info:SetText("Session") end
        frame.foot:SetText("Values update every second  ·  Ctrl + left click on the minimap icon: new session")
    else
        local others = #people - 1
        frame.info:SetText(others > 0 and string.format("You + %d %s", others, others == 1 and "dad" or "dads") or "Only you so far")
        frame.foot:SetText("Dimmed = offline, last known values  ·  sums cover sessions of 10 minutes and longer")
    end

    -- tabs
    local x = PAD
    for i, t in ipairs(tabs) do
        local b = tabBtns[i]
        if not b then
            b = CreateFrame("Button", nil, frame)
            b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
            b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.06)
            b.icon = tex(b, "ARTWORK"); b.icon:SetSize(14, 14); b.icon:SetPoint("LEFT", 10, 0)
            b.label = text(b, 12, DIM()); b.label:SetPoint("LEFT", 29, 0)
            b.count = text(b, 10, FAINT()); b.count:SetPoint("LEFT", b.label, "RIGHT", 4, 0)
            b.edges = S and S.Edges and S.Edges(b, col("LINE", { 0.29, 0.23, 0.1 }), 1) or false
            local idx = i
            b:SetScript("OnClick", function() W.tab = idx; W:Render() end)
            tabBtns[i] = b
        end
        b.name = t.name
        b.icon:SetTexture(MEDIA .. (W.TAB_ICON[t.name] or "Tab_crown"))
        b.label:SetText(t.name)
        b.count:SetText(t.rows and tostring(#t.rows) or "")
        local on = i == W.tab
        local w = 40 + #t.name * 6.6 + (t.rows and 14 or 0)
        b:SetSize(w, 26)
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(STRIP_H + 6))
        x = x + w + 4
        local bg = on and { 0.17, 0.125, 0.063 } or { 0.07, 0.05, 0.03 }
        b.bg:SetColorTexture(bg[1], bg[2], bg[3], 1)
        local c = on and GOLD() or DIM()
        setColor(b.label, c)
        if b.icon.SetVertexColor then b.icon:SetVertexColor(c[1], c[2], c[3], 1) end
        if b.edges and S then S.EdgeColor(b.edges, on and col("EDGE", { 0.54, 0.43, 0.17 }) or col("LINE", { 0.29, 0.23, 0.1 })) end
        b.on = on
        b:Show()
    end
    for i = #tabs + 1, #tabBtns do tabBtns[i]:Hide() end

    -- body
    for _, t in ipairs(tiles) do t:Hide() end
    for _, c in ipairs(cards) do c:Hide() end
    local y = 0
    local list
    local tab = tabs[W.tab]
    if W.tab == 1 then
        local leaders = W.Leaders(mode, people)
        local n = math.max(1, #leaders)
        local cw = math.floor((WIDTH - PAD * 2 - (n - 1) * GAP) / n)
        for i, e in ipairs(leaders) do
            local c = cards[i] or newCard(); cards[i] = c
            fillCard(c, e, i, cw)
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", frame.body, "TOPLEFT", (i - 1) * (cw + GAP), y)
            c:Show()
        end
        y = y - CARD_H - 14
        frame.highlights:ClearAllPoints(); frame.highlights:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 0, y)
        frame.highlights:Show()
        y = y - 22
        list = {}
        for _, k in ipairs(W.HIGHLIGHTS[mode]) do local d = find(mode, k); if d then list[#list + 1] = d end end
    else
        frame.highlights:Hide()
        list = tab.rows
    end
    W.Sections(mode)    -- sets def.section
    local rowTop, rowH = y, 0
    for i, d in ipairs(list) do
        local t = tiles[i] or newTile(); tiles[i] = t
        fillTile(t, W.Tile(d, people))
        local c = (i - 1) % COLS
        if c == 0 and i > 1 then rowTop = rowTop - rowH - GAP; rowH = 0 end
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", frame.body, "TOPLEFT", c * (TILE_W + GAP), rowTop)
        rowH = math.max(rowH, 75 + #people * ROW_H)
        t:Show()
    end
    y = rowTop - rowH
    local bodyH = -y
    frame.body:SetSize(WIDTH - PAD * 2, bodyH)
    pinTop()
    frame:SetSize(WIDTH, STRIP_H + TABS_H + PAD + bodyH + PAD + FOOT_H)
end

local function build()
    local S = skin()
    frame = CreateFrame("Frame", "OneMoreQuestLifetime", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetSize(WIDTH, 400)
    -- hangs by its top edge (W.TOP below the screen top), so a longer tab only grows downward
    frame:SetPoint("TOP", UIParent, "TOP", 0, W.TOP)
    local p = OMQ.db and OMQ.db.lifetimeWindow
    if p and p[1] == "TOPLEFT" then frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[3], p[4]) end
    if S then S.Window(frame); S.Strip(frame, STRIP_H)
    else
        local bg = frame:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.059, 0.047, 0.035, 0.97)
    end

    -- head strip: drag handle, title, info, Session | Lifetime, close
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(STRIP_H)
    frame.bar = bar
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local l, t = pinTop()
        if OMQ.db and l then OMQ.db.lifetimeWindow = { "TOPLEFT", "BOTTOMLEFT", l, t } end
    end)
    frame.title = text(bar, 17, GOLD(), true); frame.title:SetPoint("LEFT", 12, 0); frame.title:SetText("Statistics")
    local close = S and S.Close(bar, function() W:Hide() end) or CreateFrame("Button", nil, bar)
    if not S then close:SetScript("OnClick", function() W:Hide() end) end
    close:SetPoint("RIGHT", -6, 0)
    frame.close = close
    local function segment(label, mode)
        local b = S and S.Button(bar, 74, 20, label, 12) or CreateFrame("Button", nil, bar)
        if not S then b:SetSize(74, 20) end
        b:SetScript("OnClick", function() W:SetMode(mode) end)
        return b
    end
    frame.segLife = segment("Lifetime", "life")
    frame.segLife:SetPoint("RIGHT", close, "LEFT", -10, 0)
    frame.segSession = segment("Session", "session")
    frame.segSession:SetPoint("RIGHT", frame.segLife, "LEFT", 0, 0)
    frame.info = text(bar, 12, DIM()); frame.info:SetPoint("RIGHT", frame.segSession, "LEFT", -10, 0)
    if frame.info.SetJustifyH then frame.info:SetJustifyH("RIGHT") end

    -- line under the tabs
    local ln = col("LINE", { 0.29, 0.23, 0.1 })
    frame.tabLine = frame:CreateTexture(nil, "ARTWORK"); frame.tabLine:SetHeight(1)
    frame.tabLine:SetPoint("TOPLEFT", 2, -(STRIP_H + TABS_H - 2)); frame.tabLine:SetPoint("TOPRIGHT", -2, -(STRIP_H + TABS_H - 2))
    frame.tabLine:SetColorTexture(ln[1], ln[2], ln[3], 1)

    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -(STRIP_H + TABS_H + PAD))
    frame.highlights = text(frame.body, 13, GOLD(), true); frame.highlights:SetText("Highlights")

    frame.footLine = frame:CreateTexture(nil, "ARTWORK"); frame.footLine:SetHeight(1)
    frame.footLine:SetPoint("BOTTOMLEFT", 2, FOOT_H); frame.footLine:SetPoint("BOTTOMRIGHT", -2, FOOT_H)
    frame.footLine:SetColorTexture(ln[1], ln[2], ln[3], 1)
    frame.foot = text(frame, 11, FAINT()); frame.foot:SetPoint("BOTTOM", 0, 8)
    if frame.foot.SetJustifyH then frame.foot:SetJustifyH("CENTER") end

    local acc = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc >= (W.mode == "session" and 1 or 5) then acc = 0; W:Render() end
    end)
    frame:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestLifetime") end
end

function W:SetMode(mode)
    W.mode = mode == "session" and "session" or "life"
    if mode == "life" then OMQ.Lifetime:ScanInBackground() end
    self:Render()
end

function W:SetTab(i) W.tab = i; self:Render() end

function W:Show(mode)
    if not frame then build() end
    if mode then W.mode = mode == "session" and "session" or "life" end
    OMQ.Lifetime:ScanInBackground()     -- no freeze on open (decision 374), redrawn when done
    self:Render()
    frame:Show()
end

function W:Hide() if frame then frame:Hide() end end

function W:Toggle()
    if frame and frame:IsShown() then self:Hide() else self:Show("life") end
end

OMQ:On("MINIMAP_LEFT_CLICK", function() W:Toggle() end)

OMQ:On("STATISTICS_SCANNED", function()
    if frame and frame:IsShown() then W:Render() end
end)
