-- One More Quest: BiS Check tabs "Enchants" and "Consumables" (decision 882).
-- Enchants: one row per slot of my spec's BiS list (plus shoulders) with the best enchant and a cheaper one, the price
-- of the materials (or of the item: armor kit, scope, tradeable arcanum) from the scan, and whether the enchant is
-- already on the item I wear (green = best, yellow = the cheaper one, grey = another enchant, red = none).
-- Consumables: one row per effect group (no two rows give the same stat, rule 2026-11-13), the best item and a
-- cheaper one with prices, how many a raid evening of 3 hours takes and how many are in my bags. Explosives only for
-- engineers.
-- Clicks: the best (left part) or the cheaper (right part) goes onto the shopping list "BiS Enchants" or
-- "BiS Consumables" (Auction Helper): enchanter spells and soulbound arcanums as their materials (libram turn-in
-- at Lorekeeper Lydros), everything else as the item; consumables only what is missing in the bags. The buttons
-- at the bottom put every missing row on the list. Shift-click links the item in the chat.
-- Data: Data/BisExtras.lua (tests/bisx_gen.py).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local BX = {}
OMQ.BisExtras = BX

local ROW_H, MAX_ROWS = 22, 17
BX.MAX_ROWS = MAX_ROWS
BX.RAID_HOURS = 3

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function BC() return OMQ.BisCheck end
local function PC() return OMQ.ProfCheck end
local function EC() return OMQ.EnchantCheck end

BX.SLOT_LABEL = { mh = "Main hand", oh = "Off hand", ["2h"] = "Two-hand", ranged = "Ranged", head = "Head",
    neck = "Neck", shoulder = "Shoulder", back = "Back", chest = "Chest", wrist = "Wrist", hands = "Hands",
    legs = "Legs", feet = "Feet" }
BX.SLOT_ID = { mh = 16, oh = 17, ["2h"] = 16, ranged = 18, head = 1, neck = 2, shoulder = 3, back = 15, chest = 5,
    wrist = 9, hands = 10, legs = 7, feet = 8 }
BX.SLOT_ORDER = { "mh", "2h", "oh", "ranged", "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "legs", "feet" }
local ARMOR = { head = true, neck = true, shoulder = true, back = true, chest = true, wrist = true, hands = true,
    legs = true, feet = true }

----------------------------------------------------------------------
-- Names, icons, prices
----------------------------------------------------------------------
local function money(c)
    if PC() and PC().Money then return PC().Money(c) end
    return math.floor(c + 0.5) .. "c"
end
function BX.PriceText(total, missing)
    if EC() and EC().PriceText then return EC().PriceText(total, missing) end
    if total <= 0 and missing > 0 then return "?" end
    return money(total)
end
local function itemName(id)
    if PC() and PC().ItemName then return PC().ItemName(id) end
    return "item " .. id
end
local function itemIcon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if f then local ok, ic = pcall(f, id); if ok and ic then return ic end end
    return 134400
end
local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, ic = pcall(C_Spell.GetSpellTexture, id)
        if ok and ic then return ic end
    end
    if GetSpellTexture then local ok, ic = pcall(GetSpellTexture, id); if ok and ic then return ic end end
    return 135913
end
function BX.Price(itemID)
    if PC() and PC().Price then return PC().Price(itemID) end
    return nil
end
local function bagCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return 0 end
    local ok, n = pcall(f, id)
    return (ok and tonumber(n) and not isSecret(n)) and tonumber(n) or 0
end
BX.BagCount = bagCount

----------------------------------------------------------------------
-- Enchants
----------------------------------------------------------------------
-- key > 0 = enchanter spell, key < 0 = item (-itemID)
function BX.IsItem(key) return key and key < 0 end
function BX.EnchantName(key)
    if not key then return "" end
    if key < 0 then return itemName(-key) end
    if EC() and EC().Name then return EC().Name(key) end
    return "enchant " .. key
end
function BX.EnchantIcon(key)
    if key < 0 then return itemIcon(-key) end
    return spellIcon(key)
end
-- the materials of an enchantment: { { itemID, n }, ... } or nil (= buy the item itself)
function BX.EnchantMats(key)
    local extra = (OMQ.BisEnchantMats or {})[key]
    if extra then
        local out = {}
        for k = 1, #extra - 1, 2 do out[#out + 1] = { itemID = extra[k], n = extra[k + 1] } end
        return out
    end
    if key > 0 and EC() and EC().Mats then return EC().Mats(key) end
    return nil
end
-- price of one enchantment: total, missing prices, what is bought { { itemID, n } }
function BX.EnchantCost(key)
    if (OMQ.BisEnchantRep or {})[key] then return 0, 1, {} end
    local buy = BX.EnchantMats(key) or (key < 0 and { { itemID = -key, n = 1 } }) or {}
    local total, missing = 0, 0
    for _, m in ipairs(buy) do
        local each = BX.Price(m.itemID)
        if each then total = total + each * m.n else missing = missing + 1 end
    end
    if #buy == 0 then missing = 1 end
    return total, missing, buy
end

-- the slots of my BiS list (weapons as the list has them) plus every armor slot that takes an enchant
local function listSlots(spec, kind)
    local have = {}
    for _, e in ipairs(spec and spec[kind or "B"] or {}) do have[e[1]] = true end
    return have
end

-- the rows of the Enchants tab: { slot, label, best, alt, none }
function BX.EnchantRows(spec, kind)
    local data = spec and (OMQ.BisEnchants or {})[spec.key]
    if not data then return {} end
    local by = {}
    for _, e in ipairs(data) do by[e[1]] = e end
    local have = listSlots(spec, kind)
    local out = {}
    for _, slot in ipairs(BX.SLOT_ORDER) do
        local e = by[slot]
        local wanted = ARMOR[slot] or have[slot]
        if not e and wanted and (slot == "2h" or slot == "mh") then e = by[slot == "2h" and "mh" or "2h"] end
        if wanted and slot == "oh" and not have.oh then wanted = false end
        if wanted and (slot == "2h" or slot == "mh") and not have[slot] then wanted = false end
        if wanted and slot == "ranged" and not have.ranged then wanted = false end
        if wanted and e then
            local best = e[2][1]
            local alt = e[3][1] or e[2][2]
            out[#out + 1] = { slot = slot, label = BX.SLOT_LABEL[slot], best = best, alt = alt }
        elseif wanted and slot == "shoulder" then
            out[#out + 1] = { slot = slot, label = BX.SLOT_LABEL[slot], none = true }
        end
    end
    return out
end

-- the enchantment id on the item I wear in a slot: number, 0 = none, nil = nothing worn / unknown
function BX.WornEnchant(slot)
    local id = BX.SLOT_ID[slot]
    if not (id and GetInventoryItemLink) then return nil end
    local ok, link = pcall(GetInventoryItemLink, "player", id)
    if not ok or type(link) ~= "string" or isSecret(link) then return nil end
    local e = link:match("item:%-?%d+:(%-?%d*)")
    return tonumber(e) or 0
end
-- "best", "alt", "other", "none", "empty" (no item in the slot)
function BX.EnchantStatus(r)
    if r.none then return "na" end
    local e = BX.WornEnchant(r.slot)
    if e == nil then return "empty" end
    if e == 0 then return "none" end
    local ids = OMQ.BisEnchantIds or {}
    if r.best and ids[r.best] == e then return "best" end
    if r.alt and ids[r.alt] == e then return "alt" end
    return "other"
end
BX.ENCHANT_STATE = {
    best = { "best", 0.25, 0.88, 0.38 }, alt = { "cheaper", 1, 0.82, 0 }, other = { "other", 0.62, 0.62, 0.62 },
    none = { "missing", 0.9, 0.35, 0.3 }, empty = { "", 1, 1, 1 }, na = { "", 1, 1, 1 },
}

----------------------------------------------------------------------
-- Consumables
----------------------------------------------------------------------
function BX.Engineer()
    local mine = PC() and PC().Mine and PC().Mine() or {}
    return mine[202] ~= nil
end
-- how many pieces a raid evening of 3 hours takes
function BX.Amount(group, item, specKey)
    local g = (OMQ.BisConsGroups or {})[group] or { group, 1 }
    local n = g[2] or 1
    local dur = (OMQ.BisConsDuration or {})[item]
    if dur and dur > 0 then n = math.min(6, math.ceil(BX.RAID_HOURS * 60 / dur)) end
    if g[3] and (OMQ.BisConsDual or {})[specKey] then n = n * 2 end
    return n
end
-- the rows of the Consumables tab: { group, label, best, alt, amount }
function BX.ConsRows(spec, engineer)
    local data = spec and (OMQ.BisConsumables or {})[spec.key]
    if not data then return {} end
    local eng = OMQ.BisConsEngineer or {}
    local out = {}
    for _, e in ipairs(data) do
        local best, alt = e[2], (e[3] ~= 0) and e[3] or nil
        if not engineer and alt and eng[alt] then alt = nil end
        if not engineer and eng[best] then best, alt = alt, nil end
        if best then
            local g = (OMQ.BisConsGroups or {})[e[1]] or { e[1] }
            out[#out + 1] = { group = e[1], label = g[1], best = best, alt = alt,
                amount = BX.Amount(e[1], best, spec.key), altAmount = alt and BX.Amount(e[1], alt, spec.key) or nil }
        end
    end
    return out
end

----------------------------------------------------------------------
-- Shopping lists
----------------------------------------------------------------------
BX.ENCH_LIST, BX.ENCH_TITLE = "bisench", "BiS Enchants"
BX.CONS_LIST, BX.CONS_TITLE = "biscons", "BiS Consumables"

local note = ""
function BX.Note() return note end
function BX.SetNote(s) note = s or ""; if BC() and BC().Render then BC():Render() end end

local function addItems(key, title, items, mark, markValue)
    local S = OMQ.Shopping
    if not (S and S.AddItem) then return nil, "no shopping list" end
    local l = S.Find(key)
    if l and l.bx and l.bx[mark] == markValue then return nil, "already" end
    for _, m in ipairs(items) do
        l = S.AddItem(key, title, m.itemID, m.n, BX.Price(m.itemID)) or l
    end
    if not l then return nil, "nothing" end
    l.bx = l.bx or {}
    l.bx[mark] = markValue
    if S.Select then S.Select(key) end
    return l
end

-- puts one enchantment (r.best or r.alt) on the list "BiS Enchants"; returns the list or nil, why
function BX.ShopEnchant(r, which)
    local key = r and r[which or "best"]
    if not key then return nil, "none" end
    local name = BX.EnchantName(key)
    local rep = (OMQ.BisEnchantRep or {})[key]
    if rep then BX.SetNote(name .. ": " .. rep .. " - it cannot be bought."); return nil, "rep" end
    local _, _, buy = BX.EnchantCost(key)
    if #buy == 0 then BX.SetNote(name .. " has no materials."); return nil, "no materials" end
    local l, why = addItems(BX.ENCH_LIST, BX.ENCH_TITLE, buy, r.slot, key)
    if why == "already" then BX.SetNote(name .. " (" .. r.label .. ") is already on the shopping list \"BiS Enchants\".")
    elseif not l then BX.SetNote("No shopping list available.")
    elseif (OMQ.BisEnchantMats or {})[key] and key < 0 then
        BX.SetNote(name .. ": libram and materials are on the shopping list \"BiS Enchants\" - turn them in at "
            .. (OMQ.BisEnchantLibram and OMQ.BisEnchantLibram.name or "Lorekeeper Lydros") .. " (Dire Maul West).")
    else BX.SetNote(name .. " (" .. r.label .. ") is on the shopping list \"BiS Enchants\" (Auction Helper).") end
    return l, why
end

-- puts the missing pieces of one consumable row on the list "BiS Consumables"
function BX.ShopCons(r, which)
    local id = r and r[which or "best"]
    if not id then return nil, "none" end
    local amount = (which == "alt") and (r.altAmount or r.amount) or r.amount
    local need = amount - bagCount(id)
    local name = itemName(id)
    if need <= 0 then BX.SetNote(name .. ": you have enough in your bags."); return nil, "enough" end
    local l, why = addItems(BX.CONS_LIST, BX.CONS_TITLE, { { itemID = id, n = need } }, r.group, id)
    if why == "already" then BX.SetNote(name .. " is already on the shopping list \"BiS Consumables\".")
    elseif not l then BX.SetNote("No shopping list available.")
    else BX.SetNote(string.format("%d x %s on the shopping list \"BiS Consumables\" (Auction Helper).", need, name)) end
    return l, why
end

-- true when this slot/group already went onto the list (with any choice)
local function marked(key, mark)
    local l = OMQ.Shopping and OMQ.Shopping.Find and OMQ.Shopping.Find(key)
    return l and l.bx and l.bx[mark] ~= nil
end

-- every row that is not done yet: enchants not already the best (or the cheaper with "alt"), consumables missing in the bags
function BX.ShopAll(tab, which, spec, kind)
    local n = 0
    if tab == "ench" then
        for _, r in ipairs(BX.EnchantRows(spec, kind)) do
            local st = BX.EnchantStatus(r)
            local done = st == "best" or (which == "alt" and st == "alt")
            local key = r[which] or r.best
            if not done and key and not (OMQ.BisEnchantRep or {})[key] and not marked(BX.ENCH_LIST, r.slot) then
                local l = BX.ShopEnchant({ slot = r.slot, label = r.label, best = key }, "best")
                if l then n = n + 1 end
            end
        end
        note = (n > 0) and string.format("%d enchant%s put on the shopping list \"BiS Enchants\".", n, n == 1 and "" or "s")
            or "Nothing to add: every enchant is on your gear or already on the list."
    else
        for _, r in ipairs(BX.ConsRows(spec, BX.Engineer())) do
            local id = r[which] or r.best
            local l = (not marked(BX.CONS_LIST, r.group)) and BX.ShopCons({ group = r.group, best = id, amount = (which == "alt" and r.altAmount) or r.amount }, "best")
            if l then n = n + 1 end
        end
        note = (n > 0) and string.format("%d consumable%s put on the shopping list \"BiS Consumables\".", n, n == 1 and "" or "s")
            or "Nothing to add: you have enough or it is already on the list."
    end
    BX.SetNote(note)
    return n
end

----------------------------------------------------------------------
-- Window part (inside the BiS Check window)
----------------------------------------------------------------------
local frames, foot, heads, totalFs, noteFs, allBest, allAlt
local view = {}

local function cellTip(self)
    local key, kind = self.key, self.kind
    if type(key) ~= "number" or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if kind == "ench" and key > 0 then
        if EC() and EC().FillTooltip and OMQ.ProfSkillUp and OMQ.ProfSkillUp[key] then EC().FillTooltip(GameTooltip, key)
        elseif GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(key) end
    else
        local id = (kind == "ench") and -key or key
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) else GameTooltip:SetHyperlink("item:" .. id) end
    end
    if kind == "ench" then
        local total, missing, buy = BX.EnchantCost(key)
        local rep = (OMQ.BisEnchantRep or {})[key]
        GameTooltip:AddLine(" ")
        if rep then
            GameTooltip:AddLine("BiS Check: " .. rep .. " - cannot be bought", 1, 0.82, 0, true)
        else
            GameTooltip:AddDoubleLine("BiS Check: price", BX.PriceText(total, missing), 1, 0.82, 0, 1, 1, 1)
            if key < 0 and (OMQ.BisEnchantMats or {})[key] then
                GameTooltip:AddLine("Soulbound: turn in the libram and these materials at Lorekeeper Lydros (Dire Maul West).", 0.8, 0.8, 0.8, true)
                for _, m in ipairs(buy) do GameTooltip:AddLine(string.format("  %d x %s", m.n, itemName(m.itemID)), 0.9, 0.9, 0.9) end
            end
            GameTooltip:AddLine("Click: put it on the shopping list \"BiS Enchants\"", 0.6, 0.8, 1)
        end
    else
        local each = BX.Price(key)
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("BiS Check: price", each and money(each) or "?", 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddLine(string.format("For a raid evening: %d, in your bags: %d", self.amount or 0, bagCount(key)), 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Click: put the missing pieces on the shopping list \"BiS Consumables\"", 0.6, 0.8, 1)
    end
    GameTooltip:AddLine("Shift+click: link it in the chat", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end

local function linkOf(kind, key)
    if kind == "ench" and key > 0 then
        if C_Spell and C_Spell.GetSpellLink then local ok, l = pcall(C_Spell.GetSpellLink, key); if ok then return l end end
        return GetSpellLink and GetSpellLink(key)
    end
    local id = (kind == "ench") and -key or key
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if f then local ok, _, l = pcall(f, id); if ok then return l end end
    return nil
end
function BX.Click(cell)
    if not (cell and type(cell.key) == "number") then return end
    if IsShiftKeyDown and IsShiftKeyDown() then
        local l = linkOf(cell.kind, cell.key)
        if l and HandleModifiedItemClick then HandleModifiedItemClick(l) end
        return "link"
    end
    if cell.kind == "ench" then return BX.ShopEnchant(cell.row, cell.which)
    else return BX.ShopCons(cell.row, cell.which) end
end

local function makeCell(parent, x, w)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(w, ROW_H)
    c:SetPoint("LEFT", x, 0)
    c.hl = c:CreateTexture(nil, "HIGHLIGHT"); c.hl:SetAllPoints(); c.hl:SetColorTexture(1, 1, 1, 0.08)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(18, 18); c.icon:SetPoint("LEFT", 0, 0)
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.name:SetPoint("LEFT", 22, 0); c.name:SetWidth(w - 22 - 62); c.name:SetJustifyH("LEFT")
    if c.name.SetWordWrap then c.name:SetWordWrap(false) end
    c.price = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.price:SetPoint("RIGHT", -2, 0); c.price:SetWidth(60); c.price:SetJustifyH("RIGHT")
    c:RegisterForClicks("LeftButtonUp")
    c:SetScript("OnClick", function(self) BX.Click(self) end)
    c:SetScript("OnEnter", cellTip)
    c:SetScript("OnLeave", untip)
    return c
end

function BX.Build(win, W)
    frames = {}
    for i = 1, MAX_ROWS do
        local f = CreateFrame("Frame", nil, win)
        f:SetSize(W - 28, ROW_H)
        f.label = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.label:SetPoint("LEFT", 0, 0); f.label:SetWidth(88); f.label:SetJustifyH("LEFT")
        if f.label.SetWordWrap then f.label:SetWordWrap(false) end
        f.best = makeCell(f, 90, 214)
        f.alt = makeCell(f, 308, 200)
        f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.info:SetPoint("RIGHT", -2, 0); f.info:SetWidth(62); f.info:SetJustifyH("RIGHT")
        f:Hide()
        frames[i] = f
    end
    BX._frames = frames
    foot = CreateFrame("Frame", nil, win)
    foot:SetSize(W - 28, 14)
    heads = {}
    for i, x in ipairs({ 0, 90, 308, W - 28 - 62 }) do
        local fs = foot:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetPoint("LEFT", x, 0); fs:SetWidth(i == 4 and 62 or 200); fs:SetJustifyH(i == 4 and "RIGHT" or "LEFT")
        heads[i] = fs
    end
    totalFs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totalFs:SetJustifyH("LEFT"); totalFs:SetWidth(W - 260)
    allBest = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    allBest:SetSize(110, 20); allBest:SetText("All best")
    allAlt = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    allAlt:SetSize(110, 20); allAlt:SetText("All cheaper")
    allBest:SetScript("OnClick", function() BX.ShopAll(view.tab, "best", BC().Current(), BC().ListKind()) end)
    allAlt:SetScript("OnClick", function() BX.ShopAll(view.tab, "alt", BC().Current(), BC().ListKind()) end)
    noteFs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteFs:SetWidth(W - 28); noteFs:SetJustifyH("LEFT"); noteFs:SetTextColor(0.5, 0.9, 0.5)
end

function BX.Hide()
    if not frames then return end
    for _, f in ipairs(frames) do f:Hide() end
    foot:Hide(); totalFs:Hide(); allBest:Hide(); allAlt:Hide(); noteFs:Hide()
end

local function fillCell(c, kind, key, row, which, amount)
    c.kind, c.key, c.row, c.which, c.amount = kind, key, row, which, amount
    if not key then c:Hide(); return nil end
    if kind == "ench" then
        c.icon:SetTexture(BX.EnchantIcon(key))
        local name = BX.EnchantName(key):gsub("^[^%-]+ %- ", "")     -- "Enchant Cloak - Agility" -> "Agility"
        c.name:SetText(name)
        local total, missing = BX.EnchantCost(key)
        c.price:SetText((OMQ.BisEnchantRep or {})[key] and "|cff8a8f99rep|r" or BX.PriceText(total, missing))
        c:Show()
        return name, total, missing
    end
    c.icon:SetTexture(itemIcon(key))
    local name = itemName(key)
    c.name:SetText(string.format("%s |cff8a8f99x%d|r", name, amount or 1))
    local each = BX.Price(key)
    c.price:SetText(each and money(each) or "|cff8a8f99?|r")
    c:Show()
    return name, each
end

-- draws the tab below y (negative), returns the new y
function BX.Render(win, tab, spec, kind, y)
    if not frames then return y end
    view = { tab = tab, rows = {} }
    BX._view = view
    local list
    if tab == "ench" then list = BX.EnchantRows(spec, kind) else list = BX.ConsRows(spec, BX.Engineer()) end
    foot:ClearAllPoints(); foot:SetPoint("TOPLEFT", 14, y)
    local H = (tab == "ench") and { "Slot", "Best enchant", "Cheaper", "On gear" } or { "Effect", "Best", "Cheaper", "In bags" }
    for i = 1, 4 do heads[i]:SetText(H[i]) end
    foot:Show()
    y = y - 16
    local sumBest, sumAlt, missBest, missAlt = 0, 0, 0, 0
    for i = 1, MAX_ROWS do
        local f, r = frames[i], list[i]
        if r then
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", 14, y)
            y = y - ROW_H
            f.label:SetText(r.label)
            local vr = { label = r.label }
            if tab == "ench" then
                if r.none then
                    f.best.kind, f.best.key = nil, nil
                    f.best:Show(); f.best.icon:SetTexture(nil); f.best.price:SetText("")
                    f.best.name:SetText("|cff8a8f99no shoulder enchant in Forever yet|r")
                    f.alt:Hide()
                    f.info:SetText("")
                    vr.none = true
                else
                    local st = BX.EnchantStatus(r)
                    local s = BX.ENCHANT_STATE[st] or BX.ENCHANT_STATE.empty
                    local bn, bt, bm = fillCell(f.best, "ench", r.best, r, "best")
                    local an, at, am = fillCell(f.alt, "ench", r.alt, r, "alt")
                    f.info:SetText(s[1]); f.info:SetTextColor(s[2], s[3], s[4])
                    if st ~= "best" then
                        sumBest = sumBest + (bt or 0); missBest = missBest + ((bm or 0) > 0 and 1 or 0)
                        if st ~= "alt" then
                            local ct, cm = at, am
                            if not r.alt then ct, cm = bt, bm end
                            sumAlt = sumAlt + (ct or 0); missAlt = missAlt + ((cm or 0) > 0 and 1 or 0)
                        end
                    end
                    vr.best, vr.alt, vr.state, vr.bestName, vr.altName = r.best, r.alt, st, bn, an
                end
            else
                local bn, be = fillCell(f.best, "cons", r.best, r, "best", r.amount)
                local an, ae = fillCell(f.alt, "cons", r.alt, r, "alt", r.altAmount)
                local have = bagCount(r.best) + (r.alt and bagCount(r.alt) or 0)
                f.info:SetText(tostring(have))
                if have >= r.amount then f.info:SetTextColor(0.25, 0.88, 0.38) else f.info:SetTextColor(1, 1, 1) end
                local needB = math.max(0, r.amount - bagCount(r.best))
                if be then sumBest = sumBest + be * needB elseif needB > 0 then missBest = missBest + 1 end
                local cid, ce, camt = r.alt or r.best, r.alt and ae or be, r.alt and r.altAmount or r.amount
                local needA = math.max(0, camt - bagCount(cid))
                if ce then sumAlt = sumAlt + ce * needA elseif needA > 0 then missAlt = missAlt + 1 end
                vr.best, vr.alt, vr.amount, vr.have, vr.bestName, vr.altName = r.best, r.alt, r.amount, have, bn, an
            end
            view.rows[#view.rows + 1] = vr
            f:Show()
        else
            f:Hide()
        end
    end
    if #list == 0 then heads[1]:SetText("No list for this spec."); for i = 2, 4 do heads[i]:SetText("") end end
    y = y - 6
    allAlt:ClearAllPoints(); allAlt:SetPoint("TOPRIGHT", win, "TOPRIGHT", -14, y)
    allBest:ClearAllPoints(); allBest:SetPoint("RIGHT", allAlt, "LEFT", -4, 0)
    allBest:Show(); allAlt:Show()
    local what = (tab == "ench") and "Missing enchants" or "For one raid evening"
    view.total = string.format("%s: best %s, cheaper %s", what, BX.PriceText(sumBest, missBest), BX.PriceText(sumAlt, missAlt))
    totalFs:ClearAllPoints(); totalFs:SetPoint("TOPLEFT", 14, y - 4)
    totalFs:SetText(view.total); totalFs:Show()
    y = y - 26
    noteFs:ClearAllPoints(); noteFs:SetPoint("TOPLEFT", 14, y)
    noteFs:SetText(note); noteFs:Show()
    if note ~= "" then y = y - 18 end
    view.note = note
    return y
end
function BX.ClearNote() note = "" end
