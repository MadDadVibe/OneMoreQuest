-- One More Quest: ring menu (decision 891, MadDadVibe)
-- One key (game key bindings, AddOns > One More Quest: "Ring menu") opens a ring of icons around the mouse pointer:
-- hearthstone, mount (the fastest one my riding skill allows, fix 893), the best food, drink and buff food in the bags,
-- and the travel spells of the class (mage teleports, druid Teleport: Moonglade, shaman Astral Recall). Only what I
-- have is shown, at most 8 icons, the first one on top.
-- Two ways to use it (option, default "Click to open"):
--   Click to open: a press of the key shows the ring, a left click on an icon uses it and closes the ring; the key
--     again closes it without doing anything.
--   Hold to open: hold the key, move the mouse towards an icon (it lights up), let go = that icon is used. Back in the
--     middle (or far outside the ring) nothing is used when the key is let go. A short tap of the key (let go within
--     0.3 s in the middle) mounts (fix 893). Fix 927 (MadDadVibe 2026-12-16): the ring stays invisible for the first
--     0.3 s and out of a fight a key let go within 0.3 s always mounts, wherever the mouse went - a tap never uses a
--     potion by mistake. In a fight the restricted code has no clock and the addon may not tell it the time (attributes
--     of the secure ring are locked), so there only the look waits 0.3 s (alpha is not protected); a very fast flick
--     there still uses the icon in that direction.
-- Look (decision 896, MadDadVibe chose the mockup): a stone disc with a gold rim and dividers (Media/Ring_Disc<n>),
-- round sockets with the icons, a lit wedge and glow in hold mode, and the name of the lit or hovered icon in the middle.
-- Taint: everything is the game's secure templates. The key is a secure action button; its click is wrapped by a
-- secure handler (restricted code) that shows the ring at the mouse ("$cursor"), and on letting go in hold mode picks
-- the icon by the mouse direction and copies that icon's action attributes onto the key, so the key itself casts it.
-- The icons are secure action buttons of the ring; their click hides the ring in restricted code. So the ring works in
-- a fight too. Its content (icons and their actions) is only changed out of a fight. Nothing here touches the action
-- bars or opens a Blizzard window. The light of the icon under the mouse direction is a texture alpha (insecure, allowed).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local R = {}
OMQ.Ring = R

R.MAX = 8
R.SIZE = 46              -- socket size (icon inside), smaller with 7-8 icons (decision 896)
R.RADIUS = 80            -- distance of the icon centres from the middle
R.ICON = 0.6             -- icon side / socket size: the square stays inside the socket's gold ring
R.DISC = 240             -- the stone disc with the gold rim (decision 896, mockup "Ring-Menü Mockup 4 bis 8 Optionen")
R.MEDIA = "Interface\\AddOns\\OneMoreQuest\\Media\\"
-- socket size and radius by the number of icons
function R.Layout(n)
    if n <= 5 then return 50, 78 end
    if n == 6 then return 46, 82 end
    return 42, 84
end
R.AREA = 900             -- size of the invisible square that reads the mouse direction in hold mode
R.DEAD = 26              -- middle: letting go here does nothing (pixels), a short tap here mounts (hold mode)
R.TAP = 0.3              -- hold mode: key let go within this many seconds = mount (timed by R.MarkLong); the ring shows after it (fix 927)
R.HEARTHSTONE = 6948
-- the class travel spells (mage teleports of both factions, druid, shaman)
R.TRAVEL = {
    MAGE = { 3561, 3562, 3565, 3567, 3563, 3566 },
    DRUID = { 18960 },
    SHAMAN = { 556 },
}
R.MOUNT_ICON = "Interface\\Icons\\Ability_Mount_RidingHorse"
R.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

_G["BINDING_NAME_CLICK OneMoreQuestRingKey:LeftButton"] = "Ring menu"

local ring, key
local slices = {}
local pending = false
local entries = {}

local function combat() return InCombatLockdown and InCombatLockdown() end
local function secret(v) return issecretvalue and issecretvalue(v) end

function R.Enabled()
    local o = OMQ.db and OMQ.db.options
    return not o or o.ring ~= false
end
-- "click" (default) or "hold"
function R.Mode()
    local o = OMQ.db and OMQ.db.options
    return (o and o.ringMode == "hold") and "hold" or "click"
end

----------------------------------------------------------------------
-- Content
----------------------------------------------------------------------
local function itemCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return 0 end
    local ok, n = pcall(f, id)
    if ok and type(n) == "number" and not secret(n) then return n end
    return 0
end
local function itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then
        local ok, i = pcall(C_Item.GetItemIconByID, id)
        if ok and i then return i end
    end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if f then local _, _, _, _, icon = f(id); return icon end
end
local function spellKnown(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, k = pcall(C_SpellBook.IsSpellKnown, id)
        if ok and k then return true end
    end
    if IsPlayerSpell then local ok, k = pcall(IsPlayerSpell, id); if ok and k then return true end end
    if IsSpellKnown then local ok, k = pcall(IsSpellKnown, id); if ok and k then return true end end
    return false
end
local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then local ok, t = pcall(C_Spell.GetSpellTexture, id); if ok and t then return t end end
    if GetSpellTexture then local ok, t = pcall(GetSpellTexture, id); if ok and t then return t end end
end
local function level() return UnitLevel and tonumber((UnitLevel("player"))) or 1 end

-- the best food or drink of one kind in the bags that I can use now: the highest need level, then the bigger stack
function R.BestFood(kind)
    local V = OMQ.Vendor
    local Ct = C_Container
    if not (V and V.FoodKind and Ct and Ct.GetContainerNumSlots and Ct.GetContainerItemInfo) then return nil end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local lvl = level()
    local counts, need = {}, {}
    for bag = 0, (OMQ.LastBag and OMQ.LastBag() or 4) do
        for s = 1, Ct.GetContainerNumSlots(bag) or 0 do
            local it = Ct.GetContainerItemInfo(bag, s)
            local id = it and it.itemID
            if type(id) == "number" and not secret(id) and V.FoodKind(id) == kind then
                counts[id] = (counts[id] or 0) + (tonumber(it.stackCount) or 1)
                if need[id] == nil then need[id] = (info and select(5, info(id))) or 1 end
            end
        end
    end
    local best
    for id, n in pairs(counts) do
        local nd = need[id]
        if nd <= lvl then
            if not best or nd > need[best] or (nd == need[best] and (n > counts[best] or (n == counts[best] and id < best))) then
                best = id
            end
        end
    end
    return best
end

R.FAST_WORDS = {
    [100] = { "very fast", "extremely fast", "sehr schnell", "äußerst schnell" },
    [60] = { "fast mount", "schnelles reittier", "schnell" },
}
-- the riding speed a mount gives (60, 100, ...): the biggest "N%" in its spell text (German and English say "N%" / "N %")
local speedSeen = {}
function R.MountSpeed(spellID)
    if type(spellID) ~= "number" then return nil end
    if speedSeen[spellID] then return speedSeen[spellID] end
    local text
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, t = pcall(C_Spell.GetSpellDescription, spellID); if ok then text = t end
    end
    if (type(text) ~= "string" or text == "") and GetSpellDescription then
        local ok, t = pcall(GetSpellDescription, spellID); if ok then text = t end
    end
    if type(text) ~= "string" or secret(text) or text == "" then return nil end
    local best
    for n in text:gmatch("(%d+)%s?%%") do
        n = tonumber(n)
        if n and n >= 40 and n <= 310 and (not best or n > best) then best = n end
    end
    -- classic mount texts name no number: "This is a very fast mount." / "Dies ist ein sehr schnelles Reittier." (fix 895)
    if not best then
        local low = text:lower()
        for _, w in ipairs(R.FAST_WORDS[100]) do if low:find(w, 1, true) then best = 100; break end end
        if not best then
            for _, w in ipairs(R.FAST_WORDS[60]) do if low:find(w, 1, true) then best = 60; break end end
        end
    end
    if best then speedSeen[spellID] = best end
    return best
end
function R._ResetSpeed() for k in pairs(speedSeen) do speedSeen[k] = nil end end
-- my riding skill: 150 (Journeyman, 100 % mounts), 75 (Apprentice, 60 %) or nil when the game does not say
R.RIDING_SPELLS = { [33391] = 150, [33388] = 75 }
R.RIDING_NAMES = { riding = true, reiten = true }
function R.RidingSkill()
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, (GetNumSkillLines() or 0) do
            local ok, name, header, _, rank = pcall(GetSkillLineInfo, i)
            if ok and type(name) == "string" and not header and R.RIDING_NAMES[name:lower()] and type(rank) == "number" then return rank end
        end
    end
    if spellKnown(33391) then return 150 end
    if spellKnown(33388) then return 75 end
    return nil
end
-- right after a loading screen the game may not list the skill lines yet: then the last skill read counts (fix 911)
function R.KnownRidingSkill()
    local s = R.RidingSkill()
    if s then R.lastSkill = s end
    return s or R.lastSkill
end
-- the best buff food in the bags (Well Fed, OMQ.BuyKind "food"): the highest need level I can use, then the bigger stack
function R.BestBuffFood()
    local Ct = C_Container
    if not (OMQ.BuyKind and Ct and Ct.GetContainerNumSlots and Ct.GetContainerItemInfo) then return nil end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local lvl = level()
    local counts, need = {}, {}
    for bag = 0, (OMQ.LastBag and OMQ.LastBag() or 4) do
        for s = 1, Ct.GetContainerNumSlots(bag) or 0 do
            local it = Ct.GetContainerItemInfo(bag, s)
            local id = it and it.itemID
            if type(id) == "number" and not secret(id) and counts[id] == nil and need[id] == nil then
                local cls, sub
                if inst then local _, _, _, _, _, c, sc = inst(id); cls, sub = c, sc end
                if cls == 0 and sub == 5 and OMQ.BuyKind(id) == "food" then
                    need[id] = (info and select(5, info(id))) or 1
                    counts[id] = 0
                end
            end
            if counts[id] then counts[id] = counts[id] + (tonumber(it.stackCount) or 1) end
        end
    end
    local best
    for id, n in pairs(counts) do
        local nd = need[id]
        if nd <= lvl and (not best or nd > need[best] or (nd == need[best] and (n > counts[best] or (n == counts[best] and id < best)))) then
            best = id
        end
    end
    return best
end
-- the mount to call (MadDadVibe 2026-12-12): the fastest one I can ride - a 100 % mount when I have one and my riding
-- skill allows it (150), else a 60 % one. Among the fastest a favourite first, then the lowest id. When no mount text
-- names a speed, the old way: 0 (a random favourite) or the first usable one.
-- Fix 911: in a dungeon and right after a loading screen the game calls every mount "not usable" for a moment, so the
-- ring lost its mount and a short tap did nothing. Then the last mount picked while usable stays, and without one the
-- same choice is made from all collected mounts of my faction.
local function pickMount(J, ids, skill, ignoreUsable)
    local first, firstIcon, anyFav
    local best, bestIcon, bestSpeed, bestFav
    local myFaction = UnitFactionGroup and UnitFactionGroup("player")
    myFaction = (myFaction == "Horde" and 0) or (myFaction == "Alliance" and 1) or nil
    for _, id in ipairs(ids) do
        local ok2, name, spellID, icon, _, usable, _, fav, factionOnly, faction, hide, collected = pcall(J.GetMountInfoByID, id)
        if ok2 and collected and not hide then
            local ok = usable
            if ignoreUsable then ok = not (factionOnly and myFaction and faction ~= nil and faction ~= myFaction) end
            if fav and ok then anyFav = true end
            if ok and not first then first, firstIcon = id, icon end
            local sp = ok and R.MountSpeed(spellID)
            if sp and skill and skill < 150 and sp > 60 then sp = nil end     -- not ridable with my skill yet
            if sp and (not bestSpeed or sp > bestSpeed or (sp == bestSpeed and fav and not bestFav)) then
                best, bestIcon, bestSpeed, bestFav = id, icon, sp, fav and true or false
            end
        end
    end
    if best then return best, bestIcon, bestSpeed end
    if anyFav then return 0, R.MOUNT_ICON end
    return first, firstIcon
end
-- one mount the ring may call: collected, shown, of my faction and its speed allowed by my riding skill. Like fix 911
-- the journal's "usable" flag is not asked (in a dungeon / after a loading screen it is false for a moment).
-- Returns name, icon, speed or nil.
function R.MountRidable(id, skill)
    local J = C_MountJournal
    if type(id) ~= "number" or not (J and J.GetMountInfoByID) then return nil end
    local ok, name, spellID, icon, _, _, _, _, factionOnly, faction, hide, collected = pcall(J.GetMountInfoByID, id)
    if not (ok and name and collected and not hide) then return nil end
    local myFaction = UnitFactionGroup and UnitFactionGroup("player")
    myFaction = (myFaction == "Horde" and 0) or (myFaction == "Alliance" and 1) or nil
    if factionOnly and myFaction and faction ~= nil and faction ~= myFaction then return nil end
    local sp = R.MountSpeed(spellID)
    if sp and skill and skill < 150 and sp > 60 then return nil end
    return name, icon, sp
end
-- the tap mount chosen in the ring editor (decision 940, MadDadVibe 2026-12-19), per character: Setup().mount = the
-- mount id, nil = the fastest one on its own (below). A chosen mount I no longer have or cannot ride falls back to that.
function R.ChosenMount()
    local id = R.Setup().mount
    if type(id) ~= "number" then return nil end
    local name, icon, sp = R.MountRidable(id, R.KnownRidingSkill())
    if name then return id, icon, sp end
    return nil
end
function R.SetMount(id)
    R.Setup().mount = type(id) == "number" and id or nil
    if R.Apply then R.Apply() end
end
-- every mount the editor offers for the tap: fastest first, then by name
function R.MountList()
    local J = C_MountJournal
    local out = {}
    if not (J and J.GetMountIDs) then return out end
    local ok, ids = pcall(J.GetMountIDs)
    if not ok or type(ids) ~= "table" then return out end
    local skill = R.KnownRidingSkill()
    for _, id in ipairs(ids) do
        local name, icon, sp = R.MountRidable(id, skill)
        if name and not secret(name) then out[#out + 1] = { id = id, name = name, icon = icon, speed = sp } end
    end
    table.sort(out, function(a, b)
        local x, y = a.speed or 0, b.speed or 0
        if x ~= y then return x > y end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end
function R.Mount()
    local J = C_MountJournal
    if not (J and J.GetMountIDs and J.GetMountInfoByID) then return nil end
    local ok, ids = pcall(J.GetMountIDs)
    if not ok or type(ids) ~= "table" then return nil end
    local cid, cicon, csp = R.ChosenMount()
    if cid then return cid, cicon, csp, true end
    local skill = R.KnownRidingSkill()
    table.sort(ids)
    local id, icon, speed = pickMount(J, ids, skill, false)
    if id then
        R.lastMount = { id, icon, speed }
        return id, icon, speed
    end
    local last = R.lastMount
    if last then
        local have = last[1] == 0 and #ids > 0
        for _, i in ipairs(ids) do if i == last[1] then have = true; break end end
        if have then return last[1], last[2], last[3] end
    end
    return pickMount(J, ids, skill, true)
end

-- consumables in the bags (decision 898): elixirs, flasks, scrolls, weapon stones and oils, juju that OMQ knows as buff
-- items; one per use effect (the highest level I can use); stones and oils go on the main hand weapon
R.CONS_KINDS = { elixir = true, flask = true, scroll = true, stone = true, oil = true, juju = true }
function R.Consumables()
    local Ct = C_Container
    if not (OMQ.BuyKind and Ct and Ct.GetContainerNumSlots and Ct.GetContainerItemInfo) then return {} end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local spellOf = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local lvl = level()
    local best, order = {}, {}
    local seen = {}
    for bag = 0, (OMQ.LastBag and OMQ.LastBag() or 4) do
        for s = 1, Ct.GetContainerNumSlots(bag) or 0 do
            local it = Ct.GetContainerItemInfo(bag, s)
            local id = it and it.itemID
            if type(id) == "number" and not secret(id) and not seen[id] then
                seen[id] = true
                local kind = OMQ.BuyKind(id)
                if kind and R.CONS_KINDS[kind] then
                    local need = (info and select(5, info(id))) or 1
                    local fits = kind ~= "stone" or not (OMQ.AuctionBuy and OMQ.AuctionBuy.StoneFits) or OMQ.AuctionBuy.StoneFits(id) ~= false
                    if need <= lvl and fits then
                        local sp = spellOf and select(1, spellOf(id))
                        local line = (type(sp) == "string" and not secret(sp) and sp ~= "") and sp or ("item" .. id)
                        if not best[line] then order[#order + 1] = line end
                        if not best[line] or need > best[line].need or (need == best[line].need and id < best[line].id) then
                            best[line] = { id = id, need = need, kind = kind }
                        end
                    end
                end
            end
        end
    end
    local out = {}
    for _, line in ipairs(order) do
        local b = best[line]
        local attrs = { type = "item", item = "item:" .. b.id }
        if b.kind == "stone" or b.kind == "oil" then
            attrs = { type = "macro", macrotext = "/use item:" .. b.id .. "\n/use 16" }
        end
        out[#out + 1] = { kind = "cons", id = b.id, key = "cons:" .. b.id, icon = itemIcon(b.id) or R.QUESTION, attrs = attrs }
    end
    return out
end

-- the ring setup of this character (decision 898): order (keys), off (keys), custom (own items, spells, macros)
function R.Setup()
    local db = OMQ.db
    if not db then return { order = {}, off = {}, custom = {} } end
    db.ringSetup = db.ringSetup or {}
    local guid = UnitGUID and UnitGUID("player") or "?"
    local s = db.ringSetup[guid]
    if not s then s = { order = {}, off = {}, custom = {} }; db.ringSetup[guid] = s end
    s.order, s.off, s.custom = s.order or {}, s.off or {}, s.custom or {}
    return s
end

-- an own entry (dragged into the editor): item, spell or macro
function R.CustomEntry(c)
    if c.kind == "item" then
        return { kind = "item", id = c.id, key = "item:" .. c.id, custom = true, icon = itemIcon(c.id) or R.QUESTION,
                 missing = itemCount(c.id) == 0, attrs = { type = "item", item = "item:" .. c.id } }
    elseif c.kind == "spell" then
        return { kind = "spell", id = c.id, key = "spell:" .. c.id, custom = true, icon = spellIcon(c.id) or R.QUESTION,
                 missing = not spellKnown(c.id), attrs = { type = "spell", spell = c.id } }
    elseif c.kind == "macro" then
        local icon
        if GetMacroInfo then local ok, _, ic = pcall(GetMacroInfo, c.name); if ok then icon = ic end end
        return { kind = "macro", id = c.name, key = "macro:" .. tostring(c.name), custom = true, icon = icon or R.QUESTION,
                 missing = icon == nil, attrs = { type = "macro", macro = c.name } }
    end
end

-- fix 942: the tap mount macro. Druids (bear, cat, travel, moonkin ...) and shamans (Ghost Wolf) cannot mount while
-- shapeshifted, so the macro drops the form first with the secure /cancelform (same command on German and English
-- clients). Not in combat (no mount possible there; a bear tank must keep its form) and not while swimming (aquatic
-- form keeps the breath). Other classes keep their forms: Shadowform, stealth and stances do not stop a mount.
R.CANCEL_FORM = { DRUID = true, SHAMAN = true }
function R.MountMacro(mount)
    local _, class = UnitClass("player")
    local pre = R.CANCEL_FORM[class] and "/cancelform [form,nocombat,noswimming]\n" or ""
    return pre .. "/dismount [mounted]\n/run if not IsMounted() then C_MountJournal.SummonByID(" .. mount .. ") end"
end

-- every possible icon, in the default order: hearthstone, mount, food, drink, buff food, consumables, class travel,
-- own entries. Each has a key for the editor.
function R.Candidates()
    local out = {}
    if itemCount(R.HEARTHSTONE) > 0 then
        out[#out + 1] = { kind = "hearth", id = R.HEARTHSTONE, icon = itemIcon(R.HEARTHSTONE) or R.QUESTION,
                          attrs = { type = "item", item = "item:" .. R.HEARTHSTONE } }
    end
    local mount, micon, mspeed, mchosen = R.Mount()
    if mount then
        out[#out + 1] = { kind = "mount", id = mount, icon = micon or R.MOUNT_ICON, speed = mspeed, chosen = mchosen,
                          attrs = { type = "macro", macrotext = R.MountMacro(mount) } }
    end
    for _, kind in ipairs({ "food", "drink", "bufffood" }) do
        local id
        if kind == "bufffood" then id = R.BestBuffFood() else id = R.BestFood(kind) end
        if id then
            out[#out + 1] = { kind = kind, id = id, icon = itemIcon(id) or R.QUESTION, attrs = { type = "item", item = "item:" .. id } }
        end
    end
    for _, e in ipairs(R.Consumables()) do out[#out + 1] = e end
    local _, class = UnitClass("player")
    for _, sid in ipairs(R.TRAVEL[class] or {}) do
        if spellKnown(sid) then
            out[#out + 1] = { kind = "travel", id = sid, key = "travel:" .. sid, icon = spellIcon(sid) or R.QUESTION, attrs = { type = "spell", spell = sid } }
        end
    end
    local setup = R.Setup()
    local have = {}
    for _, e in ipairs(out) do e.key = e.key or e.kind; have[e.key] = true end
    for _, c in ipairs(setup.custom) do
        local e = R.CustomEntry(c)
        if e and not have[e.key] then out[#out + 1] = e; have[e.key] = true end
    end
    -- the order of the editor first, the rest behind in the default order
    local rank = {}
    for i, k in ipairs(setup.order) do rank[k] = i end
    for i, e in ipairs(out) do e.def = i end
    table.sort(out, function(x, y)
        local rx, ry = rank[x.key], rank[y.key]
        if rx and ry then return rx < ry end
        if rx then return true end
        if ry then return false end
        return x.def < y.def
    end)
    return out
end

-- the icons of the ring: the candidates that are switched on and present, at most 8
function R.Entries()
    local off = R.Setup().off
    local out = {}
    for _, e in ipairs(R.Candidates()) do
        if not off[e.key] and not e.missing and #out < R.MAX then out[#out + 1] = e end
    end
    return out
end

-- the place of icon i of n: the first on top, then clockwise; returns the unit direction (x, y)
function R.Direction(i, n)
    local a = math.pi / 2 - (i - 1) * 2 * math.pi / n
    return math.cos(a), math.sin(a)
end

-- the icon a mouse offset (dx, dy from the middle, pixels) points at, nil in the middle (same rule as the secure code)
function R.Pick(dx, dy, n)
    if not n or n < 1 or dx * dx + dy * dy < R.DEAD * R.DEAD then return nil end
    local best, bi
    for i = 1, n do
        local cx, cy = R.Direction(i, n)
        local d = dx * cx + dy * cy
        if not best or d > best then best, bi = d, i end
    end
    return bi
end

----------------------------------------------------------------------
-- Secure code (runs in the restricted environment; owner = the ring)
----------------------------------------------------------------------
R.KEY_SNIPPET = [=[
    local ring = owner
    self:SetAttribute("type", nil)
    local n = ring:GetAttribute("omq-n") or 0
    if n < 1 then
        ring:Hide()
        return false
    end
    if self:GetAttribute("omq-mode") ~= "hold" then
        if down then return false end
        if ring:IsShown() then
            ring:Hide()
        else
            ring:ClearAllPoints()
            ring:SetPoint("CENTER", "$cursor")
            ring:SetAlpha(1)
            ring:Show()
        end
        return false
    end
    if down then
        ring:ClearAllPoints()
        ring:SetPoint("CENTER", "$cursor")
        ring:SetAlpha(0)
        ring:Show()
        ring:SetAttribute("omq-long", nil)
        return false
    end
    if not ring:IsShown() then return false end
    local x, y = ring:GetMousePosition()
    ring:Hide()
    if not x then
        -- far outside the ring: a tap out of a fight still mounts (fix 927), else nothing
        if (PlayerInCombat and PlayerInCombat()) or ring:GetAttribute("omq-long") then return false end
        local mi = ring:GetAttribute("omq-mount") or 0
        if mi < 1 then return false end
        x, y = 0.5, 0.5
    end
    local area = ring:GetAttribute("omq-area")
    local dead = ring:GetAttribute("omq-dead")
    local dx, dy = (x - 0.5) * area, (y - 0.5) * area
    local bi
    local fight = PlayerInCombat and PlayerInCombat()
    if not fight and not ring:GetAttribute("omq-long") then
        -- fix 927: let go within 0.3 s (ring not shown yet) = a tap = mount, never the icon in the mouse direction
        bi = ring:GetAttribute("omq-mount") or 0
        if bi < 1 then return false end
    elseif dx * dx + dy * dy < dead * dead then
        -- a short tap in the middle mounts (MadDadVibe 2026-12-12); held longer and back in the middle = nothing
        -- the restricted code has no clock: the ring's own (insecure) update marks "omq-long" after 0.3 s (fix 897).
        -- That works out of a fight only - in a fight no mount anyway, so a tap there does nothing.
        if ring:GetAttribute("omq-long") or (PlayerInCombat and PlayerInCombat()) then return false end
        bi = ring:GetAttribute("omq-mount") or 0
        if bi < 1 then return false end
    else
        local best
        for i = 1, n do
            local d = dx * ring:GetAttribute("omq-cx" .. i) + dy * ring:GetAttribute("omq-cy" .. i)
            if not best or d > best then best, bi = d, i end
        end
    end
    local s = ring:GetFrameRef("omq-slice" .. bi)
    self:SetAttribute("type", s:GetAttribute("type"))
    self:SetAttribute("item", s:GetAttribute("item"))
    self:SetAttribute("spell", s:GetAttribute("spell"))
    self:SetAttribute("macrotext", s:GetAttribute("macrotext"))
    self:SetAttribute("macro", s:GetAttribute("macro"))
]=]
R.SLICE_POST = [=[ owner:Hide() ]=]

----------------------------------------------------------------------
-- Frames
----------------------------------------------------------------------
local function tooltip(b)
    local e = b.entry
    if not (GameTooltip and e) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if (e.kind == "travel" or e.kind == "spell") and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(e.id)
    elseif e.kind == "macro" then
        GameTooltip:SetText(tostring(e.id))
    elseif e.kind == "mount" then
        local name
        if e.id ~= 0 and C_MountJournal and C_MountJournal.GetMountInfoByID then
            local ok, n = pcall(C_MountJournal.GetMountInfoByID, e.id); if ok then name = n end
        end
        GameTooltip:SetText(e.id == 0 and "Random favourite mount" or (name or "Mount"))
        if e.speed then GameTooltip:AddLine(e.speed .. "% riding speed", 0.8, 0.8, 0.8) end
        if R.Mode() == "hold" then GameTooltip:AddLine("A short tap of the ring key mounts too", 0.8, 0.8, 0.8) end
        GameTooltip:AddLine(e.chosen and "Chosen in the ring editor (/omq ring edit)" or "Choose another in the ring editor (/omq ring edit)", 0.4, 0.8, 1)
    elseif GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(e.id)
    end
    GameTooltip:Show()
end

local function slice(i)
    local b = CreateFrame("Button", "OneMoreQuestRingSlot" .. i, ring, "SecureActionButtonTemplate")
    b:SetSize(R.SIZE, R.SIZE)
    b:RegisterForClicks("AnyUp")
    -- the lit glow around the socket (hold mode, decision 896), behind the socket
    b.lit = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b.lit:SetPoint("TOPLEFT", -9, 9)
    b.lit:SetPoint("BOTTOMRIGHT", 9, -9)
    b.lit:SetTexture(R.MEDIA .. "Ring_Glow")
    b.lit:SetAlpha(0)
    b.socket = b:CreateTexture(nil, "BACKGROUND")
    b.socket:SetAllPoints()
    b.socket:SetTexture(R.MEDIA .. "Ring_Socket")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER")
    b.icon:SetSize(R.SIZE * R.ICON, R.SIZE * R.ICON)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)          -- square inside the round socket (no mask: fix 897)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(R.MEDIA .. "Ring_Glow")
    hl:SetAlpha(0.35)
    b:SetScript("OnEnter", function(self)
        R.hover = self.entry
        if R.Seen() then tooltip(self) end
        R.Hub()
    end)
    b:SetScript("OnLeave", function() R.hover = nil; R.Hub(); if GameTooltip then GameTooltip:Hide() end end)
    if SecureHandlerWrapScript then SecureHandlerWrapScript(b, "OnClick", ring, "", R.SLICE_POST) end
    ring:SetFrameRef("omq-slice" .. i, b)
    b:Hide()
    return b
end

-- the name of an icon, for the middle of the ring
function R.EntryName(e)
    if not e then return nil end
    if e.kind == "mount" then
        if e.id ~= 0 and C_MountJournal and C_MountJournal.GetMountInfoByID then
            local ok, n = pcall(C_MountJournal.GetMountInfoByID, e.id)
            if ok and type(n) == "string" then return n end
        end
        return "Mount"
    elseif e.kind == "macro" then
        return tostring(e.id)
    elseif e.kind == "travel" or e.kind == "spell" then
        local n
        if C_Spell and C_Spell.GetSpellName then local ok, x = pcall(C_Spell.GetSpellName, e.id); if ok then n = x end end
        return n or "Travel"
    end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local n = info and select(1, info(e.id))
    return n or (e.kind == "hearth" and "Hearthstone") or "?"
end
-- the middle shows the name of the lit or hovered icon (decision 896)
function R.Hub(pick)
    if not (ring and ring.label) then return end
    local e = pick and entries[pick] or R.hover
    if e then
        ring.label:SetText(R.EntryName(e))
        ring.sub:SetText(R.Mode() == "hold" and "let go = use" or "click = use")
    else
        ring.label:SetText("Ring menu")
        ring.sub:SetText(R.Mode() == "hold" and "short tap = mount" or "click an icon")
    end
end

-- hold mode: once the key is held longer than a tap, the middle no longer mounts (fix 897; out of a fight only,
-- an attribute of the secure ring)
function R.MarkLong(f)
    f = f or ring
    if not (f and f.IsShown and f:IsShown()) or R.Mode() ~= "hold" or combat() then return false end
    if f:GetAttribute("omq-long") then return true end
    local now = GetTime and GetTime() or 0
    if R.shownAt and now - R.shownAt > R.TAP then
        f:SetAttribute("omq-long", true)
        return true
    end
    return false
end

-- hold mode: the ring shows itself only once the key is held longer than a tap (fix 927). SetAlpha is not protected, so
-- this works in a fight too; the restricted code set alpha 0 on key down.
local function alpha(f) local a = f and f.GetAlpha and f:GetAlpha(); return type(a) == "number" and a or 1 end
function R.Seen() return alpha(ring) >= 0.5 end
function R.Reveal(f)
    f = f or ring
    if not (f and f.IsShown and f:IsShown()) then return false end
    if R.Mode() ~= "hold" then
        if alpha(f) < 1 then f:SetAlpha(1) end
        return true
    end
    local now = GetTime and GetTime() or 0
    if R.shownAt and now - R.shownAt > R.TAP then
        if alpha(f) < 1 then f:SetAlpha(1) end
        return true
    end
    return false
end

-- hold mode: the icon in the mouse direction lights up (texture alpha only)
function R.Light()
    if not (ring and ring:IsShown()) then return nil end
    local n = #entries
    local pick
    if R.Mode() == "hold" and GetCursorPosition then
        local cx, cy = ring:GetCenter()
        local sc = ring:GetEffectiveScale() or 1
        local mx, my = GetCursorPosition()
        if cx and cy and mx and my then pick = R.Pick(mx / sc - cx, my / sc - cy, n) end
    end
    for i, b in ipairs(slices) do b.lit:SetAlpha((pick == i) and 1 or 0) end
    if ring.middle then ring.middle:SetAlpha((R.Mode() == "hold" and not pick) and 1 or 0) end
    if ring.wedge then
        if pick and n >= 2 then
            ring.wedge:SetAlpha(1)
            if ring.wedge.SetRotation then ring.wedge:SetRotation(-(pick - 1) * 2 * math.pi / n) end
        else
            ring.wedge:SetAlpha(0)
        end
    end
    if pick ~= ring.lastPick then ring.lastPick = pick; R.Hub(pick) end
    return pick
end

local function build()
    if ring then return end
    ring = CreateFrame("Frame", "OneMoreQuestRing", UIParent, "SecureHandlerBaseTemplate")
    ring:SetSize(R.AREA, R.AREA)
    ring:SetFrameStrata("DIALOG")
    ring:SetClampedToScreen(false)
    ring:SetAttribute("omq-area", R.AREA)
    ring:SetAttribute("omq-dead", R.DEAD)
    ring:SetAttribute("omq-n", 0)
    ring:SetAttribute("omq-mount", 0)
    ring:SetAttribute("omq-tap", R.TAP)
    -- the look (decision 896): stone disc with gold rim and dividers, lit wedge, glowing middle, name in the middle
    ring.disc = ring:CreateTexture(nil, "BACKGROUND")
    ring.disc:SetSize(R.DISC, R.DISC)
    ring.disc:SetPoint("CENTER")
    ring.wedge = ring:CreateTexture(nil, "BORDER")
    ring.wedge:SetSize(R.DISC - 4, R.DISC - 4)
    ring.wedge:SetPoint("CENTER")
    ring.wedge:SetAlpha(0)
    ring.middle = ring:CreateTexture(nil, "BORDER")
    ring.middle:SetSize(96, 96)
    ring.middle:SetPoint("CENTER")
    ring.middle:SetTexture(R.MEDIA .. "Ring_Glow")
    ring.middle:SetAlpha(0)
    ring.label = ring:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ring.label:SetPoint("CENTER", 0, 5)
    ring.label:SetWidth(76)
    if ring.label.SetFont then pcall(ring.label.SetFont, ring.label, "Fonts\\MORPHEUS.TTF", 12, "OUTLINE") end
    ring.label:SetTextColor(0.95, 0.82, 0.48)
    ring.sub = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ring.sub:SetPoint("TOP", ring.label, "BOTTOM", 0, -2)
    ring.sub:SetWidth(80)
    ring.sub:SetTextColor(0.62, 0.58, 0.5)
    for i = 1, R.MAX do slices[i] = slice(i) end
    ring:SetScript("OnShow", function() R.shownAt = GetTime and GetTime() or 0 end)
    ring:SetScript("OnUpdate", function(self)
        R.Light()
        R.MarkLong(self)
        R.Reveal(self)
    end)
    ring:Hide()
    key = CreateFrame("Button", "OneMoreQuestRingKey", UIParent, "SecureActionButtonTemplate")
    key:SetSize(1, 1)
    key:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    key:RegisterForClicks("AnyDown", "AnyUp")
    key:SetAttribute("useOnKeyDown", false)
    key:SetAttribute("omq-mode", R.Mode())
    if SecureHandlerWrapScript then SecureHandlerWrapScript(key, "OnClick", ring, R.KEY_SNIPPET) end
end

-- puts the content on the icons (out of a fight only)
function R.Apply()
    if not ring then return end
    if combat() then pending = true; return end
    pending = false
    entries = R.Enabled() and R.Entries() or {}
    local n = #entries
    key:SetAttribute("omq-mode", R.Mode())
    ring:SetAttribute("omq-n", n)
    local mi = 0
    for i, e in ipairs(entries) do if e.kind == "mount" then mi = i end end
    ring:SetAttribute("omq-mount", mi)
    local size, radius = R.Layout(n)
    local dn = math.max(1, math.min(n, R.MAX))
    if ring.disc then ring.disc:SetTexture(R.MEDIA .. "Ring_Disc" .. dn) end
    if ring.wedge then ring.wedge:SetTexture(R.MEDIA .. "Ring_Wedge" .. math.max(2, dn)) end
    R.Hub()
    for i, b in ipairs(slices) do
        local e = entries[i]
        b.entry = e
        if e then
            local cx, cy = R.Direction(i, n)
            ring:SetAttribute("omq-cx" .. i, cx)
            ring:SetAttribute("omq-cy" .. i, cy)
            b:ClearAllPoints()
            b:SetSize(size, size)
            if b.icon then b.icon:SetSize(size * R.ICON, size * R.ICON) end
            b:SetPoint("CENTER", ring, "CENTER", cx * radius, cy * radius)
            b.icon:SetTexture(e.icon)
            for _, a in ipairs({ "type", "item", "spell", "macrotext", "macro" }) do b:SetAttribute(a, e.attrs[a]) end
            b:Show()
        else
            for _, a in ipairs({ "type", "item", "spell", "macrotext", "macro" }) do b:SetAttribute(a, nil) end
            b:Hide()
        end
    end
    if n == 0 then ring:Hide() end
end

function R.Frames() return ring, key, slices end
function R.List() return entries end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "SPELLS_CHANGED",
    "COMPANION_LEARNED", "NEW_MOUNT_ADDED", "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD",
    "MOUNT_JOURNAL_USABILITY_CHANGED", "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED" }) do
    pcall(events.RegisterEvent, events, e)
end
local due = false
events:SetScript("OnEvent", function(_, event)
    if not ring then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then R.Apply() end
        return
    end
    -- after a loading screen the mount journal and skill lines come late: look once more 3 s later (fix 911)
    if event == "PLAYER_ENTERING_WORLD" and C_Timer then C_Timer.After(3, function() pcall(R.Apply) end) end
    if not due and C_Timer then
        due = true
        C_Timer.After(0.5, function() due = false; pcall(R.Apply) end)
    elseif not C_Timer then
        R.Apply()
    end
end)

OMQ:On("READY", function()
    build()
    R.Apply()
end)

-- /omq ring mounts: every collected mount with the speed read from its text (kept in OMQDB.ringMounts for the WTF file)
function R.MountProbe()
    local J = C_MountJournal
    local out = { "riding skill " .. tostring(R.RidingSkill()) }
    if J and J.GetMountIDs then
        local ok, ids = pcall(J.GetMountIDs)
        for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
            local ok2, name, spellID, _, _, usable, _, fav, _, _, hide, collected = pcall(J.GetMountInfoByID, id)
            if ok2 and collected then
                local text = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
                out[#out + 1] = string.format("%s %s spell %s usable %s fav %s hide %s speed %s: %s", tostring(id), tostring(name),
                    tostring(spellID), tostring(usable), tostring(fav), tostring(hide), tostring(R.MountSpeed(spellID)), tostring(text))
            end
        end
    end
    local pick, _, sp = R.Mount()
    out[#out + 1] = "ring takes " .. tostring(pick) .. " (speed " .. tostring(sp) .. ")"
    if OMQ.db then OMQ.db.ringMounts = out end
    for _, l in ipairs(out) do OMQ:Print(l) end
    return out
end

OMQ:RegisterCommand("ring", function(arg)
    if arg == "mounts" then return R.MountProbe() end
    if arg == "edit" then if OMQ.RingEdit then OMQ.RingEdit.Open() end; return end
    local names = {}
    for _, e in ipairs(entries) do names[#names + 1] = e.kind .. " " .. tostring(e.id) end
    local bound = GetBindingKey and GetBindingKey("CLICK OneMoreQuestRingKey:LeftButton")
    OMQ:Print("Ring menu: " .. (R.Enabled() and R.Mode() or "switched off") .. ", key " .. tostring(bound or "not bound (game key bindings > AddOns > One More Quest)")
        .. ", icons: " .. (#names > 0 and table.concat(names, ", ") or "none"))
end, "the ring menu: mode, key and icons; 'edit' opens the editor, 'mounts' lists your mounts with their speed")
