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

D.LIST_ROWS = 14
D.DROP_ROWS = 14
D.TILES = 3               -- decision 1010: value per kill (vendor), value per kill (ah), count / kills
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
    local e = { o = 0, c = 0, l = 0, k = 0, n = 0, kc = 0, items = {} }
    if type(s) ~= "string" then return e end
    local head, rest = s:match("^([^|]*)|?(.*)$")
    local f = {}
    for v in ((head or "") .. ":"):gmatch("(%w*):") do f[#f + 1] = v end
    e.o, e.c, e.l = d36(f[1]), d36(f[2]), d36(f[3])
    -- since the coin row (MadDadVibe 2026-12-25): corpses with coins, corpses opened, coins (all counted from then on)
    e.k, e.n, e.kc = d36(f[4]), d36(f[5]), d36(f[6])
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
    local head = b36(e.o) .. ":" .. b36(e.c) .. ":" .. b36(e.l)
    if (e.n or 0) > 0 then head = head .. ":" .. b36(e.k or 0) .. ":" .. b36(e.n) .. ":" .. b36(e.kc or 0) end
    return head .. "|" .. table.concat(parts, ",")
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
    d.dads = d.dads or {}      -- sync (decision 1002): [account] = { name, t, known, m = { [npc] = "o:0:0|items" } }
    d.chg = d.chg or {}        -- my mobs changed since my last send
    d.mrev = d.mrev or {}      -- [npc] = my revision of its last change
    d.rev = d.rev or 0
    if not d.syncInit then     -- what was saved before the sync goes out once
        d.syncInit = true
        for npc in pairs(d.m) do d.chg[npc] = true end
    end
    return d
end
D.DB = db
local allCache = {}
function D._Reset() cache = {}; allCache = {} end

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
    local d = db()
    if e then d.m[npc] = D.Encode(e) end
    d.chg[npc] = true
    allCache[npc] = nil
    D.dirty = true
end

function D.OnOpened(npc)
    if not num(npc) then return end
    local e = entry(npc)
    e.o = e.o + 1
    e.n = (e.n or 0) + 1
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
    c = math.floor(c + 0.5)
    e.c = e.c + c
    if (e.n or 0) > 0 then e.k, e.kc = (e.k or 0) + 1, (e.kc or 0) + c end
    save(npc)
end
function D.Forget(npc)
    local d = db()
    d.m[npc] = nil
    cache[npc] = nil
    for _, dad in pairs(d.dads) do if type(dad.m) == "table" then dad.m[npc] = nil end end
    d.chg[npc] = true          -- the dads remove my part too
    allCache[npc] = nil
    D.dirty = true
end

-- my drops plus the last state every dad sent: { o, items = { [id] = { t, p } }, mine = my entry or nil }
function D.All(npc)
    local a = allCache[npc]
    if a then return a end
    local mine = D.Entry(npc)
    a = { o = mine and mine.o or 0, items = {}, mine = mine, dads = 0 }
    local function add(e)
        for id, it in pairs(e.items) do
            local x = a.items[id]
            if not x then x = { t = 0, p = 0 }; a.items[id] = x end
            x.t, x.p = x.t + it.t, x.p + it.p
        end
    end
    if mine then add(mine) end
    for _, dad in pairs(db().dads) do
        local s = type(dad.m) == "table" and dad.m[npc]
        if s then
            local e = D.Decode(s)
            a.o = a.o + e.o
            a.dads = a.dads + 1
            add(e)
        end
    end
    if a.o == 0 and not mine and a.dads == 0 then return nil end
    allCache[npc] = a
    return a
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
-- "5 kills (2/5 mine)" (MadDadVibe 2026-12-25): all kills of me and the dads, my part of them
function D.KillText(npc, kills)
    local MG = OMQ.MobGold
    local mine
    if MG and MG.Own then mine = select(2, call(MG.Own, npc)) end
    mine = num(mine) and mine or 0
    kills = kills or select(2, D.Gold(npc))
    return string.format("%d %s (%d/%d mine)", kills, kills == 1 and "kill" or "kills", math.min(mine, kills), kills)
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
    local all = D.All(npc)
    local m = mobData(npc)
    local X = dex()
    local avg, kills = D.Gold(npc)
    local n = 0
    for _ in pairs(all and all.items or {}) do n = n + 1 end
    local zone = m and m.place and X.PlaceName and call(X.PlaceName, m.place) or nil
    return { npc = npc, name = D.Name(npc), lo = m and m.lo or 0, hi = m and m.hi or 0, rk = m and m.rk or 0,
             zone = zone or "", kills = math.max(kills, 0), opened = all and all.o or 0, myOpened = e and e.o or 0, avg = avg, last = e and e.l or 0,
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
    for _, dad in pairs(db().dads) do
        for npc in pairs(type(dad.m) == "table" and dad.m or {}) do if type(npc) == "number" then try(npc) end end
    end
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
    local e = D.All(npc)
    local out = {}
    local loot = D.BossLoot(npc, key or uiState().key)
    local isLoot = {}
    for _, id in ipairs(loot or {}) do isLoot[id] = true end
    local o = math.max(e and e.o or 0, 1)
    local function add(id, it)
        local info = itemInfo(id)
        local v, kind = D.Value(id, info)
        local P = OMQ.Prices
        local ah = P and P.Auction and call(P.Auction, id)
        out[#out + 1] = { id = id, t = it.t, p = it.p, chance = math.min(1, it.t / o), per = it.t > 0 and it.p / it.t or 0,
                          value = v, kind = kind, info = info, boss = isLoot[id] or nil,
                          vendor = info and info.sell or nil, ah = num(ah) and ah > 0 and ah or nil }
    end
    for id, it in pairs(e and e.items or {}) do add(id, it) end
    for id in pairs(isLoot) do if not (e and e.items[id]) then add(id, { t = 0, p = 0 }) end end
    local coin = D.CoinRow(npc)
    table.sort(out, function(a, b)
        if (a.boss or false) ~= (b.boss or false) then return a.boss == true end
        if a.t ~= b.t then return a.t > b.t end
        return a.id < b.id
    end)
    if coin then table.insert(out, 1, coin) end
    return out, loot ~= nil
end

-- the coins of a mob as the first drop row (MadDadVibe 2026-12-25: "Raw Currency Drops mit in die drops liste"):
-- only my own corpses (the sync carries no coins). Seen / chance / per drop count from this version on (corpses
-- with coins of the corpses opened since); older coins only give the average per corpse.
D.COIN_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
function D.CoinRow(npc)
    local e = D.Entry(npc)
    if not (e and e.c > 0) then return nil end
    local row = { id = 0, coin = true, kind = "coin", info = { name = "Coins", icon = D.COIN_ICON, q = 1 } }
    if e.k > 0 and e.n > 0 then
        row.t, row.p = e.k, e.kc
        row.chance = math.min(1, e.k / e.n)
        row.per = e.kc / e.k
        row.vendor = row.per
    else
        row.t, row.p, row.chance, row.per = 0, 0, 0, 0
        row.vendor = e.c / math.max(e.o, 1)
        row.old = true
    end
    return row
end

-- fix 1014: what the AH prices add to the vendor value per kill: per item (counted price - vendor price) x pieces
-- per opened corpse of all of us (MG.Price picks one price per item); nil = no drops known for the mob
function D.AHExtra(npc)
    local e = D.All(npc)
    local MG = OMQ.MobGold
    if not (e and e.o > 0 and MG and MG.Price) then return nil end
    local x = 0
    for id, it in pairs(e.items) do
        local v, a = MG.Price(id)
        if num(v) and num(a) and a > v and it.p > 0 then x = x + (a - v) * it.p / e.o end
    end
    return x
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
local W, H = 1040, 600
local LIST_W, ROW_H, DROP_H = 400, 34, 22
local win, box, listRows, dropRows, sortBtn, model, info, tiles, noteText, dropHead, emptyText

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
    if d.coin then
        GameTooltip:SetText("Coins")
        GameTooltip:AddLine(d.old and "Average per corpse you opened. Seen and chance count from now on."
            or "Corpses with coins of the corpses you opened, coins per corpse with coins.", 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(d.id) else GameTooltip:SetHyperlink("item:" .. d.id) end
    GameTooltip:Show()
end
local function dropClick(self)
    local d = self.d
    if not d or d.coin then return end
    local link = d.info and d.info.link
    if not link then local i = itemInfo(d.id); link = i and i.link end
    if link and HandleModifiedItemClick then call(HandleModifiedItemClick, link) end
end

-- the look of the Flip Report (decision 1010, MadDadVibe: "visuell eher richtung flip report")
local TITLE_FONT, BODY_FONT = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
local TGOLD = { 1, 0.82, 0 }
local SAND = { 0.91, 0.85, 0.69 }
local DIM = { 0.73, 0.68, 0.59 }
local EDGE = { 0.54, 0.43, 0.17 }
local function tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
local function flat(parent, layer, r, g, b, a) return tex(parent, layer or "BACKGROUND", r, g, b, a) end
local function text(parent, size, c, x, y, w, file, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if fs.SetFont then pcall(fs.SetFont, fs, file or BODY_FONT, size or 11, flags or "") end
    fs:SetJustifyH("LEFT")
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if x then fs:SetPoint("TOPLEFT", x, y) end
    if w then fs:SetWidth(w) end
    return fs
end
-- a dark box with a thin brown-gold edge
local function panel(parent, x, y, w, h)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(w, h); b:SetPoint("TOPLEFT", x, -y)
    local bg = tex(b, "BACKGROUND", 0.09, 0.067, 0.04, 1); bg:SetAllPoints()
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local l = tex(b, "BORDER", 0.29, 0.23, 0.1, 1)
        l:SetPoint(p[1]); l:SetPoint(p[2])
        if p[3] then l:SetWidth(1) else l:SetHeight(1) end
    end
    return b
end
local function button(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = flat(b, "BACKGROUND", 0.165, 0.125, 0.078, 1); b.bg:SetAllPoints()
    b.hl = flat(b, "HIGHLIGHT", 1, 1, 1, 0.08); b.hl:SetAllPoints()
    b.text = text(b, 11, SAND); b.text:SetPoint("CENTER"); b.text:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- the drop table: x and width of each column inside the drops panel
local COLS = { name = { 34, 196 }, seen = { 236, 40 }, bar = { 280, 0 }, pct = { 322, 52 }, per = { 378, 44 },
               vendor = { 426, 80 }, ah = { 510, 80 } }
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
    local bg = tex(win, "BACKGROUND", 0.059, 0.047, 0.035, 0.98); bg:SetAllPoints()
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
        local l = tex(win, "BORDER", EDGE[1], EDGE[2], EDGE[3], 1); l:SetPoint(p[1]); l:SetPoint(p[2]); l:SetHeight(2)
    end
    for _, p in ipairs({ { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local l = tex(win, "BORDER", EDGE[1], EDGE[2], EDGE[3], 1); l:SetPoint(p[1]); l:SetPoint(p[2]); l:SetWidth(2)
    end
    -- the head strip
    local strip = tex(win, "BACKGROUND", 0.165, 0.125, 0.078, 1)
    strip:SetPoint("TOPLEFT", 2, -2); strip:SetPoint("TOPRIGHT", -2, -2); strip:SetHeight(44)
    local icon = win:CreateTexture(nil, "ARTWORK"); icon:SetSize(30, 30); icon:SetPoint("TOPLEFT", 14, -9)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
    local title = text(win, 20, TGOLD, 52, -14, nil, TITLE_FONT); title:SetText("Mob Drops")
    noteText = text(win, 11, DIM); noteText:SetPoint("TOPRIGHT", -48, -18); noteText:SetJustifyH("RIGHT"); noteText:SetWidth(520)
    local x = CreateFrame("Button", nil, win)
    x:SetSize(24, 22); x:SetPoint("TOPRIGHT", -12, -12)
    x.bg = tex(x, "BACKGROUND", 0.35, 0.08, 0.03, 1); x.bg:SetAllPoints()
    x.hl = x:CreateTexture(nil, "HIGHLIGHT"); x.hl:SetAllPoints(); x.hl:SetColorTexture(1, 1, 1, 0.12)
    x.text = text(x, 13, { 1, 0.81, 0.69 }); x.text:SetPoint("CENTER"); x.text:SetText("x")
    x:SetScript("OnClick", function() D:Close() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestMobDrops") end

    -- search and sort
    box = CreateFrame("EditBox", nil, win)
    box:SetSize(LIST_W - 158, 22)
    box:SetPoint("TOPLEFT", 16, -56)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(8, 6, 0, 0)
    local bbg = flat(box, "BACKGROUND", 0.09, 0.067, 0.04, 1); bbg:SetAllPoints()
    local bl = tex(box, "BORDER", 0.29, 0.23, 0.1, 1); bl:SetPoint("BOTTOMLEFT"); bl:SetPoint("BOTTOMRIGHT"); bl:SetHeight(1)
    box.hint = text(box, 11, DIM); box.hint:SetPoint("LEFT", 8, 0); box.hint:SetText("Search a mob ...")
    box:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        if t == "" then self.hint:Show() else self.hint:Hide() end
        D.SetSearch(t)
    end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    sortBtn = button(win, 150, 22, "", function() D.NextSort() end)
    sortBtn:SetPoint("TOPLEFT", 16 + LIST_W - 150, -56)

    -- left: the mobs
    local lp = panel(win, 16, 86, LIST_W, H - 102)
    listRows = {}
    for i = 1, D.LIST_ROWS do
        local r = CreateFrame("Button", nil, lp)
        r:SetSize(LIST_W - 8, ROW_H)
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
        r.sel = flat(r, "BACKGROUND", TGOLD[1], TGOLD[2], TGOLD[3], 0.13); r.sel:SetAllPoints()
        r.hl = flat(r, "HIGHLIGHT", 1, 1, 1, 0.05); r.hl:SetAllPoints()
        r.lvl = text(r, 11, DIM, 2, -11, 34); r.lvl:SetJustifyH("CENTER")
        r.name = text(r, 12, SAND, 40, -4, 190)
        r.sub = text(r, 10, DIM, 40, -19, 190)
        -- value per kill (vendor) and (ah) side by side (MadDadVibe 2026-12-25), small caption below each
        r.val = text(r, 12, TGOLD, 232, -4, 76); r.val:SetJustifyH("RIGHT")
        r.ah = text(r, 12, { 0.5, 0.78, 1 }, 312, -4, 76); r.ah:SetJustifyH("RIGHT")
        r.valK = text(r, 9, DIM, 232, -20, 76, nil); r.valK:SetJustifyH("RIGHT"); r.valK:SetText("vendor")
        r.ahK = text(r, 9, DIM, 312, -20, 76, nil); r.ahK:SetJustifyH("RIGHT"); r.ahK:SetText("ah")
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, btn)
            if not self.npc then return end
            if btn == "RightButton" then D.RightClick(self.npc) else D.Select(self.npc) end
        end)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, d) D.ScrollList(-d) end)
        listRows[i] = r
    end
    emptyText = text(lp, 11, DIM, 12, -12, LIST_W - 24)
    if emptyText.SetWordWrap then emptyText:SetWordWrap(true) end

    -- right: the chosen mob
    local x0 = 16 + LIST_W + 10
    local rw = W - x0 - 16
    local hero = panel(win, x0, 56, rw, 150)
    model = CreateFrame("PlayerModel", nil, hero)
    model:SetSize(130, 130)
    model:SetPoint("TOPLEFT", 10, -10)
    local mbg = tex(hero, "BORDER", 0.04, 0.03, 0.02, 1); mbg:SetPoint("TOPLEFT", model); mbg:SetPoint("BOTTOMRIGHT", model)
    info = {}
    info.name = text(hero, 22, TGOLD, 154, -14, rw - 168, TITLE_FONT)
    info.line = text(hero, 11, DIM, 156, -46, rw - 170)
    tiles = {}
    local swatch = { { 0.35, 0.29, 0.16 }, { 0.16, 0.23, 0.35 }, { 0.16, 0.35, 0.16 }, { 0.35, 0.16, 0.16 } }
    local tw = math.floor((rw - 154 - 10 - (D.TILES - 1) * 8) / D.TILES)
    for i = 1, D.TILES do
        local t = CreateFrame("Frame", nil, hero)
        t:SetSize(tw, 52)
        t:SetPoint("TOPLEFT", 154 + (i - 1) * (tw + 8), -84)
        t.bg = flat(t, "BACKGROUND", 0.059, 0.047, 0.035, 1); t.bg:SetAllPoints()
        local c = swatch[i]
        t.sw = tex(t, "ARTWORK", c[1], c[2], c[3], 1); t.sw:SetSize(4, 52); t.sw:SetPoint("LEFT", 0, 0)
        t.v = text(t, 17, { 1, 1, 1 }, 12, -8, tw - 16)
        t.k = text(t, 10, DIM, 12, -32, tw - 16)
        tiles[i] = t
    end
    local dp = panel(win, x0, 216, rw, H - 232)
    dropHead = text(dp, 14, SAND, 12, -10, rw - 24, TITLE_FONT)
    local hdr = { { "Item", COLS.name[1] }, { "Seen", COLS.seen[1] }, { "Chance", COLS.bar[1] }, { "Per drop", COLS.per[1] },
                  { "Value (vendor)", COLS.vendor[1] }, { "Value (AH)", COLS.ah[1] } }
    for _, h in ipairs(hdr) do
        local f = text(dp, 10, DIM, h[2], -36)
        f:SetText(h[1])
    end
    local line = tex(dp, "BORDER", 0.29, 0.23, 0.1, 1); line:SetPoint("TOPLEFT", 10, -50); line:SetPoint("TOPRIGHT", -10, -50); line:SetHeight(1)
    dropRows = {}
    for i = 1, D.DROP_ROWS do
        local r = CreateFrame("Button", nil, dp)
        r:SetSize(rw - 16, DROP_H)
        r:SetPoint("TOPLEFT", 8, -54 - (i - 1) * DROP_H)
        if i % 2 == 0 then r.stripe = flat(r, "BACKGROUND", 1, 1, 1, 0.025); r.stripe:SetAllPoints() end
        r.hl = flat(r, "HIGHLIGHT", 1, 1, 1, 0.06); r.hl:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 4, 0)
        r.name = text(r, 11, nil, COLS.name[1] - 8, -5, COLS.name[2])
        r.seen = text(r, 11, SAND, COLS.seen[1] - 8, -5, COLS.seen[2])
        r.bar = tex(r, "ARTWORK", 0.78, 0.58, 0, 1); r.bar:SetPoint("LEFT", COLS.bar[1] - 8, 0); r.bar:SetHeight(6)
        r.pct = text(r, 11, SAND, COLS.pct[1] - 8, -5, COLS.pct[2])
        r.per = text(r, 11, SAND, COLS.per[1] - 8, -5, COLS.per[2])
        r.val = text(r, 11, TGOLD, COLS.vendor[1] - 8, -5, COLS.vendor[2])
        r.ah = text(r, 11, { 0.5, 0.78, 1 }, COLS.ah[1] - 8, -5, COLS.ah[2])
        r:SetScript("OnEnter", dropTip)
        r:SetScript("OnLeave", untip)
        r:SetScript("OnClick", dropClick)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, d) D.ScrollDrops(-d) end)
        dropRows[i] = r
    end
    D._frames = { list = listRows, drops = dropRows, box = box, sort = sortBtn, tiles = tiles }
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

-- the main values of a mob (decision 1010): value per kill (vendor), value per kill (ah), count / kills
-- (count = the kills of everybody's data, kills = mine)
function D.Stats(npc)
    local MG = OMQ.MobGold
    local avg, n = D.Gold(npc)
    local ah
    if MG and MG.GetAH then ah = call(MG.GetAH, npc) end
    local mine
    if MG and MG.Own then mine = select(2, call(MG.Own, npc)) end
    mine = num(mine) and mine or 0
    return {
        { "Value per kill (vendor)", avg and D.Money(avg) or "-" },
        { "Value per kill (ah)", num(ah) and D.Money(ah) or "-" },
        { "Count / Kills", string.format("%d / %d", n or 0, math.min(mine, n or 0)) },
    }
end

local function paintDetail(u)
    local npc = u.sel
    local r = npc and D.Row(npc)
    local drops, boss = {}, false
    if npc then drops, boss = D.Drops(npc) end
    D._drops = drops
    if not r then
        call(model.ClearModel, model)
        info.name:SetText(""); info.line:SetText("")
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
    local vals = D.Stats(npc)
    for i, t in ipairs(tiles) do
        local v = vals[i]
        if v then t.v:SetText(v[2]); t.k:SetText(v[1]); t:Show() else t:Hide() end
    end
    if boss then
        local n, got = 0, 0
        for _, d in ipairs(drops) do if d.boss then n = n + 1; if d.t > 0 then got = got + 1 end end end
        dropHead:SetText(string.format("Boss loot: %d possible, %d dropped so far", n, got))
    else
        local ni = #drops - ((drops[1] and drops[1].coin) and 1 or 0)
        dropHead:SetText(#drops > 0 and string.format("Drops (%d %s)", ni, ni == 1 and "item" or "items") or "No drops seen yet")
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
            if d.coin and d.old then
                row.seen:SetText("-"); row.bar:Hide(); row.pct:SetText("-"); row.per:SetText("")
            elseif d.coin then
                row.seen:SetText(d.t .. "x")
                row.bar:SetWidth(math.max(1, math.floor(40 * d.chance + 0.5))); row.bar:Show()
                row.pct:SetText(string.format("%.1f %%", d.chance * 100))
                row.per:SetText("")
            elseif d.t > 0 then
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
            if row.name.SetAlpha then row.name:SetAlpha((d.t > 0 or d.coin) and 1 or 0.6) end
            if d.kind == "quest" then
                row.val:SetText("-"); row.ah:SetText("-")
            elseif d.coin then
                row.val:SetText(D.Money(d.vendor)); row.ah:SetText("-")
            else
                row.val:SetText(d.vendor and D.Money(d.vendor) or "?")
                row.ah:SetText(d.ah and D.Money(d.ah) or "-")
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

function D.Render()
    if not (win and win:IsShown()) then return end
    local u = uiState()
    u.filter, u.only = "all", true          -- decision 1010: always all mobs, only with drops (no switches)
    local rows = D.Rows()
    D._rows = rows
    sortBtn.text:SetText("Sort: " .. D.SortLabel())
    u.off = math.max(0, math.min(u.off, math.max(0, #rows - D.LIST_ROWS)))
    for i, b in ipairs(listRows) do
        local r = rows[u.off + i]
        b.npc = r and r.npc or nil
        if r then
            b.lvl:SetText(lvlText(r))
            b.name:SetText(r.name)
            local _, mine = nil, 0
            local MG = OMQ.MobGold
            if MG and MG.Own then mine = select(2, call(MG.Own, r.npc)) or 0 end
            b.sub:SetText((r.zone ~= "" and (r.zone .. " - ") or "") .. string.format("%d / %d", r.kills, math.min(mine, r.kills)))
            b.val:SetText(r.avg and D.Money(r.avg) or "-")
            local ah = MG and MG.GetAH and call(MG.GetAH, r.npc)
            b.ah:SetText(num(ah) and D.Money(ah) or "-")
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
    noteText:SetText(D.note or "")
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
-- Sync between the dads (decision 1002, MadDadVibe 2026-12-25: "sync bauen"; replaces "only local" of 989)
--   * Each dad sends only his OWN drops, per mob its whole last state (corpses opened, per item times + pieces; no
--     coins, no dates), and only the mobs that changed since his last send. The receiver keeps per dad (account id
--     of the Gold per mob sync, the same for all his characters) the last state of each mob and replaces it, so
--     nothing counts twice. The window adds all dads up: chance = drops / corpses opened by all of us.
--   * Revisions: each send of mine raises my revision by one, each mob remembers the revision of its last change.
--     A receiver keeps per dad the revision he has without a gap (known); his ask (MK, after login) lists them, and
--     each dad answers only with the mobs changed after that, never with everything again.
--   * MD|proto|account|from|to|last|entries, entries ";"-separated: "npc:opened:id.times.pieces/..." (base 36),
--     a mob too long for one message goes on in the next as "+npc:items", "npc:0:" removes my mob (forgotten).
--     MK|proto|account|"account=rev,..." = an ask. Guild and group, one message every 1.5 s, paused in combat.
----------------------------------------------------------------------
D.SYNC_GAP = 2 * 60      -- fix 1006: was 15 minutes
D.ASK_GAP = 10 * 60      -- one answer per asking dad at most this often
D.FIRST = 25
D.TICK = 1.5
D.queue = {}
local lastSync, answered = nil, {}
local function myId() local MG = OMQ.MobGold; return MG and MG.DB and MG.DB().id end
function D.Enabled()
    local MG = OMQ.MobGold
    if not (MG and MG.Enabled) then return false end
    return MG.Enabled()
end
local function nowS() return GetTime and call(GetTime) or 0 end

-- one mob as entry text, items split into chunks that fit "room"
local function itemParts(e)
    local ids, out = {}, {}
    for id in pairs(e and e.items or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local it = e.items[id]
        out[#out + 1] = b36(id) .. "." .. b36(it.t) .. "." .. b36(it.p)
    end
    return out
end
-- the messages (bodies) for a list of my mobs between revisions from..to
function D.Pack(list, from, to)
    local acc = myId() or "?"
    local room = 255 - #(OMQ.Encode("MD", OMQ.protocol, acc, b36(from), b36(to), "1", "") or string.rep("x", 60))
    local msgs, cur, len = {}, {}, 0
    local function flush() if #cur > 0 then msgs[#msgs + 1] = table.concat(cur, ";"); cur, len = {}, 0 end end
    local function put(txt)
        if len + #txt + (#cur > 0 and 1 or 0) > room then flush() end
        cur[#cur + 1] = txt
        len = len + #txt + (#cur > 1 and 1 or 0)
    end
    for _, npc in ipairs(list) do
        local e = D.Entry(npc)
        local head = b36(npc) .. ":" .. b36(e and e.o or 0) .. ":"
        local parts = e and itemParts(e) or {}
        local txt, first = head, true
        for _, p in ipairs(parts) do
            local add = (txt:sub(-1) == ":" and "" or "/") .. p
            if #txt + #add > room - 2 then
                put(txt)
                txt = "+" .. b36(npc) .. ":"
                add = p
                first = false
            end
            txt = txt .. add
        end
        put(txt)
    end
    flush()
    return msgs
end
local function queueMsgs(list, from, to, why)
    local acc = myId()
    if not acc then return 0 end
    local bodies = D.Pack(list, from, to)
    for i, b in ipairs(bodies) do
        D.queue[#D.queue + 1] = { t = "MD", f = { acc, b36(from), b36(to), i == #bodies and "1" or "0", b } }
    end
    return #bodies
end
-- send what changed since my last send
function D.Share(why)
    if not D.Enabled() then return 0 end
    local d = db()
    local list = {}
    for npc in pairs(d.chg) do if type(npc) == "number" then list[#list + 1] = npc end end
    if #list == 0 then return 0 end
    table.sort(list)
    d.rev = d.rev + 1
    for _, npc in ipairs(list) do d.mrev[npc] = d.rev end
    d.chg = {}
    lastSync = nowS()
    return queueMsgs(list, d.rev, d.rev, why)
end
-- my ask: per dad the revision I have without a gap
function D.Ask()
    if not D.Enabled() then return end
    local acc = myId()
    if not acc then return end
    local parts, len = {}, 0
    for id, dad in pairs(db().dads) do
        local t = tostring(id) .. "=" .. b36(dad.known or 0)
        if len + #t + 1 > 200 then break end
        parts[#parts + 1] = t
        len = len + #t + 1
    end
    D.queue[#D.queue + 1] = { t = "MK", f = { acc, table.concat(parts, ",") } }
end

local function trusted(channel)
    return channel == "GUILD" or channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" or channel == "SIM"
end
local function addItems(e, txt)
    for id, t, p in (txt or ""):gmatch("(%w+)%.(%w+)%.(%w+)") do
        local k = d36(id)
        local it = e.items[k]
        if not it then it = { t = 0, p = 0 }; e.items[k] = it end
        it.t, it.p = it.t + d36(t), it.p + d36(p)
    end
end
function D.OnData(fields, sender, channel)
    if not (D.Enabled() and trusted(channel)) then return end
    local acc, from, to, last, body = fields[1], d36(fields[2]), d36(fields[3]), fields[4], fields[5]
    if not (str(acc) and type(body) == "string") or acc == myId() then return end
    local d = db()
    local dad = d.dads[acc]
    if not dad then dad = { m = {}, known = 0 }; d.dads[acc] = dad end
    dad.m = type(dad.m) == "table" and dad.m or {}
    dad.name, dad.t = tostring(sender or "?"), stamp()
    for ent in body:gmatch("[^;]+") do
        local more, a, rest = ent:match("^(%+?)(%w+):(.*)$")
        local npc = a and d36(a)
        local o, items = (rest or ""):match("^(%w*):?(.*)$")
        if more == "+" then o, items = nil, rest end
        if npc and npc > 0 then
            if more == "+" then
                local e = D.Decode(dad.m[npc])
                addItems(e, items)
                dad.m[npc] = D.Encode(e)
            elseif d36(o) <= 0 then
                dad.m[npc] = nil
            else
                local e = { o = d36(o), c = 0, l = 0, items = {} }
                addItems(e, items)
                dad.m[npc] = D.Encode(e)
            end
            allCache[npc] = nil
        end
    end
    if last == "1" and from <= (dad.known or 0) + 1 and to > (dad.known or 0) then dad.known = to end
    if D:IsOpen() then D.Render() end
end
function D.OnAsk(fields, sender, channel)
    if not (D.Enabled() and trusted(channel)) then return end
    local acc, list = fields[1], fields[2] or ""
    local me = myId()
    if not (str(acc) and me) or acc == me then return end
    local t = nowS()
    if answered[acc] and t - answered[acc] < D.ASK_GAP then return end
    local known = 0
    for id, r in list:gmatch("([^=,]+)=(%w+)") do if id == me then known = d36(r) end end
    local d = db()
    if known >= d.rev then return end
    answered[acc] = t
    local mobs = {}
    for npc, r in pairs(d.mrev) do if r > known then mobs[#mobs + 1] = npc end end
    table.sort(mobs)
    if #mobs == 0 then return end
    queueMsgs(mobs, known + 1, d.rev, "ask")
end

-- one message per tick through the Gold per mob sender (fix 1006): its messages go first, a throttled message is
-- sent again (before it was lost), both share one pace so together they stay under the game's limit
function D.Tick()
    if #D.queue == 0 then return end
    local MG = OMQ.MobGold
    if not (MG and MG.SendItem) or MG.Busy() or #MG.queue > 0 then return end
    local item = D.queue[1]
    local text = OMQ.Encode(item.t, OMQ.protocol, unpack(item.f))
    if not text or MG.SendItem(item, text) then table.remove(D.queue, 1) end
end
function D.SyncLines()
    local d = db()
    local mine, chg = 0, 0
    for _ in pairs(d.m) do mine = mine + 1 end
    for _ in pairs(d.chg) do chg = chg + 1 end
    local L = { string.format("drops sync %s: %d own mobs, revision %d, %d changed not sent yet, %d messages waiting",
        D.Enabled() and "on" or "off", mine, d.rev, chg, #D.queue) }
    for id, dad in pairs(d.dads) do
        local n = 0
        for _ in pairs(type(dad.m) == "table" and dad.m or {}) do n = n + 1 end
        L[#L + 1] = string.format("  %s (%s): %d mobs, revision %d, last %s", tostring(dad.name), tostring(id), n,
            dad.known or 0, date and date("%d.%m. %H:%M", dad.t or 0) or "")
    end
    return L
end
function D.Periodic()
    if lastSync and nowS() - lastSync < D.SYNC_GAP then return end
    D.Share("15 min")
    lastSync = nowS()
end
OMQ:RegisterMessage("MD", D.OnData)
OMQ:RegisterMessage("MK", D.OnAsk)
OMQ:On("READY", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(D.FIRST, function() pcall(D.Ask); pcall(D.Share, "login") end)
    end
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(D.TICK, function()
            local ok, err = pcall(D.Tick)
            if not ok then OMQ:Error("drops sync", err) end
        end)
        C_Timer.NewTicker(60, function() pcall(D.Periodic) end)
    end
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "GROUP_JOINED")
    f:SetScript("OnEvent", function() pcall(D.Share, "group") end)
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
    if (arg or ""):lower():match("^%s*sync") then
        for _, l in ipairs(D.SyncLines()) do print("  " .. l) end
        return
    end
    local id = tonumber(arg or "")
    D:Open(id)
end, "Mob Drops: what every mob dropped for me (saved only on this PC)")
