-- One More Quest: notepad (decision 938).
-- Ctrl + right click on the minimap icon (or /omq notes) opens a small window with several notes. The list on the
-- left holds one line per note (its title), the right side the title and the text of the selected note. Every key
-- press is saved at once in OMQDB.notes, which is account wide: every character sees the same notes.
-- Structure: a line that starts with "- ", "* " or "1. " is a list; Enter continues it with the next mark, Enter on
-- an empty list line ends the list. New notes come first. Delete wants a second click within N.CONFIRM seconds.
-- The window can be moved and resized; place and size are kept.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest

local N = {}
OMQ.Notes = N

N.CONFIRM = 3          -- seconds the "Sure?" of the delete button waits for the second click
N.ROW_H = 20
N.LIST_W = 150
N.W, N.H = 540, 380    -- size of the window at first
N.MIN_W, N.MIN_H = 380, 240

local frame
local rows = {}
local deleteAt

local function now() return time and time() or 0 end

----------------------------------------------------------------------
-- The notes
----------------------------------------------------------------------
function N.Store()
    OMQDB = OMQDB or {}
    local s = OMQDB.notes
    if type(s) ~= "table" then s = {}; OMQDB.notes = s end
    s.list = s.list or {}
    s.nextId = s.nextId or 1
    return s
end
function N.List() return N.Store().list end

function N.Get(id)
    for i, n in ipairs(N.List()) do if n.id == id then return n, i end end
end

-- the selected note; with none selected the first one
function N.Current()
    local s = N.Store()
    local n = s.sel and N.Get(s.sel)
    if not n and s.list[1] then n = s.list[1]; s.sel = n.id end
    return n
end

function N.New(title, text)
    local s = N.Store()
    local n = { id = s.nextId, title = title or "", text = text or "", t = now() }
    s.nextId = s.nextId + 1
    table.insert(s.list, 1, n)
    s.sel = n.id
    return n
end

function N.Select(id)
    if N.Get(id) then N.Store().sel = id; return true end
    return false
end

-- removes a note; the one below it (or above, at the end) becomes the selected one
function N.Delete(id)
    local s = N.Store()
    local _, i = N.Get(id)
    if not i then return false end
    table.remove(s.list, i)
    if s.sel == id then
        local nxt = s.list[i] or s.list[i - 1]
        s.sel = nxt and nxt.id or nil
    end
    return true
end

function N.SetTitle(id, title)
    local n = N.Get(id)
    if n then n.title = title or ""; n.t = now() end
end
function N.SetText(id, text)
    local n = N.Get(id)
    if n then n.text = text or ""; n.t = now() end
end

-- the line in the list: the title, else the first line of the text, else "New note"
function N.Label(n)
    local t = n.title and n.title:match("^%s*(.-)%s*$") or ""
    if t == "" then t = (n.text or ""):match("^%s*([^\n]-)%s*\n") or (n.text or ""):match("^%s*([^\n]-)%s*$") or "" end
    if t == "" then t = "New note" end
    return t
end

-- Enter in a list: text is the text after the key press, cursor the cursor position (characters before it), so the
-- new line break is the character at cursor. Returns the new text and cursor, or nil when nothing changes.
function N.ContinueList(text, cursor)
    if type(text) ~= "string" or type(cursor) ~= "number" or cursor < 1 or text:sub(cursor, cursor) ~= "\n" then return nil end
    local before = text:sub(1, cursor - 1)
    local start = 1
    for i = #before, 1, -1 do
        if before:sub(i, i) == "\n" then start = i + 1; break end
    end
    local line = before:sub(start)
    local indent, mark, rest = line:match("^(%s*)([%-%*]) (.*)$")
    local nextMark
    if mark then nextMark = indent .. mark .. " "
    else
        local num
        indent, num, rest = line:match("^(%s*)(%d+)%. (.*)$")
        if num then nextMark = indent .. (tonumber(num) + 1) .. ". " end
    end
    if not nextMark then return nil end
    if rest:match("^%s*$") then
        -- Enter on an empty list line: the mark goes, the list ends
        return text:sub(1, start - 1) .. text:sub(cursor + 1), start - 1
    end
    return text:sub(1, cursor) .. nextMark .. text:sub(cursor + 1), cursor + #nextMark
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local function setSel(row, on)
    if row.sel then row.sel:SetShown(on) end
end

function N.Paint()
    if not frame then return end
    local list, cur = N.List(), N.Current()
    for i, n in ipairs(list) do
        local r = rows[i]
        if not r then
            r = CreateFrame("Button", nil, frame.list)
            r:SetHeight(N.ROW_H)
            r:SetPoint("TOPLEFT", frame.list, "TOPLEFT", 0, -(i - 1) * N.ROW_H)
            r:SetPoint("RIGHT", frame.list, "RIGHT", 0, 0)
            local sel = r:CreateTexture(nil, "BACKGROUND")
            sel:SetAllPoints()
            sel:SetColorTexture(0.25, 0.45, 0.85, 0.35)
            r.sel = sel
            r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", 4, 0)
            fs:SetPoint("RIGHT", -4, 0)
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            r.label = fs
            r:SetScript("OnClick", function(self) N.Open(self.noteId) end)
            rows[i] = r
        end
        r.noteId = n.id
        r.label:SetText(N.Label(n))
        setSel(r, cur and cur.id == n.id)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    frame.list:SetHeight(math.max(1, #list * N.ROW_H))
    local has = cur ~= nil
    frame.title:SetText(has and cur.title or "")
    frame.edit:SetText(has and cur.text or "")
    frame.title:SetEnabled(has)
    frame.edit:SetEnabled(has)
    frame.empty:SetShown(not has)
    frame.del:SetEnabled(has)
    deleteAt = nil
    frame.del:SetText("Delete")
end

local function saveSize(f)
    local s = N.Store()
    s.w, s.h = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
end
local function savePlace(f)
    local s = N.Store()
    local p, _, rp, x, y = f:GetPoint()
    if p then s.pos = { p, rp, x, y } end
end

local function build()
    local ok, f = pcall(CreateFrame, "Frame", "OneMoreQuestNotes", UIParent, "BasicFrameTemplateWithInset")
    if not ok or not f then return end
    frame = f
    local s = N.Store()
    f:SetSize(s.w or N.W, s.h or N.H)
    f:ClearAllPoints()
    if s.pos then f:SetPoint(s.pos[1], UIParent, s.pos[2], s.pos[3], s.pos[4]) else f:SetPoint("CENTER") end
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(N.MIN_W, N.MIN_H) elseif f.SetMinResize then f:SetMinResize(N.MIN_W, N.MIN_H) end
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePlace(self) end)
    local head = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("TOP", 0, -5)
    head:SetText("One More Quest - Notes")

    -- left: the notes, New and Delete
    local lsf = CreateFrame("ScrollFrame", "OneMoreQuestNotesList", f, "UIPanelScrollFrameTemplate")
    lsf:SetPoint("TOPLEFT", 10, -30)
    lsf:SetPoint("BOTTOMLEFT", 10, 40)
    lsf:SetWidth(N.LIST_W)
    local list = CreateFrame("Frame", nil, lsf)
    list:SetSize(N.LIST_W, 1)
    lsf:SetScrollChild(list)
    f.list = list
    local new = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    new:SetSize(84, 22)
    new:SetPoint("BOTTOMLEFT", 10, 12)
    new:SetText("New")
    new:SetScript("OnClick", function()
        N.New()
        N.Paint()
        frame.title:SetFocus()
    end)
    f.new = new
    local del = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    del:SetSize(84, 22)
    del:SetPoint("LEFT", new, "RIGHT", 4, 0)
    del:SetText("Delete")
    del:SetScript("OnClick", function(self) N.DeleteClick() end)
    f.del = del

    -- right: title and text
    local title = CreateFrame("EditBox", "OneMoreQuestNotesTitle", f, "InputBoxTemplate")
    title:SetHeight(22)
    title:SetPoint("TOPLEFT", lsf, "TOPRIGHT", 34, 0)
    title:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    title:SetAutoFocus(false)
    title:SetFontObject(GameFontNormal)
    if title.SetMaxLetters then title:SetMaxLetters(80) end
    title:SetScript("OnTextChanged", function(self, user)
        local cur = N.Current()
        if user and cur then
            N.SetTitle(cur.id, self:GetText())
            for _, r in ipairs(rows) do if r.noteId == cur.id then r.label:SetText(N.Label(cur)) end end
        end
    end)
    title:SetScript("OnEnterPressed", function() frame.edit:SetFocus() end)
    title:SetScript("OnTabPressed", function() frame.edit:SetFocus() end)
    title:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.title = title

    local box = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
    box:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -6, -6)
    box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 40)
    local sf = CreateFrame("ScrollFrame", "OneMoreQuestNotesScroll", box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal or GameFontHighlight)
    eb:SetWidth(300)
    if eb.SetMaxLetters then eb:SetMaxLetters(0) end
    eb:SetScript("OnTextChanged", function(self, user) N.OnTextChanged(self, user) end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    if ScrollingEdit_OnCursorChanged then eb:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged) end
    if ScrollingEdit_OnUpdate then eb:SetScript("OnUpdate", function(self, el) ScrollingEdit_OnUpdate(self, el, sf) end) end
    sf:SetScrollChild(eb)
    sf:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then eb:SetWidth(w) end end)
    -- a click on the empty part below the text puts the cursor into the text
    sf:EnableMouse(true)
    sf:SetScript("OnMouseDown", function() if N.Current() then eb:SetFocus() end end)
    f.edit = eb
    local empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER")
    empty:SetText("No notes yet - click New")
    f.empty = empty

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", del, "RIGHT", 12, 0)
    hint:SetPoint("RIGHT", f, "RIGHT", -28, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("Saved as you type. Lines starting with - or 1. are lists.")
    f.hint = hint

    -- the grip at the bottom right resizes the window
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); saveSize(f); savePlace(f) end)
    f.grip = grip

    f:SetScript("OnHide", function() title:ClearFocus(); eb:ClearFocus() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneMoreQuestNotes") end
end

function N.OnTextChanged(eb, user)
    if not user then return end
    local cur = N.Current()
    if not cur then return end
    local text = eb:GetText() or ""
    local grew = #text == #(cur.text or "") + 1
    if grew and eb.GetCursorPosition then
        local t2, c2 = N.ContinueList(text, eb:GetCursorPosition())
        if t2 then
            text = t2
            eb:SetText(t2)
            eb:SetCursorPosition(c2)
        end
    end
    N.SetText(cur.id, text)
end

function N.DeleteClick()
    local cur = N.Current()
    if not cur or not frame then return end
    local t = GetTime()
    if deleteAt and t - deleteAt <= N.CONFIRM then
        N.Delete(cur.id)
        N.Paint()
        return
    end
    deleteAt = t
    frame.del:SetText("Sure?")
    if C_Timer and C_Timer.After then
        C_Timer.After(N.CONFIRM, function()
            if frame and deleteAt and GetTime() - deleteAt >= N.CONFIRM - 0.01 then deleteAt = nil; frame.del:SetText("Delete") end
        end)
    end
end

-- opens the window, with the note of that id when given
function N.Open(id)
    if not frame then build() end
    if not frame then return false end
    if id then N.Select(id) end
    frame:Show()
    N.Paint()
    return true
end
function N.Toggle()
    if frame and frame:IsShown() then frame:Hide(); return end
    N.Open()
end
function N.Frame() return frame end

OMQ:On("MINIMAP_CTRL_RIGHT_CLICK", function() N.Toggle() end)
OMQ:RegisterCommand("notes", function() N.Toggle() end, "notepad (also Ctrl + right click on the minimap icon)")
