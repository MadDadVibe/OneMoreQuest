-- One More Quest: hunter pet Growl autocast by location (decision 984, taken over from PR #11 by PatrickMotz)
-- In a dungeon or raid with a group, and in battlegrounds and arenas, Growl autocast should be off: the pet would
-- pull the mobs off the tank. In the open world it should be on. The game only lets an addon switch autocast on a
-- click (the /petautocaston and /petautocastoff commands are protected), so a card with that macro does it.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local M = OMQ.Alerts
local G = {}
OMQ.PetGrowl = G

G.KEY_WORLD = "pet:growl:on"
G.KEY_INSTANCE = "pet:growl:off"
G.SLOT_COUNT = type(NUM_PET_ACTION_SLOTS) == "number" and NUM_PET_ACTION_SLOTS or 10
local ICON = "Interface\\Icons\\Ability_Physical_Taunt"
local COLOR = { 0.6, 0.8, 0.4 }
local PVE_TYPES = { party = true, raid = true }
local PVP_TYPES = { pvp = true, arena = true }

local function secret(value)
    if not issecretvalue then return false end
    local ok, result = pcall(issecretvalue, value)
    return not ok or result and true or false
end

local function display(value)
    if secret(value) then return "secret" end
    return tostring(value)
end

local function readBool(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok or secret(value) or type(value) ~= "boolean" then return nil end
    return value
end

local function spellName(spellID)
    if type(spellID) ~= "number" then return nil end
    local fn = C_Spell and C_Spell.GetSpellName
    if fn then
        local ok, name = pcall(fn, spellID)
        if ok and not secret(name) and type(name) == "string" then return name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and not secret(name) and type(name) == "string" then return name end
    end
end

local function isGrowlName(name)
    if type(name) ~= "string" or secret(name) then return false end
    name = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
    return name == "growl" or name:match("^growl%s") ~= nil
        or name == "knurren" or name:match("^knurren%s") ~= nil
end

-- in a group: a dungeon or raid alone is the pet's job to tank, so no card then
local function grouped()
    local n = 0
    if type(GetNumGroupMembers) == "function" then
        local ok, v = pcall(GetNumGroupMembers)
        if ok and not secret(v) and type(v) == "number" then n = v end
    end
    return n > 1
end

-- true = on, false = off, nil = leave it as it is
function G.Policy()
    if type(IsInInstance) ~= "function" then return nil end
    local ok, inInstance, instanceType = pcall(IsInInstance)
    if not ok or secret(inInstance) or secret(instanceType) or type(instanceType) ~= "string" then return nil end
    if instanceType == "none" and inInstance == false then return true end
    if PVP_TYPES[instanceType] then return false end
    if PVE_TYPES[instanceType] then
        if grouped() then return false end
        return nil
    end
    return nil
end

local function petReady()
    local exists = readBool(UnitExists, "pet")
    if exists == nil then return nil end
    if not exists then return false end
    local dead = readBool(UnitIsDead, "pet")
    if dead == nil then return nil end
    return not dead
end

local function actionCommandName(name, isToken, spellID)
    if isToken and type(name) == "string" and type(_G[name]) == "string" then name = _G[name] end
    if isGrowlName(name) then return name end
    local resolved = spellName(spellID)
    if isGrowlName(resolved) then return resolved end
end

function G.FindGrowl()
    if type(GetPetActionInfo) ~= "function" then return nil, true end
    local unreadable = false
    for index = 1, G.SLOT_COUNT do
        local ok, name, texture, isToken, _, autoCastAllowed, autoCastEnabled, spellID = pcall(GetPetActionInfo, index)
        if not ok then
            unreadable = true
        elseif secret(name) or secret(isToken) or secret(autoCastAllowed) or secret(autoCastEnabled) or secret(spellID) then
            unreadable = true
        elseif name ~= nil or spellID ~= nil then
            local commandName = actionCommandName(name, isToken, spellID)
            if commandName then
                if autoCastAllowed == false then
                    return { index = index, name = commandName, icon = texture, allowed = false, enabled = false }, false
                end
                if autoCastAllowed ~= true or type(autoCastEnabled) ~= "boolean" then return nil, true end
                return { index = index, name = commandName, icon = texture, allowed = true, enabled = autoCastEnabled }, false
            end
        end
    end
    return nil, unreadable
end

local function playerClass()
    if type(UnitClass) ~= "function" then return nil end
    local ok, _, class = pcall(UnitClass, "player")
    if not ok or secret(class) then return nil end
    return class
end

function G.Check()
    if InCombatLockdown and InCombatLockdown() then return "keep" end
    local class = playerClass()
    if not class then return "keep" end
    if class ~= "HUNTER" then return {} end

    local alive = petReady()
    if alive == nil then return "keep" end
    if not alive then return {} end

    local shouldEnable = G.Policy()
    if shouldEnable == nil then return "keep" end
    local action, unreadable = G.FindGrowl()
    if not action then return unreadable and "keep" or {} end
    if not action.allowed or action.enabled == shouldEnable then return {} end

    local macroCommand = shouldEnable and "petautocaston" or "petautocastoff"
    local key = shouldEnable and G.KEY_WORLD or G.KEY_INSTANCE
    local title = shouldEnable and "Turn Growl autocast on" or "Turn Growl autocast off"
    local sub = shouldEnable and "Keep Growl ready in the open world" or "So your pet does not pull the mobs off the tank"
    local icon = not secret(action.icon) and action.icon or ICON
    return { {
        key = key,
        title = title,
        sub = sub,
        text = title,
        tag = "PET",
        icon = icon,
        color = COLOR,
        macro = "/" .. macroCommand .. " " .. action.name,
        tipLines = { shouldEnable and "Growl autocast is off in the open world." or "Growl autocast is on in a group instance or in PvP." },
    } }
end

function G.Explain()
    local out = {}
    local class = playerClass()
    local inInstance, instanceType = "unavailable", "unavailable"
    if type(IsInInstance) == "function" then
        local ok, inside, kind = pcall(IsInInstance)
        if ok then inInstance, instanceType = inside, kind end
    end
    out[#out + 1] = "class=" .. display(class) .. ", instance=" .. display(inInstance) .. "/" .. display(instanceType)
    out[#out + 1] = "GetPetActionInfo=" .. tostring(type(GetPetActionInfo) == "function")
        .. ", TogglePetAutocast=" .. tostring(type(TogglePetAutocast) == "function")
        .. ", C_Spell.GetSpellAutoCast=" .. tostring(C_Spell and type(C_Spell.GetSpellAutoCast) == "function" or false)

    if type(GetPetActionInfo) == "function" then
        for index = 1, G.SLOT_COUNT do
            local actionOK, name, _, _, _, autoCastAllowed, autoCastEnabled, spellID = pcall(GetPetActionInfo, index)
            if not actionOK then
                out[#out + 1] = "slot " .. index .. ": API error"
            elseif secret(name) or secret(spellID) or secret(autoCastAllowed) or secret(autoCastEnabled)
                or name ~= nil or spellID ~= nil then
                out[#out + 1] = ("slot %d: name=%s spellID=%s allowed=%s enabled=%s"):format(
                    index, display(name), display(spellID), display(autoCastAllowed), display(autoCastEnabled))
            end
        end
    end

    local action, unreadable = G.FindGrowl()
    if action then
        out[#out + 1] = "Growl: slot=" .. action.index .. ", name=" .. action.name .. ", allowed=" .. tostring(action.allowed)
            .. ", enabled=" .. tostring(action.enabled)
    else
        out[#out + 1] = unreadable and "Growl: state unreadable" or "Growl: not found on pet action bar"
    end
    local cards = G.Check()
    if type(cards) == "table" and cards[1] then
        out[#out + 1] = "card=" .. cards[1].key .. ", macro=" .. cards[1].macro
    else
        out[#out + 1] = "card=" .. tostring(cards)
    end
    return out
end

M:Register({ id = "petgrowl", name = "Hunter: Growl autocast by location", check = G.Check })

-- /omq growl try: switches Growl autocast once without a click, to see whether this client allows that
-- (if it does, the card could become fully automatic later)
function G.Try()
    if InCombatLockdown and InCombatLockdown() then return "not in combat" end
    local action = G.FindGrowl()
    if not action or not action.allowed then return "Growl not found on the pet action bar" end
    local want = not action.enabled
    local fn = C_Spell and C_Spell.SetSpellAutoCastEnabled
    if type(fn) ~= "function" then return "C_Spell.SetSpellAutoCastEnabled is missing" end
    local ok, err = pcall(fn, action.name, want)
    if not ok then return "error: " .. tostring(err) end
    C_Timer.After(0.5, function()
        local now = G.FindGrowl()
        local worked = now and now.enabled == want
        print("Growl autocast try: " .. (worked and "WORKED, switched " .. (want and "on" or "off")
            or "did not switch (blocked by the game)"))
    end)
    return "trying to switch Growl autocast " .. (want and "on" or "off") .. " ..."
end

OMQ:RegisterCommand("growl", function(arg)
    if (arg or ""):match("^%s*try") then print(G.Try()); return end
    for _, line in ipairs(G.Explain()) do print(line) end
end, "show the Growl autocast state and the warning decision; /omq growl try tests switching without a click")
