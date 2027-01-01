-- One More Quest: share auction scans between the dads (decision 822).
--   * After a full scan of my own, a short note goes to the guild: "scan of <time>, N items" (SA).
--   * A dad whose own prices are older than S.STALE (2 hours) and older than that scan asks for it (SQ). The guild
--     channel reaches everybody at once: one transfer serves every dad who asked.
--   * The transfer (SD) holds the prices of the scan (item, price, quantity in base 36), slowly in the background,
--     S.CPS characters per second (about 3 to 4 minutes for a whole scan), paused in combat and in instances.
--   * The receiver takes it like a scan of his own, only when it is newer than his own prices: the list is replaced
--     (a price a live search saw in the last minutes stays) and it counts as one scan of the day in the price history. The tooltip says whose scan it is ("scanned 1 h ago by Papa-Tank").
--   * Trust (fix 825): every guild member who runs OMQ counts as a dad, no group needed. The game delivers guild
--     messages only from guild members and names the real sender; a character is learned with that name and its
--     messages must keep coming under that name. Each client says hello to the guild (SH) once after login, and
--     answers a new dad's hello once, so the dads know each other before the first scan. Dads heard in a group
--     (party hello) count too.
--   * A Scan button at the bottom right of the game's auction house window starts a scan by hand; its tooltip says
--     when the newest scan is from and whose it is.
--   * Option "Share auction scans" (AH options, on by default): sending and receiving together.
--   * Fix 847: my newest own scan is offered again when a dad says hello (rebuilt from my prices after a reload, it
--     was lost before), and a dad whose prices are old says hello every 15 minutes so the others offer theirs;
--     before, a scan was offered only once, at its end, and a dad who came later never got it.
--     /omq share: status, log (send/receive with reasons), ping (which guild members run OMQ, which version, how
--     old their prices are), send (offer my scan now), get (ask for scans, the 2 hour rule off for one minute).
--   * Decision 851: while a scan goes out or comes in, a ring around the minimap icon fills up clockwise (blue =
--     sending, green = receiving, both at once: blue outside, green inside), S.Progress, UI/Minimap.lua.
--   * Fix 853: a big scan (1000+ parts at the game's ~1 message per second) takes 20 minutes and more. The sender
--     pauses in combat and instances, but the receiver ended the transfer after 60 s of silence and took only what had
--     come (often ~7000 items); his prices then counted as new, so the rest was never asked for. Now the sender says
--     "paused" every S.KEEP seconds (SK) and the receiver keeps waiting; parts that never came are asked for by number
--     (SQ with ranges, sent alone, not counted as a new transfer); a transfer given up is remembered (OMQDB.scanShare.part)
--     and the missing parts are asked for again later until the scan is complete or too old.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local S = {}
OMQ.ScanShare = S

S.STALE = 2 * 3600          -- my prices older than this: a shared scan is asked for
S.CPS = 800                 -- characters per second sent
S.TICK = 0.3                -- seconds between two messages
S.PART = 200                -- characters of prices per message
S.WAIT = 60                 -- a transfer silent this long is ended (what came is taken)
S.MAX_SENDS = 3             -- one scan is sent at most this often
S.RESEND_GAP = 30           -- seconds after a transfer before the same scan is sent again
S.FRESH = 6 * 3600          -- a note about a scan older than this is not answered
S.OFFER_GAP = 120           -- fix 847: my scan is offered again at most this often (seconds)
S.ASK_GAP = 15 * 60         -- fix 847: my prices old: a hello to the guild this often, the others offer theirs
S.LOG_MAX = 300             -- fix 847: lines of the share log kept (OMQDB.scanShare.log)
S.KEEP = 20                 -- fix 853: while sending is paused, a "paused" note this often (seconds)
S.GAP_DELAY = 5             -- fix 853: last part came but some are missing: asked for this many seconds later
S.GAP_ASKS = 5              -- fix 853: asks for missing parts without any answer before the transfer is given up
S.PAUSE_MAX = 3600          -- fix 853: the sender paused this long: given up (the missing parts are asked for later)
S.RESUME_GAP = 5 * 60       -- fix 853: a given-up transfer: the missing parts asked for again this often
S.GAP_SENDS = 40            -- fix 853: asks for missing parts answered per scan
S.RANGE_LEN = 150           -- fix 853: characters of part ranges in one ask

local PREFIX = "OMQS"         -- decision 1024: own prefix (the game throttles per prefix), received in Comm.lua
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function plain(f) local ok, v = pcall(f); if ok and not isSecret(v) then return v end end
local function stamp() return (time and time()) or 0 end
local function now() return GetTime() end

----------------------------------------------------------------------
-- Option, store, the dads I know
----------------------------------------------------------------------
function S.Enabled()
    return not (OMQ.db and OMQ.db.options and OMQ.db.options.scanShare == false)
end
local function db()
    OMQDB = OMQDB or {}
    OMQDB.scanShare = OMQDB.scanShare or {}
    local d = OMQDB.scanShare
    d.dads = d.dads or {}
    return d
end
S.DB = db

-- fix 847: the share log, what went out and came in and why something was left out (/omq share log)
S.stats = { sent = {}, recv = {}, retry = 0, drop = 0, lastCode = nil, lastSendAt = nil }
function S.Log(fmt, ...)
    local ok, line = pcall(string.format, fmt, ...)
    if not ok then line = tostring(fmt) end
    local d = db()
    d.log = d.log or {}
    local l = d.log
    l[#l + 1] = (date and date("%d.%m. %H:%M:%S") or "") .. " " .. line
    while #l > S.LOG_MAX do table.remove(l, 1) end
    return line
end

local function myGuid()
    local me = OMQ.GetSelf and OMQ:GetSelf()
    return me and me.guid
end
local function myName()
    local me = OMQ.GetSelf and OMQ:GetSelf()
    return me and me.name
end
local inGuild, raw, msg, offer
local function nameOnly(s) return (tostring(s or ""):match("^([^%-]+)")) or tostring(s or "") end

-- a dad heard in my group (his hello was checked against the party unit): known from now on
function S.Learn(guid)
    local u = guid and OMQ.users and OMQ.users[guid]
    if not (u and u.name and u.name ~= "" and u.name ~= "?") then return end
    if guid == myGuid() then return end
    -- fix 1035: the whole two-part name when known, a whole name learned before is not cut back to the first name
    local n = (type(u.fullName) == "string" and u.fullName:find(" ", 1, true) and u.fullName) or u.name
    local old = db().dads[guid]
    if n == u.name and old and type(old.n) == "string" and old.n:match("^(%S+) ") == u.name then n = old.n end
    db().dads[guid] = { n = n, t = stamp() }
end
-- the guid speaks for a dad I know, and the sender is that dad. A guild message from an OMQ user I do not know
-- yet makes him known under the sender's name (fix 825)
local function isPlayerGuid(g) return type(g) == "string" and not isSecret(g) and g:match("^Player%-") ~= nil end
function S.Known(guid, sender, channel)
    if not isPlayerGuid(guid) or guid == myGuid() then return false end
    local d = db().dads[guid]
    if not d then
        if channel == "GUILD" and type(sender) == "string" and not isSecret(sender) and sender ~= "" then
            db().dads[guid] = { n = nameOnly(sender), t = stamp(), g = true }
            return true
        end
        return false
    end
    if sender == nil or sender == "SIM" then return true end
    local n = nameOnly(sender)
    if n == d.n then return true end
    -- fix 1035: learned in the group under the first name only ("Hansi"), the guild shows the whole
    -- name ("Hansi Hinterhof"): the same dad; the whole name is kept from now on
    if type(d.n) == "string" and not d.n:find(" ", 1, true) and n:match("^(%S+) [^%s]+$") == d.n then
        d.n = n
        return true
    end
    -- the other way round: a whole name learned, the sender shows the first name only
    if not n:find(" ", 1, true) and type(d.n) == "string" and d.n:match("^(%S+) ") == n then return true end
    return false
end

-- fix 847: why a guid/sender pair is not taken, for the log
function S.Why(guid, sender)
    if not isPlayerGuid(guid) then return "no player guid (" .. tostring(guid) .. ")" end
    local d = db().dads[guid]
    if not d then return "unknown dad (only guild messages make a dad known)" end
    return string.format("sender %s is not %s (the name this guid was learned under)", tostring(sender), tostring(d.n))
end

-- the guild hello (fix 825): once after login; a new dad's hello is answered once
local greeted = {}
function S.Hello()
    if not (S.Enabled() and inGuild() and myGuid()) then return false end
    local text = msg("SH", myGuid(), myName() or "")
    if not text then return false end
    S.lastStaleHello = now()
    local r = raw(text)
    S.Log("hello sent to the guild (%s)", r)
    return r ~= "drop"
end
local function onHello(fields, sender, channel)
    local guid = fields[1]
    if guid == myGuid() then return end
    if not S.Enabled() then S.Log("hello from %s ignored: option off", tostring(sender)); return end
    if channel ~= "GUILD" then return end
    local new = isPlayerGuid(guid) and not db().dads[guid]
    if not S.Known(guid, sender, channel) then S.Log("hello from %s ignored: %s", tostring(sender), S.Why(guid, sender)); return end
    db().dads[guid].t = stamp()
    S.Log("hello from %s%s", tostring(sender), new and " (new dad)" or "")
    if new and not greeted[guid] then greeted[guid] = true; S.Hello() end
    offer("hello of " .. nameOnly(sender))                         -- fix 847: he may need my scan
end
S._OnHello = onHello

----------------------------------------------------------------------
-- Encoding: "id:price:qty;id:price:qty" in base 36
----------------------------------------------------------------------
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local t = {}
    while n > 0 do
        local r = n % 36
        t[#t + 1] = DIGITS:sub(r + 1, r + 1)
        n = math.floor(n / 36)
    end
    return string.reverse(table.concat(t))
end
S.B36 = b36
local function n36(s) return tonumber(s, 36) end

-- the prices as a list of message parts of at most S.PART characters
function S.Pack(items)
    local ids = {}
    for id, e in pairs(items or {}) do
        if type(id) == "number" and type(e) == "table" and type(e.p) == "number" and e.p > 0 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local parts, cur, n = {}, {}, 0
    local len = 0
    for _, id in ipairs(ids) do
        local e = items[id]
        local s = b36(id) .. ":" .. b36(e.p) .. ":" .. b36(e.q or 0)
        if len + #s + 1 > S.PART and #cur > 0 then
            parts[#parts + 1] = table.concat(cur, ";")
            cur, len = {}, 0
        end
        cur[#cur + 1] = s
        len = len + #s + 1
        n = n + 1
    end
    if #cur > 0 then parts[#parts + 1] = table.concat(cur, ";") end
    return parts, n
end
function S.Unpack(text, into)
    into = into or {}
    for id, p, q in tostring(text or ""):gmatch("([0-9a-z]+):([0-9a-z]+):([0-9a-z]+)") do
        local i, pp = n36(id), n36(p)
        if i and pp and pp > 0 then into[i] = { p = pp, q = n36(q) or 0 } end
    end
    return into
end

-- fix 853: the part numbers missing from have (a set) in 1..total as "a-b,c" in base 36, at most S.RANGE_LEN
-- characters (the rest is asked for the next time); nil when nothing is missing
function S.Missing(have, total)
    local out, len, i = {}, 0, 1
    total = tonumber(total) or 0
    while i <= total do
        if not have[i] then
            local j = i
            while j + 1 <= total and not have[j + 1] do j = j + 1 end
            local r = (j > i) and (b36(i) .. "-" .. b36(j)) or b36(i)
            if len + #r + 1 > S.RANGE_LEN and #out > 0 then break end
            out[#out + 1] = r
            len = len + #r + 1
            i = j + 1
        else
            i = i + 1
        end
    end
    return #out > 0 and table.concat(out, ",") or nil
end
-- the part numbers of such ranges (only 1..total), in order
function S.ParseRanges(text, total)
    local list, seen = {}, {}
    total = tonumber(total) or 0
    for a, b in tostring(text or ""):gmatch("([0-9a-z]+)%-?([0-9a-z]*)") do
        local i, j = n36(a), (b ~= "" and n36(b)) or n36(a)
        if i and j then
            for k = math.max(1, i), math.min(total, j) do
                if not seen[k] then seen[k] = true; list[#list + 1] = k end
            end
        end
    end
    return list
end

----------------------------------------------------------------------
-- Sending (guild only, own pacing)
----------------------------------------------------------------------
inGuild = function() return IsInGuild and plain(IsInGuild) == true end
local function busyPlace()
    if InCombatLockdown and InCombatLockdown() then return true end
    if IsInInstance then
        local ok, inside = pcall(IsInInstance)
        if ok and inside == true then return true end
    end
    return false
end
S.BusyPlace = busyPlace
-- "ok", "retry" or "drop"
local function rawSend(text)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "drop", "no SendAddonMessage" end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, "GUILD")
    if not ok then return "drop", "error " .. tostring(res) end
    if res == false then return "retry", "false" end
    if type(res) == "number" and res ~= 0 then
        local E = Enum and Enum.SendAddonMessageResult
        if (E and (res == E.AddonMessageThrottle or res == E.ChannelThrottle)) or (not E and (res == 3 or res == 8)) then return "retry", tostring(res) end
        return "drop", tostring(res)
    end
    return "ok", tostring(res)
end
-- fix 847: every send counted by type, the game's answer kept, a refused message logged
raw = function(text)
    local r, code = rawSend(text)
    local st = S.stats
    local kind = tostring(text):match("^([^|]+)") or "?"
    st.lastCode, st.lastSendAt = code, stamp()
    if r == "ok" then st.sent[kind] = (st.sent[kind] or 0) + 1
    elseif r == "retry" then st.retry = st.retry + 1
    else
        st.drop = st.drop + 1
        S.Log("send %s DROPPED by the game: %s (%d chars)", kind, tostring(code), #tostring(text))
    end
    return r
end
msg = function(msgType, ...) return OMQ.Encode(msgType, OMQ.protocol, ...) end

-- the scan I share: { id, at, n, parts, sends, sending, pos, doneAt }
S.out = nil
-- a full scan of mine finished (CraftPrices.finish): its prices, the note to the guild
function S.OnScan(items, at)
    if not S.Enabled() then return false end
    local parts, n = S.Pack(items)
    if n == 0 then return false end
    at = tonumber(at) or stamp()               -- fix 853: the time of my prices, so the id is the same after a reload
    S.out = { id = b36(at), at = at, n = n, parts = parts, sends = 0, pos = 0 }
    return S.Announce()
end
-- fix 847: the scan I can share. After a reload S.out was gone: it is made again from my own prices (not from a
-- scan a dad sent me), as long as they are not older than S.FRESH
function S.Current()
    local o = S.out
    if o then return o end
    local P = OMQ.Prices
    local st = P and P.Store and P.Store()
    if not (st and st.at and st.at > 0 and not st.by and stamp() - st.at <= S.FRESH) then return nil end
    if P.Busy and P.Busy() then return nil end
    local parts, n = S.Pack(st.items)
    if n == 0 then return nil end
    S.out = { id = b36(st.at), at = st.at, n = n, parts = parts, sends = 0, pos = 0 }
    S.Log("my scan of %s made ready again from my prices (%d items, %d parts)", date("%H:%M", st.at), n, #parts)
    return S.out
end
function S.Announce()
    local o = S.Current()
    if not o then return false end
    if not (inGuild() and myGuid()) then S.Log("offer not sent: %s", inGuild() and "no guid yet" or "not in a guild"); return false end
    local text = msg("SA", myGuid(), myName() or "", o.id, o.at, o.n, #o.parts)
    if not text then return false end
    S.lastOffer = now()
    local r = raw(text)
    S.Log("offer sent: my scan of %s, %d items, %d parts (%s)", date("%H:%M", o.at), o.n, #o.parts, r)
    return r ~= "drop"
end
-- fix 847: offer my scan again (a dad said hello or asked who has one), at most every S.OFFER_GAP seconds
offer = function(why)
    if not S.Enabled() then return false end
    if S.lastOffer and now() - S.lastOffer < S.OFFER_GAP then return false end
    if not S.Current() then return false end
    S.Log("offering my scan again (%s)", tostring(why))
    return S.Announce()
end
S.Offer = offer
-- a dad asked for my scan
local function onAsk(fields, sender, channel)
    local guid, id, to, ranges = fields[1], fields[2], fields[3], fields[4]
    if guid == myGuid() then return end
    if to and to ~= "" and to ~= myGuid() then return end           -- asked another dad
    local who = tostring(sender)
    if not S.Enabled() then S.Log("ask of %s ignored: option off", who); return end
    local o = S.Current()
    if not o then S.Log("ask of %s ignored: I have no scan to share", who); return end
    if id ~= o.id then S.Log("ask of %s ignored: he wants scan %s, mine is %s", who, tostring(id), o.id); return end
    if not S.Known(guid, sender, channel) then S.Log("ask of %s ignored: %s", who, S.Why(guid, sender)); return end
    if ranges and ranges ~= "" then return S.SendGaps(o, ranges, who) end                -- fix 853
    if o.sending and o.full then S.Log("ask of %s: already sending (part %d/%d), it reaches him too", who, o.pos, #o.parts); return end
    if o.sends >= S.MAX_SENDS then S.Log("ask of %s ignored: sent %d times already", who, o.sends); return end
    if o.doneAt and now() - o.doneAt < S.RESEND_GAP then S.Log("ask of %s ignored: just sent", who); return end
    o.sending, o.pos, o.sends, o.full = true, 0, o.sends + 1, true
    if not o.extra or #o.extra == 0 then o.extra, o.xset, o.xplan, o.xdone = {}, {}, 0, 0 end
    o.startedAt = now()
    S.Log("ask of %s: sending my scan (%d parts)", who, #o.parts)
end
-- fix 853: a dad misses some parts: only those are sent (behind what is going out already)
function S.SendGaps(o, ranges, who)
    o.gapSends = (o.gapSends or 0) + 1
    if o.gapSends > S.GAP_SENDS then S.Log("missing parts for %s not sent: asked %d times already", tostring(who), S.GAP_SENDS); return end
    local list = S.ParseRanges(ranges, #o.parts)
    if not o.sending then
        o.sending, o.full, o.extra, o.xset, o.xplan, o.xdone, o.retries = true, false, {}, {}, 0, 0, 0
        o.startedAt = now()
    end
    o.extra, o.xset = o.extra or {}, o.xset or {}
    local added = 0
    for _, i in ipairs(list) do
        -- a part the running full pass has not reached yet comes anyway
        if not o.xset[i] and not (o.full and i > (o.pos or 0)) then
            o.xset[i] = true; o.extra[#o.extra + 1] = i; added = added + 1
        end
    end
    o.xplan = (o.xplan or 0) + added
    S.Log("ask of %s for %d missing parts: %d queued", tostring(who), #list, added)
    if not o.full and #o.extra == 0 then o.sending = false end
end
S._OnAsk = onAsk
-- one message per tick: first the missing parts a dad asked for, then the full pass
local function more(o) return (o.extra and #o.extra > 0) or (o.full and (o.pos or 0) < #o.parts) end
function S.Tick()
    local o = S.out
    if not (o and o.sending) then return end
    if not S.Enabled() or not inGuild() then o.sending = false; S.Log("sending stopped: option off or no guild"); return end
    if busyPlace() then
        if not o.pausedLog then o.pausedLog = true; S.Log("sending paused: combat or instance (part %d/%d)", o.pos, #o.parts) end
        if not o.keepAt or now() - o.keepAt >= S.KEEP then                     -- fix 853: the receivers keep waiting
            o.keepAt = now()
            local text = msg("SK", myGuid() or "", o.id, #o.parts)
            if text then raw(text) end
        end
        return
    end
    o.pausedLog, o.keepAt = nil, nil
    local i, gap
    if o.extra and #o.extra > 0 then i, gap = o.extra[1], true
    elseif o.full and (o.pos or 0) < #o.parts then i = (o.pos or 0) + 1 end
    if not i then o.sending, o.doneAt = false, now(); S.Log("sending done"); return end
    local part = o.parts[i]
    local text = part and msg("SD", myGuid() or "", o.id, i, #o.parts, part)
    if text then
        local r = raw(text)
        if r == "retry" then o.retries = (o.retries or 0) + 1; return end
    end
    if gap then
        table.remove(o.extra, 1); o.xset[i] = nil; o.xdone = (o.xdone or 0) + 1
    else
        o.pos = i
        if o.pos % 100 == 0 then S.Log("sending part %d/%d (%d throttled so far)", o.pos, #o.parts, o.retries or 0) end
    end
    if not more(o) then
        o.sending, o.doneAt = false, now()
        S.Log("sending done: %s in %.0f s, %d throttled by the game", o.full and (#o.parts .. " parts") or ((o.xdone or 0) .. " missing parts"),
            now() - (o.startedAt or now()), o.retries or 0)
        o.retries = 0
    end
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
-- the scan I take: { from, name, id, at, n, total, parts = { [i] = text }, got, last }
S.inc = nil
local function myAt()
    local P = OMQ.Prices
    return (P and P.ScannedAt and P.ScannedAt()) or 0
end
-- a dad's note: is his scan newer and mine old? Then ask for it
local function onAnnounce(fields, sender, channel)
    local guid, name, id, at, n, total = fields[1], fields[2], fields[3], tonumber(fields[4]), tonumber(fields[5]), tonumber(fields[6])
    if guid == myGuid() then return end
    local who = tostring(sender)
    if not S.Enabled() then S.Log("offer of %s ignored: option off", who); return end
    if not (guid and id and at and total and total > 0) then S.Log("offer of %s ignored: broken message", who); return end
    if not S.Known(guid, sender, channel) then S.Log("offer of %s ignored: %s", who, S.Why(guid, sender)); return end
    local d = db().dads[guid]
    d.scan = { at = at, n = n, heard = stamp() }
    local t = stamp()
    local what = string.format("offer of %s: scan of %s (%s ago), %s items", who, date("%d.%m. %H:%M", at), S.Ago(t - at), tostring(n))
    if OMQ.Prices and OMQ.Prices.Busy and OMQ.Prices.Busy() then S.Log("%s - not asked: my own scan is running", what); return end
    local pt = S.Part()
    if pt and pt.from == guid and pt.id == id then                                 -- fix 853: the rest of it
        if S.inc then S.Log("%s - already getting a scan", what); return end
        S.Log("%s - I have only part of it, asking for the rest", what)
        S.Resume(true)
        return
    end
    if t - at > S.FRESH then S.Log("%s - not asked: older than %d h", what, S.FRESH / 3600); return end
    local mine = myAt()
    local force = S.forceUntil and now() < S.forceUntil
    if t - mine < S.STALE and not force then S.Log("%s - not asked: my prices are only %s old (asked from %d h on)", what, S.Ago(t - mine), S.STALE / 3600); return end
    if at <= mine then S.Log("%s - not asked: my prices (%s) are newer", what, date("%H:%M", mine)); return end
    local inc = S.inc
    if inc and inc.id == id and inc.from == guid then S.Log("%s - already getting it", what); return end
    if inc and now() - inc.last < S.WAIT and inc.at >= at then S.Log("%s - not asked: getting a newer one", what); return end
    S.inc = { from = guid, name = (name and name ~= "") and name or d.n, id = id, at = at, n = n or 0,
              total = total, parts = {}, got = 0, last = now(), started = now() }
    if inGuild() then
        local r = raw(msg("SQ", myGuid() or "", id, guid) or "")
        S.Log("%s - asked for it (%s)", what, r)
    end
end
S._OnAnnounce = onAnnounce

local function onData(fields, sender, channel)
    local guid, id, i, total, part = fields[1], fields[2], tonumber(fields[3]), tonumber(fields[4]), fields[5]
    local inc = S.inc
    if not (inc and guid == inc.from and id == inc.id and i and total) then
        S.stats.dataSkipped = (S.stats.dataSkipped or 0) + 1                         -- a transfer for another dad
        return
    end
    if not S.Known(guid, sender, channel) then S.Log("part of %s ignored: %s", tostring(sender), S.Why(guid, sender)); return end
    if inc.got == 0 then S.Log("first part of %s's scan arrived (%d parts)", tostring(inc.name), total) end
    if not (inc.parts[i] or (inc.had and inc.had[i])) then inc.parts[i], inc.got = part or "", inc.got + 1 end
    inc.total = total
    inc.last, inc.asks, inc.paused = now(), 0, nil
    if inc.got >= inc.total then S.Take(false); return end
    -- fix 853: the sender came to the end (or sends only missing parts) and some are missing: asked for soon
    if i >= total or inc.gapsAsked then inc.gapAt = now() + S.GAP_DELAY end
end
S._OnData = onData
-- fix 853: the sender is paused (combat, instance): keep waiting
local function onKeep(fields, sender, channel)
    local guid, id = fields[1], fields[2]
    local inc = S.inc
    if not (inc and guid == inc.from and id == inc.id) then return end
    if not S.Known(guid, sender, channel) then return end
    if not inc.paused then
        inc.paused = now()
        S.Log("%s paused sending (combat or instance), I keep waiting (%d/%d parts)", tostring(inc.name), inc.got, inc.total)
    end
    inc.last, inc.asks = now(), 0
end
S._OnKeep = onKeep

-- fix 853: the parts I have (set) and the ask for the missing ones
local function haveSet(inc)
    local have = {}
    for i in pairs(inc.had or {}) do have[i] = true end
    for i in pairs(inc.parts or {}) do have[i] = true end
    return have
end
function S.AskGaps(inc)
    inc = inc or S.inc
    if not inc then return false end
    inc.gapAt = nil
    if not inGuild() then return false end
    local text
    if inc.got == 0 then
        text = msg("SQ", myGuid() or "", inc.id, inc.from)                         -- nothing came: the plain ask again
    else
        local ranges = S.Missing(haveSet(inc), inc.total)
        if not ranges then return false end
        text = msg("SQ", myGuid() or "", inc.id, inc.from, ranges)
        inc.gapsAsked = true
    end
    if not text then return false end
    local r = raw(text)
    S.Log("asked %s for the missing parts (%d/%d here, ask %d) (%s)", tostring(inc.name), inc.got, inc.total, (inc.asks or 0) + 1, r)
    return r ~= "drop"
end

-- fix 853: a transfer given up with parts missing, kept to ask for the rest later
function S.Part()
    local pt = db().part
    if not pt then return nil end
    local P = OMQ.Prices
    local st = P and P.Store and P.Store()
    -- gone when my prices are not that scan any more, or when it is too old to bother
    if not (st and st.at == pt.at and st.by) or stamp() - (pt.at or 0) > S.FRESH then db().part = nil; return nil end
    return pt
end
-- ask the sender of a given-up transfer for the parts I still miss (force: right now)
function S.Resume(force)
    local pt = S.Part()
    if not pt or S.inc then return false end
    if not S.Enabled() or not inGuild() then return false end
    if OMQ.Prices and OMQ.Prices.Busy and OMQ.Prices.Busy() then return false end
    if not force and S.lastResume and now() - S.lastResume < S.RESUME_GAP then return false end
    S.lastResume = now()
    local had = {}
    for _, i in ipairs(S.ParseRanges(pt.have, pt.total)) do had[i] = true end
    local got = 0
    for _ in pairs(had) do got = got + 1 end
    S.inc = { from = pt.from, name = pt.name, id = pt.id, at = pt.at, n = pt.n or 0, total = pt.total, parts = {}, had = had,
              got = got, last = now(), started = now(), asks = 0, resume = true }
    return S.AskGaps(S.inc)
end
-- the part numbers I have, as ranges (the missing ones of the complement)
local function haveRanges(have, total)
    local miss = {}
    for i = 1, total do if not have[i] then miss[i] = true end end
    local out, i = {}, 1
    while i <= total do
        if not miss[i] then
            local j = i
            while j + 1 <= total and not miss[j + 1] do j = j + 1 end
            out[#out + 1] = (j > i) and (b36(i) .. "-" .. b36(j)) or b36(i)
            i = j + 1
        else i = i + 1 end
    end
    return table.concat(out, ",")
end
S._HaveRanges = haveRanges

-- the transfer is over (all parts, or silent for S.WAIT): the prices go in
function S.Take(partial)
    local inc = S.inc
    S.inc = nil
    if not (inc and inc.got > 0) then
        if inc then S.Log("transfer of %s's scan ended without any part", tostring(inc.name)) end
        return 0
    end
    local items = {}
    for i = 1, inc.total do if inc.parts[i] then S.Unpack(inc.parts[i], items) end end
    local n = S.Apply(items, inc, partial)
    if n > 0 or inc.resume then
        if partial then
            -- fix 853: remember what came, the rest is asked for later (S.Resume)
            db().part = { from = inc.from, name = inc.name, id = inc.id, at = inc.at, n = inc.n, total = inc.total,
                          have = haveRanges(haveSet(inc), inc.total) }
            S.lastResume = now()
        else
            db().part = nil
        end
    end
    return n
end
function S.Apply(items, inc, partial)
    local P = OMQ.Prices
    if not (P and P.Store) then return 0 end
    if P.Busy and P.Busy() then S.Log("scan of %s not taken: my own scan is running", tostring(inc.name)); return 0 end
    local st = P.Store()
    local more = inc.resume and st.at == inc.at                                    -- fix 853: the rest of a scan I have
    if (st.at or 0) >= inc.at and not more then S.Log("scan of %s not taken: my prices are newer", tostring(inc.name)); return 0 end
    local n = 0
    for _ in pairs(items) do n = n + 1 end
    if n == 0 then S.Log("scan of %s not taken: no prices in it", tostring(inc.name)); return 0 end
    local maxAge = P.MAX_AGE or 1800
    local t = stamp()
    local list = {}
    for id, e in pairs(items) do list[id] = e end
    for id, e in pairs(st.items or {}) do
        local live = e.t and t - e.t <= maxAge
        if live or ((partial or more) and not list[id]) then list[id] = e end   -- live prices stay; a cut transfer keeps the rest
    end
    local all = 0
    for _ in pairs(list) do all = all + 1 end
    st.items, st.at, st.n = list, inc.at, all
    st.by = inc.name
    local seen = {}
    for id in pairs(items) do seen[id] = true end
    if OMQ.PriceHistory and OMQ.PriceHistory.Record then
        local ok, err = pcall(OMQ.PriceHistory.Record, items, seen)
        if not ok and OMQ.Error then OMQ:Error("price history", err) end
    end
    local H = OMQ.AuctionHelper
    if H and H.open then
        if H.Evaluate then pcall(H.Evaluate) end
        if H.Refresh then pcall(H.Refresh) end
    end
    S.Log("scan of %s taken: %d items, %d/%d parts%s%s", tostring(inc.name), n, inc.got or 0, inc.total or 0, partial and " (cut)" or "",
        more and " (rest of a cut transfer)" or "")
    if more then
        OMQ:Print(string.format("prices: %d more items of %s's scan (%s) taken over%s", n, inc.name or "a dad", date("%H:%M", inc.at),
            partial and " - still parts missing, asked for again later" or ", the scan is complete now"))
    else
        OMQ:Print(string.format("prices: scan of %s (%s, %d items) taken over%s", inc.name or "a dad",
            date("%H:%M", inc.at), n, partial and " - transfer cut, the missing parts are asked for again later" or ""))
    end
    return n
end
-- the transfer went silent: what came is taken
-- fix 853: silent or at its end with parts missing: those are asked for; given up only after S.GAP_ASKS unanswered
-- asks or a pause longer than S.PAUSE_MAX (the missing parts are then asked for again later, S.Resume)
function S.Check()
    local inc = S.inc
    if not inc then return end
    if inc.paused and now() - inc.paused >= S.PAUSE_MAX then
        S.Log("transfer of %s's scan: paused for %d min, given up for now with %d/%d parts", tostring(inc.name), S.PAUSE_MAX / 60, inc.got, inc.total)
        S.Take(true)
        return
    end
    if inc.gapAt and now() >= inc.gapAt then
        S.AskGaps(inc)
        return
    end
    if now() - inc.last >= S.WAIT then
        if (inc.asks or 0) >= S.GAP_ASKS then
            S.Log("transfer of %s's scan silent, %d asks unanswered: %d/%d parts came", tostring(inc.name), inc.asks, inc.got, inc.total)
            S.Take(true)
            return
        end
        S.Log("transfer of %s's scan silent for %d s: %d/%d parts came", tostring(inc.name), S.WAIT, inc.got, inc.total)
        S.AskGaps(inc)
        inc.asks, inc.last = (inc.asks or 0) + 1, now()
    end
end

-- decision 851: progress for the ring around the minimap icon. send/recv = nil or { done, total, frac, paused }
function S.Progress()
    local r = {}
    local paused = busyPlace()
    local o = S.out
    if o and o.sending and o.parts and #o.parts > 0 then
        -- fix 853: a full pass and/or the missing parts a dad asked for
        local full = o.full ~= false
        local done = (full and (o.pos or 0) or 0) + (o.xdone or 0)
        local total = (full and #o.parts or 0) + (o.xplan or 0)
        if total > 0 then r.send = { done = done, total = total, frac = math.min(1, done / total), paused = paused } end
    end
    local inc = S.inc
    if inc and (inc.total or 0) > 0 then
        r.recv = { done = inc.got or 0, total = inc.total, frac = math.min(1, (inc.got or 0) / inc.total), from = inc.name }
    end
    return r
end

-- the source of the stored prices for the tooltip: nil (my own scan) or the dad's name
function S.By()
    local P = OMQ.Prices
    local st = P and P.Store and P.Store()
    return st and st.by or nil
end

----------------------------------------------------------------------
-- Fix 847: ping (who in the guild runs OMQ, which version, how old are his prices), the stale hello, /omq share
----------------------------------------------------------------------
function S.Ago(secs)
    secs = math.max(0, math.floor(tonumber(secs) or 0))
    if secs >= 86400 * 365 then return "never" end
    if secs >= 86400 then return string.format("%dd %dh", math.floor(secs / 86400), math.floor(secs % 86400 / 3600)) end
    if secs >= 3600 then return string.format("%dh %02dm", math.floor(secs / 3600), math.floor(secs % 3600 / 60)) end
    if secs >= 60 then return string.format("%dm", math.floor(secs / 60)) end
    return secs .. "s"
end
-- my state in one answer: version, option, prices (time, own or whose), the scan I share
function S.Ping()
    if not inGuild() then return false, "not in a guild" end
    if not myGuid() then return false, "not ready yet" end
    S.pings = {}
    S.pingAt = now()
    local text = msg("SP", myGuid(), myName() or "")
    local r = text and raw(text) or "drop"
    S.Log("ping sent (%s)", r)
    return r ~= "drop", r
end
local function myState()
    local P = OMQ.Prices
    local st = P and P.Store and P.Store()
    local o = S.Enabled() and S.Current() or nil
    return msg("SR", myGuid() or "", myName() or "", tostring(OMQ.version or "?"), S.Enabled() and 1 or 0,
        (st and st.at) or 0, (st and st.n) or 0, (st and st.by) or "", o and o.at or 0, o and o.n or 0,
        (o and o.sending) and (o.pos .. "/" .. #o.parts) or "", S.inc and (S.inc.got .. "/" .. S.inc.total) or "")
end
local function onPing(fields, sender, channel)
    local guid = fields[1]
    if guid == myGuid() or channel ~= "GUILD" then return end
    -- the answer goes out even with the option off: the ping is how a dad finds out it is off
    local text = myState()
    local r = text and raw(text) or "drop"
    S.Log("ping of %s answered (%s)", tostring(sender), r)
    if S.Enabled() and S.Known(guid, sender, channel) then offer("ping of " .. nameOnly(sender)) end
end
local function onPong(fields, sender, channel)
    local guid = fields[1]
    if guid == myGuid() then return end
    local e = { name = nameOnly(sender), guid = guid, v = fields[3], on = fields[4] == "1", at = tonumber(fields[5]) or 0,
                n = tonumber(fields[6]) or 0, by = fields[7] ~= "" and fields[7] or nil, oat = tonumber(fields[8]) or 0,
                on_ = tonumber(fields[9]) or 0, sending = fields[10] ~= "" and fields[10] or nil,
                getting = fields[11] ~= "" and fields[11] or nil, known = S.Known(guid, sender, channel) }
    if isPlayerGuid(guid) and db().dads[guid] then db().dads[guid].v = e.v end
    S.pings = S.pings or {}
    S.pings[#S.pings + 1] = e
    local t = stamp()
    local line = string.format("%s: OMQ %s, sharing %s, prices %s%s, %s", e.name, tostring(e.v), e.on and "on" or "OFF",
        e.at > 0 and (S.Ago(t - e.at) .. " old") or "none", e.by and (" (from " .. e.by .. ")") or " (own scan)",
        e.oat > 0 and string.format("offers scan of %s (%d items)", date("%H:%M", e.oat), e.on_) or "offers no scan")
    if e.sending then line = line .. ", sending " .. e.sending end
    if e.getting then line = line .. ", getting " .. e.getting end
    if not e.known then line = line .. " - NOT trusted here: " .. S.Why(guid, sender) end
    S.Log("pong %s", line)
    if S.pingAt and now() - S.pingAt < 30 then OMQ:Print("share: " .. line) end
end
S._OnPing, S._OnPong = onPing, onPong

-- my prices are old: a hello now and then, the dads with a newer scan offer it (fix 847)
function S.StaleHello()
    if not (S.Enabled() and inGuild() and myGuid()) then return false end
    if S.Resume() then return true end                                              -- fix 853: the rest of a cut scan
    if OMQ.Prices and OMQ.Prices.Busy and OMQ.Prices.Busy() then return false end
    if stamp() - myAt() < S.STALE then return false end
    if S.inc then return false end
    if S.lastStaleHello and now() - S.lastStaleHello < S.ASK_GAP then return false end
    S.lastStaleHello = now()
    S.Log("my prices are %s old: hello to the guild, dads with a newer scan offer it", S.Ago(stamp() - myAt()))
    return S.Hello()
end

-- /omq share: what is going on
function S.StatusLines()
    local L = {}
    local P = OMQ.Prices
    local st = P and P.Store and P.Store()
    local t = stamp()
    local reg = "?"
    if C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered then
        local ok, v = pcall(C_ChatInfo.IsAddonMessagePrefixRegistered, PREFIX)
        reg = ok and (v and "yes" or "NO") or "?"
    end
    L[#L + 1] = string.format("sharing %s, guild %s, prefix %s registered %s, me %s (%s)", S.Enabled() and "on" or "OFF",
        inGuild() and "yes" or "NO", PREFIX, reg, tostring(myName()), tostring(myGuid()))
    local at = st and st.at or 0
    L[#L + 1] = string.format("my prices: %s, %d items, %s; I ask for scans when they are older than %dh%s",
        at > 0 and (date("%d.%m. %H:%M", at) .. ", " .. S.Ago(t - at) .. " old") or "none", st and st.n or 0,
        (st and st.by) and ("from " .. st.by) or "own scan", S.STALE / 3600,
        (S.forceUntil and now() < S.forceUntil) and " (now: always, /omq share get)" or "")
    local o = S.out
    if o then
        L[#L + 1] = string.format("my scan to share: %s, %d items, %d parts, sent %d times, %s", date("%H:%M", o.at), o.n,
            #o.parts, o.sends, o.sending and string.format("SENDING part %d/%d", o.pos, #o.parts) or "idle")
    else
        L[#L + 1] = "my scan to share: none ready (made from my own scan when not older than " .. (S.FRESH / 3600) .. "h)"
    end
    local inc = S.inc
    if inc then
        L[#L + 1] = string.format("getting the scan of %s: %d/%d parts, last part %.0f s ago%s%s", tostring(inc.name), inc.got,
            inc.total, now() - (inc.last or now()), inc.paused and " (sender paused)" or "", inc.resume and " (rest of a cut scan)" or "")
    end
    local pt = S.Part()
    if pt and not inc then
        L[#L + 1] = string.format("scan of %s (%s) came only in part, the missing parts are asked for every %d min",
            tostring(pt.name), date("%H:%M", pt.at), S.RESUME_GAP / 60)
    end
    local ss = S.stats
    local function kinds(tb) local a = {} for k, v in pairs(tb) do a[#a + 1] = k .. " " .. v end table.sort(a) return #a > 0 and table.concat(a, ", ") or "nothing" end
    L[#L + 1] = string.format("sent: %s; throttled %d, dropped %d, last answer of the game %s", kinds(ss.sent), ss.retry, ss.drop, tostring(ss.lastCode))
    L[#L + 1] = string.format("received: %s; parts of transfers for others %d", kinds(ss.recv), ss.dataSkipped or 0)
    local n = 0
    for guid, d in pairs(db().dads) do
        n = n + 1
        L[#L + 1] = string.format("  dad %s (%s%s): heard %s ago%s", tostring(d.n), d.g and "guild" or "group", d.v and (", OMQ " .. d.v) or "",
            S.Ago(t - (d.t or 0)), d.scan and string.format(", offered scan of %s", date("%d.%m. %H:%M", d.scan.at)) or "")
    end
    if n == 0 then L[#L + 1] = "  no dads known yet (/omq share ping)" end
    return L
end
local function count(kind, fn)
    return function(fields, sender, channel)
        S.stats.recv[kind] = (S.stats.recv[kind] or 0) + 1
        return fn(fields, sender, channel)
    end
end
OMQ:RegisterCommand("share", function(arg)
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = arg:match("^(%S*)%s*(.*)$")
    if cmd == "log" then
        local l = db().log or {}
        local want = tonumber(rest) or 30
        OMQ:Print(string.format("share log (last %d of %d):", math.min(want, #l), #l))
        for i = math.max(1, #l - want + 1), #l do print("  " .. l[i]) end
        if #l == 0 then print("  empty") end
    elseif cmd == "ping" then
        local ok, why = S.Ping()
        OMQ:Print(ok and "share: ping sent to the guild, answers come in the next seconds (old OMQ versions do not answer)"
            or ("share: no ping - " .. tostring(why)))
    elseif cmd == "send" then
        S.lastOffer = nil
        local ok = S.Current() and S.Announce()
        OMQ:Print(ok and "share: my scan offered to the guild" or "share: nothing offered - no own scan of the last " .. (S.FRESH / 3600) .. " hours, sharing off or no guild")
    elseif cmd == "get" then
        S.forceUntil = now() + 60
        S.Log("get: the %dh rule off for 60 s", S.STALE / 3600)
        local ok, why = S.Ping()
        OMQ:Print(ok and "share: asked the guild for scans; for 60 s any newer scan is taken, even when mine is fresh"
            or ("share: not asked - " .. tostring(why)))
    elseif cmd == "clear" then
        db().log = {}
        OMQ:Print("share: log cleared")
    else
        OMQ:Print("auction scan sharing (/omq share log | ping | send | get | clear):")
        for _, l in ipairs(S.StatusLines()) do print("  " .. l) end
    end
end, "auction scan sharing over the guild: status, log, ping, send, get")

OMQ:RegisterMessage("SA", count("SA", onAnnounce))
OMQ:RegisterMessage("SQ", count("SQ", onAsk))
OMQ:RegisterMessage("SD", count("SD", onData))
OMQ:RegisterMessage("SH", count("SH", onHello))
OMQ:RegisterMessage("SP", count("SP", onPing))
OMQ:RegisterMessage("SR", count("SR", onPong))
OMQ:RegisterMessage("SK", count("SK", onKeep))
OMQ:On("USER_UPDATED", function(guid) pcall(S.Learn, guid) end)
OMQ:On("READY", function()
    if C_Timer and C_Timer.After then C_Timer.After(10, function() pcall(S.Hello) end) end   -- fix 825
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(S.TICK, function()
            local ok, err = pcall(S.Tick)
            if not ok then OMQ:Error("scan share", err) end
            ok, err = pcall(S.Check)
            if ok and S.button then pcall(S.Paint) end
            if not ok then OMQ:Error("scan share", err) end
        end)
        C_Timer.NewTicker(60, function()                                                   -- fix 847
            local ok, err = pcall(S.StaleHello)
            if not ok then OMQ:Error("scan share", err) end
        end)
    end
end)

----------------------------------------------------------------------
-- The Scan button in the game's auction house window, bottom right (decision 822): a scan by hand; the tooltip
-- says when the newest scan is from and whose it is
----------------------------------------------------------------------
function S.ScanInfo()
    local P = OMQ.Prices
    if not P then return {} end
    local lines = {}
    if P.Busy and P.Busy() then
        local pr = P.Progress and P.Progress()
        lines[#lines + 1] = "Scanning" .. ((pr and pr.parts and pr.parts > 0) and string.format(" (%d/%d)", pr.part or 0, pr.parts) or "") .. "..."
    end
    local at = P.ScannedAt and P.ScannedAt()
    if at then
        lines[#lines + 1] = string.format("Newest scan: %s (%s), %d items", date("%d.%m. %H:%M", at),
            P._agoText and P._agoText(at) or "", P.Count and P.Count() or 0)
        lines[#lines + 1] = "From: " .. (S.By() or "you")
    else
        lines[#lines + 1] = "No scan yet"
    end
    local inc = S.inc
    if inc then lines[#lines + 1] = string.format("Getting the scan of %s: %d/%d", inc.name or "a dad", inc.got, inc.total) end
    return lines
end
function S.ScanClick()
    local P = OMQ.Prices
    if not (P and P.Start) then return false end
    if P.Busy and P.Busy() then OMQ:Print("prices: the scan is running already"); return false end
    local ok, why = P.Start(true)
    if not ok then OMQ:Print("prices: no scan - " .. tostring(why or "?")) end
    if S.button then S.Paint() end
    return ok and true or false
end
function S.Paint()
    local b = S.button
    if not b then return end
    local busy = OMQ.Prices and OMQ.Prices.Busy and OMQ.Prices.Busy()
    b:SetText(busy and "Scanning..." or "Scan")
    b:SetAlpha(busy and 0.6 or 1)
end
function S.MakeButton()
    local ahf = _G.AuctionHouseFrame
    if S.button or not ahf then return S.button end
    local F = OMQ.Flip
    local b
    if F and F._button then
        b = F._button(ahf, 90, 22, "Scan", function()
            local ok, err = pcall(S.ScanClick)
            if not ok then OMQ:Error("scan button", err) end
        end)
    else
        b = CreateFrame("Button", "OneMoreQuestScanButton", ahf, "UIPanelButtonTemplate")
        b:SetSize(90, 22); b:SetText("Scan")
        b:SetScript("OnClick", function() pcall(S.ScanClick) end)
    end
    b:SetPoint("TOPRIGHT", ahf, "BOTTOMRIGHT", -6, -2)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("OMQ auction scan", 1, 0.82, 0)
        for _, l in ipairs(S.ScanInfo()) do GameTooltip:AddLine(l, 1, 1, 1) end
        GameTooltip:AddLine("Click: scan the whole auction house now", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    S.button = b
    S.Paint()
    return b
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:SetScript("OnEvent", function()
    local ok, err = pcall(S.MakeButton)
    if not ok then OMQ:Error("scan button", err) end
    if S.button and S.button.Show then S.button:Show() end
    S.Paint()
end)
