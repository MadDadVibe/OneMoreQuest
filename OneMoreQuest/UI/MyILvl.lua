-- One More Quest: my item level in the character window (decision 920)
-- A round icon below the lower trinket slot of the character window shows my own average item level, in the same
-- look as the group item level icon (UI/GroupILvl.lua). Same rule as there: sum of the item levels of the worn items /
-- number of worn items, no shirt, no tabard, empty slots do not count, a two-hand weapon counts once.
-- Hover: the item level of every slot (slot names from the game, so German and English clients both work).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local MI = {}
OMQ.MyILvl = MI

MI.SIZE = 32
-- slot id, game text, English fallback (the game texts are localized; rings and trinkets use the "_UNIQUE" texts)
MI.ROWS = {
    { 1, "HEADSLOT", "Head" }, { 2, "NECKSLOT", "Neck" }, { 3, "SHOULDERSLOT", "Shoulders" },
    { 15, "BACKSLOT", "Back" }, { 5, "CHESTSLOT", "Chest" }, { 9, "WRISTSLOT", "Wrist" },
    { 10, "HANDSSLOT", "Hands" }, { 6, "WAISTSLOT", "Waist" }, { 7, "LEGSSLOT", "Legs" }, { 8, "FEETSLOT", "Feet" },
    { 11, "FINGER0SLOT_UNIQUE", "Ring 1", "FINGER0SLOT", " 1" }, { 12, "FINGER1SLOT_UNIQUE", "Ring 2", "FINGER1SLOT", " 2" },
    { 13, "TRINKET0SLOT_UNIQUE", "Trinket 1", "TRINKET0SLOT", " 1" }, { 14, "TRINKET1SLOT_UNIQUE", "Trinket 2", "TRINKET1SLOT", " 2" },
    { 16, "MAINHANDSLOT", "Main Hand" }, { 17, "SECONDARYHANDSLOT", "Off Hand" }, { 18, "RANGEDSLOT", "Ranged" },
}

local frame, ev

local function str(x) return type(x) == "string" and not (issecretvalue and issecretvalue(x)) end

function MI.Enabled()
    return OMQ.db and OMQ.db.options and OMQ.db.options.myILvl ~= false and true or false
end

-- the slot name as the game writes it
function MI.SlotName(row)
    local t = _G[row[2]]
    if str(t) and t ~= "" then return t end
    if row[4] then
        local b = _G[row[4]]
        if str(b) and b ~= "" then return b .. row[5] end
    end
    return row[3]
end

local function link(slot) return GetInventoryItemLink and GetInventoryItemLink("player", slot) end

-- my average (same rule as the group icon), nil without worn items
function MI.Value()
    if not OMQ.GroupILvl then return nil end
    return (OMQ.GroupILvl.Average(link))
end

-- one row per slot: { name, level (nil = empty or not loaded), empty, quality }
function MI.Rows()
    local rows = {}
    for _, r in ipairs(MI.ROWS) do
        local l = link(r[1])
        local row = { slot = r[1], name = MI.SlotName(r) }
        if str(l) and l ~= "" then
            row.level = OMQ.GroupILvl and OMQ.GroupILvl.ItemLevel(l) or nil
            local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if info then
                local ok, _, _, q = pcall(info, l)
                if ok and type(q) == "number" then row.quality = q end
            end
        else
            row.empty = true
        end
        rows[#rows + 1] = row
    end
    return rows
end

function MI.Text(v)
    if not v then return "?" end
    return tostring(math.floor(v + 0.5))
end

local function tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Item level")
    for _, r in ipairs(MI.Rows()) do
        if r.level then
            local cr, cg, cb = 1, 1, 1
            local c = r.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[r.quality]
            if c then cr, cg, cb = c.r, c.g, c.b end
            GameTooltip:AddDoubleLine(r.name, tostring(r.level), 1, 0.82, 0, cr, cg, cb)
        elseif r.empty then
            GameTooltip:AddDoubleLine(r.name, "-", 0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
        else
            GameTooltip:AddDoubleLine(r.name, "...", 1, 0.82, 0, 0.6, 0.6, 0.6)
        end
    end
    local v = MI.Value()
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Average", v and string.format("%.1f", v) or "?", 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddLine("No shirt, no tabard, empty slots not counted", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- the slot the icon stands under, nil before the character window exists
function MI.Anchor() return _G.CharacterTrinket1Slot end

local function build()
    if frame then return frame end
    local a = MI.Anchor()
    if not a then return nil end
    local parent = (a.GetParent and a:GetParent()) or _G.PaperDollFrame or UIParent
    frame = CreateFrame("Frame", "OneMoreQuestMyILvl", parent)
    frame:SetSize(MI.SIZE, MI.SIZE)
    frame:SetFrameLevel((a.GetFrameLevel and a:GetFrameLevel() or 1) + 2)
    frame:EnableMouse(true)
    frame:SetPoint("TOP", a, "BOTTOM", 0, -6)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0, 0, 0, 0.8)
    bg:SetSize(MI.SIZE - 6, MI.SIZE - 6)
    bg:SetPoint("CENTER")
    local border = frame:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(MI.SIZE * 1.7, MI.SIZE * 1.7)
    border:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    text:SetTextColor(1, 1, 1)
    frame.text = text
    frame:SetScript("OnEnter", tooltip)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnShow", function() MI.Render() end)
    return frame
end

function MI.Frame() return frame end
function MI.Shown() return frame ~= nil and frame:IsShown() and true or false end

function MI.Render()
    if not MI.Enabled() then
        if frame then frame:Hide() end
        return
    end
    if not build() then return end
    frame.text:SetText(MI.Text(MI.Value()))
    frame:Show()
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
    if event == "GET_ITEM_INFO_RECEIVED" and not MI.Shown() then return end
    MI.Render()
end)

OMQ:On("READY", function() MI.Render() end)
