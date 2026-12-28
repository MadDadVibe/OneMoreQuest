-- One More Quest: Battle.net test (decision 1024)
-- Can the dads sync over Battle.net (C_BattleNet.SendGameData) instead of the guild? This module only MEASURES it,
-- nothing is synced yet. /omq bnet test sends to every Battle.net friend who is online in WoW Forever:
--   1. a ping; a friend with this OMQ version answers (version, instance, chat lockdown)
--   2. size probes of B.SIZES characters (does a message of 4078 characters arrive, is 4079 refused?)
--   3. a burst of B.BURST messages of B.BIG characters, as fast as the game lets them out (throttle answers are
--      counted and the message is tried again)
-- The friend counts what arrived and answers with a summary after B.QUIET seconds without test messages. The
-- result is printed and kept in OMQDB.bnet.log (/omq bnet log), so it can be read from the SavedVariables.
-- Wire (own prefix "OMQB", fields split by "|", may be longer than 255): B1|P|id|version
--   B1|R|id|version|instance|lockdown   B1|D|id|seq|filler   B1|S|id|got|max|span|sizes
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local B = {}
OMQ.BNet = B

B.PREFIX = "OMQB"
B.SIZES = { 255, 1000, 2000, 4000, 4078, 4079 }   -- size probes (whole message length)
B.BURST = 30            -- burst messages
B.BIG = 4000            -- characters per burst message
B.STEP = 0.1            -- seconds between two send tries
B.PING_WAIT = 5         -- seconds to wait for ping answers before the data goes out
B.QUIET = 6             -- receiver: summary after this many seconds without test data
B.MAX_TRIES = 400       -- throttle answers per friend before the sender gives up
B.LOG_MAX = 200

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function now() return GetTime() end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c = pcall(f, ...)
    if not ok or isSecret(a) then return nil end
    return a, b, c
end

local function db()
    OMQDB = OMQDB or {}
    OMQDB.bnet = OMQDB.bnet or {}
    local d = OMQDB.bnet
    d.log = d.log or {}
    return d
end
B.DB = db

function B.Log(fmt, ...)
    local ok, line = pcall(string.format, fmt, ...)
    if not ok then line = tostring(fmt) end
    local l = db().log
    l[#l + 1] = (date and date("%d.%m. %H:%M:%S ") or "") .. line
    while #l > B.LOG_MAX do table.remove(l, 1) end
    return line
end
-- a line for the chat and the log
local function say(fmt, ...)
    local line = B.Log(fmt, ...)
    OMQ:Print("bnet: " .. line)
end

----------------------------------------------------------------------
-- Battle.net friends who are online in this game (WoW Forever)
----------------------------------------------------------------------
local function wowClient() return BNET_CLIENT_WOW or "WoW" end
local function shortTag(tag)
    if type(tag) ~= "string" or isSecret(tag) then return "?" end
    return tag:match("^([^#]+)") or tag
end

-- list of { id = gameAccountID, tag, char, realm, same = this game } for every online WoW game account of a friend
function B.Friends()
    local list = {}
    local n = call(BNGetNumFriends) or 0
    local CB = C_BattleNet
    if not CB then return list end
    for i = 1, n do
        local acc = call(CB.GetFriendAccountInfo, i)
        local tag = shortTag(acc and acc.battleTag)
        local games = {}
        local na = call(CB.GetFriendNumGameAccounts, i) or 0
        for j = 1, na do
            local g = call(CB.GetFriendGameAccountInfo, i, j)
            if g then games[#games + 1] = g end
        end
        if #games == 0 and acc and acc.gameAccountInfo then games[1] = acc.gameAccountInfo end
        for _, g in ipairs(games) do
            if g.isOnline and g.clientProgram == wowClient() and type(g.gameAccountID) == "number" then
                local same = (g.wowProjectID == nil or WOW_PROJECT_ID == nil or g.wowProjectID == WOW_PROJECT_ID)
                list[#list + 1] = { id = g.gameAccountID, tag = tag, char = g.characterName or "?",
                    realm = g.realmName or "", same = same, project = g.wowProjectID }
            end
        end
    end
    return list
end

local function friendById(id)
    for _, f in ipairs(B.Friends()) do if f.id == id then return f end end
end
local function who(id)
    local f = friendById(id)
    return f and string.format("%s (%s)", f.tag, f.char) or ("account " .. tostring(id))
end

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local RESULT = { [0] = "ok", "invalid prefix", "invalid message", "throttled", "invalid chat type", "not in group",
    "target required", "invalid channel", "channel throttled", "general error", "not in guild", "lockdown",
    "target offline" }
B.RESULT = RESULT
-- the game's answer as a number (0 = sent); nil when the function is missing
function B.RawSend(id, text)
    local CB = C_BattleNet
    local f = (CB and CB.SendGameData) or BNSendGameData
    if not f then return nil end
    local ok, res
    if CB and CB.SendGameData then ok, res = pcall(CB.SendGameData, id, B.PREFIX, text)
    else ok, res = pcall(BNSendGameData, id, B.PREFIX, text) end
    if not ok then B.Log("send error: %s", tostring(res)); return 9 end
    if res == nil or res == true then return 0 end
    if res == false then return 9 end
    return tonumber(res) or 9
end
local function throttled(code) return code == 3 or code == 8 end

local function filler(head, size)
    local room = size - #head
    if room <= 0 then return head end
    return head .. string.rep("x", room)
end

----------------------------------------------------------------------
-- The sender side of a test
----------------------------------------------------------------------
B.test = nil       -- { id, at, peers = { [gameAccountID] = peer } }
local function newPeer(f)
    return { id = f.id, name = string.format("%s (%s)", f.tag, f.char), answered = false, queue = {}, codes = {},
        sent = 0, retries = 0, sizeRes = {} }
end

function B.Start(filter)
    if B.test and not B.test.done then return false, "a test is already running (/omq bnet stop)" end
    local friends, picked = B.Friends(), {}
    filter = filter and filter ~= "" and filter:lower() or nil
    for _, f in ipairs(friends) do
        if f.same and (not filter or f.tag:lower():find(filter, 1, true) or tostring(f.char):lower():find(filter, 1, true)) then
            picked[#picked + 1] = f
        end
    end
    if #picked == 0 then
        return false, (#friends == 0 and "no Battle.net friend online in WoW" or "no Battle.net friend online in WoW Forever")
            .. (filter and (" matching '" .. filter .. "'") or "")
    end
    local t = { id = tostring(math.random(10000, 99999)), at = now(), peers = {}, order = {} }
    B.test = t
    for _, f in ipairs(picked) do
        local p = newPeer(f)
        t.peers[f.id] = p
        t.order[#t.order + 1] = f.id
        local code = B.RawSend(f.id, table.concat({ "B1", "P", t.id, OMQ.version or "?" }, "|"))
        p.pingCode = code
        B.Log("ping to %s: %s", p.name, tostring(RESULT[code] or code))
    end
    say("test %s: ping to %d friend(s) in WoW Forever, data follows in %d s", t.id, #picked, B.PING_WAIT)
    t.dataAt = now() + B.PING_WAIT
    return true
end

-- after the ping wait: queue the probes + burst for every friend who answered
local function queueData(t)
    t.queued = true
    for _, id in ipairs(t.order) do
        local p = t.peers[id]
        if p.answered then
            local seq = 0
            for _, size in ipairs(B.SIZES) do
                seq = seq + 1
                p.queue[#p.queue + 1] = { seq = seq, size = size, probe = true }
            end
            for _ = 1, B.BURST do
                seq = seq + 1
                p.queue[#p.queue + 1] = { seq = seq, size = B.BIG }
            end
            p.total = seq
        else
            say("%s did not answer the ping (offline in game, no OMQ %s, or the message did not arrive)", p.name, OMQ.version or "")
        end
    end
end

-- one try per friend per step
function B.Step()
    local t = B.test
    if not t or t.done then return end
    if not t.queued then
        if now() < t.dataAt then return end
        queueData(t)
    end
    local busy = false
    for _, id in ipairs(t.order) do
        local p = t.peers[id]
        local item = p.queue[1]
        if item then
            busy = true
            p.firstAt = p.firstAt or now()
            local text = filler(table.concat({ "B1", "D", t.id, tostring(item.seq), "" }, "|"), item.size)
            local code = B.RawSend(id, text)
            p.codes[code or -1] = (p.codes[code or -1] or 0) + 1
            if throttled(code) and p.retries < B.MAX_TRIES then
                p.retries = p.retries + 1
            else
                table.remove(p.queue, 1)
                if item.probe then p.sizeRes[item.size] = code end
                if code == 0 then p.sent = p.sent + 1; p.lastAt = now() end
            end
        end
    end
    if not busy then
        t.done = true
        t.sentAt = now()
        for _, id in ipairs(t.order) do
            local p = t.peers[id]
            if p.answered then
                local span = (p.lastAt or now()) - (p.firstAt or now())
                local codes = {}
                for c, k in pairs(p.codes) do if c ~= 0 then codes[#codes + 1] = string.format("%s x%d", RESULT[c] or tostring(c), k) end end
                local sizes = {}
                for _, s in ipairs(B.SIZES) do sizes[#sizes + 1] = s .. "=" .. tostring(RESULT[p.sizeRes[s]] or p.sizeRes[s]) end
                say("sent to %s: %d of %d messages in %.1f s (%.1f per s), game answers: %s; sizes: %s", p.name, p.sent,
                    p.total or 0, span, span > 0 and p.sent / span or p.sent, #codes > 0 and table.concat(codes, ", ") or "all ok",
                    table.concat(sizes, " "))
            end
        end
        say("waiting for the friends' summary (about %d s)", B.QUIET)
    end
end

----------------------------------------------------------------------
-- Receiving (both sides)
----------------------------------------------------------------------
B.incoming = {}     -- [gameAccountID .. ":" .. testId] = { got, max, firstAt, lastAt, sizes = {} }
local lastPong = {}

local function lockdown()
    local v = call(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown)
    return v and "yes" or "no"
end
local function inInstance()
    local inside, kind = call(IsInInstance)
    return inside and tostring(kind or "yes") or "no"
end

function B.OnMessage(prefix, text, channel, senderID)
    if prefix ~= B.PREFIX or type(text) ~= "string" or isSecret(text) or type(senderID) ~= "number" or isSecret(senderID) then return end
    local f = {}
    for part in (text .. "|"):gmatch("([^|]*)|") do f[#f + 1] = part end
    if f[1] ~= "B1" then return end
    local kind, id = f[2], f[3]
    if kind == "P" then
        if lastPong[senderID] and now() - lastPong[senderID] < 2 then return end
        lastPong[senderID] = now()
        B.Log("ping from %s (OMQ %s, test %s), answered", who(senderID), tostring(f[4]), tostring(id))
        B.RawSend(senderID, table.concat({ "B1", "R", id or "", OMQ.version or "?", inInstance(), lockdown() }, "|"))
    elseif kind == "R" then
        local t = B.test
        local p = t and t.id == id and t.peers[senderID]
        if p then
            p.answered = true
            say("%s answered: OMQ %s, instance %s, chat lockdown %s", p.name, tostring(f[4]), tostring(f[5]), tostring(f[6]))
        end
    elseif kind == "D" then
        local key = senderID .. ":" .. tostring(id)
        local inc = B.incoming[key]
        if not inc then
            inc = { from = senderID, test = id, got = 0, max = 0, firstAt = now(), sizes = {} }
            B.incoming[key] = inc
            B.Log("test data from %s (test %s) coming in", who(senderID), tostring(id))
        end
        inc.got = inc.got + 1
        inc.max = math.max(inc.max, #text)
        inc.lastAt = now()
        local seq = tonumber(f[4])
        if seq and seq <= #B.SIZES then inc.sizes[#inc.sizes + 1] = #text end
    elseif kind == "S" then
        local t = B.test
        local p = t and t.id == id and t.peers[senderID]
        local name = p and p.name or who(senderID)
        say("%s got %s of %s messages, biggest %s characters, in %s s; probe sizes that arrived: %s", name, tostring(f[4]),
            tostring(p and p.total or "?"), tostring(f[5]), tostring(f[6]), (f[7] or "") ~= "" and f[7] or "none")
        if p then p.summary = true end
    end
end

-- receiver: summary after B.QUIET seconds of silence
function B.CheckIncoming()
    for key, inc in pairs(B.incoming) do
        if now() - (inc.lastAt or inc.firstAt) >= B.QUIET then
            B.incoming[key] = nil
            local span = string.format("%.1f", (inc.lastAt or inc.firstAt) - inc.firstAt)
            local sizes = {}
            for _, s in ipairs(inc.sizes) do sizes[#sizes + 1] = tostring(s) end
            table.sort(sizes, function(a, b) return tonumber(a) < tonumber(b) end)
            local code = B.RawSend(inc.from, table.concat({ "B1", "S", tostring(inc.test), tostring(inc.got), tostring(inc.max), span,
                table.concat(sizes, " ") }, "|"))
            B.Log("test %s from %s: got %d messages, biggest %d, in %s s; summary sent (%s)", tostring(inc.test), who(inc.from),
                inc.got, inc.max, span, tostring(RESULT[code] or code))
        end
    end
end

----------------------------------------------------------------------
-- Status, events, command
----------------------------------------------------------------------
function B.StatusLines()
    local L = {}
    local reg = call(C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered, B.PREFIX)
    L[#L + 1] = string.format("send function: %s, prefix %s registered: %s, in instance: %s, chat lockdown: %s",
        (C_BattleNet and C_BattleNet.SendGameData) and "C_BattleNet.SendGameData" or (BNSendGameData and "BNSendGameData" or "MISSING"),
        B.PREFIX, reg and "yes" or "no", inInstance(), lockdown())
    local friends = B.Friends()
    if #friends == 0 then L[#L + 1] = "no Battle.net friend online in WoW" end
    for _, f in ipairs(friends) do
        L[#L + 1] = string.format("%s: %s %s, %s", f.tag, tostring(f.char), f.realm ~= "" and ("(" .. f.realm .. ")") or "",
            f.same and "WoW Forever" or ("other WoW game " .. tostring(f.project)))
    end
    return L
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("BN_CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, ...)
    local ok, err = pcall(B.OnMessage, ...)
    if not ok then OMQ:Error("bnet message", err) end
end)

OMQ:On("DB_READY", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, B.PREFIX) end
end)
OMQ:On("READY", function()
    C_Timer.NewTicker(B.STEP, function()
        local ok, err = pcall(B.Step)
        if not ok then OMQ:Error("bnet test", err) end
    end)
    C_Timer.NewTicker(1, function()
        local ok, err = pcall(B.CheckIncoming)
        if not ok then OMQ:Error("bnet test", err) end
    end)
end)

OMQ:RegisterCommand("bnet", function(arg)
    arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = arg:match("^(%S*)%s*(.*)$")
    cmd = (cmd or ""):lower()
    if cmd == "test" then
        local ok, why = B.Start(rest)
        if not ok then say("no test - %s", tostring(why)) end
    elseif cmd == "stop" then
        if B.test then B.test.done = true end
        say("test stopped")
    elseif cmd == "log" then
        local l = db().log
        local want = tonumber(rest) or 30
        OMQ:Print(string.format("bnet log (last %d of %d):", math.min(want, #l), #l))
        for i = math.max(1, #l - want + 1), #l do print("  " .. l[i]) end
        if #l == 0 then print("  empty") end
    elseif cmd == "clear" then
        db().log = {}
        OMQ:Print("bnet: log cleared")
    else
        OMQ:Print("Battle.net messages (/omq bnet test [name] | log | stop | clear):")
        for _, l in ipairs(B.StatusLines()) do print("  " .. l) end
    end
end, "Battle.net messages: status of friends, test speed and size, log")
