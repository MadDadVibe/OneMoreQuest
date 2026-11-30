-- One More Quest: vendor snipes (decision 820). Items on the auction house under the price the vendor pays for them:
-- bought with a click, sold at the next vendor.
--   * Candidates: after every full or partial auction scan, every item whose lowest price is under the game's vendor
--     price (all items, not only gear), the best V.MAX_CANDS by gain per piece.
--   * Flip Helper tab "Vendor" (only with the option "Vendor snipes" on, Flip options): the candidates are searched
--     one by one (the auction helper's queue, between the flip searches); a row shows the item, the pieces under the
--     vendor price, what they cost and what the vendor pays more. Only rows with at least V.MIN_GAIN gain.
--   * Left click: commodities (cloth, herbs ...) buy every piece under the vendor price in one purchase, gear one
--     auction per click; at most V.MAX_COST gold per click and only as much as fits into the free bag slots. A row
--     not searched in the last moments is searched first (the next click buys). Right click: hidden for 24 h (back
--     sooner when it is offered cheaper).
--   * With the lock next to Search (the flip search loop) the candidates are searched again every V.LOOP_AGE seconds.
--   * Bought pieces are marked: the vendor helper sells them at the next vendor (crafting materials too), the auction
--     helper never posts them. An item a shopping list still needs counts there as bought and stays.
--   * The buttons 3s / 5s / 10s choose the min profit per purchase (default 5s, fix 821).
--   * The button "Scan" at the top of the tab starts the auction scan (fix 821).
--   * Stats: the Flip Stats tab has the row "Vendor snipes" (profit today and in all), apart from the flip profit.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local V = {}
OMQ.VendorSnipe = V

V.MIN_GAIN = 500            -- 5 silver per purchase at least (default; the buttons 3s / 5s / 10s choose it, fix 821)
V.GAINS = { 300, 500, 1000 }
V.MAX_COST = 200000         -- 20 gold per click at most
V.MAX_CANDS = 40
V.SKIP_TIME = 86400
V.FRESH = 10                -- a single auction is bought only from a search this young (and the game's latest)
V.COMMODITY_AGE = 60        -- commodities: the game names the price before the purchase, an older search is fine
V.RECHECK = 60              -- tab open: a row is searched again after this long
V.LOOP_AGE = 5              -- with the flip search loop: every 5 s
V.KEEP_DAYS = 14            -- a mark stays this long at most
V.ROWS = 8
V.ROW_H = 36

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function now() return GetTime() end
local function stamp() return (time and time()) or 0 end
local function F() return OMQ.Flip end
local function H() return OMQ.AuctionHelper end
local function B() return OMQ.AuctionBuy end
local function money(c)
    local h = H()
    if h and h.Money then return h.Money(c) end
    return tostring(math.floor(c or 0)) .. "c"
end

----------------------------------------------------------------------
-- Store
----------------------------------------------------------------------
local function db()
    OMQDB = OMQDB or {}
    OMQDB.vsnipe = OMQDB.vsnipe or {}
    local d = OMQDB.vsnipe
    d.skip = d.skip or {}
    d.chars = d.chars or {}
    d.days = d.days or {}
    d.total, d.n = d.total or 0, d.n or 0
    return d
end
V.DB = db
local rows = {}             -- itemID -> row (the queue's search entry too)
V._rows = rows
local note
local function charKey()
    local f = F()
    local k = f and f.CharKey and f.CharKey()
    if k then return k end
    return (UnitGUID and UnitGUID("player")) or "me"
end
local function owned()
    local c = db().chars[charKey()] or {}
    db().chars[charKey()] = c
    c.owned = c.owned or {}
    return c.owned
end
V.Owned = owned

-- the chosen minimum profit per purchase (fix 821)
function V.MinGain()
    local g = db().minGain
    for _, x in ipairs(V.GAINS) do if x == g then return g end end
    return V.MIN_GAIN
end
function V.SetMinGain(g)
    db().minGain = g
    for _, r in pairs(rows) do if r.state ~= "buying" then r.state = "price" end end   -- judged again with it
    note("Min profit " .. money(V.MinGain()) .. " per purchase.")
    local h = H()
    if h and h.Pump then h.Pump() end
end

function V.Enabled()
    local f = F()
    if not (f and f.Enabled and f.Enabled()) then return false end
    return not (f.Cfg and f.Cfg("vendorSnipe") == 0)
end

local function sellPrice(id)
    local P = OMQ.Prices
    local v = P and P.SellPrice and P.SellPrice(id)
    if type(v) == "number" and not isSecret(v) and v > 0 then return v end
    return nil
end

----------------------------------------------------------------------
-- Candidates (from the scan)
----------------------------------------------------------------------
function V.FromScan(items, seen)
    if type(items) ~= "table" then return 0 end
    local list = {}
    for id, e in pairs(items) do
        if (not seen or seen[id]) and type(id) == "number" and type(e) == "table" and type(e.p) == "number" and e.p > 0 then
            local v = sellPrice(id)
            if v and v > e.p then list[#list + 1] = { id = id, p = e.p, q = tonumber(e.q) or 0, v = v } end
        end
    end
    table.sort(list, function(a, b)
        local ga, gb = a.v - a.p, b.v - b.p
        if ga ~= gb then return ga > gb end
        return a.id < b.id
    end)
    while #list > V.MAX_CANDS do table.remove(list) end
    db().cands = { at = stamp(), list = list }
    for _, r in pairs(rows) do if r.state ~= "ok" then r.state = "price" end end
    V.Paint()
    return #list
end
function V.Candidates() return (db().cands and db().cands.list) or {} end

local function makeKey(id)
    local A = C_AuctionHouse
    if A and A.MakeItemKey then
        local ok, k = pcall(A.MakeItemKey, id)
        if ok and k then return k end
    end
    return { itemID = id }
end
local function itemInfo(id)
    local name, _, quality, _, _, _, _, stack, _, icon
    if C_Item and C_Item.GetItemInfo then name, _, quality, _, _, _, _, stack, _, icon = C_Item.GetItemInfo(id)
    elseif GetItemInfo then name, _, quality, _, _, _, _, stack, _, icon = GetItemInfo(id) end
    if not icon and C_Item and C_Item.GetItemInfoInstant then icon = select(5, C_Item.GetItemInfoInstant(id)) end
    return name or ("item " .. id), quality, icon, tonumber(stack) or 1
end
local function rowFor(c)
    local r = rows[c.id]
    if not r then
        r = { itemID = c.id, key = "vs" .. c.id, itemKey = makeKey(c.id), state = "price", vsnipe = true }
        rows[c.id] = r
    end
    r.vendor = sellPrice(c.id) or c.v
    r.est = c.p
    r.name, r.quality, r.icon = itemInfo(c.id)
    return r
end

function V.Skipped(id, price)
    local s = db().skip[id]
    if not s then return false end
    if stamp() - (s.t or 0) >= V.SKIP_TIME or (price and s.p and price < s.p) then db().skip[id] = nil; return false end
    return true
end

-- every candidate row (searched or not), in the order of the candidates
function V.All()
    local out = {}
    for _, c in ipairs(V.Candidates()) do
        local r = rowFor(c)
        if not V.Skipped(c.id, r.cost and r.n and r.n > 0 and math.floor(r.cost / r.n) or nil) then out[#out + 1] = r end
    end
    return out
end
-- the rows shown: searched, with at least MIN_GAIN, the biggest gain first
function V.List()
    local out = {}
    for _, r in ipairs(V.All()) do
        local shown = r.state == "ok" or r.state == "buying" or V.urgent == r     -- a row looked at again stays in place
        if shown and (r.gain or 0) >= V.MinGain() then out[#out + 1] = r end
    end
    table.sort(out, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.itemID < b.itemID
    end)
    return out
end

----------------------------------------------------------------------
-- Searching (the auction helper's queue asks V.NextQuery)
----------------------------------------------------------------------
-- free slots in the bags that take anything (bag family 0)
function V.FreeSlots()
    local C = C_Container
    local free = 0
    for bag = 0, (OMQ.LastBag and OMQ.LastBag() or 4) do
        local n, fam
        if C and C.GetContainerNumFreeSlots then n, fam = C.GetContainerNumFreeSlots(bag)
        elseif GetContainerNumFreeSlots then n, fam = GetContainerNumFreeSlots(bag) end
        if type(n) == "number" and (fam == nil or fam == 0) then free = free + n end
    end
    return free
end

-- what one click buys: the pieces under the vendor price, at most MAX_COST, as many as fit into the bags
function V.Judge(r, offers)
    local vendor = r.vendor or 0
    local _, _, _, stack = itemInfo(r.itemID)
    local room = V.FreeSlots() * math.max(1, stack)
    r.full = nil
    if r.commodity then
        local n, cost, gain = 0, 0, 0
        for _, o in ipairs(offers) do
            if not (o.unit and o.unit < vendor) then break end
            local take = o.qty or 0
            if o.unit > 0 then take = math.min(take, math.floor((V.MAX_COST - cost) / o.unit)) end
            take = math.min(take, room - n)
            if take <= 0 then break end
            n, cost, gain = n + take, cost + take * o.unit, gain + take * (vendor - o.unit)
        end
        r.offers, r.n, r.cost, r.gain = offers, n, cost, gain
        r.cap = vendor - 1                                       -- the game's price quote is never taken above it
        if n == 0 and room <= 0 and offers[1] and offers[1].unit < vendor then r.full = true end
    else
        local good = {}
        for _, o in ipairs(offers) do
            local q = o.qty or 1
            if o.buyout and o.buyout <= V.MAX_COST and vendor * q - o.buyout >= V.MinGain() then good[#good + 1] = o end
        end
        table.sort(good, function(a, b) return (vendor * (a.qty or 1) - a.buyout) > (vendor * (b.qty or 1) - b.buyout) end)
        r.offers = good
        local o = good[1]
        r.n, r.cost, r.gain = o and (o.qty or 1) or 0, o and o.buyout or 0, o and (vendor * (o.qty or 1) - o.buyout) or 0
        if o and room < 1 then r.full = true end
    end
    return r.gain or 0
end

local function onSearch(r)
    local b = B()
    local offers = (b and b.ReadOffers) and b.ReadOffers(r) or {}
    V.Judge(r, offers)
    r.checkedAt = now()
    local h = H()
    r.seq = h and h.searchSeq or 0
    r.state = (r.gain or 0) >= V.MinGain() and "ok" or "none"
    if V.urgent == r then V.urgent = nil end
    V.Paint()
end
V._OnSearch = onSearch

function V.Active()
    if not V.Enabled() then return false end
    local h = H()
    if not (h and h.open) then return false end
    local f = F()
    return h.view == "fvend" or (f and f.loop) and true or false
end
function V.NextQuery()
    if not V.Active() then return nil end
    local u = V.urgent
    if u and u.state == "price" then u.onResult = onSearch; return u end
    local f = F()
    local age = (f and f.loop) and V.LOOP_AGE or V.RECHECK
    local t = now()
    for _, r in ipairs(V.All()) do
        if r.state == "price" or (r.checkedAt and t - r.checkedAt >= age and r.state ~= "buying") then
            r.state = "price"
            r.onResult = onSearch
            return r
        end
    end
    return nil
end
function V.Pending()
    if not V.Active() then return false end
    for _, r in ipairs(V.All()) do if r.state == "price" then return true end end
    return false
end

----------------------------------------------------------------------
-- Buying (from a click)
----------------------------------------------------------------------
function V.Ready(r)
    if not (r and r.state == "ok" and r.checkedAt and r.offers and #r.offers > 0 and (r.n or 0) > 0) then return false end
    local age = now() - r.checkedAt
    if r.commodity then return age < V.COMMODITY_AGE end
    local h = H()
    return age < V.FRESH and r.seq == (h and h.searchSeq or 0)
end
V.note = ""
note = function(t) V.note = t or ""; V.Paint() end
V.Note = note

function V.Click(r)
    local b, h = B(), H()
    if not (type(r) == "table" and h and h.open and V.Enabled()) then return false end
    if b.Busy() then return false end
    if r.full then note("Bags full - make room first."); return false end
    if V.Ready(r) then
        r.buyN, r.buyCost, r.buyGain = r.n, r.cost, r.gain
        r.onDone = V.OnDone
        local ok
        if r.commodity then ok = b.Buy(r, r.n) else ok = b.Buy(r, 1) end
        if ok then r.state = "buying"; V.Paint() end
        return ok and true or false
    end
    -- searched again first; the next click buys
    r.state = "price"
    V.urgent = r
    note("Looking at " .. (r.name or "the item") .. " again - click once more to buy.")
    if h.Refresh then h.Refresh() end
    if h.Pump then h.Pump() end
    return false
end
function V.Discard(r)
    if type(r) ~= "table" then return end
    db().skip[r.itemID] = { t = stamp(), p = (r.n and r.n > 0) and math.floor((r.cost or 0) / r.n) or r.est }
    if V.urgent == r then V.urgent = nil end
    note((r.name or "Item") .. " hidden for 24 hours.")
end

local function berlinDay()                          -- the start of today in Berlin (the flip stats' day)
    local f = F()
    if f and f.ProfitToday then
        local _, _, start = f.ProfitToday()
        if start then return tostring(math.floor(start)) end
    end
    return date("%Y-%m-%d")
end
V.Day = berlinDay

-- the purchase went through (or not): mark the pieces, count the profit
function V.OnDone(r, ok)
    if not ok then r.state = "price"; V.Paint(); return end
    local n, gain, cost = r.buyN or 0, r.buyGain or 0, r.buyCost or 0
    local d = db()
    d.total, d.n = d.total + gain, d.n + 1
    d.spent = (d.spent or 0) + cost
    local day = berlinDay()
    d.days[day] = (d.days[day] or 0) + gain
    local keep = 0
    local S = OMQ.Shopping
    if S and S.Lists then                                          -- a shopping list still needs it: it stays there
        for _, l in ipairs(S.Lists()) do
            if not S.Mine or S.Mine(l) then
                for _, it in ipairs(l.items or {}) do
                    if it.itemID == r.itemID and not it.vendor then
                        local miss = math.max(0, (it.n or 0) - (it.bought or 0))
                        local take = math.min(miss, n - keep)
                        if take > 0 then
                            keep = keep + take
                            if S.Bought then pcall(S.Bought, { item = it }, take) end
                        end
                    end
                end
            end
        end
    end
    local rest = n - keep
    if rest > 0 then
        local o = owned()
        local x = o[r.itemID] or { n = 0 }
        x.n, x.t = x.n + rest, stamp()
        o[r.itemID] = x
    end
    note(string.format("Bought %d x %s for %s - the vendor pays %s more.", n, r.name or "item", money(cost), money(gain)))
    r.state = "price"                                               -- more under the vendor price?
end

----------------------------------------------------------------------
-- The vendor
----------------------------------------------------------------------
local function bagCount(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, false) or 0 end
    if GetItemCount then return GetItemCount(id) or 0 end
    return 0
end
-- a marked item that only holds sniped pieces (pieces of my own stay with me) and no shopping list needs
function V.Owns(id)
    local x = id and owned()[id]
    if not x then return false end
    if stamp() - (x.t or 0) > V.KEEP_DAYS * 86400 then owned()[id] = nil; return false end
    return x.n > 0
end
function V.Sells(id)
    if not V.Owns(id) then return false end
    local have = bagCount(id)
    return have > 0 and have <= owned()[id].n
end
-- the vendor helper sold pieces of a marked item
function V.Sold(id, n)
    local x = id and owned()[id]
    if not x then return end
    x.n = x.n - math.max(1, n or 1)
    if x.n <= 0 then owned()[id] = nil end
end

----------------------------------------------------------------------
-- Stats
----------------------------------------------------------------------
function V.Today() return db().days[berlinDay()] or 0 end
function V.StatsText()
    local d = db()
    return string.format("%s today, %s in all (%d buys)", money(V.Today()), money(d.total), d.n)
end

----------------------------------------------------------------------
-- The tab (inside the auction helper's panel)
----------------------------------------------------------------------
local ui
V.offset = 0
local function rowState(r)
    if r.state == "buying" then return "buying..." end
    if V.urgent == r then return "looking at it again..." end
    if r.full then return "bags full" end
    if V.Ready(r) then return "ready - click to buy" end
    return nil
end

local function build(panel)
    local b = B()
    local fs = b._fs
    ui = CreateFrame("Frame", "OneMoreQuestVendorSnipe", panel)
    if panel.box and ui.SetFrameLevel then ui:SetFrameLevel(panel.box:GetFrameLevel() + 2) end
    ui.status = fs(ui, "GameFontHighlightSmall")
    ui.status:SetPoint("TOPLEFT", 16, -2); ui.status:SetWidth(280)
    -- fix 821: a button for the auction scan the candidates come from
    local f = F()
    if f and f._button then
        ui.scan = f._button(ui, 60, 20, "Scan", function()
            local ok, err = pcall(V.Scan)
            if not ok then OMQ:Error("vendor snipes", err) end
        end)
        ui.scan:SetPoint("TOPRIGHT", ui, "TOPLEFT", 16 + 348, 0)
        ui.scan:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Scan the auction house now", 1, 1, 1)
            GameTooltip:AddLine("The candidates come from the scan.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
    end
    ui.list = CreateFrame("Frame", nil, ui)
    -- fix 821: min profit buttons 3s / 5s / 10s
    ui.gainLabel = fs(ui, "GameFontHighlightSmall")
    ui.gainLabel:SetPoint("TOPLEFT", 16, -28); ui.gainLabel:SetText("Min profit:")
    ui.gains = {}
    if f and f._button then
        for i, g in ipairs(V.GAINS) do
            local btn = f._button(ui, 44, 20, money(g), function()
                local ok, err = pcall(V.SetMinGain, g)
                if not ok then OMQ:Error("vendor snipes", err) end
            end)
            btn:SetPoint("TOPLEFT", ui, "TOPLEFT", 90 + (i - 1) * 50, -24)
            btn.gain = g
            ui.gains[i] = btn
        end
    end
    ui.list:SetPoint("TOPLEFT", 16, -50)
    ui.list:SetSize(348, V.ROWS * (V.ROW_H + 2))
    if ui.list.EnableMouseWheel then ui.list:EnableMouseWheel(true) end
    ui.list:SetScript("OnMouseWheel", function(_, d)
        V.offset = math.max(0, V.offset - (d or 0))
        V.Paint()
    end)
    ui.rows = {}
    for i = 1, V.ROWS do
        local r = b._makeRow(ui.list, V.ROW_H)
        r:SetPoint("TOPLEFT", ui.list, "TOPLEFT", 0, -(i - 1) * (V.ROW_H + 2))
        r:SetScript("OnClick", function(self, mouse)
            local ok, err = pcall(function()
                if mouse == "RightButton" then V.Discard(self.omq) else V.Click(self.omq) end
                V.Paint()
            end)
            if not ok then OMQ:Error("vendor snipes", err) end
        end)
        r:SetScript("OnEnter", function(self)
            local x = self.omq
            if type(x) ~= "table" or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetItemByID then GameTooltip:SetItemByID(x.itemID) end
            GameTooltip:AddLine(string.format("%d piece%s for %s, the vendor pays %s", x.n or 0, (x.n or 0) == 1 and "" or "s",
                money(x.cost or 0), money((x.cost or 0) + (x.gain or 0))), 1, 1, 1)
            GameTooltip:AddLine("Left click: buy (sold at the next vendor by itself)", 0.6, 0.6, 0.6)
            GameTooltip:AddLine("Right click: hide for 24 hours", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        ui.rows[i] = r
    end
    ui.note = fs(ui, "GameFontHighlightSmall", 0.5, 0.9, 0.5)
    ui.note:SetPoint("TOPLEFT", ui.list, "BOTTOMLEFT", 0, -6); ui.note:SetWidth(348)
    ui.hint = fs(ui, "GameFontDisableSmall")
    ui.hint:SetPoint("TOPLEFT", ui.note, "BOTTOMLEFT", 0, -4); ui.hint:SetWidth(348)
    ui.hint:SetText("Left click: buy   Right click: hide 24 h   Mouse wheel: scroll")
    V._ui = ui
end

-- fix 821: the Scan button starts the auction scan
function V.Scan()
    local P = OMQ.Prices
    if not (P and P.Start) then return false end
    if P.Busy and P.Busy() then note("The scan is running already."); return false end
    local ok, why = P.Start(true)
    if ok then note("Scanning the auction house - the list fills when the scan is done.")
    else note("No scan: " .. tostring(why or "?")) end
    return ok and true or false
end
local function scanning()
    local P = OMQ.Prices
    return P and P.Busy and P.Busy() or false
end

V._view = {}
function V.Paint()
    if not (ui and ui:IsShown()) then return end
    local list = V.List()
    local all = V.All()
    local open = 0
    for _, r in ipairs(all) do if r.state == "price" then open = open + 1 end end
    local cands = db().cands
    local status
    if scanning() then
        local pr = OMQ.Prices.Progress and OMQ.Prices.Progress()
        status = "Scanning the auction house" .. ((pr and pr.parts and pr.parts > 0) and string.format(" (%d/%d)", pr.part or 0, pr.parts) or "") .. "..."
    elseif not cands then status = "No auction scan yet - press Scan."
    elseif #all == 0 then status = "Nothing under the vendor price in the last scan."
    else
        status = string.format("%d under the vendor price (%d candidates%s)", #list, #all,
            open > 0 and (", " .. open .. " still to look at") or "")
    end
    ui.status:SetText(status)
    if ui.scan then
        local busy = scanning()
        ui.scan:SetText(busy and "..." or "Scan")
        ui.scan:SetAlpha(busy and 0.5 or 1)
    end
    local mg = V.MinGain()
    for _, btn in ipairs(ui.gains or {}) do
        if btn.gain == mg then btn.bg:SetColorTexture(0.45, 0.37, 0.18, 1) else btn.bg:SetColorTexture(0.2, 0.21, 0.25, 1) end
    end
    V.offset = math.max(0, math.min(V.offset, math.max(0, #list - V.ROWS)))
    local view = { status = status, rows = {}, scan = ui.scan and ui.scan:GetText() or nil, minGain = mg }
    for i = 1, V.ROWS do
        local f, x = ui.rows[i], list[V.offset + i]
        f.omq = x
        if x then
            local st = rowState(x)
            f.name:SetText(x.name or ("item " .. x.itemID))
            local qc = B()._qColor
            if qc then f.name:SetTextColor(qc(x.quality)) end
            f.sub:SetText(st or string.format("%d x under the vendor price", x.n or 0))
            f.top:SetText(money(x.cost or 0))
            f.bottom:SetText("+" .. money(x.gain or 0))
            f.icon:SetTexture(x.icon)
            if st == "ready - click to buy" then f.bg:SetColorTexture(0.1, 0.3, 0.12, 1) else f.bg:SetColorTexture(0.11, 0.122, 0.153, 1) end
            f:Show()
            view.rows[#view.rows + 1] = { id = x.itemID, n = x.n, cost = x.cost, gain = x.gain, state = st }
        else
            f:Hide()
        end
    end
    ui.note:SetText(V.note or "")
    V._view = view
end

function V.Render(panel, top)
    if not ui then build(panel) end
    if ui.GetParent and ui:GetParent() ~= panel and ui.SetParent then ui:SetParent(panel) end
    ui:ClearAllPoints()
    ui:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top)
    ui:SetPoint("RIGHT", panel, "RIGHT")
    local h = 50 + V.ROWS * (V.ROW_H + 2) + 40
    ui:SetHeight(h)
    ui:Show()
    V.Paint()
    return h
end
function V.Hide() if ui and ui:IsShown() then ui:Hide() end end

