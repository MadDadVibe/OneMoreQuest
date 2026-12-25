-- One More Quest: mage portals from the world map (decision 977)
--
--   Three city icons left of the summon button on the world map, one per capital of my faction that a mage can open
--   a portal to (Horde: Orgrimmar and Undercity from level 40, Thunder Bluff from level 50; Alliance: Stormwind and
--   Ironforge from 40, Darnassus from 50). A click runs /who for mages of that level in my zone (the game allows
--   /who only from a click) and whispers the first 3 who stand in my subzone (the /who answer names the subzone,
--   e.g. Rog'Mar): "Can you please port me to <city>". The next click on the same icon asks 3 more, never one asked
--   for that city in the last 10 minutes. One chat line says whom OMQ asked, or that no mage is there.
--   Nobody new in my subzone: one line says so, and the next clicks take mages anywhere in the zone, 3 more each
--   (back to the subzone in another zone or after 10 minutes).
--   The game opens its /who window for a long answer: closed again when it was closed before the click (not in a fight).
local OMQ = OneMoreQuest
local M = {}
OMQ.MagePort = M

M.CITIES = {
    Horde = {
        { key = "org", name = "Orgrimmar", level = 40, icon = "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar" },
        { key = "uc", name = "Undercity", level = 40, icon = "Interface\\Icons\\Spell_Arcane_PortalUndercity" },
        { key = "tb", name = "Thunder Bluff", level = 50, icon = "Interface\\Icons\\Spell_Arcane_PortalThunderBluff" },
    },
    Alliance = {
        { key = "sw", name = "Stormwind", level = 40, icon = "Interface\\Icons\\Spell_Arcane_PortalStormWind" },
        { key = "if", name = "Ironforge", level = 40, icon = "Interface\\Icons\\Spell_Arcane_PortalIronForge" },
        { key = "dar", name = "Darnassus", level = 50, icon = "Interface\\Icons\\Spell_Arcane_PortalDarnassus" },
    },
}
M.ASK = 3                 -- mages whispered per click
M.FORGET = 600            -- a mage asked for a city is not asked again for it this long
M.WAIT = 5                -- seconds the /who answer is waited for
M.WHO_GAP = 5             -- the game answers /who only every few seconds
M.MAX_LEVEL = 60
M.SIZE = 22
M.X = -130                -- the first icon's offset from the right edge of the map (the summon button sits at -100)

local isSecret = function(v) return issecretvalue and issecretvalue(v) end
local function str(v) return type(v) == "string" and not isSecret(v) and v or nil end
local function num(v) return type(v) == "number" and not isSecret(v) end
local function now() return GetTime and GetTime() or 0 end

local asked = {}          -- [city key][player key] = when
local wide = {}           -- [city key] = { zone, t }: nobody new in my subzone, the next clicks take the whole zone
local search = nil        -- the /who under way: { city, t, zone, sub }
local lastWho = -100
local buttons = {}

local function key(name)
    name = str(name)
    if not name then return nil end
    return (name:gsub("%-.*$", "")):lower()
end

function M.Faction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Alliance") and "Alliance" or "Horde"
end
function M.Cities() return M.CITIES[M.Faction()] end
function M.Buttons() return buttons end
function M.Search() return search end
function M.Asked() return asked end
function M.Wide() return wide end

local function zoneTexts()
    local z = GetZoneText and str(GetZoneText()) or ""
    local s = GetSubZoneText and str(GetSubZoneText()) or ""
    return z, s
end

local function className()
    local t = LOCALIZED_CLASS_NAMES_MALE
    return (t and str(t.MAGE)) or "Mage"
end

-- the /who text: z-"Zone" c-"Mage" 40-60
function M.Query(city)
    local z = zoneTexts()
    return string.format('z-"%s" c-"%s" %d-%d', z, className(), city.level, math.max(city.level, M.MAX_LEVEL))
end

local function inMyGroup(k)
    if not (IsInGroup and IsInGroup()) then return false end
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists and UnitExists(u) and key(UnitName(u)) == k then return true end
    end
    return false
end

-- the game's /who window: Forever opens its own group window ("Looking for Group", tab "Who list") for a long
-- answer, under a name OMQ does not know. So the windows shown before the click are noted, and any window that
-- shows up after it and is a UI panel or named like a who/friends/group window is closed again.
local PANEL_WORDS = { "who", "friend", "social", "group", "lfg", "pve", "finder" }
-- (a protected game frame refuses every call from addon code: asked only through IsForbidden, inside pcall)
local function usable(f)
    if type(f) ~= "table" then return false end
    if f.IsForbidden then
        local ok, forbidden = pcall(f.IsForbidden, f)
        if not ok or forbidden then return false end
    end
    return true
end
local function named(f)
    if not usable(f) or not f.GetName then return nil end
    local ok, n = pcall(f.GetName, f)
    return ok and str(n) or nil
end
local function shown(f)
    if not usable(f) or not f.IsShown then return false end
    local ok, v = pcall(f.IsShown, f)
    return ok and v == true
end
local function panelLike(name)
    if UIPanelWindows and UIPanelWindows[name] then return true end
    local l = name:lower()
    for _, w in ipairs(PANEL_WORDS) do if l:find(w, 1, true) then return true end end
    return false
end
-- the names of the windows shown now: UIParent's named children and the registered UI panels
function M.OpenWindows()
    local out = {}
    if UIParent and UIParent.GetChildren then
        for _, f in ipairs({ UIParent:GetChildren() }) do
            local n = named(f)
            if n and shown(f) then out[n] = true end
        end
    end
    for name in pairs(UIPanelWindows or {}) do
        if type(name) == "string" and shown(_G[name]) then out[name] = true end
    end
    if shown(_G.FriendsFrame) then out.FriendsFrame = true end
    local w = _G.WhoFrame
    if shown(w) then
        local top = w
        while usable(top) and top.GetParent and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
        local n = named(top)
        if n then out[n] = true end
    end
    return out
end
M.lastNew = {}
-- closes the windows that opened since the click (never in a fight)
function M.CloseWho(before)
    if type(before) ~= "table" or (InCombatLockdown and InCombatLockdown()) then return false end
    local closed = false
    for name in pairs(M.OpenWindows()) do
        if not before[name] then
            M.lastNew[name] = true
            local f = _G[name]
            if usable(f) and panelLike(name) then
                if HideUIPanel then pcall(HideUIPanel, f) end
                if shown(f) and f.Hide then pcall(f.Hide, f) end
                closed = true
            end
        end
    end
    return closed
end

-- a click on a city icon
function M.Ask(city)
    if not city then return false end
    local t = now()
    if t - lastWho < M.WHO_GAP then
        OMQ:Print("One moment, the game allows /who only every few seconds.")
        return false, "wait"
    end
    if not (C_FriendList and C_FriendList.SendWho) then return false, "api" end
    local z, s = zoneTexts()
    if z == "" then return false, "zone" end
    lastWho = t
    M.answered = nil
    search = { city = city, t = t, zone = z, sub = (s ~= "" and s) or z, before = M.OpenWindows() }
    local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Chat
    local ok = pcall(C_FriendList.SendWho, M.Query(city), origin)
    if not ok then search = nil; return false, "who" end
    if C_Timer and C_Timer.After then
        local mine = search
        C_Timer.After(M.WAIT, function() if search == mine then M.Answer(true) end end)
    end
    return true
end

-- the /who answer: the first 3 mages in my subzone not asked for this city lately
function M.Answer(final)
    local s = search
    if not s then return 0 end
    if not (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo) then search = nil; return 0 end
    local ok, n = pcall(C_FriendList.GetNumWhoResults)
    if not (ok and num(n)) then n = 0 end
    if n == 0 and not final then return 0 end
    search = nil
    -- (the game opens its window in the same event, maybe after us: closed now and a moment later)
    M.lastNew = {}
    M.CloseWho(s.before)
    if C_Timer and C_Timer.After then
        M.answered = s
        for _, d in ipairs({ 0.1, 0.5, 1, 2 }) do C_Timer.After(d, function() if M.answered == s then M.CloseWho(s.before) end end) end
    end
    local city, t = s.city, now()
    local seen = asked[city.key] or {}
    asked[city.key] = seen
    for k, at in pairs(seen) do if t - at >= M.FORGET then seen[k] = nil end end
    local me = key(UnitName and UnitName("player"))
    local w = wide[city.key]
    if w and (w.zone ~= s.zone or t - w.t >= M.FORGET) then wide[city.key] = nil; w = nil end
    local picked, here = {}, 0
    for i = 1, n do
        local okI, info = pcall(C_FriendList.GetWhoInfo, i)
        if okI and type(info) == "table" then
            local name, area, lvl = str(info.fullName), str(info.area), info.level
            local mage = info.filename == "MAGE" or str(info.classStr) == className()
            local k = key(name)
            if name and k and k ~= me and mage and num(lvl) and lvl >= city.level and (w or area == s.sub) and not inMyGroup(k) then
                here = here + 1
                if not seen[k] and #picked < M.ASK then picked[#picked + 1] = name end
            end
        end
    end
    local text = "Can you please port me to " .. city.name
    local names = {}
    for _, name in ipairs(picked) do
        if SendChatMessage then pcall(SendChatMessage, text, "WHISPER", nil, name) end
        seen[key(name)] = t
        names[#names + 1] = (name:gsub("%-.*$", ""))
    end
    if #picked > 0 then
        OMQ:Print(string.format("Portal to %s: asked %s.", city.name, table.concat(names, ", ")))
    elseif w then
        OMQ:Print(string.format(here > 0 and "Portal to %s: every mage in %s was asked already (again in 10 min)."
            or "Portal to %s: no mage of level %d+ in %s.", city.name, here > 0 and s.zone or city.level, s.zone))
    elseif s.sub ~= s.zone then
        -- nobody new in my subzone: the next click asks in the whole zone
        wide[city.key] = { zone = s.zone, t = t }
        OMQ:Print(string.format("Portal to %s: %s in %s. Click again for mages anywhere in %s.", city.name,
            here > 0 and "every mage was asked already" or ("no mage of level " .. city.level .. "+"), s.sub, s.zone))
    elseif here > 0 then
        OMQ:Print(string.format("Portal to %s: every mage in %s was asked already (again in 10 min).", city.name, s.sub))
    else
        OMQ:Print(string.format("Portal to %s: no mage of level %d+ in %s.", city.name, city.level, s.sub))
    end
    return #picked
end

-- the /who answer lines in the chat while OMQ's search runs: hidden
function M.SystemFilter(_, _, msg)
    if not search or now() - search.t > M.WAIT + 1 then return false end
    if type(msg) ~= "string" or isSecret(msg) then return false end
    return msg:find("|Hplayer:", 1, true) ~= nil or msg:find("^%d+ ") ~= nil
end

local function tip(self)
    local c = self.city
    if not (c and GameTooltip) then return end
    local _, sub = zoneTexts()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Portal to " .. c.name, 0.41, 0.8, 0.94)
    GameTooltip:AddLine(string.format("Left click: whisper the first %d mages of level %d+ in %s: \"Can you please port me to %s\". Click again: %d more.",
        M.ASK, c.level, sub ~= "" and sub or "your area", c.name, M.ASK), 1, 1, 1, true)
    GameTooltip:Show()
end

function M.Attach()
    local wm = _G.WorldMapFrame
    if #buttons > 0 or not wm then return #buttons > 0 end
    local host = wm.ScrollContainer or wm
    local base = _G.OMQPortMapButton
    local level = (base and base.GetFrameLevel and base:GetFrameLevel()) or ((host.GetFrameLevel and host:GetFrameLevel() or 1) + 1920)
    for i, c in ipairs(M.Cities()) do
        local b = CreateFrame("Button", "OMQMagePort" .. i, host)
        b:SetSize(M.SIZE, M.SIZE)
        b:SetPoint("TOPRIGHT", host, "TOPRIGHT", M.X - (i - 1) * (M.SIZE + 4), -6)
        b:SetFrameLevel(level)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture(c.icon)
        b.city = c
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
        b:SetScript("OnClick", function(self) M.Ask(self.city) end)
        b:SetScript("OnEnter", tip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        buttons[i] = b
    end
    return true
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "WHO_LIST_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a)
    if e == "ADDON_LOADED" then
        if a == "Blizzard_WorldMap" then M.Attach() end
    elseif e == "WHO_LIST_UPDATE" then
        if search then M.Answer(false) end
    end
end)

OMQ:On("READY", function()
    local add = ChatFrame_AddMessageEventFilter
        or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter and function(e, fn) return ChatFrameUtil.AddMessageEventFilter(e, fn) end)
    if add then pcall(add, "CHAT_MSG_SYSTEM", M.SystemFilter) end
    M.Attach()
end)

-- /omq mages: the windows the last search opened (to find Forever's window name)
OMQ:RegisterCommand("mages", function()
    local t = {}
    for n in pairs(M.lastNew) do t[#t + 1] = n .. (panelLike(n) and " (closed)" or "") end
    table.sort(t)
    OMQ:Print("Mage portals: windows opened by the last search: " .. (#t > 0 and table.concat(t, ", ") or "none"))
end, "mage portals: which windows the last /who opened")

