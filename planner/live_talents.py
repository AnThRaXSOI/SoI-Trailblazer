"""Save the live talent trees /soi verify recorded in game (SoIPathDB.verify.talents) to planner/talents/live.json:
{CLASS: {talent name: max ranks}}. talents.py prefers these ranks over trees.json (an older client snapshot): Forever
re-ranked some talents (Paladin Conviction 3, not 5). Classes not in the file keep what live.json had.
Usage: python -I planner/live_talents.py "<WoW>/_forever_/WTF/Account/<account>/SavedVariables/SoI_Path.lua\""""
import json, sys, pathlib
from lupa import LuaRuntime

L = LuaRuntime(unpack_returned_tuples=True)
L.execute(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
db = L.globals().SoIPathDB
out_path = pathlib.Path(__file__).resolve().parent / "talents" / "live.json"
live = json.loads(out_path.read_text()) if out_path.exists() else {}
talents = db and db.verify and db.verify.talents
for cls in (list(talents.keys()) if talents else []):
    t = talents[cls]
    if not (t.nodes and t.fromClient): continue  # only trees the client itself gave
    live[cls] = {n.name: int(n.max) for n in (t.nodes[i] for i in range(1, len(t.nodes) + 1)) if n.name and n.max}
    print(f"{cls}: {len(live[cls])} talents from the live tree {t.tree}")
out_path.write_text(json.dumps(live, indent=1, sort_keys=True) + "\n")
