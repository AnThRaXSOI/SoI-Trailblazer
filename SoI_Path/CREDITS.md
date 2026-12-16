# Credits

SoI - Trailblazer is free software under the GNU General Public License v3 (`LICENSE.md`).
It has no dependencies and bundles no libraries. Its data was generated offline from the sources below.

## Code and data used (GPL-3.0)

- **QuestieDB** (GPLv3), https://github.com/Questie/QuestieDB
  Quests, NPCs, objects, items, spawn positions and zone data for every route and guide. Read as data;
  no Questie code is included.
- **Polestar** (GPL-3.0), https://github.com/fitzforge/polestar
  Profession guides (converted to our step format), the travel network (flight masters, flights, boats,
  zeppelins, the tram, portals, dock positions and ride times), inns, the reading of talent trees
  from the client, and the leveling stat weights per class and spec used to pick quest rewards. Also the Spirit Healer
  locations (built by Polestar from pfQuest, MIT) and the corpse-or-Spirit-Healer rule of the death helper, the way
  quest levels are added to NPC windows, and the marks on the talent window. The spell each recipe item teaches comes
  from its Codex.
- **Carbonite** (GPL-3.0), https://github.com/IrcDirk/Carbonite-Classic
  The walking crossings between zones (`ZoneConnections.lua`), as included in Polestar's travel data.

## Facts only (no code or text copied)

- **WoW: Forever client data**, as the MasterCrafterForever addon's data files carry it: each recipe's skill levels
  (when it turns yellow and grey), its reagents, and which trainers teach each profession rank (from Wowhead's Forever
  database). Used to check and build the profession routes.
- **Wowhead, Warcraft Tavern, wow-professions and other WoW: Forever profession guides**: which recipes level each
  skill range on Forever. The routes and their text are our own.

- **Zygor Guides**: which quest ids belong to each event, reputation and dungeon quest guide. Order, steps and
  text are our own.
- **Icy Veins**: the order of talent picks in its WoW: Forever leveling guides (source page per spec in the
  repository's `planner/talents/`).
- **HereBeDragons**: the minimap's size in yards at each zoom level.
