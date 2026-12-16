# SoI - Trailblazer 0.16.0

What's new since 0.15.0. The full history is in CHANGES.md on GitHub.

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
