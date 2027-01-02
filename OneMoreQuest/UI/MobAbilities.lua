-- One More Quest: mob ability icons (decision 1038)
-- Inside a 5-player dungeon every enemy nameplate shows small icons left of its health bar for what that mob can do
-- to the group: Cleave (hits others next to the tank), Fear, Stun, Disarm. Only the icons, always in this order.
--
-- Where the knowledge comes from:
--   * Data/MobAbilities.lua: the classic dungeons (vmangos database) and a few Forever mobs (Wowhead), see
--     tests/mobabilities_gen.py;
--   * learning in the game for the new Forever dungeons (MadDadVibe: "rest nach und nach"): when a mob with a
--     nameplate casts a spell (UNIT_SPELLCAST_START / _SUCCEEDED / _CHANNEL_START) the spell is sorted by the known
--     spell list, by what the game says about it (loss of control on me: stun, fear, disarm) or by the words of its
--     name and description (English and German). What a dad learns goes to the other dads (message MA) and is kept
--     in OMQDB.mobAb = { npc = { [npc] = bits }, spells = { [spell] = bits } }.
-- The mob is read at NAME_PLATE_UNIT_ADDED (its GUID can turn secret in a fight; then the plate keeps what it had).
-- Option: options.mobAbilities (default on). /omq mobab on | off | test | debug | list.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local A = {}
OMQ.MobAbilityIcons = A

A.BITS = { 1, 2, 4, 8 }
A.KINDS = { [1] = "Cleave", [2] = "Fear", [4] = "Stun", [8] = "Disarm" }
A.ICONS = {
    [1] = "Interface\\Icons\\Ability_Warrior_Cleave",
    [2] = "Interface\\Icons\\Spell_Shadow_Possession",
    [4] = "Interface\\Icons\\Spell_Holy_SealOfMight",       -- Hammer of Justice
    [8] = "Interface\\Icons\\Ability_Warrior_Disarm",
}
A.SIZE = 14          -- px of one icon
A.GAP = 1
A.PAD = 2            -- room between the last icon and the health bar
A.RESERVE = 32       -- room for the Overpower / Shadow Word: Death icon (UI/OverpowerMark.lua, UI/KillGlow.lua)
A.LINK = 4           -- seconds a loss of control on me is matched to a spell a mob cast
A.LOG = 20

-- words of a spell's name or description, lower case (string.lower keeps Ä Ö Ü, so both spellings)
A.WORDS = {
    [2] = { "fear", "flee", "terrify", "terrified", "horror", "furcht", "fliehen", "flieht", "entsetz", "schreckens" },
    [4] = { "stun", "betäub", "Betäub" },
    [8] = { "disarm", "entwaffn", "Entwaffn" },
    [1] = { "cleave", "arcing smash", "nearest all", "enemies in front", "in front of the caster", "in a cone",
            "spalten", "nächsten verbündeten", "vor dem zaubernden", "vor sich", "kegel" },
}

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not secret(v) then return v end
end

function A.Enabled()
    return not (OMQ.db and OMQ.db.options and OMQ.db.options.mobAbilities == false)
end

function A.Saved()
    if not OMQ.db then return nil end
    OMQ.db.mobAb = OMQ.db.mobAb or {}
    local s = OMQ.db.mobAb
    s.npc = s.npc or {}
    s.spells = s.spells or {}
    return s
end

local function bor(a, b)
    local out, bit = 0, 1
    while bit <= 8 do
        if (a % (bit * 2) >= bit) or (b % (bit * 2) >= bit) then out = out + bit end
        bit = bit * 2
    end
    return out
end
A.Or = bor
local function has(m, bit) return m % (bit * 2) >= bit end
A.Has = has

----------------------------------------------------------------------
-- who is it, what can it do
----------------------------------------------------------------------
function A.NpcOf(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

function A.Mask(npc)
    if type(npc) ~= "number" then return 0 end
    local m = (OMQ.MobAbilities and OMQ.MobAbilities[npc]) or 0
    local s = A.Saved()
    local l = s and s.npc[npc]
    if type(l) == "number" then m = bor(m, l) end
    return m
end

function A.InDungeon()
    if type(GetInstanceInfo) ~= "function" then return false end
    local ok, _, kind = pcall(GetInstanceInfo)
    return ok and not secret(kind) and kind == "party"
end

local wordCache = {}
-- the bits of a spell: known list, then what I learned, then its words
function A.SpellBits(id, name, desc)
    if type(id) ~= "number" then return 0 end
    local m = (OMQ.MobAbilitySpells and OMQ.MobAbilitySpells[id]) or 0
    local s = A.Saved()
    if s and type(s.spells[id]) == "number" then m = bor(m, s.spells[id]) end
    if m > 0 then return m end
    if name == nil and desc == nil and wordCache[id] then return wordCache[id] end
    local fromGame = name == nil and desc == nil
    if name == nil then
        if C_Spell and C_Spell.GetSpellName then name = plain(C_Spell.GetSpellName, id) end
        if name == nil and GetSpellInfo then name = plain(GetSpellInfo, id) end
    end
    if desc == nil then
        if C_Spell and C_Spell.GetSpellDescription then desc = plain(C_Spell.GetSpellDescription, id) end
        if desc == nil and GetSpellDescription then desc = plain(GetSpellDescription, id) end
    end
    local text = ((type(name) == "string" and name or "") .. " | " .. (type(desc) == "string" and desc or "")):lower()
    for _, bit in ipairs(A.BITS) do
        for _, w in ipairs(A.WORDS[bit]) do
            if text:find(w:lower(), 1, true) then m = bor(m, bit); break end
        end
    end
    -- a spell whose text the game has not loaded yet is asked again next time
    if fromGame and (name ~= nil or desc ~= nil) then wordCache[id] = m end
    return m
end

----------------------------------------------------------------------
-- learning
----------------------------------------------------------------------
local log = {}
local function note(text)
    table.insert(log, 1, ("%.1f %s"):format(GetTime(), text))
    while #log > A.LOG do table.remove(log) end
end
function A.Log() return log end

-- true when something new was kept; share = tell the dads
function A.Learn(npc, bits, share, why)
    if type(npc) ~= "number" or type(bits) ~= "number" or bits <= 0 or bits > 15 then return false end
    local s = A.Saved()
    if not s then return false end
    local old = A.Mask(npc)
    local new = bor(old, bits)
    if new == old then return false end
    s.npc[npc] = bor(s.npc[npc] or 0, bits)
    note(("learned npc %d bits %d (%s)"):format(npc, bits, tostring(why)))
    if share and OMQ.GetChannel and OMQ:GetChannel() then OMQ:Send("MA", npc, s.npc[npc]) end
    A.RefreshAll()
    return true
end

OMQ:RegisterMessage("MA", function(f)
    A.Learn(tonumber(f[1]), tonumber(f[2]), false, "dad")
end)

local plates = {}      -- nameplate token -> { npc = id, frame = f }
local casts = {}       -- recent casts { spell, npc, at }

function A.OnCast(unit, spell)
    if type(unit) ~= "string" or secret(unit) or not unit:find("^nameplate") then return end
    if type(spell) ~= "number" or secret(spell) or not A.InDungeon() then return end
    local p = plates[unit]
    local npc = p and p.npc or A.NpcOf(plain(UnitGUID, unit))
    if not npc then return end
    table.insert(casts, 1, { spell = spell, npc = npc, at = GetTime() })
    while #casts > 20 do table.remove(casts) end
    local bits = A.SpellBits(spell)
    if bits > 0 then A.Learn(npc, bits, true, "spell " .. spell) end
end

A.LOC = { STUN = 4, STUN_MECHANIC = 4, FEAR = 2, FEAR_MECHANIC = 2, DISARM = 8 }
-- the game took control from me: the spell counts as that kind, and the mob that cast it just now learns it
function A.OnLossOfControl()
    if not (C_LossOfControl and C_LossOfControl.GetActiveLossOfControlData) then return end
    local n = plain(C_LossOfControl.GetActiveLossOfControlDataCount) or 1
    for i = 1, math.min(n, 5) do
        local d = plain(C_LossOfControl.GetActiveLossOfControlData, i)
        if type(d) == "table" then
            local kind, spell = d.locType, d.spellID
            local bit = not secret(kind) and A.LOC[kind] or nil
            if bit and type(spell) == "number" and not secret(spell) then
                local s = A.Saved()
                if s then s.spells[spell] = bor(s.spells[spell] or 0, bit) end
                local now = GetTime()
                for _, c in ipairs(casts) do
                    if c.spell == spell and now - c.at <= A.LINK then A.Learn(c.npc, bit, true, "control " .. spell) break end
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- the icons
----------------------------------------------------------------------
local pool = {}

local function healthBar(plate)
    local ok, hb = pcall(function()
        local uf = plate.UnitFrame
        if not uf then return nil end
        return uf.healthBar or uf.HealthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar) or uf
    end)
    if ok and type(hb) == "table" then return hb end
    return plate
end

local function newFrame()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(A.SIZE, A.SIZE)
    f:Hide()
    f.icons = {}
    for i = 1, 4 do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:SetSize(A.SIZE, A.SIZE)
        t:Hide()
        f.icons[i] = t
    end
    return f
end

local function release(f)
    if not f then return end
    f:Hide()
    pcall(f.SetParent, f, UIParent)
    pool[#pool + 1] = f
end

-- room for the Overpower / Shadow Word: Death icon when that feature runs for me
function A.Reserve()
    local op, kg = OMQ.OverpowerMark, OMQ.KillGlow
    if (op and op.Active and op.Active()) or (kg and kg.Active and kg.Active()) then return A.RESERVE end
    return 0
end

-- lays the icons of a mask right to left from the health bar; returns the number shown
local function draw(f, plate, mask)
    local n = 0
    local shownBits = {}
    for _, bit in ipairs(A.BITS) do if has(mask, bit) then shownBits[#shownBits + 1] = bit end end
    if #shownBits == 0 then f:Hide(); return 0 end
    local ok = pcall(function()
        f:SetParent(plate)
        f:ClearAllPoints()
        local w = #shownBits * A.SIZE + (#shownBits - 1) * A.GAP
        f:SetSize(w, A.SIZE)
        f:SetPoint("RIGHT", healthBar(plate), "LEFT", -A.PAD - A.Reserve(), 0)
        for i = 1, 4 do
            local t = f.icons[i]
            local bit = shownBits[i]
            if bit then
                t:SetTexture(A.ICONS[bit])
                t:ClearAllPoints()
                t:SetPoint("LEFT", f, "LEFT", (i - 1) * (A.SIZE + A.GAP), 0)
                t:Show()
                t.bit = bit
                n = n + 1
            else
                t:Hide()
                t.bit = nil
            end
        end
    end)
    if not ok then f:Hide(); return 0 end
    if f.SetIgnoreParentAlpha then pcall(f.SetIgnoreParentAlpha, f, true) end
    local lvl = plain(plate.GetFrameLevel, plate)
    if type(lvl) == "number" then pcall(f.SetFrameLevel, f, lvl + 4) end
    f:Show()
    return n
end

function A.Show(unit)
    local p = plates[unit]
    if not p then return end
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and plain(C_NamePlate.GetNamePlateForUnit, unit)
    local mask = (A.Enabled() and A.InDungeon() and p.npc) and A.Mask(p.npc) or 0
    if p.test then mask = 15 end
    if not plate or mask == 0 then
        if p.frame then release(p.frame); p.frame = nil end
        return
    end
    p.frame = p.frame or table.remove(pool) or newFrame()
    p.mask = mask
    if draw(p.frame, plate, mask) == 0 then release(p.frame); p.frame = nil end
end

function A.OnAdded(unit)
    if type(unit) ~= "string" or secret(unit) then return end
    local p = plates[unit] or {}
    plates[unit] = p
    p.npc = A.NpcOf(plain(UnitGUID, unit))
    p.test = nil
    -- friendly plates (dads, town guards) never get icons
    if plain(UnitCanAttack, "player", unit) == false then p.npc = nil end
    A.Show(unit)
end

function A.OnRemoved(unit)
    local p = plates[unit]
    if not p then return end
    if p.frame then release(p.frame) end
    plates[unit] = nil
end

function A.RefreshAll()
    for unit in pairs(plates) do A.Show(unit) end
end

function A.Clear()
    for unit in pairs(plates) do A.OnRemoved(unit) end
end

function A.FrameOf(unit) local p = plates[unit]; return p and p.frame end
function A.Plates() return plates end

function A.Test()
    local unit
    for u in pairs(plates) do if plain(UnitIsUnit, u, "target") then unit = u end end
    if not unit then
        local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and plain(C_NamePlate.GetNamePlateForUnit, "target")
        if not plate then return false end
        local t = plain(function() return plate.namePlateUnitToken end)
        if type(t) ~= "string" then return false end
        unit = t
        plates[unit] = plates[unit] or {}
    end
    plates[unit].test = true
    local plate = plain(C_NamePlate.GetNamePlateForUnit, unit)
    local p = plates[unit]
    p.frame = p.frame or table.remove(pool) or newFrame()
    draw(p.frame, plate, 15)
    return true
end

----------------------------------------------------------------------
-- driver
----------------------------------------------------------------------
local driver = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START", "LOSS_OF_CONTROL_ADDED",
    "PLAYER_REGEN_ENABLED" }) do
    pcall(driver.RegisterEvent, driver, e)
end

driver:SetScript("OnEvent", function(_, event, unit, a2, a3)
    if not OMQ.db then return end
    if event == "NAME_PLATE_UNIT_ADDED" then
        A.OnAdded(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        A.OnRemoved(unit)
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if A.Enabled() then A.OnCast(unit, a3) end
    elseif event == "LOSS_OF_CONTROL_ADDED" then
        if A.Enabled() and A.InDungeon() then A.OnLossOfControl() end
    else
        -- entering a dungeon / leaving a fight: the Overpower room may have changed, the dungeon too
        A.RefreshAll()
    end
end)

function A.SetEnabled(on)
    OMQ.db.options.mobAbilities = on and true or false
    A.RefreshAll()
end

OMQ:RegisterCommand("mobab", function(arg)
    arg = (arg or ""):lower():match("^%s*(%S*)") or ""
    if arg == "on" or arg == "off" then
        A.SetEnabled(arg == "on")
        OMQ:Print("Mob ability icons: " .. arg)
        OMQ:Fire("SETTINGS_CHANGED")
    elseif arg == "test" then
        if A.Test() then
            OMQ:Print("Mob ability icons: all four on the target's nameplate (Cleave, Fear, Stun, Disarm)")
        else
            OMQ:Print("Mob ability icons: target an enemy with a nameplate first (enemy nameplates must be switched on)")
        end
    elseif arg == "debug" then
        local n, withIcons = 0, 0
        for _, p in pairs(plates) do n = n + 1; if p.frame then withIcons = withIcons + 1 end end
        local s = A.Saved()
        local learned = 0
        for _ in pairs(s and s.npc or {}) do learned = learned + 1 end
        OMQ:Print(("option %s, in a dungeon %s, nameplates %d, with icons %d, mobs learned %d"):format(
            A.Enabled() and "on" or "off", tostring(A.InDungeon()), n, withIcons, learned))
        local tnpc = A.NpcOf(plain(UnitGUID, "target"))
        OMQ:Print(("target npc %s, icons %s"):format(tostring(tnpc), tostring(tnpc and A.Mask(tnpc))))
        for i = #log, 1, -1 do OMQ:Print(log[i]) end
    elseif arg == "list" then
        local s = A.Saved()
        local any = false
        for npc, bits in pairs(s and s.npc or {}) do
            local names = {}
            for _, bit in ipairs(A.BITS) do if has(bits, bit) then names[#names + 1] = A.KINDS[bit] end end
            OMQ:Print(("%d: %s"):format(npc, table.concat(names, ", ")))
            any = true
        end
        if not any then OMQ:Print("no mob learned yet in the game") end
    else
        OMQ:Print("/omq mobab on | off - icons left of the health bar of dungeon mobs: Cleave, Fear, Stun, Disarm (now: "
            .. (A.Enabled() and "on" or "off") .. ")")
        OMQ:Print("/omq mobab test - all four on the target's nameplate; debug - what is seen; list - mobs learned in the game")
    end
end)
