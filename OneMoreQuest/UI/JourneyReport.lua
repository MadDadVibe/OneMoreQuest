-- One More Quest: the journey report window (Stats/JourneyReport.lua)
-- A book of chapters, one page each: the title page, the way (hours per level as bars), fights, mishaps, dungeons,
-- world, loot and gold, companions, quirks and the highlights. At the first opening after the ding it turns its pages
-- by itself (a click anywhere on it stops that). A dad's short form (from the journey card) shows the title page and
-- the highlights only. Texts are English like the rest of the addon; names come from the client's own language.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local U = {}
OMQ.JourneyReportUI = U
local R = OMQ.JourneyReport

local W, H = 620, 470
local PAGE_TURN = 5                       -- seconds per page while the book turns its own pages
local ROWS = 9
local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local GOLD = { .91, .78, .4 }
local INK, INK_SOFT = { .17, .13, .09 }, { .42, .35, .26 }
local QCOLOR = { [0] = { .62, .62, .62 }, { 1, 1, 1 }, { .12, 1, 0 }, { 0, .44, .87 }, { .64, .21, .93 }, { 1, .5, 0 } }
local KILL_COLOR = { gray = { .62, .62, .62 }, green = { .25, .75, .25 }, yellow = { .95, .8, 0 }, orange = { .9, .48, .06 },
                     red = { .8, .13, .13 }, skull = { .4, .05, .05 } }

local function ok(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function str(v) return type(v) == "string" and ok(v) and v ~= "" end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end

----------------------------------------------------------------------
-- Words and numbers
----------------------------------------------------------------------
local function n0(v)                       -- 5380 -> "5,380"
    v = math.floor((tonumber(v) or 0) + 0.5)
    local s = tostring(math.abs(v))
    while true do
        local t, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        s = t
        if k == 0 then break end
    end
    return (v < 0 and "-" or "") .. s
end
local function hours(secs)
    secs = tonumber(secs) or 0
    if secs < 3600 then return math.floor(secs / 60 + 0.5) .. " min" end
    -- a day or more: days and hours like /played (decision 776)
    if secs >= 86400 then
        local h = math.floor(secs / 3600 + 0.5)
        return math.floor(h / 24) .. "d " .. (h % 24) .. "h"
    end
    local h = secs / 3600
    return (h < 10 and string.format("%.1f", h) or n0(h)) .. " h"
end
local function km(yards) return string.format("%.1f km", (tonumber(yards) or 0) * 0.9144 / 1000) end
local function gold(copper) return n0((tonumber(copper) or 0) / 10000) .. " g" end
local dateFn = date or (os and os.date)
local function day(t) return t and dateFn and dateFn("%d %b %Y", t) or "?" end
U._n0, U._hours = n0, hours

local function zoneName(id)
    if not id then return nil end
    local info = C_Map and call(C_Map.GetMapInfo, id)
    if type(info) == "table" and str(info.name) then return info.name end
    return nil
end
local function instName(id, fallback)
    local n = id and GetRealZoneText and call(GetRealZoneText, id)
    if str(n) then return n end
    return str(fallback) and fallback or ("Dungeon " .. tostring(id or "?"))
end
local function spellName(id)
    local n = id and C_Spell and call(C_Spell.GetSpellName, id)
    if str(n) then return n end
    n = id and GetSpellInfo and call(GetSpellInfo, id)
    return str(n) and n or ("Spell " .. tostring(id))
end
local function itemName(id, fallback)
    local n = id and C_Item and C_Item.GetItemNameByID and call(C_Item.GetItemNameByID, id)
    if str(n) then return n end
    return str(fallback) and fallback or ("Item " .. tostring(id))
end
local function className(token)
    local loc = LOCALIZED_CLASS_NAMES_MALE and token and LOCALIZED_CLASS_NAMES_MALE[token]
    if str(loc) then return loc end
    return token and (token:sub(1, 1) .. token:sub(2):lower()) or "?"
end
local RACES = { NightElf = "Night Elves", Human = "Humans", Dwarf = "Dwarves", Gnome = "Gnomes", Orc = "Orcs",
                Troll = "Trolls", Tauren = "Tauren", Scourge = "Undead", Undead = "Undead", Skyborne = "Skyborne" }
local MILES = { mount = "First mount", dungeon = "First dungeon", elite = "First elite", blue = "First blue item",
                epic = "First epic item", boss = "First boss", pvpkill = "First player defeated", rare = "First rare" }
local TYPES = { beast = "Beasts", humanoid = "Humanoids", undead = "Undead", demon = "Demons", elemental = "Elementals",
                dragonkin = "Dragonkin", giant = "Giants", mechanical = "Mechanicals", critter = "Critters", totem = "Totems",
                aberration = "Aberrations" }
local WHY = { { "npc", "Monsters", { .54, .23, .16 } }, { "player", "Players", { .66, .27, .18 } }, { "fall", "Falls", { .79, .65, .42 } },
              { "drown", "Drowned", { .25, .45, .7 } }, { "lava", "Lava", { .88, .38, .06 } }, { "unknown", "Unclear", { .72, .66, .56 } } }

-- one highlight as a line
function U.HighlightText(h)
    local v = n0(h.v)
    if h.k == "spell" then return v .. " casts of " .. spellName(h.id) end
    if h.k == "jumps" then return v .. " jumps" end
    if h.k == "foot" then return v .. " km on foot" end
    if h.k == "bestday" then return v .. " foes on a single day" end
    if h.k == "fullbag" then return v .. " foes fought with full bags" end
    if h.k == "nodeath" then return v .. " hours without dying" end
    if h.k == "deaths" then return v .. " deaths" end
    if h.k == "flights" then return v .. " flights" end
    if h.k == "pvp" then return v .. " enemy players defeated" end
    if h.k == "bosses" then return v .. " dungeon bosses" end
    if h.k == "crafted" then return v .. " items crafted" end
    if h.k == "near" then return v .. " narrow escapes" end
    if h.k == "heals" then return v .. " heals on friends" end
    if h.k == "quests" then return v .. " quests" end
    return v .. " " .. tostring(h.k)
end

-- the five most cast spells under the highlights, each with how often (decision 776)
function U.TopSpells(p, s)
    if not (s.spells and s.spells[1]) then return end
    p.rows[#p.rows + 1] = { "Top spells", "casts", GOLD }
    for i, sp in ipairs(s.spells) do p.rows[#p.rows + 1] = { i .. ". " .. spellName(sp.id), n0(sp.n) } end
end

----------------------------------------------------------------------
-- The pages (pure: a report in, a list of pages out; tests read them)
-- page = { title, sub, rows = { { label, value, color } }, bar = { { n, r, g, b, label } }, chart = perLevel, big = {...} }
----------------------------------------------------------------------
local function row(p, label, value, color) p.rows[#p.rows + 1] = { label, value, color } end
local function bar(p, n, c, label) if (n or 0) > 0 then p.bar[#p.bar + 1] = { n, c[1], c[2], c[3], label } end end

function U.Pages(s)
    local pages = {}
    local function page(title, sub) local p = { title = title, sub = sub, rows = {}, bar = {} }; pages[#pages + 1] = p; return p end
    local who = s.fullName or s.name or "?"
    -- title page
    local p = page(who, (s.class and className(s.class) or "") .. (s.done and "" or ("  -  so far, level " .. tostring(s.level or "?"))))
    p.titlePage = true
    if s.short then
        p.line = "From level 1 to 60 in " .. n0(s.realDays) .. " days"
    else
        p.line = "From level " .. tostring(s.fromLvl or 1) .. " to " .. (s.done and "60" or tostring(s.level or "?")) ..
                 " in " .. n0(s.realDays) .. " days" .. (s.fromT and (", since " .. day(s.fromT)) or "")
    end
    p.big = { { hours(s.secs), "time played" }, { n0(s.kills), "foes defeated" }, { n0(s.quests), "quests" },
              { n0(s.deaths), "deaths" }, { n0(s.dungeons), "dungeon visits" } }
    if not s.short then
        table.insert(p.big, 2, { n0(s.days), "days played" })
        local zn = zoneName(s.dingMap)
        if s.done and (zn or (s.dingWith and #s.dingWith > 0)) then
            row(p, "Level 60", (zn or "") .. ((s.dingWith and #s.dingWith > 0) and (" with " .. table.concat(s.dingWith, ", ")) or ""))
        end
        row(p, "Away (not counted)", hours(s.afk))
        if (s.city or 0) > 0 then row(p, "In capital cities", hours(s.city)) end
    end
    if s.short then
        local h = page("Highlights")
        for _, x in ipairs(s.highlights or {}) do row(h, U.HighlightText(x), "") end
        U.TopSpells(h, s)
        return pages
    end

    -- the way
    p = page("The Way", "hours per level")
    p.chart = s.perLevel
    p.miles = {}
    for _, m in ipairs(s.miles or {}) do if MILES[m.k] then p.miles[m.l] = MILES[m.k] end end
    if s.fast then row(p, "Fastest level", "level " .. s.fast.l .. " in " .. hours(s.fast.s)) end
    if s.slow then row(p, "Longest level", "level " .. s.slow.l .. " in " .. hours(s.slow.s)) end
    row(p, "Zones discovered", n0(#(s.zones or {})))
    for _, m in ipairs(s.miles or {}) do
        if MILES[m.k] and #p.rows < ROWS then row(p, MILES[m.k], "level " .. m.l) end
    end

    -- fights
    p = page("Fights", "foes defeated")
    for _, c in ipairs({ "gray", "green", "yellow", "orange", "red", "skull" }) do bar(p, s.color[c], KILL_COLOR[c], c) end
    row(p, "Final blow yourself", n0(s.mine))
    row(p, "Alone, without a group", n0(s.solo))
    row(p, "Elites, rares, bosses", n0(s.elite) .. " / " .. n0(s.rare) .. " / " .. n0(s.boss))
    if s.topType then row(p, "Favourite foe", (TYPES[s.topType] or s.topType) .. " (" .. n0(s.topTypeN) .. ")") end
    if s.topMob then row(p, "Defeated most often", (s.topMob.nm or ("#" .. tostring(s.topMob.id))) .. " (" .. n0(s.topMob.n) .. ")") end
    row(p, "Best day", n0(s.bestDay) .. " foes")
    row(p, "Fought on with full bags", n0(s.fullbag))

    -- mishaps
    p = page("Mishaps", "deaths")
    for _, w in ipairs(WHY) do bar(p, s.why and s.why[w[1]], w[3], w[2]) end
    for _, w in ipairs(WHY) do if s.why and (s.why[w[1]] or 0) > 0 then row(p, w[2], n0(s.why[w[1]])) end end
    if s.nemesis then row(p, "Nemesis", (s.nemesis.nm or ("#" .. tostring(s.nemesis.id))) .. " (" .. s.nemesis.n .. " deaths)") end
    row(p, "Longest life", hours(s.noDeath))
    if (s.near or 0) > 0 then row(p, "Narrow escapes", n0(s.near)) end
    if s.deadly and zoneName(s.deadly.id) then row(p, "Most dangerous place", zoneName(s.deadly.id) .. " (" .. s.deadly.n .. ")") end

    -- dungeons
    p = page("Dungeons", "and their bosses")
    row(p, "Visits", n0(s.dungeons))
    row(p, "Different dungeons", n0(s.dungeonKinds))
    row(p, "Bosses defeated", n0(s.bosses))
    if s.firstDungeon then row(p, "First dungeon", instName(s.firstDungeon.id) .. " (level " .. tostring(s.firstDungeon.l) .. ")") end
    if s.topDungeon then row(p, "Visited most", instName(s.topDungeon.id) .. " (" .. s.topDungeon.n .. "x)") end
    if s.bestRun then row(p, "Best XP per hour", instName(s.bestRun.id, s.bestRun.nm) .. " (" .. n0(s.bestRun.xph) .. ")") end
    if s.bossItem then
        row(p, "Best boss loot", "[" .. itemName(s.bossItem.id, s.bossItem.nm) .. "] " .. tostring(s.bossItem.il), QCOLOR[s.bossItem.q or 1])
    end

    -- world
    p = page("World and Ways", "on the road")
    row(p, "On foot", km(s.foot))
    row(p, "In the saddle", km(s.mount))
    row(p, "Swum", km(s.swim))
    row(p, "Flights", n0(s.flights))
    row(p, "Jumps", n0(s.jumps))
    row(p, "People spoken to", n0(s.npcs))
    if s.topMap and zoneName(s.topMap.id) then row(p, "Most time outside the cities", zoneName(s.topMap.id) .. " (" .. hours(s.topMap.s) .. ")") end

    -- loot and gold
    p = page("Loot and Gold", "bags")
    for q = 0, 5 do bar(p, s.loot and s.loot[q], QCOLOR[q], "q" .. q) end
    if (s.goldGained or 0) > 0 then row(p, "Gold earned", gold(s.goldGained)) end
    if (s.ahSales or 0) > 0 then row(p, "Auction House", gold(s.ahCopper) .. " (" .. n0(s.ahSales) .. " sales)") end
    row(p, "Spent on repairs", gold(s.repair))
    row(p, "Gear pieces found", n0(s.gear))
    if (s.crafted or 0) > 0 then row(p, "Items crafted", n0(s.crafted)) end
    local g = {}
    if (s.herb or 0) > 0 then g[#g + 1] = n0(s.herb) .. " herbs" end
    if (s.mineN or 0) > 0 then g[#g + 1] = n0(s.mineN) .. " ores" end
    if (s.skin or 0) > 0 then g[#g + 1] = n0(s.skin) .. " skins" end
    if (s.fish or 0) > 0 then g[#g + 1] = n0(s.fish) .. " fish" end
    if #g > 0 then row(p, "Gathered", table.concat(g, ", ")) end
    local at = {}
    for _, l in ipairs({ 10, 20, 30, 40, 50 }) do if s.goldAt and s.goldAt[l] then at[#at + 1] = l .. ": " .. gold(s.goldAt[l]) end end
    if #at > 0 then row(p, "Gold in the bags at level", table.concat(at, "  ")) end

    -- companions
    p = page("Companions", "together")
    row(p, "Players grouped with", n0(s.people))
    row(p, "Days in a group", n0(s.groupDays) .. " of " .. n0(s.days))
    for _, d in ipairs(s.dads or {}) do row(p, "With " .. tostring(d.nm), hours(d.s) .. ", " .. n0(d.q) .. " quests") end
    if (s.heals or 0) + (s.buffs or 0) + (s.res or 0) > 0 then
        row(p, "Heals, buffs, revives for others", n0(s.heals) .. " / " .. n0(s.buffs) .. " / " .. n0(s.res))
    end
    row(p, "Enemy players defeated", n0(s.pvp))
    row(p, "Defeated by players", n0(s.pvpDied))
    if s.pvpRace then row(p, "Favourite victims", (RACES[s.pvpRace.r] or s.pvpRace.r) .. " (" .. n0(s.pvpRace.n) .. ")") end

    -- quirks
    p = page("Quirks", "spells and habits")
    row(p, "Spells cast", n0(s.casts))
    if s.food then row(p, "Time with a food buff", s.food .. " %") end
    if s.xpQuest then row(p, "XP from quests / foes / discovery", s.xpQuest .. " / " .. s.xpKill .. " / " .. s.xpDisc .. " %") end
    if (s.fallDmg or 0) > 0 then row(p, "Fall damage taken", n0(s.fallDmg)) end
    row(p, "Journey cards", n0(s.cards))
    if s.quizBest then row(p, "Best flight quiz", s.quizBest .. " / 5") end

    -- highlights
    p = page("Highlights", s.done and "the long road" or "so far")
    for _, x in ipairs(s.highlights or {}) do row(p, U.HighlightText(x), "") end
    U.TopSpells(p, s)
    p.final = s.done
    return pages
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local function tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
local function font(fs, file, size)
    if fs.SetFont then fs:SetFont(file, size, "") end
    return fs
end

local CHART_W, CHART_H = W - 80, 120

local function build()
    local f = CreateFrame("Button", "OneMoreQuestJourneyReport", UIParent)
    U.frame = f
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetScript("OnClick", function() U.auto = false end)
    f.bg = tex(f, "BACKGROUND", .11, .086, .063, .98); f.bg:SetAllPoints()
    f.top = tex(f, "BORDER", .89, .71, .29, 1)
    f.top:SetPoint("TOPLEFT"); f.top:SetPoint("TOPRIGHT"); f.top:SetHeight(3)
    -- the parchment page
    f.page = tex(f, "BORDER", .94, .89, .77, 1)
    f.page:SetPoint("TOPLEFT", 14, -14); f.page:SetPoint("BOTTOMRIGHT", -14, 44)
    f.title = font(f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), TITLE_FONT, 24)
    f.title:SetPoint("TOP", 0, -30); f.title:SetTextColor(INK[1], INK[2], INK[3])
    f.sub = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 11)
    f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -4); f.sub:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
    f.line = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), BODY_FONT, 13)
    f.line:SetPoint("TOP", f.sub, "BOTTOM", 0, -10); f.line:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
    f.rule = tex(f, "ARTWORK", .79, .7, .54, 1)
    f.rule:SetPoint("TOPLEFT", 40, -82); f.rule:SetPoint("TOPRIGHT", -40, -82); f.rule:SetHeight(1)
    -- big numbers of the title page
    f.big = {}
    for i = 1, 6 do
        local v = font(f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), TITLE_FONT, 22)
        local l = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 10)
        v:SetTextColor(INK[1], INK[2], INK[3]); l:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
        local col, rw = (i - 1) % 3, math.floor((i - 1) / 3)
        v:SetPoint("TOP", f, "TOPLEFT", 40 + (W - 80) / 6 * (2 * col + 1), -140 - rw * 70)
        l:SetPoint("TOP", v, "BOTTOM", 0, -2)
        f.big[i] = { v = v, l = l }
    end
    -- a strip of colored parts (kills by color, deaths by cause, loot by quality)
    f.strip = {}
    for i = 1, 6 do f.strip[i] = tex(f, "ARTWORK", 1, 1, 1, 1); f.strip[i]:SetHeight(12) end
    f.stripText = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 10)
    f.stripText:SetPoint("TOPLEFT", 40, -112); f.stripText:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
    -- the chart of hours per level
    f.bars = {}
    for l = 1, 60 do f.bars[l] = tex(f, "ARTWORK", .54, .42, .23, 1) end
    f.chartLabel = {}
    for i = 1, 6 do
        local t = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 9)
        t:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3]); f.chartLabel[i] = t
    end
    -- rows
    f.rows = {}
    for i = 1, ROWS do
        local l = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), BODY_FONT, 12)
        local v = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), BODY_FONT, 12)
        l:SetJustifyH("LEFT"); v:SetJustifyH("RIGHT")
        l:SetTextColor(INK[1], INK[2], INK[3]); v:SetTextColor(INK[1], INK[2], INK[3])
        local dot = tex(f, "ARTWORK", .79, .7, .54, .6); dot:SetHeight(1)
        f.rows[i] = { l = l, v = v, dot = dot }
    end
    -- the pager
    local function btn(label, x, fn)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(44, 26); b:SetPoint("BOTTOM", f, "BOTTOM", x, 10)
        b.t = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); b.t:SetPoint("CENTER"); b.t:SetText(label)
        b:SetScript("OnClick", function() U.auto = false; fn() end)
        return b
    end
    f.prev = btn("<", -110, function() U:Turn(-1) end)
    f.next = btn(">", 110, function() U:Turn(1) end)
    f.pageText = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 11)
    f.pageText:SetPoint("BOTTOM", 0, 18); f.pageText:SetTextColor(.79, .73, .61)
    local close = CreateFrame("Button", nil, f)
    close:SetSize(26, 26); close:SetPoint("TOPRIGHT", -18, -18)
    close.t = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); close.t:SetPoint("CENTER"); close.t:SetText("x")
    close.t:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
    close:SetScript("OnClick", function() U:Hide() end)
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestJourneyReport") end
end

local function hideAll(f)
    for _, b in ipairs(f.big) do b.v:Hide(); b.l:Hide() end
    for _, t in ipairs(f.strip) do t:Hide() end
    f.stripText:Hide()
    for _, t in ipairs(f.bars) do t:Hide() end
    for _, t in ipairs(f.chartLabel) do t:Hide() end
    for _, r in ipairs(f.rows) do r.l:Hide(); r.v:Hide(); r.dot:Hide() end
end

function U:Draw()
    local f = self.frame
    local p = self.pages and self.pages[self.index]
    if not (f and p) then return end
    hideAll(f)
    f.title:SetText(p.title or "")
    f.sub:SetText(p.sub or "")
    f.line:SetText(p.line or "")
    local y = -100
    if p.big then
        for i, b in ipairs(p.big) do
            if f.big[i] then f.big[i].v:SetText(b[1]); f.big[i].l:SetText(b[2]); f.big[i].v:Show(); f.big[i].l:Show() end
        end
        y = -290
    end
    if #p.bar > 0 then
        local total = 0
        for _, s in ipairs(p.bar) do total = total + s[1] end
        local x, width = 40, W - 80
        local parts = {}
        for i, s in ipairs(p.bar) do
            local t = f.strip[i]
            if t then
                local w = math.max(1, width * s[1] / total)
                t:ClearAllPoints(); t:SetPoint("TOPLEFT", x, -96); t:SetWidth(w)
                t:SetColorTexture(s[2], s[3], s[4], 1); t:Show()
                x = x + w
                parts[#parts + 1] = n0(s[1])
            end
        end
        f.stripText:SetText(table.concat(parts, "  /  ")); f.stripText:Show()
        y = -132
    end
    if p.chart then
        local max = 1
        for _, v in pairs(p.chart) do if v > max then max = v end end
        local bw = CHART_W / 59
        for l = 2, 60 do
            local v = p.chart[l]
            local t = f.bars[l]
            if v then
                local h = math.max(1, CHART_H * v / max)
                t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 40 + (l - 2) * bw, -(96 + CHART_H)); t:SetSize(math.max(1, bw - 2), h)
                if p.miles and p.miles[l] then t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else t:SetColorTexture(.54, .42, .23, 1) end
                t:Show()
            end
        end
        for i, l in ipairs({ 10, 20, 30, 40, 50, 60 }) do
            local t = f.chartLabel[i]
            t:ClearAllPoints(); t:SetPoint("TOP", f, "TOPLEFT", 40 + (l - 2) * bw + bw / 2, -(100 + CHART_H)); t:SetText(l); t:Show()
        end
        y = -(118 + CHART_H)
    end
    for i, r in ipairs(p.rows) do
        local w = f.rows[i]
        if not w then break end
        w.l:ClearAllPoints(); w.l:SetPoint("TOPLEFT", 50, y - (i - 1) * 22)
        w.v:ClearAllPoints(); w.v:SetPoint("TOPRIGHT", -50, y - (i - 1) * 22)
        w.l:SetText(r[1]); w.v:SetText(r[2] or "")
        local c = r[3] or INK
        w.v:SetTextColor(c[1], c[2], c[3])
        w.dot:ClearAllPoints(); w.dot:SetPoint("TOPLEFT", 50, y - (i - 1) * 22 - 17); w.dot:SetPoint("TOPRIGHT", -50, y - (i - 1) * 22 - 17)
        w.l:Show(); w.v:Show(); w.dot:Show()
    end
    f.pageText:SetText("Chapter " .. self.index .. " of " .. #self.pages)
    if self.index > 1 then f.prev:Show() else f.prev:Hide() end
    if self.index < #self.pages then f.next:Show() else f.next:Hide() end
end

function U:Turn(step)
    if not self.pages then return end
    self.index = math.min(#self.pages, math.max(1, (self.index or 1) + step))
    self:Draw()
end

-- the pages turn by themselves until the last one or a click
local function autoTurn(token)
    C_Timer.After(PAGE_TURN, function()
        if U.token ~= token or not U.auto or not (U.frame and U.frame:IsShown()) then return end
        if U.index >= #U.pages then U.auto = false; return end
        U:Turn(1)
        autoTurn(token)
    end)
end

-- s: a report (nil: my own); auto: turn the pages by themselves (the first opening after the ding)
function U:Show(s, auto)
    if not s then s = R and R:Mine() end
    if not s then return false end
    if not self.frame then build() end
    self.pages = U.Pages(s)
    self.index = 1
    self.auto = auto and true or false
    self.token = {}
    self:Draw()
    self.frame:Show()
    if auto then
        if OMQ.LedgerUI and OMQ.LedgerUI.Sound then OMQ.LedgerUI:Sound("card") end
        autoTurn(self.token)
    end
    return true
end
function U:Hide() if self.frame then self.frame:Hide() end; self.auto = false end
function U:ShowShared(guid)
    local s = R and R.shared[guid]
    if not s then return false end
    return self:Show(s, false)
end

OMQ:RegisterCommand("journey60", function()
    if not U:Show() then OMQ:Print("journey report: nothing recorded yet") end
end, "journey60 - your journey report (opens by itself at level 60)")
