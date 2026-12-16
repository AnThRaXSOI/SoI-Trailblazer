# SoI - Trailblazer 0.14.1

What's new since 0.13.0. The full history is in CHANGES.md on GitHub.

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
