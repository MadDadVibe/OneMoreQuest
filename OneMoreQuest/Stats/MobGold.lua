-- One More Quest: gold per mob for every kill (decision 987).
--   * Every mob I loot counts, everywhere (open world, dungeons, raids, also in a group): its worth is the coins I
--     get from it (in a group my share of the split coins) plus the vendor price of the items I loot from it, the
--     price taken at loot time. Quest items count nothing. Which items dropped is NOT kept, only kills and copper.
--   * Solo (not in a group) outside instances my own kills (me or my pet, PARTY_KILL) count too when the corpse has
--     nothing to loot (MadDadVibe 2026-12-25); in a group and in instances only the corpses I open count, because
--     the game does not say who would have looted an empty corpse.
--   * A loot window opened right after a cast of mine (skinning, herbs, mining, pick pocket) is not mob loot. A corpse
--     counts once (opened again or skinned later: nothing more).
--   * Stored for good, account-wide (OMQDB.mobGold.own[npc] = { n = kills, c = copper }), the names the game showed me
--     in OMQDB.mobGold.names (the quick search finds mobs by name, MG.Find).
--   * Dads: each dad sends only his OWN values, per mob the average copper and the number of kills (GK over the
--     guild and the group), never values of others. The receiver keeps per dad (his account id, the same for all his
--     characters) only the LAST state of each mob and replaces it, so a value sent twice counts once. A mob's value
--     = the average weighted by kills over me and all dads (1 kill beside 100 counts about a hundredth).
--   * Sending: after login (only what changed since the last send, plus an ask GQ: the others send me everything
--     once), every 15 minutes what changed, on joining a group what changed. An ask is answered with everything at
--     most every 10 minutes. Paced, paused in combat.
--   * Decision 991: two values per mob, "Gold per kill (vendor)" (coins + vendor prices) and "Gold per kill (ah)"
--     (coins + per item the auction price when it is at least 10 % over the vendor price, greys always vendor), the
--     AH price taken at loot time too; GK entries carry both (npc:vendor:kills:ah). Fix 991: coins of a corpse are
--     taken until MG.COIN_TTL after the loot window closed (auto loot: the money can come after LOOT_CLOSED), the
--     loot is read at LOOT_READY and LOOT_OPENED, a coin slot without an amount splits equally, and only the
--     gathering / pick pocket spells (by name) skip a loot window, not any cast.
--   * Shown: two lines in the mob tooltip ("Gold per kill (vendor)/(ah): ..."), the Grind Run's / Goldgrind Check's kill value mixes
--     it in from MG.MIN kills (Grind.KillValue). /omq mobgold: status, top list, send, log.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local MG = {}
OMQ.MobGold = MG

MG.CAST_GAP = 0.5        -- seconds: a loot window this soon after my own gathering / pick pocket cast is not mob loot
MG.COIN_TTL = 3          -- fix 991: seconds after LOOT_CLOSED my money may still rise from its coins (auto loot)
MG.AH_OVER = 1.1         -- decision 991: the AH price counts when it is at least 10 % over the vendor price
-- decision 991 / fix 991: the spells whose loot window is no mob loot (skinning, herbs, mining, pick pocket), by name
MG.GATHER = { 8613, 8617, 8618, 10768, 2366, 2368, 3570, 11993, 2575, 2576, 3564, 10248, 921 }
MG.LOOT_TTL = 10         -- seconds: a "You receive loot" line belongs to an open of the last 10 s
MG.SEEN_TTL = 1800       -- seconds a corpse is remembered as counted
MG.SYNC_GAP = 2 * 60     -- seconds between two sends of what changed (fix 1006: was 15 minutes)
MG.RETRY_GAP = 3         -- seconds to wait after the game throttled a message (fix 1006)
MG.MAX_TRIES = 30
MG.FULL_GAP = 10 * 60    -- an ask (GQ) is answered with everything at most this often
MG.FIRST = 20            -- seconds after login: first send + ask
MG.TICK = 1.5            -- seconds between two sync messages
MG.MIN = 20              -- kills before the Grind Run mixes our value in
MG.LOG_MAX = 100

local PREFIX = "OMQG"         -- decision 1024: own prefix for gold + drops sync (the game throttles per prefix)
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(f, ...)
    if not ok or isSecret(a) then return nil end
    return a, b, c, d
end
local function now() return GetTime() end
local function stamp() return (time and time()) or 0 end

----------------------------------------------------------------------
-- Store
----------------------------------------------------------------------
local function b36(n)
    n = math.floor(math.max(0, n or 0) + 0.5)
    local digits, s = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    repeat local r = n % 36; s = digits:sub(r + 1, r + 1) .. s; n = math.floor(n / 36) until n == 0
    return s
end
MG.B36 = b36

local function db()
    OMQDB = OMQDB or {}
    local d = OMQDB.mobGold
    if type(d) ~= "table" then d = {}; OMQDB.mobGold = d end
    d.own = d.own or {}
    d.dads = d.dads or {}
    d.names = d.names or {}
    d.sent = d.sent or {}
    d.log = d.log or {}
    if not str(d.id) then
        -- my account id: the same for all my characters, so a dad never counts me twice
        d.id = b36(math.random(1, 2 ^ 30)) .. b36(math.random(1, 2 ^ 30))
    end
    return d
end
MG.DB = db

function MG.Log(fmt, ...)
    local ok, line = pcall(string.format, fmt, ...)
    if not ok then line = tostring(fmt) end
    local l = db().log
    l[#l + 1] = (date and date("%d.%m. %H:%M:%S ") or "") .. line
    while #l > MG.LOG_MAX do table.remove(l, 1) end
end

-- "Creature-0-1-2-3-3100-0000" -> 3100 (players, pets and objects: nil)
function MG.NpcOf(g)
    if not str(g) then return nil end
    local kind = g:match("^(%a+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(g:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end

local function own(npc)
    local o = db().own
    local m = o[npc]
    if not m then m = { n = 0, c = 0, a = 0 }; o[npc] = m end
    if m.a == nil then m.a = m.c end                 -- values from before decision 991: coins + vendor only
    return m
end
function MG.AddKill(npc) local m = own(npc); m.n = m.n + 1 end
-- c = copper by vendor prices, a = copper by AH prices (coins: the same; nil = c)
function MG.AddCopper(npc, c, a)
    if not num(c) then return end
    a = num(a) and a or c
    if c <= 0 and a <= 0 then return end
    local m = own(npc)
    m.c = m.c + math.max(c, 0); m.a = m.a + math.max(a, 0)
end
-- events for other modules (the Mob Drops window keeps the items): MOB_OPENED(npc, guid) once per counted corpse I
-- open, MOB_LOOT(npc, itemID, count) per item looted from it, MOB_COIN(npc, copper) my coins from it

-- the value of a mob: average copper per kill weighted over me and all dads, kills, how many of us have it;
-- ah = true: the AH value (decision 991)
local function value(npc, ah)
    local d = db()
    local n, c, who = 0, 0, 0
    local o = d.own[npc]
    if o and o.n > 0 then n, c, who = o.n, (ah and (o.a or o.c) or o.c), 1 end
    for _, dad in pairs(d.dads) do
        local e = dad.m and dad.m[npc]
        if e and num(e[2]) and e[2] > 0 then
            local avg = ah and (e[3] or e[1]) or e[1]
            n = n + e[2]; c = c + (avg or 0) * e[2]; who = who + 1
        end
    end
    if n <= 0 then return nil, 0, 0 end
    return c / n, n, who
end
function MG.Get(npc) return value(npc, false) end
-- fix 1014 (MadDadVibe 2026-12-25: Value per kill (ah) came out like (vendor)): the AH value saved at loot time misses
-- older kills, dads' values and prices scanned later. When the Mob Drops store knows the mob, the AH value is the
-- vendor value plus, per item, (counted price - vendor price) x pieces per corpse, with today's prices; each item counts
-- with one price only (MG.Price: the AH price when at least 10 % over vendor, greys and quest items never).
function MG.GetAH(npc)
    local D = OMQ.MobDrops
    local v, n, who = value(npc, false)
    if v and D and D.AHExtra then
        local ok, x = pcall(D.AHExtra, npc)
        if ok and num(x) then return v + x, n, who end
    end
    return value(npc, true)
end
-- my own value only
function MG.Own(npc)
    local o = db().own[npc]
    if not (o and o.n > 0) then return nil, 0 end
    return o.c / o.n, o.n
end

-- the name of a mob: the one the game showed me, else the WoWkedex data
function MG.Name(npc)
    local seen = db().names[npc]
    if str(seen) then return seen end
    local X = OMQ.Dex
    local m = X and X.Mob and X.Mob(npc)
    if m and X.Name then local n = X.Name(m); if str(n) then return n end end
    return nil
end
local function lower(s) return (s or ""):lower() end
-- mobs with a value whose name holds the text (seen name, German or English): { npc, name, avg, n, who }, most kills first
function MG.Find(text, limit)
    local q = lower(text):gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    if #q < 2 then return out end
    local d, X = db(), OMQ.Dex
    local done = {}
    local function try(npc)
        if done[npc] then return end
        done[npc] = true
        local names = { d.names[npc] }
        local m = X and X.Mob and X.Mob(npc)
        if m then names[#names + 1] = m.en; names[#names + 1] = m.de end
        -- fix 1011: the name the row shows (MG.Name: also the WoWkedex's seen name) is always searchable; a mob
        -- that only came from another dad's sync and has no German name in the data was shown in German but
        -- found only by its English name
        names[#names + 1] = MG.Name(npc)
        for _, nm in ipairs(names) do
            if str(nm) and lower(nm):find(q, 1, true) then
                local avg, n, who = MG.Get(npc)
                if avg then out[#out + 1] = { npc = npc, name = MG.Name(npc) or nm, avg = avg, n = n, who = who } end
                return
            end
        end
    end
    for npc in pairs(d.own) do try(npc) end
    for _, dad in pairs(d.dads) do for npc in pairs(dad.m or {}) do try(npc) end end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.npc < b.npc end)
    if limit then while #out > limit do table.remove(out) end end
    return out
end

----------------------------------------------------------------------
-- Counting
----------------------------------------------------------------------
MG.seen = {}             -- corpse guid -> { t, opened }
MG.lootSrc = {}          -- item id -> { { npc, t }, ... } from the open loot window
MG.coinSrc = {}          -- { { npc, c } } coins of the open loot window
MG.pend = {}             -- items the game has no price for yet: { npc, id, n }
local lootOpen, castAt, moneyLast = false, nil, nil

local function prune()
    local t = now()
    for g, s in pairs(MG.seen) do if t - s.t > MG.SEEN_TTL then MG.seen[g] = nil end end
end
local function inGroup()
    local n = call(GetNumGroupMembers)
    return num(n) and n > 0
end
local function inInstance()
    local inside = call(IsInInstance)
    return inside == true
end
local function myGuid() local m = OMQ:GetSelf(); return m and m.guid end

local function learnName(guid, npc)
    for _, u in ipairs({ "target", "mouseover", "focus" }) do
        local g = call(UnitGUID, u)
        if str(g) and g == guid then
            local n = call(UnitName, u)
            if str(n) then db().names[npc] = n end
            return
        end
    end
end

-- a kill: solo and outside instances mine and my pet's count at once (also when the corpse is empty)
function MG.OnKill(killer, victim)
    if not (str(killer) and str(victim)) then return end
    if inGroup() or inInstance() then return end
    local npc = MG.NpcOf(victim)
    if not npc then return end
    local pet = call(UnitGUID, "pet")
    if not (killer == myGuid() or (str(pet) and killer == pet)) then return end
    if MG.seen[victim] then return end
    MG.seen[victim] = { t = now(), opened = false }
    MG.AddKill(npc)
    learnName(victim, npc)
end

local gatherNames
local function spellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local i = call(C_Spell.GetSpellInfo, id)
        if type(i) == "table" and str(i.name) then return i.name end
    end
    local n = GetSpellInfo and call(GetSpellInfo, id)
    if str(n) then return n end
end
-- a gathering / pick pocket spell (any rank: by its name in the client's language)
function MG.IsGather(spellID)
    if not num(spellID) then return false end
    if not gatherNames then
        gatherNames = {}
        for _, id in ipairs(MG.GATHER) do
            gatherNames[id] = true
            local n = spellName(id)
            if n then gatherNames[n] = true end
        end
    end
    if gatherNames[spellID] then return true end
    local n = spellName(spellID)
    return n ~= nil and gatherNames[n] == true
end
function MG.OnCast(unit, _, spellID)
    if unit == "player" and MG.IsGather(spellID) then castAt = now() end
end

local LOOT_MONEY = 2
local function isCoinSlot(i, link)
    local t = GetLootSlotType and call(GetLootSlotType, i)
    if num(t) then return t == ((Enum and Enum.LootSlotType and Enum.LootSlotType.Money) or LOOT_SLOT_MONEY or LOOT_MONEY) end
    return not str(link)
end
-- the open loot window: each corpse counts once, its items wait for the loot lines, its coins for my money.
-- Read at LOOT_READY and LOOT_OPENED (fix 991: with auto loot the slots can be gone at LOOT_OPENED)
local win = nil          -- { fresh = { guid = true }, coin = { guid = true } } of the open window
local closedAt = nil
function MG.OnLootOpened()
    if not lootOpen then
        lootOpen = true
        win = { fresh = {}, coin = {}, items = {} }
        if not (closedAt and now() - closedAt <= MG.COIN_TTL and #MG.coinSrc > 0) then
            moneyLast = call(GetMoney)
            MG.coinSrc = {}
        end
    end
    if call(IsFishingLoot) == true then return end
    if castAt and now() - castAt <= MG.CAST_GAP then return end       -- skinning, herbs, mining, pick pocket
    prune()
    local n = call(GetNumLootItems)
    local corpses, coins = 0, 0
    for i = 1, num(n) and n or 0 do
        local srcs = { call(GetLootSourceInfo, i) }
        local link = call(GetLootSlotLink, i)
        local id = str(link) and tonumber(link:match("item:(%d+)"))
        local coin = isCoinSlot(i, link)
        for j = 1, #srcs, 2 do
            local g = srcs[j]
            local npc = MG.NpcOf(g)
            if npc then
                local s = MG.seen[g]
                if not s then
                    s = { t = now(), opened = false }
                    MG.seen[g] = s
                    MG.AddKill(npc)
                    learnName(g, npc)
                end
                if not s.opened or win.fresh[g] then
                    if not win.fresh[g] then OMQ:Fire("MOB_OPENED", npc, g); corpses = corpses + 1 end
                    win.fresh[g] = true
                    s.opened = true
                    if id and not coin then
                        local key = g .. ":" .. i
                        if not win.items[key] then
                            win.items[key] = true
                            MG.lootSrc[id] = MG.lootSrc[id] or {}
                            table.insert(MG.lootSrc[id], { npc = npc, t = now() })
                        end
                    elseif coin and not win.coin[g] then
                        win.coin[g] = true
                        local q = srcs[j + 1]
                        MG.coinSrc[#MG.coinSrc + 1] = { npc = npc, c = num(q) and q > 0 and q or nil }
                        coins = coins + 1
                    end
                end
            end
        end
    end
    if corpses > 0 or coins > 0 then MG.Log("loot: %d new corpses, %d coin piles, %d slots", corpses, coins, num(n) and n or 0) end
end
function MG.OnLootClosed()
    lootOpen = false
    closedAt = now()
    win = nil
end

-- worth of an item at loot time: vendor price and AH value (the AH price when it is at least MG.AH_OVER x the
-- vendor price, greys never; decision 991); quest items nothing; nil = the game does not know the item yet
function MG.Price(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name, _, quality, _, _, _, _, _, _, _, sell, classID = pcall(info or function() end, id)
    if not (ok and name) then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil
    end
    if classID == 12 then return 0, 0 end
    local v = num(sell) and sell or 0
    local a = v
    if quality ~= 0 then
        local P = OMQ.Prices
        local ah = P and P.Auction and call(P.Auction, id)
        if num(ah) and ah > 0 and ah >= v * MG.AH_OVER then a = ah end
    end
    return v, a
end

local pats
local function toPattern(fmt)
    if not str(fmt) then return nil end
    local p = fmt:gsub("%%%d?%$?s", "\001"):gsub("%%%d?%$?d", "\002")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    return "^" .. p
end
function MG.OnLoot(msg)
    if not str(msg) then return end
    if not pats then
        pats = {}
        for _, f in ipairs({ LOOT_ITEM_SELF_MULTIPLE or "", LOOT_ITEM_SELF or "" }) do
            local p = toPattern(f)
            if p then pats[#pats + 1] = p end
        end
    end
    for _, p in ipairs(pats) do
        local link, n = msg:match(p)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local list = id and MG.lootSrc[id]
            while list and list[1] and now() - list[1].t > MG.LOOT_TTL do table.remove(list, 1) end
            local src = list and table.remove(list, 1)
            if src then
                n = tonumber(n) or 1
                OMQ:Fire("MOB_LOOT", src.npc, id, n)
                local v, a = MG.Price(id)
                if v then MG.AddCopper(src.npc, v * n, a * n)
                else MG.pend[#MG.pend + 1] = { npc = src.npc, id = id, n = n } end
            end
            return
        end
    end
end
function MG.OnItemInfo(id)
    if #MG.pend == 0 then return end
    local keep = {}
    for _, p in ipairs(MG.pend) do
        local v, a = nil, nil
        if p.id == id or id == nil then v, a = MG.Price(p.id) end
        if v then MG.AddCopper(p.npc, v * p.n, a * p.n) else keep[#keep + 1] = p end
    end
    MG.pend = keep
end

-- coins: my money rises while the loot window is open or up to MG.COIN_TTL after it closed (fix 991, auto loot; in
-- a group: my share); each corpse gets its part by its coins, equal parts when the game names no amount
function MG.OnMoney()
    local m = call(GetMoney)
    if not num(m) then return end
    local last = moneyLast
    moneyLast = m
    if not num(last) then return end
    local open = lootOpen or (closedAt and now() - closedAt <= MG.COIN_TTL)
    if not open then return end
    local d = m - last
    if d <= 0 or #MG.coinSrc == 0 then return end
    local total, known = 0, true
    for _, s in ipairs(MG.coinSrc) do if s.c then total = total + s.c else known = false end end
    for _, s in ipairs(MG.coinSrc) do
        local c = (known and total > 0) and d * s.c / total or d / #MG.coinSrc
        MG.AddCopper(s.npc, c, c)
        OMQ:Fire("MOB_COIN", s.npc, c)
    end
    MG.Log("coins: %d copper on %d corpses", d, #MG.coinSrc)
    MG.coinSrc = {}
end

----------------------------------------------------------------------
-- Sync between the dads
----------------------------------------------------------------------
-- GK|proto|account|entries: "npc:avg:n,npc:avg:n" in base 36 (average copper rounded); GQ|proto|account = send me all
MG.queue = {}
local lastFull, lastSync = nil, nil

-- my entries: all, or only the mobs whose kills changed since the last send
function MG.Changed(all)
    local d = db()
    local out = {}
    for npc, m in pairs(d.own) do
        if m.n > 0 and (all or d.sent[npc] ~= m.n) then out[#out + 1] = npc end
    end
    table.sort(out)
    return out
end
-- the messages for a list of mobs, each at most 255 characters
function MG.Pack(list)
    local d = db()
    local head = OMQ.Encode("GK", OMQ.protocol, d.id, "")
    local room = 255 - #head
    local msgs, cur = {}, {}
    local len = 0
    for _, npc in ipairs(list) do
        local m = d.own[npc]
        local e = b36(npc) .. ":" .. b36(m.c / m.n) .. ":" .. b36(m.n) .. ":" .. b36((m.a or m.c) / m.n)
        if len + #e + (#cur > 0 and 1 or 0) > room then
            msgs[#msgs + 1] = table.concat(cur, ",")
            cur, len = {}, 0
        end
        cur[#cur + 1] = e
        len = len + #e + (#cur > 1 and 1 or 0)
    end
    if #cur > 0 then msgs[#msgs + 1] = table.concat(cur, ",") end
    return msgs
end
-- queue my values (all or changed) for the guild and, in a group, the group
function MG.Share(all, why)
    if not MG.Enabled() then return 0 end
    local list = MG.Changed(all)
    if #list == 0 then return 0 end
    local d = db()
    for _, body in ipairs(MG.Pack(list)) do MG.queue[#MG.queue + 1] = { t = "GK", a = d.id, b = body } end
    for _, npc in ipairs(list) do d.sent[npc] = d.own[npc].n end
    lastSync = now()
    MG.Log("send %d mobs (%s, %s)", #list, all and "all" or "changed", tostring(why or "?"))
    return #list
end
function MG.Ask()
    if not MG.Enabled() then return end
    MG.queue[#MG.queue + 1] = { t = "GQ", a = db().id }
end

local function inGuild() local g = call(IsInGuild); return g == true end
-- "ok", "retry" (the game throttled it: send again later) or "drop" (fix 1006: a throttled message was lost before
-- and still counted as sent, so a dad never got those mobs until they changed again)
MG.stats = { ok = 0, retry = 0, drop = 0 }
local function rawSend(text, channel)
    if MG.sim then
        if MG.simRefuse and MG.simRefuse > 0 then MG.simRefuse = MG.simRefuse - 1; return "retry" end
        MG.sim[#MG.sim + 1] = { text = text, channel = channel }
        return "ok"
    end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "drop" end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, channel)
    if not ok then return "drop" end
    if res == false then return "retry" end
    if type(res) == "number" and res ~= 0 then
        local E = Enum and Enum.SendAddonMessageResult
        if (E and (res == E.AddonMessageThrottle or res == E.ChannelThrottle)) or (not E and (res == 3 or res == 8)) then
            return "retry"
        end
        return "drop"
    end
    return "ok"
end
MG.RawSend = rawSend
local waitUntil = 0
-- one queued message out to the guild and, in a group, to the group; a throttled one stays first in the queue and
-- only the channel that refused it is tried again. Returns true when the item is done.
function MG.SendItem(item, text)
    item.done = item.done or {}
    local chans = {}
    if inGuild() then chans[#chans + 1] = "GUILD" end
    if inGroup() then
        local ch = OMQ.GetChannel and OMQ:GetChannel()
        if ch and ch ~= "SIM" then chans[#chans + 1] = ch end
    end
    for _, ch in ipairs(chans) do
        if not item.done[ch] then
            local r = rawSend(text, ch)
            if r == "retry" then
                item.tries = (item.tries or 0) + 1
                MG.stats.retry = MG.stats.retry + 1
                if item.tries == 1 then MG.Log("throttled on %s, sending again", ch) end
                waitUntil = now() + MG.RETRY_GAP
                if item.tries < MG.MAX_TRIES then return false end
                MG.stats.drop = MG.stats.drop + 1
                MG.Log("dropped a %s message after %d tries", tostring(text:match("^(%w+)")), item.tries)
            elseif r == "ok" then MG.stats.ok = MG.stats.ok + 1
            else
                MG.stats.drop = MG.stats.drop + 1
                MG.Log("the game refused a %s message on %s", tostring(text:match("^(%w+)")), ch)
            end
            item.done[ch] = true
        end
    end
    return true
end
function MG.Busy() return now() < waitUntil or (InCombatLockdown and InCombatLockdown()) or false end
-- one message per tick
function MG.Tick()
    if #MG.queue == 0 or MG.Busy() then return end
    local item = MG.queue[1]
    local text = item.t == "GK" and OMQ.Encode("GK", OMQ.protocol, item.a, item.b) or OMQ.Encode("GQ", OMQ.protocol, item.a)
    if not text or MG.SendItem(item, text) then table.remove(MG.queue, 1) end
end

local function senderName(sender) return tostring(sender or "?") end
local function trusted(channel)
    return channel == "GUILD" or channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" or channel == "SIM"
end
-- a dad's values: per mob the last state replaces the old one (never added up)
function MG.OnValues(fields, sender, channel)
    if not (MG.Enabled() and trusted(channel)) then return end
    local acc, body = fields[1], fields[2]
    if not (str(acc) and type(body) == "string") then return end
    local d = db()
    if acc == d.id then return end                -- my own (another character of mine), never counted twice
    local dad = d.dads[acc]
    if not dad then dad = { m = {} }; d.dads[acc] = dad end
    dad.name, dad.t = senderName(sender), stamp()
    local n = 0
    for e in body:gmatch("[^,]+") do
        local a, b, c, x = e:match("^(%w+):(%w+):(%w+):?(%w*)$")
        local npc, avg, k = tonumber(a or "", 36), tonumber(b or "", 36), tonumber(c or "", 36)
        local ah = x ~= "" and tonumber(x or "", 36) or nil
        if npc and avg and k then
            if k > 0 then dad.m[npc] = { avg, k, ah } else dad.m[npc] = nil end
            n = n + 1
        end
    end
    MG.Log("got %d mobs from %s (%s)", n, dad.name, tostring(channel))
end
function MG.OnAsk(fields, sender, channel)
    if not (MG.Enabled() and trusted(channel)) then return end
    if fields[1] == db().id then return end
    if lastFull and now() - lastFull < MG.FULL_GAP then return end
    lastFull = now()
    MG.Log("ask from %s: send all", senderName(sender))
    MG.Share(true, "ask")
end

function MG.Enabled()
    return not (OMQ.db and OMQ.db.options and OMQ.db.options.mobGoldShare == false)
end

function MG.Periodic()
    if lastSync and now() - lastSync < MG.SYNC_GAP then return end
    MG.Share(false, "15 min")
    lastSync = now()
end

----------------------------------------------------------------------
-- Tooltip, command
----------------------------------------------------------------------
function MG.Money(c)
    c = math.floor((c or 0) + 0.5)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return string.format("%dg %ds %dc", g, s, k) end
    if s > 0 then return string.format("%ds %dc", s, k) end
    return string.format("%dc", k)
end
-- the two tooltip lines (decision 991): "Gold per kill (vendor): ..." and "Gold per kill (ah): ..."
function MG.Line(npc)
    local avg, n, who = MG.Get(npc)
    if not avg then return nil end
    local tail = string.format(" (%d %s%s)", n, n == 1 and "kill" or "kills", who > 1 and string.format(", %d dads", who) or "")
    local ah = MG.GetAH(npc) or avg
    return "Gold per kill (vendor): " .. MG.Money(avg) .. tail, "Gold per kill (ah): " .. MG.Money(ah) .. tail
end
local function onTooltip(tt)
    if not (tt and tt.GetUnit) then return end
    local _, unit = tt:GetUnit()
    if not unit then return end
    local g = call(UnitGUID, unit)
    local npc = MG.NpcOf(g)
    if not npc then return end
    local n = call(UnitName, unit)
    if str(n) and (db().own[npc] or MG.Get(npc)) then db().names[npc] = n end   -- fix 1011: synced mobs too
    local line, ah = MG.Line(npc)
    if line then tt:AddLine(line, 1, 0.82, 0); tt:AddLine(ah, 1, 0.82, 0); tt:Show() end
end
MG.OnTooltip = onTooltip

function MG.StatusLines()
    local d = db()
    local mobs, kills, dads, dmobs = 0, 0, 0, 0
    for _, m in pairs(d.own) do if m.n > 0 then mobs = mobs + 1; kills = kills + m.n end end
    for _, dad in pairs(d.dads) do dads = dads + 1; for _ in pairs(dad.m or {}) do dmobs = dmobs + 1 end end
    local L = { string.format("own: %d mobs, %d kills; dads: %d with %d mob values; sharing %s", mobs, kills, dads, dmobs,
        MG.Enabled() and "on" or "off") }
    L[#L + 1] = string.format("sent %d, throttled %d (sent again), lost %d; waiting %d", MG.stats.ok, MG.stats.retry,
        MG.stats.drop, #MG.queue)
    for _, dad in pairs(d.dads) do
        local n = 0
        for _ in pairs(dad.m or {}) do n = n + 1 end
        L[#L + 1] = string.format("  %s: %d mobs, last %s", tostring(dad.name), n, date and date("%d.%m. %H:%M", dad.t or 0) or "")
    end
    return L
end
function MG.Top(limit)
    local out = {}
    local seen = {}
    local function add(npc)
        if seen[npc] then return end
        seen[npc] = true
        local avg, n, who = MG.Get(npc)
        if avg then out[#out + 1] = { npc = npc, avg = avg, n = n, who = who } end
    end
    local d = db()
    for npc in pairs(d.own) do add(npc) end
    for _, dad in pairs(d.dads) do for npc in pairs(dad.m or {}) do add(npc) end end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.npc < b.npc end)
    while #out > (limit or 15) do table.remove(out) end
    return out
end

OMQ:RegisterCommand("mobgold", function(arg)
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = arg:match("^(%S*)%s*(.*)$")
    if cmd == "send" then
        local n = MG.Share(true, "by hand")
        OMQ:Print(string.format("mob gold: %d mobs queued for the guild/group", n))
    elseif cmd == "log" then
        local l = db().log
        for i = math.max(1, #l - 29), #l do print("  " .. l[i]) end
        if #l == 0 then print("  empty") end
    elseif cmd == "find" and rest ~= "" then
        for _, h in ipairs(MG.Find(rest, 15)) do print(string.format("  %s: %s (%d kills)", h.name, MG.Money(h.avg), h.n)) end
    else
        OMQ:Print("gold per kill (/omq mobgold send | log | find <name>):")
        for _, l in ipairs(MG.StatusLines()) do print("  " .. l) end
        for _, t in ipairs(MG.Top(15)) do
            print(string.format("  %s: %s (%d kills%s)", MG.Name(t.npc) or tostring(t.npc), MG.Money(t.avg), t.n,
                t.who > 1 and (", " .. t.who .. " dads") or ""))
        end
    end
end, "gold per kill of every mob: status, send, log, find")

OMQ:RegisterMessage("GK", MG.OnValues)
OMQ:RegisterMessage("GQ", MG.OnAsk)

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, e in ipairs({ "PARTY_KILL", "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_LOOT", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED",
                     "UNIT_SPELLCAST_SUCCEEDED", "GROUP_JOINED", "LOOT_READY" }) do pcall(frame.RegisterEvent, frame, e) end
local HANDLERS = {
    PARTY_KILL = function(killer, victim) MG.OnKill(killer, victim) end,
    LOOT_OPENED = function() MG.OnLootOpened() end,
    LOOT_CLOSED = function() MG.OnLootClosed() end,
    CHAT_MSG_LOOT = function(msg) MG.OnLoot(msg) end,
    PLAYER_MONEY = function() MG.OnMoney() end,
    GET_ITEM_INFO_RECEIVED = function(id) MG.OnItemInfo(id) end,
    UNIT_SPELLCAST_SUCCEEDED = function(unit, cast, spellID) MG.OnCast(unit, cast, spellID) end,
    LOOT_READY = function() MG.OnLootOpened() end,
    GROUP_JOINED = function() MG.Share(false, "group") end,
}
frame:SetScript("OnEvent", function(_, event, ...)
    local fn = HANDLERS[event]
    if not fn then return end
    local ok, err = pcall(fn, ...)
    if not ok then OMQ:Error("mobgold " .. event, err) end
end)

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tt) pcall(onTooltip, tt) end)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tt) pcall(onTooltip, tt) end)
end

OMQ:On("READY", function()
    pcall(db)
    if C_Timer and C_Timer.After then
        C_Timer.After(MG.FIRST, function() pcall(MG.Ask); pcall(MG.Share, false, "login") end)
    end
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(MG.TICK, function()
            local ok, err = pcall(MG.Tick)
            if not ok then OMQ:Error("mobgold", err) end
        end)
        C_Timer.NewTicker(60, function() pcall(MG.Periodic) end)
    end
end)
