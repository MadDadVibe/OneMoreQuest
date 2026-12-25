-- One More Quest - item flips in the auction house (decision 721, replaces the disenchant bargains of decision 710)
-- /omq ah flip opens a window next to the auction helper and looks for green weapons and armor of required level 30
-- to 50 with one of the suffixes of the Sorcerer, Bandit, Knight, Beast, Elder, Channeler or Hierophant (English and
-- German names, F.SUFFIXES; weapons only with the caster ones, F.CASTER, fix 723). Every item with its suffix counts on its own. A flip: at least 6 offers and the 6th
-- cheapest at least 1.5 times the cheapest - the cheap ones are bought and sold again at the 6th price minus 1 copper;
-- every offer under 2/3 of that price is bought (never one over 1 gold, 1.50 gold from required level 40 - fix 733; fix 724; a second method "gap3": 3rd >= 2x 1st). Fewer than 6 offers: every offer under 1 gold is listed too
-- (MadDadVibe). Only buyouts count.
-- The search: two browse searches (weapons, armor) in the form of the game's own window with the quality filter green
-- and the levels 30-50 (decision 604), every page, a class whose list stops at a full page per subcategory; then one
-- search per matching item (its offers, the cheapest first). The list fills while it runs.
-- Left click on a row buys its next cheap offer: the first click searches that item again (a purchase needs the
-- auction of the game's latest search, decision 431) and the search holds still a few seconds, every next click buys
-- one more. Shift + left click shows the item in the game's own window (fix 724). Right click: discarded until it is offered cheaper or for SKIP_TIME. "Buy next" buys from the first row.
-- What I bought is remembered (OMQDB.flip.owned, KEEP_DAYS): never sold to the vendor, never disenchanted, posted at
-- the auction house never under its price plus the house's cut (F.Floor). While the search runs the auction helper and
-- the price scan send nothing.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local F = {}
OMQ.Flip = F

F.CLASSES = { 4 }         -- armor only (fix 737, MadDadVibe: green weapons do not sell; was weapons + armor)
F.WEAPONS = false         -- fix 737: weapons never looked at
F.NO_SLOTS = { INVTYPE_HOLDABLE = true, INVTYPE_SHIELD = true }   -- fixes 749, 750 (MadDadVibe): no off-hand items, no shields
F.MIN_LEVEL, F.MAX_LEVEL = 30, 50
F.NTH = 6                 -- the offer the cheapest is compared with
F.RATIO = 1.5             -- the 6th cheapest at least this much times the cheapest
F.CHEAP = 10000           -- fewer than NTH offers: every offer under 1 gold
F.MAX_BUY = 10000         -- fix 724 (MadDadVibe): no offer over 1 gold is ever bought or shown
F.MAX_BUY_HIGH = 15000    -- fix 733 (MadDadVibe): items of required level 40 and up may cost up to 1.50 gold
F.HIGH_LEVEL = 40
function F.MaxBuy(level)
    if type(level) == "number" and level >= F.HIGH_LEVEL then return F.MAX_BUY_HIGH end
    return F.MAX_BUY
end
-- fix 724: two methods, chosen with the two buttons on top; the search starts only after the choice
--   "flip": the 6th cheapest >= 1.5x the cheapest (decision 721), fewer than 6 offers: every one under 1 gold
--   "gap3": the 3rd cheapest >= 2x the cheapest - easy buyouts, sold again at the 3rd price minus 1 copper
F.METHODS = {
    flip = { nth = 6, ratio = 1.5, few = true, label = "6th 1.5x, lvl 30-50" },
    gap3 = { nth = 3, ratio = 2, few = false, label = "3rd 2x, lvl 30-50" },
    -- decision 727: the same for the levels 10-29
    gap3low = { nth = 3, ratio = 2, few = false, label = "3rd 2x, lvl 10-29", minLevel = 10, maxLevel = 29 },
    -- decision 731: the same for plate armor of level 40-42 only (one browse: armor, subcategory plate)
    gap3plate = { nth = 3, ratio = 2, few = false, label = "3rd 2x, plate 40-42", minLevel = 40, maxLevel = 42,
                  only = { c = 4, s = 4 } },
    -- decision 746 (MadDadVibe): always the 2nd cheapest (>= 2x the cheapest; only the cheapest is bought); a single
    -- offer is bought when it costs at most twice the vendor price ("the perfect flip"); six level brackets
    -- fix 786 (MadDadVibe): levels 10-19 may cost up to 20 silver flat (no vendor-price limit)
    b10 = { nth = 2, ratio = 2, single = true, label = "lvl 10-19", minLevel = 10, maxLevel = 19, flat = 2000 },
    b20 = { nth = 2, ratio = 2, single = true, label = "lvl 20-29", minLevel = 20, maxLevel = 29 },
    b30 = { nth = 2, ratio = 2, single = true, label = "lvl 30-39", minLevel = 30, maxLevel = 39 },
    b40 = { nth = 2, ratio = 2, single = true, label = "lvl 40-49", minLevel = 40, maxLevel = 49 },
    b50 = { nth = 2, ratio = 2, single = true, label = "lvl 50-59", minLevel = 50, maxLevel = 59 },
    plate = { nth = 2, ratio = 2, single = true, special = true, label = "plate 40-42", minLevel = 40, maxLevel = 42,
              only = { c = 4, s = 4 } },
    -- decision 760 (MadDadVibe): "Dual Spec" - levels 38-40, Defender always looked for (fix 801: Champion and Healer out), Knight on plate from 38
    dual = { nth = 2, ratio = 2, single = true, dual = true, special = true, label = "Dual Spec", minLevel = 38, maxLevel = 40 },
    -- fix 755 (MadDadVibe): "Snacks" - the same rules, but only offers close to the vendor price (F.SnackLimit), no gold cap
    snackLow = { nth = 2, ratio = 2, single = true, snack = true, special = true, label = "Snacks Low Level", minLevel = 7, maxLevel = 30 },
    snackHigh = { nth = 2, ratio = 2, single = true, snack = true, special = true, label = "Snacks High Level", minLevel = 31, maxLevel = 55 },
    -- decision 796 (MadDadVibe): combined profiles - one search runs their profiles one after the other, each with its
    -- own rules; one list (each row names the profile that found it), an item found by two profiles is the first one's
    lvl1060 = { label = "10-60", multi = { "b10", "b20", "b30", "b40", "b50" } },
    special = { label = "Snacks n Special", multi = "special" },   -- every profile marked special (later ones too)
    all = { label = "All", multi = "all" },                -- every single profile
}
F.BUTTONS = { "b10", "b20", "b30", "b40", "b50", "plate", "dual", "snackLow", "snackHigh" }   -- decision 746: the six buttons (the older methods stay for the tests); 796: Nature out again
F.COMBOS = { "lvl1060", "special", "all" }   -- decision 796: below the single profiles in the box
-- the single profiles a profile searches (itself, or the parts of a combined one)
function F.SubsOf(key)
    local m = F.METHODS[key or ""]
    if not m then return {} end
    if not m.multi then return { key } end
    if type(m.multi) == "table" then return m.multi end
    local out = {}
    for _, k in ipairs(F.BUTTONS) do
        local x = F.METHODS[k]
        if x and not x.multi and (m.multi == "all" or (m.multi == "special" and x.special)) then out[#out + 1] = k end
    end
    return out
end
function F.PickKeys()
    local out = {}
    for _, k in ipairs(F.BUTTONS) do out[#out + 1] = k end
    for _, k in ipairs(F.COMBOS) do out[#out + 1] = k end
    return out
end
-- the single profile that judges an item: the one whose search found it, else the chosen one (its first part)
local function single(key)
    local m = F.METHODS[key or ""]
    if m and m.multi then return F.SubsOf(key)[1] or "flip" end
    return key
end
F._single = single
F.CUT = 0.05              -- the auction house's cut of a sale
-- the suffixes as the game names them, lower case ("Ä" stays as it is: string.lower leaves non-ASCII bytes alone)
F.SUFFIXES = {
    { key = "sorcerer",   "of the sorcerer",   "des zauberers" },
    { key = "bandit",     "of the bandit",     "des banditen" },
    { key = "knight",     "of the knight",     "des ritters" },
    { key = "beast",      "of the beast",      "der bestie" },
    { key = "elder",      "of the elder",      "des \195\132ltesten", "des \195\164ltesten" },
    { key = "channeler",  "of the channeler",  "des kanalisierers" },
    { key = "hierophant", "of the hierophant", "des hierophanten" },
    -- fix 759 (MadDadVibe): three more, off until switched on in the options
    { key = "champion",   "of the champion",   "des champions" },
    { key = "defender",   "of the defender",   "des verteidigers" },
    { key = "healer",     "of the healer",     "des heilers" },
}
-- fix 739 (MadDadVibe): Hierophant no longer looked for; Knight only on plate armor of required level 40 and up
F.OFF = { hierophant = true, channeler = true, champion = true, defender = true, healer = true }   -- fix 740: Channeler out too; 759
F.KNIGHT_PLATE = 40       -- false: Knight everywhere
F.DUAL_SUFFIX = { defender = true }   -- decision 760: always on in the Dual Spec profile; fix 801 (MadDadVibe): Healer and Champion out, they do not sell
F.DUAL_KNIGHT = 38        -- decision 760: Knight on plate from level 38 in Dual Spec
F.KNIGHT_MAIL = { 10, 39 } -- fix 741 (MadDadVibe): Knight also on mail ("Schwere Ruestung") of required level 10-39
-- decision 933 (MadDadVibe, from the flip data of 27.11.-17.12.): suffix + armor kind (1 cloth .. 4 plate) that sold
-- badly need a bigger gap (the ratio times WEAK_RATIO, 2x -> 2.5x); Beast on cloth is never looked for
F.WEAK = { elder = { [2] = true, [3] = true }, bandit = { [3] = true } }
F.WEAK_RATIO = 1.25
F.SKIP_KIND = { beast = { [1] = true } }
function F.IsWeak(suffix, c, sc)
    return c == 4 and suffix ~= nil and F.WEAK[suffix] ~= nil and F.WEAK[suffix][sc] == true or false
end
-- decision 933 (MadDadVibe): from required level 50 a flip must bring at least 1 gold (the minimum profit otherwise)
F.HIGH_PROFIT_LEVEL, F.MIN_PROFIT_HIGH = 50, 10000
function F.KnightFits(c, sc, level)
    if not F.KNIGHT_PLATE then return true end
    local l = level or 0
    if c ~= 4 then return false end
    if sc == 4 then return l >= F.KNIGHT_PLATE end
    if sc == 3 and F.KNIGHT_MAIL then return l >= F.KNIGHT_MAIL[1] and l <= F.KNIGHT_MAIL[2] end
    return false
end
-- fix 723 (MadDadVibe): melee weapons are blue all the time, nobody buys green ones - weapons count only with a
-- caster suffix; armor keeps all seven
F.CASTER = { sorcerer = true, elder = true, channeler = true, hierophant = true }
-- fix 729 (MadDadVibe): of the weapons only staves, daggers and maces (one- and two-handed), the rest never
F.WEAPON_KINDS = { [4] = true, [5] = true, [10] = true, [15] = true }
F.PAGE = 500              -- a list that stops at a whole number of these lines may be cut off
F.PAGES = 100             -- at most this many pages of one browse search
F.FIRST_WAIT = 2          -- seconds before the first search: an answer of the helper still on its way passes
F.GAP = 2                 -- seconds between two browse searches (the pace of the price scan, decision 604)
F.ITEM_GAP = 0.3          -- seconds between two item searches (each also waits for the game's throttle)
F.QUIET = 15              -- a browse search without any answer for this long is sent again (TRIES in all) or given up
F.ITEM_QUIET = 8          -- the same for an item search
F.TRIES = 3
F.SKIP_TIME = 86400       -- a discarded item stays away this long (or until it is offered cheaper)
F.LOAD_WAIT = 20          -- seconds an item may take to load (as fix 712)
F.REBUILD_GAP = 2
F.KEEP_DAYS = 14          -- a bought flip is protected this long
F.ROWS = 10
F.ROW_H = 36

local function isSecret(v) return issecretvalue and issecretvalue(v) end
local function now() return GetTime() end
local function stamp() return (time and time()) or 0 end
local function A() return C_AuctionHouse end
local function H() return OMQ.AuctionHelper end
local function B() return OMQ.AuctionBuy end
local function money(c) return H().Money(c) end
local function keyString(k) return H()._KeyString(k) end
local function db()
    OMQDB = OMQDB or {}
    OMQDB.deBargain = nil                                  -- the old disenchant bargains (decision 710) are gone
    OMQDB.flip = OMQDB.flip or {}
    local d = OMQDB.flip
    d.skip = nil                                           -- fix 753: the 24 h discards are gone, a dismissed item is on the blacklist
    d.black = d.black or {}
    d.owned = d.owned or {}
    return d
end
local function ready()
    local api = A()
    if not (api and api.IsThrottledMessageSystemReady) then return true end
    local ok, r = pcall(api.IsThrottledMessageSystemReady)
    return not ok or r ~= false
end
local function own(fn, ...) return H().Own(fn, ...) end
local function reqLevelOf(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, _, _, _, _, lvl = pcall(f, id)
    if ok and type(lvl) == "number" and not isSecret(lvl) then return lvl end
end
-- fix 744 (MadDadVibe): never buy a flip for more than twice its vendor price
F.VENDOR_FACTOR = 1.25    -- fix 748 (MadDadVibe): at most 1.25x the vendor price (fix 747: 1.5x, fix 744: 2x)
local function vendorOf(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, _, _, _, _, _, _, _, _, _, _, v = pcall(f, id)
    if ok and type(v) == "number" and not isSecret(v) and v > 0 then return v end
end
F.VendorOf = vendorOf
-- fix 755: a snack costs less than the higher of vendor price + 10 % and vendor price + 5 silver (no vendor price: none)
F.SNACK_PCT, F.SNACK_ADD = 1.1, 500
function F.SnackLimit(vendor)
    if type(vendor) ~= "number" or vendor <= 0 then return nil end
    return math.ceil(math.max(vendor * F.SNACK_PCT, vendor + F.SNACK_ADD)) - 1   -- the highest price still under it
end
-- the highest price an offer may have with this method
function F.BuyLimit(m, vendor, level)
    if m and m.snack then return F.SnackLimit(vendor) or -1 end
    if m and m.flat and (not m.flatTo or (level or 0) <= m.flatTo) then return m.flat end   -- fix 786 (793: up to flatTo)
    local l = F.MaxBuy(level)                              -- fix 724, 733: 1.50 gold from level 40
    if vendor and F.VENDOR_FACTOR then l = math.min(l, math.floor(vendor * F.VENDOR_FACTOR)) end   -- fixes 744, 747
    return l
end
local function classOf(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    local ok, _, _, _, _, _, c, sc = pcall(f, id)
    if ok then return c, sc end
end
local function sorts()
    local E = Enum and Enum.AuctionHouseSortOrder
    return { { sortOrder = E and E.Price or 0, reverseSort = false } }
end

local run = nil           -- the search running now
local lines = {}          -- what the browse searches found: per item key { key, id, price, qty }
local rows = {}           -- per item key: the item's offers and its purchase state
local list = {}           -- the flips shown
local frame
F.bought = { n = 0, spent = 0, worth = 0 }

----------------------------------------------------------------------
-- The suffix
----------------------------------------------------------------------
-- the key of the suffix a name ends with ("Polierter Bidenhänder des Banditen" -> "bandit"), or nil
function F.SuffixOf(name)
    if type(name) ~= "string" or isSecret(name) then return nil end
    local l = name:lower()
    for _, s in ipairs(F.SUFFIXES) do
        for _, w in ipairs(s) do
            if #l > #w and l:sub(-#w - 1) == " " .. w then return s.key end
        end
    end
    return nil
end

----------------------------------------------------------------------
-- decision 963 (MadDadVibe): "Alles was wir machen soll immer base item + suffix spezifisch sein" - every flip of mine
-- is its own record per item + suffix, OMQDB.flip.owned["<id>:<suffix>"] (the suffix key of F.SUFFIXES, the same in
-- English and German, else the full name). It holds the pieces, what they cost, the posts, the unsold hours, the last
-- verdict and the done state of exactly that item with that suffix. The records of before (one per item id, all
-- suffixes together) are split once by the names held; with more than one name each starts with 0 unsold hours and
-- its 48 h from the split (F.SPLIT_KEEP_HOURS: they keep the item's hours instead).
----------------------------------------------------------------------
F.SPLIT_KEEP_HOURS = false
local function plainName(v)
    if type(v) ~= "string" or isSecret(v) or v == "" then return nil end
    if v:find("|H", 1, true) or v:find("item:", 1, true) then
        local n = v:match("|h%[(.-)%]|h") or v:match("%[(.-)%]")
        return (n and n ~= "") and n or nil
    end
    return v
end
F.PlainName = plainName
function F.PieceKey(id, name)
    name = plainName(name)
    return tostring(id) .. ":" .. (F.SuffixOf(name) or name or "?")
end
local function splitOld(o, id)
    local x = o[id]
    o[id] = nil
    if type(x) ~= "table" then return end
    local d = db()                                         -- decision 963: the old record is kept, so the split can be made again
    d.ownedPre = d.ownedPre or {}
    if d.ownedPre[id] == nil then d.ownedPre[id] = x end
    local pre = tostring(id) .. ":"                        -- a record of the old kind stands for the whole item
    for k in pairs(o) do if type(k) == "string" and k:sub(1, #pre) == pre then o[k] = nil end end
    local names = {}
    for nm, c in pairs(x.held or {}) do
        if type(nm) == "string" and (tonumber(c) or 0) > 0 then names[#names + 1] = { nm, tonumber(c) } end
    end
    if #names == 0 then
        names[1] = { nil, x.n or 1 }                       -- fix 964: no name known - the first piece asked for takes it
    end
    table.sort(names, function(a, b) return tostring(a[1]) < tostring(b[1]) end)
    local single = #names == 1
    for _, p in ipairs(names) do
        local nm, c = p[1], p[2]
        local r = {}
        for k, v in pairs(x) do r[k] = v end
        r.held, r.keys, r.sfx, r.profs = nil, nil, nil, nil
        r.id, r.name = id, nm
        r.n = single and (x.n or c) or c
        r.key = nm and x.keys and x.keys[nm] or nil
        r.prof = (nm and x.profs and x.profs[nm]) or x.prof
        if not single and not F.SPLIT_KEEP_HOURS then
            r.ahHours, r.unsold, r.durs, r.posts, r.released, r.exit, r.why = 0, 0, nil, 0, nil, nil, nil
            r.t = stamp()
        end
        local k = F.PieceKey(id, nm)
        r.pk = k
        if o[k] then o[k].n = (o[k].n or 0) + r.n else o[k] = r end
    end
end
function F.SplitOwned()                                    -- once at login: every record of before, split by name
    local o = db().owned
    local ids = {}
    for k in pairs(o) do if type(k) == "number" then ids[#ids + 1] = k end end
    table.sort(ids)
    for _, id in ipairs(ids) do splitOld(o, id) end
    return #ids
end
-- decision 963 (MadDadVibe chose "422 automatische leeren"): the automatic "done" entries of the blacklist came from one
-- record for all suffixes of an item; once they are cleared, the hand-made ones (right click) stay
function F.ClearAutoBlack()
    local d = db()
    if d.black963 then return 0 end
    d.black963 = true
    local n = 0
    for k, b in pairs(d.black or {}) do
        if type(b) == "table" and b.done then d.black[k] = nil; n = n + 1 end
    end
    return n
end
function F.RecsOf(id)                                      -- all records of an item (one per suffix), by key
    local o = db().owned
    if o[id] then splitOld(o, id) end
    local out, pre = {}, tostring(id) .. ":"
    for k, x in pairs(o) do
        if type(k) == "string" and k:sub(1, #pre) == pre and type(x) == "table" then x.pk = k; out[#out + 1] = x end
    end
    table.sort(out, function(a, b) return a.pk < b.pk end)
    return out
end
-- the record of exactly this item + suffix (a name or a link); without a name the item's only record, if it has one
function F.Rec(id, nameOrLink)
    if type(id) ~= "number" or isSecret(id) then return nil end
    local o = db().owned
    if o[id] then splitOld(o, id) end
    local name = plainName(nameOrLink)
    if name then
        local k = F.PieceKey(id, name)
        local x = o[k]
        if x then x.pk = k; return x end
        local u = o[tostring(id) .. ":?"]                  -- a record of before without any name takes the first one asked for
        if type(u) == "table" then
            o[tostring(id) .. ":?"] = nil
            u.name, u.pk, u.id = name, k, id
            o[k] = u
            return u
        end
        -- fix 964 (MadDadVibe: posted for 8 g, posted without profit): a piece in the bags or on the AH whose suffix the
        -- old record of its item did not list (held names were incomplete) is still that old flip - not a normal sale
        local pre = db().ownedPre and db().ownedPre[id]
        local c = F.HeldCounts()[k] or 0
        if type(pre) == "table" and not pre.released and c > 0 and stamp() - (pre.t or 0) <= F.KEEP_DAYS * 86400 then
            local r = {}
            for f, v in pairs(pre) do r[f] = v end
            r.held, r.keys, r.sfx, r.profs = nil, nil, nil, nil
            r.id, r.name, r.pk, r.n = id, name, k, c
            r.key = pre.keys and pre.keys[name] or nil
            r.prof = (pre.profs and pre.profs[name]) or pre.prof
            r.ahHours, r.unsold, r.durs, r.posts, r.released, r.exit, r.why, r.t = 0, 0, nil, 0, nil, nil, nil, stamp()
            o[k] = r
            return r
        end
        return nil
    end
    local l = F.RecsOf(id)
    return #l == 1 and l[1] or nil
end
function F.Forget(id)                                     -- every record of an item (all suffixes)
    for _, x in ipairs(F.RecsOf(id)) do db().owned[x.pk] = nil end
end
local function dropRec(x)
    if x and x.pk then db().owned[x.pk] = nil end
end
F._DropRec = dropRec
local function ownsRec(x)
    if not x then return false end
    if stamp() - (x.t or 0) > F.KEEP_DAYS * 86400 then dropRec(x); return false end
    if x.released then return false end                     -- came back unsold too long: to the vendor (728)
    if F.Expired(x) then return false end                   -- decision 745; 998: 8 times not posted
    return true
end
local function goneRec(x)
    if not x then return false end
    if stamp() - (x.t or 0) > F.KEEP_DAYS * 86400 then return false end
    return (x.released or F.Expired(x)) and true or false
end

-- the name and quality of a browse line: the item key's own name carries the suffix; nil while the game loads it
local function nameOf(e)
    local api = A()
    if api and api.GetItemKeyInfo then
        local ok, ki = pcall(api.GetItemKeyInfo, e.key)
        if ok and type(ki) == "table" and type(ki.itemName) == "string" and not isSecret(ki.itemName) then
            e.icon = ki.iconFileID or e.icon
            local q = ki.quality
            if isSecret(q) then q = nil end
            return ki.itemName, q
        end
    end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local link = B() and B().KeyLink and B().KeyLink(e.key)
    if not (f and link) then return nil end
    local ok, name, _, q, _, _, _, _, _, _, icon = pcall(f, link)
    if not ok or type(name) ~= "string" or isSecret(name) then return nil end
    e.icon = e.icon or icon
    if isSecret(q) then q = nil end
    return name, q
end

-- is a browse line an item to look at closely: true, false, or "wait" while the game loads it
function F.Consider(e)
    if e.match ~= nil then return e.match end
    local m = F.METHODS[single(e.m or (run and run.method) or "flip")] or F.METHODS.flip   -- decision 796: the finder's rules
    if (not m.snack and (e.price or 0) > F.MAX_BUY_HIGH) or not ((e.qty or 0) >= m.nth or (m.few and (e.price or 0) < F.CHEAP) or (m.single and (e.qty or 0) >= 1)) then e.match = false; return false end
    local name, q = nameOf(e)
    if not name then
        if not e.askedAt then
            e.askedAt = now()
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, e.id) end
            return "wait"
        end
        if now() - e.askedAt > F.LOAD_WAIT then e.match = false; return false end
        return "wait"
    end
    e.name = name
    e.level = reqLevelOf(e.id)
    e.vendor = vendorOf(e.id)
    if (e.price or 0) > F.BuyLimit(m, e.vendor, e.level) then e.match = false; return false end   -- fixes 733, 744, 755
    e.suffix = F.SuffixOf(name)
    local c, sc = classOf(e.id)
    if m.only and not (c == m.only.c and sc == m.only.s) then e.match = false; return false end   -- decision 731
    if c == 2 and not F.WEAPONS then e.match = false; return false end   -- fix 737
    if F.NO_SLOTS and F.NO_SLOTS[select(4, ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(e.id))] then e.match = false; return false end   -- fix 749
    if e.suffix and F.OFF[e.suffix] and not (m.dual and F.DUAL_SUFFIX[e.suffix]) then e.suffix = nil end   -- fix 739, decision 760
    if e.suffix == "knight" and not F.KnightFits(c, sc, e.level) and not (m.dual and c == 4 and sc == 4 and (e.level or 0) >= F.DUAL_KNIGHT) then e.suffix = nil end   -- fixes 739, 741, decision 760
    if e.suffix and c == 2 and not (F.CASTER[e.suffix] and F.WEAPON_KINDS[sc]) then e.suffix = nil end   -- fixes 723, 729
    if e.suffix and c == 4 and F.SKIP_KIND[e.suffix] and F.SKIP_KIND[e.suffix][sc] then e.suffix = nil end   -- decision 933
    e.weak = F.IsWeak(e.suffix, c, sc) or nil              -- decision 933: a bigger gap needed
    e.match = (e.suffix ~= nil and (q == nil or q == 2)) and true or false
    return e.match
end

----------------------------------------------------------------------
-- What is a flip
----------------------------------------------------------------------
-- the offers of one item search: buyouts, the cheapest first; mine marked
function F.ReadOffers(key)
    local api = A()
    local out = {}
    local n = api.GetNumItemSearchResults and api.GetNumItemSearchResults(key) or 0
    for i = 1, n do
        local x = api.GetItemSearchResultInfo(key, i)
        local b = x and x.buyoutAmount
        if b and not isSecret(b) and b > 0 then
            local qty = math.max(1, x.quantity or 1)
            out[#out + 1] = { auctionID = x.auctionID, buyout = b, qty = qty, unit = math.floor(b / qty), link = x.itemLink,
                              mine = (x.containsOwnerItem or x.containsAccountItem) and true or nil }
        end
    end
    table.sort(out, function(a, b) return a.unit < b.unit end)
    return out
end

-- fix 759 (MadDadVibe): a flip is bought only when it is expected to bring at least F.MIN_PROFIT: the sell rule
-- (F.SELL_FACTOR times the price, at least F.SELL_MIN_CAP, at most the 2nd offer - 1c when there is one) after the cut
F.MIN_PROFIT = 5000
function F.ExpectedProfit(price, sell)
    local s = math.max(price * (F.SELL_FACTOR or 3), F.SELL_MIN_CAP or 0)
    if F.SELL_MAX_CAP then s = math.min(s, F.SELL_MAX_CAP) end   -- fix 778
    if sell then s = math.min(s, sell) end
    return math.floor(s * (1 - F.CUT)) - price
end
-- the verdict of an item's offers: nil, or { kind = "gap" | "few", n, sell, maxBuy, buy = offers to buy, cost, profit }
function F.Judge(offers, method, level, vendor, weak)
    local m = F.METHODS[method or "flip"] or F.METHODS.flip
    local n = #offers
    if n == 0 then return nil end
    local ratio = m.ratio * (weak and F.WEAK_RATIO or 1)   -- decision 933
    local minP = F.MIN_PROFIT
    if minP and type(level) == "number" and level >= F.HIGH_PROFIT_LEVEL then minP = math.max(minP, F.MIN_PROFIT_HIGH) end   -- decision 933
    local sell, maxBuy, kind
    if n >= m.nth then
        local c1, cn = offers[1].unit, offers[m.nth].unit
        if cn < c1 * ratio then return nil end
        kind, sell = "gap", cn - 1
        maxBuy = math.floor(sell / ratio)
    elseif m.few then
        kind, maxBuy = "few", F.CHEAP - 1
    elseif m.single and n == 1 and vendor then             -- decision 746: the only offer, at most 2x the vendor price
        kind, maxBuy = "single", m.snack and (F.SnackLimit(vendor) or -1) or m.flat or math.floor(vendor * (F.VENDOR_FACTOR or 1.25))   -- fixes 747, 748, 755, 786
    else
        return nil
    end
    maxBuy = math.min(maxBuy, F.BuyLimit(m, vendor, level))   -- fixes 724, 733, 744, 747, 755
    local buy, cost, profit = {}, 0, 0
    for _, o in ipairs(offers) do
        if not o.mine and o.qty == 1 and o.unit <= maxBuy and (not minP or F.ExpectedProfit(o.unit, sell) >= minP) then
            buy[#buy + 1] = o
            cost = cost + o.buyout
            if sell then profit = profit + math.floor(sell * (1 - F.CUT)) - o.buyout end
        end
    end
    if #buy == 0 then return nil end
    return { kind = kind, n = n, sell = sell, maxBuy = maxBuy, buy = buy, cost = cost, profit = sell and profit or nil }
end

-- fix 753 (MadDadVibe): a dismissed item (item + suffix) never comes back in the flip searches
function F.Blocked(ks) return ks ~= nil and db().black[ks] ~= nil end
local function skipped(ks) return F.Blocked(ks) end

-- the answer of one item search: the row of the item, judged
function F.Take(e, offers, check)
    local ks = e.ks
    local r = rows[ks]
    if not r then
        r = { ks = ks, itemKey = e.key, itemID = e.id, commodity = false, onDone = F.OnDone }
        rows[ks] = r
    end
    r.name, r.icon = e.name or r.name, e.icon or r.icon
    r.level = e.level or r.level or reqLevelOf(e.id)
    r.vendor = e.vendor or r.vendor or vendorOf(e.id)
    r.m = e.m or r.m                                       -- decision 796: the profile that found it
    if e.weak ~= nil then r.weak = e.weak end              -- decision 933
    local j = F.Judge(offers, single(r.m or F.method), r.level, r.vendor, r.weak)
    local room = F.MAX_HELD and (F.MAX_HELD - F.Held(e.id, r.name)) or nil   -- fix 750
    if j and not (j.buy and j.buy[1]) then j = nil end         -- fix 800: no offer left, no flip (Paint indexed offers[1])
    if j and room then
        if room <= 0 then j = nil
        else
            while #j.buy > room do table.remove(j.buy) end
            j.cost, j.profit = 0, j.sell and 0 or nil
            for _, o in ipairs(j.buy) do
                j.cost = j.cost + o.buyout
                if j.sell then j.profit = j.profit + math.floor(j.sell * (1 - F.CUT)) - o.buyout end
            end
        end
    end
    r.offers, r.fresh, r.hold = nil, nil, nil
    if not j then
        r.kind = nil
        if check then OMQ:Print("item flips: " .. (r.name or ("item " .. r.itemID)) .. " is no flip any more") end
    else
        if not check then r.bought = nil end               -- decision 794: found again in the loop, new offers
        r.kind, r.n, r.sell, r.maxBuy, r.cost, r.profit = j.kind, j.n, j.sell, j.maxBuy, j.cost, j.profit
        r.offers = j.buy
        r.price = j.buy[1].buyout
        r.link = j.buy[1].link or r.link
        r.fresh = { at = now(), seq = H().searchSeq or 0 }
        if check then r.hold = now() + ((B() and B().FRESH) or 10) end    -- the next clicks buy: no other search meanwhile
    end
    F.Build()
    return r
end

-- decision 789 (MadDadVibe): how many matching items of the last search were left out for the blacklist
F.hidden = {}
function F.HiddenCount()
    local n = 0
    for _ in pairs(F.hidden) do n = n + 1 end
    return n
end
function F.Build()
    for i = #list, 1, -1 do list[i] = nil end
    for ks, r in pairs(rows) do
        if r.kind and r.offers and #r.offers > 0 and not r.bought then
            if not (skipped(ks, r.offers[1].unit) or F.BlockedName(r.itemID, r.name)) then list[#list + 1] = r else F.hidden[ks] = true end
        end
    end
    table.sort(list, function(a, b)
        if (a.kind == "gap") ~= (b.kind == "gap") then return a.kind == "gap" end
        if a.kind == "gap" and a.profit ~= b.profit then return a.profit > b.profit end
        if a.kind ~= "gap" and a.cost ~= b.cost then return a.cost < b.cost end
        return a.ks < b.ks
    end)
    if frame and frame:IsShown() then F.Paint() end
end
function F.List() return list end
-- fix 760: what the found flips cost and what they should earn (single offers: the sell rule, 3x, at least 99s)
function F.ListSums()
    local cost, gain = 0, 0
    for _, r in ipairs(list) do
        cost = cost + (r.cost or 0)
        if r.profit then gain = gain + r.profit
        else for _, o in ipairs(r.offers or {}) do gain = gain + F.ExpectedProfit(o.unit or o.buyout or 0, r.sell) end end
    end
    return cost, gain
end
F._rows = function() return rows end

----------------------------------------------------------------------
-- The searches
----------------------------------------------------------------------
function F.Quality()
    local Q = Enum and Enum.AuctionHouseFilter and Enum.AuctionHouseFilter.UncommonQuality
    return Q and { Q } or {}
end
function F.Query(c, s, lo, hi, mk)
    local m = F.METHODS[single(mk or (run and run.method) or F.method or "flip")] or F.METHODS.flip   -- 796: per part
    local q = OMQ.Prices.GameQuery(c, s, lo or m.minLevel or F.MIN_LEVEL, hi or m.maxLevel or F.MAX_LEVEL, sorts())   -- 793: per range
    q.filters = F.Quality()
    return q
end

function F.Running() return run ~= nil end
F._run = function() return run end

local function status(text)
    F.statusText = text
    if frame and frame:IsShown() then F.Paint() end
end
local wantBrowse
local function progress()
    if not run then return end
    local q = run.q
    local browsing = (q and q.kind == "browse") or (run.qi < #run.queue and not run.multi)
    if run.multi and not q then browsing = wantBrowse() end   -- fix 854: a combined profile between its parts
    if browsing then
        status(string.format("searching the auction house... %d of %d searches, %d items to look at", run.qi, #run.queue, #run.items))
    else
        local cost, gain = F.ListSums()       -- fix 760: cost and expected profit of the flips found so far
        local part = ""
        if run.multi and run.qi < #run.queue then  -- fix 854: a combined profile looks at a part's items before the next part
            local f = run.queue[run.qi]
            local m = f and F.METHODS[f.m or ""]
            part = string.format(" (%s, search %d of %d)", m and m.label or "?", run.qi, #run.queue)
        end
        status(string.format("looking at the items%s... %d of %d, %d flips so far, cost %s, profit %s", part, run.ii, #run.items, #list, money(cost), money(gain)))
    end
end

local function send()
    local q = run.q
    q.lastAt, q.resp, q.dropped, q.answered = now(), nil, nil, nil
    run.state = "waiting"
    local api = A()
    local ok, err
    if q.kind == "browse" then ok, err = pcall(own, api.SendBrowseQuery, F.Query(q.c, q.s, q.lo, q.hi, q.m))
    else ok, err = pcall(own, api.SendSearchQuery, q.e.key, sorts(), true) end
    if not ok then F.Finish("the search failed: " .. tostring(err)) end
end

-- the lines of the browse list; false when it is not ours (its items belong to another class)
local function readList()
    local api = A()
    local ok, l = pcall(api.GetBrowseResults)
    if not ok or type(l) ~= "table" then return {}, true end
    local foreign, checked = 0, 0
    for _, res in ipairs(l) do
        local id = res.itemKey and res.itemKey.itemID
        if id and not isSecret(id) and checked < 30 then
            checked = checked + 1
            local c = classOf(id)
            if c and c ~= run.q.c then foreign = foreign + 1 end
        end
    end
    if foreign >= 2 or (foreign >= 1 and checked < 10) then return l, false end
    return l, true
end
local function fullBrowse()
    local api = A()
    if not api.HasFullBrowseResults then return true end
    local ok, f = pcall(api.HasFullBrowseResults)
    return ok and f and true or false
end

-- fix 854 (MadDadVibe): an item looked at a short while ago whose browse line is unchanged (same cheapest price, same
-- count, same profile) is not searched again - mainly the search loop and combined profiles. Its verdict stays: no flip,
-- or its row with the offers seen then (the click searches it fresh anyway). Forgotten when the auction house closes.
F.REUSE_TIME = 600
local seen = {}
F._seen = function() return seen end
function F.Seen(e, flip)
    if not (e and e.ks) then return end
    seen[e.ks] = { price = e.price, qty = e.qty, m = e.m, at = now(), flip = flip and true or nil }
end
function F.Reuse(e)
    local s = F.REUSE_TIME and e and seen[e.ks]
    if not s or now() - s.at > F.REUSE_TIME then return false end
    if s.price ~= e.price or s.qty ~= e.qty or s.m ~= e.m then return false end
    if s.flip then                                         -- a flip: only while its row (with its offers) is still there
        local r = rows[e.ks]
        if not (r and r.kind and r.offers and #r.offers > 0) or r.bought then return false end
    end
    return true
end

-- the loaded lines that match go into the queue of item searches; how many still load
local function consider()
    if not run then return 0 end
    local waiting = 0
    for _, e in pairs(lines) do
        if not e.queued then
            local m = F.Consider(e)
            if m == "wait" then waiting = waiting + 1
            elseif m and (F.Blocked(e.ks) or F.BlockedName(e.id, e.name)) then e.queued = true; F.hidden[e.ks] = true   -- fix 753 (789 counted, 791 by name)
            elseif m and run.taken[e.ks] then e.queued = true                    -- decision 796: an earlier part has it
            elseif m and F.MAX_HELD and F.Held(e.id, e.name) >= F.MAX_HELD then   -- fix 854: held twice, no flip anyway (fix 750)
                e.queued = true; run.taken[e.ks] = true; run.stats.held = run.stats.held + 1
            elseif m and F.Reuse(e) then e.queued = true; run.taken[e.ks] = true; run.stats.reused = run.stats.reused + 1   -- fix 854
            elseif m then e.queued = true; run.taken[e.ks] = true; run.items[#run.items + 1] = e end
        end
    end
    run.waiting = waiting
    return waiting
end
F.waitingCount = function() return run and run.waiting or 0 end

local function browseDone(l, how)
    local q = run.q
    local capped = l and #l > 0 and #l % F.PAGE == 0
    local P = OMQ.Prices
    local subs = capped and q.s == nil and P and P.Subclasses and P.Subclasses(q.c) or nil
    if subs and #subs >= 2 then
        for i, s in ipairs(subs) do
            local f = { c = q.c, s = s, lo = q.lo, hi = q.hi, m = q.m }
            if run.multi then table.insert(run.queue, run.qi + i, f)   -- fix 854: the split stays in its part
            else run.queue[#run.queue + 1] = f end
        end
    else
        for _, res in ipairs(l or {}) do
            local k, price, qty = res.itemKey, res.minPrice, res.totalQuantity
            if k and k.itemID and not isSecret(k.itemID) and type(price) == "number" and not isSecret(price) and price > 0 then
                local ks = keyString(k)
                local lk = (run.multi and q.m) and (ks .. "|" .. q.m) or ks   -- decision 796: each part looks at it
                local e = lines[lk]
                if not e then
                    lines[lk] = { ks = ks, key = k, id = k.itemID, price = math.floor(price), qty = (not isSecret(qty) and tonumber(qty)) or 1, m = q.m }
                end
            end
        end
        run.lines = run.lines + #(l or {})
    end
    run.log[#run.log + 1] = string.format("%d%s: %s, %d lines, %d pages", q.c, q.s and ("." .. q.s) or "", how, #(l or {}), q.pages or 0)
    run.stats.browse = run.stats.browse + (now() - (q.startAt or now()))   -- fix 854
    run.q, run.state, run.gapAt = nil, "gap", now()
    consider()
    progress()
end

local function itemDone(offers, how)
    local q = run.q
    run.q, run.state, run.gapAt = nil, "gap", now()
    local st = run.stats                                   -- fix 854: where the time goes
    st.items, st.itemTime = st.items + 1, st.itemTime + (now() - (q.startAt or now()))
    if how ~= "ok" then st.slow = st.slow + 1 end
    if offers then
        local r = F.Take(q.e, offers, q.check)
        if not q.check then F.Seen(q.e, r and r.kind) end
    end
    if how ~= "ok" then run.log[#run.log + 1] = string.format("item %s: %s", q.e.ks, how) end
    run.searched = run.searched + 1
    progress()
end

-- a row checked for a click holds the searches still, so its auctions stay the game's latest
function F.Holding()
    for _, r in pairs(rows) do
        if r.hold and now() < r.hold and r.offers and #r.offers > 0 and not r.bought then return true end
    end
    return false
end

-- fix 854 (MadDadVibe): a combined profile looks at the items of one part before it searches the next part, so its
-- first flips show at once (before: every part's browse first, then all items); a single profile is as before
wantBrowse = function()
    if run.qi >= #run.queue then return false end
    if run.multi and run.qi > 0 and run.ii < #run.items and (run.queue[run.qi + 1].m ~= run.queue[run.qi].m) then return false end
    return true
end
local function nextSearch()
    if #run.checks > 0 then
        local e = table.remove(run.checks, 1)
        run.q = { kind = "item", e = e, check = true, tries = 1 }
        send()
        return
    end
    if wantBrowse() then
        run.qi = run.qi + 1
        local f = run.queue[run.qi]
        run.q = { kind = "browse", c = f.c, s = f.s, lo = f.lo, hi = f.hi, m = f.m, pages = 1, tries = 1, startAt = now() }
        send()
        return
    end
    if run.ii < #run.items then
        run.ii = run.ii + 1
        run.q = { kind = "item", e = run.items[run.ii], tries = 1, startAt = now() }
        if run.multi then progress() end                   -- fix 854: the part it belongs to
        send()
        return
    end
    -- items still loading: their searches come when they are there
    if consider() > 0 or run.ii < #run.items then return end
    F.Finish()
end

function F.Step()
    if not run then return end
    local h = H()
    if not (h and h.open) then F.Finish("the auction house closed"); return end
    h.quietUntil = now() + 60                              -- the helper holds still while the search runs
    local P = OMQ.Prices
    if run.state == "start" or run.state == "gap" then
        if P and P.Busy and P.Busy() then status("waiting for the price scan to end..."); return end
        local wait = run.state == "start" and F.FIRST_WAIT or ((#run.checks == 0 and wantBrowse()) and F.GAP or F.ITEM_GAP)
        if now() - (run.state == "start" and run.t0 or run.gapAt) < wait then return end
        if F.Holding() then return end
        if not ready() then return end
        if B() and B().Busy and B().Busy() then return end   -- a purchase on its way goes first
        nextSearch()
        return
    end
    local q = run.q
    if not q then return end
    if q.kind == "item" then
        if q.dropped then
            if not ready() then return end
            q.dropped = nil
            if q.tries >= F.TRIES then itemDone(nil, "no answer") else q.tries = q.tries + 1; send() end
            return
        end
        if now() - q.lastAt > F.ITEM_QUIET then
            if q.answered then itemDone(F.ReadOffers(q.e.key), "stopped")
            elseif q.tries >= F.TRIES then itemDone(nil, "no answer")
            elseif ready() then q.tries = q.tries + 1; run.stats.retries = run.stats.retries + 1; send() end
        end
        return
    end
    if q.dropped then
        if not ready() then return end
        q.dropped = nil
        if q.answered then q.more, q.pages = true, q.pages - 1
        elseif q.tries >= F.TRIES then browseDone(nil, "no answer"); return
        else q.tries = q.tries + 1; send(); return end
    end
    if q.more then
        if not ready() then return end
        q.more, q.lastAt, q.pages = false, now(), q.pages + 1
        local ok, err = pcall(own, A().RequestMoreBrowseResults)
        if not ok then browseDone(nil, "page failed: " .. tostring(err)) end
        return
    end
    if now() - q.lastAt > F.QUIET then
        if q.answered then browseDone(readList(), "stopped")
        elseif q.tries >= F.TRIES then browseDone(nil, "no answer")
        elseif ready() then q.tries = q.tries + 1; send() end
    end
end

function F.OnBrowse()
    if not run or run.state ~= "waiting" or not run.q or run.q.kind ~= "browse" then return end
    local q = run.q
    local l, mine = readList()
    if not mine then return end                            -- the answer to another search
    if #l == 0 then
        if q.resp and fullBrowse() then browseDone(l, "empty") end
        return
    end
    q.answered, q.lastAt = true, now()
    if fullBrowse() then browseDone(l, "complete")
    elseif q.pages >= F.PAGES then browseDone(l, "page limit")
    elseif A().RequestMoreBrowseResults then q.more = true; F.Step()
    else browseDone(l, "one page") end
end

local function sameKey(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.itemID == b.itemID and (a.itemSuffix or 0) == (b.itemSuffix or 0)
end
function F.OnItem(key)
    if not run or run.state ~= "waiting" or not run.q or run.q.kind ~= "item" then return end
    local q = run.q
    if not sameKey(key, q.e.key) then return end
    q.answered, q.lastAt = true, now()
    local offers = F.ReadOffers(q.e.key)
    local api = A()
    local full = true
    if api.HasFullItemSearchResults then
        local ok, f = pcall(api.HasFullItemSearchResults, q.e.key)
        full = not ok or f ~= false
    end
    if #offers >= (F.METHODS[single(q.e.m or run.method or "flip")] or F.METHODS.flip).nth or full then itemDone(offers, "ok") end   -- the first page holds the cheapest ones
end

local function newRun(queue)
    run = { method = F.method, state = "start", t0 = now(), queue = queue, qi = 0, items = {}, ii = 0, checks = {}, lines = 0, searched = 0,
            waiting = 0, log = {}, taken = {}, multi = F.METHODS[F.method or ""] and F.METHODS[F.method].multi and true or nil,
            stats = { browse = 0, items = 0, itemTime = 0, slow = 0, retries = 0, held = 0, reused = 0 } }   -- fix 854
end

-- decision 736 (parked flips searched first) was taken back in decision 745: expired flips go to the vendor or the enchanter

function F.Start(method, keep)
    if method then F.method = method end
    if run then return false, "already searching" end
    if not F.METHODS[F.method or ""] then return false, "choose a method first" end
    if OMQ.Prices and OMQ.Prices.Neutral and OMQ.Prices.Neutral() then return false, OMQ.Prices.NEUTRAL_TEXT end   -- fix 808
    local h = H()
    if not (h and h.open) then return false, "open the auction house first (with the auction helper on)" end
    local api = A()
    if not (api and api.SendBrowseQuery and api.GetBrowseResults and api.SendSearchQuery) then return false, "this client has no browse list" end
    if OMQ.AHTest and OMQ.AHTest.Running and OMQ.AHTest.Running() then return false, "the test window is searching" end
    local queue = {}
    for _, sub in ipairs(F.SubsOf(F.method)) do            -- decision 796: a combined profile runs its parts one after the other
        local om = F.METHODS[sub].only
        if om then queue[#queue + 1] = { c = om.c, s = om.s, m = sub }   -- decision 731: one subcategory
        else for _, c in ipairs(F.CLASSES) do queue[#queue + 1] = { c = c, m = sub } end end
    end
    for k in pairs(lines) do lines[k] = nil end
    if not keep then                                       -- decision 794: the search loop keeps what it found
        for k in pairs(rows) do rows[k] = nil end          -- a new search: every offer is new
        F.hidden = {}                                      -- decision 789
    end
    newRun(queue)
    F.Build()
    local m = F.METHODS[F.method]
    if m.multi then status(string.format("searching the auction house for green gear (%s: %d profiles)...", m.label, #F.SubsOf(F.method)))
    else
        status(string.format("searching the auction house for green gear of level %d-%d (%s)...", m.minLevel or F.MIN_LEVEL,
            m.maxLevel or F.MAX_LEVEL, m.label))
    end
    return true
end

function F.Finish(why)
    if not run then return end
    local r = run
    run = nil
    local h = H()
    if h then h.quietUntil = nil end
    if not r.checkOnly then
        local st = r.stats                                 -- fix 854: the time line in /omq ah flip log
        r.log[#r.log + 1] = string.format("time: %.0f s - %d browse searches %.0f s, %d item searches %.0f s (%.1f s each, %d slow, %d sent again), not searched again: %d unchanged, %d held twice",
            now() - r.t0, r.qi, st.browse, st.items, st.itemTime, st.items > 0 and st.itemTime / st.items or 0, st.slow, st.retries, st.reused, st.held)
        F.last = { why = why, lines = r.lines, items = #r.items, secs = now() - r.t0, log = r.log, stats = st }
        db().log = r.log
    end
    F.Build()
    if why then status("search stopped: " .. why)
    elseif not r.checkOnly then
        status(string.format("%d flips among %d items with the suffixes (%d offers, %.0f s)", #list, #r.items, r.lines, now() - r.t0))
    end
    if F.loop and not r.checkOnly then                     -- decision 794: the next round 30 s later; a stop ends the loop
        if why then F.loop, F.loopAt = nil, nil else F.loopAt = now() + F.LOOP_GAP end
    end
    if h and h.Pump then pcall(h.Pump) end
end
function F.Cancel() F.loop, F.loopAt = nil, nil; if run then F.Finish("cancelled") end end
-- decision 794 (MadDadVibe): the lock next to Search - search again and again, 30 s after each search (also when
-- not everything was bought); what was found stays in the list, new finds are added, a found-again item is one row
-- with its new offers. Buying stays the player's click. Stops with the lock, Cancel or when the auction house closes.
F.LOOP_GAP = 5            -- fix 795 (MadDadVibe): 5 s instead of 30
F.LOOP_RETRY = 5
function F.StartLoop()
    if not F.METHODS[F.method or ""] then return false, "choose a method first" end
    F.loop, F.loopAt = true, nil
    if run and run.checkOnly then F.loopAt = now(); return true end   -- the buy check first, then the search
    if run then return true end                            -- a search runs: the loop follows it
    local ok, why = F.Start(nil, true)
    if not ok then F.loop = nil; return false, why end
    return true
end
function F.StopLoop()
    F.loop, F.loopAt = nil, nil
    if run and not run.checkOnly then F.Finish("cancelled") end
end
function F.LoopLeft() return (F.loop and F.loopAt and not run) and math.max(0, math.ceil(F.loopAt - now())) or nil end
function F.LoopTick()
    if not (F.loop and F.loopAt) or run or now() < F.loopAt then return false end
    local h = H()
    if not (h and h.open) then F.loop, F.loopAt = nil, nil; return false end
    F.loopAt = nil
    local ok = F.Start(nil, true)
    if not ok then F.loopAt = now() + F.LOOP_RETRY end      -- the price scan or the test window: a little later
    return ok and true or false
end

-- a row searched again for a click: ahead of everything else; without a running search a short one just for it
function F.Check(r)
    local e = { ks = r.ks, key = r.itemKey, id = r.itemID, name = r.name, icon = r.icon, m = r.m }
    if not run then
        local h = H()
        if not (h and h.open) then return false end
        newRun({})
        run.checkOnly, run.state, run.gapAt = true, "gap", now() - 10
    end
    for _, x in ipairs(run.checks) do if x.ks == e.ks then return true end end
    table.insert(run.checks, 1, e)
    r.checking = true
    F.Step()
    return true
end

----------------------------------------------------------------------
-- Buying (from a click)
----------------------------------------------------------------------
local function fresh(r)
    return r.fresh and r.offers and #r.offers > 0 and B().Fresh(r)
end
function F.Ready(r) return fresh(r) and true or false end

function F.Buy(r)
    local b, h = B(), H()
    if not (type(r) == "table" and h.open) then return false end
    if r.bought or b.Busy() then return false end
    if F.MAX_HELD and F.Held(r.itemID, r.name) >= F.MAX_HELD then   -- fix 750: already 2 of it
        r.bought = true; F.Build()
        OMQ:Print("item flips: you already have " .. F.MAX_HELD .. "x " .. (r.name or "this item"))
        return false
    end
    if fresh(r) then
        r.paid, r.paidLink = r.offers[1].buyout, r.offers[1].link
        r.hold = now() + (b.FRESH or 10)
        return b.Buy(r, 1)
    end
    if run and run.q and run.q.kind == "item" and run.q.check and run.q.e.ks == r.ks then return false end   -- on its way
    return F.Check(r)
end
function F.BuyNext() return F.Buy(list[1]) end

-- the purchase of one offer is through (or refused)
function F.OnDone(r, ok)
    if ok then
        F.bought.n = F.bought.n + 1
        F.bought.spent = F.bought.spent + (r.paid or 0)
        F.bought.worth = F.bought.worth + (r.sell and math.floor(r.sell * (1 - F.CUT)) or 0)
        F.lastName, F.lastKey, F.lastProf = r.name, r.itemKey, single(r.m or F.method)   -- decision 933: the buying profile
        F.Remember(r.itemID, r.paid, r.sell, F.LinkSuffix(r.paidLink))
        F.lastName, F.lastKey, F.lastProf = nil, nil, nil
        if not (r.offers and #r.offers > 0) then r.bought = true end
    else
        r.fresh, r.hold = nil, nil
    end
    F.Build()
end

-- the flips I bought: never to the vendor or the enchanter, never posted under what they cost
function F.Remember(id, paid, sell, sfx)
    if not id then return end
    local o = db().owned
    local name = plainName(F.lastName)
    local k = F.PieceKey(id, name)                         -- decision 963: per item + suffix
    if o[id] then splitOld(o, id) end
    -- fix 879 (MadDadVibe): a new piece of an item whose old flip record is done (unsold too long or not posted in
    -- time) or forgotten starts a fresh record - it never takes over the old unsold hours ("96 h unsold" at once)
    local old = o[k]
    if old and (old.released or F.Expired(old) or stamp() - (old.t or 0) > F.KEEP_DAYS * 86400) then o[k] = nil end
    local x = o[k] or { n = 0, paid = 0, id = id }
    x.pk, x.id = k, id
    x.name = name or x.name
    x.n, x.paid, x.sell, x.t = x.n + 1, math.max(x.paid or 0, paid or 0), sell or x.sell, stamp()
    o[k] = x
    F.Note(id, "b", paid, F.lastName)
    x.sk = F.SuffixOf(F.lastName) or x.sk                  -- decision 743: the suffix of what I bought
    if F.lastProf and F.METHODS[F.lastProf] then x.prof = F.lastProf end   -- decision 933: the profile that bought it
    if type(F.lastKey) == "table" then                     -- fix 753: for the search from the blacklist
        x.key = { itemID = F.lastKey.itemID, itemLevel = F.lastKey.itemLevel, itemSuffix = F.lastKey.itemSuffix }
    end
    F.Stat(id, "b", paid, F.lastName)
    F.NameStat(id, "b", paid, F.lastName)                  -- decision 950
end

-- decision 735 (MadDadVibe): green BoE gear I looted (mailed to the flip character) is sold like a flip; what it "cost"
-- is its vendor price. Taken in at the bag scan of the auction helper, once per item while it is mine.
function F.LootGreen(it, classID, equipLoc, comm)
    if comm or not it or it.isBound then return false end
    if it.quality ~= 2 or not (classID == 2 or classID == 4) then return false end
    return type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_BAG"
end
function F.AdoptLoot(id, vendor, link, name)
    if type(id) ~= "number" or F.Owns(id, name or link) then return false end
    F.lastName = name or plainName(link)
    F.Remember(id, vendor or 0, nil, F.LinkSuffix(link))
    local x = F.Rec(id, F.lastName)
    F.lastName = nil
    if x then x.loot = true end
    local it = db().items and db().items[id]               -- F.Note (below) made it
    if it then it.loot = (it.loot or 0) + 1 end
    return true
end
function F.IsLoot(id, link)
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return false end
    local x = F.Rec(id, link)
    return x and x.loot and true or false
end

----------------------------------------------------------------------
-- decision 728 (MadDadVibe): the flip history (/omq flip) and the resale rules
-- Per item: bought, sold, came back unsold, vendored, spent and got (OMQDB.flip.items, kept for good); the totals
-- are their sums. A flip is posted up to REPOSTS times; one that came back unsold that often goes to the vendor
-- (no protection any more, the helper's "unsold" rule takes it). One that came back is posted again only while
-- that brings at least REPOST_GAIN over what it cost, after the cut - else it waits in the bags.
----------------------------------------------------------------------
F.SELL_FACTOR = 3        -- fix 730 (MadDadVibe): a flip is posted at up to 3 times its price (decision 725: 2)
F.SELL_MAX_CAP = 42000   -- fix 778 (MadDadVibe): never above 4.20 gold (rings and amulets: + their surcharge)
F.SELL_MIN_CAP = 9900    -- fix 751 (MadDadVibe): a cap under 1 gold is raised to 99 silver (cheap cloth not sold for a few silver)
F.REPOSTS = 5
F.UNSOLD_HOURS = 16      -- decision 761 (MadDadVibe): the summed auction house hours of the unsold auctions, not the rounds
F.REPOST_GAIN = 1.2
local function items()
    local d = db()
    d.items = d.items or {}
    return d.items
end
-- one event of an item: "b" bought (c = paid), "s" sold (c = the money of the mail), "u" unsold, "v" vendored (c = price)
function F.Note(id, kind, c, name)
    if type(id) ~= "number" then return end
    local it = items()[id] or { b = 0, s = 0, u = 0, v = 0, spent = 0, got = 0, cost = 0 }
    items()[id] = it
    if type(name) == "string" and not isSecret(name) then it.name = name end
    c = tonumber(c) or 0
    if kind == "b" then it.b, it.spent = it.b + 1, it.spent + c
    elseif kind == "s" then it.s, it.got = it.s + 1, it.got + c
    elseif kind == "u" then it.u = it.u + 1
    elseif kind == "v" then it.v, it.got = it.v + 1, it.got + c
        it.vg = (it.vg or 0) + c                           -- decision 846: the vendor money on its own (history tooltip)
    elseif kind == "d" then it.d, it.got = (it.d or 0) + 1, it.got + c end   -- decision 745: disenchanted (its value)
    it.t = stamp()
end
-- decision 846 (MadDadVibe): the flip history of an item for the item tooltip, only while the flipper is on.
-- Purely visual, no buy rule reads it. Returns the "Flip sold:" text and the "Flip vendor:" text (each nil when empty).
-- Sold: the last sale prices (the money of the sale mail, after the cut) newest first, older sales without a price
-- (before 1.15.0) as a count, and how often it came back unsold. Vendor: how often a flip of it went to the vendor or
-- the enchanter, the vendor price, and "blacklisted" when it is on the blacklist as a done flip.
F.HIST_PRICES = 4
function F.HistoryText(id, vendorEach, link)
    if type(id) ~= "number" or isSecret(id) or not F.Enabled() then return nil end
    local name = plainName(link)
    if not name then return nil end                        -- decision 963: only ever exactly this item + suffix
    local d = db()
    local want = F.PieceKey(id, name)
    local prices, back = {}, 0
    for i = #(d.times or {}), 1, -1 do
        local e = d.times[i]
        if e.id == id and e.n and F.PieceKey(id, e.n) == want then
            if e.s == 1 then
                if e.m then prices[#prices + 1] = e.m end
            else back = back + 1 end
        end
    end
    local r = d.names and d.names[F.NameKey(id, name)]     -- from 1.81.0 on; the time log names it from 1.90.0 on
    local sold = #prices
    if r and (r.s or 0) > sold then sold = r.s end
    if r and (r.u or 0) > back then back = r.u end
    local soldText
    if sold > 0 or back > 0 then
        local parts, sum = {}, 0
        for i, m in ipairs(prices) do
            sum = sum + m
            if i <= F.HIST_PRICES then parts[#parts + 1] = money(m) end
        end
        local t = string.format("%dx", sold)
        if #parts > 0 then
            t = t .. ": " .. table.concat(parts, ", ") .. (#prices > F.HIST_PRICES and ", ..." or "")
            if #prices > 1 then t = t .. "  (avg " .. money(math.floor(sum / #prices + 0.5)) .. ")" end
        end
        if back > 0 then t = t .. string.format(", %dx back unsold", back) end
        soldText = t
    end
    local v, de = r and r.v or 0, r and r.d or 0
    local black = d.black and d.black[F.NameKey(id, name)]
    if not black then
        for _, b in pairs(d.black or {}) do
            if b.id == id and b.done and b.name and F.PieceKey(id, b.name) == want then black = b; break end
        end
    end
    if black and not black.done then black = nil end
    if black and v + de == 0 then
        if type(black.why) == "string" and black.why:find("disenchanted") then de = 1 else v = 1 end
    end
    local vendText
    if v + de > 0 then
        local each = tonumber(vendorEach)
        local parts = {}
        if v > 0 then parts[#parts + 1] = string.format("%dx vendor", v) .. (each and each > 0 and (" " .. money(each)) or "") end
        if de > 0 then parts[#parts + 1] = string.format("%dx disenchanted", de) end
        vendText = table.concat(parts, ", ") .. (black and ", blacklisted" or "")
    end
    return soldText, vendText
end
-- decision 904 (MadDadVibe): the past result of an item in the Buy list. Profit = what its finished pieces brought
-- (sale mail after the cut, vendor or disenchant value) - what they cost - the deposits lost on relists; only items
-- with at least one finished piece (sold, vendored or disenchanted). Per item id (Forever links carry no suffix).
-- Green arrow up = made a profit, red arrow down = made a loss; the TOP_N items with the highest profit get a gold frame.
-- Purely visual: no buy rule reads it.
F.TOP_N = 20
function F.ItemProfit(id, name)                            -- decision 963: per item + suffix (OMQDB.flip.names)
    name = plainName(name)
    if type(id) ~= "number" or not name then return nil end
    local d = db()
    local it = d.names and d.names[F.NameKey(id, name)]
    if not it then return nil end
    local done = (it.s or 0) + (it.v or 0) + (it.d or 0)
    if done <= 0 then return nil end
    return math.floor((it.got or 0) - (it.cost or 0) - (it.fees or 0) + 0.5), done
end
function F.ProfitRanks()                                   -- name key (item + suffix) -> place 1..TOP_N among those with a profit
    local l = {}
    for k, it in pairs(db().names or {}) do
        local done = (it.s or 0) + (it.v or 0) + (it.d or 0)
        local p = done > 0 and math.floor((it.got or 0) - (it.cost or 0) - (it.fees or 0) + 0.5) or nil
        if p and p > 0 then l[#l + 1] = { k = k, p = p } end
    end
    table.sort(l, function(a, b) if a.p ~= b.p then return a.p > b.p end return a.k < b.k end)
    local r = {}
    for i = 1, math.min(F.TOP_N, #l) do r[l[i].k] = i end
    return r
end
F.TREND_UP = { 0.25, 0.95, 0.35 }                          -- the green of the upgrade arrows (decision 531)
F.TREND_DOWN = { 1.0, 0.25, 0.2 }
-- the result mail of a flip auction (AH.ScanMail via AH.Result); true when the helper's own unsold rule must not count it
-- decision 762 (MadDadVibe): every sale and every unsold return with its exact time (the mail's arrival), for the Time view
F.TIMES_KEEP = 5000
function F.NoteTime(id, sold, gain, at, got, name)
    local d = db()
    d.times = d.times or {}
    local l = d.times
    -- decision 802: m = the gold of the sale mail (the sales volume of the 24 h report)
    l[#l + 1] = { t = math.floor(tonumber(at) or stamp()), s = sold and 1 or 0, g = math.floor(tonumber(gain) or 0), id = id,
                  m = sold and math.floor(tonumber(got) or 0) or nil, n = plainName(name) }   -- decision 963: the item + suffix
    local e = l[#l]
    while #l > F.TIMES_KEEP do table.remove(l, 1) end
    if OMQ.FlipReport then OMQ.FlipReport.NoteDay(e) end   -- decision 939: the profit per day, kept for good
    if F.PaintReport then pcall(F.PaintReport) end
end
function F.Result(id, sold, got, name, at)
    local x = F.Rec(id, name)                              -- decision 963: exactly this item + suffix
    if not x then return false end
    name = plainName(name) or x.name
    if sold then
        local paid = x.paid or 0
        got = tonumber(got) or 0
        if x.dep and got > x.dep then got = got - x.dep end   -- decision 732: the mail gives the deposit back, not earned
        x.dep = nil
        local ahH = F.SaleAHHours(id, x, at)              -- decision 823: before the sale enters the time log
        F.NoteTime(id, true, got - paid, at, got, name)    -- decision 762; 802: the volume
        local tl = db().times
        if ahH and tl and tl[#tl] and tl[#tl].id == id then tl[#tl].ah = ahH end
        F.Note(id, "s", got, name)
        F.Stat(id, "s", got, name, paid)                   -- decision 743
        F.NameStat(id, "s", got, name, paid)               -- decision 950
        local it = items()[id]
        it.cost = (it.cost or 0) + paid                    -- what the sold pieces cost
        if x.durs then table.remove(x.durs, 1) end         -- decision 761
        x.n = (x.n or 1) - 1
        if x.n <= 0 then dropRec(x) end
        return false
    end
    F.Note(id, "u", 0, name)
    F.NoteTime(id, false, -(x.dep or 0), at, nil, name)    -- decision 762: the lost deposit
    F.Stat(id, "u", 0, name, nil, x.dep)                   -- decision 743
    F.NameStat(id, "u", 0, name, nil, x.dep)               -- decision 950
    local it = items()[id]
    it.fees = (it.fees or 0) + (x.dep or 0)                -- decision 732: the deposit of an unsold auction is lost
    x.dep = nil
    x.unsold = (x.unsold or 0) + 1
    local h = x.durs and table.remove(x.durs, 1) or F.PostHours()   -- decision 761: the hours this auction ran (842: unknown = the switch)
    x.ahHours = (x.ahHours or 0) + (tonumber(h) or 0)
    if F.UNSOLD_HOURS then
        if F.PieceHours(x) >= F.UNSOLD_HOURS then x.released = true; return false end   -- to the vendor now (fix 881: per piece)
    elseif x.unsold >= F.REPOSTS then x.released = true; return false end
    return true
end
-- sold at the vendor (UI/Vendor.lua): a flip that came back too often, or one sold by hand there
-- decision 791 (MadDadVibe): a done flip that goes to the vendor or is disenchanted is put on the blacklist for good,
-- with why: "done: 24 h unsold - vendor 35s (bought 1g10)". The item + suffix as bought (its item key) when known, else
-- by item and name ("name:<id>:<name>", checked in the searches by name)
function F.NameKey(id, name) return "name:" .. tostring(id) .. ":" .. tostring(name) end
function F.BlockedName(id, name)
    return type(name) == "string" and db().black[F.NameKey(id, name)] ~= nil or false
end
-- the name (item + suffix) of the piece that leaves: from its link, else one of the held names, else the item's name
function F.HeldName(id, link)
    local name = plainName(link)
    if name then return name end
    local x = F.Rec(id)
    return x and plainName(x.name) or nil
end
function F.BlackDone(id, way, value, link)
    if not F.Gone(id, link) then return false end
    local x = F.Rec(id, link)
    if not x then return false end
    local name = plainName(link) or plainName(x.name)
    if type(name) ~= "string" then return false end
    local _, short = F.DoneReason(id, link)
    local paid = x.paid or 0
    local why = string.format("%s - %s %s (bought %s)", (short or "done"):gsub("^flip ", ""),
        way == "disenchant" and "disenchanted" or "vendor", money(tonumber(value) or 0), money(paid))
    local k = x.key
    local ks = k and keyString(k) or F.NameKey(id, name)
    local icon
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if inst then local ok, _, _, _, _, ic = pcall(inst, id); if ok then icon = ic end end
    local fullLink = type(link) == "string" and not isSecret(link) and link:find("|H", 1, true) and link or nil
    db().black[ks] = { id = id, name = name, icon = icon, link = fullLink, t = stamp(), why = why, done = true,
                       key = k and { itemID = k.itemID, itemLevel = k.itemLevel, itemSuffix = k.itemSuffix } or nil }
    if F.RepaintBlack then pcall(F.RepaintBlack) end
    return true
end
function F.Vendored(id, price, link)
    local x = F.Rec(id, link)                              -- decision 963: exactly this item + suffix
    if not x then return end
    local name = plainName(link) or x.name
    local paid = x.paid or 0
    F.BlackDone(id, "vendor", price, link or x.name)       -- decision 791
    local it = items()[id]
    F.Note(id, "v", price)
    F.Stat(id, "v", price, name, paid)                     -- decision 743
    F.NameStat(id, "v", price, name, paid)                 -- decision 950
    F.Lost(paid - (tonumber(price) or 0))                  -- fix 754
    if x.released or F.Expired(x) then F.NoteVendored(id, price, x, link or x.name) end   -- unsold too long or 8x not posted (745, 998); 933: the link
    it = items()[id]
    it.cost = (it.cost or 0) + paid
    if x.ahHours and (x.n or 1) > 1 then x.ahHours = x.ahHours - x.ahHours / x.n end   -- fix 881: its share of the hours goes with it
    x.n = (x.n or 1) - 1
    if x.n <= 0 then dropRec(x) end
end
-- decision 802: every flip auction posted (time, item, price, hours) for the "on the AH" curve of the 24 h report
F.POSTLOG_DAYS = 4
function F.LogPost(id, price, hours, name)
    local d = db()
    d.postLog = d.postLog or {}
    local l, t = d.postLog, stamp()
    l[#l + 1] = { t = t, id = id, p = math.floor(tonumber(price) or 0), h = tonumber(hours) or 2, c = F.CharKey and F.CharKey() or nil,
                  n = plainName(name) }                    -- decision 963: the item + suffix
    while l[1] and (#l > 3000 or t - (l[1].t or 0) > F.POSTLOG_DAYS * 86400) do table.remove(l, 1) end
    if F.PaintReport then pcall(F.PaintReport) end
end
function F.Unposted(id)                                     -- the post did not happen (auction helper: "click again")
    local l = db().postLog
    for i = #(l or {}), 1, -1 do
        if l[i].id == id and stamp() - (l[i].t or 0) <= 300 then table.remove(l, i); return true end
    end
    return false
end
function F.Posted(id, deposit, price, link)
    local x = F.Rec(id, link)
    if x then
        x.posts, x.t, x.dep = (x.posts or 0) + 1, stamp(), tonumber(deposit) or 0
        x.durs = x.durs or {}                               -- decision 761: how long each auction runs, oldest first
        x.durs[#x.durs + 1] = F.PostHours()
        F.LogPost(id, price, x.durs[#x.durs], x.name)       -- decision 802: what stands in the AH, per hour
        F.Verdict(id, "posted", string.format("posted%s for %d h", type(price) == "number" and (" at " .. money(price)) or "", x.durs[#x.durs]), link)
    end
end
-- decision 780 (MadDadVibe): every flip keeps its last decision of the auction helper - posted, or why it stays in the
-- bags (with the numbers) - and its time; shown in the item tooltip ("Flip last:") and in the sell list
function F.Verdict(id, code, text, link)
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return end
    local x = F.Rec(id, link)
    if not x or type(text) ~= "string" then return end
    local w = x.why
    if w and w.c == code and w.s == text then return end   -- the same decision again: its first time stays
    x.why = { c = code, s = text, t = stamp() }
end
function F.VerdictText(id, link)
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return nil end
    local x = F.Rec(id, link)
    local w = x and x.why
    if not (w and w.s) then return nil end
    local h, m = F.BerlinClock(w.t)
    if type(h) ~= "number" then return w.s end
    return string.format("%s (%02d:%02d)", w.s, h, m or 0)
end
-- fix 881 (MadDadVibe): the unsold hours of a record are summed over all its pieces (two of the same item in the AH
-- at once, both back after 8 h = 16 h), so the limit is checked per piece: the summed hours / the pieces held
function F.PieceHours(x)
    if type(x) ~= "table" then return 0 end
    return (x.ahHours or (x.unsold or 0) * 2) / math.max(1, tonumber(x.n) or 1)
end
-- decision 761: once, the old records get hours for their unsold rounds (2 h each); released early ones come back
function F.MigrateHours()
    local d = db()
    if d.hoursDone or not F.UNSOLD_HOURS then return end
    d.hoursDone = true
    for _, x in pairs(d.owned) do
        if type(x) == "table" then
            x.ahHours = x.ahHours or (x.unsold or 0) * 2
            if x.released and x.ahHours < F.UNSOLD_HOURS and (x.n or 1) < 100 then x.released = nil end
        end
    end
end
-- fix 879: once, a record that a new purchase joined after it was done (bought after its last post, still marked
-- done) is a fresh flip again: no unsold hours, its 48 h run from the purchase. Returns how many were repaired.
function F.FixRebought()
    local d = db()
    if d.rebuyFixed then return 0 end
    d.rebuyFixed = true
    local last = {}
    for _, e in ipairs(d.postLog or {}) do
        if e.id and (e.t or 0) > (last[e.id] or 0) then last[e.id] = e.t end
    end
    local n, nowT = 0, stamp()
    for k, x in pairs(d.owned) do
        if type(x) == "table" and x.released and nowT - (x.t or 0) <= (F.POSTLOG_DAYS or 4) * 86400
           and (x.t or 0) > (last[x.id or k] or 0) + 60 then
            x.released, x.exit, x.ahHours, x.unsold, x.durs, x.posts, x.why, x.dep = nil, nil, 0, 0, nil, 0, nil, nil
            n = n + 1
        end
    end
    return n
end
-- fix 790 (MadDadVibe): the unsold limit is checked against the limit set now, not only when the auction came back.
-- A flip released under a lower limit (24 h unsold, limit was 16 h, now 34 h) is a flip again; when its 48 h without
-- a post have passed meanwhile, those start again now. Returns how many came back.
function F.RecheckUnsold()
    if not (F.UNSOLD_HOURS and OMQDB and OMQDB.flip and type(OMQDB.flip.owned) == "table") then return 0 end
    F.SplitOwned()
    local n = 0
    for _, x in pairs(OMQDB.flip.owned) do
        local h = type(x) == "table" and F.PieceHours(x) or nil   -- fix 881: per piece (also brings back the ones done too early)
        if h and x.released and h < F.UNSOLD_HOURS then
            x.released, x.exit = nil, nil
            n = n + 1
        elseif h and not x.released and not x.dep and h >= F.UNSOLD_HOURS then
            x.released = true                              -- fix 797: a lowered limit (60 -> 40 h) makes it done now
            n = n + 1                                      -- (one on the AH right now: when it comes back, as before)
        end
    end
    return n
end
-- a flip that came back: posted again only when it brings at least REPOST_GAIN times its price after the cut
function F.Waits(id, price, link)
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return false end
    local x = F.Rec(id, link)
    if not (x and (x.unsold or 0) >= 1 and x.paid and x.paid > 0) or type(price) ~= "number" then return false end
    -- decision 780: at the sell limit (4.20g, + the ring / amulet surcharge) it is posted, it can never get more
    if F.SELL_MAX_CAP and price >= F.SELL_MAX_CAP + F.JewelBonus(id) then return false end
    return price * (1 - F.CUT) < x.paid * F.REPOST_GAIN
end
function F.PaidAny(id, link)                               -- also for a done flip; without a name the highest of the item
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return nil end
    local x = F.Rec(id, link)
    if x then return x.paid end
    if plainName(link) then return nil end
    local m
    for _, r in ipairs(F.RecsOf(id)) do m = math.max(m or 0, r.paid or 0) end
    return m
end
----------------------------------------------------------------------
-- decision 743 (MadDadVibe): which suffixes sell - per suffix (and armor kind): bought, sold, came back, to the vendor,
-- spent, got, cost of the sold/vendored pieces, lost deposits. OMQDB.flip.sfx[key] = { all = rec, [subclass] = rec }.
-- Suffix from the item name (EN + DE), else the one remembered at the purchase, else "other".
----------------------------------------------------------------------
F.ARMOR_KINDS = { [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate" }
local function newRec() return { b = 0, s = 0, u = 0, v = 0, spent = 0, got = 0, cost = 0, fees = 0 } end
local function addRec(r, kind, c, cost, fee)
    c = tonumber(c) or 0
    if kind == "b" then r.b, r.spent = r.b + 1, r.spent + c
    elseif kind == "s" then r.s, r.got, r.cost, r.rev = r.s + 1, r.got + c, r.cost + (cost or 0), (r.rev or 0) + c
    elseif kind == "u" then r.u, r.fees = r.u + 1, r.fees + (tonumber(fee) or 0)
    elseif kind == "v" then r.v, r.got, r.cost = r.v + 1, r.got + c, r.cost + (cost or 0)
    elseif kind == "d" then r.d, r.got, r.cost = (r.d or 0) + 1, r.got + c, r.cost + (cost or 0) end
end
function F.KindOf(id)
    local c, sc = classOf(id)
    if c == 4 and F.ARMOR_KINDS[sc] then return sc end
    return 0                                                -- rings, amulets, cloaks of no kind, weapons
end
function F.Stat(id, kind, c, name, cost, fee)
    if type(id) ~= "number" then return end
    F.MigrateStats()                                       -- the old history first, so nothing counts twice
    local d = db()
    d.sfx = d.sfx or {}
    local x = d.owned and F.Rec(id, name)
    local key = F.SuffixOf(name) or (x and x.sk) or "other"
    local e = d.sfx[key] or { all = newRec() }
    d.sfx[key] = e
    local k = F.KindOf(id)
    e[k] = e[k] or newRec()
    addRec(e.all, kind, c, cost, fee)
    addRec(e[k], kind, c, cost, fee)
    F.MigrateBrackets()                                    -- decision 746: per level bracket of the buttons
    d.brk = d.brk or {}
    for _, b in ipairs(F.BracketsOf(id, name)) do
        d.brk[b] = d.brk[b] or newRec()
        addRec(d.brk[b], kind, c, cost, fee)
    end
    -- decision 933: per profile that really bought it (from 1.71.0 on; older pieces carry no profile)
    local p = (kind == "b" and F.lastProf) or (x and x.prof)
    if p and F.METHODS[p] then
        d.prof = d.prof or {}
        d.prof[p] = d.prof[p] or newRec()
        addRec(d.prof[p], kind, c, cost, fee)
    end
end
-- decision 950 (MadDadVibe): the same record per item + suffix as bought (the name), from 1.81.0 on, for the
-- blacklist suggestion "your profit with exactly this item". OMQDB.flip.names[F.NameKey(id, name)] = rec.
function F.NameStat(id, kind, c, name, cost, fee)
    if type(id) ~= "number" or type(name) ~= "string" or isSecret(name) then return end
    local d = db()
    d.names = d.names or {}
    local k = F.NameKey(id, name)
    local r = d.names[k] or newRec()
    d.names[k] = r
    addRec(r, kind, c, cost, fee)
    r.t = stamp()
end
-- decision 746: the buttons an item belongs to by its required level (plate 40-42 counts in both of its brackets)
function F.BracketsOf(id, name)
    local out = {}
    local lvl = reqLevelOf(id)
    if type(lvl) ~= "number" then return out end
    local c, sc = classOf(id)
    for _, key in ipairs(F.BUTTONS) do
        local m = F.METHODS[key]
        if m and m.multi then                              -- decision 796: the combined profiles count in their parts
        elseif m and lvl >= (m.minLevel or 0) and lvl <= (m.maxLevel or 999)
           and (not m.only or (c == m.only.c and sc == m.only.s)) then out[#out + 1] = key end
    end
    return out
end
-- once: the whole per-item history from before into the brackets (the level is known per item)
function F.MigrateBrackets()
    local d = db()
    if d.brkDone then return end
    d.brkDone = true
    d.brk = d.brk or {}
    for id, it in pairs(items()) do
        for _, b in ipairs(F.BracketsOf(id)) do
            local r = d.brk[b] or newRec()
            d.brk[b] = r
            for _, f in ipairs({ "b", "s", "u", "v", "d", "spent", "got", "cost", "fees" }) do r[f] = (r[f] or 0) + (it[f] or 0) end
            r.rev = (r.rev or 0) + ((it.s or 0) > 0 and (it.got or 0) or 0)   -- before: the sold pieces' money (vendor included)
        end
    end
end
function F.BracketRec(key)
    F.MigrateBrackets()
    local d = db()
    return (d.brk and d.brk[key]) or newRec()
end
-- the track record of one button, for its tooltip
function F.BracketTip(key)
    local r = F.BracketRec(key)
    return string.format("bought %d, sold %d, revenue %s", r.b, r.s, money(r.rev or 0)),
        string.format("back unsold %d, vendor %d, disenchanted %d, profit %s", r.u, r.v, r.d or 0, F.Signed(r.got - r.cost - r.fees))
end
function F.BracketRows()
    local out = {}
    for _, key in ipairs(F.BUTTONS) do
        local r = F.BracketRec(key)
        local profit = r.got - r.cost - r.fees
        local done = r.s + r.v + (r.d or 0)
        out[#out + 1] = { key = key, name = F.METHODS[key].label,
            text = string.format("bought %d, sold %d, back %d, vendor/DE %d", r.b, r.s, r.u, r.v + (r.d or 0)),
            result = "revenue " .. money(r.rev or 0) .. ", " .. F.Signed(profit), gain = done > 0 and profit or nil }
    end
    return out
end
-- the last flips that came back too often and went to the vendor
F.VENDOR_LOG = 10
-- decision 933: one row per piece, named after the piece sold (its link), not the item's last bought name; the lost
-- deposits are the item's whole history and are no longer taken off each piece again
function F.NoteVendored(id, price, x, link)
    local d = db()
    d.vlog = d.vlog or {}
    local it = items()[id] or {}
    local paid = x.paid or 0
    local name = plainName(link)
    if not name or name == "" then name = it.name or ("item " .. id) end
    table.insert(d.vlog, 1, { id = id, name = name, sk = F.SuffixOf(name) or x.sk or "other",
        back = x.unsold or 0, loss = (tonumber(price) or 0) - paid, t = stamp() })
    while #d.vlog > F.VENDOR_LOG do table.remove(d.vlog) end
end
-- once: the per-item history from before, where the stored name shows the suffix clearly
function F.MigrateStats()
    local d = db()
    if d.sfxDone then return end
    d.sfxDone = true
    d.sfx = d.sfx or {}
    for id, it in pairs(items()) do
        local key = F.SuffixOf(it.name)
        if key then
            local e = d.sfx[key] or { all = newRec() }
            d.sfx[key] = e
            local k = F.KindOf(id)
            e[k] = e[k] or newRec()
            for _, r in ipairs({ e.all, e[k] }) do
                for _, f in ipairs({ "b", "s", "u", "v", "spent", "got", "cost", "fees" }) do r[f] = r[f] + (it[f] or 0) end
            end
        end
    end
end
local function label(key)
    if key == "other" then return "other suffixes" end
    return "of the " .. key:sub(1, 1):upper() .. key:sub(2)
end
local function rate(r)
    local n = r.s + r.v + (r.d or 0)
    if n == 0 then return nil end
    return math.floor(r.s * 100 / n + 0.5)
end
-- fix 754 (MadDadVibe): the old loot adoption (decision 735, taken back in 742) took one item in again at every bag
-- scan once its flip was over: hundreds of "purchases" at its vendor price. Taken out of every record once; the
-- sales of looted pieces stay. Waits while an item's level or vendor price is not loaded yet.
function F.CleanLoot()
    local d = db()
    if d.lootClean then return true end
    local todo, missing = {}, false
    for id, it in pairs(items()) do
        if (it.loot or 0) > 0 then
            local per = vendorOf(id)
            if not per or not reqLevelOf(id) then
                missing = true                              -- fix 756: not in the game's cache (no longer in the bags): load it
                if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            else
                todo[#todo + 1] = { id = id, it = it, n = it.loot, per = per }
            end
        end
    end
    if missing then d.lootWait = true; return false end    -- GET_ITEM_INFO_RECEIVED tries again
    F.MigrateStats(); F.MigrateBrackets()                  -- the old history is in the records before it is cleaned
    local function sub(r, n, c)
        if not r then return end
        r.b = math.max(0, (r.b or 0) - n)
        r.spent = math.max(0, (r.spent or 0) - c)
    end
    for _, t in ipairs(todo) do
        local it, n = t.it, t.n
        local c = math.min(it.spent or 0, n * t.per)
        sub(it, n, c)
        it.loot = nil
        local key = F.SuffixOf(it.name) or "other"
        local e = d.sfx and d.sfx[key]
        if e then sub(e.all, n, c); sub(e[F.KindOf(t.id)], n, c) end
        for _, b in ipairs(F.BracketsOf(t.id)) do sub(d.brk and d.brk[b], n, c) end
    end
    for _, x in pairs(d.owned) do x.loot = nil end
    d.lootClean, d.lootWait = true, nil
    local st = F._Stats and F._Stats()
    if st and st:IsShown() then F.PaintStats() end
    return true
end

-- fix 754: what went to the vendor or the enchanter lost against its price (price paid minus vendor price or the
-- expected disenchant value), summed; the vendor log of before gives the first ones
function F.Lost(c)
    local d = db()
    if not d.lostInit then
        d.lostInit = true
        local s = 0
        for _, v in ipairs(d.vlog or {}) do s = s - (tonumber(v.loss) or 0) end
        d.lost = (d.lost or 0) + s
    end
    if c then d.lost = (d.lost or 0) + c end
    return d.lost or 0
end

-- fix 766: once after the loot cleanup, no record holds more pieces than were bought and not sold, vendored or
-- disenchanted (the loot adoptions left 181 pieces of one item in the records)
function F.FixOwned()
    local d = db()
    if d.ownedFixed or not d.lootClean then return end
    d.ownedFixed = true
    F.SplitOwned()
    local its = items()
    for k, x in pairs(d.owned) do
        local it = type(x) == "table" and its[x.id or k]
        if it and (x.n or 1) > 2 * (F.MAX_HELD or 2) then   -- only the impossible ones (old loot flips stay, decision 742)
            local left = (it.b or 0) - (it.s or 0) - (it.v or 0) - (it.d or 0)
            if left <= 0 then d.owned[k] = nil
            elseif (x.n or 1) > left then x.n = left end
        end
    end
end
-- what is still out (bags and auction house): the price paid and the vendor price of every open piece
function F.OpenPieces()
    F.FixOwned()
    F.SplitOwned()
    local spent, vend, n = 0, 0, 0
    for key, x in pairs(db().owned) do
        if type(x) == "table" and stamp() - (x.t or 0) <= F.KEEP_DAYS * 86400 then
            local k = x.n or 1
            n = n + k
            spent = spent + k * (x.paid or 0)
            vend = vend + k * (vendorOf(x.id or key) or 0)
        end
    end
    return spent, vend, n
end

function F.Totals()
    F.CleanLoot()
    local t = { b = 0, s = 0, u = 0, v = 0, d = 0, spent = 0, got = 0, cost = 0, fees = 0 }
    for _, it in pairs(items()) do
        for k in pairs(t) do t[k] = t[k] + (it[k] or 0) end
    end
    t.profit = t.got - t.cost - t.fees                    -- what the sold and vendored pieces brought over their price, minus lost deposits
    t.open, t.openVendor, t.openN = F.OpenPieces()
    t.lost = F.Lost()
    return t
end
local function signed(c)
    if c < 0 then return "-" .. money(-c) end
    return "+" .. money(c)
end
F.Signed = signed
-- decision 792 (MadDadVibe): the average margin, weighted by what was paid.
-- per sale: what the sold pieces brought after the cut over what they cost. The records keep the sold and the vendored /
-- disenchanted pieces together, so: profit of the sales = got - cost + lost (lost = paid - vendor price of the others),
-- cost of the sold pieces = sold pieces x the average price paid per item.
-- after losses: the Profit row (also the vendor / disenchant losses and the lost deposits) over all that was paid.
function F.Margin(t)
    t = t or F.Totals()
    local soldCost = 0
    for _, it in pairs(items()) do
        local b, sp = it.b or 0, it.spent or 0
        if (it.s or 0) > 0 and b > 0 then soldCost = soldCost + (it.s or 0) * sp / b end
    end
    local soldProfit = t.got - t.cost + (t.lost or 0)
    local sale = soldCost > 0 and soldProfit / soldCost or nil
    local after = t.cost > 0 and t.profit / t.cost or nil
    return sale, after, math.floor(soldProfit + 0.5), math.floor(soldCost + 0.5)
end
local function pct(v)
    if not v then return "-" end
    local n = math.floor(v * 100 + 0.5 + 1e-9)
    return (n >= 0 and "+" or "") .. n .. " %"
end
F.Pct = pct
-- the numbers on top of the Stats tab (and of /omq flip in the chat)
function F.Rows()
    local t = F.Totals()
    local w = F.Worth()                                   -- decision 782
    return {
        { "Bought", string.format("%d for %s", t.b, money(t.spent)) },
        { "Sold", string.format("%d for %s", t.s, money(t.got)) },
        { "Profit", signed(t.profit) .. " (paid " .. money(t.cost) .. ")" },   -- fix 758; fix 766: what the sold ones cost
        (function()                                                             -- decision 792
            local sale, after = F.Margin(t)
            return { "Average margin", pct(sale) .. " per sale (" .. pct(after) .. " after losses)", "margin" }
        end)(),
        { "Avg. time to sale", F.SaleTimeText(), "saletime" },                 -- decision 813
        { "Came back unsold", tostring(t.u) },
        { "To the vendor / disenchanted", t.v .. " / " .. t.d },   -- decision 745
        { "Lost to vendor / disenchant", money(math.max(0, t.lost)) .. (t.lost < 0 and (" (" .. signed(-t.lost) .. ")") or "") },
        { "Deposits lost (unsold)", money(t.fees) },
        { "Still out (bags / AH)", string.format("%s (%d pieces)", money(t.open), t.openN) },
        { "Still out at the vendor", money(t.openVendor) },
    }
end
-- decision 814 (MadDadVibe): four big numbers with icons on top of the Stats tab (where the other tabs have buttons):
-- worth by AH, worth by vendor, my auctions, profit today (since midnight, Berlin); the hover says what each is
F.TILES = {
    { key = "ah", icon = "Interface\\Minimap\\Tracking\\Auctioneer" },
    { key = "vendor", icon = "Interface\\GossipFrame\\VendorGossipIcon" },
    { key = "auctions", icon = "Interface\\Icons\\INV_Misc_Note_01" },
    { key = "today", icon = "Interface\\Icons\\INV_Misc_Coin_01" },
}
function F.ProfitToday(nowT)
    nowT = tonumber(nowT) or stamp()
    local h, m = F.BerlinClock(nowT)
    local start = nowT - (h or 0) * 3600 - (m or 0) * 60 - (nowT % 60)
    local g, n = 0, 0
    for _, e in ipairs(db().times or {}) do
        if (tonumber(e.t) or 0) >= start then g = g + (tonumber(e.g) or 0); if e.s == 1 then n = n + 1 end end
    end
    return g, n, start
end
-- fix 824 (MadDadVibe): what makes up the profit today - sales (mail gold), what the sold flips cost, lost relist deposits;
-- sales from before 1.15.0 have no mail gold (only their profit)
function F.TodayParts(nowT)
    local _, _, start = F.ProfitToday(nowT)
    local r = { sales = 0, cost = 0, dep = 0, ns = 0, nu = 0, old = 0, no = 0 }
    for _, e in ipairs(db().times or {}) do
        if (tonumber(e.t) or 0) >= start then
            local g = tonumber(e.g) or 0
            if e.s == 1 then
                r.ns = r.ns + 1
                if e.m then r.sales = r.sales + e.m; r.cost = r.cost + (e.m - g) else r.old = r.old + g; r.no = r.no + 1 end
            else r.nu = r.nu + 1; r.dep = r.dep - g end
        end
    end
    return r
end
local function goldText(c)
    c = tonumber(c) or 0
    local gold = math.floor(math.abs(c) / 10000)
    local txt = gold >= 1 and (gold .. "g") or (math.floor(math.abs(c) / 100) % 100 .. "s")
    return (c < 0 and "-" or "") .. txt
end
function F.TileValues()
    local w = F.Worth()
    local g = F.ProfitToday()
    return { ah = goldText(w.ah), vendor = goldText(w.vendor), auctions = tostring(w.ahN or 0), today = (g > 0 and "+" or "") .. goldText(g) }, g
end
function F.History()
    local out = { "item flips:" }
    for _, h in ipairs(F.Rows()) do out[#out + 1] = "  " .. h[1] .. ": " .. h[2] end
    return out
end

-- the detailed stats: one row per search profile, suffix or armor type
local function detail(name, r, key)
    local profit = (r.got or 0) - (r.cost or 0) - (r.fees or 0)
    local done = (r.s or 0) + (r.v or 0) + (r.d or 0)
    return { key = key, name = name, b = r.b or 0, s = r.s or 0, u = r.u or 0, v = (r.v or 0) + (r.d or 0),
             gain = done > 0 and profit or nil, result = done > 0 and signed(profit) or "-" }
end
-- decision 933: a profile with purchases of its own shows what it really bought; until then the old numbers by level
-- (they overlap: Snacks, Plate and Dual Spec count in the level brackets too), marked "(by level)"
function F.ProfileRows()
    F.CleanLoot()
    local out = {}
    local own = db().prof or {}
    for _, key in ipairs(F.BUTTONS) do
        local r = own[key]
        if r and (r.b or 0) > 0 then out[#out + 1] = detail(F.METHODS[key].label, r, key)
        else out[#out + 1] = detail(F.METHODS[key].label .. " (by level)", F.BracketRec(key), key) end
    end
    return out
end
function F.SuffixRows()
    F.MigrateStats()
    F.CleanLoot()
    local out = {}
    for key, e in pairs(db().sfx or {}) do
        local r = e.all
        local tip = {}
        for k = 1, 4 do
            local a = e[k]
            if a and a.b + a.s + a.u + a.v > 0 then
                local q = rate(a)
                tip[#tip + 1] = string.format("%s: bought %d, sold %d, back %d, vendor %d%s", F.ARMOR_KINDS[k], a.b, a.s, a.u, a.v,
                    q and (", " .. q .. "% sold") or "")
            end
        end
        local row = detail(label(key), r, key)
        row.rate, row.tip = rate(r), tip
        out[#out + 1] = row
    end
    table.sort(out, function(a, b)
        if (a.rate or -1) ~= (b.rate or -1) then return (a.rate or -1) > (b.rate or -1) end
        return a.key < b.key
    end)
    return out
end
-- armor type by the item: cloth, leather, mail, plate, back (cloaks), ring, amulet
F.TYPES = { "cloth", "leather", "mail", "plate", "back", "ring", "amulet" }
F.TYPE_NAMES = { cloth = "Cloth", leather = "Leather", mail = "Mail", plate = "Plate", back = "Back", ring = "Ring", amulet = "Amulet" }
function F.TypeOf(id)
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not inst then return nil end
    local ok, _, _, _, loc, _, c, sc = pcall(inst, id)
    if not ok then return nil end
    if loc == "INVTYPE_CLOAK" then return "back" end
    if loc == "INVTYPE_FINGER" then return "ring" end
    if loc == "INVTYPE_NECK" then return "amulet" end
    if c == 4 and F.ARMOR_KINDS[sc] then return F.ARMOR_KINDS[sc] end
    return nil
end
function F.TypeRows()
    F.CleanLoot()
    local by = {}
    for id, it in pairs(items()) do
        local k = F.TypeOf(id)
        if k then
            local r = by[k] or newRec()
            by[k] = r
            for _, f in ipairs({ "b", "s", "u", "v", "d", "got", "cost", "fees" }) do r[f] = (r[f] or 0) + (it[f] or 0) end
        end
    end
    local out = {}
    for _, k in ipairs(F.TYPES) do out[#out + 1] = detail(F.TYPE_NAMES[k], by[k] or newRec(), k) end
    return out
end
-- decision 762 (MadDadVibe): when flips sell - four times of day, then the weekdays (Berlin time, the mail's arrival)
F.DAY_PARTS = { { 0, 6, "Night 0-6" }, { 6, 12, "Morning 6-12" }, { 12, 18, "Midday 12-18" }, { 18, 24, "Evening 18-24" } }
F.WEEKDAYS = { { 2, "Monday" }, { 3, "Tuesday" }, { 4, "Wednesday" }, { 5, "Thursday" }, { 6, "Friday" }, { 7, "Saturday" }, { 1, "Sunday" } }
function F.TimeRows()
    local parts, days = {}, {}
    for i = 1, #F.DAY_PARTS do parts[i] = { s = 0, u = 0, g = 0 } end
    for i = 1, 7 do days[i] = { s = 0, u = 0, g = 0 } end
    for _, e in ipairs(db().times or {}) do
        local h, _, wd = F.BerlinClock(e.t)
        local function add(r)
            if e.s == 1 then r.s = r.s + 1 else r.u = r.u + 1 end
            r.g = r.g + (e.g or 0)
        end
        for i, p in ipairs(F.DAY_PARTS) do if h >= p[1] and h < p[2] then add(parts[i]) end end
        if wd and days[wd] then add(days[wd]) end
    end
    local out = {}
    local function row(name, r, key)
        local any = r.s + r.u > 0
        out[#out + 1] = { key = key, name = name, b = "", s = r.s, u = r.u, v = "", gain = any and r.g or nil, result = any and signed(r.g) or "-",
                          rate = any and math.floor(r.s * 100 / (r.s + r.u) + 0.5) or nil }
    end
    for i, p in ipairs(F.DAY_PARTS) do row(p[3], parts[i], "p" .. i) end
    for _, w in ipairs(F.WEEKDAYS) do row(w[2], days[w[1]], "d" .. w[1]) end
    local hs, all, est = F.HoursToSell()                 -- decision 823
    out[#out + 1] = { key = "hs", name = est > 0 and string.format("Hours to sell (%d est.)", est) or "Hours to sell",
                      b = "share", s = "sold", u = "", v = "from here", result = "avg profit" }
    for i, r in ipairs(hs) do
        out[#out + 1] = { key = "hs" .. i, name = r.hi and string.format("%d-%d h", r.lo, r.hi) or string.format("%d+ h", r.lo),
                          b = all > 0 and string.format("%d%%", math.floor(r.n * 100 / all + 0.5)) or "-", s = r.n, u = "",
                          v = r.from, gain = r.avg, result = r.avg and signed(r.avg) or "-" }
    end
    local tm, tall = F.SaleMinutes()                     -- MadDadVibe 2026-12-16: time in the selling auction
    out[#out + 1] = { key = "tm", name = "Time in AH until sold", b = "share", s = "sold", u = "", v = "from here", result = "avg profit" }
    for i, r in ipairs(tm) do
        if r.hi or r.n > 0 then
            out[#out + 1] = { key = "tm" .. i, name = r.name,
                              b = tall > 0 and string.format("%d%%", math.floor(r.n * 100 / tall + 0.5)) or "-", s = r.n, u = "",
                              v = r.from, gain = r.avg, result = r.avg and signed(r.avg) or "-" }
        end
    end
    return out
end
-- fix 777 (MadDadVibe): by equipment slot (head, feet, ..., ring, amulet, trinket each on its own)
F.SLOTS = { { "head", "Head" }, { "neck", "Amulet" }, { "shoulder", "Shoulder" }, { "back", "Back" }, { "chest", "Chest" },
    { "wrist", "Wrist" }, { "hands", "Hands" }, { "waist", "Waist" }, { "legs", "Legs" }, { "feet", "Feet" },
    { "finger", "Ring" }, { "trinket", "Trinket" }, { "offhand", "Off-hand / shield" }, { "weapon", "Weapon" } }
F.SLOT_OF = { INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
    INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_WAIST = "waist",
    INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger", INVTYPE_TRINKET = "trinket",
    INVTYPE_SHIELD = "offhand", INVTYPE_HOLDABLE = "offhand", INVTYPE_WEAPON = "weapon", INVTYPE_2HWEAPON = "weapon",
    INVTYPE_WEAPONMAINHAND = "weapon", INVTYPE_WEAPONOFFHAND = "weapon", INVTYPE_RANGED = "weapon", INVTYPE_RANGEDRIGHT = "weapon" }
function F.SlotOf(id)
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not inst then return nil end
    local ok, _, _, _, loc = pcall(inst, id)
    return ok and F.SLOT_OF[loc] or nil
end
function F.SlotRows()
    F.CleanLoot()
    local by = {}
    for id, it in pairs(items()) do
        local k = F.SlotOf(id)
        if k then
            local r = by[k] or newRec()
            by[k] = r
            for _, f in ipairs({ "b", "s", "u", "v", "d", "got", "cost", "fees" }) do r[f] = (r[f] or 0) + (it[f] or 0) end
        end
    end
    local out = {}
    for _, sl in ipairs(F.SLOTS) do
        if by[sl[1]] or (sl[1] ~= "offhand" and sl[1] ~= "weapon") then out[#out + 1] = detail(sl[2], by[sl[1]] or newRec(), sl[1]) end
    end
    return out
end
F.STATS_VIEWS = { { "prof", "Profiles" }, { "sfx", "Suffixes" }, { "type", "Armor type" }, { "slot", "Slots" }, { "time", "Time" } }
F.statsView = "prof"
function F.DetailRows(view)
    view = view or F.statsView
    if view == "sfx" then return F.SuffixRows() elseif view == "type" then return F.TypeRows() elseif view == "time" then return F.TimeRows() elseif view == "slot" then return F.SlotRows() end
    return F.ProfileRows()
end

----------------------------------------------------------------------
-- The Stats tab of the flip helper (fix 754): the numbers on top, below them the detailed stats by profile, suffix
-- or armor type (bought, sold, back, vendor, gold). It replaces the history window of decision 732.
----------------------------------------------------------------------
F.STATS_ROWS = 10
F.HEAD_ROWS = 11          -- decision 782; 792: the margin row; 813: the time to sale; 814: the worth rows are tiles now
F.statsOffset = 0
local stats
local SGOLD = { 0.89, 0.71, 0.29 }
local COLS = { { "b", 112 }, { "s", 150 }, { "u", 188 }, { "v", 226 } }   -- fix 757: room for the gold on the right
local function statsBuild(panel)
    stats = CreateFrame("Frame", "OneMoreQuestFlipStats", panel or UIParent)
    if panel and panel.box and stats.SetFrameLevel then stats:SetFrameLevel(panel.box:GetFrameLevel() + 2) end
    stats.tiles = {}                                         -- decision 814: above the stats, in the box's top strip
    for i, t in ipairs(F.TILES) do
        local b = CreateFrame("Frame", nil, stats)
        b:SetSize(84, 34); b:SetPoint("BOTTOMLEFT", stats, "TOPLEFT", 16 + (i - 1) * 88, 4)
        b:EnableMouse(true)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.165, 0.141, 0.086, 0.6)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(24, 24); b.icon:SetPoint("LEFT", 4, 0); b.icon:SetTexture(t.icon)
        b.value = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); b.value:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
        b.value:SetJustifyH("LEFT"); b.value:SetWidth(52)
        if b.value.SetWordWrap then b.value:SetWordWrap(false) end
        b.key = t.key
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            for n, line in ipairs(F.WorthTip(self.key)) do
                if n == 1 then GameTooltip:AddLine(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        stats.tiles[i] = b
    end
    stats.head = {}
    for i = 1, F.HEAD_ROWS do
        local l = stats:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        l:SetPoint("TOPLEFT", 16, -4 - (i - 1) * 16); l:SetJustifyH("LEFT")
        l:SetTextColor(0.95, 0.82, 0.48)
        local v = stats:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        v:SetPoint("TOPLEFT", 176, -4 - (i - 1) * 16); v:SetWidth(188); v:SetJustifyH("LEFT")
        if v.SetWordWrap then v:SetWordWrap(false) end      -- fix 758: never into the next line
        -- decision 782: the worth rows explain themselves on hover
        local hot = CreateFrame("Frame", nil, stats)
        hot:SetPoint("TOPLEFT", 14, -2 - (i - 1) * 16); hot:SetSize(352, 16)
        hot:EnableMouse(true)
        hot:SetScript("OnEnter", function(self)
            if not (self.kind and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            for n, line in ipairs(F.WorthTip(self.kind)) do
                if n == 1 then GameTooltip:AddLine(line) else GameTooltip:AddLine(line, 1, 1, 1) end
            end
            GameTooltip:Show()
        end)
        hot:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        stats.head[i] = { l = l, v = v, hot = hot }
    end
    local y = 4 + F.HEAD_ROWS * 16 + 10
    stats.views = {}
    for i, vw in ipairs(F.STATS_VIEWS) do
        local b = F._button(stats, 56, 24, vw[2], function()   -- decision 762, fix 777: five buttons; 802, 939: narrower
            F.statsView = vw[1]
            F.statsOffset = 0
            F.PaintStats()
        end)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 59, -y)
        b.view = vw[1]
        stats.views[i] = b
    end
    -- decision 802: the 24 h report window
    stats.report = F._button(stats, 32, 24, "24h", function() F.ToggleReport() end)
    stats.report:SetPoint("TOPLEFT", 16 + #F.STATS_VIEWS * 59, -y)
    stats.report.text:SetTextColor(0.4, 0.75, 1)
    stats.report:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("24 h report")
        GameTooltip:AddLine("Sales per hour (green bars), sales volume (blue curve), profit, and an hour table", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    -- decision 939: the lifetime report (coin button right of 24h)
    stats.life = F._button(stats, 24, 24, "", function() if OMQ.FlipReport then OMQ.FlipReport.Toggle() end end)
    stats.life:SetPoint("TOPLEFT", 16 + #F.STATS_VIEWS * 59 + 35, -y)
    stats.life.icon = stats.life:CreateTexture(nil, "ARTWORK"); stats.life.icon:SetSize(18, 18); stats.life.icon:SetPoint("CENTER")
    stats.life.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    stats.life:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Flip report")
        GameTooltip:AddLine("Lifetime overview of all flips (all characters): profit, where the gold went, hall of fame, milestones. Also /omq flip report", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    y = y + 32
    -- the column heads
    local function col(parent, x, w, justify, font)
        local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
        t:SetPoint("TOPLEFT", x, 0); t:SetWidth(w); t:SetJustifyH(justify)
        return t
    end
    local hd = CreateFrame("Frame", nil, stats)
    hd:SetPoint("TOPLEFT", 0, -y); hd:SetSize(380, 16)
    hd.name = col(hd, 16, 100, "LEFT", "GameFontDisableSmall")
    for _, c in ipairs(COLS) do hd[c[1]] = col(hd, c[2], 40, "RIGHT", "GameFontDisableSmall") end
    hd.g = col(hd, 266, 98, "RIGHT", "GameFontDisableSmall")
    hd.b:SetText("bought"); hd.s:SetText("sold"); hd.u:SetText("back"); hd.v:SetText("vendor"); hd.g:SetText("gold")
    stats.colHead = hd
    y = y + 18
    stats.listY = y
    stats.rows = {}
    for i = 1, F.STATS_ROWS do
        local r = CreateFrame("Frame", nil, stats)
        r:SetPoint("TOPLEFT", 0, -(y + (i - 1) * 18)); r:SetSize(380, 18)
        r:EnableMouse(true)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetPoint("TOPLEFT", 14, 0); r.bg:SetSize(352, 17)
        r.bg:SetColorTexture(0.11, 0.122, 0.153, 1)
        r.name = col(r, 18, 96, "LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.name:SetPoint("TOPLEFT", 18, -3)
        for _, c in ipairs(COLS) do r[c[1]] = col(r, c[2], 40, "RIGHT"); r[c[1]]:SetPoint("TOPLEFT", c[2], -3) end
        r.g = col(r, 266, 96, "RIGHT"); r.g:SetPoint("TOPLEFT", 266, -3)
        r:SetScript("OnEnter", function(self)
            local d = self.data
            if not (d and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(d.name)
            if d.b == "" then GameTooltip:AddLine(string.format("sold %d, back unsold %d", d.s, d.u), 1, 1, 1)   -- decision 762
            else GameTooltip:AddLine(string.format("bought %d, sold %d, back %d, vendor/DE %d", d.b, d.s, d.u, d.v), 1, 1, 1) end
            if d.rate then GameTooltip:AddLine(d.rate .. "% of the finished ones sold", 0.8, 0.8, 0.8) end
            for _, l in ipairs(d.tip or {}) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        stats.rows[i] = r
    end
    stats:EnableMouseWheel(true)
    stats:SetScript("OnMouseWheel", function(_, d)
        local n = #F.DetailRows()
        F.statsOffset = math.max(0, math.min(math.max(0, n - F.STATS_ROWS), F.statsOffset - d))
        F.PaintStats()
    end)
    stats.more = stats:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
end
function F.PaintStats()
    if not (stats and stats:IsShown()) then return 0 end
    local vals, today = F.TileValues()                      -- decision 814
    for _, b in ipairs(stats.tiles or {}) do
        b.value:SetText(vals[b.key] or "")
        if b.key == "today" then
            if today < 0 then b.value:SetTextColor(1, 0.3, 0.3) elseif today > 0 then b.value:SetTextColor(0.3, 1, 0.4) else b.value:SetTextColor(0.93, 0.93, 0.95) end
        else b.value:SetTextColor(SGOLD[1], SGOLD[2], SGOLD[3]) end
    end
    for i, h in ipairs(F.Rows()) do
        local hd = stats.head[i]
        if hd then hd.l:SetText(h[1]); hd.v:SetText(h[2]); hd.hot.kind = h[3] end
    end
    for _, b in ipairs(stats.views) do
        local on = b.view == F.statsView
        if on then b.bg:SetColorTexture(SGOLD[1], SGOLD[2], SGOLD[3], 1) else b.bg:SetColorTexture(0.2, 0.21, 0.25, 1) end
        if on then b.text:SetTextColor(0.07, 0.07, 0.08) else b.text:SetTextColor(0.93, 0.93, 0.95) end
    end
    local rows = F.DetailRows()
    local tv = F.statsView == "time"
    stats.colHead.name:SetText(F.statsView == "sfx" and "suffix" or F.statsView == "type" and "armor type" or F.statsView == "slot" and "slot" or tv and "time (sold)" or "search profile")
    stats.colHead.b:SetText(tv and "" or "bought"); stats.colHead.v:SetText(tv and "" or "vendor")
    stats.colHead.g:SetText(tv and "profit" or "gold")
    F.statsOffset = math.max(0, math.min(F.statsOffset, math.max(0, #rows - F.STATS_ROWS)))
    local y = stats.listY
    for i, r in ipairs(stats.rows) do
        local d = rows[i + F.statsOffset]
        r.data = d
        if d then
            r.name:SetText(d.name)
            r.b:SetText(d.b); r.s:SetText(d.s); r.u:SetText(d.u); r.v:SetText(d.v)
            r.g:SetText(d.result)
            if d.gain and d.gain < 0 then r.g:SetTextColor(1, 0.3, 0.3) elseif d.gain then r.g:SetTextColor(0.3, 1, 0.3) else r.g:SetTextColor(0.8, 0.8, 0.8) end
            r:Show()
            y = y + 18
        else r:Hide() end
    end
    if #rows > F.STATS_ROWS then
        stats.more:ClearAllPoints(); stats.more:SetPoint("TOPLEFT", 16, -(y + 2))
        stats.more:SetText(string.format("Mouse wheel: %d more", #rows - F.STATS_ROWS)); stats.more:Show()
        y = y + 16
    else stats.more:Hide() end
    return y + 8
end
function F.RenderStats(panel, top)
    if not stats then statsBuild(panel) end
    stats:ClearAllPoints(); stats:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top); stats:SetPoint("RIGHT", panel, "RIGHT")
    stats:Show()
    local h = F.PaintStats()
    stats:SetHeight(h)
    return h
end
function F.HideStats() if stats then stats:Hide() end end
F._Stats = function() return stats end
-- /omq flip: the Stats tab when the flip helper can show it, else false (the numbers go to the chat)
function F.ShowHistory()
    local h = H()
    local p = _G.OneMoreQuestAuctionHelper
    if not (F.Enabled() and h and h.open and h.SetView and p and p:IsShown()) then return false end
    h.SetView("fstats")
    return stats ~= nil and stats:IsShown()
end
----------------------------------------------------------------------
-- fix 752 (MadDadVibe): /omq flip mark lists green BoE gear in the bags that is no flip; a left click makes it one,
-- its vendor price is what it cost. Then the rules of bought flips: 3x sell cap (at least 99s), 48 h, history, stats.
-- A flip is kept per item, so a click marks every piece of that item in the bags (one record per piece).
----------------------------------------------------------------------
function F.Unmarked()
    local C = C_Container
    local out, byId = {}, {}
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return out end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local last = (OMQ.LastBag and OMQ.LastBag()) or 4
    for bag = 0, last do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local it = C.GetContainerItemInfo(bag, slot)
            local id = it and it.itemID
            local link = it and it.hyperlink
            if id and not isSecret(id) and not isSecret(it.quality) and not F.Owns(id, link) and not F.Gone(id, link) then
                local classID, equipLoc
                if instant then
                    local ok, _, _, _, el, _, cid = pcall(instant, id)
                    if ok then classID, equipLoc = cid, el end
                end
                if F.LootGreen(it, classID, equipLoc, false) then
                    local pk = F.PieceKey(id, link)           -- decision 963: one row per item + suffix
                    local e = byId[pk]
                    if e then e.n = e.n + 1
                    else
                        local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                        local name, lvl
                        if f then
                            local ok, n, _, _, _, l = pcall(f, it.hyperlink or id)
                            if ok then name, lvl = n, l end
                        end
                        name = plainName(it.hyperlink) or name
                        e = { id = id, bag = bag, slot = slot, link = it.hyperlink, icon = it.iconFileID, n = 1,
                              name = name or it.itemName or ("item " .. id), level = lvl, vendor = vendorOf(id) or 0 }
                        byId[pk] = e
                        out[#out + 1] = e
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end
function F.Mark(e)
    if not (e and type(e.id) == "number") then return 0 end
    local who = e.name or e.link
    if F.Owns(e.id, who) then return 0 end
    local o = db().owned
    local old = F.Rec(e.id, who)
    if old and F.Gone(e.id, who) then dropRec(old) end     -- a done flip of before starts again
    for _ = 1, e.n or 1 do
        F.lastName = plainName(e.link) or e.name
        F.Remember(e.id, e.vendor or 0, nil, F.LinkSuffix(e.link))
        F.lastName = nil
    end
    local x = F.Rec(e.id, plainName(e.link) or e.name)
    if x then x.manual = true end
    return e.n or 1
end

local mark
F.MARK_ROWS = 14
F.markOffset = 0
local function markBuild()
    local ok, f = pcall(CreateFrame, "Frame", "OneMoreQuestFlipMark", UIParent, "BasicFrameTemplateWithInset")
    if not ok or not f then return end
    mark = f
    f:SetSize(380, 70 + F.MARK_ROWS * 20)
    f:SetPoint("CENTER", 60, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("HIGH")
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -5)
    title:SetText("One More Quest - mark as flip")
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", 12, -30)
    box:SetSize(356, F.MARK_ROWS * 20)
    f.box = box
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, d)
        F.markOffset = math.max(0, F.markOffset - d)
        F.PaintMark()
    end)
    f.rows = {}
    for i = 1, F.MARK_ROWS do
        local r = CreateFrame("Button", nil, box)
        r:SetSize(356, 20)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
        r:RegisterForClicks("LeftButtonUp")
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 1, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 24, 0)
        r.name:SetWidth(230)
        r.name:SetJustifyH("LEFT")
        r.res = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.res:SetPoint("RIGHT", -2, 0)
        r.res:SetJustifyH("RIGHT")
        r:SetScript("OnClick", function(self)
            local d = self.data
            if not d then return end
            local n = F.Mark(d)
            if n > 0 then OMQ:Print(string.format("%s%s is a flip now (cost %s each).", d.link or d.name, n > 1 and (" x" .. n) or "", money(d.vendor or 0))) end
            if GameTooltip then GameTooltip:Hide() end
            F.PaintMark()
        end)
        r:SetScript("OnEnter", function(self)
            local d = self.data
            if not (d and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local shown = false
            if GameTooltip.SetBagItem then shown = pcall(GameTooltip.SetBagItem, GameTooltip, d.bag, d.slot) end
            if not shown and d.link and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, d.link) end
            GameTooltip:AddLine("Left click: mark as flip (cost = vendor price)", 0.3, 1, 0.3)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.rows[i] = r
    end
    f.empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.empty:SetPoint("TOPLEFT", 2, -2)
    f.empty:SetText("no green BoE gear in the bags that is not a flip")
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 12)
    hint:SetText("Left click: mark as flip   Mouse wheel: scroll")
    f:SetScript("OnEvent", function() if f:IsShown() then F.PaintMark() end end)
    pcall(f.RegisterEvent, f, "BAG_UPDATE_DELAYED")
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestFlipMark") end
end
function F.PaintMark()
    if not mark then return end
    local rows = F.Unmarked()
    F.markOffset = math.max(0, math.min(F.markOffset, math.max(0, #rows - F.MARK_ROWS)))
    for i, r in ipairs(mark.rows) do
        local d = rows[i + F.markOffset]
        r.data = d
        if d then
            r.icon:SetTexture(d.icon)
            r.name:SetText("|cff1eff00" .. tostring(d.name) .. "|r" .. ((d.n or 1) > 1 and (" x" .. d.n) or "") .. (d.level and ("  |cffaaaaaalvl " .. d.level .. "|r") or ""))
            r.res:SetText(money(d.vendor or 0))
            r:Show()
        else r:Hide() end
    end
    mark.empty:SetShown(#rows == 0)
    return rows
end
function F.ShowMark()
    if not mark then markBuild() end
    if not mark then return false end
    F.markOffset = 0
    F.PaintMark()
    mark:Show()
    return true
end
OMQ:RegisterCommand("flip", function(arg)
    if arg == "mark" then                                  -- fix 752
        if not F.ShowMark() then
            for _, e in ipairs(F.Unmarked()) do OMQ:Print("  " .. tostring(e.name) .. " (" .. money(e.vendor or 0) .. ")") end
        end
        return
    end
    if arg == "report" then                                -- decision 939: the lifetime report window
        if OMQ.FlipReport then OMQ.FlipReport.Toggle() end
        return
    end
    if arg == "chat" or not F.ShowHistory() then           -- fix 754: the Stats tab of the flip helper, else the chat
        for _, l in ipairs(F.History()) do OMQ:Print(l) end
    end
end, "item flips: the Stats tab of the flip helper (at the auction house) or the numbers in the chat (chat = always as text, mark = green bag items to mark as flip, report = the lifetime report)")

-- decision 726 (MadDadVibe): a flip is posted for 2 hours (short) by day, for 8 hours from 23:59 German time until
-- 8:00 the next morning. German time = UTC+1, UTC+2 from the last Sunday of March to the last Sunday of October (1:00 UTC).
local function lastSunday(y, m)
    local last = (m == 3) and 31 or 31                     -- March and October both have 31 days
    local t = time({ year = y, month = m, day = last, hour = 12 })
    local wd = tonumber(date("!%w", t)) or 0               -- 0 = Sunday
    return last - wd
end
function F.BerlinClock(utc)
    if not (date and time) then return 12, 0 end            -- no clock: daytime
    utc = utc or time() or 0
    local u = date("!*t", utc)
    local summer = false
    if u.month > 3 and u.month < 10 then summer = true
    elseif u.month == 3 then summer = u.day > lastSunday(u.year, 3) or (u.day == lastSunday(u.year, 3) and u.hour >= 1)
    elseif u.month == 10 then summer = u.day < lastSunday(u.year, 10) or (u.day == lastSunday(u.year, 10) and u.hour < 1) end
    local b = date("!*t", utc + (summer and 7200 or 3600))
    return b.hour, b.min, b.wday                           -- decision 762: the weekday too (1 = Sunday)
end
----------------------------------------------------------------------
-- decision 802 (MadDadVibe): the 24 h report, from the "24h" button of the Stats tab. Per hour (Berlin) the flips sold
-- (green bars, scale on the left), the gold of all my flip auctions on the AH at the end of the hour (blue curve, from the
-- post log of 1.15.0 on; an auction leaves with its sale / return mail or when its time runs out) and the profit (yellow
-- curve, both gold on the right); the hour table below. The gold of each sale mail is stored too (m, tooltip). The hours come from the sale mails (decision 762):
-- a sale at 3 am while offline counts at 3 am once the mail is seen.
----------------------------------------------------------------------
F.REPORT_HOURS = 24
F.REPORT_ROWS = 8
F.reportOffset = 0
local GRAPH_W, GRAPH_H = 480, 150
local BLUE, GREEN, YELLOW = { 0.25, 0.6, 1 }, { 0.2, 0.8, 0.3 }, { 1, 0.82, 0.2 }
function F.ReportData(nowT)
    nowT = tonumber(nowT) or stamp()
    local first = (math.floor(nowT / 3600) - (F.REPORT_HOURS - 1)) * 3600
    local hours, tot = {}, { s = 0, u = 0, m = 0, g = 0, nom = 0 }
    for i = 1, F.REPORT_HOURS do
        local t = first + (i - 1) * 3600
        hours[i] = { t = t, hour = (F.BerlinClock(t)), s = 0, u = 0, m = 0, g = 0, nom = 0, dep = 0, items = {} }
    end
    for _, e in ipairs(db().times or {}) do
        local t = tonumber(e.t)
        local h = t and t >= first and hours[math.floor((t - first) / 3600) + 1]
        if h then
            h.g = h.g + (tonumber(e.g) or 0)
            if e.s == 1 then
                h.s = h.s + 1
                if e.m then h.m = h.m + e.m else h.nom = h.nom + 1 end
                if e.id then local k = e.n or e.id; h.items[k] = (h.items[k] or 0) + 1 end   -- 963: by name when known
            else h.u = h.u + 1; h.dep = h.dep + math.max(0, -(tonumber(e.g) or 0)) end   -- fix 805: the lost deposits
        end
    end
    tot.dep = 0
    for _, h in ipairs(hours) do for _, k in ipairs({ "s", "u", "m", "g", "nom", "dep" }) do tot[k] = tot[k] + h[k] end end
    -- on the AH at the end of each hour (now for the current one): posted before, not sold / back / run out yet
    local posts = F.PostEnds()
    tot.since = posts[1] and posts[1].t or nil
    for _, h in ipairs(hours) do
        local at = math.min(h.t + 3600, nowT)
        if tot.since and at >= tot.since then
            h.ah = 0
            for _, p in ipairs(posts) do if p.t <= at and p.e > at then h.ah = h.ah + p.p end end
        end
    end
    tot.ah = hours[#hours].ah or 0
    return hours, tot
end
-- the post log with the end of each auction: its expiry, the first sale / return mail of the item after the post, or
-- the moment the AH no longer showed it (x, fix 806)
function F.PostEnds()
    local posts = {}
    for _, p in ipairs(db().postLog or {}) do
        local e = (p.t or 0) + (p.h or 2) * 3600
        if p.x then e = math.min(e, p.x) end
        posts[#posts + 1] = { t = p.t or 0, id = p.id, p = p.p or 0, e = e, c = p.c, h = p.h or 2, src = p }
    end
    table.sort(posts, function(a, b) return a.t < b.t end)
    local ends = {}
    for _, e in ipairs(db().times or {}) do
        if e.id and e.t then ends[e.id] = ends[e.id] or {}; table.insert(ends[e.id], { t = e.t, s = e.s }) end
    end
    for _, l in pairs(ends) do table.sort(l, function(a, b) return a.t < b.t end) end
    for _, p in ipairs(posts) do
        local l = ends[p.id]
        for i = 1, #(l or {}) do
            if l[i].t >= p.t then
                p.e = math.min(p.e, l[i].t); p.closed = true
                if l[i].s == 1 then p.sold = l[i].t - p.t end   -- decision 813: how long it stood until it sold
                table.remove(l, i); break
            end
        end
    end
    return posts
end
-- decision 823 (MadDadVibe): "hours to sell" - how long a sold item stood in the AH in total (every auction that came
-- back plus the one that sold), to see when vendoring is better. New sales keep it exact (times[].ah, hours); older
-- sales from the time log (decision 762, 2026-11-28 on) are rebuilt: each return = one full auction of the length it
-- was posted with, the selling auction from the post log (1.15.0 on), else since the return before (at most its length)
F.HOURS_TO_SELL = { { 0, 2 }, { 2, 4 }, { 4, 6 }, { 6, 8 }, { 8, 10 }, { 10, 15 }, { 15, 20 }, { 20, 30 }, { 30, 40 }, { 40, 60 }, { 60 } }
function F.ReturnHours(t)                                   -- the length of an auction that came back at t
    local d = F.DAY_HOURS or 2
    if F.HistHours((t or 0) - d * 3600) == d then return d end
    return F.NIGHT_HOURS or 8
end
-- at a sale: the summed hours of the returns of this item (per piece) + the selling auction from the post log
function F.SaleAHHours(id, x, at)
    if not x then return nil end
    at = tonumber(at) or stamp()
    local pieces = math.max(1, x.n or 1)
    local back = (x.ahHours or 0) / pieces
    x.ahHours = math.max(0, (x.ahHours or 0) - back)
    local last
    for _, p in ipairs(F.PostEnds()) do                    -- the oldest auction of the item still running (first in, first out)
        if p.id == id and not p.closed and p.t <= at and p.t + p.h * 3600 >= at - 3600 and not (p.src and p.src.seed) then last = (at - p.t) / 3600; break end
    end
    if not last and x.t and at >= x.t then last = math.min((at - x.t) / 3600, (x.durs and x.durs[1]) or F.NIGHT_HOURS or 8) end
    return math.floor((back + (last or 0)) * 100 + 0.5) / 100
end
-- every sale with its AH hours: { t, id, g, h, est } (est = rebuilt by a guess, not measured)
function F.SaleHours()
    local list = {}
    for _, e in ipairs(db().times or {}) do list[#list + 1] = e end
    table.sort(list, function(a, b) return (a.t or 0) < (b.t or 0) end)
    local soldAt = {}
    for _, p in ipairs(F.PostEnds()) do
        if p.sold and p.sold >= 0 and not (p.src and p.src.seed) then soldAt[tostring(p.id) .. ":" .. (p.t + p.sold)] = p.sold / 3600 end
    end
    local acc, lastBack, out = {}, {}, {}
    for _, e in ipairs(list) do
        local id = e.id
        if id and e.t then
            if e.s == 1 then
                local h, est = tonumber(e.ah), false
                if not h then
                    local last = soldAt[tostring(id) .. ":" .. e.t]
                    if not last then
                        est = true
                        local len = lastBack[id] and F.HistHours(lastBack[id]) or F.ReturnHours(e.t)
                        last = lastBack[id] and math.min((e.t - lastBack[id]) / 3600, len) or len / 2
                    end
                    h = (acc[id] or 0) + last
                end
                out[#out + 1] = { t = e.t, id = id, g = e.g or 0, h = h, est = est }
                acc[id], lastBack[id] = nil, nil
            else
                acc[id] = (acc[id] or 0) + F.ReturnHours(e.t)
                lastBack[id] = e.t
            end
        end
    end
    return out
end
function F.HoursToSell()
    local b = {}
    for i in ipairs(F.HOURS_TO_SELL) do b[i] = { n = 0, g = 0 } end
    local all, est = 0, 0
    for _, s in ipairs(F.SaleHours()) do
        for i, r in ipairs(F.HOURS_TO_SELL) do
            if s.h >= r[1] and (not r[2] or s.h < r[2]) then b[i].n = b[i].n + 1; b[i].g = b[i].g + s.g; break end
        end
        all = all + 1
        if s.est then est = est + 1 end
    end
    local from = all
    for i, r in ipairs(F.HOURS_TO_SELL) do
        b[i].lo, b[i].hi, b[i].from = r[1], r[2], from
        b[i].avg = b[i].n > 0 and math.floor(b[i].g / b[i].n + 0.5) or nil
        from = from - b[i].n
    end
    return b, all, est
end
-- MadDadVibe 2026-12-16: how long the selling auction stood until it sold (only the auction that sold, not the ones
-- that came back before), measured from the post log and the sale mail like "Avg. time to sale"; 30-minute steps in the
-- first 2 h, then 2-hour steps up to 8 h. A sale later than its auction length + 1 h is a wrong match and is left out.
F.TIME_IN_AH = { { 0, 30, "0-30 min" }, { 30, 60, "30-60 min" }, { 60, 90, "60-90 min" }, { 90, 120, "90 min-2 h" },
    { 120, 240, "2-4 h" }, { 240, 360, "4-6 h" }, { 360, 480, "6-8 h" }, { 480, nil, "over 8 h" } }
function F.SaleMinutes()
    local gain = {}
    for _, e in ipairs(db().times or {}) do
        if e.s == 1 and e.id and e.t then gain[tostring(e.id) .. ":" .. e.t] = e.g or 0 end
    end
    local b = {}
    for i in ipairs(F.TIME_IN_AH) do b[i] = { n = 0, g = 0, gn = 0 } end
    local all = 0
    for _, p in ipairs(F.PostEnds()) do
        if p.sold and p.sold >= 0 and not (p.src and p.src.seed) and p.sold <= ((p.h or 2) + 1) * 3600 then
            local m = p.sold / 60
            for i, r in ipairs(F.TIME_IN_AH) do
                if m >= r[1] and (not r[2] or m < r[2]) then
                    local g = gain[tostring(p.id) .. ":" .. (p.t + p.sold)]
                    b[i].n = b[i].n + 1
                    if g then b[i].g, b[i].gn = b[i].g + g, b[i].gn + 1 end
                    break
                end
            end
            all = all + 1
        end
    end
    local from = all
    for i, r in ipairs(F.TIME_IN_AH) do
        b[i].lo, b[i].hi, b[i].name, b[i].from = r[1], r[2], r[3], from
        b[i].avg = b[i].gn > 0 and math.floor(b[i].g / b[i].gn + 0.5) or nil
        from = from - b[i].n
    end
    return b, all
end
-- decision 813 (MadDadVibe): the average time from the post to the sale, per auction length (2 h / 8 h), from the post
-- log (1.15.0 on) and the sale mails; auctions taken over from the AH (seed) have no known post time and do not count
function F.SaleTimes()
    local by = {}
    for _, p in ipairs(F.PostEnds()) do
        if p.sold and p.sold >= 0 and not (p.src and p.src.seed) then
            local h = math.floor((p.h or 2) + 0.5)
            by[h] = by[h] or { h = h, n = 0, sum = 0 }
            by[h].n, by[h].sum = by[h].n + 1, by[h].sum + p.sold
        end
    end
    local out = {}
    for _, g in pairs(by) do g.avg = g.sum / g.n; out[#out + 1] = g end
    table.sort(out, function(a, b) return a.h < b.h end)
    return out
end
function F.Minutes(sec)
    local m = math.floor((tonumber(sec) or 0) / 60 + 0.5)
    if m < 60 then return m .. " min" end
    return string.format("%d h %02d min", math.floor(m / 60), m % 60)
end
function F.SaleTimeText()
    local parts = {}
    for _, g in ipairs(F.SaleTimes()) do parts[#parts + 1] = string.format("%d h: %s", g.h, F.Minutes(g.avg)) end
    return #parts > 0 and table.concat(parts, "  ·  ") or "- (counts from 1.15.0 on)"
end
-- fix 806 (MadDadVibe): the auctions the AH shows me (F.SnapOwned) bring the post log in sync - one it misses is added
-- with its price and time left (posted before 1.15.0 or by hand), one it no longer shows ends now
function F.SyncPosts(list, t)
    t = t or stamp()
    local me = F.CharKey and F.CharKey() or nil
    local want = {}
    for _, a in ipairs(list or {}) do
        local q = math.max(1, a.q or 1)
        want[a.id] = want[a.id] or {}
        for _ = 1, q do table.insert(want[a.id], { p = math.floor((a.p or 0) / q), l = a.l }) end
    end
    local running = {}
    for _, p in ipairs(F.PostEnds()) do
        if (p.c == nil or p.c == me) and p.t <= t and p.e > t then
            running[p.id] = running[p.id] or {}
            table.insert(running[p.id], p)
        end
    end
    local d = db()
    d.postLog = d.postLog or {}
    local added, ended = 0, 0
    for id, l in pairs(want) do
        for i = #(running[id] or {}) + 1, #l do
            local h = (tonumber(l[i].l) and l[i].l > 0) and (l[i].l / 3600) or 48
            table.insert(d.postLog, { t = t, id = id, p = l[i].p, h = h, c = me, seed = true })
            added = added + 1
        end
    end
    for id, l in pairs(running) do
        for i = 1, #l - #(want[id] or {}) do l[i].src.x = t; ended = ended + 1 end   -- the oldest go first
    end
    return added, ended
end
-- "2x Kabalisten-Umhang", most sold first
function F.ReportItems(h)
    local out = {}
    for id, n in pairs(h.items or {}) do
        local name = type(id) == "string" and id or nil      -- decision 963: the item + suffix of the sale
        local it = not name and items()[id]
        name = name or (it and it.name)
        if not name and type(id) == "number" and C_Item and C_Item.GetItemInfo then name = C_Item.GetItemInfo(id) end
        out[#out + 1] = { n = n, name = (type(name) == "string" and not isSecret(name)) and name or ("item " .. id) }
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    for i, e in ipairs(out) do out[i] = e.n .. "x " .. e.name end
    return out
end
local function hourText(h) return string.format("%02d:00 - %02d:00", h.hour, (h.hour + 1) % 24) end
local function goldShort(c) return string.format("%dg", math.floor((tonumber(c) or 0) / 10000 + 0.5)) end
local report
local function reportTip(owner, h)
    if not (h and GameTooltip) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(hourText(h))
    GameTooltip:AddLine(string.format("sold %d, back unsold %d", h.s, h.u), 1, 1, 1)
    GameTooltip:AddLine("on the AH: " .. (h.ah and money(h.ah) or "not known yet (from 1.15.0 on)"), BLUE[1], BLUE[2], BLUE[3])
    if h.g < 0 then GameTooltip:AddLine("profit -" .. money(-h.g), 1, 0.25, 0.25)   -- fix 805: a loss in red
    else GameTooltip:AddLine("profit " .. money(h.g), YELLOW[1], YELLOW[2], YELLOW[3]) end
    if h.m > 0 then GameTooltip:AddLine("the sales brought " .. money(h.m), 0.8, 0.8, 0.8) end
    for _, l in ipairs(F.ReportItems(h)) do GameTooltip:AddLine(l, GREEN[1], GREEN[2], GREEN[3]) end
    if h.dep > 0 then GameTooltip:AddLine(money(h.dep) .. " for relist", 1, 0.25, 0.25) end   -- fix 805: where a minus comes from
    GameTooltip:Show()
end
local function reportBuild()
    -- fix 804 (MadDadVibe): the look of the OMQ windows (dark, gold line on top), right of the auction helper
    local host = _G.OneMoreQuestAuctionHelper
    local f = CreateFrame("Frame", "OneMoreQuestFlipReport", host or UIParent)
    if not f then return end
    report = f
    f:SetSize(GRAPH_W + 80, 314 + F.REPORT_ROWS * 18)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.086, 0.094, 0.122, 0.97)
    local edge = f:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(2)
    edge:SetColorTexture(SGOLD[1], SGOLD[2], SGOLD[3], 1)
    local tag = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tag:SetPoint("TOPLEFT", 16, -14); tag:SetText("FLIPS - LAST 24 HOURS"); tag:SetTextColor(SGOLD[1], SGOLD[2], SGOLD[3])
    local x = CreateFrame("Button", nil, f)                  -- close, like the helper's small buttons
    x:SetSize(22, 18); x:SetPoint("TOPRIGHT", -12, -10)
    x.bg = x:CreateTexture(nil, "BACKGROUND"); x.bg:SetAllPoints(); x.bg:SetColorTexture(0.165, 0.141, 0.086, 1)
    x.hl = x:CreateTexture(nil, "HIGHLIGHT"); x.hl:SetAllPoints(); x.hl:SetColorTexture(1, 1, 1, 0.08)
    x.text = x:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); x.text:SetPoint("CENTER"); x.text:SetText("x")
    x.text:SetTextColor(0.95, 0.82, 0.48)
    x:SetScript("OnClick", function() f:Hide() end)
    f.close = x
    f.total = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.total:SetPoint("TOPLEFT", 16, -34); f.total:SetWidth(GRAPH_W + 48); f.total:SetJustifyH("LEFT")
    -- the legend
    local function legend(x, c, text)
        local sw = f:CreateTexture(nil, "ARTWORK"); sw:SetSize(10, 10); sw:SetPoint("TOPLEFT", x, -64)
        sw:SetColorTexture(c[1], c[2], c[3], 1)
        local l = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); l:SetPoint("LEFT", sw, "RIGHT", 4, 0); l:SetText(text)
    end
    legend(16, GREEN, "sales (left)"); legend(120, BLUE, "on the AH, gold (right)"); legend(270, YELLOW, "profit, gold (right)")
    -- the graph
    local g = CreateFrame("Frame", nil, f)
    g:SetSize(GRAPH_W, GRAPH_H)
    g:SetPoint("TOPLEFT", 40, -84)
    f.graph = g
    local bg = g:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.07, 0.075, 0.09, 1)
    for i = 1, 3 do                                            -- light lines at 1/4, 1/2, 3/4
        local l = g:CreateTexture(nil, "BORDER"); l:SetSize(GRAPH_W, 1); l:SetPoint("BOTTOMLEFT", 0, GRAPH_H * i / 4)
        l:SetColorTexture(1, 1, 1, 0.06)
    end
    local base = g:CreateTexture(nil, "ARTWORK"); base:SetSize(GRAPH_W, 1); base:SetPoint("BOTTOMLEFT", 0, 0); base:SetColorTexture(0.6, 0.6, 0.6, 1)
    f.maxS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.maxS:SetPoint("TOPRIGHT", g, "TOPLEFT", -4, 0)
    f.maxS:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    -- fix 811 (MadDadVibe): each curve has its own scale from its lowest to its highest value; the right side shows both
    local function lab(c, p, y)
        local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); l:SetPoint(p, g, p == "TOPLEFT" and "TOPRIGHT" or "BOTTOMRIGHT", 4, y)
        l:SetTextColor(c[1], c[2], c[3])
        return l
    end
    f.maxM, f.maxG = lab(BLUE, "TOPLEFT", 0), lab(YELLOW, "TOPLEFT", -12)
    f.minG, f.minM = lab(YELLOW, "BOTTOMLEFT", 12), lab(BLUE, "BOTTOMLEFT", 0)
    local zero = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); zero:SetPoint("BOTTOMRIGHT", g, "BOTTOMLEFT", -4, 0); zero:SetText("0")
    local cw = GRAPH_W / F.REPORT_HOURS
    f.bars, f.dots, f.lines, f.hours, f.hits = {}, {}, {}, {}, {}
    for i = 1, F.REPORT_HOURS do
        local b = g:CreateTexture(nil, "ARTWORK"); b:SetWidth(cw - 6); b:SetPoint("BOTTOMLEFT", (i - 1) * cw + 3, 1)
        b:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.85)
        f.bars[i] = b
        f.dots[i], f.lines[i] = {}, {}
        for k, c in ipairs({ BLUE, YELLOW }) do             -- 1 = on the AH, 2 = profit
            local d = g:CreateTexture(nil, "OVERLAY"); d:SetSize(5, 5); d:SetColorTexture(c[1], c[2], c[3], 1)
            f.dots[i][k] = d
            if i > 1 and g.CreateLine then
                local ok2, ln = pcall(g.CreateLine, g, nil, "OVERLAY")
                if ok2 and type(ln) == "table" then ln:SetThickness(2); ln:SetColorTexture(c[1], c[2], c[3], 1); f.lines[i][k] = ln end
            end
        end
        local hl = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hl:SetPoint("TOP", g, "BOTTOMLEFT", (i - 0.5) * cw, -3)
        f.hours[i] = hl
        local hit = CreateFrame("Frame", nil, g)                -- hover: what sold in that hour
        hit:SetSize(cw, GRAPH_H); hit:SetPoint("BOTTOMLEFT", (i - 1) * cw, 0)
        hit:EnableMouse(true)
        hit.hl = hit:CreateTexture(nil, "HIGHLIGHT"); hit.hl:SetAllPoints(); hit.hl:SetColorTexture(1, 1, 1, 0.07)
        hit:SetScript("OnEnter", function(self) reportTip(self, self.data) end)
        hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.hits[i] = hit
    end
    -- the hour table, newest first
    local y = 84 + GRAPH_H + 26
    local function col(parent, x, w, justify, font)
        local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
        t:SetPoint("TOPLEFT", x, -3); t:SetWidth(w); t:SetJustifyH(justify)
        return t
    end
    local COLX = { { "hour", 18, 110, "LEFT" }, { "s", 140, 60, "RIGHT" }, { "u", 210, 60, "RIGHT" }, { "ah", 280, 120, "RIGHT" }, { "g", 410, 120, "RIGHT" } }
    local hd = CreateFrame("Frame", nil, f); hd:SetPoint("TOPLEFT", 0, -y); hd:SetSize(GRAPH_W + 80, 18)
    local heads = { hour = "hour", s = "sold", u = "back", ah = "on the AH", g = "profit" }
    for _, c in ipairs(COLX) do col(hd, c[2], c[3], c[4], "GameFontDisableSmall"):SetText(heads[c[1]]) end
    y = y + 18
    f.rows = {}
    for i = 1, F.REPORT_ROWS do
        local r = CreateFrame("Frame", nil, f)
        r:SetPoint("TOPLEFT", 0, -(y + (i - 1) * 18)); r:SetSize(GRAPH_W + 80, 18)
        r:EnableMouse(true)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetPoint("TOPLEFT", 14, 0); r.bg:SetSize(GRAPH_W + 52, 17)
        r.bg:SetColorTexture(0.11, 0.122, 0.153, 1)
        for _, c in ipairs(COLX) do r[c[1]] = col(r, c[2], c[3], c[4]) end
        r:SetScript("OnEnter", function(self) reportTip(self, self.data) end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d)
        F.reportOffset = math.max(0, math.min(F.REPORT_HOURS - F.REPORT_ROWS, F.reportOffset - d))
        F.PaintReport()
    end)
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 12)
    hint:SetText("Hover an hour: what sold.   Mouse wheel: scroll the hours.   Times from the sale mails.")
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestFlipReport") end
    f:Hide()                                                -- a new frame is shown: the toggle opens it
end
function F.PaintReport()
    if not (report and report:IsShown()) then return 0 end
    local hours, tot = F.ReportData()
    local f = report
    f.total:SetText(string.format("Last 24 h: %d sold, %d back unsold, profit %s%s - on the AH now: %s", tot.s, tot.u,
        tot.g < 0 and "-" or "", money(math.abs(tot.g)), tot.since and money(tot.ah) or "-")
        .. ((not tot.since or tot.since > hours[1].t) and "\nThe AH curve starts with the first post since 1.15.0." or ""))   -- fix 803
    local maxS = 1
    local rng = { {}, {} }                                  -- fix 811: 1 = on the AH, 2 = profit, each its own range
    for _, h in ipairs(hours) do
        maxS = math.max(maxS, h.s)
        for k, v in ipairs({ h.ah or false, h.g }) do
            if v then rng[k].lo = math.min(rng[k].lo or v, v); rng[k].hi = math.max(rng[k].hi or v, v) end
        end
    end
    f.maxS:SetText(tostring(maxS))
    local function signedShort(c) return (c < 0 and "-" or "") .. goldShort(math.abs(c)) end
    f.maxM:SetText(rng[1].hi and goldShort(rng[1].hi) or ""); f.minM:SetText(rng[1].lo and goldShort(rng[1].lo) or "")
    f.maxG:SetText(rng[2].hi and signedShort(rng[2].hi) or ""); f.minG:SetText(rng[2].lo and signedShort(rng[2].lo) or "")
    F.reportRange = rng
    local cw = GRAPH_W / F.REPORT_HOURS
    local px, py = nil, {}
    for i, h in ipairs(hours) do
        local bh = h.s > 0 and math.max(2, (GRAPH_H - 4) * h.s / maxS) or 0
        f.bars[i]:SetHeight(math.max(0.01, bh))
        if bh > 0 then f.bars[i]:Show() else f.bars[i]:Hide() end
        local x = (i - 0.5) * cw
        for k, v in ipairs({ h.ah or false, h.g }) do        -- profit under 0 sits on the base line (the tooltip has it)
            local d, ln = f.dots[i][k], f.lines[i][k]
            if v then
                local r = rng[k]                            -- fix 811: the share of its own range (a flat line sits in the middle)
                local share = (r.hi > r.lo) and (v - r.lo) / (r.hi - r.lo) or 0.5
                local y = 3 + (GRAPH_H - 8) * share
                d:ClearAllPoints(); d:SetPoint("CENTER", f.graph, "BOTTOMLEFT", x, y); d:Show()
                if ln and px and py[k] then ln:SetStartPoint("BOTTOMLEFT", f.graph, px, py[k]); ln:SetEndPoint("BOTTOMLEFT", f.graph, x, y); ln:Show()
                elseif ln then ln:Hide() end
                py[k] = y
            else
                d:Hide(); if ln then ln:Hide() end; py[k] = nil
            end
        end
        px = x
        f.hours[i]:SetText((i % 3 == 0 or i == F.REPORT_HOURS) and string.format("%02d", h.hour) or "")
        f.hits[i].data = h
    end
    F.reportOffset = math.max(0, math.min(F.reportOffset, F.REPORT_HOURS - F.REPORT_ROWS))
    for i, r in ipairs(f.rows) do
        local h = hours[F.REPORT_HOURS + 1 - (F.reportOffset + i)]
        r.data = h
        if h then
            r.hour:SetText(hourText(h)); r.s:SetText(h.s); r.u:SetText(h.u)
            r.ah:SetText(h.ah and money(h.ah) or "-")
            r.g:SetText((h.g < 0 and "-" or "") .. money(math.abs(h.g)))
            if h.g < 0 then r.g:SetTextColor(1, 0.25, 0.25) else r.g:SetTextColor(1, 1, 1) end   -- fix 805
            r:Show()
        else r:Hide() end
    end
    return tot.s
end
function F.ToggleReport()
    if not report then reportBuild() end
    if not report then return end
    if report:IsShown() then report:Hide(); return end
    local host = _G.OneMoreQuestAuctionHelper                -- fix 804: right of the helper
    report:ClearAllPoints()
    if host and host.IsShown and host:IsShown() then report:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0)
    else report:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
    F.reportOffset = 0; report:Show(); F.PaintReport()
end
F._report = function() return report end
-- decision 842 (MadDadVibe): no day/night options any more - a flip runs as long as the game's own 2/8/24 h switch in
-- the Sell tab says (it keeps its choice in the cvar auctionHouseDurationDropdown, 1 = 2 h, 2 = 8 h, 3 = 24 h)
F.DAY_HOURS, F.NIGHT_HOURS = 2, 8                         -- only for older records: decision 726 posted 2 h by day, 8 h at night
function F.HistHours(utc)                                  -- how long a flip posted at utc ran before decision 842
    local h, m = F.BerlinClock(utc)
    if (h == 23 and m >= 59) or h < 8 then return F.NIGHT_HOURS end
    return F.DAY_HOURS
end
function F.SwitchIndex()                                   -- the duration index chosen in the game's Sell tab (1-3)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local ok, v = false, nil
    if get then ok, v = pcall(get, "auctionHouseDurationDropdown") end
    v = ok and tonumber(v) or nil
    if v and v >= 1 and v <= 3 then return math.floor(v) end
    return 2                                               -- nothing chosen yet: 8 h, like the other sales
end
function F.IndexHours(i)                                   -- hours of a duration index, read from the game's own names
    local s = ({ AUCTION_DURATION_ONE, AUCTION_DURATION_TWO, AUCTION_DURATION_THREE })[i]
    local n = type(s) == "string" and tonumber(s:match("(%d+)")) or nil
    return n or ({ 2, 8, 24 })[i] or 8
end
function F.PostHours() return F.IndexHours(F.SwitchIndex()) end
-- the game's duration index for so many hours: read from its own names ("2 Hours", "8 Stunden"), else 1 = short, 2 = medium
function F.DurationIndex(hours)
    for i, s in ipairs({ AUCTION_DURATION_ONE or false, AUCTION_DURATION_TWO or false, AUCTION_DURATION_THREE or false }) do
        if type(s) == "string" and tonumber(s:match("(%d+)")) == hours then return i end
    end
    return ({ [8] = 2, [24] = 3 })[hours] or 1
end
function F.PostDuration() return F.SwitchIndex() end

-- the random suffix number in an item link ("item:id:enchant:gem1:gem2:gem3:gem4:suffix:..."), nil without one
function F.LinkSuffix(link)
    if type(link) ~= "string" or isSecret(link) then return nil end
    local body = link:match("item:([%-%d:]+)")
    if not body then return nil end
    local i = 0
    for f in (body .. ":"):gmatch("([^:]*):") do
        i = i + 1
        if i == 7 then local n = tonumber(f); return (n and n ~= 0) and n or nil end
    end
    return nil
end
-- fix 784: the item name in a hyperlink ("|h[Name]|h"), suffix included
function F.LinkName(link)
    if type(link) ~= "string" or isSecret(link) then return nil end
    local n = link:match("|h%[(.-)%]|h") or link:match("%[(.-)%]")
    return (n and n ~= "") and n or nil
end
-- what I paid for a bought flip with this suffix (the highest of that item when the suffix is unknown)
function F.Paid(id, link)                                   -- decision 963: what exactly this item + suffix cost
    if not F.Owns(id, link) then return nil end
    local x = F.Rec(id, link)
    if x then return x.paid end
    local m
    for _, r in ipairs(F.RecsOf(id)) do if ownsRec(r) then m = math.max(m or 0, r.paid or 0) end end
    return m
end
-- decision 725 (MadDadVibe): a bought flip is posted at F.SELL_FACTOR times what it cost (3, fix 730; was 2), but at most at the next auction of
-- exactly its suffix (minus 1 copper; the game's sell search also shows the other suffixes of the item, they do not
-- count, neither do my own). offers: the other auctions of the item { unit, link }. The floor (F.Floor) comes after.
-- fix 734 (MadDadVibe): rings and amulets may be posted up to 1 gold over 3 times their price
F.JEWEL_BONUS = 10000
F.JEWEL_SLOTS = { INVTYPE_FINGER = true, INVTYPE_NECK = true }
function F.JewelBonus(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return 0 end
    local ok, _, _, _, slot = pcall(f, id)
    if ok and F.JEWEL_SLOTS[slot] then return F.JEWEL_BONUS end
    return 0
end
function F.SellPrice(e, offers)
    local sfx = F.LinkSuffix(e.link)
    local paid = F.Paid(e.itemID, plainName(e.link) or e.name)   -- decision 963: exactly this item + suffix
    local name = e.name
    local myName = F.LinkName(e.link) or (type(name) == "string" and not isSecret(name) and name) or nil   -- fix 784
    local nextP
    for _, o in ipairs(offers or {}) do
        local same
        local os = F.LinkSuffix(o.link)
        if sfx or os then same = os == sfx
        else
            -- fix 784 (MadDadVibe): on Forever the links carry no suffix id, so the name decides - read from the link
            -- itself ("[... des Banditen]"); an offer whose name is not known never counts (was: an item not in the
            -- cache counted as the same suffix, so a cheaper "der Heilung" set the price of a "des Banditen")
            local on = F.LinkName(o.link)
            if not on then
                local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local ok, n = pcall(f, o.link or "")
                on = ok and type(n) == "string" and not isSecret(n) and n or nil
            end
            same = on ~= nil and myName ~= nil and on == myName
        end
        if same and o.unit and (not nextP or o.unit < nextP) then nextP = o.unit end
    end
    local price
    if F.IsLoot(e.itemID, plainName(e.link) or e.name) then   -- decision 735: looted greens at the market price
        if not nextP then return nil end                   -- nothing of its suffix on sale: the helper's normal price
        price = nextP - 1
    elseif paid and paid > 0 then
        price = paid * F.SELL_FACTOR + F.JewelBonus(e.itemID)   -- fix 734: rings and amulets 1 gold more
        if F.SELL_MIN_CAP and price < F.SELL_MIN_CAP then price = F.SELL_MIN_CAP end   -- fix 751: cap never under 99s
        local top = F.SELL_MAX_CAP and (F.SELL_MAX_CAP + F.JewelBonus(e.itemID))   -- fix 778: at most 4.20g (+1g rings / amulets)
        if top and price > top then price = top end
        if nextP and nextP - 1 < price then price = nextP - 1 end
    else
        price = nextP or false
    end
    if price and price < 1 then price = 1 end
    return price
end
-- fix 750 (MadDadVibe): at most F.MAX_HELD pieces of one item with its suffix, in the bags or on the auction house;
-- one more only after one is sold (or gone to the vendor / the enchanter)
F.MAX_HELD = 2
-- what really is in the bags and on the auction house (my auctions at the last visit), per item + suffix key;
-- made again at most once a second (the flip search asks for every line)
local heldMap, heldAt
function F.HeldCounts()
    local nowT = GetTime and GetTime() or stamp()
    if heldMap and heldAt and math.abs(nowT - heldAt) < 1 then return heldMap end
    local m = {}
    local C = C_Container
    if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
        for bag = 0, (OMQ.LastBag and OMQ.LastBag()) or 4 do
            for slot = 1, C.GetContainerNumSlots(bag) or 0 do
                local it = C.GetContainerItemInfo(bag, slot)
                if it and type(it.itemID) == "number" and not isSecret(it.itemID) and plainName(it.hyperlink) then
                    local k = F.PieceKey(it.itemID, it.hyperlink)
                    m[k] = (m[k] or 0) + (tonumber(it.stackCount) or 1)
                end
            end
        end
    end
    local snap = F.Char and F.Char().ahSnap
    if snap and type(snap.list) == "table" then
        for _, a in ipairs(snap.list) do
            if type(a.id) == "number" and a.n then
                local k = F.PieceKey(a.id, a.n)
                m[k] = (m[k] or 0) + (tonumber(a.q) or 1)
            end
        end
    end
    heldMap, heldAt = m, nowT
    return m
end
function F.HeldReset() heldMap = nil end
function F.Held(id, name)                                   -- decision 963: the pieces of exactly that item + suffix
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) or type(name) ~= "string" then return 0 end
    local x = F.Rec(id, name)
    local n = 0
    if x and (not x.t or stamp() - x.t <= F.KEEP_DAYS * 86400) then n = tonumber(x.n) or 0 end
    return math.max(n, F.HeldCounts()[F.PieceKey(id, name)] or 0)
end
function F.Release(id, name)                               -- decision 963: the pieces are the record's own count now
end
-- decision 963: with a name or link exactly that item + suffix; with the item id alone: any suffix of it still a flip
function F.Owns(id, link)
    if type(id) ~= "number" or isSecret(id) or not OMQDB or not OMQDB.flip or not OMQDB.flip.owned then return false end
    if plainName(link) then return ownsRec(F.Rec(id, link)) end
    for _, x in ipairs(F.RecsOf(id)) do if ownsRec(x) then return true end end
    return false
end
----------------------------------------------------------------------
-- decision 745 (MadDadVibe): a flip not posted for 48 hours (real time, from the purchase or the last post) is done,
-- like one that came back unsold 5 times: it goes to the vendor or is disenchanted, whichever is worth more.
-- Disenchanting only with an enchanter of mine on the realm (the disenchant category, UI/DisenchantSell.lua).
----------------------------------------------------------------------
-- decision 998 (MadDadVibe): no longer "48 hours without a post" but "8 times not posted": each time the auction
-- helper decides at the AH that a flip in the bags stays there (waits for +20 %, the vendor pays more, no price), its
-- count goes up by one - at most once every 2 hours, per item + suffix (two pieces of it count once). At the limit
-- the flip is done (vendor or disenchant). Skipped by hand does not count.
F.NOT_LISTED = 8
F.NOT_LISTED_GAP = 2 * 3600
F.EXPIRE_HOURS = 48                                         -- only for the one-time move of the old rule (F.MigrateNotListed)
function F.Expired(x)
    return x and not x.released and (tonumber(x.nl) or 0) >= F.NOT_LISTED or false
end
function F.NotListed(id, link)                              -- the auction helper keeps a flip in the bags; returns the count
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return nil end
    local x = F.Rec(id, link)
    if not x or x.released or F.Expired(x) then return nil end
    local nowT = stamp()
    if x.nlT and nowT - x.nlT < F.NOT_LISTED_GAP then return x.nl or 0 end
    x.nl, x.nlT = (tonumber(x.nl) or 0) + 1, nowT
    return x.nl
end
function F.Left(id, link)                                   -- times not posted still allowed, nil when it is no flip of mine
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return nil end
    local x = F.Rec(id, link)
    if not x or x.released then return nil end
    return math.max(0, F.NOT_LISTED - (tonumber(x.nl) or 0))
end
-- decision 998: once, a flip that was done under the old rule (48 h without a post) stays done
function F.MigrateNotListed()
    local d = db()
    if d.nl998 then return 0 end
    d.nl998 = true
    local n, nowT = 0, stamp()
    for _, x in pairs(d.owned or {}) do
        if type(x) == "table" and not x.released and nowT - (x.t or 0) > F.EXPIRE_HOURS * 3600 then
            x.nl = math.max(tonumber(x.nl) or 0, F.NOT_LISTED); n = n + 1
        end
    end
    return n
end
-- a flip that is done: still in the records, no protection any more
-- decision 963: with a name or link exactly that item + suffix; with the item id alone: done, and no suffix of it a flip
function F.Gone(id, link)
    if type(id) ~= "number" or isSecret(id) then return false end
    if not (OMQDB and OMQDB.flip and OMQDB.flip.owned) then return false end
    if plainName(link) then return goneRec(F.Rec(id, link)) end
    local any = false
    for _, x in ipairs(F.RecsOf(id)) do
        if ownsRec(x) then return false end
        if goneRec(x) then any = true end
    end
    return any
end
-- "vendor" or "disenchant": what brings more, and disenchanting only when the disenchant category is on
function F.ExitWay(id, link)
    local vendor = vendorOf(id) or 0
    local D, DS = OMQ.Disenchant, OMQ.DESell
    local way = "vendor"
    if D and D.Value and DS and DS.Mode and DS.Mode() then
        local ok, v, _, _, priced = pcall(D.Value, id)
        if ok and type(v) == "number" and priced and priced > 0 and v > vendor then way = "disenchant" end
    end
    if OMQDB and OMQDB.flip and OMQDB.flip.owned then
        if plainName(link) then
            local x = F.Rec(id, link)
            if x then x.exit = way end
        else for _, x in ipairs(F.RecsOf(id)) do x.exit = way end end
    end
    return way
end
-- a done flip that left the bags another way than the vendor (disenchanted, or mailed to the enchanter): counted once
function F.BagCount(id, name)                              -- decision 963: pieces in the bags of exactly that name
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return nil end
    local want = F.PieceKey(id, name)
    local n = 0
    for bag = 0, (OMQ.LastBag and OMQ.LastBag()) or 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local it = C.GetContainerItemInfo(bag, slot)
            if it and it.itemID == id and not isSecret(it.itemID) and F.PieceKey(id, it.hyperlink) == want then
                n = n + (tonumber(it.stackCount) or 1)
            end
        end
    end
    return n
end
function F.CheckGone()
    local d = OMQDB and OMQDB.flip
    if not (d and d.owned) then return end
    F.SplitOwned()
    local list = {}
    for k, x in pairs(d.owned) do
        if type(k) == "string" and type(x) == "table" and x.exit == "disenchant" and x.id and goneRec(x) then list[#list + 1] = x end
    end
    for _, x in ipairs(list) do
        local n = F.BagCount(x.id, x.name)
        if n and n < (x.n or 1) then
            local D = OMQ.Disenchant
            local okV, v = pcall(function() return D and D.Value and D.Value(x.id) end)
            v = okV and tonumber(v) or 0
            for _ = 1, (x.n or 1) - n do F.Disenchanted(x.id, v, x.name) end
        end
    end
end
function F.Disenchanted(id, value, link)
    local x = F.Rec(id, link)
    if not x then return end
    local name = plainName(link) or x.name
    F.BlackDone(id, "disenchant", value, link or x.name)   -- decision 791
    local paid = x.paid or 0
    F.Note(id, "d", value)
    F.Stat(id, "d", value, name, paid)
    F.NameStat(id, "d", value, name, paid)                 -- decision 950
    F.Lost(paid - (tonumber(value) or 0))                  -- fix 754
    local it = items()[id]
    it.cost = (it.cost or 0) + paid
    if x.ahHours and (x.n or 1) > 1 then x.ahHours = x.ahHours - x.ahHours / x.n end   -- fix 881: its share of the hours goes with it
    x.n = (x.n or 1) - 1
    if x.n <= 0 then dropRec(x) end
end
-- the lowest price a bought flip is posted at: what it cost plus the house's cut
function F.Floor(id, link)
    if not F.Owns(id, link) then return nil end
    local x = F.Rec(id, link)
    if not (x and x.paid) or x.paid <= 0 then return nil end
    return math.ceil(x.paid / (1 - F.CUT)) + 1
end

-- fix 724: Shift + left click opens exactly this item (with its suffix) in the game's own window, its Buy page
function F.ShowInGame(r)
    local f = _G.AuctionHouseFrame
    if type(r) ~= "table" or not (f and f.SelectBrowseResult) then return false end
    local ok, err = pcall(f.SelectBrowseResult, f, { itemKey = r.itemKey, minPrice = r.price })
    if not ok then OMQ:Print("item flips: the auction house window could not show it (" .. tostring(err) .. ")") end
    return ok
end

function F.Discard(r)
    if type(r) ~= "table" or not r.ks then return end
    local k = r.itemKey
    db().black[r.ks] = { id = r.itemID, name = r.name, icon = r.icon, link = r.link, t = stamp(),
                         key = type(k) == "table" and { itemID = k.itemID, itemLevel = k.itemLevel, itemSuffix = k.itemSuffix } or nil }
    r.hold = nil
    F.Build()
    F.RepaintBlack()
end
function F.Unblock(ks)
    if not (ks and db().black[ks]) then return false end
    db().black[ks] = nil
    F.Build()
    F.RepaintBlack()
    return true
end
function F.ResetSkip()                                     -- /omq ah flip reset: the whole blacklist (not the temp lines)
    local n = 0
    for k in pairs(db().black) do db().black[k] = nil; n = n + 1 end
    F.Build()
    F.RepaintBlack()
    return n
end
-- decision 789 (MadDadVibe): where the held pieces of a temp line are - in the bags (counted now), on the auction
-- house (my auctions seen at the last visit, F.Char().ahSnap), the rest in the mail (sold or back unsold, not taken yet)
function F.Where(id, name, held)
    local bags, ah = 0, 0
    local C = C_Container
    if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
        local last = (OMQ.LastBag and OMQ.LastBag()) or 4
        for bag = 0, last do
            for slot = 1, C.GetContainerNumSlots(bag) or 0 do
                local it = C.GetContainerItemInfo(bag, slot)
                if it and it.itemID == id and not isSecret(it.itemID) then
                    local nm = type(it.hyperlink) == "string" and not isSecret(it.hyperlink) and F.LinkName(it.hyperlink) or nil
                    if nm == nil or nm == name then bags = bags + (tonumber(it.stackCount) or 1) end
                end
            end
        end
    end
    local snap = F.Char and F.Char().ahSnap
    if snap and type(snap.list) == "table" then
        for _, a in ipairs(snap.list) do
            if a.id == id and (a.n == nil or a.n == name) then ah = ah + (tonumber(a.q) or 1) end
        end
    end
    held = tonumber(held) or (bags + ah)
    if bags > held then bags = held end
    if ah > held - bags then ah = held - bags end
    return bags, ah, held - bags - ah
end
function F.WhereText(id, name, held)
    local bags, ah, mail = F.Where(id, name, held)
    local out = {}
    if bags > 0 then out[#out + 1] = bags .. " in bags" end
    if ah > 0 then out[#out + 1] = ah .. " on the AH" end
    if mail > 0 then out[#out + 1] = mail .. " in the mail" end
    return table.concat(out, ", ")
end
-- decision 950 (MadDadVibe): the Blacklist tab always suggests one item to take off by hand, with my profit for
-- exactly that item. decision 962 (MadDadVibe): only ever per item + suffix (OMQDB.flip.names, from 1.81.0 on) - the
-- whole item over all suffixes says nothing, so an entry without its own record has no profit and no ROI. A good one: at least SUGGEST_PROFIT profit,
-- SUGGEST_ROI return on what the finished pieces cost and SUGGEST_SOLD sales; the one with the most profit. Without
-- a good one the entry with the most profit above 0. Right click on the suggestion skips it until the next login.
F.SUGGEST_PROFIT = 40000
F.SUGGEST_ROI = 0.40
F.SUGGEST_SOLD = 5
F.suggestSkip = {}
function F.BlackProfit(id, name)
    if type(id) ~= "number" then return nil end
    local d = db()
    local r = type(name) == "string" and d.names and d.names[F.NameKey(id, name)]
    if not r then return nil end
    local sold = r.s or 0
    local done = sold + (r.v or 0) + (r.d or 0)
    if done <= 0 then return nil end
    local cost = r.cost or 0
    local p = math.floor((r.got or 0) - cost - (r.fees or 0) + 0.5)
    return { p = p, roi = cost > 0 and p / cost or nil, sold = sold, out = (r.v or 0) + (r.d or 0), back = r.u or 0,
             suffix = true }
end
function F.BlackSuggest()
    local best, good
    for ks, b in pairs(db().black) do
        if not F.suggestSkip[ks] then
            local pr = F.BlackProfit(b.id, b.name)
            if pr and pr.p > 0 then
                local ok = pr.p >= F.SUGGEST_PROFIT and (pr.roi or 0) >= F.SUGGEST_ROI and pr.sold >= F.SUGGEST_SOLD
                local r = { ks = ks, id = b.id, name = b.name, icon = b.icon, link = b.link, why = b.why, pr = pr, good = ok,
                            itemKey = b.key or { itemID = b.id, itemLevel = 0, itemSuffix = 0 } }
                local function better(a, c) return not c or a.pr.p > c.pr.p or (a.pr.p == c.pr.p and a.ks < c.ks) end
                if ok and better(r, good) then good = r end
                if better(r, best) then best = r end
            end
        end
    end
    return good or best
end
-- decision 962 (MadDadVibe): a ROI slider on the Blacklist tab. Its button takes every entry whose ROI is better than
-- the slider off the blacklist - only on the click, moving the slider takes nothing off. The ROI is the one the row
-- tooltip shows (F.BlackProfit, rounded to whole percent as shown), and every ROI counts, also one from a single sale.
-- Entries without a ROI (nothing finished or nothing paid) and the temp lines stay. One slider for all characters.
F.BLACK_ROI_MIN, F.BLACK_ROI_MAX, F.BLACK_ROI_STEP, F.BLACK_ROI_START = 0, 200, 10, 40
local function roiClamp(v)
    v = tonumber(v) or F.BLACK_ROI_START
    v = math.floor(v / F.BLACK_ROI_STEP + 0.5) * F.BLACK_ROI_STEP
    return math.max(F.BLACK_ROI_MIN, math.min(F.BLACK_ROI_MAX, v))
end
function F.BlackRoi() return roiClamp(db().blackRoi) end
function F.SetBlackRoi(v)
    db().blackRoi = roiClamp(v)
    return db().blackRoi
end
function F.RoiPct(pr) return pr and pr.roi and math.floor(pr.roi * 100 + 0.5) or nil end
function F.BlackAbove(pct)                                 -- the keys the button would take off, sorted
    pct = tonumber(pct) or F.BlackRoi()
    local out = {}
    for ks, b in pairs(db().black) do
        local r = F.RoiPct(F.BlackProfit(b.id, b.name))
        if r and r > pct then out[#out + 1] = ks end
    end
    table.sort(out)
    return out
end
function F.UnblockAbove(pct)
    local keys = F.BlackAbove(pct)
    if #keys == 0 then return 0 end
    local d = db()
    for _, k in ipairs(keys) do d.black[k] = nil; F.suggestSkip[k] = nil end
    F.Build()
    F.RepaintBlack()
    return #keys
end
function F.ProfitText(pr)                                  -- "9 sold, 2 to vendor, ROI 87 %"
    local t = string.format("%d sold", pr.sold)
    if pr.out > 0 then t = t .. string.format(", %d vendor/DE", pr.out) end
    if pr.roi then t = t .. string.format(", ROI %d %%", math.floor(pr.roi * 100 + 0.5)) end
    return t
end
local function signed(c) return (c < 0 and "-" or "+") .. money(math.abs(c)) end
F._signed = signed
-- the blacklist: the temp lines first (2 of them held, fix 750; they go by themselves once one is sold), then the
-- dismissed ones, the newest first
function F.BlackRows()
    local out = {}
    local d = db()
    if F.MAX_HELD then
        F.SplitOwned()
        for k, x in pairs(d.owned) do                      -- decision 963: one record per item + suffix
            local id, name = type(x) == "table" and x.id, type(x) == "table" and x.name
            if id and type(name) == "string" and ownsRec(x) then
                local c = F.Held(id, name)
                if c >= F.MAX_HELD then
                    out[#out + 1] = { temp = true, id = id, name = name, n = c, ks = "temp:" .. id .. ":" .. name,
                                      itemKey = x.key or { itemID = id, itemLevel = 0, itemSuffix = 0 } }
                end
            end
        end
    end
    table.sort(out, function(a, b) return tostring(a.name) < tostring(b.name) end)
    local perm = {}
    for ks, b in pairs(d.black) do
        perm[#perm + 1] = { id = b.id, name = b.name, icon = b.icon, link = b.link, t = b.t or 0, ks = ks, why = b.why,
                            itemKey = b.key or { itemID = b.id, itemLevel = 0, itemSuffix = 0 } }
    end
    table.sort(perm, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.ks < b.ks end)
    for _, r in ipairs(perm) do out[#out + 1] = r end
    return out
end

----------------------------------------------------------------------
-- The Flip Helper (fix 753, MadDadVibe): the auction helper turns into it with the Flip button. Its tabs are
-- Sell | Buy | Blacklist; Buy (this part) holds the search profile, the Search button, the found flips and Buy next,
-- drawn like the auction helper's own tabs. Switched on per character in the options (Interface).
----------------------------------------------------------------------
F.offset = 0
local rowFrames = {}
F._rowFrames = function() return rowFrames end
local GOLD = { 0.89, 0.71, 0.29 }

-- per character: on/off, the helper the auction house opens with, the last search profile
local function charKey() return (UnitGUID and UnitGUID("player")) or "?" end
F.CharKey = charKey
function F.Char()
    local d = db()
    d.chars = d.chars or {}
    local k = charKey()
    d.chars[k] = d.chars[k] or {}
    return d.chars[k]
end
function F.Enabled() return F.Char().on == true end
function F.SetEnabled(v)
    local c = F.Char()
    c.on = v and true or false
    if not v then c.helper = nil end
    local h = H()
    if h and h.FlipChanged then pcall(h.FlipChanged) end
end
function F.SavedHelper() return (F.Enabled() and F.Char().helper == "flip") and "flip" or "ah" end
function F.SaveHelper(which) F.Char().helper = (which == "flip") and "flip" or "ah" end
function F.Pick(key)                                       -- a profile from the box: chosen, not yet searched
    if not F.METHODS[key or ""] then return false end
    if run and not run.checkOnly then F.Cancel() end
    F.method = key
    F.Char().method = key
    status("search profile: " .. F.METHODS[key].label .. " - press Search")
    return true
end

-- the small buttons of our own look (as the auction helper's Reset button)
local function button(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.edge = b:CreateTexture(nil, "BACKGROUND"); b.edge:SetPoint("TOPLEFT", -1, 1); b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    b.edge:SetColorTexture(0.45, 0.37, 0.18, 1)
    b.bg = b:CreateTexture(nil, "BORDER"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.2, 0.21, 0.25, 1)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); b.text:SetPoint("CENTER"); b.text:SetText(label)
    b.text:SetTextColor(0.93, 0.93, 0.95)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.08)
    function b:SetText(t) self.text:SetText(t) end
    function b:GetText() return self.text:GetText() end
    b:SetScript("OnClick", onClick)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end
F._button = button

local function rowState(r)
    if run and run.q and run.q.kind == "item" and run.q.check and run.q.e.ks == r.ks then return "searching the auction..." end
    if r.checking and run then for _, x in ipairs(run.checks) do if x.ks == r.ks then return "searching the auction..." end end end
    if r.hold and fresh(r) then return "ready - click to buy" end
    return nil
end

local function makeRow(i)
    local r = B()._makeRow(frame.list, F.ROW_H)            -- the row of the Buy tab (icon, name, two lines right)
    r:SetPoint("TOPLEFT", frame.list, "TOPLEFT", 0, -(i - 1) * (F.ROW_H + 2))
    -- decision 904: the trend arrow on the icon (as the upgrade arrows: game arrow, desaturated, coloured, dark shadow)
    r.trendShadow = r:CreateTexture(nil, "OVERLAY", nil, 6)
    r.trendShadow:SetSize(20, 20)
    r.trendShadow:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 6, -4)
    if r.trendShadow.SetDesaturated then r.trendShadow:SetDesaturated(true) end
    r.trendShadow:SetVertexColor(0, 0, 0, 0.9)
    r.trend = r:CreateTexture(nil, "OVERLAY", nil, 7)
    r.trend:SetSize(16, 16)
    r.trend:SetPoint("CENTER", r.trendShadow, "CENTER", 0, 0)
    if r.trend.SetDesaturated then r.trend:SetDesaturated(true) end
    r.trendShadow:Hide(); r.trend:Hide()
    -- decision 904: the gold frame of the top items (four 2 px edges)
    r.goldEdges = {}
    for k, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
                           { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
        local e = r:CreateTexture(nil, "OVERLAY", nil, 5)
        e:SetPoint(pts[1]); e:SetPoint(pts[2])
        if pts[3] then e:SetWidth(pts[3]) else e:SetHeight(pts[4]) end
        e:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        e:Hide()
        r.goldEdges[k] = e
    end
    r:SetScript("OnClick", function(self, mouse)
        local ok, err = pcall(function()
            if mouse == "RightButton" then F.Discard(self.omq)                   -- fix 753: to the blacklist for good
            elseif IsShiftKeyDown and IsShiftKeyDown() then F.ShowInGame(self.omq)    -- fix 724
            else F.Buy(self.omq) end
            F.Paint()
        end)
        if not ok then OMQ:Error("item flips", err) end
    end)
    r:SetScript("OnEnter", function(self)
        local x = self.omq
        if type(x) ~= "table" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if x.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(x.link)
        elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(x.itemID) end
        if x.kind == "gap" then
            GameTooltip:AddLine(string.format("%d offers; %d under %s, sell at %s", x.n or 0, #(x.offers or {}), money(x.maxBuy or 0), money(x.sell or 0)), 1, 0.82, 0)
        elseif x.kind == "single" then
            GameTooltip:AddLine(string.format("the only offer, at most %s", money(x.maxBuy or 0)), 1, 0.82, 0)
        else
            GameTooltip:AddLine(string.format("only %d offers, %d of them under 1 gold", x.n or 0, #(x.offers or {})), 1, 0.82, 0)
        end
        local p, done = F.ItemProfit(x.itemID, x.name)       -- decision 904; 963: this suffix
        if p then
            local c = p > 0 and F.TREND_UP or (p < 0 and F.TREND_DOWN) or { 0.8, 0.8, 0.8 }
            GameTooltip:AddLine(string.format("Past flips: %s profit (%d done)", signed(p), done), c[1], c[2], c[3])
            local place = F.ProfitRanks()[F.NameKey(x.itemID, x.name)]
            if place then GameTooltip:AddLine(string.format("Top %d: #%d by profit", F.TOP_N, place), GOLD[1], GOLD[2], GOLD[3]) end
        end
        GameTooltip:AddLine("Left click: buy the next cheap one (the first click looks for the auctions)", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Shift + left click: show it in the auction house window", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Right click: dismiss for good (to the blacklist)", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rowFrames[i] = r
    return r
end

local function build(parent)
    local f = CreateFrame("Frame", "OneMoreQuestFlip", parent or UIParent)
    frame = f
    f:SetSize(380, 100 + F.ROWS * (F.ROW_H + 2))
    if parent and parent.box and f.SetFrameLevel then f:SetFrameLevel(parent.box:GetFrameLevel() + 8) end
    -- the search profile box and the Search button, in the row of the auction helper's mode switch
    local pick = button(f, 230, 26, "Choose a search profile", function()
        if frame.drop:IsShown() then frame.drop:Hide() else frame.drop:Show() end
    end)
    pick:SetPoint("TOPLEFT", 22, -6)
    pick.text:ClearAllPoints(); pick.text:SetPoint("LEFT", 10, 0)
    pick.arrow = pick:CreateFontString(nil, "OVERLAY", "GameFontNormal"); pick.arrow:SetPoint("RIGHT", -8, 0); pick.arrow:SetText("v")
    pick.arrow:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    f.pick = pick
    local drop = CreateFrame("Frame", nil, f)
    drop:SetPoint("TOPLEFT", pick, "BOTTOMLEFT", 0, -2)
    drop:SetSize(230, #F.PickKeys() * 24 + 4)
    if drop.SetFrameLevel then drop:SetFrameLevel(f:GetFrameLevel() + 20) end
    drop.bg = drop:CreateTexture(nil, "BACKGROUND"); drop.bg:SetAllPoints(); drop.bg:SetColorTexture(0.05, 0.055, 0.075, 0.98)
    drop:EnableMouse(true)
    drop:Hide()
    f.drop = drop
    f.methods = {}
    for i, key in ipairs(F.PickKeys()) do                  -- decision 796: the combined ones below
        local mb = button(drop, 222, 22, F.METHODS[key].label, function()
            local ok2, err = pcall(function()
                F.Pick(key)
                frame.drop:Hide()
                F.Paint()
            end)
            if not ok2 then OMQ:Error("item flips", err) end
        end)
        mb:SetPoint("TOPLEFT", 4, -2 - (i - 1) * 24)
        mb:SetScript("OnEnter", function(self)                 -- decision 746: the track record of this bracket
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(F.METHODS[key].label)
            if F.METHODS[key].multi then                       -- decision 796: what it searches
                local t = {}
                for _, k in ipairs(F.SubsOf(key)) do t[#t + 1] = F.METHODS[k].label end
                GameTooltip:AddLine("Searches one after the other: " .. table.concat(t, ", "), 1, 1, 1, true)
                GameTooltip:Show()
                return
            end
            local a, b = F.BracketTip(key)
            GameTooltip:AddLine(a, 1, 1, 1)
            GameTooltip:AddLine(b, 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        mb.key = key
        f.methods[i] = mb
    end
    local again = button(f, 72, 26, "Search", function()
        local ok2, err = pcall(function()
            frame.drop:Hide()
            if F.loop then F.StopLoop()                    -- decision 794
            elseif run and not run.checkOnly then F.Cancel() else
                if run then F.Cancel() end
                local started, why = F.Start()
                if not started then OMQ:Print("item flips: " .. tostring(why)) end
            end
            F.Paint()
        end)
        if not ok2 then OMQ:Error("item flips", err) end
    end)
    again:SetPoint("TOPLEFT", 258, -6)
    f.again = again
    -- decision 794: the lock appears on hover over Search (and stays while the loop runs)
    local lock = button(f, 26, 26, "", function()
        local ok2, err = pcall(function()
            frame.drop:Hide()
            if F.loop then F.StopLoop() else
                local started, why = F.StartLoop()
                if not started then OMQ:Print("item flips: " .. tostring(why)) end
            end
            F.Paint()
        end)
        if not ok2 then OMQ:Error("item flips", err) end
    end)
    lock:SetPoint("LEFT", again, "RIGHT", 4, 0)
    lock.icon = lock:CreateTexture(nil, "ARTWORK")
    lock.icon:SetPoint("CENTER"); lock.icon:SetSize(18, 18)
    lock.icon:SetTexture("Interface\\Buttons\\LockButton-Locked-Up")
    lock:Hide()
    f.lock = lock
    local function hoverOff()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, function()
                local over = (again.IsMouseOver and again:IsMouseOver()) or (lock.IsMouseOver and lock:IsMouseOver())
                if not over then F.lockHover = nil; pcall(F.Paint) end
            end)
        else F.lockHover = nil end
    end
    again:SetScript("OnEnter", function() F.lockHover = true; lock:Show() end)
    again:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end; hoverOff() end)
    lock:SetScript("OnEnter", function(self)
        F.lockHover = true
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(F.loop and "Search loop on - click: stop" or "Search loop")
        GameTooltip:AddLine(string.format("Searches again and again: %d s after each search, also when not everything was bought.", F.LOOP_GAP), 1, 1, 1, true)
        GameTooltip:AddLine("New finds are added, the list stays. Buying stays your click. Stops with this button, Cancel or when the auction house closes.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    lock:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end; hoverOff() end)
    local st = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    st:SetPoint("TOPLEFT", 16, -42)
    st:SetWidth(348)
    st:SetJustifyH("LEFT")
    st:SetTextColor(0.79, 0.8, 0.84)
    f.status = st
    local listFrame = CreateFrame("Frame", nil, f)
    listFrame:SetPoint("TOPLEFT", 16, -72)
    listFrame:SetSize(348, F.ROWS * (F.ROW_H + 2))
    listFrame:EnableMouseWheel(true)
    listFrame:SetScript("OnMouseWheel", function(_, d)
        F.offset = math.max(0, math.min(math.max(0, #list - F.ROWS), F.offset - d))
        F.Paint()
    end)
    f.list = listFrame
    -- Buy next: the gold button of the auction helper's Buy tab
    local all = CreateFrame("Button", "OneMoreQuestFlipBuyNext", f)
    all:SetSize(348, 44)
    all.bg = all:CreateTexture(nil, "BACKGROUND"); all.bg:SetAllPoints(); all.bg:SetColorTexture(0.165, 0.141, 0.086, 1)
    all.edge = all:CreateTexture(nil, "BORDER"); all.edge:SetPoint("TOPLEFT", -1, 1); all.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    all.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
    all.bg:SetDrawLayer("BACKGROUND", 1); all.edge:SetDrawLayer("BACKGROUND", 0)
    all.price = all:CreateFontString(nil, "OVERLAY", "GameFontNormal"); all.price:SetPoint("RIGHT", -10, 0); all.price:SetJustifyH("RIGHT")
    all.price:SetTextColor(0.95, 0.82, 0.48)
    all.title = all:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); all.title:SetPoint("LEFT", 10, 0); all.title:SetJustifyH("LEFT")
    all.title:SetTextColor(0.95, 0.82, 0.48)
    all.hl = all:CreateTexture(nil, "HIGHLIGHT"); all.hl:SetAllPoints(); all.hl:SetColorTexture(1, 1, 1, 0.06)
    function all:SetText(t) self.title:SetText(t) end
    function all:GetText() return self.title:GetText() end
    all:SetScript("OnClick", function()
        local ok2, err = pcall(function() F.BuyNext(); F.Paint() end)
        if not ok2 then OMQ:Error("item flips", err) end
    end)
    -- fix 769 (MadDadVibe): mouse wheel down over Buy next does the same as a click (one step = one action)
    if all.EnableMouseWheel then all:EnableMouseWheel(true) end
    all:SetScript("OnMouseWheel", function(_, d)
        if not (d and d < 0) then return end
        local ok2, err = pcall(function() F.BuyNext(); F.Paint() end)
        if not ok2 then OMQ:Error("item flips", err) end
    end)
    f.all = all
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetWidth(348)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cfff2d27aMouse wheel down anywhere: Buy next.|r Left click: buy, Shift + left click: show in the AH, right click: dismiss for good")
    f.hint = hint
    -- fix 798 (MadDadVibe): the search loop keeps running while another tab of the flip helper is open; a plain
    -- search still stops when the Buy tab is left
    f:SetScript("OnHide", function() if frame.drop then frame.drop:Hide() end; if not F.loop and run then F.Cancel() end end)
end

-- decision 904: arrow and gold frame of one Buy row
function F.PaintTrend(r, id, ranks, name)
    local p = F.ItemProfit(id, name)
    if r.trend then
        if p and p ~= 0 then
            local tex = p > 0 and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up"
            local c = p > 0 and F.TREND_UP or F.TREND_DOWN
            r.trend:SetTexture(tex); r.trendShadow:SetTexture(tex)
            r.trend:SetVertexColor(c[1], c[2], c[3], 1)
            r.trend:Show(); r.trendShadow:Show()
            r.trendKind = p > 0 and "up" or "down"
        else
            r.trend:Hide(); r.trendShadow:Hide()
            r.trendKind = false
        end
    end
    local top = type(name) == "string" and (ranks or F.ProfitRanks())[F.NameKey(id, name)] ~= nil
    for _, e in ipairs(r.goldEdges or {}) do if top then e:Show() else e:Hide() end end
    r.topFrame = top
end
function F.Paint()
    if not frame or not frame:IsShown() then return 0 end
    local text = F.statusText or ""
    local hid = F.HiddenCount()                            -- decision 789
    if hid > 0 and (run or F.last) then text = text .. string.format(" · %d hidden (blacklist)", hid) end
    local left = F.LoopLeft()                              -- decision 794
    if left then text = text .. string.format("\nsearch loop: next search in %d s", left)
    elseif F.loop and run and not run.checkOnly then text = text .. "\nsearch loop on" end
    if F.bought.n > 0 then
        text = text .. string.format("\nbought: %d for %s, sells for about %s", F.bought.n, money(F.bought.spent), money(F.bought.worth))
    end
    frame.status:SetText(text)
    frame.again:SetText(((run and not run.checkOnly) or F.loop) and "Cancel" or "Search")
    if frame.lock then                                     -- decision 794
        if F.loop or F.lockHover then frame.lock:Show() else frame.lock:Hide() end
        if F.loop then frame.lock.bg:SetColorTexture(0.55, 0.42, 0.12, 1) else frame.lock.bg:SetColorTexture(0.2, 0.21, 0.25, 1) end
    end
    frame.again.text:SetTextColor(F.method and 0.93 or 0.5, F.method and 0.93 or 0.5, F.method and 0.95 or 0.5)
    frame.pick:SetText(F.method and F.METHODS[F.method] and F.METHODS[F.method].label or "Choose a search profile")
    for _, mb in ipairs(frame.methods) do
        local on = mb.key == F.method
        if on then mb.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else mb.bg:SetColorTexture(0.2, 0.21, 0.25, 1) end
        if on then mb.text:SetTextColor(0.07, 0.07, 0.08) else mb.text:SetTextColor(0.93, 0.93, 0.95) end
    end
    local nx = list[1]
    if not nx then frame.all:SetText("Buy next: nothing to buy"); frame.all.price:SetText("")
    else
        local st = rowState(nx)
        frame.all:SetText("Buy next" .. (st == "ready - click to buy" and "" or (st and " (searching)" or "")))
        local o1 = nx.offers and nx.offers[1]              -- fix 800: a row without offers (error 2853x in the log)
        frame.all.price:SetText(o1 and o1.buyout and money(o1.buyout) or "")
    end
    if frame.all.SetEnabled then frame.all:SetEnabled(nx ~= nil) end
    F.offset = math.max(0, math.min(F.offset, math.max(0, #list - F.ROWS)))
    local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[2]
    local ranks = F.ProfitRanks()                          -- decision 904
    for i = 1, F.ROWS do
        local r = rowFrames[i] or makeRow(i)
        local x = list[F.offset + i]
        r.omq = x
        if x then
            r.name:SetText(x.name or ("item " .. x.itemID))
            if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(0.12, 1, 0) end
            local st = rowState(x)
            local cm = F.METHODS[F.method or ""]               -- decision 796: the finding profile in a combined search
            local pre = (cm and cm.multi and x.m and F.METHODS[x.m]) and (F.METHODS[x.m].label .. " · ") or ""
            if x.kind == "gap" then
                r.sub:SetText(st or (pre .. string.format("%d cheap, sell at %s", #x.offers, money(x.sell or 0))))
                r.bottom:SetText("+" .. money(x.profit or 0))
            elseif x.kind == "single" then
                r.sub:SetText(st or (pre .. "the only offer"))
                r.bottom:SetText("<= " .. money(x.maxBuy or 0))
            else
                r.sub:SetText(st or (pre .. string.format("only %d on offer", x.n or 0)))
                r.bottom:SetText("under 1g")
            end
            r.top:SetText(money(x.cost or 0))
            r.icon:SetTexture(x.icon)
            if st == "ready - click to buy" then r.bg:SetColorTexture(0.1, 0.3, 0.12, 1) else r.bg:SetColorTexture(0.11, 0.122, 0.153, 1) end
            r:Show()
            F.PaintTrend(r, x.itemID, ranks, x.name)
        else
            r:Hide()
        end
    end
    -- the list (always F.ROWS rows high: the panel keeps its size), Buy next and the hint below it
    local rowsH = F.ROWS * (F.ROW_H + 2)
    frame.list:SetHeight(rowsH)
    local y = 72 + rowsH + 6
    frame.all:ClearAllPoints(); frame.all:SetPoint("TOPLEFT", 16, -y)
    frame.hint:ClearAllPoints(); frame.hint:SetPoint("TOPLEFT", 16, -(y + 50))
    return y + 66
end

-- the Buy tab of the flip helper inside the auction helper: drawn below the tabs, returns the height it needs
-- (counted from `top`, the frame starts 38 higher in the row of the mode switch)
function F.Render(panel, top)
    if not frame then build(panel) end
    if frame.GetParent and frame:GetParent() ~= panel and frame.SetParent then frame:SetParent(panel) end
    if not F.method and F.METHODS[F.Char().method or ""] then F.method = F.Char().method end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(top - 38))
    frame:SetPoint("RIGHT", panel, "RIGHT")
    if not frame:IsShown() then
        frame:Show()
        if not run and not F.method then status("choose a search profile above, then press Search") end
    end
    local h = F.Paint()
    frame:SetHeight(h)
    return h - 38
end
function F.Hide() if frame and frame:IsShown() then frame:Hide() end end
function F.Show()                                          -- without the auction helper's panel (it is off): on its own
    local h = H()
    local p = _G.OneMoreQuestAuctionHelper
    if h and h.SetView and p and p:IsShown() then h.SetView("fbuy"); return frame ~= nil end
    if not frame then build(UIParent) end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER")
    frame:Show()
    if not run and not F.method then status("choose a search profile above, then press Search") end
    F.Paint()
    return true
end
function F.Frame() return frame end
function F.Open()
    local h = H()
    if not F.Enabled() then OMQ:Print("item flips: switch the flip helper on first (options, Interface: Flip helper)"); return false end
    if not (h and h.open) then OMQ:Print("item flips: open the auction house first (with the auction helper on)"); return false end
    if not F.method and F.METHODS[F.Char().method or ""] then F.method = F.Char().method end
    F.Show()
    if not run and not F.method then status("choose a search profile above, then press Search") end   -- fix 724
    return true
end

----------------------------------------------------------------------
-- The Blacklist tab (fix 753): dismissed items for good (right click: off the list again), and the "temp" lines of
-- items held twice, which go by themselves once one is sold. Shift + left click searches it in the game's window.
----------------------------------------------------------------------
F.BLACK_ROWS = 10
F.blackOffset = 0
local black
local blackRows = {}
local roiQuiet = false                                   -- decision 962: the slider set from the code, not by the dad
F._blackRows = function() return blackRows end
local function blackBuild(panel)
    black = CreateFrame("Frame", "OneMoreQuestFlipBlack", panel or UIParent)
    if panel and panel.box and black.SetFrameLevel then black:SetFrameLevel(panel.box:GetFrameLevel() + 2) end
    black.head = black:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    black.head:SetPoint("TOPLEFT", 16, -4); black.head:SetWidth(348); black.head:SetJustifyH("LEFT")
    black.head:SetTextColor(0.79, 0.8, 0.84)
    -- decision 962: ROI slider + button "Remove N" in one line under the head
    black.roiText = black:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    black.roiText:SetWidth(104); black.roiText:SetJustifyH("LEFT")
    local roi = CreateFrame("Slider", nil, black)
    roi:SetSize(132, 16)
    if roi.SetOrientation then roi:SetOrientation("HORIZONTAL") end
    if roi.SetMinMaxValues then roi:SetMinMaxValues(F.BLACK_ROI_MIN, F.BLACK_ROI_MAX) end
    if roi.SetValueStep then roi:SetValueStep(F.BLACK_ROI_STEP) end
    if roi.SetObeyStepOnDrag then roi:SetObeyStepOnDrag(true) end
    roi.track = roi:CreateTexture(nil, "BACKGROUND")
    roi.track:SetPoint("LEFT", 0, 0); roi.track:SetPoint("RIGHT", 0, 0); roi.track:SetHeight(4)
    roi.track:SetColorTexture(0.45, 0.37, 0.18, 1)
    if roi.SetThumbTexture then roi:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal") end
    local thumb = roi.GetThumbTexture and roi:GetThumbTexture()
    if thumb and thumb.SetSize then thumb:SetSize(28, 28) end
    roi:SetScript("OnValueChanged", function(self, v)
        if roiQuiet then return end
        local ok, err = pcall(function() F.SetBlackRoi(v); F.PaintRoi() end)
        if not ok then OMQ:Error("item flips", err) end
    end)
    if roi.EnableMouseWheel then roi:EnableMouseWheel(true) end
    roi:SetScript("OnMouseWheel", function(_, d)               -- the wheel over the slider moves it a step
        F.SetBlackRoi(F.BlackRoi() + (d > 0 and 1 or -1) * F.BLACK_ROI_STEP)
        F.PaintRoi()
    end)
    roi:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("ROI limit for the button on the right", 1, 1, 1)
        GameTooltip:AddLine("Moving it takes nothing off the blacklist. Mouse wheel: one step.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    roi:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    black.roi = roi
    black.roiBtn = button(black, 108, 20, "", function()
        local ok, err = pcall(function() F.UnblockAbove(F.BlackRoi()) end)
        if not ok then OMQ:Error("item flips", err) end
    end)
    black.roiBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(string.format("Takes every entry with a ROI over %d %% off the blacklist", F.BlackRoi()), 1, 1, 1, true)
        GameTooltip:AddLine("Entries without a ROI (nothing finished yet) and temp lines stay", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    black:EnableMouseWheel(true)
    black:SetScript("OnMouseWheel", function(_, d)
        local n = #F.BlackRows()
        F.blackOffset = math.max(0, math.min(math.max(0, n - F.BLACK_ROWS), F.blackOffset - d))
        F.RepaintBlack()
    end)
    for i = 1, F.BLACK_ROWS do
        local r = B()._makeRow(black, F.ROW_H)
        r:SetPoint("TOPLEFT", 16, -26 - (i - 1) * (F.ROW_H + 2))
        r:SetScript("OnClick", function(self, mouse)
            local ok, err = pcall(function()
                local x = self.omq
                if not x then return end
                if mouse == "RightButton" then
                    if x.temp then OMQ:Print("item flips: " .. tostring(x.name) .. " comes back by itself once one of the two is sold")
                    else F.Unblock(x.ks) end
                elseif IsShiftKeyDown and IsShiftKeyDown() then F.ShowInGame(x) end
            end)
            if not ok then OMQ:Error("item flips", err) end
        end)
        r:SetScript("OnEnter", function(self)
            local x = self.omq
            if not (x and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if x.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(x.link)
            elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(x.id) end
            if x.temp then
                GameTooltip:AddLine("temp: you hold " .. (x.n or 2) .. " - back once one is sold", 1, 0.6, 0.2)
                local where = F.WhereText(x.id, x.name, x.n)       -- decision 789
                if where ~= "" then GameTooltip:AddLine(where, 1, 1, 1) end
            else
                if x.why then GameTooltip:AddLine("Done flip: " .. x.why, 1, 0.6, 0.2, true) end   -- decision 791
                local pr = F.BlackProfit(x.id, x.name)             -- decision 950
                if pr then GameTooltip:AddLine("Your profit: " .. signed(pr.p) .. " (" .. F.ProfitText(pr) .. ")"
                    , 1, 1, 1, true) end
                GameTooltip:AddLine("Right click: off the blacklist", 0.6, 0.6, 0.6)
            end
            GameTooltip:AddLine("Shift + left click: search it in the auction house window", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        blackRows[i] = r
    end
    local sg = B()._makeRow(black, F.ROW_H)                -- decision 950: the suggestion row above the list
    sg:SetScript("OnClick", function(self, mouse)
        local ok, err = pcall(function()
            local x = self.omq
            if not x then return end
            if mouse == "RightButton" then F.suggestSkip[x.ks] = true; F.RepaintBlack()
            elseif IsShiftKeyDown and IsShiftKeyDown() then F.ShowInGame(x)
            else F.Unblock(x.ks) end
        end)
        if not ok then OMQ:Error("item flips", err) end
    end)
    sg:SetScript("OnEnter", function(self)
        local x = self.omq
        if not (x and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if x.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(x.link)
        elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(x.id) end
        GameTooltip:AddLine(x.good and "Suggestion: this one earned you good money" or "Suggestion: the most profit on the list", 0.25, 0.95, 0.35)
        GameTooltip:AddLine("Your profit: " .. signed(x.pr.p) .. " (" .. F.ProfitText(x.pr) .. ", " .. x.pr.back .. "x back unsold)", 1, 1, 1, true)
        GameTooltip:AddLine("Counted for exactly this item with this suffix", 0.6, 0.6, 0.6, true)
        if x.why then GameTooltip:AddLine("Done flip: " .. x.why, 1, 0.6, 0.2, true) end
        GameTooltip:AddLine("Left click: off the blacklist - right click: next suggestion", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Shift + left click: search it in the auction house window", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    black.sug = sg
    black.more = black:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    black.hint = black:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    black.hint:SetWidth(348); black.hint:SetJustifyH("LEFT")
    black.hint:SetText("Right click: off the blacklist (not temp) - Shift + left click: search in the auction house")
end
function F.PaintBlack()
    if not (black and black:IsShown()) then return 0 end
    local all = F.BlackRows()
    local temp = 0
    for _, x in ipairs(all) do if x.temp then temp = temp + 1 end end
    black.head:SetText(#all == 0 and "Nothing on the blacklist - right click in Buy dismisses an item for good"
        or string.format("%d dismissed for good, %d temp (%d held)", #all - temp, temp, F.MAX_HELD or 2))
    F.blackOffset = math.max(0, math.min(F.blackOffset, math.max(0, #all - F.BLACK_ROWS)))
    local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[2]
    local y = 26
    if #all - temp > 0 then                                -- decision 962: the ROI line
        black.roiText:ClearAllPoints(); black.roiText:SetPoint("TOPLEFT", 16, -(y + 4))
        black.roi:ClearAllPoints(); black.roi:SetPoint("TOPLEFT", 122, -(y + 2))
        black.roiBtn:ClearAllPoints(); black.roiBtn:SetPoint("TOPLEFT", 256, -y)
        black.roiText:Show(); black.roi:Show(); black.roiBtn:Show()
        F.PaintRoi()
        y = y + 28
    else black.roiText:Hide(); black.roi:Hide(); black.roiBtn:Hide() end
    local sg, s = black.sug, F.BlackSuggest()              -- decision 950
    sg.omq = s
    if s then
        local icon = s.icon
        if not icon then
            local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
            if inst then local ok, _, _, _, _, ic = pcall(inst, s.id); if ok then icon = ic end end
        end
        sg.icon:SetTexture(icon)
        sg.name:SetText(s.name or ("item " .. tostring(s.id)))
        if qc then sg.name:SetTextColor(qc.r, qc.g, qc.b) else sg.name:SetTextColor(0.12, 1, 0) end
        sg.top:SetText("|cff40f259" .. signed(s.pr.p) .. "|r")
        sg.sub:SetText("Suggestion: " .. F.ProfitText(s.pr))
        sg.bottom:SetText("click: remove")
        sg.bg:SetColorTexture(0.09, 0.2, 0.12, 1)
        sg:ClearAllPoints(); sg:SetPoint("TOPLEFT", 16, -y)
        sg:Show()
        y = y + F.ROW_H + 8
    else sg:Hide() end
    for i, r in ipairs(blackRows) do
        local x = all[F.blackOffset + i]
        r.omq = x
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -y)
        if x then
            local icon = x.icon
            if not icon then
                local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                if inst then local ok, _, _, _, _, ic = pcall(inst, x.id); if ok then icon = ic end end
            end
            r.icon:SetTexture(icon)
            r.name:SetText(x.name or ("item " .. tostring(x.id)))
            if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(0.12, 1, 0) end
            if x.temp then
                r.top:SetText("|cffff9933temp|r")
                local where = F.WhereText(x.id, x.name, x.n)       -- decision 789
                r.sub:SetText(where ~= "" and where or ("you hold " .. (x.n or 2) .. " - back once one is sold"))
                r.bottom:SetText("")
            else
                r.top:SetText("")
                local when = x.t and x.t > 0 and date and date("%d.%m. %H:%M", x.t) or nil
                if x.why then r.sub:SetText(x.why .. (when and (", " .. when) or ""))   -- decision 791: a done flip
                else r.sub:SetText(when and ("dismissed " .. when) or "dismissed") end
                r.bottom:SetText("right click: remove")
            end
            r.bg:SetColorTexture(0.11, 0.122, 0.153, 1)
            r:Show()
            y = y + F.ROW_H + 2
        else r:Hide() end
    end
    if #all > F.BLACK_ROWS then
        black.more:ClearAllPoints(); black.more:SetPoint("TOPLEFT", 16, -y)
        black.more:SetText(string.format("Mouse wheel: %d more", #all - F.BLACK_ROWS)); black.more:Show()
        y = y + 16
    else black.more:Hide() end
    black.hint:ClearAllPoints(); black.hint:SetPoint("TOPLEFT", 16, -(y + 4))
    return y + 24
end
function F.PaintRoi()                                      -- decision 962: label, slider place, button count
    if not (black and black.roi) then return end
    local pct, n = F.BlackRoi(), #F.BlackAbove()
    black.roiText:SetText(string.format("ROI over %d %%", pct))
    roiQuiet = true
    if black.roi.SetValue then pcall(black.roi.SetValue, black.roi, pct) end
    roiQuiet = false
    black.roiBtn:SetText(n > 0 and string.format("Remove %d", n) or "None over it")
    black.roiBtn.text:SetTextColor(n > 0 and 0.93 or 0.5, n > 0 and 0.93 or 0.5, n > 0 and 0.95 or 0.5)
    if black.roiBtn.SetEnabled then black.roiBtn:SetEnabled(n > 0) end
end
function F.RenderBlack(panel, top)
    if not black then blackBuild(panel) end
    black:ClearAllPoints(); black:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top); black:SetPoint("RIGHT", panel, "RIGHT")
    black:Show()
    local h = F.PaintBlack()
    black:SetHeight(h)
    return h
end
function F.HideBlack() if black then black:Hide() end end
function F.RepaintBlack()                                  -- a line more or less: the panel takes the new height
    if not (black and black:IsShown()) then return end
    local h = H()
    if h and h.Refresh then h.Refresh() else F.PaintBlack() end
end
F._Black = function() return black end

----------------------------------------------------------------------
-- fix 759 (MadDadVibe): the options tab "Flip Helper" - the rules above are its defaults; what the dad changed is in
-- OMQDB.flip.cfg (for all characters), in whole numbers (tenths, percent, copper, hours) as the options show them
----------------------------------------------------------------------
F.CFG = {   -- key = { default in the options' unit, how it becomes the rule }
    minProfit = { 5000, function(v) F.MIN_PROFIT = v end },
    gap10 = { 20, function(v) for _, k in ipairs(F.BUTTONS) do if F.METHODS[k] then F.METHODS[k].ratio = v / 10 end end end },
    vendorPct = { 125, function(v) F.VENDOR_FACTOR = v / 100 end },
    maxBuy = { 10000, function(v) F.MAX_BUY = v end },
    maxBuyHigh = { 15000, function(v) F.MAX_BUY_HIGH = v end },
    snackPct = { 10, function(v) F.SNACK_PCT = 1 + v / 100 end },
    snackAdd = { 500, function(v) F.SNACK_ADD = v end },
    maxHeld = { 2, function(v) F.MAX_HELD = v end },
    sell10 = { 30, function(v) F.SELL_FACTOR = v / 10 end },
    sellMinCap = { 9900, function(v) F.SELL_MIN_CAP = v end },
    sellMaxCap = { 42000, function(v) F.SELL_MAX_CAP = v end },   -- fix 778
    jewelBonus = { 10000, function(v) F.JEWEL_BONUS = v end },
    repostGain = { 20, function(v) F.REPOST_GAIN = 1 + v / 100 end },
    unsoldHours = { 16, function(v) F.UNSOLD_HOURS = v; if F.RecheckUnsold then F.RecheckUnsold() end end },   -- decision 761; fix 790
    notListed = { 8, function(v) F.NOT_LISTED = v end },     -- decision 998 (was expireHours, 48 h)
}
F.SUFFIX_OFF = { channeler = true, hierophant = true, champion = true, defender = true, healer = true }   -- off by default
local function cfg()
    local d = db()
    d.cfg = d.cfg or {}
    return d.cfg
end
function F.Cfg(key)
    local c = cfg()
    if c[key] ~= nil then return c[key] end
    return F.CFG[key] and F.CFG[key][1]
end
function F.SetCfg(key, v)
    if not F.CFG[key] then return end
    cfg()[key] = v
    F.CFG[key][2](v)
end
function F.SuffixOn(key)
    local c = cfg()
    if c.sfx and c.sfx[key] ~= nil then return c.sfx[key] end
    return not F.SUFFIX_OFF[key]
end
function F.SetSuffix(key, on)
    local c = cfg()
    c.sfx = c.sfx or {}
    c.sfx[key] = on and true or false
    F.OFF[key] = (not on) or nil
end
-- decision 933 (MadDadVibe, from the flip data): once, unsold hours at most 48 and the sell limit at most 4.50 gold
F.TUNE_UNSOLD, F.TUNE_SELL_MAX = 48, 45000
function F.TuneOnce(c)
    local d = db()
    if d.tune933 then return false end
    d.tune933 = true
    if (tonumber(c.unsoldHours) or 0) > F.TUNE_UNSOLD then c.unsoldHours = F.TUNE_UNSOLD end
    if (tonumber(c.sellMaxCap) or 0) > F.TUNE_SELL_MAX then c.sellMaxCap = F.TUNE_SELL_MAX end
    return true
end
function F.ApplyCfg()
    local c = cfg(); c.dayHours, c.nightHours = nil, nil     -- decision 842: the old day/night options are gone
    F.TuneOnce(c)
    for key, def in pairs(F.CFG) do def[2](F.Cfg(key)) end
    F.OFF = {}
    for _, s in ipairs(F.SUFFIXES) do if not F.SuffixOn(s.key) then F.OFF[s.key] = true end end
end

-- decision 775 (MadDadVibe): why a former flip goes to the vendor / the enchanter, and where a flip stands
local function hoursOf(x)
    return math.floor(F.PieceHours(x) + 0.5)               -- fix 881: per piece
end
-- long: for a done flip "Flip done: 18 h unsold in the AH (limit 16 h), bought for 12s"; short: "flip done: 18 h unsold"
function F.DoneReason(id, link)
    if not F.Gone(id, link) then return nil end
    local x = F.Rec(id, link)
    if not x then                                          -- the item id alone with several suffixes: the first done one
        for _, r in ipairs(F.RecsOf(id)) do if goneRec(r) then x = r; break end end
    end
    if not x then return nil end
    local paid = x.paid or 0
    if x.released then
        local h = hoursOf(x)
        if F.UNSOLD_HOURS then
            return string.format("Flip done: %d h unsold in the AH (limit %d h), bought for %s", h, F.UNSOLD_HOURS, money(paid)),
                   string.format("flip done: %d h unsold", h)
        end
        return string.format("Flip done: %d times unsold, bought for %s", x.unsold or 0, money(paid)), "flip done: unsold"
    end
    return string.format("Flip done: %d times not posted at the AH, bought for %s", F.NOT_LISTED, money(paid)),
           string.format("flip done: %dx not posted", F.NOT_LISTED)
end
-- the item tooltip: "6 of 16 h unsold, 30 h left to relist" while it is a flip; the done reason after
function F.StatusText(id, link)                            -- decision 963: exactly this item + suffix
    if type(id) ~= "number" or isSecret(id) then return nil end
    local _, short = F.DoneReason(id, link)
    if short then return (short:gsub("^flip done", "done")) end
    if not F.Owns(id, link) then return nil end
    local x = F.Rec(id, link)
    if not x then return nil end
    local nl = string.format("%d of %d times not posted", tonumber(x.nl) or 0, F.NOT_LISTED)   -- decision 998
    if F.UNSOLD_HOURS then
        return string.format("%d of %d h unsold, %s", hoursOf(x), F.UNSOLD_HOURS, nl)
    end
    return string.format("%d of %d times unsold, %s", x.unsold or 0, F.REPOSTS, nl)
end

-- decision 765 (MadDadVibe): an alert card when done flips in the bags should go to the vendor (not posted for the
-- hours, or unsold too long, and worth more at the vendor); gone while a merchant is open (the vendor helper sells them)
F.KEY_VENDOR = "flip:vendor"
function F.VendorDue()
    local out, total = {}, 0
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return out, 0 end
    for bag = 0, (OMQ.LastBag and OMQ.LastBag()) or 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local it = C.GetContainerItemInfo(bag, slot)
            local id = it and it.itemID
            if id and not isSecret(id) and F.Gone(id, it.hyperlink) and F.ExitWay(id, it.hyperlink) == "vendor" then
                local v = (vendorOf(id) or 0) * (tonumber(it.stackCount) or 1)
                out[#out + 1] = { id = id, link = it.hyperlink, name = it.itemName, value = v }
                total = total + v
            end
        end
    end
    return out, total
end
function F.VendorCard()
    if _G.MerchantFrame and _G.MerchantFrame.IsShown and _G.MerchantFrame:IsShown() then return nil end
    local list, total = F.VendorDue()
    if #list == 0 then return nil end
    local lines = {}
    for i, e in ipairs(list) do
        if i > 10 then lines[#lines + 1] = string.format("... and %d more", #list - 10); break end
        local _, why = F.DoneReason(e.id, e.link)      -- decision 775
        lines[#lines + 1] = (e.link or e.name or ("item " .. e.id)) .. "  " .. money(e.value) .. (why and ("  (" .. why .. ")") or "")
    end
    lines[#lines + 1] = "Done flips (unsold too long or not posted again in time) - worth more at the vendor."
    return {
        key = F.KEY_VENDOR, tag = "FLIPS", icon = "Interface\\Icons\\INV_Misc_Coin_02", color = { 0.89, 0.71, 0.29 },
        title = string.format("Vendor: %d done flip%s", #list, #list == 1 and "" or "s"),
        text = string.format("Vendor: %d done flip%s", #list, #list == 1 and "" or "s"),
        sub = money(total) .. " at the vendor - sell them at a merchant",
        tipLines = lines,
        open = function() return "keep" end,
    }
end
function F.VendorCheck()
    if InCombatLockdown and InCombatLockdown() then return "keep" end
    return { F.VendorCard() }
end
function F.RegisterAlert()
    if F.alertDone or not (OMQ.Alerts and OMQ.Alerts.Register) then return end
    F.alertDone = true
    OMQ.Alerts:Register({ id = "flipvendor", name = "Flips: done flips to sell at the vendor", check = F.VendorCheck })
end

----------------------------------------------------------------------
-- decision 782 (MadDadVibe): two worth values on top of the Stats tab
--   by vendor: gold in the bags + money still arriving + the vendor price of every flip on the AH and in the bags
--   by AH:     gold in the bags + money still arriving + the listing price of every flip on the AH
--              + the minimum flip price (buy-in + REPOST_GAIN, 20 %) of every flip in the bags (done flips: vendor price)
-- Arriving = the gold in the mailbox (seen at the last visit) + the auctions the AH shows as sold (their mail is on its
-- way, after the cut; only while that list is newer than the mailbox and at most an hour old). Own auctions are read at
-- the auction house (C_AuctionHouse.QueryOwnedAuctions), remembered per character.
----------------------------------------------------------------------
F.SOLD_TTL = 3600
function F.SnapOwned()
    local A = C_AuctionHouse
    if not (A and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo) then return false end
    local ok, n = pcall(A.GetNumOwnedAuctions)
    if not ok or type(n) ~= "number" or isSecret(n) then return false end
    local owned = db().owned
    local sold, list = 0, {}
    for i = 1, n do
        local okA, a = pcall(A.GetOwnedAuctionInfo, i)
        if okA and type(a) == "table" and type(a.itemKey) == "table" then
            local id, b, q = a.itemKey.itemID, tonumber(a.buyoutAmount) or 0, tonumber(a.quantity) or 1
            if not isSecret(id) and not isSecret(b) and not isSecret(q) then
                if a.status == 1 then sold = sold + math.floor(b * q * (1 - F.CUT))   -- sold: the money comes by mail
                elseif #F.RecsOf(id) > 0 then                -- decision 963: any suffix of it is a flip of mine
                    local nm = type(a.itemLink) == "string" and not isSecret(a.itemLink) and F.LinkName(a.itemLink) or nil
                    list[#list + 1] = { id = id, q = q, p = b * q, n = nm,   -- decision 789: the name, for the blacklist
                                        l = (not isSecret(a.timeLeftSeconds)) and tonumber(a.timeLeftSeconds) or nil }   -- fix 806
                end
            end
        end
    end
    F.Char().ahSnap = { t = stamp(), sold = sold, list = list }
    F.HeldReset()
    pcall(F.SyncPosts, list)                                -- fix 806: the 24 h report's AH curve follows the AH
    if F.PaintReport then pcall(F.PaintReport) end
    return true
end
function F.QueryOwned()
    local A = C_AuctionHouse
    if not (A and A.QueryOwnedAuctions) then return false end
    if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return false end
    local P = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
    return (pcall(A.QueryOwnedAuctions, { { sortOrder = P, reverseSort = false } }))
end
function F.SnapMail()
    if not (GetInboxNumItems and GetInboxHeaderInfo) then return false end
    local ok, n = pcall(GetInboxNumItems)
    if not ok or type(n) ~= "number" then return false end
    local gold = 0
    for i = 1, n do
        local okH, _, _, _, _, money_ = pcall(GetInboxHeaderInfo, i)
        if okH and type(money_) == "number" and not isSecret(money_) then gold = gold + money_ end
    end
    F.Char().mailSnap = { t = stamp(), gold = gold }
    return true
end
function F.Worth()
    local c = F.Char()
    local w = { gold = 0, mail = 0, sold = 0, ahN = 0, ahVendor = 0, ahList = 0, bagN = 0, bagVendor = 0, bagMin = 0 }
    if GetMoney then
        local ok, m = pcall(GetMoney)
        if ok and type(m) == "number" and not isSecret(m) then w.gold = m end
    end
    local ms, as = c.mailSnap, c.ahSnap
    w.mail, w.mailAt = ms and ms.gold or 0, ms and ms.t
    if as then
        w.ahAt = as.t
        if (not ms or as.t > ms.t) and stamp() - as.t < F.SOLD_TTL then w.sold = as.sold or 0 end
        for _, a in ipairs(as.list or {}) do
            w.ahN = w.ahN + (a.q or 1)
            w.ahVendor = w.ahVendor + (vendorOf(a.id) or 0) * (a.q or 1)
            w.ahList = w.ahList + (a.p or 0)
        end
    end
    local C = C_Container
    if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
        local owned = db().owned
        for bag = 0, (OMQ.LastBag and OMQ.LastBag()) or 4 do
            for slot = 1, C.GetContainerNumSlots(bag) or 0 do
                local it = C.GetContainerItemInfo(bag, slot)
                local id = it and it.itemID
                local x = id and not isSecret(id) and F.Rec(id, it.hyperlink)   -- decision 963: exactly this suffix
                if x then
                    local q = tonumber(it.stackCount) or 1
                    local v = (vendorOf(id) or 0) * q
                    w.bagN = w.bagN + q
                    w.bagVendor = w.bagVendor + v
                    if F.Owns(id, it.hyperlink) then
                        local paid = F.Paid(id, it.hyperlink) or 0
                        w.bagMin = w.bagMin + math.ceil(paid * F.REPOST_GAIN) * q
                    else
                        w.bagMin = w.bagMin + v                          -- a done flip goes to the vendor
                    end
                end
            end
        end
    end
    w.arriving = w.mail + w.sold
    w.vendor = w.gold + w.arriving + w.ahVendor + w.bagVendor
    w.ah = w.gold + w.arriving + w.ahList + w.bagMin
    return w
end
local function clock(t)
    if not t then return "never" end
    local h, m = F.BerlinClock(t)
    return string.format("%02d:%02d", h or 0, m or 0)
end
function F.WorthTip(kind)
    if kind == "auctions" then                              -- decision 814
        local w = F.Worth()
        return { "My flip auctions", string.format("%d on the AH (seen at the last visit), listed for %s", w.ahN or 0, money(w.ahList or 0)) }
    elseif kind == "today" then
        local g = F.ProfitToday()
        local r = F.TodayParts()
        local function sg(c) return (c < 0 and "-" or "") .. money(math.abs(c)) end
        local out = { "Profit today (since midnight)",
            string.format("|cff4dff66Sales: %s (%d sold)|r", money(r.sales), r.ns - r.no),
            string.format("|cffff5050Cost of the sold flips: -%s|r", money(r.cost)),
            string.format("|cffff5050Deposits for relist: -%s (%d back)|r", money(r.dep), r.nu) }
        if r.no > 0 then out[#out + 1] = string.format("Profit of %d sales from before 1.15.0: %s", r.no, sg(r.old)) end
        out[#out + 1] = string.format("= Profit: %s", sg(g))
        return out
    end
    if kind == "saletime" then                              -- decision 813
        local out = { "Average time to sale" }
        for _, g in ipairs(F.SaleTimes()) do
            out[#out + 1] = string.format("%d h auctions: %s on average (%d sold)", g.h, F.Minutes(g.avg), g.n)
        end
        if #out == 1 then out[#out + 1] = "no sale with a known post time yet" end
        out[#out + 1] = "From the post to the sale mail; counts the flips posted since 1.15.0."
        return out
    end
    if kind == "margin" then                                -- decision 792
        local t = F.Totals()
        local sale, after, sp, sc = F.Margin(t)
        return { "Average margin",
                 string.format("Per sale: %s - the sold flips made %s profit after the cut on %s paid", pct(sale), signed(sp), money(sc)),
                 string.format("After losses: %s - profit %s on %s paid (also the vendor / disenchant losses and the lost deposits)", pct(after), signed(t.profit), money(t.cost)),
                 "Weighted by the price paid: a dear item counts more than a cheap one." }
    end
    local w = F.Worth()
    local out = { (kind == "ah" and "Current worth by AH: " or "Current worth by vendor: ") .. money(kind == "ah" and w.ah or w.vendor),   -- 814: the tile shows it
                  "Gold in the bags: " .. money(w.gold),
                  string.format("Arriving: %s (mailbox %s, seen %s; sold on the AH %s)", money(w.arriving), money(w.mail), clock(w.mailAt), money(w.sold)) }
    if kind == "ah" then
        out[#out + 1] = string.format("Flips on the AH (%d): %s listed (seen %s)", w.ahN, money(w.ahList), clock(w.ahAt))
        out[#out + 1] = string.format("Flips in the bags (%d): %s at buy-in +%d%%", w.bagN, money(w.bagMin), math.floor((F.REPOST_GAIN - 1) * 100 + 0.5))
    else
        out[#out + 1] = string.format("Flips on the AH (%d): %s at the vendor (seen %s)", w.ahN, money(w.ahVendor), clock(w.ahAt))
        out[#out + 1] = string.format("Flips in the bags (%d): %s at the vendor", w.bagN, money(w.bagVendor))
    end
    return out
end
local wev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_AUCTION_CREATED", "MAIL_INBOX_UPDATE" }) do
    pcall(wev.RegisterEvent, wev, e)
end
wev:SetScript("OnEvent", function(_, event)
    local ok, err = pcall(function()
        if event == "OWNED_AUCTIONS_UPDATED" then F.SnapOwned(); F.PaintStats()
        elseif event == "MAIL_INBOX_UPDATE" then F.SnapMail()
        elseif C_Timer and C_Timer.After then C_Timer.After(event == "AUCTION_HOUSE_SHOW" and 2 or 1, function() F.QueryOwned() end)
        else F.QueryOwned() end
    end)
    if not ok and OMQ.Error then OMQ:Error("flip worth", err) end
end)

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
                     "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
                     "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
                     "ITEM_SEARCH_RESULTS_UPDATED", "GET_ITEM_INFO_RECEIVED", "ITEM_KEY_ITEM_INFO_RECEIVED", "BAG_UPDATE_DELAYED",
                     "PLAYER_LOGIN" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local considerAt = nil
ev:SetScript("OnEvent", function(_, event, a1)
    local ok, err = pcall(function()
        if event == "PLAYER_LOGIN" then F.ApplyCfg(); F.MigrateHours(); F.MigrateNotListed(); F.FixRebought(); F.SplitOwned(); F.ClearAutoBlack(); F.RegisterAlert(); return       -- fix 759: the options
        elseif event == "BAG_UPDATE_DELAYED" then F.CheckGone(); return   -- decision 745
        elseif event == "AUCTION_HOUSE_CLOSED" then
            F.loop, F.loopAt = nil, nil                    -- decision 794
            if run then F.Finish("the auction house closed") end
            if frame then frame:Hide() end
            for k in pairs(lines) do lines[k] = nil end
            for k in pairs(rows) do rows[k] = nil end
            for k in pairs(seen) do seen[k] = nil end      -- fix 854
            for i = #list, 1, -1 do list[i] = nil end
            F.bought = { n = 0, spent = 0, worth = 0 }
        elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
            if event == "GET_ITEM_INFO_RECEIVED" and OMQDB and OMQDB.flip and OMQDB.flip.lootWait then F.CleanLoot() end   -- fix 756
            if run and (run.waiting or 0) > 0 and not considerAt then considerAt = now() + F.REBUILD_GAP end
        elseif not run then return
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then F.OnBrowse()
        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then F.OnItem(a1)
        elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" or event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
            if run.q and run.state == "waiting" then run.q.dropped = true end
        elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED" then
            if run.q and run.state == "waiting" then run.q.resp = true end
        elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then F.Step() end
    end)
    if not ok then OMQ:Error("item flips", err); run = nil end
end)
-- a slow tick: the pace of the searches, the items that finished loading
local acc = 0
ev:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 0.25 then return end
    acc = 0
    if considerAt and now() >= considerAt then
        considerAt = nil
        pcall(consider)
    end
    if run then
        local ok, err = pcall(F.Step)
        if not ok then OMQ:Error("item flips", err); run = nil end
    elseif F.loop then
        local ok, err = pcall(F.LoopTick)                  -- decision 794
        if not ok then OMQ:Error("item flips", err); F.loop = nil end
    end
    if frame and frame:IsShown() then pcall(F.Paint) end   -- "ready" runs out after a few seconds
end)
