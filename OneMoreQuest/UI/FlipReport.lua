-- One More Quest - the flip report (decision 939, MadDadVibe): /omq flip report or the coin button in the Stats tab of
-- the flip helper opens one window with the lifetime numbers of all item flips (OMQDB.flip is kept for the account,
-- so it is all characters together): the profit with ROI / per flip / per day, the profit of the last 14 days as bars
-- with the record day, where the gold went (revenue, what the finished pieces cost, lost deposits, profit), four tiles,
-- what became of the bought pieces, a hall of fame (best and worst flip, best suffix, best level range), the profit per
-- suffix and milestones with a bar to the next profit milestone. Purely visual: no buy or sell rule reads it.
-- Each day's profit is kept for good in OMQDB.flip.days (Berlin date -> profit, sales); the first time it is filled
-- from the time log (decision 762, the last 5000 sales and returns).

local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest
local R = {}
OMQ.FlipReport = R

local function F() return OMQ.Flip end
local function stamp() return (time and time()) or 0 end
local function db()
    OMQDB = OMQDB or {}
    OMQDB.flip = OMQDB.flip or {}
    return OMQDB.flip
end

R.FLIP_START = 1795734000         -- 2026-11-27 00:00 Berlin: item flips came with 1.3.324 (decision 721)
R.DAYS_SHOWN = 14
R.MIN_DONE = 10                   -- a suffix needs this many finished pieces for "best suffix"
R.PROFIT_STEPS = { 100, 250, 500, 1000, 2500, 5000 }   -- gold
R.SALE_STEPS = { 100, 500, 1000, 2000, 5000 }
R.DAY_BADGE = 100                 -- gold in one day
R.FLIP_BADGE = 10                 -- gold from one item
R.MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

----------------------------------------------------------------------
-- the days
----------------------------------------------------------------------
-- the Berlin calendar day of a UTC time: "2026-12-19"
function R.DayKey(utc)
    utc = tonumber(utc) or stamp()
    if not date then return "?" end
    local h = F().BerlinClock(utc)
    local uh = tonumber(date("!%H", utc)) or 0
    local off = ((h or uh) - uh) % 24
    return date("!%Y-%m-%d", utc + off * 3600)
end
function R.DayLabel(key)
    local m, d = tostring(key):match("^%d+%-(%d+)%-(%d+)$")
    if not m then return tostring(key) end
    return (R.MONTHS[tonumber(m)] or m) .. " " .. tonumber(d)
end
local function addDay(d, e)
    local k = R.DayKey(e.t)
    local r = d.days[k] or { g = 0, s = 0 }
    d.days[k] = r
    r.g = r.g + (tonumber(e.g) or 0)
    if e.s == 1 then r.s = r.s + 1 end
end
-- once: the days from the time log, and the start of the records (the log is cut at 5000 entries: when it is full or
-- holds fewer events than the item records, the flips started before it - with the flips themselves, R.FLIP_START)
function R.InitDays()
    local d = db()
    if d.daysInit then return end
    d.daysInit = true
    d.days = d.days or {}
    local times = d.times or {}
    for _, e in ipairs(times) do addDay(d, e) end
    local events = 0
    for _, it in pairs(d.items or {}) do events = events + (it.s or 0) + (it.u or 0) end
    local first = times[1] and tonumber(times[1].t)
    if not first or #times >= (F().TIMES_KEEP or 5000) or events > #times then
        d.since = math.min(first or stamp(), R.FLIP_START)
        if not first and events == 0 then d.since = stamp() end
    else d.since = first end
end
-- each new sale / return (F.NoteTime): its day; the first call fills the days from the log, this entry included
function R.NoteDay(e)
    local d = db()
    if not d.daysInit then R.InitDays(); return end
    d.days = d.days or {}
    if type(e) == "table" then addDay(d, e) end
    if frame and frame:IsShown() then R.Paint() end
end

----------------------------------------------------------------------
-- the numbers
----------------------------------------------------------------------
local function median(l)
    if #l == 0 then return nil end
    table.sort(l)
    local m = math.floor((#l + 1) / 2)
    if #l % 2 == 0 then return (l[m] + l[m + 1]) / 2 end
    return l[m]
end
local function profitOf(r)
    return (r.got or 0) - (r.cost or 0) - (r.fees or 0), (r.s or 0) + (r.v or 0) + (r.d or 0)
end
local function sfxLabel(key)
    if key == "other" then return "others" end
    return key:sub(1, 1):upper() .. key:sub(2)
end
function R.Data(nowT)
    nowT = tonumber(nowT) or stamp()
    R.InitDays()
    local f, d = F(), db()
    local t = f.Totals()
    local out = { t = t, profit = t.profit, revenue = t.got, cost = t.cost, fees = t.fees }
    local done = t.s + t.v + t.d
    out.done = done
    out.roi = t.cost > 0 and t.profit / t.cost or nil
    out.perFlip = done > 0 and t.profit / done or nil
    out.since = d.since or nowT
    out.daysRun = math.max(1, math.floor((nowT - out.since) / 86400) + 1)
    out.perDay = t.profit / out.daysRun
    out.soldShare = done > 0 and t.s / done or nil
    out.margin = t.got - t.cost
    out.feeShare = out.margin > 0 and t.fees / out.margin or nil
    out.auctionsPerSale = t.s > 0 and (t.s + t.u) / t.s or nil
    -- the last days and the record day
    out.days, out.last = {}, 0
    for i = R.DAYS_SHOWN - 1, 0, -1 do
        local k = R.DayKey(nowT - i * 86400)
        local r = d.days and d.days[k]
        local g = r and r.g or 0
        out.days[#out.days + 1] = { key = k, g = g, s = r and r.s or 0 }
        out.last = out.last + g
    end
    for k, r in pairs(d.days or {}) do
        if not out.record or r.g > out.record.g or (r.g == out.record.g and k < out.record.key) then out.record = { key = k, g = r.g } end
    end
    if out.record and out.record.g <= 0 then out.record = nil end
    -- the time to sale: the median of the summed AH hours of the sold pieces (decision 823)
    local hs = {}
    for _, s in ipairs(f.SaleHours and f.SaleHours() or {}) do if s.h then hs[#hs + 1] = s.h end end
    out.medianHours = median(hs)
    -- the hall of fame
    for k, it in pairs(d.names or {}) do                  -- decision 963: per item + suffix
        local id, nm = tostring(k):match("^name:(%d+):(.+)$")
        id = tonumber(id)
        local p = id and f.ItemProfit(id, nm)
        if p then
            local name = nm
            if not out.best or p > out.best.p then out.best = { id = id, p = p, name = name } end
            if not out.worst or p < out.worst.p then out.worst = { id = id, p = p, name = name } end
        end
    end
    if out.worst and out.worst.p >= 0 then out.worst = nil end
    if out.best and out.best.p <= 0 then out.best = nil end
    out.sfx = {}
    f.MigrateStats()
    for key, e in pairs(d.sfx or {}) do
        local p, n = profitOf(e.all or {})
        if n > 0 then out.sfx[#out.sfx + 1] = { key = key, name = sfxLabel(key), p = p } end
        local cost = (e.all and e.all.cost) or 0
        if n >= R.MIN_DONE and cost > 0 and key ~= "other" then
            local roi = p / cost
            if not out.bestSfx or roi > out.bestSfx.roi then out.bestSfx = { key = key, name = "of the " .. sfxLabel(key), roi = roi } end
        end
    end
    table.sort(out.sfx, function(a, b) if a.p ~= b.p then return a.p > b.p end return a.key < b.key end)
    for _, key in ipairs(f.BUTTONS or {}) do
        local m = f.METHODS[key]
        if m and not m.multi then
            local p, n = profitOf(f.BracketRec(key))
            if n > 0 and (not out.bestRange or p > out.bestRange.p) then out.bestRange = { key = key, name = m.label, p = p } end
        end
    end
    -- the milestones
    local gold = t.profit / 10000
    out.badges = {}
    local function ladder(steps, have, fmt)
        local top
        for _, s in ipairs(steps) do if have >= s then top = s end end
        if top then out.badges[#out.badges + 1] = string.format(fmt, R.Thousands(top)) end
    end
    ladder(R.PROFIT_STEPS, gold, "%s g profit")
    ladder(R.SALE_STEPS, t.s, "%s sales")
    if out.record and out.record.g >= R.DAY_BADGE * 10000 then out.badges[#out.badges + 1] = R.DAY_BADGE .. " g day" end
    if out.best and out.best.p >= R.FLIP_BADGE * 10000 then out.badges[#out.badges + 1] = R.FLIP_BADGE .. " g flip" end
    local nextStep
    for _, s in ipairs(R.PROFIT_STEPS) do if gold < s then nextStep = s; break end end
    if not nextStep then
        local top = R.PROFIT_STEPS[#R.PROFIT_STEPS]
        nextStep = (math.floor(gold / top) + 1) * top
    end
    local prev = 0
    for _, s in ipairs(R.PROFIT_STEPS) do if s < nextStep then prev = s end end
    if nextStep > R.PROFIT_STEPS[#R.PROFIT_STEPS] then prev = nextStep - R.PROFIT_STEPS[#R.PROFIT_STEPS] end
    out.next = { goal = nextStep, togo = math.max(0, nextStep * 10000 - t.profit),
                 part = math.max(0, math.min(1, (gold - prev) / (nextStep - prev))) }
    local pace = out.last / R.DAYS_SHOWN
    out.next.days = pace > 0 and math.ceil(out.next.togo / pace) or nil
    return out
end

----------------------------------------------------------------------
-- texts
----------------------------------------------------------------------
function R.Thousands(n)
    local s = tostring(math.floor(math.abs(tonumber(n) or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
-- whole gold with thousands commas ("1,346 g"), under 1 gold the silver ("45 s")
function R.Gold(c, sign)
    c = tonumber(c) or 0
    local a = math.abs(c)
    local txt = a >= 10000 and (R.Thousands(math.floor(a / 10000)) .. " g") or (math.floor(a / 100) .. " s")
    if c < 0 then return "-" .. txt end
    return (sign and c > 0 and "+" or "") .. txt
end
function R.Pct(v)
    if not v then return "-" end
    return math.floor(v * 100 + 0.5) .. " %"
end
local function oneDec(v) return string.format("%.2f", v):gsub("0$", "") end
function R.HeroLine(o)
    local p = { "ROI " .. R.Pct(o.roi) }
    if o.perFlip then p[#p + 1] = oneDec(o.perFlip / 10000) .. " g per flip" end
    p[#p + 1] = R.Gold(o.perDay) .. " per day"
    return table.concat(p, "  ·  ")
end
function R.SinceText(o)
    return string.format("Lifetime, all characters  ·  since %s (%d days)", R.DayLabel(R.DayKey(o.since)), o.daysRun)
end
function R.FlowNote(o)
    local a = o.feeShare and string.format("Deposits eat %s of your margin.", R.Pct(o.feeShare)) or "No deposits lost yet."
    if o.auctionsPerSale then a = a .. string.format(" A sale takes %.1f auctions on average.", o.auctionsPerSale) end
    return a
end
function R.HoursText(h)
    if not h then return "-" end
    if h < 1 then return math.floor(h * 60 + 0.5) .. " min" end
    return math.floor(h + 0.5) .. " h"
end
function R.NextText(o)
    local n = o.next
    local t = R.Gold(n.togo) .. " to go"
    if n.days then t = t .. string.format(", about %d day%s at your pace", n.days, n.days == 1 and "" or "s") end
    return t
end

----------------------------------------------------------------------
-- the window
----------------------------------------------------------------------
local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local W, H = 700, 600
local GOLD = { 1, 0.82, 0 }
local SAND = { 0.91, 0.85, 0.69 }
local DIM = { 0.73, 0.68, 0.59 }
local GREEN = { 0.12, 1, 0 }
local RED = { 1, 0.42, 0.31 }
local FATE = { { "s", "Sold", { 0.24, 0.6, 0.16 } }, { "v", "Vendor", { 0.62, 0.62, 0.62 } },
               { "d", "Disenchanted", { 0.64, 0.21, 0.93 } }, { "o", "Still out", { 0, 0.44, 0.87 } } }
local frame

local function font(fs, file, size, flags)
    if fs.SetFont then pcall(fs.SetFont, fs, file, size, flags or "") end
    return fs
end
local function text(parent, size, c, file, flags)
    local fs = font(parent:CreateFontString(nil, "OVERLAY", "GameFontNormal"), file or BODY_FONT, size, flags)
    fs:SetJustifyH("LEFT")
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end
local function tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
-- a dark box with a thin brown-gold edge
local function box(parent, x, y, w, h, edge)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(w, h); b:SetPoint("TOPLEFT", x, -y)
    local bg = tex(b, "BACKGROUND", 0.09, 0.067, 0.04, 1); bg:SetAllPoints()
    local e = edge or { 0.29, 0.23, 0.1 }
    b.edges = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local l = tex(b, "BORDER", e[1], e[2], e[3], 1)
        l:SetPoint(p[1]); l:SetPoint(p[2])
        if p[3] then l:SetWidth(1) else l:SetHeight(1) end
        b.edges[i] = l
    end
    return b
end
local function heading(parent, s, x, y)
    local h = text(parent, 14, SAND, TITLE_FONT)
    h:SetPoint("TOPLEFT", x, -y); h:SetText(s)
    return h
end

local function build()
    local f = CreateFrame("Frame", "OneMoreQuestFlipLifetime", UIParent)
    if not f then return end
    frame = f
    f:SetSize(W, H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    if f.SetMovable then f:SetMovable(true) end
    if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
    f:SetScript("OnDragStart", function(self) if self.StartMoving then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) if self.StopMovingOrSizing then self:StopMovingOrSizing() end end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestFlipLifetime") end
    local bg = tex(f, "BACKGROUND", 0.059, 0.047, 0.035, 0.98); bg:SetAllPoints()
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
        local l = tex(f, "BORDER", 0.54, 0.43, 0.17, 1); l:SetPoint(p[1]); l:SetPoint(p[2]); l:SetHeight(2)
    end
    for _, p in ipairs({ { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local l = tex(f, "BORDER", 0.54, 0.43, 0.17, 1); l:SetPoint(p[1]); l:SetPoint(p[2]); l:SetWidth(2)
    end
    -- the head strip
    local strip = tex(f, "BACKGROUND", 0.165, 0.125, 0.078, 1)
    strip:SetPoint("TOPLEFT", 2, -2); strip:SetPoint("TOPRIGHT", -2, -2); strip:SetHeight(44)
    local icon = f:CreateTexture(nil, "ARTWORK"); icon:SetSize(30, 30); icon:SetPoint("TOPLEFT", 14, -9)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    f.title = text(f, 20, GOLD, TITLE_FONT); f.title:SetPoint("TOPLEFT", 52, -8); f.title:SetText("Flip Report")
    f.since = text(f, 11, DIM); f.since:SetPoint("TOPLEFT", 52, -30)
    local x = CreateFrame("Button", nil, f)
    x:SetSize(24, 22); x:SetPoint("TOPRIGHT", -12, -12)
    x.bg = tex(x, "BACKGROUND", 0.35, 0.08, 0.03, 1); x.bg:SetAllPoints()
    x.hl = x:CreateTexture(nil, "HIGHLIGHT"); x.hl:SetAllPoints(); x.hl:SetColorTexture(1, 1, 1, 0.12)
    x.text = text(x, 13, { 1, 0.81, 0.69 }); x.text:SetPoint("CENTER"); x.text:SetText("x")
    x:SetScript("OnClick", function() f:Hide() end)
    f.close = x

    -- the profit
    local hero = box(f, 16, 56, 300, 156)
    local l = text(hero, 11, DIM); l:SetPoint("TOPLEFT", 14, -10); l:SetText("Lifetime profit")
    f.profit = text(hero, 40, GOLD, TITLE_FONT, "OUTLINE"); f.profit:SetPoint("TOPLEFT", 12, -24)
    f.heroLine = text(hero, 12, GREEN); f.heroLine:SetPoint("TOPLEFT", 14, -72)
    f.dayBars = {}
    local bw = 272 / R.DAYS_SHOWN
    for i = 1, R.DAYS_SHOWN do
        local hit = CreateFrame("Frame", nil, hero)
        hit:SetSize(bw, 40); hit:SetPoint("BOTTOMLEFT", 14 + (i - 1) * bw, 24)
        hit:EnableMouse(true)
        hit.bar = tex(hit, "ARTWORK", 0.54, 0.43, 0.17, 1)
        hit.bar:SetPoint("BOTTOMLEFT", 1, 0); hit.bar:SetWidth(bw - 3); hit.bar:SetHeight(1)
        hit:SetScript("OnEnter", function(self)
            local dd = self.data
            if not (dd and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(R.DayLabel(dd.key))
            GameTooltip:AddLine(string.format("%s, %d sold", R.Gold(dd.g, true), dd.s), 1, 1, 1)
            GameTooltip:Show()
        end)
        hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.dayBars[i] = hit
    end
    local dl = text(hero, 10, DIM); dl:SetPoint("BOTTOMLEFT", 14, 8); dl:SetText("profit per day, last 14 days")
    f.record = text(hero, 10, GOLD); f.record:SetPoint("BOTTOMRIGHT", -14, 8); f.record:SetJustifyH("RIGHT")

    -- where the gold went
    local flow = box(f, 326, 56, 358, 156)
    f.flowBox = flow
    heading(flow, "Where the gold went", 14, 10)
    f.flow = {}
    for i, name in ipairs({ "Revenue", "Bought for", "Deposits lost", "Profit" }) do
        local y = 34 + (i - 1) * 24
        local n = text(flow, 12, SAND); n:SetPoint("TOPLEFT", 14, -y - 3); n:SetText(name)
        local track = tex(flow, "BORDER", 0.04, 0.03, 0.02, 1); track:SetPoint("TOPLEFT", 104, -y); track:SetSize(170, 18)
        local bar = tex(flow, "ARTWORK", 1, 1, 1, 1); bar:SetPoint("TOPLEFT", 104, -y); bar:SetSize(1, 18)
        local v = text(flow, 13, { 1, 1, 1 }); v:SetPoint("TOPRIGHT", -14, -y - 2); v:SetJustifyH("RIGHT"); v:SetWidth(70)
        f.flow[i] = { bar = bar, v = v, y = y }
    end
    f.flowNote = text(flow, 10, DIM); f.flowNote:SetPoint("BOTTOMLEFT", 14, 8); f.flowNote:SetWidth(330)

    -- the tiles
    f.tiles = {}
    for i, c in ipairs({ { 0.16, 0.23, 0.35 }, { 0.16, 0.35, 0.16 }, { 0.35, 0.29, 0.16 }, { 0.35, 0.16, 0.16 } }) do
        local t = box(f, 16 + (i - 1) * 169, 222, 161, 46)
        local sw = tex(t, "ARTWORK", c[1], c[2], c[3], 1); sw:SetSize(30, 30); sw:SetPoint("LEFT", 8, 0)
        t.v = text(t, 18, { 1, 1, 1 }); t.v:SetPoint("TOPLEFT", 46, -6)
        t.l = text(t, 10, DIM); t.l:SetPoint("TOPLEFT", 46, -28); t.l:SetWidth(110)
        f.tiles[i] = t
    end

    -- what became of the bought pieces
    f.fateHead = heading(f, "", 16, 280)
    f.fate = {}
    local lx = 16
    for i, k in ipairs(FATE) do
        local seg = tex(f, "ARTWORK", k[3][1], k[3][2], k[3][3], 1); seg:SetHeight(16)
        local sw = tex(f, "ARTWORK", k[3][1], k[3][2], k[3][3], 1); sw:SetSize(9, 9); sw:SetPoint("TOPLEFT", lx, -324)
        local t = text(f, 11, SAND); t:SetPoint("LEFT", sw, "RIGHT", 5, 0)
        f.fate[i] = { seg = seg, label = t, key = k[1], name = k[2] }
        lx = lx + 150
    end

    -- the hall of fame
    heading(f, "Hall of fame", 16, 344)
    f.fame = {}
    for i, k in ipairs({ "Best flip", "Best suffix", "Best level range", "Worst flip" }) do
        local c = box(f, 16 + (i - 1) * 169, 366, 161, 66, i == 1 and { 0.78, 0.64, 0.29 } or i == 4 and { 0.42, 0.16, 0.1 } or nil)
        local kl = text(c, 10, DIM); kl:SetPoint("TOPLEFT", 10, -8); kl:SetText(k)
        c.n = text(c, 12, GREEN); c.n:SetPoint("TOPLEFT", 10, -22); c.n:SetWidth(144)
        c.v = text(c, 14, GOLD); c.v:SetPoint("TOPLEFT", 10, -44)
        f.fame[i] = c
    end

    -- the profit by suffix
    local sp = box(f, 16, 442, 400, 142)
    heading(sp, "Profit by suffix", 14, 8)
    f.sfx = {}
    for i = 1, 7 do
        local y = 30 + (i - 1) * 15
        local n = text(sp, 11, GREEN); n:SetPoint("TOPLEFT", 14, -y); n:SetWidth(90)
        local track = tex(sp, "BORDER", 0.04, 0.03, 0.02, 1); track:SetPoint("TOPLEFT", 108, -y - 1); track:SetSize(214, 10)
        local bar = tex(sp, "ARTWORK", 0.78, 0.58, 0, 1); bar:SetPoint("TOPLEFT", 108, -y - 1); bar:SetSize(1, 10)
        local v = text(sp, 11, GOLD); v:SetPoint("TOPRIGHT", -14, -y); v:SetJustifyH("RIGHT"); v:SetWidth(60)
        f.sfx[i] = { n = n, bar = bar, v = v, track = track }
    end

    -- the milestones
    local ms = box(f, 426, 442, 258, 142)
    heading(ms, "Milestones", 14, 8)
    f.badges = {}
    for i = 1, 4 do
        local b = CreateFrame("Frame", nil, ms)
        b:SetSize(112, 18); b:SetPoint("TOPLEFT", 14 + ((i - 1) % 2) * 118, -30 - math.floor((i - 1) / 2) * 22)
        local bb = tex(b, "BACKGROUND", 0.23, 0.165, 0.03, 1); bb:SetAllPoints()
        b.t = text(b, 11, GOLD); b.t:SetPoint("CENTER"); b.t:SetJustifyH("CENTER")
        f.badges[i] = b
    end
    f.nextL = text(ms, 11, DIM); f.nextL:SetPoint("TOPLEFT", 14, -82)
    local nt = tex(ms, "BORDER", 0.04, 0.03, 0.02, 1); nt:SetPoint("TOPLEFT", 14, -98); nt:SetSize(230, 12)
    f.nextBar = tex(ms, "ARTWORK", 1, 0.82, 0.2, 1); f.nextBar:SetPoint("TOPLEFT", 14, -98); f.nextBar:SetSize(1, 12)
    f.nextT = text(ms, 10, DIM); f.nextT:SetPoint("TOPLEFT", 14, -116); f.nextT:SetWidth(230)
    f:Hide()
end

function R.Paint()
    if not (frame and frame:IsShown()) then return end
    local o = R.Data()
    local f, t = frame, o.t
    f.since:SetText(R.SinceText(o))
    f.profit:SetText(R.Gold(o.profit, true))
    if o.profit < 0 then f.profit:SetTextColor(RED[1], RED[2], RED[3]) else f.profit:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
    f.heroLine:SetText(R.HeroLine(o))
    local top = 0
    for _, dd in ipairs(o.days) do top = math.max(top, dd.g) end
    for i, hit in ipairs(f.dayBars) do
        local dd = o.days[i]
        hit.data = dd
        local h = (dd and top > 0 and dd.g > 0) and math.max(2, math.floor(dd.g / top * 40 + 0.5)) or 1
        hit.bar:SetHeight(h)
        local rec = dd and o.record and dd.key == o.record.key
        if dd and dd.g < 0 then hit.bar:SetColorTexture(RED[1], RED[2], RED[3], 1)
        elseif rec then hit.bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        else hit.bar:SetColorTexture(0.54, 0.43, 0.17, 1) end
    end
    f.record:SetText(o.record and string.format("record: %s on %s", R.Gold(o.record.g), R.DayLabel(o.record.key)) or "")
    -- the flow: revenue full, then what came off it, the profit what is left
    local full = math.max(1, o.revenue, o.cost + o.fees)
    local rows = {
        { 0, o.revenue, { 0.24, 0.48, 0.16 }, R.Gold(o.revenue), { 1, 1, 1 } },
        { math.max(0, o.revenue - o.cost), o.cost, { 0.48, 0.16, 0.1 }, R.Gold(-o.cost), RED },
        { math.max(0, o.revenue - o.cost - o.fees), o.fees, { 0.64, 0.27, 0.1 }, R.Gold(-o.fees), RED },
        { 0, math.max(0, o.profit), GOLD, R.Gold(o.profit, true), o.profit < 0 and RED or GOLD },
    }
    for i, r in ipairs(rows) do
        local fr = f.flow[i]
        fr.bar:ClearAllPoints(); fr.bar:SetPoint("TOPLEFT", f.flowBox, "TOPLEFT", 104 + math.floor(r[1] / full * 170), -fr.y)
        fr.bar:SetWidth(math.max(1, math.floor(r[2] / full * 170 + 0.5)))
        fr.bar:SetColorTexture(r[3][1], r[3][2], r[3][3], 1)
        fr.v:SetText(r[4]); fr.v:SetTextColor(r[5][1], r[5][2], r[5][3])
    end
    f.flowNote:SetText(R.FlowNote(o))
    local tiles = {
        { R.Thousands(t.b), "pieces bought" },
        { R.Thousands(t.s), o.soldShare and ("sold (" .. R.Pct(o.soldShare) .. " of finished)") or "sold" },
        { R.HoursText(o.medianHours), "median AH time to sale" },
        { R.Thousands(t.u), "came back unsold" },
    }
    for i, tl in ipairs(f.tiles) do tl.v:SetText(tiles[i][1]); tl.l:SetText(tiles[i][2]) end
    -- the pieces
    local n = { s = t.s, v = t.v, d = t.d, o = t.openN or 0 }
    local all = n.s + n.v + n.d + n.o
    f.fateHead:SetText(string.format("What became of %s bought pieces", R.Thousands(t.b)))
    local x = 16
    for _, fr in ipairs(f.fate) do
        local w = all > 0 and math.floor(n[fr.key] / all * 668 + 0.5) or 0
        fr.seg:ClearAllPoints(); fr.seg:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -302)
        fr.seg:SetWidth(math.max(1, w))
        if w > 0 then fr.seg:Show() else fr.seg:Hide() end
        x = x + w
        fr.label:SetText(fr.name .. " " .. R.Thousands(n[fr.key]))
    end
    -- the hall of fame
    local fame = {
        o.best and { o.best.name, R.Gold(o.best.p, true), GREEN, GOLD } or { "-", "", SAND, GOLD },
        o.bestSfx and { o.bestSfx.name, "ROI " .. R.Pct(o.bestSfx.roi), GREEN, GOLD } or { "-", "", SAND, GOLD },
        o.bestRange and { o.bestRange.name, R.Gold(o.bestRange.p, true), SAND, GOLD } or { "-", "", SAND, GOLD },
        o.worst and { o.worst.name, R.Gold(o.worst.p), GREEN, RED } or { "no loss yet", "", SAND, GOLD },
    }
    for i, c in ipairs(f.fame) do
        local v = fame[i]
        c.n:SetText(v[1]); c.n:SetTextColor(v[3][1], v[3][2], v[3][3])
        c.v:SetText(v[2]); c.v:SetTextColor(v[4][1], v[4][2], v[4][3])
    end
    -- the suffixes
    local most = 1
    for i = 1, #f.sfx do if o.sfx[i] then most = math.max(most, math.abs(o.sfx[i].p)) end end
    for i, r in ipairs(f.sfx) do
        local s = o.sfx[i]
        if s then
            r.n:SetText(s.name); r.v:SetText(R.Gold(s.p, true))
            r.bar:SetWidth(math.max(2, math.floor(math.abs(s.p) / most * 214 + 0.5)))
            if s.p < 0 then r.bar:SetColorTexture(0.64, 0.27, 0.1, 1); r.v:SetTextColor(RED[1], RED[2], RED[3])
            else r.bar:SetColorTexture(0.78, 0.58, 0, 1); r.v:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
            r.n:Show(); r.v:Show(); r.bar:Show(); r.track:Show()
        else r.n:Hide(); r.v:Hide(); r.bar:Hide(); r.track:Hide() end
    end
    -- the milestones
    for i, b in ipairs(f.badges) do
        if o.badges[i] then b.t:SetText(o.badges[i]); b:Show() else b:Hide() end
    end
    f.nextL:SetText("Next: " .. R.Thousands(o.next.goal) .. " g profit")
    f.nextBar:SetWidth(math.max(1, math.floor(o.next.part * 230 + 0.5)))
    f.nextT:SetText(R.NextText(o))
    return o
end
function R.Toggle()
    if not frame then build() end
    if not frame then return false end
    if frame:IsShown() then frame:Hide(); return true end
    frame:Show()
    R.Paint()
    return true
end
R._frame = function() return frame end
