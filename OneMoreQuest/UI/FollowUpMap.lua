-- One More Quest: where a quest's follow-ups start, shown on the world map while hovering it in the quest log
-- (decision 968, objectives 969). The quest log of Forever sits beside the world map. Hovering a quest there puts a yellow "!" on
-- the map at the giver of every follow-up that turning the quest in unlocks for me (the same quests as the
-- tooltip line "Unlocks N quests", decision 965). The marks pulse for FM.PULSE seconds, then stay still. They go
-- when another quest is hovered, the map shows another zone or closes, or FM.LINGER seconds after the mouse left
-- the quest without being on a mark (so the mouse can go over to a mark: its hover names the quest(s)).
-- Follow-ups that start in another zone get no mark; the tooltip line names those zones: "(1 in Ashenvale)".
-- Decision 969: where the follow-ups' objectives are (A.ObjSpots: mobs, items, places) gets small orange dots, at
-- most FM.OBJ_MAX per quest (most weight first, spots within FM.OBJ_GROUP map % merged); no turn-in mark (MadDadVibe
-- chose "only objectives"). Objectives only in another zone: "objectives in <zone>" in the tooltip line.
-- Follow-ups that start from an item have no giver: neither mark nor zone note.
-- No taint: own plain frames on an own layer over the map canvas, like UI/QuestGiverMap.lua.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local FM = {}
OMQ.FollowUpMap = FM

FM.SIZE = 22          -- a mark on the map
FM.PULSE = 1.5        -- seconds the marks pulse after the hover starts
FM.BEAT = 0.5         -- seconds of one pulse
FM.REPULSE = 20       -- seconds before the same quest pulses again on a new hover (fix 972)
FM.GROW = 0.45        -- how much bigger a mark gets at the top of a pulse
FM.LINGER = 4         -- seconds the marks stay after the mouse left the quest (not on a mark)
FM.OBJ_SIZE = 13      -- an objective dot (decision 969)
FM.OBJ_MAX = 5        -- objective dots per follow-up at most
FM.OBJ_GROUP = 4      -- map %: objective spots this close become one dot
FM.OBJ_COLOR = { 1, 0.55, 0.1 }
FM.DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local isSecret = function(v) return issecretvalue and issecretvalue(v) end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function now() return GetTime and GetTime() or 0 end
local function data(id) return OMQ.QuestPlaces and OMQ.QuestPlaces[id] end
local function AR() return OMQ.AreaRun end
local function QG() return OMQ.QuestGiverMap end
local function mapFrame() return _G.WorldMapFrame end
local function shownMap()
    local wm = mapFrame()
    local m = wm and wm.GetMapID and wm:GetMapID()
    if num(m) then return m end
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, b = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and num(b) then return b end
    end
end

local layer, pins = nil, {}
local cur = nil           -- { qid, button, map, marks, t0, left = time the mouse left the quest }
local last = nil          -- { qid, map, t0 } of the last shown quest, so a new hover keeps its pulse (fix 972)

-- the marks of the follow-ups of qid on map, and how many start in which other zone
-- marks = { { x, y, key, quests = { id } } }, others = { { zone = name, n } } (most first)
function FM.Places(qid, map)
    local marks, others, byKey, byZone = {}, {}, {}, {}
    local objs, objZones, objZone = {}, {}, {}
    local A = AR()
    if not (A and A.FollowUps and num(qid)) then return marks, others, objZones end
    local ok, list = pcall(function()
        local R = OMQ.QuestRun
        return A.FollowUps(qid, nil, R and R.MyLog and R.MyLog() or nil)
    end)
    if not ok then return marks, others, objZones end
    local group = (QG() and QG().GROUP) or 0.6
    local myZone = map and A.ZoneOf(map)
    for _, f in ipairs(list or {}) do
        local d = data(f)
        local here, zone = false, nil
        for _, s in ipairs(d and d[7] or {}) do
            if map and s[1] == map and num(s[2]) and num(s[3]) then
                here = true
                local key = string.format("%d:%d", math.floor(s[2] / group + 0.5), math.floor(s[3] / group + 0.5))
                local m = byKey[key]
                if not m then
                    m = { key = key, x = s[2] / 100, y = s[3] / 100, quests = {} }
                    byKey[key] = m
                    marks[#marks + 1] = m
                end
                local seen = false
                for _, q in ipairs(m.quests) do if q == f then seen = true end end
                if not seen then m.quests[#m.quests + 1] = f end
            elseif not zone and s[1] then
                zone = s[1]
            end
        end
        if not here and zone and A.ZoneOf(zone) ~= myZone then
            local name = A.ZoneName(A.ZoneOf(zone))
            local o = byZone[name]
            if not o then o = { zone = name, n = 0 }; byZone[name] = o; others[#others + 1] = o end
            o.n = o.n + 1
        end
        -- the objectives (decision 969)
        local spots = A.ObjSpots and A.ObjSpots(f, d) or nil
        local cl, ozone = {}, nil
        for _, s in ipairs(spots or {}) do
            if map and s[1] == map and num(s[2]) and num(s[3]) then
                local w = num(s[4]) and s[4] or 1
                local hit
                for _, c in ipairs(cl) do
                    if math.abs(c.sx / c.w - s[2]) <= FM.OBJ_GROUP and math.abs(c.sy / c.w - s[3]) <= FM.OBJ_GROUP then hit = c; break end
                end
                if hit then hit.sx, hit.sy, hit.w = hit.sx + s[2] * w, hit.sy + s[3] * w, hit.w + w
                else cl[#cl + 1] = { sx = s[2] * w, sy = s[3] * w, w = w } end
            elseif s[1] and not ozone then
                ozone = s[1]
            end
        end
        table.sort(cl, function(a, b) return a.w > b.w end)
        for i = 1, math.min(#cl, FM.OBJ_MAX) do
            local c = cl[i]
            objs[#objs + 1] = { key = "o" .. f .. ":" .. i, x = c.sx / c.w / 100, y = c.sy / c.w / 100, quests = { f }, obj = true }
        end
        if #cl == 0 and ozone and A.ZoneOf(ozone) ~= myZone then
            local name = A.ZoneName(A.ZoneOf(ozone))
            if not byZone[name] and not objZone[name] then objZone[name] = true; objZones[#objZones + 1] = name end
        end
    end
    table.sort(objZones)
    for _, m in ipairs(objs) do marks[#marks + 1] = m end
    table.sort(marks, function(a, b)
        if (a.obj or false) ~= (b.obj or false) then return not a.obj end
        return a.key < b.key
    end)
    table.sort(others, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.zone < b.zone
    end)
    return marks, others, objZones
end

-- " (1 in Ashenvale, 2 in The Barrens)" for the tooltip line, or ""
function FM.ZoneNote(qid)
    local _, others, objZones = FM.Places(qid, shownMap())
    if #others == 0 and #(objZones or {}) == 0 then return "" end
    local parts = {}
    for _, o in ipairs(others) do parts[#parts + 1] = o.n .. " in " .. o.zone end
    if objZones and #objZones > 0 then parts[#parts + 1] = "objectives in " .. table.concat(objZones, ", ") end
    return " (" .. table.concat(parts, ", ") .. ")"
end

----------------------------------------------------------------------
-- Drawing
----------------------------------------------------------------------
local function pinTip(self)
    if not (GameTooltip and self.m) then return end
    if cur then cur.onPin = true end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.m.obj then GameTooltip:SetText("Follow-up quest objective", 1, 0.55, 0.1)
    else GameTooltip:SetText("Follow-up quest" .. (#self.m.quests > 1 and "s" or ""), 1, 0.82, 0) end
    for _, q in ipairs(self.m.quests) do
        local d = data(q)
        local title = (QG() and QG().Title and QG().Title(q)) or (d and d[1]) or ("Quest " .. q)
        GameTooltip:AddLine(title .. ((d and num(d[3])) and (" [" .. d[3] .. "]") or ""), 1, 1, 1)
    end
    GameTooltip:Show()
end
local function pinLeave()
    if cur then cur.onPin = false; cur.left = now() end
    if GameTooltip then GameTooltip:Hide() end
end

local function newPin()
    local b = CreateFrame("Frame", nil, layer)
    b:SetSize(FM.SIZE, FM.SIZE)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetPoint("CENTER")
    b.icon:SetSize(FM.SIZE, FM.SIZE)
    if QG() and QG().SetIcon then QG().SetIcon(b.icon) end
    if b.EnableMouse then b:EnableMouse(true) end
    b:SetScript("OnEnter", pinTip)
    b:SetScript("OnLeave", pinLeave)
    return b
end

-- a giver "!" or an orange objective dot (decision 969)
function FM.Look(pin, obj)
    if pin.isObj == (obj and true or false) then return end
    pin.isObj = obj and true or false
    local size = obj and FM.OBJ_SIZE or FM.SIZE
    pin:SetSize(size, size)
    pin.icon:SetSize(size, size)
    if obj then
        pin.icon:SetTexture(FM.DOT)
        if pin.icon.SetVertexColor then pin.icon:SetVertexColor(FM.OBJ_COLOR[1], FM.OBJ_COLOR[2], FM.OBJ_COLOR[3], 0.9) end
    else
        if QG() and QG().SetIcon then QG().SetIcon(pin.icon) end
        if pin.icon.SetVertexColor then pin.icon:SetVertexColor(1, 1, 1, 1) end
    end
end

function FM.Hide()
    cur = nil
    for _, p in ipairs(pins) do p:Hide(); p.m = nil end
end

-- the size of a mark t seconds after the hover started
function FM.Size(t, base)
    base = base or FM.SIZE
    if not num(t) or t < 0 or t >= FM.PULSE then return base end
    local phase = (t % FM.BEAT) / FM.BEAT
    return base * (1 + FM.GROW * math.sin(phase * math.pi))
end

function FM.Place()
    local wm = mapFrame()
    if not (layer and wm and cur) then return 0 end
    local canvas = wm.GetCanvas and wm:GetCanvas()
    local cs = wm.GetCanvasScale and wm:GetCanvasScale()
    local w, h = canvas and canvas:GetWidth(), canvas and canvas:GetHeight()
    local shown = 0
    if QG() and QG().PinLevel then layer:SetFrameLevel(QG().PinLevel(wm) + 5) end
    if canvas and num(w) and num(h) and w > 0 and h > 0 then
        local scale = 1 / ((num(cs) and cs > 0) and cs or 1)
        for _, m in ipairs(cur.marks) do
            shown = shown + 1
            local pin = pins[shown] or newPin()
            pins[shown] = pin
            pin.m = m
            FM.Look(pin, m.obj)
            pin:SetFrameLevel((layer:GetFrameLevel() or 1) + (m.obj and 1 or 2))
            pin:SetScale(scale)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", w * m.x / scale, -h * m.y / scale)
            pin:Show()
        end
        cur.scale, cur.w, cur.h = cs, w, h
    end
    for i = shown + 1, #pins do pins[i]:Hide(); pins[i].m = nil end
    return shown
end

local function onUpdate()
    if not cur then return end
    local wm = mapFrame()
    if not (wm and wm.IsShown and wm:IsShown()) or shownMap() ~= cur.map then FM.Hide(); return end
    local t = now()
    if not cur.left and not cur.onPin and cur.button and cur.button.IsMouseOver and not cur.button:IsMouseOver() then
        cur.left = t
    end
    if cur.left and not cur.onPin and t - cur.left >= FM.LINGER then FM.Hide(); return end
    for _, p in ipairs(pins) do
        if p.m then
            local size = FM.Size(t - cur.t0, p.m.obj and FM.OBJ_SIZE or FM.SIZE)
            p.icon:SetSize(size, size)
        end
    end
    local canvas = wm.GetCanvas and wm:GetCanvas()
    local cs = wm.GetCanvasScale and wm:GetCanvasScale()
    if canvas and (cs ~= cur.scale or canvas:GetWidth() ~= cur.w or canvas:GetHeight() ~= cur.h) then FM.Place() end
end

function FM.Attach()
    if layer then return true end
    local wm = mapFrame()
    local canvas = wm and wm.GetCanvas and wm:GetCanvas()
    if not canvas then return false end
    layer = CreateFrame("Frame", nil, canvas)
    layer:SetAllPoints(canvas)
    layer:SetScript("OnUpdate", onUpdate)
    if wm.HookScript then wm:HookScript("OnHide", function() FM.Hide() end) end
    return true
end

-- the quest log hover: marks for the follow-ups of qid on the shown map (returns how many marks)
function FM.Show(button, qid)
    if not FM.Attach() then return 0 end
    local map = shownMap()
    local marks = FM.Places(qid, map)
    if #marks == 0 then FM.Hide(); return 0 end
    -- fix 972: hovering the same quest again (OnEnter fires anew on every hover) keeps the running pulse, it does not
    -- start it over; only after FM.REPULSE seconds does a new hover pulse again
    local t0 = now()
    if last and last.qid == qid and last.map == map and t0 - last.t0 < FM.REPULSE then t0 = last.t0 end
    last = { qid = qid, map = map, t0 = t0 }
    cur = { qid = qid, button = button, map = map, marks = marks, t0 = t0 }
    return FM.Place()
end

function FM.Current() return cur end
function FM.Pins() return pins end
