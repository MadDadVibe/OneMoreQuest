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

local PREFIX = "OMQ"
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

local function myGuid()
    local me = OMQ.GetSelf and OMQ:GetSelf()
    return me and me.guid
end
local function myName()
    local me = OMQ.GetSelf and OMQ:GetSelf()
    return me and me.name
end
local inGuild, raw, msg
local function nameOnly(s) return (tostring(s or ""):match("^([^%-]+)")) or tostring(s or "") end

-- a dad heard in my group (his hello was checked against the party unit): known from now on
function S.Learn(guid)
    local u = guid and OMQ.users and OMQ.users[guid]
    if not (u and u.name and u.name ~= "" and u.name ~= "?") then return end
    if guid == myGuid() then return end
    db().dads[guid] = { n = u.name, t = stamp() }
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
    return nameOnly(sender) == d.n
end

-- the guild hello (fix 825): once after login; a new dad's hello is answered once
local greeted = {}
function S.Hello()
    if not (S.Enabled() and inGuild() and myGuid()) then return false end
    local text = msg("SH", myGuid(), myName() or "")
    if not text then return false end
    return raw(text) ~= "drop"
end
local function onHello(fields, sender, channel)
    local guid = fields[1]
    if not S.Enabled() or channel ~= "GUILD" then return end
    local new = isPlayerGuid(guid) and not db().dads[guid]
    if not S.Known(guid, sender, channel) then return end
    db().dads[guid].t = stamp()
    if new and not greeted[guid] then greeted[guid] = true; S.Hello() end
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
raw = function(text)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "drop" end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, "GUILD")
    if not ok then return "drop" end
    if res == false then return "retry" end
    if type(res) == "number" and res ~= 0 then
        local E = Enum and Enum.SendAddonMessageResult
        if (E and (res == E.AddonMessageThrottle or res == E.ChannelThrottle)) or (not E and (res == 3 or res == 8)) then return "retry" end
        return "drop"
    end
    return "ok"
end
msg = function(msgType, ...) return OMQ.Encode(msgType, OMQ.protocol, ...) end

-- the scan I share: { id, at, n, parts, sends, sending, pos, doneAt }
S.out = nil
-- a full scan of mine finished (CraftPrices.finish): its prices, the note to the guild
function S.OnScan(items)
    if not S.Enabled() then return false end
    local parts, n = S.Pack(items)
    if n == 0 then return false end
    local at = stamp()
    S.out = { id = b36(at), at = at, n = n, parts = parts, sends = 0, pos = 0 }
    return S.Announce()
end
function S.Announce()
    local o = S.out
    if not (o and inGuild() and myGuid()) then return false end
    local text = msg("SA", myGuid(), myName() or "", o.id, o.at, o.n, #o.parts)
    if not text then return false end
    return raw(text) ~= "drop"
end
-- a dad asked for my scan
local function onAsk(fields, sender, channel)
    local guid, id = fields[1], fields[2]
    local o = S.out
    if not (S.Enabled() and o and id == o.id and S.Known(guid, sender, channel)) then return end
    if o.sending then return end                                   -- already on its way: it reaches him too
    if o.sends >= S.MAX_SENDS then return end
    if o.doneAt and now() - o.doneAt < S.RESEND_GAP then return end
    o.sending, o.pos, o.sends = true, 0, o.sends + 1
end
S._OnAsk = onAsk
-- one message per tick
function S.Tick()
    local o = S.out
    if not (o and o.sending) then return end
    if not S.Enabled() or not inGuild() then o.sending = false; return end
    if busyPlace() then return end
    local i = o.pos + 1
    local part = o.parts[i]
    if not part then o.sending, o.doneAt = false, now(); return end
    local text = msg("SD", myGuid() or "", o.id, i, #o.parts, part)
    if not text then o.pos = i; return end                          -- never happens with S.PART
    local r = raw(text)
    if r == "retry" then return end
    o.pos = i
    if o.pos >= #o.parts then o.sending, o.doneAt = false, now() end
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
    if not (S.Enabled() and guid and id and at and total and total > 0) then return end
    if guid == myGuid() or not S.Known(guid, sender, channel) then return end
    if OMQ.Prices and OMQ.Prices.Busy and OMQ.Prices.Busy() then return end          -- my own scan is running
    local t = stamp()
    if t - at > S.FRESH then return end
    local mine = myAt()
    if t - mine < S.STALE or at <= mine then return end
    local inc = S.inc
    if inc and inc.id == id and inc.from == guid then return end
    if inc and now() - inc.last < S.WAIT and inc.at >= at then return end            -- one on its way already
    S.inc = { from = guid, name = (name and name ~= "") and name or db().dads[guid].n, id = id, at = at, n = n or 0,
              total = total, parts = {}, got = 0, last = now() }
    if inGuild() then raw(msg("SQ", myGuid() or "", id, guid) or "") end
end
S._OnAnnounce = onAnnounce

local function onData(fields, sender, channel)
    local guid, id, i, total, part = fields[1], fields[2], tonumber(fields[3]), tonumber(fields[4]), fields[5]
    local inc = S.inc
    if not (inc and guid == inc.from and id == inc.id and i and total) then return end
    if not S.Known(guid, sender, channel) then return end
    if not inc.parts[i] then inc.parts[i], inc.got = part or "", inc.got + 1 end
    inc.total = total
    inc.last = now()
    if inc.got >= inc.total then S.Take(false) end
end
S._OnData = onData

-- the transfer is over (all parts, or silent for S.WAIT): the prices go in
function S.Take(partial)
    local inc = S.inc
    S.inc = nil
    if not (inc and inc.got > 0) then return 0 end
    local items = {}
    for i = 1, inc.total do if inc.parts[i] then S.Unpack(inc.parts[i], items) end end
    return S.Apply(items, inc, partial)
end
function S.Apply(items, inc, partial)
    local P = OMQ.Prices
    if not (P and P.Store) then return 0 end
    if P.Busy and P.Busy() then return 0 end
    local st = P.Store()
    if (st.at or 0) >= inc.at then return 0 end                      -- a scan of my own came meanwhile
    local n = 0
    for _ in pairs(items) do n = n + 1 end
    if n == 0 then return 0 end
    local maxAge = P.MAX_AGE or 1800
    local t = stamp()
    local list = {}
    for id, e in pairs(items) do list[id] = e end
    for id, e in pairs(st.items or {}) do
        local live = e.t and t - e.t <= maxAge
        if live or (partial and not list[id]) then list[id] = e end   -- live prices stay; a cut transfer keeps the rest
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
    OMQ:Print(string.format("prices: scan of %s (%s, %d items) taken over%s", inc.name or "a dad",
        date("%H:%M", inc.at), n, partial and " - transfer cut, the rest stays" or ""))
    return n
end
-- the transfer went silent: what came is taken
function S.Check()
    local inc = S.inc
    if inc and now() - inc.last >= S.WAIT then S.Take(true) end
end

-- the source of the stored prices for the tooltip: nil (my own scan) or the dad's name
function S.By()
    local P = OMQ.Prices
    local st = P and P.Store and P.Store()
    return st and st.by or nil
end

OMQ:RegisterMessage("SA", onAnnounce)
OMQ:RegisterMessage("SQ", onAsk)
OMQ:RegisterMessage("SD", onData)
OMQ:RegisterMessage("SH", onHello)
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
