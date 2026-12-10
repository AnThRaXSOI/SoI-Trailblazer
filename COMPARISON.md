# SoI Path vs Polestar, Zygor and RestedXP (WoW: Forever)

Surveyed from the installed copies in `C:\Projects\WoW Addons\{Polestar,Zygor,RestedXP}` (Polestar 0.4.5,
ZygorGuidesViewerForever, RXPGuides). Read only; nothing was copied except the dock table noted at the end and Polestar's zone crossings (GPL-3.0, from Carbonite).

## Licences: what we may reuse

| Addon | Licence | Reuse in SoI Path (GPL-3.0) |
|---|---|---|
| Polestar | GPL-3.0 (nav/transit GPL-3.0-or-later) | Code and data, with attribution. Its data is built from the client's own tables and pfQuest (MIT). |
| RestedXP | CC BY-NC-SA 4.0 | Not GPL-compatible: ideas and plain facts only, no code or guide text. |
| Zygor | No licence file (commercial) | Ideas and plain facts only. |

## How each one works

| | SoI Path | Polestar | Zygor | RestedXP |
|---|---|---|---|---|
| Where the route comes from | Calculated by a planner from QuestieDB | Hand-written `.guide` files, compiled | Hand-written guides | Hand-written guides |
| Step progress | From live quest log, level and position | Same; the save file only holds check-offs | Goal checks per step | Element checks per step |
| Guide picker | Sections, zones, professions, options | Ranked by zone, then travel time, then fit | Suggested by level and race | Picks only at level 1; then each guide names the next |
| Travel to far steps | Flight or boat/zeppelin, worked out live (new) | Dijkstra over walking, flights, boats, tram, portals, hearth, teleports | A* (LibRover) over the same | Nothing automatic: written into guides |
| Learned flight paths | Flight map on open, plus the route's earlier pickups | Flight map plus new-flight-path message; "maybe known" when unseen | Flight map plus message, seeded with each race's start | New-flight-path message |
| Hearthstone | Route steps only | Used when it saves ≥120 s on a trip of ≥180 s | Bind location matched to an inn table | Guide steps; rebinds hearth while casting |
| Boat timing | Ride plus average wait (new) | Live timetables, "next boat in 1:20" | Flat 240 s | Not modelled |
| Walking paths | Straight in a zone; between zones through passes and roads (Carbonite's crossings, via Polestar) | Navmesh, ground trail, city trails | Borders and regions | Waypoint chains |
| Auto accept / turn-in | Yes (Shift skips) | Yes, current step only | Yes, plus gossip | Yes, plus gossip |
| Quest item button | Yes | Yes, plus Hearthstone, target and rare buttons | Action bar | Active items |
| Map / minimap pins | Objective dots | Pins, route lines, flight tracks | Icons, unexplored-area overlay | Pins |
| Quest reward pick | Yes, rough weights | Yes, Pawn-like weights | Yes, gear advisor | Item upgrades |
| Talents | No | Builds per class | Talent advisor | Talent guides |
| Party | Progress sync | Progress sync, group finder | Sync | Step sync |
| Professions | Every skill 1-300 and the gathering + craft pairs (Polestar's guides), ours for First Aid, Cooking, Fishing | Full set | Full set | — |
| Dungeons / class quests | Options pages, a quest guide per dungeon and attunement | Pickup guides, attunements | Dungeon guides | Dungeon steps |
| Events | One quest guide per holiday (Darkmoon Faire per location) | — | Event guides | — |
| Reputations | One guide per faction: every quest that raises it (cities: cloth turn-ins) | Reputation guides | Reputation guides | — |
| Starter zones | Every race of your faction | Every race | Every race | Every race |
| Extras | — | Rares and treasures, alts, gamepad, import strings, free mode (your quest log as a guide) | Rares, treasures, gold/AH, nearest-NPC finder | Hardcore mode, dangerous-mob tips, junk seller |

## What to add, in order

Done: 1, 2, 3 (zone-border walking paths too: Polestar's crossing table), 4 (addon and planner), 5, 6, 8.
Partly: 6, the wait line says how often the boat comes ("one about every 10 min"), not when the next one leaves;
that needs Polestar's timetable phase learning (`Nav/Transit.lua`).
Done: 7, from Icy Veins' WoW Forever leveling guides (the user's choice of source): every class and spec (27), the talent
taken at each level (only the order, no guide text), credited per class in `planner/talents/<CLASS>.json`. Polestar's
builds ship switched off (`T.SOON = true`), so they weren't used.

1. **Hearthstone legs.**
   - Add an inn table: Polestar's `TravelData.lua` `inns` (line 486, GPL). Find the inn whose name matches `GetBindLocation()`.
   - Then use Polestar's rule: hearth when the trip is at least 180 s and hearthing saves at least 120 s.
   - Today the travel line never says "Hearth to X".
2. **Learn flight paths from the new-flight-path message, and assume the start.**
   - Catch `UI_INFO_MESSAGE` when it is `ERR_NEWTAXIPATH`.
   - Treat each race's starting flight path as known (Zygor: Undercity for Undead, Orgrimmar for Orc/Troll, and so on).
   - On a continent where you've never opened a flight map, treat its flight paths as maybe known and add a hint: "Faster if you have the flight path at X" (Polestar).
3. **Make travel a small graph, not one hop.**
   - Same-continent boats (Menethil ↔ Southshore, Auberdine ↔ Rut'theran, Undercity ↔ Grom'gol), the Deeprun Tram and the Darnassus portal.
   - Forever's walking crossings: Riverglades ↔ Redridge, Badlands and Swamp of Sorrows; Desolace ↔ Shen'dralas.
   - The Zephras Isle airships for Skyborne.
   - Polestar has all of these. A Dijkstra over about 100 nodes is cheap in both the planner and the addon.
4. **Real flight times.**
   - Polestar's `flights` list (from, to, yards from the client's flight paths) replaces our straight line × 1.25.
   - This changes the planner's estimates and the "is it worth flying" check.
5. **A Hearthstone button** next to the quest item button, shown on hearth steps (Polestar's QoL buttons).
6. **Boat departure times** ("next boat in 1:20").
   - Polestar learns each boat's loop from rides you've watched.
   - Done in a simpler form: a ride dates the departure (last second at one dock, then at the other a ride later),
     and the loop length gives every later one. Polestar fits the whole track and shares sightings with the guild.
7. **Talent builds**, a simple per-class list at each level. Every competitor has one.
8. **Free mode:** order your own quest log nearest first.
   - Our zone guide already does this for one zone; extending it to "everything in my log" is small.

Not worth it for us:
- the navmesh and ground trail (Polestar ships about 200 MB of grids);
- rares, treasures and gold-making tools;
- gamepad support;
- import strings (our routes are calculated, not shared).

## Taken now: dock coordinates

The planner's boats and zeppelins now use Polestar's dock table and ride times (`Nav/TravelData.lua`, `transports`), and Zygor's `data_transit.lua` agrees to within 0.3 map-percent. This replaced my estimated docks and added two routes:

- **Steamwheedle Port (Tanaris) ↔ Powderfuse Port (Riverglades)**, for both factions.
- **Stormwind Harbor ↔ Auberdine** and **Southshore ↔ Auberdine** for the Alliance.

Each crossing costs its ride plus half its loop (the average wait), instead of a flat 120 s.
