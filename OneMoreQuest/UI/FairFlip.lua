-- One More Quest: the Darkmoon Faire flipper (decision 966), the fifth tab of the flip helper ("Faire", German client
-- "Jahrmarkt"). The Faire's ticket quests want certain items (the repeatable level 40 turn-ins, some level 30 ones) and
-- the Darkmoon cards are bought for decks; in the Faire week these cost 1.5 to 3 times as much as in the weeks between
-- (OMQ price history, December 2026). The tab buys them cheap between two Faires and sells them in the Faire week:
--   * Invest: the gold to spend (mouse wheel +/-10 g, Shift +/-50 g, or typed). "Spread" lays it out over the items:
--     every item has a weight by its risk (safe 1.5 = auction price close to the vendor price, normal 1, risky 0.5 =
--     the vendor pays almost nothing, speculation 0.5 = the Portals cards, shared by the eight cards), at most 25 % of
--     the invest per item and at most 20 % of the pieces usually on sale (price history, days outside a Faire); what
--     an item cannot take goes to the others. Amounts are planned at the item's "buy up to" price.
--   * A row: bought / planned, buy up to, target. Left click buys what is missing (never over "buy up to"), right
--     click takes the item off the plan, the mouse wheel changes the amount (Shift +/-10), Ctrl + wheel the target
--     (+/-5 %). The big button buys the next row. "Spread" starts the plan again (amounts and items off cleared).
--   * Target = 85 % of the median price of the last Faire week (learned from the price history after every Faire;
--     the December 2026 values until then), never under cost + 20 % after the cut; set by hand it stays. Buy up to =
--     the price that keeps 40 % gain to the target after the cut and a 2 h deposit.
--   * Selling (UI/AuctionHelper.lua): an item with stock is never sold to the vendor and never in the Fast list
--     outside a Faire week (select list: "Faire: waits for <date>"). In the Faire week (game calendar, else the
--     Monday after the first Saturday of the month, 7 days) it goes into the flip helper's Fast list once its price is
--     at the target; under it, it waits in the select list (a click there posts it anyway). Durations: the game's
--     2/8/24 h switch, like the flips.
--   * Leftovers stay for the next Faire; an item without a sale for two Faires since its purchase is let go (stock
--     0, sold the normal way again).
-- The data is its own set, OMQDB.fair, never in OMQDB.flip (MadDadVibe): budget, plan, targets, stock per item, a
-- round per Faire (key = its start date: bought, sold, deposits) and a log. Bought pieces count for the next or the
-- running Faire. A sale comes from the auction mail (the money after the cut; the pieces = money / last post price).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local FF = {}
OMQ.FairFlip = FF

FF.CUT = 0.05
FF.DEPOSIT = 0.05          -- of the vendor price for a 2 h auction
FF.TARGET_PART = 0.85      -- of the last Faire week's median
FF.MIN_GAIN = 1.2          -- the target never under cost + 20 % after the cut
FF.BUY_GAIN = 1.4          -- buy up to: 40 % gain to the target
FF.ITEM_SHARE = 0.25       -- of the invest per item
FF.SUPPLY_SHARE = 0.2      -- of the pieces usually on sale
FF.KEEP_ROUNDS = 2         -- Faires without a sale before an item is let go
FF.LOG = 400
FF.BUDGET = 200            -- gold, the first invest
FF.WEIGHT = { safe = 1.5, normal = 1, risky = 0.5, spec = 0.5 }
FF.RISK_TEXT = { safe = "safe", normal = "normal", risky = "risky", spec = "speculation" }
FF.HOUR = 4                -- the Faire opens and closes at 04:00
-- id, English name, risk, vendor price, target, buy-up-to cap, pieces usually on sale, group (shares one weight)
FF.ITEMS = {
    { 11404, "Evil Bat Eye", "safe", 2080, 3400, 2200, 850 },
    { 19933, "Glowing Scorpid Blood", "normal", 1180, 3230, 1700, 1300 },
    { 15994, "Thorium Widget", "normal", 2500, 5010, 3900, 1400 },
    { 8185, "Turtle Scale Leggings", "safe", 10952, 19290, 12000, 105 },
    { 12644, "Dense Grinding Stone", "risky", 200, 3830, 2900, 2500 },
    { 11590, "Mechanical Repair Kit", "normal", 250, 2300, 1200, 600 },
    { 11407, "Torn Bear Pelt", "safe", 108, 330, 150, 2000 },
    { 19276, "Ace of Portals", "spec", 12500, 20560, 16000, 55, "portal" },
    { 19278, "Two of Portals", "spec", 12500, 54500, 16000, 55, "portal" },
    { 19279, "Three of Portals", "spec", 12500, 49970, 16000, 55, "portal" },
    { 19280, "Four of Portals", "spec", 12500, 43070, 16000, 55, "portal" },
    { 19281, "Five of Portals", "spec", 12500, 40560, 16000, 55, "portal" },
    { 19282, "Six of Portals", "spec", 12500, 57050, 16000, 55, "portal" },
    { 19283, "Seven of Portals", "spec", 12500, 53730, 16000, 55, "portal" },
    { 19284, "Eight of Portals", "spec", 12500, 41710, 16000, 55, "portal" },
}
local byId, groupSize = {}, {}
for _, x in ipairs(FF.ITEMS) do
    byId[x[1]] = { id = x[1], name = x[2], risk = x[3], vendor = x[4], target = x[5], cap = x[6], supply = x[7], group = x[8] }
    if x[8] then groupSize[x[8]] = (groupSize[x[8]] or 0) + 1 end
end
function FF.Info(id) return byId[id] end

local function B() return OMQ.AuctionBuy end
local function AH() return OMQ.AuctionHelper end
local function money(c) return AH().Money(c) end
local function stamp() return time() end
local fmtDate = date or os.date

function FF.Db()
    local d = OMQDB.fair
    if type(d) ~= "table" then d = {}; OMQDB.fair = d end
    d.budget = d.budget or FF.BUDGET
    for _, k in ipairs({ "plan", "off", "manual", "learned", "stock", "rounds", "log", "post" }) do d[k] = d[k] or {} end
    return d
end
local function log(kind, id, n, c)
    local l = FF.Db().log
    l[#l + 1] = { t = stamp(), k = kind, id = id, n = n, c = c }
    while #l > FF.LOG do table.remove(l, 1) end
end

----------------------------------------------------------------------
-- The Faire weeks
----------------------------------------------------------------------
-- the Monday after the first Saturday of a month, 04:00 (Forever's calendar: Dec 7 2026, Jan 4, Feb 8 2027)
function FF.StartOf(year, month)
    local wday = fmtDate("*t", time({ year = year, month = month, day = 1, hour = 12 })).wday   -- 1 = Sunday
    local sat = 1 + (7 - wday) % 7
    return time({ year = year, month = month, day = sat + 2, hour = FF.HOUR })
end
-- the Faire running at t, or else the next one: start, end
function FF.Window(t)
    t = t or stamp()
    local d = fmtDate("*t", t)
    local y, m = d.year, d.month
    for _ = 1, 3 do
        local s = FF.StartOf(y, m)
        local e = s + 7 * 86400
        if t < e then return s, e end
        m = m + 1
        if m > 12 then m, y = 1, y + 1 end
    end
end
-- the Faire that ended last before t: start, end
function FF.LastWindow(t)
    t = t or stamp()
    local d = fmtDate("*t", t)
    local y, m = d.year, d.month
    for _ = 1, 3 do
        local s = FF.StartOf(y, m)
        local e = s + 7 * 86400
        if e <= t then return s, e end
        m = m - 1
        if m < 1 then m, y = 12, y - 1 end
    end
end
function FF.Key(s) return fmtDate("%Y-%m-%d", s) end
function FF.DayText(s) return fmtDate("%d.%m.", s) end
-- the Faire runs: the game calendar says so, or the rule's week
function FF.Running(t)
    local E = OMQ.QuestEvents
    if E and E.Active and E.Active().dmf then return true end
    local s = FF.Window(t)
    return (t or stamp()) >= s
end
-- the round bought pieces count for: the running or the next Faire
function FF.RoundKey(t) return FF.Key((FF.Window(t))) end
local function round(key)
    local r = FF.Db().rounds
    r[key] = r[key] or { buy = 0, buyN = 0, sold = 0, soldN = 0, cost = 0 }
    return r[key]
end
FF.Round = round

----------------------------------------------------------------------
-- Prices
----------------------------------------------------------------------
local function median(t)
    table.sort(t)
    local n = #t
    if n == 0 then return nil end
    if n % 2 == 1 then return t[(n + 1) / 2] end
    return (t[n / 2] + t[n / 2 + 1]) / 2
end
local function days(id)
    local H = OMQ.PriceHistory
    return (H and H.List and H.List(id)) or {}
end
local function inFaire(day)
    local H = OMQ.PriceHistory
    local t = H.DayTime(day)
    local s, e = FF.Window(t)
    return t >= s and t < e
end
-- the pieces usually on sale: median of the days outside a Faire week, else the December value
function FF.Supply(id)
    local q = {}
    for _, x in ipairs(days(id)) do if not inFaire(x[1]) then q[#q + 1] = x[4] end end
    return median(q) or (byId[id] and byId[id].supply) or 0
end
-- after a Faire: the median of its days becomes the base of the target (once per Faire)
function FF.Learn(t)
    local d = FF.Db()
    local s, e = FF.LastWindow(t)
    local key = FF.Key(s)
    if d.learnedRound == key then return 0 end
    local H = OMQ.PriceHistory
    if not (H and H.List and H.DayTime) then return 0 end
    local n = 0
    for id in pairs(byId) do
        local p = {}
        for _, x in ipairs(days(id)) do
            local dt = H.DayTime(x[1])
            if dt >= s and dt < e then p[#p + 1] = x[2] end
        end
        if #p >= 2 then d.learned[id] = math.floor(median(p) * FF.TARGET_PART); n = n + 1 end
    end
    d.learnedRound = key
    return n
end
-- what one piece cost on average (stock), nil without stock
local function avgCost(id)
    local s = FF.Db().stock[id]
    if not (s and (s.n or 0) > 0) then return nil end
    return s.cost / s.n
end
function FF.Target(id)
    local d = FF.Db()
    local x = byId[id]
    local t = d.manual[id] or d.learned[id] or (x and x.target) or 0
    local c = avgCost(id)
    if c then t = math.max(t, math.ceil(c * FF.MIN_GAIN / (1 - FF.CUT))) end
    return t
end
function FF.BuyTo(id)
    local x = byId[id]
    if not x then return 0 end
    local d = FF.Db()
    local t = d.manual[id] or d.learned[id] or x.target
    local rule = math.floor((t * (1 - FF.CUT) - x.vendor * FF.DEPOSIT) / FF.BUY_GAIN)
    return math.max(1, math.min(rule, math.floor(x.cap * t / x.target)))
end

----------------------------------------------------------------------
-- The plan: the invest spread over the items
----------------------------------------------------------------------
function FF.Weight(id)
    local x = byId[id]
    return (FF.WEIGHT[x.risk] or 1) / (x.group and groupSize[x.group] or 1)
end
-- { { id, n, buyTo, target } } in the order of FF.ITEMS; items off are left out
function FF.Plan(budgetGold)
    local d = FF.Db()
    local budget = (budgetGold or d.budget) * 10000
    local share = budget * FF.ITEM_SHARE
    local alloc, cap, active, out = {}, {}, {}, {}
    for _, x in ipairs(FF.ITEMS) do
        local id = x[1]
        if not d.off[id] then
            local p = FF.BuyTo(id)
            if d.plan[id] then budget = budget - d.plan[id] * p
            else
                alloc[id] = 0
                cap[id] = math.min(share, math.floor(FF.Supply(id) * FF.SUPPLY_SHARE) * p)
                active[#active + 1] = id
            end
        end
    end
    local left = math.max(0, budget)
    while #active > 0 and left >= 1 do
        local w = 0
        for _, id in ipairs(active) do w = w + FF.Weight(id) end
        local spent, still = 0, {}
        for _, id in ipairs(active) do
            local take = math.min(left * FF.Weight(id) / w, cap[id] - alloc[id])
            alloc[id] = alloc[id] + take
            spent = spent + take
            if alloc[id] < cap[id] - 0.5 then still[#still + 1] = id end
        end
        left, active = left - spent, still
        if spent < 1 then break end
    end
    for _, x in ipairs(FF.ITEMS) do
        local id = x[1]
        if not d.off[id] then
            local p = FF.BuyTo(id)
            local n = d.plan[id] or math.floor((alloc[id] or 0) / p)
            out[#out + 1] = { id = id, n = n, buyTo = p, target = FF.Target(id) }
        end
    end
    return out
end
-- what a plan row brings at its target: (target after cut and a 2 h deposit - buy up to) x pieces
function FF.Gain(r)
    local x = byId[r.id]
    return math.floor((r.target * (1 - FF.CUT) - x.vendor * FF.DEPOSIT - r.buyTo) * r.n)
end
-- bought for the coming (or running) Faire
function FF.BoughtFor(id, key)
    local r = FF.Db().rounds[key or FF.RoundKey()]
    return r and r.items and r.items[id] and r.items[id].n or 0
end
function FF.SetBudget(g)
    FF.Db().budget = math.max(0, math.min(100000, math.floor(tonumber(g) or 0)))
    return FF.Db().budget
end
function FF.StepBudget(delta) return FF.SetBudget(FF.Db().budget + delta) end
function FF.Spread()
    local d = FF.Db()
    for k in pairs(d.plan) do d.plan[k] = nil end
    for k in pairs(d.off) do d.off[k] = nil end
end
function FF.StepAmount(id, delta)
    local d = FF.Db()
    local cur
    for _, r in ipairs(FF.Plan()) do if r.id == id then cur = r.n end end
    d.plan[id] = math.max(0, (cur or 0) + delta)
    return d.plan[id]
end
function FF.StepTarget(id, sign)
    local d = FF.Db()
    d.manual[id] = math.max(1, math.floor(FF.Target(id) * (1 + 0.05 * sign) + 0.5))
    return d.manual[id]
end
function FF.TakeOff(id) FF.Db().off[id] = true end

----------------------------------------------------------------------
-- Stock, purchases, sales
----------------------------------------------------------------------
function FF.Stock(id)
    local s = FF.Db().stock[id]
    return s and s.n or 0
end
function FF.Holds(id) return byId[id] ~= nil and FF.Stock(id) > 0 end
-- the items are sold now (the Faire week)
function FF.Selling() return FF.Running() end
function FF.Bought(id, n, cost, t)
    if not (byId[id] and n and n > 0) then return end
    local d = FF.Db()
    local key = FF.RoundKey(t)
    local s = d.stock[id] or { n = 0, cost = 0 }
    s.n, s.cost, s.since = s.n + n, s.cost + (cost or 0), s.since or key
    d.stock[id] = s
    local r = round(key)
    r.buy, r.buyN = r.buy + (cost or 0), r.buyN + n
    r.items = r.items or {}
    local it = r.items[id] or { n = 0, c = 0, sn = 0, sc = 0 }
    it.n, it.c = it.n + n, it.c + (cost or 0)
    r.items[id] = it
    log("buy", id, n, cost)
end
function FF.Posted(id, qty, unit)
    if not byId[id] then return end
    FF.Db().post[id] = unit
end
-- an auction mail (UI/AuctionHelper.lua AH.Result): true when it was a Faire item of my stock
function FF.Result(id, sold, got, name, at, qty)
    if not FF.Holds(id) then return false end
    if not sold then return true end                  -- came back: stays in the stock for the next post
    local d = FF.Db()
    local s = d.stock[id]
    local unit = d.post[id] or FF.Target(id)
    local n = qty or math.floor((got or 0) / math.max(1, unit * (1 - FF.CUT)) + 0.5)
    n = math.max(1, math.min(s.n, n))
    local cost = math.floor(s.cost * n / s.n)
    s.n, s.cost = s.n - n, s.cost - cost
    local key = FF.RoundKey(at)
    s.lastSale = key
    local r = round(key)
    r.sold, r.soldN, r.cost = r.sold + (got or 0), r.soldN + n, r.cost + cost
    r.items = r.items or {}
    local it = r.items[id] or { n = 0, c = 0, sn = 0, sc = 0 }
    it.sn, it.sc = it.sn + n, it.sc + (got or 0)
    r.items[id] = it
    log("sell", id, n, got)
    if s.n <= 0 then d.stock[id] = nil end
    return true
end
-- an item without a sale for KEEP_ROUNDS Faires since it was bought (or last sold) is let go
function FF.Release(t)
    local d = FF.Db()
    local now = FF.Key((FF.Window(t)))
    local done = 0
    for id, s in pairs(d.stock) do
        local from = s.lastSale or s.since
        local gone = 0
        local _, e = FF.LastWindow(t)
        -- count the Faires that ended since "from" started (the from Faire itself counts once it ended)
        local y, m = tonumber(from:sub(1, 4)), tonumber(from:sub(6, 7))
        for _ = 1, 24 do
            local st = FF.StartOf(y, m)
            if st + 7 * 86400 > e then break end
            if FF.Key(st) >= from then gone = gone + 1 end
            m = m + 1
            if m > 12 then m, y = 1, y + 1 end
        end
        if gone >= FF.KEEP_ROUNDS and from < now then
            log("release", id, s.n, s.cost)
            d.stock[id] = nil
            done = done + 1
        end
    end
    return done
end
-- totals of a round: invested, sold, profit (sold - cost of the sold pieces), pieces left
function FF.Totals(key)
    local r = FF.Db().rounds[key] or round(key)
    local left = 0
    for _, s in pairs(FF.Db().stock) do left = left + s.n end
    return { buy = r.buy, buyN = r.buyN, sold = r.sold, soldN = r.soldN, profit = r.sold - r.cost, left = left }
end
function FF.RoundKeys()
    local out = {}
    for k in pairs(FF.Db().rounds) do out[#out + 1] = k end
    table.sort(out, function(a, b) return a > b end)
    return out
end

----------------------------------------------------------------------
-- Buying (the auction helper's purchase code, UI/AuctionBuy.lua B.Buy)
----------------------------------------------------------------------
local rows = {}
FF._rows = rows
local function rowFor(id)
    local r = rows[id]
    if not r then
        local A = C_AuctionHouse
        r = { itemID = id, key = "ff" .. id, state = "price", kind = "fair", commodity = true,
              itemKey = (A and A.MakeItemKey and A.MakeItemKey(id)) or { itemID = id } }
        r.onDone = function(row, ok)
            if ok and row.pendingN then FF.Bought(row.itemID, row.pendingN, row.pendingCost) end
            row.pendingN, row.pendingCost = nil, nil
        end
        rows[id] = r
    end
    return r
end
FF.RowFor = rowFor
-- the plan with what is still missing and the row of the purchase code
function FF.Rows()
    local out = {}
    for _, p in ipairs(FF.Plan()) do
        if p.n > 0 or FF.Stock(p.id) > 0 then
            local r = rowFor(p.id)
            r.cap, r.plan = p.buyTo, p
            r.need = math.max(0, p.n - FF.BoughtFor(p.id))
            out[#out + 1] = r
        end
    end
    return out
end
function FF.Click(r)
    if not (r and (r.need or 0) > 0 and r.state == "ok") then return false end
    local cost, got = B().Cost(r, r.need)
    if got < 1 then return false end
    r.pendingN, r.pendingCost = got, cost
    if B().Buy(r, got) then return true end
    r.pendingN, r.pendingCost = nil, nil
    return false
end
function FF.NextRow()
    for _, r in ipairs(FF.Rows()) do
        if (r.need or 0) > 0 and r.state == "ok" and select(2, B().Cost(r, r.need)) > 0 then return r end
    end
    return nil
end
function FF.BuyNext() return FF.Click(FF.NextRow()) end
local function onSearch(r)
    r.offers = B().ReadOffers(r)
    r.state = #r.offers > 0 and "ok" or "none"
end
function FF.NextQuery()
    for _, r in ipairs(FF.Rows()) do
        if r.state == "price" and (r.need or 0) > 0 then r.onResult = onSearch; return r end
    end
    return nil
end
-- two days after a Faire the stock is never more than I have (bags and bank): pieces the sale mails missed
FF.RECONCILE_DAYS = 2
function FF.Reconcile(t)
    t = t or stamp()
    if FF.Running(t) then return 0 end
    local _, e = FF.LastWindow(t)
    if not e or t < e + FF.RECONCILE_DAYS * 86400 then return 0 end
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    if not count then return 0 end
    local fixed = 0
    for id, s in pairs(FF.Db().stock) do
        local have = count(id, true) or 0
        if have < s.n then
            log("fix", id, s.n - have, 0)
            s.cost = math.floor(s.cost * have / s.n)
            s.n = have
            fixed = fixed + 1
            if have <= 0 then FF.Db().stock[id] = nil end
        end
    end
    return fixed
end
function FF.Open()
    for _, r in pairs(rows) do r.state, r.offers = "price", nil end
    FF.Learn()
    FF.Reconcile()
    FF.Release()
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
function FF.Label() return (GetLocale and GetLocale() == "deDE") and "Jahrmarkt" or "Faire" end
local function itemName(id)
    local name, quality, icon, _
    if C_Item and C_Item.GetItemInfo then name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id) end
    if not icon and C_Item and C_Item.GetItemInfoInstant then icon = select(5, C_Item.GetItemInfoInstant(id)) end
    return name or byId[id].name, quality, icon
end
function FF.StatusText(t)
    local s, e = FF.Window(t)
    if FF.Running(t) then return "|cff9fdc8aDarkmoon Faire is on - Faire items sell at their target|r (until " .. FF.DayText(e - 86400) .. ")" end
    return "Next Darkmoon Faire: " .. FF.DayText(s) .. " - bought items wait for it"
end
function FF.RowText(r)
    local p = r.plan
    local buying = B()._buying()
    local bought = FF.BoughtFor(r.itemID)
    local sub = string.format("up to %s | target %s | %s", money(p.buyTo), money(p.target), FF.RISK_TEXT[byId[r.itemID].risk])
    local top = string.format("%s%d / %d|r", bought >= p.n and "|cff9fdc8a" or "|cffe5e3dc", bought, p.n)
    local right
    if (r.need or 0) <= 0 then right = FF.Stock(r.itemID) > 0 and ("|cff9fdc8aIn stock: " .. FF.Stock(r.itemID) .. "|r") or "|cff9fdc8aBought|r"
    elseif buying and buying.row == r then right = "Buying..."
    elseif r.state == "price" then right = "..."
    elseif r.state == "none" then right = "not on sale"
    else
        local cost, got = B().Cost(r, r.need)
        if got < 1 then right = "|cffff8c73over " .. money(p.buyTo) .. " now|r"
        else right = string.format("Buy %d - %s", got, money(cost)) end
    end
    return sub, top, right
end

local ui
FF._UI = function() return ui end
local function build(panel)
    local fs = B()._fs
    ui = CreateFrame("Frame", nil, panel)
    if panel.box then ui:SetFrameLevel(panel.box:GetFrameLevel() + 2) end
    ui.head = fs(ui, "GameFontHighlight", 0.8, 0.76, 0.66); ui.head:SetWidth(348)
    local inv = CreateFrame("Button", nil, ui)
    inv:SetSize(170, 24)
    inv.bg = inv:CreateTexture(nil, "BACKGROUND"); inv.bg:SetAllPoints(); inv.bg:SetColorTexture(0.075, 0.057, 0.036, 1)
    inv.text = fs(inv, "GameFontNormal", 0.95, 0.82, 0.48); inv.text:SetPoint("LEFT", 8, 0)
    inv:EnableMouseWheel(true)
    inv:SetScript("OnMouseWheel", function(_, dlt)
        FF.StepBudget((IsShiftKeyDown and IsShiftKeyDown() and 50 or 10) * (dlt > 0 and 1 or -1)); AH().Refresh()
    end)
    inv:SetScript("OnClick", function() ui.box:SetText(tostring(FF.Db().budget)); ui.box:Show(); ui.box:SetFocus() end)
    inv:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Invest for the next Faire")
        GameTooltip:AddLine("Mouse wheel: +/-10 g, Shift: +/-50 g, click: type it", 1, 1, 1); GameTooltip:Show()
    end)
    inv:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ui.inv = inv
    local box = CreateFrame("EditBox", "OneMoreQuestFairInvest", ui, "InputBoxTemplate")
    box:SetSize(80, 20); box:SetPoint("LEFT", inv, "RIGHT", 8, 0)
    box:SetAutoFocus(false); box:SetNumeric(true)
    box:SetScript("OnEnterPressed", function(self) FF.SetBudget(self:GetText()); self:ClearFocus(); self:Hide(); AH().Refresh() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:Hide() end)
    box:Hide()
    ui.box = box
    local spread = CreateFrame("Button", nil, ui)
    spread:SetSize(90, 24)
    spread.bg = spread:CreateTexture(nil, "BACKGROUND"); spread.bg:SetAllPoints(); spread.bg:SetColorTexture(0.13, 0.1, 0.06, 1)
    spread.text = fs(spread, "GameFontNormal", 0.91, 0.85, 0.69); spread.text:SetPoint("CENTER"); spread.text:SetText("Spread")
    spread:SetScript("OnClick", function() FF.Spread(); AH().Refresh(); AH().Pump() end)
    spread:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Spread the invest again")
        GameTooltip:AddLine("Clears the amounts set by hand and the items taken off", 1, 1, 1); GameTooltip:Show()
    end)
    spread:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ui.spread = spread
    ui.lines = {}
    for i = 1, #FF.ITEMS do
        local r = B()._makeRow(ui, 30)
        r:EnableMouseWheel(true)
        r:SetScript("OnClick", function(self, btn)
            if not self.r then return end
            if btn == "RightButton" then FF.TakeOff(self.r.itemID) else FF.Click(self.r) end
            AH().Refresh()
        end)
        r:SetScript("OnMouseWheel", function(self, dlt)
            if not self.r then return end
            local sign = dlt > 0 and 1 or -1
            if IsControlKeyDown and IsControlKeyDown() then FF.StepTarget(self.r.itemID, sign)
            else FF.StepAmount(self.r.itemID, (IsShiftKeyDown and IsShiftKeyDown() and 10 or 1) * sign) end
            AH().Refresh(); AH().Pump()
        end)
        r:SetScript("OnEnter", function(self)
            if not (GameTooltip and self.r) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:" .. self.r.itemID)
            GameTooltip:AddLine("Left click: buy what is missing - right click: off the plan", 1, 1, 1)
            GameTooltip:AddLine("Wheel: amount (Shift 10) - Ctrl + wheel: target +/-5%", 1, 1, 1)
            GameTooltip:Show()
        end)
        ui.lines[i] = r
    end
    local big = CreateFrame("Button", "OneMoreQuestFairNext", ui)
    big:SetSize(348, 40)
    big.bg = big:CreateTexture(nil, "BACKGROUND"); big.bg:SetAllPoints(); big.bg:SetColorTexture(0.165, 0.141, 0.086, 1)
    big.price = fs(big, "GameFontNormal", 0.95, 0.82, 0.48); big.price:SetPoint("RIGHT", -10, 0); big.price:SetJustifyH("RIGHT")
    big.title = fs(big, "GameFontNormalLarge", 0.95, 0.82, 0.48); big.title:SetPoint("LEFT", 10, 0)
    big:SetScript("OnClick", function() FF.BuyNext(); AH().Refresh() end)
    ui.big = big
    ui.sum = fs(ui, "GameFontHighlightSmall", 0.8, 0.76, 0.66); ui.sum:SetWidth(348); ui.sum:SetJustifyH("LEFT")
    local hist = CreateFrame("Button", nil, ui)
    hist:SetSize(90, 20)
    hist.text = fs(hist, "GameFontNormalSmall", 0.95, 0.82, 0.48); hist.text:SetPoint("LEFT"); hist.text:SetText("History")
    hist:SetScript("OnClick", function() ui.showHist = not ui.showHist; AH().Refresh() end)
    ui.hist, ui.showHist = hist, false
    ui.histText = fs(ui, "GameFontHighlightSmall", 0.8, 0.76, 0.66); ui.histText:SetWidth(348); ui.histText:SetJustifyH("LEFT")
end
-- the lines of the History button: one per Faire, newest first
function FF.HistoryLines()
    local out = {}
    for _, k in ipairs(FF.RoundKeys()) do
        local t = FF.Totals(k)
        out[#out + 1] = string.format("%s: bought %d for %s, sold %d for %s, profit %s", k, t.buyN, money(t.buy), t.soldN, money(t.sold), money(t.profit))
    end
    if #out == 0 then out[1] = "No Faire round yet" end
    return out
end
function FF.SumText()
    local key = FF.RoundKey()
    local t = FF.Totals(key)
    return string.format("Faire %s: invested %s (%d), sold %s (%d), profit %s - in stock %d", FF.DayText(FF.Window()), money(t.buy), t.buyN,
        money(t.sold), t.soldN, money(t.profit), t.left)
end
function FF.Render(panel, top)
    if not ui then build(panel) end
    ui:ClearAllPoints(); ui:SetPoint("TOPLEFT", 0, -top); ui:SetPoint("BOTTOMRIGHT")
    ui:Show()
    local y = 4
    ui.head:ClearAllPoints(); ui.head:SetPoint("TOPLEFT", 16, -y); ui.head:SetText(FF.StatusText())
    y = y + 20
    ui.inv:ClearAllPoints(); ui.inv:SetPoint("TOPLEFT", 16, -y)
    local plan, total, gain = FF.Rows(), 0, 0
    for _, r in ipairs(plan) do total = total + r.plan.n * r.plan.buyTo; gain = gain + FF.Gain(r.plan) end
    ui.inv.text:SetText(string.format("Invest: %dg", FF.Db().budget))
    ui.spread:ClearAllPoints(); ui.spread:SetPoint("TOPRIGHT", ui, "TOPRIGHT", -16, -y)
    y = y + 30
    for i, line in ipairs(ui.lines) do
        local r = plan[i]
        if r then
            local name, quality, icon = itemName(r.itemID)
            line.r = r
            line.icon:SetTexture(icon)
            line.name:SetText(name); line.name:SetTextColor(B()._qColor(quality))
            local sub, topT, right = FF.RowText(r)
            line.sub:SetText(sub); line.top:SetText(topT); line.bottom:SetText(right)
            line:ClearAllPoints(); line:SetPoint("TOPLEFT", 16, -y); line:Show()
            y = y + 32
        else line.r = nil; line:Hide() end
    end
    local nxt = FF.NextRow()
    ui.big:ClearAllPoints(); ui.big:SetPoint("TOPLEFT", 16, -(y + 4))
    ui.big.title:SetText(B()._buying() and "Buying..." or (nxt and "Buy next") or "Nothing to buy right now")
    ui.big.price:SetText(nxt and money((B().Cost(nxt, nxt.need))) or "")
    y = y + 50
    ui.sum:ClearAllPoints(); ui.sum:SetPoint("TOPLEFT", 16, -y)
    ui.sum:SetText(string.format("Plan: %s for %d items, about %s at the targets\n", money(total), #plan, money(gain)) .. FF.SumText())
    y = y + 32
    ui.hist:ClearAllPoints(); ui.hist:SetPoint("TOPLEFT", 16, -y)
    y = y + 20
    if ui.showHist then
        local l = FF.HistoryLines()
        ui.histText:ClearAllPoints(); ui.histText:SetPoint("TOPLEFT", 16, -y)
        ui.histText:SetText(table.concat(l, "\n")); ui.histText:Show()
        y = y + 14 * #l + 4
    else ui.histText:Hide() end
    return y + 8
end
function FF.Hide() if ui then ui:Hide() end end

-- after a login the last Faire's prices become the targets, stale stock is let go
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    local ok, err = pcall(function() FF.Learn(); FF.Release() end)
    if not ok and OMQ.Error then OMQ:Error("faire flipper", err) end
end)

OMQ:RegisterCommand("faire", function()
    local out = { FF.StatusText() }
    for _, r in ipairs(FF.Plan()) do
        if r.n > 0 or FF.Stock(r.id) > 0 then
            out[#out + 1] = string.format("  %s: plan %d, bought %d, stock %d, up to %s, target %s", byId[r.id].name, r.n, FF.BoughtFor(r.id), FF.Stock(r.id), money(r.buyTo), money(r.target))
        end
    end
    for _, l in ipairs(FF.HistoryLines()) do out[#out + 1] = l end
    OMQ:ShowReport(out)
end, "the Darkmoon Faire flipper: plan, stock, targets and the Faire rounds")
