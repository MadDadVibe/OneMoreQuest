-- One More Quest: a warlock playing solo puts his own Soulstone on himself as soon as it is ready (decision 1026)
-- Only warlocks, only out of a group, only out of a fight (3 seconds after it), not while dead, mounted, on a
-- flight, in a travel form or eating/drinking. When no Soulstone Resurrection is on me and the stone is ready:
--   * a Soulstone in the bags and its cooldown done -> card "Soulstone on yourself", a left click uses the best
--     stone of the bags on me (always on me, also with a friendly target);
--   * no stone in the bags, but a Create Soulstone spell and a Soul Shard -> card "Create a Soulstone", a left
--     click casts the best Create Soulstone I know; the card above follows once the stone is in the bags.
-- The 30 minute cooldown comes from the stone's item cooldown; as a second guard the card rests 30 minutes from
-- the moment the Soulstone Resurrection was seen on me (also after it was used up by a death).
-- A second rule (decision 1027) reminds to create a Healthstone when none is in the bags, see below.
-- Items and spells are compared by ID only, so German and English clients behave the same.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local M = OMQ.Alerts
local SS = {}
OMQ.SelfStone = SS

SS.KEY = "selfstone"
SS.KEEP = 30 * 60                -- the Soulstone's cooldown (and how long it lasts)
SS.AFTER_COMBAT = 3              -- seconds after a fight before the card may show
SS.SHARD = 6265                  -- Soul Shard
-- best first: { create spell, stone item }
SS.STONES = {
    { spell = 20757, item = 16896 },   -- Create Soulstone (Major)
    { spell = 20756, item = 16895 },   -- Create Soulstone (Greater)
    { spell = 20755, item = 16893 },   -- Create Soulstone
    { spell = 20752, item = 16892 },   -- Create Soulstone (Lesser)
    { spell = 693, item = 5232 },      -- Create Soulstone (Minor)
}
SS.AURAS = { 20707, 20762, 20763, 20764, 20765 }   -- Soulstone Resurrection, ranks 1-5
SS.gotAt = nil                   -- GetTime() the Soulstone Resurrection was first seen on me
SS.combatEnd = nil
local COLOR = { 0.58, 0.51, 0.79 }
local ICON = "Interface\\Icons\\Spell_Shadow_SoulGem"
local AURA = {}
for _, id in ipairs(SS.AURAS) do AURA[id] = true end

local function isSecret(v) return issecretvalue and issecretvalue(v) end
local function plain(v) return v ~= nil and not isSecret(v) end
local function now() return GetTime and GetTime() or 0 end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok or isSecret(a) or isSecret(b) then return nil end
    return a, b
end
local function num(v) return type(v) == "number" and v or nil end

local function spellName(id)
    local n = (C_Spell and C_Spell.GetSpellName and call(C_Spell.GetSpellName, id))
        or (GetSpellInfo and call(GetSpellInfo, id))
    return type(n) == "string" and n or nil
end
local function itemName(id)
    local n = (C_Item and C_Item.GetItemNameByID and call(C_Item.GetItemNameByID, id))
        or (GetItemInfo and call(GetItemInfo, id))
    return type(n) == "string" and n or nil
end
local function count(id)
    return num(call(C_Item and C_Item.GetItemCount or GetItemCount, id)) or 0
end
local function knows(id)
    if IsPlayerSpell and call(IsPlayerSpell, id) then return true end
    if IsSpellKnown and call(IsSpellKnown, id) then return true end
    return false
end

function SS.IsWarlock()
    local _, class = UnitClass("player")
    return class == "WARLOCK"
end

function SS.Solo()
    if IsInRaid and call(IsInRaid) then return false end
    if IsInGroup and call(IsInGroup) then return false end
    return true
end

-- seconds left on the stone's item cooldown (0 = ready), nil when it cannot be read
function SS.CooldownLeft(item)
    local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local start, dur = call(f, item)
    start, dur = num(start), num(dur)
    if not start or not dur then return nil end
    if start <= 0 or dur <= 0 then return 0 end
    -- the global cooldown is no reason to wait
    if dur <= 1.5 then return 0 end
    local left = start + dur - now()
    if left < 0 then left = 0 end
    return left
end

-- the best stone in my bags: entry of SS.STONES or nil
function SS.BagStone()
    for _, s in ipairs(SS.STONES) do
        if count(s.item) > 0 then return s end
    end
    return nil
end

-- the best Create Soulstone I know: entry of SS.STONES or nil
function SS.BestCreate()
    for _, s in ipairs(SS.STONES) do
        if knows(s.spell) then return s end
    end
    return nil
end

-- Soulstone Resurrection on me, eating/drinking (one pass over my buffs); nil when the buffs cannot be read
local function readBuffs()
    local stone, eating = false, false
    local meals = {}
    local SF = OMQ.Shadowform
    for _, id in ipairs(SF and SF.MEAL_SPELLS or {}) do meals[id] = true end
    for i = 1, 40 do
        local a, hidden = OMQ.ReadAura("player", i, "HELPFUL")
        if hidden then return nil end
        if not a then break end
        local sid = plain(a.spellId) and a.spellId or nil
        if sid and AURA[sid] then
            stone = true
            if not SS.gotAt then
                local exp, dur = a.expirationTime, a.duration
                if plain(exp) and plain(dur) and type(exp) == "number" and type(dur) == "number" and exp > 0 and dur > 0 then
                    SS.gotAt = exp - dur
                else
                    SS.gotAt = now()
                end
            end
        end
        if sid and meals[sid] then eating = true end
    end
    return stone, eating
end

local function blocked()
    if UnitIsDeadOrGhost and call(UnitIsDeadOrGhost, "player") then return true end
    if OMQ.Travelling and OMQ.Travelling() then return true end
    if UnitOnTaxi and call(UnitOnTaxi, "player") then return true end
    return false
end

-- what the card should offer: "use", "create" or nil
function SS.State()
    if not SS.IsWarlock() or not SS.Solo() or blocked() then return nil end
    if SS.combatEnd and now() - SS.combatEnd < SS.AFTER_COMBAT then return nil end
    local stone, eating = readBuffs()
    if stone == nil or stone or eating then return nil end
    -- the stone was on me less than 30 minutes ago (used up by a death): its cooldown still runs
    if SS.gotAt and now() - SS.gotAt < SS.KEEP then return nil end
    SS.gotAt = nil
    local bag = SS.BagStone()
    if bag then
        local left = SS.CooldownLeft(bag.item)
        if left == nil or left > 0 then return nil end
        return "use", bag
    end
    local best = SS.BestCreate()
    if not best or count(SS.SHARD) <= 0 then return nil end
    local left = SS.CooldownLeft(best.item)
    if left and left > 0 then return nil end
    return "create", best
end

function SS.Card()
    local state, s = SS.State()
    if state == "use" then
        local name = itemName(s.item) or "Soulstone"
        return {
            key = SS.KEY, text = "Soulstone on yourself", title = "Soulstone on yourself",
            sub = "Left click: use " .. name .. " on yourself",
            tag = "WARLOCK", icon = ICON, color = COLOR,
            useItem = "item:" .. s.item,
            tipLines = { "You play solo and your Soulstone is ready.", "If you die, you can come back where you fell." },
        }
    elseif state == "create" then
        local name = spellName(s.spell) or "Create Soulstone"
        return {
            key = SS.KEY, text = "Create a Soulstone", title = "Create a Soulstone",
            sub = "Left click: " .. name,
            tag = "WARLOCK", icon = ICON, color = COLOR,
            cast = name, unit = "player",
            tipLines = { "You play solo and have no Soulstone in your bags.", "Uses one Soul Shard; then put it on yourself." },
        }
    end
    return nil
end

function SS.Check()
    if InCombatLockdown and InCombatLockdown() then return "keep" end
    -- an empty list (not nil) tells the manager the problem is gone, so a card clicked away comes back next time
    return { SS.Card() }
end

local watch = CreateFrame("Frame")
pcall(watch.RegisterEvent, watch, "PLAYER_REGEN_ENABLED")
watch:SetScript("OnEvent", function() SS.combatEnd = now() end)

M:Register({ id = "selfstone", name = "Warlock solo: Soulstone on yourself", check = SS.Check })

-- Healthstone (decision 1027): the same rules (solo, out of a fight, not dead/travelling/eating), but the card only
-- comes when no Healthstone is in the bags; a left click casts the best Create Healthstone I know (needs a Soul Shard).
-- best first: { create spell, its stones (normal and the two Improved Healthstone talent ranks) }
SS.HEALTH = {
    { spell = 11730, items = { 9421, 19012, 19013 } },   -- Create Healthstone (Major)
    { spell = 11729, items = { 5510, 19010, 19011 } },   -- Create Healthstone (Greater)
    { spell = 5699, items = { 5509, 19008, 19009 } },    -- Create Healthstone
    { spell = 6202, items = { 5511, 19006, 19007 } },    -- Create Healthstone (Lesser)
    { spell = 6201, items = { 5512, 19004, 19005 } },    -- Create Healthstone (Minor)
}
SS.HKEY = "healthstone"
local HICON = "Interface\\Icons\\INV_Stone_04"
local HCOLOR = { 0.35, 0.85, 0.35 }

function SS.HasHealthstone()
    for _, s in ipairs(SS.HEALTH) do
        for _, id in ipairs(s.items) do if count(id) > 0 then return true end end
    end
    return false
end

function SS.BestHealth()
    for _, s in ipairs(SS.HEALTH) do
        if knows(s.spell) then return s end
    end
    return nil
end

-- true when the Create Healthstone card should show, plus the spell entry
function SS.HealthState()
    if not SS.IsWarlock() or not SS.Solo() or blocked() then return nil end
    if SS.combatEnd and now() - SS.combatEnd < SS.AFTER_COMBAT then return nil end
    local _, eating = readBuffs()
    if eating == nil or eating then return nil end
    if SS.HasHealthstone() then return nil end
    local best = SS.BestHealth()
    if not best or count(SS.SHARD) <= 0 then return nil end
    return true, best
end

function SS.HealthCard()
    local ok, s = SS.HealthState()
    if not ok then return nil end
    local name = spellName(s.spell) or "Create Healthstone"
    return {
        key = SS.HKEY, text = "Create a Healthstone", title = "Create a Healthstone",
        sub = "Left click: " .. name,
        tag = "WARLOCK", icon = HICON, color = HCOLOR,
        cast = name, unit = "player",
        tipLines = { "You play solo and have no Healthstone in your bags.", "Uses one Soul Shard." },
    }
end

function SS.HealthCheck()
    if InCombatLockdown and InCombatLockdown() then return "keep" end
    return { SS.HealthCard() }
end

M:Register({ id = "healthstone", name = "Warlock solo: create a Healthstone", check = SS.HealthCheck })
