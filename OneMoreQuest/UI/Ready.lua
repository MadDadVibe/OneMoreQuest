-- One More Quest: Group Check (decision 140; renamed from "Dungeon check" in 0.33.0, decision 193)
-- A small window that shows, for every dad in the group, the things worth having before a dungeon:
-- durability, free bag slots, drinks (mana classes) and the class item (ammo, poison, soul shards,
-- resurrection seeds, ankh). Only players with the addon are listed. Data is asked for on a button
-- press; every client answers with his own numbers and the viewer applies the thresholds.
--   DC|proto|reqId|dungeonKey                                (question; dungeonKey "-" = general check only)
--   DR|proto|reqId|guid|dur|free|drink|xkey|xcount           (answer; drink "-" = no mana class,
--                                                             xkey A ammo, P poison, S shards, R seeds, K ankh, "-" none)
--   DQ|proto|reqId|guid|dungeonKey|idsInLog|idsDone          (dungeon quests, decision 142; ids separated by ",")
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local R = {}
OMQ.Ready = R

-- A cell is red when the value is below the threshold (generous, decision 140)
local LIMIT = { dur = 50, free = 15, drink = 20, A = 600, P = 20, S = 10, R = 1, K = 1 }
local XLABEL = { A = "Ammo", P = "Poison", S = "Shards", R = "Seeds", K = "Ankh" }
local NO_MANA = { WARRIOR = true, ROGUE = true }
local REFRESH = 15            -- seconds between questions while the window is open
local WAIT = 3                -- seconds until a missing answer shows as "no answer"

-- item ids from memory, not checked in the game (see /omq ready debug)
local DRINKS = { 159, 1179, 1205, 1708, 1645, 8766, 5350, 2288, 2136, 3772, 8077, 8078, 8079, 4791, 19300, 18300 }
local POISONS = { 6947, 6949, 6950, 8926, 8927, 8928, 2892, 2893, 8984, 8985, 20844, 3775, 3776, 5237, 6951,
                  10918, 10920, 10921, 10922 }
local SOUL_SHARD = 6265
local SEEDS = { 17034, 17035, 17036, 17037, 17038, 22147 }
local ANKH = 17030
-- what the auction helper never posts: drinks and class supplies the dads carry on purpose (decision 260)
R.KEEP = {}
for _, list in ipairs({ DRINKS, POISONS, SEEDS, { SOUL_SHARD, ANKH } }) do
    for _, id in ipairs(list) do R.KEEP[id] = true end
end

local function isSecret(v) return issecretvalue and issecretvalue(v) end

----------------------------------------------------------------------
-- Own numbers
----------------------------------------------------------------------
local function bagCounts()
    local counts, free = {}, 0
    local C = C_Container
    if not (C and C.GetContainerNumSlots) then return counts, 0 end
    for bag = 0, OMQ.LastBag() do
        if C.GetContainerNumFreeSlots and bag <= (NUM_BAG_SLOTS or 4) then      -- the reagent bag holds only reagents
            local n, family = C.GetContainerNumFreeSlots(bag)
            if type(n) == "number" and (family == nil or family == 0) then free = free + n end
        end
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local info = C.GetContainerItemInfo and C.GetContainerItemInfo(bag, slot)
            if info and type(info.itemID) == "number" and not isSecret(info.itemID) then
                counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return counts, free
end

local function sum(counts, ids)
    local n = 0
    for _, id in ipairs(ids) do n = n + (counts[id] or 0) end
    return n
end

-- Required level of an item. WoW Forever has no global GetItemInfo any more (section 13.1), so
-- C_Item.GetItemInfo comes first. It returns nothing until the item is in the client cache: then
-- the item is loaded and nil is returned; the window asks again every 15 seconds (v0.25.2).
local function minLevelOf(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if info then
        local ok, name, _, _, _, minLevel = pcall(info, id)
        if ok and name and type(minLevel) == "number" and not isSecret(minLevel) then return minLevel end
    end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
end
R.MinLevelOf = minLevelOf

local function usable(id, level)
    local minLevel = minLevelOf(id)
    if minLevel then return minLevel <= level end
    return true                          -- not in the cache yet: count it until the next check
end

local function lowestDurability()
    local lowest
    for s = 1, 19 do
        local cur, max = GetInventoryItemDurability(s)
        if type(cur) == "number" and type(max) == "number" and max > 0 then
            local pct = cur / max * 100
            if not lowest or pct < lowest then lowest = pct end
        end
    end
    return lowest and math.floor(lowest) or 100
end

-- usable drinks in the bags, nil for classes without mana (the drink alert, decision 189)
local drinkCache, drinkAt = nil, -100
function R.Drinks()
    local _, class = UnitClass("player")
    if NO_MANA[class] then return nil end
    if GetTime() - drinkAt < 3 then return drinkCache end
    local level = UnitLevel("player") or 1
    local counts = bagCounts()
    local n = 0
    for _, id in ipairs(DRINKS) do
        if (counts[id] or 0) > 0 and usable(id, level) then n = n + counts[id] end
    end
    drinkCache, drinkAt = n, GetTime()
    return n
end

-- the best usable drink in the bags (the highest required level), as an item id, or nil (decision 219)
function R.BestDrink()
    local level = UnitLevel("player") or 1
    local counts = bagCounts()
    local best, bestLvl
    for _, id in ipairs(DRINKS) do
        if (counts[id] or 0) > 0 and usable(id, level) then
            local lvl = minLevelOf(id) or 0
            if not best or lvl > bestLvl then best, bestLvl = id, lvl end
        end
    end
    return best
end

function R:Mine()
    local _, class = UnitClass("player")
    local level = UnitLevel("player") or 1
    local counts, free = bagCounts()
    local row = { dur = lowestDurability(), free = free, class = class }
    if not NO_MANA[class] then
        local n = 0
        for _, id in ipairs(DRINKS) do
            if (counts[id] or 0) > 0 and usable(id, level) then n = n + counts[id] end
        end
        row.drink = n
    end
    if class == "HUNTER" then
        local sub, have = nil, nil
        if OMQ.QoL and OMQ.QoL.AmmoStatus then sub, have = OMQ.QoL:AmmoStatus() end
        if sub then row.xkey, row.xcount = "A", have end
    elseif class == "ROGUE" and level >= 20 then
        row.xkey, row.xcount = "P", sum(counts, POISONS)
    elseif class == "WARLOCK" and level >= 10 then
        row.xkey, row.xcount = "S", counts[SOUL_SHARD] or 0
    elseif class == "DRUID" and level >= 20 then
        row.xkey, row.xcount = "R", sum(counts, SEEDS)
    elseif class == "SHAMAN" and level >= 30 then
        row.xkey, row.xcount = "K", counts[ANKH] or 0
    end
    return row
end

----------------------------------------------------------------------
-- Messages
----------------------------------------------------------------------
local answers = {}            -- guid -> { row, at }
local asked = 0               -- time of the last question we sent
local lastReply = -100

-- quest ids of the dungeon that are in my log / already handed in
function R:MyQuests(d)
    local log, done = {}, {}
    local CQ = C_QuestLog
    for _, q in ipairs(d.quests) do
        local ids = { q.id }
        for _, a in ipairs(q.alt or {}) do ids[#ids + 1] = a end
        for _, id in ipairs(ids) do
            local isDone = CQ and CQ.IsQuestFlaggedCompleted and CQ.IsQuestFlaggedCompleted(id)
            if isDone then
                done[id] = true
            else
                local idx = CQ and CQ.GetLogIndexForQuestID and CQ.GetLogIndexForQuestID(id)
                if idx then log[id] = true end
            end
        end
    end
    return log, done
end

-- a quest counts with any of its ids; handed in beats in the log
local function stateOf(q, log, done)
    local ids = { q.id }
    for _, a in ipairs(q.alt or {}) do ids[#ids + 1] = a end
    local inLog = false
    for _, id in ipairs(ids) do
        if done[id] then return "done" end
        if log[id] then inLog = true end
    end
    return inLog and "log" or "none"
end

local function idList(set)
    local t = {}
    for id in pairs(set) do t[#t + 1] = id end
    table.sort(t)
    return #t > 0 and table.concat(t, ",") or "-"
end

local function sendAnswer(reqId, dkey)
    local me = OMQ:GetSelf()
    if not me then return end
    local row = R:Mine()
    OMQ:Send("DR", reqId, me.guid, row.dur, row.free, row.drink or "-", row.xkey or "-", row.xcount or 0)
    local d = dkey and OMQ:DungeonByKey(dkey)
    if d and #d.quests > 0 then
        local log, done = R:MyQuests(d)
        OMQ:Send("DQ", reqId, me.guid, d.key, idList(log), idList(done))
    end
end

OMQ:RegisterMessage("DC", function(f, sender)
    local reqId = f[1]
    if not reqId or reqId == "" then return end
    local now = GetTime()
    if now - lastReply < 2 then return end             -- several questions at once: answer once
    lastReply = now
    pcall(sendAnswer, reqId, f[2])
end)

local function parseIds(text)
    local set = {}
    if text and text ~= "-" then
        for id in string.gmatch(text, "%d+") do set[tonumber(id)] = true end
    end
    return set
end

local qanswers = {}           -- guid -> { key, log, done }
OMQ:RegisterMessage("DQ", function(f)
    local guid = f[2]
    local me = OMQ:GetSelf()
    if not guid or guid == "" or (me and guid == me.guid) then return end
    if not OMQ.users[guid] then return end
    qanswers[guid] = { key = f[3], log = parseIds(f[4]), done = parseIds(f[5]) }
    OMQ:Fire("READY_UPDATED")
end)

OMQ:RegisterMessage("DR", function(f)
    local guid = f[2]
    local me = OMQ:GetSelf()
    if not guid or guid == "" or (me and guid == me.guid) then return end
    if not OMQ.users[guid] then return end             -- only addon users we know
    answers[guid] = { at = GetTime(), row = {
        dur = tonumber(f[3]), free = tonumber(f[4]),
        drink = tonumber(f[5]),                       -- "-" becomes nil
        xkey = (f[6] and f[6] ~= "-" and f[6] ~= "") and f[6] or nil, xcount = tonumber(f[7]),
    } }
    OMQ:Fire("READY_UPDATED")
end)

R.dungeon = nil           -- key of the dungeon the window is about, nil = general check only

function R:Ask()
    asked = GetTime()
    OMQ:Send("DC", string.format("%d", math.floor(GetTime() * 10) % 100000), self.dungeon or "-")
end

-- "done", "log" or "none" for a member and a quest; nil = no answer yet
function R:QuestState(r, q)
    if r.isSelf then
        local d = OMQ:DungeonByKey(self.dungeon)
        local log, done = self:MyQuests(d)
        return stateOf(q, log, done)
    end
    local a = r.guid and qanswers[r.guid]
    if not a or a.key ~= self.dungeon then return nil end
    return stateOf(q, a.log, a.done)
end

----------------------------------------------------------------------
-- Rows and verdict
----------------------------------------------------------------------
local function bad(row)
    local list = {}
    if row.dur and row.dur < LIMIT.dur then list[#list + 1] = "durability" end
    if row.free and row.free < LIMIT.free then list[#list + 1] = "bags" end
    if row.drink and row.drink < LIMIT.drink then list[#list + 1] = "drink" end
    if row.xkey and row.xcount and row.xcount < LIMIT[row.xkey] then list[#list + 1] = XLABEL[row.xkey]:lower() end
    return list
end

-- { name, class, row or nil, state = "ok" | "wait" | "none" } for me and every dad in my group
function R:Rows()
    local out = {}
    local me = OMQ:GetSelf()
    if me then out[1] = { name = me.name, class = me.class, row = self:Mine(), isSelf = true } end
    local others = {}
    for guid, u in pairs(OMQ.users) do
        if (not me or guid ~= me.guid) and OMQ:IsOnline(u) then
            local a = answers[guid]
            others[#others + 1] = { guid = guid, name = u.name, class = u.class, pos = OMQ:GroupPosition(guid) or 9,
                row = a and a.row or nil }
        end
    end
    table.sort(others, function(a, b)
        if a.pos ~= b.pos then return a.pos < b.pos end
        return (a.name or "") < (b.name or "")
    end)
    for _, o in ipairs(others) do
        o.state = o.row and "ok" or ((GetTime() - asked) < WAIT and "wait" or "none")
        out[#out + 1] = o
    end
    if out[1] then out[1].state = "ok" end
    return out
end

function R:Verdict(rows)
    local problems = {}
    for _, r in ipairs(rows) do
        if r.row then
            local b = bad(r.row)
            if #b > 0 then problems[#problems + 1] = (r.name or "?") .. ": " .. table.concat(b, ", ") end
        end
    end
    return problems
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local NAME_W, COL_W, XCOL_W, ROW_H, PAD = 84, 44, 78, 18, 10
local GREY = { 0.45, 0.47, 0.5 }
local RED = { 0.92, 0.36, 0.31 }
local GREEN = { 0.49, 0.78, 0.44 }
local QNAME_W, QCOL_W, QROW_H = 280, 62, 34          -- the dungeon part has more room (decision 193)
local QREW_W = 5 * 24 + 6                            -- the reward icons of a quest, up to five (fix 490)
local ENT_W = 84
local STATE_TEXT = { done = { "Done", GREEN }, log = { "In log", { 0.89, 0.71, 0.29 } }, none = { "-", GREY } }
local frame, cells, footer, title, qhead, qcells, entrance, qbuttons, prevBtn, nextBtn
local qicons = {}                  -- reward icons per quest row (fix 490)
local drunBtn                      -- the Dungeon Run button (decision 476)
-- decision 1015: the dungeon page in the look of the flip report (UI/FlipReport.lua)
R.DUNGEON_W = 1160          -- decision 1016: wider, the slot column has room
R.QROWS = 6                 -- quest rows shown; more scroll with the mouse wheel (decision 1016)
R.qoff = {}                 -- [dungeon key] = first quest row shown
local DREW_W, DCOL_W, DROW_H = 5 * 24 + 10, 72, 30   -- reward icons, one dad's column, one quest row
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"
local GOLD = { 1, 0.82, 0 }
local SAND = { 0.91, 0.85, 0.69 }
local DIM = { 0.73, 0.68, 0.59 }
local PILL = { done = { bg = { 0.106, 0.227, 0.07 }, fg = { 0.49, 1, 0.35 } },
               log = { bg = { 0.227, 0.165, 0.04 }, fg = GOLD }, none = { fg = { 0.55, 0.55, 0.55 } } }
local dun = { parts = {}, pills = {} }     -- head strip, quest box, state fields
-- a dark box with a thin edge as textures of the window (its text stays on top)
local function newBox()
    local b = { bg = frame:CreateTexture(nil, "BACKGROUND", nil, 1), edges = {} }
    b.bg:SetColorTexture(0.09, 0.067, 0.04, 1)
    dun.parts[#dun.parts + 1] = b.bg
    for i = 1, 4 do
        local e = frame:CreateTexture(nil, "BORDER")
        e:SetColorTexture(0.29, 0.23, 0.1, 1)
        b.edges[i] = e
        dun.parts[#dun.parts + 1] = e
    end
    return b
end
local function placeBox(b, x, y, w, h)
    b.bg:ClearAllPoints(); b.bg:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y); b.bg:SetSize(w, h)
    local e = b.edges
    e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y); e[1]:SetSize(w, 1)
    e[2]:ClearAllPoints(); e[2]:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(y + h - 1)); e[2]:SetSize(w, 1)
    e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y); e[3]:SetSize(1, h)
    e[4]:ClearAllPoints(); e[4]:SetPoint("TOPLEFT", frame, "TOPLEFT", x + w - 1, -y); e[4]:SetSize(1, h)
end
-- "dungeon" or "raid" for the texts of the page (decision 890)
local function kind(d) return d and d.raid and "raid" or "dungeon" end
local function kindOf(key) return kind(key and OMQ.DungeonByKey and OMQ:DungeonByKey(key)) end
R.Kind = kindOf

-- the dungeons the arrows switch between (decision 256): those of the check bar (my level), plus the open one
function R.Relevant()
    local level = UnitLevel and tonumber((UnitLevel("player"))) or 1
    local list = {}
    for _, d in ipairs(OMQ.DungeonsForLevel and OMQ:DungeonsForLevel(level) or {}) do
        if OMQ:BarIconOn("run", "d:" .. d.key) then list[#list + 1] = d end   -- switched off in the Bars tab (decision 922)
    end
    local cur, has = R.dungeon, false
    for _, d in ipairs(list) do if d.key == cur then has = true end end
    if cur and not has and OMQ.Dungeons then        -- opened with /omq ready <key>: keep it in its place
        local out = {}
        for _, d in ipairs(OMQ.Dungeons) do
            if d.key == cur then out[#out + 1] = d else
                for _, l in ipairs(list) do if l == d then out[#out + 1] = d end end
            end
        end
        list = out
    end
    return list
end

-- the previous (-1) or next (+1) relevant dungeon, wrapping around
function R:Neighbour(dir)
    local list = R.Relevant()
    if #list < 2 or not self.dungeon then return nil end
    for i, d in ipairs(list) do
        if d.key == self.dungeon then return list[(i - 1 + dir) % #list + 1] end
    end
    return list[1]
end

function R:Step(dir)
    local d = self:Neighbour(dir)
    if not d then return false end
    self.dungeon = d.key
    self:Ask()
    self:Render()
    return true
end

local function classColor(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function build()
    frame = CreateFrame("Frame", "OneMoreQuestReady", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetPoint("CENTER")
    frame:Hide()
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.059, 0.047, 0.035, 0.98)
    local border = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.54, 0.43, 0.17, 1)
    -- decision 1015: the head strip of the dungeon page
    dun.strip = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    dun.strip:SetPoint("TOPLEFT", 0, 0); dun.strip:SetPoint("TOPRIGHT", 0, 0); dun.strip:SetHeight(46)
    dun.strip:SetColorTexture(0.165, 0.125, 0.078, 1)
    dun.parts[#dun.parts + 1] = dun.strip
    dun.sub = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pcall(dun.sub.SetFont, dun.sub, "Fonts\\FRIZQT__.TTF", 11, "")
    dun.sub:SetTextColor(DIM[1], DIM[2], DIM[3])
    dun.parts[#dun.parts + 1] = dun.sub
    dun.qbox = newBox()
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestReady") end

    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText("Group Check")
    title:SetTextColor(0.89, 0.71, 0.29)
    dun.titleFont = { title:GetFont() }
    if type(dun.titleFont[1]) ~= "string" then dun.titleFont = nil end
    -- the entrance line: a click starts the arrow there (decisions 193 and 195; not on the dungeon name)
    entrance = CreateFrame("Button", nil, frame)
    entrance:SetHeight(18)
    entrance.text = entrance:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    entrance.text:SetPoint("LEFT")
    entrance.text:SetJustifyH("LEFT")
    pcall(entrance.text.SetFont, entrance.text, "Fonts\\FRIZQT__.TTF", 11, "")
    entrance:SetScript("OnClick", function() R:GuideToEntrance() end)
    entrance:SetScript("OnEnter", function(self) R:EntranceTip(self) end)
    entrance:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    entrance:Hide()
    local close = CreateFrame("Button", nil, frame)
    close:SetSize(16, 16)
    close:SetPoint("TOPRIGHT", -6, -6)
    local x = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    x:SetAllPoints()
    x:SetText("x")
    x:SetTextColor(0.7, 0.7, 0.75)
    close:SetScript("OnClick", function() frame:Hide() end)
    dun.close = close
    -- the Dungeon Run (476): every dungeon quest of this dungeon with its pre-quests on one way
    drunBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    drunBtn:SetSize(120, 22)
    drunBtn:SetText("Dungeon Run")
    drunBtn:SetScript("OnClick", function()
        local d = R.dungeon and OMQ:DungeonByKey(R.dungeon)
        if d and d.chain then R:OpenChain(d.chain); return end
        if R.dungeon and OMQ.QuestRunUI and OMQ.QuestRunUI.OpenDungeon then OMQ.QuestRunUI:OpenDungeon(R.dungeon) end
    end)
    drunBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local d = R.dungeon and OMQ:DungeonByKey(R.dungeon)
        if d and d.chain then
            GameTooltip:SetText("Attunement")
            GameTooltip:AddLine("Opens the Chain Run of the attunement quests for this raid", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
            return
        end
        GameTooltip:SetText("Dungeon Run")
        GameTooltip:AddLine("Leads you through every pre-quest and picks up all dungeon quests of this dungeon", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine("In a group every dad gets his own way", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    drunBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    drunBtn:Hide()
    -- arrows to the previous and next dungeon of my level (decision 256)
    local function arrow(dir)
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(24, 24)
        local base = dir < 0 and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
        b:SetNormalTexture(base .. "Up")
        b:SetPushedTexture(base .. "Down")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetScript("OnClick", function() R:Step(dir) end)
        b:SetScript("OnEnter", function(self)
            local d = R:Neighbour(dir)
            if not (GameTooltip and d) then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText((dir < 0 and "Previous: " or "Next: ") .. d.name)
            GameTooltip:AddLine("Level " .. d.min .. "-" .. d.max, 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b:Hide()
        return b
    end
    prevBtn = arrow(-1)
    prevBtn:SetPoint("TOPLEFT", PAD - 6, -(PAD - 6))
    nextBtn = arrow(1)
    nextBtn:SetPoint("TOPRIGHT", close, "TOPLEFT", -2, 4)

    cells = {}
    local heads = { "", "Dur", "Bags", "Drink", "Class item", "To entrance" }
    local xs = { 0, NAME_W, NAME_W + COL_W, NAME_W + COL_W * 2, NAME_W + COL_W * 3, NAME_W + COL_W * 3 + XCOL_W }
    for r = 0, 5 do
        cells[r] = {}
        for c = 1, 6 do
            local fs = frame:CreateFontString(nil, "OVERLAY", r == 0 and "GameFontNormalSmall" or "GameFontHighlightSmall")
            fs:SetPoint("TOPLEFT", PAD + xs[c], -(PAD + 22 + r * ROW_H))
            fs:SetWidth(c == 1 and NAME_W - 4 or (c == 5 and XCOL_W or (c == 6 and ENT_W or COL_W - 4)))
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            cells[r][c] = fs
            if r == 0 then fs:SetText(heads[c]); fs:SetTextColor(0.72, 0.63, 0.42) end
        end
    end
    footer = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footer:SetJustifyH("LEFT")
    if footer.SetWordWrap then footer:SetWordWrap(true) end
    footer:SetWidth(NAME_W + COL_W * 3 + XCOL_W)

    qhead = { name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), cols = {} }
    qhead.name:SetText("Dungeon quests")
    qhead.name:SetTextColor(0.72, 0.63, 0.42)
    qhead.name:SetJustifyH("LEFT")
    for c = 1, 5 do
        local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetWidth(QCOL_W - 4)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        qhead.cols[c] = fs
    end
    qcells = {}
    qbuttons = {}

    local acc = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 1 then return end
        acc = 0
        if GetTime() - asked >= REFRESH then R:Ask() end
        R:Render()
    end)
end

local function setCell(fs, text, color)
    fs:SetText(text)
    fs:SetTextColor(color[1], color[2], color[3])
end

----------------------------------------------------------------------
-- Dungeon entrance and quest starts (decision 193)
----------------------------------------------------------------------
local entCache = {}
local function entrancesOf(key)
    local list = OMQ.DungeonEntrances and OMQ.DungeonEntrances[key]
    if not list then return nil end
    if not entCache[key] then
        local out = {}
        for i, e in ipairs(list) do out[i] = { nil, nil, e[1], e[2], e[3], map = e[1] } end
        entCache[key] = out
    end
    return entCache[key]
end

local function zoneName(map)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or ("map " .. tostring(map))
end
R.ZoneName = zoneName

local function myWorld()
    if not UnitPosition then return nil end
    local a, b, _, inst = UnitPosition("player")
    if type(a) ~= "number" or isSecret(a) or isSecret(b) then return nil end
    return a, b, inst
end

-- the nearest entrance for a position: entrance, yards (nil when on another continent)
local function nearestEntrance(key, a, b, inst)
    local list = entrancesOf(key)
    if not list or not (OMQ.Guide and OMQ.Guide.WorldOf) then return nil end
    local best, bd, any
    for _, e in ipairs(list) do
        local w = OMQ.Guide.WorldOf(e)
        if w then
            any = any or e
            if a and w[3] == inst then
                local d = math.sqrt((w[1] - a) ^ 2 + (w[2] - b) ^ 2)
                if not bd or d < bd then best, bd = e, d end
            end
        end
    end
    return best or any, bd
end
R.NearestEntrance = nearestEntrance

-- distance of a row (me or a dad) to the entrance, as text
function R:EntranceText(r)
    local key = self.dungeon
    if not key or not entrancesOf(key) then return "-", GREY end
    local a, b, inst
    if r.isSelf then a, b, inst = myWorld()
    else
        local u = r.guid and OMQ.users[r.guid]
        local p = u and u.pos
        if p and (GetTime() - (p.at or 0)) < 30 then a, b, inst = p.a, p.b, p.inst end
    end
    if not a then return "-", GREY end
    local _, d = nearestEntrance(key, a, b, inst)
    if not d then return "other continent", GREY end
    return string.format("%d yd", math.floor(d + 0.5)), (d < 150) and GREEN or { 0.85, 0.85, 0.88 }
end

function R:GuideToEntrance()
    local key = self.dungeon
    local d = key and OMQ:DungeonByKey(key)
    if not d then return end
    local a, b, inst = myWorld()
    local e, dist = nearestEntrance(key, a, b, inst)
    if not e then OMQ:Print(d.name .. ": the entrance is not known yet"); return end
    if not dist then OMQ:Print(d.name .. ": the entrance is on another continent (" .. zoneName(e.map) .. ")"); return end
    local w = OMQ.Guide.WorldOf(e)
    OMQ.Guide:StartAt(d.name, w[1], w[2], w[3])         -- only for me: nothing is sent (decision 193)
    frame:Hide()                                         -- so the arrow can be seen (decision 195)
end

function R:EntranceTip(owner)
    if not GameTooltip then return end
    local key = self.dungeon
    if not key then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(kindOf(key) == "raid" and "Raid entrance" or "Dungeon entrance")
    local note = OMQ.DungeonEntranceNotes and OMQ.DungeonEntranceNotes[key]    -- how to get in (decision 254)
    if note then GameTooltip:AddLine(note, 0.93, 0.92, 0.89, true) end
    GameTooltip:AddLine("Click: arrow to the entrance (only for you)", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

-- the start of a quest for my faction: an entry of OMQ.QuestStarts may carry its own start for the Alliance (A) or the
-- Horde (H), e.g. the Sunken Temple circle quests
local function questStartOf(id)
    local st = OMQ.QuestStarts and OMQ.QuestStarts[id]
    if not st then return nil end
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    return (type(fac) == "string" and st[string.sub(fac, 1, 1)]) or st
end
-- where a dungeon quest starts: info table or nil
function R.QuestStart(q)
    local st = questStartOf(q.id)                    -- my faction's start where the two differ
    if not st then
        for _, alt in ipairs(q.alt or {}) do st = questStartOf(alt); if st then break end end
    end
    if not st then return nil end
    local giver = st[3]
    if GetLocale and GetLocale() == "deDE" and st[4] then giver = st[4] end
    return { root = st[1], rootName = st[2], giver = giver, map = st[5], x = st[6], y = st[7], kind = st[8],
             chain = st[1] ~= q.id }
end

-- the id of the quest as it is in my log (any of its ids), or nil
local function myLogId(q)
    local CQ = C_QuestLog
    if not (CQ and CQ.GetLogIndexForQuestID) then return nil end
    local ids = { q.id }
    for _, a in ipairs(q.alt or {}) do ids[#ids + 1] = a end
    for _, id in ipairs(ids) do
        local ok, idx = pcall(CQ.GetLogIndexForQuestID, id)
        if ok and idx then return id, idx end
    end
end

-- the quest log opens on this quest (several ways, whatever the client has)
function R.OpenQuestLog(qid, idx)
    if C_QuestLog and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, qid) end
    if QuestMapFrame_OpenToQuestDetails then
        if pcall(QuestMapFrame_OpenToQuestDetails, qid) then return true end
    end
    if QuestLog_OpenToQuest and idx then
        if pcall(QuestLog_OpenToQuest, idx) then return true end
    end
    if QuestLogFrame and ShowUIPanel then
        pcall(ShowUIPanel, QuestLogFrame)
        if QuestLog_SetSelection and idx then pcall(QuestLog_SetSelection, idx) end
        if QuestLog_Update then pcall(QuestLog_Update) end
        return true
    end
    if ToggleQuestLog then pcall(ToggleQuestLog); return true end
    return false
end

-- a click on a quest row: in my log -> the quest log; else -> an arrow to the (first) quest giver
function R:QuestClick(q)
    local qid, idx = myLogId(q)
    if qid then
        frame:Hide()
        R.OpenQuestLog(qid, idx)
        return "log"
    end
    local st = R.QuestStart(q)
    if st and st.kind == "inside" then
        OMQ:Print((q.name or "Quest") .. ": starts inside the " .. kindOf(self.dungeon) .. " (" .. (st.giver or "?") .. ")")
        return "none"
    end
    if not st or st.kind == "item" or not st.map or st.map == 0 then
        OMQ:Print((q.name or "Quest") .. ": " .. (st and "starts from an item - no quest giver to walk to" or "the quest giver is not known yet"))
        return "none"
    end
    local w = OMQ.Guide and OMQ.Guide.WorldOf({ nil, nil, st.map, st.x, st.y })
    local a, b, inst = myWorld()
    if not w then OMQ:Print("no position for " .. (st.giver or "the quest giver")); return "none" end
    if a and w[3] ~= inst then
        OMQ:Print((st.giver or "The quest giver") .. " is on another continent (" .. zoneName(st.map) .. ")")
        return "continent"
    end
    OMQ.Guide:StartAt(st.giver ~= "" and st.giver or (q.name or "Quest giver"), w[1], w[2], w[3])   -- only for me
    frame:Hide()                                         -- so the arrow can be seen (decision 195)
    if st.chain then OMQ:Print(string.format("%s starts with \"%s\" - arrow to %s", q.name or "The quest", st.rootName, st.giver)) end
    return "arrow"
end

-- one quest row of the dungeon page: name, start line (old look), state per dad, the clickable button (made once)
local function questRow(i)
    if qcells[i] then return end
    qcells[i] = {}
    for k = 1, 7 do
        local fs = frame:CreateFontString(nil, "OVERLAY", (k == 1) and "GameFontHighlight" or (k == 7 and "GameFontDisableSmall" or "GameFontHighlightSmall"))
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        fs:SetWidth((k == 1 or k == 7) and QNAME_W - 8 or QCOL_W - 4)
        qcells[i][k] = fs
    end
    local btn = CreateFrame("Button", nil, frame)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(1, 1, 1, 0.03)
    btn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    btn:SetScript("OnClick", function(self) if self.quest then R:QuestClick(self.quest) end end)
    btn:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.quest) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.title or self.quest.name)
        if myLogId(self.quest) then
            GameTooltip:AddLine("Click: open it in your quest log", 0.8, 0.8, 0.8)
        else
            local st = R.QuestStart(self.quest)
            if st and st.kind ~= "item" and st.map and st.map ~= 0 then
                GameTooltip:AddLine("Click: arrow to " .. st.giver .. " (" .. zoneName(st.map) .. "), only for you", 0.8, 0.8, 0.8)
                if st.chain then GameTooltip:AddLine("The chain starts with \"" .. st.rootName .. "\"", 0.89, 0.71, 0.29) end
            elseif st and st.kind == "inside" then
                GameTooltip:AddLine("Starts inside the " .. kindOf(R.dungeon) .. ": " .. st.giver, 0.6, 0.63, 0.68)
            elseif st then
                GameTooltip:AddLine("Starts from an item", 0.6, 0.63, 0.68)
            else
                GameTooltip:AddLine("Quest giver not known yet", 0.6, 0.63, 0.68)
            end
        end
        -- the item rewards with their item score (decision 279)
        if OMQ.LootPreview and OMQ.LootPreview.AddRewardLines then OMQ.LootPreview:AddRewardLines(GameTooltip, self.quest, self) end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    btn:EnableMouseWheel(true)
    btn:SetScript("OnMouseWheel", function(_, d) R:ScrollQuests(d) end)
    qbuttons[i] = btn
end

-- the parts of the plain Group Check (durability, bags, drinks, class item) and of the dungeon page (decision 1015) are
-- shown one at a time
local function setShown(x, on) if on then x:Show() else x:Hide() end end
local function showGroupPart(on)
    for r = 0, 5 do for c = 1, 6 do setShown(cells[r][c], on) end end
    setShown(footer, on)
    for _, t in ipairs(dun.parts) do setShown(t, not on) end
    if on then
        entrance:Hide()
        if drunBtn then drunBtn:Hide() end
        for i = 1, #qcells do for k = 1, 7 do qcells[i][k]:SetText("") end end
        for _, btn in ipairs(qbuttons) do btn:Hide() end
        for _, row in pairs(qicons) do for _, ic in ipairs(row) do ic:Hide() end end
        for _, row in pairs(dun.pills) do for _, p in pairs(row) do p:Hide() end end
        if qhead.rew then qhead.rew:SetText("") end
        qhead.name:SetText("")
        for c = 1, 5 do qhead.cols[c]:SetText("") end
        if OMQ.LootPreview then OMQ.LootPreview:Hide() end
        if OMQ.BossList then OMQ.BossList:Hide() end
        if dun.menu then dun.menu:Hide() end
        if dun.titleFont then pcall(title.SetFont, title, dun.titleFont[1], dun.titleFont[2], dun.titleFont[3] or "") end
        title:SetTextColor(0.89, 0.71, 0.29)
        dun.close:ClearAllPoints(); dun.close:SetPoint("TOPRIGHT", -6, -6)
        nextBtn:ClearAllPoints(); nextBtn:SetPoint("TOPRIGHT", dun.close, "TOPLEFT", -2, 4)
    end
end

-- the plain Group Check (no dungeon): every dad's durability, free bag slots, drinks, class item
function R:Render()
    if not frame or not frame:IsShown() then return end
    local rows = self:Rows()
    local d = self.dungeon and OMQ:DungeonByKey(self.dungeon)
    if d then return self:RenderDungeon(d, rows) end
    showGroupPart(true)
    local top = PAD + 22
    local xs = { 0, NAME_W, NAME_W + COL_W, NAME_W + COL_W * 2, NAME_W + COL_W * 3, NAME_W + COL_W * 3 + XCOL_W }
    for r = 0, 5 do
        for c = 1, 6 do
            local fs = cells[r][c]
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + xs[c], -(top + r * ROW_H))
            if c == 6 then fs:SetText("") end
        end
    end
    for i = 1, 5 do
        local c, r = cells[i], rows[i]
        if not r then
            for k = 1, 6 do c[k]:SetText("") end
        else
            c[1]:SetText(r.name or "?")
            c[1]:SetTextColor(classColor(r.class))
            local row = r.row
            if not row then
                setCell(c[2], r.state == "wait" and "..." or "no answer", GREY)
                for k = 3, 5 do c[k]:SetText("") end
            else
                setCell(c[2], row.dur and (row.dur .. "%") or "-", (row.dur and row.dur < LIMIT.dur) and RED or GREEN)
                setCell(c[3], row.free and tostring(row.free) or "-", (row.free and row.free < LIMIT.free) and RED or GREEN)
                if row.drink then
                    setCell(c[4], tostring(row.drink), row.drink < LIMIT.drink and RED or GREEN)
                else
                    setCell(c[4], "-", GREY)
                end
                if row.xkey and row.xcount then
                    setCell(c[5], row.xcount .. " " .. XLABEL[row.xkey], row.xcount < LIMIT[row.xkey] and RED or GREEN)
                else
                    setCell(c[5], "-", GREY)
                end
            end
            c[6]:SetText("")
        end
    end
    local n = math.max(1, math.min(#rows, 5))
    local y = top + (n + 1) * ROW_H + 4
    footer:ClearAllPoints()
    footer:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -y)
    local problems = self:Verdict(rows)
    if #problems == 0 then
        footer:SetText("Everybody is ready")
        footer:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    else
        footer:SetText(table.concat(problems, "\n"))
        footer:SetTextColor(RED[1], RED[2], RED[3])
    end
    local lines = math.max(1, #problems)
    local width = PAD * 2 + NAME_W + COL_W * 3 + XCOL_W
    title:SetText("Group Check")
    prevBtn:Hide()
    nextBtn:Hide()
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", PAD, -PAD)
    footer:SetWidth(width - PAD * 2)
    frame:SetSize(width, y + lines * 14 + PAD)
    R._size = { width, y + lines * 14 + PAD }
end

-- the entrance in the head strip: "Entrance: Tanaris, 312 yd" (a click = the arrow), else grey
function R:EntranceLine(d)
    local list = entrancesOf(d.key)
    if not list then return "Entrance not known yet", false end
    local a, b, inst = myWorld()
    local e, dist = nearestEntrance(d.key, a, b, inst)
    e = e or list[1]                                 -- no world position known: the first entrance
    local zone = zoneName(e.map)
    if dist then return string.format("Entrance: %s, %d yd", zone, math.floor(dist + 0.5)), true end
    return "Entrance: " .. zone .. " (other continent)", true
end

-- decision 1015 (MadDadVibe 2026-12-26): the dungeon page = bosses and quests only, in the look of the flip report.
-- Head strip: arrows to the previous / next dungeon, the name, level range, boss count and the entrance (click = arrow),
-- the Dungeon Run (or Attunement) button. Then the bosses (UI/BossList.lua: list left, the picked boss with 3D model and
-- whole loot right) and the dungeon quests with every dad's state, the same clicks as before (decision 193).
function R:RenderDungeon(d, rows)
    showGroupPart(false)
    local DW = R.DUNGEON_W
    local arrows = #R.Relevant() > 1
    setShown(prevBtn, arrows)
    setShown(nextBtn, arrows)
    prevBtn:ClearAllPoints(); prevBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -11)
    dun.close:ClearAllPoints(); dun.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -12)
    nextBtn:ClearAllPoints(); nextBtn:SetPoint("TOPRIGHT", dun.close, "TOPLEFT", -6, 1)
    pcall(title.SetFont, title, TITLE_FONT, 20, "")
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", arrows and 42 or 16, -8)
    title:SetText(d.name)
    -- decision 1016: the name opens the drop-down of all dungeons
    if not dun.pick then
        local b = CreateFrame("Button", nil, frame)
        b:SetHeight(26)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.arrow = b:CreateTexture(nil, "ARTWORK")
        b.arrow:SetSize(20, 20)
        b.arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        b:SetScript("OnClick", function() R:ToggleMenu() end)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Pick a dungeon")
            GameTooltip:AddLine("Every dungeon and raid, the ones of your level first", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        dun.pick = b
        dun.parts[#dun.parts + 1] = b
        frame:HookScript("OnHide", function() if dun.menu then dun.menu:Hide() end end)
    end
    local tw = (title.GetStringWidth and title:GetStringWidth()) or 200
    if type(tw) ~= "number" or tw <= 0 then tw = 200 end
    dun.pick:ClearAllPoints(); dun.pick:SetPoint("TOPLEFT", title, "TOPLEFT", -4, 3)
    dun.pick:SetWidth(tw + 30)
    dun.pick.arrow:ClearAllPoints(); dun.pick.arrow:SetPoint("LEFT", dun.pick, "LEFT", tw + 8, -1)
    dun.pick:Show()
    if dun.menu and dun.menu:IsShown() then R:ToggleMenu(true) end
    local bosses, rares = 0, 0
    for _, it in ipairs(OMQ.BossList and OMQ.BossList.Entries(d.key) or {}) do
        if it.rare then rares = rares + 1 else bosses = bosses + 1 end
    end
    local bits = { "Level " .. d.min .. "-" .. d.max }
    if bosses > 0 then bits[#bits + 1] = bosses .. (bosses == 1 and " boss" or " bosses") .. (rares > 0 and (", " .. rares .. (rares == 1 and " rare" or " rares")) or "") end
    dun.sub:SetText(table.concat(bits, "  ·  ") .. "  ·")
    dun.sub:ClearAllPoints(); dun.sub:SetPoint("TOPLEFT", frame, "TOPLEFT", arrows and 42 or 16, -31)
    local etext, known = self:EntranceLine(d)
    entrance.text:SetText(etext)
    if known then entrance.text:SetTextColor(SAND[1], SAND[2], SAND[3]) else entrance.text:SetTextColor(DIM[1], DIM[2], DIM[3]) end
    entrance:ClearAllPoints(); entrance:SetPoint("LEFT", dun.sub, "RIGHT", 4, 0)
    entrance:SetWidth(math.max(120, (entrance.text:GetStringWidth() or 200) + 4))
    entrance:Show()
    -- decision 890: a raid has no Dungeon Run; one with an attunement shows that button instead
    if drunBtn then
        drunBtn:ClearAllPoints()
        if (d.raid and d.chain and OMQ.ChainRunUI) or (not d.raid and OMQ.DungeonRun) then
            drunBtn:SetText(d.raid and "Attunement" or "Dungeon Run")
            drunBtn:SetPoint("TOPRIGHT", arrows and nextBtn or dun.close, "TOPLEFT", -8, -1)
            drunBtn:Show()
        else
            drunBtn:Hide()
        end
    end
    -- the bosses
    local LP = OMQ.LootPreview
    if LP then LP:Hide(); LP.loading = 0 end
    local y = 56
    if OMQ.BossList then y = y + OMQ.BossList:Render(frame, d.key, 16, y, DW - 32) + 10 end
    -- the quests
    local quests = OMQ:DungeonQuests(d, UnitFactionGroup and UnitFactionGroup("player")) or {}
    local nm = math.max(1, math.min(#rows, 5))
    local rewW = 0
    if LP and LP.RewardIDs then
        for _, q in ipairs(quests) do if LP.RewardIDs(q) then rewW = DREW_W; break end end
    end
    local qx = 30
    local qnameW = DW - 32 - 28 - rewW - nm * DCOL_W
    local key = d.key
    local maxOff = math.max(0, #quests - R.QROWS)
    local qoff = math.min(R.qoff[key] or 0, maxOff)
    R.qoff[key] = qoff
    R._qstate = { key = key, max = maxOff, n = #quests }
    local shownQ = math.min(#quests, R.QROWS)
    local qh = 40 + math.max(1, shownQ) * DROW_H + (maxOff > 0 and 20 or 6)
    placeBox(dun.qbox, 16, y, DW - 32, qh)
    qhead.name:ClearAllPoints(); qhead.name:SetPoint("TOPLEFT", frame, "TOPLEFT", qx, -(y + 10))
    pcall(qhead.name.SetFont, qhead.name, TITLE_FONT, 14, "")
    qhead.name:SetTextColor(SAND[1], SAND[2], SAND[3])
    local Kd = d.raid and "Raid" or "Dungeon"
    qhead.name:SetText(#quests > 0 and (Kd .. " quests") or ("No " .. kind(d) .. " quests known"))
    if rewW > 0 then
        if not qhead.rew then
            qhead.rew = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            qhead.rew:SetJustifyH("LEFT")
        end
        qhead.rew:ClearAllPoints()
        qhead.rew:SetPoint("TOPLEFT", frame, "TOPLEFT", qx + qnameW, -(y + 16))
        qhead.rew:SetText("Rewards")
        qhead.rew:SetTextColor(DIM[1], DIM[2], DIM[3])
    elseif qhead.rew then qhead.rew:SetText("") end
    for c = 1, 5 do
        local r = rows[c]
        qhead.cols[c]:ClearAllPoints()
        qhead.cols[c]:SetPoint("TOPLEFT", frame, "TOPLEFT", qx + qnameW + rewW + (c - 1) * DCOL_W, -(y + 16))
        qhead.cols[c]:SetText((c <= nm and #quests > 0 and r) and (r.name or "?") or "")
        if r then qhead.cols[c]:SetTextColor(classColor(r.class)) end
    end
    for i = 1, #qcells do for k = 1, 7 do qcells[i][k]:SetText("") end end
    for _, btn in ipairs(qbuttons) do btn:Hide() end
    for _, row in pairs(qicons) do for _, ic in ipairs(row) do ic:Hide() end end
    for _, row in pairs(dun.pills) do for _, p in pairs(row) do p:Hide() end end
    local rewLoading = 0
    if not dun.qmore then
        dun.qmore = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pcall(dun.qmore.SetFont, dun.qmore, "Fonts\\FRIZQT__.TTF", 10, "")
        dun.qmore:SetTextColor(DIM[1], DIM[2], DIM[3]); dun.qmore:SetJustifyH("RIGHT")
        dun.parts[#dun.parts + 1] = dun.qmore
        -- the wheel anywhere on the quest box scrolls (the quest buttons pass it on too)
        dun.qwheel = CreateFrame("Frame", nil, frame)
        dun.qwheel:EnableMouseWheel(true)
        dun.qwheel:SetScript("OnMouseWheel", function(_, dd) R:ScrollQuests(dd) end)
        dun.parts[#dun.parts + 1] = dun.qwheel
    end
    dun.qwheel:ClearAllPoints(); dun.qwheel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -y); dun.qwheel:SetSize(DW - 32, qh)
    if dun.qwheel.SetFrameLevel and frame.GetFrameLevel then pcall(dun.qwheel.SetFrameLevel, dun.qwheel, math.max(0, (frame:GetFrameLevel() or 1))) end
    dun.qwheel:Show()
    if maxOff > 0 then
        dun.qmore:ClearAllPoints(); dun.qmore:SetPoint("TOPRIGHT", frame, "TOPLEFT", 16 + DW - 32 - 14, -(y + qh - 18))
        dun.qmore:SetText(string.format("%d-%d of %d  (mouse wheel)", qoff + 1, qoff + shownQ, #quests))
        dun.qmore:Show()
    else
        dun.qmore:SetText(""); dun.qmore:Hide()
    end
    for i = 1, shownQ do
        local q = quests[qoff + i]
        questRow(i)
        local yy = y + 34 + (i - 1) * DROW_H
        local title_ = q.name
        if C_QuestLog and C_QuestLog.GetTitleForQuestID then
            local ok, t = pcall(C_QuestLog.GetTitleForQuestID, q.id)
            if ok and type(t) == "string" and t ~= "" and not isSecret(t) then title_ = t end
        end
        local btn = qbuttons[i]
        btn.quest, btn.title = q, title_
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", qx - 6, -yy)
        btn:SetSize(qnameW, DROW_H - 1)               -- only the quest, not the dads' columns (decision 195)
        btn:Show()
        local nfs = qcells[i][1]
        nfs:ClearAllPoints()
        nfs:SetPoint("TOPLEFT", frame, "TOPLEFT", qx, -(yy + 8))
        nfs:SetWidth(qnameW - 12)
        nfs:SetText(title_ .. "  |cffbab097" .. (q.level or "?") .. "|r")
        nfs:SetTextColor(0.94, 0.92, 0.89)
        -- the item rewards as icons: hover shows the game's item tooltip (fix 490)
        if rewW > 0 then
            local icons, loading = LP.RewardIcons(q)
            rewLoading = rewLoading + (loading or 0)
            qicons[i] = qicons[i] or {}
            for k = 1, math.min(#icons, 5) do
                local ic = qicons[i][k] or LP.MakeRewardIcon(frame)
                qicons[i][k] = ic
                LP.SetRewardIcon(ic, icons[k])
                ic:ClearAllPoints()
                ic:SetPoint("TOPLEFT", frame, "TOPLEFT", qx + qnameW + (k - 1) * LP.REWARD_STEP, -(yy + 4))
                ic:Show()
            end
        end
        -- every dad's state as a small coloured field: Done (green), In log (gold), - (nothing)
        dun.pills[i] = dun.pills[i] or {}
        for c = 1, nm do
            local stt = self:QuestState(rows[c], q)
            local fs = qcells[i][c + 1]
            local cx = qx + qnameW + rewW + (c - 1) * DCOL_W
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", frame, "TOPLEFT", cx + 7, -(yy + 9))
            fs:SetWidth(DCOL_W - 14)
            local pill = dun.pills[i][c]
            if not pill then pill = frame:CreateTexture(nil, "ARTWORK"); dun.pills[i][c] = pill end
            pill:ClearAllPoints()
            pill:SetPoint("TOPLEFT", frame, "TOPLEFT", cx, -(yy + 6))
            local look = stt and PILL[stt]
            if look and look.bg then
                pill:SetSize(DCOL_W - 12, 17)
                pill:SetColorTexture(look.bg[1], look.bg[2], look.bg[3], 1)
                pill:Show()
            else pill:Hide() end
            if stt then
                fs:SetText(STATE_TEXT[stt][1])
                local fc = look and look.fg or STATE_TEXT[stt][2]
                fs:SetTextColor(fc[1], fc[2], fc[3])
            else
                fs:SetText(rows[c].state == "wait" and "..." or "?")
                fs:SetTextColor(GREY[1], GREY[2], GREY[3])
            end
        end
    end
    if LP then LP.rewardLoading = rewLoading end
    frame:SetSize(DW, y + qh + 16)
    R._size = { DW, y + qh + 16 }
end
R._DungeonRunButton = function() return drunBtn end
R._Dun = function() return dun end

-- the mouse wheel on the quest box: +1 = up
function R:ScrollQuests(delta)
    local st = R._qstate
    if not st then return end
    R.qoff[st.key] = math.max(0, math.min(st.max, (R.qoff[st.key] or 0) - (delta or 0)))
    self:Render()
end

----------------------------------------------------------------------
-- decision 1016: the dungeon name in the head strip is a drop-down; it lists every dungeon and raid, the ones of my
-- level first ("For your level", like the check bar), then all the others by level, then the raids. A click opens it.
----------------------------------------------------------------------
R.MENU_ROW = 18
function R.MenuEntries()
    local level = UnitLevel and tonumber((UnitLevel("player"))) or 1
    local mine, seen = {}, {}
    for _, d in ipairs(OMQ.DungeonsForLevel and OMQ:DungeonsForLevel(level) or {}) do
        if not d.raid then mine[#mine + 1] = d; seen[d.key] = true end
    end
    local others, raids = {}, {}
    for _, d in ipairs(OMQ.Dungeons or {}) do
        if d.raid then raids[#raids + 1] = d
        elseif not seen[d.key] then others[#others + 1] = d end
    end
    local function byLevel(a, b) if a.min ~= b.min then return a.min < b.min end return a.name < b.name end
    table.sort(mine, byLevel); table.sort(others, byLevel)
    local out = {}
    local function group(head, list)
        if #list == 0 then return end
        out[#out + 1] = { head = head }
        for _, d in ipairs(list) do out[#out + 1] = { d = d } end
    end
    group("For your level", mine)
    group("Other dungeons", others)
    group("Raids", raids)
    return out
end

local function buildMenu()
    local m = CreateFrame("Frame", nil, frame)
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:EnableMouse(true)
    m.bg = m:CreateTexture(nil, "BACKGROUND"); m.bg:SetAllPoints(); m.bg:SetColorTexture(0.09, 0.067, 0.04, 0.98)
    m.edge = m:CreateTexture(nil, "BACKGROUND", nil, -1)
    m.edge:SetPoint("TOPLEFT", -1, 1); m.edge:SetPoint("BOTTOMRIGHT", 1, -1); m.edge:SetColorTexture(0.54, 0.43, 0.17, 1)
    m.rows, m.heads = {}, {}
    m:Hide()
    dun.menu = m
    return m
end

function R:ToggleMenu(show)
    local m = dun.menu or buildMenu()
    if show == nil then show = not m:IsShown() end
    if not show then m:Hide(); return false end
    local list = R.MenuEntries()
    local W_, RH = 300, R.MENU_ROW
    local nr, nh = 0, 0
    for i, it in ipairs(list) do
        local yy = 6 + (i - 1) * RH
        if it.head then
            nh = nh + 1
            local h = m.heads[nh]
            if not h then
                h = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                pcall(h.SetFont, h, TITLE_FONT, 13, "")
                h:SetTextColor(DIM[1], DIM[2], DIM[3]); h:SetJustifyH("LEFT")
                m.heads[nh] = h
            end
            h:ClearAllPoints(); h:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -(yy + 2)); h:SetText(it.head); h:Show()
        else
            nr = nr + 1
            local r = m.rows[nr]
            if not r then
                r = CreateFrame("Button", nil, m)
                r:SetSize(W_ - 8, RH)
                r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r, "LEFT", 14, 0); r.name:SetJustifyH("LEFT")
                pcall(r.name.SetFont, r.name, "Fonts\\FRIZQT__.TTF", 11, "")
                r.lvl = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.lvl:SetPoint("RIGHT", r, "RIGHT", -8, 0); r.lvl:SetJustifyH("RIGHT")
                pcall(r.lvl.SetFont, r.lvl, "Fonts\\FRIZQT__.TTF", 10, "")
                r.lvl:SetTextColor(DIM[1], DIM[2], DIM[3])
                r:SetScript("OnClick", function(self) R:PickDungeon(self.omqKey) end)
                m.rows[nr] = r
            end
            r.omqKey = it.d.key
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -yy)
            r.name:SetText(it.d.name)
            local c = (it.d.key == R.dungeon) and GOLD or SAND
            r.name:SetTextColor(c[1], c[2], c[3])
            r.lvl:SetText(it.d.min == it.d.max and ("Level " .. it.d.min) or ("Level " .. it.d.min .. "-" .. it.d.max))
            r:Show()
        end
    end
    for i = nr + 1, #m.rows do m.rows[i]:Hide() end
    for i = nh + 1, #m.heads do m.heads[i]:Hide() end
    m:SetSize(W_, 12 + #list * RH)
    m:ClearAllPoints(); m:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -44)
    m:Show()
    R._menu = list
    return true
end

function R:PickDungeon(key)
    if dun.menu then dun.menu:Hide() end
    if not (key and OMQ:DungeonByKey(key)) then return false end
    self.dungeon = key
    self:Ask()
    self:Render()
    return true
end

-- decision 890: the attunement of a raid is a Chain Run (Onyxia: Data/AttunementChains.lua "onyxia")
function R:OpenChain(key)
    local UI = OMQ.ChainRunUI
    if not (UI and UI.Open and key) then return false end
    if frame then frame:Hide() end
    UI:Open()
    if UI.Pick then UI:Pick(key) end
    return true
end
function R:Frame() return frame end
R._QuestButtons = function() return qbuttons end
R._RewardIcons = function() return qicons end

function R:Open(dungeonKey)
    if not frame then build() end
    self.dungeon = (type(dungeonKey) == "string" and OMQ:DungeonByKey(dungeonKey)) and dungeonKey or nil
    if self.dungeon and OMQ.Unlock and not OMQ.Unlock:Has("dungeon") then self.dungeon = nil end   -- dungeon checks from level 13
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:Show()
    self:Ask()
    self:Render()
end

-- the same button closes the window, another one switches it
function R:Toggle(dungeonKey)
    local key = type(dungeonKey) == "string" and dungeonKey or nil
    if key and OMQ.Unlock and not OMQ.Unlock:Has("dungeon") then key = nil end
    if frame and frame:IsShown() and self.dungeon == key then frame:Hide() else self:Open(key) end
end

OMQ:On("USER_UPDATED", function() if frame and frame:IsShown() then R:Render() end end)

OMQ:RegisterCommand("ready", function(arg)
    local key = arg and arg:match("^%s*(%S+)")
    if key and not OMQ:DungeonByKey(key) then
        local keys = {}
        for _, d in ipairs(OMQ.Dungeons) do keys[#keys + 1] = d.key end
        OMQ:Print("Unknown dungeon. Keys: " .. table.concat(keys, ", "))
        return
    end
    R:Toggle(key)
end, "Group Check [dungeon key]: durability, bags, drinks, class items and dungeon quests of the group")

----------------------------------------------------------------------
-- /omq dungeons: what the game says about dungeon level ranges (read only, decision 143)
----------------------------------------------------------------------
OMQ:RegisterCommand("dungeons", function()
    local out = { "One More Quest: dungeon list of the game (GetLFGDungeonInfo), compared with Data/DungeonQuests.lua" }
    local function clean(v)
        local t = tostring(v):gsub("[%c|]", " ")
        return t
    end
    if not GetLFGDungeonInfo then
        out[#out + 1] = "GetLFGDungeonInfo does not exist on this client"
    else
        local found = 0
        for id = 1, 3000 do
            local ok, name, typeID, subtype, minL, maxL, recL, minRec, maxRec = pcall(GetLFGDungeonInfo, id)
            if ok and type(name) == "string" and name ~= "" and (typeID == 1 or typeID == nil or typeID == 2) then
                found = found + 1
                out[#out + 1] = string.format("id %d | %s | type %s sub %s | level %s-%s | rec %s (%s-%s)", id, clean(name),
                    clean(typeID), clean(subtype), clean(minL), clean(maxL), clean(recL), clean(minRec), clean(maxRec))
            end
        end
        out[#out + 1] = "entries: " .. found
    end
    out[#out + 1] = "-- addon database"
    for _, d in ipairs(OMQ.Dungeons) do
        out[#out + 1] = string.format("%s | %s | %d-%d | %d quests", d.key, d.name, d.min, d.max, #d.quests)
    end
    out[#out + 1] = "-- end. Please send this whole report (Ctrl+A, Ctrl+C in the window)."
    OMQ.debugReport = true
    local ok, e = pcall(OMQ.ShowReport, OMQ, out)
    OMQ.debugReport = nil
    if not ok then for _, l in ipairs(out) do print(l) end end
end, "report: dungeon names and level ranges as the game lists them")
