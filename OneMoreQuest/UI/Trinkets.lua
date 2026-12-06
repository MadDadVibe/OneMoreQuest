-- One More Quest: trinket bar (decision 863, MadDadVibe)
-- Out of a fight: a small row of icons with the trinkets in the bags that I can wear (the two worn ones are not
-- shown, the same trinket only once). A left click puts that trinket into the first trinket slot (13), a right click
-- into the second one (14, fix 865, MadDadVibe); the one worn there goes into the bags and shows up in the row. The bar is there as soon as one such trinket is in the bags.
-- In a fight the game allows no trinket change: the bag row hides and the bar shows the two worn trinkets instead,
-- always (MadDadVibe's choice). A left click on one of them uses it ("/use 13" / "/use 14"), so an on-use effect
-- can be fired; a trinket without one is grey.
-- Taint: the bag row is made of plain buttons (EquipItemByName only out of a fight). The fight row is two secure
-- macro buttons with fixed macros and a secure state driver ("[combat] show; hide") for its visibility, so no
-- addon code shows, hides, moves or changes anything protected in a fight. Nothing here touches the action bars.
-- Position: above the weapon set button (or right of the main action bar), movable in move mode (/omq trinket reset).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local T = {}
OMQ.Trinkets = T

T.SLOT1, T.SLOT2 = 13, 14
T.SIZE = 36
T.GAP = 4
T.MAX = 12           -- bag icons at most
T.EMPTY = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket"
T.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
T.EQUIP_LOC = "INVTYPE_TRINKET"

local bagHolder, fightHolder = nil, nil
local bagButtons, fightButtons = {}, {}
local moveMode = false
local pending = false        -- position or the state driver wait for the end of the fight

local function combat() return InCombatLockdown and InCombatLockdown() end
local function secret(v) return issecretvalue and issecretvalue(v) end

function T.Enabled()
    local o = OMQ.db and OMQ.db.options
    return not o or o.trinketBar ~= false
end

local function instant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return nil end
    return f(id)
end

function T.IsTrinket(id)
    local _, _, _, loc = instant(id)
    return loc == T.EQUIP_LOC
end

function T.Icon(id)
    if not id then return nil end
    local _, _, _, _, icon = instant(id)
    if icon then return icon end
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return GetItemIcon and GetItemIcon(id) or nil
end

-- the level needed to wear it; nil while the item is not loaded (then it counts as wearable)
function T.MinLevel(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, _, _, _, _, minLevel = pcall(f, id)
    if ok and type(minLevel) == "number" then return minLevel end
    return nil
end

function T.Wearable(id)
    local need = T.MinLevel(id)
    local lvl = UnitLevel and UnitLevel("player")
    if need and type(lvl) == "number" and not secret(lvl) and need > lvl then return false end
    return true
end

-- true when the trinket has a use effect
function T.HasUse(id)
    if not id then return false end
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not f then return true end
    local ok, name = pcall(f, id)
    return ok and name ~= nil and name ~= ""
end

function T.Worn(slot)
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if type(id) ~= "number" or secret(id) then return nil end
    return id
end

-- the trinkets in the bags I can wear, without the worn ones, each item once: { { id, bag, slot }, ... }
function T.BagTrinkets()
    local out, seen = {}, {}
    local w1, w2 = T.Worn(T.SLOT1), T.Worn(T.SLOT2)
    if w1 then seen[w1] = true end
    if w2 then seen[w2] = true end
    local Ct = C_Container
    if not (Ct and Ct.GetContainerNumSlots and Ct.GetContainerItemInfo) then return out end
    for bag = 0, (OMQ.LastBag and OMQ.LastBag() or 4) do
        for s = 1, Ct.GetContainerNumSlots(bag) or 0 do
            local it = Ct.GetContainerItemInfo(bag, s)
            local id = it and it.itemID
            if type(id) == "number" and not secret(id) and not seen[id] and T.IsTrinket(id) and T.Wearable(id) then
                seen[id] = true
                out[#out + 1] = { id = id, bag = bag, slot = s }
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- a bag icon: left click into the first trinket slot, right click into the second (fix 865); never in a fight
function T.Equip(id, slot)
    if not id or combat() then return false end
    local f = EquipItemByName or (C_Item and C_Item.EquipItemByName)
    if not f then return false end
    f(id, (slot == T.SLOT2) and T.SLOT2 or T.SLOT1)
    return true
end

----------------------------------------------------------------------
-- Frames
----------------------------------------------------------------------
local function anchorBar() return _G.MainActionBar or _G.MainMenuBar or _G.ActionButton12 end

-- the same point for both rows: stored, or above the weapon set button, or right of the main action bar
function T.ApplyPosition()
    if combat() then pending = true; return end
    local p = OMQ.db and OMQ.db.trinketPos
    local ws = _G.OneMoreQuestWeaponSets
    local bar = anchorBar()
    for _, h in ipairs({ bagHolder, fightHolder }) do
        h:ClearAllPoints()
        if p and p[1] == "TOPLEFT" then
            h:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p[3], p[4])
        elseif ws and ws.IsShown and ws:IsShown() then
            h:SetPoint("BOTTOMLEFT", ws, "TOPLEFT", 0, 6)
        elseif bar then
            h:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", 8, 0)
        else
            h:SetPoint("BOTTOM", UIParent, "BOTTOM", 300, 10)
        end
    end
end

local function savePosition()
    if not bagHolder then return end
    local left, top = bagHolder:GetLeft(), bagHolder:GetTop()
    if not (left and top) then return end
    local pl, pt = UIParent:GetLeft() or 0, UIParent:GetTop() or 0
    OMQ.db.trinketPos = { "TOPLEFT", "TOPLEFT", left - pl, top - pt }
end

local function skin(b)
    b:SetSize(T.SIZE, T.SIZE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = b:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.64, 0.50, 0.21, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints()
        b.cd = cd
    end
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function setCooldown(b, start, duration, enable)
    if not b.cd then return end
    if secret(start) or secret(duration) or type(start) ~= "number" or type(duration) ~= "number" then return end
    if enable ~= 0 and enable ~= false and start > 0 and duration > 1.5 then
        pcall(b.cd.SetCooldown, b.cd, start, duration)
    elseif b.cd.Clear then
        pcall(b.cd.Clear, b.cd)
    end
end

local function bagTooltip(b)
    if not (GameTooltip and b.entry) then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    if GameTooltip.SetBagItem then GameTooltip:SetBagItem(b.entry.bag, b.entry.slot) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left click: put on (first trinket slot)", 0.7, 0.85, 1)
    GameTooltip:AddLine("Right click: put on (second trinket slot)", 0.7, 0.85, 1)
    GameTooltip:Show()
end

local function fightTooltip(b)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    local id = T.Worn(b.invSlot)
    if id and GameTooltip.SetInventoryItem then
        GameTooltip:SetInventoryItem("player", b.invSlot)
        if T.HasUse(id) then GameTooltip:AddLine("Left click: use", 0.7, 0.85, 1) end
    else
        GameTooltip:AddLine("No trinket worn here", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function dragOn(b)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if moveMode and not combat() then bagHolder:StartMoving() end end)
    b:SetScript("OnDragStop", function()
        bagHolder:StopMovingOrSizing()
        savePosition()
        T.ApplyPosition()
    end)
end

local function bagButton(i)
    local b = CreateFrame("Button", "OneMoreQuestTrinketBag" .. i, bagHolder)
    skin(b)
    b:SetPoint("BOTTOMLEFT", bagHolder, "BOTTOMLEFT", (i - 1) * (T.SIZE + T.GAP), 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", bagTooltip)
    b:SetScript("OnClick", function(self, button)
        if moveMode or not self.entry then return end
        T.Equip(self.entry.id, (button == "RightButton") and T.SLOT2 or T.SLOT1)
    end)
    dragOn(b)
    b:Hide()
    return b
end

local function fightButton(i)
    local slot = (i == 1) and T.SLOT1 or T.SLOT2
    local b = CreateFrame("Button", "OneMoreQuestTrinketUse" .. i, fightHolder, "SecureActionButtonTemplate")
    skin(b)
    b.invSlot = slot
    b:SetPoint("BOTTOMLEFT", fightHolder, "BOTTOMLEFT", (i - 1) * (T.SIZE + T.GAP), 0)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "macro")
    b:SetAttribute("macrotext1", "/use " .. slot)
    b:SetScript("OnEnter", fightTooltip)
    return b
end

local function build()
    if bagHolder then return end
    bagHolder = CreateFrame("Frame", "OneMoreQuestTrinkets", UIParent)
    bagHolder:SetSize(T.SIZE, T.SIZE)
    bagHolder:SetFrameStrata("MEDIUM")
    bagHolder:SetClampedToScreen(true)
    bagHolder:SetMovable(true)
    for i = 1, T.MAX do bagButtons[i] = bagButton(i) end
    -- the fight row: secure, shown and hidden only by the state driver
    fightHolder = CreateFrame("Frame", "OneMoreQuestTrinketsFight", UIParent, "SecureHandlerStateTemplate")
    fightHolder:SetSize(T.SIZE * 2 + T.GAP, T.SIZE)
    fightHolder:SetFrameStrata("MEDIUM")
    fightButtons[1], fightButtons[2] = fightButton(1), fightButton(2)
    fightHolder:Hide()
    bagHolder:Hide()
    T.ApplyPosition()
end

-- the state driver of the fight row (out of a fight only)
local driverOn = false
function T.ApplyDriver()
    if not fightHolder then return end
    if combat() then pending = true; return end
    local want = T.Enabled()
    if want and not driverOn and RegisterStateDriver then
        RegisterStateDriver(fightHolder, "visibility", "[combat] show; hide")
        driverOn = true
    elseif not want and driverOn and UnregisterStateDriver then
        UnregisterStateDriver(fightHolder, "visibility")
        driverOn = false
        fightHolder:Hide()
    end
end
function T.DriverOn() return driverOn end

-- the fight row: icons, grey without a use effect, cooldowns (allowed in a fight)
function T.PaintFight()
    for i, b in ipairs(fightButtons) do
        local id = T.Worn(b.invSlot)
        b.id = id
        b.icon:SetTexture(id and (T.Icon(id) or T.QUESTION) or T.EMPTY)
        if b.icon.SetDesaturated then b.icon:SetDesaturated(not (id and T.HasUse(id))) end
        if id and GetInventoryItemCooldown then
            setCooldown(b, GetInventoryItemCooldown("player", b.invSlot))
        elseif b.cd and b.cd.Clear then
            pcall(b.cd.Clear, b.cd)
        end
    end
end

-- the bag row: hidden in a fight (plain frames, allowed), shown with at least one trinket
function T.Paint()
    if not bagHolder then return end
    T.PaintFight()
    local list = (T.Enabled() or moveMode) and T.BagTrinkets() or {}
    T.list = list
    local n = math.min(#list, T.MAX)
    local Ct = C_Container
    for i, b in ipairs(bagButtons) do
        local e = list[i]
        b.entry = e
        if e and i <= T.MAX then
            b.icon:SetTexture(T.Icon(e.id) or T.QUESTION)
            if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
            if Ct and Ct.GetContainerItemCooldown then setCooldown(b, Ct.GetContainerItemCooldown(e.bag, e.slot)) end
            b:Show()
        elseif i == 1 and moveMode then
            b.icon:SetTexture(T.EMPTY)
            b:Show()
        else
            b:Hide()
        end
    end
    bagHolder:SetSize(math.max(1, n) * (T.SIZE + T.GAP) - T.GAP, T.SIZE)
    local show = (T.Enabled() and n > 0 or moveMode) and not combat()
    if show then bagHolder:Show() else bagHolder:Hide() end
    if bagHolder.EnableMouse then bagHolder:EnableMouse(moveMode) end
end

function T.Shown() return bagHolder and bagHolder:IsShown() or false end
function T.Frames() return bagHolder, fightHolder, bagButtons, fightButtons end

-- everything that waits for the end of a fight
function T.Apply()
    if not bagHolder then return end
    if combat() then
        pending = true
    else
        pending = false
        T.ApplyDriver()
        T.ApplyPosition()
    end
    T.Paint()
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "BAG_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP", "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, e)
end
local due = false
events:SetScript("OnEvent", function(_, event, slot)
    if not bagHolder then return end
    if event == "PLAYER_REGEN_DISABLED" then
        bagHolder:Hide()
        T.PaintFight()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then T.Apply() else T.Paint() end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        T.PaintFight()
        if not combat() then T.Paint() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" and slot ~= T.SLOT1 and slot ~= T.SLOT2 then
        -- other slots: only the weapon set button may have come or gone (the default place follows it)
        -- (looked at a moment later, after the weapon set code has shown or hidden its button)
        if not (OMQ.db and OMQ.db.trinketPos) then
            if C_Timer then C_Timer.After(0.2, function() if not combat() then T.ApplyPosition() end end)
            elseif not combat() then T.ApplyPosition() end
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "BAG_UPDATE_DELAYED" then
        if not due and C_Timer then
            due = true
            C_Timer.After(0.5, function() due = false; pcall(T.Apply) end)
        elseif not C_Timer then
            T.Apply()
        end
    else
        T.Apply()
    end
end)

OMQ:On("READY", function()
    build()
    T.Apply()
end)

OMQ:On("MOVE_MODE", function(on)
    moveMode = on and true or false
    T.Apply()
end)

OMQ:RegisterCommand("trinket", function(arg)
    if (arg or "") == "reset" then
        if OMQ.db then OMQ.db.trinketPos = nil end
        T.ApplyPosition()
        OMQ:Print("Trinket bar: position reset")
        return
    end
    local list = T.BagTrinkets()
    local ids = {}
    for _, e in ipairs(list) do ids[#ids + 1] = tostring(e.id) end
    OMQ:Print("Trinket bar: worn " .. tostring(T.Worn(T.SLOT1) or "-") .. " + " .. tostring(T.Worn(T.SLOT2) or "-")
        .. ", in the bags " .. (#ids > 0 and table.concat(ids, ", ") or "none") .. ", " .. (T.Shown() and "shown" or "hidden")
        .. (T.Enabled() and "" or " (switched off)"))
end, "trinket bar: state (reset = default position)")
