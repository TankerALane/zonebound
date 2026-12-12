# Zonebound

A zone-aware quest tracker and quest log for **World of Warcraft: Forever**, by
**Decoupled Lane Studio**.

Zonebound shows the quests that matter where you are. A quest belongs to a zone when its
unfinished objectives are there (creatures, item drops, objects, event areas) or, once it's
complete, when its turn-in is there. As you travel, the tracker switches on its own. Map
pins stay with Questie or the built-in map: Zonebound is just a better log.

![Screenshots coming soon](docs/screenshot-placeholder.txt)

## What it does

- **On-screen tracker** with sections: **Here** (quests you can progress or hand in right
  now), **This zone**, **Pinned**, optional **Nearby**, and **Dungeon** (inside an instance,
  only that instance's quests). Level tag ([11+] elite, [40D] dungeon, [60R] raid), difficulty color, objectives with counts, a
  "Ready to turn in" glow with the distance to the turn-in, quest item buttons, optional XP.
  Sorted closest first by default (ready quests by their turn-in); also by level, XP, progress
  or name. The XP of this zone's ready quests shows as a green fill on the experience bar, with a
  large green + when turning them in would level you. Pinned to the top-right by default and grows down and left; it can
  grow from any corner instead.
- **All Quests view**: every quest in your log as one collapsed line each, closest first
  (or by level, with the header's sort button).
  Expand any row to see its objectives, zones and item button.
- **Custom view**: your own hand-picked list. Add or remove a quest from its right-click
  menu (or Shift-Middle-click); the tracker's view button cycles Zone, All and Custom, and
  the quest log has a Custom tab. Custom only changes what's shown, not what's tracked.
- **Zone memory**: the first time you enter a zone, its quests are tracked. Untrack one
  and it stays untracked next time you come back; quests you picked up elsewhere are added.
  Pin a quest to keep it tracked everywhere.
- **Available nearby**: the tracker's last section lists quests you can pick up whose quest
  giver is within 750 yards (Questie's "!"; 250 to 1500 in Settings), nearest first. Yellow and orange by default.
  Ctrl-click: waypoint to the giver (TomTom's arrow with TomTom, otherwise a map pin). Alt-click: ignore the quest.
- **Quest log window** (replaces L): your zone's quests or all quests, search, full text,
  objectives, rewards, and which zones the quest belongs to and why. Share, Abandon,
  Track, Pin and Show on map buttons, plus a button back to Blizzard's log. "Abandon all"
  on a zone header (All quests tab) clears that zone's quests, confirming each one.
- **World map quest log**: Blizzard's quest list beside the map shows the level and XP too.
- **Click bindings** for every mouse button and modifier, set separately for the tracker
  and the log.
- **Native, Plain and Parchment** looks, minimap button and Data Broker launcher.

## Requirements

- **WoW: Forever only** (not retail, not Classic Era).
- **Questie or QuestieDB recommended.** Zonebound reads quest locations from QuestieDB.
  Without it, quests are placed by their quest-log header zone, and the All Quests view
  sorts by level.

When Zonebound replaces the trackers it turns Questie's tracker off (and puts it back if
you turn the option off). To make Questie's map show only the quests Zonebound tracks,
turn on Questie's "Hide icons of untracked quests".

## Commands

| Command | |
|---|---|
| `/zb` or `/zonebound` | settings |
| `/zb log` | quest log window |
| `/zb tracker` | show or hide the tracker |
| `/zb all` | switch the tracker between zone quests and all quests |
| `/zb custom` | show your Custom quests in the tracker |
| `/zb reset` | reset this zone's memory |
| `/zb resetall` | reset every zone's memory |

Key bindings for the log, the tracker and the view switch are under Options > Keybindings >
AddOns > Zonebound.

## Default click bindings

| Click | Action |
|---|---|
| Left | Open in log |
| Shift-Left | Link in chat |
| Ctrl-Left | Show on map |
| Alt-Left | Pin/Unpin |
| Right | Context menu |
| Shift-Right | Untrack |
| Ctrl-Right | Share |
| Alt-Right | Hide row |
| Middle | Abandon (asks first) |
| Shift-Middle | Add to/Remove from Custom |
| Ctrl-Middle | Waypoint to the nearest objective, or the turn-in once complete |

## Minimap / Data Broker

Left-click: quest log. Right-click: settings. Shift-click: show/hide the tracker.
Shift-right-click: zone quests / all quests.

## Development

- `bash scripts/lint.sh` runs luacheck; `busted` (or `luajit tests/busted_shim.lua` where
  busted isn't installed) runs the specs.
- `powershell -ExecutionPolicy Bypass -File scripts\sync.ps1` copies the addon into the
  Forever AddOns folder (`-DryRun` first to see what changes).
- Releases are built by the BigWigs packager from version tags (`.github/workflows/release.yml`).
  Versioning: fixes and small changes bump the patch (v1.0.1), bigger changes the minor (v1.1.0).
  v1.0.0 is the first full release; the v0.x.y betas before it were uploaded as beta files, and a
  tag containing "alpha" or "beta" still uploads as one.

## License and credits

MIT, Copyright (c) 2026 Decoupled Lane Studio. Support: support@decoupledlane.com.

Quest locations come from [Questie](https://github.com/Questie/Questie) / QuestieDB when
installed; they are read at runtime and nothing of them is copied into Zonebound. The
quest log's revealed map uses Blizzard's map overlay tables (`Data/MapOverlays.lua`,
generated from the game data by `scripts/gen_map_overlays.py` via wago.tools).

Built with AI assistance (Claude); designed, reviewed and tested by Decoupled Lane Studio.
