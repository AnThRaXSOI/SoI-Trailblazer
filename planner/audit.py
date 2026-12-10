"""Check generated routes for order problems: a continent change with no travel step (boat, zeppelin, hearth, travel)
before it, and short zone dips (2 quest steps or fewer in a zone, then the route leaves and comes back within 150 steps).
Usage: python -I planner/audit.py <questiedb_dir> <addon_dir>   (exits 1 on a travel gap; dips are reported)"""
import json, pathlib, re, sys
qdb, addon = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
UIMAP = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/areaIdToUiMapId.lua").read_text())}
CONT = {}  # uiMap -> continent (0 Eastern Kingdoms, 1 Kalimdor, else its own map)
for t in json.load(open(qdb / "data/Forever/conversion.json"))["geometry"]["transforms"]:
    if t["area_id"] in UIMAP: CONT.setdefault(UIMAP[t["area_id"]], t["map_id"])
for a, b in json.load(open(pathlib.Path(__file__).resolve().parent / "map_bounds.json")).items():
    if a.isdigit(): CONT[b["ui"]] = b["map"]
TRAVEL = ("Take the", "Get off", "Travel to", "Hearth to", "Fly to")

def audit(path):
    gaps, dips, visits = [], [], []
    prev = None
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        f = line.split(" ")
        if f[0] in ("a", "c", "t"): m, label = int(f[2]), line
        elif f[0] in ("g", "b"): m, label = int(f[1]), line
        else: continue
        c = CONT.get(m, m)
        if prev and c != prev[0] and not any(k in label for k in TRAVEL):
            gaps.append(f"line {n}: continent {prev[0]} -> {c} with no travel step ({prev[1][:40]} -> {line[:40]})")
        prev = (c, line)
        if f[0] in ("a", "c", "t"):
            if visits and visits[-1][0] == m: visits[-1][1] += 1
            else: visits.append([m, 1, n])
    for i, (m, k, n) in enumerate(visits):
        if k <= 2 and 0 < i < len(visits) - 1 and any(v[0] == m and v[2] - n < 150 for v in visits[i + 1:]):
            dips.append(n)
    return gaps, dips

bad = 0
for p in sorted((addon / "Data" / "Routes").glob("*.lua")):
    gaps, dips = audit(p)
    bad += len(gaps)
    print(f"{p.stem}: {len(gaps)} travel gaps, {len(dips)} short dips")
    for g in gaps[:3]: print("   ", g)
sys.exit(1 if bad else 0)
