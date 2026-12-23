-- One More Quest: full bags while looting (decision 892, MadDadVibe)
-- Only while the loot window is open (fix 899, MadDadVibe: "während ich am looten bin", afterwards not needed) and the
-- bags (backpack + bags, not the reagent bag) have no free slot. The card is about the loot: it names the most valuable
-- item left in the loot window and offers the cheapest grey or white stack in the bags only when that stack is worth
-- less than the loot item: "Bags full: throw away 4x Linen Cloth (4s)" - "for Silk Cloth (25s)". A loot item of green
-- or better quality beats any grey or white stack when its price is not known.
--   Left click: throws the stack away (the player's click, never automatic, never in a fight) and, with the loot
--     window open, loots the item a moment later.
--   Ctrl + left click: the next cheapest stack instead.
--   Right click: away until the bags have room again (like every card); Shift + right click 5 minutes.
-- Worth of a stack = the higher of vendor price and OMQ auction price, times the stack size.
-- Only grey and white items (green and better ask for a typed word in the game; never offered). Never offered: quest
-- items, ammo, items without a vendor price, items of an equipment set, bought flips, items of a shopping list, the
-- consumables of the buy list, drinks and class supplies of the Group Check, profession tools, white gear that is an
-- upgrade, items bought back from a vendor and items marked "keep" in the Vendor Helper.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local M = OMQ.Alerts
local B = {}
OMQ.BagFull = B

B.COLOR = { 0.85, 0.55, 0.25 }
local lootOpen = false
local skip = {}            -- item IDs skipped with Ctrl + left click (until the bags have room again)

local function isSecret(v) return issecretvalue and issecretvalue(v) end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function now() return GetTime and GetTime() or 0 end
local function info(x)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if f then return f(x) end
end
local function instant(x)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if f then return f(x) end
end
local function money(c) return OMQ.AuctionHelper and OMQ.AuctionHelper.Money and OMQ.AuctionHelper.Money(c) or (tostring(c) .. "c") end
local function linkID(link)
    if type(link) ~= "string" or isSecret(link) then return nil end
    return tonumber(link:match("item:(%d+)"))
end

-- the bags that hold anything (backpack and the four bags; the reagent bag only holds reagents)
function B.Bags()
    local last = NUM_BAG_SLOTS or 4
    if OMQ.LastBag then last = math.min(last, OMQ.LastBag()) end
    return last
end

function B.FreeSlots()
    local Ct = C_Container
    if not (Ct and Ct.GetContainerNumFreeSlots) then return nil end
    local free = 0
    for bag = 0, B.Bags() do
        local ok, n, family = pcall(Ct.GetContainerNumFreeSlots, bag)
        if ok and type(n) == "number" and not isSecret(n) and (family == nil or family == 0) then free = free + n end
    end
    return free
end

-- the worth of qty pieces: the higher of vendor price and auction price
function B.Worth(id, qty, vendor)
    local P = OMQ.Prices
    local ah = P and P.Auction and P.Auction(id)
    local one = math.max(tonumber(vendor) or 0, (type(ah) == "number" and not isSecret(ah)) and ah or 0)
    return one * (qty or 1)
end

-- the reason an item is never offered, or nil (it may be thrown away)
function B.Protected(it, ex, ctx)
    local id, q = it.itemID, it.quality
    if isSecret(q) or (q ~= 0 and q ~= 1) then return "quality" end
    if not ex.vendor or ex.vendor <= 0 or it.hasNoValue then return "no vendor price" end
    if ex.classID == 12 or ex.classID == 6 then return "quest item or ammo" end
    local V = OMQ.Vendor
    if V and V.Kept and V.Kept(id) then return "kept" end
    if V and V.BoughtBack and V.BoughtBack(id) then return "bought back" end
    if ctx.sets[id] then return "equipment set" end
    if OMQ.Flip and OMQ.Flip.Owns and OMQ.Flip.Owns(id, it.hyperlink or (ex and ex.link)) then return "flip" end
    if ctx.shop[id] then return "shopping list" end
    local AB = OMQ.AuctionBuy
    if AB and AB.TargetFor and AB.TargetFor(id) then return "buy list" end
    if OMQ.BuyKind and OMQ.BuyKind(id) then return "buy list" end
    if OMQ.Ready and OMQ.Ready.KEEP and OMQ.Ready.KEEP[id] then return "group check supply" end
    local AH = OMQ.AuctionHelper
    if AH and AH.IsTool and AH.IsTool(id) then return "tool" end
    if V and V.IsGear and V.IsGear(ex.equipLoc) and AH and AH.UpgradeForMe and ex.link then
        local ok, up = pcall(AH.UpgradeForMe, ex.link, ex.equipLoc)
        if ok and up then return "upgrade" end
    end
    return nil
end

local function context()
    local shop = {}
    local S = OMQ.Shopping
    if S and S.Lists then
        for _, l in ipairs(S.Lists()) do
            for _, x in ipairs(l.items or {}) do if x.itemID then shop[x.itemID] = true end end
        end
    end
    local sets = {}
    if OMQ.Vendor and OMQ.Vendor.SetMap then for id in pairs(OMQ.Vendor.SetMap()) do sets[id] = true end end
    return { shop = shop, sets = sets }
end

-- every grey and white stack that may go, cheapest first: { bag, slot, itemID, link, name, icon, qty, worth }
function B.Candidates()
    local out = {}
    local Ct = C_Container
    if not (Ct and Ct.GetContainerNumSlots and Ct.GetContainerItemInfo) then return out end
    local ctx = context()
    for bag = 0, B.Bags() do
        for slot = 1, Ct.GetContainerNumSlots(bag) or 0 do
            local it = Ct.GetContainerItemInfo(bag, slot)
            local id = it and it.itemID
            if type(id) == "number" and not isSecret(id) then
                local link = it.hyperlink
                local name, _, quality, _, _, _, _, _, _, icon, vendor = info(link or id)
                local _, _, _, equipLoc, icon2, classID = instant(id)
                if name then
                    local e = { itemID = id, quality = it.quality or quality, hasNoValue = it.hasNoValue }
                    local why = B.Protected(e, { vendor = vendor, classID = classID, equipLoc = equipLoc, link = link }, ctx)
                    if not why then
                        local qty = tonumber(it.stackCount) or 1
                        out[#out + 1] = { bag = bag, slot = slot, itemID = id, link = link, name = name, qty = qty,
                                          icon = it.iconFileID or icon or icon2, quality = e.quality,
                                          worth = B.Worth(id, qty, vendor) }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.worth ~= b.worth then return a.worth < b.worth end
        if a.quality ~= b.quality then return (a.quality or 1) < (b.quality or 1) end
        if a.itemID ~= b.itemID then return a.itemID < b.itemID end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return out
end

-- the most valuable item left in the open loot window: { slot, itemID, name, qty, worth } or nil
function B.LootWanted()
    if not (lootOpen and GetNumLootItems) then return nil end
    local best
    for i = 1, GetNumLootItems() or 0 do
        local link = GetLootSlotLink and GetLootSlotLink(i)
        local id = linkID(link)
        local isItem = (not GetLootSlotType) or GetLootSlotType(i) == 1
        if id and isItem then
            local _, name, qty, _, lq = GetLootSlotInfo(i)
            local _, _, iq, _, _, _, _, _, _, _, vendor = info(link)
            local quality = tonumber(lq) or tonumber(iq) or 1
            local w = B.Worth(id, tonumber(qty) or 1, vendor)
            if not best or w > best.worth or (w == best.worth and quality > best.quality) then
                best = { slot = i, itemID = id, name = (type(name) == "string" and not isSecret(name)) and name or ("item " .. id),
                         qty = tonumber(qty) or 1, worth = w, quality = quality }
            end
        end
    end
    return best
end

-- true while the loot window is open and still holds an item
function B.Looting()
    return (lootOpen and B.LootWanted()) and true or false
end

-- is the bag stack worth less than the loot item? (fix 899) By price when the loot item has one; a loot item of green
-- or better quality beats any grey or white stack
function B.Cheaper(c, want)
    if not want then return false end
    if want.worth > 0 then return c.worth < want.worth or ((want.quality or 1) >= 2 and (c.quality or 1) <= 1 and c.worth <= want.worth) end
    return (want.quality or 1) >= 2
end

-- the stack the card offers (the cheapest one not skipped) and the loot item it makes room for; nothing without loot
function B.Offer()
    local want = B.LootWanted()
    if not want then return nil, nil end
    for _, c in ipairs(B.Candidates()) do
        if not skip[c.itemID] then
            if not B.Cheaper(c, want) then return nil, want end
            return c, want
        end
    end
    return nil, want
end

-- throws the stack away (the click of the player) and loots the wanted item a moment later
function B.Throw(c, lootSlot)
    if not c or combat() then return false end
    local Ct = C_Container
    if not (Ct and Ct.PickupContainerItem and Ct.GetContainerItemInfo and DeleteCursorItem) then return false end
    if CursorHasItem and CursorHasItem() then return false end          -- something else is on the cursor
    local it = Ct.GetContainerItemInfo(c.bag, c.slot)
    if not (it and it.itemID == c.itemID) then return false end
    Ct.PickupContainerItem(c.bag, c.slot)
    if CursorHasItem and not CursorHasItem() then return false end
    DeleteCursorItem()
    if lootSlot and LootSlot then
        local function take() if lootOpen then LootSlot(lootSlot) end end
        if C_Timer and C_Timer.After then C_Timer.After(0.3, take) else take() end
    end
    return true
end

function B.Check()
    local free = B.FreeSlots()
    if free == nil or free > 0 then
        skip = {}
        return nil
    end
    if combat() then return "keep" end
    if not B.Looting() then return nil end
    local c, want = B.Offer()
    if not c then return nil end
    local what = (c.qty > 1 and (c.qty .. "x ") or "") .. c.name
    local title = "Bags full: throw away " .. what .. " (" .. money(c.worth) .. ")"
    local sub = "for " .. want.name .. (want.worth > 0 and (" (" .. money(want.worth) .. ")") or "") .. " - "
        .. "left click throws it away and loots, Ctrl+left click: next item"
    local lootSlot = want and want.slot
    return { {
        key = "bagfull:" .. c.itemID, title = title, text = title, sub = sub, tag = "BAGS FULL",
        icon = c.icon, color = B.COLOR, tipLink = c.link,
        open = function()
            if IsControlKeyDown and IsControlKeyDown() then
                skip[c.itemID] = true
            else
                B.Throw(c, lootSlot)
            end
            return "keep"
        end,
    } }
end

M:Register({ id = "bagfull", name = "Bags full while looting: throw away the cheapest grey or white item",
    check = function() return B.Check() end })

local events = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "LOOT_READY", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "BAG_UPDATE_DELAYED" }) do
    pcall(events.RegisterEvent, events, e)
end
-- what the helper saw at the last loot windows with full bags (OMQDB.bagFullLog, 5 entries, for the WTF file)
function B.Log(event)
    local free = B.FreeSlots()
    if not (OMQ.db and lootOpen and free == 0) then return nil end
    local want = B.LootWanted()
    local cands = B.Candidates()
    local c = B.Offer()
    local line = string.format("%s %s: loot %s, %d stacks may go, offer %s, combat %s", date and date("%H:%M:%S") or "", event,
        want and (want.name .. " " .. want.worth .. "c q" .. tostring(want.quality)) or "none", #cands,
        c and (c.name .. " " .. c.worth .. "c") or "nothing", tostring(combat() and true or false))
    local log = OMQ.db.bagFullLog or {}
    table.insert(log, 1, line)
    while #log > 5 do table.remove(log) end
    OMQ.db.bagFullLog = log
    return line
end
events:SetScript("OnEvent", function(_, event)
    if event == "LOOT_OPENED" or event == "LOOT_READY" then
        lootOpen = true
        pcall(B.Log, event)
    elseif event == "LOOT_CLOSED" then
        lootOpen = false
    end
    if M.Evaluate then M:Evaluate() end
end)

-- /omq bagfull: what the card would offer now
OMQ:RegisterCommand("bagfull", function()
    local c, want = B.Offer()
    OMQ:Print(string.format("Bags full helper: %s free slots, looting %s, offer %s%s", tostring(B.FreeSlots()),
        tostring(B.Looting()), c and (c.name .. " (" .. money(c.worth) .. ")") or "nothing",
        want and (" for " .. want.name .. " (" .. money(want.worth) .. ")") or ""))
    for _, l in ipairs(OMQ.db and OMQ.db.bagFullLog or {}) do OMQ:Print("  " .. l) end
end, "what the full bags card would throw away now")
