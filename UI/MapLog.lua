-- UI/MapLog.lua
-- Adds Zonebound's list details to Blizzard's quest log on the side of the world map
-- (QuestMapFrame): the level tag, XP and the pinned mark, as in Zonebound's own list.
--
-- Only the text of Blizzard's title rows is changed, after Blizzard has laid them out. If the
-- longer text would wrap onto another line it would overlap the objectives below, so the row
-- falls back to the level tag alone, then to Blizzard's own text. The XP is also added to the
-- row's tooltip, so it is never lost. Nothing is created inside Blizzard's frames except text.

local _, ns = ...

local MapLog = {}
ns.MapLog = MapLog

MapLog.stats = { hooked = false, rows = 0, decorated = 0 }
-- Rows whose Blizzard text already had something in brackets (for /zb probe): [questID] = text
MapLog.samples = {}

local function enabled()
    return ns.db and ns.db.general.enabled and ns.db.log.mapLog ~= false
end

-- Shown quest title buttons of the map's quest log.
local function titleButtons()
    local out = {}
    local sf = _G.QuestScrollFrame
    if not sf then return out end
    local pool = sf.titleFramePool
    if pool and type(pool.EnumerateActive) == "function" then
        for b in pool:EnumerateActive() do out[#out + 1] = b end
        return out
    end
    local contents = sf.Contents or (sf.GetScrollChild and sf:GetScrollChild())
    if not contents or not contents.GetChildren then return out end
    for _, b in ipairs({ contents:GetChildren() }) do
        if type(b.questID) == "number" and b.Text and b:IsShown() then out[#out + 1] = b end
    end
    return out
end

local function levelTag(e)
    local tag = e.suggestedGroup and e.suggestedGroup > 1 and "+" or ""
    return string.format("[%d%s] ", e.level or 0, tag)
end

local function suffix(e)
    local s = ""
    if ns.char.pinned[e.questID] then s = s .. " |cff4cd3b6*|r" end
    if ns.db.log.showXP and e.xp then s = s .. "  |cff9d9d9d" .. e.xp .. " xp|r" end
    return s
end

local function decorate(b)
    local e = b.questID and ns.Model.byID[b.questID]
    local fs = b.Text
    if not (e and fs and fs.GetText) then return false end
    local cur = fs:GetText()
    if not cur or cur == "" or cur == b.zbApplied then return cur == b.zbApplied end
    local lines = fs:GetNumLines()
    if cur:find("%[") and ns.util.Count(MapLog.samples) < 15 then
        MapLog.samples[e.questID] = string.format("level %s: %s", tostring(e.level), cur:gsub("|", "||"))
    end
    local base = cur:find("^%[%d") and cur or (levelTag(e) .. cur)
    for _, text in ipairs({ base .. suffix(e), base }) do
        fs:SetText(text)
        if fs:GetNumLines() <= lines then
            b.zbApplied = text
            return true
        end
    end
    fs:SetText(cur)
    b.zbApplied = cur
    return false
end

function MapLog.Update()
    if not enabled() then return end
    local list = titleButtons()
    local n = 0
    for _, b in ipairs(list) do
        local ok, done = pcall(decorate, b)
        if ok and done then n = n + 1 end
    end
    MapLog.stats.rows, MapLog.stats.decorated = #list, n
end

local function onEnterTitle(self)
    if not enabled() then return end
    local e = self and self.questID and ns.Model.byID[self.questID]
    if not (e and e.xp and GameTooltip:IsOwned(self)) then return end
    GameTooltip:AddLine(e.xp .. " XP", 0.6, 0.8, 1)
    GameTooltip:Show()
end

local function hook()
    if MapLog.stats.hooked then return true end
    if type(_G.QuestLogQuests_Update) ~= "function" then return false end
    hooksecurefunc("QuestLogQuests_Update", MapLog.Update)
    if type(_G.QuestMapLogTitleButton_OnEnter) == "function" then
        hooksecurefunc("QuestMapLogTitleButton_OnEnter", onEnterTitle)
    end
    MapLog.stats.hooked = true
    return true
end

function MapLog.Start()
    if not hook() then
        -- The world map may load later on some clients.
        ns.On("ADDON_LOADED", function(_, name)
            if name == "Blizzard_WorldMap" then hook() end
        end)
    end
end
