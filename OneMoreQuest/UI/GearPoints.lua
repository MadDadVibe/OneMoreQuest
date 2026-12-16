-- One More Quest: gear points as a share of the pre-raid BiS (decision 921)
-- The group item level icon (UI/GroupILvl.lua) and my item level in the character window (UI/MyILvl.lua) can show
-- spec points instead of the item level. Raw points of OMQ's item score (Score.lua) cannot be compared between
-- classes and specs (every spec weighs its own main stat 1, tanks count armour and stamina, melee weapon damage), so
-- the sum of the points of all worn items is shown as a share of a reference of the same spec:
--   reference = points of the spec's pre-raid BiS set (Data/BisLists.lua, list "B") at the same level
--               x GP.LevelShare(level) (items of a lower level carry fewer stats: (level + 5) / 65, at most 1)
-- 100 % = gear as good as the pre-raid BiS, scaled to the level. Hit and crit weights follow the level (decision 826),
-- for the worn items and for the reference alike.
-- Spec: mine from the BiS Check for the active talent group (Dual Spec, decision 926: my choice there for that
-- group, else its talents); dads from the role they send with their gear;
-- everybody else from the talent tree with the most points at the inspect, else from the group role, else the first
-- spec of the class (marked as a guess).
-- Mode: OMQDB.options.gearCompare = "points" or nil (item level). Left click on either icon switches both.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local GP = {}
OMQ.GearPoints = GP

GP.LIST = "B"                 -- pre-raid BiS list of the BiS Check
GP.TYPICAL_PLUS = 5           -- typical item level of the worn gear = level + this
GP.TOP_ILVL = 65              -- the typical item level at 60

local refCache = {}           -- spec key .. ":" .. bracket -> points

local function str(x) return type(x) == "string" and not (issecretvalue and issecretvalue(x)) end
local function num(x) return type(x) == "number" and not (issecretvalue and issecretvalue(x)) end

----------------------------------------------------------------------
-- Mode
----------------------------------------------------------------------
function GP.Mode()
    local o = OMQ.db and OMQ.db.options
    return (o and o.gearCompare == "points") and "points" or "ilvl"
end
function GP.IsPoints() return GP.Mode() == "points" end

function GP.SetMode(m)
    if not (OMQ.db and OMQ.db.options) then return end
    OMQ.db.options.gearCompare = (m == "points") and "points" or nil
    if OMQ.GroupILvl then OMQ.GroupILvl.Render() end
    if OMQ.MyILvl then OMQ.MyILvl.Render() end
end
function GP.Toggle() GP.SetMode(GP.IsPoints() and "ilvl" or "points") end

----------------------------------------------------------------------
-- Specs
----------------------------------------------------------------------
local function specs(class) return (OMQ.BisSpecs or {})[class or ""] or {} end

-- the spec of a class for a role (first one with a talent tree), else the first spec of the class
function GP.SpecForRole(class, role)
    local list = specs(class)
    for _, s in ipairs(list) do if s.role == role and (s.tab or 0) > 0 then return s end end
    for _, s in ipairs(list) do if s.role == role then return s end end
    return list[1]
end

-- the spec of a talent tree (1-3); with two specs on one tree (feral cat/bear) the role decides
function GP.SpecForTab(class, tab, role)
    local first
    for _, s in ipairs(specs(class)) do
        if s.tab == tab then
            if role and s.role == role then return s end
            first = first or s
        end
    end
    return first
end

-- the game's group role -> our role
function GP.RoleOfUnit(unit)
    if not UnitGroupRolesAssigned then return nil end
    local ok, r = pcall(UnitGroupRolesAssigned, unit)
    if not ok or not str(r) then return nil end
    if r == "TANK" then return "tank" elseif r == "HEALER" then return "heal" end
    return nil
end

-- the talent tree with the most points of the inspected unit (call while the inspect data is there), nil without
function GP.InspectTab()
    if not GetTalentTabInfo then return nil end
    local best, bp = nil, 0
    for t = 1, 3 do
        local r = { pcall(GetTalentTabInfo, t, true) }
        if r[1] then
            local v = (type(r[2]) == "string") and r[4] or r[6]
            v = num(v) and v or tonumber(v)
            if v and v > bp then best, bp = t, v end
        end
    end
    return best
end

-- my spec: what the BiS Check uses (my choice there, else my talents)
function GP.MySpec()
    if OMQ.BisCheck and OMQ.BisCheck.Current then
        local ok, s = pcall(OMQ.BisCheck.Current)
        if ok and type(s) == "table" then return s end
    end
    local _, class = UnitClass("player")
    return GP.SpecForRole(class, OMQ.Score and OMQ.Score.MyRole and OMQ.Score.MyRole() or nil)
end

-- the spec of another member: info = { class, role (sent by a dad), tab (from the inspect), unit }
-- returns spec, guessed (true when nothing told us the spec)
function GP.SpecOf(info)
    local class = info.class
    if info.role then return GP.SpecForRole(class, info.role), false end
    local groupRole = info.unit and GP.RoleOfUnit(info.unit) or nil
    if info.tab then
        local s = GP.SpecForTab(class, info.tab, groupRole)
        if s then return s, false end
    end
    if groupRole then return GP.SpecForRole(class, groupRole), false end
    return specs(class)[1], true
end

----------------------------------------------------------------------
-- Points
----------------------------------------------------------------------
local function loaded(link)
    if OMQ.GroupILvl and OMQ.GroupILvl.ItemLevel then return OMQ.GroupILvl.ItemLevel(link) ~= nil end
    return true
end

-- share of the 60 reference for a level: (level + 5) / 65, at most 1
function GP.LevelShare(level)
    level = tonumber(level) or 60
    return math.min(1, math.max(0.05, (level + GP.TYPICAL_PLUS) / GP.TOP_ILVL))
end

-- points of the worn items: linkOf(slot) -> link; returns points, items counted, items not loaded yet
-- spec: the spec key the item score weighs with (decision 923; false = role values)
function GP.Score(linkOf, class, role, level, spec)
    local SC = OMQ.Score
    if not SC then return nil, 0, 0 end
    local sum, n, missing = 0, 0, 0
    for _, slot in ipairs((OMQ.GroupILvl and OMQ.GroupILvl.SLOTS) or {}) do
        local l = linkOf(slot)
        if str(l) and l ~= "" then
            if loaded(l) then sum, n = sum + SC.Value(l, class, role, level, spec), n + 1
            else missing = missing + 1 end
        end
    end
    return sum, n, missing
end

-- points of the spec's pre-raid BiS set at a level (without the level share); nil while items are loading
function GP.BisPoints(spec, class, level)
    if type(spec) ~= "table" or not OMQ.Score then return nil end
    local b = OMQ.Score.Bracket and OMQ.Score.Bracket(level) or 6
    local key = tostring(spec.key) .. ":" .. b
    if refCache[key] then return refCache[key] end
    local sum, missing = 0, 0
    for _, e in ipairs(spec[GP.LIST] or {}) do
        local link = "item:" .. e[2]
        if loaded(link) then sum = sum + OMQ.Score.Value(link, class, spec.role, level, spec.key or false)
        else missing = missing + 1 end
    end
    if missing > 0 or sum <= 0 then return nil end
    refCache[key] = sum
    return sum
end

-- the reference for a spec at a level: BiS points x level share
function GP.Reference(spec, class, level)
    local p = GP.BisPoints(spec, class, level)
    return p and p * GP.LevelShare(level) or nil
end

-- the share in percent of worn items against the reference; returns pct, points, reference (nil when not ready)
function GP.Percent(linkOf, class, spec, level)
    if type(spec) ~= "table" then return nil end
    local pts, n, missing = GP.Score(linkOf, class, spec.role, level, spec.key or false)
    if not pts or n == 0 or missing > 0 then return nil end
    local ref = GP.Reference(spec, class, level)
    if not ref then return nil end
    return pts / ref * 100, pts, ref
end

local function myLink(slot) return GetInventoryItemLink and GetInventoryItemLink("player", slot) end
local function myLevel() return UnitLevel and tonumber((UnitLevel("player"))) or 60 end

-- my share, points, reference, spec
function GP.Mine()
    local _, class = UnitClass("player")
    local spec = GP.MySpec()
    local pct, pts, ref = GP.Percent(myLink, class, spec, myLevel())
    return pct, pts, ref, spec
end

-- the points of one item for me (rounded), nil when not loaded
function GP.MyItemPoints(link)
    if not (str(link) and link ~= "" and OMQ.Score) or not loaded(link) then return nil end
    local _, class = UnitClass("player")
    local spec = GP.MySpec()
    return OMQ.Score.Value(link, class, spec and spec.role or nil, myLevel(), spec and spec.key or nil)
end

-- "78%"
function GP.PctText(p)
    if not p then return "?" end
    return tostring(math.floor(p + 0.5)) .. "%"
end

function GP.SpecName(spec)
    return type(spec) == "table" and tostring(spec.name or spec.key or "?") or "?"
end

function GP._Reset() refCache = {} end
