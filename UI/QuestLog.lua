-- UI/QuestLog.lua
-- The quest log window (replaces L when "Replace quest log" is on).
-- Left: quests grouped like the tracker (Current zone) or by log header (All quests), with
-- search. Right: the selected quest's text, objectives, rewards and the zones it belongs to.

local _, ns = ...

local Log = {}
ns.QuestLog = Log

local W = ns.W
local frame, listScroll, listChild, detailScroll, detailChild
local scopeZone, scopeAll, scopeCustom, search, countText, titleText
local buttons = {}
local listRows, usedList = {}, 0
local detail = {}
local rewardButtons = {}
local selected
local textCache, rewardCache = {}, {} -- per quest: reading them selects the quest in the game's log

local SECTION_TITLES = { here = "Here", zone = "This zone", nearby = "Nearby", pinned = "Pinned", dungeon = "Dungeon" }

local function opt() return ns.db.log end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function listRow()
    usedList = usedList + 1
    local r = listRows[usedList]
    if not r then
        r = CreateFrame("Button", nil, listChild)
        r:SetHeight(18)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.xp = W.Text(r, "small")
        r.xp:SetPoint("RIGHT", -4, 0)
        r.xp:SetJustifyH("RIGHT")
        r.text = W.Text(r, "body")
        r.text:SetPoint("LEFT", 4, 0)
        r.text:SetPoint("RIGHT", r.xp, "LEFT", -4, 0)
        r.text:SetWordWrap(false)
        -- Zone headers (All quests tab): abandon every quest under it, confirming each.
        local ab = CreateFrame("Button", nil, r)
        ab:SetHeight(16)
        ab.label = W.Text(ab, "small")
        ab.label:SetPoint("RIGHT")
        ab.label:SetText("Abandon all")
        ab.label:SetTextColor(0.85, 0.35, 0.3)
        ab:SetWidth(ab.label:GetStringWidth() + 4)
        ab:SetPoint("RIGHT", -4, 0)
        ab:SetScript("OnClick", function(self)
            local ids = self:GetParent().groupIDs
            if ids and #ids > 0 then ns.Clicks.AbandonAll(ids) end
        end)
        ab:SetScript("OnEnter", function(self)
            self.label:SetTextColor(1, 0.45, 0.4)
            local p = self:GetParent()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Abandon all", 1, 0.82, 0)
            GameTooltip:AddLine(string.format("Abandon the %d quests in %s. You confirm each one: Yes, Skip or Stop.",
                p.groupIDs and #p.groupIDs or 0, p.header or "this zone"), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        ab:SetScript("OnLeave", function(self)
            self.label:SetTextColor(0.85, 0.35, 0.3)
            GameTooltip:Hide()
        end)
        ab:Hide()
        r.abandonAll = ab
        r:SetScript("OnClick", function(self, button)
            if self.questID then
                ns.Clicks.Click("log", self.questID, button, self)
            elseif self.header then
                ns.char.collapsed["log:" .. self.header] = not ns.char.collapsed["log:" .. self.header] or nil
                Log.Refresh()
            end
        end)
        r:SetScript("OnEnter", function(self)
            local e = self.questID and ns.Model.byID[self.questID]
            if not e then return end
            local party = e.party and #e.party > 0
            if not (W.ClickTipsMode(opt()) ~= "never" or party) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(W.TitleText(e), 1, 0.82, 0)
            W.AddPartyLines(GameTooltip, e)
            W.AddClickTips(GameTooltip, opt(), ns.db.clicks.log)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.zbTip = true
        listRows[usedList] = r
    end
    r:Show()
    return r
end

local function matches(e, q)
    if not q then return true end
    if (e.title or ""):lower():find(q, 1, true) then return true end
    for _, o in ipairs(e.objectives or {}) do
        if (o.text or ""):lower():find(q, 1, true) then return true end
    end
    return false
end

local function drawList()
    for i = 1, #listRows do
        listRows[i]:Hide()
        listRows[i].questID, listRows[i].header, listRows[i].groupIDs = nil, nil, nil
        listRows[i].abandonAll:Hide()
    end
    usedList = 0
    local q = search:GetText()
    q = q and q:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    if q == "" then q = nil end
    local groups = {}
    if opt().scope == "zone" then
        -- Every quest of the zone (tracked or not), grouped like the tracker.
        local all = {}
        for _, e in ipairs(ns.Model.entries) do all[e.questID] = true end
        local secs = ns.Tracking.Sections(ns.Model.entries, {
            current = ns.Model.zone and ns.Model.zone.key, inInstance = ns.Model.zone and ns.Model.zone.instance,
            dungeonMode = ns.db.rules.dungeonMode, shown = all, pinned = ns.char.pinned, hidden = {},
            nearby = ns.db.rules.nearby, adjacent = ns.db.rules.nearby and ns.Model.zone
                and type(ns.Model.zone.key) == "number" and ns.Zones.Adjacent(ns.Model.zone.key) or {},
            enabled = {},
        })
        for _, s in ipairs(secs) do
            groups[#groups + 1] = { title = SECTION_TITLES[s.key] or s.key, items = s.items }
        end
    elseif opt().scope == "custom" then
        groups[1] = { title = "Custom", items = ns.Model.CustomList() }
    else
        local byHeader, order = {}, {}
        for _, e in ipairs(ns.Model.entries) do
            local h = e.header or "Other"
            if not byHeader[h] then
                byHeader[h] = {}
                order[#order + 1] = h
            end
            table.insert(byHeader[h], e)
        end
        table.sort(order)
        for _, h in ipairs(order) do groups[#groups + 1] = { title = h, items = byHeader[h] } end
    end
    local y = 0
    local width = listScroll:GetWidth()
    local a = ns.Styles.Accent(ns.db.style)
    for _, g in ipairs(groups) do
        local visible = {}
        for _, e in ipairs(g.items) do if matches(e, q) then visible[#visible + 1] = e end end
        if #visible > 0 then
            ns.Tracking.Sort(visible, ns.db.tracker.sort, ns.db.tracker.completed)
            local collapsed = ns.char.collapsed["log:" .. g.title] and not q
            local h = listRow()
            h.header = g.title
            h:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -y)
            h:SetWidth(width)
            h.text:SetFontObject(W.Font("header"))
            h.text:SetText((collapsed and "+ " or "- ") .. g.title)
            h.xp:SetText("")
            if opt().scope == "all" and opt().abandonAll then
                h.groupIDs = {}
                for _, e in ipairs(visible) do h.groupIDs[#h.groupIDs + 1] = e.questID end
                h.abandonAll:Show()
            end
            W.SetRole(h.text, "section")
            h.sel:SetColorTexture(0, 0, 0, 0)
            h.hl:SetColorTexture(a[1], a[2], a[3], 0.1)
            y = y + 20
            if not collapsed then
                for _, e in ipairs(visible) do
                    local r = listRow()
                    r.questID = e.questID
                    r:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -y)
                    r:SetWidth(width)
                    r.text:SetFontObject(W.Font("body"))
                    local c = W.DifficultyColor(e)
                    local text = "  " .. W.TitleText(e)
                    if e.complete == 1 then text = text .. " " .. ns.Styles.Wrap(W.Color("ready"), "(ready)") end
                    if ns.char.pinned[e.questID] then text = text .. " |cff4cd3b6*|r" end
                    r.text:SetText(text)
                    r.xp:SetText(opt().showXP and e.xp and (e.xp .. " xp") or "")
                    W.SetRole(r.xp, "muted")
                    local tracked = ns.Model.IsTracked(e.questID)
                    r.text:SetTextColor(c[1], c[2], c[3], tracked and 1 or 0.6)
                    r.sel:SetColorTexture(a[1], a[2], a[3], e.questID == selected and 0.25 or 0)
                    r.hl:SetColorTexture(a[1], a[2], a[3], 0.12)
                    y = y + 18
                end
            end
        end
    end
    listChild:SetHeight(math.max(1, y))
    W.ClampScroll(listScroll, listChild)
end

---------------------------------------------------------------------------
-- Details
---------------------------------------------------------------------------

local function rewardButton(i)
    local b = rewardButtons[i]
    if not b then
        b = CreateFrame("Button", nil, detailChild)
        b:SetSize(150, 26)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(24, 24)
        b.icon:SetPoint("LEFT")
        b.name = W.Text(b, "small")
        b.name:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
        b.name:SetPoint("RIGHT")
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 0, 0)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.itemID then
                GameTooltip:SetItemByID(self.itemID)
            elseif self.kind and selected then
                ns.QuestAPI.WithSelected(selected, function() GameTooltip:SetQuestLogItem(self.kind, self.index) end)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rewardButtons[i] = b
    end
    b:Show()
    return b
end

---------------------------------------------------------------------------
-- Quest map (bottom of the details): the zone's map art, scaled to the pane, with the
-- unfinished objective spots (red), the turn-in once complete (?), and the player.
-- Uses the map's first art layer; nothing is drawn when the client has no art for it.
---------------------------------------------------------------------------

local qmap -- { frame, tiles = {}, pins = {}, player, label }
local PIN_LIMIT = 150

local function mapArt(mapID)
    local layers = ns.QuestAPI.Call("C_Map.GetMapArtLayers", mapID)
    local layer = type(layers) == "table" and layers[1]
    if not (layer and layer.layerWidth and layer.layerWidth > 0 and layer.tileWidth and layer.tileWidth > 0) then
        return nil
    end
    local textures = ns.QuestAPI.Call("C_Map.GetMapArtLayerTextures", mapID, 1)
    if type(textures) ~= "table" or #textures == 0 then return nil end
    return layer, textures
end

local function buildMap()
    local f = CreateFrame("Button", nil, detailChild)
    f:SetClipsChildren(true)
    f:RegisterForClicks("LeftButtonUp")
    f:SetScript("OnClick", function() if selected then ns.Clicks.ShowOnMap(selected) end end)
    W.Tooltip(f, { "Quest map", "Red: where the unfinished objectives are.", "?: where to turn it in.",
        "Click: open the world map." })
    f.border = f:CreateTexture(nil, "OVERLAY")
    f.border:SetPoint("TOPLEFT", -1, 1)
    f.border:SetPoint("BOTTOMRIGHT", 1, -1)
    f.border:SetColorTexture(0, 0, 0, 0)
    local label = W.Text(detailChild, "title")
    qmap = { frame = f, tiles = {}, pins = {}, label = label }
    qmap.player = f:CreateTexture(nil, "OVERLAY", nil, 7)
    qmap.player:SetTexture("Interface\\Minimap\\MinimapArrow")
    qmap.player:SetSize(18, 18)
end

local function pin(i)
    local t = qmap.pins[i]
    if not t then
        t = qmap.frame:CreateTexture(nil, "OVERLAY", nil, 2)
        qmap.pins[i] = t
    end
    t:Show()
    return t
end

-- Dark circle behind a turn-in "?" so it stands out on the map art. The portrait mask image is
-- a white circle; tinted black it makes the disc. (Masking a colour square didn't work on
-- Forever: it stayed square.)
local function pinBack(i)
    qmap.backs = qmap.backs or {}
    local b = qmap.backs[i]
    if not b then
        b = qmap.frame:CreateTexture(nil, "OVERLAY", nil, 1)
        b:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        b:SetVertexColor(0, 0, 0, 0.85)
        qmap.backs[i] = b
    end
    b:Show()
    return b
end

local function hideMap()
    if not qmap then return end
    qmap.frame:Hide()
    qmap.label:Hide()
end

-- The map's area images, drawn over the base art. "Revealed" (default) draws every area from
-- Data/MapOverlays.lua (Blizzard's overlay tables for this client build); "explored" draws only
-- the areas this character has explored, as the world map does. A map missing from the data
-- falls back to the explored areas.
local function overlayList(mapID)
    if opt().mapReveal ~= "explored" then
        local artID = ns.QuestAPI.Call("C_Map.GetMapArtID", mapID)
        local data = artID and ns.MAP_OVERLAYS and ns.MAP_OVERLAYS[artID]
        if data then
            local out = {}
            for _, s in ipairs(data) do
                local w, h, x, y, files = s:match("^(%d+):(%d+):(%d+):(%d+):([%d,]+)$")
                if w then
                    local ids = {}
                    for id in files:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
                    out[#out + 1] = { tonumber(w), tonumber(h), tonumber(x), tonumber(y), ids }
                end
            end
            return out
        end
    end
    local explored = ns.QuestAPI.Call("C_MapExplorationInfo.GetExploredMapTextures", mapID)
    local out = {}
    for _, t in ipairs(type(explored) == "table" and explored or {}) do
        if t.textureWidth and t.fileDataIDs then
            out[#out + 1] = { t.textureWidth, t.textureHeight, t.offsetX, t.offsetY, t.fileDataIDs }
        end
    end
    return out
end

-- Power-of-two file size holding a partial edge tile (as Blizzard's map does).
local function fileSize(pixels)
    local n = 16
    while n < pixels do n = n * 2 end
    return n
end

function Log.DrawOverlays(mapID, layer, scale)
    qmap.overlays = qmap.overlays or {}
    local used = 0
    local tw, th = layer.tileWidth, layer.tileHeight
    for _, o in ipairs(overlayList(mapID)) do
        local w, h, ox, oy, ids = o[1], o[2], o[3], o[4], o[5]
        local wide, tall = math.ceil(w / tw), math.ceil(h / th)
        for j = 1, tall do
            local ph, fh = th, th
            if j == tall then
                ph = h % th
                if ph == 0 then ph = th end
                fh = fileSize(ph)
            end
            for k = 1, wide do
                local pw, fw = tw, tw
                if k == wide then
                    pw = w % tw
                    if pw == 0 then pw = tw end
                    fw = fileSize(pw)
                end
                local id = ids[(j - 1) * wide + k]
                if id then
                    used = used + 1
                    local t = qmap.overlays[used]
                    if not t then
                        t = qmap.frame:CreateTexture(nil, "ARTWORK")
                        qmap.overlays[used] = t
                    end
                    t:SetTexture(id)
                    t:SetTexCoord(0, pw / fw, 0, ph / fh)
                    t:SetSize(pw * scale, ph * scale)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", qmap.frame, "TOPLEFT", (ox + tw * (k - 1)) * scale,
                        -(oy + th * (j - 1)) * scale)
                    t:Show()
                end
            end
        end
    end
    for i = used + 1, #qmap.overlays do qmap.overlays[i]:Hide() end
    Log.overlaysDrawn = used -- for /zb probe and tests
end

-- Draws the map at y (pane coordinates); returns the new y.
local function drawMap(e, y, width)
    hideMap()
    if opt().showMap == false or not e.mapPoints or #e.mapPoints == 0 then return y end
    local cur = ns.Model.zone and ns.Model.zone.key
    local area, points = ns.Tracking.MapArea(e.mapPoints, cur, ns.Zones.Normalize)
    local mapID = area and ns.Zones.MapForArea(area, true)
    if not mapID then return y end
    local layer, textures = mapArt(mapID)
    if not layer then return y end
    if not qmap then buildMap() end

    local heading = ns.Styles.Hex(W.Color("heading"))
    qmap.label:ClearAllPoints()
    qmap.label:SetPoint("TOPLEFT", detailChild, "TOPLEFT", 4, -y)
    qmap.label:SetText(heading .. "Map|r  " .. (ns.Zones.Name(area) or ""))
    qmap.label:Show()
    y = y + 20

    local w = math.max(120, width - 4)
    local scale = w / layer.layerWidth
    local h = math.floor(layer.layerHeight * scale + 0.5)
    local f = qmap.frame
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", detailChild, "TOPLEFT", 4, -y)
    f:SetSize(w, h)
    f:Show()

    -- Map tiles, row by row.
    local cols = math.ceil(layer.layerWidth / layer.tileWidth)
    local tw, th = layer.tileWidth * scale, layer.tileHeight * scale
    for i, fileID in ipairs(textures) do
        local t = qmap.tiles[i]
        if not t then
            t = f:CreateTexture(nil, "BACKGROUND")
            qmap.tiles[i] = t
        end
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        t:SetTexture(fileID)
        t:SetSize(tw, th)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f, "TOPLEFT", col * tw, -row * th)
        t:Show()
    end
    for i = #textures + 1, #qmap.tiles do qmap.tiles[i]:Hide() end
    Log.DrawOverlays(mapID, layer, scale)

    -- Spots.
    local n = 0
    local turnin = e.complete == 1
    for _, p in ipairs(points) do
        if n >= PIN_LIMIT then break end
        n = n + 1
        local t = pin(n)
        local px, py = p.x / 100 * w, -p.y / 100 * h
        if turnin then
            t:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
            t:SetSize(16, 16)
            local b = pinBack(n)
            b:SetSize(20, 20)
            b:ClearAllPoints()
            b:SetPoint("CENTER", f, "TOPLEFT", px, py)
        else
            t:SetTexture("Interface\\COMMON\\Indicator-Red")
            t:SetSize(10, 10)
            if qmap.backs and qmap.backs[n] then qmap.backs[n]:Hide() end
        end
        t:ClearAllPoints()
        t:SetPoint("CENTER", f, "TOPLEFT", px, py)
    end
    for i = n + 1, #qmap.pins do qmap.pins[i]:Hide() end
    for i = n + 1, #(qmap.backs or {}) do qmap.backs[i]:Hide() end

    -- The player, when on this map.
    qmap.player:Hide()
    local pos = ns.QuestAPI.Call("C_Map.GetPlayerMapPosition", mapID, "player")
    if pos and pos.GetXY then
        local px, py = pos:GetXY()
        if px and px > 0 and py and py > 0 then
            qmap.player:ClearAllPoints()
            qmap.player:SetPoint("CENTER", f, "TOPLEFT", px * w, -py * h)
            local facing = ns.QuestAPI.Call("GetPlayerFacing")
            if facing then qmap.player:SetRotation(facing) end
            qmap.player:Show()
        end
    end
    return y + h + 8
end

local function drawDetails()
    for _, b in ipairs(rewardButtons) do b:Hide() end
    hideMap()
    local e = selected and ns.Model.byID[selected]
    local width = detailScroll:GetWidth() - 8
    detail.body:SetWidth(width)
    if not e then
        detail.title:SetText("")
        detail.body:SetText("Select a quest.")
        detailChild:SetHeight(40)
        for _, b in pairs(buttons) do b:Disable() end
        return
    end
    for _, b in pairs(buttons) do b:Enable() end
    if not ns.QuestAPI.CanShare(e.questID) then buttons.share:Disable() end
    buttons.track:SetLabel(ns.Model.IsTracked(e.questID) and "Untrack" or "Track")
    buttons.pin:SetLabel(ns.char.pinned[e.questID] and "Unpin" or "Pin")

    local c = W.DifficultyColor(e)
    detail.title:SetText(W.TitleText(e))
    detail.title:SetTextColor(c[1], c[2], c[3])

    local S, out = ns.Styles, {}
    local heading = S.Hex(W.Color("heading"))
    local function h(t) out[#out + 1] = heading .. t .. "|r" end
    local function p(t) out[#out + 1] = t end
    if e.complete == 1 then p(S.Wrap(W.Color("ready"), "Ready to turn in")) end
    if e.complete == -1 then p("|cffff4040Failed|r") end
    p(string.format("Level %d%s%s", e.level or 0,
        ({ D = " |cffff9020Dungeon|r", R = " |cffff9020Raid|r", ["+"] = " |cffff9020Elite|r" })[ns.QuestAPI.LevelSuffix(e.questID,
            e.suggestedGroup)] or "",
        e.xp and ("   " .. e.xp .. " XP") or ""))

    local zoneLines = {}
    for _, key in ipairs(ns.Model.ZoneList(e)) do
        local reasons = ns.ZoneResolver.Reasons(e.zones, key)
        zoneLines[#zoneLines + 1] = ns.Zones.Name(key) .. (#reasons > 0 and (" (" .. table.concat(reasons, ", ") .. ")") or "")
    end
    p(" ")
    h("Zones")
    p(#zoneLines > 0 and table.concat(zoneLines, "\n") or "No zone known for this quest.")
    if not ns.QuestieData.Available() then
        p(S.Wrap(W.Color("muted"), "Install Questie or QuestieDB for objective and turn-in matching."))
    end
    p(" ")
    h("Objectives")
    if #e.objectives == 0 then p("-") end
    for _, o in ipairs(e.objectives) do
        p(S.Wrap(W.Color(o.finished and "done" or "text"), "- " .. (o.text or "")))
    end
    if not textCache[e.questID] then textCache[e.questID] = { ns.QuestAPI.GetText(e.questID) } end
    local desc, summary = textCache[e.questID][1], textCache[e.questID][2]
    if summary and summary ~= "" then p(" "); p(summary) end
    if desc and desc ~= "" then
        p(" ")
        h("Description")
        p(desc)
    end
    detail.body:SetText(table.concat(out, "\n"))
    W.SetRole(detail.body, "text")
    local y = detail.body:GetStringHeight() + 34

    if rewardCache[e.questID] == nil then rewardCache[e.questID] = ns.QuestAPI.GetRewards(e.questID) or false end
    local r = rewardCache[e.questID] or nil
    if r and (#r.items > 0 or #r.choices > 0 or (r.money and r.money > 0)) then
        detail.rewards:ClearAllPoints()
        detail.rewards:SetPoint("TOPLEFT", detailChild, "TOPLEFT", 4, -y)
        local money = r.money and r.money > 0 and GetCoinTextureString and ("   " .. GetCoinTextureString(r.money)) or ""
        detail.rewards:SetText(heading .. "Rewards|r" .. money)
        detail.rewards:Show()
        y = y + 20
        local n = 0
        local function place(list, kind, label)
            if #list == 0 then return end
            n = n + 1
            local b = rewardButton(n)
            b.icon:SetTexture(nil)
            b.name:SetText(label)
            W.SetRole(b.name, "muted")
            b.itemID, b.kind = nil, nil
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", detailChild, "TOPLEFT", 4, -y)
            y = y + 22
            for i, it in ipairs(list) do
                n = n + 1
                local rb = rewardButton(n)
                rb.icon:SetTexture(it.texture)
                rb.name:SetText(it.name or "")
                W.SetRole(rb.name, "text")
                rb.count:SetText((it.count or 0) > 1 and it.count or "")
                rb.itemID, rb.kind, rb.index = it.itemID, kind, it.index
                rb:ClearAllPoints()
                local col = (i - 1) % 2
                rb:SetPoint("TOPLEFT", detailChild, "TOPLEFT", 4 + col * 160, -y)
                if col == 1 or i == #list then y = y + 28 end
            end
        end
        place(r.choices, "choice", "Choose one:")
        place(r.items, "reward", "You will receive:")
    else
        detail.rewards:Hide()
    end
    y = drawMap(e, y + 6, width)
    detailChild:SetHeight(y + 10)
    detailScroll:SetVerticalScroll(0)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function updateHeader()
    local state = ns.Tracking.LogState(ns.Model.count, ns.Model.max)
    countText:SetText(ns.Styles.Hex(ns.Styles.USAGE_COLORS[state]) .. ns.Model.count .. "/" .. ns.Model.max .. "|r")
    titleText:SetText("Zonebound" .. (ns.Model.zone and ("  |cffffffff" .. (ns.Model.zone.name or "") .. "|r") or ""))
    scopeZone:SetAlpha(opt().scope == "zone" and 1 or 0.55)
    scopeAll:SetAlpha(opt().scope == "all" and 1 or 0.55)
    scopeCustom:SetAlpha(opt().scope == "custom" and 1 or 0.55)
end

function Log.Refresh()
    if not frame or not frame:IsShown() then return end
    if selected and not ns.Model.byID[selected] then selected = nil end
    updateHeader()
    drawList()
    drawDetails()
end

function Log.ApplySettings()
    if not frame then return end
    W.Backdrop(frame, "window")
    W.SetRole(titleText, "heading")
    for _, b in pairs(buttons) do b:Restyle() end
    scopeZone:Restyle()
    scopeAll:Restyle()
    scopeCustom:Restyle()
    Log.blizzButton:Restyle()
    Log.Refresh()
end

local function action(name)
    return function()
        if selected then ns.Clicks.Run(name, selected, nil, "log") end
    end
end

-- Window size and position. The default (780x520, centred) matches the original fixed window.
Log.DEFAULT_SIZE = { 780, 520 }
Log.MIN_SIZE = { 600, 360 }
Log.MAX_SIZE = { 1600, 1200 }

-- The list column keeps its default share of the width (290 of 780), within limits.
function Log.ListWidth(w)
    return math.max(220, math.min(420, math.floor(w * 290 / Log.DEFAULT_SIZE[1] + 0.5)))
end

local function clampSize(w, h)
    w = math.max(Log.MIN_SIZE[1], math.min(Log.MAX_SIZE[1], tonumber(w) or Log.DEFAULT_SIZE[1]))
    h = math.max(Log.MIN_SIZE[2], math.min(Log.MAX_SIZE[2], tonumber(h) or Log.DEFAULT_SIZE[2]))
    return w, h
end

local function savePlacement()
    local point, _, relPoint, x, y = frame:GetPoint(1)
    opt().point = { point, "UIParent", relPoint, x, y }
    opt().size = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
end

local function applyPlacement()
    local size, p = opt().size or {}, opt().point or {}
    frame:SetSize(clampSize(size[1], size[2]))
    frame:ClearAllPoints()
    frame:SetPoint(p[1] or "CENTER", UIParent, p[3] or "CENTER", p[4] or 0, p[5] or 40)
end

function Log.ResetPlacement()
    opt().size, opt().point = nil, nil
    if frame then applyPlacement() end
end

local function build()
    frame = CreateFrame("Frame", "ZoneboundQuestLog", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(Log.MIN_SIZE[1], Log.MIN_SIZE[2], Log.MAX_SIZE[1], Log.MAX_SIZE[2])
    else
        if frame.SetMinResize then frame:SetMinResize(Log.MIN_SIZE[1], Log.MIN_SIZE[2]) end
        if frame.SetMaxResize then frame:SetMaxResize(Log.MAX_SIZE[1], Log.MAX_SIZE[2]) end
    end
    applyPlacement()
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePlacement()
    end)
    frame:Hide()
    tinsert(UISpecialFrames, "ZoneboundQuestLog")
    frame:SetScript("OnShow", function() Log.Refresh() end)

    titleText = W.Text(frame, "large")
    titleText:SetPoint("TOPLEFT", 12, -10)
    countText = W.Text(frame, "title")
    countText:SetPoint("LEFT", titleText, "RIGHT", 12, 0)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    local blizz = W.Button(frame, "Blizzard log", 90, 20, function()
        frame:Hide()
        ns.Takeover.OpenBlizzardLog()
    end)
    blizz:SetPoint("RIGHT", close, "LEFT", -4, 0)
    Log.blizzButton = blizz

    scopeZone = W.Button(frame, "Current zone", 100, 20, function()
        opt().scope = "zone"
        Log.Refresh()
    end)
    scopeZone:SetPoint("TOPLEFT", 12, -36)
    scopeAll = W.Button(frame, "All quests", 90, 20, function()
        opt().scope = "all"
        Log.Refresh()
    end)
    scopeAll:SetPoint("LEFT", scopeZone, "RIGHT", 4, 0)
    scopeCustom = W.Button(frame, "Custom", 70, 20, function()
        opt().scope = "custom"
        Log.Refresh()
    end)
    scopeCustom:SetPoint("LEFT", scopeAll, "RIGHT", 4, 0)
    W.Tooltip(scopeCustom, { "Custom", "The quests you picked. Add one from its right-click menu." })

    local ok, box = pcall(CreateFrame, "EditBox", nil, frame, "SearchBoxTemplate")
    search = ok and box or CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    search:SetSize(260, 20)
    search:SetPoint("TOPLEFT", scopeZone, "BOTTOMLEFT", 6, -6)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function() drawList() end)

    listScroll, listChild = W.Scroll(frame)
    listScroll:SetPoint("TOPLEFT", 10, -90)
    listScroll:SetPoint("BOTTOMLEFT", 10, 44)
    listScroll:SetWidth(Log.ListWidth(frame:GetWidth()))

    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.12)
    divider:SetWidth(1)
    divider:SetPoint("TOPLEFT", listScroll, "TOPRIGHT", 6, 50)
    divider:SetPoint("BOTTOMLEFT", listScroll, "BOTTOMRIGHT", 6, 0)

    detailScroll, detailChild = W.Scroll(frame)
    detailScroll:SetPoint("TOPLEFT", listScroll, "TOPRIGHT", 14, 50)
    detailScroll:SetPoint("BOTTOMRIGHT", -12, 44)
    detail.title = W.Text(detailChild, "large")
    detail.title:SetPoint("TOPLEFT", 4, -4)
    detail.title:SetPoint("RIGHT", -4, 0)
    detail.body = W.Text(detailChild, "body")
    detail.body:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -8)
    detail.body:SetJustifyV("TOP")
    detail.body:SetSpacing(2)
    detail.rewards = W.Text(detailChild, "title")

    -- Five buttons share the width under the details pane (they used to run past the window edge).
    local specs = {
        { "share", "Share" }, { "abandon", "Abandon" }, { "track", "Track" }, { "pin", "Pin" }, { "map", "Show on map" },
    }
    local gap = 4
    local prev
    for _, spec in ipairs(specs) do
        local key = spec[1]
        local fn = key == "track" and function()
            if selected then ns.Clicks.Run(ns.Model.IsTracked(selected) and "untrack" or "track", selected, nil, "log") end
        end or action(key)
        local b = W.Button(frame, spec[2], 87, 22, fn) -- 87 fits the default 454px pane
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", gap, 0)
        else
            b:SetPoint("BOTTOMLEFT", detailScroll, "BOTTOMLEFT", 0, -34)
        end
        prev = b
        buttons[key] = b
    end
    -- Resize grip (bottom-right). While dragging, the list column follows and the contents
    -- are laid out again a moment later.
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        savePlacement()
        Log.Refresh()
    end)
    W.Tooltip(grip, { "Resize", "Drag to resize. Reset in Settings > Quest log." })
    frame:SetScript("OnSizeChanged", function(_, w)
        listScroll:SetWidth(Log.ListWidth(w))
        ns.Throttle("logResize", 0.05, Log.Refresh)
    end)

    -- Size them from the pane's real width (it follows the window and the UI scale).
    detailScroll:HookScript("OnSizeChanged", function(self, w)
        local bw = math.floor(((w or self:GetWidth()) - gap * (#specs - 1)) / #specs)
        for _, spec in ipairs(specs) do buttons[spec[1]]:SetWidth(math.max(40, bw)) end
    end)
end

function Log.Show()
    if not frame then return end
    frame:Show()
end

function Log.Toggle()
    if not frame then return end
    frame:SetShown(not frame:IsShown())
end

function Log.ShowQuest(questID)
    if not frame then return end
    selected = questID
    local e = ns.Model.byID[questID]
    -- Make sure the quest is visible in the list.
    if e and opt().scope == "zone" and not (ns.Model.zone and e.zones[ns.Model.zone.key])
        and not ns.char.pinned[questID] then
        opt().scope = "all"
    end
    if e and opt().scope == "custom" and not ns.Model.IsCustom(questID) then opt().scope = "all" end
    frame:Show()
    Log.Refresh()
end

function Log.Select(questID)
    selected = questID
    Log.Refresh()
end

-- A small read-only interface for other addons (D38): Fellowship Ledger puts its "Also
-- on this quest" box beside this window, for the quest selected here.
--   ZoneboundAPI.version            1
--   ZoneboundAPI.GetLogFrame()      the log window (ZoneboundQuestLog), or nil before login
--   ZoneboundAPI.GetSelectedQuest() the quest ID shown in the log while it is open, else nil
ZoneboundAPI = ZoneboundAPI or {}
ZoneboundAPI.version = 1
function ZoneboundAPI.GetLogFrame() return frame end
function ZoneboundAPI.GetSelectedQuest()
    if not (frame and frame:IsShown()) then return nil end
    return selected
end

function Log.Start()
    build()
    Log.ApplySettings()
    ns.Listen("MODEL_UPDATED", function()
        for q in pairs(textCache) do if not ns.Model.log[q] then textCache[q] = nil end end
        for q in pairs(rewardCache) do if not ns.Model.log[q] then rewardCache[q] = nil end end
        ns.Throttle("log", 0.15, Log.Refresh)
    end)
end
