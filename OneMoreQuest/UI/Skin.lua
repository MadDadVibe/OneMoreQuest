-- One More Quest: the shared window look (decision 1017, MadDadVibe). The look of the Flip Report, Mob Drops and the
-- Dungeon Check in one place: a dark brown ground with a 2 px brown-gold edge, a lighter head strip, Morpheus for
-- titles and Friz Quadrata for the rest, dark boxes with a thin edge, flat buttons with a gold edge for the chosen one.
-- Windows that take the look call these helpers instead of drawing their own textures. Purely visual: nothing here
-- reads or changes what a window does.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local S = {}
OMQ.Skin = S

S.TITLE_FONT, S.BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
S.GOLD = { 1, 0.82, 0 }
S.SAND = { 0.91, 0.85, 0.69 }
S.DIM = { 0.73, 0.68, 0.59 }
S.FAINT = { 0.55, 0.52, 0.46 }
S.GREEN = { 0.25, 0.82, 0.25 }
S.RED = { 1, 0.42, 0.31 }
S.GROUND = { 0.059, 0.047, 0.035 }       -- the window
S.BOX = { 0.09, 0.067, 0.04 }            -- a box inside it
S.STRIP = { 0.165, 0.125, 0.078 }        -- the head strip
S.EDGE = { 0.54, 0.43, 0.17 }            -- the window's edge, a chosen button's edge
S.LINE = { 0.29, 0.23, 0.1 }             -- a box's edge
S.ROW = { 0.14, 0.1, 0.06 }              -- a highlighted row, a chosen tab
S.OFF = { 0.07, 0.055, 0.035 }           -- a button that is not chosen
S.CHOSEN = { 0.23, 0.165, 0.04 }         -- the chosen button
S.STRIP_H = 28

local function call(f, ...)
    if not f then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end

function S.Font(fs, size, file, flags)
    if fs and fs.SetFont then call(fs.SetFont, fs, file or S.BODY_FONT, size or 12, flags or "") end
    return fs
end

-- a font string: size, colour, font file (body font when nil), flags; left aligned, one line
function S.Text(parent, size, c, file, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    S.Font(fs, size, file, flags)
    if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
    if c and fs.SetTextColor then fs:SetTextColor(c[1], c[2], c[3]) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end
function S.Title(parent, size, c) return S.Text(parent, size or 15, c or S.GOLD, S.TITLE_FONT) end

function S.Tex(parent, layer, c, a, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    if c then t:SetColorTexture(c[1], c[2], c[3], a or 1) end
    return t
end

-- four edge lines inside a frame (w px); returns them so a caller can colour them again
function S.Edges(f, c, w, layer)
    c, w = c or S.LINE, w or 1
    local list = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local l = S.Tex(f, layer or "BORDER", c)
        l:SetPoint(p[1]); l:SetPoint(p[2])
        if i <= 2 then l:SetHeight(w) else l:SetWidth(w) end
        list[i] = l
    end
    return list
end
function S.EdgeColor(list, c, a)
    for _, l in ipairs(list or {}) do l:SetColorTexture(c[1], c[2], c[3], a or 1) end
end

-- the window look on a frame: ground and a 2 px edge
function S.Window(f, alpha)
    local bg = S.Tex(f, "BACKGROUND", S.GROUND, alpha or 0.97, -8)
    bg:SetAllPoints()
    local edges = S.Edges(f, S.EDGE, 2)
    f.omqSkin = { bg = bg, edges = edges }
    return bg, edges
end

-- Window rule (MadDadVibe 2026-12-26): the top edge of a window never moves. Hang the window by its top left
-- corner where it is now, so a new height only makes it longer at the bottom. Returns the corner (left, top).
function S.PinTop(f)
    local l = f.GetLeft and f:GetLeft()
    local t = f.GetTop and f:GetTop()
    if type(l) ~= "number" or type(t) ~= "number" then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    return l, t
end

-- the head strip at the top of a window (inside the edge)
function S.Strip(f, h)
    local t = S.Tex(f, "BACKGROUND", S.STRIP, 1, -7)
    t:SetPoint("TOPLEFT", 2, -2); t:SetPoint("TOPRIGHT", -2, -2); t:SetHeight((h or S.STRIP_H) - 2)
    return t
end

-- the box look on a frame: dark ground and a thin edge
function S.Panel(f, ground, edge, alpha)
    local bg = S.Tex(f, "BACKGROUND", ground or S.BOX, alpha or 1, -8)
    bg:SetAllPoints()
    local edges = S.Edges(f, edge or S.LINE, 1)
    return bg, edges
end
function S.Box(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.bg, b.edges = S.Panel(b)
    return b
end

-- a flat button: dark, thin edge, light letters; S.Paint makes it the chosen one (gold edge, gold letters).
-- The label is the button's font string, so b:SetText / b:GetText work as on the game's buttons.
function S.Button(parent, w, h, label, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 22, h or 18)
    b.bg = S.Tex(b, "BACKGROUND", S.OFF)
    b.bg:SetAllPoints()
    b.edges = S.Edges(b, S.LINE, 1)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08)
    b.label = S.Text(b, size or 12, S.GOLD)
    if b.label.SetJustifyH then b.label:SetJustifyH("CENTER") end
    b.label:SetPoint("CENTER", 0, 0)
    if b.SetFontString then call(b.SetFontString, b, b.label) end
    if label then b:SetText(label) end
    return b
end
function S.Paint(b, on, offText)
    if not b then return end
    b.bg:SetColorTexture((on and S.CHOSEN or S.OFF)[1], (on and S.CHOSEN or S.OFF)[2], (on and S.CHOSEN or S.OFF)[3], 1)
    S.EdgeColor(b.edges, on and S.EDGE or S.LINE)
    local c = on and S.GOLD or (offText or S.DIM)
    if b.label and b.label.SetTextColor then b.label:SetTextColor(c[1], c[2], c[3]) end
    b.omqOn = on and true or false
end

-- the red close button of the head strip
function S.Close(parent, onClick)
    local x = CreateFrame("Button", nil, parent)
    x:SetSize(22, 20)
    x.bg = S.Tex(x, "BACKGROUND", { 0.35, 0.08, 0.03 }); x.bg:SetAllPoints()
    x.hl = x:CreateTexture(nil, "HIGHLIGHT"); x.hl:SetAllPoints(); x.hl:SetColorTexture(1, 1, 1, 0.12)
    x.text = S.Text(x, 12, { 1, 0.81, 0.69 })
    if x.text.SetJustifyH then x.text:SetJustifyH("CENTER") end
    x.text:SetPoint("CENTER"); x.text:SetText("x")
    if onClick then x:SetScript("OnClick", onClick) end
    return x
end

-- a thin bar (background + fill) of width w; S.BarSet sets the share 0..1
function S.Bar(parent, w, h)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(w, h or 3)
    bar.bg = S.Tex(bar, "BACKGROUND", { 0.14, 0.106, 0.063 }); bar.bg:SetAllPoints()
    bar.fill = S.Tex(bar, "ARTWORK", { 0.72, 0.56, 0.18 })
    bar.fill:SetPoint("TOPLEFT"); bar.fill:SetPoint("BOTTOMLEFT")
    bar.w = w
    return bar
end
function S.BarSet(bar, share)
    share = math.max(0, math.min(1, tonumber(share) or 0))
    bar.share = share
    if share <= 0 then bar.fill:Hide(); return end
    bar.fill:Show()
    bar.fill:SetWidth(math.max(1, math.floor((bar.w or 1) * share + 0.5)))
end
