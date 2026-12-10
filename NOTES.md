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

### First in-game probe (2026-12-04, build 71309, interface 16001, WOW_PROJECT_ID 18)

- `C_QuestLog` family; 31/37 probed functions. The 6 missing are all old-style fallbacks that have a
  `C_QuestLog` or other replacement that is present: `C_QuestLog.GetQuestLink` (global `GetQuestLink`
  is used), `GetQuestLogTitle`, globals `SetAbandonQuest`/`AbandonQuest`/`IsQuestWatched`/`AddQuestWatch`.
- 30 quests listed with 4 collapsed headers: `C_QuestLog.GetInfo` lists quests under collapsed headers.
- QuestieDB ok (contract 5, baked); all 30 quests known, 22 with spawn/turn-in locations.
- Inside Gnomeregan `C_Map.GetBestMapForUnit` is nil and there is no world position; the zone came from
  the instance table (key 721), and 2 quests matched it. All Quests view falls back to level sort there.
- QuestieDB's Forever `areaIdToUiMapId` maps some dungeons to maps the client lacks (Gnomeregan 721 -> 226;
  `C_Map.GetMapInfo(226)` is nil). `OpenWorldMap(226)` then errors in Blizzard's MapUtil and in RareScanner.
  `Zones.MapForArea` now only returns maps that exist, falling back to the dungeon's entrance zone
  (`dungeons[id][3]`) for opening the map, but never for coordinates.
- `@project-version@` shows in local builds; the packager replaces it on release.

## 2. Decisions made without asking

| # | Decision | Why |
|---|---|---|
| D1 | TOC is `Zonebound_Camelot.toc` (brief said `Zonebound.toc`). | Packager only recognises `_Camelot` as Forever (Tradebook lesson). |
| D2 | Flat repo: the repo root is the addon folder; `.pkgmeta` ignores `docs`, `scripts`, `tests`, `.github`, `NOTES.md`. `scripts/sync.ps1` copies only addon files. | Matches the layout in the brief. |
| D3 | `Libs/` is git-ignored. `sync.ps1` vendors the four libraries from Tradebook's `Tradebook\Libs` when missing (`-LibsFrom` to change). | Same as Tradebook; releases get them from `.pkgmeta` externals. |
| D4 | QuestieDB is read only through the global `LibQuestieDB` (contract 1 required, installed 5). Questie itself is only touched for its tracker setting, its `QuestieTracker:Update()` and its `QuestXP` estimate. | Public, versioned API; works with QuestieDB without Questie. |
| D5 | Header zone is a **fallback** (used only when objectives/turn-in place the quest nowhere). The "Quest log header zone" setting turns the fallback off when QuestieDB is present; without QuestieDB it is always used. | Using it always would put e.g. a Deadmines quest in Westfall. |
| D6 | **Here** = an unfinished objective is in this zone, or it's complete and the turn-in is here. **This zone** = belongs only by header or by turn-in-while-in-progress. | One reading of "can progress or turn in right now". |
| D7 | Zone memory also applies rule 5 to saved sets: on entering, saved quests that no longer belong (e.g. finished, turn-in elsewhere) aren't re-tracked. Quests tracked by hand that don't belong stay while you're in the zone, then drop on the next entry. Hand-untracked quests are remembered per zone (`untracked`) so a quest that later starts belonging here isn't re-added. | Rules 3, 5 and 6 together. |
| D8 | While you stay in a zone, quests that **newly belong** (accepted here, or their objectives/turn-in moved here) get tracked; quests that stop belonging are untracked unless pinned or tracked by hand. | Keeps the tracker "this zone" without waiting for a zone change. |
| D9 | Track mode: a watch change made elsewhere (Blizzard UI, Questie) counts as a manual track/untrack in the current zone, except the game's auto-watch of a just-accepted quest (ignored for 3 s after `QUEST_ACCEPTED`; zone rules decide). | Rule 6, without the auto-watch fighting zone rules. |
| D10 | Filter-only mode keeps its tracked set in `ZoneboundCharDB.tracked`; Track/Untrack there change only Zonebound's rows and memory. | Filter mode "never changes watches". |
| D11 | "Hide row" hides until the next zone change (not saved). | Lightweight; untrack is the saved version. |
| D12 | Pinning a quest also tracks it; unpinning a quest that doesn't belong here untracks it; untracking a pinned quest unpins it. | Avoids pinned-but-hidden states. |
| D13 | Quest log takeover = override bindings on the keys bound to `TOGGLEQUESTLOG` (L), plus a "Zonebound" button on Blizzard's log. The micro-menu quest button and the world map's quest panel are left alone. | No Blizzard function replaced, no taint; Forever's log lives inside the world map, which must keep working. |
| D14 | Default tracker hidden like Questie does on Forever (alpha 0, `Hide()` out of combat, re-applied from `OnShow`). Questie's tracker: `trackerEnabled = false` + `QuestieTracker:Update()`; the original value is kept in `ZoneboundDB.questieOriginal` (account-wide, set once) and restored (with a reload prompt) when "Replace tracker" is turned off. A one-time chat note suggests `/reload` after the first takeover so Questie's map follows watches cleanly. | Questie's own `Disable()` wipes its tracked lists and forces a reload. |
| D15 | Hide-in-combat uses a secure state driver on a root frame (`[combat] hide; show`), because the tracker holds secure item buttons. Item buttons are created, moved and hidden only out of combat; during combat only objective texts update and the layout waits for combat to end. | Combat lockdown. |
| D16 | Nearby uses a hand-made adjacency table for the classic Eastern Kingdoms / Kalimdor zones (`Core/Zones.lua`). Forever's new zones (Riverglades, Zephras Isle, Darkspear Islands, Shen'dralas, Mount Hyjal) aren't in it. Ships as **"Nearby (beta)", off by default**. | No adjacency API; data unverified on Forever. |
| D17 | Distance = straight-line yards from the player to the nearest unfinished-objective spawn (or turn-in when complete), via `C_Map.GetWorldPosFromMapPos`, max 60 points per objective and 25 drop sources per item. In instances the player position is unavailable, so the All view falls back to level order with the header note. | Cheap enough at 2 s; matches the brief's buckets. |
| D18 | The All view never changes watches. Expanded state is per character and pruned when a quest leaves the log, so a re-accepted quest arrives collapsed. "Open in log" click can expand the row instead (setting, off). | Section 5a. |
| D19 | Click bindings: each combo holds one action by construction; one combo must keep "Context menu" (refused otherwise), so every action stays reachable. Two modifiers held = no action. | "Conflict-free guarantee". |
| D20 | Own small context menu instead of Blizzard's `UIDropDownMenu`/`MenuUtil`. (Settings dropdowns changed in v1.1.1: they use the client's `WowStyle1DropdownTemplate`, as BeastXP and Leatrix do on Forever, made at login with the pages; the own menu is the fallback.) Its only `OnUpdate` runs while it's open (auto-close after 4 s away). | Taint-free and styled like the rest. |
| D21 | Settings are per-character profiles in `ZoneboundDB.profiles["Name-Realm"]`; zone memory, pins and expanded rows are in `ZoneboundCharDB`. | "Per-character by default, copy from another character". |
| D22 | Log cap: `C_QuestLog.GetMaxNumQuestsCanAccept()`, 40 if missing. Warning color from 5 below the cap. | Brief says 40; the API decides. |
| D23 | Icon: `Media/icon.tga` (64x64 32-bit TGA, minimap button, settings and the AddOns list) is made from the logo `docs/zonebound_logo.png` by `scripts/make_icon.py` (trimmed to the gold frame, transparent rounded corners). It replaced the first build's drawn placeholder. | Austin sent the logo (2026-12-10). |
| D24 | Brand accents from `dls_icon.svg`: teal `#4CD3B6` (default accent), ember `#E0904F`, cream `#F4F1EA`, plus WoW gold. | "Take accent colors from these". |
| D26 | Middle-click defaults to **Abandon** (Austin, after v0.1 build). The confirmation popup guards accidental clicks; Middle with a modifier stays unbound. | Austin asked for an Abandon default. |
| D27 | Tracker **grows down and left from its top-right corner** by default; Settings > Tracker > "Grows" picks any corner. After a drag or resize the frame is re-anchored by that corner (the client otherwise picks its own anchor, which changed the growth direction), and the resize grip moves to the side that moves. | Austin's request. |
| D28 | **Custom view** (Austin): a third tracker view and log tab listing quests the player adds (`ZoneboundCharDB.custom`). Like the All view it is display only: it never changes watches, so zone memory and Questie's map keep working. Default click Shift-Middle (click-binding rev 3 fills it in where unbound). | Austin's request. |
| D29 | **World map quest log** (Austin): Blizzard's QuestMapFrame title rows get the level tag, pin mark and XP by changing the row text after `QuestLogQuests_Update`. If the longer text would wrap (and overlap the objectives) it falls back to the level alone, then to Blizzard's text; XP is also added to the row tooltip (`QuestMapLogTitleButton_OnEnter`). The Forever UI source isn't on disk, so this assumes the retail layout (`QuestScrollFrame.titleFramePool` or `.Contents` children with `.questID`/`.Text`); `/zb probe` reports "map quest log: hooked, rows, decorated" to check it. | Replacing Blizzard's panel risks taint on the world map. |
| D30 | **Quest map in the log** (Austin, from another addon's screenshot): the details pane draws the zone's map art (`C_Map.GetMapArtLayers` / `GetMapArtLayerTextures`, layer 1, tiles scaled to the pane) with the same points distance sorting uses (`e.mapPoints`: unfinished objectives, or the turn-in when complete), up to 150 spots, plus the player arrow. Zone chosen by `Tracking.MapArea`: current zone first, else the zone with the most spots. No map for dungeons without map art. The world map's pins still belong to Questie / Blizzard. | Austin's request. |
| D31 | **Revealed quest map** (Austin): the full set of map overlays comes from Blizzard's `WorldMapOverlay` + `WorldMapOverlayTile` tables for the Forever build (wago.tools product `wowf`, 1.60.1.71309), generated into `Data/MapOverlays.lua` by `scripts/gen_map_overlays.py <build>`: 1073 overlays on 84 map arts, keyed by `C_Map.GetMapArtID`. Checked against Leatrix Maps' reveal data (Durotar matches). Leatrix's own table is private to that addon and not licensed for reuse, so it isn't read or copied. **Rerun the script after a game patch** if new zones look unrevealed. "Explored" mode uses `C_MapExplorationInfo.GetExploredMapTextures`. | Austin's request. |
| D32 | **Scattered objectives** (Austin, Nogg's Ring Redo): an unfinished objective whose sources span `ZoneResolver.SCATTERED_ZONES` (5) zones or more doesn't place the quest. If only such objectives are left, the quest goes to its turn-in zone ("This zone" there; reasons "turn-in here, objectives are found all over"), and its distance and log map use the turn-in spot. A quest with a specific objective as well still goes by that one. | Austin's request. |
| D33 | **Group members on a quest** (Austin): the "[3]" seen on the map's quest rows is Blizzard's count of party members on the quest (`C_QuestLog.IsUnitOnQuest`), not a Zonebound bug. Zonebound shows the same "[N]" (light blue) before titles via `W.TitleText`, and lists the names in class colours in the tracker and log row tooltips. Recomputed on every model refresh, `GROUP_ROSTER_UPDATE` and party `UNIT_QUEST_LOG_CHANGED` (throttled). | Austin's request. |
| D34 | **Free-flow tracker height** (Austin): replaces Max height / "Fit every quest". Default `tracker.height = nil`: the list fits its quests in every view, up to the room between the fixed corner and the screen edge. The grip (in the corner opposite the fixed one) resizes width and height; on release the height is saved and the list scrolls inside. "Automatic height" (header menu, settings) clears it. Collapsing the whole tracker still shrinks it to the header. | Austin's request. |
| D35 | **Dungeon by entrance** (Austin, like Fellowship Ledger's doors): outside, the player's zone and spot are sampled every second and on PLAYER_LEAVING_WORLD. On entering an instance, the dungeon whose QuestieDB entrance (`dungeons[id][4]`) is within 6 map units of the last spot (fresh within 5 min) is the one entered; Dire Maul's made-up wing areas roll up to Dire Maul. A known instance ID (`instanceIdToAreaId`) wins unless its entrance is the one near (shared entrances like Blackrock Mountain), so summons and teleports aren't misread. The answer is kept per instance in `ns.char.instance` (survives /reload inside). While the game can't say where you are (loading screens), the last known place is held. `/zb probe` shows "dungeon: found by ...". | Austin's request; instance ID kept as the authority when known. |
| D36 | **Available nearby** (Austin): the tracker's last section lists quests to pick up whose giver is within `tracker.availableRange` yards (1000), nearest first, at most 10; left out when none. The list is Questie's own (`QuestieLoader:ImportModule("AvailableQuests").__availableQuests`, read-only), so it matches Questie's "!" icons and its availability rules (prerequisites, race/class, level, exclusives, blacklist) instead of a second, weaker copy; without Questie the section never shows. Starters (NPC/object spawns, not items) come from LibQuestieDB `startedBy`. Default colours yellow + orange; grey/green/red are options (grey also needs Questie to list low-level quests). Rows aren't quest-log rows: no click actions; hover shows the giver, click opens the map. | Questie's table is internal (double underscore): if a Questie update renames it, the section just stays empty and the probe says "not found". |
| D37 | **Available nearby clicks** (Austin): Ctrl-click sets a waypoint to the nearest giver spawn, the way Beast Lore Plus does it: Blizzard's user waypoint (super-tracked) where `C_Map.CanSetUserWaypointOnMap` allows, plus a TomTom arrow when TomTom is loaded (one Zonebound arrow at a time). Alt-click ignores the quest per character (`ns.char.ignoredAvailable`); Settings > Tracker > "Bring back ignored quests" clears the list. Plain click still opens the map. These rows keep fixed clicks instead of the click-binding table, which is for quests in the log. | Austin's request; same waypoint code as his other addon. |
| D38 | **ZoneboundAPI** (Austin, 2026-12-08, for Fellowship Ledger's "friends on this quest"): a small read-only global, `ZoneboundAPI.version` (1), `GetLogFrame()` and `GetSelectedQuest()` (the quest shown in the log while it is open, else nil), so another addon can follow the quest selected in Zonebound's log, which replaces the game's. Nothing in Zonebound reads other addons for it. | The selected quest is otherwise private to `UI/QuestLog.lua`. |
| D39 | **Waypoint click action** (Austin): `waypoint` in the click actions, default Ctrl-Middle (Clicks REV 4 fills it only where Ctrl-Middle was still "none"), also in the context menu. It goes to the nearest of the quest's relevant points (`e.points`: unfinished objectives, or the turn-in when complete; the same points the log's map shows), or the first one when the player has no position. Shares `Available.SetWaypoint` with Available nearby (Blizzard pin + TomTom arrow, D37). Unmapping already existed as "None"; renamed "None (unbound)" and explained on the bindings page. | Austin's request. |
| D25 | Tests: busted specs in `tests/*_spec.lua`, run by busted in CI and by `tests/busted_shim.lua` locally. `tests/smoke_spec.lua` loads the whole addon against `tests/wowmock.lua` and drives login, zone changes, every click action, both views, the log, the probe and slash commands. | busted can't build here (no C compiler). |

## 3. In-game test checklist (for Austin)

Run `scripts\sync.ps1`, **fully restart WoW** (new TOC), turn on Lua errors (`/console scriptErrors 1` or BugSack).

1. **Probe**: `/zb probe`, paste the output back. Expect: family `C_QuestLog`, QuestieDB `ok (contract 5)`, zone tables from `QuestieDB`, a zone key that's a number, `frames: ObjectiveTrackerFrame=yes ... QuestMapFrame=yes`, quest log key `L`.
2. **First visit**: go to a zone with quests you haven't visited since installing. Every quest whose objectives (or completed turn-in) are there is tracked; Here / This zone look right; others are untracked (Questie's map follows after the one `/reload`).
3. **Leave and return**: untrack one quest (Shift-Right), leave the zone, come back: it stays untracked, the rest are tracked.
4. **New quest elsewhere**: leave, accept a quest in another zone whose objectives are in the first zone, return: it's tracked there.
5. **Pin across zones**: Alt-Left a quest, travel: it stays in the Pinned section everywhere. Unpin it away from its zone: it disappears.
6. **Dungeon mode**: enter a dungeon you have quests for: one Dungeon section with only that instance's quests (+ pinned). "Collapse in instances" collapses the tracker.
7. **Every default click** in the tracker and the log (table in README). Abandon always asks first. Link goes into the chat box. Show on map opens the quest's zone.
8. **All Quests view** (header "All", `/zb all`, Shift-right-click the minimap button, key binding): all rows collapsed; expand one; "Allow several expanded" off -> only one at a time; walk around: the closest-first order changes about every 2 s, but not while the mouse is over the tracker; "120 yd" / "Other continent" hints. In a dungeon: "Sorted by level (distance unavailable)". Switching back to Zone view leaves tracking unchanged.
9. **Takeover**: Questie's tracker and Blizzard's tracker are gone, L opens Zonebound's log, the "Blizzard log" button opens Blizzard's, and the "Zonebound" button on Blizzard's log comes back. Turn off "Replace tracker": accept the reload prompt; Questie's tracker is back exactly as before. Turn off "Replace quest log": L opens Blizzard's log again.
10. **No-Questie fallback**: disable Questie and QuestieDB, `/reload`: no errors; quests placed by log headers; the log shows "Install Questie or QuestieDB..."; All view says "Sorted by level".
11. **Combat**: fight with a quest item button on the tracker (use it in combat); progress an objective in combat (count updates); accept/turn in after combat. No "action blocked" / taint messages. "Hide in combat" hides it during combat.
12. **Minimap / Broker**: text `Zone · N quests · M ready`; left = log, right = settings, shift = tracker, shift-right = view; tooltip counts; hide/lock in settings.
13. **/reload** keeps zone memory, pins, expanded rows, tracker position and settings, and doesn't reset the current zone's tracking.
14. **Log window**: search, Current zone / All quests, rewards with choice tooltips, Share greyed when not shareable, count `x/40` turns orange near the cap with drop suggestions on the tracker's counter tooltip.
15. **Styles**: Native / Plain / Parchment, accent colors, font size.
16. **Growth**: with the default, accept or track quests: the top-right corner stays put and the tracker grows down and left. Drag it elsewhere and repeat. Switch "Grows" to each other corner: the tracker doesn't jump, and it then grows away from that corner; the width grip is on the moving side. Middle-click a row: the Abandon prompt appears.

Things most likely to need a fix after the probe: reward functions on Forever (probe "missing" list), whether `C_QuestLog.GetInfo` lists quests under collapsed headers, `SearchBoxTemplate` / `MinimalSliderTemplate` names, and the gradient glow.

## 4. Later (GitHub issues, not built)

Quest chain view; shared party progress; Fellowship Ledger / Tradebook integration; per-zone notes.
