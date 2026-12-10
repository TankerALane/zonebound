-- luacheck config for Zonebound (WoW: Forever, Lua 5.1)
std = "lua51"
max_line_length = 130
codes = true
self = false

exclude_files = { "Libs/", ".release/", "scripts/lfs_shim/" }

ignore = {
    "212/self", -- unused self in methods
    "211/_.*", "212/_.*", "213/_.*",
}

globals = {
    "ZoneboundDB", "ZoneboundCharDB", "SLASH_ZONEBOUND1", "SLASH_ZONEBOUND2", "SlashCmdList",
    "StaticPopupDialogs", "UISpecialFrames",
    "BINDING_HEADER_ZONEBOUND", "BINDING_NAME_ZONEBOUND_TOGGLE_LOG", "BINDING_NAME_ZONEBOUND_TOGGLE_TRACKER",
    "BINDING_NAME_ZONEBOUND_TOGGLE_VIEW", "Zonebound_ToggleLog", "Zonebound_ToggleTracker", "Zonebound_ToggleView",
    "ZoneboundAPI",
}

read_globals = {
    "UiMapPoint", "C_SuperTrack", "UnitXP", "UnitXPMax", "GameTooltipTextSmall", "GameTooltipText", "GetXPExhaustion", "GameTooltip_SetDefaultAnchor", "BreakUpLargeNumbers", "STANDARD_TEXT_FONT", "UnitAffectingCombat", "MenuUtil", "Menu",
    "_G", "C_AddOns", "C_Map", "C_QuestLog", "C_Timer", "ChatEdit_InsertLink", "ChatFrame_OpenChat",
    "ClearOverrideBindings", "CreateFrame", "CreateVector2D", "DEFAULT_CHAT_FRAME", "Enum", "GameFontDisable",
    "RAID_CLASS_COLORS", "TooltipUtil", "QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST", "GameFontHighlight", "GameFontHighlightSmall", "GameFontNormal", "ChatFontNormal", "GameTooltip", "GetBindingKey",
    "GetCursorPosition", "GetMoney", "GetRealmName", "GetServerTime", "GetTime", "HideUIPanel",
    "InCombatLockdown", "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown", "LibStub", "NO", "OpenWorldMap",
    "PlaySound", "RegisterStateDriver", "ReloadUI", "SOUNDKIT", "Settings", "SetOverrideBindingClick",
    "ShowUIPanel", "StaticPopup_Show", "UIParent", "UnitFullName", "UnitLevel", "UnregisterStateDriver", "YES",
    "date", "issecretvalue", "time", "tinsert", "unpack", "GetCoinTextureString", "hooksecurefunc",
    "MouseIsOver", "GetMouseFocus", "GetItemCount", "C_Item", "SettingsPanel", "ColorPickerFrame",
    "UIDropDownMenu_Initialize", "loadstring", "WorldMapFrame", "QuestMapFrame_OpenToQuestDetails",
    "GetItemInfo", "BackdropTemplateMixin", "Minimap", "CreateColor", "CreateFont", "GetBuildInfo",
    "GetCoinTextureString",
}

files["tests/"] = { std = "+busted", globals = { "assert" } }
files["Data/"] = { max_line_length = false } -- generated
