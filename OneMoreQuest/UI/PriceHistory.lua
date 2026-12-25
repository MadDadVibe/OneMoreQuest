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

local GOLD = { 0.89, 0.71, 0.29 }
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
            s.price, s.qty = e[2], e[4]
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
local W, GH = 560, 230                 -- window width, graph height
local GX, GW = 60, W - 80              -- graph left and width
local win, box, hitRows, graph, sub, head, headBtn, info, emptyFs, recentBtn, shopBtn, shopNote
local selected, hits, recentMode = nil, {}, false
local pool = { lines = {}, dots = {}, bars = {}, dash = {}, cols = {}, labels = {} }
H._view = {}
H._pool = pool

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

local function tex(layer, sub)
    local t = graph:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    return t
end
local function get(kind, layer, sub)
    local p = pool[kind]
    p.n = (p.n or 0) + 1
    local t = p[p.n]
    if not t then t = tex(layer, sub); p[p.n] = t end
    t:Show()
    return t
end
local function resetPool()
    for _, p in pairs(pool) do
        for i = 1, (p.n or 0) do if p[i] and p[i].Hide then p[i]:Hide() end end
        p.n = 0
    end
end
-- a line between two points of the graph: a Line object where the client has one, otherwise small dots
local function drawLine(x1, y1, x2, y2, r, g, b, w)
    local L = pool.lines
    L.n = (L.n or 0) + 1
    local ln = L[L.n]
    if not ln and graph.CreateLine then
        local ok, made = pcall(graph.CreateLine, graph, nil, "OVERLAY")
        if ok and made and made.SetStartPoint then ln = made; L[L.n] = ln end
    end
    if ln and ln.SetStartPoint then
        ln:SetColorTexture(r, g, b, 1)
        if ln.SetThickness then ln:SetThickness(w or 2) end
        ln:SetStartPoint("BOTTOMLEFT", graph, x1, y1)
        ln:SetEndPoint("BOTTOMLEFT", graph, x2, y2)
        ln:Show()
        return
    end
    L.n = L.n - 1
    local steps = math.max(1, math.floor(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 3))
    for i = 0, steps do
        local d = get("dash", "OVERLAY")
        d:SetColorTexture(r, g, b, 1)
        d:SetSize(w or 2, w or 2)
        d:ClearAllPoints()
        d:SetPoint("CENTER", graph, "BOTTOMLEFT", x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps)
    end
end

function H.ColTip(self)
    local s = self.s
    if not (s and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(date("%A %d.%m.%Y", H.DayTime(s.day)))
    if s.price then
        GameTooltip:AddDoubleLine("Price (day average)", money(s.price), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine("On offer", tostring(s.qty or 0), 1, 1, 1, 1, 1, 1)
        if s.change then
            local c = s.change > 0 and { 0.25, 1, 0.25 } or (s.change < 0 and { 1, 0.25, 0.25 } or { 0.62, 0.62, 0.62 })
            GameTooltip:AddDoubleLine("Change to the day before", (s.change > 0 and "+" or "") .. s.change .. "%", 1, 1, 1, c[1], c[2], c[3])
        end
    else
        GameTooltip:AddLine("No scan on this day.", 0.62, 0.62, 0.62)
    end
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end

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

function H.RenderHits()
    if not hitRows then return end
    H._view.hits = {}
    for i = 1, H.MAX_HITS do
        local r, h = hitRows[i], hits[i]
        r.hit = h
        if h then
            local icon = h.id and GetItemIcon and GetItemIcon(h.id)
            if (not icon) and h.id and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(h.id) end
            if h.id then r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); r.icon:Show() else r.icon:Hide() end
            r.name:SetText(H.HitLabel(h))
            r:Show()
            H._view.hits[i] = H.HitLabel(h)
        else
            r:Hide()
        end
    end
    if hitRows.bg then if #hits > 0 then hitRows.bg:Show() else hitRows.bg:Hide() end end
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

local function build()
    win = CreateFrame("Frame", "OneMoreQuestHistoryWindow", UIParent)
    win:SetSize(W, 150 + GH)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("History Check")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() H:Close() end)

    box = CreateFrame("EditBox", "OneMoreQuestHistorySearch", win, "InputBoxTemplate")
    box:SetSize(260, 20)
    box:SetPoint("TOPLEFT", 20, -40)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self) H.SetSearch(self:GetText()) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) if hits[1] then H.Select(hits[1].id) else self:ClearFocus() end end)
    H._box = box
    -- search history icon (instead of the old hint text)
    recentBtn = CreateFrame("Button", "OneMoreQuestHistoryRecent", win)
    recentBtn:SetSize(22, 22)
    recentBtn:SetPoint("LEFT", box, "RIGHT", 8, 0)
    recentBtn.icon = recentBtn:CreateTexture(nil, "ARTWORK")
    recentBtn.icon:SetAllPoints()
    recentBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    recentBtn.hl = recentBtn:CreateTexture(nil, "HIGHLIGHT")
    recentBtn.hl:SetAllPoints(); recentBtn.hl:SetColorTexture(1, 1, 1, 0.2)
    recentBtn:SetScript("OnClick", function() H.ToggleRecent() end)
    recentBtn:SetScript("OnEnter", H.RecentTip)
    recentBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    H._recentBtn = recentBtn

    head = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("TOPLEFT", 14, -70)
    head:SetWidth(W - 220); head:SetJustifyH("LEFT")
    -- hover area over the item name: shows the game's item tooltip (only the history view, not the match list)
    headBtn = CreateFrame("Frame", nil, win)
    headBtn:SetPoint("TOPLEFT", head, "TOPLEFT", -2, 2)
    headBtn:SetSize(W - 220, 18)
    if headBtn.EnableMouse then headBtn:EnableMouse(true) end
    headBtn:SetScript("OnEnter", H.HeadTip)
    headBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    headBtn:Hide()
    H._headBtn = headBtn
    H._head = head
    -- the bag icon right of the item name (decision 868)
    shopBtn = CreateFrame("Button", "OneMoreQuestHistoryShop", win)
    shopBtn:SetSize(22, 22)
    shopBtn:SetPoint("TOPRIGHT", win, "TOPRIGHT", -16, -66)
    shopBtn.icon = shopBtn:CreateTexture(nil, "ARTWORK")
    shopBtn.icon:SetAllPoints()
    shopBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
    shopBtn.hl = shopBtn:CreateTexture(nil, "HIGHLIGHT")
    shopBtn.hl:SetAllPoints(); shopBtn.hl:SetColorTexture(1, 1, 1, 0.2)
    if shopBtn.RegisterForClicks then shopBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    shopBtn:SetScript("OnClick", function(self, btn) H.ShopClick(btn, IsShiftKeyDown and IsShiftKeyDown()) end)
    shopBtn:SetScript("OnEnter", H.ShopTip)
    shopBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    shopBtn:Hide()
    H._shopBtn = shopBtn
    shopNote = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shopNote:SetPoint("RIGHT", shopBtn, "LEFT", -6, 0)
    shopNote:SetJustifyH("RIGHT")
    shopNote:Hide()
    info = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", 14, -88)
    info:SetWidth(W - 28); info:SetJustifyH("LEFT")

    graph = CreateFrame("Frame", nil, win)
    graph:SetSize(GW, GH)
    graph:SetPoint("BOTTOMLEFT", GX, 34)
    local gbg = graph:CreateTexture(nil, "BACKGROUND")
    gbg:SetAllPoints(); gbg:SetColorTexture(0, 0, 0, 0.35)
    emptyFs = graph:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emptyFs:SetPoint("CENTER")
    emptyFs:SetTextColor(0.62, 0.62, 0.62)
    sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", 14, 8)
    sub:SetWidth(W - 28); sub:SetJustifyH("LEFT")
    sub:SetTextColor(0.5, 0.5, 0.5)

    -- the match list lies over the graph, under the search box
    hitRows = {}
    local hb = CreateFrame("Frame", nil, win)
    hb:SetFrameLevel((win.GetFrameLevel and win:GetFrameLevel() or 1) + 20)
    hb:SetSize(300, H.MAX_HITS * 20 + 6)
    hb:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
    local hbg = hb:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints(); hbg:SetColorTexture(0.05, 0.05, 0.07, 0.98)
    hitRows.bg = hb
    for i = 1, H.MAX_HITS do
        local r = CreateFrame("Button", nil, hb)
        r:SetSize(294, 20)
        r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 20)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.1)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 22, 0); r.name:SetWidth(266); r.name:SetJustifyH("LEFT")
        r:SetScript("OnClick", function(self) if self.hit and self.hit.id then H.Select(self.hit.id) end end)
        r:Hide()
        hitRows[i] = r
    end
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

function H.Render()
    if not win then return end
    resetPool()
    local v = { hits = H._view.hits }
    H._view = v
    local P = OMQ.Prices
    local at = P and P.ScannedAt and P.ScannedAt()
    local n = 0
    for _ in pairs(H.Store()) do n = n + 1 end
    v.sub = string.format("%d items with a history - last scan %s - the price of a day is the average of all its scans",
        n, at and date("%d.%m. %H:%M", at) or "none yet")
    sub:SetText(v.sub)
    if shopBtn then if selected then shopBtn:Show() else shopBtn:Hide() end end
    if not selected then
        head:SetText(""); info:SetText("")
        if headBtn then headBtn:Hide() end
        v.empty = n == 0 and "No history yet - it starts with the next auction scan." or "Pick an item above."
        emptyFs:SetText(v.empty); emptyFs:Show()
        return
    end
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
    if headBtn then
        local w = head.GetStringWidth and head:GetStringWidth() or 0
        if type(w) ~= "number" or w <= 0 then w = W - 220 end
        headBtn:SetSize(math.min(w, W - 220) + 4, 18)
        headBtn:Show()
    end
    local parts = {}
    if g then
        parts[#parts + 1] = string.format("Last week: |cff%s%s%d%%|r", g > 0 and "40ff40" or (g < 0 and "ff4040" or "9d9d9d"), g > 0 and "+" or "", g)
    else
        parts[#parts + 1] = "Last week: |cff9d9d9dnot enough days yet|r"
    end
    if lo then parts[#parts + 1] = "Low " .. money(lo) .. "  High " .. money(hi) end
    if vendor then parts[#parts + 1] = "Vendor " .. money(vendor) end
    v.info = table.concat(parts, "   ")
    info:SetText(v.info)
    if days == 0 then
        v.empty = "No scan price in the last 14 days."
        emptyFs:SetText(v.empty); emptyFs:Show()
        return
    end
    emptyFs:Hide(); v.empty = nil
    local rlo, rhi = H.Range(series, vendor)
    v.rlo, v.rhi = rlo, rhi
    local span = math.max(1, rhi - rlo)
    local colW = GW / H.DAYS
    local maxQ = 0
    for _, s in ipairs(series) do if s.qty and s.qty > maxQ then maxQ = s.qty end end
    local function y(p) return (p - rlo) / span * (GH - 8) + 4 end
    -- price labels on the left, day labels below
    for k, p in ipairs({ rhi, math.floor((rlo + rhi) / 2), rlo }) do
        local L = pool.labels
        L.n = (L.n or 0) + 1
        local fs = L[L.n]
        if not fs then fs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); L[L.n] = fs end
        fs:ClearAllPoints()
        fs:SetPoint("RIGHT", graph, "BOTTOMLEFT", -4, y(p))
        fs:SetTextColor(0.62, 0.62, 0.62)
        fs:SetText(money(p)); fs:Show()
    end
    local pts = {}
    for i, s in ipairs(series) do
        local cx = (i - 0.5) * colW
        if s.qty and maxQ > 0 then
            local b = get("bars", "BORDER")
            b:SetColorTexture(0.55, 0.55, 0.55, 0.35)
            b:ClearAllPoints()
            b:SetSize(colW * 0.6, math.max(1, s.qty / maxQ * GH * 0.7))
            b:SetPoint("BOTTOM", graph, "BOTTOMLEFT", cx, 0)
        end
        if s.price then
            pts[#pts + 1] = { cx, y(s.price), i }
            local d = get("dots", "OVERLAY", 2)
            d:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
            d:SetSize(6, 6)
            d:ClearAllPoints()
            d:SetPoint("CENTER", graph, "BOTTOMLEFT", cx, y(s.price))
        end
        if i % 2 == 0 or i == H.DAYS then
            local L = pool.labels
            L.n = (L.n or 0) + 1
            local fs = L[L.n]
            if not fs then fs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); L[L.n] = fs end
            fs:ClearAllPoints()
            fs:SetPoint("TOP", graph, "BOTTOMLEFT", cx, -3)
            fs:SetTextColor(0.62, 0.62, 0.62)
            fs:SetText(i == H.DAYS and "today" or dayText(s.day)); fs:Show()
        end
        local c = pool.cols[i]
        if not c then
            c = CreateFrame("Button", nil, graph)
            c:SetScript("OnEnter", H.ColTip)
            c:SetScript("OnLeave", untip)
            pool.cols[i] = c
        end
        c.s = s
        c:ClearAllPoints()
        c:SetSize(colW, GH)
        c:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", (i - 1) * colW, 0)
        c:Show()
    end
    pool.cols.n = 0       -- the hover columns stay (14, always used)
    -- the line joins neighbouring days only; a day without a scan leaves a gap
    for k = 2, #pts do
        if pts[k][3] == pts[k - 1][3] + 1 then drawLine(pts[k - 1][1], pts[k - 1][2], pts[k][1], pts[k][2], GOLD[1], GOLD[2], GOLD[3], 2) end
    end
    v.points = #pts
    if vendor and vendor >= rlo and vendor <= rhi then
        local vy = y(vendor)
        for x = 0, GW - 6, 12 do
            local d = get("dash", "ARTWORK")
            d:SetColorTexture(1, 1, 1, 0.55)
            d:SetSize(6, 1)
            d:ClearAllPoints()
            d:SetPoint("LEFT", graph, "BOTTOMLEFT", x, vy)
        end
        v.vendorLine = true
    end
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
    shopBtn, shopNote = nil, nil
    pool = { lines = {}, dots = {}, bars = {}, dash = {}, cols = {}, labels = {} }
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
