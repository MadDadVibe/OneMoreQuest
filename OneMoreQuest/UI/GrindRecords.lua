-- One More Quest: the Grind Run record list (decision 953)
--   Every saved Grind Run of all my characters (OMQDB.grind.records, runs of 5 minutes and more). Opens with the
--   "Records" button of the Grind Run picker or /omq grind records. Left: a row per run with date, character, level,
--   spot, length, kills/h, XP/h and gold/h; a click on a column head sorts by it (again = the other way), XP/h first;
--   the mouse wheel scrolls. A click on a run shows it on the right: the totals and an icon (3D model) per killed mob
--   with the same tooltip as the grind window. Right click on a run deletes it after a question.
-- Plain frames without protected calls.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local R = {}
OMQ.GrindRecordsUI = R

R.ROWS, R.ROW_H = 14, 24
R.LIST_W, R.W, R.H = 600, 920, 470
R.ICON, R.COLS = 46, 5
R.sort, R.desc, R.offset, R.sel = "xph", true, 0, nil

local RED = { 0.86, 0.26, 0.22 }
local TAN = { 0.72, 0.63, 0.42 }
local GOLD = { 1.00, 0.82, 0.00 }

local function G() return OMQ.Grind end
local function GU() return OMQ.GrindUI end

-- the columns: key, head, width, value for sorting, text
R.COLUMNS = {
    { "t", "Date", 92, function(e) return e.rec.t or 0 end,
      function(e) return date and e.rec.t and date("%d.%m. %H:%M", e.rec.t) or "?" end },
    { "char", "Char", 82, function(e) return e.rec.char or "" end, function(e) return e.rec.char or "?" end },
    { "lvl", "Level", 44, function(e) return e.rec.lvl0 or 0 end, function(e) return tostring(e.rec.lvl0 or "?") end },
    { "spot", "Spot", 132, function(e) return e.rec.spot or "" end, function(e) return e.rec.spot or "?" end },
    { "secs", "Time", 56, function(e) return e.st.secs end, function(e) return GU().Clock(e.st.secs) end },
    { "kph", "Kills/h", 52, function(e) return e.st.kph end, function(e) return tostring(math.floor(e.st.kph + 0.5)) end },
    { "xph", "XP/h", 62, function(e) return e.st.xph end, function(e) return GU().Short(e.st.xph) end },
    { "gph", "Gold/h", 70, function(e) return e.st.gph end, function(e) return GU().Money(e.st.gph) end },
}

-- every record with its numbers, sorted
function R.Entries()
    local out = {}
    for i, rec in ipairs(G().Records()) do out[#out + 1] = { rec = rec, st = G().Stats(rec), i = i } end
    local col
    for _, c in ipairs(R.COLUMNS) do if c[1] == R.sort then col = c end end
    col = col or R.COLUMNS[7]
    table.sort(out, function(a, b)
        local x, y = col[4](a), col[4](b)
        if x ~= y then if R.desc then return x > y end return x < y end
        return a.i < b.i
    end)
    return out
end
function R.Find(id)
    for _, rec in ipairs(G().Records()) do if rec.id == id then return rec end end
end

-- the right side in words
function R.DetailLines(rec)
    local st = G().Stats(rec)
    local money = GU().Money
    local out = {}
    out[#out + 1] = string.format("|cffb8a06b%s - %s, level %s%s|r", rec.char or "?", date and rec.t and date("%d.%m.%Y %H:%M", rec.t) or "?",
        tostring(rec.lvl0 or "?"), (rec.lvl1 and rec.lvl0 and rec.lvl1 > rec.lvl0) and (" -> " .. rec.lvl1) or "")
    out[#out + 1] = string.format("Time %s - %d kills (%d/h)", GU().Clock(st.secs), st.kills, math.floor(st.kph + 0.5))
    out[#out + 1] = string.format("|cff9ed1ff%s XP (%s XP/h, +%d %% level)|r", GU().Num(st.xp), GU().Short(st.xph), math.floor(st.pct + 0.5))
    out[#out + 1] = string.format("|cffffd100%s (%s/h)|r - coins %s + vendor value %s", money(st.gold), money(st.gph), money(st.coin), money(st.worth))
    return out
end

local win, head, rows, detail, heads, icons = nil, nil, {}, nil, {}, {}

local function cell(parent, x, w)
    local f = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f:SetPoint("LEFT", parent, "LEFT", x, 0)
    f:SetWidth(w - 4)
    f:SetJustifyH("LEFT")
    if f.SetWordWrap then f:SetWordWrap(false) end
    return f
end

local function icon(i)
    local b = icons[i]
    if b then return b end
    b = CreateFrame("Button", nil, detail)
    b:SetSize(R.ICON, R.ICON + 14)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetPoint("TOPLEFT", 0, 0)
    b.back:SetSize(R.ICON, R.ICON)
    b.back:SetColorTexture(0.42, 0.35, 0.23, 1)
    b.model = CreateFrame("PlayerModel", nil, b)
    b.model:SetPoint("TOPLEFT", 3, -3)
    b.model:SetSize(R.ICON - 6, R.ICON - 6)
    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.count:SetPoint("TOP", b, "TOP", 0, -R.ICON - 1)
    b:SetScript("OnEnter", function(self) OMQ.GrindWinUI.ShowTip(self) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    icons[i] = b
    return b
end
local function setModel(b, npc)
    if b.npc == npc then return end
    b.npc = npc
    if b.model.ClearModel then pcall(b.model.ClearModel, b.model) end
    if b.model.SetCreature then pcall(b.model.SetCreature, b.model, npc) end
    if b.model.SetPortraitZoom then pcall(b.model.SetPortraitZoom, b.model, 1) end
end

local function build()
    win = CreateFrame("Frame", "OneMoreQuestGrindRecords", UIParent)
    win:SetSize(R.W, R.H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if win.EnableMouseWheel then win:EnableMouseWheel(true) end
    win:SetScript("OnMouseWheel", function(_, d) R:Scroll(d > 0 and -1 or 1) end)
    GU().FrameBox(win, RED)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetTextColor(RED[1], RED[2], RED[3])
    title:SetText("Grind Run - Records")
    win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.sub:SetPoint("TOPLEFT", 200, -16)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() R:Close() end)
    -- column heads: a click sorts
    local x = 14
    for i, c in ipairs(R.COLUMNS) do
        local h = CreateFrame("Button", nil, win)
        h:SetSize(c[3], 18)
        h:SetPoint("TOPLEFT", x, -40)
        h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h.text:SetPoint("LEFT", 2, 0)
        h.key = c[1]
        h:SetScript("OnClick", function(self) R:SortBy(self.key) end)
        heads[i] = h
        x = x + c[3]
    end
    for i = 1, R.ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(R.LIST_W, R.ROW_H - 2)
        r:SetPoint("TOPLEFT", 14, -60 - (i - 1) * R.ROW_H)
        if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.cells = {}
        local cx = 2
        for j, c in ipairs(R.COLUMNS) do r.cells[j] = cell(r, cx, c[3]); cx = cx + c[3] end
        r:SetScript("OnClick", function(self, b) R:RowClick(self.id, b) end)
        r:Hide()
        rows[i] = r
    end
    win.none = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    win.none:SetPoint("TOPLEFT", 20, -70)
    win.none:SetText("No Grind Run saved yet. Runs of 5 minutes and more are kept here.")
    detail = CreateFrame("Frame", nil, win)
    detail:SetPoint("TOPLEFT", R.LIST_W + 30, -40)
    detail:SetPoint("BOTTOMRIGHT", -14, 14)
    detail.title = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    detail.title:SetPoint("TOPLEFT", 0, 0)
    detail.title:SetWidth(R.W - R.LIST_W - 44)
    detail.title:SetJustifyH("LEFT")
    detail.text = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail.text:SetPoint("TOPLEFT", 0, -24)
    detail.text:SetWidth(R.W - R.LIST_W - 44)
    detail.text:SetJustifyH("LEFT")
    detail.text:SetJustifyV("TOP")
    detail.hint = detail:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    detail.hint:SetPoint("BOTTOMLEFT", 0, 0)
    detail.hint:SetText("Right click on a run: delete it")
    win:Hide()
end

function R:Render()
    if not win then return end
    local list = R.Entries()
    R._entries = list
    win.sub:SetText(string.format("%d runs", #list))
    for i, c in ipairs(R.COLUMNS) do
        local mark = (c[1] == R.sort) and (R.desc and " v" or " ^") or ""
        heads[i].text:SetText(c[2] .. mark)
    end
    R.offset = math.max(0, math.min(R.offset, math.max(0, #list - R.ROWS)))
    if R.sel and not R.Find(R.sel) then R.sel = nil end
    if not R.sel and list[1] then R.sel = list[1].rec.id end
    local view = { rows = {} }
    R._view = view
    for i = 1, R.ROWS do
        local r, e = rows[i], list[R.offset + i]
        if e then
            r.id = e.rec.id
            local texts = {}
            for j, c in ipairs(R.COLUMNS) do texts[j] = c[5](e); r.cells[j]:SetText(texts[j]) end
            if e.rec.id == R.sel then r.bg:SetColorTexture(RED[1], RED[2], RED[3], 0.30)
            else r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02) end
            r:Show()
            view.rows[#view.rows + 1] = texts
        else
            r.id = nil
            r:Hide()
        end
    end
    if #list == 0 then win.none:Show() else win.none:Hide() end
    local rec = R.sel and R.Find(R.sel)
    local mobs = {}
    if rec then
        detail.title:SetText(rec.spot or "?")
        local lines = R.DetailLines(rec)
        view.detail = lines
        detail.text:SetText(table.concat(lines, "\n"))
        detail.hint:Show()
        mobs = G().MobList(rec)
    else
        detail.title:SetText(""); detail.text:SetText(""); detail.hint:Hide()
    end
    R._mobs = mobs
    local step = R.ICON + 10
    for i, m in ipairs(mobs) do
        local b = icon(i)
        b.mob = m
        setModel(b, m.npc)
        b.count:SetText(m.n .. "x")
        local row, col = math.floor((i - 1) / R.COLS), (i - 1) % R.COLS
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", detail, "TOPLEFT", col * step, -100 - row * (R.ICON + 20))
        b:Show()
    end
    for i = #mobs + 1, #icons do icons[i]:Hide(); icons[i].mob = nil end
end

function R:SortBy(key)
    if R.sort == key then R.desc = not R.desc else R.sort, R.desc = key, (key ~= "char" and key ~= "spot") end
    R.offset = 0
    R:Render()
end
function R:Scroll(step)
    R.offset = math.max(0, math.min(R.offset + step, math.max(0, #G().Records() - R.ROWS)))
    R:Render()
end
function R:RowClick(id, b)
    if not id then return end
    if b == "RightButton" then
        local rec = R.Find(id)
        if not rec then return end
        GU().Confirm("OMQ_GRIND_RECORD_DELETE", string.format("Delete the Grind Run %s of %s?", rec.spot or "?", rec.char or "?"), function()
            G().DeleteRecord(id)
            R:Render()
        end)
        return
    end
    R.sel = id
    R:Render()
end

function R:Open()
    if not win then build() end
    R.offset = 0
    win:Show()
    R:Render()
end
function R:Close() if win then win:Hide() end end
function R:IsOpen() return win ~= nil and win:IsShown() end
function R:Toggle() if R:IsOpen() then R:Close() else R:Open() end end

OMQ:On("GRIND_CHANGED", function() if R:IsOpen() then R:Render() end end)
