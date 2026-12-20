-- One More Quest: item score per class and role (decision 200)
-- Every stat of an item gets a weight for the class and role of the wearer; the weighted sum is
-- the score. The main stat of the role is worth 1, so "+13" means about as good as 13 points of
-- the main stat more. Used in the dads' columns of Alt on an item (Compare.lua).
--
-- Where the stats come from:
--  1. the game's item stats (C_Item.GetItemStats): primary stats, armour, weapon DPS and whatever
--     the client reports of the rest;
--  2. the "Equip:" lines of the item tooltip, for what the stats leave out in the classic game:
--     spell damage and healing, healing, damage of one school, hit, spell hit, critical strike,
--     attack power, mana per 5 seconds, defense, dodge, parry, block. Read by key words in English
--     and German, so both clients work.
--
-- The weights are leveling values from the classic stat conversions (e.g. 1 strength = 2 attack
-- power for warriors, 14 attack power = 1 weapon DPS). WoW Forever has one critical strike stat for
-- melee and spells. Hit and crit (1 = 1 %) depend on the level (decision 826): 1 % of little damage
-- is little, so they come from SC.HITCRIT per level bracket, taken from the WoW Forever stat weights
-- of RXPGuides (Speedrun profiles, converted to our main stat) as the shape over the levels. The values in
-- SC.WEIGHTS and SC.SPEC_WEIGHTS are the level 50-60 ones; the damage stats come from simulations (decision 923).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local SC = {}
OMQ.Score = SC

-- roles per class, the first is the default
SC.ROLES = {
    WARRIOR = { "damage", "tank" },
    PALADIN = { "damage", "heal", "tank" },
    HUNTER  = { "damage" },
    ROGUE   = { "damage" },
    PRIEST  = { "damage", "heal" },
    MAGE    = { "damage" },
    WARLOCK = { "damage" },
    SHAMAN  = { "damage", "caster", "heal" },
    DRUID   = { "damage", "tank", "caster", "heal" },
}
SC.ROLE_LABEL = { damage = "Damage", tank = "Tank", heal = "Healer", caster = "Caster damage" }
-- spec icons for the "Preferred Role" picker (decision 203)
local IC = "Interface\\Icons\\"
SC.ROLE_ICON = {
    WARRIOR = { damage = "Ability_Warrior_InnerRage", tank = "Ability_Warrior_DefensiveStance" },
    PALADIN = { damage = "Spell_Holy_AuraOfLight", heal = "Spell_Holy_HolyBolt", tank = "Spell_Holy_DevotionAura" },
    HUNTER  = { damage = "Ability_Marksmanship" },
    ROGUE   = { damage = "Ability_BackStab" },
    PRIEST  = { damage = "Spell_Shadow_ShadowWordPain", heal = "Spell_Holy_Renew" },
    MAGE    = { damage = "Spell_Frost_FrostBolt02" },
    WARLOCK = { damage = "Spell_Shadow_ShadowBolt" },
    SHAMAN  = { damage = "Spell_Nature_LightningShield", caster = "Spell_Nature_Lightning", heal = "Spell_Nature_MagicImmunity" },
    DRUID   = { damage = "Ability_Druid_CatForm", tank = "Ability_Racial_BearForm", caster = "Spell_Nature_StarFall",
                heal = "Spell_Nature_HealingTouch" },
}
function SC.RoleIcon(class, role)
    local r = SC.RoleOf(class, role)
    local t = r and SC.ROLE_ICON[class or ""]
    return t and t[r] and ("Interface\\Icons\\" .. t[r]) or nil
end
-- what "damage" means for the hybrids, for the option text
SC.ROLE_HINT = {
    WARRIOR = { damage = "Arms / Fury" }, PALADIN = { damage = "Retribution" }, PRIEST = { damage = "Shadow" },
    SHAMAN = { damage = "Enhancement", caster = "Elemental" }, DRUID = { damage = "Cat", tank = "Bear", caster = "Balance" },
}

-- weights: main stat = 1. DPS_M / DPS_R: weapon damage per second of a melee / ranged weapon.
local W = {}
SC.WEIGHTS = W
W.WARRIOR = {
    damage = { STR = 1, AGI = 0.8, STA = 0.4, AP = 0.5, HIT = 5.6, CRIT = 5.1, HASTE = 8, DPS_M = 7, DPS_R = 0.5,
                     ARMOR = 0.02, DEF = 0.3, DODGE = 4, PARRY = 4, BLOCK = 2, BLOCKVAL = 0.1, SPI = 0.05 },
    tank   = { STA = 1, STR = 0.6, AGI = 0.7, DEF = 1.5, DODGE = 12, PARRY = 10, BLOCK = 6, BLOCKVAL = 0.4, ARMOR = 0.07,
               HIT = 6, CRIT = 3, AP = 0.2, DPS_M = 2, HASTE = 3 },
}
W.PALADIN = {
    damage = { STR = 1, AGI = 0.6, STA = 0.4, INT = 0.35, SPI = 0.1, AP = 0.5, SP = 0.3, HOLY = 0.25, HIT = 6.4, CRIT = 6.4,
               HASTE = 6, DPS_M = 7, MP5 = 0.8, ARMOR = 0.02, DEF = 0.2, DODGE = 3, PARRY = 3, BLOCK = 1 },
    heal   = { INT = 1, HEAL = 0.8, SP = 0.8, MP5 = 2, CRIT = 8, SPCRIT = 8, STA = 0.3, SPI = 0.1, HASTE = 4, ARMOR = 0.005 },
    tank   = { STA = 1, STR = 0.5, AGI = 0.6, INT = 0.3, SP = 0.5, HOLY = 0.4, DEF = 1.5, DODGE = 12, PARRY = 10, BLOCK = 6,
               BLOCKVAL = 0.4, ARMOR = 0.07, HIT = 5, CRIT = 3, MP5 = 1, DPS_M = 2 },
}
W.HUNTER = {
    damage = { AGI = 1, RAP = 0.5, AP = 0.1, STR = 0.05, STA = 0.4, INT = 0.3, SPI = 0.05, HIT = 4.2, CRIT = 4.2, HASTE = 8,
               DPS_R = 7, DPS_M = 0.5, MP5 = 0.5, ARMOR = 0.01, DODGE = 2 },
}
W.ROGUE = {
    damage = { AGI = 1, STR = 0.5, AP = 0.5, STA = 0.4, HIT = 6.9, CRIT = 6.3, HASTE = 8, DPS_M = 8, DPS_R = 0.3,
               ARMOR = 0.01, DODGE = 3, PARRY = 2 },
}
W.PRIEST = {
    damage = { SP = 1, SPDMG = 1, SHADOW = 1, INT = 0.4, SPI = 0.4, STA = 0.4, SPHIT = 1.8, HIT = 0, SPCRIT = 1.7, CRIT = 1.7,
               HASTE = 8, MP5 = 1.5, HEAL = 0.1, DPS_R = 2, ARMOR = 0.005 },
    heal   = { HEAL = 1, SP = 1, INT = 0.6, SPI = 0.5, MP5 = 2, SPCRIT = 7, CRIT = 7, STA = 0.3, HASTE = 5, DPS_R = 0.5,
               ARMOR = 0.005 },
}
W.MAGE = {
    damage = { SP = 1, SPDMG = 1, FIRE = 0.7, FROST = 0.7, ARCANE = 0.5, INT = 0.6, SPI = 0.2, STA = 0.4, SPHIT = 6.1,
               SPCRIT = 5.5, CRIT = 5.5, HASTE = 9, MP5 = 1, DPS_R = 2, ARMOR = 0.005 },
}
W.WARLOCK = {
    damage = { SP = 1, SPDMG = 1, SHADOW = 1, FIRE = 0.5, STA = 0.6, INT = 0.4, SPI = 0.3, SPHIT = 1.8, SPCRIT = 1.7,
               CRIT = 1.7, HASTE = 9, MP5 = 0.8, DPS_R = 2, ARMOR = 0.005 },
}
W.SHAMAN = {
    damage = { STR = 1, AGI = 0.6, STA = 0.4, INT = 0.35, SPI = 0.05, AP = 0.5, SP = 0.3, NATURE = 0.25, HIT = 6.4,
               CRIT = 6.4, HASTE = 6, DPS_M = 7, MP5 = 0.8, ARMOR = 0.02, BLOCK = 1 },
    caster = { SP = 1, SPDMG = 1, NATURE = 1, FIRE = 0.6, FROST = 0.4, INT = 0.5, STA = 0.4, SPI = 0.1, SPHIT = 6.1,
               SPCRIT = 5.5, CRIT = 5.5, HASTE = 8, MP5 = 1.5, ARMOR = 0.005 },
    heal   = { HEAL = 1, SP = 1, INT = 0.7, SPI = 0.2, MP5 = 2.2, SPCRIT = 7, CRIT = 7, STA = 0.3, HASTE = 5, ARMOR = 0.005 },
}
W.DRUID = {
    -- on WoW Forever the weapon counts in cat and bear form (decision 205): weapon DPS like the other melee
    damage = { STR = 1, AGI = 1, STA = 0.4, AP = 0.5, INT = 0.2, SPI = 0.05, HIT = 4.4, CRIT = 4.0, HASTE = 6, ARMOR = 0.02,
               DODGE = 3, DPS_M = 7 },
    tank   = { STA = 1, AGI = 0.8, STR = 0.5, ARMOR = 0.1, DEF = 1.2, DODGE = 12, AP = 0.2, HIT = 5, CRIT = 3, DPS_M = 7 },
    caster = { SP = 1, SPDMG = 1, NATURE = 1, ARCANE = 1, INT = 0.5, SPI = 0.3, STA = 0.4, SPHIT = 4.5, SPCRIT = 4.1,
               CRIT = 4.1, HASTE = 8, MP5 = 1.5, HEAL = 0.1, ARMOR = 0.005 },
    heal   = { HEAL = 1, SP = 1, INT = 0.6, SPI = 0.5, MP5 = 2, SPCRIT = 6, CRIT = 6, STA = 0.3, HASTE = 5, ARMOR = 0.005 },
}

-- Damage weights per spec at level 60 from simulations (decision 923): WoWSims Forever (https://wowsims.com/forever/,
-- github.com/wowsims/forever, MIT) stat weights of its pre-raid BiS presets (repository state of 2026-12-15); mage and
-- warlock simulated the same way with its pre-raid sets (40000 fights; it has no presets for them). Converted to our
-- units: main stat = 1, hit / crit / haste per 1 % (10 / 14 / 10 rating), weapon DPS per point. Only the damage stats
-- come from the sims; stamina, spirit, mana per 5 and the defensive stats keep the leveling values of SC.WEIGHTS (a
-- 3 minute boss fight says nothing about them). Keys are the BiS Check spec keys (Data/BisLists.lua). My own spec
-- counts for my own items (SC.AutoSpec); the role values in SC.WEIGHTS hold the average of the role's specs
-- (SC.ROLE_SPECS), for the other dads and for me without talents. Tanks and healers keep their own values.
SC.SPEC_WEIGHTS = {
    WARRIOR = {
        ["arms-warrior"] = { STR = 1, AGI = 0.8, AP = 0.45, HIT = 22.9, CRIT = 14.8, HASTE = 5.9, DPS_M = 7.6 },
        ["fury-warrior"] = { STR = 1, AGI = 0.77, AP = 0.45, HIT = 7.7, CRIT = 14.4, HASTE = 8, DPS_M = 5.7 },
    },
    PALADIN = {
        ["retribution-paladin"] = { STR = 1, AGI = 0.8, INT = 0.62, AP = 0.42, SP = 0.81, SPDMG = 0.81, HOLY = 0.66, HIT = 32.3, CRIT = 16, HASTE = 14.7, DPS_M = 5.9 },
        ["shockadin-paladin"] = { STR = 1, AGI = 0.8, INT = 0.74, AP = 0.42, SP = 1, SPDMG = 1, HOLY = 0.86, HIT = 30.1, CRIT = 17.5, HASTE = 11.4, DPS_M = 5.8 },
    },
    HUNTER = {
        ["beast-mastery-hunter"] = { AGI = 1, INT = 0.81, RAP = 0.34, HIT = 13.2, CRIT = 12.2, HASTE = 7.1, DPS_R = 3.3 },
        ["marksmanship-hunter"] = { AGI = 1, INT = 0.81, RAP = 0.34, HIT = 13.2, CRIT = 12.2, HASTE = 7.1, DPS_R = 3.3 },
        ["survival-hunter"] = { STR = 0.38, AGI = 1, INT = 0.69, AP = 0.34, RAP = 0.14, HIT = 23.2, CRIT = 15.8, HASTE = 8.3, DPS_M = 4.5, DPS_R = 0.23 },
    },
    ROGUE = {
        ["assassination-rogue"] = { STR = 0.53, AGI = 1, AP = 0.49, HIT = 13.6, CRIT = 13.7, HASTE = 9.4, DPS_M = 4.1 },
        ["combat-rogue"] = { STR = 0.56, AGI = 1, AP = 0.51, HIT = 12.3, CRIT = 12.1, HASTE = 8.8, DPS_M = 5.4 },
        ["subtlety-rogue"] = { STR = 0.57, AGI = 1, AP = 0.52, HIT = 11, CRIT = 11.8, HASTE = 7.4, DPS_M = 5.4 },
    },
    PRIEST = {
        ["shadow-priest"] = { INT = 0.26, SP = 1, SPDMG = 1, SHADOW = 1, SPHIT = 12, CRIT = 13.9, SPCRIT = 13.9, HASTE = 0 },
    },
    SHAMAN = {
        ["elemental-shaman"] = { INT = 0.19, SP = 1, SPDMG = 1, FIRE = 0.31, NATURE = 0.69, SPHIT = 11.8, CRIT = 8.5, SPCRIT = 8.5, HASTE = 12.3 },
        ["enhancement-shaman"] = { STR = 1, AGI = 0.7, INT = 1, AP = 0.45, SP = 0.63, SPDMG = 0.63, FIRE = 0.31, NATURE = 0.31, HIT = 35, CRIT = 18.5, HASTE = 11.5, DPS_M = 6.6 },
    },
    MAGE = {
        ["arcane-mage"] = { INT = 0.98, SP = 1, SPDMG = 1, FIRE = 0.11, ARCANE = 0.89, SPHIT = 14.9, CRIT = 9.6, SPCRIT = 9.6, HASTE = 0.5 },
        ["fire-mage"] = { INT = 0.42, SP = 1, SPDMG = 1, FIRE = 0.88, ARCANE = 0.12, SPHIT = 16.1, CRIT = 10.7, SPCRIT = 10.7, HASTE = 2.7 },
        ["frost-mage"] = { INT = 0.54, SP = 1, SPDMG = 1, FROST = 1, SPHIT = 14.6, CRIT = 8.3, SPCRIT = 8.3, HASTE = 8.9 },
    },
    WARLOCK = {
        ["affliction-warlock"] = { INT = 0.34, SP = 1, SPDMG = 1, FIRE = 0.091, SHADOW = 0.91, SPHIT = 10, CRIT = 11.2, SPCRIT = 11.2, HASTE = 6.5 },
        ["demonology-warlock"] = { INT = 0.35, SP = 1, SPDMG = 1, FIRE = 0.087, SHADOW = 0.91, SPHIT = 13.6, CRIT = 10.4, SPCRIT = 10.4, HASTE = 8.6 },
        ["destruction-warlock"] = { INT = 0.33, SP = 1, SPDMG = 1, FIRE = 0.66, SHADOW = 0.34, SPHIT = 11.1, CRIT = 10.1, SPCRIT = 10.1, HASTE = 7.3 },
    },
    DRUID = {
        ["balance-druid"] = { INT = 0.23, SP = 1, SPDMG = 1, ARCANE = 0.62, NATURE = 0.38, SPHIT = 11.5, CRIT = 10.1, SPCRIT = 10.1, HASTE = 10 },
        ["feral-druid"] = { STR = 0.88, AGI = 1, INT = 0.076, AP = 0.36, HIT = 8.5, CRIT = 11, HASTE = 3.1, DPS_M = 3.2 },
    },
}
SC.SPEC_KEYS = { "STR", "AGI", "INT", "AP", "RAP", "SP", "SPDMG", "FIRE", "FROST", "ARCANE", "SHADOW", "NATURE", "HOLY", "HIT", "SPHIT", "CRIT", "SPCRIT", "HASTE", "DPS_M", "DPS_R" }
-- the specs whose average is the role value
SC.ROLE_SPECS = {
    WARRIOR = { damage = { "arms-warrior", "fury-warrior" } }, PALADIN = { damage = { "retribution-paladin" } },
    HUNTER = { damage = { "beast-mastery-hunter", "marksmanship-hunter", "survival-hunter" } },
    ROGUE = { damage = { "assassination-rogue", "combat-rogue", "subtlety-rogue" } }, PRIEST = { damage = { "shadow-priest" } },
    SHAMAN = { damage = { "enhancement-shaman" }, caster = { "elemental-shaman" } },
    MAGE = { damage = { "arcane-mage", "fire-mage", "frost-mage" } },
    WARLOCK = { damage = { "affliction-warlock", "demonology-warlock", "destruction-warlock" } },
    DRUID = { damage = { "feral-druid" }, caster = { "balance-druid" } },
}
-- the role values: the average of the role's specs (a stat a spec does not weigh counts 0 for it)
for class, roles in pairs(SC.ROLE_SPECS) do
    for role, keys in pairs(roles) do
        local w = W[class] and W[class][role]
        if w then
            for _, k in ipairs(SC.SPEC_KEYS) do
                local sum, any = 0, false
                for _, key in ipairs(keys) do
                    local v = SC.SPEC_WEIGHTS[class][key][k]
                    if v then any = true; sum = sum + v end
                end
                if any then w[k] = math.floor(sum / #keys * 100 + 0.5) / 100 end
            end
        end
    end
end
-- a spec's weights: the role's leveling values with the spec's damage stats over them; nil without such a spec
local specCache = {}
function SC.SpecWeights(class, role, key)
    local t = SC.SPEC_WEIGHTS[class or ""]
    local sw = t and key and t[key]
    local r = SC.RoleOf(class, role)
    local base = sw and W[class] and (W[class][r or ""] or W[class].damage)
    if not base then return nil end
    -- only for the role the spec plays (a warrior in tank role keeps the tank values)
    for _, s in ipairs((OMQ.BisSpecs or {})[class] or {}) do
        if s.key == key and SC.RoleOf(class, s.role) ~= r then return nil end
    end
    local ck = class .. "/" .. tostring(r) .. "/" .. key
    if not specCache[ck] then
        local w = {}
        for k, v in pairs(base) do w[k] = v end
        for _, k in ipairs(SC.SPEC_KEYS) do if sw[k] then w[k] = sw[k] end end
        specCache[ck] = w
    end
    return specCache[ck]
end

-- hit and crit per level bracket 1-9, 10-19, 20-29, 30-39, 40-49, 50-60 (decision 826), in main stat
-- points per 1 %; from the WoW Forever stat weights of RXPGuides (Speedrun profiles; mage = frost, fire
-- and arcane, warlock = affliction and destruction averaged). Since decision 923 a row gives only the shape over
-- the levels: the weight at a level = the 50-60 weight of the role or spec x (row value / 50-60 row value). Healers and tanks have no such profile:
-- their SC.WEIGHTS value counts at 50-60 and goes down with SC.LEVEL_CURVE (casters for healers, melee for tanks).
local function br(...) return { ... } end
SC.HITCRIT = {
    WARRIOR = { damage = { HIT = br(0.46, 1.7, 2.6, 3.7, 4.6, 5.6), CRIT = br(0.42, 1.5, 2.4, 3.4, 4.2, 5.1) } },
    ROGUE   = { damage = { HIT = br(0.49, 1.7, 3.0, 4.1, 5.3, 6.9), CRIT = br(0.45, 1.6, 2.7, 3.7, 4.8, 6.3) } },
    HUNTER  = { damage = { HIT = br(0.34, 1.2, 2.1, 2.6, 3.3, 4.2), CRIT = br(0.33, 1.2, 2.1, 2.6, 3.2, 4.2) } },
    PALADIN = { damage = { HIT = br(0.29, 1.1, 2.4, 4.3, 5.3, 6.4), CRIT = br(0.29, 1.1, 2.4, 4.3, 5.3, 6.4) } },
    SHAMAN  = { damage = { HIT = br(0.29, 1.1, 2.4, 4.3, 5.3, 6.4), CRIT = br(0.29, 1.1, 2.4, 4.3, 5.3, 6.4) },
                caster = { SPHIT = br(0.79, 1.2, 1.9, 3.3, 4.6, 6.1), SPCRIT = br(0.72, 1.1, 1.7, 3.0, 4.2, 5.5) } },
    DRUID   = { damage = { HIT = br(0.46, 1.7, 2.6, 3.4, 3.5, 4.4), CRIT = br(0.42, 1.5, 2.4, 3.0, 3.2, 4.0) },
                caster = { SPHIT = br(0.59, 0.92, 1.4, 2.5, 3.4, 4.5), SPCRIT = br(0.54, 0.83, 1.3, 2.3, 3.1, 4.1) } },
    MAGE    = { damage = { SPHIT = br(0.79, 1.2, 1.9, 3.3, 4.6, 6.1), SPCRIT = br(0.72, 1.1, 1.7, 3.0, 4.2, 5.5) } },
    PRIEST  = { damage = { SPHIT = br(0.24, 0.37, 0.56, 1.0, 1.4, 1.8), SPCRIT = br(0.21, 0.33, 0.51, 0.91, 1.3, 1.7) } },
    WARLOCK = { damage = { SPHIT = br(0.24, 0.37, 0.56, 1.0, 1.4, 1.8), SPCRIT = br(0.22, 0.33, 0.51, 0.91, 1.3, 1.7) } },
}
-- share of the 50-60 value per bracket, for the roles without their own row
SC.LEVEL_CURVE = { melee = br(0.08, 0.31, 0.47, 0.66, 0.83, 1), caster = br(0.13, 0.2, 0.31, 0.55, 0.76, 1) }
SC.HITCRIT_KEYS = { HIT = true, CRIT = true, SPHIT = true, SPCRIT = true }

function SC.Bracket(level)
    level = tonumber(level)
    if not level or level < 1 then return 6 end
    return math.max(1, math.min(6, math.floor(level / 10) + 1))
end

-- the weight of hit or crit (key) for a class, role and level; nil for any other key
function SC.LevelWeight(w, k, class, role, level)
    if not SC.HITCRIT_KEYS[k] then return nil end
    local b = SC.Bracket(level)
    local r = SC.RoleOf(class, role)
    local row = SC.HITCRIT[class or ""] and SC.HITCRIT[class or ""][r or ""]
    if row then
        -- casters: one crit stat on WoW Forever, so CRIT counts like spell crit
        local list = row[k] or (k == "CRIT" and row.SPCRIT)
        if list then return (w[k] or 0) * list[b] / list[6] end
        if (row.SPHIT or row.SPCRIT) and not row.HIT then return (w[k] or 0) * SC.LEVEL_CURVE.caster[b] end
        return (w[k] or 0) * SC.LEVEL_CURVE.melee[b]
    end
    local curve = (r == "heal" or r == "caster") and SC.LEVEL_CURVE.caster or SC.LEVEL_CURVE.melee
    return (w[k] or 0) * curve[b]
end

-- the level the score is made for: the given one, else my own
local function levelOr(level)
    if level then return level end
    return UnitLevel and tonumber((UnitLevel("player"))) or nil
end

-- the game's stat keys -> our keys
SC.API_KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "STR", ITEM_MOD_AGILITY_SHORT = "AGI", ITEM_MOD_STAMINA_SHORT = "STA",
    ITEM_MOD_INTELLECT_SHORT = "INT", ITEM_MOD_SPIRIT_SHORT = "SPI", RESISTANCE0_NAME = "ARMOR",
    ITEM_MOD_ATTACK_POWER_SHORT = "AP", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP",
    ITEM_MOD_SPELL_POWER_SHORT = "SP", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SPDMG",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HEAL", ITEM_MOD_HEALING_DONE_SHORT = "HEAL",
    ITEM_MOD_HIT_RATING_SHORT = "HIT", ITEM_MOD_HIT_MELEE_RATING_SHORT = "HIT", ITEM_MOD_HIT_SPELL_RATING_SHORT = "SPHIT",
    ITEM_MOD_CRIT_RATING_SHORT = "CRIT", ITEM_MOD_CRIT_MELEE_RATING_SHORT = "CRIT", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "SPCRIT",
    ITEM_MOD_HASTE_RATING_SHORT = "HASTE",
    ITEM_MOD_MANA_REGENERATION_SHORT = "MP5", ITEM_MOD_POWER_REGEN0_SHORT = "MP5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "DEF", ITEM_MOD_DODGE_RATING_SHORT = "DODGE",
    ITEM_MOD_PARRY_RATING_SHORT = "PARRY", ITEM_MOD_BLOCK_RATING_SHORT = "BLOCK", ITEM_MOD_BLOCK_VALUE_SHORT = "BLOCKVAL",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS",
}

-- WoW Forever reports hit, crit and haste as rating points, our weights count 1 % (fix 925, the same way RXPGuides
-- converts them): the game's rating -> percent at my level, else the level 60 rates of WoWSims Forever (10 hit,
-- 14 crit, 10 haste rating = 1 %). Hit and crit are one shared stat on Forever (melee, ranged and spells alike).
SC.RATING_PER_PCT = { HIT = 10, SPHIT = 10, CRIT = 14, SPCRIT = 14, HASTE = 10 }
SC.RATING_CR = { HIT = "CR_HIT_MELEE", SPHIT = "CR_HIT_SPELL", CRIT = "CR_CRIT_MELEE", SPCRIT = "CR_CRIT_SPELL",
                 HASTE = "CR_HASTE_MELEE" }
function SC.RatingToPct(k, v)
    local per = SC.RATING_PER_PCT[k]
    if not per or type(v) ~= "number" then return v end
    local fn, cr = _G.GetCombatRatingBonusForCombatRatingValue, _G[SC.RATING_CR[k] or ""]
    if fn and cr then
        local ok, pct = pcall(fn, cr, v)
        if ok and type(pct) == "number" and pct > 0 then return pct end
    end
    return v / per
end

----------------------------------------------------------------------
-- Equip lines (English and German), read by key words
----------------------------------------------------------------------
local SCHOOLS = {
    { key = "SHADOW", words = { "shadow", "schatten" } }, { key = "FIRE", words = { "fire", "feuer" } },
    { key = "FROST", words = { "frost" } }, { key = "ARCANE", words = { "arcane", "arkan" } },
    { key = "NATURE", words = { "nature", "natur" } }, { key = "HOLY", words = { "holy", "heilig" } },
}
local function has(l, ...)
    for i = 1, select("#", ...) do if l:find((select(i, ...)), 1, true) then return true end end
    return false
end

-- one tooltip line -> key, value (or nil)
function SC.ParseLine(line)
    if type(line) ~= "string" then return nil end
    local l = line:lower()
    local n = tonumber(l:match("(%d+)"))
    if not n then return nil end
    local spell = has(l, "spell", "zauber")
    if has(l, "mana per 5", "mana every 5", "mana wieder", "mana alle 5", "punkt mana", "punkte mana") and has(l, "5") then
        return "MP5", n
    end
    if has(l, "critical", "kritisch") then return spell and "SPCRIT" or "CRIT", n end
    if has(l, "chance to hit", "trefferchance", "chance, mit zaubern zu treffen", "zu treffen") then
        return spell and "SPHIT" or "HIT", n
    end
    if has(l, "heal", "heilung") and has(l, "damage", "schaden") then
        -- "healing by up to 22 and damage by up to 8": two values, each to the word in front of it (decision 283);
        -- "damage and healing by up to 12": one value for both
        local nums = {}
        for pos, d in l:gmatch("()(%d+)") do nums[#nums + 1] = { pos = pos, n = tonumber(d) } end
        if #nums >= 2 then
            local function last(words, before)
                local best = 0
                for _, w in ipairs(words) do
                    local i = 1
                    while true do
                        local f = l:find(w, i, true)
                        if not f or f > before then break end
                        if f > best then best = f end
                        i = f + 1
                    end
                end
                return best
            end
            local heal, dmg
            for _, x in ipairs(nums) do
                local h, d = last({ "heal", "heilung" }, x.pos), last({ "damage", "schaden" }, x.pos)
                if h > d and not heal then heal = x.n elseif d > h and not dmg then dmg = x.n end
            end
            if heal and dmg then return "HEAL", heal, "SPDMG", dmg end
        end
        return "SP", n
    end
    if has(l, "heal", "heilung") then return "HEAL", n end
    if has(l, "damage", "schaden") and spell then
        for _, s in ipairs(SCHOOLS) do
            for _, w in ipairs(s.words) do if l:find(w, 1, true) then return s.key, n end end
        end
        return "SPDMG", n
    end
    if has(l, "ranged attack power", "distanzangriffskraft") then return "RAP", n end
    if has(l, "attack power", "angriffskraft") then return "AP", n end
    if has(l, "defense", "verteidigung") then return "DEF", n end
    if has(l, "dodge", "ausweichen") then return "DODGE", n end
    if has(l, "parry", "parieren") then return "PARRY", n end
    if has(l, "block value", "blockwert") then return "BLOCKVAL", n end
    if has(l, "block", "blocken") then return "BLOCK", n end
    if has(l, "attack speed", "angriffstempo", "haste", "tempo") then return "HASTE", n end
    return nil
end

-- the text lines of an item tooltip
local scanTip
local function tooltipLines(link)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, ln in ipairs(data.lines) do
                if type(ln.leftText) == "string" then out[#out + 1] = ln.leftText end
            end
            return out
        end
    end
    if not CreateFrame then return out end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "OneMoreQuestScanTip", UIParent, "GameTooltipTemplate")
    end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:SetHyperlink(link)
    local n = tonumber(scanTip.NumLines and scanTip:NumLines()) or 0
    for i = 1, n do
        local fs = _G["OneMoreQuestScanTipTextLeft" .. i]
        local t = fs and fs.GetText and fs:GetText()
        if type(t) == "string" then out[#out + 1] = t end
    end
    scanTip:Hide()
    return out
end
SC._tooltipLines = tooltipLines

----------------------------------------------------------------------
-- The enchantment on an item (decision 944): the enchant ID is the 2nd field of "item:" (0 or empty = none).
-- Its worth comes from Data/EnchantStats.lua by that ID (no text, so German and English clients alike); an
-- enchantment missing there is read from the lines its tooltip has more than the same item without it.
-- Each item counts with its own enchantment: the worn weapon with its Crusader, a drop or bag item with
-- whatever it has (usually nothing), so a swap that loses a good enchantment shows less gain. Weapons only (fix 945).
----------------------------------------------------------------------
function SC.EnchantID(link)
    if type(link) ~= "string" then return nil end
    local e = tonumber(link:match("item:%-?%d+:(%-?%d*)") or "")
    if e and e > 0 then return e end
    return nil
end
-- the same item without its enchantment
function SC.Unenchanted(link)
    if type(link) ~= "string" then return link end
    return (link:gsub("(item:%-?%d+):%-?%d*", "%1:", 1))
end

-- weapon speed from the tooltip ("Speed 2.60" / "Tempo 2,60", left or right text), else a usual speed by type
SC.SPEED_GUESS = { INVTYPE_2HWEAPON = 3.3, INVTYPE_RANGED = 2.8, INVTYPE_RANGEDRIGHT = 2.8, INVTYPE_THROWN = 2.0 }
local function tooltipTexts(link)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, ln in ipairs(data.lines) do
                if type(ln.leftText) == "string" then out[#out + 1] = ln.leftText end
                if type(ln.rightText) == "string" then out[#out + 1] = ln.rightText end
            end
            return out
        end
    end
    for _, t in ipairs(SC._tooltipLines(link)) do out[#out + 1] = t end
    local n = 1
    while _G["OneMoreQuestScanTipTextRight" .. n] do
        local fs = _G["OneMoreQuestScanTipTextRight" .. n]
        local t = fs.GetText and fs:GetText()
        if type(t) == "string" then out[#out + 1] = t end
        n = n + 1
    end
    return out
end
function SC.WeaponSpeed(link)
    local words = { "speed", "tempo" }
    if type(_G.SPEED) == "string" then table.insert(words, 1, _G.SPEED:lower()) end
    for _, t in ipairs(tooltipTexts(link)) do
        local l = t:lower()
        for _, w in ipairs(words) do
            local n = l:match("^%s*" .. w .. "%s+(%d+[%.,]%d+)%s*$")
            if n then
                local v = tonumber((n:gsub(",", ".")))
                if v and v > 0 then return v end
            end
        end
    end
    local loc = select(4, ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant or function() end)(link))
    return SC.SPEED_GUESS[loc or ""] or 2.6
end

-- an enchantment's tooltip line ("+15 Agility", "+5 Waffenschaden", "+30 Rüstung") -> key, value
local PRIMARY = {
    { "STR", "strength", "stärke" }, { "AGI", "agility", "beweglichkeit" },
    { "STA", "stamina", "ausdauer" }, { "INT", "intellect", "intelligenz" }, { "SPI", "spirit", "willenskraft" },
}
function SC.ParseEnchantLine(line)
    if type(line) ~= "string" then return nil end
    local l = line:lower()
    local n = tonumber(l:match("(%d+)"))
    if not n then return nil end
    if has(l, "all stats", "alle werte", "alle attribute") then return "ALL", n end
    if has(l, "weapon damage", "waffenschaden") then return "WDMG", n end
    for _, p in ipairs(PRIMARY) do
        for i = 2, #p do if l:find(p[i], 1, true) then return p[1], n end end
    end
    if has(l, "armor", "rüstung") and not has(l, "attack", "angriff") then return "ARMOR", n end
    return SC.ParseLine(line)
end

-- the enchantment's stats (our keys, hit/crit/haste as rating, WDMG, PDPS) or nil
function SC.EnchantRaw(link)
    local id = SC.EnchantID(link)
    if not id then return nil end
    local known = OMQ.EnchantStats and OMQ.EnchantStats[id]
    if known then return known end
    -- not in the list: the lines the enchanted tooltip has more than the plain one
    local plain = {}
    for _, t in ipairs(SC._tooltipLines(SC.Unenchanted(link))) do plain[t] = (plain[t] or 0) + 1 end
    local out
    for _, t in ipairs(SC._tooltipLines(link)) do
        if (plain[t] or 0) > 0 then plain[t] = plain[t] - 1
        else
            local k, v, k2, v2 = SC.ParseEnchantLine(t)
            if k then
                out = out or {}
                if k == "ALL" then
                    for _, s in ipairs({ "STR", "AGI", "STA", "INT", "SPI" }) do out[s] = (out[s] or 0) + v end
                else out[k] = (out[k] or 0) + v end
                if k2 then out[k2] = (out[k2] or 0) + v2 end
            end
        end
    end
    return out
end

-- the enchantment in score keys: ratings to percent, weapon damage and proc damage to weapon DPS
function SC.EnchantStats(link)
    local raw = SC.EnchantRaw(link)
    if not raw then return nil end
    local out = {}
    for k, v in pairs(raw) do
        if k == "WDMG" then out.DPS = (out.DPS or 0) + v / SC.WeaponSpeed(link)
        elseif k == "PDPS" then out.DPS = (out.DPS or 0) + v
        else out[k] = (out[k] or 0) + SC.RatingToPct(k, v) end
    end
    return out
end

-- weapons (item class 2: melee, ranged, wands): only their enchantment counts (fix 945)
function SC.IsWeapon(link)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f or type(link) ~= "string" then return false end
    local ok, _, _, _, _, _, classID = pcall(f, link)
    return ok and tonumber(classID) == 2 or false
end

-- does the game already count the enchantment in its item stats? (then it is not added a second time)
local function sameStats(a, b)
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k, v in pairs(b) do if a[k] ~= v then return false end end
    return true
end

local cache = {}
-- all stats of an item in our keys; the tooltip fills what the game's stats leave out
function SC.Stats(link)
    if type(link) ~= "string" then return {} end
    local key = (link:match("item:[%-%d:]+") or link) .. "@" .. tostring(UnitLevel and UnitLevel("player") or "")
    if cache[key] then return cache[key] end
    local out = {}
    local fn = (C_Item and C_Item.GetItemStats) or GetItemStats
    local apiHasEnchant
    if fn then
        local ok, t = pcall(fn, link)
        if ok and type(t) == "table" then
            if SC.EnchantID(link) then
                local ok2, t2 = pcall(fn, SC.Unenchanted(link))
                apiHasEnchant = ok2 and type(t2) == "table" and next(t2) ~= nil and not sameStats(t, t2)
            end
            for k, v in pairs(t) do
                local our = SC.API_KEYS[k]
                if our and type(v) == "number" then out[our] = (out[our] or 0) + SC.RatingToPct(our, v) end
            end
        end
    end
    local trigger = (ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:"):lower()
    local fromTip = {}
    for _, line in ipairs(tooltipLines(link)) do
        local l = line:lower()
        if l:find(trigger, 1, true) or l:find("equip:", 1, true) or l:find("anlegen:", 1, true) then
            local k, v, k2, v2 = SC.ParseLine(line)
            if k then fromTip[k] = (fromTip[k] or 0) + v end
            if k2 then fromTip[k2] = (fromTip[k2] or 0) + v2 end
        end
    end
    -- the game may report healing as spell power: the tooltip says "healing", so it is healing (decision 283)
    if fromTip.HEAL and not fromTip.SP and out.SP and out.SP == fromTip.HEAL then
        out.HEAL = (out.HEAL or 0) > 0 and out.HEAL or out.SP
        out.SP = nil
    end
    for k, v in pairs(fromTip) do
        if not out[k] or out[k] == 0 then out[k] = v end
    end
    -- the enchantment on it (decision 944), only on weapons (fix 945, MadDadVibe: "nur für waffen")
    if not apiHasEnchant and SC.IsWeapon(link) then
        for k, v in pairs(SC.EnchantStats(link) or {}) do out[k] = (out[k] or 0) + v end
    end
    -- one shared hit and crit stat (fix 925): a spell line next to the game's value is the same stat, not a second one
    for _, p in ipairs({ { "HIT", "SPHIT" }, { "CRIT", "SPCRIT" } }) do
        local a, b = out[p[1]], out[p[2]]
        if b then out[p[1]] = math.max(a or 0, b); out[p[2]] = nil end
    end
    -- the item is not loaded yet: do not keep an empty result
    if next(out) or (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(link)) then cache[key] = out end
    return out
end

----------------------------------------------------------------------
-- Can the class wear or wield it? (decision 214) Armour types and weapon types of the classic game,
-- as trainable at the class trainer. Rings, necks, trinkets, cloaks and off-hand items: everybody.
----------------------------------------------------------------------
-- armour subclass: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield, 7 libram, 8 idol, 9 totem
-- the number is the level from which the class may wear it (mail and plate come at 40)
SC.ARMOR = {
    [1] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, PRIEST = 1, MAGE = 1, WARLOCK = 1, SHAMAN = 1, DRUID = 1 },
    [2] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1, DRUID = 1 },
    [3] = { WARRIOR = 1, PALADIN = 1, HUNTER = 40, SHAMAN = 40 },
    [4] = { WARRIOR = 40, PALADIN = 40 },
    [6] = { WARRIOR = 1, PALADIN = 1, SHAMAN = 1 },
    [7] = { PALADIN = 1 }, [8] = { DRUID = 1 }, [9] = { SHAMAN = 1 },
}
-- weapon subclass: 0 one-hand axe, 1 two-hand axe, 2 bow, 3 gun, 4 one-hand mace, 5 two-hand mace,
-- 6 polearm, 7 one-hand sword, 8 two-hand sword, 10 staff, 13 fist weapon, 15 dagger, 16 thrown,
-- 18 crossbow, 19 wand (14 miscellaneous and 20 fishing pole: everybody)
SC.WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
    PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER  = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
    ROGUE   = { 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST  = { 4, 10, 15, 19 },
    MAGE    = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 },
    SHAMAN  = { 0, 1, 4, 5, 10, 13, 15 },
    DRUID   = { 4, 5, 10, 13, 15 },
}
local weaponSet = {}
for cls, list in pairs(SC.WEAPONS) do
    weaponSet[cls] = {}
    for _, v in ipairs(list) do weaponSet[cls][v] = true end
end

-- true, or false plus the reason ("Plate", "Plate at level 40"); the type name comes from the game
function SC.CanUse(link, class, level)
    if not (link and class) then return true end
    local _, _, subName, _, _, classID, subID
    if C_Item and C_Item.GetItemInfoInstant then _, _, subName, _, _, classID, subID = C_Item.GetItemInfoInstant(link)
    elseif GetItemInfoInstant then _, _, subName, _, _, classID, subID = GetItemInfoInstant(link) end
    classID, subID = tonumber(classID), tonumber(subID)
    if not classID or not subID then return true end
    local name = (type(subName) == "string" and subName ~= "") and subName or ("type " .. subID)
    if classID == 4 then
        local t = SC.ARMOR[subID]
        if not t then return true end                     -- miscellaneous: rings, necks, off-hand items
        local from = t[class]
        if not from then return false, name end
        if level and level < from then return false, name .. " at level " .. from end
        return true
    elseif classID == 2 then
        if subID == 14 or subID == 20 then return true end
        local set = weaponSet[class]
        if set and not set[subID] then return false, name end
        return true
    end
    return true
end

----------------------------------------------------------------------
-- Score
----------------------------------------------------------------------
function SC.RoleOf(class, role)
    local roles = SC.ROLES[class or ""]
    if not roles then return nil end
    for _, r in ipairs(roles) do if r == role then return r end end
    return roles[1]
end

-- my spec for my own items: the BiS Check spec (talents or my choice there) when it fits the class and role
-- (read again at most every SC.SPEC_TTL seconds: scans score thousands of items)
SC.SPEC_TTL = 5
local mySpec, mySpecAt
function SC.AutoSpec(class, role)
    if not class or class ~= SC.MyClass() then return nil end
    local t = GetTime and GetTime() or 0
    if not mySpecAt or t - mySpecAt >= SC.SPEC_TTL or t < mySpecAt then
        local BC = OMQ.BisCheck
        local ok, s = pcall(function() return BC and BC.Current and BC.Current() end)
        mySpec, mySpecAt = (ok and type(s) == "table" and s.key) and s or false, t
    end
    if not mySpec or SC.RoleOf(class, mySpec.role) ~= SC.RoleOf(class, role) then return nil end
    return mySpec.key
end
function SC.ForgetSpec() mySpecAt = nil end

-- spec: a BiS Check spec key, false = the role values, nil = my spec when class and role are mine (SC.AutoSpec)
function SC.WeightsOf(class, role, spec)
    local t = W[class or ""]
    if not t then return nil end
    if spec == nil then spec = SC.AutoSpec(class, role) end
    return (spec and SC.SpecWeights(class, role, spec)) or t[SC.RoleOf(class, role)] or t.damage
end

local function ranged(link)
    local equipLoc
    if C_Item and C_Item.GetItemInfoInstant then equipLoc = select(4, C_Item.GetItemInfoInstant(link))
    elseif GetItemInfoInstant then equipLoc = select(4, GetItemInfoInstant(link)) end
    return equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT" or equipLoc == "INVTYPE_THROWN"
end

-- value of one item for a class and role at a level (default: my level; hit and crit depend on it, decision 826)
function SC.Value(link, class, role, level, spec)
    if not link then return 0 end
    local w = SC.WeightsOf(class, role, spec)
    if not w then return 0 end
    level = levelOr(level)
    local total = 0
    for k, v in pairs(SC.Stats(link)) do
        local weight
        if k == "DPS" then weight = ranged(link) and (w.DPS_R or 0) or (w.DPS_M or 0)
        else
            -- shared hit and crit (fix 925): the higher of the melee and the spell weight
            if k == "HIT" and (w.SPHIT or 0) > (w.HIT or 0) then k = "SPHIT"
            elseif k == "CRIT" and (w.SPCRIT or 0) > (w.CRIT or 0) then k = "SPCRIT" end
            weight = SC.LevelWeight(w, k, class, role, level) or w[k] or 0
        end
        total = total + weight * v
    end
    return total
end

-- the score of link against the worn item: a whole number
function SC.Delta(link, worn, class, role, level, spec)
    local d = SC.Value(link, class, role, level, spec) - SC.Value(worn, class, role, level, spec)
    if d >= 0 then return math.floor(d + 0.5) end
    return -math.floor(-d + 0.5)
end

-- weapons and off-hands against what is in both hands (decision 285):
-- an off-hand item (shield, held in off-hand, off-hand weapon) cannot be used next to a two-hander,
-- so it gets no score (nil, "twohand"); a two-hander replaces main hand and off-hand together
SC.OFFHAND = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
function SC.IsTwoHand(link)
    if type(link) ~= "string" then return false end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return false end
    local ok, _, _, _, loc = pcall(f, link)
    return ok and loc == "INVTYPE_2HWEAPON" or false
end
function SC.HandDelta(link, equipLoc, worn, mainHand, offHand, class, role, level, spec)
    if SC.OFFHAND[equipLoc or ""] and SC.IsTwoHand(mainHand) then return nil, "twohand" end
    if equipLoc == "INVTYPE_2HWEAPON" then
        local d = SC.Value(link, class, role, level, spec) - SC.Value(mainHand, class, role, level, spec)
            - SC.Value(offHand, class, role, level, spec)
        return d >= 0 and math.floor(d + 0.5) or -math.floor(-d + 0.5)
    end
    return SC.Delta(link, worn, class, role, level, spec)
end

function SC.Format(d)
    if d > 0 then return "|cff40e060+" .. d .. "|r" end
    if d < 0 then return "|cffff5050" .. d .. "|r" end
    return "|cff9aa0a6+-0|r"
end

----------------------------------------------------------------------
-- My role (option in the full options window, sent with the gear)
----------------------------------------------------------------------
function SC.MyClass() local _, c = UnitClass("player"); return c end
-- Dual Spec (decision 926): the role follows the active talent group: the role chosen for it, else the role of
-- its spec (my choice in the BiS Check or my talents), else the old account-wide option
function SC.MyRole()
    local class = SC.MyClass()
    local BC = OMQ.BisCheck
    if BC and BC.Current then
        local okR, chosen = pcall(function() return BC.GroupRole and BC.GroupRole() end)
        if okR and chosen and SC.RoleOf(class, chosen) == chosen then return chosen end
        local ok, s = pcall(BC.Current)
        if ok and type(s) == "table" and s.role and SC.RoleOf(class, s.role) == s.role then return s.role end
    end
    local r = OMQ.db and OMQ.db.options and OMQ.db.options.role
    return SC.RoleOf(class, r) or "damage"
end
function SC.SetMyRole(r)
    OMQ.db.options.role = r
    if OMQ.BisCheck and OMQ.BisCheck.SetRole then OMQ.BisCheck.SetRole(r)      -- sends the gear role itself
    elseif OMQ.Gear then OMQ.Gear:Send({}) end      -- the others learn the new role
end
function SC.RoleChoices()
    local c = SC.MyClass()
    local out = {}
    for _, r in ipairs(SC.ROLES[c or ""] or { "damage" }) do
        local hint = SC.ROLE_HINT[c or ""] and SC.ROLE_HINT[c][r]
        local icon = SC.ROLE_ICON[c or ""] and SC.ROLE_ICON[c][r]
        out[#out + 1] = { id = r, label = SC.ROLE_LABEL[r] .. (hint and (" (" .. hint .. ")") or ""),
                          short = hint or SC.ROLE_LABEL[r], icon = icon and (IC .. icon) or nil }
    end
    return out
end

-- /omq score: what the addon reads from the item under the mouse, to check it in the game
OMQ:RegisterCommand("score", function()
    local link
    if GameTooltip and GameTooltip.GetItem then
        local ok, _, l = pcall(GameTooltip.GetItem, GameTooltip)
        if ok then link = l end
    end
    if not link then OMQ:Print("hover an item and type /omq score (bind it to a macro) to see what is read from it"); return end
    for k in pairs(cache) do if k:find((link:match("item:[%-%d:]+") or link), 1, true) == 1 then cache[k] = nil end end
    local parts = {}
    for k, v in pairs(SC.Stats(link)) do parts[#parts + 1] = k .. "=" .. v end
    table.sort(parts)
    OMQ:Print(link .. ": " .. (#parts > 0 and table.concat(parts, " ") or "no stats read"))
    local c = SC.MyClass()
    OMQ:Print(string.format("value for you (%s, %s, %s): %.1f", tostring(c), SC.MyRole(),
        tostring(SC.AutoSpec(c, SC.MyRole()) or "role values"), SC.Value(link, c, SC.MyRole())))
end, "what the item score reads from the item under the mouse")
