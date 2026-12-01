-- One More Quest: End-of-Dungeon Report, the full-screen view (decision 828)
-- On DUNGEON_REPORT (Stats/DungeonReport.lua) the whole screen goes dark: on top the dungeon name, "x/y Bosses down"
-- and "Flawless Dungeon Run" or "N Deaths in the Dungeon"; below, side by side, one column per player on his class
-- colour: the title above, the 3D model (slowly turning), the name and the stat that earned the title below.
-- A model needs the player in my group and in sight; for others the class icon with "left the group" / "out of sight".
-- Each model plays the emote of its title every 7 s (decision 829). Never opens in combat and closes when a fight
-- starts; a click or Escape closes it. /omq report shows it again.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local U = {}
OMQ.DungeonReportUI = U

U.HINT = "Click or Escape to close  -  /omq report shows it again"
local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local MAX_COLS = 5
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

-- the header lines of a report
function U.Header(rep)
    local boss
    if (rep.all or 0) > 0 then boss = string.format("%d/%d Bosses down", rep.down or 0, rep.all)
    elseif rep.down == 1 then boss = "1 Boss down"
    else boss = (rep.down or 0) .. " Bosses down" end
    local deaths
    if (rep.deaths or 0) == 0 then deaths = "Flawless Dungeon Run"
    elseif rep.deaths == 1 then deaths = "1 Death in the Dungeon"
    else deaths = rep.deaths .. " Deaths in the Dungeon" end
    return rep.nm or "Dungeon", boss, deaths, (rep.deaths or 0) == 0
end

-- what a column shows in the middle: "model" with the unit, or "icon" with a reason
function U.Look(p)
    if p.sample then return "model", "player" end
    local units = OMQ.DungeonReport and OMQ.DungeonReport.Units() or {}
    local u = units[p.g]
    if not u then return "icon", nil, "left the group" end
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
    f.hint = font(f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"), BODY_FONT, 11, "")
    f.hint:SetPoint("BOTTOM", f, "BOTTOM", 0, 24)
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
        c.model:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -6, 110)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(96, 96)
        c.icon:SetPoint("CENTER", c.model, "CENTER", 0, 0)
        c.why = font(c:CreateFontString(nil, "OVERLAY", "GameFontDisable"), BODY_FONT, 13, "")
        c.why:SetPoint("TOP", c.icon, "BOTTOM", 0, -8)
        c.pname = font(c:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), BODY_FONT, 15)
        c.pname:SetPoint("BOTTOM", c, "BOTTOM", 0, 82)
        c.stat = font(c:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"), BODY_FONT, 22)
        c.stat:SetPoint("TOP", c.pname, "BOTTOM", 0, -6)
        c.stat:SetTextColor(1, 1, 1)
        c.sub = font(c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), BODY_FONT, 12, "")
        c.sub:SetPoint("TOP", c.stat, "BOTTOM", 0, -4)
        c.facing, c.t = 0, 0
        c:SetScript("OnUpdate", function(self, dt) U.Animate(self, dt or 0) end)
        c:Hide()
        f.cols[i] = c
    end
    f:SetScript("OnMouseDown", function() U.Hide() end)
    f:SetScript("OnEvent", function(_, event) if event == "PLAYER_REGEN_DISABLED" then U.Hide() end end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestDungeonReport") end
    return f
end

local function fill(c, p, w, h, rep)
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
    c.pname:SetText(p.n or "?")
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
    if not rep.sample and OMQ.DungeonReport and not OMQ.DungeonReport.On() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    build()
    local name, boss, deaths, flawless = U.Header(rep)
    f.name:SetText(name)
    f.boss:SetText(boss)
    f.deaths:SetText(deaths)
    if flawless then f.deaths:SetTextColor(1, 0.84, 0.42) else f.deaths:SetTextColor(1, 0.54, 0.48) end
    local n = math.min(#rep.p, MAX_COLS)
    local sw = (UIParent.GetWidth and UIParent:GetWidth()) or 1600
    local sh = (UIParent.GetHeight and UIParent:GetHeight()) or 900
    if type(sw) ~= "number" or sw <= 0 then sw = 1600 end
    if type(sh) ~= "number" or sh <= 0 then sh = 900 end
    local w = math.min(COL_W, math.floor((sw - 80 - GAP * (n - 1)) / n))
    local h = math.floor(math.min(sh - 260, w * 2.1))
    local left = -((w * n + GAP * (n - 1)) / 2)
    for i, c in ipairs(f.cols) do
        local p = rep.p[i]
        if p and i <= n then
            c.idx = i
            fill(c, p, w, h, rep)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOP", left + (i - 1) * (w + GAP), -190)
        else
            c:Hide(); c.turn = false
        end
    end
    -- not synced with the leader dad: a small note (decision 829)
    f.hint:SetText(rep.own and ("Own numbers (no report from the other dads)  -  " .. U.HINT) or U.HINT)
    f.rep = rep
    f:Show()
    if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then pcall(PlaySound, SOUNDKIT.UI_EPICLOOT_TOAST) end
    return true
end

function U.Hide()
    if not f then return end
    for _, c in ipairs(f.cols) do c.turn = false end
    f:Hide()
end

function U.Shown() return f ~= nil and f:IsShown() and true or false end
function U.Frame() return f end

OMQ:On("DUNGEON_REPORT", function(rep)
    local ok, err = pcall(U.Show, rep)
    if not ok then OMQ:Error("dungeonreport ui", err) end
end)
