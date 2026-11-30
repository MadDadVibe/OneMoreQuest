-- One More Quest: Enchant Check (decision 815). A check bar icon (next to the Profession Check) or /omq enchant opens
-- a window with every enchantment of the enchanter in WoW Forever (Data/Enchants.lua, tests/enchants_gen.py), in the
-- slot categories of the enchanter window (Weapon, Two-Hand Weapon, Shield, Off-Hand, Chest, Cloak, Bracer, Gloves,
-- Boots, Necklace). A category header folds it in and out; inside, the enchantments are sorted by the skill they need.
-- A row: a tick when this character knows the enchantment, its name (from the game, so German and English clients
-- both work), the skill it needs, the price of its materials and a bag button.
-- Price: the materials (Data/ProfSkillUp.lua) at the cheapest price OMQ knows (auction scan or vendor, PC.Price, the
-- same as the Profession Check). A material nobody knows the price of is never guessed: the row shows the known sum
-- and a grey "+?". Runed rods are tools, not materials, and never count.
-- Hover: the game's tooltip of the enchantment, below it the materials with their prices.
-- Bag button: click = the materials of 1 enchantment onto the shopping list (Auction Helper, Shopping tab), shift-click
-- = 5, every further click adds to the same list "Craft: <name> xN" - the same list as the bag button in the
-- profession window (decision 651, key "craft:<recipe spell>"). Vendor items go below "Buy at a vendor".
-- Mouse wheel scrolls the list. No chat lines: a short note in the window says what happened.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local EC = {}
OMQ.EnchantCheck = EC

local GOLD = { 0.89, 0.71, 0.29 }
local W, ROW_H, MAX_ROWS = 520, 20, 22
EC.MAX_ROWS = MAX_ROWS
EC.SHIFT_COUNT = 5

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function PC() return OMQ.ProfCheck end

local function store()
    OMQDB = OMQDB or {}
    OMQDB.enchantCheck = OMQDB.enchantCheck or {}
    local st = OMQDB.enchantCheck
    st.closed = st.closed or {}                   -- category key -> true while folded in (per account)
    return st
end

----------------------------------------------------------------------
-- Data
----------------------------------------------------------------------
-- the materials of one enchantment: { { itemID, n }, ... } (nil when the recipe is not known to OMQ)
function EC.Mats(spell)
    local r = (OMQ.ProfSkillUp or {})[spell]
    if not r or type(r[4]) ~= "table" then return nil end
    local items = {}
    for k = 1, #r[4] - 1, 2 do items[#items + 1] = { itemID = r[4][k], n = r[4][k + 1] } end
    return items
end

-- the price of one enchantment: total (copper, known part), missing (number of materials without price),
-- lines = { { itemID, n, each, from } }
function EC.Cost(spell)
    local mats = EC.Mats(spell) or {}
    local total, missing, lines = 0, 0, {}
    for _, m in ipairs(mats) do
        local each, from
        if PC() and PC().Price then each, from = PC().Price(m.itemID) end
        if each then total = total + each * m.n else missing = missing + 1 end
        lines[#lines + 1] = { itemID = m.itemID, n = m.n, each = each, from = from }
    end
    return total, missing, lines
end

function EC.Name(spell)
    if PC() and PC().RecipeName then return PC().RecipeName(spell) end
    if C_Spell and C_Spell.GetSpellName then
        local ok, v = pcall(C_Spell.GetSpellName, spell)
        if ok and type(v) == "string" and not isSecret(v) and v ~= "" then return v end
    end
    return "enchant " .. tostring(spell)
end

function EC.Known(spell)
    local SR = OMQ.SkillRoute
    if SR and SR.Known then
        local ok, v = pcall(SR.Known, spell)
        if ok then return v == true end
    end
    if IsPlayerSpell then
        local ok, v = pcall(IsPlayerSpell, spell)
        return ok and v == true
    end
    return false
end

local function money(c)
    if PC() and PC().Money then return PC().Money(c) end
    return math.floor(c + 0.5) .. "c"
end
-- the price text of a row: gold rounded to silver, a grey "+?" when prices are missing
function EC.PriceText(total, missing)
    if total <= 0 and missing > 0 then return "|cff8a8f99?|r" end
    local c = total >= 10000 and math.floor(total / 100 + 0.5) * 100 or total
    local t = money(c)
    if missing > 0 then t = t .. " |cff8a8f99+?|r" end
    return t
end

function EC.Categories() return OMQ.Enchants or {} end

-- the flat list the window shows: { head = cat } and { spell, skill, cat } rows of the open categories
function EC.Entries()
    local closed = store().closed
    local out = {}
    for _, c in ipairs(EC.Categories()) do
        out[#out + 1] = { head = true, key = c[1], label = c[2], n = #c[3], closed = closed[c[1]] and true or false }
        if not closed[c[1]] then
            for _, e in ipairs(c[3]) do out[#out + 1] = { spell = e[1], skill = e[2], cat = c[1] } end
        end
    end
    return out
end

function EC.Fold(key)
    local closed = store().closed
    closed[key] = (not closed[key]) or nil
    EC.Render()
end

----------------------------------------------------------------------
-- Shopping list
----------------------------------------------------------------------
local note = ""
local function setNote(msg) note = msg or ""; if EC._noteFs then EC._noteFs:SetText(note) end end
EC.SetNote = setNote
function EC.Note() return note end

function EC.ShopKey(spell) return "craft:" .. tostring(spell) end   -- the same list as the profession window (651)
function EC.Listed(spell)
    local S = OMQ.Shopping
    local l = S and S.Find and S.Find(EC.ShopKey(spell))
    return l and l.crafts or 0
end
-- adds the materials of n enchantments; returns the list or nil, why
function EC.Shop(spell, shift)
    local S = OMQ.Shopping
    if not (S and S.AddCrafts) then setNote("No shopping list available."); return nil, "no shopping list" end
    local mats = EC.Mats(spell)
    local name = EC.Name(spell)
    if not mats or #mats == 0 then setNote(name .. " has no materials."); return nil, "no materials" end
    local n = shift and EC.SHIFT_COUNT or 1
    local l = S.AddCrafts(EC.ShopKey(spell), name, mats, n)
    setNote(string.format("%s: +%d (%d on the shopping list, Auction Helper)", name, n, l and l.crafts or n))
    return l
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local win, sub, rows, noteFs
local offset = 0
local view = {}

local function itemName(id)
    if PC() and PC().ItemName then return PC().ItemName(id) end
    return "item " .. id
end

function EC.FillTooltip(tt, spell)
    if tt.SetSpellByID then tt:SetSpellByID(spell)
    else tt:SetHyperlink("enchant:" .. spell) end
    local total, missing, lines = EC.Cost(spell)
    tt:AddLine(" ")
    tt:AddDoubleLine("Enchant Check: materials", EC.PriceText(total, missing), 1, 0.82, 0, 1, 1, 1)
    for _, l in ipairs(lines) do
        local right
        if l.each then
            right = money(l.each * l.n) .. (l.from == "vendor" and " |cff8a8f99(vendor)|r" or "")
        else
            right = "|cff8a8f99no price|r"
        end
        tt:AddDoubleLine(string.format("%d x %s", l.n, itemName(l.itemID)), right, 0.9, 0.9, 0.9, 1, 1, 1)
    end
    if missing > 0 then tt:AddLine("No price known for " .. missing .. " material" .. (missing == 1 and "" or "s") .. " (scan the auction house).", 0.6, 0.6, 0.6, true) end
    if EC.Known(spell) then tt:AddLine("You know this enchantment.", 0.25, 0.88, 0.38) end
    tt:Show()
end

local function rowTip(self)
    if not (self.e and self.e.spell and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    EC.FillTooltip(GameTooltip, self.e.spell)
end
local function shopTip(self)
    local e = self.row and self.row.e
    if not (e and e.spell and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Shopping list")
    GameTooltip:AddLine("Click: add the materials for 1 enchantment", 1, 1, 1, true)
    GameTooltip:AddLine("Shift-click: add the materials for " .. EC.SHIFT_COUNT, 1, 1, 1, true)
    local n = EC.Listed(e.spell)
    if n > 0 then GameTooltip:AddLine(string.format("On the list: %d (Auction Helper, Shopping tab)", n), 0.62, 0.86, 0.54, true) end
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end

function EC.Scroll(delta)
    local n = #EC.Entries()
    offset = math.max(0, math.min(math.max(0, n - MAX_ROWS), offset - (delta or 0) * 3))
    EC.Render()
end
function EC.Offset() return offset end

local function build()
    win = CreateFrame("Frame", "OneMoreQuestEnchantWindow", UIParent)
    win:SetSize(W, 120 + MAX_ROWS * ROW_H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if win.EnableMouseWheel then win:EnableMouseWheel(true) end
    win:SetScript("OnMouseWheel", function(_, d) EC.Scroll(d) end)
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Enchant Check")
    sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 14, -36)
    sub:SetWidth(W - 28)
    sub:SetJustifyH("LEFT")
    sub:SetTextColor(0.62, 0.62, 0.62)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() EC:Close() end)
    rows = {}
    EC._rows = rows
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(W - 28, ROW_H)
        r:SetPoint("TOPLEFT", 14, -56 - (i - 1) * ROW_H)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.08)
        r.tick = r:CreateTexture(nil, "ARTWORK")
        r.tick:SetSize(14, 14); r.tick:SetPoint("LEFT", 2, 0)
        r.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 20, 0); r.name:SetWidth(280); r.name:SetJustifyH("LEFT")
        r.skill = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.skill:SetPoint("LEFT", 304, 0); r.skill:SetWidth(40); r.skill:SetJustifyH("RIGHT")
        r.skill:SetTextColor(0.62, 0.62, 0.62)
        r.price = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.price:SetPoint("RIGHT", -28, 0); r.price:SetWidth(120); r.price:SetJustifyH("RIGHT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        local b = CreateFrame("Button", nil, r)
        b.row = r
        b:SetSize(18, 18); b:SetPoint("RIGHT", -2, 0)
        local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetAllPoints(); ic:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
        local bhl = b:CreateTexture(nil, "HIGHLIGHT"); bhl:SetAllPoints(); bhl:SetColorTexture(1, 1, 1, 0.2)
        b:SetScript("OnClick", function(self)
            local e = self.row and self.row.e
            if not (e and e.spell) then return end
            local shift = IsShiftKeyDown and IsShiftKeyDown() and true or false
            local ok, err = pcall(EC.Shop, e.spell, shift)
            if not ok then OMQ:Error("enchant shop", err) end
            if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then shopTip(self) end
        end)
        b:SetScript("OnEnter", shopTip)
        b:SetScript("OnLeave", untip)
        r.shop = b
        r:RegisterForClicks("LeftButtonUp")
        r:SetScript("OnClick", function(self) if self.e and self.e.head then EC.Fold(self.e.key) end end)
        r:SetScript("OnEnter", rowTip)
        r:SetScript("OnLeave", untip)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, d) EC.Scroll(d) end)
        rows[i] = r
    end
    noteFs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteFs:SetPoint("BOTTOMLEFT", 14, 12)
    noteFs:SetWidth(W - 28); noteFs:SetJustifyH("LEFT")
    noteFs:SetTextColor(0.5, 0.9, 0.5)
    EC._noteFs = noteFs
    -- only events the client knows (LEARNED_SPELL_IN_TAB does not exist on Forever, fix 817)
    for _, ev in ipairs({ "GET_ITEM_INFO_RECEIVED", "SPELLS_CHANGED" }) do pcall(win.RegisterEvent, win, ev) end
    local pending = false
    win:SetScript("OnEvent", function()
        if not win:IsShown() or pending then return end
        pending = true
        C_Timer.After(0.3, function()
            pending = false
            if not win:IsShown() then return end
            EC.Render()
            -- a material name arrived: redraw the open tooltip of a row
            if GameTooltip and GameTooltip.IsOwned then
                for _, r in ipairs(rows) do
                    if r:IsShown() and r.e and r.e.spell and GameTooltip:IsOwned(r) then rowTip(r) end
                end
            end
        end)
    end)
    win:Hide()
end

function EC.Render()
    if not win then return end
    local list = EC.Entries()
    offset = math.max(0, math.min(offset, math.max(0, #list - MAX_ROWS)))
    view = { rows = {}, offset = offset, total = #list }
    EC._view = view
    local nAll, nKnown = 0, 0
    for _, c in ipairs(EC.Categories()) do
        for _, e in ipairs(c[3]) do nAll = nAll + 1; if EC.Known(e[1]) then nKnown = nKnown + 1 end end
    end
    for i = 1, MAX_ROWS do
        local f, e = rows[i], list[offset + i]
        f.e = e
        if not e then
            f:Hide()
        elseif e.head then
            f.tick:Hide(); f.shop:Hide()
            f.name:SetText((e.closed and "+ " or "- ") .. e.label .. " |cff8a8f99(" .. e.n .. ")|r")
            f.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            f.skill:SetText(""); f.price:SetText("")
            f:Show()
            view.rows[#view.rows + 1] = { head = e.key, text = (e.closed and "+ " or "- ") .. e.label }
        else
            local known = EC.Known(e.spell)
            local total, missing = EC.Cost(e.spell)
            local name = EC.Name(e.spell)
            local price = EC.PriceText(total, missing)
            if known then f.tick:Show() else f.tick:Hide() end
            f.name:SetText(name)
            if known then f.name:SetTextColor(1, 1, 1) else f.name:SetTextColor(0.75, 0.75, 0.75) end
            f.skill:SetText(tostring(e.skill))
            f.price:SetText(price)
            f.shop:Show()
            f:Show()
            view.rows[#view.rows + 1] = { spell = e.spell, name = name, skill = e.skill, price = price, known = known,
                total = total, missing = missing }
        end
    end
    local P = OMQ.Prices
    local at = P and P.ScannedAt and P.ScannedAt()
    local scan = at and ("auction scan " .. date("%d.%m. %H:%M", at)) or "no auction scan yet"
    view.sub = string.format("%d enchantments, %d known - prices: %s - mouse wheel scrolls", nAll, nKnown, scan)
    sub:SetText(view.sub)
    noteFs:SetText(note)
end

function EC:Open()
    if not win then build() end
    note = ""
    win:Show()
    EC.Render()
end
function EC:Close() if win then win:Hide() end end
function EC:IsOpen() return win and win:IsShown() and true or false end
function EC:Toggle() if EC:IsOpen() then EC:Close() else EC:Open() end end

OMQ:RegisterCommand("enchant", function() EC:Toggle() end, "Enchant Check: every enchantment with the price of its materials")
