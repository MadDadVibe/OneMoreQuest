-- One More Quest: Mob Drops (decision 989). Which items every mob dropped for me, kept only on this PC.
--   * Saving: Stats/MobGold.lua counts every corpse I loot and fires MOB_OPENED (once per counted corpse), MOB_LOOT
--     (each item looted from it, greys and quest items too) and MOB_COIN (my coins from it). Here those are kept per
--     mob for all my characters together: corpses opened, coins, and per item how often it dropped and how many
--     pieces. Never sent to other dads (MadDadVibe 2026-12-25: local only, no sync).
--   * Start data: the saved Grind Run records (OMQDB.grind.records) already hold the loot per mob; they are added
--     once (OMQDB.drops.grind = true), each kill of a record counts as an opened corpse.
--   * Window (/omq drops, Enter on a mob in the Shift+Space quick search, a click on a WoWkedex tile): search over the
--     names (the game's, German and English), filters All / Rare / Elite / Boss and "Only with drops" (off: the
--     search also finds WoWkedex mobs without drops yet), sort by value per kill, kills, name or last loot. Left the
--     mobs, right the chosen one: 3D model, value per kill (gold per mob of all dads), coins per corpse, kills,
--     corpses opened, then its drops: item, how often, chance (drops / corpses I opened), pieces per drop and value
--     (AH price where scanned, else vendor price). Greys are always listed (MadDadVibe), no database drops.
--     Hover = item tooltip, Shift + click = link, Alt + click = History Check (HandleModifiedItemClick); right click
--     on a mob twice within 3 s forgets its drops.
--   * Bosses (decision 992): the same table lists the boss's possible loot first (OMQ.DungeonLoot, the data of the
--     Dungeon Check), loot it never dropped for me greyed with "never", then everything else it dropped.
-- Storage: OMQDB.drops = { m = { [npc] = "o:c:l|id:times:pieces,..." (base 36) }, grind = true once backfilled,
--   ui = { sort, filter, only } }.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local D = {}
OMQ.MobDrops = D

D.LIST_ROWS = 12
D.DROP_ROWS = 12
D.FORGET_SECS = 3
D.MIN_CHARS = 2
D.MAX_HITS = 300

local GOLD = { 0.89, 0.71, 0.29 }
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return select(2, unpack(r))
end
local function stamp() return (time and time()) or 0 end
local dateFn = date or (os and os.date)

----------------------------------------------------------------------
-- Codec (pure)
----------------------------------------------------------------------
local DIG = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(math.max(0, tonumber(n) or 0) + 0.5)
    local s = ""
    repeat local r = n % 36; s = DIG:sub(r + 1, r + 1) .. s; n = math.floor(n / 36) until n == 0
    return s
end
local function d36(s) return tonumber(s or "0", 36) or 0 end
D.B36 = b36

-- "o:c:l|id:times:pieces,..." -> { o, c, l, items = { [id] = { t, p } } }
function D.Decode(s)
    local e = { o = 0, c = 0, l = 0, items = {} }
    if type(s) ~= "string" then return e end
    local head, rest = s:match("^([^|]*)|?(.*)$")
    local o, c, l = (head or ""):match("^(%w*):?(%w*):?(%w*)$")
    e.o, e.c, e.l = d36(o), d36(c), d36(l)
    for id, t, p in (rest or ""):gmatch("(%w+):(%w+):(%w+)") do
        e.items[d36(id)] = { t = d36(t), p = d36(p) }
    end
    return e
end
function D.Encode(e)
    local ids = {}
    for id in pairs(e.items or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    local parts = {}
    for _, id in ipairs(ids) do
        local it = e.items[id]
        parts[#parts + 1] = b36(id) .. ":" .. b36(it.t) .. ":" .. b36(it.p)
    end
    return b36(e.o) .. ":" .. b36(e.c) .. ":" .. b36(e.l) .. "|" .. table.concat(parts, ",")
end

----------------------------------------------------------------------
-- Store
----------------------------------------------------------------------
local cache = {}
local function db()
    OMQDB = OMQDB or {}
    local d = OMQDB.drops
    if type(d) ~= "table" then d = {}; OMQDB.drops = d end
    d.m = d.m or {}
    d.ui = d.ui or {}
    return d
end
D.DB = db
function D._Reset() cache = {} end

-- the entry of a mob (decoded once, kept in memory)
function D.Entry(npc)
    local e = cache[npc]
    if e then return e end
    local s = db().m[npc]
    if not s then return nil end
    e = D.Decode(s)
    cache[npc] = e
    return e
end
local function entry(npc)
    local e = D.Entry(npc)
    if not e then e = { o = 0, c = 0, l = 0, items = {} }; cache[npc] = e end
    return e
end
local function save(npc)
    local e = cache[npc]
    if e then db().m[npc] = D.Encode(e) end
    D.dirty = true
end

function D.OnOpened(npc)
    if not num(npc) then return end
    local e = entry(npc)
    e.o = e.o + 1
    e.l = stamp()
    save(npc)
end
function D.OnLoot(npc, id, n)
    if not (num(npc) and num(id)) then return end
    n = num(n) and n > 0 and n or 1
    local e = entry(npc)
    local it = e.items[id]
    if not it then it = { t = 0, p = 0 }; e.items[id] = it end
    it.t, it.p = it.t + 1, it.p + n
    if e.o < 1 then e.o = 1 end
    e.l = stamp()
    save(npc)
end
function D.OnCoin(npc, c)
    if not (num(npc) and num(c)) or c <= 0 then return end
    local e = entry(npc)
    e.c = e.c + math.floor(c + 0.5)
    save(npc)
end
function D.Forget(npc)
    db().m[npc] = nil
    cache[npc] = nil
    D.dirty = true
end

-- once: the loot per mob of the saved Grind Run records (each kill = an opened corpse)
function D.Backfill()
    local d = db()
    if d.grind then return 0 end
    d.grind = true
    local recs = OMQDB.grind and OMQDB.grind.records
    local added = 0
    for _, r in ipairs(type(recs) == "table" and recs or {}) do
        for npc, m in pairs(type(r) == "table" and r.mobs or {}) do
            npc = tonumber(npc)
            local kills = type(m) == "table" and num(m.n) and m.n or 0
            if npc and kills > 0 then
                local e = entry(npc)
                e.o = e.o + kills
                e.c = e.c + (num(m.coin) and math.floor(m.coin) or 0)
                if num(r.t) and r.t > e.l then e.l = r.t end
                for id, pieces in pairs(m.items or {}) do
                    id = tonumber(id)
                    if id and num(pieces) and pieces > 0 then
                        local it = e.items[id]
                        if not it then it = { t = 0, p = 0 }; e.items[id] = it end
                        it.t = it.t + math.min(pieces, kills)
                        it.p = it.p + pieces
                    end
                end
                save(npc)
                added = added + 1
            end
        end
    end
    return added
end

----------------------------------------------------------------------
-- Items, names, values
----------------------------------------------------------------------
local function itemInfo(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, link, q, _, _, _, _, _, _, icon, sell, classID = call(info, id)
    if not str(name) then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil
    end
    if not icon and GetItemIcon then icon = call(GetItemIcon, id) end
    return { name = name, link = link, q = num(q) and q or 1, icon = icon, sell = num(sell) and sell or 0, quest = classID == 12 }
end
D.ItemInfo = itemInfo

-- value of one piece: the AH price where scanned, else the vendor price (quest items: nothing)
function D.Value(id, info)
    info = info or itemInfo(id)
    if info and info.quest then return 0, "quest" end
    local P = OMQ.Prices
    local ah = P and P.Auction and call(P.Auction, id)
    if num(ah) and ah > 0 then return ah, "ah" end
    if info then return info.sell, "vendor" end
    return nil
end

local function dex() return OMQ.Dex end
local function mobData(npc) local X = dex(); return X and X.Mob and X.Mob(npc) end
function D.Name(npc)
    local MG = OMQ.MobGold
    local n = MG and MG.Name and call(MG.Name, npc)
    if str(n) then return n end
    local m, X = mobData(npc), dex()
    if m and X.Name then n = call(X.Name, m); if str(n) then return n end end
    return "Mob " .. tostring(npc)
end
-- value per kill (gold per mob of all dads) and its kills
function D.Gold(npc)
    local MG = OMQ.MobGold
    if not (MG and MG.Get) then return nil, 0, 0 end
    local avg, n, who = MG.Get(npc)
    return avg, n or 0, who or 0
end
function D.Money(c)
    local MG = OMQ.MobGold
    if MG and MG.Money then return MG.Money(c) end
    c = math.floor((c or 0) + 0.5)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return string.format("%dg %ds %dc", g, s, k) end
    if s > 0 then return string.format("%ds %dc", s, k) end
    return string.format("%dc", k)
end
local function lower(s) return type(s) == "string" and s:lower() or "" end

----------------------------------------------------------------------
-- What the window shows (pure enough for the tests)
----------------------------------------------------------------------
D.FILTERS = { { "all", "All" }, { "rare", "Rare" }, { "elite", "Elite" }, { "boss", "Boss" } }
local PASS = {
    all = function() return true end,
    rare = function(m) return m and (m.rk == 2 or m.rk == 4) end,
    elite = function(m) return m and (m.rk == 1 or m.rk == 2) end,
    boss = function(m) return m and m.rk == 3 end,
}
D.SORTS = { { "value", "Value per kill" }, { "kills", "Kills" }, { "name", "Name" }, { "last", "Last loot" } }

local ui
local function uiState()
    ui = db().ui
    ui.filter = PASS[ui.filter or ""] and ui.filter or "all"
    ui.sort = ui.sort or "value"
    if ui.only == nil then ui.only = true end
    ui.off = ui.off or 0
    ui.doff = ui.doff or 0
    return ui
end
D.UI = uiState

local function names(npc)
    local out = { D.Name(npc) }
    local m = mobData(npc)
    if m then out[#out + 1] = m.en; out[#out + 1] = m.de end
    local MG = OMQ.MobGold
    local seen = MG and MG.DB and MG.DB().names and MG.DB().names[npc]
    if str(seen) then out[#out + 1] = seen end
    return out
end
local function matches(npc, q)
    if not q then return true end
    for _, n in ipairs(names(npc)) do if str(n) and lower(n):find(q, 1, true) then return true end end
    return false
end

-- one row of the list: { npc, name, lvl, zone, kills, opened, avg, last, drops, rk }
function D.Row(npc)
    local e = D.Entry(npc)
    local m = mobData(npc)
    local X = dex()
    local avg, kills = D.Gold(npc)
    local n = 0
    for _ in pairs(e and e.items or {}) do n = n + 1 end
    local zone = m and m.place and X.PlaceName and call(X.PlaceName, m.place) or nil
    return { npc = npc, name = D.Name(npc), lo = m and m.lo or 0, hi = m and m.hi or 0, rk = m and m.rk or 0,
             zone = zone or "", kills = math.max(kills, 0), opened = e and e.o or 0, avg = avg, last = e and e.l or 0,
             drops = n, coins = e and e.c or 0 }
end

function D.Rows()
    local u = uiState()
    local q = u.search and #u.search >= D.MIN_CHARS and lower(u.search) or nil
    local pass = PASS[u.filter]
    local out, done = {}, {}
    local function try(npc)
        if done[npc] then return end
        done[npc] = true
        if not pass(mobData(npc)) or not matches(npc, q) then return end
        out[#out + 1] = D.Row(npc)
    end
    for npc in pairs(db().m) do if type(npc) == "number" then try(npc) end end
    if not u.only and q and dex() and dex().Places then
        for _, p in ipairs(dex().Places()) do
            for _, m in ipairs(p.mobs) do
                if #out >= D.MAX_HITS then break end
                try(m.id)
            end
        end
    end
    local key = u.sort
    table.sort(out, function(a, b)
        if key == "name" then if a.name ~= b.name then return a.name < b.name end
        elseif key == "kills" then if a.kills ~= b.kills then return a.kills > b.kills end
        elseif key == "last" then if a.last ~= b.last then return a.last > b.last end
        else
            local va, vb = a.avg or -1, b.avg or -1
            if va ~= vb then return va > vb end
        end
        if a.opened ~= b.opened then return a.opened > b.opened end
        return a.npc < b.npc
    end)
    return out
end

-- the possible loot of a boss (decision 992): its row in OMQ.DungeonLoot ({ npc, item, item, ... } per boss and
-- dungeon key), found by the boss id or its alias (OMQ.BossNpc); the dungeon key of the quick search is tried first
local function canon(id) return OMQ.BossNpc and OMQ.BossNpc(id) or id end
function D.BossLoot(npc, key)
    local all = OMQ.DungeonLoot
    if not (num(npc) and type(all) == "table") then return nil end
    local want = canon(npc)
    local function look(list)
        for _, b in ipairs(type(list) == "table" and list or {}) do
            if type(b) == "table" and num(b[1]) and (b[1] == npc or canon(b[1]) == want) then
                local items = {}
                for i = 2, #b do if num(b[i]) then items[#items + 1] = b[i] end end
                return items
            end
        end
    end
    local hit = key and look(all[key])
    if hit then return hit end
    for _, list in pairs(all) do
        hit = look(list)
        if hit then return hit end
    end
    return nil
end

-- the drops of a mob: { id, t, p, chance, per, value, kind, info, boss }. A boss lists its possible loot first
-- (never dropped: t = 0, "never"), then the rest of what it dropped; inside each part most often first.
function D.Drops(npc, key)
    local e = D.Entry(npc)
    local out = {}
    local loot = D.BossLoot(npc, key or uiState().key)
    local isLoot = {}
    for _, id in ipairs(loot or {}) do isLoot[id] = true end
    local o = math.max(e and e.o or 0, 1)
    local function add(id, it)
        local info = itemInfo(id)
        local v, kind = D.Value(id, info)
        out[#out + 1] = { id = id, t = it.t, p = it.p, chance = math.min(1, it.t / o), per = it.t > 0 and it.p / it.t or 0,
                          value = v, kind = kind, info = info, boss = isLoot[id] or nil }
    end
    for id, it in pairs(e and e.items or {}) do add(id, it) end
    for id in pairs(isLoot) do if not (e and e.items[id]) then add(id, { t = 0, p = 0 }) end end
    table.sort(out, function(a, b)
        if (a.boss or false) ~= (b.boss or false) then return a.boss == true end
        if a.t ~= b.t then return a.t > b.t end
        return a.id < b.id
    end)
    return out, loot ~= nil
end

function D.Select(npc)
    local u = uiState()
    u.sel = npc
    u.key = nil
    u.doff = 0
    D.forgetAt = nil
    D.Render()
end
function D.Selected() return uiState().sel end
function D.SetSearch(t) local u = uiState(); u.search = str(t) and t or nil; u.off = 0; D.Render() end
function D.SetFilter(f) local u = uiState(); u.filter = PASS[f] and f or "all"; u.off = 0; D.Render() end
function D.ToggleOnly() local u = uiState(); u.only = not u.only; u.off = 0; D.Render() end
function D.NextSort()
    local u = uiState()
    local i = 1
    for k, s in ipairs(D.SORTS) do if s[1] == u.sort then i = k end end
    u.sort = D.SORTS[i % #D.SORTS + 1][1]
    u.off = 0
    D.Render()
end
function D.SortLabel()
    local u = uiState()
    for _, s in ipairs(D.SORTS) do if s[1] == u.sort then return s[2] end end
    return D.SORTS[1][2]
end
-- right click on a mob: twice within 3 s forgets its drops
function D.RightClick(npc)
    local t = GetTime and GetTime() or stamp()
    if D.forgetAt and D.forgetAt.npc == npc and t - D.forgetAt.t <= D.FORGET_SECS then
        D.Forget(npc)
        D.forgetAt = nil
        D.note = "Forgot the drops of " .. D.Name(npc)
        if uiState().sel == npc then uiState().sel = nil end
        D.Render()
        return true
    end
    D.forgetAt = { npc = npc, t = t }
    D.note = "Right click once more to forget the drops of " .. D.Name(npc)
    D.Render()
    return false
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local W, H = 900, 580
local LIST_W, ROW_H, DROP_H = 290, 34, 22
local win, box, listRows, dropRows, sortBtn, onlyBtn, filterBtns, model, info, tiles, noteText, dropHead, emptyText

local function rankText(rk) local X = dex(); return X and X.RANK_TEXT and X.RANK_TEXT[rk] or "" end
local function lvlText(r)
    if r.lo <= 0 then return "?" end
    if r.hi > r.lo then return r.lo .. "-" .. r.hi end
    return tostring(r.lo)
end
local function qualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function untip() if GameTooltip then GameTooltip:Hide() end end
local function dropTip(self)
    local d = self.d
    if not (d and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(d.id) else GameTooltip:SetHyperlink("item:" .. d.id) end
    GameTooltip:Show()
end
local function dropClick(self)
    local d = self.d
    if not d then return end
    local link = d.info and d.info.link
    if not link then local i = itemInfo(d.id); link = i and i.link end
    if link and HandleModifiedItemClick then call(HandleModifiedItemClick, link) end
end

local function flat(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
local function text(parent, font, x, y, w)
    local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT", x, y)
    if w then f:SetWidth(w); f:SetJustifyH("LEFT"); if f.SetWordWrap then f:SetWordWrap(false) end end
    return f
end
local function button(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = flat(b, "BACKGROUND", 0.16, 0.13, 0.08, 1)
    b.bg:SetAllPoints()
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.text:SetPoint("CENTER"); b.text:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function build()
    win = CreateFrame("Frame", "OneMoreQuestMobDrops", UIParent)
    win:SetSize(W, H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local border = flat(win, "BACKGROUND", GOLD[1], GOLD[2], GOLD[3], 1)
    border:SetDrawLayer("BACKGROUND", -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    local bg = flat(win, "BACKGROUND", 0.05, 0.047, 0.035, 0.97)
    bg:SetDrawLayer("BACKGROUND", -1)
    bg:SetAllPoints()
    local title = text(win, "GameFontNormalLarge", 14, -12)
    title:SetText("Mob Drops")
    local sub = text(win, "GameFontDisableSmall", 130, -16, 500)
    sub:SetText("Everything my characters looted, saved only on this PC")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() D:Close() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestMobDrops") end

    -- search, filters, sort
    box = CreateFrame("EditBox", nil, win)
    box:SetSize(220, 20)
    box:SetPoint("TOPLEFT", 14, -42)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    local bbg = flat(box, "BACKGROUND", 0, 0, 0, 1); bbg:SetAllPoints()
    box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.hint:SetPoint("LEFT", 6, 0); box.hint:SetText("Search a mob (German or English) ...")
    box:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        if t == "" then self.hint:Show() else self.hint:Hide() end
        D.SetSearch(t)
    end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    filterBtns = {}
    for i, f in ipairs(D.FILTERS) do
        local b = button(win, 52, 20, f[2], function(self) D.SetFilter(self.key) end)
        b:SetPoint("TOPLEFT", 244 + (i - 1) * 56, -42)
        b.key = f[1]
        filterBtns[i] = b
    end
    onlyBtn = button(win, 110, 20, "Only with drops", function() D.ToggleOnly() end)
    onlyBtn:SetPoint("TOPLEFT", 244 + #D.FILTERS * 56, -42)
    sortBtn = button(win, 150, 20, "", function() D.NextSort() end)
    sortBtn:SetPoint("TOPRIGHT", -16, -42)

    -- left: the mobs
    listRows = {}
    for i = 1, D.LIST_ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(LIST_W, ROW_H)
        r:SetPoint("TOPLEFT", 14, -72 - (i - 1) * ROW_H)
        r.sel = flat(r, "BACKGROUND", GOLD[1], GOLD[2], GOLD[3], 0.16); r.sel:SetAllPoints()
        r.hl = flat(r, "HIGHLIGHT", 1, 1, 1, 0.05); r.hl:SetAllPoints()
        r.lvl = text(r, "GameFontDisableSmall", 4, -11, 34); r.lvl:SetJustifyH("CENTER")
        r.name = text(r, "GameFontHighlight", 42, -4, 170)
        r.sub = text(r, "GameFontDisableSmall", 42, -19, 170)
        r.val = text(r, "GameFontNormalSmall", 214, -11, 72); r.val:SetJustifyH("RIGHT")
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, btn)
            if not self.npc then return end
            if btn == "RightButton" then D.RightClick(self.npc) else D.Select(self.npc) end
        end)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, d) D.ScrollList(-d) end)
        listRows[i] = r
    end
    emptyText = text(win, "GameFontDisableSmall", 18, -80, LIST_W - 8)
    if emptyText.SetWordWrap then emptyText:SetWordWrap(true) end

    -- right: the chosen mob
    local x0 = 14 + LIST_W + 16
    model = CreateFrame("PlayerModel", nil, win)
    model:SetSize(130, 130)
    model:SetPoint("TOPLEFT", x0, -74)
    local mbg = flat(win, "BACKGROUND", 0.13, 0.11, 0.07, 1); mbg:SetPoint("TOPLEFT", model); mbg:SetPoint("BOTTOMRIGHT", model)
    info = {}
    info.name = text(win, "GameFontNormalHuge", x0 + 142, -76, W - x0 - 160)
    info.line = text(win, "GameFontHighlightSmall", x0 + 142, -104, W - x0 - 160)
    tiles = {}
    local tw = math.floor((W - x0 - 160 - 18) / 4)
    for i = 1, 4 do
        local t = CreateFrame("Frame", nil, win)
        t:SetSize(tw, 40)
        t:SetPoint("TOPLEFT", x0 + 142 + (i - 1) * (tw + 6), -122)
        t.bg = flat(t, "BACKGROUND", 0.11, 0.09, 0.06, 1); t.bg:SetAllPoints()
        t.k = text(t, "GameFontDisableSmall", 6, -4, tw - 10)
        t.v = text(t, "GameFontNormal", 6, -19, tw - 10)
        tiles[i] = t
    end
    info.last = text(win, "GameFontDisableSmall", x0 + 142, -170, W - x0 - 160)
    dropHead = text(win, "GameFontNormal", x0, -214, 300)
    local hdr = { { "Item", 0 }, { "Seen", 250 }, { "Chance", 300 }, { "Per drop", 400 }, { "Value", 460 } }
    for _, h in ipairs(hdr) do
        local f = text(win, "GameFontDisableSmall", x0 + h[2], -234)
        f:SetText(h[1])
    end
    dropRows = {}
    for i = 1, D.DROP_ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(W - x0 - 18, DROP_H)
        r:SetPoint("TOPLEFT", x0, -248 - (i - 1) * DROP_H)
        r.hl = flat(r, "HIGHLIGHT", 1, 1, 1, 0.05); r.hl:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 2, 0)
        r.name = text(r, "GameFontHighlightSmall", 24, -5, 220)
        r.seen = text(r, "GameFontHighlightSmall", 250, -5, 44)
        r.bar = flat(r, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 0.9); r.bar:SetPoint("LEFT", 300, 0); r.bar:SetHeight(5)
        r.pct = text(r, "GameFontHighlightSmall", 344, -5, 54)
        r.per = text(r, "GameFontHighlightSmall", 400, -5, 54)
        r.val = text(r, "GameFontNormalSmall", 460, -5, 100)
        r:SetScript("OnEnter", dropTip)
        r:SetScript("OnLeave", untip)
        r:SetScript("OnClick", dropClick)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, d) D.ScrollDrops(-d) end)
        dropRows[i] = r
    end
    noteText = text(win, "GameFontDisableSmall", 14, -(H - 20), W - 28)
    D._frames = { list = listRows, drops = dropRows, box = box, sort = sortBtn, only = onlyBtn, filters = filterBtns }
    win:Hide()
end

function D.ScrollList(delta)
    local u = uiState()
    local n = #(D._rows or {})
    u.off = math.max(0, math.min(math.max(0, n - D.LIST_ROWS), u.off + (delta or 0)))
    D.Render()
end
function D.ScrollDrops(delta)
    local u = uiState()
    local n = #(D._drops or {})
    u.doff = math.max(0, math.min(math.max(0, n - D.DROP_ROWS), u.doff + (delta or 0)))
    D.Render()
end

local HINT = "Hover: item tooltip   Shift + click: link   Alt + click: History Check   Right click on a mob twice: forget it"

local function paintDetail(u)
    local npc = u.sel
    local r = npc and D.Row(npc)
    local drops, boss = {}, false
    if npc then drops, boss = D.Drops(npc) end
    D._drops = drops
    if not r then
        call(model.ClearModel, model)
        info.name:SetText(""); info.line:SetText(""); info.last:SetText("")
        for _, t in ipairs(tiles) do t:Hide() end
        dropHead:SetText("Pick a mob on the left")
        for _, row in ipairs(dropRows) do row.d = nil; row:Hide() end
        return
    end
    call(model.ClearModel, model)
    call(model.SetCreature, model, npc)
    call(model.SetPortraitZoom, model, 0.2)
    info.name:SetText(r.name)
    local m = mobData(npc)
    local bits = {}
    if m and m.en and m.en ~= r.name then bits[#bits + 1] = m.en end
    bits[#bits + 1] = "Level " .. lvlText(r)
    local rk = rankText(r.rk)
    if rk ~= "" then bits[#bits + 1] = rk end
    if r.zone ~= "" then bits[#bits + 1] = r.zone end
    info.line:SetText(table.concat(bits, " - "))
    local _, _, who = D.Gold(npc)
    local vals = {
        { "Value per kill", r.avg and D.Money(r.avg) or "-" },
        { "Coins per corpse", r.opened > 0 and D.Money(r.coins / r.opened) or "-" },
        { who > 1 and string.format("Kills (%d dads)", who) or "Kills", tostring(r.kills) },
        { "Corpses opened", tostring(r.opened) },
    }
    for i, t in ipairs(tiles) do t.k:SetText(vals[i][1]); t.v:SetText(vals[i][2]); t:Show() end
    if r.last > 0 and dateFn then
        info.last:SetText("Last loot " .. dateFn("%d.%m.%Y %H:%M", r.last) .. " - chance = drops / corpses I opened")
    else
        info.last:SetText("No corpse of it opened yet - chance = drops / corpses I opened")
    end
    if boss then
        local n, got = 0, 0
        for _, d in ipairs(drops) do if d.boss then n = n + 1; if d.t > 0 then got = got + 1 end end end
        dropHead:SetText(string.format("Boss loot: %d possible, %d dropped for you", n, got))
    else
        dropHead:SetText(#drops > 0 and string.format("Drops (%d %s)", #drops, #drops == 1 and "item" or "items") or "No drops seen yet")
    end
    u.doff = math.max(0, math.min(u.doff, math.max(0, #drops - D.DROP_ROWS)))
    for i, row in ipairs(dropRows) do
        local d = drops[u.doff + i]
        row.d = d
        if d then
            local inf = d.info
            row.icon:SetTexture(inf and inf.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.name:SetText((inf and inf.name or ("Item " .. d.id)) .. (inf and inf.quest and "  |cffffd100Quest|r" or ""))
            row.name:SetTextColor(qualityColor(inf and inf.q or 1))
            if d.t > 0 then
                row.seen:SetText(d.t .. "x")
                row.bar:SetWidth(math.max(1, math.floor(40 * d.chance + 0.5)))
                row.bar:Show()
                row.pct:SetText(string.format("%.1f %%", d.chance * 100))
                row.per:SetText(string.format("%.1f", d.per))
            else
                row.seen:SetText("|cff8c8c8cnever|r")
                row.bar:Hide()
                row.pct:SetText("|cff8c8c8c-|r")
                row.per:SetText("")
            end
            if row.name.SetAlpha then row.name:SetAlpha(d.t > 0 and 1 or 0.6) end
            row.val:SetText(d.kind == "quest" and "-" or (d.value and D.Money(d.value) .. (d.kind == "ah" and " AH" or "") or "?"))
            row:Show()
        else
            row:Hide()
        end
    end
end

function D.Render()
    if not (win and win:IsShown()) then return end
    local u = uiState()
    local rows = D.Rows()
    D._rows = rows
    for i, b in ipairs(filterBtns) do
        local on = b.key == u.filter
        b.bg:SetColorTexture(on and 0.3 or 0.16, on and 0.24 or 0.13, on and 0.1 or 0.08, 1)
    end
    onlyBtn.bg:SetColorTexture(u.only and 0.3 or 0.16, u.only and 0.24 or 0.13, u.only and 0.1 or 0.08, 1)
    sortBtn.text:SetText("Sort: " .. D.SortLabel())
    u.off = math.max(0, math.min(u.off, math.max(0, #rows - D.LIST_ROWS)))
    for i, b in ipairs(listRows) do
        local r = rows[u.off + i]
        b.npc = r and r.npc or nil
        if r then
            b.lvl:SetText(lvlText(r))
            b.name:SetText(r.name)
            b.sub:SetText((r.zone ~= "" and (r.zone .. " - ") or "") .. string.format("%d kills", r.kills))
            b.val:SetText(r.avg and D.Money(r.avg) or "-")
            if u.sel == r.npc then b.sel:Show() else b.sel:Hide() end
            b:Show()
        else
            b:Hide()
        end
    end
    if #rows == 0 then
        emptyText:SetText(u.search and "No mob found." or "No drops saved yet. Every corpse you loot from now on lands here.")
        emptyText:Show()
    else
        emptyText:Hide()
    end
    if not u.sel and rows[1] then u.sel = rows[1].npc end
    paintDetail(u)
    noteText:SetText(D.note or HINT)
end

function D:Open(npc, key)
    if not win then build() end
    local u = uiState()
    win:Show()
    u.key = type(key) == "string" and key or nil
    if num(npc) then
        u.sel = npc
        u.doff = 0
        -- the mob must be in the list: drop a search that hides it
        local found = false
        for _, r in ipairs(D.Rows()) do if r.npc == npc then found = true; break end end
        if not found then u.search = nil; u.filter = "all"; if box then box:SetText("") end end
        local rows = D.Rows()
        for i, r in ipairs(rows) do if r.npc == npc then u.off = math.max(0, i - 1); break end end
    end
    D.note = nil
    D.Render()
end
function D:Close() if win then win:Hide() end end
function D:IsOpen() return win and win:IsShown() and true or false end
function D:Toggle() if D:IsOpen() then D:Close() else D:Open() end end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
OMQ:On("MOB_OPENED", function(npc) D.OnOpened(npc); if D:IsOpen() then D.Render() end end)
OMQ:On("MOB_LOOT", function(npc, id, n) D.OnLoot(npc, id, n); if D:IsOpen() then D.Render() end end)
OMQ:On("MOB_COIN", function(npc, c) D.OnCoin(npc, c) end)
OMQ:On("READY", function()
    local fine, err = pcall(D.Backfill)
    if not fine then OMQ:Error("drops backfill", err) end
end)

----------------------------------------------------------------------
-- Alt + left click (decision 1001): on the target portrait, on a corpse or on a living mob in the world, opens the
-- window for that mob. A left click in the world targets the mob or corpse (PLAYER_TARGET_CHANGED with Alt held);
-- a click on the mob that is already the target only reaches WorldFrame's OnMouseUp (the mouseover unit). Only
-- creatures I can attack or that are dead, so Alt on quest givers and vendors stays with the quest Alt loop.
----------------------------------------------------------------------
D.ALT_GAP = 0.4
local lastAlt, lastAltAt = nil, -10
local function altDown() return IsAltKeyDown and call(IsAltKeyDown) and true or false end
local function nowT() return GetTime and call(GetTime) or 0 end
function D.UnitNpc(unit)
    if not (UnitExists and call(UnitExists, unit)) then return nil end
    if UnitIsPlayer and call(UnitIsPlayer, unit) then return nil end
    local MG = OMQ.MobGold
    local npc = MG and MG.NpcOf and MG.NpcOf(call(UnitGUID, unit))
    if not num(npc) then return nil end
    local dead = UnitIsDead and call(UnitIsDead, unit)
    local foe = UnitCanAttack and call(UnitCanAttack, "player", unit)
    if not (dead or foe) then return nil end
    return npc
end
function D.AltOpen(unit)
    if not altDown() then return false end
    local npc = D.UnitNpc(unit)
    if not npc then return false end
    local t = nowT()
    if npc == lastAlt and t - lastAltAt < D.ALT_GAP then return false end
    lastAlt, lastAltAt = npc, t
    local n = call(UnitName, unit)
    local MG = OMQ.MobGold
    local names = MG and MG.DB and MG.DB().names
    if str(n) and type(names) == "table" and not names[npc] then names[npc] = n end
    D:Open(npc)
    return true
end
function D.HookAltClicks()
    if D._altHooked then return end
    D._altHooked = true
    if TargetFrame and TargetFrame.HookScript then
        TargetFrame:HookScript("OnMouseUp", function(_, btn) if btn == "LeftButton" then D.AltOpen("target") end end)
    end
    if WorldFrame and WorldFrame.HookScript then
        WorldFrame:HookScript("OnMouseUp", function(_, btn) if btn == "LeftButton" then D.AltOpen("mouseover") end end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:SetScript("OnEvent", function() D.AltOpen("target") end)
    D._altFrame = f
end
OMQ:On("READY", function()
    local fine, err = pcall(D.HookAltClicks)
    if not fine then OMQ:Error("drops alt click", err) end
end)

OMQ:RegisterCommand("drops", function(arg)
    local id = tonumber(arg or "")
    D:Open(id)
end, "Mob Drops: what every mob dropped for me (saved only on this PC)")
