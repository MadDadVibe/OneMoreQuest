-- One More Quest: warlock summons from the world map (decision 974)
--   A "Port" button on the world map (left of the rare and quest giver buttons, default off; also in the options,
--   Guidance, and /omq port [on|off]) switches the summon service on. While on, every warlock who offers summons
--   gets a small purple dot on the map where he stands; warlocks at one place share a dot. Hover: the place, every
--   warlock there with his price and whether he is open or busy (riders in line). Left click: OMQ asks the cheapest
--   open warlock of the dot for a summon; no answer within 20 s or a no: the next one (3 at most). The invite of
--   the asked warlock is accepted at once (only his). The summon itself is accepted in the game's own box.
--   While the warlock casts the summon (his stage message, or the game's summon box) a card says "Summon ongoing -
--   please wait". After the summon the warlock opens the trade; a small panel next to the trade window shows the
--   agreed gold until the trade is over. Putting gold into a trade is forbidden for addons on Forever, so the gold is
--   typed in by hand and the trade accepted with a click.
--   Channels cross servers, whispers do not: a warlock is asked once by whisper before his dot shows, and one whose
--   whisper bounces ("No player named ...") stays off the map for 30 minutes (the bounce line is hidden).
--
--   The warlocks run the Wuber addon (https://github.com/WuberAddon/wuber, by Anita Lift, GPL-3.0-only). OMQ speaks
--   its open network protocol as a rider: addon messages with the prefix WUBER, "kind~1~field~field...", on the
--   hidden channels of the faction (WuberRide<H|A> and WuberLift<H|A>) and by whisper. D = a warlock's beacon
--   (1 place, 2 map, 3 x*1000, 4 y*1000, 5 price in copper, 7 open/busy/paused, 10 faction, 13 riders in line),
--   X = he closed, Q = a rider asks the warlocks to beacon, R = a request (ride id, place, price, tier, rides,
--   version), A = accepted (id, price, seconds to the invite), N = no (id, reason), P = place in line, S = how the
--   ride goes (id, stage), C = the rider cancels. No Wuber code, name, art or texture is in OMQ; only the protocol.
--   With the Wuber addon loaded as well, its client answers the warlock's accept of an OMQ request with a cancel,
--   so OMQ books nothing then and says so (the dots still show). The same holds for Wuber's fork Wyft
--   (https://github.com/tidewarden/Wyft, GPL-3.0): same protocol and prefix, its own walk Wyft<word><H|A> beside Wuber's,
--   so OMQ listens and asks on both walks (P.Channels) and refuses to book while Wyft is loaded too.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local P = {}
OMQ.Port = P

P.PREFIX = "WUBER"
P.PROTO = 1
P.WIRE_VERSION = "2.9.14"     -- the Wuber version OMQ names on the wire (older ones are treated as old clients)
-- the names of the faction's channel walk (Wuber Net.Channels CHK.WORDS); OMQ starts on the first P.BASE and, while no
-- warlock speaks there, takes one more every P.WIDEN_WAIT s, up to P.BASE + P.EXTRA_MAX names (since Wuber 2.9.17 a warlock
-- whom the game turns away from a full name goes on to the next one)
P.WORDS = { "Ride", "Lift", "Road", "Trip", "Fare", "Route", "Wheel", "Lane", "Mile", "Path", "Hop", "Way" }
P.BASE = 2
P.EXTRA_MAX = 3
P.WIDEN_WAIT = 30
P.WYFT_MAX = 3                -- names of the Wyft fork's walk (WyftRide, WyftLift, WyftRoad) at most
-- Wuber 2.9.x finds warlocks by whisper: a channel question with a request id (field 8) is answered by a few warlocks with a
-- whispered beacon and the names of other warlocks (K); those are whispered one by one, and so is every warlock heard before
P.COLD_AGAIN = 6              -- s: the second try of a channel question that nothing answered
P.COLD_EVERY = 120            -- s between channel questions while no warlock is listed
P.TELL_AGE = 10               -- a name passed on as seen this many minutes ago or longer is not asked
P.TELL_GAP = 60               -- s: one name is whispered once in this time
P.KNOWN_MAX = 40              -- warlocks kept over a reload and a logout (OMQDB.port.known)
P.KNOWN_DAYS = 1              -- ... and whispered at the start when heard in this many days
P.MIN_PRICE = 5000            -- 50s: the lowest fare of the network
P.TTL = 660                   -- a warlock heard on the channel stays this long after his last beacon (Wuber 2.9.17+:
                              -- a "still here" every 300-540 s, rows live 660 s, Net.ChannelScale K.TTL)
P.TTL_WHISPER = 660           -- ... heard by whisper
P.RESEND = 8                  -- the request once more after this long without an answer
P.STEP = 20                   -- no answer this long: the next warlock
P.BOOK_MAX = 3                -- warlocks asked one after another
P.WAIT_INVITE = 180           -- accepted, but no invite this long: given up
P.WAIT_SUMMON = 600           -- in his group, but no summon this long: given up
P.PAY_WAIT = 300              -- summoned, but no trade with the warlock this long: the port ends quietly
P.REACH_WAIT = 4              -- a whisper to a warlock that did not bounce this long: he can be reached
P.BOUNCE_KEEP = 1800          -- a warlock my whispers never reach (another server type) stays off the map this long at most
-- as in Wuber (NETK.REACH_AGAIN): a bounced warlock is asked again on his next word after 45 s, after a second bounce 5 min,
-- from the third on 30 min (he may only have been offline); a whisper that gets there starts the count again
P.BOUNCE_AGAIN = { 45, 300, 1800 }
P.PROBE_EVERY = 1             -- at most one reach question per this many seconds
P.JOIN_WAIT = 60              -- at login the game's own channels (General, Trade) come first, at most this long
P.SIZE = 14                   -- a dot on the map
P.COLOR = { 0.66, 0.33, 0.97 }
P.GROUP = 1.5                 -- map %: warlocks this close share one dot
P.LEVEL = 1900
P.PIN_TYPE = "PIN_FRAME_LEVEL_QUEST_OFFER"
P.ICON = "Interface\\Icons\\Spell_Shadow_Twilight"   -- Ritual of Summoning
P.LOG = 40
P.KEY = "port"

local isSecret = function(v) return issecretvalue and issecretvalue(v) end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function str(v) return type(v) == "string" and not isSecret(v) and v or nil end
local function now() return GetTime and GetTime() or 0 end

local drivers = {}            -- [key] = { key, name, addr, dest, map, x, y, price, state, queue, at, whisper }
local ride = nil              -- the port under way
local ours = {}               -- [channel name] = true: joined by OMQ (left again when switched off)
local extra = 0              -- names of the walk taken past the first P.BASE
local widenAt                -- when the last name was taken (nil: not on the channels)
local chanHeardAt            -- when a warlock's D last came on a channel
local logLines = {}
local loginAt = nil
local layer, button, pins = nil, nil, {}
local list, lastMap, lastScale, lastW, lastH = {}, nil, nil, nil, nil
local ticker = nil
local payFrame = nil
local listFrame, listRows, listSig = nil, {}, nil   -- the list of all summons (right click on the button)
local trading = nil           -- { name, key, money } while a trade window is open
local reach = {}              -- [key] = { ok = true } | { asked = t } | { no = t }: can my whispers reach him
local bounces = {}            -- [key] = bounces in a row (P.BOUNCE_AGAIN)
local probes = {}             -- keys waiting for their reach question
local tells = {}              -- { key, addr }: names passed on or known, waiting for their whispered question
local toldAt = {}             -- [key] = when that question went
local cold                    -- the channel question: { id, at, tries }
local whisperDAt              -- when a beacon last came by whisper
local whispered = {}          -- [key] = when OMQ last whispered him (his "No player named" line is hidden)

function P.Log(text)
    logLines[#logLines + 1] = string.format("%.0f %s", now(), tostring(text))
    if #logLines > P.LOG then table.remove(logLines, 1) end
end

----------------------------------------------------------------------
-- Settings
----------------------------------------------------------------------
local function gdb() return OMQ.db and OMQ.db.guide or {} end
function P.Enabled() return gdb().port == true end
function P.SetEnabled(on)
    if OMQ.db and OMQ.db.guide then OMQ.db.guide.port = on and true or false end
    if on then P.Start() else P.Stop() end
    P.Update()
    P.Refresh()
end
function P.Toggle() P.SetEnabled(not P.Enabled()) end

-- the Wuber addon or its fork Wyft is loaded too (returns its name): its client would cancel our rides
function P.WuberLoaded()
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    for _, name in ipairs({ "Wuber", "Wyft" }) do
        local ok, a = pcall(f, name)
        if ok and a == true then return name end
    end
    return false
end

----------------------------------------------------------------------
-- The wire
----------------------------------------------------------------------
-- one line of plain text without "|", "~" and line breaks, at most max bytes (never cuts a UTF-8 letter)
function P.Clean(text, max)
    text = tostring(text or ""):gsub("|", ""):gsub("[\r\n\t~]+", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    max = max or 60
    if #text > max then
        local cut = max
        while cut > 0 do
            local b = text:byte(cut + 1)
            if not b or b < 128 or b >= 192 then break end
            cut = cut - 1
        end
        text = text:sub(1, cut)
    end
    return text
end

function P.Encode(kind, ...)
    local parts = { kind, tostring(P.PROTO) }
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "number" then v = string.format("%d", math.max(0, math.floor(v + 0.5)))
        elseif v == nil then v = ""
        else v = P.Clean(v, 60) end
        parts[#parts + 1] = v
    end
    return table.concat(parts, "~"):sub(1, 255)
end

-- kind, fields (empty ones kept) or nil
function P.Decode(text)
    text = str(text)
    if not text or #text > 255 then return nil end
    local p = {}
    for field in (text .. "~"):gmatch("(.-)~") do p[#p + 1] = field end
    local kind, proto = p[1], tonumber(p[2] or "")
    if not (kind and kind:match("^%u%u?$") and proto and proto <= P.PROTO) then return nil end
    local f = {}
    for i = 3, #p do f[#f + 1] = p[i] end
    return kind, f
end

-- one spelling per player: "Ana Smith", "Ana-Smith" and "Ana Smith-Realm" are all "ana smith"
function P.Key(name)
    name = str(name)
    if not name or name == "" then return nil end
    local person = name:match("^(%S+ %S+)%-.+$")
    if person then name = person
    elseif not name:find(" ", 1, true) then
        local a, b = name:match("^([^%-]+)%-([^%-]+)%-.+$")       -- "Ana-Smith-Realm"
        if a then name = a .. " " .. b
        else
            local first, last = name:match("^([^%-]+)%-([^%-]+)$")
            if first then
                -- "Ana-Realm" (one-part name with realm) or "Ana-Smith" (two-part name without realm)
                if last:find("%d") or last:lower():find("^camwow") then name = first else name = first .. " " .. last end
            end
        end
    end
    local k = name:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return k ~= "" and k or nil
end

-- "Ana Smith-Realm" -> "Ana Smith"
function P.Short(name)
    name = str(name) or "?"
    return name:match("^(%S+ %S+)%-.+$") or name:match("^([^%-]+)%-%S*%d") or name
end

function P.Faction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Horde" then return "H" end
    if f == "Alliance" then return "A" end
    return "X"
end
-- Wuber's walk first (by place), then the names of the Wyft fork (https://github.com/tidewarden/Wyft): Wyft speaks the
-- same protocol (prefix WUBER) on its own walk Wyft<word><H|A> and copies its beacons onto Wuber's; a Wyft warlock whose
-- Wuber join failed is only heard on Wyft's names. Wyft takes at most P.WYFT_MAX names (few users, fewer full names).
function P.Channels()
    local out = {}
    local n = math.min(#P.WORDS, P.BASE + extra)
    for i = 1, n do out[i] = "Wuber" .. P.WORDS[i] .. P.Faction() end
    for i = 1, math.min(n, P.WYFT_MAX) do out[#out + 1] = "Wyft" .. P.WORDS[i] .. P.Faction() end
    return out
end
local function channelId(name)
    if not GetChannelName then return 0 end
    local ok, id = pcall(GetChannelName, name)
    return (ok and num(id)) and id or 0
end

local function send(kind, chan, target, ...)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local text = P.Encode(kind, ...)
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, P.PREFIX, text, chan, target)
    P.Log("out " .. chan .. " " .. tostring(target) .. " " .. text)
    return ok and res ~= false
end
function P.Whisper(addr, kind, ...)
    local key = P.Key(addr)
    if key then whispered[key] = now() end
    return send(kind, "WHISPER", addr, ...)
end

----------------------------------------------------------------------
-- The channels
----------------------------------------------------------------------
-- the game's own channels are in (General, Trade keep /1 /2), or a minute since login
local function channelsReady()
    if loginAt and now() - loginAt >= P.JOIN_WAIT then return true end
    if not GetChannelList then return true end
    local ok, first = pcall(GetChannelList)
    return ok and first ~= nil
end

local function hideInChat(name)
    if not ChatFrame_RemoveChannel then return end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf then pcall(ChatFrame_RemoveChannel, cf, name) end
    end
end

function P.Join()
    if not P.Enabled() then return 0 end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, P.PREFIX) end
    local n = 0
    for _, name in ipairs(P.Channels()) do
        if channelId(name) == 0 then
            local join = JoinTemporaryChannel or JoinChannelByName
            if join and pcall(join, name) then
                ours[name] = true
                n = n + 1
                hideInChat(name)
            end
        end
    end
    P.Log("joined " .. n)
    return n
end

-- asks every warlock on the channels to send his beacon now
local COLD_DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function coldId()
    local t = {}
    for i = 1, 4 do local k = math.random(1, #COLD_DIGITS); t[i] = COLD_DIGITS:sub(k, k) end
    return table.concat(t)
end
-- the question on one channel (the id says Wuber 2.9.x: a few warlocks answer by whisper)
local function askOn(name, id)
    local cid = channelId(name)
    return cid > 0 and send("Q", "CHANNEL", cid, "", "", "", "", "", "", P.WIRE_VERSION, id) or false
end
function P.Ask(again)
    local t = now()
    if not (again and cold) then cold = { id = coldId(), at = t, tries = 0 } end
    cold.tries, cold.at = cold.tries + 1, t
    local id = cold.tries > 1 and (cold.id .. "2") or cold.id
    local n = 0
    for _, name in ipairs(P.Channels()) do
        if askOn(name, id) then n = n + 1 end
    end
    return n
end
function P.Cold() return cold end
-- the next channel question: once more after P.COLD_AGAIN s when no beacon came by whisper, then every P.COLD_EVERY s while
-- no warlock is listed
function P.ColdTick()
    if not (cold and P.Enabled()) then return false end
    local t = now()
    local answered = whisperDAt and whisperDAt >= cold.at
    if cold.tries == 1 and not answered and t - cold.at >= P.COLD_AGAIN then return P.Ask(true) > 0 end
    if t - cold.at >= P.COLD_EVERY and #P.Drivers() == 0 then return P.Ask() > 0 end
    return false
end

local function tick() P.Tick() end
local function startTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(1, tick)
end

function P.Start()
    startTicker()
    if not channelsReady() then
        P.pendingJoin = true
        return false
    end
    P.pendingJoin = nil
    P.Join()
    widenAt = now()
    if C_Timer and C_Timer.After then C_Timer.After(3, function() if P.Enabled() then P.Ask() end end) end
    P.TellKnown()
    return true
end

function P.Stop()
    P.pendingJoin = nil
    for name in pairs(ours) do
        if LeaveChannelByName then pcall(LeaveChannelByName, name) end
    end
    ours = {}
    drivers = {}
    extra, widenAt, chanHeardAt = 0, nil, nil
    tells, cold = {}, nil
    if not ride and ticker and ticker.Cancel then ticker:Cancel(); ticker = nil end
end

----------------------------------------------------------------------
-- What the warlocks say
----------------------------------------------------------------------
local STATES = { open = true, busy = true, paused = true }

function P.HeardBeacon(sender, f, chan)
    local key = P.Key(sender)
    if not key or key == P.Key(P.Me()) then return nil end
    local fac = f[10]
    if fac and fac ~= "" and fac ~= P.Faction() then return nil end
    local d = drivers[key] or {}
    d.key, d.addr, d.name = key, sender, P.Short(sender)
    d.dest = P.Clean(f[1] or "", 40)
    if d.dest == "" then d.dest = "?" end
    d.map = tonumber(f[2] or "")
    local x, y = tonumber(f[3] or ""), tonumber(f[4] or "")
    d.x = x and math.max(0, math.min(1000, x)) / 1000 or nil
    d.y = y and math.max(0, math.min(1000, y)) / 1000 or nil
    d.price = math.max(P.MIN_PRICE, tonumber(f[5] or "") or P.MIN_PRICE)
    d.state = STATES[f[7] or ""] and f[7] or "paused"
    d.queue = tonumber(f[13] or "")
    d.at = now()
    d.whisper = chan == "WHISPER"
    drivers[key] = d
    P.Reach(key, d, chan, f[32])
    if d.whisper then
        whisperDAt = d.at
        P.Remember(key, sender)
    end
    P.dirty = true
    return d
end

-- Channels cross servers, whispers do not: a warlock on another server is in the channel but every whisper to him
-- bounces ("No player named ..."). A beacon by whisper, or one that names my own server (field 32 "<letter><server id>"),
-- says he can be reached; any other is asked once by whisper (Q, he answers with his beacon) before his dot shows.
function P.ServerId()
    if not UnitGUID then return nil end
    local ok, g = pcall(UnitGUID, "player")
    g = ok and str(g) or nil
    local id = g and g:match("^Player%-(%d+)%-%x+$")
    return id and tonumber(id) or nil
end
local function myServer(tag)
    local id = str(tag) and #tag <= 9 and tonumber(tag:match("^%u(%d+)$")) or nil
    return id ~= nil and id == P.ServerId()
end
function P.Reach(key, d, chan, tag)
    local r, t = reach[key], now()
    if chan == "WHISPER" or myServer(tag) then
        reach[key] = { ok = true }
        bounces[key] = nil
    elseif r and r.no and t - r.no >= P.BounceWait(key) then
        reach[key] = nil
        r = nil
    end
    r = reach[key]
    d.gone = (r and r.no) and true or nil
    if not r then
        reach[key] = { queued = t }
        probes[#probes + 1] = key
    end
end
-- how long a bounced warlock waits for his next question
function P.BounceWait(key)
    local n = math.max(1, math.min(bounces[key] or 1, #P.BOUNCE_AGAIN))
    return P.BOUNCE_AGAIN[n]
end
-- whether a warlock's dot may show: my whispers reach him
function P.Reachable(d)
    local r = d and reach[d.key]
    if not r or r.no then return false end
    if r.ok then return true end
    return r.asked ~= nil and now() - r.asked >= P.REACH_WAIT
end
-- one reach question a second, from the tick
function P.Probe()
    local t = now()
    if P.lastProbe and t - P.lastProbe < P.PROBE_EVERY then return false end
    while #probes > 0 do
        local key = table.remove(probes, 1)
        local d, r = drivers[key], reach[key]
        if d and r and r.queued then
            reach[key] = { asked = t }
            P.lastProbe = t
            P.Whisper(d.addr, "Q", "", "", "", "", "", "", P.WIRE_VERSION)
            P.dirty = true
            return true
        end
    end
    while #tells > 0 do
        local e = table.remove(tells, 1)
        local d = drivers[e.key]
        if not (d and d.whisper and t - d.at < 60) then
            toldAt[e.key], P.lastProbe = t, t
            P.Whisper(e.addr, "Q", "", "", "", "", "", "", P.WIRE_VERSION)
            return true
        end
    end
    return false
end

-- a warlock's name to whisper a question to (passed on by another warlock, or known from before)
function P.Tell(name)
    name = str(name)
    local key = name and P.Key(name)
    if not key or key == P.Key(P.Me()) then return false end
    local t, r, d = now(), reach[key], drivers[key]
    if r and r.no and t - r.no < P.BounceWait(key) then return false end
    if toldAt[key] and t - toldAt[key] < P.TELL_GAP then return false end
    if d and d.whisper and t - d.at < 60 then return false end
    for _, e in ipairs(tells) do if e.key == key then return false end end
    toldAt[key] = t
    tells[#tells + 1] = { key = key, addr = name }
    return true
end
function P.Tells() return tells end
-- K: names of other warlocks ("Name Surname", or "Name Surname:minutes" for one seen that long ago)
function P.HeardNames(f)
    local n = 0
    for i = 1, math.min(#f, 8) do
        local raw, base, mins = str(f[i]), nil, nil
        if raw then base, mins = raw:match("^(.-):(%d+)$") end
        if base then raw = base end
        if raw and not (mins and tonumber(mins) >= P.TELL_AGE) and P.Tell(raw) then n = n + 1 end
    end
    return n
end
-- the warlocks who answered by whisper, kept over a reload and a logout
local function knownDb()
    if not OMQ.db then return nil end
    OMQ.db.port = OMQ.db.port or {}
    OMQ.db.port.known = OMQ.db.port.known or {}
    return OMQ.db.port.known
end
local function clock() return (time and time()) or 0 end
function P.Remember(key, addr)
    local k = knownDb()
    if not (k and key and str(addr)) then return end
    k[key] = { addr = addr, at = clock() }
    local n, oldest, ok = 0, nil, nil
    for kk, e in pairs(k) do
        n = n + 1
        if not oldest or (e.at or 0) < oldest then oldest, ok = e.at or 0, kk end
    end
    if n > P.KNOWN_MAX and ok then k[ok] = nil end
end
function P.TellKnown()
    local k = knownDb()
    if not k then return 0 end
    local list, t = {}, clock()
    for key, e in pairs(k) do
        if type(e) == "table" and str(e.addr) and t - (e.at or 0) < P.KNOWN_DAYS * 86400 then list[#list + 1] = e end
    end
    table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
    local n = 0
    for _, e in ipairs(list) do if P.Tell(e.addr) then n = n + 1 end end
    return n
end
-- "No player named X": my whisper to X bounced
function P.Bounced(who)
    local key = who and P.Key(who)
    if not key then return nil end
    if not (drivers[key] or reach[key] or whispered[key]) then return nil end
    reach[key] = { no = now() }
    bounces[key] = (bounces[key] or 0) + 1
    if drivers[key] then drivers[key].gone = true; P.dirty = true end
    local known = OMQ.db and OMQ.db.port and OMQ.db.port.known
    if known then known[key] = nil end
    P.Log("bounced " .. key)
    return key
end
-- the bounce line in the chat: hidden for warlocks and anyone OMQ whispered in the last 10 s
function P.SystemFilter(_, _, text)
    local ok, hide = pcall(function()
        local who = P.NotFound(text)
        local key = who and P.Key(who)
        if not key then return false end
        return drivers[key] ~= nil or (whispered[key] ~= nil and now() - whispered[key] < 10)
    end)
    return (ok and hide) and true or false
end
function P.NotFound(text)
    if not (str(text) and ERR_CHAT_PLAYER_NOT_FOUND_S) then return nil end
    return text:match((ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("%%s", "(.-)"):gsub("'", "'?")))
end

function P.Me()
    if not UnitName then return nil end
    local n, s = UnitName("player")
    if str(n) and str(s) and s ~= "" then return n .. " " .. s end
    return n
end

-- the warlocks heard lately, cheapest first
function P.Drivers()
    local out, t = {}, now()
    for key, d in pairs(drivers) do
        if t - d.at > (d.whisper and P.TTL_WHISPER or P.TTL) then drivers[key] = nil
        elseif not d.gone and P.Reachable(d) then out[#out + 1] = d end
    end
    table.sort(out, function(a, b)
        if a.price ~= b.price then return a.price < b.price end
        return a.key < b.key
    end)
    return out
end

local function onAddon(prefix, text, chan, sender)
    if prefix ~= P.PREFIX then return end
    local kind, f = P.Decode(text)
    if not kind then return end
    if kind == "D" then
        if chan == "CHANNEL" or chan == "WHISPER" then
            if P.HeardBeacon(sender, f, chan) and chan == "CHANNEL" then chanHeardAt = now() end
        end
        return
    end
    local key = P.Key(sender)
    if kind == "X" then
        if key and drivers[key] then drivers[key] = nil; P.dirty = true end
        return
    end
    if chan ~= "WHISPER" then return end
    if kind == "K" then
        P.Log("names from " .. tostring(sender) .. ": " .. P.HeardNames(f) .. " new")
        return
    end
    P.Log("in " .. tostring(sender) .. " " .. tostring(text))
    if not (ride and key == ride.key and f[1] == ride.id) then return end
    if kind == "A" then P.Accepted(f)
    elseif kind == "N" then P.Declined(f[2])
    elseif kind == "P" then ride.queue = tonumber(f[2] or ""); ride.heardAt = now()
    elseif kind == "S" then P.Stage(f[2]) end
end

----------------------------------------------------------------------
-- The map
----------------------------------------------------------------------
local mapInst = {}
local function instOf(map)
    local v = mapInst[map]
    if v ~= nil then return v or nil end
    v = false
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok, inst = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0.5, 0.5))
        if ok and num(inst) then v = inst end
    end
    mapInst[map] = v
    return v or nil
end

-- a warlock's place (his map, x, y 0..1) on the shown map, nil when it is not on it
function P.MapXY(d, shown)
    if not (d.map and d.x and d.y and shown) then return nil end
    if d.map == shown then return d.x, d.y end
    if not (C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    local ok, inst, w = pcall(C_Map.GetWorldPosFromMapPos, d.map, CreateVector2D(d.x, d.y))
    if not (ok and num(inst) and w) then return nil end
    local si = instOf(shown)
    if si and si ~= inst then return nil end
    local ok2, _, v = pcall(C_Map.GetMapPosFromWorldPos, inst, w, shown)
    if not (ok2 and v) then return nil end
    local x, y
    if v.GetXY then x, y = v:GetXY() else x, y = v.x, v.y end
    if not (num(x) and num(y)) or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

-- the dots of a map: { key, x, y, dest, drivers = { open first, cheapest first } }
function P.Collect(map)
    local out = {}
    if not (P.Enabled() and num(map)) then return out end
    local g = P.GROUP / 100
    for _, d in ipairs(P.Drivers()) do
        if d.state ~= "paused" then
            local x, y = P.MapXY(d, map)
            if x then
                local m
                for _, o in ipairs(out) do
                    if o.dest == d.dest and math.abs(o.x - x) <= g and math.abs(o.y - y) <= g then m = o; break end
                end
                if not m then
                    m = { key = string.format("%s:%d:%d", d.dest, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)),
                          x = x, y = y, dest = d.dest, drivers = {} }
                    out[#out + 1] = m
                end
                m.drivers[#m.drivers + 1] = d
            end
        end
    end
    for _, m in ipairs(out) do
        table.sort(m.drivers, function(a, b)
            if (a.state == "open") ~= (b.state == "open") then return a.state == "open" end
            if a.price ~= b.price then return a.price < b.price end
            return a.key < b.key
        end)
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

function P.Money(c)
    c = math.floor((tonumber(c) or 0) + 0.5)
    local g, s, k = math.floor(c / 10000), math.floor(c % 10000 / 100), c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if s > 0 then t[#t + 1] = s .. "s" end
    if k > 0 or #t == 0 then t[#t + 1] = k .. "c" end
    return table.concat(t, " ")
end
local function coins(c)
    if GetCoinTextureString then
        local ok, s = pcall(GetCoinTextureString, c)
        if ok and str(s) then return s end
    end
    return P.Money(c)
end

local STATE_TEXT = { open = "open", busy = "busy" }
function P.DriverLine(d)
    local s = STATE_TEXT[d.state] or d.state
    if d.queue and d.queue > 0 then s = s .. ", " .. d.queue .. " waiting" end
    return string.format("%s  %s  (%s)", d.name, P.Money(d.price), s)
end

function P.Tooltip(pin, owner)
    local m = pin and pin.m
    if not (m and GameTooltip) then return end
    -- (OnEnter hands its motion flag as the second argument: only a frame is an owner)
    if type(owner) ~= "table" then owner = pin end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText("Summon to " .. m.dest, P.COLOR[1], P.COLOR[2], P.COLOR[3])
    for _, d in ipairs(m.drivers) do
        local open = d.state == "open"
        GameTooltip:AddLine(P.DriverLine(d), open and 1 or 0.7, open and 1 or 0.7, open and 1 or 0.7)
    end
    if P.WuberLoaded() then
        GameTooltip:AddLine("The " .. P.WuberLoaded() .. " addon is on: turn it off to book with OMQ.", 1, 0.3, 0.3, true)
    elseif ride then
        GameTooltip:AddLine("A port is under way: " .. P.StatusText(), 0.8, 0.8, 0.8, true)
    else
        GameTooltip:AddLine("Left click: ask the cheapest open warlock for a summon", 0.5, 0.5, 0.5, true)
    end
    GameTooltip:Show()
end
local function leave() if GameTooltip then GameTooltip:Hide() end end

local function mapFrame() return _G.WorldMapFrame end

local function newPin()
    local b = CreateFrame("Button", nil, layer)
    b:SetSize(P.SIZE, P.SIZE)
    b:RegisterForClicks("LeftButtonUp")
    b.ring = b:CreateTexture(nil, "OVERLAY")
    b.ring:SetAllPoints()
    b.ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    b.ring:SetVertexColor(0.1, 0.02, 0.18, 0.95)
    b.icon = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    b.icon:SetVertexColor(P.COLOR[1], P.COLOR[2], P.COLOR[3], 1)
    b:SetScript("OnClick", function(self) P.Book(self.m); leave() end)
    b:SetScript("OnEnter", P.Tooltip)
    b:SetScript("OnLeave", leave)
    return b
end

function P.PinLevel(wm)
    local lvl
    local mgr = wm and wm.GetPinFrameLevelsManager and wm:GetPinFrameLevelsManager()
    if mgr and mgr.GetValidFrameLevel then
        local ok, v = pcall(mgr.GetValidFrameLevel, mgr, P.PIN_TYPE)
        if ok and num(v) then lvl = v + 20 end
    end
    return math.min(lvl or 3010, 9000)
end

function P.Place()
    local wm = mapFrame()
    if not (layer and wm) then return 0 end
    local canvas = wm.GetCanvas and wm:GetCanvas()
    local cs = wm.GetCanvasScale and wm:GetCanvasScale()
    local w, h = canvas and canvas:GetWidth(), canvas and canvas:GetHeight()
    local shown = 0
    layer:SetFrameLevel(P.PinLevel(wm))
    if canvas and num(w) and num(h) and w > 0 and h > 0 then
        local scale = 1 / ((num(cs) and cs > 0) and cs or 1)
        for _, m in ipairs(list) do
            shown = shown + 1
            local pin = pins[shown] or newPin()
            pins[shown] = pin
            pin.m = m
            pin:SetFrameLevel((layer:GetFrameLevel() or 1) + 1)
            pin:SetScale(scale)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", w * m.x / scale, -h * m.y / scale)
            pin:Show()
        end
    end
    for i = shown + 1, #pins do pins[i]:Hide(); pins[i].m = nil end
    lastScale, lastW, lastH = cs, w, h
    return shown
end

function P.Refresh()
    if not layer then return end
    local wm = mapFrame()
    lastMap = wm and wm.GetMapID and wm:GetMapID()
    list = P.Collect(lastMap)
    P.dirty = false
    P.Place()
end

function P.Update()
    if not button then return end
    if listFrame and not P.Enabled() then listFrame:Hide() end
    local on = P.Enabled()
    if button.icon.SetDesaturated then button.icon:SetDesaturated(not on) end
    button.icon:SetAlpha(on and 1 or 0.6)
end

local function onUpdate()
    local wm = mapFrame()
    if not (wm and wm.IsShown and wm:IsShown()) then return end
    local canvas = wm.GetCanvas and wm:GetCanvas()
    local map, cs = wm.GetMapID and wm:GetMapID(), wm.GetCanvasScale and wm:GetCanvasScale()
    local w, h = canvas and canvas:GetWidth(), canvas and canvas:GetHeight()
    if map ~= lastMap or P.dirty then P.Refresh()
    elseif cs ~= lastScale or w ~= lastW or h ~= lastH then P.Place() end
end

local function buttonTip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Warlock summons: " .. (P.Enabled() and "on" or "off"), P.COLOR[1], P.COLOR[2], P.COLOR[3])
    GameTooltip:AddLine("Purple dots: warlocks who summon you to their place. Hover shows the price, a click asks for a summon.", 1, 1, 1, true)
    if P.Enabled() then
        local n = #P.Drivers()
        GameTooltip:AddLine(n == 1 and "1 warlock heard" or (n .. " warlocks heard"), 0.8, 0.8, 0.8)
    end
    if P.WuberLoaded() then GameTooltip:AddLine("The " .. P.WuberLoaded() .. " addon is on: turn it off to book with OMQ.", 1, 0.3, 0.3, true) end
    GameTooltip:AddLine("Left click: on / off" .. (P.Enabled() and ".  Right click: list of all summons" or ""), 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

-- every place + price heard (all maps): { key, dest, price, drivers = { open first } }, by place, then cheapest
function P.Tuples()
    local out, by = {}, {}
    if not P.Enabled() then return out end
    for _, d in ipairs(P.Drivers()) do
        if d.state ~= "paused" then
            local k = d.dest .. "|" .. d.price
            local m = by[k]
            if not m then
                m = { key = k, dest = d.dest, price = d.price, drivers = {} }
                by[k] = m
                out[#out + 1] = m
            end
            m.drivers[#m.drivers + 1] = d
        end
    end
    for _, m in ipairs(out) do
        table.sort(m.drivers, function(a, b)
            if (a.state == "open") ~= (b.state == "open") then return a.state == "open" end
            return a.key < b.key
        end)
    end
    table.sort(out, function(a, b)
        if a.dest ~= b.dest then return a.dest < b.dest end
        return a.price < b.price
    end)
    return out
end

-- the list next to the button (right click): one row per place + price, a click books like a dot
P.ROW_H = 18
P.LIST_W = 190
function P.ListFrame() return listFrame end
function P.ListRows() return listRows end
local function newRow(i)
    local r = CreateFrame("Button", nil, listFrame)
    r:SetSize(P.LIST_W - 12, P.ROW_H)
    r:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 6, -24 - (i - 1) * P.ROW_H)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp") end
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(P.COLOR[1], P.COLOR[2], P.COLOR[3], 0.25)
    r.place = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.place:SetPoint("LEFT", 4, 0)
    r.price = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.price:SetPoint("RIGHT", -4, 0)
    r:SetScript("OnClick", function(self) if self.m then P.Book(self.m) end; leave() end)
    r:SetScript("OnEnter", function(self) if self.m then P.Tooltip({ m = self.m, GetCenter = function() end }, self) end end)
    r:SetScript("OnLeave", leave)
    return r
end
function P.FillList()
    if not (listFrame and listFrame:IsShown()) then return 0 end
    local t = P.Tuples()
    local parts = {}
    for _, m in ipairs(t) do
        local n = 0
        for _, d in ipairs(m.drivers) do if d.state == "open" then n = n + 1 end end
        parts[#parts + 1] = m.key .. ":" .. #m.drivers .. ":" .. n
    end
    local sig = table.concat(parts, ",")
    if sig == listSig then return #t end
    listSig = sig
    for i, m in ipairs(t) do
        local r = listRows[i] or newRow(i)
        listRows[i] = r
        r.m = m
        local open = false
        for _, d in ipairs(m.drivers) do if d.state == "open" then open = true end end
        r.place:SetText(m.dest)
        r.price:SetText(P.Money(m.price))
        local c = open and 1 or 0.6
        r.place:SetTextColor(c, c, c)
        r.price:SetTextColor(c, c, c)
        r:Show()
    end
    for i = #t + 1, #listRows do listRows[i]:Hide(); listRows[i].m = nil end
    if #t == 0 then listFrame.empty:Show() else listFrame.empty:Hide() end
    listFrame:SetHeight(30 + math.max(1, #t) * P.ROW_H)
    return #t
end
function P.ToggleList()
    if not (button and P.Enabled()) then return false end
    if not listFrame then
        listFrame = CreateFrame("Frame", "OMQPortList", button, BackdropTemplateMixin and "BackdropTemplate" or nil)
        listFrame:SetWidth(P.LIST_W)
        listFrame:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
        listFrame:SetFrameLevel((button:GetFrameLevel() or 1) + 5)
        if listFrame.SetBackdrop then
            listFrame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            listFrame:SetBackdropColor(0.08, 0.03, 0.14, 0.92)
        end
        listFrame.title = listFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        listFrame.title:SetPoint("TOPLEFT", 10, -8)
        listFrame.title:SetText("Warlock summons")
        listFrame.empty = listFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        listFrame.empty:SetPoint("TOPLEFT", 10, -26)
        listFrame.empty:SetText("No warlock heard yet")
        listFrame:Hide()
    end
    if listFrame:IsShown() then listFrame:Hide(); return false end
    listSig = nil
    listFrame:Show()
    P.FillList()
    return true
end

function P.Attach()
    if layer then return true end
    local wm = mapFrame()
    local canvas = wm and wm.GetCanvas and wm:GetCanvas()
    if not canvas then return false end
    layer = CreateFrame("Frame", nil, canvas)
    layer:SetAllPoints(canvas)
    layer:SetFrameLevel(P.PinLevel(wm))
    layer:SetScript("OnUpdate", onUpdate)
    local host = wm.ScrollContainer or wm
    button = CreateFrame("Button", "OMQPortMapButton", host)
    button:SetSize(26, 26)
    button:SetPoint("TOPRIGHT", host, "TOPRIGHT", -100, -4)
    button:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 1) + P.LEVEL + 20)
    button.bg = button:CreateTexture(nil, "BACKGROUND")
    button.bg:SetAllPoints()
    button.bg:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    button.bg:SetVertexColor(0.08, 0.086, 0.114, 0.85)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 4, -4); button.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    button.icon:SetTexture(P.ICON)
    if button.RegisterForClicks then button:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    button:SetScript("OnClick", function(self, which)
        if which == "RightButton" then P.ToggleList(); return end
        P.Toggle(); buttonTip(self)
    end)
    button:SetScript("OnEnter", buttonTip)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    P.Update()
    if wm.HookScript then wm:HookScript("OnShow", function() P.Refresh() end) end
    P.Refresh()
    return true
end

----------------------------------------------------------------------
-- The port: asking, invite, summon, trade
----------------------------------------------------------------------
function P.NewId()
    local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    local t = {}
    for i = 1, 6 do local k = math.random(1, #letters); t[i] = letters:sub(k, k) end
    return table.concat(t)
end

local function pdb()
    if not OMQ.db then return {} end
    OMQ.db.port = OMQ.db.port or {}
    return OMQ.db.port
end

local function inGroup() return IsInGroup and IsInGroup() or false end

-- the group unit of a player by key, nil when he is not in my group
function P.UnitOf(key)
    if not key then return nil end
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists and UnitExists(u) then
            local n, s = UnitName(u)
            if str(n) then
                local full = (str(s) and s ~= "") and (n .. " " .. s) or n
                if P.Key(full) == key or P.Key(n) == key then return u end
            end
        end
    end
    return nil
end

local function askNext()
    local r = ride
    if not r then return false end
    r.i = r.i + 1
    local d = r.cands[r.i]
    if not d then return false end
    r.key, r.addr, r.name, r.price, r.dest = d.key, d.addr, d.name, d.price, d.dest
    r.id = P.NewId()
    r.state, r.askAt, r.sentAt, r.sends, r.queue = "requesting", now(), now(), 1, nil
    P.Whisper(r.addr, "R", r.id, d.dest, d.price, 0, pdb().rides or 0, P.WIRE_VERSION)
    return true
end

local function card() if OMQ.Alerts and OMQ.Alerts.Evaluate then pcall(OMQ.Alerts.Evaluate, OMQ.Alerts) end end

function P.End(why, quiet)
    if not ride then return end
    P.Log("end " .. tostring(why))
    if not quiet then OMQ:Print("Port to " .. tostring(ride.dest) .. ": " .. why) end
    ride = nil
    P.HidePay()
    card()
    if not P.Enabled() and ticker and ticker.Cancel then ticker:Cancel(); ticker = nil end
end

-- the click on a dot: ask its warlocks one after another, open ones first, cheapest first
function P.Book(m)
    if not (m and m.drivers and #m.drivers > 0) then return false, "none" end
    if P.WuberLoaded() then
        OMQ:Print("Port: the " .. P.WuberLoaded() .. " addon is on and would cancel the summon. Turn it off to book with OMQ.")
        return false, "wuber"
    end
    if ride then
        OMQ:Print("Port: a port is already under way (" .. P.StatusText() .. "). /omq port cancel ends it.")
        return false, "active"
    end
    local cands = {}
    for _, d in ipairs(m.drivers) do
        if #cands < P.BOOK_MAX and d.state ~= "paused" and not d.gone then cands[#cands + 1] = d end
    end
    if inGroup() then
        local with = false
        for _, d in ipairs(cands) do if P.UnitOf(d.key) then with = true end end
        if not with then
            OMQ:Print("Port: leave your group first, the warlock has to invite you.")
            return false, "group"
        end
    end
    ride = { cands = cands, i = 0, dest = m.dest }
    askNext()
    startTicker()
    card()
    return true
end

function P.Cancel()
    if not ride then return false end
    if ride.addr and ride.id then P.Whisper(ride.addr, "C", ride.id) end
    P.End("cancelled", true)
    return true
end

function P.Accepted(f)
    local r = ride
    local price = tonumber(f[2] or "")
    if price then r.price = (price == 0) and 0 or math.max(P.MIN_PRICE, math.min(price, r.price)) end
    r.eta = tonumber(f[3] or "") or 0
    if r.state == "requesting" then r.state = "accepted" end
    r.acceptedAt, r.heardAt = r.acceptedAt or now(), now()
    card()
end

function P.Declined(reason)
    local r = ride
    P.Log("declined " .. tostring(reason))
    if r.state ~= "requesting" and r.state ~= "accepted" then return end
    if not askNext() then P.End("no warlock took it (" .. tostring(reason or "no") .. ")") end
    card()
end

local STAGE = { invited = true, summoning = true, portal = true, arrived = true, paid = true, done = true, failed = true }
function P.Stage(s)
    local r = ride
    if not STAGE[s or ""] then return end
    r.stage, r.heardAt = s, now()
    if s == "failed" then r.summoned = nil end
    if s == "arrived" then r.summoned = true end
    if s == "done" or (s == "paid" and r.paid) then P.End("done", true) end
    card()
end

-- the invite of the asked warlock: accepted at once (only his)
function P.Invite(inviter)
    local r = ride
    if not r or not (r.state == "requesting" or r.state == "accepted") then return false end
    if P.Key(inviter) ~= r.key then return false end
    if not AcceptGroup then return false end
    local ok = pcall(AcceptGroup)
    if ok then
        local function hide()
            if StaticPopup_FindVisible then
                local d = StaticPopup_FindVisible("PARTY_INVITE")
                if d then pcall(function() d.inviteAccepted = 1 end) end
            end
            if StaticPopup_Hide then pcall(StaticPopup_Hide, "PARTY_INVITE") end
        end
        hide()
        if C_Timer and C_Timer.After then C_Timer.After(0.2, hide) end
        r.state, r.groupAt = "ingroup", now()
        card()
    end
    P.Log("invite accepted " .. tostring(ok))
    return ok
end

-- no warlock spoke on our names for P.WIDEN_WAIT s: one name of the walk more, and a question there
function P.Widen()
    if not (widenAt and P.Enabled()) or extra >= P.EXTRA_MAX then return false end
    local t = now()
    if chanHeardAt and t - chanHeardAt < P.WIDEN_WAIT * 4 then return false end
    if t - widenAt < P.WIDEN_WAIT then return false end
    local had = {}
    for _, name in ipairs(P.Channels()) do had[name] = true end
    extra, widenAt = extra + 1, t
    local added = {}
    for _, name in ipairs(P.Channels()) do if not had[name] then added[#added + 1] = name end end
    P.Join()
    P.Log("widened to " .. table.concat(added, ", "))
    if C_Timer and C_Timer.After then
        C_Timer.After(3, function()
            for _, name in ipairs(added) do
                local id = channelId(name)
                if P.Enabled() and id > 0 then askOn(name, cold and cold.id or coldId()) end
            end
        end)
    end
    return true
end
function P.Extra() return extra end

function P.Tick()
    if P.pendingJoin and P.Enabled() then P.Start() end
    P.Widen()
    P.ColdTick()
    P.Probe()
    P.FillList()
    local r = ride
    if not r then return end
    local t = now()
    if r.state == "requesting" then
        if t - r.askAt >= P.STEP then
            if not askNext() then P.End("no warlock answered") end
        elseif t - r.sentAt >= P.RESEND and r.sends < 2 then
            r.sends, r.sentAt = r.sends + 1, t
            P.Whisper(r.addr, "R", r.id, r.dest, r.price, 0, pdb().rides or 0, P.WIRE_VERSION)
        end
    elseif r.state == "accepted" then
        if t - (r.heardAt or r.acceptedAt) >= P.WAIT_INVITE then P.End("no invite came") end
    elseif r.state == "ingroup" then
        if (r.summoned or (r.box and not P.BoxUp())) and P.UnitOf(r.key) then
            r.state, r.arrivedAt = "arrived", t
            card()
        elseif not P.UnitOf(r.key) and t - r.groupAt > 5 then P.End("the warlock left the group")
        elseif t - r.groupAt >= P.WAIT_SUMMON then P.End("no summon came") end
    end
    if ride and ride.state == "arrived" and not trading and t - ride.arrivedAt > P.PAY_WAIT then
        P.End("no trade came", true)
    end
end

----------------------------------------------------------------------
-- The gold next to the trade window
----------------------------------------------------------------------
local function partner()
    local n, s
    if UnitName then n, s = UnitName("NPC") end
    if str(n) then return (str(s) and s ~= "") and (n .. " " .. s) or n end
    local t = _G.TradeFrameRecipientNameText
    if t and t.GetText then return str(t:GetText()) end
    return nil
end

function P.ShowPay()
    local r = ride
    if not r then return nil end
    if not payFrame then
        payFrame = CreateFrame("Frame", "OMQPortPay", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        payFrame:SetSize(170, 48)
        if payFrame.SetBackdrop then
            payFrame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            payFrame:SetBackdropColor(0.08, 0.03, 0.14, 0.92)
        end
        payFrame.title = payFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        payFrame.title:SetPoint("TOPLEFT", 8, -7)
        payFrame.gold = payFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        payFrame.gold:SetPoint("BOTTOMLEFT", 8, 7)
    end
    local tf = _G.TradeFrame
    payFrame:ClearAllPoints()
    if tf then payFrame:SetPoint("TOPLEFT", tf, "TOPRIGHT", 4, -20)
    else payFrame:SetPoint("CENTER", UIParent, "CENTER", 260, 100) end
    payFrame.title:SetText("Port: pay " .. tostring(r.name))
    payFrame.gold:SetText(coins(r.price))
    P.PayColor()
    payFrame:Show()
    return payFrame
end
function P.PayColor()
    if not (payFrame and ride) then return end
    local m = GetPlayerTradeMoney and GetPlayerTradeMoney()
    if num(m) and m >= ride.price then payFrame.gold:SetTextColor(0.3, 1, 0.3) else payFrame.gold:SetTextColor(1, 1, 1) end
end
function P.HidePay() if payFrame then payFrame:Hide() end end
function P.PayFrame() return payFrame end

-- leaves the group, but only while the warlock is in it (his group, not one of my own)
function P.LeaveGroup(key)
    if ride or not (key and P.UnitOf(key)) then return false end
    local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if not leave then return false end
    local ok = pcall(leave)
    P.Log("left the group " .. tostring(ok))
    return ok
end

local function tradeShow()
    local r = ride
    local who = partner()
    if not (r and who and P.Key(who) == r.key and (r.state == "ingroup" or r.state == "arrived")) then return end
    trading = { key = r.key, money = GetMoney and GetMoney() or 0 }
    if r.state == "ingroup" then r.state, r.arrivedAt = "arrived", now() end
    P.ShowPay()
end
local function tradeClosed()
    local tr = trading
    trading = nil
    P.HidePay()
    if not (tr and ride) then return end
    -- the money comes a moment after the window closes
    local function look()
        if not ride or ride.paid then return end
        local m = GetMoney and GetMoney()
        if num(m) and tr.money - m >= ride.price then
            ride.paid = true
            local d = pdb()
            d.rides = (d.rides or 0) + 1
            local key = ride.key
            P.End("paid", true)
            -- paid: out of the warlock's group (a moment later, the trade has to settle)
            if C_Timer and C_Timer.After then C_Timer.After(1, function() P.LeaveGroup(key) end) else P.LeaveGroup(key) end
        end
    end
    look()
    if C_Timer and C_Timer.After then C_Timer.After(2, look) end
end

----------------------------------------------------------------------
-- The status card
----------------------------------------------------------------------
function P.StatusText()
    local r = ride
    if not r then return "none" end
    if r.state == "requesting" then return "asking " .. r.name end
    if r.state == "accepted" then
        if r.queue and r.queue > 0 then return r.name .. " took it, place " .. r.queue .. " in line" end
        return r.name .. " took it, the invite comes"
    end
    if r.state == "ingroup" then
        if P.Summoning() then return "summon ongoing - please wait" end
        return "in " .. r.name .. "'s group, the summon comes"
    end
    if r.state == "arrived" then return "pay " .. r.name .. " " .. P.Money(r.price) end
    return r.state
end

-- the game's summon box still waits for my answer
function P.BoxUp()
    local f = C_SummonInfo and C_SummonInfo.GetSummonConfirmTimeLeft or GetSummonConfirmTimeLeft
    if not f then return false end
    local ok, left = pcall(f)
    return ok and num(left) and left > 0 or false
end
-- the warlock casts the summon (his S summoning / portal, or the game's summon box): the one card of a port
function P.Summoning()
    local r = ride
    return r ~= nil and r.state == "ingroup" and (r.stage == "summoning" or r.stage == "portal" or r.box == true)
end
function P.Card()
    local r = ride
    if not (r and P.Summoning()) then return nil end
    return {
        key = P.KEY,
        text = "Summon ongoing - please wait",
        title = "Port to " .. r.dest,
        sub = r.name .. " is summoning you to " .. r.dest,
        tag = "PORT", icon = P.ICON, color = P.COLOR,
        open = function() return "keep" end,
    }
end

-- (the alert manager loads after the UI files: registered at READY)
function P.RegisterCard()
    local M = OMQ.Alerts
    if P.cardDone or not (M and M.Register) then return false end
    P.cardDone = true
    M:Register({
        id = "port", name = "Warlock summon under way",
        check = function()
            local c = P.Card()
            return c and { c } or nil
        end,
    })
    return true
end

----------------------------------------------------------------------
-- Events and command
----------------------------------------------------------------------
function P.Ride() return ride end
function P.List() return list end
function P.Pins() return pins end
function P.Button() return button end
function P.Ours() return ours end
function P.Trading() return trading end
function P.Lines() return logLines end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "CHAT_MSG_ADDON", "PARTY_INVITE_REQUEST", "CONFIRM_SUMMON", "TRADE_SHOW",
                     "TRADE_CLOSED", "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "CHAT_MSG_SYSTEM" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a, b, c, d)
    if e == "CHAT_MSG_ADDON" then onAddon(a, b, c, d)
    elseif e == "ADDON_LOADED" then
        if a == "Blizzard_WorldMap" then P.Attach() end
    elseif e == "PARTY_INVITE_REQUEST" then P.Invite(a)
    elseif e == "CONFIRM_SUMMON" then
        if ride and ride.state == "ingroup" then ride.box = true; card() end
    elseif e == "TRADE_SHOW" then tradeShow()
    elseif e == "TRADE_CLOSED" then tradeClosed()
    elseif e == "TRADE_MONEY_CHANGED" or e == "PLAYER_TRADE_MONEY" then P.PayColor()
    elseif e == "CHAT_MSG_SYSTEM" then
        -- "No player named 'X' is currently playing.": a warlock of another server, my whispers never reach him
        local key = P.Bounced(P.NotFound(a))
        if key and ride and ride.key == key and ride.state == "requesting" then
            if not askNext() then P.End("no warlock can be reached") end
        end
    end
end)

local function addFilter()
    local add = ChatFrame_AddMessageEventFilter
        or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter and function(e, fn) return ChatFrameUtil.AddMessageEventFilter(e, fn) end)
    if add then pcall(add, "CHAT_MSG_SYSTEM", P.SystemFilter) end
end

OMQ:On("READY", function()
    loginAt = now()
    addFilter()
    P.RegisterCard()
    P.Attach()
    if P.Enabled() then P.Start() end
end)

OMQ:RegisterCommand("port", function(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "off" then
        P.SetEnabled(arg == "on")
        OMQ:Print("warlock summons on the map " .. arg)
        return
    end
    if arg == "cancel" then
        if not P.Cancel() then OMQ:Print("no port under way") end
        return
    end
    if arg == "ask" then
        OMQ:Print("asked the warlocks on " .. P.Ask() .. " channel(s)")
        return
    end
    local out = { "Warlock summons: " .. (P.Enabled() and "on" or "off") .. ", channels " .. table.concat(P.Channels(), ", ") ..
                  (P.WuberLoaded() and ("  (" .. P.WuberLoaded() .. " addon loaded: no booking)") or "") }
    for _, name in ipairs(P.Channels()) do
        out[#out + 1] = string.format("  %s: %s%s", name, channelId(name) > 0 and ("joined /" .. channelId(name)) or "not joined",
            ours[name] and " (by OMQ)" or "")
    end
    local ds = P.Drivers()
    for _, d in ipairs(ds) do
        out[#out + 1] = string.format("%s  %s  map %s %.1f %.1f  %s  %ds ago%s", P.DriverLine(d), d.dest, tostring(d.map),
            (d.x or 0) * 100, (d.y or 0) * 100, d.whisper and "whisper" or "channel", now() - d.at, "")
    end
    if #ds == 0 then out[#out + 1] = "no warlock heard yet" end
    out[#out + 1] = "port: " .. P.StatusText()
    if arg == "log" then for _, l in ipairs(logLines) do out[#out + 1] = l end end
    OMQ:ShowReport(out)
end, "warlock summons on the world map: /omq port [on|off|cancel|ask|log]")
