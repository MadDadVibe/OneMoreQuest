-- One More Quest: mouse wheel test for auction house + mailbox (probe, decision 807; route, fix 809)
-- MadDadVibe wants to scan, buy, post and empty the mailbox with mouse wheel ticks only. This probe checks in the game
-- what one tick can do, before the full mode is built. While "/omq wheeltest" is on, every wheel-down tick does the
-- next step of a route, through an override binding (one tick = one Blizzard action, nothing runs on its own).
-- The route is a comma list (/omq wheeltest route ...); each item becomes steps:
--   <NPC name>  -> target it (secure macro button: /cleartarget + /target <name>, partial names work in DE and EN),
--                  then interact (the game's INTERACTTARGET binding; with Click-to-Move on, the character walks there)
--   stop        -> one tap of "move forward" (MOVEFORWARD binding): ends a Click-to-Move walk where it is
--   mailbox     -> clear the target (/cleartarget), then interact: opens the soft interact target (the mailbox the
--                  character faces)
-- Default route (MadDadVibe 2026-11-30): Jyn Stonehoof, Bulrug, Atepa, Rikno Noragg, stop, mailbox, Rikno Noragg.
-- The stop is a tick of its own: an addon may not stop the walk by itself after a time.
-- Each step writes a line (chat + OMQDB.wheelLog): the step, the target, the soft interact target, what opened,
-- the map position. Click-to-Move (autointeract) and the interact soft target (softTargetInteract = 3) are switched
-- on while the test runs and set back when it ends. Bindings only change out of combat.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local W = {}
OMQ.WheelTrade = W

W.KEY = "MOUSEWHEELDOWN"
W.DEFAULT_ROUTE = "Jyn Stonehoof, Bulrug, Atepa, Rikno Noragg, stop, mailbox, Rikno Noragg"
W.LOG_MAX = 60
W.on, W.step, W.opened = false, 1, nil
W.steps = {}
local owner, targetBtn, clearBtn
local saved = nil                                        -- CVar values before the test

local function cvarGet(name)
    local f = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not f then return nil end
    local ok, v = pcall(f, name)
    return ok and v or nil
end
local function cvarSet(name, value)
    local f = (C_CVar and C_CVar.SetCVar) or SetCVar
    if f and value ~= nil then pcall(f, name, tostring(value)) end
end
local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function unitName(unit)
    if not (UnitExists and UnitExists(unit)) then return "-" end
    local n = UnitName and UnitName(unit)
    return plain(n) and tostring(n) or "?"
end
local function combat() return InCombatLockdown and InCombatLockdown() or false end

-- a name may not break out of the macro line
function W.SafeName(n)
    if type(n) ~= "string" then return false end
    n = n:gsub("^%s+", ""):gsub("%s+$", "")
    if n == "" or #n > 60 then return false end
    return n:find("[%c;/\\|%[%]]") == nil
end

function W.Route()
    local o = OMQ.db and OMQ.db.options and OMQ.db.options.wheelRoute
    if type(o) == "string" and o ~= "" then return o end
    return W.DEFAULT_ROUTE
end
-- the route text -> steps; nil and the bad item when an item can not be used
function W.Parse(text)
    local steps = {}
    for item in (text or ""):gmatch("[^,]+") do
        item = item:gsub("^%s+", ""):gsub("%s+$", "")
        local low = item:lower()
        if low == "stop" then steps[#steps + 1] = { kind = "stop" }
        elseif low == "mailbox" or low == "briefkasten" then
            steps[#steps + 1] = { kind = "clear" }
            steps[#steps + 1] = { kind = "interact", what = "mailbox" }
        elseif W.SafeName(item) then
            steps[#steps + 1] = { kind = "target", name = item }
            steps[#steps + 1] = { kind = "interact", what = item }
        else return nil, item end
    end
    if #steps == 0 then return nil, text end
    return steps
end
function W.Describe(steps)
    local t = {}
    for i, s in ipairs(steps) do
        t[#t + 1] = ("%d %s"):format(i, s.kind == "target" and ("target " .. s.name) or s.kind == "interact" and ("interact (" .. s.what .. ")")
            or s.kind == "clear" and "clear target" or "stop walking")
    end
    return table.concat(t, ", ")
end

function W.Where()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    local x, y
    if pos and pos.GetXY then x, y = pos:GetXY() end
    if plain(x) and plain(y) then return ("map %s %.2f %.2f"):format(tostring(map), x * 100, y * 100) end
    return "map " .. tostring(map)
end

function W.Log(what)
    local db = OMQ.db
    if not db then return end
    db.wheelLog = db.wheelLog or {}
    local line = ("%s step %s: %s | target %s | soft %s | %s"):format(date and date("%H:%M:%S") or "?", tostring(W.step), what,
        unitName("target"), unitName("softinteract"), W.Where())
    table.insert(db.wheelLog, line)
    while #db.wheelLog > W.LOG_MAX do table.remove(db.wheelLog, 1) end
    OMQ:Print("wheel test: " .. line)
end

local function makeButtons()
    if targetBtn then return end
    owner = CreateFrame("Frame", "OneMoreQuestWheelTrade", UIParent)
    local function mk(name, macro, kind)
        local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", macro)
        b:Hide()
        b:SetScript("PostClick", function(_, _, down)
            if down == false then return end             -- a key binding sends down and up: one step per tick
            W.Done(kind)
        end)
        return b
    end
    targetBtn = mk("OneMoreQuestWheelTarget", "/cleartarget", "target")
    clearBtn = mk("OneMoreQuestWheelClear", "/cleartarget", "clear")
end

-- the binding for the current step
function W.Bind()
    if combat() or not owner then return false end
    ClearOverrideBindings(owner)
    if not W.on then return true end
    local s = W.steps[W.step]
    if s.kind == "target" then
        targetBtn:SetAttribute("macrotext", "/cleartarget\n/target " .. s.name)
        SetOverrideBindingClick(owner, true, W.KEY, "OneMoreQuestWheelTarget")
    elseif s.kind == "clear" then SetOverrideBindingClick(owner, true, W.KEY, "OneMoreQuestWheelClear")
    elseif s.kind == "stop" then SetOverrideBinding(owner, true, W.KEY, "MOVEFORWARD")
    else SetOverrideBinding(owner, true, W.KEY, "INTERACTTARGET") end
    return true
end

-- a step was done by a tick: write what happened, bind the next step
function W.Done(kind)
    if not W.on then return end
    local s = W.steps[W.step]
    if not s or s.kind ~= kind then return end
    W.Log(kind == "target" and ("targeted '" .. s.name .. "'") or kind == "clear" and "target cleared"
        or kind == "stop" and "walk stopped" or ("interact pressed (" .. s.what .. ")"))
    W.step = W.step % #W.steps + 1
    W.Bind()
end

-- what the interaction opened comes as an event a moment later
function W.OnEvent(event)
    if not W.on then return end
    if event == "PLAYER_REGEN_ENABLED" then W.Bind(); return end
    local what = ({ AUCTION_HOUSE_SHOW = "auction house opened", AUCTION_HOUSE_CLOSED = "auction house closed",
        MAIL_SHOW = "mailbox opened", MAIL_CLOSED = "mailbox closed", GOSSIP_SHOW = "talk window opened",
        MERCHANT_SHOW = "vendor opened" })[event]
    if what then W.opened = what; W.Log(what) end
end

function W.Start()
    if combat() then OMQ:Print("wheel test: not in combat."); return false end
    local steps, bad = W.Parse(W.Route())
    if not steps then OMQ:Print("wheel test: the route item '" .. tostring(bad) .. "' can not be used."); return false end
    makeButtons()
    W.steps = steps
    saved = { autointeract = cvarGet("autointeract"), softTargetInteract = cvarGet("softTargetInteract") }
    cvarSet("autointeract", 1)
    cvarSet("softTargetInteract", 3)
    W.on, W.step = true, 1
    W.Bind()
    if OMQ.AuctionHelper and OMQ.AuctionHelper.UpdateWheel then pcall(OMQ.AuctionHelper.UpdateWheel) end
    OMQ:Print("wheel test ON: each wheel-down tick does the next step: " .. W.Describe(steps)
        .. ". Click-to-Move and the interact soft target are on until '/omq wheeltest' again.")
    return true
end

function W.Stop()
    if combat() then OMQ:Print("wheel test: ends after combat - try again then."); return false end
    W.on = false
    if owner then ClearOverrideBindings(owner) end
    if saved then
        cvarSet("autointeract", saved.autointeract)
        cvarSet("softTargetInteract", saved.softTargetInteract)
        saved = nil
    end
    if OMQ.AuctionHelper and OMQ.AuctionHelper.UpdateWheel then pcall(OMQ.AuctionHelper.UpdateWheel) end
    OMQ:Print("wheel test OFF: mouse wheel and settings are back. '/omq wheeltest log' shows the steps.")
    return true
end

function W.On() return W.on end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "GOSSIP_SHOW", "MERCHANT_SHOW",
    "PLAYER_REGEN_ENABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    local ok, err = pcall(W.OnEvent, event)
    if not ok then OMQ:Error("wheel test", err) end
end)

-- the INTERACTTARGET binding runs C_PlayerInteractionManager.InteractUnit, MOVEFORWARD runs MoveForwardStart:
-- post-hooks tell that the tick happened
OMQ:On("READY", function()
    if C_PlayerInteractionManager and C_PlayerInteractionManager.InteractUnit and hooksecurefunc then
        hooksecurefunc(C_PlayerInteractionManager, "InteractUnit", function()
            local ok, err = pcall(W.Done, "interact")
            if not ok then OMQ:Error("wheel test", err) end
        end)
    end
    if MoveForwardStart and hooksecurefunc then
        hooksecurefunc("MoveForwardStart", function()
            local ok, err = pcall(W.Done, "stop")
            if not ok then OMQ:Error("wheel test", err) end
        end)
    end
end)

OMQ:RegisterCommand("wheeltest", function(arg)
    arg = arg or ""
    local cmd, rest = arg:match("^(%S*)%s*(.-)$")
    if cmd == "log" then
        local log = OMQ.db and OMQ.db.wheelLog or {}
        if #log == 0 then OMQ:Print("wheel test: no steps yet.") end
        for _, l in ipairs(log) do OMQ:Print(l) end
    elseif cmd == "route" then
        if rest == "" then OMQ:Print("wheel test route: " .. W.Route()); return end
        if rest == "reset" then OMQ.db.options.wheelRoute = nil; OMQ:Print("wheel test route: " .. W.Route()); return end
        local steps, bad = W.Parse(rest)
        if not steps then OMQ:Print("wheel test: the route item '" .. tostring(bad) .. "' can not be used."); return end
        OMQ.db.options.wheelRoute = rest
        OMQ:Print("wheel test route: " .. rest .. (W.on and " (used from the next '/omq wheeltest')" or ""))
    elseif W.on then W.Stop()
    else W.Start() end
end, "wheeltest [log | route <NPC, NPC, stop, mailbox, ...> | route reset] - test: auction house and mailbox with mouse wheel ticks", true)
