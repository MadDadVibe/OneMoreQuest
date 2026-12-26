-- One More Quest: Auction Helper (decision 259)
-- Opens with the auction house: what in my bags is worth more there than at the vendor, posted with
-- one click per auction (the game wants a click or key press for every post).
--   Fast mode (default): "You get about 4g 20s more than at the vendor - 9 clicks"; each left click
--     posts the next item, a right click skips it. A skipped item stays out of the fast mode until it
--     is posted in the select mode.
--   Select mode: one row per item with picture, prices and gain; left click posts, right click skips.
--   Unsold once (the game's mails tell): off the fast list like a skip (decisions 261, 431).
-- What counts: every item from white up that can be sold on the auction house (not bound) - potions,
-- food, trade goods, recipes, gear (decision 260); the worth rule filters the rest. Left out: quest
-- items, ammo, profession tools (decision 277), the drinks and class supplies of the Group Check and a gear upgrade for me,
-- and white gear: it always goes to the vendor (decision 428).
-- A material that a dad needs for a recipe (Needs.lua) is sold like anything else since decision 301.
-- Price: the current lowest price, not undercut. No price on the auction house: stays in the bag.
-- Worth it: price x quantity - 5% cut is at least 5% above the vendor price. The deposit does not count:
-- it comes back when the item sells (decision 273).
-- Always 8 hours (duration index 2); commodities with everything I carry of them, gear one by one.
-- Consumables of my buy list (decision 274) never go to the fast list. The select list offers them as
-- "sell all" and, when I carry more than the fill-up target, also "keep <target>" (sells the rest).
-- Trade goods that are not worth it (a price, but under +5%) are remembered for 3 days; "sell grey
-- items" sells them at the next vendor too. White items of any kind that are not worth it go the same
-- way, but only on the day my own scan saw that price (decision 276); my buy-list consumables never do.
-- Consumables and items I made myself ("You create", 14 days) never go that way (decision 468): only with a click
-- on the vendor helper's list.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local AH = {}
OMQ.AuctionHelper = AH

AH.CUT, AH.MARGIN, AH.DURATION = 0.05, 1.05, 2          -- duration index 2 = 8 hours on Forever (1 = 2 h, 3 = 24 h; MadDadVibe 2026-11-27)
AH.MARGIN_HIGH = 1.30      -- green items and trade goods: at least 30% over the vendor price (decision 431)
AH.MIN_GAIN = 300          -- and at least 3 silver more than the vendor pays for what is posted (decision 445)
-- the worth rule of one item: +30% for green items of any kind and for trade goods of any quality, else +5%
function AH.MarginFor(e)
    if e and (e.quality == 2 or e.classID == 7) then return AH.MARGIN_HIGH end
    return AH.MARGIN
end
AH.PRICE_TTL, AH.QUERY_TIMEOUT, AH.LOW_DAYS = 300, 4, 3
AH.RETRIES = 2              -- a search without an answer is sent again this often (decision 402)
AH.ROWS = 12
-- speed (decision 293): clicks go first - no new search for QUIET seconds after a click; prices of up to
-- BATCH items come with one request (C_AuctionHouse.SearchForItemKeys), the single search stays the fallback
AH.QUIET, AH.BATCH, AH.READY_FLASH = 3, 40, 0.6
AH.TAB_W = 90          -- four tabs side by side (decision 637; three of 120 before)
AH.HEAD = 108           -- the tabs and the box with the mode switch on top (decisions 264 and 267)

local GOLD = { 0.89, 0.71, 0.29 }
local fs                   -- the font string helper (defined with the panel)
local function isSecret(v) return issecretvalue and issecretvalue(v) end
local function now() return GetTime() end
local CA = function() return C_AuctionHouse end

local function money(c)
    c = math.floor(c or 0)
    local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if s > 0 then t[#t + 1] = s .. "s" end
    if (cc > 0 and g == 0) or #t == 0 then t[#t + 1] = cc .. "c" end
    return table.concat(t, " ")
end
AH.Money = money

local function db()
    OMQDB.ah = OMQDB.ah or {}
    OMQDB.ah.skip = OMQDB.ah.skip or {}
    OMQDB.ah.low = OMQDB.ah.low or {}
    OMQDB.ah.lowDay = OMQDB.ah.lowDay or {}   -- white items not worth it: item ID -> the day of my scan (decision 276)
    OMQDB.ah.names = OMQDB.ah.names or {}      -- item name as the game writes it -> item ID (for the mails)
    OMQDB.ah.fails = OMQDB.ah.fails or {}      -- item ID -> unsold auctions in a row
    OMQDB.ah.mails = OMQDB.ah.mails or {}      -- mails already counted -> time
    OMQDB.ah.worth = OMQDB.ah.worth or {}      -- item ID -> worth the auction house at my last scan (decision 292)
    return OMQDB.ah
end
function AH.Enabled()
    local o = OMQ.db and OMQ.db.options
    return o and o.ahHelper ~= false and OMQ:Master("vendor")
end
function AH.Mode()
    local o = OMQ.db and OMQ.db.options
    return (o and o.ahMode == "select") and "select" or "fast"
end
function AH.SetMode(m)
    OMQ.db.options.ahMode = (m == "select") and "select" or "fast"
    AH.Refresh()
end

----------------------------------------------------------------------
-- Bags: the candidates
----------------------------------------------------------------------
local panel             -- the helper's frame (built on the first open)
local entries = {}         -- the current list
local prices = {}          -- key -> { price = copper or false, at }
AH._entries, AH._prices = entries, prices

local function instant(id)
    if C_Item and C_Item.GetItemInfoInstant then return C_Item.GetItemInfoInstant(id) end
    if GetItemInfoInstant then return GetItemInfoInstant(id) end
end
local function info(x)
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(x) end
    if GetItemInfo then return GetItemInfo(x) end
end
local function location(bag, slot)
    if ItemLocation and ItemLocation.CreateFromBagAndSlot then return ItemLocation:CreateFromBagAndSlot(bag, slot) end
    return { bagID = bag, slotIndex = slot }
end
local function isCommodity(loc)
    local C = CA()
    if not (C and C.GetItemCommodityStatus) then return false end
    local ok, s = pcall(C.GetItemCommodityStatus, loc)
    local COMM = Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity or 2
    return ok and s == COMM
end
local function keyString(k)
    if type(k) ~= "table" then return tostring(k) end
    return (k.itemID or 0) .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
end

-- a dad (or I) needs the material for a recipe
local function needed(itemID)
    local N = OMQ.Needs
    if not (N and N.Ask) then return false end
    local ok, r = pcall(N.Ask, N, itemID)
    return ok and r and r.order and #r.order > 0 or false
end
-- a piece of gear that would be an upgrade for me
-- only gear I can put on now counts (decision 442): mail for a warrior below level 40 is no upgrade, however good
local function upgradeForMe(link, equipLoc)
    local LP = OMQ.LootPreview
    if not (LP and LP.Gain and equipLoc and equipLoc ~= "") then return false end
    local SC = OMQ.Score
    if SC and SC.CanUse and SC.MyClass then
        local ok, can = pcall(SC.CanUse, link, SC.MyClass(), UnitLevel and UnitLevel("player") or 1)
        if ok and can == false then return false end
    end
    local ok, g = pcall(LP.Gain, link, equipLoc)
    return ok and g and g > 0 or false
end

AH.UpgradeForMe, AH.Needed = upgradeForMe, needed     -- the vendor helper asks the same (decision 292)

-- profession tools are never sold (decision 277): the tools of the profession card (Alerts/Rules.lua)
-- and a few more that some recipes or skills ask for
AH.TOOL_EXTRA = { 6219, 10498, 5060, 9149 }   -- Arclight Spanner, Gyromatic Micro-Adjustor, Thieves' Tools, Philosopher's Stone
function AH.IsTool(itemID)
    if not AH.toolSet then
        local t = {}
        for _, id in ipairs(AH.TOOL_EXTRA) do t[id] = true end
        local M = OMQ.Alerts
        for _, list in pairs(M and M.TOOLS or {}) do
            for _, tool in ipairs(list) do
                t[tool.item] = true
                for _, id in ipairs(tool.also or {}) do t[id] = true end
            end
        end
        if M and M.TOOLS then AH.toolSet = t end      -- built once the rules are loaded
        return t[itemID] or false
    end
    return AH.toolSet[itemID] or false
end

function AH.Scan()
    for i = #entries, 1, -1 do entries[i] = nil end
    local C = C_Container
    local A = CA()
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo and A) then return entries end
    local byId = {}
    local DS = OMQ.DESell
    local deMode = DS and DS.Mode and DS.Mode()
    for bag = 0, OMQ.LastBag() do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local it = C.GetContainerItemInfo(bag, slot)
            if it and it.itemID and not isSecret(it.quality) and (it.quality or 0) >= 1 and not it.isBound then
                local loc = location(bag, slot)
                local _, _, _, equipLoc, icon, classID = instant(it.itemID)
                -- every white or better item (decision 260); not quest items, ammo, drinks and class supplies
                local keep = OMQ.Ready and OMQ.Ready.KEEP and OMQ.Ready.KEEP[it.itemID]
                local valid = A.IsSellItemValid and A.IsSellItemValid(loc, false)
                -- white gear always goes to the vendor (decision 428)
                local V = OMQ.Vendor
                local whiteGear = it.quality == 1 and (V and V.IsGear and V.IsGear(equipLoc)
                                  or (not (V and V.IsGear) and (classID == 2 or classID == 4) and equipLoc and equipLoc ~= ""))
                if classID ~= 12 and classID ~= 6 and not keep and not whiteGear and not AH.IsTool(it.itemID) and valid ~= false then
                    local link = it.hyperlink
                    local name, _, quality, _, _, _, _, _, _, _, vendor = info(link or it.itemID)
                    local comm = isCommodity(loc)
                    if byId[it.itemID] and comm then
                        local e = byId[it.itemID]
                        e.qty = e.qty + (it.stackCount or 1)
                    else
                        local e = { itemID = it.itemID, bag = bag, slot = slot, loc = loc, link = link,
                                    name = name or it.itemName or ("item " .. it.itemID), quality = quality or it.quality,
                                    icon = it.iconFileID or icon, vendor = vendor or 0, qty = it.stackCount or 1,
                                    commodity = comm, equipLoc = equipLoc, classID = classID }
                        if comm then byId[it.itemID] = e end
                        -- a material a dad needs is sold like anything else (decision 301)
                        local deNotYet = deMode and DS.UpgradeNotYet and DS.UpgradeNotYet(link, equipLoc)
                        local flip = OMQ.Flip and OMQ.Flip.Owns(it.itemID, link)   -- a bought flip is for sale (decision 721; 963: this suffix)
                        local FF = OMQ.FairFlip
                        if flip then e.flip = true
                        elseif FF and FF.Holds(it.itemID) then             -- decision 966: bought for the Darkmoon Faire
                            if FF.Selling() then e.fair = true else e.out = "fair" end
                        elseif OMQ.Flip and OMQ.Flip.Gone and OMQ.Flip.Gone(it.itemID, link) then
                            e.out = "flipdone"                           -- decision 745: done, vendor or disenchant
                        elseif upgradeForMe(link, equipLoc) and not deNotYet then e.out = "upgrade"
                        -- worth more disenchanted (decision 675): stays in the bags for the enchanter
                        elseif deMode and DS.HideFromAH(DS.Takes(it, { vendor = vendor, equipLoc = equipLoc, classID = classID, link = link }, nil, deMode)) then
                            e.out = "disenchant"
                        elseif deNotYet then e.out = "upgrade"          -- not worth disenchanting: kept as before
                        -- fix 742 (MadDadVibe): looted green BoE gear no longer becomes a flip by itself (decision 735 taken back);
                        -- only what the flip window bought is a flip. Loot taken in before stays a flip until it is sold.
                        end
                        local k = A.GetItemKeyFromItem and A.GetItemKeyFromItem(loc)
                        e.itemKey = k or (A.MakeItemKey and A.MakeItemKey(it.itemID)) or { itemID = it.itemID }
                        e.key = comm and ("c" .. it.itemID) or ("i" .. keyString(e.itemKey))
                        entries[#entries + 1] = e
                    end
                end
            end
        end
    end
    -- what the game lets me post of a commodity (everything in the bags)
    for _, e in ipairs(entries) do
        if e.commodity and A.GetAvailablePostCount then
            local ok, n = pcall(A.GetAvailablePostCount, e.loc)
            if ok and type(n) == "number" and n > 0 then e.qty = n end
        end
    end
    -- consumables I use (decision 274): only by hand, all of them or what is over the fill-up target
    local B = OMQ.AuctionBuy
    for i = 1, #entries do
        local e = entries[i]
        local target = B and B.TargetFor and B.TargetFor(e.itemID)
        if target and not e.out then
            e.useful = target
            if e.commodity and e.qty > target then
                local k = {}
                for f, v in pairs(e) do k[f] = v end
                k.qty, k.keep, k.twin, e.twin = e.qty - target, target, e, k
                entries[#entries + 1] = k
            end
        end
    end
    -- decision 781 (MadDadVibe): green gear in the bags that is no flip yet - at the bottom of the select list,
    -- a left click makes it a flip (like /omq flip mark, fix 752); only on a character with the flip helper on
    local F = OMQ.Flip
    AH.markList = (F and F.Enabled and F.Enabled() and F.Unmarked and F.Unmarked()) or {}
    AH.Evaluate()
    return entries
end
-- decision 781: a left click on a green at the bottom of the select list: all its pieces become flips
function AH.MarkFlip(e)
    local F = OMQ.Flip
    if not (e and e.mark and F and F.Mark) then return 0 end
    local n = F.Mark(e.mark)
    if n > 0 then OMQ:Print(string.format("item flips: %s is a flip now (%d %s)", e.name or "the item", n, n == 1 and "piece" or "pieces")) end
    AH.Scan()
    AH.Refresh()
    AH.Pump()
    return n
end

-- price and verdict of every entry
function AH.Evaluate()
    local A = CA()
    local skip = db().skip
    for _, e in ipairs(entries) do
        local p = prices[e.key]
        -- a live price of a commodity that the game's window or a batch saw counts at once; the dump of the whole
        -- house does not price what I sell any more, it can be far off (decisions 343, 427)
        local D = OMQ.Prices
        if e.commodity and not e.posted and D and D.Live then
            local lp, _, lt = D.Live(e.itemID, AH.PRICE_TTL)
            local liveAt = lp and (now() - math.max(0, (time and time() or 0) - lt))
            if lp and (not p or p.at < liveAt - 0.5) then
                p = { price = lp, at = liveAt }
                prices[e.key] = p
            end
        end
        -- fix 774 (MadDadVibe): an "unsold" mark of an earlier piece of the same item (another suffix, a flip that went
        -- to the vendor) never holds back a flip bought again - flips have their own repost rules (decisions 728, 761)
        e.skipped = (skip[e.itemID] and not (e.flip and skip[e.itemID] == "unsold")) and true or false
        if e.out then e.state = e.out
        elseif not p or (now() - p.at > AH.PRICE_TTL and not e.posted) then e.state = "price"
        elseif not p.price then e.state = "noprice"
        else
            e.price = p.price
            -- a bought flip is never posted under what it cost plus the cut (decision 721)
            local floor = OMQ.Flip and OMQ.Flip.Floor(e.itemID, e.link)
            e.flipFloor = nil
            if floor and e.price < floor then e.price, e.flipFloor = floor, true end
            e.flipWait = e.flip and OMQ.Flip.Waits and OMQ.Flip.Waits(e.itemID, e.price, e.link) or nil   -- decision 728
            local gross = e.commodity and e.price * e.qty or e.price
            local net = gross * (1 - AH.CUT)                      -- no deposit: it comes back with the sale (decision 273)
            local vend = (e.vendor or 0) * e.qty
            e.gain = math.floor(net - vend)
            e.income = math.floor(gross * (1 - AH.CUT))
            e.value = math.floor(gross)                         -- the listing value (decision 268)
            local margin = AH.MarginFor(e)
            e.margin = margin
            local worth = net >= vend * margin and net > vend and net - vend >= AH.MIN_GAIN
            e.lowGain = net >= vend * margin and net - vend < AH.MIN_GAIN or nil
            -- decision 780 (MadDadVibe): a bought flip has its own rules (never under cost, +20 % after a return, the sell
            -- limit) - the margin over the vendor price does not hold it back; only when the vendor pays more it stays
            if e.flip then worth, e.lowGain = net > vend, nil end
            if not e.keep then db().worth[e.itemID] = worth end   -- kept until the next scan (decision 292)
            if e.fair then                                    -- decision 966: in the Faire week at its target, never the vendor rule
                e.fairTarget = OMQ.FairFlip.Target(e.itemID)
                e.state = e.price >= e.fairTarget and "ok" or "fairwait"
            elseif e.flipWait then e.state = "flipwait"           -- came back: waits for +20 % on its price (decision 728)
            elseif worth then
                e.state = "ok"
                if not e.keep then db().low[e.itemID] = nil; db().lowDay[e.itemID] = nil end
            else
                e.state = "low"
                if e.keep or e.useful then                               -- my own consumables are never sold that way
                elseif OMQ.BuyKind and OMQ.BuyKind(e.itemID) then        -- a buff item, whatever its item class (fix 534)
                elseif e.classID == 7 then db().low[e.itemID] = time()   -- trade goods: for 3 days
                elseif e.quality == 1 then db().lowDay[e.itemID] = AH.Today() end   -- white items: today only (decision 276)
            end
        end
        if e.flip then AH.FlipVerdict(e) end                  -- decision 780: the flip's last decision, kept
    end
    table.sort(entries, function(a, b)
        if (a.gain or -1) ~= (b.gain or -1) then return (a.gain or -1) > (b.gain or -1) end
        return a.itemID < b.itemID
    end)
end

-- fix 738 (MadDadVibe): a flip held back by the flip rules shows why in the select list
function AH.FlipWhy(e)
    local F = OMQ.Flip
    local paid = F and F.PaidAny and F.PaidAny(e.itemID, e.link)
    local x = F and F.Rec and F.Rec(e.itemID, e.link)       -- decision 963: exactly this item + suffix
    local need = paid and math.ceil(paid * (F.REPOST_GAIN or 1.2) / (1 - (F.CUT or 0.05))) or nil
    local back = x and x.unsold or 0
    -- fix 783 (MadDadVibe): "Return 5x | 1g10 von 1g20 (+10%)" - the price now, the price the +20 % rule needs, and what
    -- the price now brings over the buy-in after the cut
    local gain = paid and paid > 0 and math.floor(((e.price or 0) * (1 - (F.CUT or 0.05)) / paid - 1) * 100 + 0.5 + 1e-9) or nil
    return string.format("|cffff9a6aReturn %dx|r | %s von %s%s", back, money(e.price or 0), need and money(need) or "?",
        gain and string.format(" (%s%d%%)", gain >= 0 and "+" or "", gain) or "")
end

-- decision 780 (MadDadVibe): why a flip in the bags is posted or not, with its numbers - kept on the flip (F.Verdict)
function AH.FlipVerdictText(e)
    local st = e.state
    if st == "ok" then
        if e.skipped then return "skipped", "not posted: skipped by hand (" .. money(e.price or 0) .. ")" end
        return "ready", "ready to post at " .. money(e.price or 0) .. (e.flipFloor and " (raised to its cost)" or "")
    elseif st == "flipwait" then
        local F = OMQ.Flip
        local paid = F and F.PaidAny and F.PaidAny(e.itemID, e.link)
        local need = paid and math.ceil(paid * (F.REPOST_GAIN or 1.2) / (1 - (F.CUT or 0.05))) or nil
        return "wait", string.format("not posted: came back %dx, %s is under +%d%% (needs %s)", ((F.Rec and F.Rec(e.itemID, e.link)) or {}).unsold or 0,
            money(e.price or 0), math.floor(((F.REPOST_GAIN or 1.2) - 1) * 100 + 0.5), need and money(need) or "?")
    elseif st == "low" then
        return "low", string.format("not posted: %s after the cut, the vendor pays %s", money(math.floor((e.price or 0) * (1 - AH.CUT))), money(e.vendor or 0))
    elseif st == "noprice" then
        return "noprice", "not posted: no price (no offer of its suffix and no buy-in known)"
    end
    return nil
end
function AH.FlipVerdict(e)
    local F = OMQ.Flip
    if not (F and F.Verdict) then return end
    local code, text = AH.FlipVerdictText(e)
    if code then F.Verdict(e.itemID, code, text, e.link) end
    -- decision 998 (MadDadVibe): a flip the helper keeps in the bags counts once more (at most every 2 h)
    if (code == "wait" or code == "low" or code == "noprice") and F.NotListed then F.NotListed(e.itemID, e.link) end
end

-- the lists the panel shows
function AH.Lists()
    local fast, select, out, pending, total, income, value = {}, {}, {}, 0, 0, 0, 0
    for _, e in ipairs(entries) do
        if not e.posted and not (e.twin and e.twin.posted) then
            if e.state == "ok" then
                select[#select + 1] = e
                if not e.skipped and not e.useful then fast[#fast + 1] = e; total = total + e.gain; income = income + (e.income or 0); value = value + (e.value or 0) end
            elseif e.keep then                                -- the second way of a consumable: counted once
            elseif e.state == "flipwait" or e.state == "fairwait" then select[#select + 1] = e   -- fix 738 / decision 966: in the select list with its reason, never fast
            elseif e.state == "price" then pending = pending + 1
            else out[#out + 1] = e end
        end
    end
    -- skipped ones at the end of the select list
    -- the two ways of one consumable stay together: "sell all" first, then "keep"
    local function g(e) return (e.keep and e.twin) and e.twin.gain or e.gain end
    table.sort(select, function(a, b)
        if a.skipped ~= b.skipped then return not a.skipped end
        local fa, fb = a.state == "flipwait" or a.state == "fairwait", b.state == "flipwait" or b.state == "fairwait"
        if fa ~= fb then return fb end                         -- fix 738: held flips at the end
        if g(a) ~= g(b) then return g(a) > g(b) end
        if a.itemID ~= b.itemID then return a.itemID < b.itemID end
        return not a.keep and b.keep
    end)
    -- decision 781: the greens that are no flip yet, at the very bottom
    for _, u in ipairs(AH.markList or {}) do
        select[#select + 1] = { mark = u, itemID = u.id, name = u.name, icon = u.icon, link = u.link, bag = u.bag, slot = u.slot,
                                qty = u.n, quality = 2, key = "mark" .. u.id }
    end
    -- the whole round of the fast mode: still to post plus already posted since the auction house opened
    local sp = AH.speed                                   -- fix 767: how long the sell list took (/omq ah speed)
    if sp then
        if not sp.firstAt and #fast > 0 then sp.firstAt = now() end
        if not sp.doneAt and pending == 0 and #entries > 0 then sp.doneAt, sp.items = now(), #entries end
    end
    local r = AH.round
    local count = 0
    for _, e in ipairs(entries) do if not e.keep then count = count + 1 end end
    return { fast = fast, select = select, out = out, pending = pending, total = total, count = count,
             roundCount = #fast + r.n, roundIncome = income + r.income, roundValue = value + (r.value or 0) }
end

-- the calendar day, for prices I checked today myself (decision 276)
function AH.Today() return date and date("%Y-%m-%d") or "?" end

-- items I made myself: item ID -> time of the last "You create" message (decision 468), kept CRAFT_DAYS
AH.CRAFT_DAYS = 14
function AH.Crafted(itemID)
    local t = OMQDB and OMQDB.ah and OMQDB.ah.crafted and OMQDB.ah.crafted[itemID]
    return t and (time() - t) < AH.CRAFT_DAYS * 86400 or false
end
local craftPats
local function onCraftMsg(msg)
    if type(msg) ~= "string" or isSecret(msg) then return end
    if not craftPats then
        craftPats = {}
        for _, f in ipairs({ LOOT_ITEM_CREATED_SELF_MULTIPLE or false, LOOT_ITEM_CREATED_SELF or false }) do
            if type(f) == "string" then             -- "You create: %s." -> "^You create: (.+)%."
                local p = f:gsub("%%%d?%$?s", "\001"):gsub("%%%d?%$?d", "\002")
                p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
                craftPats[#craftPats + 1] = "^" .. p
            end
        end
    end
    for _, p in ipairs(craftPats) do
        if msg:match(p) then
            local id = tonumber(msg:match("|Hitem:(%d+)") or "")
            if id and OMQDB then
                local d = db()
                d.crafted = d.crafted or {}
                d.crafted[id] = time()
            end
            return
        end
    end
end
AH._CraftMsg = onCraftMsg
local craftFrame = CreateFrame("Frame")
craftFrame:RegisterEvent("CHAT_MSG_LOOT")
craftFrame:SetScript("OnEvent", function(_, _, msg)
    local ok, err = pcall(onCraftMsg, msg)
    if not ok then OMQ:Error("auction crafted", err) end
end)

-- sold at the vendor with the grey items (QoL.lua): not worth the auction house lately, cannot be worn.
-- Never consumables (potions, elixirs, food, scrolls, bandages) and never what I made myself (decision 468):
-- they stay on the vendor helper's list, sold only with a click.
-- Never a buff item OMQ knows either (Data/BuyList.lua, buff food): WoW Forever lists the wizard oils as trade
-- goods, not as consumables (fix 534).
-- Never a crafting material or reagent either (fix 589): trade goods (cloth, herbs, ore, leather, meat, spices),
-- reagents, misc reagents and everything the game flags as a crafting reagent. The vendor helper only suggests them.
function AH.Material(itemID)
    if not itemID then return false end
    local _, _, _, _, _, classID, subID = instant(itemID)
    if classID == 5 or classID == 7 then return true end
    if classID == 15 and subID == 1 then return true end
    if select(17, info(itemID)) then return true end
    return false
end

-- Gear with a permanent enchantment is never sold by itself: weapons (fix 905) and armor (fix 906); enchanted
-- white gear is the twink meta. Works on the item link (enchant ID = second field of "item:"), so it is the same
-- on German and English clients. true / false; false for an unreadable or secret link.
function AH.EnchantedGear(link)
    if not link or isSecret(link) then return false end
    link = tostring(link)
    local id, e = link:match("item:(%d+):(%d*)")
    e = tonumber(e or "") or 0
    if e <= 0 then return false end
    local class = select(6, instant(tonumber(id) or link))
    return class == 2 or class == 4
end
AH.EnchantedWeapon = AH.EnchantedGear

function AH.VendorIt(itemID, link)
    local ah = OMQDB and OMQDB.ah
    if not ah then return false end
    if select(6, instant(itemID)) == 0 then return false end
    if AH.Material(itemID) then return false end                  -- fix 589
    if OMQ.BuyKind and OMQ.BuyKind(itemID) then return false end
    if AH.Crafted(itemID) then return false end
    if OMQ.Flip and OMQ.Flip.Owns(itemID, link) then return false end    -- a bought flip (decision 721; 963: this suffix)
    if OMQ.FairFlip and OMQ.FairFlip.Holds(itemID) then return false end   -- bought for the Darkmoon Faire (decision 966)
    if OMQ.Flip and OMQ.Flip.Gone and OMQ.Flip.Gone(itemID, link) then return OMQ.Flip.ExitWay(itemID, link) == "vendor" end   -- decision 745
    if OMQ.Vendor and OMQ.Vendor.BoughtBack and OMQ.Vendor.BoughtBack(itemID) then return false end   -- fix 559
    if OMQ.Vendor and OMQ.Vendor.Kept and OMQ.Vendor.Kept(itemID) then return false end   -- fix 934: "never offer again"
    if ah.lowDay and ah.lowDay[itemID] and ah.lowDay[itemID] == AH.Today() then return true end
    local t = ah.low and ah.low[itemID]
    return t and (time() - t) < AH.LOW_DAYS * 86400 or false
end

----------------------------------------------------------------------
-- Prices: one search at a time, as the game's throttle allows
----------------------------------------------------------------------
local asking = nil         -- the entry whose price is on the way
local askedAt = 0

local function sorts()
    local P = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
    return { { sortOrder = P, reverseSort = false } }
end

local function readPrice(e)
    local A = CA()
    if e.commodity then
        local n = A.GetNumCommoditySearchResults and A.GetNumCommoditySearchResults(e.itemID) or 0
        for i = 1, n do
            local r = A.GetCommoditySearchResultInfo(e.itemID, i)
            if r and r.unitPrice and r.unitPrice > 0 then return r.unitPrice end
        end
    else
        local n = A.GetNumItemSearchResults and A.GetNumItemSearchResults(e.itemKey) or 0
        local F = e.flip and OMQ.Flip
        if F and F.SellPrice then                       -- a bought flip: its own price rule, same suffix only (decision 725)
            local offers = {}
            for i = 1, n do
                local r = A.GetItemSearchResultInfo(e.itemKey, i)
                if r and r.buyoutAmount and r.buyoutAmount > 0 and not r.containsOwnerItem then
                    offers[#offers + 1] = { unit = math.floor(r.buyoutAmount / math.max(1, r.quantity or 1)), link = r.itemLink }
                end
            end
            local sp = F.SellPrice(e, offers)
            if sp ~= nil then return sp end                 -- nil: a looted green with no auction of its suffix (decision 735)
        end
        for i = 1, n do
            local r = A.GetItemSearchResultInfo(e.itemKey, i)
            if r and r.buyoutAmount and r.buyoutAmount > 0 then return r.buyoutAmount end
        end
    end
    return false
end

AH._ReadPrice = function(e) return readPrice(e) end   -- for the tests (decision 725)
AH._Entries = function() return entries end           -- for the tests (fix 738)
AH._Prices = function() return prices end
local function gotPrice(e)
    e.timeouts = nil
    if e.onResult then                                   -- a search of the buy mode (decision 264)
        local ok, err = pcall(e.onResult, e)
        if not ok then OMQ:Error("auction buy result", err) end
    else
        prices[e.key] = { price = readPrice(e), at = now() }
    end
    asking = nil
    AH.Evaluate()
    AH.Refresh()
    AH.Pump()
end

-- is a scan running? my own prices are on their way, or the buy mode's searches (decision 286)
function AH.Scanning()
    if not AH.open then return false end
    if OMQ.Prices and OMQ.Prices.Busy() then return true end      -- the whole-house price scan (decision 341), never paused (decision 431)
    if AH.Manual() then return false end                            -- paused, nothing on its way (decision 427)
    if asking then return true end
    local A = CA()
    if A and A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return true end
    for _, e in ipairs(entries) do if e.state == "price" then return true end end
    local B, S = OMQ.AuctionBuy, OMQ.Shopping
    if AH.view == "shop" then return (S and S.Pending()) and true or false end      -- the Shopping tab (decision 551)
    if AH.view == "upg" then return (B and B.UpgPending and B.UpgPending()) and true or false end   -- the Upgrades tab (decision 637)
    return (AH.view == "buy" and B and B.Pending and B.Pending()) and true or false
end
-- a click that does nothing because a scan runs: no chat line any more (decision 441; was decision 289), the
-- panel shows the scan and the buttons flash when the next click is taken
function AH.WaitNote() end
local function paintScan()
    if panel and panel.scan then panel.scan:SetShown(AH.Scanning()) end
    -- while the whole house is read the panel and the game's window are covered (decisions 343, 431)
    if panel and panel.veil then
        local busy = AH.open and OMQ.Prices and OMQ.Prices.Busy() or false
        if busy then panel.veil:Show() else panel.veil:Hide() end
        local gv = AH.GameVeil(busy)
        if gv then if busy then gv:Show() else gv:Hide() end end
    end
end
AH.PaintScan = paintScan

-- the text of a cover: how far the scan is
function AH.VeilText()
    local pr = OMQ.Prices and OMQ.Prices.Progress and OMQ.Prices.Progress()
    if not pr then return "" end
    local part = (pr.parts or 0) > 0 and (pr.part or 0) > 0 and string.format("category %d of %d", pr.part, pr.parts) or nil
    if (pr.tries or 1) > 1 then return string.format("%swaiting for the auction house (asked %d times)...", part and (part .. ": ") or "", pr.tries) end
    if part then return string.format("%s - %d items read...", part, pr.results or 0) end
    return "waiting for the auction house..."
end
local function cancelButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(110, 24)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.13, 0.1, 0.06, 1)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); b.text:SetPoint("CENTER"); b.text:SetText("Cancel scan")
    b:SetScript("OnClick", function() AH.CancelScan() end)
    return b
end
AH._cancelButton = cancelButton
function AH.CancelScan()
    if OMQ.Prices and OMQ.Prices.Cancel then OMQ.Prices.Cancel() end
    paintScan()
end
-- the cover over the game's own auction house window (decision 431): no clicks there while the scan reads the house
local gameVeil
function AH.GameVeil(make)
    if gameVeil or not make then return gameVeil end
    local ahf = _G.AuctionHouseFrame
    if not ahf then return nil end
    gameVeil = CreateFrame("Frame", "OneMoreQuestAuctionScanCover", ahf)
    gameVeil:SetAllPoints(ahf)
    gameVeil:SetFrameStrata("DIALOG")
    gameVeil:EnableMouse(true)
    if gameVeil.EnableMouseWheel then gameVeil:EnableMouseWheel(true) end
    local bg = gameVeil:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0.03, 0.024, 0.016, 0.85)
    gameVeil.big = fs(gameVeil, "GameFontNormalHuge", GOLD[1], GOLD[2], GOLD[3])
    gameVeil.big:SetPoint("CENTER", 0, 20); gameVeil.big:SetText("One More Quest reads the auction house")
    gameVeil.sub = fs(gameVeil, "GameFontHighlight", 0.8, 0.8, 0.85)
    gameVeil.sub:SetPoint("TOP", gameVeil.big, "BOTTOM", 0, -10)
    gameVeil.cancel = cancelButton(gameVeil)
    gameVeil.cancel:SetPoint("TOP", gameVeil.sub, "BOTTOM", 0, -14)
    gameVeil:SetScript("OnUpdate", function(self) self.sub:SetText(AH.VeilText()) end)
    gameVeil:Hide()
    return gameVeil
end

-- scan everything again (decision 290)
function AH.ScanAll()
    if not AH.open then return end
    AH.manualAt = nil                                  -- the dad asks the helper again (decision 427)
    AH.Scan()
    if OMQ.AuctionBuy and OMQ.AuctionBuy.ScanAll then OMQ.AuctionBuy.ScanAll() end
    AH.Refresh()
    AH.Pump()
end

function AH.Pump()
    AH._pump()
    paintScan()
end

-- the dad uses the game's own auction house window (decision 427): a search, a purchase or a sale of his own
-- pauses every search of the helper, the buy mode and the whole-house scan, because a search of ours in between
-- replaces his result list and makes the game drop a purchase he has just started. The pause lasts while the
-- game's window shows an item to buy or to sell, and MANUAL_PAUSE seconds after his last action there.
-- The calls of this addon go through AH.Own, so only the game's window counts.
AH.MANUAL_PAUSE, AH.OPEN_GRACE = 30, 1.5
-- Not RequestMoreBrowseResults (decision 434): the game's list asks for its next page by itself whenever a browse
-- answer of ours arrives, and that paused every search of the helper; paging never drops a purchase.
AH.HOOKED = { "SendSearchQuery", "SendSellSearchQuery", "SendBrowseQuery", "SearchForFavorites",
              "RefreshCommoditySearchResults", "RefreshItemSearchResults", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase",
              "PlaceBid", "PostCommodity", "PostItem" }
local own, hookedOn = 0, nil
-- every search counts (decision 431): a fresh offer of the buy mode is only good while no other search came after it
AH.searchSeq = 0
local function isSearch(fn)
    local A = CA()
    return A and (fn == A.SendSearchQuery or fn == A.SearchForItemKeys or fn == A.SendBrowseQuery) or false
end
function AH.CountSearch() AH.searchSeq = (AH.searchSeq or 0) + 1 end
function AH.Own(fn, ...)
    if isSearch(fn) then AH.CountSearch() end
    own = own + 1
    local ok, a, b = pcall(fn, ...)
    own = own - 1
    if not ok then error(a, 0) end
    return a, b
end
local function gameCall()
    if own > 0 or not AH.open then return end
    if now() - (AH.openedAt or 0) < AH.OPEN_GRACE then return end   -- the window's own search when it opens
    AH.CountSearch()
    AH.manualAt = now()
    paintScan()
end
-- a post in the game's own window: the item starts fresh (decision 431)
local function gamePost(loc)
    if own > 0 or not AH.open then return end
    local id = loc and C_Item and C_Item.GetItemID and select(2, pcall(C_Item.GetItemID, loc))
    if type(id) == "number" and not isSecret(id) then AH.PostedByHand(id) end
end
AH._gamePost = gamePost
function AH.HookGame()
    local A = CA()
    if not (A and hooksecurefunc) or hookedOn == A then return end
    hookedOn = A
    for _, name in ipairs(AH.HOOKED) do
        if type(A[name]) == "function" then pcall(hooksecurefunc, A, name, gameCall) end
    end
    for _, name in ipairs({ "PostItem", "PostCommodity" }) do
        if type(A[name]) == "function" then pcall(hooksecurefunc, A, name, gamePost) end
    end
end
local function gameShows()
    local f, M = _G.AuctionHouseFrame, _G.AuctionHouseFrameDisplayMode
    if not (f and M and type(f.GetDisplayMode) == "function") then return false end
    local ok, m = pcall(f.GetDisplayMode, f)
    if not ok or m == nil then return false end
    return m == M.CommoditiesBuy or m == M.ItemBuy or m == M.CommoditiesSell or m == M.ItemSell
end
function AH.Manual()
    if not AH.open then return false end
    if AH.manualAt and now() - AH.manualAt < AH.MANUAL_PAUSE then return true end
    return gameShows()
end
function AH.Quiet() AH.quietUntil = now() + AH.QUIET end
-- the next click is taken again: the buttons flash shortly (decision 293)
function AH.Ready()
    AH.readyAt = now()
    if C_Timer and C_Timer.After then C_Timer.After(AH.READY_FLASH + 0.05, function() AH.Refresh() end) end
end
function AH.Flashing() return AH.readyAt and now() - AH.readyAt < AH.READY_FLASH or false end

-- one request for many prices: the lowest price of every item key (decision 293)
local tried = {}                                         -- keys a batch already asked for (this visit)
AH._tried = tried
local function onBatch(q)
    local A = CA()
    local st = AH.speed
    if not (q.answered or q.heard) then                  -- never any answer, also not after asking again: one by one this visit
        AH.noBatch = true
        if st then st.noBatch = true end
        return
    end
    if st then st.batchAnswers = st.batchAnswers + 1 end
    local byKey, byId = {}, {}
    for _, res in ipairs(A.GetBrowseResults and A.GetBrowseResults() or {}) do
        local k = res.itemKey
        if k and res.minPrice and res.minPrice > 0 then
            byKey[keyString(k)] = res
            local old = byId[k.itemID]
            if not old or res.minPrice < old.minPrice then byId[k.itemID] = res end
        end
    end
    local B = OMQ.AuctionBuy
    -- an answer that holds none of the asked items is not ours (the game's own window asked, decision 402):
    -- nothing is taken from it, every item is asked on its own
    local empty = q.lastN == 0                       -- the last answer was empty: nobody sells them
    local ours = empty or AH.BatchHits(q)
    if st and not ours then st.foreignLeft = st.foreignLeft + 1 end
    -- fix 768: a flip missing in a filled answer has no offer of its suffix - but only when the keys of single items
    -- match at all (another single item of this batch was found by its key); else it is asked on its own
    local keysWork = empty
    if ours and not empty then
        for _, e in ipairs(q.batch) do
            if not e.commodity and e.onResult == nil and not e.kind and byKey[keyString(e.itemKey)] then keysWork = true; break end
        end
    end
    local F = OMQ.Flip
    for _, e in ipairs(q.batch) do
        tried[e.key] = true
        local res = ours and not empty and (byKey[keyString(e.itemKey)] or (e.commodity and byId[e.itemID])) or nil
        if not ours then                                -- asked on its own
        elseif e.onResult ~= nil or e.kind then         -- a stock row of the buy mode: one missing in a filled answer is asked on its own
            if (res or empty) and B and B.FromBatch then B.FromBatch(e, res)
            elseif ours and byId[e.itemID] then e.itemKey = byId[e.itemID].itemKey end   -- fix 937: with the key the game answered
        elseif e.flip and F and F.SellPrice then        -- a bought flip: its own price rule on the same-suffix offer (fix 768)
            local sp
            if res then
                sp = F.SellPrice(e, { { unit = res.minPrice, link = e.link } })
                if sp == nil then sp = res.minPrice end
            elseif keysWork then
                sp = F.SellPrice(e, {})                 -- nil: a looted green without an offer of its suffix - asked on its own
            end
            if sp ~= nil then
                prices[e.key] = { price = sp, at = now() }
                if st then st.fromBatch = st.fromBatch + 1 end
            end
        elseif res then
            prices[e.key] = { price = res.minPrice, at = now() }
            if st then st.fromBatch = st.fromBatch + 1 end
        elseif e.commodity then
            prices[e.key] = { price = false, at = now() }   -- nobody sells it
            if st then st.fromBatch = st.fromBatch + 1 end
        end                                             -- a single item not found: asked on its own
    end
    if B and B.Build then B.Build() end
end
-- does the browse answer hold one of the items a batch asked for?
function AH.BatchHits(q)
    local A = CA()
    local want = {}
    for _, e in ipairs(q.batch or {}) do want[e.itemID] = true end
    for _, res in ipairs(A.GetBrowseResults and A.GetBrowseResults() or {}) do
        if res.itemKey and want[res.itemKey.itemID] then return true end
    end
    return false
end
-- does a browse answer fit the question? a batch: one of its items; a browse for a class: one item of that class
function AH.Fits(q)
    if q.batch then return AH.BatchHits(q) end
    local f = q.query and q.query.itemClassFilters and q.query.itemClassFilters[1]
    if not (f and f.classID) then return true end
    local A = CA()
    for _, res in ipairs(A.GetBrowseResults and A.GetBrowseResults() or {}) do
        local id = res.itemKey and res.itemKey.itemID
        if id and select(6, instant(id)) == f.classID then return true end
    end
    return false
end
local function batchQuery()
    local A = CA()
    if AH.noBatch or not (A and A.SearchForItemKeys) then return nil end
    local list, keys = {}, {}
    for _, e in ipairs(entries) do
        if #list >= AH.BATCH then break end
        -- fix 768 (MadDadVibe): flips too - the browse keys carry the suffix, so the batch gives the cheapest offer of the
        -- same suffix (own auctions can not be told apart there: at worst 1c under my own piece)
        if e.state == "price" and not tried[e.key] and not e.keep then list[#list + 1] = e; keys[#keys + 1] = e.itemKey end
    end
    local B = OMQ.AuctionBuy
    if AH.view == "buy" and B and B.BatchRows then
        for _, r in ipairs(B.BatchRows()) do
            if #list >= AH.BATCH then break end
            list[#list + 1] = r; keys[#keys + 1] = r.itemKey
        end
    end
    local S = OMQ.Shopping
    if AH.view == "shop" and S then                       -- the rows of the chosen shopping list (decision 551)
        for _, r in ipairs(S.BatchRows()) do
            if #list >= AH.BATCH then break end
            list[#list + 1] = r; keys[#keys + 1] = r.itemKey
        end
    end
    if #list == 0 then return nil end
    return { browse = true, batch = list, key = "batch", onResult = onBatch, keys = keys }
end

function AH._pump()
    local A = CA()
    if not (A and A.SendSearchQuery) or not AH.open then return end
    -- the price scan of the whole house owns the result list (decision 341). Decision 604: nothing at all is sent
    -- while it runs - also no search asked again after a timeout, which replaced the scan's list; a search still
    -- waiting for its answer is asked again when the scan is over.
    if (OMQ.Prices and OMQ.Prices.Busy()) or (OMQ.Flip and OMQ.Flip.Running()) then   -- also the flip search (decisions 710, 721)
        if asking then asking.resend, askedAt = true, now() end
        return
    end
    if AH.Manual() then                                -- the dad's own window goes first (decision 427)
        if asking then asking.resend, askedAt = true, now() end   -- his answers are not ours: asked again afterwards
        return
    end
    if asking and asking.resend then
        if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
        local q = asking
        q.heard = q.heard or q.answered
        q.resend, q.answered, q.lastN, askedAt = nil, nil, nil, now()
        AH.CountSearch()
        AH.Own(function()
            if q.batch then A.SearchForItemKeys(q.keys, sorts())
            elseif q.browse then if A.SendBrowseQuery then A.SendBrowseQuery(q.query) end
            else A.SendSearchQuery(q.itemKey, sorts(), true) end
        end)
        return
    end
    if asking then
        if now() - askedAt < AH.QUERY_TIMEOUT then return end
        local q = asking
        -- no answer in time: the same question again before "not on sale" (decision 402); a batch falls back as before
        -- fix 767: a batch is asked again too (was: 40 single searches, or none ever again after one lost answer)
        local retry = (q.timeouts or 0) < AH.RETRIES
        if retry and q.browse then
            local n = #(A.GetBrowseResults and A.GetBrowseResults() or {})
            retry = not q.answered or (n > 0 and not AH.Fits(q))
        end
        if retry then
            if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
            q.timeouts, askedAt = (q.timeouts or 0) + 1, now()
            if AH.speed then AH.speed.retries = AH.speed.retries + 1 end
            AH.CountSearch()
            AH.Own(function()
                if q.batch then
                    A.SearchForItemKeys(q.keys, sorts())
                elseif q.browse then
                    if A.SendBrowseQuery then A.SendBrowseQuery(q.query) end
                else
                    A.SendSearchQuery(q.itemKey, sorts(), true)
                end
            end)
            return
        end
        gotPrice(q)                                    -- no answer: read what is there
        return
    end
    if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
    if AH.Busy() then return end                       -- a post or a purchase goes first (decision 281)
    -- a weapon or bag the dad wants to buy is searched again first, also while he clicks (decision 431)
    local cq = OMQ.AuctionBuy and OMQ.AuctionBuy.CheckQuery and OMQ.AuctionBuy.CheckQuery()
    if cq then
        asking, askedAt = cq, now()
        AH.Own(A.SendSearchQuery, cq.itemKey, sorts(), true)
        return
    end
    if now() < (AH.quietUntil or 0) then return end   -- the dad is clicking: no new search (decision 293)
    -- the dump of the whole house answers nothing here any more: every row is searched live (decision 431)
    local bq = batchQuery()
    if bq then
        asking, askedAt = bq, now()
        if AH.speed then AH.speed.batches = AH.speed.batches + 1 end
        AH.Own(A.SearchForItemKeys, bq.keys, sorts())
        return
    end
    for _, e in ipairs(entries) do
        if e.state == "price" then
            asking, askedAt = e, now()
            if AH.speed then AH.speed.singles = AH.speed.singles + 1 end
            AH.Own(A.SendSearchQuery, e.itemKey, sorts(), true)
            return
        end
    end
    -- then the buy mode's searches: stock prices, the weapon browse, the weapon offers (decision 264)
    local q = AH.view == "buy" and OMQ.AuctionBuy and OMQ.AuctionBuy.NextQuery()      -- only once the buy tab is looked at (decision 290)
    if not q and AH.view == "shop" and OMQ.Shopping then q = OMQ.Shopping.NextQuery() end   -- the Shopping tab (decision 551)
    if not q and AH.view == "upg" and OMQ.AuctionBuy then q = OMQ.AuctionBuy.NextUpgQuery() end   -- the Upgrades tab (decision 637)
    if not q and AH.view == "ffair" and OMQ.FairFlip then q = OMQ.FairFlip.NextQuery() end   -- the Faire tab (decision 966)
    if q then
        asking, askedAt = q, now()
        if q.browse then
            if A.SendBrowseQuery then AH.Own(A.SendBrowseQuery, q.query) else gotPrice(q) end
        else
            AH.Own(A.SendSearchQuery, q.itemKey, sorts(), true)
        end
    end
end
AH._KeyString = function(k) return keyString(k) end
-- fix 767: what the last visit did to price the sell list
function AH.SpeedReport()
    local s = AH.speed
    if not s then return { "auction helper speed: the auction house was not open yet" } end
    local function t(x) return x and string.format("%.1f s", x - s.at) or "not yet" end
    return {
        string.format("auction helper speed: first item to post after %s, all %s items priced after %s", t(s.firstAt), s.items or #entries, t(s.doneAt)),
        string.format("  batches %d (answered %d, %d prices from them), foreign answers %d (asked again), %d taken as foreign, timeouts asked again %d",
            s.batches, s.batchAnswers, s.fromBatch, s.foreign, s.foreignLeft, s.retries),
        string.format("  single searches %d%s", s.singles, s.noBatch and " - batches got no answer at all this visit" or ""),
    }
end
AH._Asking = function() return asking, asking and (now() - askedAt) or 0 end      -- for /omq ah bags (decision 322)

----------------------------------------------------------------------
-- Posting (from a click: the game demands one)
----------------------------------------------------------------------
local pendingConfirm = nil  -- { entry, args } when the game asks for a confirmation
local posting = nil
local fastUI = nil          -- the fast mode's part of the panel (built below)
AH._state = function() return { confirm = pendingConfirm, posting = posting } end

AH.round = { n = 0, income = 0 }      -- auctions posted since the auction house opened (decision 263)
local function counted(e)
    if e.roundCounted then return end
    e.roundCounted = true
    AH.round.n, AH.round.income = AH.round.n + 1, AH.round.income + (e.income or 0)
    AH.round.value = (AH.round.value or 0) + (e.value or 0)
    AH.round.dep = (AH.round.dep or 0) + (e.postDep or 0)          -- decision 959: the deposit it cost
end

local function uncount(e)
    if not e.roundCounted then return end
    e.roundCounted = nil
    AH.round.n, AH.round.income = math.max(0, AH.round.n - 1), math.max(0, AH.round.income - (e.income or 0))
    AH.round.value = math.max(0, (AH.round.value or 0) - (e.value or 0))
    AH.round.dep = math.max(0, (AH.round.dep or 0) - (e.postDep or 0))
end

-- decision 959 (MadDadVibe): the deposit of one auction, for the duration it is posted with
-- (a flip: the 2/8/24 h switch, anything else AH.DURATION). nil when the game does not tell.
function AH.PostDuration(e)
    if e and (e.flip or e.fair) and OMQ.Flip and OMQ.Flip.PostDuration then return OMQ.Flip.PostDuration() end   -- 966: Faire items too
    return AH.DURATION
end
function AH.Deposit(e, dur)
    local A = CA()
    if not (A and e) then return nil end
    dur = dur or AH.PostDuration(e)
    local ok, d
    if e.commodity then
        if not A.CalculateCommodityDeposit then return nil end
        ok, d = pcall(A.CalculateCommodityDeposit, e.itemID, dur, e.qty or 1)
    else
        if not (A.CalculateItemDeposit and e.loc) then return nil end
        ok, d = pcall(A.CalculateItemDeposit, e.loc, dur, 1)
    end
    if ok and type(d) == "number" and not isSecret(d) then return d end
    return nil
end
-- the posting cost of the whole fast round: still to post (at today's durations) plus what the posted ones cost
function AH.RoundDeposit(fast)
    local sum = AH.round.dep or 0
    for _, e in ipairs(fast or {}) do sum = sum + (AH.Deposit(e) or 0) end
    return sum
end

-- fast clicks (decision 281): the game wants one click per post and takes one post at a time. A click
-- while a post is still on its way is ignored (the button says "Wait..."), nothing is marked posted
-- before the game took it: the bags lose the item, or "AUCTION_HOUSE_AUCTION_CREATED" comes. Without
-- either within AH.POST_WAIT seconds the item comes back to the list. No price searches meanwhile.
AH.POST_WAIT = 4
local function itemCount(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, false) or 0 end
    if GetItemCount then return GetItemCount(id) or 0 end
    return 0
end
function AH.Busy()
    if posting and now() - posting.at < AH.POST_WAIT then return true end
    local B = OMQ.AuctionBuy
    return B and B.Busy and B.Busy() or false
end
-- the post went through: count it, the next click may come
local function postDone()
    if not posting then return end
    posting = nil
    if fastUI then fastUI.posted = (fastUI.posted or 0) + 1 end
    AH.Ready()
end
-- no sign from the game: did the bags lose it? else it comes back
-- what a posted flag sticks to over a bag scan: the commodity, or the one bag slot of a single item (fix 664)
function AH.PostedKey(e)
    if e.commodity then return e.key end
    return e.key .. "@" .. tostring(e.bag) .. ":" .. tostring(e.slot)
end
local function postCheck()
    local p = posting
    if not p then return end
    if itemCount(p.itemID) < p.before then postDone()
    elseif now() - p.at >= AH.POST_WAIT then
        posting = nil
        for _, e in ipairs(entries) do if e.key == p.key then e.posted = nil end end
        p.entry.posted = nil
        uncount(p.entry)
        if p.entry.flip and OMQ.Flip and OMQ.Flip.Unposted then OMQ.Flip.Unposted(p.itemID) end   -- decision 802
        OMQ:Print("auction helper: " .. (p.entry.name or "the item") .. " was not posted - click again")
    end
end
AH._PostCheck = postCheck
local function startPosting(e)
    e.posted = true
    if e.flip and OMQ.Flip and OMQ.Flip.Posted then OMQ.Flip.Posted(e.itemID, e.deposit, e.price, e.link) end   -- decision 728, 732: with its deposit (780: its price)
    if e.fair and OMQ.FairFlip then OMQ.FairFlip.Posted(e.itemID, e.qty, e.price) end   -- decision 966: the price for the sale mail
    counted(e)
    posting = { entry = e, key = e.key, itemID = e.itemID, before = itemCount(e.itemID), at = now() }
    if C_Timer and C_Timer.After then
        C_Timer.After(AH.POST_WAIT + 0.1, function() postCheck(); AH.Refresh(); AH.Pump() end)
    end
end

local function stillThere(e)
    local C = C_Container
    local it = C and C.GetContainerItemInfo and C.GetContainerItemInfo(e.bag, e.slot)
    return it and it.itemID == e.itemID
end

function AH.Post(e, fromSelect)
    local A = CA()
    if not (A and e and (e.state == "ok" or (fromSelect and (e.state == "flipwait" or e.state == "fairwait"))) and AH.open) then return false end   -- fix 738: by hand anyway
    AH.Quiet()
    postCheck()
    if AH.Busy() then AH.Refresh(); return false end         -- still on its way: this click is ignored (decision 281)
    if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then AH.WaitNote(); AH.Refresh(); return false end
    if pendingConfirm then                                     -- the second click confirms
        local c = pendingConfirm
        pendingConfirm = nil
        if c.entry.commodity then AH.Own(A.ConfirmPostCommodity, unpack(c.args)) else AH.Own(A.ConfirmPostItem, unpack(c.args)) end
        startPosting(c.entry)
        AH.Refresh()
        return true
    end
    if not stillThere(e) then AH.Scan(); AH.Refresh(); return false end
    local price = e.price
    if A.SupportsCopperValues and not A.SupportsCopperValues() then price = math.max(100, math.floor(price / 100) * 100) end
    local args, needs
    local dur = AH.DURATION
    if (e.flip or e.fair) and OMQ.Flip and OMQ.Flip.PostDuration then dur = OMQ.Flip.PostDuration() end   -- decision 726 (966: Faire items)
    e.deposit = nil
    if e.flip and not e.commodity and A.CalculateItemDeposit then   -- decision 732: what an unsold flip costs
        local okD, d = pcall(A.CalculateItemDeposit, e.loc, dur, 1)
        if okD and type(d) == "number" then e.deposit = d end
    end
    e.postDep = AH.Deposit(e, dur)                               -- decision 959: for the round's posting cost
    if e.commodity then
        args = { e.loc, dur, e.qty, price }
        needs = AH.Own(A.PostCommodity, unpack(args))
    else
        args = { e.loc, dur, 1, nil, price }
        needs = AH.Own(A.PostItem, e.loc, dur, 1, nil, price)
    end
    if fromSelect then db().skip[e.itemID] = nil; AH.PostedByHand(e.itemID) end   -- posted in the select mode: a fresh start
    if e.name then db().names[e.name] = e.itemID end
    if needs then
        pendingConfirm = { entry = e, args = args }            -- the game warns about the price: click again
    else
        startPosting(e)
    end
    AH.Refresh()
    return true
end

function AH.Skip(e)
    if not e then return end
    db().skip[e.itemID] = true
    if pendingConfirm and pendingConfirm.entry == e then pendingConfirm = nil end
    AH.Evaluate()
    AH.Refresh()
end

function AH.WheelNext()                                  -- fix 769: never confirms a price warning
    if pendingConfirm then return false end
    return AH.PostNext()
end
-- fix 773 (MadDadVibe): the mouse wheel down anywhere on the screen (not only over the button) posts the next item in
-- the fast mode or buys the next flip on the flip helper's Buy tab: an override binding of MOUSEWHEELDOWN on a hidden
-- button while one of the two shows. A frame that scrolls itself (a list under the mouse) still takes the wheel first.
AH.WHEEL_KEY = "MOUSEWHEELDOWN"
-- fix 812 (MadDadVibe): a key does the same while the helper shows: Space unless "Next (like the mouse wheel down)" has
-- a key under Key Bindings > AddOns > One More Quest (Bindings.xml); outside the helper the key keeps its normal use
AH.WHEEL_BINDING = "ONEMOREQUEST_WHEELNEXT"
AH.WHEEL_DEFAULT = "SPACE"
BINDING_NAME_ONEMOREQUEST_WHEELNEXT = "Auction / flip helper: next (like the mouse wheel down)"
function AH.WheelKey()
    local k = GetBindingKey and GetBindingKey(AH.WHEEL_BINDING)
    if type(k) == "string" and k ~= "" then return k end
    return AH.WHEEL_DEFAULT
end
local wheelBtn, wheelOn = nil, false
function AH.WheelTarget()
    if not (AH.open and panel and panel:IsShown()) then return nil end
    if AH.view == "fbuy" and AH.helper == "flip" then return "flip" end
    if AH.view == "sell" and AH.Mode() == "fast" then return "post" end
    return nil
end
function AH.WheelClick()
    local t = AH.WheelTarget()
    if t == "post" then return AH.WheelNext()
    elseif t == "flip" and OMQ.Flip and OMQ.Flip.BuyNext then
        local ok, err = pcall(function() OMQ.Flip.BuyNext(); if OMQ.Flip.Paint then OMQ.Flip.Paint() end end)
        if not ok then OMQ:Error("item flips", err) end
    end
end
function AH.UpdateWheel()
    local want = AH.WheelTarget() ~= nil
    if want == wheelOn then return end
    if InCombatLockdown and InCombatLockdown() then return end          -- bindings can not change in combat
    if not wheelBtn then
        wheelBtn = CreateFrame("Button", "OneMoreQuestWheelNext", UIParent)
        wheelBtn:Hide()
        wheelBtn:SetScript("OnClick", function() AH.WheelClick() end)
    end
    if want and SetOverrideBindingClick then
        SetOverrideBindingClick(wheelBtn, true, AH.WHEEL_KEY, "OneMoreQuestWheelNext")
        local key = AH.WheelKey()                                        -- fix 812
        if key ~= AH.WHEEL_KEY then SetOverrideBindingClick(wheelBtn, true, key, "OneMoreQuestWheelNext") end
        AH.wheelKeyOn = key
    elseif ClearOverrideBindings then ClearOverrideBindings(wheelBtn); AH.wheelKeyOn = nil end
    wheelOn = want
end
AH._WheelOn = function() return wheelOn end
local wheelEv = CreateFrame("Frame")                    -- the auction house closed in combat: the binding goes after it
pcall(wheelEv.RegisterEvent, wheelEv, "PLAYER_REGEN_ENABLED")
wheelEv:SetScript("OnEvent", function() pcall(AH.UpdateWheel) end)
function AH.PostNext()
    local L = AH.Lists()
    if pendingConfirm then return AH.Post(pendingConfirm.entry) end
    return AH.Post(L.fast[1], false)
end

----------------------------------------------------------------------
-- The panel next to the auction house
----------------------------------------------------------------------
local selUI, rows = nil, {}

local function qColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

function fs(parent, font, r, g, b)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    t:SetJustifyH("LEFT")
    if r then t:SetTextColor(r, g, b) end
    return t
end

local function itemTip(owner, e)
    if not (GameTooltip and e) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if GameTooltip.SetBagItem and e.bag then GameTooltip:SetBagItem(e.bag, e.slot)
    elseif e.link then GameTooltip:SetHyperlink(e.link) end
    GameTooltip:Show()
end

local function build()
    panel = CreateFrame("Frame", "OneMoreQuestAuctionHelper", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetSize(380, 300)
    panel:SetFrameStrata("HIGH")
    panel:EnableMouse(true)
    -- decision 1017: the look of the Flip Report (UI/Skin.lua): brown ground, 2 px edge, head strip with a coin and the
    -- title in the title font; only the look changed, every tab, button and click works as before
    local SK = OMQ.Skin
    SK.Window(panel, 0.97)
    SK.Strip(panel, 28)
    local coin = panel:CreateTexture(nil, "ARTWORK")
    coin:SetSize(18, 18); coin:SetPoint("TOPLEFT", 10, -6)
    coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    panel.coin = coin
    local tag = SK.Title(panel, 15)
    tag:SetPoint("TOPLEFT", 34, -7); tag:SetText("Auction Helper")
    panel.tag = tag
    panel.scan = fs(panel, "GameFontNormalSmall", 0.95, 0.62, 0.25)       -- a scan is running (decision 286)
    panel.scan:SetPoint("TOPRIGHT", -84, -10); panel.scan:SetText("Scanning - please wait..."); panel.scan:Hide()
    -- the cover while the whole house is read (decision 343)
    local veil = CreateFrame("Frame", nil, panel)
    veil:SetAllPoints()
    veil:SetFrameLevel(panel:GetFrameLevel() + 20)
    veil:EnableMouse(true)
    local vbg = veil:CreateTexture(nil, "BACKGROUND")
    vbg:SetAllPoints(); vbg:SetColorTexture(0.045, 0.036, 0.027, 0.97)
    veil.big = fs(veil, "GameFontNormalHuge", GOLD[1], GOLD[2], GOLD[3]); SK.Font(veil.big, 26, SK.TITLE_FONT)
    veil.big:SetPoint("CENTER", 0, 10); veil.big:SetText("Scan running...")
    veil.sub = fs(veil, "GameFontNormalSmall", 0.75, 0.71, 0.62)
    veil.sub:SetPoint("TOP", veil.big, "BOTTOM", 0, -10); veil.sub:SetText("reading the whole auction house")
    veil.cancel = cancelButton(veil)
    veil.cancel:SetPoint("TOP", veil.sub, "BOTTOM", 0, -14)
    veil:SetScript("OnUpdate", function(self) self.sub:SetText(AH.VeilText()) end)
    veil:Hide()
    panel.veil = veil
    -- the small Flip / Auction Helper button (fix 753: was "Scan all", decision 290) and the header, which closes
    -- the helper on a right click
    local sa = CreateFrame("Button", nil, panel)
    sa:SetSize(64, 18); sa:SetPoint("TOPRIGHT", -10, -5)
    sa:SetFrameLevel(panel:GetFrameLevel() + 5)
    sa.bg = sa:CreateTexture(nil, "BACKGROUND"); sa.bg:SetAllPoints(); sa.bg:SetColorTexture(0.23, 0.165, 0.04, 1)
    SK.Edges(sa, SK.EDGE, 1)
    sa.hl = sa:CreateTexture(nil, "HIGHLIGHT"); sa.hl:SetAllPoints(); sa.hl:SetColorTexture(1, 1, 1, 0.08)
    sa.text = sa:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); sa.text:SetPoint("CENTER"); sa.text:SetText("Flip")
    sa.text:SetTextColor(0.95, 0.82, 0.48)
    sa:SetScript("OnClick", function() AH.SwitchHelper(AH.helper == "flip" and "ah" or "flip") end)
    sa:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(AH.helper == "flip" and "Back to the auction helper" or "To the flip helper: item flips to buy, the blacklist")
            GameTooltip:Show()
        end
    end)
    sa:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    sa:Hide()
    panel.flipBtn = sa
    local head = CreateFrame("Button", nil, panel)
    head:SetSize(200, 26); head:SetPoint("TOPLEFT", 0, 0)
    head:SetFrameLevel(panel:GetFrameLevel() + 5)
    head:RegisterForClicks("RightButtonUp")
    head:SetScript("OnClick", function(_, button) if button == "RightButton" then AH.Close() end end)
    head:SetScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Right click: close until the next visit"); GameTooltip:Show() end
    end)
    head:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    panel.head = head
    -- Sell | Buy | Shopping as big tabs over a framed box (decisions 267, 551); the box holds the way of selling or
    -- buying (Fast | Select, Fill up | Single) as a segmented switch, and everything below it
    local BOX = { 0.09, 0.067, 0.04 }
    local box = CreateFrame("Frame", nil, panel)
    box:SetPoint("TOPLEFT", 10, -64); box:SetPoint("BOTTOMRIGHT", -10, 10)
    box.bg = box:CreateTexture(nil, "BACKGROUND"); box.bg:SetAllPoints(); box.bg:SetColorTexture(BOX[1], BOX[2], BOX[3], 1)
    local function line(p1, p2, w, h)
        local t = box:CreateTexture(nil, "BORDER")
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
        t:SetColorTexture(0.45, 0.37, 0.18, 1)
        return t
    end
    line("TOPLEFT", "TOPRIGHT", nil, 1); line("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    line("TOPLEFT", "BOTTOMLEFT", 1); line("TOPRIGHT", "BOTTOMRIGHT", 1)
    panel.box = box
    local function tab(label, view, x)
        local t = CreateFrame("Button", nil, panel)
        t:SetSize(AH.TAB_W, 35)                              -- 1 px over the box: the open tab merges with it
        t:SetPoint("TOPLEFT", x, -30)
        t:SetFrameLevel(box:GetFrameLevel() + 2)
        t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetAllPoints()
        t.top = t:CreateTexture(nil, "BORDER"); t.top:SetPoint("TOPLEFT"); t.top:SetPoint("TOPRIGHT"); t.top:SetHeight(3)
        t.top:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t.text:SetPoint("CENTER", 0, 1); t.text:SetText(label)
        t.hl = t:CreateTexture(nil, "HIGHLIGHT"); t.hl:SetAllPoints(); t.hl:SetColorTexture(1, 1, 1, 0.05)
        t:SetScript("OnClick", function() AH.SetView(view) end)
        t.view = view
        return t
    end
    -- four tabs (decision 637): Sell | Buy | Upgrades | Shopping
    panel.sellBtn = tab("Sell", "sell", 10)
    panel.buyBtn = tab("Buy", "buy", 10 + AH.TAB_W)
    panel.upgBtn = tab("Upgrades", "upg", 10 + 2 * AH.TAB_W)    -- gear, weapons and bags (decision 637)
    panel.shopBtn = tab("Shopping", "shop", 10 + 3 * AH.TAB_W)  -- the shopping lists (decision 551)
    panel.repBtn = tab("Rep", "rep", 10 + 4 * AH.TAB_W)     -- the trading company reputation, optional (decision 722)
    panel.sellBtn.mode, panel.buyBtn.mode, panel.upgBtn.mode, panel.shopBtn.mode = "sell", "buy", "upg", "shop"
    panel.repBtn.mode = "rep"
    -- the flip helper's tabs (fix 753): Sell (the same as the auction helper's) | Buy | Blacklist
    panel.fbuyBtn = tab("Buy", "fbuy", 10 + AH.TAB_W)
    panel.fblackBtn = tab("Blacklist", "fblack", 10 + 2 * AH.TAB_W)
    panel.fstatsBtn = tab("Stats", "fstats", 10 + 3 * AH.TAB_W)     -- fix 754
    panel.fbuyBtn.mode, panel.fblackBtn.mode, panel.fstatsBtn.mode = "fbuy", "fblack", "fstats"
    panel.fbuyBtn:Hide(); panel.fblackBtn:Hide(); panel.fstatsBtn:Hide()
    panel.ffairBtn = tab(OMQ.FairFlip and OMQ.FairFlip.Label() or "Faire", "ffair", 10 + 4 * AH.TAB_W)   -- decision 966
    panel.ffairBtn.mode = "ffair"
    panel.ffairBtn:Hide()
    panel.BOX = BOX
    local function segment(label, mode, x, onClick)
        local b = CreateFrame("Button", nil, panel)
        b:SetSize(100, 26)
        b:SetPoint("TOPLEFT", x, -76)
        b:SetFrameLevel(box:GetFrameLevel() + 8)                -- above the tab contents: the whole button takes clicks (fix 640)
        b.edge = b:CreateTexture(nil, "BACKGROUND"); b.edge:SetPoint("TOPLEFT", -1, 1); b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
        b.edge:SetColorTexture(0.45, 0.37, 0.18, 1)
        b.bg = b:CreateTexture(nil, "BORDER"); b.bg:SetAllPoints()
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); b.text:SetPoint("CENTER"); b.text:SetText(label)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.06)
        b:SetScript("OnClick", onClick)
        b.mode = mode
        return b
    end
    panel.fastBtn = segment("Fast", "fast", 22, function() AH.SetMode("fast") end)
    panel.selBtn = segment("Select", "select", 123, function() AH.SetMode("select") end)
    panel.fillBtn = segment("Fill up", "fill", 22, function() OMQ.AuctionBuy.SetMode("fill") end)
    panel.oneBtn = segment("Single", "single", 123, function() OMQ.AuctionBuy.SetMode("single") end)
    panel.Segment = segment                            -- the gold limit buttons of the Upgrades tab (decision 637)
    panel.modeHint = fs(box, "GameFontHighlightSmall", 0.73, 0.68, 0.59)
    panel.modeHint:SetPoint("LEFT", panel.selBtn, "RIGHT", 12, 0); panel.modeHint:SetWidth(130)
    -- decision 845 (MadDadVibe): the flip helper's Sell tab has its own 2 h | 8 h | 24 h switch in place of the hint;
    -- it writes the game's own choice (cvar auctionHouseDurationDropdown), so both switches always say the same
    panel.durBtns = {}
    for i, label in ipairs({ "2 h", "8 h", "24 h" }) do
        local b = segment(label, i, 232 + (i - 1) * 43, function() AH.SetFlipDuration(i) end)
        b:SetSize(42, 26)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Flip auction length")
            GameTooltip:AddLine("Flips are posted for this many hours (the same as the game's own duration switch).", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b:Hide()
        panel.durBtns[i] = b
    end

    -- fast mode
    fastUI = CreateFrame("Frame", nil, panel)
    fastUI:SetPoint("TOPLEFT", 0, -AH.HEAD); fastUI:SetPoint("BOTTOMRIGHT")
    fastUI:SetFrameLevel(box:GetFrameLevel() + 2)
    fastUI.lead = fs(fastUI, "GameFontHighlight", 0.8, 0.76, 0.66); fastUI.lead:SetPoint("TOPLEFT", 16, -4)
    fastUI.profit = fs(fastUI, "GameFontNormalHuge", 1, 0.82, 0); fastUI.profit:SetPoint("TOPLEFT", 16, -22)
    SK.Font(fastUI.profit, 28, SK.TITLE_FONT)
    fastUI.clicks = fs(fastUI, "GameFontHighlight"); fastUI.clicks:SetPoint("TOPLEFT", 16, -56)
    -- decision 959 (MadDadVibe): next to the total value, what posting all of them costs (follows the 2/8/24 h switch)
    fastUI.costLead = fs(fastUI, "GameFontHighlight", 0.8, 0.76, 0.66); fastUI.costLead:SetPoint("TOPRIGHT", -16, -4)
    fastUI.costLead:SetJustifyH("RIGHT")
    fastUI.cost = fs(fastUI, "GameFontNormalLarge", 1, 0.45, 0.4); fastUI.cost:SetPoint("TOPRIGHT", -16, -24)
    OMQ.Skin.Font(fastUI.cost, 17, OMQ.Skin.TITLE_FONT)
    fastUI.cost:SetJustifyH("RIGHT")
    fastUI.barBg = fastUI:CreateTexture(nil, "ARTWORK"); fastUI.barBg:SetPoint("TOPLEFT", 16, -78)
    fastUI.barBg:SetSize(348, 5); fastUI.barBg:SetColorTexture(0.23, 0.2, 0.14, 1)
    fastUI.bar = fastUI:CreateTexture(nil, "OVERLAY"); fastUI.bar:SetPoint("TOPLEFT", fastUI.barBg, "TOPLEFT")
    fastUI.bar:SetSize(1, 5); fastUI.bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local post = CreateFrame("Button", "OneMoreQuestAuctionPost", fastUI)
    post:SetSize(348, 58); post:SetPoint("TOPLEFT", 16, -92)
    post:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    post.bg = post:CreateTexture(nil, "BACKGROUND"); post.bg:SetAllPoints(); post.bg:SetColorTexture(0.165, 0.141, 0.086, 1)
    post.edge = post:CreateTexture(nil, "BORDER"); post.edge:SetPoint("TOPLEFT", -1, 1); post.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    post.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
    post.bg:SetDrawLayer("BACKGROUND", 1); post.edge:SetDrawLayer("BACKGROUND", 0)
    post.flash = post:CreateTexture(nil, "ARTWORK"); post.flash:SetAllPoints(); post.flash:SetColorTexture(0.25, 0.85, 0.35, 0.3); post.flash:Hide()
    post.icon = post:CreateTexture(nil, "ARTWORK"); post.icon:SetSize(38, 38); post.icon:SetPoint("LEFT", 10, 0)
    post.count = fs(post, "NumberFontNormal"); post.count:SetPoint("BOTTOMRIGHT", post.icon, "BOTTOMRIGHT", -1, 1)
    post.title = fs(post, "GameFontNormalLarge", 0.95, 0.82, 0.48); post.title:SetPoint("TOPLEFT", post.icon, "TOPRIGHT", 10, -1)
    post.name = fs(post, "GameFontHighlightSmall"); post.name:SetPoint("BOTTOMLEFT", post.icon, "BOTTOMRIGHT", 10, 2)
    post.name:SetWidth(210); if post.name.SetWordWrap then post.name:SetWordWrap(false) end
    -- right side: the price of one piece and of the whole stack (decision 268)
    post.gain = fs(post, "GameFontHighlightSmall", 0.8, 0.76, 0.66); post.gain:SetPoint("TOPRIGHT", -10, -12); post.gain:SetJustifyH("RIGHT")
    post.stack = fs(post, "GameFontNormal", 0.95, 0.82, 0.48); post.stack:SetPoint("BOTTOMRIGHT", -10, 11); post.stack:SetJustifyH("RIGHT")
    post:SetScript("OnClick", function(_, button)
        if button == "RightButton" then AH.Skip(AH.Lists().fast[1]) else AH.PostNext() end
    end)
    -- fix 769 (MadDadVibe): the mouse wheel down over the button posts the next item too - one wheel step per post,
    -- a step while the last post is on its way does nothing; a price warning still needs a real click
    if post.EnableMouseWheel then post:EnableMouseWheel(true) end
    post:SetScript("OnMouseWheel", function(_, d) if d and d < 0 then AH.WheelNext() end end)
    post:SetScript("OnEnter", function(self) itemTip(self, AH.Lists().fast[1]) end)
    post:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    fastUI.post = post
    fastUI.hint = fs(fastUI, "GameFontDisableSmall"); fastUI.hint:SetPoint("TOPLEFT", 16, -158); fastUI.hint:SetWidth(348)
    fastUI.hint:SetText("|cfff2d27aMouse wheel down anywhere: post next|r - right click: skip")
    fastUI.total = fs(fastUI, "GameFontHighlightSmall", 0.8, 0.76, 0.66); fastUI.total:SetWidth(348)
    fastUI.done = fs(fastUI, "GameFontNormalLarge", 0.95, 0.82, 0.48); fastUI.done:SetPoint("TOPLEFT", 16, -8); fastUI.done:SetWidth(348)
    OMQ.Skin.Font(fastUI.done, 16, OMQ.Skin.TITLE_FONT)

    -- select mode
    selUI = CreateFrame("Frame", nil, panel)
    selUI:SetPoint("TOPLEFT", 0, -AH.HEAD); selUI:SetPoint("BOTTOMRIGHT")
    selUI:SetFrameLevel(box:GetFrameLevel() + 2)
    selUI.head = fs(selUI, "GameFontHighlight", 0.8, 0.76, 0.66); selUI.head:SetPoint("TOPLEFT", 16, -4)
    selUI.offset = 0
    selUI:EnableMouseWheel(true)
    selUI:SetScript("OnMouseWheel", function(_, d)
        local n = #AH.Lists().select
        selUI.offset = math.max(0, math.min(math.max(0, n - AH.ROWS), selUI.offset - d))
        AH.Refresh()
    end)
    for i = 1, AH.ROWS do
        local r = CreateFrame("Button", nil, selUI)
        r:SetSize(348, 40); r:SetPoint("TOPLEFT", 16, -24 - (i - 1) * 42)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(32, 32); r.icon:SetPoint("LEFT", 4, 0)
        r.count = fs(r, "NumberFontNormalSmall"); r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", -1, 1)
        r.name = fs(r, "GameFontHighlight"); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1); r.name:SetWidth(220)
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.prices = fs(r, "GameFontDisableSmall"); r.prices:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 1)
        r.prices:SetWidth(240); if r.prices.SetWordWrap then r.prices:SetWordWrap(false) end
        r.right = fs(r, "GameFontNormal"); r.right:SetPoint("RIGHT", -6, 0); r.right:SetJustifyH("RIGHT")
        r:SetScript("OnClick", function(self, button)
            if not self.entry then return end
            if self.entry.mark then                          -- decision 781: a green that is no flip yet
                if button ~= "RightButton" then AH.MarkFlip(self.entry) end
                return
            end
            if button == "RightButton" then AH.Skip(self.entry) else AH.Post(self.entry, true) end
        end)
        r:SetScript("OnEnter", function(self) itemTip(self, self.entry) end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        rows[i] = r
    end
    selUI.foot = fs(selUI, "GameFontDisableSmall"); selUI.foot:SetWidth(348)

    -- the bottom line of both modes: what stays in the bags
    panel.out = fs(box, "GameFontDisableSmall"); panel.out:SetWidth(348)
    panel:Hide()
end
AH._Panel = function() return panel end
AH._Rows = function() return rows end
AH._Fast = function() return fastUI end

local function outText(L)
    if #L.out == 0 then return "" end
    local names = {}
    for i = 1, math.min(3, #L.out) do
        local e = L.out[i]
        local low = e.lowGain and "under 3s more" or string.format("under +%d%%", math.floor(((e.margin or AH.MARGIN) - 1) * 100 + 0.5))
        local why = ({ low = low, noprice = "no price yet", upgrade = "upgrade for you", disenchant = "worth more disenchanted", needed = "a dad needs it", flipwait = "flip waits for +20%", fair = AH.FairWaitText(), fairwait = "Faire: under its target", flipdone = "flip done: vendor or disenchant" })[e.state] or e.state
        if e.flip and (e.state == "low" or e.state == "noprice") then   -- decision 780: a flip's own reason with its numbers
            local _, t = AH.FlipVerdictText(e)
            if t then why = (t:gsub("^not posted: ", "flip: ")) end
        end
        names[#names + 1] = e.name .. " (" .. why .. ")"
    end
    local more = #L.out > 3 and (" and " .. (#L.out - 3) .. " more") or ""
    return #L.out .. (#L.out == 1 and " item stays" or " items stay") .. " in your bags: " .. table.concat(names, ", ") .. more
end

-- the open tab has the colour of the box and gold letters; the other one is dark with light grey letters
local function paintTab(t, on)
    local B = panel.BOX
    if on then t.bg:SetColorTexture(B[1], B[2], B[3], 1) else t.bg:SetColorTexture(0.045, 0.036, 0.024, 1) end
    t.top:SetShown(on)
    if on then t.text:SetTextColor(0.98, 0.84, 0.45) else t.text:SetTextColor(0.66, 0.62, 0.54) end
end
-- the chosen segment: gold with black letters; the other one: dark grey with white letters
local function paint(b, on)
    if on then b.bg:SetColorTexture(0.23, 0.165, 0.04, 1) else b.bg:SetColorTexture(0.13, 0.1, 0.06, 1) end
    if b.edge then if on then b.edge:SetColorTexture(0.84, 0.66, 0.2, 1) else b.edge:SetColorTexture(0.45, 0.37, 0.18, 1) end end   -- decision 1017
    if on then b.text:SetTextColor(1, 0.82, 0) else b.text:SetTextColor(0.91, 0.85, 0.69) end
end
AH.MODE_HINT = { fast = "one button, item after item", select = "pick item by item",
                 fill = "a click fills up to the target", single = "a click buys one piece" }

-- four tabs of 90, or five of 72 with the optional Rep tab (decision 722)
function AH.LayoutTabs(repOn)
    if not panel then return end
    local flip = AH.helper == "flip"
    local tabs = flip and { panel.sellBtn, panel.fbuyBtn, panel.fblackBtn, panel.fstatsBtn, panel.ffairBtn } or { panel.sellBtn, panel.buyBtn, panel.upgBtn, panel.shopBtn }
    if repOn and not flip then tabs[5] = panel.repBtn end
    local function shown(t, on) if on then t:Show() else t:Hide() end end
    for _, t in ipairs({ panel.buyBtn, panel.upgBtn, panel.shopBtn }) do shown(t, not flip) end
    shown(panel.fbuyBtn, flip); shown(panel.fblackBtn, flip); shown(panel.fstatsBtn, flip); shown(panel.ffairBtn, flip)
    local w = math.floor(AH.TAB_W * 4 / #tabs)
    for i, t in ipairs(tabs) do
        t:SetWidth(w); t:ClearAllPoints(); t:SetPoint("TOPLEFT", 10 + (i - 1) * w, -30)
        t.text:SetFontObject((repOn or #tabs > 4) and "GameFontNormalSmall" or "GameFontNormal")
    end
    if repOn and not flip then panel.repBtn:Show() else panel.repBtn:Hide() end
end

-- fix 753 (MadDadVibe): the auction helper or the flip helper; the auction house opens with the one it was closed
-- with (per character). The flip helper only when it is switched on for this character (options, Interface).
AH.helper = "ah"
AH.FLIP_VIEWS = { sell = true, fbuy = true, fblack = true, fstats = true, ffair = true }
local function flipOn() return OMQ.Flip and OMQ.Flip.Enabled and OMQ.Flip.Enabled() or false end
function AH.SwitchHelper(which, keepView)
    which = (which == "flip" and flipOn()) and "flip" or "ah"
    if which == "ah" and OMQ.Flip and OMQ.Flip.loop and OMQ.Flip.StopLoop then OMQ.Flip.StopLoop() end   -- fix 798: back to the auction helper ends the search loop
    AH.helper = which
    if OMQ.Flip and OMQ.Flip.SaveHelper then OMQ.Flip.SaveHelper(which) end
    if not keepView then AH.view = "sell" end
    AH.Refresh()
    AH.Pump()
end
function AH.FlipChanged()                                -- the option was switched
    if not flipOn() and AH.helper == "flip" then AH.helper = "ah"; AH.view = "sell" end
    AH.Refresh()
end
local function paintFlipButton()
    local b = panel.flipBtn
    local on = flipOn()
    if on then b:Show() else b:Hide() end
    local flip = AH.helper == "flip"
    b.text:SetText(flip and "Auction Helper" or "Flip")
    local w = flip and 96 or 64
    b:SetWidth(w)
    panel.tag:SetText(flip and "Flip Helper" or "Auction Helper")
    panel.scan:ClearAllPoints()
    panel.scan:SetPoint("TOPRIGHT", on and -(w + 20) or -12, -14)
end

function AH.SetView(v, auto)
    local rep = v == "rep" and OMQ.TradeRep and OMQ.TradeRep.Enabled()
    if (v == "fbuy" or v == "fblack" or v == "fstats" or v == "ffair") and flipOn() then          -- fix 753: a tab of the flip helper
        if AH.helper ~= "flip" then AH.helper = "flip"; if OMQ.Flip.SaveHelper then OMQ.Flip.SaveHelper("flip") end end
        AH.view = v
        if not auto then AH.manualView = true end
        if v == "ffair" and OMQ.FairFlip then OMQ.FairFlip.Open() end   -- decision 966: fresh prices
        AH.Refresh()
        AH.Pump()
        return
    end
    if AH.helper == "flip" and (v == "buy" or v == "shop" or v == "upg" or rep) then   -- a tab of the auction helper
        AH.helper = "ah"
        if OMQ.Flip and OMQ.Flip.SaveHelper then OMQ.Flip.SaveHelper("ah") end
    end
    AH.view = (v == "buy" or v == "shop" or v == "upg" or rep) and v or "sell"
    if AH.view == "upg" and OMQ.AuctionBuy and OMQ.AuctionBuy.OpenUpgrades then OMQ.AuctionBuy.OpenUpgrades() end
    if not auto then AH.manualView = true end
    AH.Refresh()
    AH.Pump()
end

-- decision 845: the flip length switch of the Sell tab sets the game's own choice; the Refresh comes with CVAR_UPDATE
function AH.SetFlipDuration(i)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if set then pcall(set, "auctionHouseDurationDropdown", tostring(i)) end
    AH.Refresh()
end
function AH.Refresh()
    AH.UpdateWheel()                                    -- fix 773
    if not panel or not panel:IsShown() then return end
    paintScan()
    local L = AH.Lists()
    -- the helper stays on Sell until the dad opens Buy himself (decision 431; before: on to buying when nothing was left)
    local T = OMQ.TradeRep
    local repOn = T and T.Enabled() or false
    if AH.view == "rep" and not repOn then AH.view = "sell" end
    if AH.helper == "flip" and not flipOn() then AH.helper = "ah" end   -- fix 753
    if AH.helper == "flip" and not AH.FLIP_VIEWS[AH.view] then AH.view = "sell" end
    if AH.helper ~= "flip" and (AH.view == "fbuy" or AH.view == "fblack" or AH.view == "fstats" or AH.view == "ffair") then AH.view = "sell" end
    paintFlipButton()
    AH.LayoutTabs(repOn)
    local buy, shop, upg, rep = AH.view == "buy", AH.view == "shop", AH.view == "upg", AH.view == "rep"
    local fbuy, fblack, fstats = AH.view == "fbuy", AH.view == "fblack", AH.view == "fstats"
    local ffair = AH.view == "ffair"
    local FF = OMQ.FairFlip
    local S, U = OMQ.Shopping, OMQ.AuctionUpgrades
    local FL = OMQ.Flip
    paintTab(panel.sellBtn, not buy and not shop and not upg and not rep and not fbuy and not fblack and not fstats and not ffair); paintTab(panel.buyBtn, buy)
    paintTab(panel.upgBtn, upg); paintTab(panel.shopBtn, shop); paintTab(panel.repBtn, rep)
    paintTab(panel.fbuyBtn, fbuy); paintTab(panel.fblackBtn, fblack); paintTab(panel.fstatsBtn, fstats); paintTab(panel.ffairBtn, ffair)
    if not fbuy and FL and FL.Hide then FL.Hide() end
    if not fblack and FL and FL.HideBlack then FL.HideBlack() end
    if not fstats and FL and FL.HideStats then FL.HideStats() end
    if not ffair and FF then FF.Hide() end
    if fbuy or fblack or fstats or ffair then                             -- the flip helper's Buy and Blacklist tabs (fix 753)
        for _, b in ipairs({ panel.fastBtn, panel.selBtn, panel.fillBtn, panel.oneBtn }) do b:Hide() end
        for _, b in ipairs(panel.durBtns) do b:Hide() end
        panel.modeHint:Hide()
        if S then S.Hide() end
        if U then U.Hide() end
        if T then T.Hide() end
        if OMQ.AuctionBuy then OMQ.AuctionBuy.Hide() end
        fastUI:Hide(); selUI:Hide(); panel.out:SetText("")
        local h = (ffair and FF.Render(panel, AH.HEAD)) or (fbuy and FL.Render(panel, AH.HEAD)) or (fblack and FL.RenderBlack(panel, AH.HEAD)) or FL.RenderStats(panel, AH.HEAD)
        panel:SetHeight(AH.HEAD + h + 16)
        return
    end
    local nLists = S and S.Count() or 0
    panel.shopBtn.text:SetText(nLists > 0 and string.format("Shopping |cff66d17a(%d)|r", nLists) or "Shopping")
    for _, b in ipairs({ panel.fastBtn, panel.selBtn }) do b:SetShown(not buy and not shop and not upg and not rep) end
    for _, b in ipairs({ panel.fillBtn, panel.oneBtn }) do b:SetShown(buy) end
    local flipSell = AH.helper == "flip" and not buy and not shop and not upg and not rep   -- decision 845
    local cur = flipSell and OMQ.Flip and OMQ.Flip.SwitchIndex and OMQ.Flip.SwitchIndex() or 0
    for _, b in ipairs(panel.durBtns) do if flipSell then b:Show() else b:Hide() end; paint(b, b.mode == cur) end
    if not shop and not upg and not rep and not flipSell then panel.modeHint:Show() else panel.modeHint:Hide() end
    if not shop and S then S.Hide() end
    if not upg and U then U.Hide() end
    if not rep and T then T.Hide() end
    if rep then                                        -- the trading company reputation (decision 722)
        if OMQ.AuctionBuy then OMQ.AuctionBuy.Hide() end
        fastUI:Hide(); selUI:Hide(); panel.out:SetText("")
        local h = T.Render(panel, AH.HEAD)
        panel:SetHeight(AH.HEAD + h + 16)
        return
    end
    if upg and U then                                  -- the Upgrades tab (decision 637)
        if OMQ.AuctionBuy then OMQ.AuctionBuy.Hide() end
        fastUI:Hide(); selUI:Hide(); panel.out:SetText("")
        local h = U.Render(panel, AH.HEAD)
        panel:SetHeight(AH.HEAD + h + 16)
        return
    end
    if shop then                                       -- the shopping lists (decision 551)
        if OMQ.AuctionBuy then OMQ.AuctionBuy.Hide() end
        fastUI:Hide(); selUI:Hide(); panel.out:SetText("")
        local h = S.Render(panel, AH.HEAD)
        panel:SetHeight(AH.HEAD + h + 16)
        return
    end
    if buy then
        local bm = OMQ.AuctionBuy.Mode()
        paint(panel.fillBtn, bm == "fill"); paint(panel.oneBtn, bm == "single")
        panel.modeHint:SetText(AH.MODE_HINT[bm] or "")
        fastUI:Hide(); selUI:Hide(); panel.out:SetText("")
        local h = OMQ.AuctionBuy.Render(panel, AH.HEAD)
        panel:SetHeight(AH.HEAD + h + 16)
        return
    end
    if OMQ.AuctionBuy then OMQ.AuctionBuy.Hide() end
    local mode = AH.Mode()
    for _, b in ipairs({ panel.fastBtn, panel.selBtn }) do paint(b, b.mode == mode) end
    panel.modeHint:SetText(AH.MODE_HINT[mode] or "")
    fastUI:SetShown(mode == "fast")
    selUI:SetShown(mode == "select")
    local h
    if mode == "fast" then
        local f = fastUI
        local next_ = pendingConfirm and pendingConfirm.entry or L.fast[1]
        local working = next_ ~= nil
        for _, w in ipairs({ f.lead, f.profit, f.clicks, f.barBg, f.bar, f.post, f.hint, f.costLead, f.cost }) do w:SetShown(working) end
        f.total:SetText("")                                  -- the total is on top now (decision 268)
        f.done:SetShown(not working)
        if working then
            f.lead:SetText(string.format("Total value for all %d auction%s", L.roundCount, L.roundCount == 1 and "" or "s"))
            f.profit:SetText(money(L.roundValue))
            f.costLead:SetText("Total cost of posting")                -- decision 959
            f.cost:SetText(money(AH.RoundDeposit(L.fast)))
            f.clicks:SetText(string.format("|cfff2d27a%d click%s|r and you are done", #L.fast, #L.fast == 1 and "" or "s"))
            f.posted = f.posted or 0
            local all = #L.fast + (f.posted or 0)
            f.bar:SetWidth(math.max(1, 348 * (f.posted or 0) / math.max(1, all)))
            f.post.icon:SetTexture(next_.icon)
            f.post.count:SetText((next_.qty or 1) > 1 and next_.qty or "")
            local busy = AH.Busy()
            f.post.flash:SetShown(not busy and AH.Flashing())
            f.post.title:SetText((busy and "Wait...") or (pendingConfirm and "Confirm post - price warning")
                or string.format("Post (%d/%d)", (f.posted or 0) + 1, all))
            f.post.name:SetText(next_.name); f.post.name:SetTextColor(qColor(next_.quality))
            local unit = next_.price or 0
            local qty = next_.commodity and (next_.qty or 1) or 1
            f.post.gain:SetText(qty > 1 and (money(unit) .. " each") or "")
            if next_.flip and OMQ.Flip and OMQ.Flip.PostHours then          -- a bought flip (decision 726; 842: the game's switch)
                f.post.gain:SetText(string.format("|cff66ccfflip|r - %d hours", OMQ.Flip.PostHours()))
            end
            f.post.stack:SetText(money(unit * qty))
            h = AH.HEAD + 176
            f.total:ClearAllPoints(); f.total:SetPoint("TOPLEFT", 16, -176)
        else
            local text
            if L.pending > 0 then text = string.format("Checking prices... %d of %d", L.count - L.pending, L.count)
            elseif (f.posted or 0) > 0 then text = "All posted!|n|cffe5e3dc" .. f.posted .. " auctions for 8 hours.|r"
            else text = "Nothing to post today|n|cffc9ccd5Nothing in your bags brings enough more here than at the vendor.|r" end
            local skipped = 0
            for _, e in ipairs(L.select) do if e.skipped then skipped = skipped + 1 end end
            if skipped > 0 and L.pending == 0 then text = text .. "|n|cff9aa0aa" .. skipped .. " skipped - in the select mode.|r" end
            f.done:SetText(text)
            h = AH.HEAD + 30 + (tonumber((f.done:GetStringHeight())) or 40)
            f.total:ClearAllPoints(); f.total:SetPoint("TOPLEFT", 16, -(h - AH.HEAD + 2))
            h = h + 20
        end
    else
        local list = L.select
        selUI.offset = math.min(selUI.offset, math.max(0, #list - AH.ROWS))
        local open = 0
        for _, e in ipairs(list) do if not e.skipped and not e.mark and e.state ~= "flipwait" then open = open + 1 end end
        selUI.head:SetText(L.pending > 0 and string.format("Checking prices... %d of %d", L.count - L.pending, L.count)
            or string.format("%d to post - left click: post, right click: skip", open))
        local shown = 0
        for i, r in ipairs(rows) do
            local e = list[i + selUI.offset]
            r.entry = e
            r:SetShown(e ~= nil)
            if e then
                shown = i
                local first = (pendingConfirm and pendingConfirm.entry == e) or (not pendingConfirm and i + selUI.offset == 1 and not e.skipped and not e.mark)
                if e.mark then                                   -- decision 781: a green that is no flip yet, greenish
                    r.bg:SetColorTexture(0.08, 0.14, 0.09, 0.9)
                elseif e.useful then                                 -- my own consumable: a blue row (decision 282)
                    r.bg:SetColorTexture(0.07, 0.15, 0.22, e.skipped and 0.6 or 1)
                else
                    r.bg:SetColorTexture(first and 0.165 or 0.11, first and 0.141 or 0.083, first and 0.086 or 0.05, e.skipped and 0.6 or 1)
                end
                r.icon:SetTexture(e.icon); r.icon:SetDesaturated(e.skipped and true or false)
                r.count:SetText((e.qty or 1) > 1 and e.qty or "")
                r.name:SetText(e.name); r.name:SetTextColor(qColor(e.quality))
                -- what the buyer pays: one piece and the whole auction (decision 270)
                local qty = e.commodity and (e.qty or 1) or 1
                local each = qty > 1 and (money(e.price or 0) .. " each") or ""
                -- a consumable I use: which of the two ways this row is (decision 274)
                if e.keep then each = "|cff7fc8ffyour consumable|r - |cff9fdc8akeep " .. e.keep .. "|r" .. (each ~= "" and (" - " .. each) or "")
                elseif e.useful then each = "|cff7fc8ffyour consumable|r - |cffff9a6asell all|r" .. (each ~= "" and (" - " .. each) or "") end
                if e.state == "flipwait" then each = AH.FlipWhy(e) end   -- fix 738: why the flip rules hold it back
                if e.state == "fairwait" then each = "|cff9d9d9dFaire: " .. money(e.price or 0) .. " is under the target " .. money(e.fairTarget or 0) .. " - click posts anyway|r" end   -- decision 966
                if e.flip and e.skipped then each = "|cff9d9d9d" .. (select(2, AH.FlipVerdictText(e)) or "skipped") .. "|r" end   -- decision 780
                if e.mark then each = "|cff9fdc8ano flip yet - left click: make it a flip|r" end   -- decision 781
                r.prices:SetText(each)
                if e.mark then r.right:SetText("To flip"); r.right:SetTextColor(0.62, 0.86, 0.54)
                elseif pendingConfirm and pendingConfirm.entry == e then r.right:SetText("Click: confirm"); r.right:SetTextColor(0.95, 0.82, 0.48)
                elseif e.state == "flipwait" then r.right:SetText("Flip waits"); r.right:SetTextColor(0.54, 0.56, 0.61)
                elseif e.state == "fairwait" then r.right:SetText("Faire waits"); r.right:SetTextColor(0.54, 0.56, 0.61)
                elseif e.skipped then r.right:SetText(db().skip[e.itemID] == "unsold" and "Unsold" or "Skipped"); r.right:SetTextColor(0.54, 0.56, 0.61)
                else r.right:SetText(money((e.price or 0) * (e.commodity and (e.qty or 1) or 1))); r.right:SetTextColor(0.95, 0.82, 0.48) end
            end
        end
        selUI.foot:ClearAllPoints()
        selUI.foot:SetPoint("TOPLEFT", 16, -28 - shown * 42)
        local more = #list > AH.ROWS and string.format("Mouse wheel: %d more", #list - AH.ROWS) or ""
        selUI.foot:SetText(more)
        h = AH.HEAD + 34 + shown * 42 + (more ~= "" and 16 or 0)
    end
    local out = outText(L)
    panel.out:ClearAllPoints()
    panel.out:SetPoint("TOPLEFT", 16, -(h + 4))
    panel.out:SetText(out)
    local oh = out ~= "" and ((panel.out:GetStringHeight() or 24) + 12) or 0
    panel:SetHeight(h + oh + 20)
end

----------------------------------------------------------------------
-- Unsold: off the fast list (decision 261; since decision 431 already after the first unsold auction)
-- The game mails every result: "Auction expired: <item>" (it comes back) or "Auction successful:
-- <item>". Each mail counts once; a sale starts the count again. At 2 the item is skipped like a
-- right click ("Unsold" in the select mode), until it is posted there again - in the select mode or in the
-- game's own window (decision 431).
----------------------------------------------------------------------
AH.UNSOLD_LIMIT = 1        -- once unsold is enough (decision 431; was 2, decision 261)
local function subjectPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%%d%%%$s", "(.+)"):gsub("%%%%s", "(.+)")
    return "^" .. p .. "$"
end
function AH.Earned()
    local d = db()
    d.earned = d.earned or {}
    local guid = UnitGUID and UnitGUID("player") or "?"
    d.earned[guid] = d.earned[guid] or { copper = 0, sales = 0 }
    return d.earned[guid]
end
function AH.EarnedText()
    local e = AH.Earned()
    if e.sales == 0 then return "Total won so far: nothing sold yet" end
    return string.format("Total won so far: |cfff2d27a%s|r from %d sale%s", money(e.copper), e.sales, e.sales == 1 and "" or "s")
end

-- an item posted by hand (the select mode or the game's own window) starts fresh (decision 431)
function AH.PostedByHand(itemID)
    if not itemID then return end
    local d = db()
    d.fails[itemID] = nil
    if d.skip[itemID] == "unsold" then d.skip[itemID] = nil end
end
-- counters of the old rule (2 in a row): an item that came back once is "unsold" now (decision 431)
function AH.MigrateUnsold()
    local d = db()
    for id, n in pairs(d.fails) do
        if n >= AH.UNSOLD_LIMIT and not d.skip[id] then d.skip[id] = "unsold" end
    end
end
-- decision 966: why a Faire item stays in the bags outside the Faire week
function AH.FairWaitText()
    local FF = OMQ.FairFlip
    return FF and ("Faire: waits for " .. FF.DayText((FF.Window()))) or "Faire"
end
function AH.Result(itemID, sold, got, name, at, qty)
    if not itemID then return end
    local d = db()
    if OMQ.FairFlip and OMQ.FairFlip.Result(itemID, sold, got, name, at, qty) then return end   -- decision 966: its own data
    -- a flip (decision 728): counted in its history; one that came back fewer than 5 times is posted again
    if OMQ.Flip and OMQ.Flip.Result and OMQ.Flip.Result(itemID, sold, got, name, at) then return end
    if sold then d.fails[itemID] = nil; return end
    d.fails[itemID] = (d.fails[itemID] or 0) + 1
    if d.fails[itemID] >= AH.UNSOLD_LIMIT and not d.skip[itemID] then d.skip[itemID] = "unsold" end
end
function AH.ScanMail()
    if not (GetInboxNumItems and GetInboxHeaderInfo) then return end
    local d = db()
    local expired = subjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT or "Auction expired: %s")
    local soldP = subjectPattern(AUCTION_SOLD_MAIL_SUBJECT or "Auction successful: %s")
    local t = time()
    for k, at in pairs(d.mails) do if t - at > 35 * 86400 then d.mails[k] = nil end end
    for i = 1, GetInboxNumItems() or 0 do
        local _, _, _, subject, money_, _, daysLeft = GetInboxHeaderInfo(i)
        if type(subject) == "string" and not isSecret(subject) then
            local name, sold = expired and subject:match(expired), false
            if not name and soldP then name = subject:match(soldP); sold = name ~= nil end
            if name then
                local hour = math.floor((t + (daysLeft or 0) * 86400) / 3600)
                local key = subject .. "@" .. hour
                -- decision 761: an expired mail seen again a moment later can land in the next hour; counted once
                local seen = d.mails[key] or (not sold and (d.mails[subject .. "@" .. (hour - 1)] or d.mails[subject .. "@" .. (hour + 1)]))
                if not seen then
                    d.mails[key] = t
                    local id = d.names[name]
                    -- decision 966: a commodity's subject carries the pieces, "Evil Bat Eye (20)"
                    local base, pieces = name:match("^(.-) %((%d+)%)$")
                    if not id and base then id = d.names[base] end
                    pieces = tonumber(pieces)
                    if not id and not sold and GetInboxItem then id = select(2, GetInboxItem(i, 1)) end
                    -- decision 762: when the mail came (it lives 30 days): the time of the sale / the return
                    local at = (type(daysLeft) == "number" and not isSecret(daysLeft)) and math.max(t - 30 * 86400, math.min(t, t + daysLeft * 86400 - 30 * 86400)) or t
                    if type(id) == "number" then AH.Result(id, sold, (type(money_) == "number" and not isSecret(money_)) and money_ or 0, name, at, pieces) end
                    -- what the helper's auctions brought in, per character (decision 262)
                    if sold and id and type(money_) == "number" and not isSecret(money_) and money_ > 0 then
                        local e = AH.Earned()
                        e.copper, e.sales = e.copper + money_, e.sales + 1
                    end
                end
            end
        end
    end
end
local mailEv = CreateFrame("Frame")
pcall(mailEv.RegisterEvent, mailEv, "MAIL_INBOX_UPDATE")
mailEv:SetScript("OnEvent", function() local ok, err = pcall(AH.ScanMail); if not ok then OMQ:Error("auction mails", err) end end)

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local function anchor()
    panel:ClearAllPoints()
    local ahf = _G.AuctionHouseFrame
    if ahf then panel:SetPoint("TOPLEFT", ahf, "TOPRIGHT", 6, 0) else panel:SetPoint("LEFT", UIParent, "CENTER", 200, 0) end
end

function AH.Open()
    if not AH.Enabled() then return end
    if not panel then build() end
    AH.open = true
    AH.openedAt, AH.manualAt = now(), nil
    AH.HookGame()
    AH.MigrateUnsold()
    pendingConfirm, asking, posting = nil, nil, nil
    for k in pairs(tried) do tried[k] = nil end
    AH.noBatch = nil                                  -- fix 767: every visit tries the batch again (was: once lost, never again)
    AH.speed = { at = now(), batches = 0, batchAnswers = 0, fromBatch = 0, foreign = 0, foreignLeft = 0, retries = 0, singles = 0 }
    AH.quietUntil, AH.readyAt = nil, nil
    fastUI.posted = 0
    AH.round = { n = 0, income = 0 }
    AH.view, AH.manualView = "sell", false            -- always sell first (decision 264)
    AH.helper = (OMQ.Flip and OMQ.Flip.SavedHelper and OMQ.Flip.SavedHelper()) or "ah"   -- fix 753: as it was closed
    if OMQ.AuctionBuy then OMQ.AuctionBuy.Open() end
    if OMQ.Shopping then OMQ.Shopping.Open() end
    anchor()
    panel:Show()
    -- the scan of the whole house comes first; the cover goes up until the dump is read (decision 343)
    local PR = OMQ.Prices
    if PR and PR.Start then
        if not PR.AutoOn() or PR.Busy() then
        else
            local at = PR.ScannedAt()
            local age = at and ((time and time() or 0) - at)
            if age and age <= (PR.AUTO_AGE or PR.MAX_AGE) then
                -- the last scan is still fresh: no new one
            else
                PR.Start(false)
            end
        end
    end
    AH.Scan()
    AH.Refresh()
    AH.Pump()
    paintScan()
end

function AH.Close()
    AH.open = false
    pendingConfirm, asking = nil, nil
    if panel then panel:Hide() end
    AH.UpdateWheel()                                    -- fix 773: the wheel zooms the camera again
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
                     "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_WARNING",
                     "AUCTION_HOUSE_POST_ERROR", "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
                     "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "CVAR_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1)
    local ok, err = pcall(function()
        if event == "AUCTION_HOUSE_SHOW" then AH.Open()
        elseif event == "AUCTION_HOUSE_CLOSED" then AH.Close()
        elseif not AH.open then return
        elseif event == "CVAR_UPDATE" then                -- decision 842: the game's 2/8/24 h switch -> "flip - N hours"
            if a1 == "auctionHouseDurationDropdown" then AH.Refresh() end
        elseif (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED"
                or event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
               and (AH.Manual() or (asking and asking.resend)) then
            return                                     -- the answer to the dad's own search (decision 427)
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            if asking and not asking.browse and asking.commodity ~= false and asking.itemID == a1 then
                asking.commodity = true; gotPrice(asking)
            end
        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
            if asking and not asking.browse and asking.commodity ~= true and (keyString(a1) == keyString(asking.itemKey)
                or (asking.anyKey and type(a1) == "table" and a1.itemID == asking.itemID)) then
                asking.commodity = false
                if asking.anyKey and type(a1) == "table" then asking.itemKey = a1 end   -- the key the game really uses (decision 343)
                gotPrice(asking)
            end
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            if asking and asking.browse then
                asking.answered = true
                -- decisions 326 and 331: the game can answer a browse or a batch first with an empty list and fill
                -- it a moment later; an empty answer waits for the next one (or the timeout)
                local A = CA()
                local n = #(A.GetBrowseResults and A.GetBrowseResults() or {})
                asking.lastN = n
                asking.answers = asking.answers or {}
                asking.answers[#asking.answers + 1] = string.format("%s %d%s after %.1fs", event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and "added" or "updated",
                    n, (A.HasFullBrowseResults and not A.HasFullBrowseResults()) and " (not full)" or "", now() - askedAt)
                -- an answer for somebody else (the game's own window) waits for ours or the timeout (decision 402)
                if n > 0 and AH.Fits(asking) then gotPrice(asking)
                elseif n > 0 and asking.batch and (asking.foreign or 0) < AH.RETRIES then
                    -- fix 767: a batch answered with a foreign list (the game's window searched right after ours, e.g.
                    -- when it opens) is asked again at once instead of waiting 4 s and asking each item on its own
                    asking.foreign = (asking.foreign or 0) + 1
                    asking.resend = true
                    if AH.speed then AH.speed.foreign = AH.speed.foreign + 1 end
                end
            end
        elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then AH.Pump()
        elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
            postDone()
            AH.Refresh()
            AH.Pump()
        elseif event == "AUCTION_HOUSE_POST_ERROR" then
            if posting then
                local p = posting
                posting = nil
                for _, e in ipairs(entries) do if e.key == p.key then e.posted = nil end end
                p.entry.posted = nil
                uncount(p.entry)
            end
            AH.Refresh()
        elseif event == "AUCTION_HOUSE_POST_WARNING" then AH.Refresh()
        elseif event == "BAG_UPDATE_DELAYED" then
            -- keep what is known: the posted flags go with the bag contents. A commodity is one entry for all
            -- of it; a single item (gear) only for its own bag slot, so the other copies of the same crafted
            -- piece stay on the list (fix 664)
            local keep = {}
            for _, e in ipairs(entries) do if e.posted then keep[AH.PostedKey(e)] = true end end
            AH.Scan()
            for _, e in ipairs(entries) do if keep[AH.PostedKey(e)] then e.posted = true end end
            postCheck()                                  -- the bags lost it: the post went through
            AH.Refresh()
            AH.Pump()
        end
    end)
    if not ok then OMQ:Error("auction helper", err) end
end)
-- a slow tick: the throttle and a search without an answer
local tick = CreateFrame("Frame")
local acc = 0
tick:SetScript("OnUpdate", function(_, el)
    if not AH.open then return end
    acc = acc + (el or 0)
    if acc < 0.5 then return end
    acc = 0
    pcall(AH.Pump)
end)
OMQ:On("NEEDS_ANSWER", function() if AH.open then AH.Scan(); AH.Refresh() end end)

OMQ:RegisterCommand("ah", function(arg)
    arg = (arg or ""):lower()
    if arg == "fast" or arg == "select" then AH.SetMode(arg); OMQ:Print("auction helper: " .. arg .. " mode"); return end
    if arg == "unskip" then db().skip = {}; OMQ:Print("auction helper: no item is skipped any more"); AH.Evaluate(); AH.Refresh(); return end
    if arg == "bags" then                                -- what the bag search saw (decision 320)
        local B = OMQ.AuctionBuy
        for _, l in ipairs(B and B.BagReport and B.BagReport() or { "bags: no buy mode" }) do OMQ:Print(l) end
        return
    end
    if arg == "upg" then                                 -- what the Upgrades tab's search saw (fix 638)
        local B = OMQ.AuctionBuy
        for _, l in ipairs(B.UpgReport()) do OMQ:Print(l) end
        return
    end
    if arg == "de" or arg:match("^de ") then              -- the disenchant bargains are gone (decision 721)
        OMQ:Print("auction helper: the disenchant bargains were replaced by item flips - /omq ah flip")
        OMQ.Flip.Open()
        return
    end
    if arg == "flip" or arg:match("^flip ") then          -- item flips (decision 721)
        local F = OMQ.Flip
        if arg == "flip log" then for _, l in ipairs(OMQDB.flip and OMQDB.flip.log or {}) do OMQ:Print(l) end return end
        if arg == "flip reset" then OMQ:Print(("item flips: %d discarded items come back"):format(F.ResetSkip())); return end
        F.Open()
        return
    end
    if arg == "speed" then                               -- fix 767: how the sell list of this visit was priced
        for _, l in ipairs(AH.SpeedReport()) do OMQ:Print(l) end
        return
    end
    if arg == "stock" then                               -- fix 937: what the Buy tab's searches saw
        local B = OMQ.AuctionBuy
        local log = B and B.StockLog and B.StockLog() or {}
        if #log == 0 then OMQ:Print("auction helper: no stock search seen yet") end
        for _, l in ipairs(log) do OMQ:Print(l) end
        return
    end
    if arg == "food" then                                -- which buff foods still give XP (decision 475)
        local B = OMQ.AuctionBuy
        for _, l in ipairs(B and B.FoodReport and B.FoodReport() or { "food: no buy mode" }) do OMQ:Print(l) end
        return
    end
    local n = 0
    for _ in pairs(db().skip) do n = n + 1 end
    OMQ:Print("auction helper: " .. AH.Mode() .. " mode, " .. n .. " skipped items. " .. AH.EarnedText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. ".  /omq ah fast | select | unskip | bags | food | flip | speed | stock")
end, "auction helper: fast or select mode, forget the skipped items")
