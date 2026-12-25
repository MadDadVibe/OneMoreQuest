-- One More Quest: how many of an item each of my characters has (decision 985)
-- The item tooltip gets "Owned:" rows below the price block (UI/CraftPrices.lua P.TooltipLines): one row per own
-- character of this realm (both factions) that has at least one piece, name in class color, the count and where
-- it lies (bags, bank), and a Total row when more than one character has some. MadDadVibe chose bags and bank, no
-- mailbox and nothing worn.
-- Each character writes down its own bags (BAG_UPDATE_DELAYED, after login) and its bank whenever it stands at the
-- bank (the game only lets an addon read the bank there). A character therefore shows up after one login with this
-- version, its bank after one bank visit. The lists live per GUID in OMQDB.stock (account-wide); only characters
-- that still have a row in OMQDB.alts are shown, so /omq chars forget <name> also takes them out of the tooltip.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local S = {}
OMQ.Stock = S
S.DELAY = 0.5               -- seconds after the last bag change before the bags are read again
S.bankOpen = false

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return type(v) == "number" and not secret(v) end
local function text(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

function S.Store()
    if type(OMQDB) ~= "table" then return nil end
    OMQDB.stock = OMQDB.stock or {}
    return OMQDB.stock
end

-- the containers I carry: backpack, the four bags and the reagent bag if the client has one
function S.BagIDs()
    local out = {}
    local last = OMQ.LastBag and OMQ.LastBag() or (NUM_BAG_SLOTS or 4)
    for b = 0, last do out[#out + 1] = b end
    return out
end

-- the bank: its main slots and the bought bank bags (the game's own numbers when it names them)
function S.BankIDs()
    local E = Enum and Enum.BagIndex
    local out = { E and num(E.Bank) and E.Bank or BANK_CONTAINER or -1 }
    local n = num(NUM_BANKBAGSLOTS) and NUM_BANKBAGSLOTS or 7
    local after = OMQ.LastBag and OMQ.LastBag() or (NUM_BAG_SLOTS or 4)
    for i = 1, n do
        local id = E and E["BankBag_" .. i]
        out[#out + 1] = num(id) and id or (after + i)
    end
    if E and num(E.Reagentbank) then out[#out + 1] = E.Reagentbank end
    return out
end

-- one container slot: item id and stack size, nil when empty
local function slotItem(bag, slot)
    local C = C_Container
    if C and C.GetContainerItemInfo then
        local info = call(C.GetContainerItemInfo, bag, slot)
        if type(info) == "table" and num(info.itemID) then
            return info.itemID, num(info.stackCount) and info.stackCount or 1
        end
        return nil
    end
    if GetContainerItemInfo then
        local _, count, _, _, _, _, link = call(GetContainerItemInfo, bag, slot)
        local id = text(link) and tonumber(link:match("item:(%d+)"))
        if id then return id, num(count) and count or 1 end
    end
end

local function numSlots(bag)
    local C = C_Container
    local n = C and C.GetContainerNumSlots and call(C.GetContainerNumSlots, bag)
    if n == nil and GetContainerNumSlots then n = call(GetContainerNumSlots, bag) end
    return num(n) and n or 0
end

-- every item id in these containers with its count
function S.Count(ids)
    local out = {}
    for _, bag in ipairs(ids) do
        for s = 1, numSlots(bag) do
            local id, n = slotItem(bag, s)
            if id then out[id] = (out[id] or 0) + n end
        end
    end
    return out
end

-- the row of the character I play
function S.Mine()
    local store = S.Store()
    local guid = UnitGUID and UnitGUID("player")
    if not store or not guid or secret(guid) then return nil end
    local e = store[guid] or {}
    store[guid] = e
    local first, second = call(UnitName, "player")
    first, second = text(first), text(second)
    if first then e.name = second and (first .. " " .. second) or first end
    local _, class = call(UnitClass, "player")
    e.class = text(class) or e.class
    local realm = OMQ.Prices and OMQ.Prices.Realm and OMQ.Prices.Realm() or text(call(GetRealmName))
    e.realm = text(realm) or e.realm
    return e
end

function S.ReadBags()
    local e = S.Mine()
    if not e then return end
    e.bags = S.Count(S.BagIDs())
    e.bagsAt = time()
end

-- only while the bank window is open: closed, the game answers nothing for the bank
function S.ReadBank()
    if not S.bankOpen then return end
    if numSlots(S.BankIDs()[1]) == 0 then return end   -- the bank is not readable (yet): the last read stays
    local e = S.Mine()
    if not e then return end
    e.bank = S.Count(S.BankIDs())
    e.bankAt = time()
end

-- a burst of bag events gives one read
local pending = false
function S.Later()
    if pending then return end
    if not (C_Timer and C_Timer.After) then S.ReadBags(); S.ReadBank(); return end
    pending = true
    C_Timer.After(S.DELAY, function()
        pending = false
        S.ReadBags()
        S.ReadBank()
    end)
end

-- the rows for one item: { name, class, bags, bank, total, me } of my characters on this realm, mine first, then
-- the most pieces first; nil when no one has any
function S.Rows(itemID)
    local store = S.Store()
    if not store or not num(itemID) then return nil end
    local alts = type(OMQDB) == "table" and OMQDB.alts or nil
    local realm = OMQ.Prices and OMQ.Prices.Realm and OMQ.Prices.Realm() or nil
    local me = UnitGUID and UnitGUID("player")
    if secret(me) then me = nil end
    local out = {}
    for guid, e in pairs(store) do
        if type(e) == "table" and e.name and (not alts or alts[guid] or guid == me)
           and (not realm or realm == "" or not e.realm or e.realm == realm) then
            local bags = type(e.bags) == "table" and e.bags[itemID] or 0
            local bank = type(e.bank) == "table" and e.bank[itemID] or 0
            if bags + bank > 0 then
                out[#out + 1] = { name = e.name, class = e.class, bags = bags, bank = bank, total = bags + bank,
                                  me = guid == me, guid = guid }
            end
        end
    end
    if #out == 0 then return nil end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.total ~= b.total then return a.total > b.total end
        if a.name ~= b.name then return a.name < b.name end
        return a.guid < b.guid
    end)
    return out
end

local function classHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return c.colorStr end
    if c and type(c.r) == "number" then
        return string.format("ff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
    end
    return "ffffffff"
end

local function where(r)
    local t = {}
    if r.bags > 0 then t[#t + 1] = "bags " .. r.bags end
    if r.bank > 0 then t[#t + 1] = "bank " .. r.bank end
    return table.concat(t, ", ")
end

-- tooltip lines { text, r, g, b }: "Owned:" and one row per character, names padded into one column
function S.TooltipLines(itemID, pad)
    local rows = S.Rows(itemID)
    if not rows then return nil end
    local names, sum = {}, 0
    for i, r in ipairs(rows) do names[i] = "  " .. r.name; sum = sum + r.total end
    if #rows > 1 then names[#names + 1] = "  Total" end
    if pad then names = pad(names) end
    local lines = { { "Owned:", 1, 1, 1 } }
    for i, r in ipairs(rows) do
        local name = names[i]
        local lead, plain, rest = name:match("^(%s*)(.-)(%s*)$")
        lines[#lines + 1] = { lead .. "|c" .. classHex(r.class) .. plain .. "|r" .. rest .. r.total
            .. "  |cff9d9d9d(" .. where(r) .. ")|r", 1, 1, 1 }
    end
    if #rows > 1 then lines[#lines + 1] = { names[#names] .. sum, 1, 1, 1 } end
    return lines
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
                     "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    local ok, err = pcall(function()
        if event == "BANKFRAME_OPENED" then
            S.bankOpen = true
            S.ReadBank()
            S.Later()
        elseif event == "BANKFRAME_CLOSED" then
            S.bankOpen = false          -- closed, the game answers nothing: the last read stays
        else
            S.Later()
        end
    end)
    if not ok and OMQ.Error then OMQ:Error("stock", err) end
end)
