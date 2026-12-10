"""Write SoI_Path/Data/Inns.lua (bind location name -> inn position) from Polestar's Nav/TravelData.lua (GPL-3.0;
Polestar builds it from the WoW Forever client's AreaTable and pfQuest). Used for hearthstone legs (Travel.lua).
Usage: python -I planner/inns.py <Polestar/Nav/TravelData.lua> SoI_Path"""
import re, sys, pathlib

src = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
body = src[src.index("\tinns = {"):]
body = body[:body.index("\n\t},")]
rows = []
for line in body.splitlines():
    m = re.search(r'map=(\d+),names=\{([^}]*)\}.*?,x=([\d.]+),y=([\d.]+)', line)
    if m: rows.append((int(m[1]), re.findall(r'"((?:[^"\\]|\\.)*)"', m[2]), m[3], m[4]))
assert len(rows) >= 40 and any("Booty Bay" in r[1] for r in rows), f"{len(rows)} inns parsed"
out = pathlib.Path(sys.argv[2]) / "Data" / "Inns.lua"
with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write("local _, ns = ...\n-- Written by planner/inns.py from Polestar's Nav/TravelData.lua (GPL-3.0). Do not hand-edit.\n")
    f.write("-- bind location name (as GetBindLocation reports it) -> { uiMap, x, y }\nns.INNS = {\n")
    for m, names, x, y in rows:
        for n in names: f.write(f'  ["{n}"] = {{ {m}, {x}, {y} }},\n')
    f.write("}\n")
print(f"{len(rows)} inns -> {out}")
