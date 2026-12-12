-- UI/Tracker.lua
-- The on-screen tracker. Two views:
--   zone - sections Here / This zone / Nearby / Pinned (Dungeon inside an instance)
--   all  - every quest in the log, collapsed rows, closest first (section 5a)
--
-- Redraws on MODEL_UPDATED (coalesced). Distances are polled every 2 s only while the All
-- view (or distance sort) is visible, and the order is not changed while the mouse is over
-- the tracker. Quest item buttons are secure: they are created, moved, shown and hidden only
-- out of combat; during combat only text changes are applied and the layout waits for
-- PLAYER_REGEN_ENABLED.

local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local W, T = ns.W, ns.Tracking
local root, frame, header, scroll, content
local zoneText, countText, viewButton, collapseButton, sortButton, noteText, grip
local rows, sections, items, avRows = {}, {}, {}, {}
local usedRows, usedSections, usedItems, usedAv = 0, 0, 0, 0
local pollTicker, fadeTicker
local ITEM_SIZE = 22
local PAD = 4

local function opt() return ns.db.tracker end

---------------------------------------------------------------------------
-- Pools
---------------------------------------------------------------------------

local function onRowClick(self, button)
    if not self.questID then return end
    if opt().view == "all" and self.isAllRow then
        local action = ns.Clicks.Resolve(ns.db.clicks.tracker, button, IsShiftKeyDown(), IsControlKeyDown(), IsAltKeyDown())
        if action == "open" and opt().expandOnClick then
            T.ToggleExpanded(ns.char.expanded, self.questID, opt().allowMultiExpand)
            Tracker.Refresh()
            return
        end
    end
    ns.Clicks.Click("tracker", self.questID, button, self)
end

local function rowTooltip(self)
    local e = self.questID and ns.Model.byID[self.questID]
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local c = W.DifficultyColor(e)
    GameTooltip:SetText(W.TitleText(e), c[1], c[2], c[3])
    local names = {}
    for _, key in ipairs(ns.Model.ZoneList(e)) do names[#names + 1] = ns.Zones.Name(key) end
    if #names > 0 then GameTooltip:AddLine(table.concat(names, ", "), 0.8, 0.8, 0.8, true) end
    if e.xp then GameTooltip:AddLine(e.xp .. " XP", 0.6, 0.8, 1) end
    if ns.char.pinned[e.questID] then GameTooltip:AddLine("Pinned", 0.3, 0.83, 0.71) end
    if ns.char.custom[e.questID] then GameTooltip:AddLine("In Custom", 0.3, 0.83, 0.71) end
    W.AddPartyLines(GameTooltip, e)
    W.AddClickTips(GameTooltip, opt(), ns.db.clicks.tracker)
    GameTooltip:Show()
end

local function newRow()
    local r = CreateFrame("Button", nil, content)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    r:SetScript("OnClick", onRowClick)
    r:SetScript("OnEnter", rowTooltip)
    r.zbTip = true
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.glow = r:CreateTexture(nil, "BACKGROUND")
    r.glow:SetAllPoints()
    r.glow:SetTexture("Interface\\Buttons\\WHITE8x8")
    r.arrow = CreateFrame("Button", nil, r)
    r.arrow:SetSize(14, 14)
    r.arrow.tex = r.arrow:CreateTexture(nil, "ARTWORK")
    r.arrow.tex:SetAllPoints()
    r.arrow:SetScript("OnClick", function()
        if r.questID then
            T.ToggleExpanded(ns.char.expanded, r.questID, opt().allowMultiExpand)
            Tracker.Refresh()
        end
    end)
    r.title = W.Text(r, "title")
    r.title:SetWordWrap(false)
    r.right = W.Text(r, "small")
    r.right:SetJustifyH("RIGHT")
    r.lines = {}
    return r
end

local function getRow()
    usedRows = usedRows + 1
    local r = rows[usedRows]
    if not r then
        r = newRow()
        rows[usedRows] = r
    end
    r:Show()
    return r
end

local function rowLine(r, i)
    local fs = r.lines[i]
    if not fs then
        fs = W.Text(r, "body")
        fs:SetWordWrap(true)
        fs.pre = W.Text(r, "body")      -- "- 0/1": the wrapped text hangs to the right of it
        fs.pre:SetWordWrap(false)
        r.lines[i] = fs
    end
    fs:Show()
    return fs
end

-- An objective line "- 0/1 Ancient Idol" as its bullet-and-count prefix and its text.
-- Lines without a bullet come back whole (prefix nil).
local function splitBullet(text)
    if type(text) ~= "string" or text:sub(1, 2) ~= "- " then return nil, text end
    local rest = text:sub(3)
    local count, body = rest:match("^(%d+%s*/%s*%d+)%s+(.+)$")
    if count then return "- " .. count, body end
    return "-", rest
end
Tracker.SplitBullet = splitBullet

-- Fill one line: prefix at x, text right of it, wrapping within `room` pixels from x.
local function fillLine(r, fs, text, role, x, y, room)
    local pre, body = splitBullet(text)
    W.SetRole(fs, role)
    fs:ClearAllPoints()
    if pre then
        fs.pre:SetText(pre)
        W.SetRole(fs.pre, role)
        fs.pre:ClearAllPoints()
        fs.pre:SetPoint("TOPLEFT", r, "TOPLEFT", x, y)
        fs.pre:Show()
        local w = (fs.pre:GetStringWidth() or 0) + 4
        fs:SetPoint("TOPLEFT", fs.pre, "TOPRIGHT", 4, 0)
        room = room - w
    else
        fs.pre:Hide()
        fs:SetPoint("TOPLEFT", r, "TOPLEFT", x, y)
    end
    fs:SetText(body)
    fs:SetWidth(math.max(room, 40))
end

local function getSection()
    usedSections = usedSections + 1
    local s = sections[usedSections]
    if not s then
        s = CreateFrame("Button", nil, content)
        s.text = W.Text(s, "header")
        s.text:SetPoint("LEFT", 2, 0)
        s.hl = s:CreateTexture(nil, "HIGHLIGHT")
        s.hl:SetAllPoints()
        s:SetScript("OnClick", function(self)
            ns.char.collapsed[self.key] = not ns.char.collapsed[self.key] or nil
            Tracker.Refresh()
        end)
        sections[usedSections] = s
    end
    s:Show()
    return s
end

-- Secure quest item button (created out of combat only).
local function getItemButton()
    if InCombatLockdown() then return nil end
    usedItems = usedItems + 1
    local b = items[usedItems]
    if not b then
        -- Parented to the tracker frame, not the scrolled list: the button hangs outside the list's
        -- edge, where the scroll frame would clip it.
        b = CreateFrame("Button", "ZoneboundItemButton" .. usedItems, frame, "SecureActionButtonTemplate")
        b:SetSize(ITEM_SIZE, ITEM_SIZE)
        -- Above the quest rows (same parent): a row made after the button would otherwise sit on
        -- top of it and take the click (opening the log instead of using the item).
        b:SetFrameLevel(frame:GetFrameLevel() + 10)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "item")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.count:SetPoint("BOTTOMRIGHT", -1, 1)
        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints()
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", function(self)
            if not self.itemID then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        items[usedItems] = b
    end
    return b
end

local function releaseAll()
    for i = 1, #rows do
        local r = rows[i]
        r:Hide()
        r.questID = nil
        for _, fs in ipairs(r.lines) do fs:Hide(); fs.pre:Hide() end
    end
    for i = 1, #sections do sections[i]:Hide() end
    for i = 1, #avRows do avRows[i]:Hide() end
    usedRows, usedSections, usedAv = 0, 0, 0
    if not InCombatLockdown() then
        for i = 1, #items do items[i]:Hide(); items[i]:ClearAllPoints() end
        usedItems = 0
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local SECTION_TITLES = { here = "Here", zone = "This zone", nearby = "Nearby", pinned = "Pinned", dungeon = "Dungeon",
    available = "Available nearby" }

local function lineHeight()
    return (ns.db.style.fontSize or 12) + 3
end

-- Item button for a quest row (or nil): placed outside the tracker beside the row (placeItems).
local function attachItem(r, e, y)
    if not opt().itemButtons then return false end
    local itemID, texture, _, showWhenComplete = ns.QuestAPI.SpecialItem(e.questID)
    if not itemID or (e.complete == 1 and not showWhenComplete) then return false end
    if InCombatLockdown() then
        Tracker.needLayout = true
        return false
    end
    local b = getItemButton()
    if not b then return false end
    b.itemID = itemID
    b:SetAttribute("item", "item:" .. itemID)
    b.icon:SetTexture(texture or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)))
    local n = GetItemCount and GetItemCount(itemID) or 0
    b.count:SetText(n > 1 and n or "")
    Tracker.UpdateCooldown(b)
    b.zbY = y
    b:SetFrameLevel(frame:GetFrameLevel() + 10)
    r.item = b
    return true
end

-- Item buttons sit just outside the tracker beside their quest: on the left, or on the right
-- when the tracker grows rightwards (it is then anchored on its left, often at the screen edge).
-- Positions follow the list's scroll; a button whose quest is scrolled out of view is hidden.
-- Secure frames: only out of combat (in combat the list doesn't scroll while buttons are out).
function Tracker.PlaceItems()
    if InCombatLockdown() then
        Tracker.needLayout = true
        return
    end
    local right = tostring(opt().grow or ""):find("Right$") ~= nil
    local offset, viewH = scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
    for i = 1, usedItems do
        local b = items[i]
        local top = (b.zbY or 0) - offset
        b:ClearAllPoints()
        if top < 0 or top + ITEM_SIZE > viewH + 1 then
            b:Hide()
        else
            if right then
                b:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, -top - 1)
            else
                b:SetPoint("TOPRIGHT", scroll, "TOPLEFT", -4, -top - 1)
            end
            b:Show()
        end
    end
end

-- The item's cooldown sweep on its button (the Cooldown frame isn't secure: fine in combat too).
function Tracker.UpdateCooldown(b)
    local start, duration = ns.QuestAPI.ItemCooldown(b.itemID)
    if duration > 0 then
        b.cd:SetCooldown(start, duration)
    else
        b.cd:Clear()
    end
end

function Tracker.UpdateCooldowns()
    for i = 1, usedItems do
        local b = items[i]
        if b and b:IsShown() then Tracker.UpdateCooldown(b) end
    end
end

local function objectiveColor(o)
    return o.finished and "done" or "objective"
end

-- Draw one quest row at y. expanded: show objectives (zone view: always). Returns height.
local function drawQuest(e, y, width, opts)
    local r = getRow()
    r.questID = e.questID
    r.isAllRow = opts.all
    r.item = nil
    local lh = lineHeight()
    local a = ns.Styles.Accent(ns.db.style)
    r.hl:SetColorTexture(a[1], a[2], a[3], 0.12)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    r:SetWidth(width)

    local left = PAD
    if opts.all then
        r.arrow:Show()
        r.arrow:ClearAllPoints()
        r.arrow:SetPoint("TOPLEFT", r, "TOPLEFT", 2, -1)
        r.arrow.tex:SetTexture(opts.expanded and "Interface\\Buttons\\UI-MinusButton-Up"
            or "Interface\\Buttons\\UI-PlusButton-Up")
        left = 18
    else
        r.arrow:Hide()
    end

    local hasItem = (not opts.all or opts.expanded) and attachItem(r, e, y)
    local rightPad = PAD

    -- Right text: distance hint (All view), or how far a ready quest's turn-in is and XP.
    local right
    if opts.all and opt().distanceHint then
        right = opts.hint or ""
    else
        local parts = {}
        if e.complete == 1 and opt().readyDistance and e.distance then parts[1] = T.DistanceText(e.distance) end
        if opt().showXP and e.xp then parts[#parts + 1] = e.xp .. " xp" end
        right = table.concat(parts, "  ")
    end
    if ns.char.pinned[e.questID] then right = (right ~= "" and right .. " " or "") .. "|cff4cd3b6*|r" end
    r.right:SetText(right)
    W.SetRole(r.right, "muted")
    r.right:ClearAllPoints()
    r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -rightPad, -1)

    local c = W.DifficultyColor(e)
    r.title:SetText(W.TitleText(e))
    r.title:SetTextColor(c[1], c[2], c[3])
    r.title:ClearAllPoints()
    r.title:SetPoint("TOPLEFT", r, "TOPLEFT", left, -1)
    r.title:SetPoint("RIGHT", r.right, "LEFT", -4, 0)

    local h = lh + 2
    local n = 0
    local function addLine(text, role)
        n = n + 1
        local fs = rowLine(r, n)
        -- An explicit width, so a long objective wraps (under its own text, not under "- 0/1")
        -- and its height is measured wrapped.
        fillLine(r, fs, text, role, left + 10, -h, width - left - 10 - rightPad)
        h = h + math.max(lh, fs:GetStringHeight() + 1)
    end

    local ready = e.complete == 1
    if ready then
        r.glow:Show()
        local rc = W.Color("ready")
        r.glow:SetColorTexture(1, 1, 1, 1)
        local ok = CreateColor and pcall(r.glow.SetGradient, r.glow, "HORIZONTAL",
            CreateColor(rc[1], rc[2], rc[3], 0.25), CreateColor(rc[1], rc[2], rc[3], 0))
        if not ok then r.glow:SetColorTexture(rc[1], rc[2], rc[3], 0.15) end
    else
        r.glow:Hide()
    end

    if opts.all and not opts.expanded then
        if ready then
            r.title:SetText(W.TitleText(e) .. "  " .. ns.Styles.Wrap(W.Color("ready"), "(ready)"))
        end
    else
        if ready then addLine("Ready to turn in", "ready") end
        if e.complete == -1 then addLine("Failed", "muted") end
        if not ready or opt().completedObjectives then
            for _, o in ipairs(e.objectives) do
                if o.text and o.text ~= "" then addLine("- " .. o.text, objectiveColor(o)) end
            end
        end
        if opts.all then
            local names = {}
            for _, key in ipairs(ns.Model.ZoneList(e)) do names[#names + 1] = ns.Zones.Name(key) end
            if #names > 0 then addLine(table.concat(names, ", "), "muted") end
        end
    end
    for i = n + 1, #r.lines do r.lines[i]:Hide(); r.lines[i].pre:Hide() end
    r.lineCount = n
    if hasItem then h = math.max(h, ITEM_SIZE + 4) end
    h = h + 2
    r:SetHeight(h)
    return h
end

local function drawSection(key, count, y, width)
    local s = getSection()
    s.key = key
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    s:SetSize(width, lineHeight() + 4)
    local a = ns.Styles.Accent(ns.db.style)
    s.hl:SetColorTexture(a[1], a[2], a[3], 0.12)
    local mark = ns.char.collapsed[key] and "+ " or "- "
    s.text:SetText(mark .. (SECTION_TITLES[key] or key) .. " (" .. count .. ")")
    W.SetRole(s.text, "section")
    return lineHeight() + 6
end

-- Available nearby: quests to pick up, one line each ("[12] Name    320 yd"). Not quest-log
-- rows, so no click actions: hover for the quest giver, click to open the map there.
local function availableTooltip(self)
    local a = self.available
    if not a then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local c = T.DIFFICULTY_COLORS[a.difficulty] or T.DIFFICULTY_COLORS.difficult
    GameTooltip:SetText(ns.QuestAPI.LevelTag(a.level, a.questID) .. " " .. (a.name or "?"), c[1], c[2], c[3])
    GameTooltip:AddLine("Available to pick up", 1, 0.82, 0)
    if a.giver then GameTooltip:AddLine("From: " .. a.giver, 1, 1, 1) end
    local where = a.area and ns.Zones.Name(ns.Zones.Normalize(a.area))
    GameTooltip:AddLine(T.DistanceText(a.distance) .. (where and (" in " .. where) or ""), 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Click: open the map there", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Ctrl-click: waypoint to the quest giver", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Alt-click: ignore this quest", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function getAvailableRow()
    usedAv = usedAv + 1
    local r = avRows[usedAv]
    if not r then
        r = CreateFrame("Button", nil, content)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.right = W.Text(r, "small")
        r.right:SetJustifyH("RIGHT")
        r.right:SetPoint("RIGHT", -PAD, 0)
        r.title = W.Text(r, "body")
        r.title:SetWordWrap(false)
        r.title:SetPoint("LEFT", PAD + 6, 0)
        r.title:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
        r:SetScript("OnEnter", availableTooltip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            local q = self.available
            if not q then return end
            if IsControlKeyDown() then
                ns.Available.Waypoint(q)
            elseif IsAltKeyDown() then
                GameTooltip:Hide()
                ns.Available.Ignore(q.questID, q.name)
            else
                local m = q.area and ns.Zones.MapForArea(q.area)
                if m and OpenWorldMap then OpenWorldMap(m) end
            end
        end)
        avRows[usedAv] = r
    end
    r:Show()
    return r
end

local function drawAvailable(y, width)
    if not opt().availableNearby then return 0 end
    local list = ns.Available.Nearby()
    if #list == 0 then return 0 end                         -- nothing near: no section at all
    local h = drawSection("available", #list, y, width)
    if ns.char.collapsed.available then return h end
    local a = ns.Styles.Accent(ns.db.style)
    for _, q in ipairs(list) do
        local r = getAvailableRow()
        r.available = q
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + h))
        r:SetSize(width, lineHeight() + 2)
        r.hl:SetColorTexture(a[1], a[2], a[3], 0.12)
        local c = T.DIFFICULTY_COLORS[q.difficulty] or T.DIFFICULTY_COLORS.difficult
        r.title:SetText(ns.QuestAPI.LevelTag(q.level, q.questID) .. " " .. (q.name or "?"))
        r.title:SetTextColor(c[1], c[2], c[3])
        r.right:SetText(T.DistanceText(q.distance))
        W.SetRole(r.right, "muted")
        h = h + lineHeight() + 2
    end
    return h + 2
end

local function hintFor(e, fallback)
    if not fallback and e.bucket == 1 and e.distance then return T.DistanceText(e.distance) end
    if not fallback and e.bucket == 2 then return "Other continent" end
    local list = ns.Model.ZoneList(e)
    return list[1] and ns.Zones.Name(list[1]) or ""
end

local function updateHeader(shownCount)
    local zone = ns.Model.zone or {}
    local view = opt().view
    zoneText:SetText(view == "all" and "All quests" or view == "custom" and "Custom" or (zone.name or "?"))
    W.SetRole(zoneText, "heading")
    local state = T.LogState(ns.Model.count, ns.Model.max)
    local uc = ns.Styles.USAGE_COLORS[state]
    countText:SetText(string.format("%d  %s%d/%d|r", shownCount, ns.Styles.Hex(uc), ns.Model.count, ns.Model.max))
    countText.state = state
    viewButton:SetLabel(Tracker.VIEW_NAMES[view] or "Zone")
    collapseButton:SetShown(view == "all")
    -- Every view: quick switch between lowest level first and closest first.
    sortButton:SetLabel(Tracker.SORT_LABELS[opt().sort] or "Level")
    countText:ClearAllPoints()
    countText:SetPoint("RIGHT", view == "all" and collapseButton or sortButton, "LEFT", -4, 0)
end

-- Height. By default the tracker flows: it fits its quests, growing from the fixed corner up
-- to the screen edge (anything beyond that scrolls). Dragging the corner grip sets a size of
-- your own (opt().height); the list then scrolls inside it. "Automatic height" goes back.
local AUTO_FALLBACK = 420

-- Room for the list between the fixed corner and the screen edge.
function Tracker.HeightLimit()
    local s = frame:GetScale()
    local screen = UIParent:GetHeight() / s
    local top, bottom = frame:GetTop(), frame:GetBottom()
    if not (top and bottom) then return AUTO_FALLBACK end
    local room
    if T.GrowCorner(opt().grow):find("TOP") then
        room = top - 8
    else
        room = screen - bottom - 8
    end
    return math.max(60, math.floor(room - header:GetHeight() - 4))
end

-- List height for content of height y.
function Tracker.ListHeight(y)
    if ns.char.collapsed.__all then return 0 end
    local fixed = tonumber(opt().height)
    if fixed then return math.max(1, fixed - header:GetHeight() - 4) end
    return math.min(y, Tracker.HeightLimit())
end

function Tracker.AutoHeight()
    opt().height = nil
    Tracker.Refresh()
end

local function layout()
    if not frame then return end
    Tracker.needLayout = false
    releaseAll()
    local width = opt().width
    frame:SetWidth(width)
    content:SetWidth(width)
    local y = 0
    local shownCount = 0
    local all = opt().view == "all"
    noteText:Hide()

    if ns.char.collapsed.__all then
        updateHeader(0)
    elseif opt().view == "custom" then
        if Tracker.NeedDistances() then ns.Model.UpdateDistances() end
        local list = ns.Model.CustomList()
        T.Sort(list, opt().sort, opt().completed)
        for _, e in ipairs(list) do
            y = y + drawQuest(e, y, width, {})
        end
        shownCount = #list
        if shownCount == 0 then
            noteText:SetText("Nothing picked yet. Right-click a quest and choose \"Add to Custom\".")
            noteText:Show()
            y = y + lineHeight() * 2
        end
        y = y + drawAvailable(y, width)
        updateHeader(shownCount)
    elseif all then
        local havePos = ns.Model.UpdateDistances()
        local list, fallback = T.SortAll(ns.Model.entries, havePos)
        -- Closest first keeps the continent buckets; any other order sorts the whole list.
        if opt().sort ~= "distance" then
            T.Sort(list, opt().sort, opt().completed)
        elseif fallback then
            noteText:SetText("Sorted by level (distance unavailable)")
            noteText:Show()
            y = y + lineHeight() + 2
        end
        for _, e in ipairs(list) do
            local expanded = ns.char.expanded[e.questID] == true
            y = y + drawQuest(e, y, width, { all = true, expanded = expanded, hint = hintFor(e, fallback) })
        end
        shownCount = #list
        y = y + drawAvailable(y, width)
        updateHeader(shownCount)
    else
        if Tracker.NeedDistances() then ns.Model.UpdateDistances() end
        for _, sec in ipairs(ns.Model.Sections()) do
            y = y + drawSection(sec.key, #sec.items, y, width)
            shownCount = shownCount + #sec.items
            if not ns.char.collapsed[sec.key] then
                T.Sort(sec.items, opt().sort, opt().completed)
                for _, e in ipairs(sec.items) do
                    y = y + drawQuest(e, y, width, {})
                end
            end
        end
        if shownCount == 0 and ns.db.general.enabled then
            noteText:SetText(ns.QuestieData.Available() and "No tracked quests here." or
                "No tracked quests here. Install Questie or QuestieDB for objective and turn-in matching.")
            noteText:Show()
            y = y + lineHeight() * 2
        end
        y = y + drawAvailable(y, width)
        updateHeader(shownCount)
    end
    content:SetHeight(math.max(1, y))
    local h = Tracker.ListHeight(y)
    scroll:SetHeight(math.max(1, h))
    frame:SetHeight(header:GetHeight() + h + 4)
    W.ClampScroll(scroll, content)
    Tracker.PlaceItems()
end

-- During combat with secure buttons out: only update texts that fit the current layout.
local function updateTextsOnly()
    for i = 1, usedRows do
        local r = rows[i]
        local e = r.questID and ns.Model.byID[r.questID]
        if e and r.lineCount and r.lineCount > 0 then
            local texts = {}
            if e.complete == 1 then texts[#texts + 1] = { "Ready to turn in", "ready" } end
            if e.complete ~= 1 or opt().completedObjectives then
                for _, o in ipairs(e.objectives) do
                    if o.text and o.text ~= "" then texts[#texts + 1] = { "- " .. o.text, objectiveColor(o) } end
                end
            end
            for j = 1, math.min(#texts, r.lineCount) do
                local fs = r.lines[j]
                local pre, body = splitBullet(texts[j][1])
                if pre and fs.pre:IsShown() then fs.pre:SetText(pre); W.SetRole(fs.pre, texts[j][2]) end
                fs:SetText(pre and fs.pre:IsShown() and body or texts[j][1])
                W.SetRole(fs, texts[j][2])
            end
        end
    end
end

function Tracker.Refresh()
    if not frame then return end
    local show = ns.db.general.enabled and opt().shown
    if not show then
        if not InCombatLockdown() or usedItems == 0 then frame:Hide() end
        return
    end
    if InCombatLockdown() and usedItems > 0 then
        updateTextsOnly()
        ns.OutOfCombat("trackerLayout", Tracker.Refresh)
        return
    end
    frame:Show()
    layout()
    if Tracker.needLayout then ns.OutOfCombat("trackerLayout", Tracker.Refresh) end
end

local function queueRefresh()
    ns.Throttle("tracker", 0.1, Tracker.Refresh)
end
Tracker.QueueRefresh = queueRefresh

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------

-- Re-anchor the frame by its grow corner without moving it, and save that. Dragging and
-- resizing leave the frame anchored by whatever corner the client picks, so this runs after both.
local function savePosition()
    local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not (left and right and top and bottom) then return end
    local s = frame:GetScale()
    local corner, x, y = T.GrowAnchor(opt().grow, left, right, top, bottom,
        UIParent:GetWidth() / s, UIParent:GetHeight() / s)
    frame:ClearAllPoints()
    frame:SetPoint(corner, UIParent, corner, x, y)
    opt().point = { corner, "UIParent", corner, x, y }
end

local function applyPosition()
    local p = opt().point
    frame:ClearAllPoints()
    local d = ns.TRACKER_POINT
    frame:SetPoint(p[1] or d[1], UIParent, p[3] or d[3], p[4] or d[4], p[5] or d[5])
    if p[1] ~= T.GrowCorner(opt().grow) then savePosition() end
end

-- The resize grip sits in the corner opposite the fixed one (the corner that moves) and
-- resizes width and height from there.
local function placeGrip()
    local anchor = T.GrowCorner(opt().grow)
    local left = anchor:find("RIGHT") ~= nil
    local top = anchor:find("BOTTOM") ~= nil
    local corner = (top and "TOP" or "BOTTOM") .. (left and "LEFT" or "RIGHT")
    grip:ClearAllPoints()
    grip:SetPoint(corner, 0, 0)
    grip.side = corner
    for _, tex in ipairs({ grip:GetNormalTexture(), grip:GetHighlightTexture() }) do
        local l, r = 0, 1
        local t, b = 0, 1
        if left then l, r = 1, 0 end
        if top then t, b = 1, 0 end
        tex:SetTexCoord(l, r, t, b)
    end
end

local function logTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(string.format("Quest log %d/%d", ns.Model.count, ns.Model.max), 1, 0.82, 0)
    if self.state ~= "ok" then
        GameTooltip:AddLine("Near the cap. Quests you could drop:", 1, 0.6, 0.1)
        local drop = T.DropSuggestions(ns.Model.entries, ns.QuestAPI.PlayerLevel(), ns.QuestAPI.GreenRange(), 5)
        for _, e in ipairs(drop) do
            local c = W.DifficultyColor(e)
            GameTooltip:AddDoubleLine(W.TitleText(e), e.xp and (e.xp .. " xp") or "", c[1], c[2], c[3], 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:Show()
end

-- Optional dark background behind the quests, by default only out of combat so the fight
-- stays clear. A plain texture: shown and hidden freely in combat.
function Tracker.UpdateBackground(inCombat)
    if not frame then return end
    if inCombat == nil then inCombat = InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) end
    frame.zbShade = frame.zbShade or frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    frame.zbShade:SetAllPoints()
    frame.zbShade:SetColorTexture(0, 0, 0, tonumber(opt().backgroundAlpha) or 0.5)
    local show = opt().background and (opt().backgroundCombat or not inCombat)
    frame.zbShade:SetShown(show and true or false)
    return frame.zbShade:IsShown()
end

function Tracker.ApplySettings()
    if not frame then return end
    W.ApplyFonts()
    frame:SetScale(opt().scale or 1)
    W.Backdrop(frame, "tracker")
    Tracker.UpdateBackground()
    viewButton:Restyle()
    collapseButton:Restyle()
    sortButton:Restyle()
    frame:SetMovable(true)
    ns.OutOfCombat("trackerPosition", function()
        applyPosition()
        placeGrip()
    end)
    grip:SetShown(not opt().locked)
    W.SetRole(noteText, "muted")
    -- Hide in combat through a state driver (works on a frame holding secure buttons).
    ns.OutOfCombat("trackerDriver", function()
        UnregisterStateDriver(root, "visibility")
        if opt().hideInCombat then
            RegisterStateDriver(root, "visibility", "[combat] hide; show")
        else
            root:Show()
        end
    end)
    Tracker.UpdateTickers()
    Tracker.Refresh()
end

-- Distances matter: the All view, closest-first sorting, or a ready quest showing how far
-- its turn-in is.
local function anyReady()
    for _, e in ipairs(ns.Model.entries or {}) do
        if e.complete == 1 then return true end
    end
    return false
end

function Tracker.NeedDistances()
    return opt().view == "all" or opt().sort == "distance" or (opt().readyDistance and anyReady())
        or opt().availableNearby
end

function Tracker.UpdateTickers()
    if pollTicker then pollTicker:Cancel() pollTicker = nil end
    local needPoll = opt().view == "all" or opt().sort == "distance" or opt().readyDistance or opt().availableNearby
    if needPoll and opt().shown and ns.db.general.enabled then
        pollTicker = C_Timer.NewTicker(2, function()
            if frame:IsVisible() and not frame:IsMouseOver() and Tracker.NeedDistances() then
                ns.Model.UpdateDistances(true)
                Tracker.Refresh()
            end
        end)
    end
    if fadeTicker then fadeTicker:Cancel() fadeTicker = nil end
    if opt().fade then
        fadeTicker = C_Timer.NewTicker(0.25, function()
            frame:SetAlpha(frame:IsMouseOver() and 1 or opt().fadeAlpha)
        end)
    else
        frame:SetAlpha(1)
    end
end

function Tracker.SetView(view)
    opt().view = view
    Tracker.UpdateTickers()
    Tracker.Refresh()
    ns.Fire("VIEW_CHANGED", view)
end

-- Views, in the order the header button cycles through them.
Tracker.VIEWS = { "zone", "all", "custom" }
Tracker.VIEW_NAMES = { zone = "Zone", all = "All", custom = "Custom" }

function Tracker.ToggleView()
    local cur = opt().view
    for i, v in ipairs(Tracker.VIEWS) do
        if v == cur then
            Tracker.SetView(Tracker.VIEWS[i % #Tracker.VIEWS + 1])
            return
        end
    end
    Tracker.SetView("zone")
end

local function viewMenu(anchor)
    local menu = { { text = "View", isTitle = true } }
    for _, v in ipairs(Tracker.VIEWS) do
        menu[#menu + 1] = { text = (v == opt().view and "> " or "  ") .. Tracker.VIEW_NAMES[v],
            func = function() Tracker.SetView(v) end }
    end
    ns.ContextMenu.Open(anchor, menu)
end

function Tracker.Toggle()
    opt().shown = not opt().shown
    Tracker.UpdateTickers()
    Tracker.Refresh()
end

Tracker.SORT_LABELS = { level = "Level", levelDesc = "Level-", xp = "XP", distance = "Near",
    progress = "Prog", name = "Name" }

-- Header sort button: closest first <-> lowest level first (other sorts go to closest first).
function Tracker.ToggleSort()
    opt().sort = opt().sort == "distance" and "level" or "distance"
    Tracker.UpdateTickers()
    Tracker.Refresh()
end

function Tracker.CollapseAll()
    for q in pairs(ns.char.expanded) do ns.char.expanded[q] = nil end
    Tracker.Refresh()
end

local function build()
    root = CreateFrame("Frame", "ZoneboundTrackerRoot", UIParent)
    root:SetAllPoints(UIParent)
    root:SetFrameStrata("LOW")
    frame = CreateFrame("Frame", "ZoneboundTracker", root)
    frame:SetClampedToScreen(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(150, 60, 600, 2000) end
    frame:SetSize(opt().width, 100)
    applyPosition()

    header = CreateFrame("Button", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(22)
    header:RegisterForDrag("LeftButton")
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    header:SetScript("OnDragStart", function() if not opt().locked then frame:StartMoving() end end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePosition()
    end)
    header:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            ns.ContextMenu.Open(header, {
                { text = "Zonebound", isTitle = true },
                { text = opt().locked and "Unlock" or "Lock", func = function()
                    opt().locked = not opt().locked
                    Tracker.ApplySettings()
                end },
                { text = "Automatic height", disabled = opt().height == nil, func = Tracker.AutoHeight },
                { text = "Reset this zone's memory", func = function() ns.Model.ResetZone() end },
                { text = "Settings", func = function() ns.Settings.Open() end },
            })
        else
            ns.char.collapsed.__all = not ns.char.collapsed.__all or nil
            Tracker.Refresh()
        end
    end)

    zoneText = W.Text(header, "header")
    zoneText:SetPoint("LEFT", 4, 0)
    zoneText:SetWordWrap(false)
    viewButton = W.Button(header, "Zone", 46, 16, function(self, button)
        if button == "RightButton" then viewMenu(self) else Tracker.ToggleView() end
    end)
    viewButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    viewButton:SetPoint("RIGHT", -2, 0)
    W.Tooltip(viewButton, { "View", "Click: next view (Zone, All, Custom).",
        "Right-click: pick a view.", "Custom shows the quests you add from a quest's right-click menu." })
    countText = CreateFrame("Button", nil, header)
    countText:SetSize(70, 18)
    sortButton = W.Button(header, "Level", 40, 16, function() Tracker.ToggleSort() end)
    sortButton:SetPoint("RIGHT", viewButton, "LEFT", -3, 0)
    collapseButton = W.Button(header, "-", 16, 16, function() Tracker.CollapseAll() end)
    collapseButton:SetPoint("RIGHT", sortButton, "LEFT", -3, 0)
    W.Tooltip(collapseButton, { "Collapse all" })
    W.Tooltip(sortButton, function()
        return { "Sort", "Click: switch between lowest level first (Level) and closest first (Near).",
            "More orders in Settings > Tracker > Sort by." }
    end)
    countText:SetPoint("RIGHT", collapseButton, "LEFT", -4, 0)
    countText.fs = W.Text(countText, "small")
    countText.fs:SetPoint("RIGHT")
    countText.fs:SetJustifyH("RIGHT")
    function countText:SetText(t) self.fs:SetText(t) end
    countText:SetScript("OnEnter", logTooltip)
    countText:SetScript("OnLeave", function() GameTooltip:Hide() end)
    zoneText:SetPoint("RIGHT", countText, "LEFT", -4, 0)

    noteText = W.Text(frame, "small")
    noteText:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 6, 0)
    noteText:SetPoint("RIGHT", -6, 0)

    scroll, content = W.Scroll(frame)
    scroll:HookScript("OnVerticalScroll", function() Tracker.PlaceItems() end)
    -- In combat the item buttons can't move, so the list doesn't scroll under them.
    local wheel = scroll:GetScript("OnMouseWheel")
    scroll:SetScript("OnMouseWheel", function(self, delta)
        if InCombatLockdown() and usedItems > 0 then return end
        wheel(self, delta)
    end)
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    scroll:SetHeight(100)

    grip = CreateFrame("Button", nil, frame)
    grip:SetSize(12, 12)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:SetScript("OnMouseDown", function() frame:StartSizing(grip.side or "BOTTOMLEFT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        opt().width = math.floor(frame:GetWidth() + 0.5)
        opt().height = math.floor(frame:GetHeight() + 0.5)
        savePosition()
        Tracker.Refresh()
    end)
    W.Tooltip(grip, { "Resize", "Drag to set the tracker's size; the list scrolls inside it.",
        "Right-click the header > Automatic height to fit the quests again." })
    placeGrip()
end

function Tracker.Start()
    opt().view = opt().defaultView or "zone"
    build()
    ns.Listen("MODEL_UPDATED", queueRefresh)
    ns.Listen("ZONE_SWITCHED", function(zone)
        if opt().collapseInInstance then
            ns.char.collapsed.__all = zone.instance and true or nil
        end
    end)
    ns.On("PLAYER_REGEN_ENABLED", function()
        Tracker.UpdateBackground(false)
        if Tracker.needLayout then queueRefresh() end
    end)
    ns.On("PLAYER_REGEN_DISABLED", function() Tracker.UpdateBackground(true) end)
    ns.On("BAG_UPDATE_DELAYED", queueRefresh)
    ns.On("BAG_UPDATE_COOLDOWN", function() Tracker.UpdateCooldowns() end)
    ns.On("SPELL_UPDATE_COOLDOWN", function() Tracker.UpdateCooldowns() end)
    Tracker.ApplySettings()
end

-- Global helpers for Bindings.xml.
function Zonebound_ToggleTracker() Tracker.Toggle() end
function Zonebound_ToggleView() Tracker.ToggleView() end
function Zonebound_ToggleLog() ns.QuestLog.Toggle() end
