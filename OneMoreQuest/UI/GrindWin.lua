-- One More Quest: the grind window (decision 952)
--   Opens on the grind spot of a Grind Run and stays until it is closed after the run. A small movable bar:
--     on the spot  - "At the grind spot" and Start (the measuring begins only with this click); x ends the run
--     measuring    - time, kills per hour, XP per hour (kill XP), gold per hour (coins looted + vendor value of the
--                    drops); Pause / Go on, "+" makes it big, x ends the run after a question
--     ended        - the final numbers; x closes it (then the arrow leads to the turn-ins, if any)
--   Big: under the bar the totals and an icon (the mob's 3D model) of every mob killed with its kills; the mouse on an
--   icon: kills, gold per kill (coins + vendor value) and its loot. Place and size are kept (OMQDB.grind.win).
-- Plain frames without protected calls.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local U = {}
OMQ.GrindWinUI = U

U.W = 450
U.BAR_H = 32
U.ICON = 46
U.COLS = 7
U.GAP = 10

local RED = { 0.86, 0.26, 0.22 }
local TAN = { 0.72, 0.63, 0.42 }
local GOLD = { 1.00, 0.82, 0.00 }
local BLUE = { 0.62, 0.82, 1.00 }

local win, icons = nil, {}
local function G() return OMQ.Grind end
local function GU() return OMQ.GrindUI end
local function call(f, ...)
    if not f then return nil end
    local ok, a, b, c = pcall(f, ...)
    if ok then return a, b, c end
    return nil
end
local function saved()
    local g = G().DB()
    g.win = g.win or {}
    return g.win
end
local function button(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 60, h or 22)
    b:SetText(text)
    return b
end

-- the window is shown on the spot, while measuring and after the end
function U.Wanted()
    local p = G():Phase()
    return p == "ready" or p == "run" or p == "done"
end
function U.Big() return saved().big and true or false end

local function place()
    local s = saved()
    win:ClearAllPoints()
    if s.x and s.y then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x, s.y)
    else win:SetPoint("TOP", UIParent, "TOP", 0, -140) end
end
local function keep()
    local l, t = win:GetLeft(), win:GetTop()
    if type(l) == "number" and type(t) == "number" then
        local s = saved()
        s.x, s.y = math.floor(l + 0.5), math.floor(t + 0.5)
    end
end
U.Keep = keep

local function text(parent, font, x, col)
    local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    f:SetPoint("LEFT", parent, "LEFT", x, 0)
    f:SetJustifyH("LEFT")
    if col then f:SetTextColor(col[1], col[2], col[3]) end
    return f
end

local function build()
    win = CreateFrame("Frame", "OneMoreQuestGrindWin", UIParent)
    win:SetSize(U.W, U.BAR_H)
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); keep(); place() end)
    GU().FrameBox(win, RED)
    local bar = CreateFrame("Frame", nil, win)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetSize(U.W, U.BAR_H)
    win.bar = bar
    win.time = text(bar, "GameFontNormal", 10, TAN)
    win.kph = text(bar, "GameFontHighlight", 58)
    win.xph = text(bar, "GameFontHighlight", 134, BLUE)
    win.gph = text(bar, "GameFontHighlight", 214, GOLD)
    win.msg = text(bar, "GameFontNormal", 10, GOLD)
    win.start = button(bar, "Start", 70, 22)
    win.start:SetPoint("RIGHT", bar, "RIGHT", -34, 0)
    win.start:SetScript("OnClick", function() G():Start() end)
    win.pause = button(bar, "Pause", 58, 22)
    win.pause:SetPoint("RIGHT", bar, "RIGHT", -60, 0)
    win.pause:SetScript("OnClick", function() G():TogglePause() end)
    win.size = button(bar, "+", 24, 22)
    win.size:SetPoint("RIGHT", bar, "RIGHT", -32, 0)
    win.size:SetScript("OnClick", function() U.SetBig(not U.Big()) end)
    win.close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
    win.close:SetSize(28, 28)
    win.close:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    win.close:SetScript("OnClick", function() U.CloseClick() end)
    win.totals = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.totals:SetPoint("TOPLEFT", 10, -U.BAR_H - 4)
    win.totals:SetWidth(U.W - 20)
    win.totals:SetJustifyH("LEFT")
    win.none = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.none:SetPoint("TOPLEFT", 10, -U.BAR_H - 24)
    win.none:SetText("No kill yet.")
    win:SetScript("OnUpdate", function(_, e)
        U.acc = (U.acc or 0) + (e or 0)
        if U.acc >= 1 then U.acc = 0; U.Refresh() end
    end)
    place()
    win:Hide()
end

-- an icon per killed mob: its 3D model (the creature by its npc id), the kills under it
local function icon(i)
    local b = icons[i]
    if b then return b end
    b = CreateFrame("Button", nil, win)
    b:SetSize(U.ICON, U.ICON + 14)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetPoint("TOPLEFT", 0, 0)
    b.back:SetSize(U.ICON, U.ICON)
    b.back:SetColorTexture(0.42, 0.35, 0.23, 1)
    b.inner = b:CreateTexture(nil, "BORDER")
    b.inner:SetPoint("TOPLEFT", 2, -2)
    b.inner:SetSize(U.ICON - 4, U.ICON - 4)
    b.inner:SetColorTexture(0.04, 0.04, 0.05, 1)
    b.model = CreateFrame("PlayerModel", nil, b)
    b.model:SetPoint("TOPLEFT", 3, -3)
    b.model:SetSize(U.ICON - 6, U.ICON - 6)
    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.count:SetPoint("TOP", b, "TOP", 0, -U.ICON - 1)
    b:SetScript("OnEnter", function(self) U.ShowTip(self) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    icons[i] = b
    return b
end

local function setModel(b, npc)
    if b.npc == npc then return end
    b.npc = npc
    call(b.model.ClearModel, b.model)
    call(b.model.SetCreature, b.model, npc)
    call(b.model.SetPortraitZoom, b.model, 1)
end

-- the tooltip lines of a mob: kills, gold per kill (coins + vendor value), its loot
function U.MobLines(m)
    local money = GU().Money
    local out = { { m.name, GOLD } }
    out[#out + 1] = { string.format("Kills: %d", m.n) }
    out[#out + 1] = { string.format("Gold per kill: %s", money(m.per)), GOLD }
    if m.n > 0 then
        out[#out + 1] = { string.format("coins %s + vendor value %s", money(m.coin / m.n), money(m.worth / m.n)), TAN }
    end
    if #m.items == 0 then
        out[#out + 1] = { "No loot yet.", TAN }
    else
        out[#out + 1] = { "Loot:", GOLD }
        local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        for _, it in ipairs(m.items) do
            local ok, name, _, quality = pcall(info or function() end, it.id)
            local col = { 1, 1, 1 }
            if ok and quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
                local q = ITEM_QUALITY_COLORS[quality]
                col = { q.r, q.g, q.b }
            end
            out[#out + 1] = { string.format("%s x%d (%d %%)", (ok and name) or ("Item " .. it.id), it.n,
                math.floor(it.n / math.max(m.n, 1) * 100 + 0.5)), col }
        end
    end
    return out
end
function U.ShowTip(b)
    local m = b and b.mob
    if not (m and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    local lines = U.MobLines(m)
    U._tip = lines
    for i, l in ipairs(lines) do
        local c = l[2] or { 1, 1, 1 }
        if i == 1 then GameTooltip:SetText(l[1], c[1], c[2], c[3]) else GameTooltip:AddLine(l[1], c[1], c[2], c[3]) end
    end
    GameTooltip:Show()
end

-- the texts of the bar and the totals (for the window and the tests)
function U.Texts()
    local r = G():Run()
    if not r then return nil end
    local money = GU().Money
    local s = G().Stats(r)
    local t = { phase = r.phase, paused = r.paused ~= nil }
    t.time = GU().Clock(s.secs)
    t.kph = string.format("%d kills/h", math.floor(s.kph + 0.5))
    t.xph = GU().Short(s.xph) .. " XP/h"
    t.gph = money(s.gph) .. "/h"
    t.totals = string.format("%d kills - %s XP (+%d %% level) - %s (coins %s + vendor value %s)", s.kills, GU().Num(s.xp),
        math.floor(s.pct + 0.5), money(s.gold), money(s.coin), money(s.worth))
    if r.phase == "done" then t.totals = t.totals .. " - ended" end
    return t
end

function U.Refresh()
    if not U.Wanted() then
        if win then win:Hide() end
        return
    end
    if not win then build() end
    local r = G():Run()
    local ready = r.phase == "ready"
    local tx = U.Texts()
    U._texts = tx
    for _, f in ipairs({ win.time, win.kph, win.xph, win.gph }) do if ready then f:Hide() else f:Show() end end
    if ready then
        win.msg:SetText("Grind Run: at the grind spot"); win.msg:Show()
        win.start:Show(); win.pause:Hide(); win.size:Hide()
    else
        win.msg:Hide(); win.start:Hide()
        win.time:SetText(tx.time .. (tx.paused and " II" or ""))
        win.kph:SetText(tx.kph); win.xph:SetText(tx.xph); win.gph:SetText(tx.gph)
        win.size:Show()
        win.size:SetText(U.Big() and "-" or "+")
        if r.phase == "run" then win.pause:Show(); win.pause:SetText(tx.paused and "Go on" or "Pause") else win.pause:Hide() end
    end
    local h = U.BAR_H
    local list = (not ready and U.Big()) and G().MobList(r) or {}
    U._mobs = list
    if not ready and U.Big() then
        win.totals:SetText(tx.totals); win.totals:Show()
        if #list == 0 then win.none:Show() else win.none:Hide() end
        local step = U.ICON + U.GAP
        for i, m in ipairs(list) do
            local b = icon(i)
            b.mob = m
            setModel(b, m.npc)
            b.count:SetText(m.n .. "x")
            local row, col = math.floor((i - 1) / U.COLS), (i - 1) % U.COLS
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", 10 + col * step, -U.BAR_H - 22 - row * (U.ICON + 20))
            b:Show()
        end
        local rowsN = math.max(1, math.ceil(#list / U.COLS))
        h = U.BAR_H + 22 + rowsN * (U.ICON + 20) + 6
    else
        win.totals:Hide(); win.none:Hide()
    end
    for i = #list + 1, #icons do icons[i]:Hide(); icons[i].mob = nil end
    win:SetSize(U.W, h)
    if not win:IsShown() then win:Show() end
end

function U.SetBig(on)
    saved().big = on and true or false
    U.Refresh()
end

-- x: on the spot it ends the run, while measuring it asks first, after the end it closes the window
function U.CloseClick()
    local p = G():Phase()
    if p == "run" then
        GU().Confirm("OMQ_GRIND_STOP", "End the Grind Run now? It is saved in your records.", function() G():Finish("end") end)
    elseif p == "done" then
        G():Close()
    else
        G():Finish("cancel")
    end
    U.Refresh()
end

function U.Shown() return win ~= nil and win:IsShown() end
function U.Reset()
    local s = saved()
    s.x, s.y = nil, nil
    if win then place() end
end

OMQ:On("GRIND_CHANGED", function() U.Refresh() end)
OMQ:On("READY", function() U.Refresh() end)
