"""Write the addon's data files from the merged Forever dataset.
Usage: python3 -I export.py forever.json <questiedb_dir> <addon_dir>
Writes Data/Quests.lua (names, levels, prereqs, pickup spot), Data/Dungeons.lua, Data/Classes.lua."""
import json, sys, re, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from lualit import block

D = json.load(open(sys.argv[1])); qdb_root = pathlib.Path(sys.argv[2]); out = pathlib.Path(sys.argv[3]) / "Data"
out.mkdir(parents=True, exist_ok=True)
QK, NK, OK = D["keys"]["quest"], D["keys"]["npc"], D["keys"]["object"]
Q, N, O, XP = D["quest"], D["npc"], D["object"], D["xp"]
ZONE_IDS = block((qdb_root / "src/corrections/enum/zones.lua").read_text(), r"constants\.zoneIDs = ")
ZONE_NAME = {v: k.replace("_FOREVER", "").replace("_", " ").title().replace("'S", "'s") for k, v in ZONE_IDS.items()}
UIMAP = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb_root / "support/Forever/Zones/areaIdToUiMapId.lua").read_text())}

def rows(t): return [t[k] for k in sorted(t, key=int)] if isinstance(t, dict) else []
def ids(t): return [int(v) for v in rows(t) if isinstance(v, (int, float))]
def f(q, k): return q.get(str(QK[k]))
# QuestieDB has quests below their own minimum level (Rocknot's Ale 1 vs 42, -1 = scales with player); show at least the min.
def qlevel(q): return max(f(q, "questLevel") or 0, f(q, "requiredLevel") or 0)

import guides as _guides
_guides.load_dungeons(qdb_root)  # inside area -> (dungeon, entrance): a giver inside is placed at the entrance, labelled

def pickup(q):
    """Where a quest is picked up: first giver with a known spawn -> (name, zone name, uiMap, x, y). A giver inside a
    dungeon: (name, "inside <dungeon>", the entrance's uiMap, x, y)."""
    st = f(q, "startedBy") or {}
    for db, key, eids in ((N, NK["spawns"], ids(st.get("1"))), (O, OK["spawns"], ids(st.get("2")))):
        for e in eids:
            ent = db.get(str(e)) or {}
            for zone, pts in (ent.get(str(key)) or {}).items():
                p = rows(pts)
                if str(zone).isdigit() and int(zone) in _guides.DUNGEON:
                    name, (ez, ex, ey) = _guides.DUNGEON[int(zone)]
                    return ent.get("1", "?"), "inside " + name, UIMAP.get(ez, 0), ex, ey
                if p and isinstance(p[0], dict) and str(zone).lstrip("-").isdigit():
                    z = int(zone)
                    return ent.get("1", "?"), ZONE_NAME.get(z, ""), UIMAP.get(z, 0), round(p[0]["1"], 1), round(p[0]["2"], 1)
    if ids(st.get("3")): return "item", "", 0, 0, 0  # started by an item
    return None

def ender(q):
    """Who takes a quest back: the first finisher NPC/object with a known spawn (name only; the route step has the spot)."""
    fin = f(q, "finishedBy") or {}
    for db, key, eids in ((N, NK["spawns"], ids(fin.get("1"))), (O, OK["spawns"], ids(fin.get("2")))):
        for e in eids:
            ent = db.get(str(e)) or {}
            if ent.get(str(key)) and isinstance(ent.get("1"), str): return ent["1"]
    return None

def lua(v):
    if isinstance(v, str): return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, (list, tuple)): return "{" + ",".join(lua(x) for x in v) + "}"
    return str(v)

def mask(v):  # keep numeric masks; symbolic ones go through as strings the addon resolves
    return v if isinstance(v, (int, float)) else (v or 0)

needed = set()
def chain(qid, seen):
    if qid in seen or str(qid) not in Q: return
    seen.add(qid)
    q = Q[str(qid)]
    for p in ids(f(q, "preQuestSingle")) + ids(f(q, "preQuestGroup")): chain(p, seen)

# Quests are filed under either the outdoor entrance area or the instance's own area (e.g. Uldaman 1337 / 1517).
# Season of Discovery carried quests into Forever's data in this id range. List one only once Questie users have seen
# it on the Forever client (QuestieDB traces); never-seen ones (e.g. SoD raid quests) stay out until a trace appears.
SOD_IDS = range(78000, 84001)
TRACED = {int(i) for p in (qdb_root / "src/corrections/Forever/traces").glob("*Quest*.lua")
          for i in re.findall(r"\[(\d+)\]\s*=", p.read_text(encoding="utf-8", errors="ignore"))}
def on_forever(qid): return qid not in SOD_IDS or qid in TRACED

DUNGEONS = [("Ragefire Chasm", [2437]), ("Wailing Caverns", [718]), ("The Deadmines", [1581]), ("Shadowfang Keep", [209]),
            ("Blackfathom Deeps", [719]), ("The Stockade", [717]), ("Gnomeregan", [721, 133]), ("Razorfen Kraul", [491, 1717]),
            ("Scarlet Monastery", [796]), ("Razorfen Downs", [722]), ("Uldaman", [1337, 1517]), ("Zul'Farrak", [1176, 978]),
            ("Maraudon", [2100]), ("Sunken Temple", [1417, 1477]), ("Blackrock Depths", [1584]), ("Blackrock Spire", [1583]),
            ("Dire Maul", [2557]), ("Stratholme", [2017]), ("Scholomance", [2057]),
            ("The Hall of Thanes", [16919]), ("Ruins of Lordaeron", [16611]), ("Excavation Site", [16732]),
            ("City of Dalaran", [16544, 16560]), ("The Drowned City", [16550]), ("Krol'dok Stronghold", [16842]),
            ("Alcaz Prison", [16620]), ("Blackmaw Hold", [16554]), ("Shaper's Terrace", [16985])]
dungeon_q = {name: sorted((int(k) for k, q in Q.items() if f(q, "zoneOrSort") in zones and on_forever(int(k))), key=lambda i: (qlevel(Q[str(i)]), i))
             for name, zones in DUNGEONS}

CLASS_SORT = {"WARRIOR": -81, "PALADIN": -141, "HUNTER": -261, "ROGUE": -162, "PRIEST": -262, "SHAMAN": -82, "MAGE": -161, "WARLOCK": -61, "DRUID": -263}
CLASS_BIT = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 4, "ROGUE": 8, "PRIEST": 16, "SHAMAN": 64, "MAGE": 128, "WARLOCK": 256, "DRUID": 1024}
def classes_of(q):
    """A class quest is filed under the class's sort key or restricted to exactly one class.
    Multi-class restrictions are holiday/profession/set variants (e.g. Vile Familiars = all but Warlock)."""
    c = f(q, "requiredClasses"); z = f(q, "zoneOrSort"); out_ = set()
    if isinstance(c, str): req = {n for n in CLASS_BIT if f"classIDs.{n}" in c}
    else: req = {n for n, b in CLASS_BIT.items() if int(c or 0) & b}
    if len(req) == 1: out_ |= req
    if isinstance(z, str): out_ |= {n for n in CLASS_BIT if z == f"sortKeys.{n}"}
    elif isinstance(z, int): out_ |= {n for n, s in CLASS_SORT.items() if z == s}
    return out_
class_q = {n: [] for n in CLASS_BIT}
for k, q in Q.items():
    if not on_forever(int(k)): continue
    for n in classes_of(q): class_q[n].append(int(k))
for n in class_q: class_q[n].sort(key=lambda i: (qlevel(Q[str(i)]), i))

for lst in list(dungeon_q.values()) + list(class_q.values()):
    for qid in lst: chain(qid, needed)
needed |= {int(m) for m in re.findall(r"^[act] (\d+) ", "".join(p.read_text() for p in (out / "Routes").glob("*.lua")), re.M)} if (out / "Routes").exists() else set()
# Event / reputation / dungeon guides and the profession guides' quest steps (run their scripts first, see README):
# a quest the addon doesn't know counts as not available, so a guide of them would skip every step.
for f_, pat in ((out / "Guides_H.lua", r"^[act] (\d+) "), (out / "Guides_A.lua", r"^[act] (\d+) "),
                (out.parent.parent / "SoI_Path_Professions" / "ProfessionGuides.lua", r'\{"(?:accept|complete|turnin)",(\d+)')):
    if f_.exists():
        for qid in {int(m) for m in re.findall(pat, f_.read_text(encoding="utf-8"), re.M)}:
            if str(qid) in Q: chain(qid, needed)

# Which faction can do a quest, from its race mask (numbers, or 'raceIDs.X+raceIDs.Y' strings). Mirrors plan.py race_mask.
HORDE_BITS, ALLIANCE_BITS = 2 | 16 | 32 | 128 | 2 ** 33, 1 | 4 | 8 | 64 | 2 ** 32
SYM_RACE = {"HUMAN": 1, "ORC": 2, "DWARF": 4, "NIGHT_ELF": 8, "UNDEAD": 16, "TAUREN": 32, "GNOME": 64, "TROLL": 128,
            "SKYBORNE_ALLIANCE": 2 ** 32, "SKYBORNE_HORDE": 2 ** 33, "ALL_HORDE": HORDE_BITS, "ALL_ALLIANCE": ALLIANCE_BITS, "NONE": 0}
def faction(q):
    r = f(q, "requiredRaces")
    if isinstance(r, str): r = sum((-1 if s == "-" else 1) * SYM_RACE.get(n, 0) for s, n in re.findall(r"([+-]?)\s*raceIDs\.(\w+)", r))
    r = int(r or 0)
    if not r or (r & HORDE_BITS and r & ALLIANCE_BITS): return "both"
    return "H" if r & HORDE_BITS else "A" if r & ALLIANCE_BITS else "both"

# Quests that make this one impossible once you have or did them: alternatives (exclusiveTo) and, for a breadcrumb,
# the quest it leads to. The addon counts the quest as done then, so the guide doesn't wait on it forever.
def closed_by(q):
    b = f(q, "breadcrumbForQuestId")
    return sorted(set(ids(f(q, "exclusiveTo")) + ([int(b)] if isinstance(b, (int, float)) and b > 0 else [])))

# Items a quest gives you or needs you to carry. The addon's item button offers the ones with a Use: effect.
def quest_items(q):
    s = f(q, "sourceItemId")
    return sorted({int(i) for i in ids(f(q, "requiredSourceItems")) + ([s] if isinstance(s, (int, float)) else []) if i > 0})

# Memory: empty prerequisite lists share one table (E), and each faction's own quests sit in a block that only runs
# for that faction (both run if the client can't tell yet), so a Horde character never builds Alliance-only quests.
# Quest givers are shared too: one {npc, zone, map, x, y} per place (P), however many quests it gives (4881 -> ~1850).
groups = {"both": [], "H": [], "A": []}
P, PI = [], {}
def giver(p):
    key = lua(list(p))
    if key not in PI: PI[key] = len(P) + 1; P.append(key)
    return f"P[{PI[key]}]"
for qid in sorted(needed):
    q = Q.get(str(qid))
    if not isinstance(q, dict): continue
    p = pickup(q)
    fields = [q.get("1", "?"), qlevel(q), f(q, "requiredLevel") or 0, mask(f(q, "requiredRaces")), mask(f(q, "requiredClasses")),
              ids(f(q, "preQuestSingle")), ids(f(q, "preQuestGroup")), giver(p) if p else "nil", qid >= 10000, closed_by(q), quest_items(q),
              ender(q) or "nil"]
    groups[faction(q)].append(f"[{qid}]=" + "{" + ",".join("E" if x == [] else x if x == "nil" or str(x).startswith("P[") else lua(x) for x in fields) + "},\n")
with open(out / "Quests.lua", "w", encoding="utf-8", newline="\n") as fh:
    fh.write("local _, ns = ...\n-- Generated by planner/export.py from QuestieDB (GPLv3). {name, level, minLevel, races, classes, preAny, preAll, pickup={npc, zone, map, x, y}, new, closedBy, items, turnInNpc}\n")
    fh.write("local E = {} -- shared empty prerequisite list: never modify it\n")
    fh.write("local P = { -- quest givers, shared by the quests they give: never modify one\n" + ",\n".join(P) + "\n}\n")
    fh.write("ns.Q = {\n" + "".join(groups["both"]) + "}\n")
    fh.write('local faction = UnitFactionGroup("player")\n')
    for side, other in (("H", "Alliance"), ("A", "Horde")):
        fh.write(f'if faction ~= "{other}" then for id, q in pairs({{\n' + "".join(groups[side]) + "}) do ns.Q[id] = q end end\n")
print("quests: both", len(groups["both"]), "| Horde-only", len(groups["H"]), "| Alliance-only", len(groups["A"]))
with open(out / "Dungeons.lua", "w") as fh:
    fh.write("local _, ns = ...\n-- Generated by planner/export.py. Quests per dungeon, by quest level.\nns.Dungeons = {\n")
    for name, _ in DUNGEONS:
        if dungeon_q[name]: fh.write(f"    {{ name = {lua(name)}, new = {lua(name in dict(DUNGEONS[19:]))}, quests = {lua(dungeon_q[name])} }},\n")
    fh.write("}\n")
with open(out / "Classes.lua", "w") as fh:
    fh.write("local _, ns = ...\n-- Generated by planner/export.py. Class quests by quest level.\nns.ClassQuests = {\n")
    for n, lst in class_q.items(): fh.write(f"    {n} = {lua(lst)},\n")
    fh.write("}\n")
# Class trainers: every placed "<Class> Trainer" per faction, {npc, zone, uiMap, x, y}. The addon keeps only your class
# and picks the nearest one in game.
NAMES = {c: c.title() for c in CLASS_BIT}
def trainer_place(n):
    for zone, pts in (n.get(str(NK["spawns"])) or {}).items():
        p = rows(pts)
        if p and isinstance(p[0], dict) and str(zone).isdigit() and UIMAP.get(int(zone)):
            z = int(zone); return [n.get("1"), ZONE_NAME.get(z, ""), UIMAP[z], round(p[0]["1"], 1), round(p[0]["2"], 1)]
trainers = {}
for cls, title in NAMES.items():
    side = {"H": [], "A": []}
    for k, n in sorted(N.items(), key=lambda kv: int(kv[0])):
        if n.get(str(NK["subName"])) != f"{title} Trainer": continue
        pl = trainer_place(n)
        for fac in ("H", "A"):
            if pl and fac in (n.get(str(NK["friendlyToFaction"])) or "") and pl not in side[fac]: side[fac].append(pl)
    assert max(len(side["H"]), len(side["A"])) >= 3, f"{cls}: too few trainers {side}"
    trainers[cls] = side
with open(out / "ClassTrainers.lua", "w", encoding="utf-8", newline="\n") as fh:
    fh.write("local _, ns = ...\n-- Generated by planner/export.py. Class trainers per faction {npc, zone, uiMap, x, y}; only your class is built.\n")
    fh.write('local _, class = UnitClass("player")\nlocal T = {}\n')
    for cls, side in trainers.items():
        fh.write(f'if not class or class == "{cls}" then T.{cls} = {{ H = {lua(side["H"])}, A = {lua(side["A"])} }} end\n')
    fh.write("ns.ClassTrainers = T\n")
print("class trainers", {c: (len(t["H"]), len(t["A"])) for c, t in trainers.items()})
print("quests", len(needed), "| dungeons", {k: len(v) for k, v in dungeon_q.items() if v}, "| classes", {k: len(v) for k, v in class_q.items()})
