-- One More Quest - the battleground window (decision 951, MadDadVibe chose design A "Kriegsbuch" with the match list
-- as a tab): /omq bg. The head always shows the rank (the game's title), the bar to the next rank, the weekly cap and
-- how many battlegrounds the next rank is away (own pace of the last games, else the guide values 150 / 35).
-- Tabs: Overview (8 tiles, a row per battleground, reputation, classes), Battlegrounds (all sums per map), Matches
-- (the list left, the picked match right), Kills (players I killed / who killed me, the classes), Factions
-- (battleground reputations and the marks in the bags). Killing blows and honorable kills are always kept apart.
-- The numbers come from OMQ.Battlegrounds (Stats/Battlegrounds.lua); the window only paints them.

local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest
local U = {}
OMQ.BattlegroundsUI = U

local function D() return OMQ.Battlegrounds end

local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local W, H = 900, 640
local GOLD = { 1, 0.82, 0 }
local SAND = { 0.91, 0.85, 0.69 }
local DIM = { 0.73, 0.68, 0.59 }
local WIN = { 0.42, 0.71, 1 }
local LOSS = { 0.95, 0.6, 0.32 }
local REP = { 0.31, 0.68, 0.42 }
local CLASS_FALLBACK = { 0.8, 0.8, 0.8 }
U.TABS = { { "overview", "Overview" }, { "maps", "Battlegrounds" }, { "matches", "Matches" }, { "kills", "Kills" }, { "factions", "Factions" } }
U.LIST_ROWS = 13
U.PLAYER_ROWS = 15
local frame

----------------------------------------------------------------------
-- texts
----------------------------------------------------------------------
function U.Thousands(n)
    n = math.floor((tonumber(n) or 0) + 0.5)
    local s = tostring(math.abs(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (n < 0 and "-" or "") .. out
end
function U.Big(n)
    n = tonumber(n)
    if not n then return "-" end
    if n >= 1e6 then return (string.format("%.2f", n / 1e6):gsub("%.?0+$", "")) .. " M" end
    if n >= 1e4 then return (string.format("%.1f", n / 1e3):gsub("%.0$", "")) .. " k" end
    return U.Thousands(n)
end
function U.Pct(v) if not v then return "-" end return string.format("%d %%", math.floor(v * 100 + 0.5)) end
function U.Ratio(v) if not v then return "-" end return string.format("%.2f", v) end
function U.Minutes(s)
    s = tonumber(s)
    if not s or s <= 0 then return "-" end
    return string.format("%d min", math.max(1, math.floor(s / 60 + 0.5)))
end
function U.Days(s)
    s = tonumber(s)
    if not s then return nil end
    local d = math.floor(s / 86400)
    if d >= 1 then return d .. (d == 1 and " day" or " days") end
    return math.max(1, math.floor(s / 3600)) .. " h"
end
function U.When(t)
    if not (date and t) then return "" end
    local today = date("%Y-%m-%d")
    local day = date("%Y-%m-%d", t)
    if day == today then return "Today " .. date("%H:%M", t) end
    if day == date("%Y-%m-%d", (time and time() or t) - 86400) then return "Yesterday " .. date("%H:%M", t) end
    return date("%b %d %H:%M", t)
end
function U.ClassColor(c)
    local cc = RAID_CLASS_COLORS and c and RAID_CLASS_COLORS[c]
    if cc then return { cc.r, cc.g, cc.b } end
    return CLASS_FALLBACK
end
function U.ClassName(c)
    if not c then return "?" end
    local n = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]
    if type(n) == "string" then return n end
    return c:sub(1, 1) .. c:sub(2):lower()
end
function U.ResultWord(m)
    if m.left then return "Left" end
    if m.res == "W" then return "Victory" elseif m.res == "D" then return "Draw" end
    return "Defeat"
end
-- the head texts of a rank and its projection
function U.RankLine(r)
    if not r then return "Rank unknown" end
    if r.level <= 0 then return r.name end
    return "Rank " .. r.level .. " · " .. r.name
end
function U.ProgressLine(r, p)
    if not r then return "Rank points are not readable here." end
    if p and p.top then return U.Thousands(r.total) .. " rank points - the highest rank" end
    return U.Thousands(r.earned) .. " / " .. U.Thousands(r.threshold) .. " rank points to Rank " .. (r.level + 1)
end
function U.CapLine(p)
    if not (p and p.capLevel) then return "" end
    if p.capped then return "Weekly cap reached (Rank " .. p.capLevel .. ")" end
    return "Weekly cap: Rank " .. p.capLevel .. " · " .. U.Thousands(p.capLeft) .. " RP left this week"
end
function U.GamesBig(p)
    if not p then return "-" end
    if p.top then return "max" end
    if not p.games then return "-" end
    return "~" .. p.games
end
function U.GamesNote(p)
    if not p or p.top then return "" end
    local s = "battlegrounds to Rank " .. p.next
    if p.pace then s = s .. "\nat " .. math.floor(p.pace + 0.5) .. " RP per game" .. (p.own and "" or " (guide)") end
    return s
end

----------------------------------------------------------------------
-- building blocks
----------------------------------------------------------------------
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
local function box(parent, x, y, w, h)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(w, h); b:SetPoint("TOPLEFT", x, -y)
    local bg = tex(b, "BACKGROUND", 0.11, 0.09, 0.06, 1); bg:SetAllPoints()
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local l = tex(b, "BORDER", 0.23, 0.19, 0.13, 1)
        l:SetPoint(p[1]); l:SetPoint(p[2])
        if p[3] then l:SetWidth(1) else l:SetHeight(1) end
    end
    return b
end
local function heading(parent, s, x, y)
    local h = text(parent, 14, GOLD, TITLE_FONT)
    h:SetPoint("TOPLEFT", x, -y); h:SetText(s)
    return h
end
-- a bar: background + fill, fill width set by setBar
local function bar(parent, x, y, w, h, c)
    local bg = tex(parent, "ARTWORK", 0.05, 0.04, 0.03, 1)
    bg:SetPoint("TOPLEFT", x, -y); bg:SetSize(w, h)
    local fill = tex(parent, "OVERLAY", c[1], c[2], c[3], 1)
    fill:SetPoint("TOPLEFT", x, -y); fill:SetSize(1, h)
    return { bg = bg, fill = fill, w = w }
end
local function setBar(b, part, c)
    part = math.max(0, math.min(1, tonumber(part) or 0))
    b.fill:SetWidth(math.max(1, math.floor(part * b.w + 0.5)))
    if part <= 0 then b.fill:Hide() else b.fill:Show() end
    if c then b.fill:SetColorTexture(c[1], c[2], c[3], 1) end
end
local function tile(parent, x, y, w, h, label)
    local t = box(parent, x, y, w, h)
    t.l = text(t, 10, DIM); t.l:SetPoint("TOPLEFT", 10, -8); t.l:SetText(label:upper())
    t.v = text(t, 17, SAND); t.v:SetPoint("TOPLEFT", 10, -22)
    t.s = text(t, 10, DIM); t.s:SetPoint("TOPLEFT", 10, -41)
    return t
end
-- a table: columns { title, width, right }, rows of FontStrings
local function grid(parent, x, y, cols, nRows, rowH)
    local g = { rows = {}, cols = cols }
    local cx = x
    g.head = {}
    for i, c in ipairs(cols) do
        local fs = text(parent, 10, DIM)
        fs:SetPoint("TOPLEFT", cx, -y); fs:SetWidth(c[2]); fs:SetJustifyH(c[3] and "RIGHT" or "LEFT"); fs:SetText(c[1]:upper())
        g.head[i] = fs
        cx = cx + c[2]
    end
    local line = tex(parent, "ARTWORK", 0.23, 0.19, 0.13, 1)
    line:SetPoint("TOPLEFT", x, -(y + 15)); line:SetSize(cx - x, 1)
    for r = 1, nRows do
        local row = {}
        cx = x
        for i, c in ipairs(cols) do
            local fs = text(parent, 12, i == 1 and SAND or { 0.85, 0.8, 0.7 })
            fs:SetPoint("TOPLEFT", cx, -(y + 20 + (r - 1) * rowH)); fs:SetWidth(c[2]); fs:SetJustifyH(c[3] and "RIGHT" or "LEFT")
            row[i] = fs
            cx = cx + c[2]
        end
        g.rows[r] = row
    end
    return g
end
local function fillGrid(g, data)
    for r, row in ipairs(g.rows) do
        local d = data[r]
        for i, fs in ipairs(row) do
            fs:SetText(d and d[i] or "")
            if d and d.gold then fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
        end
    end
end
-- the class bars (killing blows on / killed by)
local function classBlock(parent, x, y, w)
    local rows = {}
    local bw = w - 130
    for i, c in ipairs(D().CLASSES) do
        local ry = y + (i - 1) * 28
        local r = { c = c }
        r.name = text(parent, 12, U.ClassColor(c)); r.name:SetPoint("TOPLEFT", x, -(ry + 6)); r.name:SetText(U.ClassName(c))
        r.k = bar(parent, x + 86, ry + 3, bw, 7, WIN)
        r.d = bar(parent, x + 86, ry + 13, bw, 7, LOSS)
        r.kt = text(parent, 10, WIN); r.kt:SetPoint("TOPLEFT", x + 92 + bw, -(ry + 1)); r.kt:SetWidth(34); r.kt:SetJustifyH("RIGHT")
        r.dt = text(parent, 10, LOSS); r.dt:SetPoint("TOPLEFT", x + 92 + bw, -(ry + 12)); r.dt:SetWidth(34); r.dt:SetJustifyH("RIGHT")
        rows[i] = r
    end
    return rows
end
local function paintClasses(rows)
    local data, max = D().ClassRows()
    for i, r in ipairs(rows) do
        local d = data[i]
        setBar(r.k, max > 0 and d.k / max or 0)
        setBar(r.d, max > 0 and d.d / max or 0)
        r.kt:SetText(tostring(d.k)); r.dt:SetText(tostring(d.d))
    end
end
local function playerList(parent, x, y, w, title, c)
    local l = { rows = {} }
    l.h = heading(parent, title, x, y)
    for i = 1, U.PLAYER_ROWS do
        local ry = y + 24 + (i - 1) * 20
        local r = {}
        r.n = text(parent, 12, SAND); r.n:SetPoint("TOPLEFT", x, -ry); r.n:SetWidth(w - 120)
        r.c = text(parent, 11, DIM); r.c:SetPoint("TOPLEFT", x + w - 118, -ry); r.c:SetWidth(78)
        r.x = text(parent, 12, c); r.x:SetPoint("TOPLEFT", x + w - 40, -ry); r.x:SetWidth(40); r.x:SetJustifyH("RIGHT")
        l.rows[i] = r
    end
    return l
end
local function paintPlayers(l, rows, empty)
    for i, r in ipairs(l.rows) do
        local d = rows[i]
        if d then
            r.n:SetText(d.n or "?"); local cc = U.ClassColor(d.c); r.n:SetTextColor(cc[1], cc[2], cc[3])
            r.c:SetText(d.c and U.ClassName(d.c) or ""); r.x:SetText(d.x .. "x")
        else
            r.n:SetText(i == 1 and empty or ""); r.n:SetTextColor(DIM[1], DIM[2], DIM[3]); r.c:SetText(""); r.x:SetText("")
        end
    end
end

----------------------------------------------------------------------
-- the pages
----------------------------------------------------------------------
local function pageFrame(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(W - 32, H - 146); p:SetPoint("TOPLEFT", 16, -134)
    p:Hide()
    return p
end

local function buildOverview(f)
    local p = pageFrame(f)
    local tw = math.floor((W - 32 - 30) / 4)
    p.tiles = {}
    local labels = { "Wins / Losses", "Win rate", "Damage done", "Damage taken", "Killing blows", "Honorable kills", "Deaths", "KDA" }
    for i, l in ipairs(labels) do
        local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
        p.tiles[i] = tile(p, col * (tw + 10), row * 62, tw, 54, l)
    end
    heading(p, "Per battleground", 0, 132)
    p.grid = grid(p, 0, 156, { { "Battleground", 170 }, { "Games", 50, true }, { "W - L", 64, true }, { "Honor", 74, true },
        { "Marks", 56, true }, { "Rank pts", 76, true } }, 6, 20)
    heading(p, "Battleground reputation", 0, 318)
    p.reps = {}
    for i = 1, 4 do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local x, y = col * 250, 344 + row * 40
        local r = {}
        r.n = text(p, 12, SAND); r.n:SetPoint("TOPLEFT", x, -y); r.n:SetWidth(150)
        r.s = text(p, 11, DIM); r.s:SetPoint("TOPLEFT", x + 150, -y); r.s:SetWidth(84); r.s:SetJustifyH("RIGHT")
        r.b = bar(p, x, y + 17, 234, 6, REP)
        p.reps[i] = r
    end
    local side = box(p, 500, 132, W - 32 - 500, H - 146 - 132)
    heading(side, "Classes", 12, 10)
    local leg = text(side, 10, DIM); leg:SetPoint("TOPRIGHT", -12, -12); leg:SetJustifyH("RIGHT")
    leg:SetText("|cff6bb5ffkilling blow|r · |cfff29952killed me|r")
    p.classes = classBlock(side, 12, 34, W - 32 - 500 - 24)
    p.nemesis = text(side, 11, SAND); p.nemesis:SetPoint("BOTTOMLEFT", 12, 10); p.nemesis:SetWidth(W - 32 - 524)
    return p
end
-- the reputations of the battlegrounds for my faction (known maps first, then learned ones)
function U.RepRows()
    local out, seen = {}, {}
    local keys = { 489, 529, 30 }
    for key in pairs(OMQDB and OMQDB.bgLearn and OMQDB.bgLearn.rep or {}) do
        local k = key:match("^(.-):")
        if k then keys[#keys + 1] = tonumber(k) or k end
    end
    for _, key in ipairs(keys) do
        local fid = D().RepFaction(key)
        if fid and not seen[fid] then
            seen[fid] = true
            local r = D().RepOf(fid)
            if r then
                r.key = key
                r.standing = D().STANDINGS[r.r] or ""
                local lo, hi = tonumber(r.lo) or 0, tonumber(r.hi) or 0
                r.part = hi > lo and (r.v - lo) / (hi - lo) or 1
                out[#out + 1] = r
            end
        end
    end
    return out
end
local function paintOverview(p)
    local t = D().Totals()
    local tl = p.tiles
    tl[1].v:SetText(t.w .. " / " .. t.l); tl[1].s:SetText(t.n .. " games" .. (t.left > 0 and (", " .. t.left .. " left early") or ""))
    tl[2].v:SetText(U.Pct(t.rate))
    local streak, won = D().Streak(10), 0
    for _, r in ipairs(streak) do if r == "W" then won = won + 1 end end
    tl[2].s:SetText(#streak > 0 and ("last " .. #streak .. ": " .. won .. " won") or "")
    tl[3].v:SetText(U.Big(t.dmg)); tl[3].s:SetText(t.n > 0 and (U.Big(t.dmg / t.n) .. " per game") or "")
    tl[4].v:SetText(U.Big(t.taken)); tl[4].s:SetText(t.n > 0 and (U.Big(t.taken / t.n) .. " per game") or "")
    tl[5].v:SetText(U.Thousands(t.kb)); tl[5].s:SetText(t.n > 0 and string.format("%.1f per game", t.kb / t.n) or "")
    tl[6].v:SetText(U.Thousands(t.hk)); tl[6].s:SetText(t.n > 0 and string.format("%.1f per game", t.hk / t.n) or "")
    tl[7].v:SetText(U.Thousands(t.deaths)); tl[7].s:SetText(t.n > 0 and string.format("%.1f per game", t.deaths / t.n) or "")
    tl[8].v:SetText(U.Ratio(t.kda)); tl[8].s:SetText(t.kbd and ("honorable kills per death · KB " .. U.Ratio(t.kbd)) or "honorable kills per death")
    tl[8].v:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    tl[1].v:SetText("|cff6bb5ff" .. t.w .. "|r / |cfff29952" .. t.l .. "|r")
    local data = {}
    for _, r in ipairs(D().MapRows()) do
        if #data >= 5 then break end
        data[#data + 1] = { r.name, r.n, r.w .. " - " .. r.l, U.Thousands(r.honor), U.Thousands(r.marks), U.Thousands(r.rp) }
    end
    if #data == 0 then data[1] = { "No battleground yet", "", "", "", "", "" } else
        data[#data + 1] = { "Total", t.n, t.w .. " - " .. t.l, U.Thousands(t.honor), U.Thousands(t.marks), U.Thousands(t.rp), gold = true }
    end
    fillGrid(p.grid, data)
    local reps = U.RepRows()
    for i, r in ipairs(p.reps) do
        local d = reps[i]
        if d then r.n:SetText(d.name or "?"); r.s:SetText(d.standing); setBar(r.b, d.part); r.b.bg:Show()
        else r.n:SetText(""); r.s:SetText(""); setBar(r.b, 0); r.b.bg:Hide() end
    end
    paintClasses(p.classes)
    local nem = D().Nemesis()
    if nem then
        local b = D().Book()
        local mine = b and b.p[nem.g] and b.p[nem.g].k or 0
        p.nemesis:SetText("Nemesis: " .. (nem.n or "?") .. " killed you " .. nem.x .. "x, you got him " .. mine .. "x")
    else p.nemesis:SetText("Nemesis: nobody yet") end
end

local function buildMaps(f)
    local p = pageFrame(f)
    heading(p, "All battlegrounds of this character", 0, 0)
    p.grid = grid(p, 0, 26, { { "Battleground", 150 }, { "Games", 48, true }, { "W - L", 58, true }, { "Win %", 52, true },
        { "Avg time", 66, true }, { "Honor", 70, true }, { "Per game", 62, true }, { "Marks", 50, true }, { "Rank pts", 64, true },
        { "Dmg / game", 76, true }, { "KB", 44, true }, { "HK", 50, true }, { "Deaths", 56, true } }, 8, 22)
    p.note = text(p, 11, DIM); p.note:SetPoint("TOPLEFT", 0, -230); p.note:SetWidth(W - 32)
    p.note:SetText("KB = killing blows (the last hit was yours), HK = honorable kills (you helped). Alterac Valley gives no rank points at the moment.")
    return p
end
local function mapRow(name, r, gold)
    return { name, r.n, r.w .. " - " .. r.l, U.Pct(r.n > 0 and r.w / r.n or nil), U.Minutes(r.n > 0 and r.dur / r.n or nil),
        U.Thousands(r.honor), r.n > 0 and U.Thousands(r.honor / r.n) or "-", U.Thousands(r.marks), U.Thousands(r.rp),
        r.n > 0 and U.Big(r.dmg / r.n) or "-", U.Thousands(r.kb), U.Thousands(r.hk), U.Thousands(r.deaths), gold = gold }
end
local function paintMaps(p)
    local data = {}
    for _, r in ipairs(D().MapRows()) do
        if #data >= 7 then break end
        data[#data + 1] = mapRow(r.name, r)
    end
    if #data == 0 then data[1] = { "No battleground yet" } else data[#data + 1] = mapRow("Total", D().Totals(), true) end
    fillGrid(p.grid, data)
end

local function buildMatches(f)
    local p = pageFrame(f)
    p.offset, p.picked = 0, 1
    p.list = {}
    for i = 1, U.LIST_ROWS do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(330, 34); b:SetPoint("TOPLEFT", 0, -((i - 1) * 37))
        b.bg = tex(b, "BACKGROUND", 0.11, 0.09, 0.06, 1); b.bg:SetAllPoints()
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.06)
        b.badge = tex(b, "ARTWORK", WIN[1], WIN[2], WIN[3], 1); b.badge:SetPoint("TOPLEFT", 6, -6); b.badge:SetSize(22, 22)
        b.r = text(b, 12, { 0.05, 0.05, 0.05 }); b.r:SetPoint("CENTER", b.badge, "CENTER", 0, 0); b.r:SetJustifyH("CENTER")
        b.n = text(b, 12, SAND); b.n:SetPoint("TOPLEFT", 36, -4); b.n:SetWidth(170)
        b.w = text(b, 10, DIM); b.w:SetPoint("TOPLEFT", 36, -19); b.w:SetWidth(170)
        b.h = text(b, 11, GOLD); b.h:SetPoint("TOPRIGHT", -8, -4); b.h:SetJustifyH("RIGHT")
        b.k = text(b, 10, DIM); b.k:SetPoint("TOPRIGHT", -8, -19); b.k:SetJustifyH("RIGHT")
        b:SetScript("OnClick", function(self) if self.index then p.picked = self.index; U.Paint() end end)
        p.list[i] = b
    end
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta) U.Scroll(-(delta or 0)) end)
    p.empty = text(p, 12, DIM); p.empty:SetPoint("TOPLEFT", 8, -8); p.empty:SetText("No battleground yet - the first one is saved when you leave it.")
    local d = box(p, 346, 0, W - 32 - 346, H - 146)
    p.d = d
    d.title = text(d, 20, SAND, TITLE_FONT); d.title:SetPoint("TOPLEFT", 14, -12)
    d.sub = text(d, 11, DIM); d.sub:SetPoint("TOPLEFT", 14, -38)
    d.res = text(d, 13, WIN); d.res:SetPoint("TOPRIGHT", -14, -14); d.res:SetJustifyH("RIGHT")
    local tw = math.floor((W - 32 - 346 - 28 - 30) / 4)
    d.tiles = {}
    for i, l in ipairs({ "Damage done", "Damage taken", "KB · HK · Deaths", "KDA" }) do d.tiles[i] = tile(d, 14 + (i - 1) * (tw + 10), 60, tw, 54, l) end
    d.gains = {}
    for i, l in ipairs({ "Honor", "Marks", "Rank points", "Reputation" }) do
        local g = box(d, 14 + (i - 1) * (tw + 10), 124, tw, 30)
        g.l = text(g, 11, DIM); g.l:SetPoint("LEFT", 10, 0); g.l:SetText(l)
        g.v = text(g, 14, GOLD); g.v:SetPoint("RIGHT", -10, 0); g.v:SetJustifyH("RIGHT")
        d.gains[i] = g
    end
    local lw = math.floor((W - 32 - 346 - 28 - 12) / 2)
    d.kills = playerList(d, 14, 170, lw, "My killing blows", WIN)
    d.killers = playerList(d, 26 + lw, 170, lw, "Killed me", LOSS)
    for _, l in ipairs({ d.kills, d.killers }) do for i = 9, #l.rows do l.rows[i].n:Hide(); l.rows[i].c:Hide(); l.rows[i].x:Hide() end end
    return p
end
local function sortedPeople(t)
    local rows = {}
    for g, e in pairs(t or {}) do rows[#rows + 1] = { g = g, n = e.n, c = e.c, x = e.x or 1 } end
    table.sort(rows, function(a, c) if a.x ~= c.x then return a.x > c.x end return tostring(a.n) < tostring(c.n) end)
    return rows
end
U.SortedPeople = sortedPeople
local function paintMatches(p)
    local list = D().Matches()
    local maxOff = math.max(0, #list - U.LIST_ROWS)
    p.offset = math.max(0, math.min(p.offset or 0, maxOff))
    if p.picked > #list then p.picked = 1 end
    for i, b in ipairs(p.list) do
        local idx = p.offset + i
        local m = list[idx]
        b.index = m and idx or nil
        if m then
            b:Show()
            local c = (m.res == "W") and WIN or LOSS
            b.badge:SetColorTexture(c[1], c[2], c[3], 1)
            b.r:SetText(m.left and "-" or (m.res == "W" and "W" or (m.res == "D" and "D" or "L")))
            b.n:SetText(D().MapName(m.map, m.name))
            b.w:SetText(U.When(m.t) .. " · " .. U.Minutes(m.dur))
            b.h:SetText(m.honor and ("+" .. U.Thousands(m.honor) .. " honor") or "")
            b.k:SetText((m.kb or 0) .. " KB · " .. (m.hk or "?") .. " HK · " .. (m.deaths or 0) .. " deaths")
            if idx == p.picked then b.bg:SetColorTexture(0.2, 0.16, 0.09, 1) else b.bg:SetColorTexture(0.11, 0.09, 0.06, 1) end
        else b:Hide() end
    end
    local m = list[p.picked]
    local d = p.d
    if #list == 0 then p.empty:Show(); d:Hide(); return end
    p.empty:Hide(); d:Show()
    d.title:SetText(D().MapName(m.map, m.name))
    d.sub:SetText(U.When(m.t) .. " · " .. U.Minutes(m.dur) .. (m.lvl and (" · level " .. m.lvl) or "") .. (m.rank and (" · rank " .. m.rank) or ""))
    d.res:SetText(U.ResultWord(m))
    local c = (m.res == "W") and WIN or LOSS
    d.res:SetTextColor(c[1], c[2], c[3])
    d.tiles[1].v:SetText(U.Big(m.dmg)); d.tiles[1].s:SetText(m.heal and ("healing " .. U.Big(m.heal)) or "")
    d.tiles[2].v:SetText(U.Big(m.taken)); d.tiles[2].s:SetText(m.taken and "from the damage meter" or "not readable")
    d.tiles[3].v:SetText((m.kb or 0) .. " · " .. (m.hk or "?") .. " · " .. (m.deaths or 0))
    d.tiles[4].v:SetText(m.hk and U.Ratio(m.hk / math.max(1, m.deaths or 0)) or "-"); d.tiles[4].s:SetText("honorable kills per death")
    d.tiles[4].v:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local gains = { m.honor and ("+" .. U.Thousands(m.honor)) or "-", m.marks and ("+" .. m.marks) or "-",
        m.rp and ("+" .. U.Thousands(m.rp)) or "-", m.rep and ("+" .. U.Thousands(m.rep)) or "-" }
    for i, g in ipairs(d.gains) do g.v:SetText(gains[i]) end
    paintPlayers(d.kills, sortedPeople(m.kills), "none")
    paintPlayers(d.killers, sortedPeople(m.killers), "none")
end
function U.Scroll(step)
    if not frame then return end
    local p = frame.pages.matches
    p.offset = (p.offset or 0) + (step or 0)
    U.Paint()
end

local function buildKills(f)
    local p = pageFrame(f)
    local lw = 270
    p.kills = playerList(p, 0, 0, lw, "My killing blows on", WIN)
    p.killers = playerList(p, lw + 24, 0, lw, "Killed me most", LOSS)
    local side = box(p, 2 * lw + 48, 0, W - 32 - 2 * lw - 48, 300)
    heading(side, "Classes", 12, 10)
    p.classes = classBlock(side, 12, 34, W - 32 - 2 * lw - 48 - 24)
    p.note = text(p, 11, DIM); p.note:SetPoint("TOPLEFT", 0, -350); p.note:SetWidth(W - 32)
    p.note:SetText("Killing blows count your own last hits (and your pet's). Who killed you is the last enemy player who hit you before you died.")
    p.note2 = text(p, 11, DIM); p.note2:SetPoint("TOPLEFT", 0, -368); p.note2:SetWidth(W - 32)
    return p
end
local function paintKills(p)
    paintPlayers(p.kills, D().TopPlayers("k", U.PLAYER_ROWS), "nobody yet")
    paintPlayers(p.killers, D().TopPlayers("d", U.PLAYER_ROWS), "nobody yet")
    paintClasses(p.classes)
    local t = D().Totals()
    p.note2:SetText("All games: " .. U.Thousands(t.kb) .. " killing blows, " .. U.Thousands(t.hk) .. " honorable kills, " .. U.Thousands(t.deaths) .. " deaths.")
end

local function buildFactions(f)
    local p = pageFrame(f)
    heading(p, "Battleground reputation", 0, 0)
    p.reps = {}
    for i = 1, 6 do
        local y = 28 + (i - 1) * 44
        local r = {}
        r.n = text(p, 13, SAND); r.n:SetPoint("TOPLEFT", 0, -y); r.n:SetWidth(260)
        r.s = text(p, 12, DIM); r.s:SetPoint("TOPLEFT", 260, -y); r.s:SetWidth(170); r.s:SetJustifyH("RIGHT")
        r.g = text(p, 11, REP); r.g:SetPoint("TOPLEFT", 440, -y); r.g:SetWidth(120)
        r.b = bar(p, 0, y + 18, 430, 8, REP)
        p.reps[i] = r
    end
    local side = box(p, 590, 0, W - 32 - 590, 300)
    heading(side, "Marks in your bags", 12, 10)
    p.marks = {}
    for i = 1, 8 do
        local r = {}
        r.n = text(side, 12, SAND); r.n:SetPoint("TOPLEFT", 12, -(36 + (i - 1) * 22)); r.n:SetWidth(200)
        r.x = text(side, 12, GOLD); r.x:SetPoint("TOPRIGHT", -12, -(36 + (i - 1) * 22)); r.x:SetJustifyH("RIGHT")
        p.marks[i] = r
    end
    p.total = text(side, 11, DIM); p.total:SetPoint("BOTTOMLEFT", 12, 10); p.total:SetWidth(W - 32 - 614)
    return p
end
local function paintFactions(p)
    local reps = U.RepRows()
    local gained = {}
    for _, m in ipairs(D().Matches()) do if m.repId and m.rep then gained[m.repId] = (gained[m.repId] or 0) + m.rep end end
    for i, r in ipairs(p.reps) do
        local d = reps[i]
        if d then
            r.n:SetText(d.name or "?")
            local lo, hi = tonumber(d.lo) or 0, tonumber(d.hi) or 0
            r.s:SetText(d.standing .. (hi > lo and (" · " .. U.Thousands(d.v - lo) .. " / " .. U.Thousands(hi - lo)) or ""))
            r.g:SetText(gained[d.id] and ("+" .. U.Thousands(gained[d.id]) .. " from games") or "")
            setBar(r.b, d.part); r.b.bg:Show()
        else
            r.n:SetText(i == 1 and "No battleground reputation found yet." or ""); r.s:SetText(""); r.g:SetText("")
            setBar(r.b, 0); r.b.bg:Hide()
        end
    end
    local held = D().MarksHeld()
    local rows = {}
    for id, n in pairs(held) do
        local name = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(id)) or ("Mark " .. id)
        rows[#rows + 1] = { n = name, x = n }
    end
    table.sort(rows, function(a, c) return tostring(a.n) < tostring(c.n) end)
    for i, r in ipairs(p.marks) do
        local d = rows[i]
        r.n:SetText(d and d.n or (i == 1 and "none" or "")); r.x:SetText(d and d.x or "")
    end
    local t = D().Totals()
    p.total:SetText("Earned in all games: " .. U.Thousands(t.marks) .. " marks")
end

----------------------------------------------------------------------
-- the window
----------------------------------------------------------------------
local BUILD = { overview = buildOverview, maps = buildMaps, matches = buildMatches, kills = buildKills, factions = buildFactions }
local PAINT = { overview = paintOverview, maps = paintMaps, matches = paintMatches, kills = paintKills, factions = paintFactions }

local function build()
    local f = CreateFrame("Frame", "OneMoreQuestBattlegrounds", UIParent)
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
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestBattlegrounds") end
    local bg = tex(f, "BACKGROUND", 0.07, 0.06, 0.045, 0.98); bg:SetAllPoints()
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
        local l = tex(f, "BORDER", 0.35, 0.29, 0.18, 1); l:SetPoint(p[1]); l:SetPoint(p[2]); l:SetHeight(2)
    end
    for _, p in ipairs({ { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local l = tex(f, "BORDER", 0.35, 0.29, 0.18, 1); l:SetPoint(p[1]); l:SetPoint(p[2]); l:SetWidth(2)
    end
    -- the head: rank, bar, cap, games to the next rank
    local strip = tex(f, "BACKGROUND", 0.14, 0.12, 0.08, 1)
    strip:SetPoint("TOPLEFT", 2, -2); strip:SetPoint("TOPRIGHT", -2, -2); strip:SetHeight(94)
    f.badge = f:CreateTexture(nil, "ARTWORK"); f.badge:SetSize(52, 52); f.badge:SetPoint("TOPLEFT", 16, -20)
    f.rank = text(f, 20, GOLD, TITLE_FONT); f.rank:SetPoint("TOPLEFT", 82, -14)
    f.season = text(f, 11, DIM); f.season:SetPoint("TOPLEFT", 82, -38)
    f.bar = bar(f, 82, 54, 590, 12, { 0.79, 0.59, 0.18 })
    f.progress = text(f, 11, SAND); f.progress:SetPoint("TOPLEFT", 82, -72)
    f.cap = text(f, 11, SAND); f.cap:SetPoint("TOPRIGHT", -228, -72); f.cap:SetJustifyH("RIGHT")
    local gb = box(f, W - 212, 14, 160, 72)
    f.games = text(gb, 26, SAND, TITLE_FONT); f.games:SetPoint("TOP", 0, -6); f.games:SetJustifyH("CENTER")
    f.gamesNote = text(gb, 10, DIM); f.gamesNote:SetPoint("TOP", 0, -40); f.gamesNote:SetJustifyH("CENTER"); f.gamesNote:SetWidth(150)
    if f.gamesNote.SetWordWrap then f.gamesNote:SetWordWrap(true) end
    local x = CreateFrame("Button", nil, f)
    x:SetSize(24, 22); x:SetPoint("TOPRIGHT", -12, -12)
    x.bg = tex(x, "BACKGROUND", 0.35, 0.08, 0.03, 1); x.bg:SetAllPoints()
    x.hl = x:CreateTexture(nil, "HIGHLIGHT"); x.hl:SetAllPoints(); x.hl:SetColorTexture(1, 1, 1, 0.12)
    x.text = text(x, 13, { 1, 0.81, 0.69 }); x.text:SetPoint("CENTER"); x.text:SetText("x")
    x:SetScript("OnClick", function() f:Hide() end)
    f.close = x
    -- the tabs
    f.tabs = {}
    for i, t in ipairs(U.TABS) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(118, 26); b:SetPoint("TOPLEFT", 16 + (i - 1) * 122, -102)
        b.bg = tex(b, "BACKGROUND", 0.14, 0.12, 0.08, 1); b.bg:SetAllPoints()
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08)
        b.text = text(b, 12, SAND); b.text:SetPoint("CENTER"); b.text:SetJustifyH("CENTER"); b.text:SetText(t[2])
        b.key = t[1]
        b:SetScript("OnClick", function(self) U.SetTab(self.key) end)
        f.tabs[i] = b
    end
    f.pages = {}
    for _, t in ipairs(U.TABS) do f.pages[t[1]] = BUILD[t[1]](f) end
    f.tab = "overview"
    f:Hide()
end

local function paintHead(f)
    local r = D().Rank()
    local p = D().Projection(r)
    f.rank:SetText(U.RankLine(r))
    local lvl = r and r.level or 0
    if lvl > 0 then f.badge:SetTexture(string.format("Interface\\PvPRankBadges\\PvPRank%02d", lvl)); f.badge:Show() else f.badge:Hide() end
    local season = r and r.seasonLeft and ("Season ends in " .. U.Days(r.seasonLeft)) or ""
    local t = D().Totals()
    f.season:SetText(season .. (season ~= "" and " · " or "") .. t.n .. " battlegrounds tracked")
    setBar(f.bar, r and r.threshold > 0 and r.earned / r.threshold or (p and p.top and 1 or 0))
    f.progress:SetText(U.ProgressLine(r, p))
    f.cap:SetText(U.CapLine(p))
    f.games:SetText(U.GamesBig(p))
    f.gamesNote:SetText(U.GamesNote(p))
end

function U.SetTab(key)
    if not frame then build() end
    if not (frame and frame.pages[key]) then return false end
    frame.tab = key
    U.Paint()
    return true
end
function U.Paint()
    local f = frame
    if not f then return end
    paintHead(f)
    for _, b in ipairs(f.tabs) do
        if b.key == f.tab then b.bg:SetColorTexture(1, 0.82, 0, 1); b.text:SetTextColor(0.05, 0.05, 0.05)
        else b.bg:SetColorTexture(0.14, 0.12, 0.08, 1); b.text:SetTextColor(SAND[1], SAND[2], SAND[3]) end
    end
    for key, p in pairs(f.pages) do
        if key == f.tab then p:Show(); PAINT[key](p) else p:Hide() end
    end
end
function U.Toggle(tab)
    if not frame then build() end
    if not frame then return false end
    if frame:IsShown() and not tab then frame:Hide(); return true end
    frame:Show()
    if tab and frame.pages[tab] then frame.tab = tab end
    U.Paint()
    return true
end
U._frame = function() return frame end

-- a saved match repaints the open window
OMQ:On("BG_MATCH_SAVED", function() if frame and frame:IsShown() then U.Paint() end end)

OMQ:RegisterCommand("bg", function(arg)
    arg = (arg or ""):lower():match("^%s*(%S*)") or ""
    if arg == "log" then
        local l = D().Log()
        OMQ:Print("Battleground log (" .. #l .. " lines):")
        for i = #l, 1, -1 do print("  " .. l[i]) end
        local cur = D().Current()
        if cur then print("  running: " .. tostring(cur.name or cur.map) .. ", complete " .. tostring(cur.done == true)) end
        return
    end
    local tab
    for _, t in ipairs(U.TABS) do if t[1] == arg then tab = arg end end
    if arg == "matches" or arg == "match" then tab = "matches" end
    U.Toggle(tab)
end, "battleground statistics (bg matches | kills | factions | log)")
