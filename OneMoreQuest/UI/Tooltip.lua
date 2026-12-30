-- One More Quest: statistics tooltip (section 7.2)
-- Short view since decision 1020: head strip, status lines, who leads the session, my four tiles. Every statistic as a
-- tile is in the statistics window (UI/LifetimeWindow.lua, left click on the minimap icon).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local ROW_H, PAD = 22, 12
local GOLD = { 0.89, 0.71, 0.29 }
local MEDAL = { { 0.89, 0.71, 0.29 }, { 0.76, 0.79, 0.82 }, { 0.79, 0.51, 0.31 } }
local MEDAL_OTHER = { 0.42, 0.45, 0.51 }
local GREY = { 0.6, 0.63, 0.68 }

local frame, pool, used = nil, {}, 0
local anchorButton
-- decision 376: the tooltip always starts below the icon and is never higher than the room
-- down to the bottom of the screen; what does not fit scrolls with the mouse wheel over the icon
local GAP, BOTTOM_MARGIN, MIN_H = 6, 4, 120
local scroll, box, moreUp, moreDown
local offset, contentH, maxH = 0, 0, math.huge

local function num(v) return type(v) == "number" and v == v and v or nil end

local UpdateMaxHeight   -- set below, used by Render

local function applyScroll()
    if not frame then return end
    local visible = math.min(contentH, maxH)
    local most = math.max(0, contentH - visible)
    if offset > most then offset = most end
    if offset < 0 then offset = 0 end
    scroll:SetVerticalScroll(offset)
    if offset > 0 then moreUp:Show() else moreUp:Hide() end
    if offset < most then moreDown:Show() else moreDown:Hide() end
end

local function newText(parent, font)
    used = used + 1
    local fs = pool[used]
    if not fs then
        fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
        pool[used] = fs
    end
    fs:SetFontObject(font or "GameFontHighlight")
    fs:ClearAllPoints()
    fs:Show()
    return fs
end

local texPool, texUsed = {}, 0
local function newTex(parent, layer)
    texUsed = texUsed + 1
    local t = texPool[texUsed]
    if not t then
        t = parent:CreateTexture(nil, layer or "BACKGROUND")
        texPool[texUsed] = t
    end
    t:ClearAllPoints()
    if t.SetDrawLayer then t:SetDrawLayer(layer or "BACKGROUND") end
    if t.SetVertexColor then t:SetVertexColor(1, 1, 1, 1) end
    t:Show()
    return t
end

local function classColor(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function formatDuration(seconds)
    local m = math.floor(seconds / 60)
    if m >= 60 then return string.format("%dh %dm", math.floor(m / 60), m % 60) end
    return string.format("%dm", m)
end

local function build()
    frame = CreateFrame("Frame", "OneMoreQuestTooltip", UIParent)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    frame:Hide()

    -- Opaque background and a thin gold border
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.059, 0.047, 0.035, 0.97)
    local border = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.54, 0.43, 0.17, 1)

    scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    box = CreateFrame("Frame", nil, scroll)
    box:SetSize(340, 100)
    scroll:SetScrollChild(box)
    OMQ.Tooltip._box = box      -- for tests

    -- "more" strips at the top and the bottom edge while there is more to scroll to
    local function strip(point, text)
        local f = CreateFrame("Frame", nil, frame)
        f:SetFrameLevel((frame:GetFrameLevel() or 1) + 5)
        f:SetPoint(point .. "LEFT", frame, point .. "LEFT", 0, 0)
        f:SetPoint(point .. "RIGHT", frame, point .. "RIGHT", 0, 0)
        f:SetHeight(16)
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(0.05, 0.06, 0.08, 0.92)
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("CENTER", f, "CENTER", 0, 0)
        fs:SetText(text)
        fs:SetTextColor(0.72, 0.63, 0.42)
        f.text = fs
        f:Hide()
        return f
    end
    moreUp = strip("TOP", "More above - mouse wheel over the icon")
    moreDown = strip("BOTTOM", "More below - mouse wheel over the icon")

    local acc = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc >= 1 then acc = 0; OMQ.Tooltip:Render() end
    end)
end

local Tooltip = {}
OMQ.Tooltip = Tooltip

-- room from just below the icon down to the bottom of the screen, in the tooltip's own scale
UpdateMaxHeight = function()
    maxH = math.huge
    if not (frame and anchorButton) then return end
    local bottom = num(anchorButton:GetBottom())
    if not bottom then return end
    local bs = num(anchorButton:GetEffectiveScale()) or 1
    local fs = num(frame:GetEffectiveScale()) or 1
    maxH = math.max(MIN_H, bottom * bs / fs - GAP - BOTTOM_MARGIN)
end

-- decision 1020: the hover shows only the short view (who leads, my four tiles, status lines); the full tiles with
-- every statistic are in the statistics window (left click), because a tooltip cannot take clicks on tabs
Tooltip.TILES = { "xph", "gold", "quests", "deaths" }
local MEDIA = "Interface\\AddOns\\OneMoreQuest\\Media\\Stats\\"
local W_TIP = 380

local function skinColor(name, fallback) return (OMQ.Skin and OMQ.Skin[name]) or fallback end

local function styled(fs, size, title)
    local S = OMQ.Skin
    if S and S.Font then S.Font(fs, size, title and S.TITLE_FONT or S.BODY_FONT) end
    return fs
end

local function findDef(key)
    for _, d in ipairs(OMQ.Ranking.sessionStats) do if d.key == key then return d end end
end

function Tooltip:Render()
    if not frame then return end
    UpdateMaxHeight()
    used, texUsed = 0, 0
    for _, fs in ipairs(pool) do fs:Hide() end
    for _, t in ipairs(texPool) do t:Hide() end

    -- session members; those who left the group are greyed out (decision 135)
    local people = OMQ:GetSessionTable()
    local LW = OMQ.LifetimeWindow
    for _, p in ipairs(people) do p.dim = p.away and true or false end

    local width = W_TIP
    local y = 0
    local STRIP = skinColor("STRIP", { 0.165, 0.125, 0.078 })
    local BOXC = skinColor("BOX", { 0.09, 0.067, 0.04 })
    local LINE = skinColor("LINE", { 0.29, 0.23, 0.1 })
    local SAND = skinColor("SAND", { 0.91, 0.85, 0.69 })
    local DIM = skinColor("DIM", { 0.73, 0.68, 0.59 })
    local FAINT = skinColor("FAINT", { 0.55, 0.52, 0.46 })

    -- head strip: "Session" and time and level range
    local strip = newTex(box)
    strip:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
    strip:SetSize(width, 28)
    strip:SetColorTexture(STRIP[1], STRIP[2], STRIP[3], 1)
    local head = styled(newText(box, "GameFontNormalLarge"), 16, true)
    head:SetPoint("LEFT", box, "TOPLEFT", PAD, -14)
    head:SetText("Session")
    head:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local info = OMQ.Measure:GetSessionInfo()
    local sub = styled(newText(box, "GameFontHighlightSmall"), 12)
    sub:SetPoint("RIGHT", box, "TOPLEFT", width - PAD, -14)
    if info then
        sub:SetText(string.format("%s  ·  Levels %d-%d", formatDuration(info.elapsed), info.startLevel, info.level))
    else sub:SetText("") end
    sub:SetTextColor(DIM[1], DIM[2], DIM[3])
    y = -28 - 10

    -- status lines (decision 115): paused, vote, other versions, auction scan, dads in the group
    local st = OMQ.Minimap and OMQ.Minimap.State and OMQ.Minimap:State()
    if st then
        local function line(text, r, g, b)
            local t = styled(newText(box, "GameFontHighlightSmall"), 11)
            t:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
            t:SetWidth(width - PAD * 2)
            t:SetText(text)
            t:SetTextColor(r, g, b)
            y = y - 15
        end
        if st.paused then line(st.pausedText, 0.89, 0.71, 0.29) end
        if st.voting then line("A vote is waiting for you: /omq", 0.49, 0.78, 0.44) end
        -- other versions by name (decision 202): who is behind and who is ahead of me
        for _, v in ipairs(st.versions or {}) do
            if v.newer then
                line(string.format("%s has %s, newer than your %s - update!", v.name, v.version, OMQ.version), 1, 0.55, 0.3)
            else
                line(string.format("%s has %s, older than your %s - send the new zip", v.name, v.version, OMQ.version), 0.89, 0.71, 0.29)
            end
        end
        -- decision 851: the auction scan going out or coming in (the ring around the icon)
        if st.send then line(string.format("Sending your auction scan to the guild: %d%%%s", math.floor(st.send.frac * 100),
            st.send.paused and " (paused: combat/instance)" or ""), 0.25, 0.6, 1) end
        if st.recv then line(string.format("Getting %s's auction scan: %d%%", tostring(st.recv.from or "a dad"),
            math.floor(st.recv.frac * 100)), 0.3, 0.95, 0.4) end
        if st.paused or st.voting or #st.differs > 0 or st.send or st.recv then y = y - 4 end
    end

    -- who leads: most first places of this session (only with other dads)
    if LW and #people > 1 then
        local leaders, medals = LW.Leaders("session", people)
        local top = leaders[1]
        local lb = newTex(box)
        lb:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
        lb:SetSize(width - PAD * 2, 28)
        lb:SetColorTexture(BOXC[1], BOXC[2], BOXC[3], 1)
        local crown = newTex(box, "ARTWORK")
        crown:SetTexture(MEDIA .. "Crown")
        if crown.SetVertexColor then crown:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1) end
        crown:SetSize(13, 13)
        crown:SetPoint("LEFT", box, "TOPLEFT", PAD + 9, y - 14)
        local t = styled(newText(box, "GameFontHighlightSmall"), 12)
        t:SetPoint("LEFT", box, "TOPLEFT", PAD + 28, y - 14)
        local r, g, b = classColor(top.p.class)
        t:SetText(string.format("Leading: |cff%02x%02x%02x%s|r with %d first places", r * 255, g * 255, b * 255,
            top.p.name or "?", top.m[1]))
        t:SetTextColor(SAND[1], SAND[2], SAND[3])
        local mine = people[1] and medals[people[1].guid]
        local you = styled(newText(box, "GameFontHighlightSmall"), 11)
        you:SetPoint("RIGHT", box, "TOPLEFT", width - PAD - 9, y - 14)
        you:SetText(mine and ("you: " .. mine[1]) or "")
        you:SetTextColor(DIM[1], DIM[2], DIM[3])
        y = y - 28 - 6
    end

    -- my four tiles, 2 x 2
    local tw = math.floor((width - PAD * 2 - 6) / 2)
    for i, key in ipairs(Tooltip.TILES) do
        local def = findDef(key)
        if def and LW then
            local data = LW.Tile(def, people)
            local cx = PAD + ((i - 1) % 2) * (tw + 6)
            local cy = y - math.floor((i - 1) / 2) * (48 + 6)
            local bg = newTex(box)
            bg:SetPoint("TOPLEFT", box, "TOPLEFT", cx, cy)
            bg:SetSize(tw, 48)
            bg:SetColorTexture(BOXC[1], BOXC[2], BOXC[3], 1)
            local ic = newTex(box, "ARTWORK")
            ic:SetTexture(MEDIA .. "Stat_" .. key)
            ic:SetSize(34, 34)
            ic:SetPoint("TOPLEFT", box, "TOPLEFT", cx + 7, cy - 7)
            local lab = styled(newText(box, "GameFontHighlightSmall"), 10)
            lab:SetPoint("TOPLEFT", box, "TOPLEFT", cx + 48, cy - 8)
            lab:SetText(def.label)
            lab:SetTextColor(DIM[1], DIM[2], DIM[3])
            local me = data.me
            local val = styled(newText(box, "GameFontNormalLarge"), 16, true)
            val:SetPoint("TOPLEFT", box, "TOPLEFT", cx + 48, cy - 22)
            val:SetText(me and me.text or "no data")
            if not me or type(me.value) ~= "number" then val:SetTextColor(FAINT[1], FAINT[2], FAINT[3])
            elseif me.first then val:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            else val:SetTextColor(SAND[1], SAND[2], SAND[3]) end
            if me and me.place and not data.allSame and type(me.value) == "number" then
                local d = newTex(box, "ARTWORK")
                d:SetTexture(MEDIA .. "Disc")
                local c = MEDAL[me.place] or MEDAL_OTHER
                if d.SetVertexColor then d:SetVertexColor(c[1], c[2], c[3], 1) end
                d:SetSize(14, 14)
                d:SetPoint("LEFT", val, "RIGHT", 5, 0)
                local n = styled(newText(box, "GameFontNormalSmall"), 9)
                n:SetPoint("CENTER", d, "CENTER", 0, 0)
                n:SetText(tostring(me.place))
                n:SetTextColor(0.1, 0.07, 0.03)
            end
        end
    end
    y = y - 2 * 48 - 6 - 8

    if st and st.dads > 0 then
        local d = styled(newText(box, "GameFontHighlightSmall"), 11)
        d:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
        d:SetText(st.dads == 1 and "1 dad in your group" or (st.dads .. " dads in your group"))
        d:SetTextColor(DIM[1], DIM[2], DIM[3])
        y = y - 17
    end
    -- dads online in the game, by name (decision 1032)
    local online = st and st.online or {}
    if #online > 0 then
        local h = styled(newText(box, "GameFontHighlightSmall"), 11)
        h:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
        h:SetText(#online == 1 and "1 dad online" or (#online .. " dads online"))
        h:SetTextColor(SAND[1], SAND[2], SAND[3])
        y = y - 15
        for _, dad in ipairs(online) do
            local t = styled(newText(box, "GameFontHighlightSmall"), 11)
            t:SetPoint("TOPLEFT", box, "TOPLEFT", PAD + 10, y)
            t:SetText(dad.name .. (dad.group and "  (in your group)" or ""))
            local r, g, b = classColor(dad.class)
            t:SetTextColor(r, g, b)
            y = y - 15
        end
        y = y - 2
    end

    -- footer
    local sep = newTex(box)
    sep:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
    sep:SetSize(width - PAD * 2, 1)
    sep:SetColorTexture(LINE[1], LINE[2], LINE[3], 1)
    y = y - 8
    for _, txt in ipairs({ "Left click: statistics window  -  Right click: quick options",
                           "Shift + left click: move mode  -  Shift + right click: all options",
                           "Ctrl + left click: new session  -  Ctrl + right click: notes" }) do
        local f = styled(newText(box, "GameFontHighlightSmall"), 11)
        f:SetPoint("TOP", box, "TOP", 0, y)
        f:SetText(txt)
        f:SetTextColor(FAINT[1], FAINT[2], FAINT[3])
        y = y - 15
    end
    y = y - PAD

    contentH = -y
    box:SetSize(width, contentH)
    frame:SetSize(width, math.min(contentH, maxH))
    applyScroll()
end

-- mouse wheel over the minimap icon (decision 376): one step = three rows
function Tooltip:Scroll(delta)
    if not frame or not frame:IsShown() then return end
    offset = offset - (delta or 0) * ROW_H * 3
    applyScroll()
end

function Tooltip:ScrollInfo() return offset, contentH, maxH end
function Tooltip:MoreShown() return moreUp and moreUp:IsShown() or false, moreDown and moreDown:IsShown() or false end

function Tooltip:Show(button)
    if not frame then build() end
    anchorButton = button
    frame:ClearAllPoints()
    -- always below the icon, so the icon itself stays visible (decision 376)
    frame:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -GAP)
    offset = 0
    self:Render()
    frame:Show()
end

function Tooltip:Hide()
    if frame then frame:Hide() end
end

function Tooltip:IsShownFor(button)
    return frame and frame:IsShown() and anchorButton == button
end

OMQ:On("USER_UPDATED", function()
    if frame and frame:IsShown() then Tooltip:Render() end
end)
