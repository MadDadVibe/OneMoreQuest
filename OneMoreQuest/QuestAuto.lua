-- One More Quest: quests at the NPC (decision 305), three switches in the AUTOMATIONS tab (was VENDOR), all on by default.
--   Accept: a quest giver's quests are accepted, one after the other, unless they are grey (trivial) for me.
--   Turn in: finished quests are handed in; the reward is taken when there is nothing to choose.
--   Reward hint: with a choice of rewards the best one for me (item score, LootPreview.Gain) gets a gold
--     frame, its tooltip says why (gain, or "sells for most" when none is an upgrade), and it is preselected
--     in the window (decision 308) - "Complete Quest" takes it unless I click another one.
-- Holding Shift while talking to the NPC switches all of it off for that conversation.
-- Repeatable, daily and weekly quests (cloth donations, reputation hand-ins) are never taken, handed in or
-- rewarded on their own: they cost items each time and would run in a loop (review H2). The dad clicks them.
-- Alt loop (fix 908): with Alt held when a quest giver is clicked, its repeatable (blue) quests are taken and handed
-- in again and again, as before review H2. A blue quest that cannot be done any more (items or money short, or the
-- game says no) is skipped and the next one runs. The loop belongs to that NPC and ends with Shift, another NPC or
-- LOOP_IDLE seconds without a quest window. What each blue quest asks for is learned in its progress window.
-- A blue quest that does not go leaves its window open for the dad to close (fix 943).
-- Quests shared by a dad are left to QuestSync (decision 128).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local QA = {}
OMQ.QuestAuto = QA

local function isSecret(v) return issecretvalue and issecretvalue(v) end
function QA.On(part)
    local o = OMQ.db and OMQ.db.options and OMQ.db.options.qol
    return OMQ:Master("vendor") and (not o or o[part] ~= false)
end
local function paused() return IsShiftKeyDown and IsShiftKeyDown() and true or false end
local function fromPlayer()
    -- a quest shared by a player: the "npc" unit is that player
    return UnitIsPlayer and UnitExists and UnitExists("npc") and UnitIsPlayer("npc") and true or false
end
local function level() return UnitLevel and tonumber((UnitLevel("player"))) or 1 end

-- repeatable, daily or weekly (review H2): the NPC list's flags, remembered per quest id for the quest window
local repeatables = {}
local function flagged(repeatable, frequency)
    if isSecret(repeatable) or isSecret(frequency) then return true end      -- unknown: the safe side
    if repeatable == true or repeatable == 1 then return true end
    local f = tonumber(frequency)
    return f ~= nil and f > 0
end
function QA.Repeatable(questID, repeatable, frequency)
    if flagged(repeatable, frequency) then
        if questID and not isSecret(questID) then repeatables[questID] = true end
        return true
    end
    if questID and not isSecret(questID) then
        if repeatables[questID] then return true end
        local CQ = C_QuestLog
        if CQ and CQ.IsRepeatableQuest then
            local ok, r = pcall(CQ.IsRepeatableQuest, questID)
            if ok and r and not isSecret(r) then return true end
        end
    end
    return false
end
-- the quest window that is open now: daily/weekly from the game, else what the NPC list said about it
function QA.WindowRepeatable()
    for _, f in ipairs({ QuestIsDaily, QuestIsWeekly }) do
        local ok, v = pcall(f)
        if ok and v and not isSecret(v) then return true end
    end
    local id = GetQuestID and GetQuestID()
    if isSecret(id) then return true end
    return QA.Repeatable(id ~= 0 and id or nil)
end
function QA._ResetRepeatables() repeatables = {} end

----------------------------------------------------------------------
-- Alt loop (fix 908)
----------------------------------------------------------------------
QA.LOOP_IDLE = 10
local loop
local function altDown() return IsAltKeyDown and IsAltKeyDown() and true or false end
local function npcGUID()
    local g = UnitGUID and UnitGUID("npc")
    if g == nil or isSecret(g) then return nil end
    return g
end
local function now() return GetTime and GetTime() or 0 end
-- the loop that runs now, or nil (another NPC or too long without a quest window ends it)
function QA.Looping()
    if not loop then return nil end
    local g = npcGUID()
    if now() - loop.last > QA.LOOP_IDLE or (g and loop.guid and g ~= loop.guid) then loop = nil end
    return loop
end
-- every list and quest window of an NPC: Alt starts (or keeps) the loop, Shift stops it
local log
local function touchLoop()
    if paused() or not OMQ:Master("vendor") then if loop and log then log("loop ended (Shift or switched off)") end; loop = nil; return end
    local l = QA.Looping()
    if altDown() then
        if not l then l = { guid = npcGUID(), failed = {} }; loop = l; if log then log("loop started at %s", tostring(l.guid)) end end
    end
    if l then l.last = now() end
end
function QA._StopLoop() loop = nil end
-- a quest is known by its id and by its title: the list and the quest window do not always give both (fix 910)
local function keys(id, title)
    local out = {}
    if id and not isSecret(id) and id ~= 0 then out[#out + 1] = id end
    if title and not isSecret(title) and title ~= "" then out[#out + 1] = "t:" .. title end
    return out
end
local function itemCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return nil end
    local ok, n = pcall(f, id)
    if not ok or isSecret(n) then return nil end
    return tonumber(n)
end
-- what a blue quest asks for, learned in its progress window: { {itemID, count}, ..., money = copper }
local function needsStore()
    local db = OMQ.db
    if not db then return {} end
    db.repeatNeeds = db.repeatNeeds or {}
    return db.repeatNeeds
end
function QA.LearnNeeds(id, title)
    local ks = keys(id, title)
    if #ks == 0 then return end
    local need = {}
    for i = 1, (GetNumQuestItems and GetNumQuestItems() or 0) do
        local link = GetQuestItemLink and GetQuestItemLink("required", i)
        local n = GetQuestItemInfo and select(3, GetQuestItemInfo("required", i))
        local item = link and not isSecret(link) and tonumber(tostring(link):match("item:(%d+)"))
        if item and tonumber(n) then need[#need + 1] = { item, tonumber(n) } end
    end
    local money = GetQuestMoneyToGet and GetQuestMoneyToGet()
    if tonumber(money) and tonumber(money) > 0 then need.money = tonumber(money) end
    local st = needsStore()
    for _, k in ipairs(ks) do st[k] = need end
    return need
end
local function enough(need)
    for _, n in ipairs(need) do
        local have = itemCount(n[1])
        if have and have < n[2] then return false end
    end
    if need.money and GetMoney and (GetMoney() or 0) < need.money then return false end
    return true
end
-- a blue quest that did not go stays skipped for BLOCK_TIME seconds, also in the next Alt loop, unless what it
-- asks for is in the bags again (fix 910)
QA.BLOCK_TIME = 300
local blocked = {}
function QA.Block(id, title, need)
    for _, k in ipairs(keys(id, title)) do blocked[k] = { t = now(), need = need } end
end
local function isBlocked(k)
    local b = blocked[k]
    if not b then return false end
    if now() - b.t > QA.BLOCK_TIME then blocked[k] = nil; return false end
    if b.need and #b.need > 0 and enough(b.need) then blocked[k] = nil; return false end
    return true
end
function QA._ResetBlocked() blocked = {} end
-- can the blue quest be done once more? unknown quests are tried
function QA.CanDo(id, title)
    local st = needsStore()
    for _, k in ipairs(keys(id, title)) do
        if isBlocked(k) then return false end
        local need = st[k]
        if need then return enough(need) end
    end
    return true
end
-- the loop's own log (fix 912): /omq bluelog shows what the lists and quest windows said
QA.LOG_MAX = 120
QA.log = {}
function log(fmt, ...)
    local ok, line = pcall(string.format, fmt, ...)
    QA.log[#QA.log + 1] = string.format("%.1f ", now()) .. (ok and line or fmt)
    while #QA.log > QA.LOG_MAX do table.remove(QA.log, 1) end
end
QA._log = log
local function show(v) if isSecret(v) then return "?" end return tostring(v) end
-- in the loop: a hand-in first (blue or not), then a blue quest to take, then a normal one. Everything the loop
-- skips (did not go, items short) is skipped for hand-ins of any kind: the game does not always flag the blue
-- ones as repeatable (fix 912)
function QA.ChooseLoop(avail, active, failed)
    failed = failed or {}
    local function skip(q)
        for _, k in ipairs(keys(q.id, q.title)) do if failed[k] then return true end end
        return not QA.CanDo(q.id, q.title)
    end
    for _, q in ipairs(active) do
        if q.complete and (q.rep or QA.On("autoTurnIn")) and not skip(q) then return q, "turnin" end
    end
    for _, q in ipairs(avail) do
        if q.rep and not skip(q) then return q, "accept" end
    end
    if QA.On("autoAccept") then
        for _, q in ipairs(avail) do
            if not q.rep and not skip(q) and not QA.Trivial(q.id, q.trivial) then return q, "accept" end
        end
    end
end
-- the quest window belongs to the loop: a blue quest, or the one the loop just picked from the list
local function loopWindow()
    local l = QA.Looping()
    if not l or paused() then return nil end
    -- every window the loop opened from the list belongs to it, flagged blue or not (fix 912)
    if QA.WindowRepeatable() or (l.blueAt and now() - l.blueAt <= QA.LOOP_IDLE) then return l end
end
local function windowTitle()
    local t = GetTitleText and GetTitleText()
    if isSecret(t) then return nil end
    return t
end

-- grey for me? the game says it (isTrivial); else the quest level from the data against the green range
function QA.Trivial(questID, flag)
    if flag ~= nil then return flag and true or false end
    local CQ = C_QuestLog
    if questID and CQ and CQ.IsQuestTrivial then
        local ok, t = pcall(CQ.IsQuestTrivial, questID)
        if ok and t ~= nil and not isSecret(t) then return t and true or false end
    end
    local d = questID and OMQ.QuestPlaces and OMQ.QuestPlaces[questID]
    local NQ = OMQ.NextQuest
    if d and d[3] and d[3] > 0 and NQ and NQ.GreyBelow then return d[3] < NQ.GreyBelow(level()) end
    return false
end

----------------------------------------------------------------------
-- The NPC's list: gossip (modern API, then the old one) and the quest greeting
----------------------------------------------------------------------
local function gossipLists()
    local G = C_GossipInfo
    local avail, active = {}, {}
    if G and G.GetAvailableQuests then
        for _, q in ipairs(G.GetAvailableQuests() or {}) do
            avail[#avail + 1] = { id = q.questID, title = q.title, trivial = q.isTrivial, rep = QA.Repeatable(q.questID, q.repeatable, q.frequency),
                pick = function() G.SelectAvailableQuest(q.questID) end }
        end
        for _, q in ipairs(G.GetActiveQuests and G.GetActiveQuests() or {}) do
            active[#active + 1] = { id = q.questID, title = q.title, complete = q.isComplete, rep = QA.Repeatable(q.questID, q.repeatable, q.frequency),
                pick = function() G.SelectActiveQuest(q.questID) end }
        end
        return avail, active
    end
    -- old API: GetGossipAvailableQuests returns 7 values per quest (title, level, trivial, frequency, repeatable, legendary, ignored)
    if GetNumGossipAvailableQuests and SelectGossipAvailableQuest then
        local t = { GetGossipAvailableQuests() }
        for i = 1, GetNumGossipAvailableQuests() do
            local trivial = t[(i - 1) * 7 + 3]
            local rep = flagged(t[(i - 1) * 7 + 5], t[(i - 1) * 7 + 4])
            avail[#avail + 1] = { title = t[(i - 1) * 7 + 1], trivial = trivial, rep = rep, pick = function() SelectGossipAvailableQuest(i) end }
        end
        local a = { GetGossipActiveQuests and GetGossipActiveQuests() or nil }
        for i = 1, (GetNumGossipActiveQuests and GetNumGossipActiveQuests() or 0) do
            -- the old active list has no repeatable flag: hand-ins of this API are left to the dad
            local complete = a[(i - 1) * 6 + 4]
            active[#active + 1] = { title = a[(i - 1) * 6 + 1], complete = complete, rep = true, pick = function() SelectGossipActiveQuest(i) end }
        end
    end
    return avail, active
end
local function greetingLists()
    local avail, active = {}, {}
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        local isTrivial, frequency, isRepeatable, _, qid
        if GetAvailableQuestInfo then isTrivial, frequency, isRepeatable, _, qid = GetAvailableQuestInfo(i) end
        avail[#avail + 1] = { id = qid, title = GetAvailableTitle and GetAvailableTitle(i), trivial = isTrivial,
            rep = QA.Repeatable(qid, isRepeatable, frequency), pick = function() SelectAvailableQuest(i) end }
    end
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
        local title, complete = GetActiveTitle(i)
        local qid = GetActiveQuestID and GetActiveQuestID(i)
        if isSecret(qid) then qid = nil end
        -- without a quest id the greeting cannot tell a repeatable hand-in: left to the dad
        active[#active + 1] = { id = qid, title = title, complete = complete, rep = (not qid) or QA.Repeatable(qid),
            pick = function() SelectActiveQuest(i) end }
    end
    return avail, active
end

-- first a finished quest to hand in, then a quest to take
function QA.Choose(avail, active)
    if QA.On("autoTurnIn") then
        for _, q in ipairs(active) do if q.complete and not q.rep then return q, "turnin" end end
    end
    if QA.On("autoAccept") then
        for _, q in ipairs(avail) do if not q.rep and not QA.Trivial(q.id, q.trivial) then return q, "accept" end end
    end
end
-- a quest that cannot be taken (full log) would come back again and again: at most PICKS picks in a row
-- within PICK_WINDOW seconds, then the dad does it by hand
QA.PICKS, QA.PICK_WINDOW = 12, 10
local picks = {}
local function mayPick()
    local now = GetTime()
    for i = #picks, 1, -1 do if now - picks[i] > QA.PICK_WINDOW then table.remove(picks, i) end end
    if #picks >= QA.PICKS then return false end
    picks[#picks + 1] = now
    return true
end
local function onList(lists)
    touchLoop()
    if paused() then return end
    local avail, active = lists()
    local l = QA.Looping()
    local q
    local kind
    if l then
        q, kind = QA.ChooseLoop(avail, active, l.failed)
        if not q then log("list: %d to take, %d in log - nothing left for the loop", #avail, #active) end
    else q = QA.Choose(avail, active) end
    if q and not l then log("auto pick %s '%s'", show(q.id), show(q.title)) end
    if q and mayPick() then
        -- a blue pick of the loop: its quest window counts as blue even when the game gives it no id
        if l then
            l.blueAt = now()
            l.pickedId, l.pickedTitle = q.id, q.title
            log("pick %s %s '%s' rep=%s complete=%s", kind or "?", show(q.id), show(q.title), show(q.rep), show(q.complete))
        end
        q.pick()
    end
end

----------------------------------------------------------------------
-- The quest window
----------------------------------------------------------------------
local function onDetail()
    touchLoop()
    if paused() or fromPlayer() then return end
    if loopWindow() then
        log("detail %s '%s' accept", show(GetQuestID and GetQuestID()), show(windowTitle()))
        if not (QuestGetAutoAccept and QuestGetAutoAccept()) then AcceptQuest() end
        return
    end
    if not QA.On("autoAccept") then return end
    local id = GetQuestID and GetQuestID()
    if QA.Trivial(id) then return end
    if QuestGetAutoAccept and QuestGetAutoAccept() then return end    -- the game takes it itself
    if QA.WindowRepeatable() then return end
    AcceptQuest()
end
local function onProgress()
    touchLoop()
    local l = loopWindow()
    if l then
        local id = GetQuestID and GetQuestID()
        if isSecret(id) then id = nil end
        local title = windowTitle()
        -- the picked list entry knows the id and title the list gave: both are marked (fix 910)
        local pid, ptitle
        if l.blueAt then pid, ptitle = l.pickedId, l.pickedTitle end
        local need = QA.LearnNeeds(id, title)
        if pid or ptitle then QA.LearnNeeds(pid, ptitle) end
        local can = IsQuestCompletable and IsQuestCompletable()
        log("progress %s '%s' (picked %s) completable=%s", show(id), show(title), show(pid), show(can))
        if can then CompleteQuest(); return end
        -- this blue quest does not go any more: skipped from now on, the next one runs
        for _, k in ipairs(keys(id, title)) do l.failed[k] = true end
        for _, k in ipairs(keys(pid, ptitle)) do l.failed[k] = true end
        QA.Block(id, title, need); QA.Block(pid, ptitle, need)
        l.blueAt, l.pickedId, l.pickedTitle = nil, nil, nil
        -- the window stays open (fix 943): closing it from the addon left the talk open for the game, the NPC took
        -- no click until I walked away. Closed by hand (Esc, Goodbye) the next click on him goes on with the next
        OMQ:Print((title or "This quest") .. " cannot be handed in any more - close the window (Esc) and Alt-click the NPC again for the next one.")
        return
    end
    if paused() or not QA.On("autoTurnIn") or QA.WindowRepeatable() then return end
    if IsQuestCompletable and IsQuestCompletable() then CompleteQuest() end
end

-- the best reward: { index, gain } by score, else by vendor price; gear my class cannot wear or wield
-- (armour type, weapon type, mail and plate from level 40) is never the upgrade (decision 429)
local hint
function QA.BestReward(n, getLink)
    getLink = getLink or function(i) return GetQuestItemLink and GetQuestItemLink("choice", i) end
    local LP = OMQ.LootPreview
    local S = OMQ.Score
    local class = S and S.MyClass and S.MyClass()
    local level = (UnitLevel and UnitLevel("player")) or 1
    local bestI, bestG, bestP, bestPI
    for i = 1, n do
        local link = getLink(i)
        if link and not isSecret(link) then
            local equipLoc
            if C_Item and C_Item.GetItemInfoInstant then equipLoc = select(4, C_Item.GetItemInfoInstant(link)) end
            local g
            local usable = true
            if S and S.CanUse and class then
                local ok, can = pcall(S.CanUse, link, class, level)
                usable = not ok or can ~= false
            end
            if usable and LP and LP.Gain and equipLoc and equipLoc ~= "" then
                local ok, v = pcall(LP.Gain, link, equipLoc)
                g = ok and v or nil
            end
            if g and g > 0 and (not bestG or g > bestG) then bestI, bestG = i, g end
            local price = 0
            if C_Item and C_Item.GetItemInfo then price = select(11, C_Item.GetItemInfo(link)) or 0 end
            local qty
            if GetQuestItemInfo then qty = select(3, GetQuestItemInfo("choice", i)) end
            price = price * (tonumber(qty) or 1)
            if not bestP or price > bestP then bestP, bestPI = price, i end
        end
    end
    if bestI then return bestI, "upgrade", bestG end
    if bestPI then return bestPI, "gold", bestP end
end

local function rewardButton(i)
    local f = _G.QuestInfoRewardsFrame
    if f and f.RewardButtons and f.RewardButtons[i] then return f.RewardButtons[i] end
    return _G["QuestInfoRewardsFrameQuestInfoItem" .. i] or _G["QuestInfoItem" .. i]
end
local function showHint(i, kind, value)
    local b = rewardButton(i)
    if not b then return end
    if not hint then
        hint = CreateFrame("Frame", nil, UIParent)
        hint.edge = {}
        for k = 1, 4 do
            local t = hint:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(0.95, 0.78, 0.25, 1)
            hint.edge[k] = t
        end
        hint.edge[1]:SetPoint("TOPLEFT"); hint.edge[1]:SetPoint("TOPRIGHT"); hint.edge[1]:SetHeight(2)
        hint.edge[2]:SetPoint("BOTTOMLEFT"); hint.edge[2]:SetPoint("BOTTOMRIGHT"); hint.edge[2]:SetHeight(2)
        hint.edge[3]:SetPoint("TOPLEFT"); hint.edge[3]:SetPoint("BOTTOMLEFT"); hint.edge[3]:SetWidth(2)
        hint.edge[4]:SetPoint("TOPRIGHT"); hint.edge[4]:SetPoint("BOTTOMRIGHT"); hint.edge[4]:SetWidth(2)
    end
    hint:SetParent(b)
    hint:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 1) + 5)
    hint:ClearAllPoints(); hint:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2); hint:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    hint:Show()
    -- the words go into the item's tooltip, not onto the quest window (decision 307)
    local money = OMQ.AuctionHelper and OMQ.AuctionHelper.Money
    local line = kind == "upgrade" and ("|cff40e060One More Quest: best for you (+" .. value .. ")|r")
        or ("|cfff2d27aOne More Quest: sells for most" .. (money and value > 0 and (" (" .. money(value) .. ")") or "") .. "|r")
    QA._hint = { index = i, kind = kind, value = value, line = line }
end

-- the line goes in every time the game builds the item tooltip of the marked reward (decision 309): the
-- quest window rebuilds that tooltip right after it is shown, a line added once on hover was gone at once
function QA.AddHintLine(tt)
    local h = QA._hint
    if not (h and tt and tt.GetOwner and tt.AddLine) then return false end
    local owner = tt:GetOwner()
    if not owner or owner ~= rewardButton(h.index) then return false end
    tt:AddLine(h.line)
    return true
end
local function hookTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
            if tt == GameTooltip then pcall(QA.AddHintLine, tt) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt) pcall(QA.AddHintLine, tt) end)
    end
end
OMQ:On("READY", hookTooltips)
function QA.HintLine() return QA._hint and QA._hint.line end

-- the marked reward is chosen in the quest window (decision 308): "Complete Quest" takes it, another click
-- on a different reward still changes it
function QA.Preselect(i)
    local b = rewardButton(i)
    if not b then return false end
    local ok = false
    if QuestInfoItem_OnClick then ok = pcall(QuestInfoItem_OnClick, b) end
    if not ok and b.Click then ok = pcall(b.Click, b) end
    QA._preselected = ok and i or nil
    return ok
end
local function hideHint() if hint then hint:Hide() end; QA._hint = nil end

local function onComplete()
    hideHint()
    touchLoop()
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    if loopWindow() then
        -- a blue hand-in in the loop: the best reward when there is a choice, then on to the next round
        local i = n == 1 and 1 or nil
        if n > 1 then i = QA.BestReward(n) or 1 end
        picks = {}
        log("reward %s '%s' choice=%s", show(GetQuestID and GetQuestID()), show(windowTitle()), show(i))
        local lw = loopWindow()
        lw.blueAt, lw.pickedId, lw.pickedTitle = nil, nil, nil
        GetQuestReward(i)
        return
    end
    if n > 1 then
        if QA.On("rewardHint") then
            local i, kind, value = QA.BestReward(n)
            if i then showHint(i, kind, value); QA.Preselect(i) end
        end
        return
    end
    if paused() or not QA.On("autoTurnIn") or QA.WindowRepeatable() then return end
    GetQuestReward(n == 1 and 1 or nil)
end

-- every opening and closing of a talk goes into the log (fix 943), also without Alt: if an NPC takes no click
-- again, /omq bluelog shows whether the game still thought the last talk was open
QA.TALK_EVENTS = { GOSSIP_SHOW = true, GOSSIP_CLOSED = true, QUEST_GREETING = true, QUEST_DETAIL = true,
    QUEST_PROGRESS = true, QUEST_COMPLETE = true, QUEST_FINISHED = true,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = true, PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true }
local ev = CreateFrame("Frame")
for e in pairs(QA.TALK_EVENTS) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg1)
    local ok, err = pcall(function()
        log("event %s%s npc=%s", event, arg1 ~= nil and (" " .. show(arg1)) or "", show(UnitName and UnitName("npc")))
        if event == "GOSSIP_SHOW" then onList(gossipLists)
        elseif event == "QUEST_GREETING" then onList(greetingLists)
        elseif event == "QUEST_DETAIL" then onDetail()
        elseif event == "QUEST_PROGRESS" then onProgress()
        elseif event == "QUEST_COMPLETE" then onComplete()
        elseif event == "QUEST_FINISHED" then hideHint() end
    end)
    if not ok then OMQ:Error("quest automation", err) end
end)

OMQ:RegisterCommand("bluelog", function()
    if #QA.log == 0 then OMQ:Print("Quest talk log: nothing logged yet."); return end
    OMQ:Print("Quest talk log (Alt loop and NPC talks), last " .. #QA.log .. " steps:")
    for _, line in ipairs(QA.log) do print("  " .. line) end
end, "bluelog - what the Alt-click quest loop and the NPC talks saw and did")
