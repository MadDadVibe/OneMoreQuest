-- One More Quest: End-of-Dungeon Report, the full-screen view (decision 828)
-- On DUNGEON_REPORT (Stats/DungeonReport.lua) the whole screen goes dark: on top the dungeon name, "x/y Bosses down"
-- and "Flawless Dungeon Run" or "N Deaths in the Dungeon"; below, side by side, one column per player on his class
-- colour: the title above, the 3D model (slowly turning), the name and the stat that earned the title below.
-- A model needs the player in my group and in sight; for others the class icon with "left the group" / "out of sight".
-- Each model plays the emote of its title every 7 s (decision 829). Never opens in combat and closes when a fight
-- starts; a click or Escape closes it. /omq report shows it again.
-- Decision 852: rows Damage Taken, Deaths, Items Won (hover: the items) under Kicks, "Items dropped: X" (hover) next
-- to the bosses, arrows in the top corners page through the saved reports (left older, right newer).
-- At the bottom middle a button hides the screen and shows it again (decision 850): hidden (also when a fight starts)
-- the button stays as "Show report" until a right click on it, a new report or leaving the dungeon.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local U = {}
OMQ.DungeonReportUI = U

U.HINT = "Click or Escape to close  -  the button below hides it  -  /omq report shows it again"
local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local MAX_COLS = 5
local TB                -- the raid table (decision 867)
local COL_W, GAP = 300, 16

local function font(fs, file, size, flags)
    if fs.SetFont then pcall(fs.SetFont, fs, file, size, flags or "OUTLINE") end
    return fs
end
local function call(obj, method, ...)
    local f = obj and obj[method]
    if type(f) == "function" then return pcall(f, obj, ...) end
    return false
end

-- class colour r, g, b (white for an unknown class)
function U.ClassColor(c)
    local col = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if col then return col.r, col.g, col.b end
    return 1, 1, 1
end

-- a run length: "34:12", "1:02:05"
function U.Clock(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- a number short: 950, 12.4k, 1.2M
function U.Short(n)
    n = tonumber(n) or 0
    if n >= 1e6 then return string.format("%.1fM", n / 1e6) end
    if n >= 1e4 then return string.format("%.1fk", n / 1e3) end
    return tostring(math.floor(n + 0.5))
end

-- the meter rows under a player (decisions 835, 852), nil without numbers; an old report without a number leaves
-- the row empty
U.METER = { { "Damage", 1, "DPS" }, { "Boss Damage", 3, "DPS" }, { "Healing", 5, "HPS" }, { "Boss Healing", 7, "HPS" }, { "Kicks", 9 },
    { "Damage Taken", 10, "short" }, { "Deaths", 11 }, { "Items Won", 12 } }
U.ITEM_ROW = 8
function U.MeterLines(m)
    if type(m) ~= "table" then return nil end
    local out = {}
    for i, x in ipairs(U.METER) do
        local v = m[x[2]]
        if v == nil and x[2] > 9 then out[i] = { "", "" }
        elseif x[3] == "short" then out[i] = { x[1], U.Short(v) }
        elseif x[3] then out[i] = { x[1], string.format("%s %s (%d%%)", U.Short(v or 0), x[3], m[x[2] + 1] or 0) }
        else out[i] = { x[1], tostring(v or 0) } end
    end
    return out
end

-- an item for a tooltip line: the coloured link when the game knows it, else "item 1234"
function U.ItemLine(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if get then
        local ok, name, link = pcall(get, id)
        if ok and type(link) == "string" then return link end
        if ok and type(name) == "string" then return name end
    end
    return "item " .. tostring(id)
end
function U.ItemTooltip(owner, title, ids)
    if not (GameTooltip and ids and #ids > 0) then return false end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    for _, id in ipairs(ids) do GameTooltip:AddLine(U.ItemLine(id), 1, 1, 1) end
    GameTooltip:Show()
    return true
end

-- the name under a player: "Bob (58)"
function U.NameText(p)
    local n = p.n or "?"
    if tonumber(p.l) then n = n .. " (" .. p.l .. ")" end
    return n
end

-- role logos of the group finder (UI-LFG-ICON-ROLES), the dad sign = the One More Quest minimap icon (decision 840)
-- (fix 841: the old texture sheet has another layout in Forever; plain role symbols as atlases, the large group
-- finder ones first, else the party frame ones that Forever's own party frames use)
U.ROLE_ATLAS = { TANK = { "groupfinder-icon-role-large-tank", "roleicon-tiny-tank" },
    HEALER = { "groupfinder-icon-role-large-heal", "roleicon-tiny-healer" },
    DAMAGER = { "groupfinder-icon-role-large-dps", "roleicon-tiny-dps" } }
function U.RoleAtlas(role)
    local list = U.ROLE_ATLAS[role or ""]
    if not list then return nil end
    for _, a in ipairs(list) do
        local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a)
        if info then return a end
    end
    return list[#list]
end
U.DAD_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"

-- the header lines of a report
function U.Header(rep)
    local boss
    if (rep.all or 0) > 0 then boss = string.format("%d/%d Bosses down", rep.down or 0, rep.all)
    elseif rep.down == 1 then boss = "1 Boss down"
    else boss = (rep.down or 0) .. " Bosses down" end
    local deaths
    local where = rep.raid and "Raid" or "Dungeon"
    if (rep.deaths or 0) == 0 then deaths = rep.raid and "Flawless Raid" or "Flawless Dungeon Run"
    elseif rep.deaths == 1 then deaths = "1 Death in the " .. where
    else deaths = rep.deaths .. " Deaths in the " .. where end
    local name = rep.nm or (rep.raid and "Raid") or "Dungeon"
    if rep.dur then name = name .. " (" .. U.Clock(rep.dur) .. ")" end
    return name, boss, deaths, (rep.deaths or 0) == 0
end
-- "Items dropped: X" next to the bosses (decision 852), nil for an old report without it
function U.DropText(rep)
    if type(rep.drops) ~= "table" then return nil end
    return "Items dropped: " .. #rep.drops
end

-- what a column shows in the middle: "model" with the unit, or "icon" with a reason
function U.Look(p)
    if p.sample then return "model", "player" end
    local units = OMQ.DungeonReport and OMQ.DungeonReport.Units() or {}
    local u = units[p.g]
    if not u then return "icon", nil, p.archive and "" or "left the group" end
    local okC, con = pcall(UnitIsConnected or function() return true end, u)
    if okC and con == false then return "icon", nil, "offline" end
    local okV, vis = pcall(UnitIsVisible or function() return true end, u)
    if okV and vis == false then return "icon", nil, "out of sight" end
    return "model", u
end

-- the emote cycle (decision 829): the emote of the title, then standing, again and again; facing the camera with
-- a little sway
U.CYCLE, U.EMOTE_FOR = 7, 3.5
local function play(model, id)
    if not (call(model, "SetAnimation", id)) then call(model, "SetSequence", id) end
end
function U.Animate(c, dt)
    if not c.turn then return end
    c.t = (c.t or 0) + dt
    local phase = c.t % U.CYCLE
    local want = phase < U.EMOTE_FOR and c.anim or 0
    if want ~= c.playing then c.playing = want; play(c.model, want) end
    c.facing = math.sin(c.t * 0.6) * 0.35
    call(c.model, "SetFacing", c.facing)
end

local f
local function build()
    if f then return f end
    f = CreateFrame("Frame", "OneMoreQuestDungeonReport", UIParent)
    f:SetAllPoints(UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.03, 0.02, 0.04, 0.92)
    f.name = font(f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"), TITLE_FONT, 46)
    f.name:SetPoint("TOP", f, "TOP", 0, -50)
    f.name:SetTextColor(0.95, 0.76, 0.31)
    f.boss = font(f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge"), TITLE_FONT, 22)
    f.boss:SetPoint("TOP", f.name, "BOTTOM", 0, -10)
    f.boss:SetTextColor(0.91, 0.86, 0.75)
    f.deaths = font(f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), TITLE_FONT, 24)
    f.deaths:SetPoint("TOP", f.boss, "BOTTOM", 0, -6)
    -- "Items dropped: X" right of the boss line, hover lists them (decision 852)
    f.drops = CreateFrame("Button", nil, f)
    f.drops:SetSize(200, 24)
    f.drops:SetPoint("LEFT", f.boss, "RIGHT", 24, 0)
    f.drops.text = font(f.drops:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge"), TITLE_FONT, 22)
    f.drops.text:SetPoint("LEFT", f.drops, "LEFT", 0, 0)
    f.drops.text:SetTextColor(0.6, 0.75, 1)
    f.drops:SetScript("OnEnter", function(self) U.ItemTooltip(self, "Items dropped (blue or better)", self.items) end)
    f.drops:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- arrows in the top corners: left = an older report, right = a newer one (decision 852)
    f.arrows = {}
    for _, a in ipairs({ { "older", "TOPLEFT", 24, "Prev", 1 }, { "newer", "TOPRIGHT", -24, "Next", -1 } }) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(48, 48)
        b:SetPoint(a[2], f, a[2], a[3], -24)
        b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. a[4] .. "Page-Up")
        b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. a[4] .. "Page-Down")
        b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. a[4] .. "Page-Disabled")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b.step = a[5]
        b:SetScript("OnClick", function(self) U.Page(self.step) end)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(self.step > 0 and "Older report" or "Newer report")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.arrows[a[1]] = b
    end
    f.hint = font(f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"), BODY_FONT, 11, "")
    f.hint:SetPoint("BOTTOM", f, "BOTTOM", 0, 56)
    f.hint:SetText(U.HINT)
    f.cols = {}
    for i = 1, MAX_COLS do
        local c = CreateFrame("Frame", nil, f)
        c.bg = c:CreateTexture(nil, "BACKGROUND", nil, 1)
        c.bg:SetAllPoints(c)
        c.title = font(c:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), TITLE_FONT, 26)
        c.title:SetPoint("TOP", c, "TOP", 0, -18)
        c.title:SetTextColor(1, 1, 1)
        c.model = CreateFrame("PlayerModel", nil, c)
        c.model:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -70)
        c.model:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -6, 247)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(96, 96)
        c.icon:SetPoint("CENTER", c.model, "CENTER", 0, 0)
        c.why = font(c:CreateFontString(nil, "OVERLAY", "GameFontDisable"), BODY_FONT, 13, "")
        c.why:SetPoint("TOP", c.icon, "BOTTOM", 0, -8)
        c.pname = font(c:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), BODY_FONT, 15)
        c.pname:SetPoint("BOTTOM", c, "BOTTOM", 0, 219)
        c.stat = font(c:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"), BODY_FONT, 22)
        c.stat:SetPoint("TOP", c.pname, "BOTTOM", 0, -6)
        c.stat:SetTextColor(1, 1, 1)
        c.sub = font(c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
        c.sub:SetPoint("TOP", c.stat, "BOTTOM", 0, -4)
        -- the meter rows (decision 835): label left, number right
        c.rows = {}
        for k = 1, #U.METER do
            local l = font(c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
            l:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 14, 14 + (#U.METER - k) * 17)
            l:SetTextColor(0.85, 0.8, 0.7)
            local v = font(c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
            v:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -14, 14 + (#U.METER - k) * 17)
            v:SetTextColor(1, 1, 1)
            c.rows[k] = { l, v }
        end
        -- hover on the Items Won row: the items (decision 852)
        c.itemHover = CreateFrame("Button", nil, c)
        c.itemHover:SetHeight(16)
        c.itemHover:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 10, 12 + (#U.METER - U.ITEM_ROW) * 17)
        c.itemHover:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -10, 12 + (#U.METER - U.ITEM_ROW) * 17)
        c.itemHover:SetScript("OnEnter", function(self) U.ItemTooltip(self, "Items Won", self.items) end)
        c.itemHover:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        -- below the coloured column, on the dark screen: the role logo and, for a dad, the One More Quest sign (decision 840)
        c.role = c:CreateTexture(nil, "ARTWORK")
        c.role:SetSize(76, 76)
        c.role:SetPoint("TOP", c, "BOTTOM", 0, -10)
        c.dad = c:CreateTexture(nil, "ARTWORK")
        c.dad:SetSize(26, 26)
        c.dad:SetPoint("TOP", c.role, "BOTTOM", -16, -6)
        c.dad:SetTexture(U.DAD_ICON)
        c.dadText = font(c:CreateFontString(nil, "OVERLAY", "GameFontNormal"), BODY_FONT, 13)
        c.dadText:SetPoint("LEFT", c.dad, "RIGHT", 2, 0)
        c.dadText:SetText("Dad")
        c.dadText:SetTextColor(1, 0.82, 0)
        c.facing, c.t = 0, 0
        c:SetScript("OnUpdate", function(self, dt) U.Animate(self, dt or 0) end)
        c:Hide()
        f.cols[i] = c
    end
    f:SetScript("OnMouseDown", function() U.Hide() end)
    -- a fight only hides the screen: the button stays, after the fight it shows the report again
    f:SetScript("OnEvent", function(_, event) if event == "PLAYER_REGEN_DISABLED" and f:IsShown() then U.Hide(true) end end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnHide", function()
        for _, c in ipairs(f.cols) do c.turn = false end
        if not f.keep then U.ToggleState(nil) end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestDungeonReport") end
    return f
end

-- the inner places of a column: the full one (meter rows under the stat) or, above the raid table (decision 867),
-- the short one (model, name, stat; the numbers are in the table)
local function place(c, compact)
    if c.compact == compact then return end
    c.compact = compact
    c.model:ClearAllPoints()
    c.model:SetPoint("TOPLEFT", c, "TOPLEFT", 6, compact and -52 or -70)
    c.model:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -6, compact and 70 or 247)
    c.pname:ClearAllPoints()
    c.pname:SetPoint("BOTTOM", c, "BOTTOM", 0, compact and 50 or 219)
    c.title:ClearAllPoints()
    c.title:SetPoint("TOP", c, "TOP", 0, compact and -12 or -18)
    font(c.title, TITLE_FONT, compact and 20 or 26)
    font(c.stat, BODY_FONT, compact and 16 or 22)
    c.role:ClearAllPoints()
    c.role:SetPoint("TOP", c, "BOTTOM", compact and -20 or 0, compact and -4 or -10)
    c.dad:ClearAllPoints()
    if compact then c.dad:SetPoint("LEFT", c.role, "RIGHT", 6, 0) else c.dad:SetPoint("TOP", c.role, "BOTTOM", -16, -6) end
    for _, row in ipairs(c.rows) do if compact then row[1]:Hide(); row[2]:Hide() else row[1]:Show(); row[2]:Show() end end
    if compact then c.itemHover:Hide() else c.itemHover:Show() end
end
U.Place = place

local function fill(c, p, w, h, rep, compact)
    place(c, compact and true or false)
    c:SetSize(w, h)
    local r, g, b = U.ClassColor(p.c)
    c.bg:SetColorTexture(1, 1, 1, 1)
    if c.bg.SetGradient and CreateColor then
        pcall(c.bg.SetGradient, c.bg, "VERTICAL", CreateColor(r * 0.12, g * 0.12, b * 0.12, 0.95), CreateColor(r * 0.55, g * 0.55, b * 0.55, 0.95))
    else
        c.bg:SetColorTexture(r * 0.4, g * 0.4, b * 0.4, 0.95)
    end
    c.title:SetText(OMQ.DungeonReport.TitleText(p.title))
    c.title:SetWidth(w - 16)
    c.pname:SetText(U.NameText(p))
    local atlas = U.RoleAtlas(p.role)
    if atlas then
        local rs = c.compact and 30 or 76
        c.role:SetTexCoord(0, 1, 0, 1); c.role:SetAtlas(atlas); c.role:SetSize(rs, rs); c.role:Show()
    else c.role:Hide() end
    c.role.r = atlas and p.role or nil
    c.role.atlas = atlas
    if p.dad then c.dad:Show(); c.dadText:Show() else c.dad:Hide(); c.dadText:Hide() end
    c.itemHover.items = p.items
    local lines = U.MeterLines(p.m)
    for k, row in ipairs(c.rows) do
        local x = lines and lines[k]
        row[1]:SetText(x and x[1] or ""); row[2]:SetText(x and x[2] or "")
    end
    c.pname:SetTextColor(r, g, b)
    c.stat:SetText(p.a or "")
    c.stat:SetWidth(w - 16)
    c.sub:SetText(p.b or "")
    local look, unit, why = U.Look(p)
    c.look, c.unit = look, unit
    if look == "model" then
        c.icon:Hide(); c.why:Hide()
        c.model:Show()
        call(c.model, "ClearModel")
        call(c.model, "SetUnit", unit)
        call(c.model, "SetPortraitZoom", 0)
        call(c.model, "SetCamDistanceScale", 1.1)
        c.facing, c.t, c.playing = 0, (c.idx or 0) * 0.4, nil
        c.anim = rep.anim or OMQ.DungeonReport.Anim(p.title)
        c.turn = true
    else
        c.model:Hide()
        c.turn = false
        c.icon:Show()
        c.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        local tc = CLASS_ICON_TCOORDS and p.c and CLASS_ICON_TCOORDS[p.c]
        if tc then c.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
        c.why:SetText(why or "")
        c.why:Show()
    end
    c:Show()
end

function U.Show(rep)
    if not (rep and rep.p and #rep.p > 0) then return false end
    if not (rep.sample or rep.archive) and OMQ.DungeonReport and not OMQ.DungeonReport.On() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    build()
    local name, boss, deaths, flawless = U.Header(rep)
    f.name:SetText(name)
    f.boss:SetText(boss)
    f.deaths:SetText(deaths)
    if flawless then f.deaths:SetTextColor(1, 0.84, 0.42) else f.deaths:SetTextColor(1, 0.54, 0.48) end
    local dt = U.DropText(rep)
    f.drops.items = dt and rep.drops or nil
    f.drops.text:SetText(dt or "")
    if dt then f.drops:Show() else f.drops:Hide() end
    -- decision 867: more than 5 players: my own group as columns, everybody in the table below
    local big = #rep.p > MAX_COLS
    local cols = big and U.MyGroup(rep) or rep.p
    local n = math.min(#cols, MAX_COLS)
    local sw = (UIParent.GetWidth and UIParent:GetWidth()) or 1600
    local sh = (UIParent.GetHeight and UIParent:GetHeight()) or 900
    if type(sw) ~= "number" or sw <= 0 then sw = 1600 end
    if type(sh) ~= "number" or sh <= 0 then sh = 900 end
    local w = math.min(COL_W, math.floor((sw - 80 - GAP * (n - 1)) / n))
    local h = math.floor(math.min(sh - 380, w * 2.1))
    if big then
        w = math.min(U.BIG_COL_W, w)
        h = math.max(200, math.floor(math.min((sh - 190 - 110) * 0.45, w * 1.6)))
    end
    local left = -((w * n + GAP * (n - 1)) / 2)
    for i, c in ipairs(f.cols) do
        local p = cols[i]
        if p and i <= n then
            c.idx = i
            p.archive = rep.archive
            fill(c, p, w, h, rep, big)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOP", left + (i - 1) * (w + GAP), -190)
        else
            c:Hide(); c.turn = false
        end
    end
    if big then U.Table(rep, -190 - h - 46, sh) elseif TB then TB:Hide() end
    -- not synced with the leader dad: a small note (decision 829)
    if rep.archive then f.hint:SetText("Click or Escape to close  -  the button below hides it  -  Report Check (/omq reports) lists all runs")
    else f.hint:SetText(rep.own and ("Own numbers (no report from the other dads)  -  " .. U.HINT) or U.HINT) end
    f.rep = rep
    U.Arrows(rep)
    f.keep = nil
    f:Show()
    U.ToggleState(true)
    if not rep.archive and not rep.again and PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then pcall(PlaySound, SOUNDKIT.UI_EPICLOOT_TOAST) end
    return true
end

----------------------------------------------------------------------
-- The raid table (decision 867): every player of a report of more than 5, a click on a column head sorts by it
-- (again: the other way), the mouse wheel scrolls, a row's hover shows all its numbers and its items. My own raid
-- group stands on a golden ground.
----------------------------------------------------------------------
U.BIG_COL_W = 210
U.ROW_H = 18
-- key, head, width, value of a player (nil: text column)
U.TCOLS = {
    { "rank", "#", 30 }, { "name", "Name", 190 }, { "title", "Title", 230 },
    { "dps", "DPS", 80, 1 }, { "bdps", "Boss DPS", 80, 3 }, { "hps", "HPS", 80, 5 }, { "bhps", "Boss HPS", 80, 7 },
    { "kick", "Kicks", 56, 9 },
    { "deaths", "Deaths", 56, 11 }, { "taken", "Taken", 80, 10 }, { "items", "Items", 50, 12 },
}
U.sortKey, U.sortUp = "dps", false

-- the columns above the table: the players of my raid group (rep.mysg), else the first five of the report
function U.MyGroup(rep)
    local out = {}
    if rep.mysg then
        for _, p in ipairs(rep.p) do if p.sg == rep.mysg and #out < MAX_COLS then out[#out + 1] = p end end
    end
    if #out == 0 then for i = 1, math.min(MAX_COLS, #rep.p) do out[i] = rep.p[i] end end
    return out
end

local function tcol(key) for _, x in ipairs(U.TCOLS) do if x[1] == key then return x end end end
-- the number of a player in a table column (0 without numbers)
function U.TValue(p, key)
    local x = tcol(key)
    local m = type(p.m) == "table" and p.m or nil
    return (x and x[4] and m and tonumber(m[x[4]])) or 0
end
-- the players in the table's order
function U.Sorted(rep, key, up)
    key = key or U.sortKey
    if up == nil then up = U.sortUp end
    local list = {}
    for i, p in ipairs(rep.p or {}) do list[i] = p end
    local function txt(p)
        if key == "title" then return OMQ.DungeonReport.TitleText(p.title):lower() end
        return (p.n or ""):lower()
    end
    table.sort(list, function(a, b)
        if key == "name" or key == "title" or key == "rank" then
            local x, y = txt(a), txt(b)
            if key == "rank" then x, y = U.TValue(b, "dps"), U.TValue(a, "dps") end
            if x ~= y then if up then return x > y end return x < y end
        else
            local x, y = U.TValue(a, key), U.TValue(b, key)
            if x ~= y then if up then return x < y end return x > y end
        end
        if (a.n or "") ~= (b.n or "") then return (a.n or "") < (b.n or "") end
        return (a.g or "") < (b.g or "")
    end)
    return list
end
-- the texts of one row
function U.RowTexts(p, i)
    local out = {}
    for k, x in ipairs(U.TCOLS) do
        if x[1] == "rank" then out[k] = tostring(i)
        elseif x[1] == "name" then out[k] = U.NameText(p) .. (p.dad and "  |cffffd100Dad|r" or "")
        elseif x[1] == "title" then
            local tt = OMQ.DungeonReport.TitleText(p.title)
            out[k] = tt ~= "" and tt or ((p.a and p.a ~= "") and ("|cff9aa0aa" .. p.a .. "|r") or "")
        elseif type(p.m) ~= "table" then out[k] = ""
        elseif x[1] == "taken" then out[k] = U.Short(U.TValue(p, "taken"))
        elseif x[4] == 1 or x[4] == 3 or x[4] == 5 or x[4] == 7 then out[k] = U.Short(U.TValue(p, x[1]))
        else out[k] = tostring(U.TValue(p, x[1])) end
    end
    return out
end

local function rowTooltip(self)
    local p = self.p
    if not (GameTooltip and p) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(U.NameText(p), U.ClassColor(p.c))
    local tt = OMQ.DungeonReport.TitleText(p.title)
    if tt ~= "" then GameTooltip:AddLine(tt, 1, 0.82, 0) end
    if p.a and p.a ~= "" then GameTooltip:AddLine(p.a .. ((p.b and p.b ~= "") and ("  -  " .. p.b) or ""), 1, 1, 1) end
    for _, l in ipairs(U.MeterLines(p.m) or {}) do
        if l[1] ~= "" then GameTooltip:AddDoubleLine(l[1], l[2], 0.85, 0.8, 0.7, 1, 1, 1) end
    end
    if p.items and #p.items > 0 then
        GameTooltip:AddLine("Items Won")
        for _, id in ipairs(p.items) do GameTooltip:AddLine(U.ItemLine(id), 1, 1, 1) end
    end
    GameTooltip:Show()
end

local function buildTable()
    if TB then return TB end
    local tb = CreateFrame("Frame", nil, f)
    TB = tb
    tb.heads, tb.rows, tb.offset = {}, {}, 0
    local x = 0
    for k, c in ipairs(U.TCOLS) do
        local b = CreateFrame("Button", nil, tb)
        b:SetSize(c[3], U.ROW_H + 4)
        b:SetPoint("TOPLEFT", tb, "TOPLEFT", x, 0)
        b.text = font(b:CreateFontString(nil, "OVERLAY", "GameFontNormal"), BODY_FONT, 13)
        b.text:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.text:SetTextColor(0.95, 0.76, 0.31)
        b.key = c[1]
        b:SetScript("OnClick", function(self) U.Sort(self.key) end)
        tb.heads[k] = b
        x = x + c[3]
    end
    tb.width = x
    tb:EnableMouseWheel(true)
    tb:SetScript("OnMouseWheel", function(_, d) U.Scroll(d > 0 and -3 or 3) end)
    tb.more = font(tb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"), BODY_FONT, 11, "")
    return tb
end

-- the table of report rep with its top at y (from the screen top) and the screen height sh
function U.Table(rep, y, sh)
    local tb = buildTable()
    tb.rep = rep
    tb:ClearAllPoints()
    tb:SetPoint("TOP", f, "TOP", 0, y)
    local fit = math.max(4, math.floor(((sh or 900) + y - 100 - (U.ROW_H + 6)) / U.ROW_H))
    tb:SetSize(tb.width, (fit + 1) * U.ROW_H + 10)
    for i = #tb.rows + 1, fit do
        local b = CreateFrame("Button", nil, tb)
        b:SetSize(tb.width, U.ROW_H)
        b:SetPoint("TOPLEFT", tb, "TOPLEFT", 0, -(U.ROW_H + 6) - (i - 1) * U.ROW_H)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints(b)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(b)
        hl:SetColorTexture(1, 0.8, 0.3, 0.15)
        b.cells = {}
        local x = 0
        for k, c in ipairs(U.TCOLS) do
            local s = font(b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
            s:SetPoint("LEFT", b, "LEFT", x + 4, 0)
            s:SetWidth(c[3] - 6); s:SetJustifyH("LEFT")
            b.cells[k] = s
            x = x + c[3]
        end
        b:SetScript("OnEnter", rowTooltip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        tb.rows[i] = b
    end
    tb.fit = fit
    tb.offset = 0
    U.FillTable()
    tb:Show()
    return tb
end

function U.FillTable()
    local tb = TB
    if not (tb and tb.rep) then return end
    local list = U.Sorted(tb.rep)
    tb.offset = math.max(0, math.min(tb.offset or 0, #list - tb.fit))
    for k, b in ipairs(tb.heads) do
        local c = U.TCOLS[k]
        b.text:SetText(c[2] .. (U.sortKey == c[1] and (U.sortUp and " ^" or " v") or ""))
    end
    tb.texts = {}
    for i, b in ipairs(tb.rows) do
        local idx = tb.offset + i
        local p = i <= tb.fit and list[idx]
        b.p = p or nil
        if p then
            local texts = U.RowTexts(p, idx)
            for k, s in ipairs(b.cells) do s:SetText(texts[k] or "") end
            b.cells[2]:SetTextColor(U.ClassColor(p.c))
            local mine = tb.rep.mysg and p.sg == tb.rep.mysg
            if mine then b.bg:SetColorTexture(0.95, 0.76, 0.31, 0.16) else b.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0) end
            tb.texts[#tb.texts + 1] = texts
            b:Show()
        else b:Hide() end
    end
    tb.more:ClearAllPoints()
    tb.more:SetPoint("TOPRIGHT", tb, "BOTTOMRIGHT", 0, -2)
    if #list > tb.fit then
        tb.more:SetText(string.format("%d-%d of %d players  -  mouse wheel scrolls", tb.offset + 1, math.min(#list, tb.offset + tb.fit), #list))
    else tb.more:SetText(#list .. " players") end
end

-- a click on a column head: sort by it, the same head again turns the order
function U.Sort(key)
    if U.sortKey == key then U.sortUp = not U.sortUp else U.sortKey, U.sortUp = key, false end
    if TB then TB.offset = 0 end
    U.FillTable()
end
function U.Scroll(d)
    local tb = TB
    if not tb then return end
    tb.offset = (tb.offset or 0) + d
    U.FillTable()
end
-- what the table shows now: the row texts in order (tests)
function U.TableShown() return TB ~= nil and TB:IsShown() and rawget(TB, "texts") or nil end

-- keep = true: only hide the screen, the button at the bottom stays ("Show report"); otherwise close both
function U.Hide(keep)
    if not f then return end
    for _, c in ipairs(f.cols) do c.turn = false end
    if f:IsShown() then
        f.keep = keep and true or nil
        f:Hide()
        f.keep = nil
    end
    if keep and f.rep then U.ToggleState(false) else U.ToggleState(nil) end
end

----------------------------------------------------------------------
-- The button at the bottom middle (decision 850): left click hides the report screen or shows it again,
-- right click closes it. It sits above the dark screen so it is the same button in both states.
----------------------------------------------------------------------
local T
local function buildToggle()
    if T then return T end
    T = CreateFrame("Button", "OneMoreQuestDungeonReportToggle", UIParent, "UIPanelButtonTemplate")
    T:SetSize(170, 26)
    T:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 20)
    T:SetFrameStrata("FULLSCREEN_DIALOG")
    if T.SetFrameLevel and f and f.GetFrameLevel then pcall(T.SetFrameLevel, T, (f:GetFrameLevel() or 1) + 20) end
    if T.RegisterForClicks then T:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    T:SetScript("OnClick", function(_, button)
        if button == "RightButton" then U.Hide(); U.ToggleState(nil) else U.Toggle() end
    end)
    T:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Dungeon Report")
        GameTooltip:AddLine(self.open and "Left click: hide the report" or "Left click: show the report again", 1, 1, 1)
        GameTooltip:AddLine("Right click: close it", 1, 1, 1)
        GameTooltip:Show()
    end)
    T:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- leaving the dungeon takes the hidden report's button away
    T:SetScript("OnEvent", function()
        if f and f:IsShown() then return end
        local kind
        if GetInstanceInfo then kind = select(2, GetInstanceInfo()) end
        if kind ~= "party" and kind ~= "raid" then U.ToggleState(nil) end
    end)
    T:RegisterEvent("PLAYER_ENTERING_WORLD")
    T:Hide()
    return T
end

-- true: report on screen ("Hide report"), false: hidden ("Show report"), nil: no button
function U.ToggleState(open)
    if open == nil then
        if T then T:Hide(); T.open = nil end
        return
    end
    buildToggle()
    T.open = open
    T:SetText(open and "Hide report" or "Show report")
    T:Show()
end

-- the button's left click: hide the screen, or show the same report again (never in combat)
function U.Toggle()
    if f and f:IsShown() then U.Hide(true); return "hidden" end
    if not (f and f.rep) then U.ToggleState(nil); return nil end
    if InCombatLockdown and InCombatLockdown() then OMQ:Print("Dungeon Report: not in combat."); return "combat" end
    local rep = f.rep
    local x = {}
    for k, v in pairs(rep) do x[k] = v end
    x.again = true
    U.Show(x)
    return "shown"
end
-- where a report stands in the archive (newest first), nil for a sample or one that is not saved
function U.IndexOf(rep, list)
    if not rep or rep.sample then return nil end
    for i, x in ipairs(list) do
        if x.t == rep.t and x.id == rep.id and x.vt == rep.vt and (x.me == rep.me or not rep.me) then return i end
    end
    return nil
end
-- decision 861: the arrows page through the runs the Report Check shows (this character or all); a run outside that
-- filter pages through all runs
local function pageList(rep)
    if not OMQ.DungeonReport then return {}, nil end
    local list = U.Filtered()
    local i = U.IndexOf(rep, list)
    if i then return list, i end
    list = OMQ.DungeonReport.List()
    return list, U.IndexOf(rep, list)
end
function U.Arrows(rep)
    if not (f and f.arrows) then return end
    local list, i = pageList(rep)
    f.at = i
    for _, b in pairs(f.arrows) do
        if i then
            b:Show()
            local to = i + b.step
            if b.SetEnabled then b:SetEnabled(to >= 1 and to <= #list) end
        else b:Hide() end
    end
end
-- step +1: one older report, -1: one newer (never in combat)
function U.Page(step)
    if not (f and f.rep) then return false end
    local list, i = pageList(f.rep)
    local x = i and list[i + step]
    if not x then return false end
    return U.Show(U.Archived(x))
end

function U.ToggleShown() return T ~= nil and T:IsShown() and true or false end
function U.ToggleButton() return T end

function U.Shown() return f ~= nil and f:IsShown() and true or false end
function U.Frame() return f end

-- fix 855: loot that comes after the report (the last boss's rolls): the open or hidden screen of that run follows
OMQ:On("DUNGEON_REPORT_UPDATED", function(rep)
    if not (f and f.rep and rep and f.rep.t == rep.t and f.rep.id == rep.id and f.rep.vt == rep.vt) then return end
    local x
    if f.rep.archive then x = U.Archived(rep) else x = {}; for k, v in pairs(rep) do x[k] = v end end
    x.again = true
    if f:IsShown() then
        local ok, err = pcall(U.Show, x)
        if not ok then OMQ:Error("dungeonreport ui", err) end
    else
        f.rep = x
    end
end)

OMQ:On("DUNGEON_REPORT", function(rep)
    local ok, err = pcall(U.Show, rep)
    if not ok then OMQ:Error("dungeonreport ui", err) end
end)

----------------------------------------------------------------------
-- The archive (decision 835): /omq reports lists every saved run of all my characters, newest first; a click shows it.
-- Decision 861: by default only the runs of the character logged in now; the switch top left shows all characters
-- (remembered account-wide in OMQDB.dreport.listAll).
----------------------------------------------------------------------
U.PAGE = 15
local L
local function archived(rep)
    local x = {}
    for k, v in pairs(rep) do x[k] = v end
    x.p = {}
    for i, p in ipairs(rep.p or {}) do
        local q = {}
        for k, v in pairs(p) do q[k] = v end
        x.p[i] = q
    end
    x.archive, x.anim = true, nil
    return x
end
U.Archived = archived

-- one line of the list: date, character, dungeon (length), bosses, deaths
function U.ListText(rep)
    local when = (date and rep.t and date("%d.%m.%Y %H:%M", rep.t)) or "?"
    local name = (rep.nm or "Dungeon") .. (rep.dur and (" (" .. U.Clock(rep.dur) .. ")") or "") .. (rep.partial and " - left" or "")
    local boss = (rep.all or 0) > 0 and string.format("%d/%d", rep.down or 0, rep.all) or tostring(rep.down or 0)
    local d = (rep.deaths or 0) == 0 and "flawless" or ((rep.deaths) .. (rep.deaths == 1 and " death" or " deaths"))
    return when, rep.who or "?", name, boss .. " bosses", d
end

local function buildList()
    if L then return L end
    L = CreateFrame("Frame", "OneMoreQuestDungeonReports", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    L:SetSize(700, 120 + U.PAGE * 22)
    L:SetPoint("CENTER")
    L:SetFrameStrata("DIALOG")
    L:EnableMouse(true)
    L:SetMovable(true)
    L:RegisterForDrag("LeftButton")
    L:SetScript("OnDragStart", L.StartMoving)
    L:SetScript("OnDragStop", L.StopMovingOrSizing)
    if L.SetBackdrop then
        L:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        L:SetBackdropColor(0.05, 0.04, 0.06, 0.95)
    end
    L:Hide()
    L.title = font(L:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), TITLE_FONT, 22)
    L.title:SetPoint("TOP", L, "TOP", 0, -14)
    L.title:SetText("Report Check")
    L.title:SetTextColor(0.95, 0.76, 0.31)
    local close = CreateFrame("Button", nil, L, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", L, "TOPRIGHT", -2, -2)
    L.empty = font(L:CreateFontString(nil, "OVERLAY", "GameFontDisable"), BODY_FONT, 13, "")
    L.empty:SetPoint("CENTER")
    L.empty:SetText("No dungeon run saved yet")
    -- decision 861: switch top left, this character <-> all characters
    L.all = CreateFrame("CheckButton", "OneMoreQuestDungeonReportsAll", L, "UICheckButtonTemplate")
    L.all:SetSize(24, 24)
    L.all:SetPoint("TOPLEFT", L, "TOPLEFT", 10, -10)
    L.allText = font(L.all:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
    L.allText:SetPoint("LEFT", L.all, "RIGHT", 2, 0)
    L.allText:SetText("All characters")
    L.all:SetScript("OnClick", function() U.SetListAll(not U.ListAll()) end)
    L.all:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("All characters")
        GameTooltip:AddLine(U.ListAll() and "On: runs of all your characters" or "Off: only the runs of this character", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    L.all:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local COLS = { { 12, 120 }, { 136, 100 }, { 240, 250 }, { 494, 90 }, { 588, 100 } }
    L.rows = {}
    for i = 1, U.PAGE do
        local b = CreateFrame("Button", nil, L)
        b:SetSize(676, 20)
        b:SetPoint("TOPLEFT", L, "TOPLEFT", 12, -50 - (i - 1) * 22)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(b)
        hl:SetColorTexture(1, 0.8, 0.3, 0.15)
        b.cells = {}
        for k, c in ipairs(COLS) do
            local t = font(b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
            t:SetPoint("LEFT", b, "LEFT", c[1] - 12, 0)
            t:SetWidth(c[2]); t:SetJustifyH("LEFT")
            b.cells[k] = t
        end
        b:SetScript("OnClick", function(self) if self.rep then U.Show(archived(self.rep)) end end)
        L.rows[i] = b
    end
    L.prev = CreateFrame("Button", nil, L, "UIPanelButtonTemplate")
    L.prev:SetSize(60, 22); L.prev:SetPoint("BOTTOMLEFT", L, "BOTTOMLEFT", 14, 14); L.prev:SetText("<")
    L.prev:SetScript("OnClick", function() U.List(L.page - 1) end)
    L.next = CreateFrame("Button", nil, L, "UIPanelButtonTemplate")
    L.next:SetSize(60, 22); L.next:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", -14, 14); L.next:SetText(">")
    L.next:SetScript("OnClick", function() U.List(L.page + 1) end)
    L.pageText = font(L:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
    L.pageText:SetPoint("BOTTOM", L, "BOTTOM", 0, 19)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestDungeonReports") end
    return L
end

-- decision 861: which runs the list shows (false = only this character, the default)
function U.ListAll()
    return (OMQDB and type(OMQDB.dreport) == "table" and OMQDB.dreport.listAll) and true or false
end
function U.SetListAll(on)
    local s = OMQ.DungeonReport.Saved()
    if s then s.listAll = on and true or nil end
    if U.ListShown() then U.List(1) end
end
-- a run belongs to this character when its GUID matches (old runs without GUID: by name)
function U.Mine(rep)
    local g = UnitGUID and UnitGUID("player")
    local okG = type(g) == "string" and not (issecretvalue and issecretvalue(g))
    if rep.me and okG then return rep.me == g end
    local n = UnitName and UnitName("player")
    return rep.who ~= nil and rep.who == n
end
function U.Filtered()
    local all = OMQ.DungeonReport.List()
    if U.ListAll() then return all end
    local out = {}
    for _, rep in ipairs(all) do if U.Mine(rep) then out[#out + 1] = rep end end
    return out
end

-- show page n of the archive (1 = newest)
function U.List(n)
    buildList()
    local all = U.ListAll()
    if L.all.SetChecked then L.all:SetChecked(all) end
    local list = U.Filtered()
    local pages = math.max(1, math.ceil(#list / U.PAGE))
    n = math.max(1, math.min(pages, tonumber(n) or 1))
    L.page = n
    for i, b in ipairs(L.rows) do
        local rep = list[(n - 1) * U.PAGE + i]
        b.rep = rep
        if rep then
            local cells = { U.ListText(rep) }
            for k, t in ipairs(b.cells) do t:SetText(cells[k] or "") end
            b:Show()
        else b:Hide() end
    end
    L.empty:SetText(all and "No dungeon run saved yet" or "No dungeon run of this character yet - tick All characters")
    L.empty:SetShown(#list == 0)
    L.pageText:SetText(#list > 0 and string.format("%d runs  -  page %d/%d", #list, n, pages) or "")
    if L.prev.SetEnabled then L.prev:SetEnabled(n > 1); L.next:SetEnabled(n < pages) end
    L:Show()
    return #list
end
function U.ListShown() return L ~= nil and L:IsShown() and true or false end
-- the Report Check icon of the check bar (decision 850) opens and closes the list
function U.ToggleList()
    if U.ListShown() then L:Hide(); return false end
    U.List(1)
    return true
end

OMQ:RegisterCommand("reports", function() U.List(1) end, "Report Check: the saved dungeon runs of this character (switch top left: all characters), a click shows one (also in the check bar)")
