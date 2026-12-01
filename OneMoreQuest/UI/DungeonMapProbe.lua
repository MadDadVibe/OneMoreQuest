-- One More Quest: dungeon map probe (decision 830, step 1 of the dungeon map)
-- WoW Forever shows no dungeon map: M inside a dungeon shows the continent, and addons get no position there.
-- The client still holds the old dungeon map art (unused). Before the real dungeon map is built this probe finds out
-- what this client really has, and works in a city too:
--   * uiMaps: every C_Map id up to D.MAX_ID, the maps of the dungeon type (and orphans) with their floors (map group),
--     art layers and tile count. If they exist, the game's own world map could show them.
--   * art by file path: Interface\WorldMap\<Folder>\<Folder><floor>_<1..12> (4 x 3 tiles of 256, 1024 x 768) for
--     every classic dungeon and raid, floor 0 = without the floor number. A tile counts as found when the texture
--     gets a file id (or SetTexture says yes).
--   * here: instance, instance id, best map, sub zone (the floor of the real map will be picked by the sub zone).
-- /omq dmap probe        the report (also in OMQDB.dmapProbe, readable from the WTF folder)
-- /omq dmap show <name|instance id|uiMap id> [floor]   one dungeon in a test window (floor buttons)
-- /omq dmap world <uiMap id>   the game's world map on that map (only out of combat)
-- No image is shipped with the addon: only art that is in the game client is shown.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local D = {}
OMQ.DungeonMap = D

D.MAX_ID = 3000
D.TYPE_DUNGEON, D.TYPE_ORPHAN = 4, 6
D.TILE, D.COLS, D.ROWS = 256, 4, 3
D.FLOORS = 8

-- instance id, art folder in the game files, name for the report (folder names are the game's file paths),
-- the map layers that really exist (checked by eye by MadDadVibe in /omq dmap all, decision 833)
D.DUNGEONS = {
    { 389, "Ragefire", "Ragefire Chasm", { 1 } }, { 43, "WailingCaverns", "Wailing Caverns", { 1 } },
    { 36, "TheDeadmines", "The Deadmines", { 1, 2 } }, { 33, "ShadowfangKeep", "Shadowfang Keep", { 1, 2, 3, 4, 5, 6, 7 } },
    { 48, "BlackfathomDeeps", "Blackfathom Deeps", { 1, 2, 3 } }, { 34, "TheStockade", "The Stockade", { 1 } },
    { 90, "Gnomeregan", "Gnomeregan", { 1, 2, 3, 4 } }, { 47, "RazorfenKraul", "Razorfen Kraul", { 1 } },
    { 189, "ScarletMonastery", "Scarlet Monastery", { 1, 2, 3, 4 } }, { 129, "RazorfenDowns", "Razorfen Downs", { 1 } },
    { 70, "Uldaman", "Uldaman", { 1, 2 } }, { 209, "ZulFarrak", "Zul'Farrak", { 0 } }, { 349, "Maraudon", "Maraudon", { 1, 2 } },
    { 109, "TheTempleofAtalhakkar", "Sunken Temple", { 1 } }, { 230, "BlackrockDepths", "Blackrock Depths", { 1, 2 } },
    { 229, "BlackrockSpire", "Blackrock Spire", { 1, 2, 3, 4, 5, 6, 7 } }, { 429, "Diremaul", "Dire Maul", { 0, 1, 2, 3, 4, 5, 6 } },
    { 329, "Stratholme", "Stratholme", { 1, 2 } }, { 289, "Scholomance", "Scholomance", { 1, 2, 3, 4 } },
    { 409, "MoltenCore", "Molten Core", { 1 } }, { 249, "OnyxiasLair", "Onyxia's Lair", { 1 } },
    { 469, "BlackwingLair", "Blackwing Lair", { 1, 2, 3, 4 } }, { 309, "ZulGurub", "Zul'Gurub", { 0 } },
    { 509, "RuinsofAhnQiraj", "Ruins of Ahn'Qiraj", { 0 } }, { 531, "AhnQiraj", "Temple of Ahn'Qiraj", { 1, 2, 3 } },
    { 533, "Naxxramas", "Naxxramas", { 1, 2, 3, 4, 5, 6 } },
}

-- pictures for new Forever dungeons the client has no art for (decision 834): taken from Forever Dungeon Atlas by
-- Trapdoor with the author's consent (MadDadVibe asked him); the pictures come from Icy Veins and Warcraft Tavern and
-- are credited on the map. w/h = picture inside the texture, tw/th = texture size (power of two).
D.IMG_PATH = "Interface\\AddOns\\OneMoreQuest\\Media\\DungeonMaps\\"
D.IMAGES = {
    { 2959, "CityOfDalaran", "City of Dalaran", w = 800, h = 416, tw = 1024, th = 512, credit = "Icy Veins",
      note = "Left: the sewers. Right: the city." },
    { 2970, "TheDrownedCity", "The Drowned City", w = 910, h = 512, tw = 1024, th = 512, credit = "Warcraft Tavern",
      note = "Overhead view (no boss labels)." },
    { 2998, "ExcavationSiteWetlands", "Excavation Site: Wetlands", w = 572, h = 360, tw = 1024, th = 512, credit = "Icy Veins" },
    { 2999, "RuinsOfLordaeron", "Ruins of Lordaeron", w = 689, h = 678, tw = 1024, th = 1024, credit = "Icy Veins" },
    { 3065, "HallOfThanes", "The Hall of Thanes", w = 445, h = 506, tw = 512, th = 512, credit = "Icy Veins" },
}

function D.Image(inst)
    for _, m in ipairs(D.IMAGES) do if m[1] == inst then return m end end
end

function D.Credit(m) return "Map: " .. m.credit .. " (from Forever Dungeon Atlas)" end

local function call(f, ...)
    if not f then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end
local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function num(v) return type(v) == "number" and plain(v) and v == v end
local function str(v) return type(v) == "string" and plain(v) and v ~= "" end
local function txt(v) if v == nil then return "nil" end if not plain(v) then return "secret" end return tostring(v) end

function D.Path(folder, floor, tile)
    if floor == 0 then return "Interface\\WorldMap\\" .. folder .. "\\" .. folder .. tile end
    return "Interface\\WorldMap\\" .. folder .. "\\" .. folder .. floor .. "_" .. tile
end

-- the dungeon of a name (part of the folder or the name, any case), an instance id or nil
function D.Find(spec)
    local n = tonumber(spec)
    for _, d in ipairs(D.DUNGEONS) do if n and d[1] == n then return d end end
    if n or not str(spec) then return nil end
    local s = spec:lower():gsub("[%s'%-]", "")
    for _, d in ipairs(D.DUNGEONS) do
        if d[2]:lower():find(s, 1, true) or d[3]:lower():gsub("[%s'%-]", ""):find(s, 1, true) then return d end
    end
end

-- one hidden texture tells if a file is in the client: its file id, or what SetTexture answered
local tester
function D.Tester()
    if tester then return tester end
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    tester = f:CreateTexture()
    return tester
end
function D.FileOf(path)
    local t = D.Tester()
    call(t.SetTexture, t, nil)
    local ok = call(t.SetTexture, t, path)
    local id = call(t.GetTextureFileID, t)
    if num(id) and id > 0 then return id end
    if ok == true then return -1 end     -- SetTexture said yes, file id unknown
    return nil
end

-- the floors of one art folder: { {floor, tiles found} }; floor 0 = the names without floor number
function D.Floors(folder)
    local out = {}
    for floor = 0, D.FLOORS do
        local n = 0
        for tile = 1, D.COLS * D.ROWS do if D.FileOf(D.Path(folder, floor, tile)) then n = n + 1 end end
        if n > 0 then out[#out + 1] = { floor, n } end
    end
    return out
end

-- the uiMaps of the dungeon type (and orphans): { {id, name, type, parent, group, floors, layers, tiles} }
function D.ScanMaps(maxId)
    local maps, types, total = {}, {}, 0
    local M = C_Map
    if not (M and M.GetMapInfo) then return maps, types, total end
    for id = 1, maxId or D.MAX_ID do
        local info = call(M.GetMapInfo, id)
        if type(info) == "table" and num(info.mapType) then
            total = total + 1
            types[info.mapType] = (types[info.mapType] or 0) + 1
            if info.mapType == D.TYPE_DUNGEON or info.mapType == D.TYPE_ORPHAN then
                local g = call(M.GetMapGroupID, id)
                local members = num(g) and call(M.GetMapGroupMembersInfo, g)
                local layers = call(M.GetMapArtLayers, id)
                local tex = call(M.GetMapArtLayerTextures, id, 1)
                maps[#maps + 1] = { id = id, name = str(info.name) and info.name or "?", type = info.mapType,
                    parent = num(info.parentMapID) and info.parentMapID or 0, group = num(g) and g or 0,
                    floors = type(members) == "table" and #members or 0,
                    layers = type(layers) == "table" and #layers or 0, tiles = type(tex) == "table" and #tex or 0 }
            end
        end
    end
    return maps, types, total
end

function D.Here()
    local inInst, kind = call(IsInInstance)
    local name, itype, _, _, _, _, _, iid = call(GetInstanceInfo)
    local best = C_Map and call(C_Map.GetBestMapForUnit, "player")
    local pos = num(best) and C_Map and call(C_Map.GetPlayerMapPosition, best, "player")
    local x, y
    if pos then x, y = call(pos.GetXY, pos) end
    return { inst = inInst and true or false, kind = txt(kind or itype), name = txt(name), id = num(iid) and iid or 0,
        map = num(best) and best or 0, sub = txt(call(GetSubZoneText)), zone = txt(call(GetMinimapZoneText)),
        pos = (num(x) and num(y)) and string.format("%.3f %.3f", x, y) or "none" }
end

function D.Probe()
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    local maps, types, total = D.ScanMaps()
    local tl = {}
    for t, n in pairs(types) do tl[#tl + 1] = "type " .. t .. ": " .. n end
    table.sort(tl)
    add(string.format("uiMaps 1-%d: %d in all (%s)", D.MAX_ID, total, table.concat(tl, ", ")))
    local withArt = 0
    for _, m in ipairs(maps) do if m.tiles > 0 then withArt = withArt + 1 end end
    add(string.format("dungeon/orphan maps: %d, with art tiles: %d", #maps, withArt))
    for i, m in ipairs(maps) do
        if i > 25 then add("  ... " .. (#maps - 25) .. " more (all in OMQDB.dmapProbe)"); break end
        add(string.format("  %d %s (type %d, parent %d, floors %d, tiles %d)", m.id, m.name, m.type, m.parent, m.floors, m.tiles))
    end
    local paths, found = {}, 0
    for _, d in ipairs(D.DUNGEONS) do
        local fl = D.Floors(d[2])
        paths[#paths + 1] = { inst = d[1], folder = d[2], floors = fl }
        if #fl > 0 then found = found + 1 end
    end
    add(string.format("art by file path: %d of %d classic dungeons/raids", found, #D.DUNGEONS))
    for _, p in ipairs(paths) do
        local f = {}
        for _, x in ipairs(p.floors) do f[#f + 1] = x[1] .. ":" .. x[2] end
        add(string.format("  %d %s: %s", p.inst, p.folder, #f > 0 and ("floor:tiles " .. table.concat(f, " ")) or "nothing"))
    end
    local h = D.Here()
    add(string.format("here: instance %s (%s) '%s' id %d, best map %d, sub zone '%s', zone '%s', position %s",
        tostring(h.inst), h.kind, h.name, h.id, h.map, h.sub, h.zone, h.pos))
    if OMQDB then OMQDB.dmapProbe = { v = OMQ.version, t = time(), maps = maps, types = types, total = total, paths = paths, here = h, lines = lines } end
    return lines
end

----------------------------------------------------------------------
-- Test window: the tiles of one dungeon floor (art folder) or one uiMap (art layer 1)
local win
local function window()
    if win then return win end
    local f = CreateFrame("Frame", "OneMoreQuestDungeonMapProbe", UIParent)
    f:SetSize(D.TILE * D.COLS + 16, D.TILE * D.ROWS + 48)
    f:SetScale(0.8)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.9)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 10, -10)
    f.canvas = CreateFrame("Frame", nil, f)
    f.canvas:SetPoint("TOPLEFT", 8, -40)
    f.canvas:SetSize(D.TILE * D.COLS, D.TILE * D.ROWS)
    f.tiles = {}
    local function button(label, x, fn)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(label == "Close" and 70 or 30, 22); b:SetPoint("TOPRIGHT", x, -8); b:SetText(label)
        b:SetScript("OnClick", fn)
        return b
    end
    button("Close", -8, function() f:Hide() end)
    f.next = button(">", -84, function() D.Step(1) end)
    f.prev = button("<", -118, function() D.Step(-1) end)
    win = f
    return f
end

local function tile(f, i)
    local t = f.tiles[i]
    if not t then t = f.canvas:CreateTexture(nil, "ARTWORK"); f.tiles[i] = t end
    return t
end

-- lays out cols x rows tiles of size w x h; files[i] = path or file id
local function paint(f, files, cols, rows, w, h)
    local scale = math.min(D.TILE * D.COLS / (cols * w), D.TILE * D.ROWS / (rows * h))
    local n = 0
    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            n = n + 1
            local t = tile(f, n)
            t:ClearAllPoints()
            t:SetSize(w * scale, h * scale)
            t:SetPoint("TOPLEFT", f.canvas, "TOPLEFT", c * w * scale, -r * h * scale)
            call(t.SetTexture, t, files[n])
            t:Show()
        end
    end
    for i = n + 1, #f.tiles do f.tiles[i]:Hide() end
    return n
end

D.view = nil   -- { folder = d, floors = list, idx } or { map = id, group = { ids }, idx }

function D.ShowFolder(d, floor)
    local fl = D.Floors(d[2])
    local f = window()
    local idx = 1
    for i, x in ipairs(fl) do if x[1] == floor then idx = i end end
    D.view = { folder = d, floors = fl, idx = idx }
    if #fl == 0 then
        paint(f, {}, D.COLS, D.ROWS, D.TILE, D.TILE)
        f.title:SetText(d[3] .. ": no art in the client (" .. d[2] .. ")")
    else
        local fnum = fl[idx][1]
        local files = {}
        for i = 1, D.COLS * D.ROWS do files[i] = D.Path(d[2], fnum, i) end
        paint(f, files, D.COLS, D.ROWS, D.TILE, D.TILE)
        f.title:SetText(string.format("%s, floor %d (%d of %d)", d[3], fnum, idx, #fl))
    end
    f:Show()
    return D.view
end

function D.ShowMap(id)
    local M = C_Map
    local f = window()
    local g = M and call(M.GetMapGroupID, id)
    local members = num(g) and M and call(M.GetMapGroupMembersInfo, g)
    local ids = {}
    if type(members) == "table" then for _, m in ipairs(members) do if num(m.mapID) then ids[#ids + 1] = m.mapID end end end
    if #ids == 0 then ids = { id } end
    local idx = 1
    for i, x in ipairs(ids) do if x == id then idx = i end end
    D.view = { map = id, group = ids, idx = idx }
    local info = M and call(M.GetMapInfo, id)
    local name = type(info) == "table" and str(info.name) and info.name or "?"
    local layers = M and call(M.GetMapArtLayers, id)
    local L = type(layers) == "table" and layers[1]
    local files = M and call(M.GetMapArtLayerTextures, id, 1)
    if not (L and num(L.layerWidth) and num(L.tileWidth) and L.tileWidth > 0 and type(files) == "table" and #files > 0) then
        paint(f, {}, D.COLS, D.ROWS, D.TILE, D.TILE)
        f.title:SetText(string.format("uiMap %d %s: no art layer", id, name))
    else
        local cols = math.ceil(L.layerWidth / L.tileWidth)
        local rows = math.ceil(L.layerHeight / L.tileHeight)
        paint(f, files, cols, rows, L.tileWidth, L.tileHeight)
        f.title:SetText(string.format("uiMap %d %s (%d x %d tiles, floor %d of %d)", id, name, cols, rows, idx, #ids))
    end
    f:Show()
    return D.view
end

function D.Step(dir)
    local v = D.view
    if not v then return end
    if v.folder then
        local fl = v.floors
        if #fl < 2 then return end
        local i = (v.idx - 1 + dir) % #fl + 1
        D.ShowFolder(v.folder, fl[i][1])
    else
        local ids = v.group
        if #ids < 2 then return end
        D.ShowMap(ids[(v.idx - 1 + dir) % #ids + 1])
    end
end

function D.Show(spec, floor)
    local d = D.Find(spec)
    if d then return D.ShowFolder(d, tonumber(floor) or 1) end
    local id = tonumber(spec)
    if id then return D.ShowMap(id) end
    OMQ:Print("dungeon map: unknown dungeon '" .. tostring(spec) .. "' (name, instance id or uiMap id)")
end

function D.World(id)
    if InCombatLockdown and InCombatLockdown() then OMQ:Print("dungeon map: not in combat"); return false end
    local W = _G.WorldMapFrame
    if not (W and id) then return false end
    if not W:IsShown() then call(ToggleWorldMap) end
    local ok = pcall(W.SetMapID, W, id)
    OMQ:Print("dungeon map: world map on uiMap " .. id .. (ok and "" or " failed"))
    return ok
end

OMQ:RegisterCommand("dmap", function(arg)
    arg = arg or ""
    local cmd, rest = arg:match("^(%S*)%s*(.-)$")
    if cmd == "probe" then
        OMQ:Print("dungeon map probe (" .. OMQ.version .. ")")
        for _, l in ipairs(D.Probe()) do print("  " .. l) end
        return
    end
    if cmd == "show" then
        local spec, floor = rest:match("^(.-)%s+(%d+)$")
        if not spec or spec == "" or not D.Find(spec) then spec, floor = rest, nil end
        D.Show(spec, floor)
        return
    end
    if cmd == "world" and tonumber(rest) then D.World(tonumber(rest)); return end
    if cmd == "all" and D.ShowAll then D.ShowAll(); return end
    OMQ:Print("dungeon map: /omq dmap all | probe | show <name|instance id|uiMap id> [floor] | world <uiMap id>")
end, "dungeon map: 'all' (every dungeon, check its layers), 'probe' (what the client has), 'show <dungeon> [floor]', 'world <uiMap id>'")
