-- One More Quest: the bosses of the Dungeon Check (decision 1015, MadDadVibe 2026-12-26). Left a list of every boss of
-- the dungeon (bosses in their order, then the rares) with portrait, level and my kills; a click picks one. Right the
-- picked boss stays: its 3D model (drag to turn it), name, level, kills and its whole loot as rows: item icon (hover =
-- the game's item tooltip, Shift + click = link, the green / blue upgrade arrow), the name in its quality colour, the
-- slot and how often it dropped (Mob Drops: all corpses opened by me and the dads, "never" when not yet).
-- Decision 1016: name, level and kills in one line under the model, below it up to three tips for the boss (raids and
-- endgame dungeons, Data/BossTips.lua; the model gets smaller then); loot rows I can wear are tinted green, the ones I
-- cannot wear red; the slot column has its own place left of "Dropped".
-- Draws into the Dungeon Check (UI/Ready.lua) like the old boss icon row (UI/LootPreview.lua LP:Render) did: textures
-- and font strings on the window itself, buttons as its children. The picked boss is kept per dungeon for the session.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local BL = {}
OMQ.BossList = BL

BL.LIST_W = 300
BL.ROW_H = 34
BL.ROWS = 13                  -- rows that fit the list; more scroll with the mouse wheel
BL.MODEL_W = 270
BL.MODEL_H = 300
BL.MODEL_H_TIPS = 210         -- with tips under the name line
BL.SLOT_W = 150
BL.LOOT_ROW = 36
BL.ICON = 28
BL.HEAD = 32                  -- the heading line of a box
BL.sel = {}                   -- [dungeon key] = picked index into BL.Entries(key)
BL.off = {}                   -- [dungeon key] = first list row shown (scrolled)
BL.lootOff = {}               -- [dungeon key .. index] = first loot row shown

local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local GOLD = { 1, 0.82, 0 }
local SAND = { 0.91, 0.85, 0.69 }
local DIM = { 0.73, 0.68, 0.59 }
local GREY = { 0.55, 0.55, 0.55 }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function W() return OMQ.DungeonWin end
local function UI() return OMQ.DungeonWinUI end
local function LP() return OMQ.LootPreview end

----------------------------------------------------------------------
-- the data
----------------------------------------------------------------------
-- every boss of a dungeon, then its rares: { e = dungeon window entry, name, level = "Level 46", kills = n | nil, rare }
function BL.Entries(key)
    local out = {}
    local w = W()
    if not (w and w.Bosses and key) then return out end
    local bosses, rares = w.Bosses(key)
    local function add(e)
        local name = (e.npc and w.Name(e.npc)) or e.name or (e.rare and "Rare" or "Boss")
        local lvl = w.LevelText and w.LevelText(e)
        if lvl then lvl = lvl:gsub(" %(dungeon%)", ""):gsub(" %(raid%)", "") end
        local kills = OMQ.Tally and OMQ.Tally.BossKills and OMQ.Tally.BossKills(e.npc, name)
        out[#out + 1] = { e = e, name = name, level = lvl, kills = num(kills) and kills or nil, rare = e.rare or nil }
    end
    for _, e in ipairs(bosses) do add(e) end
    for _, e in ipairs(rares) do add(e) end
    return out
end

function BL.KillText(n, rare)
    if rare and not n then return "rare" end
    n = n or 0
    return n .. (n == 1 and " kill" or " kills")
end

function BL.Picked(key)
    local list = BL.Entries(key)
    local i = BL.sel[key] or 1
    if i > #list then i = 1 end
    return list[i], i, list
end

function BL.Select(key, i)
    BL.sel[key] = i
    local R = OMQ.Ready
    if R and R.Render then R:Render() end
end

-- the slot of an item as the game names it: "Head, Leather", "One-Hand, Axe", "Finger"; quest items and the like by type
function BL.SlotText(id)
    local GI = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, itemType, subType, equipLoc, _, classID, subclassID = call(GI, id)
    local slot = str(equipLoc) and _G[equipLoc]
    slot = str(slot) and slot or nil
    if not slot then return str(itemType) and itemType or "" end
    local plain = (classID == 4 and (subclassID == 0 or subclassID == 5)) or not str(subType)
    if plain or subType == slot then return slot end
    return slot .. ", " .. subType
end

-- how often the item dropped from this boss for me and the dads (Mob Drops), nil when Mob Drops is not there
function BL.Dropped(npc, id)
    local D = OMQ.MobDrops
    if not (D and D.All and num(npc)) then return nil end
    local a = call(D.All, npc)
    local it = a and a.items and a.items[id]
    return it and it.t or 0
end
function BL.DroppedText(n)
    if n == nil then return "-" end
    if n == 0 then return "never" end
    return n .. "x"
end

-- the tips for a boss (Data/BossTips.lua) by creature id, else by name; nil when it has none
function BL.Tips(e, name)
    local T = OMQ.BossTips
    if not (T and e) then return nil end
    local t = (num(e.npc) and e.npc > 0 and T[e.npc]) or (name and T[name]) or nil
    if type(t) ~= "table" or #t == 0 then return nil end
    return t
end

-- "up" / "no" = I can wear it, "cannot" = I can't, "other" = no gear (LP.ItemEntries)
function BL.Wear(it)
    if not it or it.loading then return nil end
    if it.state == "up" or it.state == "no" then return "yes" end
    if it.state == "cannot" then return "no" end
    return nil
end
local WEAR = { yes = { 0.25, 0.7, 0.25, 0.16 }, no = { 0.75, 0.18, 0.12, 0.18 } }
local WEAR_EDGE = { yes = { 0.35, 0.85, 0.35 }, no = { 0.9, 0.3, 0.2 } }
BL.WEAR = WEAR

-- the loot rows of a boss: item entries (LP.ItemEntries: upgrades first) and the ones still loading
function BL.Loot(e)
    if not (e and LP() and LP().ItemEntries and #e.items > 0) then return {}, 0 end
    local list, loading, pend = LP().ItemEntries(e.items)
    local out = LP().IconEntries(list, loading, pend)
    for _, it in ipairs(out) do
        it.slot = BL.SlotText(it.id)
        it.dropped = BL.Dropped(e.npc, it.id)
    end
    return out, loading or 0
end

----------------------------------------------------------------------
-- the drawing
----------------------------------------------------------------------
local ui                 -- built once, on the first window drawn into
BL._ui = function() return ui end

local function font(fs, file, size)
    if fs.SetFont then pcall(fs.SetFont, fs, file, size, "") end
    return fs
end
local function text(parent, size, c, file)
    local fs = font(parent:CreateFontString(nil, "OVERLAY", "GameFontNormal"), file or BODY_FONT, size)
    fs:SetJustifyH("LEFT")
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end
local function tex(parent, layer, sub, c, a)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    return t
end
-- a dark box with a thin edge, drawn as textures of the window (so its own text stays on top)
local function box(parent)
    local b = { bg = tex(parent, "BACKGROUND", 1, { 0.09, 0.067, 0.04 }), edges = {} }
    for i = 1, 4 do b.edges[i] = tex(parent, "BORDER", 0, { 0.29, 0.23, 0.1 }) end
    return b
end
function BL.PlaceBox(parent, b, x, y, w, h)
    b.bg:ClearAllPoints(); b.bg:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y); b.bg:SetSize(w, h); b.bg:Show()
    local e = b.edges
    e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y); e[1]:SetSize(w, 1)
    e[2]:ClearAllPoints(); e[2]:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -(y + h - 1)); e[2]:SetSize(w, 1)
    e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y); e[3]:SetSize(1, h)
    e[4]:ClearAllPoints(); e[4]:SetPoint("TOPLEFT", parent, "TOPLEFT", x + w - 1, -y); e[4]:SetSize(1, h)
    for _, t in ipairs(e) do t:Show() end
end
BL.Box = box
BL.Text = text
BL.Tex = tex

local function scroll(key, delta)
    local list = BL.Entries(key)
    local maxOff = math.max(0, #list + ((#list > 0 and list[#list].rare) and 1 or 0) - BL.ROWS)
    BL.off[key] = math.max(0, math.min(maxOff, (BL.off[key] or 0) - delta))
    local R = OMQ.Ready
    if R and R.Render then R:Render() end
end

local function makeRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(BL.LIST_W - 2, BL.ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(0.165, 0.125, 0.078, 1)
    r.edge = r:CreateTexture(nil, "BORDER")
    r.edge:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.edge:SetSize(3, BL.ROW_H)
    r.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.name = text(r, 12, SAND); r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 52, -4); r.name:SetWidth(170)
    r.lvl = text(r, 10, DIM); r.lvl:SetPoint("TOPLEFT", r, "TOPLEFT", 52, -19); r.lvl:SetWidth(170)
    r.kills = text(r, 11, GOLD); r.kills:SetPoint("TOPRIGHT", r, "TOPRIGHT", -12, -11); r.kills:SetJustifyH("RIGHT"); r.kills:SetWidth(64)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(self, d) if self.omqKey then scroll(self.omqKey, d) end end)
    r:SetScript("OnClick", function(self) if self.omqKey then BL.Select(self.omqKey, self.omqIdx) end end)
    return r
end

local function makeIconFor(row)
    local U = UI()
    if not (U and U.MakeBossIcon) then return nil end
    local ic = U.MakeBossIcon(row, BL.ICON, row)
    ic:SetPoint("LEFT", row, "LEFT", 14, 0)
    ic:SetScript("OnEnter", nil)                  -- no loot strip on hover: the loot stands on the right
    ic:EnableMouse(false)                         -- the click goes to the row
    return ic
end

local function makeLootRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(BL.LOOT_ROW)
    r.line = r:CreateTexture(nil, "BORDER")
    r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0); r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0); r.line:SetHeight(1)
    r.line:SetColorTexture(0.14, 0.106, 0.063, 1)
    r.tint = r:CreateTexture(nil, "BACKGROUND")
    r.tint:SetAllPoints()
    r.mark = r:CreateTexture(nil, "BORDER")
    r.mark:SetPoint("TOPLEFT", r, "TOPLEFT", -6, -3); r.mark:SetSize(3, BL.LOOT_ROW - 6)
    r.icon = LP().MakeRewardIcon(r)
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.name = text(r, 13, SAND); r.name:SetPoint("LEFT", r, "LEFT", 40, 0); r.name:SetWidth(250)
    r.slot = text(r, 11, DIM); r.slot:SetPoint("LEFT", r, "LEFT", 296, 0); r.slot:SetWidth(BL.SLOT_W)
    r.drop = text(r, 11, SAND); r.drop:SetPoint("RIGHT", r, "RIGHT", 0, 0); r.drop:SetJustifyH("RIGHT"); r.drop:SetWidth(60)
    -- the whole row acts as the item: tooltip, Shift + click
    r:SetScript("OnEnter", function(self) local f = self.icon:GetScript("OnEnter"); if f then f(self.icon) end end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r:SetScript("OnClick", function(self) local f = self.icon:GetScript("OnClick"); if f then f(self.icon) end end)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(self, d) BL.ScrollLoot(d) end)
    return r
end

-- the 3D model: turns while the left mouse button is held on it
local function makeModel(parent)
    local m = CreateFrame("PlayerModel", nil, parent)
    m:SetSize(BL.MODEL_W - 2, BL.MODEL_H - 2)
    m.omqFacing = 0
    m:EnableMouse(true)
    m:SetScript("OnMouseDown", function(self) self.omqDrag = (GetCursorPosition and (GetCursorPosition())) or 0 end)
    m:SetScript("OnMouseUp", function(self) self.omqDrag = nil end)
    m:SetScript("OnUpdate", function(self)
        local from = rawget(self, "omqDrag")
        if not from or not GetCursorPosition then return end
        local x = GetCursorPosition()
        if type(x) ~= "number" then return end
        self.omqFacing = (self.omqFacing or 0) + (x - from) * 0.02
        self.omqDrag = x
        call(self.SetFacing, self, self.omqFacing)
    end)
    return m
end

local function build(parent)
    ui = { parent = parent, rows = {}, icons = {}, loot = {} }
    ui.listBox, ui.detailBox = box(parent), box(parent)
    ui.listHead = text(parent, 14, SAND, TITLE_FONT); ui.listHead:SetText("Bosses")
    ui.rareHead = text(parent, 12, DIM, TITLE_FONT); ui.rareHead:SetText("Rares")
    ui.rareLine = tex(parent, "BORDER", 1, { 0.14, 0.106, 0.063 })
    ui.modelBg = tex(parent, "BACKGROUND", 2, { 0.07, 0.05, 0.03 })
    ui.model = makeModel(parent)
    ui.unknown = parent:CreateTexture(nil, "ARTWORK")
    ui.unknown:SetSize(64, 64)
    ui.unknown:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    ui.modelNote = text(parent, 10, GREY); ui.modelNote:SetJustifyH("CENTER")
    ui.bossName = text(parent, 17, GOLD, TITLE_FONT)
    if ui.bossName.SetWordWrap then ui.bossName:SetWordWrap(true) end
    ui.bossLine = text(parent, 12, DIM)
    ui.tips = {}
    for i = 1, 3 do
        local t = text(parent, 11, SAND)
        if t.SetWordWrap then t:SetWordWrap(true) end
        ui.tips[i] = t
    end
    ui.legend = text(parent, 10, DIM)
    ui.lootHead = text(parent, 10, DIM)
    ui.slotHead = text(parent, 10, DIM); ui.slotHead:SetText("Slot")
    ui.dropHead = text(parent, 10, DIM); ui.dropHead:SetText("Dropped"); ui.dropHead:SetJustifyH("RIGHT")
    ui.headLine = tex(parent, "BORDER", 1, { 0.14, 0.106, 0.063 })
    ui.none = text(parent, 12, GREY)
    ui.more = text(parent, 10, DIM); ui.more:SetJustifyH("RIGHT")
end

function BL:Hide()
    if not ui then return end
    for _, b in ipairs({ ui.listBox, ui.detailBox }) do b.bg:Hide(); for _, t in ipairs(b.edges) do t:Hide() end end
    for _, k in ipairs({ "listHead", "rareHead", "rareLine", "modelBg", "model", "unknown", "modelNote", "bossName",
                         "bossLine", "lootHead", "slotHead", "dropHead", "headLine", "none", "more", "legend" }) do ui[k]:Hide() end
    for _, t in ipairs(ui.tips) do t:Hide() end
    for _, r in ipairs(ui.rows) do r:Hide() end
    for _, r in ipairs(ui.loot) do r:Hide() end
end

function BL.ScrollLoot(delta)
    local s = ui and ui.state
    if not s then return end
    local k = s.key .. ":" .. s.idx
    BL.lootOff[k] = math.max(0, math.min(s.maxLoot, (BL.lootOff[k] or 0) - delta))
    local R = OMQ.Ready
    if R and R.Render then R:Render() end
end

local function placeText(fs, parent, x, y, w)
    fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    if w then fs:SetWidth(w) end
    fs:Show()
end

-- draws both boxes into the window at (x, -y), the whole width given; returns the height used
function BL:Render(parent, key, x, y, width)
    if not ui then build(parent) end
    local list = BL.Entries(key)
    local picked, idx = BL.Picked(key)
    local height = BL.HEAD + BL.ROWS * BL.ROW_H + 10
    -- the list
    BL.PlaceBox(parent, ui.listBox, x, y, BL.LIST_W, height)
    placeText(ui.listHead, parent, x + 14, y + 10)
    local off = BL.off[key] or 0
    local lines = {}                                  -- the drawn lines: entries and the "Rares" heading
    for i, it in ipairs(list) do
        if it.rare and (i == 1 or not list[i - 1].rare) then lines[#lines + 1] = { head = true } end
        lines[#lines + 1] = { it = it, i = i }
    end
    if off > math.max(0, #lines - BL.ROWS) then off = math.max(0, #lines - BL.ROWS); BL.off[key] = off end
    ui.rareHead:Hide(); ui.rareLine:Hide()
    local n = 0
    for li = off + 1, math.min(#lines, off + BL.ROWS) do
        local line = lines[li]
        local ry = y + BL.HEAD + (li - off - 1) * BL.ROW_H
        if line.head then
            placeText(ui.rareHead, parent, x + 14, ry + 12)
            ui.rareLine:ClearAllPoints(); ui.rareLine:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 1, -(ry + 4))
            ui.rareLine:SetSize(BL.LIST_W - 2, 1); ui.rareLine:Show()
        else
            n = n + 1
            local r = ui.rows[n]
            if not r then
                r = makeRow(parent)
                ui.rows[n] = r
                ui.icons[n] = makeIconFor(r)
            end
            local it, on = line.it, line.i == idx
            r.omqKey, r.omqIdx, r.omqEntry = key, line.i, it
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 1, -ry)
            if on then r.bg:Show(); r.edge:Show() else r.bg:Hide(); r.edge:Hide() end
            r.name:SetText(it.name)
            local c = on and GOLD or (it.rare and DIM or SAND)
            r.name:SetTextColor(c[1], c[2], c[3])
            r.lvl:SetText(it.level or "")
            r.kills:SetText(it.rare and not it.kills and "" or BL.KillText(it.kills, it.rare))
            if ui.icons[n] then UI().SetIcon(ui.icons[n], it.e, false) end
            r:Show()
        end
    end
    for i = n + 1, #ui.rows do ui.rows[i]:Hide() end
    -- the picked boss
    local dx, dw = x + BL.LIST_W + 10, width - BL.LIST_W - 10
    BL.PlaceBox(parent, ui.detailBox, dx, y, dw, height)
    local mx, my = dx + 14, y + 12
    local tips = picked and BL.Tips(picked.e, picked.name)
    local MH = tips and BL.MODEL_H_TIPS or BL.MODEL_H
    ui.modelBg:ClearAllPoints(); ui.modelBg:SetPoint("TOPLEFT", parent, "TOPLEFT", mx, -my)
    ui.modelBg:SetSize(BL.MODEL_W, MH); ui.modelBg:Show()
    ui.model:SetSize(BL.MODEL_W - 2, MH - 2)
    ui.model:ClearAllPoints(); ui.model:SetPoint("TOPLEFT", parent, "TOPLEFT", mx + 1, -(my + 1))
    ui.state = nil
    if not picked then
        for _, k in ipairs({ "model", "unknown", "modelNote", "bossName", "bossLine", "lootHead", "slotHead", "dropHead",
                             "headLine", "more", "legend" }) do ui[k]:Hide() end
        for _, t in ipairs(ui.tips) do t:Hide() end
        for _, r in ipairs(ui.loot) do r:Hide() end
        placeText(ui.none, parent, dx + 14, y + 14, dw - 28)
        BL._shown = nil
        ui.none:SetText("No boss list for this " .. ((OMQ.Ready and OMQ.Ready.Kind and OMQ.Ready.Kind(key)) or "dungeon") .. " yet")
        return height
    end
    ui.none:Hide()
    local e = picked.e
    local D = OMQ.DungeonWinData or {}
    local disp = e.npc and D.display and D.display[e.npc]
    if e.npc then
        ui.unknown:Hide()
        ui.model:Show()
        if ui.modelNpc ~= e.npc then
            ui.modelNpc = e.npc
            call(ui.model.ClearModel, ui.model)
            if disp then call(ui.model.SetDisplayInfo, ui.model, disp) else call(ui.model.SetCreature, ui.model, e.npc) end
            ui.model.omqFacing = 0
            call(ui.model.SetFacing, ui.model, 0)
        end
        ui.modelNote:SetText("drag to turn")
    else
        ui.model:Hide()
        ui.modelNpc = nil
        ui.unknown:ClearAllPoints(); ui.unknown:SetPoint("CENTER", ui.modelBg, "CENTER", 0, 0); ui.unknown:Show()
        ui.modelNote:SetText("not seen in the game yet")
    end
    placeText(ui.modelNote, parent, mx, my + 6, BL.MODEL_W)
    -- name, level and kills in one line (decision 1016)
    placeText(ui.bossName, parent, mx, my + MH + 10, BL.MODEL_W)
    local bits = {}
    if picked.level then bits[#bits + 1] = (picked.level:gsub("^Level ", "Lvl ")) end
    bits[#bits + 1] = BL.KillText(picked.kills, picked.rare)
    ui.bossLine:SetText(table.concat(bits, "  ·  "))
    ui.bossLine:Hide()
    ui.bossName:SetText(picked.name .. "  |cffbaad96" .. table.concat(bits, "  ·  ") .. "|r")
    -- the tips
    local prev = ui.bossName
    for i, t in ipairs(ui.tips) do
        local line = tips and tips[i]
        if line then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -10 or -6)
            t:SetWidth(BL.MODEL_W)
            t:SetText("|cffffd100•|r " .. line)
            t:Show()
            prev = t
        else
            t:Hide()
        end
    end
    -- the loot
    local lx = mx + BL.MODEL_W + 16
    local lw = dx + dw - 14 - lx
    local loot, loading = BL.Loot(e)
    if LP() then LP().loading = (LP().loading or 0) + loading end
    placeText(ui.lootHead, parent, lx, my + 2, 200)
    ui.lootHead:SetText(#loot > 0 and ("Loot (" .. #loot .. ")") or "Loot")
    local slotX = lw - 70 - 10 - BL.SLOT_W
    placeText(ui.slotHead, parent, lx + slotX, my + 2, BL.SLOT_W)
    placeText(ui.legend, parent, lx + 90, my + 2, slotX - 100)
    ui.legend:SetText("|cff6fd36fgreen|r = you can wear it   |cffe06050red|r = you can't")
    ui.dropHead:ClearAllPoints(); ui.dropHead:SetPoint("TOPLEFT", parent, "TOPLEFT", lx + lw - 70, -(my + 2)); ui.dropHead:SetWidth(70); ui.dropHead:Show()
    ui.headLine:ClearAllPoints(); ui.headLine:SetPoint("TOPLEFT", parent, "TOPLEFT", lx, -(my + 18)); ui.headLine:SetSize(lw, 1); ui.headLine:Show()
    local fit = math.max(1, math.floor((height - 12 - 20 - 20) / BL.LOOT_ROW))
    local lk = key .. ":" .. idx
    local maxLoot = math.max(0, #loot - fit)
    local loff = math.min(BL.lootOff[lk] or 0, maxLoot)
    BL.lootOff[lk] = loff
    ui.state = { key = key, idx = idx, maxLoot = maxLoot, loot = loot, fit = fit }
    local shown = 0
    for i = loff + 1, math.min(#loot, loff + fit) do
        shown = shown + 1
        local r = ui.loot[shown]
        if not r then r = makeLootRow(parent); ui.loot[shown] = r end
        local it = loot[i]
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", parent, "TOPLEFT", lx, -(my + 20 + (shown - 1) * BL.LOOT_ROW))
        r:SetWidth(lw)
        r.name:SetWidth(slotX - 46)
        r.slot:ClearAllPoints(); r.slot:SetPoint("LEFT", r, "LEFT", slotX, 0)
        local wear = BL.Wear(it)
        if wear then
            local c, ec = WEAR[wear], WEAR_EDGE[wear]
            r.tint:SetColorTexture(c[1], c[2], c[3], c[4]); r.tint:Show()
            r.mark:SetColorTexture(ec[1], ec[2], ec[3], 1); r.mark:Show()
        else
            r.tint:Hide(); r.mark:Hide()
        end
        r.omqWear = wear
        LP().SetRewardIcon(r.icon, it)
        if it.loading then
            r.name:SetText("..."); r.name:SetTextColor(GREY[1], GREY[2], GREY[3])
        else
            r.name:SetText(it.name or "?")
            local cr, cg, cb = LP().QualityColor(it.quality or 1)
            r.name:SetTextColor(cr, cg, cb)
        end
        r.slot:SetText(it.slot or "")
        local sc = wear == "no" and WEAR_EDGE.no or DIM
        r.slot:SetTextColor(sc[1], sc[2], sc[3])
        r.drop:SetText(BL.DroppedText(it.dropped))
        local dc = (it.dropped and it.dropped > 0) and SAND or GREY
        r.drop:SetTextColor(dc[1], dc[2], dc[3])
        r:Show()
    end
    for i = shown + 1, #ui.loot do ui.loot[i]:Hide() end
    if #loot == 0 then
        ui.legend:Hide()
        placeText(ui.none, parent, lx, my + 30, lw)
        ui.none:SetText(e.unknown and "Loot not known yet" or "No known loot")
    end
    BL._shown = { npc = e.npc, name = picked.name, n = #loot, loading = loading, level = picked.level,
                  note = #loot == 0 and ui.none:GetText() or nil, kills = picked.kills, tips = tips and #tips or 0 }
    if maxLoot > 0 then
        placeText(ui.more, parent, lx, my + 20 + fit * BL.LOOT_ROW + 4, lw)
        ui.more:SetText(string.format("%d-%d of %d", loff + 1, loff + shown, #loot))
    else
        ui.more:Hide()
    end
    return height
end
