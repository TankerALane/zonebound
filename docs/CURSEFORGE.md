<!-- To paste this into CurseForge, run: python -I scripts/curseforge_html.py
     It opens a page with "Copy summary" and "Copy description" buttons; CurseForge's editor keeps
     the formatting of text copied from a page (pasted Markdown shows raw ** characters).
     The CurseForge project description, kept here so it can be reviewed and updated with each release.
     Everything below the line is the page: the title heads the description, the italic line under it is the summary. -->

---

# Zonebound

*A zone-aware quest tracker and quest log for WoW: Forever that shows the quests that matter where you are.*

Zonebound watches where you are and shows the quests you can work on there. A quest belongs to a zone when its unfinished objectives are there (creatures, item drops, objects, event areas) or, once it's complete, when its turn-in is. Travel somewhere else and the tracker follows you. Map pins stay with Questie or the built-in map: Zonebound is a better tracker and log.

Works on **WoW: Forever**. **Questie** (or QuestieDB) is recommended: Zonebound reads quest locations from it.

## Why Zonebound

- **The right quests, without the busywork.** The first time you reach a zone, its quests are tracked. Untrack one and it stays untracked the next time you come back; quests you picked up elsewhere are added when you arrive.
- **It knows where quests really are.** Objectives decide the zone, not the quest log's heading, so a Deadmines quest shows in the Deadmines, not in Westfall. Quests whose items are found all over the world go to the zone where you hand them in.
- **Closest first.** The All Quests view lists every quest you have on one line each, nearest first, and re-sorts as you move.
- **Made for groups.** See how many group members are on each quest, and hover to see how far each of them is.
- **Quiet and private.** No chat reading, no internet connections, open source (MIT).

## The tracker

- **Three views**: **Zone** (this zone's quests), **All** (every quest, closest first) and **Custom** (the quests you pick from a quest's right-click menu).
- **Sections** in the Zone view: **Here** (progress or hand in right now), **This zone**, **Pinned**, **Nearby** (optional) and **Dungeon** (inside an instance, only its quests).
- **Level tags like the quest log's**: **[11+]** for elite quests, **[40D]** for dungeon quests and **[60R]** for raid quests, using Questie's corrected tags when you have Questie.
- **Level, difficulty colour, objectives with counts**, a "Ready to turn in" glow, quest item buttons that work in combat, and the XP each quest gives.
- **Closest first by default**, or sort by level, XP, progress or name; the header button switches between closest first and lowest level in one click, in every view. Ready quests sit where their turn-in is, and show how far it is ("120 yd").
- **Ready quests on your experience bar**: a green fill, like the rested fill, shows how far the bar goes if you turn in every ready quest in the zone. A large green **+** at the end means those turn-ins level you.
- **A background behind the quests** if you want one, out of combat only by default, and the tracker can **hide in combat**.
- **Fits its quests by default**, up to the screen edge. Drag its corner to give it any size, and choose which corner it grows from.
- **Quest item buttons beside the tracker**: they sit just outside its edge next to their quest, show the item's cooldown, and work in combat. Long objectives wrap under their own text, so the tracker can be as slim as 150 wide.
- **Pin** a quest to keep it tracked everywhere.
- **Available nearby**: quests you can pick up close by (Questie's "!"), nearest first with the distance. Yellow and orange by default; grey, green and red are options. Ctrl-click for a waypoint to the quest giver (a TomTom arrow if you have TomTom, otherwise a map pin); Alt-click to ignore a quest you don't want.

## The quest log

Press **L** for Zonebound's quest log (Blizzard's is one button away).
- **Current zone, All quests and Custom** tabs, with search.
- **Full quest text, objectives and rewards**, plus which zones the quest belongs to and why.
- **A map of where to go** under each quest: the zone, fully revealed, with red dots on the unfinished objectives, or the turn-in once it's complete, and you on it.
- **Share, Abandon, Track, Pin and Show on map** buttons.
- **Abandon all** on a zone's header clears out an area you're done with, asking about each quest in turn.
- **XP on every quest** in the list. The window can be resized and remembers where you put it.

The world map's own quest list also gets each quest's level and XP.

## Clicks

Every mouse button and modifier can be set to an action, separately for the tracker and the log. Hold **Shift** over a quest to see them. The defaults:

| Click | Action |
|---|---|
| Left | Open in log |
| Shift-Left | Link in chat |
| Ctrl-Left | Show on map |
| Alt-Left | Pin / unpin |
| Right | Menu |
| Shift-Right | Untrack |
| Ctrl-Right | Share |
| Alt-Right | Hide row |
| Middle | Abandon (asks first) |
| Shift-Middle | Add to / remove from Custom |
| Ctrl-Middle | Waypoint to the objective (or the turn-in) |

Set any click you don't use to **None** and it leaves the list.

## Commands

| Command | |
|---|---|
| `/zb` | settings |
| `/zb log` | quest log |
| `/zb tracker` | show or hide the tracker |
| `/zb all` | zone quests / all quests |
| `/zb custom` | your Custom quests |
| `/zb reset` | reset this zone's memory |

Key bindings for the log, the tracker and the view switch are under Options > Keybindings > AddOns > Zonebound. A minimap button and Data Broker launcher are included.

## With Questie

When Zonebound replaces the trackers it turns Questie's tracker off, and puts it back exactly as it was if you turn the option off. To make Questie's map show only the quests Zonebound tracks, turn on Questie's "Hide icons of untracked quests".

## About

Found something odd? Please report it to support@decoupledlane.com or on GitHub at https://github.com/TankerALane/zonebound.

Made by Decoupled Lane Studio. MIT license. Built with AI assistance (Claude); designed, reviewed and tested by Decoupled Lane Studio.
