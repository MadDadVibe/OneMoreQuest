-- One More Quest: item quick search on Shift-Space (decision 986).
-- Shift-Space opens a small search box in the middle of the screen (MadDadVibe). It searches exactly like the
-- History Check (OMQ.PriceHistory H.Search: items with a price history, German and English names) and lists up to
-- 10 matches with the current price behind each (the newest scan price, else the newest day of the history,
-- H.PlanPrice). Without Enter the list only stands there; Enter (or a click on a row) opens the History Check with
-- the marked item, the arrow keys move the mark. Esc closes everything.
-- The key is an override binding (like the bag key, BagKey.lua): it clicks a hidden button, no protected action.
-- Bindings cannot change in combat; the change waits until the fight is over. In a chat box Shift-Space stays a
-- space (a focused text box takes the keys first). Switch: /omq qol search or the options window.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local Q = {}
OMQ.QuickSearch = Q

Q.KEY = "SHIFT-SPACE"
Q.W = 380
Q.ROW = 20
Q.pending = false

local GOLD = { 0.89, 0.71, 0.29 }
local win, box, rows, hint
local hits, sel = {}, 1
local applied = false
local fresh = false          -- just opened: the space of the key press must not land in the box

function Q.Enabled()
    local o = OMQ.db and OMQ.db.options and OMQ.db.options.qol
    return not o or o.quickSearch ~= false
end

local owner = CreateFrame("Frame", "OneMoreQuestQuickSearchOwner")
local keyBtn = CreateFrame("Button", "OneMoreQuestQuickSearchKey", UIParent)
keyBtn:SetScript("OnClick", function() Q:Toggle() end)
if keyBtn.Hide then keyBtn:Hide() end

-- (re)sets the override binding; false when it has to wait for the end of the fight
function Q.Apply()
    if InCombatLockdown and InCombatLockdown() then
        Q.pending = true
        return false
    end
    Q.pending = false
    local want = Q.Enabled()
    if want == applied then return true end
    if ClearOverrideBindings then ClearOverrideBindings(owner) end
    applied = false
    if want and SetOverrideBindingClick then
        SetOverrideBindingClick(owner, false, Q.KEY, "OneMoreQuestQuickSearchKey")
        applied = true
    end
    return true
end
function Q.Applied() return applied end

owner:RegisterEvent("PLAYER_LOGIN")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not Q.pending then return end
    local ok, err = pcall(Q.Apply)
    if not ok and OMQ.Error then OMQ:Error("quicksearch", err) end
end)

local function H() return OMQ.PriceHistory end
local function money(c)
    local h = H()
    if h and h.Money then return h.Money(c) end
    return tostring(c)
end

-- the price text behind a match: the current price of one piece, "-" without one
function Q.PriceText(id)
    local h = H()
    local p = id and h and h.PlanPrice and h.PlanPrice(id)
    if type(p) == "number" and p > 0 then return money(p) end
    return "-"
end

function Q.Hits() return hits end
function Q.Marked() return sel end

function Q.Render()
    if not rows then return end
    local h = H()
    Q._view = { rows = {} }
    for i = 1, (h and h.MAX_HITS or 10) do
        local r, hit = rows[i], hits[i]
        if r then
            r.hit = hit
            if hit and hit.id then
                local icon = GetItemIcon and GetItemIcon(hit.id)
                if (not icon) and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(hit.id) end
                r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local label = h and h.HitLabel and h.HitLabel(hit) or hit.name
                local price = Q.PriceText(hit.id)
                r.name:SetText(label)
                r.price:SetText(price)
                if i == sel then r.mark:Show() else r.mark:Hide() end
                r:Show()
                Q._view.rows[i] = { label = label, price = price, marked = i == sel }
            else
                r:Hide()
            end
        end
    end
    local text = box and box.GetText and box:GetText() or ""
    local n = #hits
    local hintText
    if n == 0 then
        local t = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if #t < (h and h.MIN_CHARS or 2) then
            hintText = "Type an item name (German or English) - Enter opens the History Check"
        else
            hintText = "No item with a price history found"
        end
    else
        hintText = "Enter: History Check   Up/Down: pick   Esc: close"
    end
    Q._view.hint = hintText
    if hint then
        hint:SetText(hintText)
        hint:ClearAllPoints()
        if n > 0 and rows[n] then hint:SetPoint("TOPLEFT", rows[n], "BOTTOMLEFT", 2, -6)
        else hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -8) end
    end
    if win and win.SetHeight then win:SetHeight(58 + n * Q.ROW + 18) end
end

function Q.Update(text)
    local h = H()
    hits = (h and h.Search) and h.Search(text or "") or {}
    sel = 1
    Q.Render()
end

-- arrow keys: move the mark (wraps around)
function Q.Move(step)
    local n = #hits
    if n == 0 then return end
    sel = ((sel - 1 + step) % n) + 1
    Q.Render()
end

-- Enter / click: the History Check with the item, the quick search closes
function Q.Pick(i)
    local hit = hits[i or sel]
    if not (hit and hit.id) then return false end
    Q:Close()
    local h = H()
    if h and h.Open then h:Open(hit.id) end
    return true
end

local function rowTip(self)
    if not (self.hit and self.hit.id and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.hit.id) end
    GameTooltip:Show()
end

local function build()
    if win then return end
    local h = H()
    local maxHits = h and h.MAX_HITS or 10
    win = CreateFrame("Frame", "OneMoreQuestQuickSearch", UIParent)
    win:SetSize(Q.W, 76)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -9)
    title:SetText("Item search")

    box = CreateFrame("EditBox", "OneMoreQuestQuickSearchBox", win, "InputBoxTemplate")
    box:SetSize(Q.W - 34, 20)
    box:SetPoint("TOPLEFT", 20, -28)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        if fresh and t:match("^%s+$") then self:SetText(""); return end
        Q.Update(t)
    end)
    box:SetScript("OnEscapePressed", function() Q:Close() end)
    box:SetScript("OnEnterPressed", function() Q.Pick() end)
    box:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then Q.Move(-1) elseif key == "DOWN" then Q.Move(1) end
    end)
    Q._box = box

    rows = {}
    for i = 1, maxHits do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(Q.W - 20, Q.ROW)
        r:SetPoint("TOPLEFT", 10, -54 - (i - 1) * Q.ROW)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.1)
        r.mark = r:CreateTexture(nil, "BACKGROUND"); r.mark:SetAllPoints(); r.mark:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.22)
        r.mark:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 22, 0); r.name:SetWidth(Q.W - 140); r.name:SetJustifyH("LEFT")
        r.price = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.price:SetPoint("RIGHT", -4, 0); r.price:SetWidth(96); r.price:SetJustifyH("RIGHT")
        r:SetScript("OnClick", function() Q.Pick(i) end)
        r:SetScript("OnEnter", rowTip)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r:Hide()
        rows[i] = r
    end
    Q._rows = rows
    hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetTextColor(0.55, 0.55, 0.55)

    -- names the game tells later fill the list
    pcall(win.RegisterEvent, win, "GET_ITEM_INFO_RECEIVED")
    local waiting = false
    win:SetScript("OnEvent", function()
        if not win:IsShown() or waiting then return end
        waiting = true
        C_Timer.After(0.5, function()
            waiting = false
            if win:IsShown() and #hits < maxHits and box and box.GetText then Q.Update(box:GetText()) end
        end)
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestQuickSearch") end
    win:Hide()
end

function Q:Open()
    build()
    hits, sel = {}, 1
    fresh = true
    if box.SetText then box:SetText("") end
    win:Show()
    if box.SetFocus then box:SetFocus() end
    Q.Render()
    local h = H()
    if h and h.AskNames then h.AskNames() end
    if C_Timer and C_Timer.After then C_Timer.After(0.1, function() fresh = false end) else fresh = false end
end
function Q:Close()
    if not win then return end
    if box and box.ClearFocus then box:ClearFocus() end
    if box and box.SetText then box:SetText("") end
    hits, sel = {}, 1
    win:Hide()
end
function Q:IsOpen() return win and win:IsShown() and true or false end
function Q:Toggle() if Q:IsOpen() then Q:Close() else Q:Open() end end
-- tests only
function Q._Reset() win, box, rows, hint = nil, nil, nil, nil; hits, sel, applied = {}, 1, false end
function Q._Fresh(v) fresh = v and true or false end
