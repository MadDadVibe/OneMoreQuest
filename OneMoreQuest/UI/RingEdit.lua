-- One More Quest: ring menu editor (decision 898, MadDadVibe chose "Ring-Editor-Fenster")
-- A window lists everything the ring can offer right now (hearthstone, mount, food, drink, buff food, consumables,
-- class travel spells) plus own entries. A tick switches an entry on or off, the arrows move it up or down (the ring
-- shows the first 8 switched-on entries, the first on top, then clockwise). An item, spell or macro dragged onto the
-- drop field becomes an own entry; the X takes it out again. Saved per character in OMQDB.ringSetup[GUID].
-- Decision 940 (MadDadVibe 2026-12-19): the mount for a short tap of the ring key is chosen here - a right click on
-- the Mount row opens a list of all my mounts ("Automatic (fastest)" on top), or a mount dragged from the game's
-- mount journal onto the drop field. Saved per character (OMQDB.ringSetup[GUID].mount).
-- Opened with /omq ring edit or the button in the options. Changes reach the ring out of a fight (Ring.Apply).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local E = {}
OMQ.RingEdit = E

local GOLD = { 0.89, 0.71, 0.29 }
local W, ROW_H, ROWS = 360, 26, 14
local win, rows, drop, info = nil, {}, nil, nil
local picker, prows, poffset, plist = nil, {}, 0, {}
local PROWS = 14
local offset = 0
local list = {}
E._view = {}

local function R() return OMQ.Ring end

-- writes the current order of all candidates into the setup (so a move keeps every other place)
local function keys()
    local o = {}
    for _, e in ipairs(list) do o[#o + 1] = e.key end
    return o
end
local function changed()
    if R() and R().Apply then R().Apply() end
    E.Render()
end

function E.Toggle(key, on)
    local s = R().Setup()
    s.off[key] = (not on) and true or nil
    changed()
end
function E.Move(i, d)
    local j = i + d
    if not (list[i] and list[j]) then return false end
    local s = R().Setup()
    local o = keys()
    o[i], o[j] = o[j], o[i]
    s.order = o
    changed()
    return true
end
-- an own entry from the cursor (or given directly): item id, spell id or macro name
function E.AddCustom(kind, id)
    if not (kind and id) then return false, "nothing to add" end
    local s = R().Setup()
    for _, c in ipairs(s.custom) do
        if c.kind == kind and (c.id == id or c.name == id) then return false, "already in the ring" end
    end
    if kind ~= "macro" then
        for _, e in ipairs(R().Candidates()) do
            if not e.custom and e.id == id and ((kind == "item" and e.attrs.item) or (kind == "spell" and e.attrs.spell)) then
                return false, "already in the ring"
            end
        end
    end
    if kind == "macro" then s.custom[#s.custom + 1] = { kind = "macro", name = id }
    else s.custom[#s.custom + 1] = { kind = kind, id = id } end
    local key = kind .. ":" .. tostring(id)
    s.off[key] = nil
    -- a new own entry goes to the front, so it is not pushed out behind the 8th place
    local o = keys()
    table.insert(o, 1, key)
    s.order = o
    changed()
    return true
end
function E.RemoveCustom(key)
    local s = R().Setup()
    for i, c in ipairs(s.custom) do
        local k = c.kind .. ":" .. tostring(c.kind == "macro" and c.name or c.id)
        if k == key then table.remove(s.custom, i); changed(); return true end
    end
    return false
end
function E.Reset()
    local s = R().Setup()
    s.order, s.off = {}, {}
    changed()
end
-- what the cursor holds: item, spell (spellbook), mount or macro -> kind, id
function E.FromCursor()
    if not GetCursorInfo then return nil end
    local what, a, b, c = GetCursorInfo()
    if what == "item" then return "item", tonumber(a) end
    if what == "spell" then
        local sid = c
        if not sid and a and b and GetSpellBookItemInfo then local _, x = GetSpellBookItemInfo(a, b); sid = x end
        return "spell", tonumber(sid)
    end
    if what == "macro" and GetMacroInfo then
        local name = GetMacroInfo(a)
        return name and "macro" or nil, name
    end
    if what == "mount" then return "mountjournal", E.CursorMount(a, b) end
    return nil
end
-- the mount id a mount on the cursor stands for: the game gives the mount id (a journal display index as a fallback)
function E.CursorMount(a, b)
    local J = C_MountJournal
    if not (J and J.GetMountInfoByID) then return nil end
    for _, x in ipairs({ a, b }) do
        if type(x) == "number" then
            local ok, name, _, _, _, _, _, _, _, _, _, collected = pcall(J.GetMountInfoByID, x)
            if ok and name and collected then return x end
        end
    end
    if type(a) == "number" and J.GetDisplayedMountID then
        local ok, id = pcall(J.GetDisplayedMountID, a)
        if ok and type(id) == "number" then return id end
    end
    return nil
end
-- the tap mount (decision 940): an id, or nil = the fastest one automatically
function E.ChooseMount(id)
    if id ~= nil and not R().MountRidable(id, R().KnownRidingSkill()) then return false, "you cannot ride that mount yet" end
    R().SetMount(id)
    if picker then picker:Hide() end
    E.Render()
    return true
end
function E.Drop()
    local kind, id = E.FromCursor()
    if kind == "mountjournal" then
        if ClearCursor then ClearCursor() end
        if not id then return false, "this mount was not found" end
        local ok, why = E.ChooseMount(id)
        if ok then OMQ:Print("Ring menu: a short tap now calls " .. (R().EntryName({ kind = "mount", id = id }) or "this mount")) end
        return ok, why
    end
    if not kind then return false, "drag an item, a spell or a macro here" end
    if ClearCursor then ClearCursor() end
    return E.AddCustom(kind, id)
end

local function label(e)
    local n = R().EntryName(e) or "?"
    local kinds = { hearth = "Hearthstone", mount = "Mount", food = "Food", drink = "Drink", bufffood = "Buff food",
                    cons = "Consumable", travel = "Travel", item = "Own item", spell = "Own spell", macro = "Own macro" }
    return n, kinds[e.kind] or e.kind
end

local function build()
    if win then return end
    win = CreateFrame("Frame", "OneMoreQuestRingEdit", UIParent)
    win:SetSize(W, 120 + ROWS * ROW_H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Ring menu")
    info = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", 14, -34)
    info:SetWidth(W - 28)
    info:SetJustifyH("LEFT")
    info:SetText("Tick = in the ring, arrows = order. The ring shows the first 8 ticked entries, the first on top. Right click on the Mount row = choose the tap mount.")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() E.Close() end)
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, win)
        r:SetSize(W - 24, ROW_H)
        r:SetPoint("TOPLEFT", 12, -56 - (i - 1) * ROW_H)
        r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        r.check:SetSize(22, 22)
        r.check:SetPoint("LEFT", 0, 0)
        r.check:SetScript("OnClick", function(self) if r.entry then E.Toggle(r.entry.key, self:GetChecked() and true or false) end end)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 26, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 52, 0)
        r.name:SetWidth(W - 24 - 52 - 80)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.up = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.up:SetSize(24, 20); r.up:SetPoint("RIGHT", -52, 0); r.up:SetText("^")
        r.up:SetScript("OnClick", function() if r.index then E.Move(r.index, -1) end end)
        r.down = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.down:SetSize(24, 20); r.down:SetPoint("RIGHT", -26, 0); r.down:SetText("v")
        r.down:SetScript("OnClick", function() if r.index then E.Move(r.index, 1) end end)
        r.del = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.del:SetSize(24, 20); r.del:SetPoint("RIGHT", 0, 0); r.del:SetText("X")
        r.del:SetScript("OnClick", function() if r.entry then E.RemoveCustom(r.entry.key) end end)
        r:EnableMouse(true)
        r:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" and r.entry and r.entry.kind == "mount" then E.OpenMounts() end
        end)
        r:SetScript("OnEnter", function(self)
            if not (r.entry and r.entry.kind == "mount" and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Mount")
            GameTooltip:AddLine(r.entry.chosen and "Chosen by you" or "Automatic: the fastest one you can ride", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Right click: choose the mount for a short tap", 0.4, 0.8, 1)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        rows[i] = r
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, d)
        offset = math.max(0, math.min(offset - d, math.max(0, #list - ROWS)))
        E.Render()
    end)
    drop = CreateFrame("Button", nil, win)
    drop:SetSize(W - 24, 30)
    drop:SetPoint("BOTTOMLEFT", 12, 44)
    local dbg = drop:CreateTexture(nil, "BACKGROUND")
    dbg:SetAllPoints()
    dbg:SetColorTexture(0.16, 0.17, 0.22, 1)
    drop.text = drop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    drop.text:SetPoint("CENTER")
    drop.text:SetText("Drag an item, a spell or a macro here to add it (a mount: tap mount)")
    drop:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    local function take()
        local ok, why = E.Drop()
        if not ok and why then OMQ:Print("Ring menu: " .. why) end
    end
    drop:SetScript("OnReceiveDrag", take)
    drop:SetScript("OnClick", take)
    local reset = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    reset:SetSize(140, 22)
    reset:SetPoint("BOTTOMLEFT", 12, 12)
    reset:SetText("Default order")
    reset:SetScript("OnClick", function() E.Reset() end)
    win.reset = reset
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestRingEdit") end
    win:Hide()
end

function E.Render()
    if not (win and win:IsShown()) then return end
    list = R().Candidates()
    local off = R().Setup().off
    offset = math.max(0, math.min(offset, math.max(0, #list - ROWS)))
    local shown = 0
    local view = {}
    for i, e in ipairs(list) do
        e.on = not off[e.key]
        if e.on and not e.missing and shown < R().MAX then shown = shown + 1; e.inRing = true end
    end
    for i, r in ipairs(rows) do
        local idx = offset + i
        local e = list[idx]
        if e then
            local n, k = label(e)
            local note = e.missing and " (not there)" or (e.on and not e.inRing and " (no room)") or ""
            if e.kind == "mount" then note = (e.chosen and " (chosen)" or " (fastest)") .. note end
            r.entry, r.index = e, idx
            r.check:SetChecked(e.on)
            r.icon:SetTexture(e.icon)
            r.name:SetText(n .. "  |cff8c8c8c" .. k .. note .. "|r")
            if e.inRing then r.name:SetTextColor(1, 1, 1) else r.name:SetTextColor(0.55, 0.55, 0.55) end
            if e.custom then r.del:Show() else r.del:Hide() end
            r:Show()
            view[#view + 1] = { key = e.key, on = e.on, inRing = e.inRing or false, text = n .. note }
        else
            r.entry, r.index = nil, nil
            r:Hide()
        end
    end
    E._view = view
end

function E.Open()
    build()
    offset = 0
    win:Show()
    E.Render()
end
function E.Close() if win then win:Hide() end; if picker then picker:Hide() end end

-- the mount list for the tap (decision 940), right of the editor
local function buildPicker()
    if picker then return end
    picker = CreateFrame("Frame", "OneMoreQuestRingMounts", win)
    picker:SetSize(240, 44 + PROWS * 24)
    picker:SetPoint("TOPLEFT", win, "TOPRIGHT", 6, 0)
    picker:SetFrameStrata("DIALOG")
    picker:EnableMouse(true)
    local border = picker:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = picker:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -10)
    title:SetText("Mount for a short tap")
    local close = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() picker:Hide() end)
    for i = 1, PROWS do
        local b = CreateFrame("Button", nil, picker)
        b:SetSize(220, 22)
        b:SetPoint("TOPLEFT", 10, -32 - (i - 1) * 24)
        b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(20, 20)
        b.icon:SetPoint("LEFT", 0, 0)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.name:SetPoint("LEFT", 26, 0)
        b.name:SetWidth(194)
        b.name:SetJustifyH("LEFT")
        if b.name.SetWordWrap then b.name:SetWordWrap(false) end
        b:SetScript("OnClick", function()
            if not b.item then return end
            local ok, why = E.ChooseMount(b.item.id)
            if not ok and why then OMQ:Print("Ring menu: " .. why) end
        end)
        prows[i] = b
    end
    picker:EnableMouseWheel(true)
    picker:SetScript("OnMouseWheel", function(_, d)
        poffset = math.max(0, math.min(poffset - d, math.max(0, #plist - PROWS)))
        E.RenderMounts()
    end)
    picker:Hide()
end
function E.RenderMounts()
    if not (picker and picker:IsShown()) then return end
    plist = { { id = nil, name = "Automatic (fastest)", icon = R().MOUNT_ICON } }
    for _, m in ipairs(R().MountList()) do plist[#plist + 1] = m end
    local cur = R().Setup().mount
    local view = {}
    for i, b in ipairs(prows) do
        local m = plist[poffset + i]
        b.item = m
        if m then
            local on = (m.id == cur) or (m.id == nil and cur == nil)
            b.icon:SetTexture(m.icon)
            b.name:SetText(m.name .. (m.speed and ("  |cff8c8c8c" .. m.speed .. " %|r") or ""))
            if on then b.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else b.name:SetTextColor(1, 1, 1) end
            b:Show()
            view[#view + 1] = { id = m.id, name = m.name, on = on }
        else
            b:Hide()
        end
    end
    E._mounts = view
end
function E.OpenMounts()
    if not win then build() end
    buildPicker()
    poffset = 0
    picker:Show()
    E.RenderMounts()
end
function E.MountsOpen() return picker and picker:IsShown() and true or false end
function E.MountFrames() return picker, prows end
function E.IsOpen() return win and win:IsShown() and true or false end
function E.Frames() return win, rows, drop end
