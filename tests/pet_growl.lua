local state = {
    class = "HUNTER",
    inInstance = false,
    instanceType = "none",
    petExists = true,
    petDead = false,
    actionName = "Growl",
    autoCastAllowed = true,
    autoCastEnabled = false,
    actionSlot = 2,
}
local secretValue = {}
local registeredRule
local commands = {}

_G.OneMoreQuest = {
    Alerts = {
        Register = function(_, rule) registeredRule = rule end,
    },
    RegisterCommand = function(_, name, callback) commands[name] = callback end,
}

NUM_PET_ACTION_SLOTS = 3

function UnitClass()
    return state.class, state.class
end

function UnitExists(unit)
    return unit == "pet" and state.petExists
end

function UnitIsDead(unit)
    return unit == "pet" and state.petDead
end

function IsInInstance()
    return state.inInstance, state.instanceType
end

function GetPetActionInfo(index)
    if index ~= state.actionSlot then return nil end
    return state.actionName, "growl-icon", false, false, state.autoCastAllowed, state.autoCastEnabled, 2649
end

function issecretvalue(value)
    return value == secretValue
end

local chunk = assert(loadfile("OneMoreQuest/Alerts/PetGrowl.lua"))
chunk("One More Quest", _G.OneMoreQuest)

local growl = _G.OneMoreQuest.PetGrowl
assert(registeredRule and registeredRule.id == "petgrowl")
assert(type(commands.growl) == "function")

local function noCard()
    local cards = growl.Check()
    assert(type(cards) == "table" and #cards == 0, "expected no Growl card")
end

local function card(expectedKey, expectedMacro)
    local cards = growl.Check()
    assert(type(cards) == "table" and #cards == 1, "expected one Growl card")
    assert(cards[1].key == expectedKey, "unexpected card key: " .. tostring(cards[1].key))
    assert(cards[1].macro == expectedMacro, "unexpected macro: " .. tostring(cards[1].macro))
    return cards[1]
end

local worldCard = card("pet:growl:on", "/petautocaston Growl")
assert(worldCard.sub:find("open world", 1, true))
state.autoCastEnabled = true
noCard()

for _, instanceType in ipairs({ "party", "raid", "pvp", "arena" }) do
    state.inInstance = true
    state.instanceType = instanceType
    state.autoCastEnabled = true
    local instanceCard = card("pet:growl:off", "/petautocastoff Growl")
    assert(instanceCard.sub:find("GCD", 1, true))
    state.autoCastEnabled = false
    noCard()
end

state.instanceType = "party"
state.autoCastEnabled = true
state.actionName = "Knurren"
card("pet:growl:off", "/petautocastoff Knurren")

state.actionName = "Growl"
state.inInstance = false
state.instanceType = "none"
state.autoCastEnabled = false
state.petExists = false
noCard()
state.petExists = true
state.petDead = true
noCard()
state.petDead = false
state.class = "MAGE"
noCard()
state.class = "HUNTER"

state.inInstance = true
state.instanceType = "scenario"
assert(growl.Check() == "keep", "unknown instance context should preserve the current state")
state.instanceType = "party"
state.autoCastEnabled = secretValue
assert(growl.Check() == "keep", "secret autocast state should preserve the current state")

print("Pet Growl alert tests passed")
