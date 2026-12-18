-- One More Quest: roll view (decision 869)
-- The need/greed/disenchant/pass lines and the roll numbers of group loot are hidden in the chat and shown in a
-- small view on the left instead: one card per item (icon with the item tooltip, time left, my roll, the highest
-- roll, green when I am in front) and a +/- button that lists every roll. Several items at once = several cards.
-- The winner line ("X won: item", "Everyone passed on: item") stays in the chat; a finished card stays 30 s
-- grey and goes away. Decision 870 (v1.42.0): the card has Need / Greed / Pass buttons (RollOnLoot, no disenchant on
-- Forever), a time bar and OMQ's upgrade arrow; the game's own roll window is hidden while the view is on.
-- Lines are read with the game's own text templates (LOOT_ROLL_*), so German and English clients both work.
-- Move mode: drag the item icon (left mouse, Shift + left as asked by MadDadVibe works too).
-- Decision 913: a new item first pops up as a big icon with a quality border in the screen middle, then glides onto the card.
-- Decision 929 (MadDadVibe): the whole card takes the same clicks as the big icon while I may still choose (left = Need,
-- right = Greed, Shift + right = Pass); Shift/Ctrl + left on the item icon still links / tries it on. Option
-- "Roll buttons on the cards" (options.lootRollButtons, default on) shows or hides the three small buttons.
-- Decision 930 (MadDadVibe): every finished roll is kept; fix 931: for good, everywhere, with place and date
-- (OMQ.db.lootRollLog[guid], newest first, at most L.HIST_MAX). Shift + left click on the round group icon opens the
-- rolls of the current/last place again as grey cards (newest first) and closes them again; right click on a grey card
-- (not its icon) closes that card.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local L = {}
OMQ.LootRolls = L

L.KEEP = 30              -- seconds a finished card stays (grey)
L.LATE = 120             -- seconds after the roll time a card without winner ends by itself
L.NO_TIME = 300          -- the same for a card that started from a chat line (no roll time known)
L.WIDTH = 330
L.MAX_ROWS = 20          -- rows of the open list, more = "... and N more"
L.ROW_TOP = 49           -- first row of the open list below the card top
L.BTN = 33               -- roll button size (fix 874: 25 % smaller than 44, inside the card left of +/-)
L.BUTTONS = {            -- roll type for RollOnLoot, texture, tooltip
    { 1, "Interface\\Buttons\\UI-GroupLoot-Dice-Up", "Need" },
    { 2, "Interface\\Buttons\\UI-GroupLoot-Coin-Up", "Greed" },
    { 0, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Pass" },
}
-- decision 877: a new card appears in the screen middle at 150 %, waits a moment, then glides to its place while it
-- shrinks to 100 %. Decision 913 (v1.61.0, MadDadVibe): only the item icon pops up first, very big, with a border in
-- the item's quality colour; it stays L.FLY_HOLD seconds in the middle, then glides left and shrinks onto the card's
-- icon, and only then the finished card appears (plain frames only, nothing secure, also fine in a fight)
L.POP_SIZE = 128         -- icon size in the middle (the card icon is L.ICON)
L.POP_BORDER = 5         -- quality border at full size, shrinks with the icon
L.POP_IN = 0.25          -- seconds of the pop (grows with a small overshoot)
L.POP_GAP = 24           -- space between icons of several items that drop at once
L.ICON = 34
L.FLY_HOLD = 2.0         -- seconds in the middle
L.FLY_TIME = 1.0         -- seconds of the way to its place
L.CLICK_WAIT = 0.5       -- fix 928: seconds after the big icon appears before a click rolls (hover does not matter)
L.CLICK_WAIT_RIGHT = 1.0 -- fix 935 (MadDadVibe): right clicks (Greed, Shift + right = Pass) wait 1 s, left clicks stay at 0.5 s
L.PRIO = { need = 3, greed = 2, de = 2, pass = 0 }
L.WORD = { need = "Need", greed = "Greed", de = "Disenchant", pass = "Pass" }

local entries = {}       -- oldest first
local moveMode = false
local holder
local cards = {}

local function str(x) return type(x) == "string" and not (issecretvalue and issecretvalue(x)) end
local function now() return GetTime and GetTime() or 0 end

local function fmt(name, ...)
    local f = _G[name]
    if not str(f) then return nil end
    local ok, s = pcall(string.format, f, ...)
    return ok and s or nil
end

function L.Enabled()
    return not (OMQ.db and OMQ.db.options and OMQ.db.options.lootRolls == false)
end

-- decision 929: the three small Need / Greed / Pass buttons on the card (default on)
function L.ButtonsShown()
    return not (OMQ.db and OMQ.db.options and OMQ.db.options.lootRollButtons == false)
end

L.HINT_CLICKS = "Left click: Need   Right click: Greed   Shift + right click: Pass"
L.HINT_CLOSE = "Right click: close"
L.HIST_MAX = 5000        -- fix 931: rolls kept for good per character (the oldest drop out)
L.HIST_SHOW = 15         -- grey cards opened at once (newest)

----------------------------------------------------------------------
-- Decision 930 / fix 931: every finished roll is kept for good; the group icon opens the current/last place
----------------------------------------------------------------------
-- where I am: dungeon/raid by instance id, outside by zone; second value = name to show
function L.PlaceKey()
    if GetInstanceInfo then
        local ok, name, kind, _, _, _, _, _, iid = pcall(GetInstanceInfo)
        if ok and (kind == "party" or kind == "raid") then return "i:" .. tostring(iid or name), str(name) and name or nil end
    end
    local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil
    if not str(z) or z == "" then z = "?" end
    return "z:" .. z, z
end

-- the kept list of this character, newest first (OMQ.db.lootRollLog[guid]); the v1.70.0 store moves over once
function L.History()
    if not OMQ.db then return nil end
    local me = (UnitGUID and UnitGUID("player")) or "?"
    OMQ.db.lootRollLog = type(OMQ.db.lootRollLog) == "table" and OMQ.db.lootRollLog or {}
    local old = OMQ.db.lootRollHist
    if type(old) == "table" and type(old.list) == "table" and old.guid and not OMQ.db.lootRollLog[old.guid] then
        for _, x in ipairs(old.list) do x.place = x.place or ("i:" .. tostring(old.inst)) end
        OMQ.db.lootRollLog[old.guid] = old.list
    end
    OMQ.db.lootRollHist = nil
    local list = OMQ.db.lootRollLog[me]
    if type(list) ~= "table" then list = {}; OMQ.db.lootRollLog[me] = list end
    return list
end

local function copy(t)
    local o = {}
    for k, v in pairs(t) do o[k] = type(v) == "table" and copy(v) or v end
    return o
end

-- a finished card goes into the kept list (once), with place and date
function L.Remember(e)
    if type(e) ~= "table" or e.snap or e.hist or e.test or e.sample or not str(e.link) then return nil end
    local list = L.History()
    if not list then return nil end
    local place, where = L.PlaceKey()
    local s = { place = place, where = where, link = e.link, key = e.key, rolls = copy(e.rolls), order = copy(e.order), winner = e.winner,
                winHow = e.winHow, winNum = e.winNum, allPassed = e.allPassed, ended = e.ended,
                t = (time and time()) or 0 }
    e.snap = s
    table.insert(list, 1, s)                     -- newest first
    while #list > L.HIST_MAX do table.remove(list) end
    return s
end

function L.HistoryOpen()
    for _, e in ipairs(entries) do if e.hist then return true end end
    return false
end

-- Shift + left click on the group icon: open all kept rolls as grey cards, or close them again
function L.ToggleHistory()
    if L.HistoryOpen() then
        for i = #entries, 1, -1 do if entries[i].hist then table.remove(entries, i) end end
        L.Render()
        return false
    end
    local list = L.History() or {}
    local place = list[1] and list[1].place      -- the current/last place: the newest rolls of one place in a row
    local live = {}
    for _, e in ipairs(entries) do if e.snap then live[e.snap] = true end end
    local n = 0
    for _, s in ipairs(list) do
        if n >= L.HIST_SHOW or s.place ~= place then break end
        if not live[s] then
            local e = copy(s)
            e.rolls, e.order = e.rolls or {}, e.order or {}
            e.hist, e.done, e.t0 = true, now(), now()
            entries[#entries + 1] = e
            n = n + 1
        end
    end
    if n == 0 and OMQ.Print then OMQ:Print("Roll view: no finished rolls yet") end
    L.Render()
    return n > 0
end

-- right click on a grey card: that card goes
function L.Dismiss(e)
    if type(e) ~= "table" or not e.done or e.sample then return false end
    for i = #entries, 1, -1 do if entries[i] == e then table.remove(entries, i) end end
    L.Render()
    return true
end

----------------------------------------------------------------------
-- Parsing the chat lines
----------------------------------------------------------------------
-- which template means what; captures are told apart by their content (link, number, name), so the
-- order of the arguments in a translated template (%2$s ...) does not matter
L.TEMPLATES = {
    { "LOOT_ROLL_NEED", "choice", "need" }, { "LOOT_ROLL_GREED", "choice", "greed" },
    { "LOOT_ROLL_DISENCHANT", "choice", "de" }, { "LOOT_ROLL_PASSED", "choice", "pass" },
    { "LOOT_ROLL_PASSED_AUTO", "choice", "pass" }, { "LOOT_ROLL_PASSED_AUTO_FEMALE", "choice", "pass" },
    { "LOOT_ROLL_NEED_SELF", "choice", "need", true }, { "LOOT_ROLL_GREED_SELF", "choice", "greed", true },
    { "LOOT_ROLL_DISENCHANT_SELF", "choice", "de", true }, { "LOOT_ROLL_PASSED_SELF", "choice", "pass", true },
    { "LOOT_ROLL_PASSED_SELF_AUTO", "choice", "pass", true },
    { "LOOT_ROLL_ROLLED_NEED", "roll", "need" }, { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "roll", "need" },
    { "LOOT_ROLL_ROLLED_GREED", "roll", "greed" }, { "LOOT_ROLL_ROLLED_DE", "roll", "de" },
    { "LOOT_ROLL_WON", "won" }, { "LOOT_ROLL_YOU_WON", "won", nil, true },
    { "LOOT_ROLL_WON_NO_SPAM_NEED", "won", "need" }, { "LOOT_ROLL_WON_NO_SPAM_GREED", "won", "greed" },
    { "LOOT_ROLL_WON_NO_SPAM_DE", "won", "de" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "won", "need", true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "won", "greed", true },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "won", "de", true },
    { "LOOT_ROLL_ALL_PASSED", "allpass" },
}
L.HIDE = { choice = true, roll = true }      -- what leaves the chat; won/allpass stay (MadDadVibe point 1)

function L.ToPattern(fmt)
    if not str(fmt) or fmt == "" then return nil end
    local p = fmt:gsub("%%%d*%$?s", "\001"):gsub("%%%d*%$?d", "\002")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\001", "(.-)"):gsub("\002", "(%%d+)")
    return "^" .. p .. "$"
end

local pats
function L.Patterns()
    if pats then return pats end
    pats = {}
    for _, t in ipairs(L.TEMPLATES) do
        local fmt = _G[t[1]]
        local p = L.ToPattern(fmt)
        if p then pats[#pats + 1] = { p = p, kind = t[2], how = t[3], self = t[4], len = #fmt } end
    end
    -- the longest template first: "... + Role Bonus" before the plain roll, "automatically passed" before "passed"
    table.sort(pats, function(a, b) return a.len > b.len end)
    return pats
end
function L._ResetPatterns() pats = nil end

function L.CleanName(name)
    if not str(name) then return nil end
    local n = name:match("|Hplayer:([^|:]+)") or name
    n = n:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    n = n:gsub("^%s*%[", ""):gsub("%]%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    n = n:gsub("%-.*$", "")                   -- realm off
    return n ~= "" and n or nil
end

function L.Me()
    local n = UnitName and UnitName("player")
    return str(n) and n or "?"
end

-- one chat line -> { kind, how, who, num, link } or nil
function L.Parse(msg)
    if not str(msg) or not msg:find("|Hitem:", 1, true) then return nil end
    for _, t in ipairs(L.Patterns()) do
        local caps = { msg:match(t.p) }
        if caps[1] then
            local link, num, name
            for _, c in ipairs(caps) do
                if c:find("|Hitem:", 1, true) then link = c
                elseif c:match("^%d+$") then num = tonumber(c)
                else name = c end
            end
            if link then
                local who = t.self and L.Me() or L.CleanName(name)
                if t.kind == "allpass" or who then
                    return { kind = t.kind, how = t.how, who = who, num = num, link = link }
                end
            end
        end
    end
    return nil
end

-- item id + random suffix: the chat link and the roll window's link may differ in the other fields
function L.ItemKey(link)
    if not str(link) then return nil end
    local s = link:match("|Hitem:([^|]+)|h")
    if not s then return link end
    local f, i = {}, 0
    for part in (s .. ":"):gmatch("([^:]*):") do i = i + 1; f[i] = part end
    return (f[1] or "") .. ":" .. (f[7] or "")
end

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local function newEntry(link, rollID, seconds)
    -- items that drop together (within one second) pop up side by side and fly at the same time
    local t, slot = now(), 0
    for _, o in ipairs(entries) do
        if o.fly and math.abs(t - (o.flyGroup or o.fly)) < 1 then t = o.flyGroup or o.fly; slot = slot + 1 end
    end
    local e = { link = link, key = L.ItemKey(link), rollID = rollID, t0 = now(), dur = seconds,
                rolls = {}, order = {}, fly = t, flyGroup = t, flySlot = slot }
    entries[#entries + 1] = e
    return e
end

local function roll(e, who)
    local r = e.rolls[who]
    if not r then r = {}; e.rolls[who] = r; e.order[#e.order + 1] = who end
    return r
end

-- the open card of this item that still waits for this player's choice / number
local function findEntry(key, test)
    for _, e in ipairs(entries) do
        if not e.done and e.key == key and test(e) then return e end
    end
end

function L.Start(rollID, ms)
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    if not str(link) then return nil end
    for _, e in ipairs(entries) do if e.rollID == rollID and not e.done then return e end end
    -- a card the chat already started for the same item takes the roll id
    local key = L.ItemKey(link)
    for _, e in ipairs(entries) do
        if not e.done and not e.rollID and e.key == key then e.rollID = rollID; e.dur = (tonumber(ms) or 0) / 1000; L.Render(); return e end
    end
    local e = newEntry(link, rollID, (tonumber(ms) or 60000) / 1000)
    L.Render()
    return e
end

function L.OnMsg(msg)
    local x = L.Parse(msg)
    if not x then return nil end
    local key = L.ItemKey(x.link)
    if x.kind == "choice" then
        local e = findEntry(key, function(e) return not (e.rolls[x.who] and e.rolls[x.who].how) end) or newEntry(x.link)
        roll(e, x.who).how = x.how
    elseif x.kind == "roll" then
        local e = findEntry(key, function(e) local r = e.rolls[x.who]; return not (r and r.num) end) or newEntry(x.link)
        local r = roll(e, x.who)
        r.how, r.num = x.how, x.num
    elseif x.kind == "won" then
        local e = findEntry(key, function(e) return e.rolls[x.who] ~= nil end) or findEntry(key, function() return true end)
        if e then
            e.done, e.winner = now(), x.who
            local r = e.rolls[x.who]
            e.winHow, e.winNum = x.how or (r and r.how), x.num or (r and r.num)
            L.Remember(e)
        end
    elseif x.kind == "allpass" then
        local e = findEntry(key, function() return true end)
        if e then e.done, e.allPassed = now(), true; L.Remember(e) end
    end
    L.Render()
    return x
end

-- the best roll so far: { who, how, num } (only rolls with a number)
function L.Top(e)
    local best
    for _, who in ipairs(e.order) do
        local r = e.rolls[who]
        if r.num and r.how and r.how ~= "pass" then
            local p = L.PRIO[r.how] or 0
            if not best or p > best.p or (p == best.p and r.num > best.num) then
                best = { who = who, how = r.how, num = r.num, p = p }
            end
        end
    end
    return best
end

function L.IAmTop(e)
    local t = L.Top(e)
    if e.done then return e.winner == L.Me() end
    return t ~= nil and t.who == L.Me()
end

-- every roll, best first: need before greed/disenchant before pass before not chosen yet, then the number
function L.Sorted(e)
    local list = {}
    for _, who in ipairs(e.order) do
        local r = e.rolls[who]
        list[#list + 1] = { who = who, how = r.how, num = r.num, p = r.how and (L.PRIO[r.how] or 0) or -1 }
    end
    table.sort(list, function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        if (a.num or -1) ~= (b.num or -1) then return (a.num or -1) > (b.num or -1) end
        return a.who < b.who
    end)
    return list
end

function L.RollText(r)
    if not r or not r.how then return "-" end
    local t = L.WORD[r.how] or r.how
    if r.num then t = t .. " " .. r.num end
    return t
end

function L.Chosen(e)
    local n = 0
    for _, who in ipairs(e.order) do if e.rolls[who].how then n = n + 1 end end
    return n
end

local function groupSize()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    return (type(n) == "number" and n > 0) and n or nil
end

-- the three text lines of a card
function L.Lines(e)
    local me = L.Me()
    local mine = e.rolls[me]
    local you = "You: " .. (mine and L.RollText(mine) or "-")
    local top
    if e.allPassed then
        top = "Everyone passed"
    elseif e.done then
        if e.winner == me then top = "You won!"
        else top = "Won by " .. tostring(e.winner) .. (e.winHow and (" (" .. L.RollText({ how = e.winHow, num = e.winNum }) .. ")") or "") end
    else
        local t = L.Top(e)
        if t then
            top = "Top: " .. (t.who == me and "You" or t.who) .. " - " .. L.RollText(t)
        else
            local size = groupSize()
            top = "Chosen: " .. L.Chosen(e) .. (size and (" of " .. size) or "")
        end
    end
    return you, top
end

function L.TimeLeft(e)
    if e.done or not e.dur then return nil end
    local left = e.t0 + e.dur - now()
    if left <= 0 then return nil end
    return math.floor(left + 0.5)
end

-- cards whose time is over go away
function L.Tick()
    local t = now()
    local changed = false
    for i = #entries, 1, -1 do
        local e = entries[i]
        if e.hist then
            -- decision 930: opened kept rolls stay until closed
        elseif e.done and t - e.done >= L.KEEP then
            table.remove(entries, i); changed = true
        elseif not e.done and t - e.t0 > ((e.dur and e.rollID) and (e.dur + L.LATE) or L.NO_TIME) then
            e.done, e.ended = t, true; changed = true
            L.Remember(e)
        end
    end
    if changed or #entries > 0 then L.Render() end
end

-- may I still choose on this card (roll window of the game still open for it, no own choice yet)
function L.CanChoose(e)
    if not e or e.sample or e.done or e.closed or not (e.rollID or e.test) then return false end
    local mine = e.rolls[L.Me()]
    if (mine and mine.how) or e.picked then return false end
    return true
end

-- the game's own flags: { need = bool, greed = bool }; nil from the game = allowed
function L.Allowed(e)
    local ok = { need = true, greed = true }
    if e and e.rollID and GetLootRollItemInfo then
        local r = { pcall(GetLootRollItemInfo, e.rollID) }
        if r[1] then
            if r[7] == false then ok.need = false end
            if r[8] == false then ok.greed = false end
        end
    end
    return ok
end

-- a click on a roll button
function L.Choose(e, rollType)
    if not L.CanChoose(e) then return false end
    local allowed = L.Allowed(e)
    if rollType == 1 and not allowed.need then return false end
    if rollType == 2 and not allowed.greed then return false end
    if e.test then
        local m = fmt(L.TEST_TEMPLATE[rollType], e.link)
        if m then L.OnMsg(m) end
        return true
    end
    local f = RollOnLoot or (C_Loot and C_Loot.RollOnLoot)
    if not f then return false end
    f(e.rollID, rollType)
    e.picked = rollType                 -- buttons go at once; the chat line names the choice
    L.Render()
    return true
end

-- decision 929: a click on the card (or its item icon) while I may still choose: left = Need, right = Greed,
-- Shift + right = Pass; false = nothing done (move mode, already chosen, not allowed, other button)
function L.CardClick(e, button)
    if moveMode or type(e) ~= "table" or not L.CanChoose(e) then return false end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    local rollType
    if button == "LeftButton" and not shift then rollType = 1
    elseif button == "RightButton" then rollType = shift and 0 or 2 end
    if not rollType then return false end
    return L.Choose(e, rollType)
end

-- item tooltip of a card plus the click line while I may still choose
local function cardTip(owner, c)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if moveMode then
        GameTooltip:AddLine("Roll view", 1, 0.82, 0)
        GameTooltip:AddLine("Drag the icon to move the view", 0.7, 0.85, 1)
    else
        if c.entry and str(c.entry.link) and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(c.entry.link) end
        if L.CanChoose(c.entry) then GameTooltip:AddLine(L.HINT_CLICKS, 0.7, 0.85, 1)
        elseif owner == c and type(c.entry) == "table" and c.entry.done and not c.entry.sample then
            GameTooltip:AddLine(L.HINT_CLOSE, 0.7, 0.85, 1)
        end
    end
    GameTooltip:Show()
end

function L.OnCancel(rollID)
    for _, e in ipairs(entries) do if e.rollID == rollID then e.closed = true end end
    L.Render()
end

-- fix 934: Need/Greed on a bind-on-pickup item first asks in the game's own confirm window (CONFIRM_LOOT_ROLL). The
-- choice only counts once that is confirmed (then the chat line comes), so the card stays clickable: when the window is
-- closed with Cancel or Esc, the card still rolls (the game's roll window is hidden behind the view)
function L.OnConfirm(rollID)
    local any = false
    for _, e in ipairs(entries) do
        if e.rollID == rollID and not e.done and e.picked then e.picked = nil; any = true end
    end
    if any then L.Render() end
    return any
end

----------------------------------------------------------------------
-- The game's roll window: hidden while the view is on and has the card
----------------------------------------------------------------------
function L.HasCard(rollID)
    for _, e in ipairs(entries) do if e.rollID == rollID and not e.done then return true end end
    return false
end

-- fix 875: the game's roll frames are never hidden with Hide() any more. The game lets a frame leave its
-- GroupLootContainer only in GroupLootFrame_Remove, which skips hidden frames: a hidden frame kept its slot, the
-- container (a mouse-active button) stayed on screen, invisible, grew upwards with every roll over the middle of the
-- screen and caught the mouse (the camera could not be turned). Now the frame stays shown for the game, only
-- invisible (alpha 0) and without mouse, and the game removes it itself when the roll ends.
local muted = {}          -- game frame -> { [frame] = mouse was on }
local containerMouse      -- the container's mouse state before the first frame was muted

local function eachFrame(f, fn)
    fn(f)
    if f.GetChildren then
        for _, c in ipairs({ f:GetChildren() }) do eachFrame(c, fn) end
    end
end

local function anyMuted() return next(muted) ~= nil end

local function containerMute(on)
    local c = _G.GroupLootContainer
    if not (c and c.EnableMouse and c.IsMouseEnabled) then return end
    if on then
        if containerMouse == nil then containerMouse = c:IsMouseEnabled() and true or false end
        c:EnableMouse(false)
    elseif containerMouse ~= nil then
        if containerMouse then c:EnableMouse(true) end
        containerMouse = nil
    end
end

function L.MuteGameFrame(f)
    if not f or muted[f] then return end
    local saved = {}
    eachFrame(f, function(x)
        if x.EnableMouse and x.IsMouseEnabled then
            saved[x] = x:IsMouseEnabled() and true or false
            x:EnableMouse(false)
        end
    end)
    muted[f] = saved
    if f.SetAlpha then f:SetAlpha(0) end
    containerMute(true)
end

function L.UnmuteGameFrame(f)
    local saved = f and muted[f]
    if not saved then return end
    muted[f] = nil
    for x, on in pairs(saved) do if on then x:EnableMouse(true) end end
    if f.SetAlpha then f:SetAlpha(1) end
    if not anyMuted() then containerMute(false) end
end

function L.GameFrameMuted(f) return muted[f] ~= nil end

function L.UnmuteAll()
    for f in pairs(muted) do L.UnmuteGameFrame(f) end
    containerMute(false)
end

-- true when the game's window of a roll with a card is made invisible (it stays shown for the game)
function L.HideGameFrame(f)
    if not f then return false end
    local id = f.rollID
    if not (L.Enabled() and type(id) == "number" and L.HasCard(id)) then
        L.UnmuteGameFrame(f)
        return false
    end
    if f.IsShown and not f:IsShown() then return false end
    L.MuteGameFrame(f)
    return true
end

function L.HideGameFrames()
    local n = 0
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
        if L.HideGameFrame(_G["GroupLootFrame" .. i]) then n = n + 1 end
    end
    return n
end

local hooked = {}
function L.HookGameFrames()
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
        local f = _G["GroupLootFrame" .. i]
        if f and not hooked[f] and f.HookScript then
            hooked[f] = true
            f:HookScript("OnShow", function(self) L.HideGameFrame(self) end)
            -- the game took the frame away: it comes back visible for the next roll
            f:HookScript("OnHide", function(self) L.UnmuteGameFrame(self) end)
        end
    end
end

function L.Entries() return entries end
function L.Clear() entries = {}; L.Render() end

----------------------------------------------------------------------
-- Chat filter
----------------------------------------------------------------------
function L.Filter(_, _, msg)
    if not L.Enabled() or not str(msg) then return false end
    local x = L.Parse(msg)
    return (x and L.HIDE[x.kind]) and true or false
end

----------------------------------------------------------------------
-- Frames
----------------------------------------------------------------------
-- fix 876: Forever writes item links as "|cnIQ4:|Hitem...", without "|cffxxxxxx": the quality number gives the colour
-- (ITEM_QUALITY_COLORS / C_Item.GetItemQualityColor), the old 8-digit colour still works, else the roll's quality
function L.QualityColor(link, quality)
    local hex = str(link) and link:match("|c(%x%x%x%x%x%x%x%x)")
    if hex then return "|c" .. hex end
    local q = str(link) and tonumber(link:match("|cnIQ(%d+):")) or quality
    if type(q) == "number" then
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if c and str(c.hex) then return c.hex end
        local r, g, b
        if C_Item and C_Item.GetItemQualityColor then r, g, b = C_Item.GetItemQualityColor(q) end
        if not r and GetItemQualityColor then r, g, b = GetItemQualityColor(q) end
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
        end
    end
    return "|cffffffff"
end
-- quality of a roll from the game's roll info (4th value), nil without a roll id
function L.RollQuality(e)
    if not (e and e.rollID and GetLootRollItemInfo) then return nil end
    local ok, _, _, _, q = pcall(GetLootRollItemInfo, e.rollID)
    return (ok and type(q) == "number") and q or nil
end
local function qualityColor(link, quality) return L.QualityColor(link, quality) end

local function itemName(link)
    return str(link) and link:match("|h%[(.-)%]|h") or "?"
end

local function icon(e)
    if e.rollID and GetLootRollItemInfo then
        local tex = GetLootRollItemInfo(e.rollID)
        if tex then return tex end
    end
    local f = C_Item and C_Item.GetItemIconByID or GetItemIcon
    local id = str(e.link) and tonumber(e.link:match("item:(%d+)"))
    local tex = (f and id) and f(id) or nil
    return tex or 134400
end

function L.ApplyPosition()
    if not holder then return end
    holder:ClearAllPoints()
    local p = OMQ.db and OMQ.db.lootRollPos
    if p and p[1] == "TOPLEFT" then
        holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p[3], p[4])
    else
        holder:SetPoint("LEFT", UIParent, "LEFT", 30, 120)
    end
end

local function savePosition()
    if not holder then return end
    local left, top = holder:GetLeft(), holder:GetTop()
    if not (left and top) then return end
    local pl, pt = UIParent:GetLeft() or 0, UIParent:GetTop() or 0
    OMQ.db.lootRollPos = { "TOPLEFT", "TOPLEFT", left - pl, top - pt }
end

local function build()
    if holder then return end
    holder = CreateFrame("Frame", "OneMoreQuestLootRolls", UIParent)
    holder:SetSize(L.WIDTH, 10)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:SetFrameStrata("MEDIUM")
    L.ApplyPosition()
    holder:Hide()
end

local function makeCard(i)
    local c = CreateFrame("Frame", "OneMoreQuestLootRoll" .. i, holder, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetWidth(L.WIDTH)
    if c.SetBackdrop then
        c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    end
    local b = CreateFrame("Button", nil, c)
    b:SetSize(L.ICON, L.ICON)
    b:SetPoint("TOPLEFT", c, "TOPLEFT", 5, -5)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:RegisterForDrag("LeftButton")
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnDragStart", function() if moveMode then holder:StartMoving() end end)
    b:SetScript("OnDragStop", function() holder:StopMovingOrSizing(); savePosition(); L.ApplyPosition() end)
    b:SetScript("OnEnter", function(self) cardTip(self, c) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self, button)
        if moveMode or not (c.entry and str(c.entry.link)) then return end
        -- Shift/Ctrl + left: link into the chat / try it on (as before); every other click rolls (decision 929)
        local mod = (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
        if button ~= "RightButton" and mod then
            if HandleModifiedItemClick then HandleModifiedItemClick(c.entry.link) end
            return
        end
        L.CardClick(c.entry, button or "LeftButton")
    end)
    c.icon = b
    -- decision 929: the card itself takes the roll clicks (its buttons and +/- keep their own)
    c:SetScript("OnMouseUp", function(self, button)
        -- decision 930: right click on a grey card (not on its icon) closes it
        if button == "RightButton" and type(c.entry) == "table" and c.entry.done and not moveMode then L.Dismiss(c.entry); return end
        L.CardClick(c.entry, button)
    end)
    c:SetScript("OnEnter", function(self) cardTip(self, c) end)
    c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.name:SetPoint("TOPLEFT", b, "TOPRIGHT", 6, 0)
    c.name:SetPoint("RIGHT", c, "RIGHT", -44, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.time = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.time:SetPoint("TOPRIGHT", c, "TOPRIGHT", -24, -7)
    c.time:SetJustifyH("RIGHT")
    c.you = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.you:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
    c.you:SetJustifyH("LEFT")
    c.top = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.top:SetPoint("TOPLEFT", c.you, "BOTTOMLEFT", 0, -1)
    c.top:SetJustifyH("LEFT")
    local t = CreateFrame("Button", nil, c)
    t:SetSize(18, 18)
    t:SetPoint("TOPRIGHT", c, "TOPRIGHT", -3, -3)
    t.label = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t.label:SetPoint("CENTER")
    t:SetScript("OnClick", function()
        if c.entry then c.entry.open = not c.entry.open; L.Render() end
    end)
    t:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine((c.entry and c.entry.open) and "Hide the rolls" or "Show all rolls", 1, 1, 1)
        GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    c.toggle = t
    c.buttons = {}
    for k, def in ipairs(L.BUTTONS) do
        local rb = CreateFrame("Button", nil, c)
        rb:SetSize(L.BTN, L.BTN)
        rb:SetPoint("TOPRIGHT", c, "TOPRIGHT", -24 - (#L.BUTTONS - k) * (L.BTN + 2), -4)
        rb.tex = rb:CreateTexture(nil, "ARTWORK")
        rb.tex:SetAllPoints()
        rb.tex:SetTexture(def[2])
        local hl = rb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.2)
        rb.rollType, rb.word = def[1], def[3]
        rb:SetScript("OnClick", function(self) if self.allowed and c.entry then L.Choose(c.entry, self.rollType) end end)
        rb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.word, 1, 1, 1)
            if not self.allowed then GameTooltip:AddLine("The game does not allow it for this item", 1, 0.3, 0.3) end
            GameTooltip:Show()
        end)
        rb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c.buttons[k] = rb
    end
    local bar = CreateFrame("StatusBar", nil, c)
    bar:SetPoint("TOPLEFT", c, "TOPLEFT", 5, -42)
    bar:SetPoint("TOPRIGHT", c, "TOPRIGHT", -5, -42)
    bar:SetHeight(3)
    if bar.SetStatusBarTexture then bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8") end
    if bar.SetStatusBarColor then bar:SetStatusBarColor(1, 0.82, 0) end
    c.bar = bar
    c.rows = {}
    cards[i] = c
    return c
end

local function row(c, i)
    local r = c.rows[i]
    if r then return r end
    r = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -L.ROW_TOP - (i - 1) * 13)
    r:SetJustifyH("LEFT")
    c.rows[i] = r
    return r
end

local SAMPLE = { link = "|cff0070dd|Hitem:0|h[Roll view]|h|r", rolls = {}, order = {}, sample = true }

local function paint(c, e)
    c.entry = e
    local me = L.Me()
    local front = not e.sample and L.IAmTop(e)
    local grey = e.done and not e.sample
    c.icon.tex:SetTexture(e.sample and 134400 or icon(e))
    if c.icon.tex.SetDesaturated then c.icon.tex:SetDesaturated(grey and true or false) end
    c.name:SetText(e.sample and "Roll view - drag the icon" or (qualityColor(e.link, L.RollQuality(e)) .. itemName(e.link) .. "|r"))
    local left = L.TimeLeft(e)
    c.time:SetText(left and string.format("%d:%02d", math.floor(left / 60), left % 60) or "")
    -- roll buttons while I may still choose; the time and the name move left of them
    local choose = L.CanChoose(e)
    local allowed = choose and L.Allowed(e) or nil
    -- decision 929: the card catches the mouse only while I may choose; decision 930: a grey card too (right click closes)
    if c.EnableMouse then c:EnableMouse((choose or (e.done and not e.sample)) and true or false) end
    local showButtons = choose and L.ButtonsShown()
    for _, rb in ipairs(c.buttons) do
        if showButtons then
            rb.allowed = (rb.rollType == 1 and allowed.need) or (rb.rollType == 2 and allowed.greed) or rb.rollType == 0
            if rb.tex.SetDesaturated then rb.tex:SetDesaturated(not rb.allowed) end
            rb.tex:SetAlpha(rb.allowed and 1 or 0.4)
            rb:Show()
        else
            rb.allowed = false
            rb:Hide()
        end
    end
    local shift = showButtons and (#c.buttons * (L.BTN + 2)) or 0     -- time and name move left of the buttons
    c.time:ClearAllPoints()
    c.time:SetPoint("TOPRIGHT", c, "TOPRIGHT", -24 - shift, -7)
    c.name:ClearAllPoints()
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 6, 0)
    c.name:SetPoint("RIGHT", c, "RIGHT", -60 - shift, 0)
    if left and e.dur and e.dur > 0 then
        if c.bar.SetMinMaxValues then c.bar:SetMinMaxValues(0, e.dur) end
        if c.bar.SetValue then c.bar:SetValue(left) end
        c.bar:Show()
    else
        c.bar:Hide()
    end
    if not e.sample and OMQ.UpgradeArrows and OMQ.UpgradeArrows.Mark then pcall(OMQ.UpgradeArrows.Mark, c.icon, e.link) end
    if e.sample then
        c.you:SetText("You: Need 87"); c.top:SetText("Top: You - Need 87")
    else
        local you, top = L.Lines(e)
        c.you:SetText(you); c.top:SetText(top)
    end
    if front then c.you:SetTextColor(0.3, 1, 0.3) elseif grey then c.you:SetTextColor(0.6, 0.6, 0.6) else c.you:SetTextColor(1, 1, 1) end
    if grey then c.top:SetTextColor(0.75, 0.75, 0.75) else c.top:SetTextColor(1, 0.82, 0) end
    if c.SetBackdropColor then
        c:SetBackdropColor(0.05, 0.05, 0.05, grey and 0.55 or 0.8)
        if front then c:SetBackdropBorderColor(0.2, 1, 0.2, 1)
        elseif grey then c:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
        else c:SetBackdropBorderColor(0.64, 0.50, 0.21, 1) end
    end
    c.toggle.label:SetText(e.open and "-" or "+")
    if e.sample then c.toggle:Hide() else c.toggle:Show() end
    local n = 0
    if e.open and not e.sample then
        local list = L.Sorted(e)
        for i, r in ipairs(list) do
            if i > L.MAX_ROWS then
                n = n + 1
                local fs = row(c, n)
                fs:SetText("... and " .. (#list - L.MAX_ROWS) .. " more"); fs:SetTextColor(0.6, 0.6, 0.6); fs:Show()
                break
            end
            n = n + 1
            local fs = row(c, n)
            fs:SetText((r.how and L.RollText(r) or "not chosen yet") .. "  " .. (r.who == me and "You" or r.who))
            if r.who == me then fs:SetTextColor(0.3, 1, 0.3)
            elseif r.who == e.winner then fs:SetTextColor(1, 0.82, 0)
            elseif not r.how or r.how == "pass" then fs:SetTextColor(0.6, 0.6, 0.6)
            else fs:SetTextColor(1, 1, 1) end
            fs:Show()
        end
        if n == 0 then
            n = 1
            local fs = row(c, 1)
            fs:SetText("No rolls yet"); fs:SetTextColor(0.6, 0.6, 0.6); fs:Show()
        end
    end
    for i = n + 1, #c.rows do c.rows[i]:Hide() end
    c.h = L.ROW_TOP - 1 + n * 13 + (n > 0 and 4 or 0)
    c:SetHeight(c.h)
    c:Show()
end

function L.Render()
    if not holder then return end
    local list = entries
    if not L.Enabled() then list = {}; L.UnmuteAll() end
    if moveMode and #list == 0 then list = { SAMPLE } end
    -- every card sits at its own offset below the holder top (not chained to the card above), so a flying card
    -- does not pull the cards below it along
    local y = 0
    for i, e in ipairs(list) do
        local c = cards[i] or makeCard(i)
        paint(c, e)
        c.y = y
        L.Place(c)
        y = y + (c.h or 40) + 4
    end
    for i = #list + 1, #cards do
        local c = cards[i]
        c:Hide(); c.entry = nil; c.flying = false
        if type(c.pop) == "table" then c.pop:Hide() end
    end
    if #list > 0 then holder:Show() else holder:Hide() end
    L.FlyWatch()
end

----------------------------------------------------------------------
-- Entrance (decision 877)
----------------------------------------------------------------------
local function ease(p) return 1 - (1 - p) * (1 - p) * (1 - p) end   -- fast start, soft arrival

-- the share of the way done (0 = middle, 1 = at its place), nil = not flying (any more)
function L.FlyProgress(e, t)
    if type(e) ~= "table" or not e.fly or e.sample or moveMode then return nil end
    local dt = (e.hover or t or now()) - e.fly       -- fix 915: the mouse on the big icon holds it where it is
    if dt < 0 then dt = 0 end
    if dt >= L.FLY_HOLD + L.FLY_TIME then e.fly = nil; return nil end
    if dt <= L.FLY_HOLD then return 0 end
    return ease((dt - L.FLY_HOLD) / L.FLY_TIME)
end

-- fix 915: the mouse left the big icon: in the middle the flight starts now, on the way it goes on from there
function L.Release(e, t)
    if type(e) ~= "table" or not e.hover then return end
    t = t or now()
    if e.fly then
        local held = e.hover - e.fly
        if held < L.FLY_HOLD then e.fly = t - L.FLY_HOLD else e.fly = e.fly + (t - e.hover) end
    end
    e.hover = nil
    L.FlyWatch()
end

-- fix 916: a click on the big icon rolls; false = nothing done. Fix 928 (MadDadVibe): the first L.CLICK_WAIT s after
-- the icon appeared a click does nothing; after that every click counts at once, also right when the mouse comes on.
-- Fix 935: a right click waits L.CLICK_WAIT_RIGHT s instead
function L.PopClick(e, button, t)
    if type(e) ~= "table" or not e.fly or e.popDone then return false end
    t = t or now()
    local wait = button == "RightButton" and L.CLICK_WAIT_RIGHT or L.CLICK_WAIT
    if t - (e.t0 or e.fly) < wait then return false end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    local rollType
    if button == "LeftButton" and not shift then rollType = 1
    elseif button == "RightButton" then rollType = shift and 0 or 2 end
    if not rollType or not L.Choose(e, rollType) then return false end
    e.popDone = true                    -- chosen: the icon passing under the mouse does not stop again
    L.Release(e, t)
    if e.fly then
        local dt = t - e.fly
        if dt < L.FLY_HOLD then e.fly = t - L.FLY_HOLD end
    end
    return true
end

-- size share of the pop in its first moment: grows from half size with a small overshoot (ease out back)
function L.PopGrow(e, t)
    local dt = (t or now()) - ((type(e) == "table" and e.fly) or 0)
    if dt >= L.POP_IN then return 1 end
    if dt < 0 then dt = 0 end
    local k, c1 = dt / L.POP_IN - 1, 1.70158
    return 0.5 + 0.5 * (1 + (c1 + 1) * k * k * k + c1 * k * k)
end

-- red, green, blue of the item's quality colour (white when unknown)
function L.QualityRGB(link, quality)
    local r, g, b = L.QualityColor(link, quality):match("^|c%x%x(%x%x)(%x%x)(%x%x)")
    if not r then return 1, 1, 1 end
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

-- the big icon of a card: a square in the quality colour with the item icon inside
function L.PopFrame(c)
    if type(c.pop) == "table" then return c.pop end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("HIGH")
    -- fix 914 (MadDadVibe): hovering the big icon shows the item tooltip. Fix 915: while the mouse is on it the icon
    -- stays where it is; when the mouse leaves it glides off at once (in the middle: no rest of the 2 s wait)
    if f.EnableMouse then f:EnableMouse(true) end
    f:SetScript("OnEnter", function(self)
        local e = c.entry
        if type(e) == "table" and e.fly and not e.hover and not e.popDone then e.hover = now() end
        if not (GameTooltip and type(e) == "table" and str(e.link)) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(e.link) end
        GameTooltip:Show()
        self.tipShown = true
    end)
    -- fix 916 (MadDadVibe): from L.CLICK_WAIT s (right click: L.CLICK_WAIT_RIGHT, fix 935) after the icon appeared (fix 928) a click chooses: left = Need, right = Greed,
    -- Shift + right = Pass; the icon then glides to its card at once
    f:SetScript("OnMouseUp", function(self, button) L.PopClick(c.entry, button) end)
    f:SetScript("OnLeave", function(self)
        if self.tipShown and GameTooltip then GameTooltip:Hide() end
        self.tipShown = false
        L.Release(c.entry)
    end)
    -- the icon arrives and goes away under the mouse: its tooltip goes with it
    f:SetScript("OnHide", function(self)
        L.Release(c.entry)
        if self.tipShown and GameTooltip and (not GameTooltip.GetOwner or GameTooltip:GetOwner() == self) then GameTooltip:Hide() end
        self.tipShown = false
    end)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetAllPoints()
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f:Hide()
    c.pop = f
    return f
end

-- items of one drop side by side: how many fly in the group of this entry
local function groupCount(e)
    local n = 0
    for _, o in ipairs(entries) do if o.fly and o.flyGroup == e.flyGroup then n = n + 1 end end
    return math.max(n, 1)
end

-- the card at its place; while its entry flies only the big icon is seen, first in the screen middle, then on its
-- way to the card's icon (centre and size in UIParent units)
function L.Place(c, t)
    local e = c.entry
    local p = L.FlyProgress(e, t)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0 - (c.y or 0))
    local left, top = holder:GetLeft(), holder:GetTop()
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if not p or not (left and top and uw and uh) then
        if p then e.fly = nil end
        c.flying = false
        if type(c.pop) == "table" then c.pop:Hide() end
        c:Show()
        return
    end
    local n, slot = groupCount(e), e.flySlot or 0
    local sx = uw / 2 + (slot - (n - 1) / 2) * (L.POP_SIZE + L.POP_GAP)
    local sy = uh / 2
    local tx, ty = left + 5 + L.ICON / 2, top - (c.y or 0) - 5 - L.ICON / 2
    local cx, cy = sx + (tx - sx) * p, sy + (ty - sy) * p
    local size = (L.POP_SIZE + (L.ICON - L.POP_SIZE) * p) * (p == 0 and L.PopGrow(e, t) or 1)
    local border = math.max(1, L.POP_BORDER * size / L.POP_SIZE)
    local f = L.PopFrame(c)
    local r, g, b = L.QualityRGB(e.link, L.RollQuality(e))
    f.edge:SetColorTexture(r, g, b, 1)
    f.tex:SetTexture(icon(e))
    f.tex:ClearAllPoints()
    f.tex:SetPoint("TOPLEFT", f, "TOPLEFT", border, -border)
    f.tex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -border, border)
    f:ClearAllPoints()
    f:SetSize(size, size)
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    f:Show()
    c:Hide()
    c.flying = true
    c.flyX, c.flyY, c.flySize, c.flyBorder = cx, cy, size, border
    c.flyRGB = { r, g, b }
end

-- one step of every flying card; the driver runs only while a card flies
local driver
function L.FlyStep(t)
    local any = false
    for _, c in ipairs(cards) do
        if type(c.entry) == "table" and (c.flying or (c.entry.fly and not c.entry.sample)) then
            L.Place(c, t)
            if c.flying then any = true end
        end
    end
    return any
end

function L.FlyWatch()
    local any = false
    for _, c in ipairs(cards) do if type(c.entry) == "table" and c.flying then any = true end end
    if not any then if driver then driver:SetScript("OnUpdate", nil) end; return end
    driver = driver or CreateFrame("Frame")
    driver:SetScript("OnUpdate", function()
        if not L.FlyStep() then driver:SetScript("OnUpdate", nil) end
    end)
end

function L.Frames() return holder, cards end

----------------------------------------------------------------------
-- Test: two items, choices, numbers and winners with the game's own templates
----------------------------------------------------------------------

L.TEST_TEMPLATE = { [1] = "LOOT_ROLL_NEED_SELF", [2] = "LOOT_ROLL_GREED_SELF", [0] = "LOOT_ROLL_PASSED_SELF" }
L.TEST_ROLL = { need = "LOOT_ROLL_ROLLED_NEED", greed = "LOOT_ROLL_ROLLED_GREED" }

-- /omq rolls test: two cards with buttons (a click only writes the game's own line, nothing is rolled), the others
-- choose, after 7 s my choice is made for me if I did not click, after 9 s the numbers and the winner come
function L.Test()
    local me = L.Me()
    local function linkOf(id, fallback)
        local l
        if GetItemInfo then l = select(2, GetItemInfo(id)) end
        return str(l) and l or fallback
    end
    local a = linkOf(2140, "|cff1eff00|Hitem:2140::::::::1:::::::::|h[Test Sword]|h|r")
    local b = linkOf(4369, "|cff0070dd|Hitem:4369::::::::1:::::::::|h[Test Rifle]|h|r")
    local ea, eb = newEntry(a, nil, 12), newEntry(b, nil, 12)
    ea.test, eb.test = true, true
    L.Render()
    local function at(t, fn) if C_Timer and t > 0 then C_Timer.After(t, fn) else fn() end end
    local function line(name, ...) local m = fmt(name, ...); if m then L.OnMsg(m) end end
    at(0.5, function() line("LOOT_ROLL_NEED", "Karl", a) end)
    at(1, function() line("LOOT_ROLL_GREED", "Hans", a) end)
    at(2, function() line("LOOT_ROLL_PASSED", "Karl", b) end)
    at(2.5, function() line("LOOT_ROLL_GREED", "Hans", b) end)
    at(7, function()
        if not (ea.rolls[me] and ea.rolls[me].how) then L.Choose(ea, 1) end
        if not (eb.rolls[me] and eb.rolls[me].how) then L.Choose(eb, 2) end
    end)
    local nums = { [ea] = { me = 87, Karl = 91, Hans = 55 }, [eb] = { me = 64, Hans = 12 } }
    at(9, function()
        for _, e in ipairs({ ea, eb }) do
            for who, r in pairs(e.rolls) do
                local t = r.how and L.TEST_ROLL[r.how]
                local num = nums[e][who == me and "me" or who]
                if t and num then line(t, num, e.link, who) end
            end
            local top = L.Top(e)
            if not top then line("LOOT_ROLL_ALL_PASSED", e.link)
            elseif top.who == me then line("LOOT_ROLL_YOU_WON", e.link)
            else line("LOOT_ROLL_WON", top.who, e.link) end
        end
    end)
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("START_LOOT_ROLL")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:RegisterEvent("CANCEL_LOOT_ROLL")
pcall(ev.RegisterEvent, ev, "CONFIRM_LOOT_ROLL")       -- fix 934
ev:SetScript("OnEvent", function(_, event, a, b)
    if not L.Enabled() then return end
    if event == "START_LOOT_ROLL" then
        L.Start(a, b)
        L.HookGameFrames()
        L.HideGameFrames()
    elseif event == "CHAT_MSG_LOOT" then L.OnMsg(a)
    elseif event == "CANCEL_LOOT_ROLL" then L.OnCancel(a)
    elseif event == "CONFIRM_LOOT_ROLL" then L.OnConfirm(a) end
end)

local registered = false
OMQ:On("READY", function()
    build()
    L.HookGameFrames()
    if not registered and ChatFrame_AddMessageEventFilter then
        registered = true
        pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_LOOT", L.Filter)
    end
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() if #entries > 0 then L.Tick() end end) end
    L.Render()
end)

OMQ:On("MOVE_MODE", function(on)
    moveMode = on and true or false
    if not moveMode then savePosition() end
    L.Render()
end)

OMQ:RegisterCommand("rolls", function(arg)
    arg = arg or ""
    if arg == "reset" then
        if OMQ.db then OMQ.db.lootRollPos = nil end
        L.ApplyPosition()
        OMQ:Print("Roll view: position reset")
    elseif arg == "test" then
        L.Test()
    elseif arg == "clear" then
        L.Clear()
    else
        OMQ:Print("Roll view: " .. (L.Enabled() and "on" or "off") .. ", " .. #entries .. " item(s). /omq rolls test | reset | clear")
    end
end)
