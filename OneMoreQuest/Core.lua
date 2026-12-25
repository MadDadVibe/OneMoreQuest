-- One More Quest: Core
-- Namespace, event bus, saved variables, player identity.
local ADDON, OMQ = ...
OMQ = OMQ or {}
_G.OneMoreQuest = OMQ

OMQ.name = "One More Quest"
OMQ.version = "1.107.0"

-- the last bag to look into for what I carry: the reagent bag too, if the client has one (decision 272)
function OMQ.LastBag()
    local n = NUM_BAG_SLOTS or 4
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if type(reagent) == "number" and reagent > n then n = reagent end
    if type(NUM_TOTAL_EQUIPPED_BAG_SLOTS) == "number" and NUM_TOTAL_EQUIPPED_BAG_SLOTS > n then n = NUM_TOTAL_EQUIPPED_BAG_SLOTS end
    return n
end
OMQ.protocol = 1

----------------------------------------------------------------------
-- Defaults and saved variables
----------------------------------------------------------------------
local DEFAULTS = {
    minimap = { angle = 150, hidden = false },     -- default layout (decision 190)
    options = {
        questSync = true,
        autoShare = true,
        snoozeUntil = 0,
        buffOnlyAddon = false,
        tradeRep = false,            -- the Rep tab of the auction helper and the fill card, off by default (decision 722)
        tradeRepGoal = 6,            -- its goal standing: Honored (decision 722)
        rangeButtons = false,        -- red tint on out-of-range action buttons, off by default (decision 718)
        rangeDisplay = false,        -- distance bar to the target, off by default (decision 718)
        petSteps = false,            -- mute pet sounds while the own pet is out (decision 718)
        thornsPets = true,           -- Thorns also on group hunter pets and Voidwalkers (decision 715)
        thornsTank = true,           -- in dungeons and raids Thorns only on the tank(s) (decision 936)
        compare = true,
        needs = true,
        qtrack = true,               -- group quest tracker (decision 149)
        sound = false,               -- soft sounds, off by default (decision 185)
        master = { alerts = true, group = true, guidance = true, vendor = true, chat = true },
        chatWords = "",
        qol = { repair = true, junk = true, water = true, ammo = true, flight = true, openmail = true, closemail = false, reagentBag = true, quickSearch = true },
    },
    alerts = { enabled = {}, lenientRank = false },
    arrow = { threshold = 120, enabled = true, style = 1 },     -- style: decision 192
    guide = { bar = true, receive = true, share = true, sharePlaces = true, mapMarkers = true, markerIcon = 1, questGivers = false, rareMap = false, port = false },
    quests = { ignored = {}, titles = {} },
    mainIcon = {},                   -- the main icon of each icon bar, set by Shift + left click (check, run, guide)
    barOff = {},                     -- icons switched off in the Bars options tab: barOff[bar][id] = true (decision 922)
}

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function OMQ:InitDB()
    OMQDB = OMQDB or {}
    copyDefaults(DEFAULTS, OMQDB)
    self.db = OMQDB
end

----------------------------------------------------------------------
-- Main icon of an icon bar (check bar, run bar, guidance bar): Shift + left click on an icon makes it the
-- icon that is always shown and stands first; Shift + left click on the main icon again goes back to the
-- standard icon. One setting per bar for every character; an icon a character does not have (yet) falls
-- back to the standard icon.
----------------------------------------------------------------------
function OMQ:MainIcon(bar)
    local m = self.db and self.db.mainIcon
    return m and m[bar] or nil
end

function OMQ:SetMainIcon(bar, id)
    if not self.db then return end
    self.db.mainIcon = self.db.mainIcon or {}
    self.db.mainIcon[bar] = id
end

-- moves the bar's main icon to the front of list (items with .id); returns the list and the main id now
function OMQ:MainIconFirst(bar, list)
    local want = self:MainIcon(bar)
    if want then
        for i, it in ipairs(list) do
            if it.id == want then
                if i > 1 then table.remove(list, i); table.insert(list, 1, it) end
                return list, want
            end
        end
    end
    return list, list[1] and list[1].id
end

-- one Shift + left click on an icon: the new main icon, or back to the standard one when it already is the main
-- icon. Returns true when the click was a Shift click (then the bar does not run the icon's action).
function OMQ:MainIconClick(bar, id, current)
    if not (IsShiftKeyDown and IsShiftKeyDown()) then return false end
    if id == current then self:SetMainIcon(bar, nil) else self:SetMainIcon(bar, id) end
    return true
end

function OMQ:MainIconTip(tt, bar, id, current)
    if not tt then return end
    if id == current then
        if self:MainIcon(bar) == id then tt:AddLine("Shift-click: back to the standard main icon", 0.55, 0.75, 1) end
    else
        tt:AddLine("Shift-click: make this the main icon", 0.55, 0.75, 1)
    end
end

-- icons of the check, run and guidance bars switched off in the Bars options tab (decision 922): every icon is on
-- unless OMQDB.barOff[bar][id] is set. bar = "check", "run" or "guide"; dungeons are "d:<key>" in the run bar,
-- all profession trainers together "prof" in the guidance bar.
function OMQ:BarIconOn(bar, id)
    local o = self.db and self.db.barOff and self.db.barOff[bar]
    return not (o and o[id])
end

function OMQ:SetBarIcon(bar, id, on)
    if not self.db then return end
    self.db.barOff = self.db.barOff or {}
    self.db.barOff[bar] = self.db.barOff[bar] or {}
    self.db.barOff[bar][id] = (not on) and true or nil
    self:Fire("BAR_ICONS_CHANGED", bar)
end

-- the Progress Check leaves the check bar at level 60 unless that is switched off (decision 922)
function OMQ:ProgressHidden(level)
    level = tonumber(level) or (UnitLevel and tonumber((UnitLevel("player")))) or 1
    local o = self.db and self.db.options
    return level >= 60 and not (o and o.progressHide60 == false)
end

----------------------------------------------------------------------
-- Small event bus: modules talk through this, not through each other
----------------------------------------------------------------------
local handlers = {}

function OMQ:On(event, fn)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], fn)
end

function OMQ:Fire(event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then self:Error(event, err) end
    end
end

----------------------------------------------------------------------
-- Output helpers
----------------------------------------------------------------------
function OMQ:Print(msg)
    print("|cffe2b64bOne More Quest:|r " .. tostring(msg))
end

function OMQ:Error(where, err)
    -- Never spam; keep the last errors for /omq debug
    self.errors = self.errors or {}
    table.insert(self.errors, tostring(where) .. ": " .. tostring(err))
    if #self.errors > 20 then table.remove(self.errors, 1) end
end

----------------------------------------------------------------------
-- Auras. On the retail client the game hides auras from addons in a dungeon fight
-- ("Auras cannot be accessed when secret while tainted"): the call itself raises an error,
-- and many of those get the addon blocked. So every aura read goes through here:
-- OMQ.ReadAura(unit, index, filter) -> aura or nil, unreadable (true when it cannot be read now).
-- After a failed read no aura is touched for AURA_PAUSE seconds.
----------------------------------------------------------------------
local AURA_PAUSE = 5
local auraPauseUntil = -1
function OMQ.AurasHidden()
    if GetTime() < auraPauseUntil then return true end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, hidden = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and hidden then return true end
    end
    return false
end

function OMQ.ReadAura(unit, index, filter)
    if OMQ.AurasHidden() then return nil, true end
    local ok, a
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
    else
        return nil, true
    end
    if not ok then auraPauseUntil = GetTime() + AURA_PAUSE; return nil, true end
    return a, false
end

----------------------------------------------------------------------
-- Travelling (decision 967): alert cards stay away on a mount AND in a travel shape: druid Travel
-- Form, shaman Ghost Wolf, and a hunter with his own Aspect of the Cheetah or Aspect of the Pack.
-- Only form IDs and spell IDs are compared (no names), so German and English clients behave the same.
-- OMQ.Travelling() -> true while one of those is on (a flight master's bird counts as mounted too).
----------------------------------------------------------------------
OMQ.TRAVEL_FORMS = { [3] = true, [16] = true }          -- GetShapeshiftFormID(): Travel Form, Ghost Wolf
OMQ.TRAVEL_AURAS = { 783, 2645 }                        -- Travel Form, Ghost Wolf (aura read as fallback)
OMQ.HUNTER_SPEED_AURAS = { 5118, 13159 }                -- Aspect of the Cheetah, Aspect of the Pack
local function plainCall(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end
local function hasAura(id)
    if OMQ.AurasHidden() or not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return false end
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    return ok and a ~= nil
end
function OMQ.Travelling()
    if IsMounted and plainCall(IsMounted) then return true end
    if UnitOnTaxi and plainCall(UnitOnTaxi, "player") then return true end
    local form = GetShapeshiftFormID and plainCall(GetShapeshiftFormID)
    if form and OMQ.TRAVEL_FORMS[form] then return true end
    local _, class = UnitClass("player")
    if class == "DRUID" or class == "SHAMAN" then
        for _, id in ipairs(OMQ.TRAVEL_AURAS) do if hasAura(id) then return true end end
    elseif class == "HUNTER" then
        -- only the hunter himself: Aspect of the Pack on other group members does not count
        for _, id in ipairs(OMQ.HUNTER_SPEED_AURAS) do if hasAura(id) then return true end end
    end
    return false
end

----------------------------------------------------------------------
-- Identity. Characters have two-part names on WoW Forever, so players
-- are always identified by GUID, never by name.
----------------------------------------------------------------------
function OMQ:GetSelf()
    if self.me then return self.me end
    local guid = UnitGUID("player")
    if not guid then return nil end
    local first, second = UnitName("player")
    local _, classToken = UnitClass("player")
    self.me = {
        guid = guid,
        name = first or "?",
        fullName = second and second ~= "" and (first .. " " .. second) or first,
        class = classToken,
        version = self.version,
        isSelf = true,
    }
    return self.me
end

----------------------------------------------------------------------
-- Slash commands. "/omq" alone is reserved for the vote (step 8).
----------------------------------------------------------------------
local commands = {}

function OMQ:RegisterCommand(name, fn, help, hidden)
    commands[name] = { fn = fn, help = help, hidden = hidden }
end

-- Master switches of the option categories (alerts, group, guidance, vendor)
function OMQ:Master(name)
    local m = OMQ.db and OMQ.db.options and OMQ.db.options.master
    return not m or m[name] ~= false
end

function OMQ:QuestSyncOn()
    return OMQ:Master("group") and OMQ.db.options.questSync and true or false
end

-- automatic sharing (the leader pushes, the others accept silently) needs quest sync too
function OMQ:QuestShareOn()
    return OMQ:QuestSyncOn() and OMQ.db.options.autoShare ~= false
end

-- Runs a registered command from code (used by the options windows)
function OMQ:RunCommand(name, arg)
    local c = commands[name]
    if c then
        local ok, err = pcall(c.fn, arg or "")
        if not ok then OMQ:Error("/omq " .. name, err) end
    end
end

SLASH_ONEMOREQUEST1 = "/omq"
SlashCmdList["ONEMOREQUEST"] = function(input)
    input = (input or ""):match("^%s*(.-)%s*$")
    local cmd, rest = input:match("^(%S+)%s*(.*)$")
    if not cmd then
        OMQ:Fire("SLASH_EMPTY")
        return
    end
    cmd = cmd:lower()
    if cmd == "help" then
        OMQ:Print("commands:")
        local names = {}
        for n, c in pairs(commands) do if not c.hidden then names[#names + 1] = n end end
        table.sort(names)
        for _, n in ipairs(names) do
            print("  /omq " .. n .. " - " .. (commands[n].help or ""))
        end
        return
    end
    local c = commands[cmd]
    if not c and cmd:match("^[%d%.]") and commands.coords then c, rest = commands.coords, input end   -- /omq 24,1 65,1
    if c then
        local ok, err = pcall(c.fn, rest)
        if not ok then OMQ:Error("/omq " .. cmd, err); OMQ:Print("error: " .. tostring(err)) end
    else
        OMQ:Print("unknown command. Type /omq help")
    end
end

OMQ:RegisterCommand("debug", function()
    local me = OMQ:GetSelf()
    OMQ:Print("version " .. OMQ.version .. ", protocol " .. OMQ.protocol)
    if me then print("  me: " .. me.name .. " (" .. tostring(me.class) .. ") " .. me.guid) end
    local n = 0
    for _ in pairs(OMQ.users or {}) do n = n + 1 end
    print("  addon users known: " .. n)
    print("  errors: " .. #(OMQ.errors or {}))
    for _, e in ipairs(OMQ.errors or {}) do print("   " .. e) end
end, "show internal state")

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        OMQ:InitDB()
        OMQ:Fire("DB_READY")
    elseif event == "PLAYER_LOGIN" then
        OMQ:GetSelf()
        OMQ:Fire("READY")
    end
end)
