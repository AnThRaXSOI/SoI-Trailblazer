# Changes

## 0.10.0 (2026-12-14)

- Completionist is now really every quest: all the quests your race can pick up along the way (about 1,400 for the
  Horde and 1,600 for the Alliance, up from about 770 and 890), grey ones included, and it keeps going after you reach
  60 until they're done. It clears a zone before moving on.
- Speed is the quick route to 60: about 770 Horde / 890 Alliance quests, skipping the ones that aren't worth the time.
  Until now both choices gave nearly the same route.
- Specializations: Blacksmithing (Armorsmith or Weaponsmith, then Axe, Hammer or Sword master), Engineering (Gnomish
  or Goblin) and Leatherworking (Dragonscale, Elemental or Tribal) now have a choice step that lists each option's
  trainer and what it's for. Pick one on the Professions page and the guide takes you through that one's quests only;
  once you learn one in game, the guide follows it by itself.
- Profession guides no longer show the other faction's steps (a Horde blacksmith was sent to Ironforge).
- Profession steps show the guide's tips, such as how many of an item a later quest asks for.
- Fishing: every step now says where to cast, and the arrow takes you there: fish schools in the Barrens, Ashenvale,
  Hillsbrad, Stranglethorn and Dustwallow, or by your capital's fishing trainer and Nat Pagle. With lure tips, where
  to buy the Expert book (Booty Bay) and the four fish Nat Pagle's Artisan quest needs.
- If the "SoI - Trailblazer: Professions" addon is turned off or missing, the Professions page says so (its guides
  were empty without it).
- The guide window can fold down to its title bar (the arrow keeps going) or hide; `/soi guide` shows it again.
- The Professions page lists every profession A-Z, each folded until you click it (the one you follow starts open).
- Fixed: a quest you still have to finish showed the yellow "ready to hand in" ? in the step list. It now shows the
  game's grey ? until the quest is done.
- Fixed: a recipe learned at a trainer or from a recipe item still said "Recipe not learned yet" until you opened your
  profession window again.
- Boat, zeppelin and tram countdowns are back and kept in sync: every Trailblazer user in your party, guild or the
  addon's hidden channel shares each departure they see, so the times stay fresh for everyone. Riding the same boat
  twice measures its real loop. Without a recent sighting you see how often it runs instead of a guess. You can
  turn sharing off in Settings.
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
- New Info page in the options: every slash command and mouse shortcut, explained.
- The Overview shows your level, route and zone progress and the time to your next level at a glance, plus the part
  of the route you're in (quests done, steps left, where it goes next) and a reminder when a profession is near its
  training cap. The guide window's subtitle says how many quests of this part you've done.

## 0.9.0 (2026-12-14)

- Fixed: walking out through a gate or pass (such as Orgrimmar's gate), the arrow no longer turns around to "Walk to
  the way into Durotar" right after you go through it.
- The Overview lists your primary professions (such as Blacksmithing and Mining) above First Aid, Cooking and Fishing.
- The options window's title bar shows your spec (for example "Protection") after your name, level, race and class.
  Gear upgrades from quest rewards are scored for that same spec.
- Quest rewards are clearer: "Take the best gear upgrade", then "No upgrade? Take the most valuable item" as its
  fallback, and a new "Always take the most valuable item" that overrides both (they grey out while it's on).
- Trailblazer's windows no longer get mixed up with other addons' windows (such as Gear Advisor) when they overlap:
  the one you open or click comes to the front as a whole.

## 0.8.0 (2026-12-10, first public release)

- Leveling routes 1-60 for every race (speed and completionist), cut into one guide per zone, with starter
  zones for every race of your faction.
- Guides for class quests, dungeon quests, events (with a prompt when the calendar shows one), reputations and
  every profession.
- Waypoint arrow with goal, coloured distance and arrival time; travel by flight, boat, zeppelin, tram,
  portal and hearthstone; map and minimap dots for objectives.
- Leveling talents for all 27 specs, auto accept / turn in, quest reward pick, quest item button.
- Party sync, "keep me in this zone", class training prompt, recipe checks, `/soi size`.
