# SoI - Trailblazer 0.15.0

What's new since 0.14.1. The full history is in CHANGES.md on GitHub.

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
