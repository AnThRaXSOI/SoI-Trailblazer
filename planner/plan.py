"""Calculate a 1-60 leveling route from the merged Forever dataset and write an addon guide file.
Usage: python3 -I plan.py forever.json <questiedb_dir> --race orc --mode speed --to 60 --out Guide.lua
Greedy simulation: from where you stand, repeatedly take the action with the best XP per second (whole quest
remaining: travel + work), then everything that place offers: the town's hand-ins (within TOWN), the pickups at that
NPC group (HUB), and out hunting, the objectives of quests you hold within OBJ_NEAR. Speed mode also tries the
earlier one-NPC-group batching (with and without the objectives) and keeps the fastest route; the audit line counts
objectives still done on separate trips. Speed mode grinds whenever no quest beats grinding.
Distances use Forever's real zone bounds (data/Forever/conversion.json) so they work across zones on a continent.
Class quests and dungeon quests are left out of routes: the Class and Dungeons tabs cover them."""
import json, math, re, argparse, pathlib, sys, heapq

ap = argparse.ArgumentParser()
ap.add_argument("db"); ap.add_argument("qdb")
ap.add_argument("--race", default="orc"); ap.add_argument("--mode", choices=("speed", "completionist"), default="speed")
ap.add_argument("--to", type=int, default=60); ap.add_argument("--out", default="route.lua"); ap.add_argument("--debug", action="store_true"); ap.add_argument("--guides", help="Zygor Guides-Forever folder: write the Events / Reputations / Dungeons quest guides to --out instead")
A = ap.parse_args()
D = json.load(open(A.db))
QK, NK, OK, IK = (D["keys"][k] for k in ("quest", "npc", "object", "item"))
Q, N, O, I, XP = D["quest"], D["npc"], D["object"], D["item"], D["xp"]
qdb = pathlib.Path(A.qdb)
CLASSIC_MAX_ID = 10000  # shortcut: Era quest IDs are < 10000, Forever's new ones are far above; use a real list later

RACE_BITS = {"human": 1, "orc": 2, "dwarf": 4, "nightelf": 8, "undead": 16, "tauren": 32, "gnome": 64, "troll": 128,
             "skyborne_a": 2 ** 32, "skyborne_h": 2 ** 33}
HORDE = 2 | 16 | 32 | 128 | 2 ** 33
ALLIANCE = 1 | 4 | 8 | 64 | 2 ** 32
RACE = RACE_BITS[A.race]
SYM_RACE = {"HUMAN": 1, "ORC": 2, "DWARF": 4, "NIGHT_ELF": 8, "UNDEAD": 16, "TAUREN": 32, "GNOME": 64, "TROLL": 128, "GOBLIN": 256,
            "SKYBORNE_ALLIANCE": 2 ** 32, "SKYBORNE_HORDE": 2 ** 33, "ALL_HORDE": HORDE, "ALL_ALLIANCE": ALLIANCE, "NONE": 0}

def race_mask(r):
    """Numeric mask (Forever uses bits 32/33 for Skyborne), or 'raceIDs.ORC+raceIDs.TROLL'. 0 = any race."""
    if isinstance(r, str):
        return sum((-1 if sign == "-" else 1) * SYM_RACE.get(name, 0) for sign, name in re.findall(r"([+-]?)\s*raceIDs\.(\w+)", r))
    return int(r or 0)
assert race_mask("raceIDs.UNDEAD") == 16 and race_mask("raceIDs.ALL_HORDE-raceIDs.UNDEAD") == HORDE - 16 and race_mask(8589934770) & 2 ** 33

def class_mask(c):
    if isinstance(c, str): return 0 if c.endswith("NONE") else 1  # any named class -> class quest
    return int(c or 0)

# ---- geometry ----------------------------------------------------------------
conv = json.load(open(qdb / "data/Forever/conversion.json"))["geometry"]["transforms"]
BOUNDS = {t["area_id"]: (t["map_id"], t["target_bounds"]) for t in conv if t["map_id"] in (0, 1)}
PARENT = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/subZoneToParentZone.lua").read_text())}
UIMAP = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/areaIdToUiMapId.lua").read_text())}
DUNGEON_AREAS = {int(a) for a in re.findall(r"\[\d+\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/instanceIdToAreaId.lua").read_text())}
DUNGEON_AREAS |= {2437, 718, 1581, 209, 719, 717, 721, 491, 796, 722, 1337, 1176, 2100, 1417, 1477, 1584, 1583, 2557, 2017, 2057,
                  16919, 16611, 16732, 16544, 16560, 16550, 16842, 16620, 16554, 16985}
# Forever's new maps have no published bounds; map_bounds.json holds the corners read in game with /soi mapsize.
# Maps on continent 0/1 (Riverglades, Mount Hyjal, Shen'dralas) join it, so the route walks there; the islands keep
# their own map id and are reached with CROSS.
BOUNDS.update({int(a): (b["map"], b) for a, b in json.load(open(pathlib.Path(__file__).resolve().parent / "map_bounds.json")).items() if a.isdigit()})
ISLAND = (4000.0, 2700.0)  # any new map still missing from map_bounds.json

def zone_of(z):
    z = int(z)
    while z not in BOUNDS and z in PARENT and PARENT[z] != z: z = PARENT[z]
    return z

def world(p):
    """(zone, x%, y%) -> (continent key, yards x, yards y, uiMap) (the uiMap says which crossings it walks through)."""
    z = zone_of(p[0])
    if z in BOUNDS:
        cont, b = BOUNDS[z]
        return cont, b["left"] + (b["right"] - b["left"]) * p[1] / 100, b["top"] + (b["bottom"] - b["top"]) * p[2] / 100, uimap(p[0])
    return f"z{z}", ISLAND[0] * p[1] / 100, ISLAND[1] * p[2] / 100, uimap(p[0])

RUN, MOUNT = 7.0, 7.0 * 1.6   # yards/second; 60% mount at 40
CROSS = float(__import__("os").environ.get("SOI_CROSS", 600))       # change continent / reach an island zone
ZONE_SWITCH = float(__import__("os").environ.get("SOI_SWITCH", 1000)) # planning penalty: guides should stay in a zone
CONT_SWITCH = float(__import__("os").environ.get("SOI_CONT", 5000))   # planning penalty: batch continent changes (0 -> 56 crossings)
ACCEPT_AHEAD = int(__import__("os").environ.get("SOI_AHEAD", 2))       # pickups up to 2 levels above you, like objectives (4 made pick-up-and-leave dips)
LOOKAHEAD = int(__import__("os").environ.get("SOI_LOOK", 8))            # best moves scored with their best next move (1 = off)
HUB = float(__import__("os").environ.get("SOI_HUB", 80))               # yards: one NPC group, no walk between them
TOWN = float(__import__("os").environ.get("SOI_TOWN", 200))            # yards: a town's pickups and hand-ins, done in one visit
OBJ_NEAR = float(__import__("os").environ.get("SOI_OBJ", 300))         # yards: objectives of quests you hold, done in one outing
TOWN_ACCEPT = __import__("os").environ.get("SOI_TOWN_ACCEPT", "0") == "1"  # pickups across the town too (off: one NPC group; town-wide pickups filled the log)
# ---- flight paths and hearthstone ---------------------------------------------------
# Flight masters must be learned (the route stops by when it passes within LEARN_RADIUS) and flights only go between
# learned ones. The hearthstone goes to the last inn you bound at, once per HEARTH_CD.
# shortcut: speeds and overheads are estimates, not measured; flights are straight lines * FLY_DETOUR.
FLY_SPEED, FLY_DETOUR, FLY_OVERHEAD, FLY_MIN_LVL = 32.0, 1.25, 30.0, 10
HEARTH_CD, HEARTH_CAST, LEARN_RADIUS = 3600.0, 25.0, 300.0
BIND_FAR, BIND_EVERY = 3000.0, 3600.0  # rebind only for a far-away hub, at most hourly
FAC = "H" if RACE & HORDE else "A"
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from lualit import block
ZONE_NAME = {v: k.replace("_FOREVER", "").replace("_", " ").title().replace("'S", "'s")
             for k, v in block((qdb / "src/corrections/enum/zones.lua").read_text(), r"constants\.zoneIDs = ").items()}

def friendly(flag, name):
    """Friendly NPCs with this Classic npcFlags bit (8 flight master, 128 innkeeper; QuestieDB expansions.lua),
    given as a number or as 'npcFlags.NAME', placed in the world."""
    out = []
    for k, n in N.items():
        f = n.get(str(NK["npcFlags"]))
        has = (f & flag) if isinstance(f, int) else (isinstance(f, str) and f"npcFlags.{name}" in f)
        if has and FAC in (n.get(str(NK["friendlyToFaction"])) or ""):
            sp = spawns("npc", int(k))
            if sp: out.append(dict(name=n.get("1"), at=sp[0], w=world(sp[0]), zone=ZONE_NAME.get(sp[0][0], "")))
    return out

NAV = dict(known=[], bind=None, bound_at=-1e9, hs_ready=0.0, t=0.0)  # per simulation; reset in simulate()
NEAR = {}                                            # world point -> nearest learned flight master (cleared on learn)
def dist(wa, wb): return math.hypot(wa[1] - wb[1], wa[2] - wb[2])
def speed(lvl): return MOUNT if lvl >= 40 else RUN
# Real flights (planner/network.json, from Polestar's client tables via network.py): each flight master is matched to
# its taxi node by position, and a flight is the shortest chain of direct flights through learned nodes, in yards
# flown. Without a match it falls back to a straight line * FLY_DETOUR.
NET = json.load(open(pathlib.Path(__file__).resolve().parent / "network.json"))
FLY_EDGES = {}
for a_, b_, y_ in NET["flights"]: FLY_EDGES.setdefault(a_, {})[b_] = y_
FLYD = {}                                            # (node, node) -> yards through learned nodes (cleared on learn)
def fly_yards(na, nb):
    if (na, nb) not in FLYD:
        ok = {f["node"] for f in NAV["known"] if f.get("node")}
        d, todo = {na: 0}, [(0, na)]
        while todo:
            du, u = heapq.heappop(todo)
            if du > d.get(u, 1e18): continue
            for v, y in FLY_EDGES.get(u, {}).items():
                if v in ok and du + y < d.get(v, 1e18): d[v] = du + y; heapq.heappush(todo, (du + y, v))
        FLYD[(na, nb)] = d.get(nb)
    return FLYD[(na, nb)]
# Walking between zones goes through their crossings (passes, roads, gates, tunnels) instead of straight over the
# mountains: Polestar's crossings (Carbonite's ZoneConnections, GPL-3.0) via network.json. Zones it doesn't list
# (sub-maps, islands) walk straight, and so does a walk with no way through.
WALK_ZONES = set(NET["walkZones"])
OPEN = {(a, b) for a, b, _ in NET["open"]} | {(b, a) for a, b, one in NET["open"] if not one}
def walkable(za, zb): return za == zb or za not in WALK_ZONES or zb not in WALK_ZONES or (za, zb) in OPEN
ENDS, XD = [], {}                                    # crossing ends (world points), yards between any two of them
for c in NET["crossings"]:
    ENDS += [tuple(c[0:4]), tuple(c[4:8])]
    XD[(len(ENDS) - 2, len(ENDS) - 1)] = dist(ENDS[-2], ENDS[-1])
    if not c[8]: XD[(len(ENDS) - 1, len(ENDS) - 2)] = XD[(len(ENDS) - 2, len(ENDS) - 1)]
for i, e in enumerate(ENDS):
    for j, f in enumerate(ENDS):
        if i != j and e[0] == f[0] and walkable(e[3], f[3]): XD[(i, j)] = min(XD.get((i, j), 1e18), dist(e, f))
for k in range(len(ENDS)):                           # Floyd-Warshall, ~140 ends
    for i in range(len(ENDS)):
        ik = XD.get((i, k))
        if ik is None: continue
        for j in range(len(ENDS)):
            kj = XD.get((k, j))
            if kj is not None and ik + kj < XD.get((i, j), 1e18): XD[(i, j)] = ik + kj
TO_ZONE, TO_END = {}, {}  # (continent, uiMap) -> ends you can walk into it from; point -> [(end, yards to reach it)]
def walk_yards(wa, wb):
    if wa[0] != wb[0] or walkable(wa[3], wb[3]): return dist(wa, wb)
    if wa not in TO_END:
        near = [(i, dist(wa, e)) for i, e in enumerate(ENDS) if e[0] == wa[0] and walkable(wa[3], e[3])]
        TO_END[wa] = [(j, min((y + XD[(i, j)] for i, y in near if (i, j) in XD), default=1e18)) for j in range(len(ENDS))]
    zb = (wb[0], wb[3])
    if zb not in TO_ZONE: TO_ZONE[zb] = [j for j, e in enumerate(ENDS) if e[0] == wb[0] and walkable(e[3], wb[3])]
    ends = TO_END[wa]
    best = min((ends[j][1] + dist(ENDS[j], wb) for j in TO_ZONE[zb]), default=1e18)
    return dist(wa, wb) if best >= 1e18 else best
_eh, _dm = (0, 63.0, -9466.0, 1429), (0, -480.0, -5600.0, 1426)  # Goldshire -> Kharanos: around the mountains
assert walk_yards(_eh, _dm) > 2 * dist(_eh, _dm) and walk_yards(_eh, _eh[:3] + (1431,)) == 0, walk_yards(_eh, _dm)

def nearest_known(w):
    if w not in NEAR:
        same = [f for f in NAV["known"] if f["w"][0] == w[0]]
        NEAR[w] = min(same, key=lambda f: dist(f["w"], w)) if same else None
    return NEAR[w]

# Boats and zeppelins between the Eastern Kingdoms (0) and Kalimdor (1): (factions, dock, dock, ride, seconds a->b,
# seconds b->a). Docks (area id, x, y) and times from Polestar's Nav/TravelData.lua "transports" (GPL-3.0, built from
# the client's TaxiPath tables and Forever's client); Zygor's data_transit.lua agrees within 0.3. Seconds = the ride
# plus half the boat's loop (the average wait at the dock). Same-continent boats (Menethil-Southshore, Auberdine-
# Rut'theran, Undercity-Grom'gol) aren't here: ground() only rides between continents.
CROSSINGS = [("AH", (33, 25.67, 73.08), (17, 63.8, 38.75), "boat", 424, 407),        # Booty Bay - Ratchet
             ("A", (11, 4.74, 63.76), (15, 71.73, 56.66), "boat", 384, 386),         # Menethil - Theramore
             ("A", (11, 4.49, 56.66), (148, 32.34, 44.13), "boat", 723, 516),        # Menethil - Auberdine
             ("A", (267, 50.67, 70.44), (148, 32.34, 44.13), "boat", 521, 718),      # Southshore - Auberdine
             ("A", (1519, 21.78, 56.86), (148, 30.53, 40.88), "boat", 257, 264),     # Stormwind Harbor - Auberdine
             ("AH", (440, 68.58, 22.99), (16591, 80.6, 54.61), "boat", 299, 297),    # Steamwheedle Port - Powderfuse Port
             ("H", (14, 50.82, 13.54), (85, 60.74, 58.87), "zeppelin", 437, 411),    # Orgrimmar - Undercity
             ("H", (14, 50.69, 12.89), (33, 31.43, 29.91), "zeppelin", 331, 358)]    # Orgrimmar - Grom'gol
GROUND = {}  # memo for ground(); its answer only changes with learned flight paths (cleared then) and these levels
def ground(wa, wb, lvl, cross=True):
    k = (wa, wb, lvl >= FLY_MIN_LVL, lvl >= 40, cross)
    if k not in GROUND: GROUND[k] = _ground(wa, wb, lvl, cross)
    return GROUND[k]
def _ground(wa, wb, lvl, cross):
    """Walk or fly between two world points: (legs, seconds). Between the two continents: the best boat/zeppelin
    (a "ride" leg) with walking/flying either side; to an island or unknown map: CROSS (a "cross" leg)."""
    if wa[0] != wb[0]:
        if cross and wa[0] in (0, 1) and wb[0] in (0, 1):
            best = None
            for fac, d1, d2, kind, s12, s21 in CROSSINGS:
                if FAC not in fac: continue
                for a_, b_, ride in ((d1, d2, s12), (d2, d1, s21)):
                    pa, pb = world(a_), world(b_)
                    if pa[0] != wa[0] or pb[0] != wb[0]: continue
                    l1, t1 = ground(wa, pa, lvl, False); l2, t2 = ground(pb, wb, lvl, False)
                    if not best or t1 + ride + t2 < best[1]: best = (l1 + [("ride", a_, b_, kind)] + l2, t1 + ride + t2)
            if best: return best
        return [("cross", wb)], CROSS
    walk = walk_yards(wa, wb) / speed(lvl)
    if lvl >= FLY_MIN_LVL:
        fa, fb = nearest_known(wa), nearest_known(wb)
        if fa and fb and fa is not fb:
            matched = fa.get("node") and fb.get("node")
            yards = fly_yards(fa["node"], fb["node"]) if matched else dist(fa["w"], fb["w"]) * FLY_DETOUR
            fly = 1e18 if yards is None else (walk_yards(wa, fa["w"]) + walk_yards(fb["w"], wb)) / speed(lvl) + FLY_OVERHEAD + yards / FLY_SPEED
            if fly < walk: return [("fly", fa, fb)], fly
    return [], walk

def plan_trip(a, b, lvl):
    """Fastest way from a to b: walk, fly, or hearth (then walk/fly). Returns (legs, seconds)."""
    wa, wb = world(a), world(b)
    legs, t = ground(wa, wb, lvl)
    bind = NAV["bind"]
    if bind and NAV["t"] >= NAV["hs_ready"]:
        l2, t2 = ground(bind["w"], wb, lvl)
        if HEARTH_CAST + t2 < t: return [("hearth", bind)] + l2, HEARTH_CAST + t2
    return legs, t

def travel(a, b, lvl): return plan_trip(a, b, lvl)[1]

def cost_to(a, b, lvl):  # travel plus the zone-change penalty, used only to choose
    return travel(a, b, lvl) + (ZONE_SWITCH if zone_of(a[0]) != zone_of(b[0]) else 0) + (CONT_SWITCH if world(a)[0] != world(b)[0] else 0)

def uimap(z): return UIMAP.get(int(z), UIMAP.get(zone_of(z), 0))

# ---- quests ------------------------------------------------------------------
_env = __import__("os").environ.get
KILL, LOOT_PER_ITEM = float(_env("SOI_KILL", 18)), 1.6  # seconds per quest kill (targets are clumped)
# seconds per grind kill, rest included. 30 s matches the usual Classic figure of ~2 h/level grinding at 30;
# 60 s (the old value) made grinding 3x slower than the same kills on a quest, so speed could never drop a quest.
GRIND_KILL = float(_env("SOI_GRIND", 30))
XP_TO_LEVEL = [0, 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400,
               21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100,
               71600, 76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500,
               153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800, 0]

def rows(t): return [t[k] for k in sorted(t, key=int)] if isinstance(t, dict) else []
def ids(t): return [int(v) for v in rows(t) if isinstance(v, (int, float))]

def spawns(kind, eid):
    db, key = (N, NK["spawns"]) if kind == "npc" else (O, OK["spawns"])
    e = db.get(str(eid)); out = []
    for zone, pts in ((e or {}).get(str(key)) or {}).items():
        if str(zone).lstrip("-").isdigit() and int(zone) > 0 and int(zone) not in DUNGEON_AREAS:
            out += [(int(zone), p["1"], p["2"]) for p in rows(pts)[:60] if isinstance(p, dict) and "1" in p and p["1"] >= 0 and p["2"] >= 0]
    return out

def center(pts, home=None):
    """The `home` zone when it has spawns (an objective near its quest giver: Tough Wolf Meat drops in Northshire and
    Dun Morogh), else the most common zone, then the spawn nearest the centroid (cheap stand-in for a medoid)."""
    if not pts: return None
    zones = [p[0] for p in pts]
    z = home if home in zones else max(set(zones), key=zones.count)
    pts = [p for p in pts if p[0] == z]
    cx, cy = sum(p[1] for p in pts) / len(pts), sum(p[2] for p in pts) / len(pts)
    return min(pts, key=lambda p: (p[1] - cx) ** 2 + (p[2] - cy) ** 2)

def inliers(pts):
    """Spawns of the main area: drops a lone spawn far from the rest (Improved Quality's hide also drops from one
    Lurking Feral Scar 20% south of the Rage Scar yetis, and the arrow went there). Far = more than 3x the median
    distance from the centroid and over 5% of the map; two real camps stay (each holds many of the points)."""
    if len(pts) < 5: return pts
    cx, cy = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    d = sorted(math.hypot(p[0] - cx, p[1] - cy) for p in pts)
    cut = max(5.0, 3 * d[len(d) // 2])
    return [p for p in pts if math.hypot(p[0] - cx, p[1] - cy) <= cut]
_lone = inliers([(52, 30), (53, 31), (52.5, 32), (54, 32.5), (55, 33), (53, 30.5), (55.3, 53.8)])
assert (55.3, 53.8) not in _lone and len(_lone) == 6, _lone  # the lone rare is dropped, the yetis stay

def spread(pts, k=8):
    """Up to k spawns that cover the area: start nearest the centroid, then keep adding the farthest from those picked."""
    pts = inliers(sorted({(round(p[1], 1), round(p[2], 1)) for p in pts}))
    if len(pts) <= k: return pts
    cx, cy = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    out = [min(pts, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)]
    while len(out) < k:
        out.append(max(pts, key=lambda p: min((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 for q in out)))
    return out
_sp = spread([(1, x, y) for x in range(10) for y in range(10)], 4)
assert len(set(_sp)) == 4 and _sp[0] == (4, 4) and all(0 in p or 9 in p for p in _sp[1:]), _sp  # centre, then edges

FLIGHT, INNS = friendly(8, "FLIGHT_MASTER"), friendly(128, "INNKEEPER")
for f in FLIGHT:  # its taxi node: the nearest of your faction's within 150 yards
    near_ = [(dist(f["w"], (n[0], n[1], n[2])), int(i)) for i, n in NET["nodes"].items() if n[0] == f["w"][0] and n[3] & (2 if FAC == "H" else 1)]
    f["node"] = min(near_)[1] if near_ and min(near_)[0] < 150 else None
assert sum(1 for f in FLIGHT if f["node"]) >= 0.8 * len(FLIGHT), f"only {sum(1 for f in FLIGHT if f['node'])}/{len(FLIGHT)} flight masters matched a taxi node"
assert len(FLIGHT) >= 15 and len(INNS) >= 15, f"{A.race}: {len(FLIGHT)} flight masters, {len(INNS)} inns"

def eligible(q):
    r = race_mask(q.get(str(QK["requiredRaces"])))
    if r and not (r & RACE): return False
    if class_mask(q.get(str(QK["requiredClasses"]))): return False
    for k in ("requiredSkill", "requiredMinRep", "requiredSpell", "requiredSpecialization"):
        if q.get(str(QK[k])): return False
    if q.get(str(QK["specialFlags"])) == 1: return False
    z = q.get(str(QK["zoneOrSort"]))
    if isinstance(z, int) and (z in DUNGEON_AREAS or z < 0): return False  # dungeon quests and class/profession sorts
    if z == 16606: return False  # Darkspear Islands: PvP battleground quests (marks of honor), no NPCs on the island
    return True

def count_for(text, i):
    nums = [int(n) for n in re.findall(r"\b(\d{1,2})\b", text or "")]
    return nums[i] if i < len(nums) else (nums[-1] if nums else 6)

def build(qid, q):
    st, fi = q.get(str(QK["startedBy"])) or {}, q.get(str(QK["finishedBy"])) or {}
    start = center(sum((spawns("npc", n) for n in ids(st.get("1"))), []) + sum((spawns("object", o) for o in ids(st.get("2"))), []))
    finish = center(sum((spawns("npc", n) for n in ids(fi.get("1"))), []) + sum((spawns("object", o) for o in ids(fi.get("2"))), []))
    if not start or not finish: return None
    ot = q.get(str(QK["objectivesText"]))
    text = " ".join(x for x in rows(ot) if isinstance(x, str)) if isinstance(ot, dict) else ""
    obj = q.get(str(QK["objectives"])) or {}
    pts, work, i, kills, groups = [], 0.0, 0, 0.0, []  # groups: (objective name, its spawns) for the in-game objectives
    def named(db, e): return (db.get(str(e)) or {}).get("1") or ""
    for c in rows(obj.get("1")):
        n = ids(c)[0]; sp = spawns("npc", n); pts += sp; groups.append((named(N, n), sp))
        k = count_for(text, i); kills += k; work += k * KILL; i += 1
    for o in rows(obj.get("2")):
        sp = spawns("object", ids(o)[0]); pts += sp; groups.append((named(O, ids(o)[0]), sp))
        work += count_for(text, i) * 12; i += 1
    for it in rows(obj.get("3")):
        item = I.get(str(ids(it)[0]), {}); k = count_for(text, i); i += 1
        npcs, objs = ids(item.get(str(IK["npcDrops"]))), ids(item.get(str(IK["objectDrops"])))
        sp = []
        for n in npcs[:12]: sp += spawns("npc", n)
        for o in objs[:12]: sp += spawns("object", o)
        pts += sp; groups.append((item.get("1") or "", sp))
        work += k * (KILL * LOOT_PER_ITEM if npcs else 12); kills += k * LOOT_PER_ITEM if npcs else 0
    for kc in rows(obj.get("5")):
        sp = []
        for n in ids(kc.get("1") if isinstance(kc, dict) else {}): sp += spawns("npc", n)
        pts += sp; groups.append((kc.get("3") if isinstance(kc, dict) and isinstance(kc.get("3"), str) else "", sp))
        k = count_for(text, i); kills += k; work += k * KILL; i += 1
    has_obj = bool(obj.get("1") or obj.get("2") or obj.get("3") or obj.get("5"))
    target = center(pts, start[0]) if has_obj else None
    if has_obj and not target: return None
    spots = [(name, spread([p for p in sp if p[0] == target[0]])) for name, sp in groups] if target else []
    xp = XP.get(str(qid))
    return dict(id=qid, name=q.get("1", "?"), start=start, finish=finish, target=target, work=work, kills=kills,
                xp=(xp or {}).get("2") or 0, qlvl=q.get(str(QK["questLevel"])) or 1, req=q.get(str(QK["requiredLevel"])) or 1,
                single=ids(q.get(str(QK["preQuestSingle"]))), group=ids(q.get(str(QK["preQuestGroup"]))),
                excl=ids(q.get(str(QK["exclusiveTo"]))), new=qid >= CLASSIC_MAX_ID,
                spots=[g for g in spots if g[1]])

quests = {}
for k, q in Q.items():
    if not isinstance(q, dict) or not eligible(q) or (q.get(str(QK["questLevel"])) or 99) > A.to + 3: continue
    b = build(int(k), q)
    if b and b["xp"] > 0: quests[int(k)] = b

if A.guides:  # quest-list guides for this race's faction (planner/guides.py), then stop: no route
    import guides; guides.write(globals(), A.guides, A.out); sys.exit()

# Start: the giver of this race's own first quests (any class), e.g. Gornek for Orcs, Sarvis for Undead.
# Skyborne have no race-only quests; they start on Zephras Isle.
ZEPHRAS_ISLE = 16593
def start_pos():
    best = None
    for k, q in Q.items():
        if not isinstance(q, dict): continue
        r = race_mask(q.get(str(QK["requiredRaces"])))
        lv = q.get(str(QK["questLevel"])) or 99
        z = q.get(str(QK["zoneOrSort"]))
        own = r and (r & RACE) and bin(r).count("1") <= 2
        sky = RACE >= 2 ** 32 and z == ZEPHRAS_ISLE
        if not (own or sky) or lv > 3 or lv < 0: continue
        st = q.get(str(QK["startedBy"])) or {}
        p = center(sum((spawns("npc", n) for n in ids(st.get("1"))), []))
        key = (lv, int(k))
        if p and (best is None or key < best[0]): best = (key, p)
    assert best, "no start found for " + A.race
    return best[1]

def mod_xp(xp, qlvl, lvl):
    d = lvl - qlvl
    return xp if d <= 5 else xp * {6: .8, 7: .6, 8: .4, 9: .2}.get(d, .1)
def mob_xp(lvl): return 5 * lvl + 45
def grind_rate(lvl): return mob_xp(lvl) / GRIND_KILL

# ---- simulation --------------------------------------------------------------
def simulate(pool, grind_when_worse, everything=False, batch="town"):
    UNLOCKS = {}  # quest -> the quests in this pool it is a prerequisite of
    for q2 in pool.values():
        for p in set(q2["single"]) | set(q2["group"]): UNLOCKS.setdefault(p, []).append(q2)
    """Greedy route over `pool` (qid -> quest). Returns steps, total seconds, final level, per-quest cost/xp.
    everything (completionist): every quest in the pool that opens up, grey ones and those after level 60 included,
    each scored at its full XP so a zone is cleared while you're there rather than left for a trip back."""
    S = dict(lvl=1, xp=0, t=0.0)
    log, done_obj, done, steps = set(), set(), set(), []
    cost, got = {}, {}
    pos = start_pos()
    NAV.update(known=[], bind=None, bound_at=-1e9, hs_ready=0.0, t=0.0); NEAR.clear(); FLYD.clear(); GROUND.clear()

    def place_step(kind, npc, text):
        p = npc["at"]
        steps.append(dict(kind=kind, map=uimap(p[0]), x=round(p[1], 1), y=round(p[2], 1), lvl=S["lvl"], t=S["t"], text=text))

    def arrive(p):
        """Standing at p: learn flight paths in this town, and bind here if your hearthstone points far away."""
        w = world(p)
        for f in FLIGHT:
            if f not in NAV["known"] and f["w"][0] == w[0] and dist(f["w"], w) < LEARN_RADIUS:
                S["t"] += 2 * dist(f["w"], w) / speed(S["lvl"]) + 10
                NAV["known"].append(f); NEAR.clear(); FLYD.clear(); GROUND.clear()
                place_step("goto", f, f"Get the flight path: {f['name']}, {f['zone']}")
        b = NAV["bind"]
        if b is None or (S["t"] - NAV["bound_at"] >= BIND_EVERY and (b["w"][0] != w[0] or dist(b["w"], w) > BIND_FAR)):
            inns = [i for i in INNS if i["w"][0] == w[0] and dist(i["w"], w) < LEARN_RADIUS]
            if inns:
                inn = min(inns, key=lambda i: dist(i["w"], w))
                S["t"] += 2 * dist(inn["w"], w) / speed(S["lvl"]) + 20
                NAV["bind"], NAV["bound_at"] = inn, S["t"]
                place_step("bind", inn, f"Set your hearthstone: {inn['name']}, {inn['zone']}")

    def gain(x, qid=None):
        if qid is not None: got[qid] = got.get(qid, 0) + x
        S["xp"] += x
        while S["lvl"] < A.to and S["xp"] >= XP_TO_LEVEL[S["lvl"]]: S["xp"] -= XP_TO_LEVEL[S["lvl"]]; S["lvl"] += 1

    def opens(q2, after):
        """q2 can be picked up once quest `after` is handed in (its other prerequisites done)."""
        return (q2["id"] not in done and q2["id"] not in log and q2["req"] <= S["lvl"] and q2["qlvl"] <= S["lvl"] + ACCEPT_AHEAD
                and all(p in done or p == after for p in q2["group"]) and not any(e in done or e in log for e in q2["excl"]))

    def available(q):
        return (q["id"] not in done and q["id"] not in log and q["req"] <= S["lvl"] and
                all(p in done for p in q["group"]) and (not q["single"] or any(p in done for p in q["single"])) and
                not any(e in done or e in log for e in q["excl"]))

    def actions():
        lvl = S["lvl"]
        for q in pool.values():
            if not everything and q["qlvl"] < lvl - 9 and q["id"] not in log: continue  # gray: not worth starting
            if available(q) and len(log) < 20 and q["qlvl"] <= lvl + ACCEPT_AHEAD: yield ("accept", q, q["start"])
            if q["id"] in log:
                if q["target"] and q["id"] not in done_obj and q["qlvl"] <= lvl + 2: yield ("complete", q, q["target"])
                if not q["target"] or q["id"] in done_obj: yield ("turnin", q, q["finish"])

    def value(kind, q):
        xp = q["xp"] if everything else mod_xp(q["xp"], q["qlvl"], S["lvl"])
        return xp + (q["kills"] * mob_xp(S["lvl"]) if kind != "turnin" else 0)
    def remaining(kind, q):
        tgt, lvl = q["target"] or q["finish"], S["lvl"]
        if kind == "accept": return 1 + travel(q["start"], tgt, lvl) + (q["work"] if q["target"] else 0) + travel(tgt, q["finish"], lvl)
        if kind == "complete": return q["work"] + travel(tgt, q["finish"], lvl)
        return 1.0

    guard = 0
    while (S["lvl"] < A.to or everything) and guard < 50000:
        guard += 1
        lvl, best = S["lvl"], None
        NAV["t"] = S["t"]
        cands = []
        for kind, q, at in actions():
            c = cost_to(pos, at, lvl) + remaining(kind, q) + 5
            cands.append((value(kind, q) / c, value(kind, q), c, kind, q, at))
        # One move of lookahead for the best few: a flight to a lone hand-in that leaves you flying straight back
        # (Booty Bay <-> Grom'gol in Stranglethorn) loses to finishing what's near first. A move's next moves include the
        # quests it unlocks (its follow-ups): Zephras Isle opens with one quest whose chain only opens after it, and
        # without them the lone first quest looked like a dead end, so the Skyborne route sailed off to Mulgore.
        cands.sort(key=lambda c: -c[0])
        for s1, v1, c1, kind, q, at in cands[:LOOKAHEAD]:
            later = [(k2, q2, at2) for _, _, _, k2, q2, at2 in cands if q2 is not q]
            later += [("accept", q2, q2["start"]) for q2 in UNLOCKS.get(q["id"], ()) if opens(q2, q["id"])]
            nxt = max(((value(k2, q2) + v1) / (c1 + cost_to(at, at2, lvl) + remaining(k2, q2) + 5)
                       for k2, q2, at2 in later), default=s1)
            if not best or nxt > best[0]: best = (nxt, kind, q, at)
        if best: best = (cands[0][0],) + best[1:]  # the grind check below compares one move's rate
        if not best and S["lvl"] >= A.to: break  # everything: nothing left that opens up
        if not best or (grind_when_worse and best[0] < grind_rate(lvl)):
            # Grind in short bursts, then look at quests again: one more level often unlocks better ones.
            need = XP_TO_LEVEL[lvl] - S["xp"]
            secs = min(need / grind_rate(lvl), 300.0)
            target_lvl = lvl + 1 if secs * grind_rate(lvl) >= need else lvl
            if steps and steps[-1]["kind"] == "level" and steps[-1]["lvl"] == lvl:
                steps[-1]["secs"] += secs; steps[-1]["n"] = max(steps[-1]["n"], target_lvl)
            else:
                steps.append(dict(kind="level", n=target_lvl, t=S["t"], secs=secs, lvl=lvl))
            S["t"] += secs; gain(secs * grind_rate(lvl)); continue
        _, kind, q, at = best
        legs, trip = plan_trip(pos, at, lvl)
        for leg in legs:
            if leg[0] == "ride":
                _, a_, b_, kind_ = leg
                place_step("goto", dict(at=a_), f"Take the {kind_} to {ZONE_NAME.get(b_[0], 'the other continent')}")
                place_step("goto", dict(at=b_), f"Get off at {ZONE_NAME.get(b_[0], 'the dock')}")
            elif leg[0] == "cross":
                place_step("goto", dict(at=at), f"Travel to {ZONE_NAME.get(at[0], 'the next zone')}")
            elif leg[0] == "hearth":
                place_step("goto", leg[1], f"Hearth to {leg[1]['name']} ({leg[1]['zone']})"); NAV["hs_ready"] = S["t"] + HEARTH_CD
            else:
                fa, fb = leg[1], leg[2]
                place_step("goto", fa, f"Go to the flight master: {fa['name']}, {fa['zone']}")
                place_step("goto", fb, f"Fly to {fb['name']} ({fb['zone']})")
        S["t"] += trip; pos = at
        arrive(pos)
        cost[q["id"]] = cost.get(q["id"], 0) + trip
        # The move, then everything else this place offers, nearest first, walking counted: the town's pickups and
        # hand-ins (its NPCs stand up to ~200 yards apart, and leaving one for later cost a trip back), and once you're
        # out hunting, the objectives of quests you hold close by (Gordunni Ogres and Gordunni Cobalt share the outpost).
        # batch: "town" as above; "old", the earlier rule (only what stands within HUB of where you arrived, listed once
        # on arrival); "objectives", the earlier rule plus the outing's objectives. The speed search tries all three and
        # keeps the fastest route (the greedy reacts differently per race).
        anchor, hunting, first, obj_only = world(at), False, True, False
        old = None if batch == "town" else [(k3, q3, a3) for k3, q3, a3 in actions() if (k3, q3["id"]) != (kind, q["id"])
                                            and world(a3)[0] == anchor[0] and dist(world(a3), anchor) < HUB]
        while True:
            if first: k2, q2, a2, walk = kind, q, at, 0.0; first = False
            elif old:
                (k2, q2, a2), walk = old.pop(0), 0.0
            elif old is not None and not (batch == "objectives" and hunting): break
            else:
                if old is not None: old, obj_only = None, True  # "objectives": the NPC group done, now the outing's objectives
                wp, near = world(pos), []
                for k3, q3, a3 in actions():
                    w3 = world(a3)
                    if w3[0] != wp[0]: continue
                    if k3 == "complete" and hunting and dist(w3, wp) < OBJ_NEAR: near.append((dist(w3, wp), k3, q3, a3))
                    elif obj_only: continue
                    elif k3 != "complete" and (k3 == "turnin" or TOWN_ACCEPT) and dist(w3, anchor) < TOWN:
                        near.append((dist(w3, wp), k3, q3, a3))
                    elif k3 == "accept" and dist(w3, anchor) < HUB: near.append((dist(w3, wp), k3, q3, a3))
                if not near: break
                d, k2, q2, a2 = min(near, key=lambda n: n[0])
                walk = d / speed(S["lvl"]) if d > HUB else 0.0  # within one NPC group: no walk to speak of
                pos = a2
            if k2 == "accept" and (q2["id"] in log or not available(q2)): continue
            if k2 == "complete" and (q2["id"] not in log or q2["id"] in done_obj): continue
            if k2 == "turnin" and (q2["id"] not in log or (q2["target"] and q2["id"] not in done_obj)): continue
            hunting = hunting or k2 == "complete"
            w = walk + (q2["work"] if k2 == "complete" else 1.0)
            S["t"] += w; cost[q2["id"]] = cost.get(q2["id"], 0) + w
            steps.append(dict(kind=k2, id=q2["id"], name=q2["name"], map=uimap(a2[0]), x=round(a2[1], 1), y=round(a2[2], 1),
                              new=q2["new"], lvl=S["lvl"], t=S["t"]))
            if k2 == "accept": log.add(q2["id"])
            elif k2 == "complete": done_obj.add(q2["id"]); gain(q2["kills"] * mob_xp(S["lvl"]), q2["id"])
            else:
                log.discard(q2["id"]); done.add(q2["id"])
                lvl_at = S["lvl"]; gain(mod_xp(q2["xp"], q2["qlvl"], S["lvl"]), q2["id"]); got.setdefault("lvl", {})[q2["id"]] = lvl_at
    return steps, S["t"], S["lvl"], cost, got

GRIND_WORSE = _env("SOI_GRIND_WORSE", "0") == "1"
steps, t, lvl, cost, got = simulate(quests, False, everything=A.mode == "completionist")
if A.debug and A.mode == "completionist":  # what the route leaves out, and why
    did = {s["id"] for s in steps if s["kind"] == "turnin"}
    why = {}
    for qid, q in quests.items():
        if qid in did: continue
        pre = set(q["group"]) | set(q["single"])
        r = ("needs a quest outside the pool" if pre - set(quests) else "needs a quest the route skipped" if pre - did
             else "alternative done instead" if set(q["excl"]) & did else "never picked")
        why.setdefault(r, []).append(qid)
    print(f"  pool {len(quests)}, done {len(did)}; left out: " + ", ".join(f"{k} {len(v)}" for k, v in why.items()))
    for k, v in why.items(): print(f"    {k}: " + " ".join(f"{i}:{quests[i]['name']}" for i in v[:12]))
if A.mode == "speed":
    # Drop quests whose real cost in the full route was poor XP/second, route again, keep the fastest result. Done for
    # each batching rule (town and outing, the earlier one-NPC-group rule, and that rule with the outing's objectives):
    # none wins for every race.
    best = None
    # Dropping quests reshuffles the greedy route, so results jump around; a fine sweep finds a gain for some races.
    # When none is faster, speed stays equal to completionist (doing everything is fastest) and the hub says so.
    # shortcut: a re-greedy per trial is noisy; HANDOFF gap 2 (planner tuning) is where a better search belongs.
    for batch in ("town", "old", "objectives"):
        full = (steps, t, lvl, cost, got) if batch == "town" else simulate(quests, False, batch=batch)
        if not best or (full[2] >= A.to and full[1] < best[1]): best = full
        for factor in [i / 20 for i in range(1, 31)]:
            _, _, _, c0, g0 = full
            slow = {qid for qid in quests if qid in c0 and g0.get(qid, 0) / max(c0[qid], 1) < factor * grind_rate(g0.get("lvl", {}).get(qid, 30))}
            trial = simulate({k: v for k, v in quests.items() if k in c0 and k not in slow}, GRIND_WORSE, batch=batch)
            if A.debug: print(f"  batch {batch} factor {factor}: dropped {len(slow)}, {trial[1] / 3600:.1f} h")
            if trial[2] >= A.to and trial[1] < best[1]: best = trial
    steps, t, lvl, cost, got = best

# Missed overlaps: an objective done on its own trip although the quest was already in your log while you were working
# another objective close by (the second trip back to Gordunni Outpost for the Cobalt after the ogres). The planner
# should do these together; this counts what's left, to compare changes.
def missed_overlaps(steps, radius=400):
    held, out = set(), []
    places = []  # (world point, step index) of each complete step
    for i, s in enumerate(steps):
        if s["kind"] == "accept": held.add(s["id"])
        if s["kind"] == "turnin": held.discard(s["id"])
        if s["kind"] == "complete":
            q = quests[s["id"]]; w = world(q["target"])
            for wp, j, had in places:
                if s["id"] in had and wp[0] == w[0] and dist(wp, w) < radius and any(steps[k]["kind"] != "complete" or
                        steps[k].get("id") is None for k in range(j + 1, i)):
                    out.append((steps[j]["id"], s["id"])); break
            places.append((w, i, set(held)))
    return out
MISSED = missed_overlaps(steps)

# ---- output ------------------------------------------------------------------
# the estimate is the time to A.to; completionist carries on past it (the addon's "Level 60 in ~" reads it)
t_to = next((s["t"] for s in steps if s.get("lvl", 0) >= A.to), t)
turnins = [s for s in steps if s["kind"] == "turnin"]
# zone changes between quest steps (fly/hearth/bind steps are how you change zones, not extra changes)
qsteps = [s for s in steps if s.get("id") and s.get("map")]
switches = sum(1 for a, b in zip(qsteps, qsteps[1:]) if a["map"] != b["map"])
print(f"{A.race} {A.mode}: {switches} zone changes, level {lvl} in ~{t_to / 3600:.1f} h (all done ~{t / 3600:.1f} h), {len(turnins)} quests ({sum(s['new'] for s in turnins)} new), "
      f"{sum(1 for s in steps if s['kind'] == 'level')} grind stops, {len(steps)} steps, {len(MISSED)} missed overlaps")
if A.debug: print("  missed overlaps (done first, then on its own trip): " + ", ".join(f"{a}>{b}" for a, b in MISSED[:30]))

def lua_str(s): return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'
# Compact text, one step per line, unpacked by the addon only for your race (see Core.lua RegisterRoute):
#   a|c|t <questID> <uiMap> <x> <y> <lvl> <t>[ n]   accept / complete / turnin, n = new in Forever
#   l <level> <lvl> <t> <note>                      grind to level
#   o <lvl> <t> <note>                              note
#   g|b <uiMap> <x> <y> <lvl> <t> <text>            go to (flight path, fly, hearth) / set hearthstone
#   p <x>,<y> <x>,<y> ... <name>                    after a c line: one objective's spawns on that step's map
lines = []
for s in steps:
    if s["kind"] in ("goto", "bind"):
        lines.append(f'{s["kind"][0]} {s["map"]} {s["x"]} {s["y"]} {s["lvl"]} {int(s["t"])} {s["text"]}')
    elif s["kind"] == "level":
        note = f"Grind nearby mobs (~{max(1, round(s['secs'] / 60))} min)"
        lines.append(f'l {s["n"]} {s["lvl"]} {int(s["t"])} {note}' if s["n"] > s["lvl"] else f'o {s["lvl"]} {int(s["t"])} {note}')
    else:
        lines.append(f'{s["kind"][0]} {s["id"]} {s["map"]} {s["x"]} {s["y"]} {s["lvl"]} {int(s["t"])}' + (" n" if s["new"] else ""))
        if s["kind"] == "complete":
            for name, sp in quests[s["id"]]["spots"]:
                lines.append("p " + " ".join(f"{x},{y}" for x, y in sp) + (" " + name if name else ""))
# Flight masters and boat/zeppelin docks for this faction, so the addon can say how to get to a far-away step from
# wherever you are (a picked zone or section has no fly steps of its own). Same for every race of a faction.
out_dir = pathlib.Path(A.out).resolve().parent
if out_dir.name == "Routes":
    fl = sorted({(f["name"], f["zone"], uimap(f["at"][0]), round(f["at"][1], 1), round(f["at"][2], 1)) for f in FLIGHT if uimap(f["at"][0])})
    cr = [(uimap(a[0]), a[1], a[2], uimap(b[0]), b[1], b[2], kind, ZONE_NAME.get(a[0], ""), ZONE_NAME.get(b[0], ""), s12, s21)
          for fac, a, b, kind, s12, s21 in CROSSINGS if FAC in fac]
    with open(out_dir.parent / f"Travel_{FAC}.lua", "w", encoding="utf-8", newline="\n") as f:
        f.write("local _, ns = ...\n-- Written by planner/plan.py from QuestieDB data (GPLv3). Do not hand-edit; re-run the planner.\n")
        f.write(f"ns.TRAVEL = ns.TRAVEL or {{}}\nns.TRAVEL.{FAC} = {{\n  flights = {{ -- name, zone, uiMap, x, y\n")
        f.writelines(f"    {{ {lua_str(n)}, {lua_str(z)}, {m}, {x}, {y} }},\n" for n, z, m, x, y in fl)
        f.write("  },\n  crossings = { -- uiMap, x, y, uiMap, x, y, kind, zone, zone, seconds a->b, b->a (ride + average wait)\n")
        f.writelines("    { %d, %s, %s, %d, %s, %s, %s, %s, %s, %d, %d },\n" % (c[0], c[1], c[2], c[3], c[4], c[5], lua_str(c[6]), lua_str(c[7]), lua_str(c[8]), c[9], c[10]) for c in cr)
        f.write("  },\n}\n")
with open(A.out, "w") as f:
    f.write("local _, ns = ...\n-- Calculated by planner/plan.py from QuestieDB data (GPLv3). Do not hand-edit; re-run the planner.\n")
    f.write(f'ns.RegisterRoute({{ name = {lua_str(f"Leveling 1-{A.to}")}, mode = {lua_str(A.mode)}, race = {lua_str(A.race)}, '
            f'estimate = {int(t_to)}, data = [[\n' + "\n".join(lines) + "\n]] })\n")
