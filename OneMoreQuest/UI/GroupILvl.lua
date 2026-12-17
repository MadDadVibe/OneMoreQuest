-- One More Quest: group item level (decision 885)
-- A round icon left of the group frames shows how far the average item level of the group (without me) is from mine:
-- +4 green = the others wear on average 4 item levels more than I do, -4 red = less, "?" = nobody read yet.
-- Item level of a member = sum of the item levels of his worn items / number of worn items (no shirt, no tabard,
-- empty slots do not count, a two-hand weapon counts once). Dads with OMQ: from the gear they send (Gear.lua);
-- everybody else is read with the game's inspect, one member after the other (GI.GAP), never in a fight and never
-- while the game's inspect window is open. Forever's inspect has no range limit (MadDadVibe), a failed read is
-- tried again after GI.RETRY. Shown in every group from 2 players on, also in raids.
-- Hover: every member with his value, highest first. Right click: away for this group; a new group (other leader or
-- the group left) brings it back. Left click: switch between item level and gear points (% of the spec's pre-raid BiS,
-- UI/GearPoints.lua, decision 921); in points mode the number is the others' average share minus mine.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local GI = {}
OMQ.GroupILvl = GI

GI.SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }   -- no shirt (4), no tabard (19)
GI.GAP = 1.5          -- seconds between two inspects (the server throttles faster ones)
GI.TIMEOUT = 4        -- an inspect without answer after this counts as failed
GI.RETRY = 15         -- a failed member is asked again after this
GI.REFRESH = 600      -- everybody is read again after this
GI.ITEM_WAIT = 5      -- reads of an inspect answer while links are missing or item data loads (1 s apart)
GI.REREADS = 3        -- new inspects of a member whose answer still lacked links (GI.RETRY apart)
GI.SIZE = 32

local data = {}       -- key (guid) -> { avg, n, at, name, class, failedAt, stale }
local pending         -- { key, unit, at, tries }
local frame, ev
local placedOn

local function str(x) return type(x) == "string" and not (issecretvalue and issecretvalue(x)) end
local function num(x) return type(x) == "number" and not (issecretvalue and issecretvalue(x)) end
local function now() return GetTime and GetTime() or 0 end

function GI.Enabled()
    return OMQ.db and OMQ.db.options and OMQ.db.options.groupILvl ~= false and OMQ:Master("group") and true or false
end

----------------------------------------------------------------------
-- Item levels
----------------------------------------------------------------------
local function request(link)
    local id = tonumber(link:match("item:(%d+)"))
    if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

-- the item level of one item link or item string, nil while the game does not know the item yet
function GI.ItemLevel(link)
    if not str(link) or not link:find("item:") then return nil end
    local lvl
    local detailed = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if detailed then
        local ok, v = pcall(detailed, link)
        if ok and num(v) and v > 0 then lvl = v end
    end
    if not lvl then
        local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if info then
            local ok, _, _, _, v = pcall(info, link)
            if ok and num(v) and v > 0 then lvl = v end
        end
    end
    if not lvl then request(link) end
    return lvl
end

-- average over the worn items; linkOf(slot) gives the link or nil. Returns avg, items counted, items not loaded yet
function GI.Average(linkOf)
    local sum, n, missing = 0, 0, 0
    for _, slot in ipairs(GI.SLOTS) do
        local l = linkOf(slot)
        if str(l) and l ~= "" then
            local v = GI.ItemLevel(l)
            if v then sum, n = sum + v, n + 1 else missing = missing + 1 end
        end
    end
    if n == 0 then return nil, 0, missing end
    return sum / n, n, missing
end

local function points() return OMQ.GearPoints and OMQ.GearPoints.IsPoints() end

function GI.Mine()
    if points() then return (OMQ.GearPoints.Mine()) end
    return (GI.Average(function(slot) return GetInventoryItemLink and GetInventoryItemLink("player", slot) end))
end

----------------------------------------------------------------------
-- Members
----------------------------------------------------------------------
local function keyOf(unit)
    local g = UnitGUID and UnitGUID(unit)
    if str(g) then return g end
    local n = UnitName and UnitName(unit)
    return str(n) and ("name:" .. n) or nil
end

-- every other member of my group: { unit, key, name, class }
function GI.Members()
    local list = {}
    if not (IsInGroup and IsInGroup()) then return list end
    local me = UnitGUID and UnitGUID("player")
    local units = {}
    if IsInRaid and IsInRaid() then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        for i = 1, math.min(n, 40) do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        if UnitExists and UnitExists(u) then
            local k = keyOf(u)
            local self = (UnitIsUnit and UnitIsUnit(u, "player")) or (k and k == me)
            if k and not self then
                local name = UnitName and UnitName(u)
                local _, class = UnitClass(u)
                list[#list + 1] = { unit = u, key = k, name = str(name) and name or "?", class = str(class) and class or nil }
            end
        end
    end
    return list
end

-- the gear a dad sent (Gear.lua), as a slot -> link function, nil without gear; also his level and role
local function dadGear(key)
    if not (OMQ.Gear and OMQ.Gear.Of) then return nil end
    local gear, level, role = OMQ.Gear:Of(key)
    if type(gear) ~= "table" or next(gear) == nil then return nil end
    return function(slot) return gear[slot] or nil end, level, role
end

local function unitLevel(unit)
    local l = UnitLevel and UnitLevel(unit)
    return (num(l) and l > 0) and l or nil
end

-- the gear points share of a member (decision 921): value, how, spec, guessed
local function pointsOf(m)
    local GP = OMQ.GearPoints
    local gear, level, role = dadGear(m.key)
    local d = data[m.key]
    local how = "dad"
    if not gear then
        if not (d and d.links) then return nil, d and "inspect" or nil end
        local links = d.links
        gear, how = function(slot) return links[slot] end, "inspect"
    end
    level = tonumber(level) or (m.unit and unitLevel(m.unit)) or (d and d.level) or 60
    local spec, guessed = GP.SpecOf({ class = m.class, role = how == "dad" and role or nil,
                                      tab = how == "inspect" and d and d.tab or nil, unit = m.unit })
    return (GP.Percent(gear, m.class, spec, level)), how, spec, guessed
end

-- the value of a member: dads from their gear, the others from the last inspect
function GI.ValueOf(m)
    if points() then return pointsOf(m) end
    local gear = dadGear(m.key)
    if gear then
        local avg = GI.Average(gear)
        if avg then return avg, "dad" end
    end
    local d = data[m.key]
    return d and d.avg or nil, d and "inspect" or nil
end

-- the group key: the leader's guid (or name); a new leader = a new group
function GI.GroupKey()
    if not (IsInGroup and IsInGroup()) then return nil end
    if UnitIsGroupLeader and UnitIsGroupLeader("player") then return keyOf("player") end
    for _, m in ipairs(GI.Members()) do
        if UnitIsGroupLeader and UnitIsGroupLeader(m.unit) then return m.key end
    end
    return "group"
end

function GI.Hidden()
    local k = OMQ.db and OMQ.db.groupILvlHide
    return k ~= nil and k == GI.GroupKey()
end
function GI.Hide()
    if OMQ.db then OMQ.db.groupILvlHide = GI.GroupKey() end
    GI.Render()
end
function GI.Unhide()
    if OMQ.db then OMQ.db.groupILvlHide = nil end
    GI.Render()
end

-- my value, the average of the others with a value, the difference, rows for the tooltip (highest first)
function GI.Summary()
    local mine = GI.Mine()
    local rows, sum, n = {}, 0, 0
    for _, m in ipairs(GI.Members()) do
        local v, how, spec, guessed = GI.ValueOf(m)
        rows[#rows + 1] = { name = m.name, class = m.class, value = v, how = how, spec = spec, guessed = guessed,
                            key = m.key }
        if v then sum, n = sum + v, n + 1 end
    end
    local _, myClass = UnitClass("player")
    local myName = UnitName and UnitName("player")
    local mySpec = points() and OMQ.GearPoints.MySpec() or nil
    rows[#rows + 1] = { name = str(myName) and myName or "You", class = myClass, value = mine, me = true, spec = mySpec }
    table.sort(rows, function(a, b)
        if (a.value ~= nil) ~= (b.value ~= nil) then return a.value ~= nil end
        if a.value and b.value and a.value ~= b.value then return a.value > b.value end
        return tostring(a.name) < tostring(b.name)
    end)
    local avg = n > 0 and sum / n or nil
    local diff = (avg and mine) and (avg - mine) or nil
    return { mine = mine, avg = avg, diff = diff, read = n, rows = rows }
end

-- "+4", "-4", "0", "?" (points mode: "+12%")
function GI.Text(diff)
    if not diff then return "?" end
    local r = diff >= 0 and math.floor(diff + 0.5) or -math.floor(-diff + 0.5)
    local pct = points() and "%" or ""
    if r > 0 then return "+" .. r .. pct end
    return tostring(r) .. pct
end
-- one value for the tooltip and the chat: "61.4" or "78%"
function GI.Value(v)
    if not v then return nil end
    if points() then return OMQ.GearPoints.PctText(v) end
    return string.format("%.1f", v)
end
function GI.Color(diff)
    if not diff then return 1, 1, 1 end
    if diff >= 0.5 then return 0.2, 1, 0.2 end
    if diff <= -0.5 then return 1, 0.25, 0.25 end
    return 1, 1, 1
end

----------------------------------------------------------------------
-- Inspect queue
----------------------------------------------------------------------
local function inspectOpen() return _G.InspectFrame and _G.InspectFrame.IsShown and _G.InspectFrame:IsShown() end

local function finish()
    pending = nil
    if ClearInspectPlayer and not inspectOpen() then pcall(ClearInspectPlayer) end
end

-- the inspect answer of one slot: the link, else (fix: inspected gear points far too low) "item:<id>" from
-- GetInventoryItemID. The game leaves the link out for items this client has not seen yet; the item level is an
-- average and hardly moves, but the gear points are a sum and dropped to a few percent. Returns link, has link
local function slotLink(unit, slot)
    local l = GetInventoryItemLink and GetInventoryItemLink(unit, slot)
    if str(l) and l ~= "" then return l, true end
    local id = GetInventoryItemID and GetInventoryItemID(unit, slot)
    if num(id) and id > 0 then
        local s = "item:" .. id
        request(s)
        return s, false
    end
    return nil, false
end

-- read the inspect answer: wait (1 s steps, GI.ITEM_WAIT tries) while links are missing or items still load
local function readPending()
    local p = pending
    if not p then return end
    local links, want, got = {}, 0, 0
    for _, slot in ipairs(GI.SLOTS) do
        local l, real = slotLink(p.unit, slot)
        if l then
            links[slot], want = l, want + 1
            if real then got = got + 1 end
        end
    end
    local avg, n, missing = GI.Average(function(slot) return links[slot] end)
    p.tab = p.tab or (OMQ.GearPoints and OMQ.GearPoints.InspectTab() or nil)
    if (missing > 0 or got < want) and p.tries < GI.ITEM_WAIT then
        p.tries = p.tries + 1
        p.at = now()
        C_Timer.After(1, function() if pending == p then readPending() end end)
        return
    end
    local d = data[p.key] or {}
    data[p.key] = d
    if avg then
        d.avg, d.n, d.at, d.failedAt, d.stale = avg, n, now(), nil, nil
        -- for the gear points (decision 921): the links, the talent tree with the most points, the level
        d.links, d.got, d.want = links, got, want
        -- links still missing: read again soon (the items are known to the client by then), a few times at most
        if got < want then d.rereads = (d.rereads or 0) + 1 else d.rereads = nil end
        d.tab = p.tab or d.tab
        d.level = unitLevel(p.unit)
    else
        d.failedAt = now()
    end
    finish()
    GI.Render()
end

-- the next member that needs a read (not a dad with gear), nil when everybody is fresh
function GI.Next()
    local t = now()
    for _, m in ipairs(GI.Members()) do
        if not dadGear(m.key) then
            local d = data[m.key]
            local due = not d or not d.avg or d.stale or (d.at and t - d.at >= GI.REFRESH)
                or (d.rereads and d.rereads <= GI.REREADS and d.got and d.want and d.got < d.want
                    and d.at and t - d.at >= GI.RETRY)
            local waiting = d and d.failedAt and t - d.failedAt < GI.RETRY
            if due and not waiting then return m end
        end
    end
    return nil
end

function GI.Step()
    if pending then
        if now() - pending.at >= GI.TIMEOUT then
            local d = data[pending.key] or {}
            data[pending.key] = d
            d.failedAt = now()
            finish()
        end
        return
    end
    if not GI.Enabled() or not (IsInGroup and IsInGroup()) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if inspectOpen() or not NotifyInspect then return end
    local m = GI.Next()
    if not m then return end
    local ok = (not CanInspect or CanInspect(m.unit)) and (not UnitIsConnected or UnitIsConnected(m.unit))
    if not ok then
        local d = data[m.key] or {}
        data[m.key] = d
        d.failedAt = now()
        return
    end
    pending = { key = m.key, unit = m.unit, at = now(), tries = 0 }
    if not pcall(NotifyInspect, m.unit) then
        local d = data[m.key] or {}
        data[m.key] = d
        d.failedAt = now()
        pending = nil
    end
end

-- members that left the group lose their entry
local function prune()
    local keep = {}
    for _, m in ipairs(GI.Members()) do keep[m.key] = true end
    for k in pairs(data) do if not keep[k] then data[k] = nil end end
    if pending and not keep[pending.key] then pending = nil end
end

----------------------------------------------------------------------
-- Icon
----------------------------------------------------------------------
local function shownFrame(name)
    local f = _G[name]
    if f and f.IsShown and f:IsShown() then return f end
    return nil
end

-- the frame the icon stands left of: raid frames in a raid, else the party frames, else nil
function GI.Anchor()
    if IsInRaid and IsInRaid() then
        local f = shownFrame("CompactRaidFrameContainer")
        if f then return f end
    end
    return shownFrame("CompactPartyFrame") or shownFrame("PartyMemberFrame1") or shownFrame("PartyFrame")
end

local function place()
    if not frame or (InCombatLockdown and InCombatLockdown()) then return end
    local a = GI.Anchor()
    if placedOn == (a or UIParent) then return end
    frame:ClearAllPoints()
    if a then
        frame:SetPoint("TOPRIGHT", a, "TOPLEFT", -6, 0)
    else
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 150, -180)
    end
    placedOn = a or UIParent
end

local function tooltip(self)
    local s = GI.Summary()
    local pts = points()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(pts and "Group gear points (% of the spec's pre-raid BiS)" or "Group item level")
    for _, r in ipairs(s.rows) do
        local c = r.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
        local cr, cg, cb = 1, 1, 1
        if c then cr, cg, cb = c.r, c.g, c.b end
        local name = r.me and (r.name .. " (you)") or r.name
        if pts and r.spec then
            name = name .. " - " .. OMQ.GearPoints.SpecName(r.spec) .. (r.guessed and " ?" or "")
        end
        if r.value then
            GameTooltip:AddDoubleLine(name, GI.Value(r.value), cr, cg, cb, 1, 1, 1)
        else
            GameTooltip:AddDoubleLine(name, "not read yet", cr, cg, cb, 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddLine(" ")
    if s.avg then GameTooltip:AddDoubleLine("Group average (without you)", GI.Value(s.avg), 1, 0.82, 0, 1, 1, 1) end
    if s.diff then
        local r, g, b = GI.Color(s.diff)
        GameTooltip:AddDoubleLine("Difference to you", pts and GI.Text(s.diff) or string.format("%+.1f", s.diff), 1, 0.82, 0, r, g, b)
    end
    if pts then
        GameTooltip:AddLine("100% = as good as the pre-raid BiS of the spec, scaled to the level. ? = spec guessed",
            0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(pts and "Left click: show item level" or "Left click: show gear points", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Right click: hide for this group", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Shift + left click: rolls of this dungeon or the last place", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function build()
    if frame then return frame end
    frame = CreateFrame("Button", "OneMoreQuestGroupILvl", UIParent)
    frame:SetSize(GI.SIZE, GI.SIZE)
    frame:SetFrameStrata("MEDIUM")
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0, 0, 0, 0.8)
    bg:SetSize(GI.SIZE - 6, GI.SIZE - 6)
    bg:SetPoint("CENTER")
    local border = frame:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(GI.SIZE * 1.7, GI.SIZE * 1.7)
    border:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    frame.text = text
    frame:SetScript("OnClick", function(self, button)
        if button == "RightButton" then GameTooltip:Hide(); GI.Hide(); return end
        -- decision 930: Shift + left click opens/closes the rolls of this dungeon/raid
        if IsShiftKeyDown and IsShiftKeyDown() then
            if OMQ.LootRolls and OMQ.LootRolls.ToggleHistory then OMQ.LootRolls.ToggleHistory() end
            return
        end
        if OMQ.GearPoints then
            OMQ.GearPoints.Toggle()
            if GameTooltip.IsOwned and GameTooltip:IsOwned(self) then tooltip(self) end
        end
    end)
    frame:SetScript("OnEnter", tooltip)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:Hide()
    return frame
end

function GI.Shown() return frame ~= nil and frame:IsShown() and true or false end
function GI.Frame() return frame end

function GI.Render()
    local want = GI.Enabled() and IsInGroup and IsInGroup() and #GI.Members() > 0 and not GI.Hidden()
    if not want then
        if frame then frame:Hide() end
        return
    end
    build()
    place()
    local s = GI.Summary()
    frame.text:SetText(GI.Text(s.diff))
    frame.text:SetTextColor(GI.Color(s.diff))
    frame:Show()
end

function GI._Data() return data end
function GI._Pending() return pending end
function GI._Reset() data, pending, placedOn = {}, nil, nil end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
ev = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "INSPECT_READY", "UNIT_INVENTORY_CHANGED",
                     "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "PARTY_LEADER_CHANGED",
                     "GET_ITEM_INFO_RECEIVED", "PLAYER_LEVEL_UP" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local itemWait = false
ev:SetScript("OnEvent", function(_, event, a1)
    if event == "GET_ITEM_INFO_RECEIVED" then
        -- points need the stats of every item (the BiS reference too): render once after a burst of item answers
        if itemWait or not points() or not GI.Shown() then return end
        itemWait = true
        C_Timer.After(0.5, function() itemWait = false; GI.Render() end)
        return
    end
    if event == "INSPECT_READY" then
        if pending and (a1 == pending.key or not str(a1)) then readPending() end
        return
    end
    if event == "GROUP_LEFT" then
        if OMQ.db then OMQ.db.groupILvlHide = nil end
        data, pending, placedOn = {}, nil, nil
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if str(a1) and a1 ~= "player" then
            local k = keyOf(a1)
            if k and data[k] then data[k].stale = true; data[k].failedAt = nil end
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        prune()
        placedOn = nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        placedOn = nil
    end
    GI.Render()
end)

OMQ:On("GEAR_UPDATED", function() GI.Render() end)
OMQ:On("READY", function()
    C_Timer.NewTicker(GI.GAP, function()
        local ok, err = pcall(GI.Step)
        if not ok then OMQ:Error("group item level", err) end
    end)
    GI.Render()
end)

OMQ:RegisterCommand("ilvl", function(arg)
    arg = arg or ""
    if arg == "show" then
        GI.Unhide()
        OMQ:Print("Group item level: shown again")
        return
    end
    if (arg == "points" or arg == "level") and OMQ.GearPoints then
        OMQ.GearPoints.SetMode(arg == "points" and "points" or "ilvl")
        OMQ:Print(arg == "points" and "Gear compare: gear points (% of the spec's pre-raid BiS)" or "Gear compare: item level")
        return
    end
    local s = GI.Summary()
    OMQ:Print(string.format("%s: you %s, group %s, difference %s",
        points() and "Group gear points" or "Group item level", GI.Value(s.mine) or "?", GI.Value(s.avg) or "?", GI.Text(s.diff)))
    for _, r in ipairs(s.rows) do
        local spec = (points() and r.spec) and (" (" .. OMQ.GearPoints.SpecName(r.spec) .. (r.guessed and "?" or "") .. ")") or ""
        local d = r.how == "inspect" and r.key and data[r.key] or nil
        local read = (d and d.want) and string.format(" (links %d/%d)", d.got or 0, d.want) or ""
        OMQ:Print("  " .. tostring(r.name) .. spec .. ": " .. (GI.Value(r.value) or "not read yet") .. read)
    end
end, "group item level (show = bring the icon back, points / level = what is compared)")
