-- One More Quest: dungeon map (decision 831, step 2 of the dungeon map; step 1 = the probe in UI/DungeonMapProbe.lua)
-- WoW Forever has no dungeon maps, but the client still holds the old map art of the 26 classic dungeons and raids
-- (Interface\WorldMap\<Folder>\<Folder><layer>_<1..12>, layer 0 = the name without number). The client says "yes"
-- for every path, also for missing files, so which layers really exist is checked by eye:
--   /omq dmap all  every dungeon small on one window; left click on a picture = next layer, right click = the one
--                  before, the OK button marks the shown layer as good (OMQDB.dmapLayers[instance id][layer] = true).
--                  MadDadVibe checked all 26 (decision 833): the good layers are in D.DUNGEONS[i][4]; own marks win.
-- In a classic dungeon the world map (M) shows the layout of the dungeon instead of the continent: own layer over the
-- map's scroll container (no Blizzard pin, no data provider), the dungeon name and the sub zone on top, < > for the
-- layers (the good ones; before the check all layers 0-8), "Normal map" hides it for this visit, a small
-- "Dungeon map" button brings it back (both buttons bottom middle). No player point: the game gives no position in instances.
-- New Forever dungeons have no art: five of them get a picture from Forever Dungeon Atlas (D.IMAGES, decision 834,
-- credited on the map), the others say "No map for this dungeon". Option options.dungeonMap (default on).
-- Fix 859: the old art only uses 1002 x 668 of its 1024 x 768 tiles (like the old world map), so the map shows just that
-- part (the rest is cut off) and fills the whole map area; it is laid out again when the map changes size
-- (maximized / windowed), the title sits on a dark band over the picture.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local D = OMQ.DungeonMap
local MAXL = 8
D.ART_W, D.ART_H = 1002, 668   -- the part of the 1024 x 768 tiles that holds the picture

local function call(f, ...)
    if not f then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function num(v) return type(v) == "number" and plain(v) and v == v end
local function str(v) return type(v) == "string" and plain(v) and v ~= "" end

----------------------------------------------------------------------
-- Layers: the good ones (checked by eye) or all 0-8
local function saved()
    if not OMQDB then return {} end
    OMQDB.dmapLayers = OMQDB.dmapLayers or {}
    return OMQDB.dmapLayers
end

-- the checked layers of the data (D.DUNGEONS[i][4]) as a set
local function known(inst)
    for _, d in ipairs(D.DUNGEONS) do
        if d[1] == inst and type(d[4]) == "table" then
            local set = {}
            for _, l in ipairs(d[4]) do set[l] = true end
            return set
        end
    end
end

-- own marks (OMQDB.dmapLayers) win over the data; false = all marks taken away
local function set(inst)
    local s = saved()[inst]
    if type(s) == "table" then return s end
    return known(inst) or {}
end

function D.Good(inst)
    local s = set(inst)
    local out = {}
    for l = 0, MAXL do if s[l] then out[#out + 1] = l end end
    return out
end

function D.IsGood(inst, layer) return set(inst)[layer] == true end

function D.Mark(inst, layer, on)
    local all = saved()
    if type(all[inst]) ~= "table" then
        all[inst] = {}
        for l in pairs(known(inst) or {}) do all[inst][l] = true end
    end
    all[inst][layer] = on and true or nil
    if D.Refresh then D.Refresh() end
end

-- the layers the map steps through, and whether they were checked
function D.Layers(inst)
    local g = D.Good(inst)
    if #g > 0 then return g, true end
    local all = {}
    for l = 0, MAXL do all[#all + 1] = l end
    return all, false
end

function D.Tiles(folder, layer)
    local t = {}
    for i = 1, D.COLS * D.ROWS do t[i] = D.Path(folder, layer, i) end
    return t
end

-- 12 tiles (4 x 3); w x h = the size of the picture part (D.ART_W x D.ART_H), the parent cuts off the rest
local function makeTiles(parent, layerName)
    call(parent.SetClipsChildren, parent, true)
    local list = {}
    for i = 1, D.COLS * D.ROWS do list[i] = parent:CreateTexture(nil, layerName or "ARTWORK") end
    return list
end
local function placeTiles(list, parent, w, h, files)
    local tw, th = D.TILE * w / D.ART_W, D.TILE * h / D.ART_H
    for i, t in ipairs(list) do
        local c, r = (i - 1) % D.COLS, math.floor((i - 1) / D.COLS)
        t:ClearAllPoints()
        t:SetSize(tw, th)
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", c * tw, -r * th)
        call(t.SetTexture, t, files and files[i] or nil)
        if files then t:Show() else t:Hide() end
    end
end

----------------------------------------------------------------------
-- /omq dmap all: every dungeon small, layers stepped by click, good layers marked
D.ALL_COLS, D.CELL_W, D.CELL_H, D.THUMB_W, D.THUMB_H = 6, 200, 174, 192, 128
D.allLayer = {}   -- [instance id] = layer shown in the overview
local all

local function cellText(c)
    local d = c.d
    local l = D.allLayer[d[1]] or 0
    c.name:SetText(string.format("%s  |cffffffffLayer %d|r", d[3], l))
    local good = D.IsGood(d[1], l)
    c.ok:SetText(good and "|cff40ff40OK|r" or "OK?")
    c.border:SetColorTexture(good and 0.25 or 0.15, good and 0.8 or 0.15, good and 0.25 or 0.15, 1)
end

local function showCell(c)
    local l = D.allLayer[c.d[1]] or 0
    placeTiles(c.tiles, c.thumb, D.THUMB_W, D.THUMB_H, D.Tiles(c.d[2], l))
    cellText(c)
end

function D.StepAll(inst, dir)
    local l = ((D.allLayer[inst] or 0) + dir) % (MAXL + 1)
    D.allLayer[inst] = l
    if all and all.cells[inst] then showCell(all.cells[inst]) end
    return l
end

function D.ToggleAll(inst)
    local l = D.allLayer[inst] or 0
    D.Mark(inst, l, not D.IsGood(inst, l))
    if all and all.cells[inst] then cellText(all.cells[inst]) end
end

function D.ShowAll()
    if not all then
        local n = #D.DUNGEONS
        local rows = math.ceil((n + #D.IMAGES) / D.ALL_COLS)
        local f = CreateFrame("Frame", "OneMoreQuestDungeonMapAll", UIParent)
        f:SetSize(D.ALL_COLS * D.CELL_W + 16, rows * D.CELL_H + 56)
        f:SetScale(0.75)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.92)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 10, -12)
        f.title:SetText("Dungeon maps: left click = next layer, right click = layer before, OK = this layer is good")
        local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        close:SetSize(70, 22); close:SetPoint("TOPRIGHT", -8, -8); close:SetText("Close")
        close:SetScript("OnClick", function() f:Hide() end)
        f.cells = {}
        for i, d in ipairs(D.DUNGEONS) do
            local col, row = (i - 1) % D.ALL_COLS, math.floor((i - 1) / D.ALL_COLS)
            local c = CreateFrame("Frame", nil, f)
            c:SetSize(D.CELL_W, D.CELL_H)
            c:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + col * D.CELL_W, -44 - row * D.CELL_H)
            c.d = d
            c.border = c:CreateTexture(nil, "BACKGROUND")
            c.border:SetPoint("TOPLEFT", 2, 0); c.border:SetSize(D.THUMB_W + 4, D.THUMB_H + 4)
            c.thumb = CreateFrame("Button", nil, c)
            c.thumb:SetSize(D.THUMB_W, D.THUMB_H)
            c.thumb:SetPoint("TOPLEFT", 4, -2)
            c.thumb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            c.thumb:SetScript("OnClick", function(_, btn) D.StepAll(d[1], btn == "RightButton" and -1 or 1) end)
            c.tiles = makeTiles(c.thumb)
            c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            c.name:SetPoint("TOPLEFT", c.thumb, "BOTTOMLEFT", 0, -6)
            c.okb = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
            c.okb:SetSize(44, 20); c.okb:SetPoint("TOPRIGHT", c.thumb, "BOTTOMRIGHT", 0, -2)
            c.okb:SetScript("OnClick", function() D.ToggleAll(d[1]) end)
            c.ok = c.okb
            f.cells[d[1]] = c
        end
        for j, m in ipairs(D.IMAGES) do
            local i = n + j
            local col, row = (i - 1) % D.ALL_COLS, math.floor((i - 1) / D.ALL_COLS)
            local c = CreateFrame("Frame", nil, f)
            c:SetSize(D.CELL_W, D.CELL_H)
            c:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + col * D.CELL_W, -44 - row * D.CELL_H)
            local s = math.min(D.THUMB_W / m.w, D.THUMB_H / m.h)
            c.img = c:CreateTexture(nil, "ARTWORK")
            c.img:SetSize(m.w * s, m.h * s)
            c.img:SetPoint("TOP", c, "TOPLEFT", 4 + D.THUMB_W / 2, -2)
            c.img:SetTexture(D.IMG_PATH .. m[2])
            c.img:SetTexCoord(0, m.w / m.tw, 0, m.h / m.th)
            c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 4, -D.THUMB_H - 8)
            c.name:SetText(m[3] .. "  |cff999999" .. m.credit .. "|r")
            f.cells[m[1]] = c
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestDungeonMapAll") end
        all = f
    end
    for _, d in ipairs(D.DUNGEONS) do
        if D.allLayer[d[1]] == nil then
            local g = D.Good(d[1])
            D.allLayer[d[1]] = g[1] or 0
        end
        showCell(all.cells[d[1]])
    end
    all:Show()
    return all
end

----------------------------------------------------------------------
-- The map in the dungeon
D.cur = {}        -- [instance id] = index into D.Layers
D.off = nil       -- instance id for which "Normal map" was pressed
local over, back

function D.On() return not (OMQ.db and OMQ.db.options and OMQ.db.options.dungeonMap == false) end

-- the dungeon I am in: the D.DUNGEONS row, or false for a dungeon without art, or nil outside
function D.Inside()
    local inInst, kind = call(IsInInstance)
    if not inInst or not (kind == "party" or kind == "raid") then return nil end
    local name, _, _, _, _, _, _, iid = call(GetInstanceInfo)
    if not num(iid) then return nil end
    for _, d in ipairs(D.DUNGEONS) do if d[1] == iid then return d, iid, name end end
    local m = D.Image(iid)
    if m then return m, iid, name end
    return false, iid, name
end

local function container()
    local wm = _G.WorldMapFrame
    if not wm then return nil end
    return wm.ScrollContainer or (wm.GetCanvasContainer and wm:GetCanvasContainer())
end

local function build()
    if over then return over end
    local sc = container()
    if not sc then return nil end
    local f = CreateFrame("Frame", "OneMoreQuestDungeonMapLayer", sc)
    f:SetAllPoints(sc)
    f:SetFrameLevel((sc:GetFrameLevel() or 1) + 50)
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 1)
    f.art = CreateFrame("Frame", nil, f)
    f.art:SetPoint("CENTER")
    f.tiles = makeTiles(f.art)
    f.top = CreateFrame("Frame", nil, f)
    f.top:SetPoint("TOPLEFT"); f.top:SetPoint("TOPRIGHT"); f.top:SetHeight(50)
    f.top:SetFrameLevel(f.art:GetFrameLevel() + 5)
    f.band = f.top:CreateTexture(nil, "BACKGROUND"); f.band:SetAllPoints(); f.band:SetColorTexture(0, 0, 0, 0.6)
    f.title = f.top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 10, -10)
    f.sub = f.top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.none = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.none:SetPoint("CENTER")
    f.img = f.art:CreateTexture(nil, "ARTWORK")
    f.img:SetAllPoints(f.art)
    f.img:Hide()
    f.credit = f.top:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.credit:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
    local function button(label, w, fn)
        local b = CreateFrame("Button", nil, f.top, "UIPanelButtonTemplate")
        b:SetSize(w, 22); b:SetText(label); b:SetScript("OnClick", fn)
        return b
    end
    f.normal = button("Normal map", 100, function() D.Off() end)
    -- bottom middle of the map: at the top right the world map's own buttons covered it (fix 864)
    f.normal:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
    f.prevb = button("<", 30, function() D.Step(-1) end)
    f.prevb:SetPoint("RIGHT", f.normal, "LEFT", -6, 0)
    f.nextb = button(">", 30, function() D.Step(1) end)
    f.nextb:SetPoint("LEFT", f.normal, "RIGHT", 6, 0)
    f:SetScript("OnSizeChanged", function() if f:IsShown() then D.Refresh() end end)
    f:Hide()
    over = f
    back = CreateFrame("Button", "OneMoreQuestDungeonMapBack", sc, "UIPanelButtonTemplate")
    back:SetSize(110, 22); back:SetText("Dungeon map")
    back:SetPoint("BOTTOM", sc, "BOTTOM", 0, 12)
    back:SetFrameLevel((sc:GetFrameLevel() or 1) + 50)
    back:SetScript("OnClick", function() D.Back() end)
    back:Hide()
    return f
end

-- fits the picture (classic art: its 1002 x 668 part) into the whole map area, as big as it goes without stretching
local function fit(f, pw, ph)
    pw, ph = pw or D.ART_W, ph or D.ART_H
    local w, h = f:GetWidth(), f:GetHeight()
    if not (num(w) and num(h) and w > 0 and h > 0) then w, h = D.ART_W, D.ART_H end
    local s = math.min(w / pw, h / ph)
    if s <= 0 then s = 1 end
    f.art:SetSize(pw * s, ph * s)
    return pw * s, ph * s
end

function D.Refresh()
    local wm = _G.WorldMapFrame
    if not (wm and wm.IsShown and wm:IsShown()) then return end
    local f = build()
    if not f then return end
    local d, iid, name = D.Inside()
    if d == nil or not D.On() then f:Hide(); back:Hide(); return end
    if D.off == iid then f:Hide(); back:Show(); return end
    back:Hide()
    f.img:Hide()
    f.credit:SetText("")
    if d and d.credit then
        placeTiles(f.tiles, f.art, D.ART_W, D.ART_H, nil)
        fit(f, d.w, d.h)
        f.img:SetTexture(D.IMG_PATH .. d[2])
        f.img:SetTexCoord(0, d.w / d.tw, 0, d.h / d.th)
        f.img:Show()
        f.none:SetText("")
        f.title:SetText(d[3])
        local sub = call(GetSubZoneText)
        f.sub:SetText((str(sub) and sub or "") .. (d.note and ((str(sub) and "  " or "") .. "|cff999999" .. d.note .. "|r") or ""))
        f.credit:SetText(D.Credit(d))
        f.prevb:Hide(); f.nextb:Hide()
        f:Show()
        return
    end
    if d == false then
        placeTiles(f.tiles, f.art, D.ART_W, D.ART_H, nil)
        f.title:SetText(str(name) and name or "Dungeon")
        f.sub:SetText("")
        f.none:SetText("No map for this dungeon")
        f.prevb:Hide(); f.nextb:Hide()
        f:Show()
        return
    end
    f.none:SetText("")
    local list, checked = D.Layers(iid)
    local i = D.cur[iid] or 1
    if i > #list then i = 1 end
    D.cur[iid] = i
    local w, h = fit(f)
    placeTiles(f.tiles, f.art, w, h, D.Tiles(d[2], list[i]))
    f.title:SetText(string.format("%s  |cffffffffLayer %d of %d|r", d[3], i, #list))
    local sub = call(GetSubZoneText)
    local txt = str(sub) and sub or ""
    if not checked then txt = (txt ~= "" and (txt .. "  ") or "") .. "|cff999999(layers not checked yet: /omq dmap all)|r" end
    f.sub:SetText(txt)
    if #list > 1 then f.prevb:Show(); f.nextb:Show() else f.prevb:Hide(); f.nextb:Hide() end
    f:Show()
end

function D.Step(dir)
    local d, iid = D.Inside()
    if not d or d.credit then return end
    local list = D.Layers(iid)
    D.cur[iid] = ((D.cur[iid] or 1) - 1 + dir) % #list + 1
    D.Refresh()
end

function D.Off() local _, iid = D.Inside(); D.off = iid; D.Refresh() end
function D.Back() D.off = nil; D.Refresh() end
function D.Layer() return over end

local hooked = false
function D.Attach()
    local wm = _G.WorldMapFrame
    if hooked or not (wm and wm.HookScript) then return hooked end
    if not container() then return false end
    hooked = true
    wm:HookScript("OnShow", function() D.Refresh() end)
    D.Refresh()
    return true
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("ZONE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_INDOORS")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, e, name)
    if e == "ADDON_LOADED" then
        if name == "Blizzard_WorldMap" then D.Attach() end
        return
    end
    if e == "ZONE_CHANGED_NEW_AREA" then
        local _, iid = D.Inside()
        if D.off ~= iid then D.off = nil end
    end
    D.Refresh()
end)
OMQ:On("READY", function() D.Attach() end)
