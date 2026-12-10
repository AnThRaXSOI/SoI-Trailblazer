"""Write SoI_Path/Data/Network.lua, the travel network Travel.lua routes over: flight masters (taxi nodes), the
direct flights between them with their length, boats / zeppelins / the tram / walk-in portals with their times, and
the crossings between zones (passes, roads, gates; Polestar's set from Carbonite's ZoneConnections, GPL-3.0).
Also writes planner/network.json, the planner's copy (flights and crossings in world yards).
Source: Polestar's Nav/TravelData.lua (GPL-3.0, built from the client's TaxiNodes/TaxiPath and transport tables).
Map positions are recomputed from Polestar's world yards with Forever's real zone bounds (as plan.py's world()),
so they are in the same frame as the rest of our data (Polestar keeps the old Era frame for maps Forever redrew).
Usage: python -I planner/network.py <Polestar/Nav/TravelData.lua> <questiedb_dir> SoI_Path"""
import json, re, sys, pathlib
from lupa import LuaRuntime

src, qdb, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
L = LuaRuntime(unpack_returned_tuples=True)
T, X = L.execute("local src = ...; local got, cross; local ns = { Nav = setmetatable({ RegisterTravelData = function(t) got = t end, "
                 "RegisterCrossings = function(t) cross = t end }, { __index = function() return function() end end }) }; "
                 "assert(load(src))('Polestar', ns); return got, cross", src.read_text(encoding="utf-8"))
def lst(t): return [t[i] for i in range(1, len(t) + 1)] if t else []

conv = json.load(open(qdb / "data/Forever/conversion.json"))["geometry"]["transforms"]
BOUNDS = {t["area_id"]: (t["map_id"], t["target_bounds"]) for t in conv if t["map_id"] in (0, 1)}
here = pathlib.Path(__file__).resolve().parent
BOUNDS.update({int(a): (b["map"], b) for a, b in json.load(open(here / "map_bounds.json")).items() if a.isdigit()})
UIMAP = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/areaIdToUiMapId.lua").read_text())}
BY_UI = {}
for area, ui in UIMAP.items():
    if area in BOUNDS: BY_UI.setdefault(ui, (area, BOUNDS[area]))

def place(ui, cont, wx, wy, x, y, frame):
    """uiMap x, y (0-100) in our frame: from world yards when we know the zone's bounds, else Polestar's own x, y
    (only good when it's the live frame)."""
    if ui in BY_UI and BY_UI[ui][1][0] == cont:
        b = BY_UI[ui][1][1]
        return round((wy - b["left"]) / (b["right"] - b["left"]) * 100, 2), round((wx - b["top"]) / (b["bottom"] - b["top"]) * 100, 2)
    return (round(x, 2), round(y, 2)) if frame == "l" else None

def lua_str(s): return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'

nodes, world_of = [], {}
for n in lst(T.taxi):
    nid, cont, wx, wy, ui, x, y, fac, name = (n[i] for i in range(1, 10))
    if n[10] is not None: continue  # a class's own node (druid Moonglade): not for everyone
    p = place(ui, cont, wx, wy, x, y, n[11] or "e")
    if p: nodes.append((nid, ui, p[0], p[1], fac, name)); world_of[nid] = (cont, wy, wx)  # plan.py's order
ids = {n[0] for n in nodes}
fl = lst(T.flights)
flights = [(fl[i], fl[i + 1], fl[i + 2]) for i in range(0, len(fl), 3) if fl[i] in ids and fl[i + 1] in ids]

def end(e):
    p = place(e[5], e[2], e[3], e[4], e[6], e[7], e[8])
    return p and (e[5], p[0], p[1], e[1])
links = []  # a, b, seconds a->b (ride + half the loop: the average wait), seconds b->a or nil (one way), kind, faction, race, loop,
# then for timed transports: seconds docked at a, seconds docked at b, Polestar's id (the key departures are saved under)
for t in lst(T.transports):
    a, b = end(t.a), end(t.b)
    loop = (t.ab or 0) + (t.ba or 0) + (t.waitA or 0) + (t.waitB or 0)
    if a and b: links.append((a, b, round(t.ab + loop / 2), round(t.ba + loop / 2), t.kind, t.faction or 3, None, loop,
                                t.waitA or 0, t.waitB or 0, t.id))
for t in lst(T.portals):
    if t.item or t.npc: continue  # needs an item or an NPC to ask: not a plain way through
    a, b = end(t.a), end(t.b)
    if a and b: links.append((a, b, round(t.seconds + 5), None, "portal", t.faction or 3, t.race, None, None, None, None))
# Walks between zones (Polestar's crossings: Carbonite's ZoneConnections, GPL-3.0, plus Forever's new borders): the
# zones that walk to each other only through them, open borders (the whole border walkable), each crossing's two ends.
ZONES = dict(X.zones.items())
def zplace(e):
    """A crossing end in our frame: our zone bounds, else Polestar's frame for that zone."""
    p = place(e.map, e.c, e.wx, e.wy, None, None, "e")
    if not p and e.map in ZONES:
        z = ZONES[e.map]
        p = round((e.wy - z.left) / (z.right - z.left) * 100, 2), round((e.wx - z.top) / (z.bottom - z.top) * 100, 2)
    return p
crossings = []
for c in lst(X.crossings):
    pa, pb = zplace(c.a), zplace(c.b)
    if pa and pb: crossings.append(((c.a.map, pa[0], pa[1]), (c.b.map, pb[0], pb[1]), bool(c.oneWay), (c.a.c, c.a.wy, c.a.wx), (c.b.c, c.b.wy, c.b.wx)))
op = lst(X.open)
open_ = [(op[i], op[i + 1], op[i + 2]) for i in range(0, len(op), 3)]
assert len(crossings) >= 60 and len(crossings) == len(lst(X.crossings)), (len(crossings), len(lst(X.crossings)))
assert len(nodes) >= 60 and len(flights) >= 150 and len(links) >= 12, (len(nodes), len(flights), len(links))
assert any(l[4] == "boat" and l[1][0] == 2548 for l in links), "Powderfuse Port boat"

f = (out / "Data" / "Network.lua").open("w", encoding="utf-8", newline="\n")
f.write("local _, ns = ...\n-- Written by planner/network.py from Polestar's Nav/TravelData.lua (GPL-3.0; client TaxiNodes, TaxiPath and\n"
        "-- transport tables; zone crossings from Carbonite's Data/classic/ZoneConnections.lua, GPL-3.0, plus Polestar's\n"
        "-- Forever borders). Do not hand-edit. Map positions are in our frame (recomputed from world yards).\nns.NET = {\n")
f.write("  -- flight masters: [node id] = { uiMap, x, y, faction (1 Alliance, 2 Horde, 3 both), name }\n  nodes = {\n")
f.writelines(f"    [{i}] = {{ {ui}, {x}, {y}, {fac}, {lua_str(n)} }},\n" for i, ui, x, y, fac, n in nodes)
f.write("  },\n  -- direct flights, one way: from, to, yards (flat)\n  flights = {\n")
f.writelines(f"    {a}, {b}, {round(y)},\n" for a, b, y in flights)
f.write("  },\n  -- boats, zeppelins, tram, portals: { uiMap, x, y, name }, { uiMap, x, y, name }, seconds a->b, seconds b->a\n"
        "  -- (nil: one way), kind, faction, race (the only race that may take it), seconds for the whole loop, seconds\n"
        "  -- docked at a, at b, id (rides are ab - loop/2 and ba - loop/2; it leaves b ride + wait at b after leaving a)\n  links = {\n")
for a, b, ab, ba, kind, fac, race, loop, wa, wb, tid in links:
    e = lambda p: f"{{ {p[0]}, {p[1]}, {p[2]}, {lua_str(p[3])} }}"
    f.write(f"    {{ {e(a)}, {e(b)}, {ab}, {ba if ba is not None else 'nil'}, {lua_str(kind)}, {fac}, {lua_str(race) if race else 'nil'}, {round(loop) if loop else 'nil'}"
            + (f", {wa}, {wb}, {lua_str(tid)}" if loop else "") + " },\n")
f.write("  },\n  -- walking between zones: these zones (uiMap) walk to each other only through a crossing or an open border\n")
f.write("  walkZones = { " + ", ".join(str(ui) for ui in sorted(ZONES)) + " },\n")
f.write("  -- open borders: zone, zone, one way (1: first to second only)\n  open = { " + ", ".join(f"{a}, {b}, {o}" for a, b, o in open_) + " },\n")
f.write("  -- crossings: { uiMap, x, y }, { uiMap, x, y }, one way (a to b only)\n  crossings = {\n")
f.writelines(f"    {{ {{ {a[0]}, {a[1]}, {a[2]} }}, {{ {b[0]}, {b[1]}, {b[2]} }}{', true' if one else ''} }},\n" for a, b, one, _, _ in crossings)
f.write("  },\n}\n")
f.close()
# the planner's copy: flight masters in world yards (continent, world y, world x: plan.py's world() order), flights, and
# crossings (continent, y, x, uiMap for each end, one way)
json.dump({"nodes": {str(i): [world_of[i][0], round(world_of[i][1], 1), round(world_of[i][2], 1), fac] for i, ui, x, y, fac, n in nodes},
           "flights": [[a, b, round(y)] for a, b, y in flights], "walkZones": sorted(ZONES), "open": open_,
           "crossings": [[wa[0], round(wa[1], 1), round(wa[2], 1), a[0], wb[0], round(wb[1], 1), round(wb[2], 1), b[0], one]
                         for a, b, one, wa, wb in crossings]}, open(here / "network.json", "w"), separators=(",", ":"))
print(f"{len(nodes)} flight masters, {len(flights)} flights, {len(links)} boats/zeppelins/tram/portals, {len(crossings)} zone crossings")
