# SoI - Trailblazer (Seeds of Insanity)

> [!WARNING]
> **Work in progress.** Some things may not function 100% correctly yet. Please report any issues or bugs you find
> on the [Issues page](https://github.com/AnThRaXSOI/SoI-Trailblazer/issues).

A WoW: Forever addon: calculated 1-60 leveling routes (speed / completionist) for every race, class quest chains,
dungeon quest chains with party status, guides for every profession, dungeon, event and reputation, starter zones for
every race of your faction, party sync, and "keep me in this zone".
GPL-3.0. Quest data comes from Questie/QuestieDB (GPLv3), parsed as text (no Questie code is run).

## Layout

| Path | What |
|---|---|
| `SoI_Path/` | The addon. Copy or symlink into `World of Warcraft\_forever_\Interface\AddOns\SoI_Path`. `/soi` opens the options. |
| `SoI_Path_Professions/` | Polestar's profession guides, a load-on-demand addon: SoI_Path loads it the first time you open one. Copy or symlink it beside `SoI_Path`. |
| `SoI_Path/Data/` | Generated data. Do not hand-edit; re-run the planner. |
| `planner/` | Python tools that build `SoI_Path/Data` from QuestieDB. |
| `SoI_Path/Media/icon.tga` | The Seeds of Insanity icon (AddOns list, window headers), exported from the shared logo in `..\SoI-Brand\logo.py`. |
| `tests/test_soi.py` | Offline test: loads the addon in .toc order against a stubbed WoW API (needs `pip install lupa`). |
| `tools/` | `make_arrow.py` draws `SoI_Path/Media/arrow.tga`; `make_glyphs.py` draws the UI glyphs in `Media/ui/` (gear, close, chevrons, search, check, options page icons). No dependencies. |
| `mock/` | HTML mockups of the UI (`mock.html`, `hub.html`) and Playwright screenshot scripts. |

## Rebuild the data

```powershell
git clone https://github.com/Questie/QuestieDB.git
python -I planner/loaddb.py QuestieDB forever.json                  # runs QuestieDB's export-forever.lua (needs pip install lupa)
foreach ($r in "human","orc","dwarf","nightelf","undead","tauren","gnome","troll","skyborne_a","skyborne_h") {
  foreach ($m in "speed","completionist") {
    python -I planner/plan.py forever.json QuestieDB --race $r --mode $m --out "SoI_Path/Data/Routes/${r}_${m}.lua"   # also writes Data/Travel_<faction>.lua
  }
}
python -I planner/professions.py forever.json QuestieDB SoI_Path     # First Aid / Cooking / Fishing guides (fails if any name is missing)
python -I planner/forever_client.py "<WoW>/_forever_/Interface/AddOns/MasterCrafterForever/Data"   # planner/forever_client.json: Forever recipe colours, reagents and rank trainers (facts; only when they change)
python -I planner/polestar_prof.py ../Polestar/Polestar_Guides/Guides.lua ../Polestar/Polestar/Nav/TravelData.lua QuestieDB SoI_Path forever.json   # SoI_Path_Professions/ProfessionGuides.lua + Data/ProfessionIndex.lua (every other profession, from Polestar's GPL guides; recipe sources from our data)
python -I planner/plan.py forever.json QuestieDB --race orc --guides ../Zygor/ZygorGuidesViewerForever/Guides-Forever --out SoI_Path/Data/Guides_H.lua     # events / reputations / dungeon quest guides (quest ids from Zygor's guides, facts only)
python -I planner/plan.py forever.json QuestieDB --race human --guides ../Zygor/ZygorGuidesViewerForever/Guides-Forever --out SoI_Path/Data/Guides_A.lua
python -I planner/export.py forever.json QuestieDB SoI_Path          # Quests/Dungeons/Classes: last, it adds every quest the routes and guides use
python -I planner/network.py ../Polestar/Polestar/Nav/TravelData.lua QuestieDB SoI_Path   # Data/Network.lua (travel network)
python -I planner/live_talents.py "<WoW>/_forever_/WTF/Account/<account>/SavedVariables/SoI_Path.lua"   # optional: live talent ranks from /soi verify -> planner/talents/live.json
python -I planner/talents.py SoI_Path   # Data/Talents.lua from planner/talents/<CLASS>_<Spec>.json (checked against trees.json)
python -I planner/inns.py ../Polestar/Polestar/Nav/TravelData.lua SoI_Path   # Data/Inns.lua (hearthstone legs)
python -I planner/audit.py QuestieDB SoI_Path                      # fails on a continent change without a travel step
python -I tests/test_soi.py SoI_Path                                 # must print "all SoI_Path checks passed"
```

If you add or remove a route file, update the `Data\Routes\...` lines in `SoI_Path/SoI_Path.toc`.

## Release a new version

The addon needs nothing else installed: no libraries, and all data is pre-generated in `SoI_Path/Data`.
The release zip holds only `SoI_Path/` and `SoI_Path_Professions/` (planner, tests, mock, tools, QuestieDB and docs stay out).
CurseForge lists WoW: Forever as its own game version, 1.60.1 (`## Interface: 16001`).

Versions are `MAJOR.MINOR.PATCH`: PATCH for fixes only, MINOR for anything new, MAJOR for `1.0.0` and later for
changes that reset what players have.

1. Bump `## Version` in both .toc files (they must match) and add a `## X.Y.Z (date)` section at the top of `CHANGES.md`,
   with its lines under `### Added`, `### Changed` and `### Fixed`.
2. Write CurseForge's changelog: the sections since the last version that went out on CurseForge.
   ```powershell
   python -I tools/changelog_latest.py
   ```
3. Run the tests (they check the versions and both changelogs agree), commit, and tag the commit with the version:
   ```powershell
   python -I tests/test_soi.py SoI_Path
   git tag -a v0.11.0 -m 0.11.0
   ```
4. Push the commit and the tag to GitHub. CurseForge's packager (project 1865967, Source > Automatic Packaging)
   builds the zip from `.pkgmeta`, the two addon folders only, with `CHANGELOG-LATEST.md` as the changelog. A tag without
   "alpha" or "beta" in its name becomes a Release file; with "Package all commits" on, every other push is an Alpha.
   Friends with the CurseForge app get the update by themselves.

   This needs a GitHub webhook (repository Settings > Webhooks) with the payload URL
   `https://www.curseforge.com/api/projects/1865967/package?token=<CurseForge API token>`.

To build the same zip by hand (committed files only), for example to upload it yourself:
```powershell
git archive -9 --format=zip -o SoI_Path-0.10.0.zip v0.10.0 SoI_Path SoI_Path_Professions
```

## Addon files

| File | Role |
|---|---|
| `Core.lua` | Engine: guide registry, route unpacking, race/class masks (incl. Skyborne bits 32/33), step completion, chain status, recommendations, slash commands. |
| `UI.lua` | UI kit (and the addon-wide size setting, `/soi size`): panels with sheen and shadow, text in the font your chat box uses (read at login), buttons with hover/pressed states, icon buttons, glyphs, class color and icon. |
| `GuideWindow.lua` | The resizable step window (grouped goal lines, clickable upcoming steps), the guide picker under its title, and the welcome card. |
| `Arrow.lua` | The waypoint arrow (distance, direction, label) in four styles (`tools/make_arrow.py`); your own waypoints (`/soi way`, Ctrl+right-click the map), shown before the guide's target; the second arrow for another open guide. |
| `Talents.lua` | Leveling talents: Icy Veins' order for all 27 specs (`Data/Talents.lua`). Follows the spec you chose (`/soi talents <spec>` or the guide picker), else the build your spent points match, else the class default; next pick from your live talent tree, on the guide card while a point is unspent, in chat on level-up, `/soi talents` for the list. |
| `Travel.lua` | Getting there: for a far-away step, the quickest way from where you stand (Dijkstra over known flight paths with real flight lengths, boats, zeppelins, the tram, portals, walking and your hearthstone), shown one leg at a time and worked out again each second; after you ride a boat or zeppelin, a countdown to its next departure (`SoIPathDB.departs`, per realm: 1 h on the data's loop, 6 h once two rides measure it), shared with other Trailblazer users over party, guild and a hidden channel (prefix `SoIPathT`). Network: `Data/Network.lua` (`planner/network.py`); inns: `Data/Inns.lua`. |
| `Verify.lua` | `/soi verify`: our data against the live client. It checks talent picks by name and max rank, the map ids we use and the icons, and compares flight masters each time a flight map opens. It prints a summary and saves the details, with your class's whole live talent tree, to `SoIPathDB.verify` (send `SavedVariables/SoI_Path.lua` after `/reload`).|
| `MapPins.lua` | World-map dots where the current step's objectives spawn; pins for the step's place and your waypoints, with tooltips. |
| `MinimapPins.lua` | Minimap dots for the current step's objective spots in range, and the arrow's target (held at the rim). |
| `PathLine.lua` | The path line on the world map and minimap: you, your waypoints, the target, the next steps (dots, dashes, line or off). |
| `QuestAuto.lua` | Auto accept / turn in of the guide's quests (Settings toggle, Shift to skip). |
| `Rewards.lua` | Picks a quest reward: biggest upgrade for your class, else best sale. |
| `ItemButton.lua` | Quest item button for the current step (+ `Bindings.xml` key binding). |
| `Hub.lua` | The options window: Overview, Leveling (route, starter zones, zones), Class quests, Dungeons (chains and quest guides), Events, Reputations, Professions, Party, Settings. |
| `Party.lua` | Party sync over addon messages (`SoIPath` prefix). |
| `Zone.lua` | "Keep me in this zone" prompt and the temporary finish-this-zone route. |
| `Training.lua` | Asks to train class spells when new ones are due; "Train now" detours to the nearest trainer. |
