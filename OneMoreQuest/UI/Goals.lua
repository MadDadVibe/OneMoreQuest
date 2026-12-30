-- One More Quest: goals with a time limit, the windows (decision 1029)
--   * the window "Set a goal" (check bar icon, /omq goal): kind Gold / Level-up / Dungeon, the gold amount, the time
--     (buttons 15 min to 2 h or minutes typed in), Start.
--   * the goal card: one row per running goal with its progress bar, the time left and a pace hint (green on track,
--     yellow or red minutes behind). Drag moves it; it hangs by its top edge, so more rows only make it longer at the
--     bottom (window rule). Shift + right click on a row gives that goal up.
--   * the result card at the top of the screen when a goal ends: reached (gold edge, a sound) or missed (grey edge, no
--     sound). 14 s, the mouse over it holds it, right click or x closes it.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local U = {}
OMQ.GoalsUI = U

U.SHOW = 14
U.W = 270
U.ROW = 40
U.ICONS = { gold = "Interface\\Icons\\INV_Misc_Coin_02", level = "Interface\\Icons\\INV_Misc_Book_11",
            dungeon = "Interface\\Icons\\INV_Misc_Key_03" }
U.LABELS = { gold = "Gold", level = "Level-up", dungeon = "Dungeon" }
U.HINTS = { gold = "Looted coins, vendor sales and quest gold count - no auctions, no mail, no trades.",
            level = "Reach the next level.",
            dungeon = "Kill the end boss. Inside a dungeon the time counts from entering it, outside it starts at the next dungeon." }
local PACE = { good = { 0.25, 0.82, 0.25 }, close = { 1, 0.82, 0 }, bad = { 1, 0.42, 0.31 } }

local function S() return OMQ.Skin end
local function G() return OMQ.Goals end

----------------------------------------------------------------------
-- The window "Set a goal"
----------------------------------------------------------------------
local win
U.kind, U.minutes = "gold", 60

local function minutesText(m)
    if m % 60 == 0 then return (m / 60) .. " h" end
    if m > 60 then return string.format("%d:%02d h", math.floor(m / 60), m % 60) end
    return m .. " min"
end

local function paintWin()
    if not win then return end
    local K = S()
    for k, b in pairs(win.kinds) do
        local running = G().Get(k) ~= nil
        K.Paint(b, U.kind == k)
        b:SetText(U.LABELS[k] .. (running and " *" or ""))
    end
    for _, b in ipairs(win.times) do K.Paint(b, b.min == U.minutes) end
    win.hint:SetText(U.HINTS[U.kind] or "")
    if U.kind == "gold" then win.goldLabel:Show(); win.gold:Show() else win.goldLabel:Hide(); win.gold:Hide() end
    local running = G().Get(U.kind)
    win.start:SetText(running and "Running" or "Start")
    win.err:SetText(running and ("Running: " .. G().Title(running) .. " (Shift + right click on the goal card gives it up)") or "")
end
U.Paint = paintWin

function U.Start()
    local Gl = G()
    local minutes = U.minutes
    local typed = win and win.mins and win.mins:GetText()
    if typed and typed ~= "" then
        minutes = Gl.ParseTime(typed)
        if not minutes then win.err:SetText("Time: type minutes (90) or hours (2h, 1:30)"); return nil end
    end
    local copper
    if U.kind == "gold" then
        copper = Gl.ParseGold(win and win.gold:GetText() or "")
        if not copper then win.err:SetText("How much gold? (20 or 20g 50s)"); return nil end
    end
    local g, why = Gl.Add(U.kind, minutes, copper)
    if not g then win.err:SetText(why or "?"); return nil end
    win:Hide()
    return g
end

local function edit(parent, w)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20)
    if e.SetAutoFocus then e:SetAutoFocus(false) end
    if e.SetFontObject then pcall(e.SetFontObject, e, "ChatFontNormal") end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); U.Start() end)
    return e
end

local function buildWin()
    local K = S()
    win = CreateFrame("Frame", "OneMoreQuestGoalWindow", UIParent)
    win:SetSize(330, 214)
    win:SetPoint("TOP", UIParent, "TOP", 0, -170)
    win:SetFrameStrata("DIALOG")
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); K.PinTop(self) end)
    K.Window(win)
    K.Strip(win)
    local title = K.Title(win, 15)
    title:SetPoint("TOPLEFT", 10, -7)
    title:SetText("Set a goal")
    local x = K.Close(win, function() win:Hide() end)
    x:SetPoint("TOPRIGHT", -4, -4)
    win.kinds = {}
    for i, k in ipairs({ "gold", "level", "dungeon" }) do
        local b = K.Button(win, 98, 22, U.LABELS[k])
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 104, -38)
        b:SetScript("OnClick", function() U.kind = k; paintWin() end)
        win.kinds[k] = b
    end
    win.hint = K.Text(win, 11, K.DIM)
    win.hint:SetPoint("TOPLEFT", 12, -68)
    win.hint:SetWidth(306)
    if win.hint.SetWordWrap then win.hint:SetWordWrap(true) end
    win.goldLabel = K.Text(win, 12, K.SAND)
    win.goldLabel:SetPoint("TOPLEFT", 12, -102)
    win.goldLabel:SetText("Gold:")
    win.gold = edit(win, 90)
    win.gold:SetPoint("TOPLEFT", 64, -98)
    win.gold:SetText("20")
    local tl = K.Text(win, 12, K.SAND)
    tl:SetPoint("TOPLEFT", 12, -132)
    tl:SetText("Time:")
    win.times = {}
    for i, m in ipairs(G().TIMES) do
        local b = K.Button(win, 48, 20, minutesText(m), 11)
        b.min = m
        b:SetPoint("TOPLEFT", 58 + (i - 1) * 52, -128)
        b:SetScript("OnClick", function() U.minutes = m; if win.mins then win.mins:SetText("") end; paintWin() end)
        win.times[i] = b
    end
    local ml = K.Text(win, 11, K.DIM)
    ml:SetPoint("TOPLEFT", 58, -158)
    ml:SetText("or minutes:")
    win.mins = edit(win, 60)
    win.mins:SetPoint("TOPLEFT", 132, -154)
    win.start = K.Button(win, 90, 24, "Start", 13)
    win.start:SetPoint("BOTTOMRIGHT", -10, 10)
    win.start:SetScript("OnClick", function() U.Start() end)
    win.err = K.Text(win, 11, K.RED)
    win.err:SetPoint("BOTTOMLEFT", 12, 16)
    win.err:SetWidth(210)
    if win.err.SetWordWrap then win.err:SetWordWrap(true) end
    win:Hide()
end

function U.Open()
    if not win then buildWin() end
    -- the first kind that is free
    if G().Get(U.kind) then
        for _, k in ipairs(G().KINDS) do if not G().Get(k) then U.kind = k; break end end
    end
    win.err:SetText("")
    paintWin()
    win:Show()
end
function U.Toggle()
    if win and win:IsShown() then win:Hide() else U.Open() end
end
function U.Window() return win end

----------------------------------------------------------------------
-- The goal card
----------------------------------------------------------------------
local card
local rows = {}

local function place()
    if not card then return end
    card:ClearAllPoints()
    local p = G().Pos()
    if p and type(p[1]) == "number" and type(p[2]) == "number" then
        card:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
    else
        card:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -230)
    end
end
U.Place = place

local function rowTip(row)
    local g = row.goal
    if not (g and GameTooltip) then return end
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    GameTooltip:SetText(G().Title(g))
    GameTooltip:AddLine(U.HINTS[g.kind] or "", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Shift + right click: give this goal up", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function makeRow(i)
    local K = S()
    local r = CreateFrame("Button", nil, card)
    r:SetSize(U.W - 8, U.ROW - 2)
    r:SetPoint("TOPLEFT", 4, -(20 + (i - 1) * U.ROW))
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("LEFT", 2, 0)
    r.title = K.Text(r, 12, K.GOLD)
    r.title:SetPoint("TOPLEFT", 38, -2)
    r.value = K.Text(r, 11, K.SAND)
    r.value:SetPoint("TOPRIGHT", -4, -3)
    if r.value.SetJustifyH then r.value:SetJustifyH("RIGHT") end
    r.bar = K.Bar(r, U.W - 52, 5)
    r.bar:SetPoint("TOPLEFT", 38, -18)
    r.left = K.Text(r, 11, K.DIM)
    r.left:SetPoint("TOPLEFT", 38, -25)
    r.pace = K.Text(r, 11, K.DIM)
    r.pace:SetPoint("TOPRIGHT", -4, -25)
    if r.pace.SetJustifyH then r.pace:SetJustifyH("RIGHT") end
    if r.RegisterForClicks then r:RegisterForClicks("RightButtonUp") end
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() and self.goal then
            G().Cancel(self.goal.kind)
        end
    end)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- the card is dragged by its rows too
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", function() card:StartMoving() end)
    r:SetScript("OnDragStop", function() U.DragStop() end)
    rows[i] = r
    return r
end

function U.DragStop()
    if not card then return end
    card:StopMovingOrSizing()
    local l, t = S().PinTop(card)
    if l then G().SetPos(l, t) end
end

local function buildCard()
    local K = S()
    card = CreateFrame("Frame", "OneMoreQuestGoals", UIParent)
    card:SetSize(U.W, 60)
    card:SetFrameStrata("MEDIUM")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetMovable(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", function(self) self:StartMoving() end)
    card:SetScript("OnDragStop", function() U.DragStop() end)
    K.Window(card, 0.9)
    local head = K.Text(card, 10, K.DIM)
    head:SetPoint("TOPLEFT", 8, -5)
    head:SetText("GOALS")
    card.head = head
    place()
    card:Hide()
end

function U.Refresh()
    local list = G().List()
    if #list == 0 then
        if card then card:Hide() end
        return
    end
    if not card then buildCard() end
    local K = S()
    for i, g in ipairs(list) do
        local r = rows[i] or makeRow(i)
        r.goal = g
        r.icon:SetTexture(U.ICONS[g.kind])
        r.title:SetText(G().Title(g))
        local share, text, pace, state = G().Progress(g)
        r.value:SetText(text)
        K.BarSet(r.bar, share)
        local left = G().Left(g)
        r.left:SetText(left and (G().Clock(left) .. " left") or "waiting")
        local c = PACE[state] or K.DIM
        r.pace:SetText(pace or "")
        r.pace:SetTextColor(c[1], c[2], c[3])
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide(); rows[i].goal = nil end
    card.omqH = 24 + #list * U.ROW
    card:SetHeight(card.omqH)
    card:Show()
end
function U.Card() return card end
function U.Rows() return rows end

----------------------------------------------------------------------
-- The result card
----------------------------------------------------------------------
local toast, hideAt

local function buildToast()
    local K = S()
    toast = CreateFrame("Frame", "OneMoreQuestGoalResult", UIParent)
    toast:SetSize(340, 96)
    toast:SetPoint("TOP", UIParent, "TOP", 0, -150)
    toast:SetFrameStrata("DIALOG")
    toast:EnableMouse(true)
    toast.bg, toast.edges = K.Window(toast)
    toast.head = K.Text(toast, 11, K.DIM)
    toast.head:SetPoint("TOP", 0, -10)
    toast.title = K.Title(toast, 17)
    toast.title:SetPoint("TOP", 0, -26)
    toast.line = K.Text(toast, 12, K.SAND)
    toast.line:SetPoint("TOP", 0, -52)
    toast.line2 = K.Text(toast, 11, K.DIM)
    toast.line2:SetPoint("TOP", 0, -70)
    for _, fs in ipairs({ toast.head, toast.title, toast.line, toast.line2 }) do
        if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
    end
    local x = K.Close(toast, function() U.HideResult() end)
    x:SetPoint("TOPRIGHT", -4, -4)
    toast:SetScript("OnMouseUp", function(_, b) if b == "RightButton" then U.HideResult() end end)
    toast:Hide()
end

-- the lines of a result card for one ended goal
function U.ResultLines(e)
    local Gl = G()
    local head = e.won and "GOAL REACHED" or "GOAL MISSED"
    local title, line
    if e.kind == "gold" then
        title = e.won and (Gl.Gold(e.target) .. " farmed") or (Gl.Gold(e.target) .. " not reached")
        line = e.won and ("in " .. Gl.Span(e.used) .. " (" .. Gl.Span(math.max(0, e.lim - e.used)) .. " to spare)")
            or (Gl.Gold(e.got) .. " of " .. Gl.Gold(e.target) .. " in " .. Gl.Span(e.lim))
    elseif e.kind == "level" then
        title = "Level " .. ((e.lvl0 or 0) + 1)
        line = e.won and ("in " .. Gl.Span(e.used) .. " (" .. Gl.Span(math.max(0, e.lim - e.used)) .. " to spare)")
            or ((e.miss and (Gl.Num(e.miss) .. " XP were missing") or "not reached") .. " after " .. Gl.Span(e.lim))
    else
        title = e.nm or "Dungeon"
        line = e.won and ("End boss down in " .. Gl.Span(e.used) .. " (" .. Gl.Span(math.max(0, e.lim - e.used)) .. " to spare)")
            or ("End boss not down in " .. Gl.Span(e.lim))
    end
    local s = Gl.Saved()
    local line2 = s and string.format("%d reached, %d missed", s.won or 0, s.lost or 0) or ""
    return head, title, line, line2
end

function U.ShowResult(e)
    if not e then return end
    if not toast then buildToast() end
    local K = S()
    local head, title, line, line2 = U.ResultLines(e)
    toast.head:SetText(head)
    toast.title:SetText(title)
    toast.line:SetText(line)
    toast.line2:SetText(line2)
    local c = e.won and K.GOLD or K.FAINT
    toast.title:SetTextColor(c[1], c[2], c[3])
    K.EdgeColor(toast.edges, e.won and K.EDGE or { 0.35, 0.35, 0.37 })
    U._shown = { head = head, title = title, line = line, won = e.won }
    toast:Show()
    hideAt = GetTime() + U.SHOW
    if e.won and OMQ.Sound and OMQ.Sound.Play then pcall(OMQ.Sound.Play, OMQ.Sound, "done") end
end
function U.HideResult()
    if toast then toast:Hide() end
    hideAt = nil
    U._shown = nil
end
function U.ResultShown() return toast and toast:IsShown() or false end

function U.Tick()
    U.Refresh()
    if not hideAt then return end
    if toast and toast.IsMouseOver and toast:IsMouseOver() then hideAt = math.max(hideAt, GetTime() + 3); return end
    if GetTime() >= hideAt then U.HideResult() end
end

OMQ:On("GOAL_DONE", function(e) local ok, err = pcall(U.ShowResult, e); if not ok then OMQ:Error("goals", err) end end)
OMQ:On("GOALS_CHANGED", function()
    local ok, err = pcall(function() U.Refresh(); if win and win:IsShown() then paintWin() end end)
    if not ok then OMQ:Error("goals", err) end
end)
OMQ:On("GOALS_TICK", function() local ok, err = pcall(U.Tick); if not ok then OMQ:Error("goals", err) end end)
