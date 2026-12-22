-- One More Quest: Grind Run by level, the picker and the route card (decision 952)
--   The window (the Grind Run icon of the run bar, /omq grind): a row per grind spot of Data/GrindLevels.lua, two per
--   level pair (the spot and its alternative, grey), my own pair first and lit, then every pair from 20+21 on; the
--   mouse wheel scrolls. A click on a row shows the spot on the right: zone and place, the mobs with their levels,
--   the quests (in my log, to pick up, not for me now), my last run there; "Start Run" starts the route.
--   While the route goes (and at the end for the turn-ins) the quest tracker's place shows the run (red frame):
--   the quests to pick up, the grind spot and its distance; right click ends the run after a question.
--   The window on the spot is UI/GrindWin.lua.
-- Plain frames without protected calls.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local UI = {}
OMQ.GrindUI = UI

UI.RED = { 0.86, 0.26, 0.22 }
local RED = UI.RED
local TAN = { 0.72, 0.63, 0.42 }
local GOLD = { 1.00, 0.82, 0.00 }
local GREY = { 0.55, 0.55, 0.55 }
local W, LIST_W, ROWS, ROW_H = 660, 400, 12, 30
UI.GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:0|t"
UI.ROWS = ROWS

local win, title, sub, rows, detail, startBtn
UI.offset, UI.sel = 0, nil

local function G() return OMQ.Grind end
local function button(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 90, h or 22)
    b:SetText(text)
    return b
end
local function frameBox(f, col)
    local border = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(col[1], col[2], col[3], 1)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
end
UI.FrameBox = frameBox
local function confirm(key, text, go)
    if StaticPopupDialogs and StaticPopup_Show then
        StaticPopupDialogs[key] = { text = text, button1 = YES or "Yes", button2 = NO or "No", OnAccept = go,
                                    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3 }
        StaticPopup_Show(key)
        return
    end
    go()
end
UI._confirm = confirm
UI.Confirm = confirm

-- numbers and money
function UI.Num(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
function UI.Short(n)
    n = n or 0
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    return UI.Num(n)
end
function UI.Money(c)
    c = math.floor(c or 0)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return string.format("%dg %ds", g, s) end
    if s > 0 then return string.format("%ds %dc", s, k) end
    return string.format("%dc", k)
end
function UI.Clock(secs)
    secs = math.max(0, math.floor(secs or 0))
    local h, m, s = math.floor(secs / 3600), math.floor(secs / 60) % 60, secs % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

----------------------------------------------------------------------
-- The list
----------------------------------------------------------------------
-- every row: my pair first (spot, alternative), then all pairs in level order
function UI.Entries(level)
    local mine = G().PairOf(level)
    local out = {}
    local function add(p, own)
        for _, s in ipairs({ p.main, p.alt }) do
            if s then out[#out + 1] = { spot = s, pair = p, own = own, alt = s.alt } end
        end
    end
    if mine then add(mine, true) end
    for _, p in ipairs(G().Pairs()) do if not (mine and p.lo == mine.lo) then add(p, false) end end
    return out
end

local function buildWindow()
    win = CreateFrame("Frame", "OneMoreQuestGrindWindow", UIParent)
    win:SetSize(W, 60 + ROWS * ROW_H + 20)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if win.EnableMouseWheel then win:EnableMouseWheel(true) end
    win:SetScript("OnMouseWheel", function(_, d) UI:Scroll(d > 0 and -1 or 1) end)
    frameBox(win, RED)
    title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetTextColor(RED[1], RED[2], RED[3])
    title:SetText("Grind Run")
    sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 14, -36)
    sub:SetWidth(LIST_W)
    sub:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() UI:Close() end)
    -- the record list (decision 953)
    local rec = button(win, "Records", 80, 22)
    rec:SetPoint("TOPRIGHT", -32, -8)
    rec:SetScript("OnClick", function() if OMQ.GrindRecordsUI then OMQ.GrindRecordsUI:Open() end end)
    UI._recBtn = rec
    rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(LIST_W, ROW_H - 2)
        r:SetPoint("TOPLEFT", 14, -56 - (i - 1) * ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(1, 1, 1, 0.03)
        r.lv = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r.lv:SetPoint("LEFT", 6, 0)
        r.lv:SetWidth(50)
        r.lv:SetJustifyH("LEFT")
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("TOPLEFT", 60, -2)
        r.name:SetWidth(210)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.zone = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.zone:SetPoint("TOPLEFT", 60, -16)
        r.zone:SetWidth(210)
        r.zone:SetJustifyH("LEFT")
        r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.right:SetPoint("RIGHT", -6, 0)
        r.right:SetWidth(120)
        r.right:SetJustifyH("RIGHT")
        r:SetScript("OnClick", function(self) UI:Select(self.key) end)
        r:Hide()
        rows[i] = r
    end
    detail = CreateFrame("Frame", nil, win)
    detail:SetPoint("TOPLEFT", LIST_W + 28, -16)
    detail:SetPoint("BOTTOMRIGHT", -14, 14)
    detail.title = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    detail.title:SetPoint("TOPLEFT", 0, -4)
    detail.title:SetWidth(W - LIST_W - 42)
    detail.title:SetJustifyH("LEFT")
    detail.text = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail.text:SetPoint("TOPLEFT", 0, -28)
    detail.text:SetWidth(W - LIST_W - 42)
    detail.text:SetJustifyH("LEFT")
    detail.text:SetJustifyV("TOP")
    startBtn = button(detail, "Start Run", W - LIST_W - 42, 26)
    startBtn:SetPoint("BOTTOMLEFT", 0, 0)
    startBtn:SetScript("OnClick", function() UI:StartSelected() end)
    win:Hide()
end

function UI:Scroll(step)
    local n = #UI.Entries()
    UI.offset = math.max(0, math.min(UI.offset + step, math.max(0, n - ROWS)))
    UI:Render()
end

-- the right side: one spot in words
function UI.DetailLines(s)
    local out = {}
    out[#out + 1] = string.format("|cffb8a06b%s - %.0f, %.0f%s|r", G().ZoneName(s.map), s.x, s.y, s.alt and " - alternative" or "")
    out[#out + 1] = " "
    out[#out + 1] = string.format("|cffffd100Mobs (level %d-%d)|r", s.lo or 0, s.hi or 0)
    for _, id in ipairs(s.mobs) do out[#out + 1] = G().MobName(id) end
    out[#out + 1] = " "
    if #s.quests == 0 then
        out[#out + 1] = "|cffffd100Quests|r: none here - only grinding"
    else
        out[#out + 1] = "|cffffd100Quests|r"
        local log = G().QuestLog()
        local who = OMQ.NextQuest and OMQ.NextQuest.Me and OMQ.NextQuest.Me() or nil
        for _, id in ipairs(s.quests) do
            local t = G().QuestTitle(id)
            if log[id] then out[#out + 1] = "|cff7fe07f" .. t .. " (in your log)|r"
            elseif OMQ.NextQuest and OMQ.NextQuest.CanTake(id, who, log) then out[#out + 1] = t .. " |cffb8a06b(pick up)|r"
            else out[#out + 1] = "|cff8a8a8a" .. t .. " (not for you now)|r" end
        end
    end
    local last = G().LastOn(s)
    out[#out + 1] = " "
    if last then
        local st = G().Stats(last)
        out[#out + 1] = string.format("Your last run: %s XP/h, %s kills/h, %s gold/h", UI.Short(st.xph), UI.Num(st.kph), UI.Money(st.gph))
    else
        out[#out + 1] = "|cff8a8a8aNo run of yours here yet.|r"
    end
    return out
end

function UI:Render()
    if not win then return end
    local level = UnitLevel and tonumber((UnitLevel("player"))) or 1
    local list = UI.Entries(level)
    UI._entries = list
    if level < G().FIRST then
        sub:SetText(string.format("Grind spots start at level %d. Your level: %d.", G().FIRST, level))
    else
        sub:SetText(string.format("Your level: %d. Pick a spot - a short route over its quests, then the arrow leads you there.", level))
    end
    UI.offset = math.max(0, math.min(UI.offset, math.max(0, #list - ROWS)))
    if not UI.sel and list[1] then UI.sel = list[1].spot.key end
    local view = { rows = {} }
    UI._view = view
    for i = 1, ROWS do
        local r, e = rows[i], list[UI.offset + i]
        if e then
            local s = e.spot
            r.key = s.key
            r.lv:SetText(e.alt and "" or string.format("%d+%d", e.pair.lo, e.pair.hi))
            r.name:SetText(s.name)
            local c = e.alt and GREY or (e.own and GOLD or { 1, 1, 1 })
            r.name:SetTextColor(c[1], c[2], c[3])
            r.zone:SetText(G().ZoneName(s.map) .. (e.alt and " - alternative" or ""))
            local last = G().LastOn(s)
            r.right:SetText(last and (UI.Short(G().Stats(last).xph) .. " XP/h") or (#s.quests .. (#s.quests == 1 and " quest" or " quests")))
            if s.key == UI.sel then r.bg:SetColorTexture(RED[1], RED[2], RED[3], 0.30)
            elseif e.own then r.bg:SetColorTexture(RED[1], RED[2], RED[3], 0.14)
            else r.bg:SetColorTexture(1, 1, 1, 0.03) end
            r:Show()
            view.rows[#view.rows + 1] = { key = s.key, name = s.name, own = e.own, alt = e.alt }
        else
            r.key = nil
            r:Hide()
        end
    end
    local s = UI.sel and G().LevelSpot(UI.sel)
    if s then
        detail.title:SetText(s.name)
        local lines = UI.DetailLines(s)
        view.detail = lines
        detail.text:SetText(table.concat(lines, "\n"))
        local r = G():Run()
        startBtn:SetText((r and r.spot.key == s.key) and "Running" or "Start Run")
        startBtn:Show()
    else
        detail.title:SetText(""); detail.text:SetText(""); startBtn:Hide()
    end
end

function UI:Select(key)
    if not key then return end
    UI.sel = key
    UI:Render()
end
function UI:StartSelected()
    local key = UI.sel
    if not key then return false end
    local r = G():Run()
    if r and r.spot.key == key then return false end
    local function go() G():Choose(key); UI:Close() end
    if G():Measuring() then confirm("OMQ_GRIND_REPLACE", "End the running Grind Run and start this one?", go) else go() end
    return true
end

function UI:Open()
    if not win then buildWindow() end
    UI.sel = nil
    UI.offset = 0
    win:Show()
    UI:Render()
end
function UI:Close() if win then win:Hide() end end
function UI:IsOpen() return win and win:IsShown() or false end
function UI:Toggle() if UI:IsOpen() then UI:Close() else UI:Open() end end

----------------------------------------------------------------------
-- The route in the tracker's place
----------------------------------------------------------------------
function UI.TrackerView()
    local r = G():Run()
    if not r or (r.phase ~= "go" and r.phase ~= "turnin") then return nil end
    local list = {}
    local pairText = r.spot.pair and string.format("%d+%d ", r.spot.pair, r.spot.pair + 1) or ""
    if r.phase == "go" then
        for _, e in ipairs(G().RouteQuests(r)) do
            local t
            if e.state == "log" then t = "|cff7fe07f+|r " .. e.title
            elseif e.state == "pick" then t = "Pick up: " .. e.title
            else t = "|cff8a8a8aleft out: " .. e.title .. "|r" end
            list[#list + 1] = { text = t, cells = {} }
        end
        local d = G().Dist(r.spot)
        list[#list + 1] = { text = "|cffffd100Grind spot: " .. (r.spot.name or "?") .. (d and string.format(" - %d yd", math.floor(d)) or "") .. "|r", cells = {} }
    else
        for _, t in ipairs(G().TurnIns(r)) do list[#list + 1] = { text = "Turn in: " .. t.title, cells = {} } end
    end
    list[#list + 1] = { text = "|cff8a8a8aRight click: end the run|r", cells = {} }
    return { run = r.phase == "go" and "GRIND RUN" or "GRIND RUN - TURN IN", grind = true,
             title = pairText .. (r.spot.name or "Grind spot"), showNav = false, stamp = false, cols = {}, rows = list }
end
function UI:TrackerClick(b)
    if not UI.TrackerView() then return false end
    if b == "RightButton" then
        confirm("OMQ_GRIND_END", "End the Grind Run now?", function()
            if G():Phase() == "turnin" then G():Close() else G():Finish("cancel") end
        end)
    end
    return true
end

OMQ:On("GRIND_CHANGED", function() if UI:IsOpen() then UI:Render() end end)
