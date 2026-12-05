# Zonebound: build notes

Working notes for Austin: what was found about the WoW: Forever client, decisions made
without asking, and the in-game test checklist. Everything in "API findings" was read from
the installed addons in `E:\Blizzard\World of Warcraft\_forever_\Interface\AddOns`
(Questie 12.18.0, QuestieDB 1.1.10, Tradebook) on 2026-12-04. None of it has been run in
game yet: `/zb probe` is there to confirm it.

## 1. API findings

### Client and TOC

- Forever is `## Interface: 16001` (Tradebook's TOC; Questie's `Questie_Forever.toc` and
  QuestieDB's TOC agree). `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` identifies it (Questie
  `Modules/VersionCheck.lua`).
- The TOC is named `Zonebound_Camelot.toc`, not `Zonebound.toc`: Tradebook found that Forever
  accepts `_Camelot` and `_Forever`, but the BigWigs packager only recognises `_Camelot`
  as Forever and otherwise skips the CurseForge upload (Tradebook `docs/DECISIONS.md`,
  2026-11-13). With no plain `Zonebound.toc`, Retail and Classic Era don't list the addon.

### Quest log API (`Core/QuestAPI.lua`)

Forever exposes the **retail-style `C_QuestLog` namespace, by quest ID**. Questie's Forever
branches (`Questie/Modules/QuestieCompat.lua`) use:

| Need | Forever call |
|---|---|
| enumerate | `C_QuestLog.GetNumQuestLogEntries()`, `C_QuestLog.GetInfo(index)` (`title, level, isHeader, isCollapsed, questID, frequency, isHidden, ...`) |
| complete / failed | `C_QuestLog.IsComplete(id)`, `C_QuestLog.IsFailed(id)` |
| objectives | `C_QuestLog.GetQuestObjectives(id)` -> `{text, type, finished, numFulfilled, numRequired}` |
| watches | `C_QuestLog.AddQuestWatch(id)`, `RemoveQuestWatch(id)`, `GetQuestWatchType(id)` (non-nil = watched). Forever's own quest log calls these directly, bypassing the classic index wrappers (Questie `QuestieTracker.lua` hooks them for that reason). |
| select | `C_QuestLog.SetSelectedQuest(id)`, `GetSelectedQuest()`, `GetLogIndexForQuestID(id)` |
| share | `C_QuestLog.IsPushableQuest(id)`; `QuestLogPushQuest()` on the selected quest |
| abandon | `SetAbandonQuest()` (global if present, else `C_QuestLog.SetAbandonQuest`), then `C_QuestLog.AbandonQuest()` |
| link | `C_QuestLog.GetQuestLink(id)` / `GetQuestLink(id)` |
| cap | `C_QuestLog.GetMaxNumQuestsCanAccept()` (fallback 40) |
| gray range | `C_QuestLog.GetTrivialRange()` (Questie: "keeps quests green at this offset (<=)") |
| quest item | `GetQuestLogSpecialItemInfo(logIndex)` |
| text / rewards | `GetQuestLogQuestText`, `GetQuestLogRewardXP`, `GetNumQuestLogRewards`, `GetQuestLogRewardInfo`, `GetNumQuestLogChoices`, `GetQuestLogChoiceInfo`, `GetQuestLogRewardMoney` on the selected quest (not confirmed on Forever: the probe lists which exist) |

`QuestAPI` falls back to the classic index family (`GetQuestLogTitle`, `IsQuestWatched(index)`,
...) when `C_QuestLog.GetInfo` is missing. Every call goes through `pcall`; nothing else in
Zonebound calls the client quest API.

Collapsed headers: whether `C_QuestLog.GetInfo` still lists quests under a collapsed header
on Forever is not known. The probe prints the collapsed-header count next to the quest
count; if quests go missing while Blizzard's log has collapsed headers, that's why.

### Questie / QuestieDB

- QuestieDB is a separate addon. It publishes the global **`LibQuestieDB`** (`src/api.lua`):
  `LibQuestieDB.Quest|Npc|Object|Item.Get(id, field)`, `RequireContract(n)` (installed
  contract 5, supports consumers back to 1). Questie itself just aliases it
  (`QuestieDB.QueryQuestSingle = LibQuestieDB.Quest.Get`). There is no
  `QuestieLoader:ImportModule("QuestieDB")` path needed; Zonebound reads `LibQuestieDB`
  directly (as Tradebook does) and works whether or not Questie is loaded.
- Per quest (`Types/Quest.t.lua`, `General.t.lua`):
  - `objectives` = `{ creatures {npcId, text?, count}, objects {...}, items {itemId, text?}, reputation, killCredit {npcIds[], creditNpc, text?}, spells }`
  - items -> `Item.Get(id, "npcDrops")` / `"objectDrops"` -> NPC / object `spawns`
  - `triggerEnd` = `{ text, spawnList }` (explore / event areas); `extraObjectives` = `{ spawnList, icon, text, ... }`
  - `finishedBy` = `{ npcIds[], objectIds[] }` (turn-in), `startedBy` likewise
  - `spawns` = `{ [areaID] = { {x, y, phase?}, ... } }`, 0-100 coordinates, already in Forever's frame
    (Questie draws them unchanged; `LibQuestieDB.EraToForever` is only for Era-framed data).
    Some NPCs only have `waypoints` (`{ [areaID] = { path... } }`).
  - `zoneOrSort` (positive area ID or negative sort).
- Zones: `LibQuestieDB.Support.Get("ZoneDB")` holds `private.areaIdToUiMapId`,
  `uiMapIdToAreaId`, `subZoneToParentZone` (+ `...Override`) **as Lua source strings**
  (`"return {...}"`, decoded with `loadstring`), `private.dungeons`
  (`[areaID] = {name, altAreaIds, parentZone, entrances}`), and `instanceIdToAreaId`
  (`GetInstanceInfo()` 8th return -> dungeon area). Dungeon/raid spawns are keyed by the
  dungeon's area, so they belong to the instance, not to the zone with the entrance.
- XP: Questie's `QuestXP` module (`QuestieLoader:ImportModule("QuestXP"):GetQuestLogRewardXP(id)`)
  when the client's `GetQuestLogRewardXP` gives nothing.

### Zone detection (`Core/Zones.lua`)

`C_Map.GetBestMapForUnit("player")` -> climb `C_Map.GetMapInfo(...).parentMapID` to the
Zone-type map -> `uiMapIdToAreaId`. In instances: `IsInInstance()`, `GetInstanceInfo()`
instance ID -> `instanceIdToAreaId`. Events: `ZONE_CHANGED_NEW_AREA`,
`PLAYER_ENTERING_WORLD`. Map IDs are checked with `issecretvalue` (Forever has secret
values; Tradebook does the same). World positions: `C_Map.GetWorldPosFromMapPos(map,
CreateVector2D(x/100, y/100))` and `C_Map.GetPlayerMapPosition` (nil in instances).

### Frames

- Default tracker: **`ObjectiveTrackerFrame`** (Questie hides it on Forever with alpha 0 + `Hide()`
  out of combat, and warns that calling its `Update()` taints).
- Default quest log: **`QuestMapFrame`** inside `WorldMapFrame` (retail layout), opened by
  `ToggleQuestLog()` / the `TOGGLEQUESTLOG` binding (L).
- Questie's tracker: frame `Questie_BaseFrame`; saved option
  **`Questie.db.profile.trackerEnabled`**. `QuestieTracker:Disable()` also wipes Questie's
  tracked lists and reloads, so Zonebound sets the option directly and calls
  `QuestieTracker:Update()`, which hides the frame when the option is off. With the tracker
  off and Questie's "Hide icons of untracked quests" on, Questie's map follows the
  Blizzard watch list live (`QuestieTracker.lua`, `DisabledWatchRefresh`). That's what
  Zonebound's Track mode changes, so "Questie's map follows" works through watches.

### Tooling found locally

LuaJIT 2.1 and luacheck 1.2 (through `~/.luarocks/bin/luacheck.bat` with Tradebook's
`lfs` shim). busted can't be installed here (luasystem needs a C compiler), so the specs
are written for busted and `tests/busted_shim.lua` runs them locally; CI runs real busted.
