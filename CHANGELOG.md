# Changelog

## Unreleased

- Tracker: a quest you picked up in a zone, finished elsewhere and brought back to hand in there (Hidden
  Enemies, picked up from and handed to Thrall in Orgrimmar) shows up again when you come back. It
  was left out because the zone remembered it as "seen, not tracked" from when its objectives were
  somewhere else. A quest you untracked by hand in a zone still stays untracked there.

## v1.5.1

- Tracker: the All view has the header's sort button too. Near keeps the closest-first order; Level (or any
  order picked in Settings) sorts the whole list by it. The distance hint still shows on each line.

## v1.5.0

- Tracker: the quest item button beside a quest uses the item again. A quest row could sit on top of it and
  take the click, opening the quest log instead.
- Tracker: quest item buttons show the item's cooldown (the usual clock sweep), also in combat.
- Tracker: quest item buttons sit just outside the tracker beside their quest (on the left; on the right if
  the tracker grows rightwards), so the quest text keeps its place. Long objectives wrap onto more lines,
  lined up under the objective's text rather than under its "- 0/1", so the tracker can be made slimmer:
  down to 150 wide (was 180). In combat the list doesn't scroll while item buttons are showing.

## v1.4.2

- The tracker starts a little lower and further in from the top-right corner on a new character (and after
  "Reset position"). Characters that already have a position keep it.

## v1.4.1

- New icon: the Zonebound logo (compass and belt) on the minimap button, in settings and in the AddOns list,
  in place of the placeholder.
- Waypoints (Ctrl-click in Available nearby, the Waypoint click action): with TomTom, only a TomTom arrow;
  without it, Blizzard's map pin. Before, both were set.
- Available nearby: the range is now 750 yards by default (it was 1000), and the slider goes from 250 to
  1500 yards in steps of 50. A range left on the old default moves to 750 once.
- Experience bar: the level-up **+** now sits just outside the right end of the bar instead of over it.

## v1.4.0

- Dungeon quests show **[40D]** and raid quests **[60R]** everywhere a level is shown (tracker, log, map quest
  list, Available nearby), and "Dungeon" or "Raid" in the log's details, like elite quests show [11+]. Uses Questie's tags when Questie is
  loaded (it marks quests the game leaves untagged, such as Ancient Gurubashi Idol), then the game's.

## v1.3.1

- Experience bar: the green fill and its marker now move as soon as a quest is turned in or becomes ready.
  They only redrew when your XP changed, so after a turn-in they could stay one quest too far.

## v1.3.0

- **Ready quests on the experience bar**: a green fill, drawn like the rested fill, shows how far your bar
  would go if you turned in every ready quest in the current zone. When those turn-ins would level you, a
  large green **+** sits just past the end of the bar; otherwise a green end marker like the rested one, with a small
  turn-in **?** above it, shows where it stops. Hover the bar: Blizzard's tooltip gains "Ready to turn in here"
  with the XP and where it takes you. On by default; turn it off in Settings > Tracker > Rows.

## v1.2.1

- Elite quests show **[11+]** everywhere a level is shown: the tracker, the log, the map's quest list and
  Available nearby, plus "Elite" in the log's details. Uses Questie's tags when Questie is loaded (it marks
  quests the game leaves untagged, such as Threat from Below), then the game's own tag and group size.

## v1.2.0

- New click action **Waypoint**: a map pin (and TomTom arrow, with TomTom) to the quest's nearest unfinished
  objective, or to the turn-in once it's complete. On **Ctrl-Middle-click** by default (only where that click was
  still unbound) and in the quest's right-click menu; bind it to any click in Settings > Click bindings.
- Click bindings: "None" is now "None (unbound)", and the page says so: a click set to it does nothing and
  drops out of the Shift list of clicks.

## v1.1.2

- For other addons: `ZoneboundAPI.GetSelectedQuest()` and `ZoneboundAPI.GetLogFrame()` say which quest the log
  shows, so Fellowship Ledger can show friends on that quest beside it.

## v1.1.1

- Available nearby: **Ctrl-click** a quest for a waypoint to its quest giver (Blizzard's map pin, and a TomTom
  arrow when TomTom is installed). **Alt-click** ignores a quest you don't want, so it stops coming up (per
  character); Settings > Tracker > "Bring back ignored quests" undoes it.
- Tracker: an optional dark background behind the quests, shown out of combat (or always, if you choose), with
  its own opacity. "Hide the tracker in combat" sits with it under Settings > Tracker > Background and combat.
- Settings: the dropdowns are now Blizzard's own dropdown menus.

## v1.1.0

- Tracker: a new last section, **Available nearby**: quests you can pick up whose quest giver is within 1000 yards
  (the ones Questie shows with a "!"), nearest first, with the distance. It only appears when one is near.
  Yellow and orange quests by default; grey, green and red can be turned on, and the range changed, in
  Settings > Tracker > Available nearby. Hover for the quest giver; click to open the map there. Needs Questie.

## v1.0.1

- Closest first: quests ready to turn in are placed by how far their turn-in is, among the others, instead of
  all at the top, so a quest near the top really is near. ("Completed quests: On top" still applies to the
  other sorts.)
- Ready quests show how far their turn-in is ("120 yd") in the tracker, whatever the sort. Setting: Tracker >
  Distance to the turn-in on ready quests (on by default).

## v1.0.0

First full release, after the v0.x betas were tested in game.

- The Nearby section is no longer labelled beta (still off by default: Settings > Zone rules).
- No other changes since v0.2.4.

## v0.2.4

- Dungeons are recognised by the entrance you walked through (like Fellowship Ledger), so Forever's newer
  dungeons that the game's instance ID doesn't name are still found. Dungeons sharing an entrance (Blackrock
  Mountain) are told apart by the instance ID, and a summon or teleport goes by the instance ID. The dungeon is
  kept through a /reload inside, and the last known place is held through loading screens until the game can
  say where you are again.

## v0.2.3

- Quest log: an "Abandon all" link on each zone header of the All quests tab. It asks about each quest in
  that zone in turn (Yes, Skip or Stop; Escape stops too), so you can clear out an area you're done with.
  Setting: Quest log > "Abandon all" on zone headers.
- The tracker and the quest log now sort closest first by default. Profiles still on the old default (level)
  switch once; the header's sort button switches back to lowest level first.

## v0.2.2

- Group: hovering a quest shows how far each group member is with it (their objective counts, or "Ready to
  turn in"), from Blizzard's party progress.
- The click-action list in row tooltips only shows while you hold Shift (a "Hold Shift for click actions" hint
  otherwise); settings: Tracker / Quest log > Click actions in row tooltips (While holding Shift, Always, Never).
- Tracker: fits its quests in every view by default, up to the screen edge (the 420px Max height is gone).
  Drag the corner grip to give it any width and height you like; the list scrolls inside. Right-click the
  header > Automatic height (or the button in settings) to go back.

## v0.2.1

- Group: quests your party or raid members are also on show "[N]" before the title (like Blizzard's log);
  hover a row in the tracker or the log to see who (setting: General > Show group members on a quest).

## v0.2.0

- New Custom view: pick the quests you want from a quest's right-click menu (or Shift-Middle-click). The
  tracker's view button cycles Zone, All and Custom (right-click it to choose), and the quest log has a Custom tab.
  `/zb custom` switches to it.
- Quest log: a map under the quest details shows where to go: unfinished objective spots, or the turn-in
  (a yellow ? on a dark circle) once complete, and you when you're on that map. Click it to open the world map.
  The map is shown fully revealed, or only as far as you've explored (settings: Quest log).
- Tracker: a sort button in the header (Zone and Custom views) switches between lowest level first and
  closest first.
- The world map's quest log shows each quest's level and XP (setting: Quest log).
- Quests whose items are found all over the world (e.g. Nogg's Ring Redo) are placed in the zone where you hand
  them in, instead of in every zone the items drop in.
- Fixed: several settings could not be changed (Replace tracker, Replace quest log, Mode, the Zone rules
  checkboxes and Faded opacity) and raised a Lua error when clicked.
- Fixed: the Zonebound button on the world map sat above the map frame, and was hidden under Leatrix Maps'
  title bar. It now sits in the title bar, left of the quest search box.

## v0.1.1

- Quest log: the window can be resized from its bottom-right corner; size and position are remembered
  (reset in Settings > Quest log). The default size is unchanged.

## v0.1.0-beta2

- Quest log: each quest in the list shows its XP (setting: Quest log > "Show XP in the quest list").
- Tracker: the All Quests view grows to fit every quest (up to the screen edge) instead of stopping at Max height
  (setting: Tracker > "Fit every quest").
- Fixed: Show on map for a dungeon quest (e.g. Gnomeregan) opened a map that doesn't exist on Forever, causing
  errors in the world map and map addons. It now opens the zone with the dungeon entrance.
- Quest log: the Share / Abandon / Track / Pin / Show on map buttons fit inside the window.

## v0.1.0-beta1

First beta, for WoW: Forever.

- Zone-aware tracker with Here, This zone, Pinned, Nearby (beta) and Dungeon sections.
- Quests are placed by their unfinished objective locations and their turn-in (from
  Questie / QuestieDB), with the quest-log header as a fallback.
- Zone memory: first visit tracks the zone's quests; untracked quests stay untracked when
  you return; quests picked up elsewhere are added; pinned quests stay tracked everywhere.
  Track mode (changes watched quests, so Questie's map follows) or Filter only.
- All Quests view: every quest collapsed to one line, closest first (distance from your
  position to the nearest unfinished objective or turn-in), re-sorted every 2 seconds
  while visible. Falls back to level order where your position isn't available
  (instances) or without Questie / QuestieDB.
- Quest log window replacing L: current zone or all quests, search, quest text, rewards,
  zones and why, Share / Abandon / Track / Pin / Show on map.
- Configurable click bindings for the tracker and the log (Middle-click abandons, after a prompt).
- The tracker grows down and left from its top-right corner, or from any corner you pick.
- Replaces Questie's tracker and the default tracker (restored exactly when turned off).
- Native, Plain and Parchment looks; minimap button and Data Broker launcher.
- Combat-safe quest item buttons.
