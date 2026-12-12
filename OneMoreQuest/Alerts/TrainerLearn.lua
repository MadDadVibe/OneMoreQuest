-- One More Quest: the class trainer's real list (decision 860)
-- Data/TrainerSpells.lua holds classic data (WhatsTraining). WoW Forever teaches new spells, moved talents to the trainer
-- and changed levels, so the own class trainer's window is read each time it opens: spell id, level and cost of every
-- service it lists. Ranks chain by name and rank number of the list itself (a higher rank whose lower rank is not on the
-- list is known already or comes from a talent: it shows only when the spell is in the book). The read is saved per
-- class for the whole account (OMQDB.trainerSpells) and shared with the dads in the group (TA announce, TQ ask, TD data),
-- so a dad gets the list of his class from a dad who visited a trainer of that class later. TL.Data(class) gives the list
-- in the layout of Data/TrainerSpells.lua: read entries win, classic entries stay only above the highest level the read
-- covered. Spell ids, levels and costs need no language: German and English clients read and share the same data.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local TL = {}
OMQ.TrainerLearn = TL

local isSecret = function(v) return issecretvalue and issecretvalue(v) or false end
local CHUNK = 8                 -- entries per TD message (255 bytes)
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end
local function str(v) if type(v) == "string" and not isSecret(v) then return v end end
local function now() return math.floor((GetServerTime and GetServerTime()) or (time and time()) or 0) end
local function store()
    if not OMQDB then return {} end
    OMQDB.trainerSpells = OMQDB.trainerSpells or {}
    return OMQDB.trainerSpells
end
local function myClass() local _, c = UnitClass("player") return c end

----------------------------------------------------------------------
-- Reading the window
----------------------------------------------------------------------
local tip
function TL.SpellOf(i)
    local T = C_TooltipInfo
    if T and T.GetTrainerService then
        local ok, data = pcall(T.GetTrainerService, i)
        local id = ok and type(data) == "table" and num(data.id)
        if id then return id end
    end
    if not tip then
        tip = CreateFrame("GameTooltip", "OMQTrainerScanTip", nil, "GameTooltipTemplate")
    end
    if tip and tip.SetTrainerService and tip.GetSpell then
        pcall(tip.SetOwner, tip, UIParent, "ANCHOR_NONE")
        pcall(tip.SetTrainerService, tip, i)
        local ok, _, id = pcall(tip.GetSpell, tip)
        if ok and num(id) then return id end
    end
    return nil
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if r[1] then return unpack(r, 2, 6) end
end

-- one service row: name, rank text, category. WoW Forever returns name, category, icon id, ?, rank text (like the modern
-- client); the old client returned name, rank text, category. A number in the third place means the new order.
function TL.ServiceInfo(i)
    local a, b, c, _, e = call(GetTrainerServiceInfo, i)
    if type(c) == "number" or c == nil and type(b) == "string" and (b == "available" or b == "unavailable" or b == "used" or b == "header") then
        return a, e, b
    end
    return a, b, c
end

-- every service of the open trainer window: { id, name, rank, level, cost } and how many rows had no spell id
function TL.Rows()
    local n = num(call(GetNumTrainerServices)) or 0
    local rows, missed = {}, 0
    for i = 1, n do
        local name, sub, cat = TL.ServiceInfo(i)
        cat = str(cat)
        if cat and cat ~= "header" then
            local id = TL.SpellOf(i)
            if id then
                local rank = str(sub) and tonumber(sub:match("%d+")) or nil
                rows[#rows + 1] = { id = id, name = str(name), rank = rank,
                    level = num(call(GetTrainerServiceLevelReq, i)) or 1, cost = num(call(GetTrainerServiceCost, i)) or 0 }
            else
                missed = missed + 1
            end
        end
    end
    return rows, missed
end

-- the rows as saved entries: id -> { level, cost, required id (0 = none), 1 when the lower rank is not on the list }
function TL.Entries(rows)
    local byRank = {}
    for _, r in ipairs(rows) do
        if r.name and r.rank then byRank[r.name .. "#" .. r.rank] = r.id end
    end
    local e, n, top = {}, 0, 0
    for _, r in ipairs(rows) do
        local req, flag = 0, 0
        if r.name and r.rank and r.rank > 1 then
            req = byRank[r.name .. "#" .. (r.rank - 1)] or 0
            if req == 0 then flag = 1 end
        end
        if not e[r.id] then n = n + 1 end
        e[r.id] = { r.level, r.cost, req, flag }
        if r.level > top then top = r.level end
    end
    return e, n, top
end

TL.last = nil                   -- what the last read found, for /omq trainer
function TL.Read()
    local class = myClass()
    if not class then return nil end
    local rows, missed = TL.Rows()
    TL.last = { rows = #rows, missed = missed, at = now(), services = num(call(GetNumTrainerServices)) or 0 }
    if OMQDB then OMQDB.trainerLast = TL.last end
    if #rows == 0 then return nil end
    local e, n, top = TL.Entries(rows)
    local S = store()
    local old = S[class]
    -- a read with fewer levels (filter "unavailable" off) keeps the higher levels of an older read
    if old and old.e and (old.top or 0) > top then
        for id, v in pairs(old.e) do
            if v[1] > top and not e[id] then e[id] = v; n = n + 1 end
        end
        top = old.top
    end
    local filt = call(GetTrainerServiceTypeFilter, "unavailable")
    S[class] = { at = now(), by = UnitName("player"), own = true, n = n, top = top, e = e,
                 full = (filt == 1 or filt == true) or nil }
    TL.cache = nil
    TL.Announce(class)
    return S[class]
end

----------------------------------------------------------------------
-- The list in the layout of Data/TrainerSpells.lua
----------------------------------------------------------------------
TL.cache = nil
function TL.Data(class)
    class = class or myClass()
    local classic = OMQ.TrainerSpells and OMQ.TrainerSpells[class]
    local rec = OMQDB and OMQDB.trainerSpells and OMQDB.trainerSpells[class]
    if not (rec and type(rec.e) == "table" and next(rec.e)) then return classic end
    TL.cache = TL.cache or {}
    local c = TL.cache[class]
    if c and c.rec == rec and c.at == rec.at then return c.data end
    local races = {}                -- classic race and faction limits stay with their spell
    for _, list in pairs(classic or {}) do
        for _, e in ipairs(list) do if e[4] or e[5] then races[e[1]] = { e[4], e[5] } end end
    end
    local out = {}
    local function add(lvl, entry) out[lvl] = out[lvl] or {}; table.insert(out[lvl], entry) end
    local top = rec.top or 0
    for id, v in pairs(rec.e) do
        local rl = races[id] or {}
        add(v[1], { id, v[2], (v[3] and v[3] ~= 0) and { v[3] } or nil, rl[1], rl[2], v[4] == 1 or nil })
        if v[1] > top then top = v[1] end
    end
    for lvl, list in pairs(classic or {}) do
        if lvl > top then
            for _, e in ipairs(list) do if not rec.e[e[1]] then add(lvl, e) end end
        end
    end
    for _, list in pairs(out) do table.sort(list, function(a, b) return a[1] < b[1] end) end
    TL.cache[class] = { rec = rec, at = rec.at, data = out }
    return out
end
-- all classes: the read ones and the classic ones
function TL.Classes()
    local t = {}
    for c in pairs(OMQ.TrainerSpells or {}) do t[c] = true end
    for c in pairs(OMQDB and OMQDB.trainerSpells or {}) do t[c] = true end
    return t
end

----------------------------------------------------------------------
-- Sharing with the group
----------------------------------------------------------------------
function TL.Announce(class)
    local S = store()
    local me = OMQ.GetSelf and OMQ:GetSelf()
    if not me then return end
    for c, rec in pairs(S) do
        if (not class or c == class) and rec.at and rec.n then
            OMQ:SendBulk("TA", c, rec.at, rec.n, me.guid)
        end
    end
end

-- a shared list replaces mine when it is newer; the own class keeps a list read by an own character
local function wants(class, at)
    local mine = store()[class]
    if not mine then return true end
    if class == myClass() and mine.own then return false end
    return (mine.at or 0) < at
end

local function onAnnounce(f)
    local class, at, guid = f[1], tonumber(f[2]), f[4]
    if not (class and at and guid) then return end
    local me = OMQ:GetSelf()
    if me and me.guid == guid then return end
    if wants(class, at) then OMQ:SendBulk("TQ", class, at, guid) end
end

TL.asked = {}                   -- class .. at -> time I sent it last (one answer for several askers)
local function onAsk(f)
    local class, at, guid = f[1], tonumber(f[2]), f[3]
    local me = OMQ:GetSelf()
    if not (me and guid == me.guid and class and at) then return end
    local rec = store()[class]
    if not (rec and rec.at == at and rec.e) then return end
    local key = class .. at
    if TL.asked[key] and GetTime() - TL.asked[key] < 30 then return end
    TL.asked[key] = GetTime()
    local ids = {}
    for id in pairs(rec.e) do ids[#ids + 1] = id end
    table.sort(ids)
    local total = math.ceil(#ids / CHUNK)
    for part = 1, total do
        local t = {}
        for i = (part - 1) * CHUNK + 1, math.min(#ids, part * CHUNK) do
            local v = rec.e[ids[i]]
            t[#t + 1] = string.format("%d,%d,%d,%d,%d", ids[i], v[1], v[2], v[3] or 0, v[4] or 0)
        end
        OMQ:SendBulk("TD", class, at, part, total, rec.top or 0, table.concat(t, ";"))
    end
end

TL.pending = {}
local function onData(f, sender)
    local class, at, part, total, top, payload = f[1], tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5]), f[6]
    if not (class and at and part and total and payload) or total < 1 or total > 200 then return end
    if not wants(class, at) then return end
    local key = class .. at
    local p = TL.pending[key]
    if not p then p = { parts = {}, got = 0 }; TL.pending[key] = p end
    if not p.parts[part] then
        p.parts[part] = payload
        p.got = p.got + 1
    end
    if p.got < total then return end
    TL.pending[key] = nil
    local e, n = {}, 0
    for i = 1, total do
        for item in tostring(p.parts[i] or ""):gmatch("[^;]+") do
            local id, lvl, cost, req, flag = item:match("^(%d+),(%d+),(%d+),(%d+),(%d+)$")
            if id then
                e[tonumber(id)] = { tonumber(lvl), tonumber(cost), tonumber(req), tonumber(flag) }
                n = n + 1
            end
        end
    end
    if n == 0 then return end
    local who = tostring(sender or "?"):match("^[^-]+") or "?"
    store()[class] = { at = at, by = who, own = false, n = n, top = top or 0, e = e }
    TL.cache = nil
end

OMQ:RegisterMessage("TA", onAnnounce)
OMQ:RegisterMessage("TQ", onAsk)
OMQ:RegisterMessage("TD", onData)
OMQ:On("USER_JOINED", function() TL.Announce() end)

-- the list changes with the window's filters: read again while my own trainer is open
local frame = CreateFrame("Frame")
pcall(frame.RegisterEvent, frame, "TRAINER_UPDATE")
pcall(frame.RegisterEvent, frame, "TRAINER_CLOSED")
TL.open = false
frame:SetScript("OnEvent", function(_, event)
    if event == "TRAINER_CLOSED" then TL.open = false return end
    if TL.open then TL.Read() end
end)

----------------------------------------------------------------------
-- /omq trainer
----------------------------------------------------------------------
function TL.Status()
    local lines = {}
    local S = OMQDB and OMQDB.trainerSpells or {}
    local names = {}
    for c in pairs(TL.Classes()) do names[#names + 1] = c end
    table.sort(names)
    for _, c in ipairs(names) do
        local rec = S[c]
        if rec then
            lines[#lines + 1] = string.format("%s: %d spells up to level %d from the trainer (%s, %s%s)", c, rec.n or 0,
                rec.top or 0, rec.by or "?", date and date("%Y-%m-%d", rec.at or 0) or tostring(rec.at),
                rec.own and "" or ", shared")
        else
            lines[#lines + 1] = c .. ": classic data (no trainer visit yet)"
        end
    end
    TL.last = TL.last or (OMQDB and OMQDB.trainerLast)
    if TL.last then
        lines[#lines + 1] = string.format("Last read: %d spells of %d rows, %d rows without spell id", TL.last.rows,
            TL.last.services or 0, TL.last.missed)
    end
    return lines
end
OMQ:RegisterCommand("trainer", function()
    for _, l in ipairs(TL.Status()) do OMQ:Print(l) end
end, "which class spell lists come from a class trainer visit and which are classic data")
