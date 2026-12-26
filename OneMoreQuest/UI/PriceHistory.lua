-- One More Quest: price history and the History Check (decision 819).
-- Every auction scan (UI/CraftPrices.lua, full or partial) adds its prices to a day value per item: the average
-- of all scans of that day (price of one piece and the quantity on offer). 14 days are kept, older days drop out.
-- The history is only shown, it never changes buying or selling (MadDadVibe):
--   * item tooltip: the Auction line ends with the growth of the last week, e.g. "(+12%)" green / "(-8%)" red:
--     median of the day values of the last 7 days against the median of the 7 days before, only when both weeks
--     have at least 3 days with data;
--   * History Check: a check bar icon or Alt + click on an item (bags, chat links, ...) opens a window: on top a
--     search box with up to 10 matches (items that have a history), below the graph of the last 14 days - the
--     price as a gold line with a point per day, the quantity on offer as grey bars behind it, the vendor price as
--     a dashed line; hovering a day shows date, price, quantity and the change to the day before.
-- Search history (decision 844): a small clock icon right of the search box (it replaced the hint text) opens
-- the last 10 items looked at (picked from the search or opened with Alt + click), newest first; a click jumps to
-- that item. Kept for all characters in OMQDB.priceHistRecent (item ids).
-- Shopping list (decision 868): a bag icon right of the item name puts the item on the shopping list "Historie"
-- (one list per character, UI/Shopping.lua S.AddItem): left click +1, Shift + left click +1 stack; right click -1,
-- Shift + right click -1 stack; at 0 the item leaves the list. The plan price is the scan price of the click. The
-- tooltip says how many are on the list, a short green note under the icon answers each click (no chat line).
-- German and English (decision 986): the search also finds the name in the other language (UI/ItemNames.lua), such a
-- match shows the game's name with the other one grey behind it. The quick search (Shift-Space, UI/QuickSearch.lua)
-- uses the same search.
-- New look (decision 1018): brown window of UI/Skin.lua, tiles, a gold graph with glow, area, median and hover box.
-- Storage: OMQDB.priceHist[realm][itemID] = "day:avg:n:qty,..." (base 36, days ascending), compact because a scan
-- holds about 14,000 items. The neutral auction houses are never scanned, so they never enter the history.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local H = {}
OMQ.PriceHistory = H

H.DAYS = 14                 -- days kept and drawn
H.WEEK = 7
H.MIN_DAYS = 3              -- days with data each week needs for the growth
H.CHUNK = 1500              -- items written per frame after a scan (no freeze with 14,000 items)
H.MAX_HITS = 10
H.MIN_CHARS = 2
H.MAX_RECENT = 10          -- items in the search history
H.NAME_BATCH = 150          -- item names asked from the game per second while the window is open
H.SHOP_KEY = "hist"         -- the shopping list of the History Check (decision 868)
H.SHOP_TITLE = "Historie"
H.NOTE_SECS = 3

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function stamp() return time() end

----------------------------------------------------------------------
-- Codec (pure)
----------------------------------------------------------------------
local DIG = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local s = ""
    while n > 0 do
        local d = n % 36
        s = DIG:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    end
    return s
end
H.B36 = b36
-- "day:avg:n:qty,..." -> { { day, avg, n, qty }, ... }
function H.Decode(s)
    local out = {}
    if type(s) ~= "string" then return out end
    for d, a, n, q in s:gmatch("(%w+):(%w+):(%w+):(%w+)") do
        out[#out + 1] = { tonumber(d, 36), tonumber(a, 36), tonumber(n, 36), tonumber(q, 36) }
    end
    return out
end
function H.Encode(list)
    local t = {}
    for i, e in ipairs(list) do t[i] = b36(e[1]) .. ":" .. b36(e[2]) .. ":" .. b36(e[3]) .. ":" .. b36(e[4]) end
    return table.concat(t, ",")
end

-- the local calendar day of a time (days since 1970, counted at local noon so summer time never shifts it)
function H.Day(t)
    local d = date("*t", t or stamp())
    return math.floor(time({ year = d.year, month = d.month, day = d.day, hour = 12 }) / 86400)
end
function H.DayTime(day) return day * 86400 + 43200 end

-- adds one scan price to a decoded list (average of all scans of the day) and drops the days too old
function H.Add(list, day, price, qty)
    local last = list[#list]
    if last and last[1] == day then
        local n = last[3]
        last[2] = math.floor((last[2] * n + price) / (n + 1) + 0.5)
        last[4] = math.floor((last[4] * n + qty) / (n + 1) + 0.5)
        last[3] = n + 1
    elseif not last or last[1] < day then
        list[#list + 1] = { day, math.floor(price + 0.5), 1, math.floor(qty + 0.5) }
    end
    local first = day - H.DAYS + 1
    while list[1] and list[1][1] < first do table.remove(list, 1) end
    return list
end

local function median(t)
    if #t == 0 then return nil end
    table.sort(t)
    local m = math.floor((#t + 1) / 2)
    if #t % 2 == 1 then return t[m] end
    return (t[m] + t[m + 1]) / 2
end
H.Median = median

-- growth in percent: median of the last 7 days against the median of the 7 days before (nil: too few days)
function H.GrowthOf(list, today)
    today = today or H.Day()
    local now, before = {}, {}
    for _, e in ipairs(list) do
        local age = today - e[1]
        if age >= 0 and age < H.WEEK then now[#now + 1] = e[2]
        elseif age >= H.WEEK and age < 2 * H.WEEK then before[#before + 1] = e[2] end
    end
    if #now < H.MIN_DAYS or #before < H.MIN_DAYS then return nil end
    local a, b = median(now), median(before)
    if not a or not b or b <= 0 then return nil end
    return math.floor((a / b - 1) * 100 + 0.5)
end

----------------------------------------------------------------------
-- Store
----------------------------------------------------------------------
local function realm()
    local P = OMQ.Prices
    return (P and P.Realm and P.Realm()) or ""
end
function H.Store()
    OMQDB = OMQDB or {}
    OMQDB.priceHist = OMQDB.priceHist or {}
    local all, r = OMQDB.priceHist, realm()
    if r ~= "" and all[""] then                       -- the realm name came empty once (fix 711): merge it
        all[r] = all[r] or {}
        for id, s in pairs(all[""]) do if not all[r][id] then all[r][id] = s end end
        all[""] = nil
    end
    all[r] = all[r] or {}
    return all[r]
end
function H.Names()
    OMQDB = OMQDB or {}
    OMQDB.priceHistNames = OMQDB.priceHistNames or {}
    return OMQDB.priceHistNames
end
function H.List(id) return H.Decode(H.Store()[id]) end
function H.Growth(id)
    local s = H.Store()[id]
    if not s then return nil end
    return H.GrowthOf(H.Decode(s))
end

-- the tooltip text behind the Auction price: " (+12%)" green, " (-8%)" red, " (0%)" grey
function H.GrowthText(id)
    local g = H.Growth(id)
    if not g then return nil end
    local c = g > 0 and "40ff40" or (g < 0 and "ff4040" or "9d9d9d")
    return string.format("  |cff%s(%s%d%%)|r", c, g > 0 and "+" or "", g)
end

local queue, qi, qday
local function itemName(id)
    local name
    if C_Item and C_Item.GetItemNameByID then
        local ok, n = pcall(C_Item.GetItemNameByID, id)
        if ok and type(n) == "string" and not isSecret(n) and n ~= "" then name = n end
    end
    if not name and GetItemInfo then
        local ok, n = pcall(GetItemInfo, id)
        if ok and type(n) == "string" and not isSecret(n) and n ~= "" then name = n end
    end
    if name then H.Names()[id] = name end
    return name or H.Names()[id]
end
H.ItemName = itemName

-- the item quality (0 grey .. 5 orange), nil while the game does not know the item yet
function H.Quality(id)
    if not id then return nil end
    local q
    if C_Item and C_Item.GetItemQualityByID then
        local ok, v = pcall(C_Item.GetItemQualityByID, id)
        if ok then q = v end
    end
    if q == nil then
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if get then
            local ok, _, _, v = pcall(get, id)
            if ok then q = v end
        end
    end
    q = tonumber(q)
    if not q or isSecret(q) then return nil end
    return q
end
-- the name colour of an item in the game's quality colours (white while unknown)
function H.QualityRGB(id)
    local q = H.Quality(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.r then return c.r, c.g, c.b, q end
    return 1, 1, 1, q
end
-- the game's item tooltip over the item name of the history view
function H.HeadTip(self)
    local id = H.Selected and H.Selected()
    if not (GameTooltip and id) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id)
    else GameTooltip:SetHyperlink("item:" .. id) end
    GameTooltip:Show()
end

local function work()
    if not queue then return end
    local st = H.Store()
    local stop = math.min(#queue, qi + H.CHUNK - 1)
    for i = qi, stop do
        local e = queue[i]
        st[e[1]] = H.Encode(H.Add(H.Decode(st[e[1]]), qday, e[2], e[3]))
    end
    qi = stop + 1
    if qi > #queue then
        queue = nil
        H.lastRecord = { day = qday, items = stop, at = stamp() }
        if H.IsOpen and H:IsOpen() then H.Render() end
        return
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, work) else work() end
end
-- called by the scan when it ends: items = { [id] = { p = unit price, q = quantity } }, seen = { [id] = true } (only
-- the prices this scan saw count; the ones a full scan keeps from before are not a new value of the day)
function H.Record(items, seen)
    if type(items) ~= "table" then return 0 end
    local list = {}
    for id, e in pairs(items) do
        if (not seen or seen[id]) and type(id) == "number" and type(e) == "table" and type(e.p) == "number" and e.p > 0 then
            list[#list + 1] = { id, e.p, tonumber(e.q) or 0 }
        end
    end
    if #list == 0 then return 0 end
    if queue then for i = qi, #queue do list[#list + 1] = queue[i] end end   -- a scan still being written: keep it
    queue, qi, qday = list, 1, H.Day()
    work()
    return #list
end
function H.Busy() return queue ~= nil end

-- drops days older than 14 days of items no scan saw for a while (once per login)
function H.Prune()
    local st, first = H.Store(), H.Day() - H.DAYS + 1
    for id, s in pairs(st) do
        local l = H.Decode(s)
        local n = #l
        while l[1] and l[1][1] < first do table.remove(l, 1) end
        if #l == 0 then st[id] = nil; H.Names()[id] = nil
        elseif #l ~= n then st[id] = H.Encode(l) end
    end
end

----------------------------------------------------------------------
-- Search history (pure, tested): item ids, newest first, no doubles
----------------------------------------------------------------------
function H.Recent()
    OMQDB = OMQDB or {}
    if type(OMQDB.priceHistRecent) ~= "table" then OMQDB.priceHistRecent = {} end
    return OMQDB.priceHistRecent
end
function H.Remember(id)
    id = tonumber(id)
    if not id then return end
    local r = H.Recent()
    for i = #r, 1, -1 do if r[i] == id then table.remove(r, i) end end
    table.insert(r, 1, id)
    while #r > H.MAX_RECENT do table.remove(r) end
end

----------------------------------------------------------------------
-- Search
----------------------------------------------------------------------
local function lower(s)
    local N = OMQ.ItemNames
    if N and N.Lower then return N.Lower(s) end
    return (string.lower(s or ""))
end
-- items with a history whose name contains the text (case-insensitive), best first: names starting with it, shorter.
-- The name in the other language counts too (decision 986, UI/ItemNames.lua): such a hit keeps the game's name and
-- carries the other one in alt ("Zauberöl (Wizard Oil)"); without a game name the other name is shown.
function H.Search(text)
    text = lower(text):gsub("^%s+", ""):gsub("%s+$", "")
    if #text < H.MIN_CHARS then return {} end
    local hits = {}
    local N = OMQ.ItemNames
    for id in pairs(H.Store()) do
        local name = H.Names()[id] or itemName(id)
        local at = name and lower(name):find(text, 1, true)
        if at then
            hits[#hits + 1] = { id = id, name = name, start = at == 1 }
        elseif N and N.OtherLower then
            local o = N.OtherLower(id)
            local oat = o and o:find(text, 1, true)
            if oat then
                local other = N.Other(id)
                hits[#hits + 1] = { id = id, name = name or other, alt = name and other or nil, start = oat == 1 }
            end
        end
    end
    table.sort(hits, function(a, b)
        if a.start ~= b.start then return a.start end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.name < b.name
    end)
    while #hits > H.MAX_HITS do table.remove(hits) end
    return hits
end

-- names of history items the game has not told yet are asked for a few per second while the window is open
local nameTicker
local function askNames()
    local Q = OMQ.QuickSearch
    if not ((H.IsOpen and H:IsOpen()) or (Q and Q.IsOpen and Q:IsOpen())) then nameTicker = nil; return end
    local n, names = 0, H.Names()
    local req = C_Item and C_Item.RequestLoadItemDataByID
    for id in pairs(H.Store()) do
        if not names[id] and not itemName(id) then
            if req then pcall(req, id) end
            n = n + 1
            if n >= H.NAME_BATCH then break end
        end
    end
    if n > 0 and C_Timer and C_Timer.After then C_Timer.After(1, askNames) else nameTicker = nil end
end
-- the quick search asks the names too while it is open (decision 986)
function H.AskNames() if not nameTicker then nameTicker = true; askNames() end end
-- the text of a match row: the game's name, the other language's name grey behind it
function H.HitLabel(h)
    if not h then return "" end
    if h.alt then return h.name .. " |cff9d9d9d(" .. h.alt .. ")|r" end
    return h.name or ""
end

----------------------------------------------------------------------
-- The graph data (pure, tested)
----------------------------------------------------------------------
-- 14 day slots, oldest first: { day, price or nil, qty or nil, change % to the day before with data }
function H.Series(id, today)
    today = today or H.Day()
    local byDay = {}
    for _, e in ipairs(H.List(id)) do byDay[e[1]] = e end
    local out, prev = {}, nil
    for i = 1, H.DAYS do
        local day = today - H.DAYS + i
        local e = byDay[day]
        local s = { day = day }
        if e then
            s.price, s.qty, s.n = e[2], e[4], e[3]
            if prev and prev > 0 then s.change = math.floor((e[2] / prev - 1) * 100 + 0.5) end
            prev = e[2]
        end
        out[i] = s
    end
    return out
end
-- the price range of the graph: a little room above and below the values (and the vendor price when it is close)
function H.Range(series, vendor)
    local lo, hi
    for _, s in ipairs(series) do
        if s.price then lo = math.min(lo or s.price, s.price); hi = math.max(hi or s.price, s.price) end
    end
    if not lo then return nil end
    if vendor and vendor > 0 and vendor >= lo * 0.5 and vendor <= hi * 1.5 then
        lo, hi = math.min(lo, vendor), math.max(hi, vendor)
    end
    local pad = math.max((hi - lo) * 0.1, hi * 0.05, 1)
    return math.max(0, math.floor(lo - pad)), math.ceil(hi + pad)
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
-- The look (decision 1018, MadDadVibe): the window of the Flip Report and the auction house (UI/Skin.lua): brown
-- ground, 2 px edge, a head strip with coin, title, search box and the clock; the item with its icon in the quality
-- colour and the shopping list button; four tiles (today, last week, low / high, on offer today); the graph in a box:
-- grid lines, a gold line with a soft glow, a gold area below it fading out, round points, a ring around today, the
-- 14-day middle (median) dashed, a day without a scan bridged with a grey dotted line, the vendor price dashed when it
-- is close; the quantity on offer as bars in an own lane below. Hovering a day draws a thin line through it, rings
-- its point and shows a brown box with price, quantity, the change to the day before and the scans of that day.
-- Purely visual: what the window does and where it is clicked stays as before.
local W = 640                          -- window width
local GH, QH = 180, 34                 -- graph height, quantity lane height
local BOXX, BOXY = 14, 172             -- the graph box (left, top)
local BOXW = W - 2 * BOXX
local GX = 60                          -- graph left inside the box
local GW = BOXW - GX - 12              -- graph width
local BOXH = 12 + 16 + GH + 4 + 14 + 6 + QH + 8
local WH = BOXY + BOXH + 30            -- window height
local TILE_W = (W - 2 * BOXX - 3 * 8) / 4
local DISC = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local win, box, hitRows, graph, qlane, sub, subR, head, headBtn, headSub, headIcon, headEdges, emptyFs, recentBtn
local shopBtn, shopNote, tiles, legend, hoverUI, tip, holder, hint
local selected, hits, recentMode = nil, {}, false
local pool = { lines = {}, dots = {}, bars = {}, dash = {}, cols = {}, labels = {}, fill = {}, grid = {}, discs = {} }
H._view = {}
H._pool = pool

local function SK() return OMQ.Skin end
local function money(c)
    local AH = OMQ.AuctionHelper
    if AH and AH.Money then return AH.Money(c) end
    c = math.floor(c or 0)
    local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if s > 0 then t[#t + 1] = s .. "s" end
    if (cc > 0 and g == 0) or #t == 0 then t[#t + 1] = cc .. "c" end
    return table.concat(t, " ")
end
H.Money = money
local function dayText(day) return date("%d.%m.", H.DayTime(day)) end

-- colours of the look (the shared ones come from UI/Skin.lua)
local C = {
    gold = { 1, 0.82, 0 }, sand = { 0.91, 0.85, 0.69 }, dim = { 0.73, 0.68, 0.59 }, faint = { 0.55, 0.52, 0.46 },
    green = { 0.25, 0.82, 0.25 }, red = { 1, 0.42, 0.31 }, grey = { 0.62, 0.62, 0.62 },
    grid = { 0.18, 0.14, 0.086 }, bar = { 0.29, 0.23, 0.1 }, barToday = { 0.54, 0.43, 0.17 }, barHover = { 0.79, 0.64, 0.15 },
    box = { 0.09, 0.067, 0.04 },
}
local function rgb(c) return c[1], c[2], c[3] end
local function hex(c) return string.format("%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
-- the colour of a change: green up, red down, grey none
local function changeColor(v) if not v or v == 0 then return C.grey end return v > 0 and C.green or C.red end
H.ChangeColor = changeColor
local function signed(v) return (v > 0 and "+" or "") .. v .. "%" end

local function text(parent, size, c, title, flags)
    local S = SK()
    if S and S.Text then return S.Text(parent, size, c, title and S.TITLE_FONT or nil, flags) end
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
    if c and fs.SetTextColor then fs:SetTextColor(rgb(c)) end
    return fs
end
local function panel(f, ground, edge)
    local S = SK()
    if S and S.Panel then return S.Panel(f, ground, edge) end
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(rgb(ground or C.box))
    return bg, {}
end
local function edges(f, c, w)
    local S = SK()
    if S and S.Edges then return S.Edges(f, c, w) end
    return {}
end
local function edgeColor(list, c)
    for _, l in ipairs(list or {}) do if l.SetColorTexture then l:SetColorTexture(c[1], c[2], c[3], 1) end end
end

-- pooled textures of the graph (hidden and handed out again on every draw)
local function get(kind, parent, layer, sub)
    local p = pool[kind]
    p.n = (p.n or 0) + 1
    local t = p[p.n]
    if not t then t = (parent or graph):CreateTexture(nil, layer or "ARTWORK", nil, sub or 0); p[p.n] = t end
    if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end
    t:Show()
    return t
end
local function resetPool()
    for k, p in pairs(pool) do
        if k ~= "cols" then
            for i = 1, (p.n or 0) do if p[i] and p[i].Hide then p[i]:Hide() end end
            p.n = 0
        end
    end
end
-- a round point: a white disc texture tinted (size px, colour, alpha)
local function disc(x, y, size, c, a, sub)
    local d = get("discs", graph, "OVERLAY", sub or 2)
    d:SetTexture(DISC)
    if d.SetVertexColor then d:SetVertexColor(c[1], c[2], c[3], a or 1) end
    d:SetSize(size, size)
    d:ClearAllPoints()
    d:SetPoint("CENTER", graph, "BOTTOMLEFT", x, y)
    return d
end
-- a line between two points of the graph: a Line object where the client has one, otherwise small dots
local function drawLine(x1, y1, x2, y2, c, w, a, layerSub)
    local L = pool.lines
    L.n = (L.n or 0) + 1
    local ln = L[L.n]
    if not ln and graph.CreateLine then
        local ok, made = pcall(graph.CreateLine, graph, nil, "OVERLAY", nil, layerSub or 1)
        if ok and made and made.SetStartPoint then ln = made; L[L.n] = ln end
    end
    if ln and ln.SetStartPoint then
        ln:SetColorTexture(c[1], c[2], c[3], a or 1)
        if ln.SetThickness then ln:SetThickness(w or 2) end
        ln:SetStartPoint("BOTTOMLEFT", graph, x1, y1)
        ln:SetEndPoint("BOTTOMLEFT", graph, x2, y2)
        ln:Show()
        return true
    end
    L.n = L.n - 1
    if (a or 1) < 0.5 then return false end          -- the glow needs real lines; dots would only smear
    local steps = math.max(1, math.floor(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 3))
    for i = 0, steps do
        local d = get("dash", graph, "OVERLAY", 1)
        d:SetColorTexture(c[1], c[2], c[3], a or 1)
        d:SetSize(w or 2, w or 2)
        d:ClearAllPoints()
        d:SetPoint("CENTER", graph, "BOTTOMLEFT", x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps)
    end
    return false
end
-- a dotted or dashed line: pieces of len px every step px from (x1,y1) to (x2,y2)
local function dotted(x1, y1, x2, y2, c, a, len, step, thick)
    local dist = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    local n = math.max(1, math.floor(dist / step))
    for i = 0, n do
        local f = i / n
        local d = get("dash", graph, "ARTWORK", 1)
        d:SetColorTexture(c[1], c[2], c[3], a or 1)
        if y1 == y2 then d:SetSize(len, thick or 1) else d:SetSize(thick or 2, thick or 2) end
        d:ClearAllPoints()
        d:SetPoint("CENTER", graph, "BOTTOMLEFT", x1 + (x2 - x1) * f, y1 + (y2 - y1) * f)
    end
    return n + 1
end
-- the gold area below the line: thin columns from the bottom up to the line, fading out downwards
H.FILL_STEP = 3
local function fillArea(x1, y1, x2, y2)
    local n = 0
    local x = x1
    while x < x2 do
        local w = math.min(H.FILL_STEP, x2 - x)
        local f = ((x + w / 2) - x1) / math.max(1, x2 - x1)
        local top = y1 + (y2 - y1) * f
        if top > 0.5 then
            local t = get("fill", graph, "BORDER", 1)
            t:SetColorTexture(1, 1, 1, 1)
            local made = false
            if t.SetGradient and CreateColor then
                made = pcall(t.SetGradient, t, "VERTICAL", CreateColor(1, 0.82, 0, 0), CreateColor(1, 0.82, 0, 0.30))
            end
            if not made then t:SetColorTexture(1, 0.82, 0, 0.12) end
            t:ClearAllPoints()
            t:SetSize(w, top)
            t:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", x, 0)
            n = n + 1
        end
        x = x + w
    end
    return n
end

----------------------------------------------------------------------
-- The tiles and the day box (pure, tested)
----------------------------------------------------------------------
-- the four tiles: { label, value, value colour, sub line, sub colour } from the series
function H.Tiles(series, growth)
    local last, prevPrice, lo, hi, loDay, hiDay, qMin, qMax, qSum, qN
    for _, s in ipairs(series) do
        if s.price then
            if last then prevPrice = last.price end
            last = s
            if not lo or s.price < lo then lo, loDay = s.price, s.day end
            if not hi or s.price >= hi then hi, hiDay = s.price, s.day end
            local q = s.qty or 0
            qMin, qMax = math.min(qMin or q, q), math.max(qMax or q, q)
            qSum, qN = (qSum or 0) + q, (qN or 0) + 1
        end
    end
    local today = series[#series] and series[#series].day
    local function when(d) return d == today and "today" or dayText(d) end
    local t = {}
    if last then
        local isToday = last.day == today
        local ch = last.change
        t[1] = { isToday and "Today" or ("Last scan " .. dayText(last.day)), money(last.price), C.gold,
                 ch and (signed(ch) .. " vs day before") or "first day with a price", changeColor(ch) }
    else
        t[1] = { "Today", "-", C.faint, "no price yet", C.faint }
    end
    if growth then
        t[2] = { "Last week", signed(growth), changeColor(growth), "median vs week before", C.dim }
    else
        t[2] = { "Last week", "-", C.faint, "not enough days yet", C.faint }
    end
    if lo then
        t[3] = { "Low / High", money(lo) .. " / " .. money(hi), C.sand, when(loDay) .. " / " .. when(hiDay), C.dim, lo = money(lo), hi = money(hi) }
    else
        t[3] = { "Low / High", "-", C.faint, "", C.faint }
    end
    if last then
        local q = last.qty or 0
        local note, nc = string.format("14-day average %d", math.floor(qSum / qN + 0.5)), C.dim
        if qN > 1 and qMin ~= qMax then
            if q <= qMin then note, nc = "fewest in 14 days", C.red
            elseif q >= qMax then note, nc = "most in 14 days", C.green end
        end
        t[4] = { last.day == today and "On offer today" or "On offer", tostring(q), C.sand, note, nc }
    else
        t[4] = { "On offer", "-", C.faint, "", C.faint }
    end
    return t
end
-- the lines of the day box: title, then { label, value, colour }
function H.TipLines(s)
    local out = { title = date("%A %d.%m.", H.DayTime(s.day)) }
    if s.price then
        out[#out + 1] = { "Price (day average)", money(s.price), { 1, 1, 1 } }
        out[#out + 1] = { "On offer", tostring(s.qty or 0), { 1, 1, 1 } }
        if s.change then out[#out + 1] = { "Change to the day before", signed(s.change), changeColor(s.change) } end
        if s.n then out[#out + 1] = { "Scans that day", tostring(s.n), { 1, 1, 1 } } end
    else
        out.empty = "No scan on this day."
    end
    return out
end
-- the days without a scan between the first and the last day with a price
function H.Gaps(series)
    local first, last
    for i, s in ipairs(series) do if s.price then first = first or i; last = i end end
    local out = {}
    if not first then return out end
    for i = first, last do if not series[i].price then out[#out + 1] = series[i].day end end
    return out
end

----------------------------------------------------------------------
-- Hover
----------------------------------------------------------------------
local function showTip(col)
    local s = col.s
    if not (s and tip) then return end
    local lines = H.TipLines(s)
    H._tip = lines
    tip.title:SetText(lines.title)
    local n = 0
    for i = 1, 4 do
        local r, l = tip.rows[i], lines[i]
        if l then
            r.l:SetText(l[1]); r.v:SetText(l[2]); r.v:SetTextColor(rgb(l[3]))
            r.l:Show(); r.v:Show(); n = n + 1
        else
            r.l:Hide(); r.v:Hide()
        end
    end
    if lines.empty then tip.empty:SetText(lines.empty); tip.empty:Show(); n = 1 else tip.empty:Hide() end
    tip:SetSize(186, 28 + n * 15)
    tip:ClearAllPoints()
    local cx = col.cx or 0
    local py = col.py or GH / 2
    if cx > GW / 2 then tip:SetPoint("BOTTOMRIGHT", graph, "BOTTOMLEFT", cx - 14, math.min(GH - 10, py + 8))
    else tip:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", cx + 14, math.min(GH - 10, py + 8)) end
    tip:Show()
end
function H.ColTip(self)
    local s = self.s
    if not s then return end
    H._hover = self.i
    if hoverUI then
        hoverUI.line:ClearAllPoints()
        hoverUI.line:SetPoint("BOTTOM", graph, "BOTTOMLEFT", self.cx or 0, 0)
        hoverUI.line:Show()
        if s.price and self.py then
            hoverUI.ring:ClearAllPoints(); hoverUI.ring:SetPoint("CENTER", graph, "BOTTOMLEFT", self.cx, self.py); hoverUI.ring:Show()
            hoverUI.hole:ClearAllPoints(); hoverUI.hole:SetPoint("CENTER", graph, "BOTTOMLEFT", self.cx, self.py); hoverUI.hole:Show()
        end
        if self.qbar then self.qbar:SetColorTexture(C.barHover[1], C.barHover[2], C.barHover[3], 1) end
        if self.label then self.label:SetTextColor(rgb(C.gold)); self.label:Show() end
    end
    showTip(self)
end
function H.ColLeave(self)
    H._hover = nil
    if hoverUI then hoverUI.line:Hide(); hoverUI.ring:Hide(); hoverUI.hole:Hide() end
    if self and self.qbar then local c = self.barColor or C.bar; self.qbar:SetColorTexture(c[1], c[2], c[3], 1) end
    if self and self.label then
        if self.labelShown then self.label:SetTextColor(rgb(self.labelColor or C.dim)) else self.label:Hide() end
    end
    if tip then tip:Hide() end
end

function H.Select(id)
    selected = id
    H.Remember(id)
    hits, recentMode = {}, false
    H.RenderHits()
    if box and box.ClearFocus then box:ClearFocus() end
    H.Render()
end
function H.Selected() return selected end

function H.SetSearch(text)
    if box and box.GetText and box:GetText() ~= text and box.SetText then box:SetText(text or "") end
    hits, recentMode = H.Search(text), false
    H.RenderHits()
end

-- the clock icon: shows the search history in the match list (a second click closes it)
function H.ToggleRecent()
    if recentMode then hits, recentMode = {}, false; H.RenderHits(); return end
    hits = {}
    for _, id in ipairs(H.Recent()) do
        hits[#hits + 1] = { id = id, name = H.Names()[id] or itemName(id) or ("item " .. id) }
    end
    if #hits == 0 then hits[1] = { name = "No searches yet" } end
    recentMode = true
    if box and box.ClearFocus then box:ClearFocus() end
    H.RenderHits()
end
function H.RecentShown() return recentMode end
function H.RecentTip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Search history")
    GameTooltip:AddLine("Click: the last " .. H.MAX_RECENT .. " items you looked at.", 1, 1, 1)
    GameTooltip:AddLine("Alt + click an item anywhere opens it here too.", 0.62, 0.62, 0.62)
    GameTooltip:Show()
end


-- the price shown behind a match: the newest scan price, else the newest day of the history
local function hitPrice(id)
    if not id then return nil end
    local p = H.PlanPrice and H.PlanPrice(id)
    return p and money(p) or nil
end
function H.RenderHits()
    if not hitRows then return end
    H._view.hits = {}
    local shown = 0
    for i = 1, H.MAX_HITS do
        local r, h = hitRows[i], hits[i]
        r.hit = h
        if h then
            local icon = h.id and GetItemIcon and GetItemIcon(h.id)
            if (not icon) and h.id and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(h.id) end
            if h.id then r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); r.icon:Show() else r.icon:Hide() end
            local qr, qg, qb = 1, 1, 1
            if h.id then qr, qg, qb = H.QualityRGB(h.id) end
            r.name:SetText(H.HitLabel(h))
            r.name:SetTextColor(qr, qg, qb)
            edgeColor(r.iconEdges, { qr, qg, qb })
            r.price:SetText(h.id and hitPrice(h.id) or "")
            r:Show()
            H._view.hits[i] = H.HitLabel(h)
            shown = i
        else
            r:Hide()
        end
    end
    local bg = hitRows.bg
    if bg then
        if shown > 0 then
            local n = 0
            for _ in pairs(H.Store()) do n = n + 1 end
            local foot = recentMode and "The last items you looked at" or
                string.format("%d of %d items with a history  -  Enter: first hit", shown, n)
            hitRows.foot:SetText(foot)
            H._view.hitFoot = foot
            bg:SetSize(330, shown * 28 + 24)
            bg:Show()
        else
            bg:Hide()
        end
    end
end

----------------------------------------------------------------------
-- Shopping list "Historie" (decision 868)
----------------------------------------------------------------------
-- pieces in one stack of an item (1 when the game does not know it yet)
function H.StackSize(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not (get and id) then return 1 end
    local ok, _, _, _, _, _, _, _, stack = pcall(get, id)
    stack = ok and tonumber(stack) or nil
    if not stack or isSecret(stack) or stack < 1 then return 1 end
    return math.floor(stack)
end
-- the price per piece for the list: the newest scan price, else the newest day of the history
function H.PlanPrice(id)
    local P = OMQ.Prices
    local p = P and P.Auction and P.Auction(id)
    if type(p) == "number" and not isSecret(p) and p > 0 then return p end
    local l = H.List(id)
    local last = l[#l]
    return last and last[2] and last[2] > 0 and last[2] or nil
end
function H.ShopCount(id)
    local S = OMQ.Shopping
    if not (S and S.ItemCount and id) then return 0 end
    return (S.ItemCount(H.SHOP_KEY, id))
end
-- a click on the bag icon: left = more, right = fewer; Shift = a whole stack. Returns the delta and the new count.
function H.ShopClick(button, shift, id)
    id = id or selected
    local S = OMQ.Shopping
    if not (id and S and S.AddItem) then return nil end
    local step = shift and H.StackSize(id) or 1
    local delta = (button == "RightButton") and -step or step
    local before = H.ShopCount(id)
    if delta < 0 and before <= 0 then H.ShopNote("Not on the list \"" .. H.SHOP_TITLE .. "\".", true); return 0, 0 end
    local _, n = S.AddItem(H.SHOP_KEY, H.SHOP_TITLE, id, delta, H.PlanPrice(id))
    n = n or 0
    local text
    if n <= 0 then text = "Taken off the list \"" .. H.SHOP_TITLE .. "\"."
    else text = string.format("%s%d (%d on the list)", (n - before) >= 0 and "+" or "", n - before, n) end
    H.ShopNote(text, n - before < 0)
    H.ShopLabel()
    if shopBtn and shopBtn.IsMouseOver and shopBtn:IsMouseOver() then H.ShopTip(shopBtn) end
    return n - before, n
end
-- the short note under the bag icon
local noteToken = 0
function H.ShopNote(text, minus)
    H._note = text
    if not shopNote then return end
    shopNote:SetText(text or "")
    if minus then shopNote:SetTextColor(1, 0.82, 0.3) else shopNote:SetTextColor(0.25, 1, 0.25) end
    shopNote:Show()
    noteToken = noteToken + 1
    local mine = noteToken
    if C_Timer and C_Timer.After then
        C_Timer.After(H.NOTE_SECS, function() if mine == noteToken and shopNote then shopNote:Hide(); H._note = nil end end)
    end
end
function H.ShopTip(self)
    if not (GameTooltip and selected) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Shopping list \"" .. H.SHOP_TITLE .. "\"")
    local n = H.ShopCount(selected)
    GameTooltip:AddLine(n > 0 and string.format("On the list: %d", n) or "Not on the list yet.", 1, 1, 1)
    local stack = H.StackSize(selected)
    GameTooltip:AddLine(string.format("Left click: +1   Shift: +%d (a stack)", stack), 0.62, 0.62, 0.62)
    GameTooltip:AddLine(string.format("Right click: -1   Shift: -%d", stack), 0.62, 0.62, 0.62)
    GameTooltip:Show()
end


-- the shopping list button's label: "List" or "List 2"
function H.ShopLabel()
    if not shopBtn then return end
    local n = selected and H.ShopCount(selected) or 0
    local t = n > 0 and ("List  " .. n) or "List"
    if shopBtn.label then shopBtn.label:SetText(t) end
    H._view.shopLabel = t
end

local function tile(parent, x)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(TILE_W, 58)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -104)
    panel(b)
    b.l = text(b, 10, C.dim); b.l:SetPoint("TOPLEFT", 10, -7)
    b.v = text(b, 21, C.gold, true); b.v:SetPoint("TOPLEFT", 9, -19)
    b.v2 = text(b, 13, C.sand); b.v2:SetPoint("TOPLEFT", 10, -23)
    b.s = text(b, 10, C.dim); b.s:SetPoint("BOTTOMLEFT", 10, 7)
    return b
end

local function build()
    local S = SK()
    win = CreateFrame("Frame", "OneMoreQuestHistoryWindow", UIParent)
    win:SetSize(W, WH)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestHistoryWindow") end
    if S and S.Window then S.Window(win) ; S.Strip(win, 42)
    else local bg = win:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.059, 0.047, 0.035, 0.97) end
    local coin = win:CreateTexture(nil, "ARTWORK")
    coin:SetSize(24, 24); coin:SetPoint("TOPLEFT", 10, -9)
    coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    local title = text(win, 17, C.gold, true)
    title:SetPoint("TOPLEFT", 40, -12)
    title:SetText("History Check")
    local close = S and S.Close and S.Close(win, function() H:Close() end) or CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -10, -11)
    if not (S and S.Close) then close:SetScript("OnClick", function() H:Close() end) end

    -- the search box in the head strip
    holder = CreateFrame("Frame", nil, win)
    holder:SetSize(W - 170 - 72, 24)
    holder:SetPoint("TOPLEFT", 170, -9)
    local _, hEdges = panel(holder, { 0.07, 0.05, 0.03 })
    holder.edges = hEdges
    local glass = holder:CreateTexture(nil, "ARTWORK")
    glass:SetSize(14, 14); glass:SetPoint("LEFT", 6, 0)
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    if glass.SetVertexColor then glass:SetVertexColor(rgb(C.dim)) end
    box = CreateFrame("EditBox", "OneMoreQuestHistorySearch", holder)
    box:SetPoint("TOPLEFT", 24, 0); box:SetPoint("BOTTOMRIGHT", -6, 0)
    box:SetAutoFocus(false)
    if box.SetFontObject then pcall(box.SetFontObject, box, "ChatFontNormal") end
    if box.SetFont and S then pcall(box.SetFont, box, S.BODY_FONT, 12, "") end
    if box.SetTextColor then box:SetTextColor(rgb(C.sand)) end
    hint = text(holder, 12, C.faint)
    hint:SetPoint("LEFT", 26, 0)
    hint:SetText("Search an item...")
    local function hintShown()
        local t = box.GetText and box:GetText() or ""
        local focus = box.HasFocus and box:HasFocus()
        if (t == nil or t == "") and not focus then hint:Show() else hint:Hide() end
    end
    box:SetScript("OnTextChanged", function(self) H.SetSearch(self:GetText()); hintShown() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) if hits[1] and hits[1].id then H.Select(hits[1].id) else self:ClearFocus() end end)
    box:SetScript("OnEditFocusGained", function() edgeColor(holder.edges, C.barToday); hint:Hide() end)
    box:SetScript("OnEditFocusLost", function() edgeColor(holder.edges, { 0.29, 0.23, 0.1 }); hintShown() end)
    H._box = box
    -- search history icon (the clock)
    recentBtn = CreateFrame("Button", "OneMoreQuestHistoryRecent", win)
    recentBtn:SetSize(24, 24)
    recentBtn:SetPoint("LEFT", holder, "RIGHT", 6, 0)
    panel(recentBtn, { 0.07, 0.05, 0.03 })
    recentBtn.icon = recentBtn:CreateTexture(nil, "ARTWORK")
    recentBtn.icon:SetPoint("TOPLEFT", 3, -3); recentBtn.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    recentBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    recentBtn.hl = recentBtn:CreateTexture(nil, "HIGHLIGHT")
    recentBtn.hl:SetAllPoints(); recentBtn.hl:SetColorTexture(1, 1, 1, 0.15)
    recentBtn:SetScript("OnClick", function() H.ToggleRecent() end)
    recentBtn:SetScript("OnEnter", H.RecentTip)
    recentBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    H._recentBtn = recentBtn

    -- the item: icon with the quality edge, name, quality and type
    headIcon = CreateFrame("Frame", nil, win)
    headIcon:SetSize(40, 40)
    headIcon:SetPoint("TOPLEFT", 14, -54)
    headIcon.tex = headIcon:CreateTexture(nil, "ARTWORK")
    headIcon.tex:SetPoint("TOPLEFT", 2, -2); headIcon.tex:SetPoint("BOTTOMRIGHT", -2, 2)
    if headIcon.tex.SetTexCoord then headIcon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    headEdges = edges(headIcon, { 1, 1, 1 }, 2)
    head = text(win, 16, { 1, 1, 1 })
    head:SetPoint("TOPLEFT", 64, -57)
    if head.SetWidth then head:SetWidth(W - 64 - 150) end
    headSub = text(win, 11, C.dim)
    headSub:SetPoint("TOPLEFT", 64, -78)
    -- hover area over icon and name: the game's item tooltip
    headBtn = CreateFrame("Frame", nil, win)
    headBtn:SetPoint("TOPLEFT", 12, -52)
    headBtn:SetSize(W - 64 - 150 + 54, 44)
    if headBtn.EnableMouse then headBtn:EnableMouse(true) end
    headBtn:SetScript("OnEnter", H.HeadTip)
    headBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    headBtn:Hide()
    H._headBtn = headBtn
    H._head = head
    -- the shopping list button (decision 868): left +1, right -1, Shift a stack
    if S and S.Button then
        shopBtn = S.Button(win, 74, 26, "List", 11)
        S.Paint(shopBtn, true)
        if shopBtn.label then shopBtn.label:ClearAllPoints(); shopBtn.label:SetPoint("CENTER", 9, 0) end
    else
        shopBtn = CreateFrame("Button", "OneMoreQuestHistoryShop", win)
        shopBtn:SetSize(74, 26)
        panel(shopBtn)
        shopBtn.label = text(shopBtn, 11, C.gold)
        shopBtn.label:SetPoint("CENTER", 9, 0)
    end
    shopBtn:SetPoint("TOPRIGHT", win, "TOPRIGHT", -14, -61)
    shopBtn.icon = shopBtn:CreateTexture(nil, "ARTWORK")
    shopBtn.icon:SetSize(16, 16); shopBtn.icon:SetPoint("LEFT", 7, 0)
    shopBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
    if shopBtn.RegisterForClicks then shopBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    shopBtn:SetScript("OnClick", function(self, btn) H.ShopClick(btn, IsShiftKeyDown and IsShiftKeyDown()) end)
    shopBtn:SetScript("OnEnter", H.ShopTip)
    shopBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    shopBtn:Hide()
    H._shopBtn = shopBtn
    shopNote = text(win, 11, C.green)
    shopNote:SetPoint("RIGHT", shopBtn, "LEFT", -8, 0)
    if shopNote.SetJustifyH then shopNote:SetJustifyH("RIGHT") end
    shopNote:Hide()

    -- the four tiles
    tiles = {}
    for i = 1, 4 do tiles[i] = tile(win, BOXX + (i - 1) * (TILE_W + 8)) end
    H._tiles = tiles

    -- the graph box
    local gbox = CreateFrame("Frame", nil, win)
    gbox:SetSize(BOXW, BOXH)
    gbox:SetPoint("TOPLEFT", BOXX, -BOXY)
    panel(gbox)
    local cap = text(gbox, 10, C.dim)
    cap:SetPoint("TOPLEFT", GX, -10)
    cap:SetText("Price per piece, day average")
    legend = text(gbox, 10, C.faint)
    legend:SetPoint("TOPRIGHT", -12, -10)
    if legend.SetJustifyH then legend:SetJustifyH("RIGHT") end
    graph = CreateFrame("Frame", nil, gbox)
    graph:SetSize(GW, GH)
    graph:SetPoint("TOPLEFT", gbox, "TOPLEFT", GX, -28)
    qlane = CreateFrame("Frame", nil, gbox)
    qlane:SetSize(GW, QH)
    qlane:SetPoint("TOPLEFT", graph, "BOTTOMLEFT", 0, -24)
    local ql = text(gbox, 10, C.dim)
    ql:SetPoint("BOTTOMRIGHT", qlane, "BOTTOMLEFT", -8, 0)
    if ql.SetJustifyH then ql:SetJustifyH("RIGHT") end
    ql:SetText("On offer")
    emptyFs = text(gbox, 13, C.faint)
    emptyFs:SetPoint("CENTER", gbox, "CENTER", 0, 0)
    if emptyFs.SetJustifyH then emptyFs:SetJustifyH("CENTER") end
    -- hover: a thin line through the day and a ring around its point
    hoverUI = {}
    hoverUI.line = graph:CreateTexture(nil, "ARTWORK", nil, 3)
    hoverUI.line:SetColorTexture(0.91, 0.85, 0.69, 0.35)
    hoverUI.line:SetSize(1, GH)
    hoverUI.line:Hide()
    hoverUI.ring = graph:CreateTexture(nil, "OVERLAY", nil, 5)
    hoverUI.ring:SetTexture(DISC); if hoverUI.ring.SetVertexColor then hoverUI.ring:SetVertexColor(1, 0.82, 0, 1) end
    hoverUI.ring:SetSize(13, 13); hoverUI.ring:Hide()
    hoverUI.hole = graph:CreateTexture(nil, "OVERLAY", nil, 6)
    hoverUI.hole:SetTexture(DISC); if hoverUI.hole.SetVertexColor then hoverUI.hole:SetVertexColor(C.box[1], C.box[2], C.box[3], 1) end
    hoverUI.hole:SetSize(7, 7); hoverUI.hole:Hide()
    -- the day box
    tip = CreateFrame("Frame", nil, graph)
    tip:SetFrameLevel((graph.GetFrameLevel and graph:GetFrameLevel() or 1) + 30)
    tip:SetSize(186, 88)
    local tbg = tip:CreateTexture(nil, "BACKGROUND"); tbg:SetAllPoints(); tbg:SetColorTexture(0.1, 0.075, 0.043, 0.97)
    edges(tip, C.barToday, 1)
    tip.title = text(tip, 13, C.gold, true); tip.title:SetPoint("TOPLEFT", 9, -7)
    tip.rows = {}
    for i = 1, 4 do
        local l = text(tip, 11, C.dim); l:SetPoint("TOPLEFT", 9, -9 - i * 15)
        local v = text(tip, 11, { 1, 1, 1 }); v:SetPoint("TOPRIGHT", -9, -9 - i * 15)
        if v.SetJustifyH then v:SetJustifyH("RIGHT") end
        tip.rows[i] = { l = l, v = v }
    end
    tip.empty = text(tip, 11, C.grey); tip.empty:SetPoint("TOPLEFT", 9, -24)
    tip:Hide()
    H._tipFrame = tip

    sub = text(win, 10, C.faint)
    sub:SetPoint("BOTTOMLEFT", 14, 10)
    subR = text(win, 10, C.faint)
    subR:SetPoint("BOTTOMRIGHT", -14, 10)
    if subR.SetJustifyH then subR:SetJustifyH("RIGHT") end

    -- the match list lies over the window, under the search box
    hitRows = {}
    local hb = CreateFrame("Frame", nil, win)
    hb:SetFrameLevel((win.GetFrameLevel and win:GetFrameLevel() or 1) + 40)
    hb:SetSize(330, H.MAX_HITS * 28 + 24)
    hb:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 0, -2)
    panel(hb, { 0.07, 0.05, 0.03 }, C.barToday)
    hitRows.bg = hb
    for i = 1, H.MAX_HITS do
        local r = CreateFrame("Button", nil, hb)
        r:SetSize(328, 28)
        r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 28)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 0.82, 0, 0.10)   -- see-through: the HIGHLIGHT layer lies over the text (fix 1019)
        local sep = r:CreateTexture(nil, "BORDER"); sep:SetColorTexture(0.14, 0.106, 0.063, 1)
        sep:SetPoint("BOTTOMLEFT"); sep:SetPoint("BOTTOMRIGHT"); sep:SetHeight(1)
        local ib = CreateFrame("Frame", nil, r)
        ib:SetSize(20, 20); ib:SetPoint("LEFT", 8, 0)
        r.iconEdges = edges(ib, { 1, 1, 1 }, 1)
        r.icon = ib:CreateTexture(nil, "ARTWORK"); r.icon:SetPoint("TOPLEFT", 1, -1); r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        r.name = text(r, 12, { 1, 1, 1 })
        r.name:SetPoint("LEFT", 36, 0); if r.name.SetWidth then r.name:SetWidth(220) end
        r.price = text(r, 11, C.dim)
        r.price:SetPoint("RIGHT", -8, 0); if r.price.SetJustifyH then r.price:SetJustifyH("RIGHT") end
        r:SetScript("OnClick", function(self) if self.hit and self.hit.id then H.Select(self.hit.id) end end)
        r:Hide()
        hitRows[i] = r
    end
    hitRows.foot = text(hb, 10, C.faint)
    hitRows.foot:SetPoint("BOTTOMLEFT", 8, 6)
    hb:Hide()
    H._hitRows = hitRows

    for _, ev in ipairs({ "GET_ITEM_INFO_RECEIVED" }) do pcall(win.RegisterEvent, win, ev) end
    local pending = false
    win:SetScript("OnEvent", function()
        if not win:IsShown() or pending then return end
        pending = true
        C_Timer.After(0.5, function()
            pending = false
            if not win:IsShown() then return end
            if box and box.GetText and not recentMode and #hits < H.MAX_HITS then hits = H.Search(box:GetText()); H.RenderHits() end
            H.Render()
        end)
    end)
    win:Hide()
end

local function setTile(b, t)
    b.l:SetText(t[1])
    if t.lo then
        b.v:Hide(); b.v2:Show()
        b.v2:SetText(t.lo .. "  |cff8c8475/|r  |cff" .. hex(C.gold) .. t.hi .. "|r")
    else
        b.v2:Hide(); b.v:Show()
        b.v:SetText(t[2]); b.v:SetTextColor(rgb(t[3]))
    end
    b.s:SetText(t[4] or ""); b.s:SetTextColor(rgb(t[5] or C.dim))
    b:Show()
end

local function itemLine(id, q)
    local parts = {}
    local qn = q and _G["ITEM_QUALITY" .. q .. "_DESC"]
    if type(qn) == "string" and qn ~= "" then parts[#parts + 1] = qn end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if get then
        local ok, _, _, _, _, _, kind = pcall(get, id)
        if ok and type(kind) == "string" and not isSecret(kind) and kind ~= "" then parts[#parts + 1] = kind end
    end
    parts[#parts + 1] = H.DAYS .. " days"
    return table.concat(parts, "  -  ")
end

local function label(parent, x, y, point, s, c)
    local L = pool.labels
    L.n = (L.n or 0) + 1
    local fs = L[L.n]
    if not fs then fs = text(win, 10, C.dim); L[L.n] = fs end
    fs:ClearAllPoints()
    fs:SetPoint(point, parent, "BOTTOMLEFT", x, y)
    fs:SetTextColor(rgb(c or C.dim))
    fs:SetText(s); fs:Show()
    return fs
end

function H.Render()
    if not win then return end
    resetPool()
    local v = { hits = H._view.hits, hitFoot = H._view.hitFoot }
    H._view = v
    if tip then tip:Hide() end
    if hoverUI then hoverUI.line:Hide(); hoverUI.ring:Hide(); hoverUI.hole:Hide() end
    local P = OMQ.Prices
    local at = P and P.ScannedAt and P.ScannedAt()
    local n = 0
    for _ in pairs(H.Store()) do n = n + 1 end
    v.sub = string.format("%d items with a history  -  last scan %s  -  a day's price is the average of its scans",
        n, at and date("%d.%m. %H:%M", at) or "none yet")
    sub:SetText(v.sub); subR:SetText(""); legend:SetText("")
    for _, c in ipairs(pool.cols) do c:Hide() end
    local function blank()
        for _, t in ipairs(tiles) do t:Hide() end
        emptyFs:SetText(v.empty); emptyFs:Show()
    end
    if not selected then
        head:SetText(""); headSub:SetText(""); headIcon:Hide()
        if headBtn then headBtn:Hide() end
        if shopBtn then shopBtn:Hide() end
        v.empty = n == 0 and "No history yet - it starts with the next auction scan." or "Pick an item above."
        blank()
        return
    end
    if shopBtn then shopBtn:Show(); H.ShopLabel() end
    local name = itemName(selected) or ("item " .. selected)
    local series = H.Series(selected)
    local vendor = P and P.SellPrice and P.SellPrice(selected)
    if vendor and vendor <= 0 then vendor = nil end
    local g = H.Growth(selected)
    local lo, hi, days = nil, nil, 0
    for _, s in ipairs(series) do
        if s.price then days = days + 1; lo = math.min(lo or s.price, s.price); hi = math.max(hi or s.price, s.price) end
    end
    v.name, v.growth, v.days, v.low, v.high, v.series = name, g, days, lo, hi, series
    head:SetText(name)
    local qr, qg, qb, q = H.QualityRGB(selected)
    head:SetTextColor(qr, qg, qb)
    v.quality, v.nameColor = q, { qr, qg, qb }
    local icon = (GetItemIcon and GetItemIcon(selected)) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(selected))
    headIcon.tex:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    edgeColor(headEdges, { qr, qg, qb })
    headIcon:Show()
    v.itemLine = itemLine(selected, q)
    headSub:SetText(v.itemLine)
    if headBtn then headBtn:Show() end
    -- the old one-line summary stays for the tests and the tile texts
    local parts = {}
    if g then
        parts[#parts + 1] = string.format("Last week: |cff%s%s%d%%|r", g > 0 and "40ff40" or (g < 0 and "ff4040" or "9d9d9d"), g > 0 and "+" or "", g)
    else
        parts[#parts + 1] = "Last week: |cff9d9d9dnot enough days yet|r"
    end
    if lo then parts[#parts + 1] = "Low " .. money(lo) .. "  High " .. money(hi) end
    if vendor then parts[#parts + 1] = "Vendor " .. money(vendor) end
    v.info = table.concat(parts, "   ")
    if days == 0 then
        v.empty = "No scan price in the last 14 days."
        blank()
        return
    end
    emptyFs:Hide(); v.empty = nil
    v.tiles = H.Tiles(series, g)
    for i, t in ipairs(v.tiles) do setTile(tiles[i], t) end
    local gaps = H.Gaps(series)
    v.gaps = #gaps
    if #gaps == 1 then subR:SetText(dayText(gaps[1]) .. ": no scan")
    elseif #gaps > 1 then subR:SetText(#gaps .. " days without a scan") end

    local rlo, rhi = H.Range(series, vendor)
    v.rlo, v.rhi = rlo, rhi
    local span = math.max(1, rhi - rlo)
    local colW = GW / H.DAYS
    local maxQ = 0
    for _, s in ipairs(series) do if s.qty and s.qty > maxQ then maxQ = s.qty end end
    local function y(p) return (p - rlo) / span * (GH - 12) + 6 end
    -- grid lines with their prices on the left
    for k = 1, 3 do
        local p = rlo + span * (k * 2 - 1) / 6
        local gl = get("grid", graph, "BACKGROUND", 1)
        gl:SetColorTexture(C.grid[1], C.grid[2], C.grid[3], 1)
        gl:ClearAllPoints(); gl:SetSize(GW, 1)
        gl:SetPoint("LEFT", graph, "BOTTOMLEFT", 0, y(p))
        label(graph, -8, y(p), "RIGHT", money(p), C.dim)
    end
    -- every other day a faint stripe
    for i = 2, H.DAYS, 2 do
        local st = get("grid", graph, "BACKGROUND", 0)
        st:SetColorTexture(1, 1, 1, 0.018)
        st:ClearAllPoints(); st:SetSize(colW, GH)
        st:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", (i - 1) * colW, 0)
    end
    -- the 14-day middle (median of the day prices)
    local prices = {}
    for _, s in ipairs(series) do if s.price then prices[#prices + 1] = s.price end end
    local med = median(prices)
    local leg = {}
    if med and days >= 3 then
        dotted(3, y(med), GW - 3, y(med), C.faint, 0.9, 5, 10, 1)
        v.median = med
        leg[#leg + 1] = "- - 14-day middle " .. money(med)
    end
    if vendor and vendor >= rlo and vendor <= rhi then
        dotted(3, y(vendor), GW - 3, y(vendor), { 1, 1, 1 }, 0.45, 2, 6, 1)
        v.vendorLine = true
        leg[#leg + 1] = ".... Vendor " .. money(vendor)
    end
    legend:SetText(table.concat(leg, "     "))

    local pts = {}
    local today = series[#series].day
    for i, s in ipairs(series) do
        local cx = (i - 0.5) * colW
        local bar
        if s.qty and maxQ > 0 then
            bar = get("bars", qlane, "ARTWORK")
            local c = (i == H.DAYS) and C.barToday or C.bar
            bar:SetColorTexture(c[1], c[2], c[3], 1)
            bar:ClearAllPoints()
            bar:SetSize(colW * 0.56, math.max(1, s.qty / maxQ * (QH - 2)))
            bar:SetPoint("BOTTOM", qlane, "BOTTOMLEFT", cx, 0)
        end
        if s.price then pts[#pts + 1] = { cx, y(s.price), i } end
        local isLabel = (i % 2 == 1) or i == H.DAYS
        local lc = (s.day == today) and C.gold or C.dim
        local fs = label(graph, cx, -6, "TOP", s.day == today and "today" or date("%d.", H.DayTime(s.day)), lc)
        if not isLabel then fs:Hide() end
        local c = pool.cols[i]
        if not c then
            c = CreateFrame("Button", nil, graph)
            c:SetScript("OnEnter", H.ColTip)
            c:SetScript("OnLeave", H.ColLeave)
            pool.cols[i] = c
        end
        c.s, c.i, c.cx, c.py = s, i, cx, s.price and y(s.price) or false
        c.qbar, c.barColor = bar or false, (i == H.DAYS) and C.barToday or C.bar
        c.label, c.labelShown, c.labelColor = fs, isLabel, lc
        c:ClearAllPoints()
        c:SetSize(colW, GH + 24 + QH)
        c:SetPoint("TOPLEFT", graph, "TOPLEFT", (i - 1) * colW, 0)
        c:Show()
    end
    -- the area below the line, the glow, the line, a dotted bridge over days without a scan
    local bridges = 0
    for k = 2, #pts do
        local a, b = pts[k - 1], pts[k]
        if b[3] == a[3] + 1 then
            fillArea(a[1], a[2], b[1], b[2])
            drawLine(a[1], a[2], b[1], b[2], C.gold, 7, 0.22, 0)
            drawLine(a[1], a[2], b[1], b[2], C.gold, 2, 1, 1)
        else
            dotted(a[1], a[2], b[1], b[2], C.faint, 1, 2, 6, 2)
            bridges = bridges + 1
        end
    end
    v.bridges = bridges
    -- the points; today with a ring
    for k, p in ipairs(pts) do
        if p[3] == H.DAYS then
            disc(p[1], p[2], 21, C.gold, 0.3, 2)
            disc(p[1], p[2], 17, C.box, 1, 3)
            disc(p[1], p[2], 11, C.gold, 1, 4)
            v.todayRing = true
        else
            disc(p[1], p[2], 9, C.box, 1, 2)
            disc(p[1], p[2], 6, C.gold, 1, 3)
        end
    end
    v.points = #pts
    v.fill = pool.fill.n or 0
end

function H:Open(id)
    if not win then build() end
    win:Show()
    if id then selected = id; H.Remember(id); if box and box.SetText then box:SetText("") end; hits, recentMode = {}, false; H.RenderHits() end
    H.Render()
    if not nameTicker then nameTicker = true; askNames() end
end
function H:Close() if win then win:Hide() end end
-- tests only: forget the built window so the next Open builds it again
function H._Reset()
    win, box, hitRows, graph, recentBtn, recentMode = nil, nil, nil, nil, nil, false
    shopBtn, shopNote, tiles, tip, hoverUI = nil, nil, nil, nil, nil
    pool = { lines = {}, dots = {}, bars = {}, dash = {}, cols = {}, labels = {}, fill = {}, grid = {}, discs = {} }
    H._pool = pool
end
function H:IsOpen() return win and win:IsShown() and true or false end
function H:Toggle() if H:IsOpen() then H:Close() else H:Open() end end

-- Alt + click on an item (bags, chat links, loot, the auction house lists, ...) opens the History Check with it.
-- Only Alt alone: Shift (link) and Ctrl (dressing room) stay the game's.
function H.OnModifiedClick(link)
    if not (IsAltKeyDown and IsAltKeyDown()) then return false end
    if (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown()) then return false end
    if type(link) ~= "string" or isSecret(link) then return false end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return false end
    local ok, err = pcall(H.Open, H, id)
    if not ok and OMQ.Error then OMQ:Error("history", err) end
    return ok
end

local hooked = false
local function hook()
    if hooked or not (hooksecurefunc and type(_G.HandleModifiedItemClick) == "function") then return end
    hooked = true
    hooksecurefunc("HandleModifiedItemClick", function(link) H.OnModifiedClick(link) end)
end
H.Hook = hook

OMQ:On("READY", function()
    hook()
    pcall(H.Prune)
end)
