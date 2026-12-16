"""Write SoI_Path/Data/Talents.lua: one leveling talent order per class, as trait node ids the client can check.
Input: planner/talents/<CLASS>_<Spec>.json, one per spec: spec, the guide it follows (source, url), and the talent taken at
each level from 10 (only the order: facts, no guide text). Checked against Forever's real trees in
planner/talents/trees.json (node ids, ranks, tree and row, from the client's trait tables via Polestar, GPL-3.0):
every name must exist, no talent past its ranks, and each pick's row open (5 points per row in that tree before it).
Usage: python -I planner/talents.py SoI_Path"""
import json, sys, pathlib

here = pathlib.Path(__file__).resolve().parent / "talents"
TREES = json.loads((here / "trees.json").read_text())
# Max ranks read from the live client (/soi verify -> planner/live_talents.py): they win over trees.json's older ones
LIVE = json.loads((here / "live.json").read_text()) if (here / "live.json").exists() else {}
TREE_ID = {"DRUID": 1089, "HUNTER": 1091, "MAGE": 1112, "PALADIN": 1100, "PRIEST": 1114, "ROGUE": 1111, "SHAMAN": 1082,
           "WARLOCK": 1116, "WARRIOR": 1117}

# Each class's default when you haven't picked a spec and haven't spent points that tell: the spec most leveling
# guides recommend (search across Icy Veins, Wowhead and the Forever build sites, Dec 2026).
DEFAULT = {"DRUID": "Feral Combat", "HUNTER": "Beast Mastery", "MAGE": "Fire", "PALADIN": "Retribution", "PRIEST": "Shadow",
           "ROGUE": "Combat", "SHAMAN": "Enhancement", "WARLOCK": "Affliction", "WARRIOR": "Arms"}

# The guides' newer names for talents trees.json has under an older name: the same spell id in Icy Veins' own data.
RENAMED = {"Precision": "Elemental Precision", "Accelerant": "Improved Fireball", "Starlight Wrath": "Improved Wrath",
           "Moon and Stars": "Improved Moonfire", "Coup de Grace": "Improved Eviscerate", "Efficient Strikes": "Improved Sinister Strike"}

def lua_str(s): return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'

def check(b):
    """The build's picks as (node, name, rank, max) after checking them; raises on anything that can't be taken.
    trees.json can be older than the live game (the guides are newer: Rogue and Paladin talents were added and
    re-ranked), so talents the build lists as "unverified" pass with a warning, node 0 (the addon finds them by name in
    your live tree) and max = how many the guide takes. Anything else that doesn't fit is a typo and fails."""
    cls, loose = b["class"], set(b.get("unverified") or [])
    live = LIVE.get(cls, {})
    by = {t["name"]: t for t in TREES[cls]["talents"]}
    count = {}
    for p in b["picks"]: count[p["talent"]] = count.get(p["talent"], 0) + 1
    taken, in_tree, out = {}, {}, []
    for i, p in enumerate(b["picks"]):
        assert p["level"] == 10 + i, f"{cls}: pick {i + 1} is for level {p['level']}, expected {10 + i}"
        name = p["talent"]
        t = by.get(name) or by.get(RENAMED.get(name))
        taken[name] = taken.get(name, 0) + 1
        if name in loose and (not t or count[name] > t["ranks"] or t["name"] != name):
            if taken[name] == 1: print(f"  warning: {cls} {name}: not in trees.json as the guide has it; checked in game by name")
            # a known rename keeps the old node id as the fallback when your client doesn't know the new name
            out.append((t["node"] if t else 0, name, taken[name], live.get(name) or max(count[name], t["ranks"] if t else 0)))
            continue
        assert t, f"{cls} level {p['level']}: no talent named {name!r}"
        ranks = live.get(name, t["ranks"])
        assert taken[name] <= ranks, f"{cls} level {p['level']}: {name} past its {ranks} ranks"
        need = 5 * (t["row"] - 1)
        if not loose: # rows open with 5 points per row; unknown talents in the build make the count unreliable
            assert in_tree.get(t["tree"], 0) >= need, f"{cls} level {p['level']}: {name} (row {t['row']}) needs {need} points in {t['tree']}, has {in_tree.get(t['tree'], 0)}"
        in_tree[t["tree"]] = in_tree.get(t["tree"], 0) + 1
        out.append((t["node"], name, taken[name], ranks))
    return out, in_tree

if __name__ == "__main__":
    rows = []
    for f in sorted(here.glob("*.json")):
        if f.name in ("trees.json", "live.json"): continue
        b = json.loads(f.read_text(encoding="utf-8"))
        picks, split = check(b)
        rows.append((b, picks, split))
        print(f"{b['class']}: {b['spec']}, {len(picks)} picks to level {9 + len(picks)}, "
              + "/".join(str(split.get(s, 0)) for s in TREES[b["class"]]["specs"]) + f" ({b['source']})")
    out = pathlib.Path(sys.argv[1]) / "Data" / "Talents.lua"
    by_class = {}
    for b, picks, _ in rows: by_class.setdefault(b["class"], []).append((b, picks))
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("local _, ns = ...\n-- Written by planner/talents.py from planner/talents/<CLASS>_<Spec>.json. Do not hand-edit.\n"
                 "-- Per class: the trait tree, the default spec (the one most guides level with), and a build per spec: where\n"
                 "-- the order comes from and the talent taken at each level from 10: { node id (0: find by name), name, rank, max }.\n"
                 "ns.TALENTS = {\n")
        for cls, builds in sorted(by_class.items()):
            default = DEFAULT.get(cls, builds[0][0]["spec"])
            assert any(b["spec"] == default for b, _ in builds), f"{cls}: no build for the default spec {default}"
            order = sorted(builds, key=lambda x: TREES[cls]["specs"].index(x[0]["spec"]))
            fh.write(f"  {cls} = {{ tree = {TREE_ID[cls]}, default = {lua_str(default)}, builds = {{\n")
            for b, picks in order:
                fh.write(f"    {{ spec = {lua_str(b['spec'])}, source = {lua_str(b['source'])}, url = {lua_str(b['url'])}, "
                         f"summary = {lua_str(b.get('summary') or '')}, picks = {{\n")
                fh.writelines(f"      {{ {n}, {lua_str(nm)}, {r}, {m} }},\n" for n, nm, r, m in picks)
                fh.write("    } },\n")
            fh.write("  } },\n")
        fh.write("}\n")
        # memory: only your class's builds stay (~140 KB of the others' freed); all stay while the client can't say
        fh.write('local _, class = UnitClass("player")\n'
                 "if class and ns.TALENTS[class] then for k in pairs(ns.TALENTS) do if k ~= class then ns.TALENTS[k] = nil end end end\n")
    print(f"{len(rows)} builds for {len(by_class)} classes -> {out}")
