-- One More Quest: Shopping lists (decision 551)
-- A shopping list is a list of items and how many of each to buy. Places in OMQ make one (the first: a click on a cell
-- of the Profession Check, UI/ProfCheck.lua); the Auction Helper shows them in its third tab, "Shopping".
-- In the tab the dad picks a list and sees what to buy. Every row: bought / wanted, the price per piece now and the
-- price the list was made with ("plan"). Items that are cheapest at a vendor stand below "Buy at a vendor" and are
-- not bought by the big button. A click on such a row moves it up to the auction house rows (decision 636), where the
-- next click buys it - two clicks.
-- The big button buys the next item with one click - the whole amount still missing, the most expensive item first -
-- and is clicked again for the next one. It skips an item that costs more than 1.5 times its plan right now; a left
-- click on that row buys it anyway. The bags are never counted: only what was bought through the list counts (a dad
-- sells what is left over).
-- The lists are shared by all characters of the account on the same realm and faction (decision 668): a list of
-- another character says "for <Name>", what was bought counts for everyone. The dad deletes a list with the X next to
-- it any time; a list with everything bought - the vendor items too, bought here - goes away by itself. Making the list of the same place again replaces it. The second place (decision 650): the button next
-- to "Ask the group" in the profession window adds the mats of the selected recipe to that recipe's own list
-- ("Craft: <name> xN"), 1 craft per click, 5 with Shift; every click adds to what is there. The third place
-- (decision 868): the bag button in the History Check puts the shown item on the list "Historie" (S.AddItem).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local S = {}
OMQ.Shopping = S

S.OVER = 1.5               -- more than 1.5 times the plan: the big button skips it
S.ROWS = 10                -- lines shown at once (mouse wheel for more)

local GOLD = { 0.89, 0.71, 0.29 }
local function B() return OMQ.AuctionBuy end
local function AH() return OMQ.AuctionHelper end
local function money(c) return AH().Money(c) end
local function clock() return (time and time()) or 0 end

----------------------------------------------------------------------
-- The lists (shared by all characters of the account, decision 668)
----------------------------------------------------------------------
-- OMQDB.shop = { v = 2, all = { lists, newest first }, sel = { [guid] = list id } }. Every list keeps the character
-- that made it (owner guid, name, class, realm, faction); id = owner .. "|" .. key. A character sees every list of
-- its realm and faction (auction house and mail stay inside the faction); a list of another character says "for
-- <Name>". What was bought counts once for everyone. The same key replaces only the same character's list.
-- The older per-character lists (OMQDB.shop[guid].lists) are taken over once.
local function me() return UnitGUID and UnitGUID("player") or "?" end
local function myRealm() return GetRealmName and GetRealmName() or nil end
local function myFaction() return UnitFactionGroup and UnitFactionGroup("player") or nil end
local function stamp(l)
    l.owner = l.owner or me()
    if l.owner ~= me() then return end
    l.ownerName = UnitName and UnitName("player") or l.ownerName
    l.ownerClass = (UnitClass and select(2, UnitClass("player"))) or l.ownerClass
    l.realm = myRealm() or l.realm
    l.faction = myFaction() or l.faction
end
local function idOf(l) return (l.owner or "?") .. "|" .. tostring(l.key) end
local function rawStore()
    local db = OMQDB.shop
    if type(db) ~= "table" then db = {}; OMQDB.shop = db end
    if db.v ~= 2 then
        local all, sel = {}, {}
        for guid, old in pairs(db) do
            if type(old) == "table" and type(old.lists) == "table" then
                local alt = OMQDB.alts and OMQDB.alts[guid]
                for _, l in ipairs(old.lists) do
                    l.owner = guid
                    if alt then l.ownerName, l.ownerClass, l.realm = alt.name, alt.class, alt.realm end
                    all[#all + 1] = l
                end
                if old.sel then sel[guid] = guid .. "|" .. tostring(old.sel) end
            end
        end
        table.sort(all, function(a, b) return (a.at or 0) > (b.at or 0) end)
        db = { v = 2, all = all, sel = sel }
        OMQDB.shop = db
    end
    db.all, db.sel = db.all or {}, db.sel or {}
    return db
end
local function visible(l)
    local r, f = myRealm(), myFaction()
    if l.realm and r and l.realm ~= r then return false end
    if l.faction and f and l.faction ~= f then return false end
    return true
end
-- the lists this character sees, newest first
function S.Lists()
    local out, g = {}, me()
    for _, l in ipairs(rawStore().all) do
        if l.owner == g then stamp(l) end
        if visible(l) then out[#out + 1] = l end
    end
    return out
end
function S.Count() return #S.Lists() end
S.Id = idOf
-- the list of this character with this key (the places that make lists only look at their own)
function S.Find(key)
    local g = me()
    for i, l in ipairs(rawStore().all) do if l.owner == g and l.key == key then return l, i end end
    return nil
end
function S.Has(key) return S.Find(key) ~= nil end
-- a visible list by its id, else this character's list by its key
local function resolve(k)
    for _, l in ipairs(S.Lists()) do if idOf(l) == k then return l end end
    return S.Find(k)
end
function S.Mine(l) return l ~= nil and (l.owner == nil or l.owner == me()) end
-- the list shown in the tab: the chosen one, else the newest
function S.Selected()
    local st = rawStore()
    local id = st.sel[me()]
    local l = id and resolve(id)
    if l and visible(l) then return l end
    return S.Lists()[1]
end
function S.Select(k)
    local l = resolve(k)
    rawStore().sel[me()] = l and idOf(l) or k
    if AH() and AH().Refresh then AH().Refresh(); AH().Pump() end
end
-- a new list: { key, title, source, items = { { itemID, n, plan, vendor, with, each } } }; a list with the same key is
-- replaced. with/each (decision 799): the item is only bought as far as the list's item `with` is bought, `each` pieces
-- per bought piece of it (the bundle of a trading company crate waits for its crates).
-- The newest stands first and is chosen.
function S.Add(list)
    local st = rawStore()
    local _, i = S.Find(list.key)
    if i then table.remove(st.all, i) end
    local items = {}
    for _, it in ipairs(list.items or {}) do
        items[#items + 1] = { itemID = it.itemID, n = it.n, plan = it.plan, vendor = it.vendor, bought = 0,
                              with = it.with, each = it.with and (it.each or 1) or nil }
    end
    local l = { key = list.key, title = list.title, source = list.source, at = clock(), items = items }
    stamp(l)
    table.insert(st.all, 1, l)
    st.sel[me()] = idOf(l)
    if AH() and AH().open then AH().Refresh(); AH().Pump() end
    return l
end
-- the mats of a recipe from the profession window (decision 650): the list of that recipe grows with every click.
-- items = { { itemID, n } } for ONE craft; crafts = how many crafts to add. What was bought stays; the list is chosen.
-- Returns the list.
function S.AddCrafts(key, name, items, crafts)
    crafts = math.max(1, math.floor(tonumber(crafts) or 1))
    local l = S.Find(key)
    if not l then
        l = S.Add({ key = key, title = name, source = "craft", items = {} })
        l.crafts = 0
    end
    l.crafts = (l.crafts or 0) + crafts
    l.name = name or l.name
    l.title = string.format("Craft: %s x%d", l.name or "?", l.crafts)
    local PC = OMQ.ProfCheck
    for _, want in ipairs(items or {}) do
        local it
        for _, x in ipairs(l.items) do if x.itemID == want.itemID then it = x end end
        local p, from
        if PC and PC.Price then p, from = PC.Price(want.itemID) end
        if not it then
            it = { itemID = want.itemID, n = 0, bought = 0, vendor = (from == "vendor") or nil }
            l.items[#l.items + 1] = it
        end
        it.n = it.n + (want.n or 1) * crafts
        if p then it.plan = p end
    end
    table.sort(l.items, function(a, c)
        local va, vc = (a.plan or 0) * a.n, (c.plan or 0) * c.n
        if va ~= vc then return va > vc end
        return a.itemID < c.itemID
    end)
    rawStore().sel[me()] = idOf(l)
    if AH() and AH().open then AH().Refresh(); AH().Pump() end
    return l
end
-- one item more or less on one of this character's lists (decision 868, the History Check's bag button): delta
-- pieces are added (negative = taken off); the list is made when missing. An item that drops to 0 leaves the list,
-- an empty list goes away. plan = the price per piece now (kept when nil). What was bought stays.
-- Returns the list (nil when it went away) and how many of the item are on it now.
function S.AddItem(key, title, itemID, delta, plan)
    delta = math.floor(tonumber(delta) or 0)
    if not itemID or delta == 0 then return S.Find(key), 0 end
    local l = S.Find(key)
    if not l then
        if delta < 0 then return nil, 0 end
        l = S.Add({ key = key, title = title, source = "item", items = {} })
    end
    l.title = title or l.title
    local it, at
    for i, x in ipairs(l.items) do if x.itemID == itemID then it, at = x, i end end
    if not it then
        if delta < 0 then return l, 0 end
        it = { itemID = itemID, n = 0, bought = 0 }
        l.items[#l.items + 1] = it
        at = #l.items
    end
    it.n = math.max(0, it.n + delta)
    if plan and plan > 0 then it.plan = plan end
    local n = it.n
    if n <= 0 then
        table.remove(l.items, at)
        if #l.items == 0 then S.Delete(l); return nil, 0 end
    else
        it.bought = math.min(it.bought or 0, n)
    end
    rawStore().sel[me()] = idOf(l)
    if AH() and AH().open then AH().Refresh(); AH().Pump() end
    return l, n
end
-- how many of an item are on one of this character's lists
function S.ItemCount(key, itemID)
    local l = S.Find(key)
    for _, x in ipairs(l and l.items or {}) do if x.itemID == itemID then return x.n, x.bought or 0 end end
    return 0, 0
end
-- k = list id or this character's key; also a list of another character (the X in the tab)
function S.Delete(k)
    local st = rawStore()
    local l = type(k) == "table" and k or resolve(k)
    if l then
        for i, x in ipairs(st.all) do if x == l then table.remove(st.all, i); break end end
        for g, id in pairs(st.sel) do if id == idOf(l) then st.sel[g] = nil end end
    end
    if S.menu then S.menu:Hide() end
    if AH() and AH().Refresh then AH().Refresh() end
end
-- everything of the auction house part bought (the vendor items do not count)
function S.Done(l)
    if not l then return false end
    for _, it in ipairs(l.items) do
        if not it.vendor and (it.bought or 0) < it.n then return false end
    end
    return true
end
-- every item bought, the vendor items too (bought at the auction house after a click, decision 636)
function S.AllBought(l)
    if not (l and #l.items > 0) then return false end
    for _, it in ipairs(l.items) do
        if (it.bought or 0) < it.n then return false end
    end
    return true
end
-- the owner's name for "for <Name>" (nil for my own list)
function S.OwnerText(l)
    if S.Mine(l) then return nil end
    local name = l.ownerName or "another character"
    local c = l.ownerClass and RAID_CLASS_COLORS and RAID_CLASS_COLORS[l.ownerClass]
    if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    return name
end

----------------------------------------------------------------------
-- The rows of the chosen list (searched live like the Buy tab's stock rows)
----------------------------------------------------------------------
local byId = {}                -- one search row per item, shared by every list
local rows = {}                -- the auction house rows of the chosen list
S._byId, S._rows = byId, rows
local function rowFor(id)
    local r = byId[id]
    if not r then
        local A = C_AuctionHouse
        r = { itemID = id, key = "s" .. id, state = "price", anyKey = true, kind = "shop", shop = true,
              itemKey = (A and A.MakeItemKey and A.MakeItemKey(id)) or { itemID = id } }
        byId[id] = r
    end
    return r
end
-- how many of an item may be bought in all: n, or for a coupled item only as many as its partner allows (decision 799)
function S.Allowed(l, it)
    if not (it and it.with) then return it and it.n or 0 end
    local got = 0
    for _, x in ipairs(l and l.items or {}) do
        if x ~= it and x.itemID == it.with then got = got + (x.bought or 0) end
    end
    return math.min(it.n, got * (it.each or 1))
end
function S.Rows()
    for i = #rows, 1, -1 do rows[i] = nil end
    local l = S.Selected()
    if not l then return rows end
    for _, it in ipairs(l.items) do
        if not it.vendor then
            local r = rowFor(it.itemID)
            r.item = it
            r.need = math.max(0, S.Allowed(l, it) - (it.bought or 0))
            rows[#rows + 1] = r
        end
    end
    return rows
end
-- a purchase of a row went through (from the Buy tab's purchase code)
function S.Bought(r, qty)
    local it = r and r.item
    if not it then return end
    it.bought = math.min(it.n, (it.bought or 0) + (qty or 0))
    r.need = math.max(0, it.n - it.bought)
    -- a list with everything bought goes away by itself (decision 668)
    for _, l in ipairs(rawStore().all) do
        for _, x in ipairs(l.items) do
            if x == it then
                if S.AllBought(l) then
                    S.lastDone = { title = l.title, at = GetTime and GetTime() or 0 }
                    S.Delete(l)
                end
                return
            end
        end
    end
end
-- the price per piece of what is still missing, as the offers show it now; nil = not known
function S.Unit(r)
    if not (r and r.state == "ok" and r.offers and #r.offers > 0) then return nil end
    local n = math.max(1, r.need or 1)
    local cost, got = B().Cost(r, n)
    if got <= 0 then return nil end
    return cost / got
end
-- costs more than 1.5 times the plan right now
function S.Over(r)
    local p, u = r and r.item and r.item.plan, S.Unit(r)
    return (p and u and u > p * S.OVER) and true or false
end
-- the item the big button buys next: missing, priced, on sale and not over the plan
function S.NextRow()
    for _, r in ipairs(S.Rows()) do
        if (r.need or 0) > 0 and r.state == "ok" and r.offers and #r.offers > 0 and not S.Over(r) then return r end
    end
    return nil
end
function S.Click(r)
    if not (r and (r.need or 0) > 0) then return false end
    return B().Buy(r, r.need)
end
function S.BuyNext() return S.Click(S.NextRow()) end
-- a vendor row is bought at the auction house after all (decision 636): it becomes an auction house row and is searched
function S.ToAuction(it)
    if not (type(it) == "table" and it.vendor) then return false end
    it.vendor, it.fromVendor = nil, true
    local r = rowFor(it.itemID)
    if r.state ~= "ok" then r.state = "price" end
    if AH() and AH().Refresh then AH().Refresh(); if AH().Pump then AH().Pump() end end
    return true
end

-- a fresh search at every visit
function S.Open()
    for _, r in pairs(byId) do r.state, r.live, r.offers, r.estimate = "price", nil, nil, nil end
    if S.menu then S.menu:Hide() end
end
function S.Pending()
    for _, r in ipairs(S.Rows()) do if r.state == "price" then return true end end
    return false
end
-- many prices with one request (the auction helper's batch)
function S.BatchRows()
    local out, tried = {}, AH()._tried or {}
    for _, r in ipairs(S.Rows()) do
        if r.state == "price" and not tried[r.key] and not r.live then out[#out + 1] = r end
    end
    return out
end
local function onSearch(r)
    r.offers = B().ReadOffers(r)
    r.checkedAt = GetTime()
    r.state = #r.offers > 0 and "ok" or "none"
end
-- one by one: what the batch did not answer
function S.NextQuery()
    for _, r in ipairs(S.Rows()) do
        if r.state == "price" then r.onResult = onSearch; return r end
    end
    return nil
end

----------------------------------------------------------------------
-- Drawing (inside the auction helper's panel)
----------------------------------------------------------------------
local ui
S._UI = function() return ui end
local function itemName(id)
    local name, quality, icon, _
    if C_Item and C_Item.GetItemInfo then name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
    elseif GetItemInfo then name, _, quality, _, _, _, _, _, _, icon = GetItemInfo(id) end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    if not icon and C_Item and C_Item.GetItemInfoInstant then icon = select(5, C_Item.GetItemInfoInstant(id)) end
    return name or ("item " .. id), quality, icon
end

local function button(parent, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.edge = b:CreateTexture(nil, "BACKGROUND"); b.edge:SetPoint("TOPLEFT", -1, 1); b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    b.edge:SetColorTexture(0.45, 0.37, 0.18, 1)
    b.bg = b:CreateTexture(nil, "BORDER"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.075, 0.057, 0.036, 1)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08)
    return b
end

local function build(panel)
    local fs = B()._fs
    ui = CreateFrame("Frame", nil, panel)
    if panel.box then ui:SetFrameLevel(panel.box:GetFrameLevel() + 2) end
    -- the list choice where the other tabs have their mode switch, and the X that deletes the list
    local dd = button(ui, 290, 26)
    dd:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -76)
    dd.text = fs(dd, "GameFontNormal", 0.95, 0.82, 0.48); dd.text:SetPoint("LEFT", 8, 0); dd.text:SetWidth(200)
    if dd.text.SetWordWrap then dd.text:SetWordWrap(false) end
    dd.more = fs(dd, "GameFontDisableSmall"); dd.more:SetPoint("RIGHT", -8, 0); dd.more:SetJustifyH("RIGHT")
    dd:SetScript("OnClick", function() if S.menu:IsShown() then S.menu:Hide() else S.ShowMenu() end end)
    ui.dd = dd
    local x = button(ui, 26, 26)
    x:SetPoint("LEFT", dd, "RIGHT", 6, 0)
    x.bg:SetColorTexture(0.13, 0.1, 0.06, 1)
    x.text = fs(x, "GameFontNormal", 0.91, 0.85, 0.69); x.text:SetPoint("CENTER"); x.text:SetText("X")
    x:SetScript("OnClick", function() local l = S.Selected(); if l then S.Delete(l) end end)
    x:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Delete this shopping list"); GameTooltip:Show()
    end)
    x:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ui.x = x
    -- the menu of all lists
    local menu = CreateFrame("Frame", nil, ui)
    menu:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", 0, -2)
    menu:SetSize(290, 10)
    menu:SetFrameLevel(ui:GetFrameLevel() + 30)
    menu.bg = menu:CreateTexture(nil, "BACKGROUND"); menu.bg:SetAllPoints(); menu.bg:SetColorTexture(0.045, 0.036, 0.027, 0.98)
    menu.items = {}
    menu:Hide()
    S.menu = menu
    ui.head = fs(ui, "GameFontHighlight", 0.8, 0.76, 0.66); ui.head:SetPoint("TOPLEFT", 16, -2); ui.head:SetWidth(348)
    ui.vTitle = fs(ui, "GameFontNormal", 0.95, 0.82, 0.48); ui.vTitle:SetText("Buy at a vendor")
    ui.lines = {}
    for i = 1, S.ROWS do
        local r = B()._makeRow(ui, 38)
        r:SetScript("OnClick", function(self, btn)
            if btn ~= "LeftButton" then return end
            if type(self.r) == "table" then S.Click(self.r)
            elseif type(self.vit) == "table" then S.ToAuction(self.vit) end
        end)
        r:SetScript("OnEnter", function(self)
            if GameTooltip and self.id then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:" .. self.id); GameTooltip:Show()
            end
        end)
        ui.lines[i] = r
    end
    ui.offset = 0
    ui:EnableMouseWheel(true)
    ui:SetScript("OnMouseWheel", function(_, d)
        ui.offset = math.max(0, math.min(math.max(0, (ui.total or 0) - S.ROWS), ui.offset - d))
        AH().Refresh()
    end)
    ui.more = fs(ui, "GameFontDisableSmall")
    local big = CreateFrame("Button", "OneMoreQuestAuctionShopNext", ui)
    big:SetSize(348, 44)
    big.bg = big:CreateTexture(nil, "BACKGROUND"); big.bg:SetAllPoints(); big.bg:SetColorTexture(0.165, 0.141, 0.086, 1)
    big.price = fs(big, "GameFontNormal", 0.95, 0.82, 0.48); big.price:SetPoint("RIGHT", -10, 0); big.price:SetJustifyH("RIGHT")
    big.title = fs(big, "GameFontNormalLarge", 0.95, 0.82, 0.48)
    big.title:SetPoint("LEFT", 10, 0); big.title:SetPoint("RIGHT", big.price, "LEFT", -8, 0)
    big.flash = big:CreateTexture(nil, "ARTWORK"); big.flash:SetAllPoints(); big.flash:SetColorTexture(0.25, 0.85, 0.35, 0.3); big.flash:Hide()
    big:SetScript("OnClick", function() S.BuyNext() end)
    ui.big = big
    ui.hint = fs(ui, "GameFontDisableSmall"); ui.hint:SetWidth(348)
    ui.empty = fs(ui, "GameFontHighlight", 0.8, 0.76, 0.66); ui.empty:SetWidth(348)
end

-- the menu: one line per list, the chosen one in gold
function S.ShowMenu()
    local menu = S.menu
    local fs = B()._fs
    local lists = S.Lists()
    local sel = S.Selected()
    for i, l in ipairs(lists) do
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetSize(286, 20)
            b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08)
            b.text = fs(b, "GameFontHighlight"); b.text:SetPoint("LEFT", 6, 0)
            b:SetScript("OnClick", function(self) menu:Hide(); S.Select(self.key) end)
            menu.items[i] = b
        end
        b.key = idOf(l)
        local who = S.OwnerText(l)
        b.text:SetText(who and (l.title .. " - for " .. who) or l.title)
        if sel and l == sel then b.text:SetTextColor(0.95, 0.82, 0.48) else b.text:SetTextColor(0.91, 0.85, 0.69) end
        b:Show()
    end
    for i = #lists + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetHeight(4 + #lists * 20)
    menu:SetShown(#lists > 0)
end

local function rowText(line, it, r)
    local name, quality, icon = itemName(it.itemID)
    line.id = it.itemID
    line.icon:SetTexture(icon)
    line.name:SetText(name); line.name:SetTextColor(B()._qColor(quality))
    local bought = it.bought or 0
    line.vit = nil
    if it.vendor then
        line.r = nil
        line.vit = it
        line.sub:SetText("vendor item - click: buy at the auction house")
        line.top:SetText("|cffe5e3dc" .. it.n .. "|r")
        line.bottom:SetText(it.plan and money(it.plan * it.n) or "")
        line.bg:SetAlpha(0.5)
        return
    end
    line.r = r
    local parts = {}
    local u = S.Unit(r)
    if u then parts[#parts + 1] = money(u) .. " each" end
    if it.plan then parts[#parts + 1] = "plan " .. money(it.plan) end
    line.sub:SetText(table.concat(parts, " - "))
    local full = bought >= it.n
    line.top:SetText(string.format("%s%d / %d|r", full and "|cff9fdc8a" or "|cffe5e3dc", bought, it.n))
    local buying = B()._buying()
    local right
    if full then right = "|cff9fdc8aBought|r"
    elseif it.with and (r.need or 0) <= 0 then right = "|cffb0b0b0Waits for its crate|r"
    elseif buying and buying.row == r then right = "Buying..."
    elseif r.state == "price" then right = "..."
    elseif r.state == "none" then right = "not on sale"
    elseif S.Over(r) then right = "|cffff8c73Costs more than planned|r"
    else
        local cost, got = B().Cost(r, r.need)
        right = (got < r.need and string.format("Buy %d (all on sale) - ", got) or string.format("Buy %d - ", r.need)) .. money(cost)
    end
    line.bottom:SetText(right)
    line.bg:SetAlpha(full and 0.45 or 1)
end

-- draws the Shopping tab below `top` and returns the height it needs
function S.Render(panel, top)
    if not ui then build(panel) end
    ui:ClearAllPoints(); ui:SetPoint("TOPLEFT", 0, -top); ui:SetPoint("BOTTOMRIGHT")
    ui:Show()
    local l = S.Selected()
    local n = S.Count()
    local who = l and S.OwnerText(l)
    ui.dd.text:SetText(l and (who and (l.title .. " - for " .. who) or l.title) or "No shopping list")
    ui.dd.more:SetText(n > 0 and string.format("%d list%s", n, n == 1 and "" or "s") or "")
    ui.x:SetShown(l ~= nil)
    if S.menu:IsShown() then S.ShowMenu() end
    local y = 4
    if not l then
        for _, line in ipairs(ui.lines) do line:Hide() end
        ui.head:Hide(); ui.vTitle:Hide(); ui.more:Hide(); ui.big:Hide(); ui.hint:Hide()
        ui.empty:Show(); ui.empty:ClearAllPoints(); ui.empty:SetPoint("TOPLEFT", 16, -y)
        local done = S.lastDone and GetTime and (GetTime() - S.lastDone.at) < 10 and S.lastDone
        ui.empty:SetText((done and ("|cff9fdc8aEverything of " .. done.title .. " bought - list deleted.|r\n") or "")
            .. "No shopping list yet. Click a cell of the Profession Check (check bar hammer or /omq prof) or the bag button next to a recipe's reagents to make one.")
        return y + 50
    end
    ui.empty:Hide(); ui.head:Show(); ui.hint:Show(); ui.big:Show()
    ui.head:ClearAllPoints(); ui.head:SetPoint("TOPLEFT", 16, -y)
    local mail = ""
    if who then
        local any = false
        for _, it in ipairs(l.items) do if (it.bought or 0) > 0 then any = true end end
        mail = any and ("  |cff9fdc8aBought for " .. who .. " - send it by mail|r") or ("  For " .. who)
    end
    ui.head:SetText(string.format("%d item%s - you carry |cfff2d27a%s|r", #l.items, #l.items == 1 and "" or "s", money(GetMoney and GetMoney() or 0))
        .. mail .. (AH().Manual() and "  |cffff9933Paused - you use the game's window|r" or ""))
    y = y + 22
    -- everything in one scrolled list: the auction house rows, then the vendor title and the vendor rows
    local R = S.Rows()
    local entries = {}
    for _, r in ipairs(R) do entries[#entries + 1] = { it = r.item, r = r } end
    local vendor = {}
    for _, it in ipairs(l.items) do if it.vendor then vendor[#vendor + 1] = it end end
    if #vendor > 0 then
        entries[#entries + 1] = { title = true }
        for _, it in ipairs(vendor) do entries[#entries + 1] = { it = it } end
    end
    ui.total = #entries
    ui.offset = math.min(ui.offset, math.max(0, #entries - S.ROWS))
    ui.vTitle:Hide()
    local li = 0
    for i = ui.offset + 1, math.min(#entries, ui.offset + S.ROWS) do
        local e = entries[i]
        if e.title then
            ui.vTitle:ClearAllPoints(); ui.vTitle:SetPoint("TOPLEFT", 16, -(y + 4)); ui.vTitle:Show()
            y = y + 24
        else
            li = li + 1
            local line = ui.lines[li]
            line:ClearAllPoints(); line:SetPoint("TOPLEFT", 16, -y)
            rowText(line, e.it, e.r)
            line:Show()
            y = y + 40
        end
    end
    for i = li + 1, #ui.lines do ui.lines[i]:Hide(); ui.lines[i].r = nil; ui.lines[i].vit = nil; ui.lines[i].id = nil end
    if #entries > S.ROWS then
        ui.more:ClearAllPoints(); ui.more:SetPoint("TOPLEFT", 16, -y)
        ui.more:SetText(string.format("Mouse wheel: %d more", #entries - S.ROWS)); ui.more:Show()
        y = y + 16
    else ui.more:Hide() end
    -- the big button: how many clicks are left and what they cost
    local clicks, total = 0, 0
    for _, r in ipairs(R) do
        if (r.need or 0) > 0 and r.state == "ok" and r.offers and #r.offers > 0 and not S.Over(r) then
            clicks = clicks + 1
            total = total + (B().Cost(r, r.need))
        end
    end
    y = y + 6
    ui.big:ClearAllPoints(); ui.big:SetPoint("TOPLEFT", 16, -y)
    ui.big.flash:SetShown(not B()._buying() and AH().Flashing())
    local done = S.Done(l)
    ui.big.title:SetText((B()._buying() and "Buying...") or (done and "|cff9fdc8aEverything bought|r")
        or (clicks > 0 and string.format("Buy next - Click %d time%s", clicks, clicks == 1 and "" or "s"))
        or (S.Pending() and "Looking at the prices...") or "Nothing to buy right now")
    ui.big.price:SetText(clicks > 0 and money(total) or "")
    y = y + 48
    ui.hint:ClearAllPoints(); ui.hint:SetPoint("TOPLEFT", 16, -(y + 4))
    local recent = S.lastDone and GetTime and (GetTime() - S.lastDone.at) < 10 and S.lastDone
    ui.hint:SetText((recent and ("|cff9fdc8aEverything of " .. recent.title .. " bought - list deleted.|r ") or "")
        .. (done and "Auction house part bought - the list goes away once the vendor items are bought here too, X deletes it."
        or "Big button: next item, most expensive first, skips \"more than planned\" - left click on a row: buy it anyway"))
    return y + 36
end

function S.Hide()
    if ui then ui:Hide() end
    if S.menu then S.menu:Hide() end
end
