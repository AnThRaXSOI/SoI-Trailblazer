# Changelog

Every change you'd notice in SoI - Trailblazer, newest first. Versions are MAJOR.MINOR.PATCH: a fix bumps the last
number, anything new the middle one.

## 0.14.2 (2026-12-15)

### Fixed

- Feast of Winter Veil: after accepting Treats for Great-father Winter, the guide told you to hand it in before you had
  made the Gingerbread Cookies. It now has a step for them (where to buy the recipe and spices, and the Ice Cold Milk)
  that finishes once the quest log says you have everything.

## 0.14.1 (2026-12-15)

### Fixed

- First Aid, Cooking and Fishing steps kept sending you to buy a recipe you had already learned, until you opened the
  profession window.

## 0.14.0 (2026-12-15)

### Added

- When you die, the arrow guides you back: to your corpse or the nearest Spirit Healer, whichever is faster counting
  resurrection sickness, with one line in chat saying why. Died in a dungeon, it tells you to run back in.
- Quest levels before quest names in NPC quest lists, the quest giver's greeting and the quest text ("[12] Kobold Camp
  Cleanup", + for elite quests). The game's quest log and tracker already show them.
- Your leveling talents on the game's talent window: a ring on the next pick while you have a point to spend, the level
  the build takes each talent at, and a line in its tooltip.
- Guide window options in Settings: compact (only the step you're on), hide in combat, opacity, and hide the game's
  quest tracker.
- Cooking with Fishing says where to catch each fish. Once you know the recipe, the arrow points at the water and the
  card names the place; once you have enough fish, it tells you to cook them.

### Fixed

- A profession rank you had already trained (Journeyman Cooking) still showed in the guide's list of next steps.
- The guide didn't notice a newly trained profession rank until something else changed.

## 0.13.0 (2026-12-15)

### Added

- A profession step whose recipe you haven't learned has a "Guide me to the recipe" button that points the arrow at
  the trainer or vendor who has it, by flight path or boat when it's far away.

### Changed

- "Recipe not learned yet" says how to get it: what to buy or who teaches it, with their zone and coordinates
  ("Buy Recipe: Longjaw Mud Snapper from Naal Mistrunner, Thunder Bluff (51.0, 52.5)").

## 0.12.0 (2026-12-15)

### Changed

- The search box at the top of the options window works on every page: typing shows the matching quests (by name,
  quest giver or turn-in NPC), dungeons, guides and zones. Clear it with Esc, or pick a page, to go back.

### Fixed

- A profession step's crafts and materials needed ("Raw Brilliant Smallfish 0 / 8 — need 8") didn't go down when you
  gained skill from other recipes.
- Dragging a scrollbar moved the page the opposite way.

## 0.11.0 (2026-12-14)

### Added

- A + button after the guide window's tabs opens a new guide picker: categories on the left (Leveling, Dungeons,
  Events, Reputations, Professions, Leveling talents), their guides on the right. The guide you pick opens in a new
  tab.
- Each tab has an X to close it. The tab strip now always shows, even with one guide open.

### Changed

- The guide window's title no longer opens a guide menu when clicked; use the + by the tabs.
- Scrollbars and resize corners match the addon's look (a thin violet bar instead of the game's gold one with arrow
  buttons).

### Removed

- The Version section on the Info page. The changelog is on the addon's CurseForge page.

## 0.10.0 (2026-12-14)

### Added

- Specializations: Blacksmithing (Armorsmith or Weaponsmith, then Axe, Hammer or Sword master), Engineering (Gnomish
  or Goblin) and Leatherworking (Dragonscale, Elemental or Tribal) have a choice step that lists each option's
  trainer and what it's for. Pick one on the Professions page and the guide takes you through that one's quests only;
  once you learn one in game, the guide follows it by itself.
- Fishing: every step says where to cast, and the arrow takes you there: fish schools in the Barrens, Ashenvale,
  Hillsbrad, Stranglethorn and Dustwallow, or by your capital's fishing trainer and Nat Pagle. With lure tips, where
  to buy the Expert book (Booty Bay) and the four fish Nat Pagle's Artisan quest needs.
- Profession steps show the guide's tips, such as how many of an item a later quest asks for.
- Your own waypoints: `/soi way 45.2 33.1 Name` (on the map you're on) or Ctrl+right-click the world map. The arrow
  visits them in order, then goes back to the guide; right-click the arrow to skip one, `/soi way clear` to remove all.
- Four arrow styles to pick from in Settings: Chevron, Needle, Arrow and Dart.
- The world map shows a pin for the step's place and for each of your waypoints; hover one to see what it's for. The
  minimap shows where the arrow points too, held at its edge when it's out of range.
- A path line on the world map and minimap, from you through your waypoints to the step and the next few after it.
  Dots, dashes, a solid line, or off (Settings).
- Guide tabs: every guide you follow gets a tab in the guide window, so you can switch between your route and a
  profession without losing your place. Right-click a tab to close it.
- A second arrow: Shift+click a tab and that guide gets its own arrow (your route's next step while you level
  Fishing, say).
- The guide window can fold down to its title bar (the arrow keeps going) or hide; `/soi guide` shows it again.
- Info page in the options: every slash command and mouse shortcut, explained.
- If the "SoI - Trailblazer: Professions" addon is turned off or missing, the Professions page says so (its guides
  were empty without it).

### Changed

- Completionist is now really every quest: all the quests your race can pick up along the way (about 1,400 for the
  Horde and 1,600 for the Alliance, up from about 770 and 890), grey ones included, and it keeps going after you reach
  60 until they're done. It clears a zone before moving on.
- Speed is the quick route to 60: about 770 Horde / 890 Alliance quests, skipping the ones that aren't worth the time.
  Until now both choices gave nearly the same route.
- Boat, zeppelin and tram countdowns are kept in sync: every Trailblazer user in your party, guild or the addon's
  hidden channel shares each departure they see, so the times stay fresh for everyone. Riding the same boat twice
  measures its real loop. Without a recent sighting you see how often it runs instead of a guess. You can turn
  sharing off in Settings.
- The Overview shows your level, route and zone progress and the time to your next level at a glance, plus the part
  of the route you're in (quests done, steps left, where it goes next) and a reminder when a profession is near its
  training cap. The guide window's subtitle says how many quests of this part you've done.
- The Professions page lists every profession A-Z, each folded until you click it (the one you follow starts open).

### Fixed

- A quest you still have to finish showed the yellow "ready to hand in" ? in the step list. It now shows the game's
  grey ? until the quest is done.
- A recipe learned at a trainer or from a recipe item still said "Recipe not learned yet" until you opened your
  profession window again.
- Profession guides showed the other faction's steps (a Horde blacksmith was sent to Ironforge).
- Boat and zeppelin countdowns could be minutes out (a single sighting was stretched over hours).

## 0.9.0 (2026-12-14)

### Added

- The options window's title bar shows your spec (for example "Protection") after your name, level, race and class.
  Gear upgrades from quest rewards are scored for that same spec.
- The Overview lists your primary professions (such as Blacksmithing and Mining) above First Aid, Cooking and Fishing.

### Changed

- Quest rewards are clearer: "Take the best gear upgrade", then "No upgrade? Take the most valuable item" as its
  fallback, and a new "Always take the most valuable item" that overrides both (they grey out while it's on).

### Fixed

- Walking out through a gate or pass (such as Orgrimmar's gate), the arrow turned around to "Walk to the way into
  Durotar" right after you went through it.
- Trailblazer's windows got mixed up with other addons' windows (such as Gear Advisor) when they overlapped. Now the
  one you open or click comes to the front as a whole.

## 0.8.0 (2026-12-10, first public release)

### Added

- Leveling routes 1-60 for every race (speed and completionist), cut into one guide per zone, with starter
  zones for every race of your faction.
- Guides for class quests, dungeon quests, events (with a prompt when the calendar shows one), reputations and
  every profession.
- Waypoint arrow with goal, coloured distance and arrival time; travel by flight, boat, zeppelin, tram,
  portal and hearthstone; map and minimap dots for objectives.
- Leveling talents for all 27 specs, auto accept / turn in, quest reward pick, quest item button.
- Party sync, "keep me in this zone", class training prompt, recipe checks, `/soi size`.
