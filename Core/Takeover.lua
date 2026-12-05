-- Core/Takeover.lua
-- Hides Questie's tracker and the default tracker, and makes the quest log key open
-- Zonebound's log. Questie's map and minimap pins are never touched.
--
-- Default tracker (Forever: ObjectiveTrackerFrame): same method Questie uses on Forever
-- (QuestieCompat.HideWatchFrame): alpha 0 at once (not protected), Hide() out of combat,
-- re-applied from an OnShow hook. Restoring shows it again. No Blizzard function is replaced.
--
-- Questie's tracker: its saved option Questie.db.profile.trackerEnabled. The value before
-- Zonebound changed it is stored in ZoneboundDB.questieOriginal and put back on restore.
-- With Questie's tracker off, Questie's "hide icons of untracked quests" follows the
-- Blizzard watch list live, which is what Zonebound's Track mode changes.
--
-- Quest log key: override bindings (SetOverrideBindingClick) on every key bound to
-- TOGGLEQUESTLOG, pointing at a hidden button that toggles Zonebound's log. Cleared on restore.

local _, ns = ...

local Takeover = {}
ns.Takeover = Takeover

local KNOWN_TRACKERS = { "!KalielsTracker", "KalielsTracker", "ClassicQuestLog", "QuestLogEx", "Questie_Tracker",
    "QuestGuru", "WatchFrameExtended" }

local trackerHooked, hidingTracker = false, false
local bindingOwner, bindingButton

local function addonLoaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    return fn and fn(name) and true or false
end

---------------------------------------------------------------------------
-- Default tracker
---------------------------------------------------------------------------

local function defaultTracker()
    return _G.ObjectiveTrackerFrame or _G.QuestWatchFrame or _G.WatchFrame
end
Takeover.DefaultTrackerFrame = defaultTracker

local function applyDefaultTracker()
    local f = defaultTracker()
    if not f then return end
    if hidingTracker then
        f:SetAlpha(0)
        ns.OutOfCombat("defaultTracker", function() if hidingTracker then f:Hide() end end)
    else
        ns.OutOfCombat("defaultTracker", function()
            if hidingTracker then return end
            f:SetAlpha(1)
            f:Show()
        end)
    end
end

local function hideDefaultTracker(hide)
    local f = defaultTracker()
    if not f then return end
    if hide and not trackerHooked then
        f:HookScript("OnShow", function() if hidingTracker then applyDefaultTracker() end end)
        trackerHooked = true
    end
    local was = hidingTracker
    hidingTracker = hide
    if hide or was then applyDefaultTracker() end
end

---------------------------------------------------------------------------
-- Questie's tracker
---------------------------------------------------------------------------

local function questieProfile()
    local q = _G.Questie
    return type(q) == "table" and type(q.db) == "table" and type(q.db.profile) == "table" and q.db.profile or nil
end

local function questieTrackerModule()
    local loader = _G.QuestieLoader
    if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
    local ok, m = pcall(loader.ImportModule, loader, "QuestieTracker")
    return ok and type(m) == "table" and m or nil
end

function Takeover.QuestieTrackerEnabled()
    local p = questieProfile()
    if not p then return nil end
    return p.trackerEnabled == true
end

local function hideQuestieTracker()
    local p = questieProfile()
    if not p then return end
    if p.trackerEnabled then
        if ns.global.questieOriginal == nil then ns.global.questieOriginal = true end
        p.trackerEnabled = false
        local m = questieTrackerModule()
        if m and type(m.Update) == "function" then pcall(m.Update, m) end
        local base = _G.Questie_BaseFrame
        if base and base:IsShown() then ns.OutOfCombat("questieBase", function() base:Hide() end) end
        if not ns.global.notices.questieReload then
            ns.global.notices.questieReload = true
            ns.Print("Questie's tracker is now off (Zonebound replaces it). Type /reload once so Questie's map follows "
                .. "Zonebound's tracking. Tip: Questie option \"Hide icons of untracked quests\" makes the map show "
                .. "only this zone's quests.")
        end
    elseif ns.global.questieOriginal == nil then
        ns.global.questieOriginal = false
    end
end

local function restoreQuestieTracker()
    local p = questieProfile()
    local original = ns.global.questieOriginal
    ns.global.questieOriginal = nil
    if not p or original == nil then return end
    if original and not p.trackerEnabled then
        p.trackerEnabled = true
        StaticPopup_Show("ZONEBOUND_RELOAD")
    end
end

---------------------------------------------------------------------------
-- Quest log key
---------------------------------------------------------------------------

local function applyLogBindings(on)
    if not bindingOwner then return end
    ns.OutOfCombat("logBindings", function()
        ClearOverrideBindings(bindingOwner)
        if not (on and ns.db.general.enabled and ns.db.general.replaceLog) then return end
        for _, key in ipairs({ GetBindingKey("TOGGLEQUESTLOG") }) do
            if key then SetOverrideBindingClick(bindingOwner, false, key, bindingButton:GetName()) end
        end
    end)
end

-- Open Blizzard's quest log (the button in Zonebound's window).
function Takeover.OpenBlizzardLog()
    if InCombatLockdown() then
        ns.Print("Blizzard's quest log can't be opened from here during combat.")
        return
    end
    if type(_G.ToggleQuestLog) == "function" then
        _G.ToggleQuestLog()
    elseif _G.QuestLogFrame then
        ShowUIPanel(_G.QuestLogFrame)
    end
end

-- A small "Zonebound" button on Blizzard's quest log (world map quest panel on Forever).
local blizzButton
local function addBlizzardButton()
    local host = _G.QuestMapFrame or _G.QuestLogFrame
    local anchor = _G.WorldMapFrame or host
    if blizzButton or not host or not anchor then return end
    blizzButton = CreateFrame("Button", nil, anchor, "UIPanelButtonTemplate")
    blizzButton:SetSize(86, 20)
    blizzButton:SetText("Zonebound")
    blizzButton:SetFrameStrata("HIGH")
    blizzButton:SetFrameLevel(anchor:GetFrameLevel() + 20)
    -- In the map's title bar, left of the quest search box (and of the map button beside it).
    -- Fallback: inside the frame's top-left, after the title.
    local search = _G.QuestScrollFrame and _G.QuestScrollFrame.SearchBox
    if search then
        blizzButton:SetPoint("RIGHT", search, "LEFT", -40, 0)
    else
        blizzButton:SetPoint("TOPLEFT", anchor, "TOPLEFT", 200, -2)
    end
    blizzButton:SetScript("OnClick", function()
        if _G.WorldMapFrame and _G.WorldMapFrame:IsShown() then HideUIPanel(_G.WorldMapFrame) end
        if _G.QuestLogFrame and _G.QuestLogFrame:IsShown() then HideUIPanel(_G.QuestLogFrame) end
        ns.QuestLog.Show()
    end)
    -- Map addons (Leatrix Maps) draw their own title bar far above the map's frame level;
    -- stay above whatever the search box sits on. Done a frame later, after their layout.
    local function raise()
        local level = anchor:GetFrameLevel() + 20
        if search then level = math.max(level, search:GetFrameLevel() + 2) end
        blizzButton:SetFrameLevel(math.min(level, 10000))
    end
    local function update()
        local show = ns.db.general.enabled and ns.db.general.replaceLog and host:IsVisible()
        blizzButton:SetShown(show and true or false)
        if show then
            raise()
            C_Timer.After(0, raise)
        end
    end
    host:HookScript("OnShow", update)
    host:HookScript("OnHide", update)
    update()
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------

function Takeover.Apply()
    local g = ns.db.general
    local replaceTracker = g.enabled and g.replaceTracker
    hideDefaultTracker(replaceTracker and true or false)
    if replaceTracker then hideQuestieTracker() else restoreQuestieTracker() end
    applyLogBindings(true)
end

local function noticeOtherTrackers()
    for _, name in ipairs(KNOWN_TRACKERS) do
        if addonLoaded(name) and not ns.global.notices["other:" .. name] then
            ns.global.notices["other:" .. name] = true
            ns.Print(string.format("%s is also loaded. It shows its own quest tracker; consider disabling it, or "
                .. "turn off \"Replace tracker\" in Zonebound's settings.", name))
        end
    end
end

function Takeover.Start()
    StaticPopupDialogs["ZONEBOUND_RELOAD"] = {
        text = "Zonebound: Questie's tracker was turned back on. Reload the UI now so Questie can show it?",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function() ReloadUI() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    bindingOwner = CreateFrame("Frame", "ZoneboundBindingOwner", UIParent)
    bindingButton = CreateFrame("Button", "ZoneboundLogToggleButton", UIParent)
    bindingButton:SetScript("OnClick", function() ns.QuestLog.Toggle() end)
    ns.On("UPDATE_BINDINGS", function() applyLogBindings(true) end)
    Takeover.Apply()
    -- Questie builds its tracker a moment after login: apply once more when it has.
    C_Timer.After(5, Takeover.Apply)
    pcall(addBlizzardButton)
    if _G.WorldMapFrame and not blizzButton then
        _G.WorldMapFrame:HookScript("OnShow", function() pcall(addBlizzardButton) end)
    end
    C_Timer.After(8, noticeOtherTrackers)
end

-- Frame names, for the probe.
function Takeover.FrameNames()
    local out = {}
    for _, name in ipairs({ "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame", "QuestMapFrame", "QuestLogFrame",
        "WorldMapFrame", "Questie_BaseFrame" }) do
        out[#out + 1] = name .. "=" .. (_G[name] and "yes" or "no")
    end
    return out
end
