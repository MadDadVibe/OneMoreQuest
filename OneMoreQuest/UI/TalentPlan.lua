-- One More Quest: Talent Plan (decision 894, MadDadVibe)
-- Plan the talent points ahead: a window (check bar) shows the three talent trees of the class on the left and the
-- plan on the right - one row per point, level 10 first. The plan starts with the recommended levelling build of a
-- spec (Data/TalentBuilds.lua, one per spec, no sharing). A click on a talent adds its next point to the end of the
-- plan, a right click on a row takes it out, dragging a row moves it.
-- The plan is off until it is activated in the window (fix 901). Then the talent card (Alerts/Rules.lua) names the next
-- point of the plan. With EXACTLY ONE free point a left click on the
-- card learns it (C_Traits.PurchaseRank + CommitConfig). With several free points (a respec) nothing is learned
-- automatically and there is no "learn all" (MadDadVibe 2026-12-12).
-- WoW Forever shows the talents in the modern trait tree (one tree per class, the three classic trees side by side).
-- The plan uses classic places "tree.row.col"; the game nodes are matched to them by their position (locale-free):
-- the three trees by their group (or by the gaps in x), rows and columns by the position steps inside a tree.
-- Nothing here opens the game's talent window (fix 827).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local TP = {}
OMQ.TalentPlan = TP

TP.FIRST_LEVEL = 10
TP.MAX_POINTS = 51
TP.PER_ROW = 5               -- classic: 5 points in a tree open its next row
TP.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local GOLD = { 0.89, 0.71, 0.29 }
local function secret(v) return issecretvalue and issecretvalue(v) end
local function combat() return InCombatLockdown and InCombatLockdown() end

----------------------------------------------------------------------
-- Data
----------------------------------------------------------------------
function TP.Class()
    local _, c = UnitClass("player")
    return c
end
function TP.Trees(cls) return OMQ.TalentTrees and OMQ.TalentTrees[cls or TP.Class()] end
function TP.Builds(cls) return OMQ.TalentBuilds and OMQ.TalentBuilds[cls or TP.Class()] end
function TP.Split(seq)
    local o = {}
    for k in tostring(seq or ""):gmatch("%S+") do o[#o + 1] = k end
    return o
end
-- tree, row, col, max rank, English name of a plan key "t.r.c"
function TP.Cell(key, cls)
    local t, r, c = tostring(key):match("^(%d)%.(%d)%.(%d)$")
    t = tonumber(t)
    local trees = TP.Trees(cls)
    local tree = trees and t and trees[t]
    local cell = tree and tree.cells[r .. "." .. c]
    if not cell then return nil end
    return t, tonumber(r), tonumber(c), cell[1], cell[2]
end

----------------------------------------------------------------------
-- Matching the game nodes to the classic places
----------------------------------------------------------------------
-- distinct values, sorted
local function distinct(list, f)
    local seen, o = {}, {}
    for _, n in ipairs(list) do
        local v = f(n)
        if v ~= nil and not seen[v] then seen[v] = true; o[#o + 1] = v end
    end
    table.sort(o)
    return o
end
-- the smallest step between distinct sorted values (positions of neighbouring rows / columns)
local function step(vals)
    local s
    for i = 2, #vals do
        local d = vals[i] - vals[i - 1]
        if d > 0.5 and (not s or d < s) then s = d end
    end
    return s
end
-- splits nodes into three trees: by a group field with exactly three values, else by the two biggest x gaps
function TP.Bands(nodes, trees)
    for _, field in ipairs({ "group", "sub" }) do
        local vals = distinct(nodes, function(n) return n[field] end)
        local all = true
        for _, n in ipairs(nodes) do if n[field] == nil then all = false end end
        if all and #vals == 3 then
            local bands = { {}, {}, {} }
            local minx = {}
            for _, v in ipairs(vals) do minx[v] = math.huge end
            for _, n in ipairs(nodes) do if n.x < minx[n[field]] then minx[n[field]] = n.x end end
            table.sort(vals, function(a, b) return minx[a] < minx[b] end)
            local idx = {}
            for i, v in ipairs(vals) do idx[v] = i end
            for _, n in ipairs(nodes) do table.insert(bands[idx[n[field]]], n) end
            return bands, field
        end
    end
    local xs = distinct(nodes, function(n) return n.x end)
    if #xs < 3 then return nil, "too few columns" end
    local how = "x gaps"
    local gaps = {}
    for i = 2, #xs do gaps[#gaps + 1] = { d = xs[i] - xs[i - 1], at = xs[i] } end
    table.sort(gaps, function(a, b) if a.d ~= b.d then return a.d > b.d end return a.at < b.at end)
    local c1, c2 = gaps[1].at, gaps[2].at
    if c1 > c2 then c1, c2 = c2, c1 end
    -- no clear gaps between the trees (all columns evenly spaced): count the used columns of each classic tree
    local colStep = step(xs) or 0
    if gaps[2].d <= colStep * 1.2 and trees then
        local used = {}
        for t = 1, 3 do
            local cols = {}
            for rc in pairs(trees[t] and trees[t].cells or {}) do cols[rc:sub(3, 3)] = true end
            local k = 0
            for _ in pairs(cols) do k = k + 1 end
            used[t] = k
        end
        if used[1] + used[2] + used[3] == #xs then
            c1, c2 = xs[used[1] + 1], xs[used[1] + used[2] + 1]
            how = "column count"
        end
    end
    local bands = { {}, {}, {} }
    for _, n in ipairs(nodes) do
        local b = (n.x < c1) and 1 or (n.x < c2 and 2 or 3)
        table.insert(bands[b], n)
    end
    return bands, how
end
-- nodes = { { id, x, y, max, group?, sub? } }; returns map["t.r.c"] = node and a report
function TP.MapNodes(nodes, cls)
    local map, rep = {}, { nodes = #nodes, matched = 0, unknown = {}, rankDiff = {} }
    local trees = TP.Trees(cls)
    if not trees or #nodes == 0 then rep.why = "no data"; return map, rep end
    local bands, how = TP.Bands(nodes, trees)
    rep.how = how
    if not bands then rep.why = how; return map, rep end
    for t = 1, 3 do
        local band, tree = bands[t], trees[t]
        if band and #band > 0 and tree then
            local xs = distinct(band, function(n) return n.x end)
            local ys = distinct(band, function(n) return n.y end)
            local sx, sy = step(xs) or 1, step(ys) or 1
            local function colOf(n) return math.floor((n.x - xs[1]) / sx + 0.5) + 1 end
            local function rowOf(n) return math.floor((n.y - ys[1]) / sy + 0.5) + 1 end
            -- the first used column / row may not be column / row 1: try the offsets, keep the best fit
            local best, bo
            for ro = 0, 3 do
                for co = 0, 3 do
                    local hit = 0
                    for _, n in ipairs(band) do
                        if tree.cells[(rowOf(n) + ro) .. "." .. (colOf(n) + co)] then hit = hit + 1 end
                    end
                    if not best or hit > best then best, bo = hit, { ro, co } end
                end
            end
            for _, n in ipairs(band) do
                local rc = (rowOf(n) + bo[1]) .. "." .. (colOf(n) + bo[2])
                local cell = tree.cells[rc]
                if cell then
                    local key = t .. "." .. rc
                    map[key] = n
                    n.key = key
                    rep.matched = rep.matched + 1
                    if n.max and n.max ~= cell[1] then rep.rankDiff[#rep.rankDiff + 1] = key end
                else
                    rep.unknown[#rep.unknown + 1] = t .. "." .. rc
                end
            end
        end
    end
    return map, rep
end

----------------------------------------------------------------------
-- The game's talent tree
----------------------------------------------------------------------
local cache, cacheAt = nil, -1
function TP.Invalidate() cache = nil end

local function call(f, ...)
    if not f then return nil end
    local ok, a, b, c = pcall(f, ...)
    if ok then return a, b, c end
    return nil
end
local function spellInfo(spellID)
    local name, icon
    if C_Spell and C_Spell.GetSpellName then name = call(C_Spell.GetSpellName, spellID) end
    if not name and GetSpellInfo then name = call(GetSpellInfo, spellID) end
    if C_Spell and C_Spell.GetSpellTexture then icon = call(C_Spell.GetSpellTexture, spellID) end
    if not icon and GetSpellTexture then icon = call(GetSpellTexture, spellID) end
    return name, icon
end

-- free talent points: the trait currency of the tree (exact), else the alert rules' answer
function TP.FreePoints(configID, treeID)
    local T = C_Traits
    if T and T.GetTreeCurrencyInfo and configID and treeID then
        local list = call(T.GetTreeCurrencyInfo, configID, treeID, false)
        if type(list) == "table" and #list > 0 then
            local sum = 0
            for _, c in ipairs(list) do
                local q = c.quantity
                if type(q) ~= "number" or secret(q) then sum = nil; break end
                sum = sum + q
            end
            if sum then return sum, true end
        end
    end
    local M = OMQ.Alerts
    if M and M.UnspentTalents then
        local n, exact = M.UnspentTalents()
        if type(n) == "number" then return n, exact ~= false end
    end
    return nil, false
end

-- reads the tree: { configID, treeID, nodes = { [key] = node }, ranks = { [key] = rank }, free, exact, report }
function TP.ReadGame(force)
    local now = GetTime and GetTime() or 0
    if cache and not force and now - cacheAt < 2 then return cache end
    local CT, T = C_ClassTalents, C_Traits
    if not (CT and CT.GetActiveConfigID and T and T.GetConfigInfo and T.GetTreeNodes and T.GetNodeInfo) then
        return nil, "no trait talents in this client"
    end
    local configID = call(CT.GetActiveConfigID)
    if not configID then return nil, "no active talent config" end
    local cfg = call(T.GetConfigInfo, configID)
    local treeID = cfg and cfg.treeIDs and cfg.treeIDs[1]
    if not treeID then return nil, "no talent tree" end
    local ids = call(T.GetTreeNodes, treeID)
    if type(ids) ~= "table" then return nil, "no tree nodes" end
    local nodes = {}
    for _, nodeID in ipairs(ids) do
        local info = call(T.GetNodeInfo, configID, nodeID)
        if type(info) == "table" and info.isVisible ~= false and (info.maxRanks or 0) > 0 and type(info.posX) == "number" then
            local entryID = (info.activeEntry and info.activeEntry.entryID) or (info.entryIDs and info.entryIDs[1])
            local n = {
                id = nodeID, x = info.posX, y = info.posY or 0, max = info.maxRanks,
                rank = info.currentRank or info.activeRank or info.ranksPurchased or 0,
                canBuy = info.canPurchaseRank and true or false,
                group = info.groupIDs and info.groupIDs[1] or nil,
                sub = info.subTreeID, entryID = entryID,
                choice = (info.entryIDs and #info.entryIDs > 1) and true or false,
            }
            if entryID and T.GetEntryInfo and T.GetDefinitionInfo then
                local e = call(T.GetEntryInfo, configID, entryID)
                local d = e and e.definitionID and call(T.GetDefinitionInfo, e.definitionID)
                if d then
                    n.spellID = d.spellID
                    if d.spellID then n.name, n.icon = spellInfo(d.spellID) end
                    n.name = d.overrideName or n.name
                    n.icon = d.overrideIcon or n.icon
                end
            end
            nodes[#nodes + 1] = n
        end
    end
    local map, rep = TP.MapNodes(nodes, TP.Class())
    local ranks = {}
    for key, n in pairs(map) do ranks[key] = n.rank end
    local free, exact = TP.FreePoints(configID, treeID)
    cache = { configID = configID, treeID = treeID, nodes = map, ranks = ranks, free = free, exact = exact, report = rep, all = nodes }
    cacheAt = now
    return cache
end

----------------------------------------------------------------------
-- The plan (per character and talent group)
----------------------------------------------------------------------
-- the active talent group (dual spec): each group has its own plan (fix/decision 903)
function TP.Group()
    local function num(v) return (type(v) == "number" and not secret(v)) and v or nil end
    local g = num(GetActiveTalentGroup and call(GetActiveTalentGroup))
    if not g and C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        g = num(call(C_SpecializationInfo.GetActiveSpecGroup))
    end
    return g or 1
end
local function group() return TP.Group() end
local function store()
    local db = OMQ.db
    if not db then return nil end
    db.talentPlan = db.talentPlan or {}
    local guid = UnitGUID and UnitGUID("player") or "?"
    db.talentPlan[guid] = db.talentPlan[guid] or {}
    return db.talentPlan[guid]
end
-- the spec whose tree holds most of my learned points (the first one when nothing is learned)
function TP.GuessBuild(ranks)
    local per = { 0, 0, 0 }
    for key, r in pairs(ranks or {}) do
        local t = tonumber(tostring(key):sub(1, 1))
        if t and per[t] then per[t] = per[t] + (r or 0) end
    end
    local builds = TP.Builds() or {}
    local best, bi = -1, 1
    for i, b in ipairs(builds) do
        if per[b.tree] and per[b.tree] > best then best, bi = per[b.tree], i end
    end
    return bi
end
function TP.Plan()
    local s = store()
    if not s then return nil end
    local g = group()
    if not s[g] then
        local snap = TP.ReadGame()
        local bi = TP.GuessBuild(snap and snap.ranks)
        local b = (TP.Builds() or {})[bi]
        s[g] = { build = bi, seq = b and TP.Split(b.seq) or {} }
    end
    return s[g]
end
function TP.UseBuild(i)
    local b = (TP.Builds() or {})[i]
    local p = TP.Plan()
    if not (b and p) then return false end
    p.build, p.seq = i, TP.Split(b.seq)
    TP.Changed()
    return true
end
-- own builds (decision 903): saved per class for all characters, OMQDB.talentBuilds[CLASS] = { { name, seq } }
local function own()
    local db = OMQ.db
    if not db then return {} end
    db.talentBuilds = db.talentBuilds or {}
    local c = TP.Class() or "?"
    db.talentBuilds[c] = db.talentBuilds[c] or {}
    return db.talentBuilds[c]
end
TP.Own = own
-- the dropdown: the levelling builds (fixed) first, then the own builds
function TP.AllBuilds()
    local out = {}
    for i, b in ipairs(TP.Builds() or {}) do
        out[#out + 1] = { id = i, name = b.name, label = b.name .. " (levelling)", preset = true }
    end
    for _, b in ipairs(own()) do
        out[#out + 1] = { id = "o:" .. b.name, name = b.name, label = b.name, preset = false }
    end
    return out
end
function TP.LoadOwn(name)
    local p = TP.Plan()
    if not p then return false end
    for _, b in ipairs(own()) do
        if b.name == name then
            p.build, p.seq = "o:" .. name, TP.Split(b.seq)
            TP.Changed()
            return true
        end
    end
    return false
end
function TP.Load(entry)
    if not entry then return false end
    if entry.preset then return TP.UseBuild(entry.id) end
    return TP.LoadOwn(entry.name)
end
-- the name of the build the plan came from (nil after an edit)
function TP.BuildName()
    local p = TP.Plan()
    if not p or p.build == nil then return nil end
    if type(p.build) == "number" then local b = (TP.Builds() or {})[p.build]; return b and b.name end
    return tostring(p.build):match("^o:(.*)$")
end
-- saves the plan under a name: a new own build or an own build overwritten; the levelling builds stay as they are
function TP.SaveAs(name)
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return false, "a name is needed" end
    for _, b in ipairs(TP.Builds() or {}) do
        if b.name:lower() == name:lower() then return false, "the levelling builds cannot be overwritten" end
    end
    local p = TP.Plan()
    if not p or #p.seq == 0 then return false, "the plan is empty" end
    local list = own()
    local seq = table.concat(p.seq, " ")
    local found
    for _, b in ipairs(list) do if b.name == name then b.seq = seq; found = true end end
    if not found then list[#list + 1] = { name = name, seq = seq } end
    p.build = "o:" .. name
    TP.Changed()
    return true, found and "overwritten" or "saved"
end
function TP.DeleteOwn(name)
    local list = own()
    for i, b in ipairs(list) do
        if b.name == name then
            table.remove(list, i)
            local p = TP.Plan()
            if p and p.build == "o:" .. name then p.build = nil end
            TP.Changed()
            return true
        end
    end
    return false
end

function TP.Count(seq, key, upto)
    local n = 0
    for i, k in ipairs(seq) do
        if upto and i > upto then break end
        if k == key then n = n + 1 end
    end
    return n
end
function TP.Add(key)
    local p = TP.Plan()
    local _, _, _, max = TP.Cell(key)
    if not (p and max) then return false, "unknown talent" end
    if #p.seq >= TP.MAX_POINTS then return false, "the plan is full (" .. TP.MAX_POINTS .. " points)" end
    if TP.Count(p.seq, key) >= max then return false, "already at its highest rank" end
    p.seq[#p.seq + 1] = key
    p.build = nil
    TP.Changed()
    return true
end
function TP.Remove(i)
    local p = TP.Plan()
    if not (p and p.seq[i]) then return false end
    table.remove(p.seq, i)
    p.build = nil
    TP.Changed()
    return true
end
function TP.Move(from, to)
    local p = TP.Plan()
    if not (p and p.seq[from]) or from == to then return false end
    to = math.max(1, math.min(to, #p.seq))
    local k = table.remove(p.seq, from)
    table.insert(p.seq, to, k)
    p.build = nil
    TP.Changed()
    return true
end
function TP.Clear()
    local p = TP.Plan()
    if not p then return false end
    p.seq, p.build = {}, nil
    TP.Changed()
    return true
end
-- the next point of the plan: the first row whose rank is not learned yet (points learned off the plan do not matter)
function TP.Next(seq, ranks)
    local seen = {}
    for i, k in ipairs(seq or {}) do
        seen[k] = (seen[k] or 0) + 1
        if seen[k] > ((ranks and ranks[k]) or 0) then return i, k, seen[k] end
    end
    return nil
end
-- can row i be learned in this order? its row needs 5 points per row above in the same tree before it
function TP.TierOK(seq, i)
    local t, r = TP.Cell(seq[i])
    if not t then return false, 0 end
    local before = 0
    for j = 1, i - 1 do
        local tj = TP.Cell(seq[j])
        if tj == t then before = before + 1 end
    end
    local need = (r - 1) * TP.PER_ROW
    return before >= need, need
end
-- name and icon of a plan key: the game's (client language) when matched, else the English name
function TP.Label(key, snap)
    local n = snap and snap.nodes and snap.nodes[key]
    local _, _, _, max, en = TP.Cell(key)
    return (n and n.name) or en or tostring(key), (n and n.icon) or TP.QUESTION, max
end

----------------------------------------------------------------------
-- Learning (the talent card)
----------------------------------------------------------------------
function TP.Enabled()
    local o = OMQ.db and OMQ.db.options
    return not o or o.talentPlan ~= false
end
-- the plan only works on the card once it was activated in the window (fix 901, MadDadVibe: default off)
function TP.Active()
    local p = TP.Plan()
    return (p and p.active) and true or false
end
function TP.SetActive(on)
    local p = TP.Plan()
    if not p then return false end
    p.active = on and true or nil
    TP.Changed()
    return true
end
-- a point was learned a moment ago: the talent card stays away while the game updates (fix 901)
TP.QUIET = 3
function TP.Recent()
    return TP.learnedAt ~= nil and (GetTime and GetTime() or 0) - TP.learnedAt < TP.QUIET
end
-- what the card shows: { text, tip, icon, learn = true when a click learns } or nil
function TP.CardInfo()
    if not TP.Enabled() or not TP.Trees() or not TP.Active() then return nil end
    local snap = TP.ReadGame()
    if not snap then return nil end
    local p = TP.Plan()
    local i, key, rank = TP.Next(p and p.seq, snap.ranks)
    if not key then return nil end
    local name, icon, max = TP.Label(key, snap)
    local node = snap.nodes[key]
    local text = "Next point: " .. name .. " (" .. rank .. "/" .. (max or "?") .. ")"
    local one = snap.free == 1 and snap.exact
    if one and node and node.canBuy and not combat() then
        return { text = text, icon = icon, learn = true, tip = { text, "Left click: learn it (Talent Plan, check bar)" } }
    end
    local why
    if (snap.free or 0) > 1 then
        why = snap.free .. " points free: the plan only learns single points - set them in the talent window"
    elseif not node then
        why = "not found in the game's tree (/omq talents probe)"
    else
        why = "not possible yet in the game - left click opens the talent window"
    end
    return { text = text, icon = icon, learn = false, tip = { text, why } }
end
-- learns the next planned point; only with exactly one free point (never after a respec)
function TP.LearnNext()
    if combat() then return false, "not in a fight" end
    -- one point at a time: a second click while the game still counts the first one would buy again (fix 907)
    if TP.Recent() then return false, "a point was just learned" end
    if not TP.Active() then return false, "the plan is not activated (Talent Plan window)" end
    local snap, why = TP.ReadGame(true)
    if not snap then return false, why end
    if not (snap.exact and snap.free == 1) then
        return false, "only with exactly one free point (now " .. tostring(snap.free) .. ")"
    end
    local p = TP.Plan()
    local _, key, rank = TP.Next(p and p.seq, snap.ranks)
    if not key then return false, "the plan is done" end
    local node = snap.nodes[key]
    if not node then return false, "the talent is not in the game's tree" end
    if not node.canBuy then return false, "the game does not allow it yet" end
    local T = C_Traits
    local ok
    if node.choice and node.entryID and T.SetSelection then
        ok = call(T.SetSelection, snap.configID, node.id, node.entryID)
    else
        ok = call(T.PurchaseRank, snap.configID, node.id)
    end
    if not ok then return false, "the game refused it" end
    -- commit only what is staged (fix 901)
    local staged = true
    if T.ConfigHasStagedChanges then staged = call(T.ConfigHasStagedChanges, snap.configID) and true or false end
    -- C_ClassTalents.CommitConfig takes a SAVED loadout, not the active config: the game's own talent window on Forever
    -- (no loadouts) commits with none. Passing the active config ID learned the point but then made the game say
    -- "Talent kann nicht erlernt werden" / "Talent cannot be learned" (ERR_TALENT_FAILED_UNKNOWN) (fix 907)
    local how = "none"
    if staged then
        if C_ClassTalents and C_ClassTalents.CommitConfig then
            call(C_ClassTalents.CommitConfig); how = "ClassTalents()"
        elseif T.CommitConfig then
            call(T.CommitConfig, snap.configID); how = "Traits(config)"
        end
    end
    TP.Invalidate()
    TP.learnedAt = GetTime and GetTime() or 0
    TP.lastLearn = { at = TP.learnedAt, key = key, staged = staged, commit = how, errors = {} }
    if C_Timer and C_Timer.After then
        C_Timer.After(TP.QUIET + 0.2, function() local M = OMQ.Alerts; if M and M.Evaluate then pcall(M.Evaluate, M) end end)
    end
    local name, _, max = TP.Label(key, snap)
    OMQ:Print("Talent Plan: learned " .. name .. " (" .. rank .. "/" .. tostring(max) .. ")")
    TP.Changed()
    return true
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local win, cells, rows, nextText, hintText = nil, {}, {}, nil, nil
local CELL, CGAP, ROWS_SHOWN, ROW_H = 32, 6, 17, 18
local PANEL_W = 4 * (CELL + CGAP) + 10
local LIST_X = 16 + 3 * (PANEL_W + 10) + 6
local LIST_W = 268
local W, H = LIST_X + LIST_W + 16, 470
local offset, dragFrom = 0, nil
TP._view = {}

local function tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a)
    return t
end

local function cellTip(self)
    if not GameTooltip then return end
    local snap = TP.ReadGame()
    local p = TP.Plan()
    local name, _, max = TP.Label(self.key, snap)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local n = snap and snap.nodes[self.key]
    if n and n.spellID and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(n.spellID) else GameTooltip:SetText(name) end
    GameTooltip:AddLine("In the plan: " .. TP.Count(p and p.seq or {}, self.key) .. "/" .. tostring(max) ..
        ", learned: " .. ((snap and snap.ranks[self.key]) or 0), 1, 0.82, 0)
    GameTooltip:AddLine("Left click: add its next point to the end of the plan", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end
local function rowTip(self)
    if not (GameTooltip and self.index) then return end
    local p = TP.Plan()
    local key = p and p.seq[self.index]
    if not key then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText((TP.Label(key, TP.ReadGame())))   -- only the name (fix 900: Label returns name, icon, max)
    local ok, need = TP.TierOK(p.seq, self.index)
    if not ok then GameTooltip:AddLine("Needs " .. need .. " points in this tree before it", 1, 0.3, 0.3) end
    GameTooltip:AddLine("Right click: take it out. Drag: move it.", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end
local function rowUnderMouse()
    for _, r in ipairs(rows) do
        if r:IsShown() and r.IsMouseOver and r:IsMouseOver() then return r end
    end
end

local function build()
    if win then return end
    win = CreateFrame("Frame", "OneMoreQuestTalentPlan", UIParent)
    win:SetSize(W, H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local border = win:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -2, 2); border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local bg = win:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.086, 0.114, 0.97)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Talent Plan")
    win.title = title
    hintText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintText:SetPoint("TOPLEFT", 14, -34)
    hintText:SetWidth(W - 28)
    hintText:SetJustifyH("LEFT")
    hintText:SetText("Click a talent: its next point goes to the end of the plan. Right click on a row: take it out. Drag a row: move it. At a new level the talent card learns the next point with one click.")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() TP.Close() end)
    -- the three trees
    local trees = TP.Trees() or {}
    for t = 1, 3 do
        local px = 16 + (t - 1) * (PANEL_W + 10)
        local head = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        head:SetPoint("TOPLEFT", px, -76)
        head:SetWidth(PANEL_W)
        head:SetJustifyH("LEFT")
        win["head" .. t] = head
        local panel = tex(win, "BORDER", 0.12, 0.13, 0.17, 1)
        panel:SetPoint("TOPLEFT", px - 4, -92)
        panel:SetSize(PANEL_W, 7 * (CELL + CGAP) + 6)
        local tree = trees[t]
        for rc in pairs(tree and tree.cells or {}) do
            local r, c = rc:match("^(%d)%.(%d)$")
            r, c = tonumber(r), tonumber(c)
            local b = CreateFrame("Button", nil, win)
            b:SetSize(CELL, CELL)
            b:SetPoint("TOPLEFT", px + (c - 1) * (CELL + CGAP), -96 - (r - 1) * (CELL + CGAP))
            b.key = t .. "." .. rc
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetAllPoints()
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.frame = tex(b, "BACKGROUND", 0.35, 0.36, 0.4, 1)
            b.frame:SetPoint("TOPLEFT", -2, 2); b.frame:SetPoint("BOTTOMRIGHT", 2, -2)
            b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            b.count:SetPoint("BOTTOMRIGHT", 3, -3)
            b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            b:RegisterForClicks("LeftButtonUp")
            b:SetScript("OnClick", function(self)
                local ok, why = TP.Add(self.key)
                if not ok and why then OMQ:Print("Talent Plan: " .. why) end
            end)
            b:SetScript("OnEnter", cellTip)
            b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            cells[b.key] = b
        end
    end
    -- the plan list
    local lhead = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lhead:SetPoint("TOPLEFT", LIST_X, -76)
    lhead:SetText("Plan")
    win.listHead = lhead
    local lbg = tex(win, "BORDER", 0.12, 0.13, 0.17, 1)
    lbg:SetPoint("TOPLEFT", LIST_X - 4, -92)
    lbg:SetSize(LIST_W, ROWS_SHOWN * ROW_H + 8)
    for i = 1, ROWS_SHOWN do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(LIST_W - 8, ROW_H)
        r:SetPoint("TOPLEFT", LIST_X, -96 - (i - 1) * ROW_H)
        r.lvl = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.lvl:SetPoint("LEFT", 0, 0)
        r.lvl:SetWidth(44)
        r.lvl:SetJustifyH("LEFT")
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ROW_H - 2, ROW_H - 2)
        r.icon:SetPoint("LEFT", 44, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 44 + ROW_H + 2, 0)
        r.name:SetWidth(LIST_W - 8 - 44 - ROW_H - 4)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.hl = tex(r, "BACKGROUND", GOLD[1], GOLD[2], GOLD[3], 0.18)
        r.hl:SetAllPoints()
        r:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        r:RegisterForClicks("RightButtonUp")
        r:SetScript("OnClick", function(self, button)
            if button == "RightButton" and self.index then TP.Remove(self.index) end
        end)
        r:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then dragFrom = self.index end end)
        r:SetScript("OnMouseUp", function(self, button)
            if button ~= "LeftButton" or not dragFrom then return end
            local target = rowUnderMouse()
            local from = dragFrom
            dragFrom = nil
            if target and target.index and target.index ~= from then TP.Move(from, target.index) end
        end)
        r:SetScript("OnEnter", rowTip)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        rows[i] = r
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, d) TP.Scroll(-d * 3) end)
    -- the build dropdown (levelling builds + own builds), save and delete (decision 903)
    local dd = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    dd:SetSize(200, 22)
    dd:SetPoint("BOTTOMLEFT", 16, 14)
    dd:SetScript("OnClick", function() TP.ToggleMenu() end)
    win.dropdown = dd
    local menu = CreateFrame("Frame", nil, win)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetWidth(200)
    menu:SetPoint("BOTTOMLEFT", dd, "TOPLEFT", 0, 2)
    local mbg = menu:CreateTexture(nil, "BACKGROUND")
    mbg:SetAllPoints()
    mbg:SetColorTexture(0.05, 0.055, 0.07, 0.98)
    menu.items = {}
    menu:Hide()
    win.menu = menu
    local save = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    save:SetSize(70, 22)
    save:SetPoint("LEFT", dd, "RIGHT", 6, 0)
    save:SetText("Save")
    save:SetScript("OnClick", function() TP.AskName() end)
    win.save = save
    local del = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    del:SetSize(70, 22)
    del:SetPoint("LEFT", save, "RIGHT", 6, 0)
    del:SetText("Delete")
    del:SetScript("OnClick", function()
        local p = TP.Plan()
        local name = p and type(p.build) == "string" and p.build:match("^o:(.*)$")
        if name then TP.DeleteOwn(name) else OMQ:Print("Talent Plan: pick an own build first - the levelling builds stay") end
    end)
    win.delete = del
    -- the name box for Save
    local ask = CreateFrame("Frame", nil, win)
    ask:SetFrameStrata("FULLSCREEN_DIALOG")
    ask:SetSize(260, 92)
    ask:SetPoint("CENTER")
    local abg = ask:CreateTexture(nil, "BACKGROUND")
    abg:SetAllPoints()
    abg:SetColorTexture(0.05, 0.055, 0.07, 0.98)
    local aborder = ask:CreateTexture(nil, "BACKGROUND", nil, -1)
    aborder:SetPoint("TOPLEFT", -2, 2); aborder:SetPoint("BOTTOMRIGHT", 2, -2)
    aborder:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local at = ask:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    at:SetPoint("TOP", 0, -10)
    at:SetText("Build name (same name = overwrite)")
    local box = CreateFrame("EditBox", nil, ask, "InputBoxTemplate")
    box:SetSize(220, 20)
    box:SetPoint("TOP", 0, -32)
    box:SetAutoFocus(true)
    box:SetMaxLetters(40)
    local ok = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    ok:SetSize(90, 22); ok:SetPoint("BOTTOMLEFT", 26, 10); ok:SetText("Save")
    local cancel = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    cancel:SetSize(90, 22); cancel:SetPoint("BOTTOMRIGHT", -26, 10); cancel:SetText("Cancel")
    local function doSave()
        local done, why = TP.SaveAs(box:GetText())
        OMQ:Print("Talent Plan: " .. tostring(why))
        if done then ask:Hide() end
    end
    ok:SetScript("OnClick", doSave)
    box:SetScript("OnEnterPressed", doSave)
    box:SetScript("OnEscapePressed", function() ask:Hide() end)
    cancel:SetScript("OnClick", function() ask:Hide() end)
    ask.box = ask and box
    ask.ok = ok
    ask:Hide()
    win.ask = ask
    local clear = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    clear:SetSize(80, 22)
    clear:SetPoint("LEFT", del, "RIGHT", 6, 0)
    clear:SetText("Clear")
    clear:SetScript("OnClick", function() TP.Clear() end)
    win.clear = clear
    local act = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    act:SetSize(110, 22)
    act:SetPoint("LEFT", clear, "RIGHT", 6, 0)
    act:SetScript("OnClick", function() TP.SetActive(not TP.Active()) end)
    act:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(TP.Active() and "Plan active" or "Plan off")
        GameTooltip:AddLine("Active: at a new level the talent card names the next planned point and learns it with one click (one free point only). Off: the card stays as before.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    act:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    win.activate = act
    nextText = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nextText:SetPoint("BOTTOMLEFT", LIST_X, 44)
    nextText:SetWidth(LIST_W)
    nextText:SetJustifyH("LEFT")
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestTalentPlan") end
    win:Hide()
end

function TP.ToggleMenu()
    local menu = win and win.menu
    if not menu then return end
    if menu:IsShown() then menu:Hide(); return end
    local list = TP.AllBuilds()
    for i, e in ipairs(list) do
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetSize(196, 20)
            b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 6, 0)
            b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
            b:SetScript("OnClick", function(self) menu:Hide(); TP.Load(self.entry) end)
            menu.items[i] = b
        end
        b.entry = e
        b.text:SetText(e.label)
        if e.preset then b.text:SetTextColor(1, 0.82, 0) else b.text:SetTextColor(1, 1, 1) end
        b:Show()
    end
    for i = #list + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetHeight(#list * 20 + 4)
    menu:Show()
end
function TP.AskName()
    local ask = win and win.ask
    if not ask then return end
    local p = TP.Plan()
    local name = p and type(p.build) == "string" and p.build:match("^o:(.*)$") or ""
    ask.box:SetText(name)
    ask:Show()
end

function TP.Scroll(d)
    local p = TP.Plan()
    local n = p and #p.seq or 0
    offset = math.max(0, math.min(offset + d, math.max(0, n - ROWS_SHOWN)))
    TP.Render()
end

function TP.Render()
    if not (win and win:IsShown()) then return end
    local snap = TP.ReadGame()
    local p = TP.Plan() or { seq = {} }
    local ranks = snap and snap.ranks or {}
    local nextI = TP.Next(p.seq, ranks)
    local view = { cells = {}, rows = {} }
    -- the trees: points per tree in the plan
    local per = { 0, 0, 0 }
    for _, k in ipairs(p.seq) do local t = TP.Cell(k); if t then per[t] = per[t] + 1 end end
    local trees = TP.Trees() or {}
    for t = 1, 3 do
        if win["head" .. t] then win["head" .. t]:SetText((trees[t] and trees[t].name or "?") .. "  " .. per[t]) end
    end
    for key, b in pairs(cells) do
        local name, icon, max = TP.Label(key, snap)
        local planned, learned = TP.Count(p.seq, key), ranks[key] or 0
        b.icon:SetTexture(icon)
        if b.icon.SetDesaturated then b.icon:SetDesaturated(planned == 0 and learned == 0) end
        b.count:SetText(planned .. "/" .. tostring(max))
        if learned >= (max or 99) then b.count:SetTextColor(0.3, 1, 0.3)
        elseif planned > 0 then b.count:SetTextColor(1, 0.82, 0)
        else b.count:SetTextColor(0.6, 0.6, 0.6) end
        b.frame:SetColorTexture(planned > 0 and GOLD[1] or 0.35, planned > 0 and GOLD[2] or 0.36, planned > 0 and GOLD[3] or 0.4, 1)
        view.cells[key] = { planned = planned, learned = learned, name = name }
    end
    -- the plan rows
    offset = math.max(0, math.min(offset, math.max(0, #p.seq - ROWS_SHOWN)))
    local counts = {}
    for j = 1, offset do counts[p.seq[j]] = (counts[p.seq[j]] or 0) + 1 end
    for i, r in ipairs(rows) do
        local idx = offset + i
        local key = p.seq[idx]
        if key then
            counts[key] = (counts[key] or 0) + 1
            local name, icon, max = TP.Label(key, snap)
            local done = counts[key] <= (ranks[key] or 0)
            local ok = TP.TierOK(p.seq, idx)
            r.index = idx
            r.lvl:SetText("Lvl " .. (TP.FIRST_LEVEL + idx - 1))
            r.icon:SetTexture(icon)
            r.name:SetText(name .. " " .. counts[key] .. "/" .. tostring(max))
            if done then r.name:SetTextColor(0.5, 0.5, 0.5)
            elseif not ok then r.name:SetTextColor(1, 0.3, 0.3)
            elseif idx == nextI then r.name:SetTextColor(1, 0.82, 0)
            else r.name:SetTextColor(0.9, 0.9, 0.9) end
            r.hl:SetAlpha(idx == nextI and 1 or 0)
            r:Show()
            view.rows[i] = { index = idx, key = key, text = r.name:GetText(), done = done, ok = ok }
        else
            r.index = nil
            r:Hide()
        end
    end
    if win.listHead then win.listHead:SetText("Plan  " .. #p.seq .. "/" .. TP.MAX_POINTS .. (TP.Active() and "  |cff40ff40active|r" or "  |cff9d9d9doff|r")) end
    if win.activate then win.activate:SetText(TP.Active() and "Deactivate" or "Activate") end
    if win.dropdown then win.dropdown:SetText((TP.BuildName() or "Own changes (not saved)") .. "  v") end
    if win.title then win.title:SetText("Talent Plan - talent group " .. TP.Group()) end
    view.build = TP.BuildName()
    view.active = TP.Active()
    local nt
    if not snap then nt = "The game's talent tree cannot be read"
    elseif nextI then nt = "Next point: " .. TP.Label(p.seq[nextI], snap)
    else nt = #p.seq > 0 and "Plan done" or "Plan empty: pick a recommended build" end
    if snap and nextI and not TP.Active() then nt = nt .. " (press Activate)" end
    nextText:SetText(nt)
    view.next = nt
    TP._view = view
end

function TP.Open()
    build()
    offset = 0
    TP.Invalidate()
    win:Show()
    TP.Render()
end
function TP.Close() if win then win:Hide() end end
function TP.IsOpen() return win and win:IsShown() and true or false end
function TP.Toggle() if TP.IsOpen() then TP.Close() else TP.Open() end end
function TP.Frames() return win, cells, rows end

-- after a plan change: the window and the talent card
function TP.Changed()
    if TP.IsOpen() then TP.Render() end
    local M = OMQ.Alerts
    if M and M.Evaluate then pcall(M.Evaluate, M) end
end

----------------------------------------------------------------------
-- Probe: does the position matching fit the game? (/omq talents probe)
----------------------------------------------------------------------
function TP.Probe()
    local out = {}
    local snap, why = TP.ReadGame(true)
    if not snap then
        out[1] = "Talent Plan probe: " .. tostring(why)
    else
        local rep = snap.report
        out[#out + 1] = string.format("Talent Plan probe: config %s, tree %s, %d nodes, trees by %s, matched %d, free points %s%s",
            tostring(snap.configID), tostring(snap.treeID), rep.nodes, tostring(rep.how), rep.matched,
            tostring(snap.free), snap.exact and "" or " (not exact)")
        if #rep.unknown > 0 then out[#out + 1] = "  places without a classic talent: " .. table.concat(rep.unknown, ", ") end
        if #rep.rankDiff > 0 then out[#out + 1] = "  max rank differs: " .. table.concat(rep.rankDiff, ", ") end
        -- English client: the names must agree
        local loc = GetLocale and GetLocale() or ""
        if loc == "enUS" or loc == "enGB" then
            local bad = {}
            for key, n in pairs(snap.nodes) do
                local _, _, _, _, en = TP.Cell(key)
                if n.name and en and n.name ~= en then bad[#bad + 1] = key .. " " .. n.name .. " ~= " .. en end
            end
            table.sort(bad)
            out[#out + 1] = "  names: " .. (#bad == 0 and "all agree" or (#bad .. " differ: " .. table.concat(bad, "; ")))
        end
        local p = TP.Plan()
        local i, key = TP.Next(p and p.seq, snap.ranks)
        out[#out + 1] = "  next: " .. (key and (i .. " " .. key .. " " .. TP.Label(key, snap)) or "none")
        local raw = {}
        for _, n in ipairs(snap.all) do
            raw[#raw + 1] = string.format("%s@%s,%s g%s s%s %s", tostring(n.key or "-"), tostring(n.x), tostring(n.y), tostring(n.group), tostring(n.sub), tostring(n.name))
        end
        if OMQ.db then OMQ.db.talentProbe = { at = time and time() or 0, lines = out, raw = raw } end
    end
    for _, l in ipairs(out) do OMQ:Print(l) end
    return out
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED",
    "PLAYER_LEVEL_UP", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, e)
end
pcall(ev.RegisterEvent, ev, "UI_ERROR_MESSAGE")
ev:SetScript("OnEvent", function(_, event, _, msg)
    if event == "UI_ERROR_MESSAGE" then
        -- what the game said right after a learn from the plan, for /omq talents log (fix 907)
        local l = TP.lastLearn
        if l and type(msg) == "string" and not secret(msg) and (GetTime and GetTime() or 0) - l.at < 5 and #l.errors < 5 then
            l.errors[#l.errors + 1] = msg
        end
        return
    end
    TP.Invalidate()
    if TP.IsOpen() then TP.Render() end
end)
-- the last learn from the plan: commit way and the game's error lines right after it (fix 907)
function TP.LogText()
    local l = TP.lastLearn
    if not l then return "Talent Plan: nothing learned from the plan since the last reload" end
    local ago = math.floor((GetTime and GetTime() or 0) - l.at + 0.5)
    return "Talent Plan: last learn " .. tostring(l.key) .. " " .. ago .. " s ago, staged " .. tostring(l.staged)
        .. ", commit " .. tostring(l.commit) .. ", game errors: " .. (#l.errors > 0 and table.concat(l.errors, " / ") or "none")
end

OMQ:RegisterCommand("talents", function(arg)
    if arg == "probe" then TP.Probe()
    elseif arg == "log" then OMQ:Print(TP.LogText())
    elseif arg == "next" then
        local ok, why = TP.LearnNext()
        if not ok then OMQ:Print("Talent Plan: " .. tostring(why)) end
    else TP.Toggle() end
end, "the Talent Plan window; 'probe' checks the talent tree matching, 'next' learns the next planned point (one free point only), 'log' shows the last learn")
