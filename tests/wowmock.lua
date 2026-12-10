-- tests/wowmock.lua
-- A small, permissive mock of the WoW API for the smoke test: frames accept any method,
-- the quest log holds three quests, LibQuestieDB knows them. Errors that Zonebound catches
-- itself are collected from its debug output into env.errors.
local wow = {}

function wow.tocFiles(toc)
    local out = {}
    for line in io.lines(toc) do
        line = line:gsub("\r", "")
        if line ~= "" and not line:match("^#") then
            local path = line:gsub("\\", "/")
            local f = io.open(path, "r")
            if f then f:close(); out[#out + 1] = path end -- Libs/ may be missing (git-ignored)
        end
    end
    return out
end

-- Load a file with `G` as its globals (Lua 5.1 setfenv, or 5.2+ load with env).
function wow.loadfile(path, G)
    local f = assert(io.open(path, "r"))
    local src = f:read("*a")
    f:close()
    if setfenv then
        local chunk = assert(loadstring(src, "@" .. path))
        setfenv(chunk, G)
        return chunk
    end
    return assert(load(src, "@" .. path, "t", G))
end

-- Load every addon file in TOC order into a new namespace.
function wow.loadAddon(env)
    local ns = {}
    for _, path in ipairs(wow.tocFiles("Zonebound_Camelot.toc")) do
        if not path:match("^Libs/") then -- the mock provides LibStub and the two libraries
            wow.loadfile(path, env.G)("Zonebound", ns)
        end
    end
    ns.debug = true -- Zonebound reports the errors it catches through ns.Debug
    return ns
end

local NUMERIC = { GetWidth = 200, GetHeight = 20, GetStringHeight = 12, GetStringWidth = 60, GetScale = 1,
    GetEffectiveScale = 1, GetVerticalScroll = 0, GetNumPoints = 1, GetFrameLevel = 1, GetAlpha = 1 }

function wow.new(opts)
    opts = opts or {}
    local env = { errors = {}, frames = {}, timers = {}, watched = {}, combat = false, printed = {} }
    local G = {}
    env.G = G
    for _, k in ipairs({ "pairs", "ipairs", "next", "type", "tostring", "tonumber", "select", "pcall", "error",
        "setmetatable", "getmetatable", "rawset", "rawget", "unpack", "math", "string", "table", "loadstring",
        "assert", "os", "xpcall" }) do
        G[k] = _G[k]
    end
    G._G = G
    G.tinsert, G.unpack = table.insert, unpack
    G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        local line = table.concat(parts, " ")
        env.printed[#env.printed + 1] = line
        local l = line:lower()
        if l:find("debug") and (l:find("error") or l:find("failed")) or l:find("could not") then
            env.errors[#env.errors + 1] = line
        end
    end
    G.date, G.time = os.date, os.time
    env.missing = {}
    setmetatable(G, { __index = function(_, k) env.missing[k] = true return nil end })

    -- Frames -------------------------------------------------------------------------
    local Obj = {}
    local function newObject(kind, name, parent)
        local o = setmetatable({ kind = kind, name = name, parent = parent, scripts = {}, events = {}, shown = true,
            points = {}, attrs = {}, text = "", enabled = true }, Obj)
        env.frames[#env.frames + 1] = o
        if name then G[name] = o end
        return o
    end
    env.newObject = newObject
    local methods = {
        SetScript = function(self, k, fn) self.scripts[k] = fn end,
        GetScript = function(self, k) return self.scripts[k] end,
        HookScript = function(self, k, fn)
            local old = self.scripts[k]
            self.scripts[k] = function(...) if old then old(...) end fn(...) end
        end,
        RegisterEvent = function(self, e) self.events[e] = true end,
        UnregisterEvent = function(self, e) self.events[e] = nil end,
        Show = function(self) self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
        IsShown = function(self) return self.shown end,
        IsVisible = function(self) return self.shown end,
        SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
        ClearAllPoints = function(self) self.points = {} end,
        GetPoint = function(self) local p = self.points[1] or { "TOPLEFT", nil, "TOPLEFT", 0, 0 } return unpack(p) end,
        CreateTexture = function(self) return newObject("Texture", nil, self) end,
        CreateFontString = function(self) return newObject("FontString", nil, self) end,
        SetText = function(self, t) self.text = t end,
        GetText = function(self) return self.text end,
        GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end,
        SetAttribute = function(self, k, v) self.attrs[k] = v end,
        GetAttribute = function(self, k) return self.attrs[k] end,
        IsMouseOver = function() return false end,
        IsEnabled = function(self) return self.enabled end,
        SetEnabled = function(self, v) self.enabled = v and true or false end,
        Enable = function(self) self.enabled = true end,
        Disable = function(self) self.enabled = false end,
        GetChecked = function() return false end,
        IsProtected = function() return false end,
        GetName = function(self) return self.name end,
        GetParent = function(self) return self.parent end,
        GetRegions = function() return nil end,
        -- WowStyle1DropdownTemplate's menu: the generator fills a root of radio items
        SetupMenu = function(self, gen) self.menuGen = gen; self:GenerateMenu() end,
        GenerateMenu = function(self)
            local root = { items = {} }
            function root.CreateRadio(r, text, isSelected, setSelected)
                r.items[#r.items + 1] = { text = text, isSelected = isSelected, setSelected = setSelected }
            end
            self.menuGen(self, root)
            self.menu = root
        end,
    }
    Obj.__index = function(_, k)
        if methods[k] then return methods[k] end
        if NUMERIC[k] then return function() return NUMERIC[k] end end
        if type(k) == "string" and k:match("^%u") then return function() return nil end end -- any API method
        return nil -- our own fields (lower case) start unset
    end

    G.CreateFrame = function(kind, name, parent, template)
        if template == "SecureActionButtonTemplate" and env.combat then error("secure frame created in combat") end
        return newObject(kind, name, parent)
    end
    G.CreateFont = function(name) return newObject("Font", name) end
    G.MenuUtil = {}
    for _, f in ipairs({ "UIParent", "GameTooltip", "GameFontNormal", "GameFontHighlight", "GameFontHighlightSmall",
        "GameFontNormalLarge", "GameFontDisable", "ObjectiveTrackerFrame", "QuestMapFrame", "WorldMapFrame",
        "Questie_BaseFrame", "Minimap" }) do
        newObject("Frame", f)
    end
    G.CreateColor = function(r, g, b, a) return { r, g, b, a } end
    G.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
    G.Enum = { UIMapType = { Continent = 2, Zone = 3 } }

    -- Timers and events ----------------------------------------------------------------
    G.C_Timer = {
        After = function(_, fn) env.timers[#env.timers + 1] = fn end,
        NewTicker = function() return { Cancel = function() end } end,
    }
    function env.runTimers()
        for _ = 1, 20 do
            if #env.timers == 0 then return end
            local list = env.timers
            env.timers = {}
            for _, fn in ipairs(list) do fn() end
        end
    end
    function env.fire(event, ...)
        for _, f in ipairs(env.frames) do
            if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    G.InCombatLockdown = function() return env.combat end
    G.GetTime = function() return os.clock() * 1000 end
    G.GetServerTime = os.time
    G.IsShiftKeyDown = function() return false end
    G.IsControlKeyDown = G.IsShiftKeyDown
    G.IsAltKeyDown = G.IsShiftKeyDown
    G.GetCursorPosition = function() return 0, 0 end

    -- Player and zones ----------------------------------------------------------------
    G.UnitFullName = function() return "Tester", "Realm" end
    G.GetRealmName = function() return "Realm" end
    G.UnitLevel = function() return 10 end
    G.WOW_PROJECT_ID = 18
    G.GetBuildInfo = function() return "1.60.1", "70291", "Dec 1 2026", 16001 end
    local MAPS = { [1429] = "Elwynn Forest", [1436] = "Westfall", [1453] = "Stormwind City" }
    local AREAS = { [12] = "Elwynn Forest", [40] = "Westfall", [1519] = "Stormwind City" }
    env.map = 1429
    function env.setZone(map) env.map = map end
    G.C_Map = {
        GetBestMapForUnit = function() return env.map end,
        GetMapInfo = function(id) return MAPS[id] and { name = MAPS[id], mapType = 3, parentMapID = 1415 } or nil end,
        GetAreaInfo = function(id) return AREAS[id] end,
        GetPlayerMapPosition = function()
            local p = env.pos or { 0.5, 0.5 }
            return G.CreateVector2D(p[1], p[2])
        end,
        GetWorldPosFromMapPos = function(map, v) return 0, G.CreateVector2D(map * 10 + v.x * 1000, v.y * 1000) end,
        GetMapArtID = function(id) return id == 1429 and 2153 or nil end,
        GetMapArtLayers = function(id)
            if id ~= 1429 then return nil end
            return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } }
        end,
        GetMapArtLayerTextures = function(id)
            if id ~= 1429 then return nil end
            local t = {}
            for i = 1, 12 do t[i] = 100000 + i end
            return t
        end,
    }
    -- env.instance = { name, type, instanceID } to be inside one; env.pos = { x, y } (0-1)
    G.IsInInstance = function()
        if env.instance then return true, env.instance[2] end
        return false, "none"
    end
    G.GetInstanceInfo = function()
        local i = env.instance
        if i then return i[1], i[2], 1, "", 5, 0, false, i[3] end
        return MAPS[env.map], "none"
    end
    G.GetRealZoneText = function() return MAPS[env.map] end
    G.GetSubZoneText = function() return "" end

    -- Quest log ------------------------------------------------------------------------
    local log = {
        { title = "Elwynn Forest", isHeader = true },
        { questID = 101, title = "Kobold Camp Cleanup", level = 5,
            objectives = { { text = "Kobold Vermin slain: 3/10", type = "monster", finished = false, numFulfilled = 3,
                numRequired = 10 } }, item = 6000 },
        { questID = 103, title = "Report to Gryan", level = 8, complete = true,
            objectives = { { text = "Defias slain: 5/5", type = "monster", finished = true } } },
        { title = "Westfall", isHeader = true },
        { questID = 102, title = "The Killing Fields", level = 12,
            objectives = { { text = "Harvest Golem slain: 0/20", type = "monster", finished = false } } },
    }
    local byID = {}
    for i, e in ipairs(log) do if e.questID then byID[e.questID] = e; e.index = i end end
    local selected = 0
    -- A party of two; Syl is on quest 101.
    G.IsInRaid = function() return false end
    G.IsInGroup = function() return true end
    G.GetNumSubgroupMembers = function() return 2 end
    G.UnitName = function(u) return ({ player = "Tarahawk", party1 = "Syl", party2 = "Sugarfree" })[u] end
    G.UnitClass = function(u) return "Druid", u == "party1" and "DRUID" or "MAGE" end
    G.RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    -- Blizzard's party progress tooltip data: the player and Syl on quest 101.
    G.Enum = { TooltipDataLineType = { QuestPlayer = 31, QuestObjective = 32 } }
    G.UnitGUID = function(u) return u == "player" and "Player-1" or nil end
    G.GetPlayerInfoByGUID = function(guid) return "Druid", guid == "Player-2" and "DRUID" or "HUNTER" end
    G.C_TooltipInfo = { GetQuestPartyProgress = function(q)
        if q ~= 101 then return { lines = {} } end
        return { lines = {
            { type = 31, leftText = "Tarahawk", guid = "Player-1" },
            { type = 32, leftText = "Kobold Vermin slain", numFulfilled = 7, numRequired = 10 },
            { type = 31, leftText = "Syl", guid = "Player-2" },
            { type = 32, leftText = "Kobold Vermin slain", numFulfilled = 3, numRequired = 10 },
        } }
    end }
    G.C_QuestLog = {
        IsUnitOnQuest = function(unit, q) return unit == "party1" and q == 101 end,
        GetNumQuestLogEntries = function() return #log, 3 end,
        GetInfo = function(i)
            local e = log[i]
            if not e then return nil end
            return { title = e.title, isHeader = e.isHeader, questID = e.questID, level = e.level }
        end,
        IsComplete = function(id) return byID[id] and byID[id].complete or false end,
        IsFailed = function() return false end,
        GetQuestObjectives = function(id) return byID[id] and byID[id].objectives or {} end,
        AddQuestWatch = function(id)
            env.watched[id] = true
            G.C_Timer.After(0, function() env.fire("QUEST_WATCH_LIST_CHANGED") end)
        end,
        RemoveQuestWatch = function(id)
            env.watched[id] = nil
            G.C_Timer.After(0, function() env.fire("QUEST_WATCH_LIST_CHANGED") end)
        end,
        GetQuestWatchType = function(id) return env.watched[id] and 0 or nil end,
        GetLogIndexForQuestID = function(id) return byID[id] and byID[id].index end,
        GetSelectedQuest = function() return selected end,
        SetSelectedQuest = function(id) selected = id end,
        IsPushableQuest = function() return true end,
        GetMaxNumQuestsCanAccept = function() return 40 end,
        GetTrivialRange = function() return 8 end,
        GetQuestLink = function(id) return "|Hquest:" .. id .. "|h[x]|h" end,
        SetAbandonQuest = function() end,
        AbandonQuest = function() end,
    }
    G.GetQuestLogQuestText = function() return "Description.", "Objective summary." end
    G.GetQuestLogRewardXP = function() return 450 end
    G.GetQuestLogRewardMoney = function() return 120 end
    G.GetNumQuestLogRewards = function() return 1 end
    G.GetQuestLogRewardInfo = function() return "Sword", 1, 1, 2, true, 7000 end
    G.GetNumQuestLogChoices = function() return 2 end
    G.GetQuestLogChoiceInfo = function(i) return "Choice " .. i, 1, 1, 2, true, 7000 + i end
    G.GetQuestLogSpecialItemInfo = function(index)
        for _, e in pairs(byID) do
            if e.index == index and e.item then return "|Hitem:" .. e.item .. "|h", 1, 1, false end
        end
    end
    G.QuestLogPushQuest = function() end
    G.GetItemCount = function() return 1 end
    G.GetCoinTextureString = function(m) return tostring(m) end

    -- QuestieDB ----------------------------------------------------------------------
    if not opts.noQuestie then
        local quests = {
            [101] = { name = "Kobold Camp Cleanup", objectives = { { { 5000, nil, 10 } } }, finishedBy = { { 6001 } } },
            [102] = { name = "The Killing Fields", objectives = { { { 5001 } } }, finishedBy = { { 6002 } } },
            [103] = { name = "Report to Gryan", objectives = { { { 5002 } } }, finishedBy = { { 6003 } } },
            -- not in the log: available to pick up (player is level 10, at Elwynn 50, 50)
            [201] = { name = "Near Yellow", questLevel = 10, startedBy = { { 7001 } } },        -- 20 yd
            [202] = { name = "Near Orange", questLevel = 13, startedBy = { nil, { 8001 } } },   -- object, 100 yd
            [203] = { name = "Near Grey", questLevel = 1, startedBy = { { 7001 } } },
            [204] = { name = "Far Yellow", questLevel = 10, startedBy = { { 7002 } } },        -- 400 yd
            [205] = { name = "Item Started", questLevel = 10, startedBy = { nil, nil, { 9001 } } },
        }
        local npcs = {
            [5000] = { name = "Kobold Vermin", spawns = { [12] = { { 40, 60 } } } },
            [5001] = { name = "Harvest Golem", spawns = { [40] = { { 50, 30 } } } },
            [5002] = { name = "Defias", spawns = { [12] = { { 70, 70 } } } },
            [6001] = { name = "Guard", spawns = { [12] = { { 42, 65 } } } },
            [6002] = { name = "Farmer", spawns = { [40] = { { 56, 31 } } } },
            [6003] = { name = "Gryan", spawns = { [1519] = { { 60, 70 } } } },
            [7001] = { name = "Marshal", spawns = { [12] = { { 52, 50 } } } },
            [7002] = { name = "Far Farmer", spawns = { [12] = { { 90, 50 } } } },
        }
        local objects = { [8001] = { name = "Wanted Poster", spawns = { [12] = { { 50, 60 } } } } }
        local function entity(t) return { Get = function(id, key) return t[id] and t[id][key] end } end
        G.LibQuestieDB = {
            contractVersion = 5, readMode = "baked",
            RequireContract = function(n) return n >= 1 and n <= 5 end,
            Quest = entity(quests), Npc = entity(npcs), Object = entity(objects), Item = entity({}),
            Support = { Get = function(name)
                if name ~= "ZoneDB" then return nil end
                return {
                    instanceIdToAreaId = { [230] = 1584 },
                    private = {
                        areaIdToUiMapId = "return {[12]=1429,[40]=1436,[1519]=1453,[721]=226}",
                        uiMapIdToAreaId = "return {[1429]=12,[1436]=40,[1453]=1519}",
                        subZoneToParentZone = "return {}",
                        -- Gnomeregan: QuestieDB points it at map 226, which the client lacks
                        dungeons = {
                            [721] = { "Gnomeregan", nil, 12, {} },
                            [1581] = { "The Deadmines", nil, 40, { { 40, 42.5, 71.7 } } },
                            -- a shared entrance, like Blackrock Mountain's
                            [1583] = { "Blackrock Spire", nil, 40, { { 40, 20, 20 } } },
                            [1584] = { "Blackrock Depths", nil, 40, { { 40, 20, 20 } } },
                        },
                    },
                }
            end },
        }
        G.Questie = { db = { profile = { trackerEnabled = true } } }
        G.QuestieLoader = { ImportModule = function(_, name)
            if name == "QuestieTracker" then return { Update = function() end } end
            if name == "QuestieDB" then
                -- Questie's tags include its corrections (102 stands in for Threat from Below)
                return { GetQuestTagInfo = function(id)
                    if id == 102 then return 1, "Elite" end
                    if id == 103 then return 81, "Dungeon" end
                    if id == 104 then return 88, "Raid (10)" end
                end }
            end
            if name == "QuestXP" then return { GetQuestLogRewardXP = function() return 300 end } end
            if name == "AvailableQuests" then
                return { __availableQuests = { [101] = true, [201] = true, [202] = true, [203] = true, [204] = true,
                    [205] = true } }
            end
            return {}
        end }
    end

    -- UI and misc --------------------------------------------------------------------
    G.Settings = {
        RegisterCanvasLayoutCategory = function() return { GetID = function() return 1 end } end,
        RegisterCanvasLayoutSubcategory = function() return {} end,
        RegisterAddOnCategory = function() end,
        OpenToCategory = function() end,
    }
    G.StaticPopupDialogs, G.UISpecialFrames, G.SlashCmdList = {}, {}, {}
    G.StaticPopup_Show = function(which, t1, t2, data) G.lastPopup = { which = which, t1 = t1, t2 = t2, data = data } end
    G.GetBindingKey = function() return "L" end
    for _, name in ipairs({ "SetOverrideBindingClick", "ClearOverrideBindings", "RegisterStateDriver",
        "UnregisterStateDriver", "ReloadUI", "OpenWorldMap", "ToggleQuestLog", "ChatFrame_OpenChat", "HideUIPanel",
        "ShowUIPanel", "hooksecurefunc", "PlaySound" }) do
        G[name] = function() end
    end
    G.ChatEdit_InsertLink = function() return true end
    G.YES, G.NO = "Yes", "No"
    G.C_AddOns = { IsAddOnLoaded = function() return false end }
    G.C_Item = { GetItemIconByID = function() return 1 end }
    local libs = {
        ["LibDataBroker-1.1"] = { NewDataObject = function(_, _, t) return t end },
        ["LibDBIcon-1.0"] = { Register = function() end, Show = function() end, Hide = function() end,
            Lock = function() end, Unlock = function() end },
    }
    G.LibStub = setmetatable({}, { __call = function(_, name) return libs[name] end })
    return env
end

return wow
