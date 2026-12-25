-- One More Quest: item names in the other language (decision 986).
-- The History Check and the quick search (Shift-Space) find an item by its German AND its English name, whatever
-- language the game runs in (MadDadVibe). The game only tells the names of its own language, so Data/ItemNames.lua
-- brings both (from QuestieDB + Factoruide, tests/itemnames_gen.py; quest items left out). At load only the
-- language the game does NOT show is kept; it is read into a table on the first search, then the text is freed.
-- N.Lower also lowers the German umlauts (string.lower leaves Ä Ö Ü as they are).
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local N = {}
OMQ.ItemNames = N

local UP = { ["\195\132"] = "\195\164", ["\195\150"] = "\195\182", ["\195\156"] = "\195\188" }
function N.Lower(s)
    s = string.lower(s or "")
    return (s:gsub("\195[\132\150\156]", UP))
end

function N.ClientLang()
    local l = GetLocale and GetLocale() or "enUS"
    return l == "deDE" and "deDE" or "enUS"
end
function N.OtherLang() return N.ClientLang() == "deDE" and "enUS" or "deDE" end

-- the own language is never needed: free it at once
do
    local D = OMQ.ItemNamesData
    if D then D[N.ClientLang()] = nil end
end

local map, low
function N.Load()
    if map then return map end
    map, low = {}, {}
    local D = OMQ.ItemNamesData
    local s = D and D[N.OtherLang()]
    if type(s) == "string" then
        for id, name in s:gmatch("(%d+)\t([^\n]+)") do map[tonumber(id)] = name end
    end
    if D then D.enUS, D.deDE = nil, nil end
    return map
end
-- the name of the item in the other language (nil when unknown)
function N.Other(id)
    id = tonumber(id)
    return id and N.Load()[id] or nil
end
-- the same, lowered (kept, the search asks it for every item on each key)
function N.OtherLower(id)
    id = tonumber(id)
    if not id then return nil end
    N.Load()
    local l = low[id]
    if l == nil then
        local n = map[id]
        l = n and N.Lower(n) or false
        low[id] = l
    end
    return l or nil
end
function N.Count()
    local n = 0
    for _ in pairs(N.Load()) do n = n + 1 end
    return n
end
-- tests only
function N._Reset() map, low = nil, nil end
