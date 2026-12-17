# Changelog

Every change you'd notice in SoI - Trailblazer, newest first. Versions are MAJOR.MINOR.PATCH: a fix bumps the last
number, anything new the middle one.

## 0.17.5 (2026-12-16)

### Fixed

- Turning in a quest with a choice of rewards raised an error instead of picking the best one.

## 0.17.4 (2026-12-16)

### Fixed

- The quest item button still raised an error when it showed an item; it now shows a question mark if the game can't
  give the item's icon.
- Picking the best quest reward could raise the same kind of error.

## 0.17.3 (2026-12-16)

### Fixed

- The quest item button raised an error when it showed an item (a quest item, a recipe or your Hearthstone).

## 0.17.2 (2026-12-16)

### Fixed

- An error at login while in a group, when another addon (such as MoveAny) moved or resized the guide window before
  your progress had loaded.

## 0.17.1 (2026-12-16)

### Fixed

- The path line on the world map raised an error whenever you were on the map shown, in every style (dots, dashes
  and line).

## 0.17.0 (2026-12-16)

### Added

- Profession guides count your bank too: each material you still need shows how many are in your bank and how many
  are still to get, or how many to take out of the bank when it already holds the rest. The bank is remembered from
  your last visit and updates while it's open.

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

## 0.15.0 (2026-12-15)

### Changed

- Cheaper, surer profession routes, checked against WoW: Forever's own recipe colours:
  - Enchanting: Enchant Bracer - Lesser Stamina (trainer, Soul Dust) for 135-150 instead of a formula from the
    Auction House; Enchant Shield - Greater Stamina all the way from 270 to 300, without Wizard Oil or the Runed
    Arcanite Rod.
  - Alchemy: Lesser Mana Potion to 160, then Mana Potion, instead of Fire Oil and Elixir of Fire Power (no fishing).
  - Blacksmithing: Coarse Grinding Stones made while they still give points, Runed Copper Gauntlets to 75, Bronze
    Warhammer for 125-140 (no Silver Bar), Heavy Mithril Gauntlet for 195-210 (half the Mithril).
  - Engineering: Hi-Impact Mithril Slugs and Mithril Gyro-Shot for 200-260, ammo you can sell, instead of Mithril
    Casings, Hi-Explosive Bombs and a pile of Dense Blasting Powder.
  - Tailoring: Runecloth Belts from 210 instead of Red Mageweave Bags; the guide now goes on to 300 without the
    Shoulders or Turban pattern.
  - Leatherworking: Guardian Gloves to 185 instead of Barbaric Harness.
  - Cooking: Spotted Yellowtail to 275, then Baked Salmon to 300 (Grilled Squid's fish is winter-only); Skinning +
    Cooking ends on Baked Salmon too.
  - Mining: smelt Silver and Gold for extra points, and mine Mithril in the Badlands or The Hinterlands instead of
    Alterac Mountains.
- Herbalism steps no longer list herbs that give no points at that skill.
- Every profession rank's training step now points at its trainers, for your faction (Riverglades' trainers included).

### Fixed

- Profession guides start from your skill: a Blacksmith at 150 was still told to gather 120 Coarse Stone for grinding
  stones. Materials for crafts made in bulk (grinding stones and the like), those crafts, and the guides' notes now
  count as done once you're past the skill they're needed to, in every profession guide.
- First Aid and Cooking with Fishing asked for crafts past the skill cap before the training that raises it (Heavy
  Linen Bandage to 80, Mageweave Bandage to 240, Longjaw Mud Snapper to 100), so those steps could never finish.
- A step for a batch of crafts (60 Coarse Grinding Stones) was done after the first one.
- Training steps for Expert and Artisan showed twice; a few material buys showed twice.
- Elixir of Superior Defense was called Elixir of Greater Defense; Mithril Spurs said a trainer teaches them (the plans
  are a world drop).
- The Thorium Widget and Thorium Tube schematics' vendors were missing (Kor'gar in Riverglades included).
- The Nat Pagle note now says the quest needs level 35.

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
