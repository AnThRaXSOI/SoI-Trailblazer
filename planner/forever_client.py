"""Facts from the WoW: Forever client, as MasterCrafterForever's data files carry them (read from the client 1.60.1, and
its rank trainers from Wowhead's Forever database): each recipe's skill levels (learn, yellow, grey), product and
reagents, and which trainers teach each profession rank. Facts only (game data); no code is taken.
Usage: python -I planner/forever_client.py <MasterCrafterForever/Data dir>   -> planner/forever_client.json"""
import json, re, sys, pathlib

src = pathlib.Path(sys.argv[1])
recipes, skill = {}, None
for line in (src / "Recipes.lua").read_text(encoding="utf-8").splitlines():
    m = re.match(r"\[(\d+)\]=\{$", line)
    if m: skill = int(m.group(1)); continue
    m = re.match(r"\[(\d+)\]=\{(\d+),(\d+),(\d+),(\d+),(\d+),(\d+),(\d+),(\d+),\{([\d,]*)\}", line)
    if m:
        sp, learn, yellow, grey, _est, item, count, recipe, _flags, reag = m.groups()
        r = [int(x) for x in reag.split(",") if x]
        # spell -> [skill line, learn, yellow, grey, product item, count, recipe item (0: trainer), [[reagent, n], ...]]
        recipes[sp] = [skill, int(learn), int(yellow), int(grey), int(item), int(count), int(recipe),
                       [[r[i], r[i + 1]] for i in range(0, len(r), 2)]]
ranks = {}
text = (src / "TrainerTeach.lua").read_text(encoding="utf-8")
block = text[text.index("ns.RankTrainers"):]
for sk, body in re.findall(r"\[(\d+)\]=\{(\[1\].*?)\},?\n", block):
    ranks[sk] = {r: [int(n) for n in ids.split(",") if n] for r, ids in re.findall(r"\[(\d)\]=\{([\d,]*)\}", body)}
assert len(recipes) > 1000 and len(ranks) >= 9, (len(recipes), len(ranks))
out = pathlib.Path(__file__).resolve().parent / "forever_client.json"
out.write_text(json.dumps({"build": re.search(r'BUILD_DATA = "([^"]+)"', (src / "Recipes.lua").read_text(encoding="utf-8")).group(1),
                           "recipes": recipes, "rankTrainers": ranks}, separators=(",", ":")), encoding="utf-8")
print(f"{out.name}: {len(recipes)} recipes, rank trainers for {len(ranks)} professions")
