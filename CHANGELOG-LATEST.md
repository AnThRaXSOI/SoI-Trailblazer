# SoI - Trailblazer 0.16.1

What's new since 0.15.0. The full history is in CHANGES.md on GitHub.

## 0.16.1 (2026-12-16)

### Changed

- Lighter: about 40% less memory after login (4.2 MB, was 7.3 MB) and the addon loads about three times faster. Start
  zones, event, reputation and dungeon guides stay as compact text until you open one, the data check after an update
  no longer keeps every guide in memory, quest givers are stored once, and only your class's talent builds are kept.
- Less work while you play: the way to far-away steps is worked out again only when you've moved or something changed
  (it was every second), and the arrow, path line, minimap pins and scrollbars only redraw when what they show changes.

### Fixed

- The death helper never pointed anywhere and raised an error every second while you were a ghost.
- The quest item button could do nothing when clicked or used with its key.
- The quest item button's cooldown swipe was missing or stuck.
- Two players in a party with the options window on Class quests kept messaging each other without end; raids sent
  far too many status messages.
- "X is 312 behind" in a party compared step numbers of different races' routes; it now compares levels then.
- Steps could be skipped for good at login when the quest log hadn't finished loading.
- Ctrl+right-click on the world map put the waypoint on the zoomed-out map, in the wrong place.
- A guide window resized in compact mode stopped the window's settings from loading at the next login.
- Hiding the game's quest tracker could be blocked in combat, and other window options showed it again.
- Learning a recipe from the chat message wasn't noticed when the name was a link.
- The options window stayed scrolled down when you picked another page; a quest's details overlapped their buttons.
- The talent window marks could stay empty for the session if they were read before your talents loaded.
- Boat times shared by other players are only kept for known boats, and old ones are cleared.

## 0.16.0 (2026-12-16)

### Changed

- Leveling routes waste fewer trips, for every race: objectives of quests you already have are done in the same outing
  when they're close (Gordunni Ogres and Gordunni Cobalt in Feralas), and every hand-in in a town is done before you
  leave it. Speed routes reach 60 up to 3 hours sooner (85.6 h for Undead, was 88.0 h); completionist routes finish
  everything up to 7 hours sooner and change zones less often.

### Fixed

- The arrow said "you're in the area" for a quest's hunting grounds while you were still far off in big zones (in
  Feralas, from Camp Mojache's inn for the Woodpaw gnolls). The area is now measured in yards, the same in every zone.
- A lone rare spawn far from a quest's hunting grounds pulled the arrow away from them (Improved Quality's Rage Scar
  Yeti Hides: one Lurking Feral Scar in the south of Feralas). Such strays are left out of a quest's spots.
