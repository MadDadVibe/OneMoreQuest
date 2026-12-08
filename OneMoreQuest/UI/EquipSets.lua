-- One More Quest: equipment set button right of the weapon set button (decision 878)
-- Shown out of a fight only, and only when the character has two or more sets in the game's Equipment Manager
-- (C_EquipmentSet). The button shows the icon of one set: the set worn now, else the set picked last, else the first.
-- A left click puts on the next set (sets in name order, after the last one the first again), Shift + left click
-- stores the gear worn now in the shown set (C_EquipmentSet.SaveEquipmentSet, the set keeps its icon and its ignored
-- slots). Plain button with Lua calls: changing sets is not possible in a fight, so the button hides there.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local E = {}
OMQ.EquipSets = E

E.SIZE = 54          -- the size of the weapon set button
E.GAP = 4
E.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local button
local pending = false

local function combat() return InCombatLockdown and InCombatLockdown() end
local function charKey() return (UnitGUID and UnitGUID("player")) or "?" end
local function api() return C_EquipmentSet end

function E.Enabled()
    local o = OMQ.db and OMQ.db.options
    return not o or o.equipSets ~= false
end

-- per character: the set picked last (by its set id)
function E.Data()
    local db = OMQ.db
    if not db then return nil end
    db.esets = db.esets or {}
    local k = charKey()
    db.esets[k] = db.esets[k] or {}
    return db.esets[k]
end

-- the sets of the Equipment Manager in name order: { id, name, icon, worn }
function E.List()
    local out = {}
    local A = api()
    if not (A and A.GetEquipmentSetIDs and A.GetEquipmentSetInfo) then return out end
    if A.CanUseEquipmentSets then
        local ok, can = pcall(A.CanUseEquipmentSets)
        if ok and can == false then return out end
    end
    local ok, ids = pcall(A.GetEquipmentSetIDs)
    if not ok or type(ids) ~= "table" then return out end
    for _, id in ipairs(ids) do
        local ok2, name, icon, _, worn = pcall(A.GetEquipmentSetInfo, id)
        if ok2 and name then
            out[#out + 1] = { id = id, name = name, icon = icon, worn = worn and true or false }
        end
    end
    table.sort(out, function(a, b)
        local la, lb = tostring(a.name):lower(), tostring(b.name):lower()
        if la ~= lb then return la < lb end
        return a.id < b.id
    end)
    return out
end

-- the index of the shown set: a worn set (the one picked last if it is worn), else the one picked last, else 1.
-- While a set picked by a click goes on (E.swapping), the picked one.
function E.ShownIndex(list, picked)
    if #list == 0 then return nil end
    local pickedIdx
    for i, s in ipairs(list) do if s.id == picked then pickedIdx = i end end
    if pickedIdx and (list[pickedIdx].worn or E.swapping) then return pickedIdx end
    for i, s in ipairs(list) do if s.worn then return i end end
    return pickedIdx or 1
end

function E.NextIndex(list, i)
    if #list == 0 then return nil end
    return ((i or 0) % #list) + 1
end

function E.Ready(list)
    return E.Enabled() and #(list or E.List()) >= 2
end

-- left click: the next set goes on
function E.Rotate()
    if combat() then return false end
    local A = api()
    local list = E.List()
    if #list < 2 or not (A and A.UseEquipmentSet) then return false end
    local d = E.Data()
    local nxt = list[E.NextIndex(list, E.ShownIndex(list, d and d.picked))]
    if d then d.picked = nxt.id end
    E.swapping = true
    if C_Timer then C_Timer.After(3, function() E.swapping = false; E.Paint() end) end
    pcall(A.UseEquipmentSet, nxt.id)
    E.Paint()
    return nxt.id
end

-- Shift + left click: the gear worn now is stored in the shown set
function E.Store()
    if combat() then return false end
    local A = api()
    local list = E.List()
    if #list == 0 or not (A and A.SaveEquipmentSet) then return false end
    local d = E.Data()
    local s = list[E.ShownIndex(list, d and d.picked)]
    local ok = pcall(A.SaveEquipmentSet, s.id)
    if not ok then return false end
    if d then d.picked = s.id end
    OMQ:Print("Equipment set \"" .. s.name .. "\" stored with the gear you wear now")
    E.Paint()
    return s.id
end

----------------------------------------------------------------------
-- Frame
----------------------------------------------------------------------
local function anchorBar() return _G.MainActionBar or _G.MainMenuBar or _G.ActionButton12 end

-- right of the weapon set button; without it at the weapon set button's place right of the main action bar
function E.ApplyPosition()
    if not button or combat() then return end
    button:ClearAllPoints()
    local ws = _G.OneMoreQuestWeaponSets
    local bar = anchorBar()
    if ws and ws.IsShown and ws:IsShown() then
        button:SetPoint("BOTTOMLEFT", ws, "BOTTOMRIGHT", E.GAP, 0)
    elseif bar then
        button:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", 8, 0)
    else
        button:SetPoint("BOTTOM", UIParent, "BOTTOM", 300 + E.SIZE + E.GAP, 10)
    end
end

local function tooltip(b)
    if not GameTooltip then return end
    local list = E.List()
    local d = E.Data()
    local i = E.ShownIndex(list, d and d.picked)
    local s = i and list[i]
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if not s then GameTooltip:AddLine("Equipment sets"); GameTooltip:Show(); return end
    GameTooltip:AddLine("Equipment set: " .. s.name .. (s.worn and " (worn)" or ""))
    local n = list[E.NextIndex(list, i)]
    if n and n ~= s then GameTooltip:AddLine("Left click: put on \"" .. n.name .. "\"", 0.7, 0.85, 1, true) end
    GameTooltip:AddLine("Shift + left click: store the gear you wear now in \"" .. s.name .. "\"", 0.7, 0.85, 1, true)
    GameTooltip:AddLine("Sets: game Equipment Manager (character window). Not in a fight.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function build()
    if button then return end
    local b = CreateFrame("Button", "OneMoreQuestEquipSet", UIParent)
    b:SetSize(E.SIZE, E.SIZE)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:RegisterForClicks("LeftButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon:SetTexture(E.QUESTION)
    local border = b:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.64, 0.50, 0.21, 1)
    -- green pulsing glow while the shown set is worn (like the weapon set button)
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.glow:SetBlendMode("ADD")
    b.glow:SetVertexColor(0.3, 1, 0.35)
    b.glow:SetPoint("CENTER")
    b.glow:SetSize(E.SIZE * 1.85, E.SIZE * 1.85)
    b.glow:Hide()
    if b.CreateAnimationGroup then
        local g = b:CreateAnimationGroup()
        g:SetLooping("BOUNCE")
        local a = g:CreateAnimation("Alpha")
        a:SetFromAlpha(1); a:SetToAlpha(0.45); a:SetDuration(1.2)
        a:SetTarget(b.glow)
        b.pulse = g
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self, which)
        if which ~= "LeftButton" then return end
        if IsShiftKeyDown and IsShiftKeyDown() then E.Store() else E.Rotate() end
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then tooltip(self) end
    end)
    b:Hide()
    button = b
end

-- icon and glow
function E.Paint()
    if not button then return end
    local list = E.List()
    local d = E.Data()
    local i = E.ShownIndex(list, d and d.picked)
    local s = i and list[i]
    button.icon:SetTexture((s and s.icon) or E.QUESTION)
    if s and s.worn then
        button.glow:Show()
        if button.pulse and not button.pulse:IsPlaying() then pcall(button.pulse.Play, button.pulse) end
    else
        button.glow:Hide()
        if button.pulse then pcall(button.pulse.Stop, button.pulse) end
    end
end

-- place and visibility: out of a fight only
function E.Apply()
    if not button then return end
    if combat() then pending = true; button:Hide(); return end
    pending = false
    E.ApplyPosition()
    if E.Ready() then button:Show() else button:Hide() end
    E.Paint()
end

function E.Shown() return button and button:IsShown() or false end
function E.Button() return button end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, e)
end
local due = false
events:SetScript("OnEvent", function(_, event, a1, a2)
    if not button then return end
    if event == "EQUIPMENT_SWAP_FINISHED" then
        -- a set went on (by this button or the game's Equipment Manager): it is the shown one now
        E.swapping = false
        local d = E.Data()
        if d and a1 and a2 then d.picked = a2 end
        if combat() then E.Paint() else E.Apply() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        button:Hide()
        pending = true
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        -- the weapon set button may have come or gone: look a moment later, after it is shown or hidden
        if not due and C_Timer then
            due = true
            C_Timer.After(0.2, function() due = false; if combat() then E.Paint() else E.Apply() end end)
        elseif not C_Timer then
            E.Apply()
        end
    else
        E.Apply()
    end
end)

OMQ:On("READY", function()
    build()
    -- the weapon set button decides where this one sits: follow it when it is shown or hidden
    local W = OMQ.WeaponSets
    if W and W.Apply and not E.wrapped then
        local orig = W.Apply
        W.Apply = function(...)
            local r = orig(...)
            if not combat() then E.Apply() end
            return r
        end
        E.wrapped = true
    end
    E.Apply()
end)

OMQ:RegisterCommand("eset", function()
    local list = E.List()
    local d = E.Data()
    local i = E.ShownIndex(list, d and d.picked)
    local names = {}
    for k, s in ipairs(list) do names[#names + 1] = (k == i and "[" or "") .. s.name .. (s.worn and "*" or "") .. (k == i and "]" or "") end
    OMQ:Print("Equipment sets: " .. (#names > 0 and table.concat(names, ", ") or "none") .. " (* worn, [ ] shown), button "
        .. (E.Shown() and "shown" or "hidden") .. (E.Enabled() and "" or " (switched off)"))
end, "equipment set button: state")
