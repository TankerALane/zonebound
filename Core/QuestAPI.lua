-- Core/QuestAPI.lua
-- The only file that calls the client's quest-log API. Everything else asks this module.
--
-- WoW: Forever exposes the retail-style namespace (C_QuestLog.GetInfo(index),
-- C_QuestLog.AddQuestWatch(questID), C_QuestLog.GetQuestObjectives(questID), ...), as
-- Questie's own Forever branches show (Questie/Modules/QuestieCompat.lua). The classic
-- index-based family (GetQuestLogTitle, AddQuestWatch(index), ...) is kept as a fallback so
-- a client update that moves things around degrades instead of erroring.
-- Every call is guarded: a missing or failing function returns nil.

local _, ns = ...

local Q = {}
ns.QuestAPI = Q

local function resolve(path)
    local cur = _G
    for part in path:gmatch("[^%.]+") do
        if type(cur) ~= "table" then return nil end
        cur = cur[part]
    end
    return type(cur) == "function" and cur or nil
end
Q.Resolve = resolve

local function call(path, ...)
    local fn = resolve(path)
    if not fn then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then
        ns.Debug("API error", path, res[2])
        return nil
    end
    return unpack(res, 2)
end
Q.Call = call

local function isSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end
Q.IsSecret = isSecret

-- "C_QuestLog" or "classic" (or "none")
function Q.Family()
    if resolve("C_QuestLog.GetInfo") and resolve("C_QuestLog.GetNumQuestLogEntries") then return "C_QuestLog" end
    if resolve("GetQuestLogTitle") then return "classic" end
    return "none"
end

local family

---------------------------------------------------------------------------
-- Log enumeration
---------------------------------------------------------------------------

-- Number of quests (not headers) in the log, and the most the log can hold.
function Q.Counts()
    local _, numQuests
    if family == "C_QuestLog" then
        _, numQuests = call("C_QuestLog.GetNumQuestLogEntries")
    else
        _, numQuests = call("GetNumQuestLogEntries")
    end
    local max = call("C_QuestLog.GetMaxNumQuestsCanAccept") or _G.MAX_QUESTLOG_QUESTS or 40
    return numQuests or 0, max
end

local function completeState(questID)
    if call("C_QuestLog.IsFailed", questID) then return -1 end
    if call("C_QuestLog.IsComplete", questID) then return 1 end
    return 0
end

-- Every quest in the log, in log order:
-- { questID, title, level, header, complete (1 ready / 0 / -1 failed), logIndex, frequency,
--   suggestedGroup, isTask, isHidden }
-- plus a second result: number of collapsed headers seen (their quests may be missing).
function Q.GetQuests()
    local out, collapsed = {}, 0
    local header
    if family == "C_QuestLog" then
        local n = call("C_QuestLog.GetNumQuestLogEntries") or 0
        for i = 1, n do
            local info = call("C_QuestLog.GetInfo", i)
            if type(info) == "table" then
                if info.isHeader then
                    header = info.title
                    if info.isCollapsed then collapsed = collapsed + 1 end
                elseif info.questID and info.questID > 0 and not info.isHidden then
                    out[#out + 1] = {
                        questID = info.questID, title = info.title or ("Quest " .. info.questID),
                        level = info.level or info.difficultyLevel or 0, header = header,
                        complete = completeState(info.questID), logIndex = i,
                        frequency = info.frequency, suggestedGroup = info.suggestedGroup,
                        isTask = info.isTask,
                    }
                end
            end
        end
    elseif family == "classic" then
        local n = call("GetNumQuestLogEntries") or 0
        for i = 1, n do
            local title, level, suggestedGroup, isHeader, isCollapsed, isComplete, frequency, questID =
                call("GetQuestLogTitle", i)
            if isHeader then
                header = title
                if isCollapsed then collapsed = collapsed + 1 end
            elseif questID and questID > 0 then
                out[#out + 1] = {
                    questID = questID, title = title, level = level or 0, header = header,
                    complete = isComplete == 1 and 1 or isComplete == -1 and -1 or 0, logIndex = i,
                    frequency = frequency, suggestedGroup = suggestedGroup,
                }
            end
        end
    end
    return out, collapsed
end

-- Quest tags (Enum.QuestTag): 1 Elite / Group, 81 Dungeon, 62 Raid (88 / 89: 10 / 25 player). Questie's tag first (it corrects
-- quests the game tags wrongly or leaves untagged, such as Threat from Below), then the game's.
local TAG_ELITE, TAG_DUNGEON = 1, 81
local TAG_RAID = { [62] = true, [88] = true, [89] = true }
Q.TAG_ELITE, Q.TAG_DUNGEON, Q.TAG_RAID = TAG_ELITE, TAG_DUNGEON, TAG_RAID

-- The quest's tag ID (nil: none known), and whether the game flags it elite.
function Q.Tag(questID)
    if not questID then return nil end
    local tag = ns.QuestieData and ns.QuestieData.QuestieTag(questID)
    if tag then return tag end
    local info = call("C_QuestLog.GetQuestTagInfo", questID)
    if type(info) == "table" then return info.tagID, info.isElite == true end
    if not resolve("C_QuestLog.GetQuestTagInfo") then return (call("GetQuestTagInfo", questID)) end
    return nil
end

function Q.IsDungeon(questID)
    return Q.Tag(questID) == TAG_DUNGEON
end

function Q.IsRaid(questID)
    return TAG_RAID[Q.Tag(questID) or 0] == true
end

-- Elite: tagged Elite, or a suggested group size above 1 (dungeon and raid quests say D / R).
function Q.IsElite(questID, suggestedGroup)
    local tag, elite = Q.Tag(questID)
    if tag == TAG_DUNGEON or TAG_RAID[tag or 0] then return false end
    if type(suggestedGroup) == "number" and suggestedGroup > 1 then return true end
    return tag == TAG_ELITE or elite == true
end

-- What follows the level: "D" for dungeon quests, "R" for raid quests, "+" for elite ones.
function Q.LevelSuffix(questID, suggestedGroup)
    local tag, elite = Q.Tag(questID)
    if tag == TAG_DUNGEON then return "D" end
    if TAG_RAID[tag or 0] then return "R" end
    if tag == TAG_ELITE or elite == true or (type(suggestedGroup) == "number" and suggestedGroup > 1) then return "+" end
    return ""
end

-- "[11]", "[11+]" for elite quests, "[40D]" for dungeon quests, "[60R]" for raid quests.
function Q.LevelTag(level, questID, suggestedGroup)
    return string.format("[%d%s]", level or 0, Q.LevelSuffix(questID, suggestedGroup))
end

function Q.LogIndex(questID)
    if family == "C_QuestLog" then return call("C_QuestLog.GetLogIndexForQuestID", questID) end
    return call("GetQuestLogIndexByID", questID)
end

-- Objectives: { { text, type, finished, have, need } }
function Q.GetObjectives(questID)
    local out = {}
    local list = call("C_QuestLog.GetQuestObjectives", questID)
    if type(list) == "table" then
        for _, o in ipairs(list) do
            out[#out + 1] = { text = o.text or "", type = o.type, finished = o.finished == true,
                have = o.numFulfilled, need = o.numRequired }
        end
        return out
    end
    local index = Q.LogIndex(questID)
    local n = index and call("GetNumQuestLeaderBoards", index) or 0
    for i = 1, n do
        local text, kind, finished = call("GetQuestLogLeaderBoard", i, index)
        local have, need = tostring(text or ""):match("(%d+)%s*/%s*(%d+)")
        out[#out + 1] = { text = text or "", type = kind, finished = finished and true or false,
            have = tonumber(have), need = tonumber(need) }
    end
    return out
end

---------------------------------------------------------------------------
-- Watches
---------------------------------------------------------------------------

-- Group members (party, or raid when in one), without the player.
function Q.GroupUnits()
    local out = {}
    if call("IsInRaid") then
        for i = 1, call("GetNumGroupMembers") or 0 do
            local u = "raid" .. i
            if not call("UnitIsUnit", u, "player") then out[#out + 1] = u end
        end
    elseif call("IsInGroup") then
        for i = 1, call("GetNumSubgroupMembers") or 0 do out[#out + 1] = "party" .. i end
    end
    return out
end

-- Is a group member on this quest? (The game shares this within the group.)
function Q.UnitOnQuest(unit, questID)
    if resolve("C_QuestLog.IsUnitOnQuest") then
        return call("C_QuestLog.IsUnitOnQuest", unit, questID) and true or false
    end
    local index = resolve("IsUnitOnQuest") and Q.LogIndex(questID)
    return index and call("IsUnitOnQuest", index, unit) and true or false
end

-- Group members' progress on a quest, from Blizzard's party progress tooltip data
-- (C_TooltipInfo.GetQuestPartyProgress, as Questie's Forever tracker uses it). Returns
-- { { name, class, complete, objectives = { { text, fulfilled, required } } } } without the
-- player, or nil when the client doesn't offer it (or keeps the values hidden).
local function secret(v)
    return type(issecretvalue) == "function" and issecretvalue(v)
end

function Q.PartyProgress(questID)
    if not resolve("C_TooltipInfo.GetQuestPartyProgress") then return nil end
    local types = Enum and Enum.TooltipDataLineType
    if not (types and types.QuestPlayer and types.QuestObjective) then return nil end
    local data = call("C_TooltipInfo.GetQuestPartyProgress", questID, true, false)
    if type(data) ~= "table" or secret(data) then return nil end
    local surface = TooltipUtil and TooltipUtil.SurfaceArgs
    if surface then pcall(surface, data) end
    if type(data.lines) ~= "table" then return nil end
    local playerGUID = call("UnitGUID", "player")
    local out, member = {}, nil
    for _, line in ipairs(data.lines) do
        if type(line) ~= "table" or secret(line) then return nil end
        if surface then pcall(surface, line) end
        if secret(line.type) or secret(line.leftText) then return nil end
        if line.type == types.QuestPlayer and type(line.leftText) == "string" then
            local guid = not secret(line.guid) and line.guid or nil
            local class = guid and select(2, call("GetPlayerInfoByGUID", guid)) or nil
            member = { name = line.leftText, class = class, complete = false, objectives = {} }
            if not (guid and guid == playerGUID) then out[#out + 1] = member end
        elseif line.type == types.QuestObjective and member and type(line.leftText) == "string" then
            local f, r = line.numFulfilled, line.numRequired
            if secret(f) or secret(r) or secret(line.completed) then return nil end
            local counted = type(f) == "number" and type(r) == "number" and r > 0
            if line.leftText == QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST or (line.completed and not counted) then
                member.complete = true
            else
                member.objectives[#member.objectives + 1] = {
                    text = line.leftText, fulfilled = counted and f or nil, required = counted and r or nil,
                    done = line.completed and true or false,
                }
            end
        end
    end
    return out
end

function Q.IsWatched(questID)
    if resolve("C_QuestLog.GetQuestWatchType") then
        return call("C_QuestLog.GetQuestWatchType", questID) ~= nil
    end
    local index = Q.LogIndex(questID)
    return index and call("IsQuestWatched", index) and true or false
end

function Q.Watch(questID)
    if resolve("C_QuestLog.AddQuestWatch") then
        call("C_QuestLog.AddQuestWatch", questID)
    else
        local index = Q.LogIndex(questID)
        if index then call("AddQuestWatch", index) end
    end
    return Q.IsWatched(questID)
end

function Q.Unwatch(questID)
    if resolve("C_QuestLog.RemoveQuestWatch") then
        call("C_QuestLog.RemoveQuestWatch", questID)
    else
        local index = Q.LogIndex(questID)
        if index then call("RemoveQuestWatch", index) end
    end
end

---------------------------------------------------------------------------
-- Selection-based calls (text, rewards, share, abandon)
---------------------------------------------------------------------------

local function selectQuest(questID)
    local prev
    if resolve("C_QuestLog.SetSelectedQuest") then
        prev = call("C_QuestLog.GetSelectedQuest")
        call("C_QuestLog.SetSelectedQuest", questID)
    else
        prev = call("GetQuestLogSelection")
        local index = Q.LogIndex(questID)
        if index then call("SelectQuestLogEntry", index) end
    end
    return prev
end

local function restore(prev)
    if prev == nil then return end
    if resolve("C_QuestLog.SetSelectedQuest") then
        call("C_QuestLog.SetSelectedQuest", prev)
    else
        call("SelectQuestLogEntry", prev)
    end
end

-- Run fn with questID selected in the log, then put the old selection back.
function Q.WithSelected(questID, fn)
    local prev = selectQuest(questID)
    local res = { pcall(fn) }
    restore(prev)
    if not res[1] then ns.Debug("WithSelected", res[2]) return nil end
    return unpack(res, 2)
end

function Q.GetText(questID)
    return Q.WithSelected(questID, function()
        local desc, objectives = call("GetQuestLogQuestText", Q.LogIndex(questID))
        return desc, objectives
    end)
end

-- { xp, money, items = { {name, texture, count, quality, itemID, index} }, choices = {...} }
function Q.GetRewards(questID)
    return Q.WithSelected(questID, function()
        local r = { items = {}, choices = {} }
        r.xp = call("GetQuestLogRewardXP", questID)
        r.money = call("GetQuestLogRewardMoney", questID)
        for i = 1, call("GetNumQuestLogRewards", questID) or 0 do
            local name, texture, count, quality, _, itemID = call("GetQuestLogRewardInfo", i, questID)
            if name or itemID then
                r.items[#r.items + 1] = { name = name, texture = texture, count = count, quality = quality,
                    itemID = itemID, index = i }
            end
        end
        for i = 1, call("GetNumQuestLogChoices", questID, true) or 0 do
            local name, texture, count, quality, _, itemID = call("GetQuestLogChoiceInfo", i)
            if name or itemID then
                r.choices[#r.choices + 1] = { name = name, texture = texture, count = count, quality = quality,
                    itemID = itemID, index = i }
            end
        end
        return r
    end)
end

-- Reward XP for the tracker's XP option / sorting (Questie's estimate when the client has none).
local xpCache = {}
function Q.GetXP(questID)
    local hit = xpCache[questID]
    if hit ~= nil then return hit or nil end
    local xp = call("GetQuestLogRewardXP", questID)
    if not xp or xp == 0 then
        xp = ns.QuestieData and ns.QuestieData.QuestXP(questID)
    end
    xpCache[questID] = xp or false
    return xp
end

function Q.ClearCaches()
    xpCache = {}
end

function Q.CanShare(questID)
    if resolve("C_QuestLog.IsPushableQuest") then
        return call("C_QuestLog.IsPushableQuest", questID) == true
    end
    return Q.WithSelected(questID, function() return call("GetQuestLogPushable") and true or false end)
end

function Q.Share(questID)
    Q.WithSelected(questID, function() call("QuestLogPushQuest") end)
end

function Q.Abandon(questID)
    local prev = selectQuest(questID)
    if resolve("SetAbandonQuest") then call("SetAbandonQuest") else call("C_QuestLog.SetAbandonQuest") end
    if resolve("C_QuestLog.AbandonQuest") then call("C_QuestLog.AbandonQuest") else call("AbandonQuest") end
    if prev ~= questID then restore(prev) end
end

function Q.Link(questID, title, level)
    local link = call("C_QuestLog.GetQuestLink", questID) or call("GetQuestLink", questID)
    if link then return link end
    return string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", questID, level or 0, title or ("Quest " .. questID))
end

-- The quest's usable item (secure button): itemID, texture, charges, showWhenComplete.
function Q.SpecialItem(questID)
    local index = Q.LogIndex(questID)
    if not index then return nil end
    local link, texture, charges, showWhenComplete = call("GetQuestLogSpecialItemInfo", index)
    local itemID = link and tonumber(tostring(link):match("item:(%d+)"))
    if not itemID then return nil end
    return itemID, texture, charges, showWhenComplete, link
end

-- An item's cooldown: start, duration (0 when none).
function Q.ItemCooldown(itemID)
    if not itemID then return 0, 0 end
    local start, duration, enable = call("C_Container.GetItemCooldown", itemID)
    if start == nil then start, duration, enable = call("GetItemCooldown", itemID) end
    if enable == 0 or enable == false or not start or not duration then return 0, 0 end
    return start, duration
end

-- The level-difference range at which quests turn gray.
function Q.GreenRange()
    return call("C_QuestLog.GetTrivialRange") or call("GetQuestGreenRange") or 8
end

function Q.PlayerLevel()
    return call("UnitLevel", "player") or 1
end

function Q.Start()
    family = Q.Family()
    ns.Debug("quest API family", family)
end

-- Names the probe lists (present / missing).
Q.PROBE_FUNCTIONS = {
    "C_QuestLog.IsUnitOnQuest",
    "C_QuestLog.GetInfo", "C_QuestLog.GetNumQuestLogEntries", "C_QuestLog.GetQuestObjectives",
    "C_QuestLog.AddQuestWatch", "C_QuestLog.RemoveQuestWatch", "C_QuestLog.GetQuestWatchType",
    "C_QuestLog.IsComplete", "C_QuestLog.IsPushableQuest", "C_QuestLog.SetSelectedQuest",
    "C_QuestLog.SetAbandonQuest", "C_QuestLog.AbandonQuest", "C_QuestLog.GetMaxNumQuestsCanAccept",
    "C_QuestLog.GetTrivialRange", "C_QuestLog.GetQuestLink",
    "GetQuestLogTitle", "GetQuestLogQuestText", "GetQuestLogRewardXP", "GetNumQuestLogRewards",
    "GetQuestLogRewardInfo", "GetNumQuestLogChoices", "GetQuestLogChoiceInfo", "GetQuestLogRewardMoney",
    "GetQuestLogSpecialItemInfo", "QuestLogPushQuest", "SetAbandonQuest", "AbandonQuest",
    "IsQuestWatched", "AddQuestWatch", "GetQuestLink", "GetQuestDifficultyColor",
    "C_Map.GetBestMapForUnit", "C_Map.GetPlayerMapPosition", "C_Map.GetWorldPosFromMapPos", "C_Map.GetMapInfo",
    "C_Map.GetMapArtLayers", "C_Map.GetMapArtLayerTextures", "C_Map.GetMapArtID",
    "C_MapExplorationInfo.GetExploredMapTextures",
    "OpenWorldMap", "ToggleQuestLog", "QuestMapFrame_OpenToQuestDetails",
}
