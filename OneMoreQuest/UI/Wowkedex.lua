-- One More Quest: WoWkedex (decision 818). A collection book of every mob in WoW Forever (Data/Wowkedex.lua from
-- tests/wowkedex_gen.py: 44 zones, 30 dungeons and raids). Each mob has a state per character:
--   unknown - never seen: a black silhouette and "???"
--   seen    - was target, mouseover or had a nameplate near me (Stats/Tally.lua's unit cache calls Dex.OnSeen)
--   killed  - my kill or a group kill (the kill counters of Stats/Tally.lua, so every kill since OMQ counts them is
--             already in; inside dungeons the game hides the kill, there bosses count from the encounter and trash
--             from opening its corpse)
-- Mobs of one faction (the Hillsbrad farmers) only count for the other faction. A mob of the list that a character
-- cannot attack is taken out of that character's book; a fightable mob missing in the list is added where it was seen.
-- The window (check bar icon next to the Enchant Check, /omq dex): zones and dungeons left with killed/total, the
-- mobs of the chosen place right as tiles with their 3D model. Filters all/rare/elite/boss, a search over the names
-- (English, German and the game's name) and a switch between this character and all my characters.
-- Journey entries (Stats/Ledger.lua, Foes tab): 100/500/1000 mobs discovered, 25/50/75/100 % of one zone killed.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local X = {}
OMQ.Dex = X

local GOLD = { 0.89, 0.71, 0.29 }
local W, H = 800, 548
local LIST_W, LIST_ROWS, LIST_H = 214, 25, 18
local COLS, ROWS = 5, 4
local TILE_W, TILE_H = 104, 100
X.PAGE = COLS * ROWS
X.LIST_ROWS = LIST_ROWS

local dateFn = date or (os and os.date)
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return select(2, unpack(r))
end
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" end
local function num(v) return type(v) == "number" and not secret(v) end

----------------------------------------------------------------------
-- Storage: OMQDB.dex = { chars = { [guid] = { s = { [npc] = first seen }, k = { [npc] = corpse kills },
--   f = { [npc] = true (cannot attack) }, fa = faction } }, extra = { [npc] = { nm, p, pn, pk, lo, hi, rk } }, ui = {} }
----------------------------------------------------------------------
local function db()
    OMQDB = OMQDB or {}
    OMQDB.dex = OMQDB.dex or {}
    local d = OMQDB.dex
    d.chars = d.chars or {}
    d.extra = d.extra or {}
    d.ui = d.ui or {}
    return d
end
local function myGuid() local me = OMQ.GetSelf and OMQ:GetSelf(); return me and me.guid end
local function myFaction()
    local f = call(UnitFactionGroup, "player")
    if f == "Alliance" or f == "Horde" then return f end
    return OMQ.Alts and OMQ.Alts.Faction and OMQ.Alts.Faction() or nil
end
local function char(guid)
    guid = guid or myGuid()
    if not guid then return nil end
    local d = db()
    local c = d.chars[guid]
    if not c then c = { s = {}, k = {}, f = {} }; d.chars[guid] = c end
    c.s, c.k, c.f = c.s or {}, c.k or {}, c.f or {}
    if guid == myGuid() then c.fa = myFaction() or c.fa end
    return c
end
X.Char = char

----------------------------------------------------------------------
-- The places and their mobs (data + mobs added in the game)
----------------------------------------------------------------------
-- place = { key, kind, map, name, lo, hi, mobs = { mob, ... } }, mob = { id, lo, hi, rk, en, de, fa, place }
local places, byKey, byId, extraN
local function placeKey(kind, map) return kind .. tostring(map) end

local function newPlace(kind, map, name, lo, hi)
    local p = { key = placeKey(kind, map), kind = kind, map = map, en = name, lo = lo or 0, hi = hi or 0, mobs = {} }
    places[#places + 1] = p
    byKey[p.key] = p
    return p
end

local function addExtra(id, e)
    local p = byKey[e.p] or newPlace(e.pk or "z", tonumber(tostring(e.p):sub(2)) or 0, e.pn or "?", e.lo, e.hi)
    local m = { id = id, lo = e.lo or 0, hi = e.hi or e.lo or 0, rk = e.rk or 0, en = e.nm or "?", de = "", place = p, extra = true }
    p.mobs[#p.mobs + 1] = m
    byId[id] = m
end

local function index()
    local d = db()
    local n = 0
    for _ in pairs(d.extra) do n = n + 1 end
    if places and extraN == n then return end
    places, byKey, byId, extraN = {}, {}, {}, n
    for _, r in ipairs(OMQ.DexPlaces or {}) do
        local p = newPlace(r[2], r[3], r[4], r[5], r[6])
        for _, m in ipairs(r[7]) do
            local mob = { id = m[1], lo = m[2], hi = m[3], rk = m[4], en = m[5], de = m[6] ~= "" and m[6] or nil, fa = m[7], place = p }
            p.mobs[#p.mobs + 1] = mob
            byId[m[1]] = mob
        end
    end
    for id, e in pairs(d.extra) do
        if type(id) == "number" and type(e) == "table" and not byId[id] then addExtra(id, e) end
    end
end
function X.Places() index(); return places end
function X.Place(key) index(); return byKey[key] end
function X.Mob(id) index(); return byId[id] end
function X._Reindex() places = nil end

function X.PlaceName(p)
    if p.kind == "z" and C_Map and C_Map.GetMapInfo then
        local info = call(C_Map.GetMapInfo, p.map)
        if type(info) == "table" and str(info.name) then return info.name end
    end
    return p.en
end

local function isGerman() local l = call(GetLocale); return l == "deDE" end
-- the name to show: the one the game showed me, else German/English from the data
function X.Name(m)
    local seen = db().names and db().names[m.id]
    if str(seen) then return seen end
    if m.de and isGerman() then return m.de end
    return m.en
end

----------------------------------------------------------------------
-- States
----------------------------------------------------------------------
local RANK = { normal = 0, elite = 1, rareelite = 2, boss = 3, rare = 4 }
X.RANK_TEXT = { [0] = "", [1] = "Elite", [2] = "Rare Elite", [3] = "Boss", [4] = "Rare" }

-- the characters of a scope: "me" = this character, "all" = every character of the account OMQ knows
function X.Guids(scope)
    local me = myGuid()
    if scope ~= "all" then return { me } end
    local seen, out = {}, {}
    local function add(g) if g and not seen[g] then seen[g] = true; out[#out + 1] = g end end
    add(me)
    for g in pairs(db().chars) do add(g) end
    for g in pairs(type(OMQDB) == "table" and type(OMQDB.tally) == "table" and OMQDB.tally or {}) do add(g) end
    table.sort(out, function(a, b) if a == me then return true elseif b == me then return false end return a < b end)
    return out
end

local function factionOf(g)
    local c = db().chars[g]
    if c and c.fa then return c.fa end
    local a = type(OMQDB) == "table" and type(OMQDB.alts) == "table" and OMQDB.alts[g]
    return type(a) == "table" and a.faction or nil
end

-- killed and seen numbers of every mob for a scope, plus which factions are in it; built once per render
local state, hold = nil, 0
-- the numbers are built once while a render (or a journey check) runs, else fresh on every call
local function held(fn, ...)
    hold = hold + 1
    local r = { pcall(fn, ...) }
    hold = hold - 1
    if hold == 0 then state = nil end
    if not r[1] then error(r[2], 0) end
    return select(2, unpack(r))
end
X.Held = held
function X.State(scope)
    scope = scope or "me"
    if hold > 0 and state and state.scope == scope and state.at == (X._stamp or 0) then return state end
    local st = { scope = scope, at = X._stamp or 0, killed = {}, seen = {}, foe = {}, who = {}, fa = {} }
    local T = OMQ.Tally
    for _, g in ipairs(X.Guids(scope)) do
        local c = db().chars[g]
        local fa = factionOf(g)
        if fa then st.fa[fa] = true end
        local b = T and T.BookOf and T.BookOf(g)
        local npc = type(b) == "table" and type(b.kills) == "table" and b.kills.npc or {}
        for id, n in pairs(npc) do
            local k = type(n) == "table" and n.n or 0
            if k > 0 then
                st.killed[id] = (st.killed[id] or 0) + k
                st.who[id] = st.who[id] or {}
                st.who[id][g] = (st.who[id][g] or 0) + k
            end
        end
        if c then
            for id, k in pairs(c.k) do
                st.killed[id] = (st.killed[id] or 0) + k
                st.who[id] = st.who[id] or {}
                st.who[id][g] = (st.who[id][g] or 0) + k
            end
            for id, t in pairs(c.s) do if not st.seen[id] or t < st.seen[id] then st.seen[id] = t end end
            for id in pairs(c.f) do st.foe[id] = (st.foe[id] or 0) + 1 end
        end
    end
    st.chars = #X.Guids(scope)
    state = st
    return st
end
function X.Touch() X._stamp = (X._stamp or 0) + 1 end

-- does a mob belong into the book of this scope (faction, attackable)
function X.Counts(m, st)
    if m.fa then
        local other = m.fa == "A" and "Horde" or "Alliance"
        if next(st.fa) and not st.fa[other] then return false end
    end
    if st.foe[m.id] and st.foe[m.id] >= st.chars then return false end
    return true
end

function X.StateOf(m, st)
    if (st.killed[m.id] or 0) > 0 then return "killed", st.killed[m.id] end
    if st.seen[m.id] then return "seen", 0 end
    return "unknown", 0
end

-- total, seen (seen or killed), killed of one place
function X.PlaceCounts(p, st)
    local total, seen, killed = 0, 0, 0
    for _, m in ipairs(p.mobs) do
        if X.Counts(m, st) then
            total = total + 1
            local s = X.StateOf(m, st)
            if s ~= "unknown" then seen = seen + 1 end
            if s == "killed" then killed = killed + 1 end
        end
    end
    return total, seen, killed
end

local function totals(scope)
    local st = X.State(scope)
    local total, seen, killed = 0, 0, 0
    for _, p in ipairs(X.Places()) do
        local t, s, k = X.PlaceCounts(p, st)
        total, seen, killed = total + t, seen + s, killed + k
    end
    return total, seen, killed
end
function X.Totals(scope) return held(totals, scope) end

-- journey values: mobs discovered by this character; the best killed share of one zone in percent
function X.Discovered() local _, s = X.Totals("me"); return s end
local function bestZone()
    local st = X.State("me")
    local best = 0
    for _, p in ipairs(X.Places()) do
        if p.kind == "z" then
            local t, _, k = X.PlaceCounts(p, st)
            if t > 0 then best = math.max(best, math.floor(k * 100 / t)) end
        end
    end
    return best
end
function X.BestZonePct() return held(bestZone) end

----------------------------------------------------------------------
-- Seeing and killing
----------------------------------------------------------------------
-- the place I stand in: a dungeon by its instance map id, else my zone
function X.Here()
    local inst = { call(GetInstanceInfo) }
    local kind, mapID = inst[2], inst[8]
    if (kind == "party" or kind == "raid") and num(mapID) then
        return "d", mapID, str(inst[1]) and inst[1] or "?"
    end
    local map = C_Map and call(C_Map.GetBestMapForUnit, "player")
    local zone = num(map) and OMQ.Tally and OMQ.Tally.ZoneOf and OMQ.Tally.ZoneOf(map) or map
    if not num(zone) then return nil end
    local info = C_Map and call(C_Map.GetMapInfo, zone)
    return "z", zone, type(info) == "table" and str(info.name) and info.name or "?"
end

local SKIP_TYPES = { critter = true, totem = true }
-- called by Stats/Tally.lua for every new unit in its cache (target, mouseover, focus, nameplates)
function X.OnSeen(guid, e, unit)
    local T = OMQ.Tally
    if not (T and T.ParseGuid) or type(e) ~= "table" or e.player then return end
    local kind, id = T.ParseGuid(guid)
    if (kind ~= "Creature" and kind ~= "Vehicle") or not id then return end
    if unit and call(UnitPlayerControlled, unit) == true then return end
    if e.type and SKIP_TYPES[e.type] then return end
    local c = char()
    if not c then return end
    local attack = unit and call(UnitCanAttack, "player", unit)
    if attack == false then
        if X.Mob(id) and not c.f[id] then c.f[id] = true; X.Touch() end
        return
    end
    if attack ~= true then return end
    if c.f[id] then c.f[id] = nil end
    local d = db()
    if e.name and str(e.name) then
        d.names = d.names or {}
        d.names[id] = e.name
    end
    if not X.Mob(id) and not d.extra[id] then
        local pk, map, pname = X.Here()
        if pk then
            d.extra[id] = { nm = e.name, p = placeKey(pk, map), pk = pk, pn = pname,
                            lo = num(e.lvl) and e.lvl > 0 and e.lvl or 0, rk = RANK[e.rank or "normal"] or 0 }
            local known = byKey and byKey[placeKey(pk, map)]
            if known then d.extra[id].pn = known.en end
        end
    end
    if not c.s[id] then c.s[id] = time(); X.Touch(); if X.Refresh then X.Refresh() end end
end

-- inside dungeons PARTY_KILL is hidden: a looted corpse counts as killed (bosses come from the encounter in Tally)
local looted = {}
function X.OnLoot()
    local inside = call(IsInInstance)
    if inside ~= true then return end
    local T = OMQ.Tally
    local c = char()
    if not (c and T and T.ParseGuid) then return end
    local n = call(GetNumLootItems) or 0
    for i = 1, n do
        local srcs = { call(GetLootSourceInfo, i) }
        for k = 1, #srcs, 2 do
            local g = srcs[k]
            if str(g) and not looted[g] then
                local kind, id = T.ParseGuid(g)
                if (kind == "Creature" or kind == "Vehicle") and id and not (T.IsBoss and T.IsBoss(id)) then
                    looted[g] = true
                    c.k[id] = (c.k[id] or 0) + 1
                    c.s[id] = c.s[id] or time()
                    X.Touch()
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- What the window shows
----------------------------------------------------------------------
local ui
local function uiState()
    ui = db().ui
    ui.filter = ui.filter or "all"
    ui.scope = ui.scope or "me"
    return ui
end
X.FILTERS = { { "all", "All" }, { "rare", "Rare" }, { "elite", "Elite" }, { "boss", "Boss" } }
local PASS = {
    all = function() return true end,
    rare = function(m) return m.rk == 2 or m.rk == 4 end,
    elite = function(m) return m.rk == 1 or m.rk == 2 end,
    boss = function(m) return m.rk == 3 end,
}

local function lower(s) return type(s) == "string" and s:lower() or "" end
-- the mobs on the right: those of the chosen place, or every match of the search over all places
function X.Entries()
    local u = uiState()
    local st = X.State(u.scope)
    local pass = PASS[u.filter] or PASS.all
    local out = {}
    local q = u.search and u.search ~= "" and lower(u.search) or nil
    local list
    if q then
        list = {}
        for _, p in ipairs(X.Places()) do for _, m in ipairs(p.mobs) do list[#list + 1] = m end end
    else
        local p = X.Place(u.place or "") or X.Places()[1]
        list = p and p.mobs or {}
    end
    for _, m in ipairs(list) do
        if X.Counts(m, st) and pass(m) then
            if not q or lower(m.en):find(q, 1, true) or lower(m.de):find(q, 1, true) or lower(X.Name(m)):find(q, 1, true) then
                out[#out + 1] = m
            end
        end
    end
    return out
end

function X.Select(key)
    local u = uiState()
    u.place, u.search, u.page = key, nil, 1
    if X._search and X._search.SetText then X._search:SetText("") end
    X.Render()
end
function X.SetFilter(f) local u = uiState(); u.filter = PASS[f] and f or "all"; u.page = 1; X.Render() end
function X.SetScope(s) local u = uiState(); u.scope = s == "all" and "all" or "me"; X.Render() end
function X.SetSearch(t) local u = uiState(); u.search = t ~= "" and t or nil; u.page = 1; X.Render() end
function X.Page(delta)
    local u = uiState()
    local pages = math.max(1, math.ceil(#X.Entries() / X.PAGE))
    u.page = math.max(1, math.min(pages, (u.page or 1) + (delta or 0)))
    X.Render()
end
local listOffset = 0
function X.ScrollList(delta)
    listOffset = math.max(0, math.min(math.max(0, #X.ListRows() - LIST_ROWS), listOffset - (delta or 0) * 3))
    X.Render()
end

-- the left list: two headers and the places with killed/total
function X.ListRows()
    local st = X.State(uiState().scope)
    local out = {}
    local head
    for _, p in ipairs(X.Places()) do
        if p.kind ~= head then
            head = p.kind
            out[#out + 1] = { head = p.kind == "z" and "Zones" or "Dungeons & Raids" }
        end
        local t, s, k = X.PlaceCounts(p, st)
        if t > 0 then out[#out + 1] = { place = p, total = t, seen = s, killed = k } end
    end
    return out
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local win, sub, listRows, tiles, pageFs, scopeBtn, filterBtns
local view = {}

local LIGHT_DARK = { omnidirectional = false, point = { x = 0, y = 0, z = 0 }, ambientIntensity = 0,
                     ambientColor = { r = 0, g = 0, b = 0 }, diffuseIntensity = 0, diffuseColor = { r = 0, g = 0, b = 0 } }
local function silhouette(model, dark)
    if not model.SetLight then return false end
    if dark then
        if pcall(model.SetLight, model, true, LIGHT_DARK) then return true end
        return pcall(model.SetLight, model, true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    end
    pcall(model.SetLight, model, true, { omnidirectional = false, point = { x = 0, y = 0, z = -1 }, ambientIntensity = 0.7,
        ambientColor = { r = 1, g = 1, b = 1 }, diffuseIntensity = 0.6, diffuseColor = { r = 1, g = 1, b = 1 } })
    return true
end

local function whoText(id, st)
    local w = st.who[id]
    if not w then return nil end
    local names = {}
    for g, n in pairs(w) do
        local a = type(OMQDB) == "table" and type(OMQDB.alts) == "table" and OMQDB.alts[g]
        local nm = type(a) == "table" and type(a.name) == "string" and a.name:match("^[^-]+") or (g == myGuid() and "me") or "?"
        names[#names + 1] = nm .. " " .. n .. "x"
    end
    table.sort(names)
    return table.concat(names, ", ")
end

function X.FillTooltip(tt, m)
    local st = X.State(uiState().scope)
    local s, n = X.StateOf(m, st)
    tt:SetText(s == "unknown" and "???" or X.Name(m), 1, 1, 1)
    local lvl = m.lo > 0 and (m.hi > m.lo and (m.lo .. "-" .. m.hi) or tostring(m.lo)) or "?"
    local r = X.RANK_TEXT[m.rk] or ""
    tt:AddLine("Level " .. lvl .. (r ~= "" and (" " .. r) or ""), 0.8, 0.8, 0.8)
    tt:AddLine(X.PlaceName(m.place), 0.62, 0.62, 0.62)
    if s == "killed" then
        tt:AddLine(string.format("Killed %dx", n), 0.25, 0.88, 0.38)
        if st.scope == "all" then
            local w = whoText(m.id, st)
            if w then tt:AddLine(w, 0.62, 0.86, 0.54, true) end
        end
    elseif s == "seen" then
        tt:AddLine("Seen " .. (dateFn and dateFn("%d.%m.%Y", st.seen[m.id]) or "") .. ", not killed yet", 0.9, 0.82, 0.4)
    else
        tt:AddLine("Not seen yet", 0.55, 0.55, 0.55)
    end
    if m.extra then tt:AddLine("Found in the game (not in the data)", 0.55, 0.55, 0.55) end
    if OMQ.MobDrops then tt:AddLine("Click: what it dropped (Mob Drops)", 0.62, 0.62, 0.62) end
    tt:Show()
end

local function tileTip(self)
    if not (self.m and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    X.FillTooltip(GameTooltip, self.m)
end
local function untip() if GameTooltip then GameTooltip:Hide() end end

local function bar(parent)
    local b = parent:CreateTexture(nil, "ARTWORK")
    b:SetHeight(2)
    return b
end

local function build()
    win = CreateFrame("Frame", "OneMoreQuestWowkedex", UIParent)
    win:SetSize(W, H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("WoWkedex")
    sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 120, -16)
    sub:SetWidth(W - 160); sub:SetJustifyH("LEFT")
    sub:SetTextColor(0.62, 0.62, 0.62)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() X:Close() end)

    -- search box, filters, scope
    local box = CreateFrame("EditBox", nil, win)
    box:SetSize(180, 20)
    box:SetPoint("TOPLEFT", 14, -42)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    local bbg = box:CreateTexture(nil, "BACKGROUND"); bbg:SetAllPoints(); bbg:SetColorTexture(0.16, 0.18, 0.23, 1)
    box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.hint:SetPoint("LEFT", 6, 0); box.hint:SetText("Search a mob ...")
    box:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        if t == "" then self.hint:Show() else self.hint:Hide() end
        X.SetSearch(t)
    end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    X._search = box
    filterBtns = {}
    for i, f in ipairs(X.FILTERS) do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(62, 20)
        b:SetPoint("TOPLEFT", 214 + (i - 1) * 66, -42)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.text:SetPoint("CENTER"); b.text:SetText(f[2])
        b.key = f[1]
        b:SetScript("OnClick", function(self) X.SetFilter(self.key) end)
        filterBtns[i] = b
    end
    scopeBtn = CreateFrame("Button", nil, win)
    scopeBtn:SetSize(170, 20)
    scopeBtn:SetPoint("TOPRIGHT", -16, -42)
    scopeBtn.bg = scopeBtn:CreateTexture(nil, "BACKGROUND"); scopeBtn.bg:SetAllPoints()
    scopeBtn.bg:SetColorTexture(0.16, 0.18, 0.23, 1)
    scopeBtn.text = scopeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); scopeBtn.text:SetPoint("CENTER")
    scopeBtn:SetScript("OnClick", function() X.SetScope(uiState().scope == "all" and "me" or "all") end)

    -- left: zones and dungeons
    listRows = {}
    X._list = listRows
    for i = 1, LIST_ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(LIST_W, LIST_H)
        r:SetPoint("TOPLEFT", 14, -72 - (i - 1) * LIST_H)
        r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.18)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 4, 1); r.name:SetWidth(150); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.count:SetPoint("RIGHT", -4, 1); r.count:SetWidth(60); r.count:SetJustifyH("RIGHT")
        r.seenBar, r.killBar = bar(r), bar(r)
        r.seenBar:SetPoint("BOTTOMLEFT", 4, 0); r.seenBar:SetColorTexture(0.9, 0.82, 0.4, 0.45)
        r.killBar:SetPoint("BOTTOMLEFT", 4, 0); r.killBar:SetColorTexture(0.25, 0.88, 0.38, 0.9)
        r:SetScript("OnClick", function(self) if self.p then X.Select(self.p.key) end end)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, d) X.ScrollList(d) end)
        listRows[i] = r
    end

    -- right: the tiles
    tiles = {}
    X._tiles = tiles
    local x0 = 14 + LIST_W + 16
    for i = 1, X.PAGE do
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        local t = CreateFrame("Button", nil, win)
        t:SetSize(TILE_W, TILE_H)
        t:SetPoint("TOPLEFT", x0 + col * (TILE_W + 4), -72 - row * (TILE_H + 4))
        t.bg = t:CreateTexture(nil, "BACKGROUND"); t.bg:SetAllPoints()
        t.edge = t:CreateTexture(nil, "BORDER"); t.edge:SetPoint("BOTTOMLEFT"); t.edge:SetPoint("BOTTOMRIGHT"); t.edge:SetHeight(2)
        t.hl = t:CreateTexture(nil, "HIGHLIGHT"); t.hl:SetAllPoints(); t.hl:SetColorTexture(1, 1, 1, 0.06)
        t.model = CreateFrame("PlayerModel", nil, t)
        t.model:SetPoint("TOPLEFT", 4, -4); t.model:SetPoint("TOPRIGHT", -4, -4); t.model:SetHeight(62)
        t.q = t:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"); t.q:SetPoint("CENTER", t.model, "CENTER"); t.q:SetText("?")
        t.name = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t.name:SetPoint("TOPLEFT", 3, -68); t.name:SetWidth(TILE_W - 6); t.name:SetJustifyH("CENTER")
        if t.name.SetWordWrap then t.name:SetWordWrap(false) end
        t.info = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        t.info:SetPoint("TOPLEFT", 3, -83); t.info:SetWidth(TILE_W - 6); t.info:SetJustifyH("CENTER")
        t:SetScript("OnEnter", tileTip)
        t:SetScript("OnLeave", untip)
        -- decision 989: a click opens the Mob Drops window at this mob
        t:SetScript("OnClick", function(self) if self.m and OMQ.MobDrops then OMQ.MobDrops:Open(self.m.id) end end)
        if t.EnableMouseWheel then t:EnableMouseWheel(true) end
        t:SetScript("OnMouseWheel", function(_, d) X.Page(-d) end)
        tiles[i] = t
    end
    local prev = CreateFrame("Button", nil, win)
    prev:SetSize(22, 22); prev:SetPoint("BOTTOMRIGHT", -150, 12)
    prev.text = prev:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); prev.text:SetPoint("CENTER"); prev.text:SetText("<")
    prev:SetScript("OnClick", function() X.Page(-1) end)
    local nxt = CreateFrame("Button", nil, win)
    nxt:SetSize(22, 22); nxt:SetPoint("BOTTOMRIGHT", -16, 12)
    nxt.text = nxt:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); nxt.text:SetPoint("CENTER"); nxt.text:SetText(">")
    nxt:SetScript("OnClick", function() X.Page(1) end)
    X._prev, X._next = prev, nxt
    pageFs = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pageFs:SetPoint("BOTTOMRIGHT", -42, 16); pageFs:SetWidth(104); pageFs:SetJustifyH("CENTER")
    local legend = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    legend:SetPoint("BOTTOMLEFT", 14, 16)
    legend:SetText("|cff3fe061killed|r   |cffe6d166seen|r   |cff8c8c8cunknown|r   - mouse wheel: list / pages")
    if win.EnableMouseWheel then win:EnableMouseWheel(true) end
    win:SetScript("OnMouseWheel", function(_, d) X.Page(-d) end)
    win:Hide()
end

local function paintTile(t, m, st)
    t.m = m or false
    if not m then t:Hide(); return nil end
    local s, n = X.StateOf(m, st)
    local mdl = t.model
    call(mdl.ClearModel, mdl)
    call(mdl.SetCreature, mdl, m.id)
    call(mdl.SetPortraitZoom, mdl, 0.35)
    local lvl = m.lo > 0 and tostring(m.lo) or "?"
    local r = X.RANK_TEXT[m.rk] or ""
    if s == "unknown" then
        local dark = silhouette(mdl, true)
        call(mdl.SetAlpha, mdl, dark and 1 or 0)
        t.q:Show()
        t.name:SetText(uiState().search and X.Name(m) or "???")
        t.name:SetTextColor(0.55, 0.55, 0.55)
        t.info:SetText("Lvl " .. lvl)
        t.bg:SetColorTexture(0.05, 0.05, 0.06, 1)
        t.edge:SetColorTexture(0.3, 0.3, 0.3, 1)
    else
        silhouette(mdl, false)
        call(mdl.SetAlpha, mdl, s == "seen" and 0.55 or 1)
        t.q:Hide()
        t.name:SetText(X.Name(m))
        if s == "killed" then
            t.name:SetTextColor(1, 1, 1)
            t.info:SetText("Lvl " .. lvl .. (r ~= "" and (" " .. r) or "") .. " - " .. n .. "x")
            t.bg:SetColorTexture(0.11, 0.14, 0.12, 1)
            t.edge:SetColorTexture(0.25, 0.88, 0.38, 1)
        else
            t.name:SetTextColor(0.85, 0.85, 0.85)
            t.info:SetText("Lvl " .. lvl .. (r ~= "" and (" " .. r) or "") .. " - seen")
            t.bg:SetColorTexture(0.13, 0.13, 0.13, 1)
            t.edge:SetColorTexture(0.9, 0.82, 0.4, 1)
        end
    end
    t:Show()
    return s
end

local render
function X.Render()
    if not win then return end
    held(render)
end
render = function()
    local u = uiState()
    local st = X.State(u.scope)
    view = { list = {}, tiles = {} }
    X._view = view
    -- list
    local rows = X.ListRows()
    if not (u.place and X.Place(u.place)) then
        for _, r in ipairs(rows) do if r.place then u.place = r.place.key; break end end
    end
    listOffset = math.max(0, math.min(listOffset, math.max(0, #rows - LIST_ROWS)))
    for i = 1, LIST_ROWS do
        local f, r = listRows[i], rows[listOffset + i]
        f.p = r and r.place or false
        if not r then
            f:Hide()
        elseif r.head then
            f.name:SetText(r.head); f.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            f.count:SetText(""); f.sel:Hide(); f.seenBar:Hide(); f.killBar:Hide()
            f:Show()
            view.list[#view.list + 1] = { head = r.head }
        else
            local sel = not u.search and r.place.key == u.place
            f.name:SetText(X.PlaceName(r.place))
            f.name:SetTextColor(sel and 1 or 0.85, sel and 1 or 0.85, sel and 1 or 0.85)
            f.count:SetText(r.killed .. "/" .. r.total)
            if sel then f.sel:Show() else f.sel:Hide() end
            local w = LIST_W - 8
            f.seenBar:SetWidth(math.max(0.01, w * r.seen / r.total)); f.seenBar:Show()
            f.killBar:SetWidth(math.max(0.01, w * r.killed / r.total)); f.killBar:Show()
            f:Show()
            view.list[#view.list + 1] = { key = r.place.key, text = X.PlaceName(r.place) .. " " .. r.killed .. "/" .. r.total, sel = sel }
        end
    end
    -- tiles
    local list = X.Entries()
    local pages = math.max(1, math.ceil(#list / X.PAGE))
    u.page = math.max(1, math.min(pages, u.page or 1))
    for i = 1, X.PAGE do
        local m = list[(u.page - 1) * X.PAGE + i]
        local s = paintTile(tiles[i], m, st)
        if m then view.tiles[#view.tiles + 1] = { id = m.id, state = s, name = tiles[i].name:GetText(), info = tiles[i].info:GetText() } end
    end
    view.page = u.page .. "/" .. pages
    pageFs:SetText("Page " .. view.page)
    -- buttons and the sub line
    for _, b in ipairs(filterBtns) do
        if b.key == u.filter then b.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.55) else b.bg:SetColorTexture(0.16, 0.18, 0.23, 1) end
    end
    view.scope = u.scope == "all" and "All my characters" or "This character"
    scopeBtn.text:SetText(view.scope)
    local total, seen, killed = X.Totals(u.scope)
    local where = u.search and ("search: " .. #list .. " found") or (X.Place(u.place) and X.PlaceName(X.Place(u.place)) or "")
    view.sub = string.format("%s - discovered %d, killed %d of %d mobs - %s", view.scope, seen, killed, total, where)
    sub:SetText(view.sub)
end

function X.Refresh() if win and win:IsShown() then X.Render() end end

function X:Open()
    if not win then build() end
    X.Touch()
    local u = uiState()
    if not u.search then
        -- open at the place I stand in when it is in the book
        local pk, map = X.Here()
        local p = pk and X.Place(placeKey(pk, map))
        if p then u.place = p.key; u.page = 1 end
    end
    win:Show()
    X.Render()
end
function X:Close() if win then win:Hide() end end
function X:IsOpen() return win and win:IsShown() and true or false end
function X:Toggle() if X:IsOpen() then X:Close() else X:Open() end end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "LOOT_OPENED")
ev:SetScript("OnEvent", function()
    local fine, err = pcall(X.OnLoot)
    if not fine then OMQ:Error("dex loot", err) end
end)

OMQ:On("READY", function()
    char()
    if OMQ.Tally then OMQ.Tally.OnSeen = function(...)
        local fine, err = pcall(X.OnSeen, ...)
        if not fine then OMQ:Error("dex seen", err) end
    end end
end)

OMQ:RegisterCommand("dex", function() X:Toggle() end, "WoWkedex: every mob of WoW Forever - unknown, seen, killed")
