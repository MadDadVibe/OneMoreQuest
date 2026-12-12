-- One More Quest: where a player is (decision 888)
-- 1. Whispers: the zone of the player who whispers me stands in front of his message, when OMQ knows it:
--    my group (map of the unit), my friends list, my guild roster, the Dungeon Browser search results
--    (areaName of every listed player) or the player's own OMQ (a hidden addon whisper; it answers only
--    when that player whispered me within the last 10 minutes). Otherwise a clickable [Where?] / [Wo?]:
--    a click is a real mouse click, so it may send /who for that name; the answer replaces the link.
--    An automatic /who is not possible: the game allows SendWho only from a click or key press.
-- 2. Dungeon Browser: hovering a listing shows a second tooltip below the game's one with every listed
--    player and his zone (the game sends the zone, its own tooltip does not show it).
-- Zone names come from the game, so they are in the client's language (German or English).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local Z = {}
OMQ.PlayerZone = Z

Z.KEEP = 600            -- a learned zone counts for 10 minutes
Z.ASK_GAP = 60          -- at most one hidden OMQ question per player and minute
Z.REPLY_WINDOW = 600    -- I tell my zone only to a player I whispered within the last 10 minutes
Z.WHO_WAIT = 10         -- a /who answer counts for 10 seconds after the click
Z.WHO_GAP = 5           -- the game ignores /who requests closer than this
Z.LINK_TYPE = "omqwhere"

local cache = {}        -- base name -> { zone, t, src }
local pending = {}      -- base name -> time a [Where?] link was written for him
local asked = {}        -- base name -> time of my hidden question
local whispered = {}    -- base name -> time I whispered him
local lines = {}        -- chat line id -> text put in front (the game calls the filter once per chat window)
local lineOrder = {}
local who = nil         -- { name, t } of the running /who
local lastWho = -100
Z._cache, Z._pending, Z._asked, Z._whispered, Z._lines = cache, pending, asked, whispered, lines

local function isSecret(x) return issecretvalue and issecretvalue(x) or false end
local function str(x) return type(x) == "string" and not isSecret(x) and x ~= "" and x or nil end
local function now() return GetTime and GetTime() or 0 end

-- "Name-Realm" -> "Name"
local function base(name)
    name = str(name)
    if not name then return nil end
    return (name:match("^([^%-]+)") or name)
end
Z.Base = base

local function german() return GetLocale and GetLocale() == "deDE" end

function Z.WhisperOn() return not (OMQ.db and OMQ.db.options and OMQ.db.options.whisperZone == false) end
function Z.BrowserOn() return not (OMQ.db and OMQ.db.options and OMQ.db.options.lfgZone == false) end

----------------------------------------------------------------------
-- what OMQ knows
----------------------------------------------------------------------
function Z.Note(name, zone, src)
    local key, z = base(name), str(zone)
    if not (key and z) then return false end
    cache[key] = { zone = z, t = now(), src = src }
    if pending[key] then Z.Resolve(key, z) end
    return true
end

local function mapName(mapID)
    if type(mapID) ~= "number" or isSecret(mapID) or not (C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    return ok and type(info) == "table" and str(info.name) or nil
end
Z.MapName = mapName

-- a member of my group: the map the game shows him on
function Z.FromGroup(key)
    if not (UnitName and C_Map and C_Map.GetBestMapForUnit) then return nil end
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        local ok, n = pcall(UnitName, u)
        if ok and str(n) == key then
            local ok2, id = pcall(C_Map.GetBestMapForUnit, u)
            return ok2 and mapName(id) or nil
        end
    end
    return nil
end

function Z.FromFriends(key)
    if not (C_FriendList and C_FriendList.GetFriendInfo) then return nil end
    local ok, info = pcall(C_FriendList.GetFriendInfo, key)
    if ok and type(info) == "table" and info.connected == true then return str(info.area) end
    return nil
end

function Z.FromGuild(key)
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return nil end
    local okN, total = pcall(GetNumGuildMembers)
    if not okN or type(total) ~= "number" or isSecret(total) then return nil end
    for i = 1, total do
        local ok, n, _, _, _, _, zone, _, _, online = pcall(GetGuildRosterInfo, i)
        if ok and base(n) == key then
            if online then return str(zone) end
            return nil
        end
    end
    return nil
end

function Z.Cached(key)
    local c = key and cache[key]
    if c and now() - c.t <= Z.KEEP then return c.zone, c.src end
    return nil
end

-- the zone and where it came from, or nil
function Z.Lookup(name)
    local key = base(name)
    if not key then return nil end
    local z = Z.FromGroup(key)
    if z then return z, "group" end
    z = Z.FromFriends(key)
    if z then return z, "friend" end
    z = Z.FromGuild(key)
    if z then return z, "guild" end
    return Z.Cached(key)
end

----------------------------------------------------------------------
-- Dungeon Browser: every listed player's zone
----------------------------------------------------------------------
local function members(resultID)
    local list = {}
    if not (C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultPlayerInfo) then return list end
    local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
    local n = ok and type(info) == "table" and info.numMembers
    if type(n) ~= "number" or isSecret(n) then return list end
    for i = 1, math.min(n, 40) do
        local okP, p = pcall(C_LFGList.GetSearchResultPlayerInfo, resultID, i)
        if okP and type(p) == "table" and str(p.name) then
            local lvl = (type(p.level) == "number" and not isSecret(p.level)) and p.level or nil
            list[#list + 1] = { name = p.name, level = lvl, zone = str(p.areaName),
                                class = str(p.classFilename), leader = p.isLeader == true }
        end
    end
    return list
end
Z.Members = members

-- learn the zones of all search results (also used for the whispers of listed players)
function Z.ScanResults()
    if not (C_LFGList and C_LFGList.GetSearchResults) then return 0 end
    local ok, _, results = pcall(C_LFGList.GetSearchResults)
    if not ok or type(results) ~= "table" then return 0 end
    local n = 0
    for _, id in ipairs(results) do
        for _, m in ipairs(members(id)) do
            if m.zone and Z.Note(m.name, m.zone, "lfg") then n = n + 1 end
        end
    end
    return n
end

local tip
local hookedOwners = {}
local function getTip()
    if tip or not CreateFrame then return tip end
    tip = CreateFrame("GameTooltip", "OneMoreQuestZoneTip", UIParent, "GameTooltipTemplate")
    return tip
end

local function classColour(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return "|c" .. c.colorStr end
    return "|cffffffff"
end

-- the second tooltip below the game's Dungeon Browser tooltip; returns the lines it shows
function Z.ShowBrowserTip(owner, resultID)
    local t = getTip()
    if not (t and owner) then return nil end
    if not Z.BrowserOn() then t:Hide(); return nil end
    local list = members(resultID)
    if #list == 0 then t:Hide(); return nil end
    local rows = {}
    for _, m in ipairs(list) do
        local zone = m.zone
        if zone then Z.Note(m.name, zone, "lfg") else zone = (Z.Lookup(m.name)) end
        rows[#rows + 1] = { left = classColour(m.class) .. (base(m.name) or m.name) .. "|r"
                                .. (m.level and (" |cffaaaaaa" .. m.level .. "|r") or ""),
                            right = zone or (german() and "unbekannt" or "unknown"), known = zone ~= nil }
    end
    t:SetOwner(owner, "ANCHOR_NONE")
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    t:AddLine(german() and "Aufenthaltsort" or "Where they are", 1, 0.82, 0)
    for _, r in ipairs(rows) do
        if r.known then t:AddDoubleLine(r.left, r.right, 1, 1, 1, 1, 1, 1)
        else t:AddDoubleLine(r.left, r.right, 1, 1, 1, 0.5, 0.5, 0.5) end
    end
    t:Show()
    if not hookedOwners[owner] and owner.HookScript then
        hookedOwners[owner] = true
        owner:HookScript("OnHide", function() if tip then tip:Hide() end end)
    end
    return rows
end

local hooked = false
function Z.HookBrowser()
    if hooked or not (hooksecurefunc and _G.LFGBrowseSearchEntryTooltip_UpdateAndShow) then return hooked end
    hooked = true
    hooksecurefunc("LFGBrowseSearchEntryTooltip_UpdateAndShow", function(self, resultID)
        local ok, err = pcall(Z.ShowBrowserTip, self, resultID)
        if not ok and OMQ.Error then OMQ:Error("browser zone tooltip", err) end
    end)
    return true
end

----------------------------------------------------------------------
-- whispers
----------------------------------------------------------------------
local function zoneText(zone) return "|cff9fd4a0[" .. zone .. "]|r " end
local function linkText(key)
    return ("|Haddon:%s:%s:%s|h|cff66bbff%s|r|h "):format(ADDON, Z.LINK_TYPE, key, german() and "[Wo?]" or "[Where?]")
end
Z.ZoneText, Z.LinkText = zoneText, linkText

local function sendHidden(msgType, target, ...)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage and OMQ.Encode) then return false end
    local text = OMQ.Encode(msgType, OMQ.protocol, ...)
    if not text then return false end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, "OMQ", text, "WHISPER", target)
    return ok and res ~= false
end
Z._SendHidden = sendHidden

-- ask the whisperer's OMQ (if he has it) where he is
function Z.Ask(target)
    local key = base(target)
    if not key then return false end
    if asked[key] and now() - asked[key] < Z.ASK_GAP then return false end
    asked[key] = now()
    return sendHidden("WQ", target)
end

local function remember(lineID, text)
    if type(lineID) ~= "number" or isSecret(lineID) then return end
    lines[lineID] = text
    lineOrder[#lineOrder + 1] = lineID
    if #lineOrder > 200 then lines[table.remove(lineOrder, 1)] = nil end
end

-- the text that goes in front of a whisper of this player
function Z.Prefix(author)
    local key = base(author)
    if not key then return nil end
    local zone = Z.Lookup(key)
    if zone then return zoneText(zone) end
    pending[key] = now()
    Z.Ask(author)
    return linkText(key)
end

local function filter(_, event, msg, author, ...)
    if not Z.WhisperOn() or isSecret(msg) or isSecret(author) or type(msg) ~= "string" then return false end
    local guid = select(10, ...)
    if not isSecret(guid) and guid ~= nil and UnitGUID and guid == UnitGUID("player") then return false end
    local lineID = select(9, ...)
    local pre = (type(lineID) == "number" and not isSecret(lineID)) and lines[lineID]
    if not pre then
        pre = Z.Prefix(author)
        if not pre then return false end
        remember(lineID, pre)
    end
    return false, pre .. msg, author, ...
end
Z.Filter = filter

local function chatFrames()
    local list = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and f.TransformMessages then list[#list + 1] = f end
    end
    return list
end
Z._ChatFrames = chatFrames

-- the [Where?] link of this player in the chat (and in the remembered lines) becomes the zone
function Z.Resolve(key, zone)
    local link = linkText(key)
    local repl = zone and zoneText(zone) or ("|cff888888" .. (german() and "[nicht gefunden]" or "[not found]") .. "|r ")
    pending[key] = nil
    for id, t in pairs(lines) do if t == link then lines[id] = repl end end
    local n = 0
    for _, f in ipairs(chatFrames()) do
        local ok = pcall(f.TransformMessages, f,
            function(message) return type(message) == "string" and not isSecret(message) and message:find(link, 1, true) ~= nil end,
            function(message, ...)
                local s, e = message:find(link, 1, true)
                n = n + 1
                return message:sub(1, s - 1) .. repl .. message:sub(e + 1), ...
            end)
        if not ok then n = -1; break end
    end
    if n < 0 and zone and OMQ.Print then OMQ:Print(key .. ": " .. zone) end
    return n
end

----------------------------------------------------------------------
-- the click on [Where?]: /who for that name
----------------------------------------------------------------------
-- a game text ("%s ... %d") as a Lua pattern
local function pattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("|4[^;]*;", "\001")                       -- the game's singular/plural part
    p = p:gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
    p = p:gsub("%%%%%d*%%?%$?s", "(.-)"):gsub("%%%%%d*%%?%$?d", "(%%d+)")
    p = p:gsub("\001", ".-")
    return "^" .. p .. "$"
end
Z.Pattern = pattern

function Z.Who(key)
    key = base(key)
    if not key then return false end
    local z = Z.Lookup(key)
    if z then Z.Resolve(key, z); return true end
    if now() - lastWho < Z.WHO_GAP then
        if OMQ.Print then OMQ:Print(german() and "Einen Moment, das Spiel erlaubt /who nur alle paar Sekunden." or "One moment, the game allows /who only every few seconds.") end
        return false
    end
    if not (C_FriendList and C_FriendList.SendWho) then return false end
    lastWho = now()
    who = { name = key, t = now() }
    local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Chat
    local ok = pcall(C_FriendList.SendWho, 'n-"' .. key .. '"', origin)
    if not ok then who = nil; return false end
    if C_Timer and C_Timer.After then
        C_Timer.After(Z.WHO_WAIT, function()
            if who and who.name == key and now() - who.t >= Z.WHO_WAIT - 0.5 then who = nil; if pending[key] then Z.Resolve(key, nil) end end
        end)
    end
    return true
end
function Z._Who() return who end

function Z.OnWhoList()
    if not who or now() - who.t > Z.WHO_WAIT then return false end
    if not (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo) then return false end
    local ok, num = pcall(C_FriendList.GetNumWhoResults)
    if not ok or type(num) ~= "number" or isSecret(num) then return false end
    local key = who.name
    for i = 1, num do
        local okI, info = pcall(C_FriendList.GetWhoInfo, i)
        if okI and type(info) == "table" and base(info.fullName) == key and str(info.area) then
            who = nil
            Z.Note(key, info.area, "who")
            return true
        end
    end
    return false
end

-- the /who answer in the chat ("[Name]: Level 20 ... - Zone"): read and hidden while my /who runs
local function whoLineZone(msg, key)
    local plain = msg:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local name = plain:match("^%[?([^%]:]+)%]?:")
    if base(name) ~= key then return nil end
    return plain:match("^.* %- (.-)%s*$")
end
Z.WhoLineZone = whoLineZone

local function systemFilter(_, event, msg, ...)
    if not who or isSecret(msg) or type(msg) ~= "string" then return false end
    if now() - who.t > Z.WHO_WAIT then who = nil; return false end
    local key = who.name
    local zone = whoLineZone(msg, key)
    if zone and zone ~= "" then
        who.done = true
        Z.Note(key, zone, "who")
        return true
    end
    local p = pattern(_G.WHO_NUM_RESULTS)
    if p and msg:match(p) then
        if not who.done and pending[key] then Z.Resolve(key, nil) end
        who = nil
        return true
    end
    return false
end
Z.SystemFilter = systemFilter

function Z.OnLink(link)
    if type(link) ~= "string" then return false end
    local name = link:match("^addon:" .. ADDON .. ":" .. Z.LINK_TYPE .. ":(.+)$")
    if not name then return false end
    Z.Who(name)
    return true
end

----------------------------------------------------------------------
-- the hidden OMQ question and answer
----------------------------------------------------------------------
local function onAsk(fields, sender, channel)
    if channel ~= "WHISPER" or not Z.WhisperOn() then return end
    local key = base(sender)
    if not (key and whispered[key] and now() - whispered[key] <= Z.REPLY_WINDOW) then return end
    local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local name = mapName(id) or (GetRealZoneText and str(GetRealZoneText())) or ""
    sendHidden("WA", sender, (type(id) == "number" and not isSecret(id)) and id or "", name)
end

local function onAnswer(fields, sender, channel)
    if channel ~= "WHISPER" then return end
    local key = base(sender)
    if not (key and asked[key] and now() - asked[key] <= Z.REPLY_WINDOW) then return end
    asked[key] = nil
    local zone = mapName(tonumber(fields[1] or "")) or str(fields[2])
    if zone then Z.Note(key, zone, "omq") end
end
Z._OnAsk, Z._OnAnswer = onAsk, onAnswer

function Z.OnWhisperSent(target)
    local key = base(target)
    if key then whispered[key] = now() end
end

----------------------------------------------------------------------
-- events
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED",
                     "WHO_LIST_UPDATE", "CHAT_MSG_WHISPER_INFORM" }) do
    pcall(frame.RegisterEvent, frame, e)
end
frame:SetScript("OnEvent", function(_, event, a1, a2)
    local ok, err = pcall(function()
        if event == "ADDON_LOADED" then
            if a1 == "Blizzard_GroupFinder_VanillaStyle" then Z.HookBrowser() end
        elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            if Z.WhisperOn() or Z.BrowserOn() then Z.ScanResults() end
        elseif event == "WHO_LIST_UPDATE" then
            Z.OnWhoList()
        elseif event == "CHAT_MSG_WHISPER_INFORM" then
            if not isSecret(a2) then Z.OnWhisperSent(a2) end
        end
    end)
    if not ok and OMQ.Error then OMQ:Error("player zone " .. event, err) end
end)

OMQ:RegisterMessage("WQ", onAsk)
OMQ:RegisterMessage("WA", onAnswer)

OMQ:On("READY", function()
    Z.HookBrowser()
    if ChatFrame_AddMessageEventFilter then
        pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_WHISPER", filter)
        pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_SYSTEM", systemFilter)
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link) Z.OnLink(link) end, Z)
    end
end)

OMQ:RegisterCommand("where", function(arg)
    arg = str(arg)
    if arg == "scan" then
        OMQ:Print(("zones learned from the Dungeon Browser: %d"):format(Z.ScanResults()))
        return
    end
    if arg then
        local z, src = Z.Lookup(arg)
        OMQ:Print(base(arg) .. ": " .. (z and (z .. " (" .. tostring(src) .. ")") or "unknown - click [Where?] in a whisper of him"))
        return
    end
    local rows = {}
    for k, c in pairs(cache) do
        if now() - c.t <= Z.KEEP then rows[#rows + 1] = ("%s: %s (%s)"):format(k, c.zone, c.src or "?") end
    end
    table.sort(rows)
    OMQ:Print(("known zones (last 10 minutes): %d"):format(#rows))
    for i = 1, math.min(#rows, 30) do print("  " .. rows[i]) end
end, "where a player is: /omq where [name], /omq where scan reads the Dungeon Browser results")
