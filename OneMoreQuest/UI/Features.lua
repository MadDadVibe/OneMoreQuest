-- One More Quest: "List functionality" (decision 247)
-- A plain list of everything the addon does, the big things first. No explanation of where or how:
-- just bullet points, grouped under headings (decision 257; brought up to date with group Crafting in decision 352). Opened from the button at the bottom right of the
-- full options window.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local FE = {}
OMQ.Features = FE

-- Grouped by what the dads do with it (decision 257); the most important group first, and in each group the
-- big things first. FE.LIST is the same content as one flat list.
FE.SECTIONS = {
    { "Playing together", {
        "One more quest: when the vote (/omq) says \"One more quest!\", the arrow leads the group to the next quest every dad has - its objectives, or the turn-in once all are done; no quest in common: a new one everybody can take",
        "Group statistics for the session, ranked between the dads: XP per hour, levels, gold, yards walked and yards on follow, damage share, killing blows, deaths, near deaths, fights started and more",
        "Lifetime statistics of every dad's character",
        "Quests are shared and accepted automatically between dads up to 5 levels apart",
        "Group quest tracker: every dad's progress on shared quests",
        "Meeting point and map pin shared with the group",
        "Item score in every item tooltip, for you and for every dad: what each one wears and whether the item is an upgrade for his class and role",
        "Group item level: a round icon left of the group frames shows how far the group's average item level is from yours, hover lists every member (dads and everybody else), right click hides it for this group",
        "Follow the flights of the group",
        "Follow key for the nearest dad",
        { "Area Run: pick a zone, OMQ plans one way through all its quests and their follow-ups; quests that start outside the zone are named when you are near their giver; the quest card says how many quests turning in the quest opens (hover lists them)", unlock = "area" },
        { "Grind Run: a grind spot for every level pair from 20+21 to 58+59; a short route over its quests, then on the spot a small window with kills, XP and gold per hour and per mob; every run is saved", unlock = "grind" },
        "Mana break note when a dad drinks",
    } },
    { "Dungeons", {
        "Group Check before a dungeon: durability, bags, drinks, class items, distance to the entrance",
        { "Dungeon quests of every dad, where each quest starts, with an arrow to the quest giver and the rewards scored for you", unlock = "dungeon" },
        { "Best boss loot of a dungeon for you, also for the new Forever dungeons", unlock = "dungeon" },
        { "Threat meter: everybody's threat on your target, in every group, only in dungeons or also solo with your pet; as the tank you see who pulls the aggro off you", unlock = "threat" },
        { "Arrow to the dungeon entrance, with how to get in", unlock = "dungeon" },
        { "Dungeon Run: one way through every pre-quest that picks up all dungeon quests of a dungeon, from the Group Check", unlock = "dungeon" },
        { "Switch between the dungeons of your level in the Group Check", unlock = "dungeon" },
        "Upgrade arrows: a green arrow on items that are an upgrade for you, a blue one for another dad, in bags, bank, loot, rolls, merchants and quest rewards",
        "Dungeon window: in every dungeon the time, the XP from mobs, the coins looted and the bosses and rares with a red X when dead; hover over a boss for its loot, fold it to one line, the reset button starts it again from zero",
        "Dungeon XP: when you leave a dungeon, a card shows the XP you got inside and its XP per hour against your XP per hour outside",
        "End-of-dungeon report: after the last boss every member of the group stands on screen as a 3D model with a title and the best number of the run; a button at the bottom hides and shows it, the Report Check (check bar) lists the runs of this character, a switch top left shows all characters",
        "Dungeon map: in classic dungeons and raids the world map shows the layout of the dungeon, with its layers",
        "Progress Check: the milestones of your class, the dungeons and, on request, the quest zones by level; a click on a zone leads to its quest hub",
        "BiS Check: the pre-raid best-in-slot items of your spec (Pre-Raid BiS or Realistic) and where each comes from; click an item to put it on a shopping list or get the arrow there, and see which dungeons and quests are worth it at your level",
    } },
    { "Finding your way", {
        "Arrow to the nearest dad from the icon bar, when you fell behind",
        "Arrows to class and profession trainers, vendors, repair, flight masters, mailboxes, inns, banks, auction houses, map pins, the meeting point and your corpse",
        "Optional, in the options: approximate distance to your target with a red-to-green-to-amber range bar (hunter minimum range included) and out-of-range spells red on the action bars",
        "Places the dads visit are learned and shared, also in the new Forever zones",
        "Ore veins and herbs light up when you come near them, for miners and herbalists: a glow, sparkles or a beam of light",
    } },
    { "Alert cards", {
        "Train new skills, with what is new and what it costs, also right after a level up",
        "Spells not on an action bar, placed with one click",
        "Dungeon quests you could still take, when you leave a town, a city or a flight master",
        "Missing buffs, auras, shields, armors, imbues and poisons, cast with one click",
        "A player outside the group buffed you: one click gives your class's buff back (Fortitude, Arcane Intellect, Mark of the Wild, a Blessing)",
        "Healer in a dungeon with a warlock: a card whispers him for a Soulstone (one click, then a minute pause; rests while the Soulstone is on)",
        "Warlocks playing solo: a card puts your Soulstone on yourself as soon as it is ready (or creates one first), one click; and a card to create a Healthstone when none is in your bags",
        "Shamans with an instant Ghost Wolf: a card while running (after a few seconds without a fight or far from the next dad), cast with one click; both limits in the options",
        "Repair, also before you leave a city or take a flight",
        "Buy drinks, and a reminder to drink when your mana is low; mages conjure water with one click instead",
        "Profession training and the tool a profession needs",
        "Find Minerals and Find Herbs switched on with one click",
        "A weapon set button right of the action bar: one click (or a key) swaps between your two weapon sets, also in a fight; filled on their own or with Shift-click (two buttons as an option)",
        "An equipment set button right of the weapon set button (two or more sets in the game's Equipment Manager): one click puts on the next set, Shift-click stores your gear in the shown set; out of a fight only",
        "Ring menu on a key of your own: hearthstone, your fastest mount, best food, drink and buff food, consumables, class travel spells around the mouse pointer; click an icon, or hold the key and let go towards it (option, a short tap mounts); an editor sets what goes in and the order, also your own items, spells and macros (/omq ring edit)",
        "Bags full while looting: a card offers the cheapest grey or white stack in your bags, one click throws it away and loots the item (Ctrl+click: the next one); protected items are never offered",
        "The bag key (B) opens the reagent bag together with your bags, like Shift-B (/omq qol bags)",
        "Pet basics: hunters call, revive and feed their pet, warlocks summon one of their last three demons",
        "Unspent talent points, opens the talent tree",
        "Bars options tab: switch every icon of the check bar, the run bar (each run, each dungeon and raid - still only in its level range) and the guidance bar on or off; the Progress Check leaves the check bar at level 60 (can be switched off)",
        "Talent Plan (check bar): plan your points ahead, starting from a recommended levelling build for your spec; save your own builds and pick them from a list, one plan per talent group (dual spec); once activated, with one free point the talent card learns the next planned point with one click (never several at once)",
        "Low ammo",
        "Use your elixirs, scrolls, buff food, stones and oils - never, always or in dungeons; a stone or oil goes on the weapon you click",
        "Priests: the target's nameplate glows purple when Shadow Word: Death would kill it",
        "Spell tooltips of mana spells show damage or healing per mana (DPM/HPM) with your spell power",
        "Spell Preview: a tab on the spellbook folds out the spells and ranks of every coming level with their trainer cost",
        "Players of the other faction nearby: a warning card with name, level and class (red when much stronger) - a click targets and pings him -, a counter on the minimap icon, shared with the group",
    } },
    { "Crafting", {
        { "Crafting profit in the profession window: what the materials cost against what the product brings on the auction house, for every recipe", unlock = "profession" },
        "Profession Check: what each crafting profession costs to skill to 75, 150, 225 and 300, with the auction prices; hover a cell for the recipes and the materials, click it for a shopping list",
        "Enchant Check: every enchantment of the enchanter by slot, with the price of its materials from the auction scan; hover for the enchantment and its materials, the bag button puts the materials on the shopping list (shift: 5)",
        "Skill Route: a tab on the profession window folds out which recipe to make how often up to 300, your current step with the crafts and materials still needed, a click crafts it; or the cheapest plan with shopping lists for the next 5, 10, 20 skill-ups or up to the next rank",
        { "Cheapest skill-up: two badges mark the cheapest recipe to skill up, by cost and by profit, and every recipe shows its skill-up chance", unlock = "profession" },
        { "Prices of the whole auction house in one scan, plus the vendor prices you have seen; every item tooltip shows the latest price", unlock = "auction" },
        { "Scan sharing: a full scan goes to the other dads over the guild (to those whose prices are older than 2 hours); a Scan button at the bottom right of the auction house window shows when the newest scan is from and whose it is", unlock = "auction" },
        { "Price history: every scan adds to the day price of an item (14 days); the tooltip shows the growth of the last week, the History Check (check bar or Alt + click an item) draws the last 14 days", unlock = "auction" },
        { "Who in the group needs a crafting material, and who carries the materials of a recipe", unlock = "profession" },
        { "Profession cooldowns: a card when a transmute, Mooncloth, the Salt Shaker or another recipe with a day cooldown is ready again; the cooldowns of your other characters on the XP bar and with /omq cd", unlock = "profession" },
    } },
    { "Fun between the dads", {
        { "Bets between the dads, decided automatically, debts paid by mail", unlock = "bets" },
        "\"One more quest?\" vote, with titles for the session at bed time",
        "WoWkedex: every mob of WoW Forever by zone and dungeon - unknown, seen or killed, with 3D models, filters, search and all your characters together (/omq dex)",
        "Battleground statistics: every battleground with win or loss, damage done and taken, killing blows and honorable kills, deaths, honor, marks, rank points and reputation, who you killed and who killed you by class, your rank and the games to the next rank; queue and game times per battleground (average, fastest, slowest), honor per hour with the queue, records in one game, the win rate by time of day, the classes in both teams, the healers in your team and the players you meet again (/omq bg); your numbers under the game's queue status; the time you spend in each part of a battleground; a forecast under the score in Arathi Basin and Darkspear Islands (who wins in how long, from the ticks of the bases held), its icon shows in Arathi who holds each base and for how long and in Alterac Valley an honor checklist of towers, graveyards and mines",
    } },
    { "Healing and click casting", {
        "Shift-click heals for healers on the party frames",
        "Low life call: a dad at low life shows healers a red card with a warning sound, a click targets him and casts the emergency heal",
        "Click casting on your own resource display, also when solo",
    } },
    { "Comfort", {
        "Quests at the NPC: accepted (not the grey ones), finished ones handed in, the best reward marked by item score",
        "Quest item tooltips name their quests: level coloured by difficulty, zone and state (in log with progress, done, not accepted, turned in)",
        { "Auction helper: everything worth more on the auction house (green items and materials at least 30% more), posted with one click each - fast or select mode; it starts with a scan of the whole auction house every 4 hours", unlock = "auction" },
        { "Optional, in the options: a Rep tab in the auction helper - the cheapest way to the trading company reputation (Waylaid Crates by the price of one Merchant's Favor, delivery receipts, writs) as a shopping list, and a card when a crate in your bags can be filled", unlock = "auction" },
        { "Auction helper, shopping lists: the Shopping tab buys a list (from the Profession Check) item by item with one button; items cheaper at a vendor are listed apart", unlock = "auction" },
        { "Auction helper, buy mode: weapon upgrades you can wear right now, cheap potions, elixirs, stones, oils, scrolls, buff food and armor kits under a price limit, bags, reagent bags and quivers for your class - stock up or buy single pieces", unlock = "auction" },
        "Vendor helper: what to sell at the vendor - grey items, gear not worth the auction house or unsold, old food and drink, recipes of professions you do not have",
        "Automatic repair, selling of grey items, water and ammo at vendors",
        "Your characters on the XP bar: hover it for level, gold and place of each of your characters, with the gold total",
        "Dad UI: the shared interface of the dads with one click, per character; your old UI can be restored",
        "Chat filter, with a window for the hidden messages",
        "Hide the objective tracker",
        "Notes: Ctrl + right click on the minimap icon opens a notepad with several notes (title and text, lists with - or 1.), saved for all your characters",
        "Sounds for the alerts and the tracker",
        "Guided tour",
    } },
}
-- an entry is a text, or { text, unlock = id }: a feature that is not open yet is left out (UI/Unlock.lua)
local function visible()
    local out = {}
    for _, sec in ipairs(FE.SECTIONS) do
        local list = {}
        for _, e in ipairs(sec[2]) do
            if type(e) == "string" then list[#list + 1] = e
            elseif not (e.unlock and OMQ.Unlock and not OMQ.Unlock:Has(e.unlock)) then list[#list + 1] = e[1] end
        end
        if #list > 0 then out[#out + 1] = { sec[1], list } end
    end
    return out
end
FE.Visible = visible
FE.LIST = {}
local function listNow()
    FE.LIST = {}
    for _, sec in ipairs(visible()) do
        for _, t in ipairs(sec[2]) do FE.LIST[#FE.LIST + 1] = t end
    end
end
listNow()

local GOLD = { 0.89, 0.71, 0.29 }
local frame

local function build()
    frame = CreateFrame("Frame", "OneMoreQuestFeatures", UIParent)
    frame:SetSize(560, 520)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if frame.RegisterForDrag then frame:RegisterForDrag("LeftButton") end
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints()
    frame.bg:SetColorTexture(0.07, 0.08, 0.105, 0.97)
    frame.edge = frame:CreateTexture(nil, "BORDER")
    frame.edge:SetPoint("TOPLEFT"); frame.edge:SetPoint("TOPRIGHT"); frame.edge:SetHeight(3)
    frame.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -18)
    title:SetText("One More Quest - Functionality")
    local close = CreateFrame("Button", nil, frame)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -6, -8)
    local cx = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    cx:SetPoint("CENTER"); cx:SetText("x"); cx:SetTextColor(0.55, 0.58, 0.63)
    close:SetScript("OnClick", function() frame:Hide() end)

    local sf = CreateFrame("ScrollFrame", "OneMoreQuestFeaturesScroll", frame, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 16, -50)
    sf:SetPoint("BOTTOMRIGHT", -34, 16)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(500, 10)
    sf:SetScrollChild(content)
    -- per group: a gold heading with a thin line under it, then the points with a gold bullet (decision 257).
    -- Each heading hangs below the group before it, so the game does the spacing however the lines wrap.
    local W = 500
    frame.heads, frame.bodies = {}, {}
    local prev
    listNow()
    for i, sec in ipairs(visible()) do
        local h = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        if prev then h:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", -10, -18) else h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0) end
        h:SetText(sec[1])
        h:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        local cnt = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cnt:SetPoint("BOTTOMRIGHT", h, "BOTTOMLEFT", W, 0)
        cnt:SetText(#sec[2] == 1 and "1 feature" or (#sec[2] .. " features"))
        local line = content:CreateTexture(nil, "ARTWORK")
        line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -4)
        line:SetSize(W, 1)
        line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
        local lines = {}
        for _, t in ipairs(sec[2]) do lines[#lines + 1] = "|cffe3b54a\226\128\162|r  " .. t end    -- a gold bullet
        local body = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        body:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 10, -11)
        body:SetWidth(W - 10)
        body:SetJustifyH("LEFT")
        if body.SetSpacing then body:SetSpacing(4) end
        body:SetText(table.concat(lines, "\n"))
        frame.heads[i], frame.bodies[i] = h, body
        prev = body
    end
    -- the scroll height: measured once the window is on screen (an estimate until then)
    content:SetHeight(#FE.LIST * 34 + #frame.heads * 40)
    frame:SetScript("OnShow", function()
        local top, bottom = content:GetTop(), prev:GetBottom()
        top, bottom = tonumber((top)), tonumber((bottom))
        if top and bottom and top > bottom then content:SetHeight(top - bottom + 10) end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestFeatures") end
    frame:Hide()
end

function FE:Show() if not frame then build() end; frame:Show() end
function FE:Toggle()
    if frame and frame:IsShown() then frame:Hide() else FE:Show() end
end
function FE:Frame() return frame end

-- a feature opened: the list is drawn anew the next time
OMQ:On("UNLOCK", function()
    if not frame then listNow(); return end
    local open = frame:IsShown()
    frame:Hide()
    frame = nil
    listNow()
    if open then FE:Show() end
end)

OMQ:RegisterCommand("features", function() FE:Toggle() end, "list everything the addon does")
