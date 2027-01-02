-- One More Quest: settings registry
-- One list of everything that can be switched or adjusted. The full options
-- window is drawn from it, and the quick options can be built from it as well.
-- Item types: check (get/set), step (get/set/min/max/by), button (label/click).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local S = {}
OMQ.Settings = S

local function qolGet(k) return function() return OMQ.db.options.qol[k] ~= false end end
local function qolSet(k) return function(v) OMQ.db.options.qol[k] = v and true or false end end

local LABEL = {
    train = "Train skills (even levels, in a city)",
    drink = "Drink (mana below 30%)",
    repair = "Repair (gear below 30%)",
    rank = "Spells not on a bar",
    prof = "Profession training",
    tools = "Profession tools (buy hammer, pick, knife...)",
    tracking = "Profession tracking (Find Minerals, Find Herbs)",
    groupdrink = "A dad is drinking (mana break)",
    pet = "Pet basics (call, revive, feed, summon)",
    petgrowl = "Growl autocast: off in group dungeons, raids and PvP, on outside",
    flightfollow = "A dad took a flight: follow him",
    clickintro = "Shift-click heals: the introduction",
    welcome = "Welcome card (guided tour)",
    daduitwink = "Dad UI for a new character",
    buff = "Missing buffs",
    talent = "Unspent talent points",
    ammo = "Ammo below 200",
    upgrade = "Upgrade in your bags: put it on",
    buffback = "Buff back a player who buffed you",
    soulstone = "Healer in a dungeon: ask the warlock for a Soulstone",
    ghostwolf = "Ghost Wolf while running (instant wolf)",
    shadowform = "Shadowform missing (out of a fight)",
    selfstone = "Solo: Soulstone on yourself when it is ready",
    healthstone = "Solo: create a Healthstone when none is in your bags",
    disenchant = "Disenchant: items worth more disenchanted (send to your enchanter / disenchant)",
}

-- decision 586: the class tab. These alert rules live there instead of the alerts tab, and every item of the
-- tab names the classes it is shown to (the options window shows only the items of the class you play).
local HEALERS = { "PRIEST", "PALADIN", "DRUID", "SHAMAN" }
local CLASS_RULES = {
    pet = { "HUNTER", "WARLOCK" },
    petgrowl = { "HUNTER" },
    ammo = { "HUNTER" },
    ghostwolf = { "SHAMAN" },
    shadowform = { "PRIEST" },
    selfstone = { "WARLOCK" },
    healthstone = { "WARLOCK" },
    soulstone = HEALERS,
    buffback = { "PRIEST", "MAGE", "DRUID", "PALADIN" },
}
S.CLASS_RULES = CLASS_RULES

local function alertItems(classTab)
    local out = {}
    for _, id in ipairs(OMQ.Alerts.ruleOrder) do
        local rule = OMQ.Alerts.rules[id]
        if (classTab and id ~= classTab) or (not classTab and CLASS_RULES[id]) then
            -- decision 586: a class rule only in the class tab, the class tab only its own rule
        elseif id == "consumable" then
            -- decision 266: when to remind of the bought buff items, and a reset for the cards clicked away
            out[#out + 1] = { type = "segment", label = "Consumable reminders",
                tip = "Never: no reminders. Always: whenever you are out in the world (not in a city or an inn) and in dungeons. Dungeons: only in dungeons. A right click hides a reminder for good; in dungeons that counts separately, for every future dungeon.",
                options = { "Never", "Always", "Dungeons" },
                get = function()
                    local m = OMQ.db.options.consumeMode or "dungeon"
                    return (m == "never" and 1) or (m == "always" and 2) or 3
                end,
                set = function(i)
                    OMQ.db.options.consumeMode = ({ "never", "always", "dungeon" })[i] or "dungeon"
                    OMQ.Alerts:Evaluate()
                end }
            out[#out + 1] = { type = "button", indent = true, label = "Reset consumable reminders",
                done = "Done - consumable reminders are back",
                click = function() OMQ.Alerts:ResetConsumables() end }
        else
        out[#out + 1] = {
            type = "check",
            label = LABEL[id] or rule.name or id,
            get = function() return OMQ.Alerts:IsRuleSet(id) end,
            set = function(v) OMQ.db.alerts.enabled[id] = v and true or false; OMQ.Alerts:Evaluate() end,
        }
        if id == "rank" then
            out[#out + 1] = { type = "check", indent = true, label = "Spell not max rank",
                tip = "Checked: the highest learned rank of a spell has to be on a bar. Unchecked: any rank is fine.",
                get = function() return not OMQ.db.alerts.lenientRank end,
                set = function(v) OMQ.db.alerts.lenientRank = not v; OMQ.Alerts:Evaluate() end }
            out[#out + 1] = { type = "check", indent = true, label = "New spells on your bar by themselves",
                tip = "Checked: a newly learned spell goes on a free slot of the bar you see, a new rank replaces the older rank on your buttons. Rank 1 heals stay where they are, the new rank gets its own slot. Out of combat only.",
                get = function() return OMQ.db.options.autoBar ~= false end,
                set = function(v) OMQ.db.options.autoBar = v and true or false end }
        elseif id == "buff" then
            out[#out + 1] = { type = "check", indent = true, label = "Buff Tracking for non dads",
                tip = "Checked: missing buffs are shown for every group member. Unchecked: only for players with the addon.",
                get = function() return not OMQ.db.options.buffOnlyAddon end,
                set = function(v) OMQ.db.options.buffOnlyAddon = not v; OMQ.Alerts:Evaluate() end }
        elseif id == "ghostwolf" and OMQ.GhostWolf then
            -- decision 582: both limits of the Ghost Wolf card
            local G = OMQ.GhostWolf
            out[#out + 1] = { type = "step", indent = true, label = "Distance to the next dad",
                min = G.MIN_DIST, max = G.MAX_DIST, by = 5, unit = "yd",
                get = G.Distance, set = function(v) G.SetDistance(v); OMQ.Alerts:Evaluate() end }
            out[#out + 1] = { type = "step", indent = true, label = "Running without a fight",
                min = G.MIN_RUN, max = G.MAX_RUN, by = 1, unit = "s",
                get = G.RunSeconds, set = function(v) G.SetRunSeconds(v); OMQ.Alerts:Evaluate() end }
        end
        end
    end
    return out
end

S._AlertItems = function() return alertItems() end

local function append(dst, src) for _, v in ipairs(src) do dst[#dst + 1] = v end end

-- the items of one alert rule of the class tab, each marked with its classes
local function ruleItems(id)
    local items = alertItems(id)
    for _, it in ipairs(items) do it.classes = CLASS_RULES[id] end
    return items
end

local function mark(classes, items)
    for _, it in ipairs(items) do it.classes = classes end
    return items
end

-- decision 586: everything that only matters to some classes, in one tab
-- fix 759 (MadDadVibe): the Flip Helper's own options; the values are kept for all characters in OMQDB.flip.cfg
local FLIP_DEFAULT = { minProfit = 5000, gap10 = 20, vendorPct = 125, maxBuy = 10000, maxBuyHigh = 15000, snackPct = 10,
    snackAdd = 500, maxHeld = 2, sell10 = 30, sellMinCap = 9900, sellMaxCap = 42000, jewelBonus = 10000, repostGain = 20, unsoldHours = 16,
    notListed = 8 }
local FLIP_SUFFIXES = {
    { "sorcerer", "of the Sorcerer" }, { "bandit", "of the Bandit" }, { "knight", "of the Knight" }, { "beast", "of the Beast" },
    { "elder", "of the Elder" }, { "channeler", "of the Channeler" }, { "hierophant", "of the Hierophant" },
    { "champion", "of the Champion" }, { "defender", "of the Defender" }, { "healer", "of the Healer" },
}
local FLIP_SUFFIX_OFF = { channeler = true, hierophant = true, champion = true, defender = true, healer = true }
local function flipCfg()
    OMQDB = OMQDB or {}; OMQDB.flip = OMQDB.flip or {}; OMQDB.flip.cfg = OMQDB.flip.cfg or {}
    return OMQDB.flip.cfg
end
local function flipGet(key)
    if OMQ.Flip and OMQ.Flip.Cfg then return OMQ.Flip.Cfg(key) end
    local v = flipCfg()[key]
    if v == nil then return FLIP_DEFAULT[key] end
    return v
end
local function flipSet(key, v)
    if OMQ.Flip and OMQ.Flip.SetCfg then OMQ.Flip.SetCfg(key, v); return end
    flipCfg()[key] = v
end
local function silver(c)
    c = math.floor(c or 0)
    local g, s = math.floor(c / 10000), math.floor((c % 10000) / 100)
    if g > 0 then return s > 0 and (g .. "g " .. s .. "s") or (g .. "g") end
    return s .. "s"
end
local function factor(v) return string.format("%.1fx", v / 10) end
local function flipItems(enabled)
    local function step(key, label, min, max, by, tip, fmt, unit)
        return { type = "step", label = label, min = min, max = max, by = by, unit = unit, fmt = fmt, tip = tip, unlock = "auction",
                 get = function() return flipGet(key) end, set = function(v) flipSet(key, v) end }
    end
    local out = { enabled,
        step("minProfit", "Minimum profit per flip", 0, 50000, 500, "A flip is only bought when it should earn at least this much after the auction house cut. A single offer is reckoned with the sell limit.", silver),
        step("gap10", "2nd offer at least x the cheapest", 12, 50, 1, "An item is a flip when its second cheapest offer costs at least this many times the cheapest.", factor),
        step("vendorPct", "Buy at most x vendor price", 100, 300, 5, "No offer is bought for more than this share of the vendor price (unknown vendor price: no limit).", nil, "%"),
        step("maxBuy", "Gold cap up to level 39", 1000, 100000, 1000, "No offer over this price is bought for items up to required level 39 (not for Snacks).", silver),
        step("maxBuyHigh", "Gold cap from level 40", 1000, 100000, 1000, "No offer over this price is bought for items from required level 40 (not for Snacks).", silver),
        step("snackPct", "Snacks: vendor price + %", 0, 100, 5, "Snacks buy an offer under the higher of vendor price + this share and vendor price + the silver below.", nil, "%"),
        step("snackAdd", "Snacks: vendor price + silver", 0, 5000, 100, "Snacks buy an offer under the higher of vendor price + the share above and vendor price + this much.", silver),
        step("maxHeld", "Pieces per item at most", 1, 10, 1, "At most this many pieces of one item with one suffix are held as flips at the same time."),
        step("sell10", "Sell limit x buy price", 10, 100, 1, "A flip is never posted above this many times its buy price.", factor),
        step("sellMinCap", "Minimum sell limit", 0, 50000, 100, "A sell limit under this is raised to it.", silver),
        step("sellMaxCap", "Maximum sell limit", 10000, 200000, 1000, "A flip is never posted above this (rings and amulets: plus their surcharge).", silver),
        step("jewelBonus", "Limit surcharge rings / amulets", 0, 50000, 500, "Rings and amulets may be posted this much above the sell limit.", silver),
        step("repostGain", "Relist when price x% more than buy in", 0, 200, 5, "A flip back unsold is posted again when it still brings this much more than it cost.", nil, "%"),
        step("unsoldHours", "Unsold auction hours until vendor", 2, 96, 2, "The hours of all auctions of a flip that came back unsold are added up; at this many it goes to the vendor or is disenchanted (whichever brings more).", nil, "h"),
        step("notListed", "Times not posted until vendor", 1, 30, 1, "Each time the auction helper keeps a flip in the bags (price too low, no price), it counts once - at most once every 2 hours. At this many it goes to the vendor or is disenchanted.", nil, "x"),   -- decision 998
    }
    for _, sx in ipairs(FLIP_SUFFIXES) do
        local key = sx[1]
        out[#out + 1] = { type = "check", label = "Buy " .. sx[2], unlock = "auction",
            tip = "Items " .. sx[2] .. " are looked at in the flip searches.",
            get = function()
                if OMQ.Flip and OMQ.Flip.SuffixOn then return OMQ.Flip.SuffixOn(key) end
                local c = flipCfg()
                if c.sfx and c.sfx[key] ~= nil then return c.sfx[key] end
                return not FLIP_SUFFIX_OFF[key]
            end,
            set = function(v)
                if OMQ.Flip and OMQ.Flip.SetSuffix then OMQ.Flip.SetSuffix(key, v); return end
                local c = flipCfg(); c.sfx = c.sfx or {}; c.sfx[key] = v and true or false
            end }
    end
    return out
end

local function classItems()
    local out = {}
    local function add(list) append(out, list) end
    -- decision 669: two weapon set buttons right of the main action bar (every class)
    add({
        { type = "check", label = "Weapon set buttons",
          tip = "A button right of the main action bar swaps between two weapon sets (main hand + off hand), also in a fight; or two buttons, one per set (switch below). Shift + left click stores the weapons you wear now. Sets are filled on their own when your weapons leave no choice. Keys: game key bindings, AddOns > One More Quest. /omq wset shows the sets.",
          get = function() return OMQ.db.options.weaponSets ~= false end,
          set = function(v) OMQ.db.options.weaponSets = v and true or false; if OMQ.WeaponSets then OMQ.WeaponSets.Apply() end end },
        -- decision 678: one button that swaps (default) or the two buttons
        { type = "check", indent = true, label = "One button instead of two",
          tip = "One button swaps between the two sets with each click, also in a fight; its icon shows the set you wear and it glows green. Shift + left click stores the weapons you wear now as that set. Off: two buttons, one per set.",
          get = function() return OMQ.db.options.weaponOneButton ~= false end,
          set = function(v) OMQ.db.options.weaponOneButton = v and true or false; if OMQ.WeaponSets then OMQ.WeaponSets.Apply() end end },
        -- decision 878: equipment set button right of the weapon set button (every class)
        { type = "check", label = "Equipment set button",
          tip = "With two or more sets in the game's Equipment Manager, a button right of the weapon set button shows the icon of your set (green while worn). A left click puts on the next set, Shift + left click stores the gear you wear now in the shown set. Only out of a fight. /omq eset shows the state.",
          get = function() return OMQ.db.options.equipSets ~= false end,
          set = function(v) OMQ.db.options.equipSets = v and true or false; if OMQ.EquipSets then OMQ.EquipSets.Apply() end end },
        -- decision 863: trinket bar above the weapon set button (every class)
        { type = "check", label = "Trinket bar",
          tip = "Out of a fight: icons of the trinkets in your bags that you can wear (not the two you wear); a left click puts one into the first trinket slot, a right click into the second. In a fight: your two worn trinkets, a left click uses one (grey = no use effect). Movable in move mode. /omq trinket shows the state.",
          get = function() return OMQ.db.options.trinketBar ~= false end,
          set = function(v) OMQ.db.options.trinketBar = v and true or false; if OMQ.Trinkets then OMQ.Trinkets.Apply() end end },
    })
    add(mark({ "WARRIOR" }, {
        { type = "check", label = "Battle Shout card at enough rage",
          tip = "Warriors: a card reminds you of Battle Shout when it is missing and you have at least 15 rage, out of a fight. It only reminds and takes no clicks. Follows the master switch of the alerts.",
          get = function() return OMQ.db.options.rageCard ~= false end,
          set = function(v) OMQ.db.options.rageCard = v and true or false; OMQ.Alerts:Evaluate() end },
        -- decision 692: the nameplate of the mob that dodged glows with the Overpower icon
        { type = "check", label = "Overpower mark on the mob that dodged",
          tip = "Warriors: when a mob dodges you, its nameplate glows yellow with the Overpower icon left of the health bar and a 5 second sweep, so you know where Overpower can be used. Enemy nameplates must be switched on. /omq op test shows a sample.",
          get = function() return OMQ.db.options.overpowerMark ~= false end,
          set = function(v) if OMQ.OverpowerMark then OMQ.OverpowerMark.SetEnabled(v) else OMQ.db.options.overpowerMark = v and true or false end end },
    }))
    -- decision 715: Thorns cards also for the hunter pets and Voidwalkers of the group
    add(mark({ "DRUID" }, {
        { type = "check", label = "Thorns on hunter pets and Voidwalkers",
          tip = "Druids: the missing buff cards also ask for Thorns on the pets of hunters and the Voidwalker of warlocks in your group. A left click on the card casts Thorns on the pet, in the rank for its level. Out of a fight only, like all buff cards.",
          get = function() return OMQ.db.options.thornsPets ~= false end,
          set = function(v) OMQ.db.options.thornsPets = v and true or false; OMQ.Alerts:Evaluate() end },
        -- decision 936: in dungeons and raids Thorns only on the tank(s)
        { type = "check", label = "Thorns only on the tank in dungeons and raids",
          tip = "Druids: inside a dungeon or raid the Thorns card only asks for the tank - whoever has the role Tank in the group (group finder or set by the leader) or the main tank mark in a raid, you too as a bear. Several tanks get one card each. Without a marked tank there is no Thorns card. Outside nothing changes.",
          get = function() return OMQ.db.options.thornsTank ~= false end,
          set = function(v) OMQ.db.options.thornsTank = v and true or false; OMQ.Alerts:Evaluate() end },
    }))
    add(ruleItems("pet"))
    add(ruleItems("petgrowl"))
    add(mark({ "HUNTER", "WARLOCK" }, {
      { type = "check", label = "Mute pet sounds while my pet is out",
          tip = "Switches off the game's pet sounds while your pet is out: its footsteps, but also all its other sounds, and those of other players' pets. Off by default. Your previous sound setting comes back when you switch this off, when your pet leaves or on logout, also after a game crash.",
        get = function() return OMQ.db.options.petSteps == true end,
        set = function(v)
          OMQ.db.options.petSteps = v and true or false
          if OMQ.PetSteps then OMQ.PetSteps.SetEnabled(v) end
        end },
    }))
    add(ruleItems("ammo"))
    add(mark({ "HUNTER" }, {
        { type = "check", label = "Buy ammo (hunters)", get = qolGet("ammo"), set = qolSet("ammo"),
          tip = "Fills the free room of the quiver or ammo pouch: arrows for a bow or crossbow, bullets for a gun. Never more than fits. Follows the master switch of the automations." },
    }))
    add(ruleItems("ghostwolf"))
    add(ruleItems("shadowform"))
    add(ruleItems("selfstone"))
    add(ruleItems("healthstone"))
    -- decision 520: the target's nameplate glows when Shadow Word: Death would kill it
    add(mark({ "PRIEST" }, {
        { type = "check", label = "Shadow Word: Death kill glow",
          tip = "Priests: the target's nameplate glows purple with the Shadow Word: Death icon when the spell would kill it (low end of its damage, Shadowform counted). Enemy nameplates must be switched on. /omq swd test shows a sample.",
          get = function() return OMQ.db.options.killGlow ~= false end,
          set = function(v) if OMQ.KillGlow then OMQ.KillGlow.SetEnabled(v) else OMQ.db.options.killGlow = v and true or false end end },
    }))
    -- decision 648: damage / healing per mana in the spell tooltip
    add(mark({ "PRIEST", "MAGE", "WARLOCK", "DRUID", "SHAMAN", "PALADIN", "HUNTER" }, {
        { type = "check", label = "DPM/HPM in spell tooltips",
          tip = "Spells that cost mana show their damage per mana (DPM) or healing per mana (HPM) in the tooltip: the amount of the tooltip (middle of the range, the whole effect over time) plus your spell power, divided by the mana cost. /omq hpm shows the numbers of the last spell.",
          get = function() return OMQ.db.options.spellEff ~= false end,
          set = function(v) OMQ.db.options.spellEff = v and true or false end },
    }))
    add(mark(HEALERS, {
        -- decision 226: Shift-click heals in the game's click casting (healing classes)
        { type = "check", label = "Shift-click heals on unit frames",
          tip = "Healers only (priest, paladin, druid, shaman): Shift + left click on a party, player or target frame casts the emergency heal, Shift + right click the comfortable heal, always the best one you know. Bindings you made yourself are never changed, they only move up when you learn a new rank of their spell (a lower rank you picked on purpose stays).",
          get = function() return OMQ.db.options.clickHeals ~= false end,
          set = function(v)
              OMQ.db.options.clickHeals = v and true or false
              if OMQ.ClickHeals then OMQ.ClickHeals.Soon() end
          end },
        -- fix 492: set the Shift-click heals again by hand (after a disconnect, or bindings changed by hand)
        { type = "button", indent = true, label = "Apply Shift-click heals again",
          tip = "Sets Shift + left and Shift + right click on the unit frames to the OMQ heals again, as defined above. Whatever is bound to these two clicks now is replaced; all other click casting bindings stay. Out of a fight only, otherwise right after it.",
          done = "Done - Shift-click heals set again",
          click = function()
              local line = OMQ.ClickHeals and OMQ.ClickHeals.Reapply()
              if line then OMQ:Print(line) end
          end },
        -- decision 250: an invisible unit button over the personal resource display
        { type = "check", indent = true, label = "Click casting on your resource display",
          tip = "Shift-click heals (and every click casting binding) also work on the health and mana bars under your character - also solo. Shows only when the resource display shows.",
          get = function() return OMQ.db.options.selfCast ~= false end,
          set = function(v)
              OMQ.db.options.selfCast = v and true or false
              if OMQ.SelfCastProbe then OMQ.SelfCastProbe.Apply() end
          end },
        -- decision 423: a dad at low life calls the healer, a click on the card heals him
        { type = "check", label = "Low life calls for healers",
          tip = "When a dad's screen flashes red at low life, the healers of the group (preferred role Healer, or the healer role in the group) get a small red card LOW LIFE / HEAL under his party frame and a warning sound, also in a fight; at your own low life the card shows under your own frame. Left click on the card targets him and casts your emergency heal. In a fight the empty card places under the party frames take no clicks.",
          get = function() return OMQ.db.options.healCall ~= false end,
          set = function(v) OMQ.db.options.healCall = v and true or false end },
    }))
    add(ruleItems("soulstone"))
    add(ruleItems("buffback"))
    return out
end

-- is the item shown to this class (class token such as "PRIEST")?
function S.ForClass(item, class)
    if not item.classes then return true end
    for _, c in ipairs(item.classes) do if c == class then return true end end
    return false
end

-- Master switches: one per category, they override the fine grained options.
S.masters = {
    { id = "alerts", label = "Alerts" },
    { id = "group", label = "Group" },
    { id = "guidance", label = "Guidance" },
    { id = "vendor", label = "Automations" },   -- shown as "Automations" since decision 319; the id stays
    { id = "chat", label = "Chat" },
}

function S:MasterGet(id) return OMQ:Master(id) end
function S:MasterSet(id, v)
    OMQ.db.options.master = OMQ.db.options.master or {}
    OMQ.db.options.master[id] = v and true or false
    if id == "alerts" and OMQ.Alerts then OMQ.Alerts:Evaluate()
    elseif id == "guidance" then
        if not v and OMQ.Guide then OMQ.Guide:Clear() end
        if OMQ.GuideBar then OMQ.GuideBar:Refresh() end
    end
end

-- 30 minute snooze, shared by both option windows
function S:SnoozeToggle()
    if OMQ.Alerts:IsSnoozed() then OMQ.db.options.snoozeUntil = 0
    else OMQ.db.options.snoozeUntil = time() + 30 * 60 end
    OMQ.Alerts:Evaluate()
end
function S:SnoozeLabel(idle)
    if OMQ.Alerts:IsSnoozed() then
        local left = math.max(1, math.ceil((OMQ.db.options.snoozeUntil - time()) / 60))
        return "Snoozed (" .. left .. " min) - resume"
    end
    return idle
end


-- the Bars tab (decision 922): one switch per icon of the check bar, the run bar (runs + every dungeon and raid)
-- and the guidance bar, in a compact grid; every icon is on by default. Columns: 1 check bar, 2 runs + guidance,
-- 3 and 4 the dungeons and raids (short name and level range as on their icons, full name in the tooltip).
S.BAR_GRID = { 182, 182, 112, 112 }
local function barSwitch(bar, id, label, col, tip)
    return { type = "check", small = true, col = col, label = label, tip = tip, bar = bar, barId = id,
             get = function() return OMQ:BarIconOn(bar, id) end,
             set = function(v) OMQ:SetBarIcon(bar, id, v) end }
end
local function barAll(bar, ids, col)
    return { type = "pair", col = col, bar = bar,
             labels = { "All on", "All off" },
             click = function(i) for _, id in ipairs(ids()) do OMQ:SetBarIcon(bar, id, i == 1) end end }
end
local function barItems()
    local out = {}
    local CB, RB, GB = OMQ.CheckBar, OMQ.RunBar, OMQ.GuideBar
    -- column 1: the check bar
    local checks = (CB and CB.ITEMS) or {}
    out[#out + 1] = { type = "head", col = 1, label = "Check bar" }
    out[#out + 1] = barAll("check", function()
        local ids = {}
        for _, it in ipairs(checks) do ids[#ids + 1] = it.id end
        return ids
    end, 1)
    for _, it in ipairs(checks) do
        out[#out + 1] = barSwitch("check", it.id, it.label, 1, "Shows the " .. it.label .. " icon in the check bar. Icons that open with a level stay hidden until then.")
        if it.id == "progress" then
            out[#out + 1] = { type = "check", small = true, indent = true, col = 1, label = "Hide at level 60",
                tip = "At level 60 the Progress Check leaves the check bar. Switch off to keep it there.",
                get = function() return OMQ.db.options.progressHide60 ~= false end,
                set = function(v)
                    OMQ.db.options.progressHide60 = v and true or false
                    OMQ:Fire("BAR_ICONS_CHANGED", "check")
                end }
        end
    end
    -- column 2: the runs, then the guidance bar
    local runs = (RB and RB.ITEMS) or {}
    out[#out + 1] = { type = "head", col = 2, label = "Run bar" }
    out[#out + 1] = barAll("run", function()
        local ids = {}
        for _, it in ipairs(runs) do ids[#ids + 1] = it.id end
        for _, d in ipairs(OMQ.Dungeons or {}) do ids[#ids + 1] = "d:" .. d.key end
        return ids
    end, 2)
    for _, it in ipairs(runs) do
        out[#out + 1] = barSwitch("run", it.id, it.label, 2, "Shows the " .. it.label .. " icon in the run bar.")
    end
    local kinds = {}
    if GB and GB.GROUP then kinds[#kinds + 1] = GB.GROUP end
    for _, k in ipairs((OMQ.Guide and OMQ.Guide.kinds) or {}) do kinds[#kinds + 1] = k end
    out[#out + 1] = { type = "head", col = 2, label = "Guidance bar" }
    out[#out + 1] = barAll("guide", function()
        local ids = {}
        for _, k in ipairs(kinds) do ids[#ids + 1] = k.id end
        ids[#ids + 1] = "prof"
        return ids
    end, 2)
    for _, k in ipairs(kinds) do
        out[#out + 1] = barSwitch("guide", k.id, k.label, 2, "Shows the " .. k.label .. " icon in the guidance bar. The meeting point always stays.")
    end
    out[#out + 1] = barSwitch("guide", "prof", "Profession trainers", 2, "Shows a trainer icon for each of your professions in the guidance bar.")
    -- columns 3 and 4: every dungeon and raid; on the bar only when it fits your level
    local list = OMQ.Dungeons or {}
    out[#out + 1] = { type = "head", col = 3, label = "Dungeons and raids" }
    out[#out + 1] = { type = "note", col = 3, label = "Shown only in their level range" }
    local half = math.ceil(#list / 2)
    for i, d in ipairs(list) do
        local range = d.min == d.max and tostring(d.min) or (d.min .. "-" .. d.max)
        out[#out + 1] = barSwitch("run", "d:" .. d.key, (d.abbr or d.key) .. " (" .. range .. ")", i <= half and 3 or 4,
            d.name .. " (level " .. range .. "): its icon in the run bar while your level is in this range, and in the arrows of the Group Check.")
    end
    return out
end

local function allSections()
    local alerts = alertItems()
    append(alerts, {
        { type = "button",
          label = function() return S:SnoozeLabel("Snooze all alerts 30 min") end,
          click = function() S:SnoozeToggle() end },
        { type = "button", label = "Bring back dismissed alerts", done = "Done - dismissed alerts are back",
          click = function() OMQ.Alerts:ResetDismissed() end },
    })

    return {
        { title = "ALERTS", master = "alerts", col = 1, items = alerts },
        { title = "GROUP", master = "group", col = 1, items = {
            { type = "check", label = "Quest sync with the group",
              tip = "Exchange quest lists with the group. Quests are shared when someone accepts them.",
              get = function() return OMQ.db.options.questSync end,
              set = function(v) OMQ.db.options.questSync = v and true or false end },
            { type = "check", indent = true, label = "Share and accept quests automatically",
              tip = "A quest you accept is shared once with the group after a second; shared quests are accepted silently. Only between dads at most 5 levels apart. Nothing is shared inside dungeons or during a fight.",
              get = function() return OMQ.db.options.autoShare ~= false end,
              set = function(v) OMQ.db.options.autoShare = v and true or false end },
            { type = "button", indent = true, label = "Share my quests with the group now",
              tip = "Shares every quest of yours that a dad in the group lacks and can take (at most 5 levels apart). Only happens when you click here, not after a reload or when someone joins.",
              done = "Sharing your quests",
              click = function() if OMQ.QuestSync then OMQ.QuestSync:ShareNow() end end },
            -- decision 885: group item level icon
            { type = "check", label = "Group item level icon",
              tip = "A round icon left of the group frames: the average item level of the others in your group minus yours (+4 green = the group wears 4 item levels more than you, red = less). Hover lists every member. Right click hides it for this group; a new group brings it back. /omq ilvl lists the values.",
              get = function() return OMQ.db.options.groupILvl ~= false end,
              set = function(v)
                  OMQ.db.options.groupILvl = v and true or false
                  if OMQ.GroupILvl then OMQ.GroupILvl.Render() end
              end },
            -- decision 920: my item level in the character window
            { type = "check", label = "My item level in the character window",
              tip = "A round icon below the lower trinket slot of the character window shows your average item level (no shirt, no tabard, empty slots not counted). Hover shows the item level of every slot.",
              get = function() return OMQ.db.options.myILvl ~= false end,
              set = function(v)
                  OMQ.db.options.myILvl = v and true or false
                  if OMQ.MyILvl then OMQ.MyILvl.Render() end
              end },
            -- decision 921: item level or gear points for both icons
            { type = "segment", label = "Compare gear by",
              tip = "Item level: the average item level (both icons). Gear points: the points OMQ gives every worn item for the spec, as a share of the spec's pre-raid BiS scaled to the level (100% = as good as the pre-raid BiS), so classes and specs can be compared. Left click on either icon switches too.",
              options = { "Item level", "Gear points" },
              get = function() return (OMQ.GearPoints and OMQ.GearPoints.IsPoints()) and 2 or 1 end,
              set = function(i) if OMQ.GearPoints then OMQ.GearPoints.SetMode(i == 2 and "points" or "ilvl") end end },
            { type = "check", label = "Alt on an item: compare with the group",
              tip = "Hold Alt while hovering an item to see how it compares for every group member.",
              get = function() return OMQ.db.options.compare ~= false end,
              set = function(v) OMQ.db.options.compare = v and true or false end },
            { type = "check", label = "Show who needs a crafting material", unlock = "profession",
              tip = "Tooltip line on green or better materials a group member needs for a recipe.",
              get = function() return OMQ.db.options.needs ~= false end,
              set = function(v) OMQ.db.options.needs = v and true or false end },
            { type = "check", label = "Show Quest Tracker",
              tip = "Shows the quest progress of every dad when anyone in the group makes progress. Hides 60 seconds after the last progress; right click closes it. Your own progress is always sent to the others.",
              get = function() return OMQ.db.options.qtrack ~= false end,
              set = function(v) OMQ.db.options.qtrack = v and true or false end },
            -- decision 209: three-way toggle for the tracker background
            { type = "segment", indent = true, label = "Tracker background",
              tip = "None: only the text, with a shadow. Light: a see-through card. Full: the dark card.",
              options = { "None", "Light", "Full" },
              get = function()
                  local f = OMQ.QTrackFrame
                  local cur = f and f:Background() or "none"
                  for i, b in ipairs(f and f.BACKGROUNDS or { "none" }) do if b == cur then return i end end
                  return 1
              end,
              set = function(i)
                  local f = OMQ.QTrackFrame
                  if f and f.BACKGROUNDS[i] then f:SetBackground(f.BACKGROUNDS[i]) end
              end },
            -- decision 493: XP of a dungeon visit against XP outside
            { type = "check", label = "Dungeon XP card",
              tip = "When you leave a dungeon after at least 5 minutes inside: a card with the XP you got inside, its XP per hour and the XP per hour outside (your last 3 hours of play outside, AFK does not count). /omq dxp lists your last visits.",
              get = function() return OMQ.db.options.dungeonXP ~= false end,
              set = function(v) OMQ.db.options.dungeonXP = v and true or false end },
            -- decision 533: upgrade arrows on the game's item buttons
            { type = "check", label = "Upgrade arrows on items",
              tip = "A green arrow up on an item icon when it is an upgrade for you, a blue one when it is not for you but for another dad in your group. In your bags and bank, the loot window, need/greed rolls, merchants and quest rewards (and OMQ's own item icons).",
              get = function() return OMQ.db.options.upgradeArrows ~= false end,
              set = function(v)
                  OMQ.db.options.upgradeArrows = v and true or false
                  if OMQ.UpgradeArrows then OMQ.UpgradeArrows.All() end
              end },
            -- decision 886: equipment set items greyed out in the bags
            { type = "check", label = "Grey set items in bags",
              tip = "Items of your equipment sets (the game's Equipment Manager) look a little greyed out in your bags, and their tooltip names the set. So you see at a glance which blue and purple gear you may sell or disenchant. OMQ never sells these items itself.",
              get = function() return OMQ.db.options.bagSetGrey ~= false end,
              set = function(v)
                  OMQ.db.options.bagSetGrey = v and true or false
                  if OMQ.UpgradeArrows then OMQ.UpgradeArrows.Soon("Bags") end
              end },
            -- decision 832: the dungeon map
            { type = "check", label = "Dungeon map",
              tip = "In a classic dungeon or raid the world map (M) shows the layout of the dungeon instead of the continent, with < > for its layers and a button back to the normal map. No position of you on it: the game gives none in dungeons. /omq dmap all shows every dungeon to check its layers.",
              get = function() return OMQ.db.options.dungeonMap ~= false end,
              set = function(v)
                  OMQ.db.options.dungeonMap = v and true or false
                  if OMQ.DungeonMap and OMQ.DungeonMap.Refresh then OMQ.DungeonMap.Refresh() end
              end },
            -- decision 1038: icons of what a dungeon mob can do
            { type = "check", label = "Mob ability icons in dungeons",
              tip = "In a dungeon small icons sit left of the health bar of an enemy nameplate: Cleave (hits others next to the tank), Fear, Stun, Disarm - what that mob can do. Classic dungeons come from a database, the new Forever dungeons are learned while you play and shared with the dads. Enemy nameplates must be switched on. /omq mobab test shows all four on your target.",
              get = function() return OMQ.db.options.mobAbilities ~= false end,
              set = function(v) if OMQ.MobAbilityIcons then OMQ.MobAbilityIcons.SetEnabled(v) else OMQ.db.options.mobAbilities = v and true or false end end },
            -- decision 828: the end-of-dungeon report
            { type = "check", label = "End-of-dungeon report",
              tip = "When the last boss of a dungeon is dead: after about 10 seconds the whole screen shows every member of the group (also players without OMQ) as a 3D model on his class colour, with a title and the number that earned it. Click or Escape closes it; /omq report shows it again.",
              get = function() return OMQ.db.options.dungeonReport ~= false end,
              set = function(v) OMQ.db.options.dungeonReport = v and true or false end },
            -- decision 889: DPS record per boss
            { type = "check", label = "DPS record per boss",
              tip = "After a boss kill in a dungeon or raid: when your DPS on this boss beats your best so far (this character), one chat line names the new and the old record. The first kill of a boss only sets the record. /omq report records lists them.",
              get = function() return OMQ.db.options.dpsRecord ~= false end,
              set = function(v) OMQ.db.options.dpsRecord = v and true or false end },
            -- decision 530: the dungeon window
            { type = "check", label = "Dungeon window",
              tip = "In every dungeon a small window with the time, the XP from mobs, the coins you looted and the bosses and rares (a red X when dead). Hover over a boss: its loot. The - button folds it to one line; drag it to move it. /omq dwin reset puts it back.",
              get = function() return OMQ.db.options.dungeonWin ~= false end,
              set = function(v)
                  OMQ.db.options.dungeonWin = v and true or false
                  if OMQ.DungeonWinUI then OMQ.DungeonWinUI.Refresh() end
              end },
            -- decisions 334, 335: the threat meter
            { type = "segment", label = "Threat meter", unlock = "threat",
              tip = "A small frame with the threat of everyone in your group on your target, in percent (100 = he is the target). In group: whenever you are in a group. Dungeons: only inside a dungeon or raid. Always: also when you play alone, then it shows you and your pet (the pet may pull first); Aggro marks who holds the enemy, a dash means the game gives no value. Place it in the move mode; /omq threat reset puts it back.",
              options = { "In group", "Dungeons", "Never", "Always" },     -- decision 583: also solo
              get = function()
                  local m = OMQ.ThreatMeter and OMQ.ThreatMeter.Mode() or "group"
                  return (m == "group" and 1) or (m == "dungeon" and 2) or (m == "always" and 4) or 3
              end,
              set = function(i)
                  OMQ.db.options.threatMode = ({ "group", "dungeon", "never", "always" })[i] or "group"
                  OMQ.db.options.threat = nil
                  if OMQ.ThreatMeter then OMQ.ThreatMeter.Refresh() end
              end },
            { type = "check", label = "Follow group members on flights",
              tip = "If a member flies somewhere, your flight master picks the same destination. Hold Shift when you talk to the flight master to fly after him; without Shift the flight map opens as normal.",
              get = qolGet("flight"), set = qolSet("flight") },
            -- decision 515
            { type = "check", label = "Bag key opens the reagent bag too",
              tip = "The bag key (B) opens all bags together with the reagent bag, like Shift-B. Switched off, B opens only the normal bags again.",
              get = function() return OMQ.db.options.qol.reagentBag ~= false end,
              set = function(v) OMQ.db.options.qol.reagentBag = v and true or false; if OMQ.BagKey then OMQ.BagKey.Apply() end end },
            -- decision 986
            { type = "check", label = "Shift-Space opens the item quick search",
              tip = "Shift-Space opens a small search box (movable, from 3 letters on): up to 10 items with a price history and their current price, then mobs with their gold per kill, bosses, dungeons, zones and places, quests, navigator targets, capitals and dads, German or English names. Enter opens the History Check, the drops of a mob or boss, the Dungeon Check, sets the arrow to a place, asks mages for a portal, invites the dad or leads to the quest. Esc closes.",
              get = function() return OMQ.db.options.qol.quickSearch ~= false end,
              set = function(v) OMQ.db.options.qol.quickSearch = v and true or false; if OMQ.QuickSearch then OMQ.QuickSearch.Apply() end end },
            -- decision 203: the role for the item score, as spec icons
            { type = "choice", label = "Preferred Role", names = true,
              tip = "Your role for the item score the other dads see on Alt. The stats of an item are weighted for your class and this role. With Dual Spec each spec keeps its own role; without a choice the role follows the spec of your talents (or your choice in the BiS Check).",
              options = (function()
                  local out = {}
                  for i, r in ipairs(OMQ.Score and OMQ.Score.RoleChoices() or {}) do
                      out[i] = { label = r.short, tipText = r.label, icon = r.icon }
                  end
                  return out
              end)(),
              get = function()
                  if not OMQ.Score then return 1 end
                  local cur = OMQ.Score.MyRole()
                  for i, r in ipairs(OMQ.Score.RoleChoices()) do if r.id == cur then return i end end
                  return 1
              end,
              set = function(v)
                  local r = OMQ.Score and OMQ.Score.RoleChoices()[v]
                  if r then OMQ.Score.SetMyRole(r.id) end
              end },
        } },
        { title = "GUIDANCE", master = "guidance", col = 2, items = {
            { type = "check", label = "Show the icon bar",
              get = function() return OMQ.db.guide.bar end,
              set = function(v) OMQ.GuideBar:SetShown(v) end },
            { type = "check", label = "Follow pin and meeting point of the group",
              get = function() return OMQ.db.guide.receive ~= false end,
              set = function(v) OMQ.db.guide.receive = v and true or false end },
            { type = "check", label = "Share learned places with the group",
              tip = "Vendors, trainers, mailboxes and other places you have used are sent to group members with the addon, and theirs are added to your arrow targets.",
              get = function() return OMQ.db.guide.sharePlaces ~= false end,
              set = function(v) OMQ.db.guide.sharePlaces = v and true or false end },
            { type = "check", label = "Send Location Marker",
              tip = "Your map pin is sent to group members with the addon. Switched off, your pin is not sent and nobody's navigation gets it (useful with pin addons such as TomTom or Azimuth). The meeting point is still sent when you set it.",
              get = function() return OMQ.db.guide.share ~= false end,
              set = function(v) OMQ.db.guide.share = v and true or false end },
            { type = "button",
              label = function()
                  return OMQ.Arrow:IsMoveMode() and "Move mode ON - click to lock" or "Move arrow, alerts, bars, lists, tracker"
              end,
              click = function() OMQ.Arrow:ToggleMoveMode() end },
            { type = "choice", label = "Arrow style",
              tip = "Click the arrow you want: war arrowhead (default), rune chevrons, compass needle or crystal.",
              options = (OMQ.Arrow and OMQ.Arrow.StyleChoices) and OMQ.Arrow:StyleChoices() or {},
              get = function() return OMQ.Arrow and OMQ.Arrow:Style() or 1 end,
              set = function(v) if OMQ.Arrow then OMQ.Arrow:SetStyle(v) end end },
            -- decision 596: own markers on the world map
            { type = "check", label = "Markers on the world map",
              tip = "Runs: every open stop gets a numbered marker (1, 2, 3 in the order of the way) in the run's colour. A search from the icon bar (auction house, trainer, ...) gets one symbol. Left click on a marker: the arrow points there again. Right click: the marker goes away.",
              get = function() return OMQ.db.guide.mapMarkers ~= false end,
              set = function(v)
                  OMQ.db.guide.mapMarkers = v and true or false
                  if OMQ.MapMarkers then OMQ.MapMarkers.Refresh(true) end
              end },
            -- decision 697: quest givers of the zone on the world map
            { type = "check", label = "Quest givers on the world map",
              tip = "A yellow ! on the world map for every quest giver of the shown zone with a quest you can take now (no grey quests). Hover: quest names and rewards. Also the ! button at the top right of the world map and /omq givers.",
              get = function() return OMQ.db.guide.questGivers == true end,
              set = function(v)
                  OMQ.db.guide.questGivers = v and true or false
                  if OMQ.QuestGiverMap then OMQ.QuestGiverMap.SetEnabled(v) end
              end },
            -- decision 974: warlock summons on the world map
            { type = "check", label = "Warlock summons on the world map",
              tip = "Purple dots on the world map where warlocks offer summons (they use the Wuber or Wyft addon). Hover: place and price. Right click on the map button: a list of all places and prices. Left click: OMQ asks the cheapest open warlock, accepts his invite, shows a card while he summons you and the gold to pay next to his trade. Only warlocks your whispers reach are shown. Also the summon button at the top right of the world map and /omq port.",
              get = function() return OMQ.db.guide.port == true end,
              set = function(v)
                  if OMQ.Port then OMQ.Port.SetEnabled(v) else OMQ.db.guide.port = v and true or false end
              end },
            { type = "choice", label = "Map symbol for searches",
              tip = "The symbol on the world map for a destination of the icon bar: star, diamond or circle.",
              options = (OMQ.MapMarkers and OMQ.MapMarkers.IconChoices) and OMQ.MapMarkers.IconChoices() or {},
              get = function() return OMQ.MapMarkers and OMQ.MapMarkers.IconIndex() or 1 end,
              set = function(v) if OMQ.MapMarkers then OMQ.MapMarkers.SetIcon(v) end end },
            { type = "button", label = "Recalibrate arrow", done = "Run in a few directions",
              click = function() OMQ:RunCommand("arrow", "recalibrate") end },
            -- decision 495: the light on the nearest ore vein or herb
            { type = "segment", label = "Ore and herb glow",
              tip = "Miners and herbalists: the nearest ore vein or herb (up to 15 yards) lights up - orange for ore, green for herbs, gray when your skill is too low. Glow: a pulsing ring on the ground. Sparkle: rising stars. Beam: a column of light. Off: the game's own settings stay untouched. /omq glow test shows a sample.",
              options = (OMQ.NodeGlow and OMQ.NodeGlow.LABELS) or { "Glow", "Sparkle", "Beam", "Off" },
              get = function() return OMQ.NodeGlow and OMQ.NodeGlow.StyleIndex() or 1 end,
              set = function(i) if OMQ.NodeGlow then OMQ.NodeGlow.SetStyle(i) end end },
            -- decision 523: players of the other faction nearby
            { type = "check", label = "Warn about enemy players nearby",
              tip = "A card at the top of the screen when a player of the other faction shows up (his nameplate, your target, the mouse or a group member's target): name, level and class, red with a skull when he is 5 or more levels above you. Left click: target him and ping him for the group (cards that appear in a fight only after the fight); right click closes the card. The same player warns again after 5 minutes at the earliest. A red number on the minimap icon counts the enemies nearby, its tooltip names them. Quiet in major cities, the neutral towns (Booty Bay, Gadgetzan, Steamwheedle Port, Everlook, Ratchet, Cenarion Hold, Marshal's Refuge, Thorium Point), sanctuaries, dungeons and battlegrounds. Turns the game's enemy nameplates on. /omq enemy test shows a sample.",
              get = function() return OMQ.db.options.enemyWarn ~= false end,
              set = function(v) if OMQ.EnemyNear then OMQ.EnemyNear.SetEnabled(v) else OMQ.db.options.enemyWarn = v and true or false end end },
            -- decision 700: kill numbers right of enemy players' nameplates, shared with the dads
            { type = "check", label = "PvP numbers on enemy nameplates",
              tip = "Right of an enemy player's nameplate: green = how often you or your group killed him, red = how often he killed you (all your characters), blue = how often he killed the other dads (shared over the group and the guild). A 0 is left out. When you kill a player who killed a dad, that dad gets a card. His tooltip names the dads. /omq pvp test shows a sample, /omq pvp list the players.",
              get = function() return OMQ.db.options.pvpCount ~= false end,
              set = function(v) if OMQ.PvPCount then OMQ.PvPCount.SetEnabled(v) else OMQ.db.options.pvpCount = v and true or false end end },
            { type = "check", label = "Sound for the enemy warning",
              get = function() return OMQ.db.options.enemySound ~= false end,
              set = function(v) OMQ.db.options.enemySound = v and true or false end },
            -- decision 703: rare mobs nearby
            { type = "check", label = "Rare scanner",
              tip = "A sound and a card at the top of the screen when a rare or rare elite mob shows up (its nameplate, your target or the mouse): name, level and its 3D model. Left click: target it and put the skull on it (cards that appear in a fight only after the fight); right click closes the card. The same rare warns again after 10 minutes at the earliest; dead rares stay quiet; quiet in major cities. Turn the enemy nameplates on to find them from farther away. /omq rare test shows a sample.",
              get = function() return OMQ.db.options.rareScan ~= false end,
              set = function(v) if OMQ.RareScan then OMQ.RareScan.SetEnabled(v) else OMQ.db.options.rareScan = v and true or false end end },
            { type = "check", label = "Sound for the rare scanner",
              get = function() return OMQ.db.options.rareSound ~= false end,
              set = function(v) OMQ.db.options.rareSound = v and true or false end },
            { type = "check", label = "Share rare sightings with the group",
              tip = "Rares you find are sent to group members with the addon, and theirs show up for you too (only on the same map).",
              get = function() return OMQ.db.options.rareShare ~= false end,
              set = function(v) OMQ.db.options.rareShare = v and true or false end },
            { type = "check", label = "Rares on the world map",
              tip = "A skull on the world map for every known spawn place of the rares of the shown zone (grey: more than 5 levels below you). Hover: level, respawn time, when you last saw or killed it. Also the skull button at the top right of the world map and /omq rare map on|off.",
              get = function() return OMQ.db.guide.rareMap == true end,
              set = function(v)
                  OMQ.db.guide.rareMap = v and true or false
                  if OMQ.RareScan then OMQ.RareScan.SetMap(v) end
              end },
            { type = "check", label = "Share enemy sightings with the group",
              tip = "Enemy players you see are sent to group members with the addon, and theirs warn you too (only on the same map).",
              get = function() return OMQ.db.options.enemyShare ~= false end,
              set = function(v) OMQ.db.options.enemyShare = v and true or false end },
        } },
        { title = "AUTOMATIONS", master = "vendor", col = 2, items = {
            { type = "check", label = "Repair gear automatically", get = qolGet("repair"), set = qolSet("repair") },
            { type = "check", label = "Sell grey items automatically", get = qolGet("junk"), set = qolSet("junk"),
              tip = "Also sells what the auction helper found not worth the auction house (under +5%), unless it can be worn." },
            -- decision 259
            { type = "check", label = "Auction helper at the auction house", unlock = "auction",
              tip = "Lists what in your bags brings at least 5% more on the auction house than at the vendor and posts it with one click per auction. Fast mode: one button. Select mode: one row per item. Buy: weapon upgrades and the buff items of your class, stock up with one click per item.",
              get = function() return OMQ.db.options.ahHelper ~= false end,
              set = function(v) OMQ.db.options.ahHelper = v and true or false end },
            -- decision 722
            { type = "check", label = "Trading company reputation (Rep tab)", unlock = "auction",
              tip = "A Rep tab in the auction helper: your standing with the trading company and Merchant's Favor, every Waylaid Crate ranked by the cost of one Favor (crate plus the cheapest bundle, from the scanned prices) and the cheapest way to your goal standing, made into a shopping list with one click. Also a card when a crate in your bags can be filled with what you carry. Off by default. /omq rep prints the plan.",
              get = function() return OMQ.db.options.tradeRep == true end,
              set = function(v) if OMQ.TradeRep then OMQ.TradeRep.SetEnabled(v) else OMQ.db.options.tradeRep = v and true or false end end },
            -- decision 341: auction prices of everything and the crafting profit
            { type = "check", label = "Scan all auction prices when the auction house opens", unlock = "auction",
              tip = "Reads the whole auction house once an hour (it gives way to the auction helper) and keeps the lowest price of every item. The crafting profit uses these prices. /omq prices scan starts a scan by hand.",
              get = function() return OMQ.db.options.priceScan ~= false end,
              set = function(v) OMQ.db.options.priceScan = v and true or false end },
            -- decision 822
            { type = "check", label = "Share auction scans with the dads", unlock = "auction",
              tip = "After a full scan a short note goes to the guild; a dad whose prices are older than 2 hours gets your scan, slowly in the background (paused in combat and instances). You get theirs the same way. Every guild member who runs OMQ counts as a dad.",
              get = function() return OMQ.db.options.scanShare ~= false end,
              set = function(v) OMQ.db.options.scanShare = v and true or false end },
            { type = "check", label = "Crafting profit in the profession window", unlock = "profession",
              tip = "Shows next to every recipe what it earns on the auction house (product price minus 5% cut minus the materials, from the scanned prices and the vendor prices you have seen) and a block with the numbers under the materials of the selected recipe.",
              get = function() return OMQ.db.options.craftProfit ~= false end,
              set = function(v) OMQ.db.options.craftProfit = v and true or false end },
            -- decision 661
            { type = "check", label = "Crafted item next to trainer recipes",
              tip = "Hovering a recipe at a profession trainer shows the item it makes in a second tooltip beside it, with all item lines of the addon (auction house and vendor price, the price of the whole batch). /omq recipetip shows what was found for the last recipe.",
              get = function() return OMQ.db.options.recipeItemTip ~= false end,
              set = function(v) OMQ.db.options.recipeItemTip = v and true or false end },
            -- decision 670
            { type = "check", label = "Disenchant value in the item tooltip",
              tip = "Green, blue and purple armor and weapons show what disenchanting them is worth: the expected materials (by item level, quality, weapon or armor) times their scanned auction prices. Hold Shift for each material with its chance. /omq de <item id> prints the numbers.",
              get = function() return OMQ.db.options.disenchantTip ~= false end,
              set = function(v) OMQ.db.options.disenchantTip = v and true or false end },
            -- decision 558
            { type = "check", label = "Skill route next to the profession window",
              tip = "A tab on the right edge of the profession window folds out the route of the Profession Check: which recipe to make how often, your current step with the crafts and materials still needed. A click on a step selects its recipe.",
              get = function() return OMQ.db.options.skillRoute ~= false end,
              set = function(v) OMQ.db.options.skillRoute = v and true or false; if OMQ.SkillRoute then pcall(OMQ.SkillRoute.Update) end end },
            -- decision 292
            { type = "check", label = "Vendor helper at the vendor",
              tip = "A window next to the vendor lists what you should sell there: grey items, gear not worth the auction house or unsold twice, white items worth no more there than here, and bound gear worse than what you wear. A click sells one item, a button sells all.",
              get = function() return OMQ.db.options.vendorHelper ~= false end,
              set = function(v) OMQ.db.options.vendorHelper = v and true or false end },
            -- decision 305
            { type = "check", label = "Accept quests at the quest giver",
              tip = "Talking to a quest giver accepts his quests one after the other, unless they are grey for you. Hold Shift to talk normally.",
              get = qolGet("autoAccept"), set = qolSet("autoAccept") },
            { type = "check", label = "Turn in finished quests",
              tip = "Finished quests are handed in when you talk to the NPC; the reward is taken when there is nothing to choose. Hold Shift to talk normally.",
              get = qolGet("autoTurnIn"), set = qolSet("autoTurnIn") },
            { type = "check", label = "Mark and preselect the best quest reward",
              tip = "With a choice of rewards, the best one for you by item score gets a gold frame and is preselected; when none is an upgrade, the one that sells for most. Its tooltip says why. Click another reward to change it.",
              get = qolGet("rewardHint"), set = qolSet("rewardHint") },
            -- decision 654
            { type = "check", label = "Quest of a quest item in its tooltip",
              tip = "Hovering a quest item shows the quests it belongs to: the quest level coloured like the quest log (grey, green, yellow, orange, red), the zone and the state (in your log with the progress, ready to turn in, not accepted, turned in). /omq qitem lists them for the last item.",
              get = function() return OMQ.db.options.questItemTip ~= false end,
              set = function(v) OMQ.db.options.questItemTip = v and true or false end },
            { type = "check", label = "Buy water (mana classes)", get = qolGet("water"), set = qolSet("water"),
              tip = "From level 10: tops the bags up to 20 of the best water the merchant sells. Before level 10 it costs too much." },
            { type = "check", label = "Open all mail at the mailbox",
              tip = "When you open a mailbox, money and items of every mail are taken (not cash on delivery). Switched off, only the One More Quest bet mails are opened. Bet mails are always deleted once empty.",
              get = qolGet("openmail"), set = qolSet("openmail") },
            { type = "check", label = "Close the mailbox after bet mail", unlock = "bets",
              tip = "After bet earnings are collected or bet debts are paid, the mailbox closes by itself.",
              get = function() return OMQ.db.options.qol.closemail == true end, set = qolSet("closemail") },
        } },
        { title = "CHAT", master = "chat", col = 2, items = {
            { type = "edit", label = "Hide messages containing",
              tip = "Words separated by commas. Every chat message that contains one of them (also as a part of a word, capital letters do not matter) is hidden in all channels and kept in the list below. The list is emptied on logout or reload.",
              get = function() return OMQ.ChatFilter:GetWordsText() end,
              set = function(v) OMQ.ChatFilter:SetWordsText(v) end },
            { type = "button",
              label = function() return "Show hidden messages (" .. OMQ.ChatFilter:Count() .. ")" end,
              closeOptions = true,          -- decision 252: the options window closes
              click = function() OMQ.ChatWindow:Toggle() end },
            -- decision 888: where a player is
            { type = "check", label = "Zone next to whispers",
              tip = "A whisper shows the zone of the player in front of his message when OMQ knows it (your group, friends list, guild, the Dungeon Browser, or his own OMQ). Otherwise a [Where?] link: one click asks the game with /who. Your own OMQ tells your zone only to players you whispered in the last 10 minutes.",
              get = function() return OMQ.db.options.whisperZone ~= false end,
              set = function(v) OMQ.db.options.whisperZone = v and true or false end },
            { type = "check", label = "Zones in the Dungeon Browser",
              tip = "Hovering a group or player in the Dungeon Browser shows a second tooltip below the game's one with the zone of every listed player. Good to invite players who are close to the dungeon.",
              get = function() return OMQ.db.options.lfgZone ~= false end,
              set = function(v) OMQ.db.options.lfgZone = v and true or false end },
            -- decision 869: the roll view
            { type = "check", label = "Item rolls in their own view",
              tip = "The need/greed/disenchant/pass lines and the roll numbers of group loot leave the chat. A small view on the left shows one card per item with Need / Greed / Pass buttons and a time bar (the game's own roll window is hidden), your roll, the highest roll (green when you are in front) and + for every roll. The winner line stays in the chat. Move mode: drag the item icon. /omq rolls test shows a test.",
              get = function() return OMQ.db.options.lootRolls ~= false end,
              set = function(v)
                  OMQ.db.options.lootRolls = v and true or false
                  if OMQ.LootRolls then OMQ.LootRolls.Render() end
              end },
            -- decision 929: the small roll buttons on the cards
            { type = "check", label = "Roll buttons on the cards",
              tip = "Shows the small Need / Greed / Pass buttons on each roll card. Without them you roll by clicking the card: left click Need, right click Greed, Shift + right click Pass (the clicks always work, also with the buttons shown). Shift + left click on the item icon still links the item into the chat.",
              get = function() return OMQ.db.options.lootRollButtons ~= false end,
              set = function(v)
                  OMQ.db.options.lootRollButtons = v and true or false
                  if OMQ.LootRolls then OMQ.LootRolls.Render() end
              end },
        } },
        { title = "CLASS", col = 2, class = true, items = classItems() },
        { title = "FLIP", col = 2, items = flipItems(
            { type = "check", label = "Flip helper (this character only)", unlock = "auction",
              tip = "A Flip button in the auction helper turns it into the flip helper: Sell as always, Buy with the item flip search (choose a search profile, Search, left click buys, Buy next) and the Blacklist of dismissed items. The auction house opens with the helper it was closed with. Off by default, switched on for each character on its own.",
              get = function()
                  if OMQ.Flip and OMQ.Flip.Enabled then return OMQ.Flip.Enabled() end
                  local c = OMQDB and OMQDB.flip and OMQDB.flip.chars and OMQDB.flip.chars[(UnitGUID and UnitGUID("player")) or "?"]
                  return (c and c.on == true) and true or false
              end,
              set = function(v)
                  if OMQ.Flip and OMQ.Flip.SetEnabled then OMQ.Flip.SetEnabled(v); return end
                  OMQDB = OMQDB or {}; OMQDB.flip = OMQDB.flip or {}; OMQDB.flip.chars = OMQDB.flip.chars or {}
                  local k = (UnitGUID and UnitGUID("player")) or "?"
                  OMQDB.flip.chars[k] = OMQDB.flip.chars[k] or {}
                  OMQDB.flip.chars[k].on = v and true or false
              end }
        ) },
        { title = "BARS", col = 2, grid = S.BAR_GRID, gridAlign = { [4] = 3 }, items = barItems() },
        { title = "INTERFACE", col = 2, items = {
            { type = "check", label = "Minimap icon",
              tip = "If hidden: /omq options opens the quick options, /omq minimap brings the icon back.",
              get = function() return not OMQ.db.minimap.hidden end,
              set = function(v) OMQ.Minimap:SetHidden(not v) end },
            { type = "check", label = "Sounds",
              tip = "Soft sounds of the game when something changes: a new alert card or popup, quest tracker progress, a stamp, a milestone or a won bet, and when a bet or vote starts. They follow your effects volume.",
              get = function() return OMQ.db.options.sound == true end,
              set = function(v) OMQ.db.options.sound = v and true or false end },
            { type = "check", label = "Red tint on out-of-range spells",
              tip = "Turns spell icons on Blizzard's action bars red when the action range check says the target is out of reach, including a hunter shot's minimum range.",
              get = function() return OMQ.db.options.rangeButtons == true end,
              set = function(v)
                  OMQ.db.options.rangeButtons = v and true or false
                  if OMQ.Range then OMQ.Range.SetButtonsEnabled(v) end
              end },
            { type = "check", label = "Distance to target",
              tip = "Shows an approximate distance band and a red-to-green-to-amber range bar based on the longest-range spell on your bars. Hunter minimum range is included. Drag it while move mode is on.",
              get = function() return OMQ.db.options.rangeDisplay == true end,
              set = function(v)
                  OMQ.db.options.rangeDisplay = v and true or false
                  if OMQ.Range then OMQ.Range.SetDisplayEnabled(v) end
              end },
            -- decision 655
            { type = "check", label = "Spell preview tab on the spellbook",
              tip = "A tab on the right edge of the spellbook (P) folds out which spells and ranks your class trainer teaches at every coming level and what they cost. Hover a spell for its tooltip. It stays closed until you click the tab.",
              get = function() return OMQ.db.options.spellPreview ~= false end,
              set = function(v) OMQ.db.options.spellPreview = v and true or false; if OMQ.SpellPreview then pcall(OMQ.SpellPreview.Update) end end },
            -- decision 891: ring menu on its own key
            { type = "check", label = "Ring menu",
              tip = "A key of your own (game key bindings, AddOns > One More Quest: Ring menu) opens a ring of icons around the mouse pointer: hearthstone, your fastest mount, your best food, drink and buff food, consumables and your class travel spells. Only what you have is shown; the editor sets what goes in and the order. Works in a fight too; the icons change only out of a fight. /omq ring shows the state.",
              get = function() return OMQ.db.options.ring ~= false end,
              set = function(v) OMQ.db.options.ring = v and true or false; if OMQ.Ring then OMQ.Ring.Apply() end end },
            { type = "segment", indent = true, label = "Ring menu use",
              tip = "Click to open: press the key, the ring shows, click an icon. The key again closes it. Hold to open: hold the key, move the mouse towards an icon (it lights up) and let go to use it; back in the middle nothing is used. The ring shows after 0.3 s; a shorter tap of the key mounts.",
              options = { "Click to open", "Hold to open" },
              get = function() return OMQ.db.options.ringMode == "hold" and 2 or 1 end,
              set = function(i) OMQ.db.options.ringMode = (i == 2) and "hold" or nil; if OMQ.Ring then OMQ.Ring.Apply() end end },
            -- decision 894: talent plan
            { type = "button", indent = true, label = "Edit the ring menu",
              tip = "Opens the ring editor: switch entries on or off, change their order, drag your own items, spells or macros in (also /omq ring edit).",
              click = function()
                  -- the options close first, the editor would lie over them (fix 902)
                  for _, n in ipairs({ "OneMoreQuestOptionsFull", "OneMoreQuestOptions" }) do
                      local f = _G[n]
                      if f and f.Hide then f:Hide() end
                  end
                  if OMQ.RingEdit then OMQ.RingEdit.Open() end
              end },
            { type = "check", label = "Talent Plan on the talent card",
              tip = "The talent card names the next point of your Talent Plan (check bar) once you activated the plan there. With exactly one free point a left click on the card learns it. With several free points (after a respec) nothing is learned automatically - set them in the talent window.",
              get = function() return OMQ.db.options.talentPlan ~= false end,
              set = function(v) OMQ.db.options.talentPlan = v and true or false; if OMQ.Alerts and OMQ.Alerts.Evaluate then pcall(OMQ.Alerts.Evaluate, OMQ.Alerts) end end },
            { type = "check", label = "Hide Objective Tracker",
              tip = "Hides the quest tracker on the screen. The game shows it again after login, reload and quest changes; the addon hides it each time. Switch off to see it again.",
              get = function() return OMQ.Tracker:Wanted() end,
              set = function(v) OMQ.Tracker:SetHidden(v) end },
            { type = "button",
              label = function() return OMQ.DadUI:IsApplied() and "Dad UI is on - restore my old UI" or "Switch to the Dad UI" end,
              tip = "Sets up the interface layout and settings of the group. Your current state is saved first and can be restored here.",
              click = function() OMQ.DadUI:Toggle() end },
            { type = "button", label = "Open lifetime statistics", closeOptions = true,
              click = function() OMQ:Fire("MINIMAP_LEFT_CLICK") end },
            { type = "button", label = "Reset all positions", done = "Positions reset",
              click = function()
                  OMQ:RunCommand("arrow", "reset"); OMQ:RunCommand("bar", "reset"); OMQ:RunCommand("alerts", "position"); OMQ:RunCommand("chat", "position"); OMQ:RunCommand("qtrack", "position"); OMQ:RunCommand("rolls", "reset")
                  OMQ.db.options.rangePos = nil
                  if OMQ.Range then OMQ.Range.Refresh() end
              end },
        } },
    }
end

-- the options of a feature that is not open yet stay hidden (UI/Unlock.lua). With a class token only the
-- class items of that class are left, and a class tab without items is left out (decision 586).
function S:Sections(class)
    local out = {}
    for _, sec in ipairs(allSections()) do
        local items = {}
        for _, it in ipairs(sec.items) do
            if not (it.unlock and OMQ.Unlock and not OMQ.Unlock:Has(it.unlock))
                and not (class and not S.ForClass(it, class)) then items[#items + 1] = it end
        end
        local copy = {}
        for k, v in pairs(sec) do copy[k] = v end
        copy.items = items
        if not (class and sec.class and #items == 0) then out[#out + 1] = copy end
    end
    return out
end

-- tells both option windows to redraw
function S:Changed(source)
    if source ~= "quick" and OMQ.Options then OMQ.Options:Refresh() end
    if source ~= "full" and OMQ.OptionsFull then OMQ.OptionsFull:Refresh() end
end

OMQ:On("SETTINGS_CHANGED", function(source) S:Changed(source) end)
