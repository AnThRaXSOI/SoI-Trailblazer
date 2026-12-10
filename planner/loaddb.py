"""Build the merged Forever dataset from QuestieDB (GPLv3) with QuestieDB's own exporter.
Usage: python -I loaddb.py <questiedb_dir> <out.json>
Runs tools/export-forever.lua --include-authored (QuestieDB's bundled lua.exe on Windows, else `lua`), which applies
every correction in QuestieDB's own order and writes src/corrections/Forever/combined/*.lua, then reads those rows.
Our earlier text-parsing merge appended *_add lists wrongly, replaced spawns and ran corrections out of order."""
import re, sys, json, os, pathlib, subprocess, shutil
import lupa
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from lualit import block, Sym

root, out = pathlib.Path(sys.argv[1]).resolve(), sys.argv[2]
text = lambda p: pathlib.Path(p).read_text(encoding="utf-8", errors="ignore")
lua_exe = root / "tools/lua-binary/lua.exe"
lua_cmd = str(lua_exe) if os.name == "nt" and lua_exe.exists() else shutil.which("lua") or shutil.which("lua5.1")
assert lua_cmd, "need a Lua interpreter for tools/export-forever.lua"
subprocess.run([lua_cmd, "tools/export-forever.lua", "--include-authored"], cwd=root, check=True)

KEYS, DATA = {}, {}
L = lupa.LuaRuntime()
def norm(v):
    if lupa.lua_type(v) == "table":
        return {str(int(k) if isinstance(k, float) and k.is_integer() else k): norm(x) for k, x in v.items()}
    return int(v) if isinstance(v, float) and v.is_integer() else v
for kind, f in (("quest", "Quest"), ("npc", "Npc"), ("object", "Object"), ("item", "Item")):
    KEYS[kind] = dict(block(text(root / f"data/Forever/forever{f}DB.lua"), rf"QuestieDB\.{kind}Keys = "))
    rows = L.execute(text(root / f"src/corrections/Forever/combined/forever{f}DB.lua"))
    DATA[kind] = {str(int(k)): norm(r) for k, r in rows.items()}

xp = {}
xsrc = text(root / "support/Forever/QuestXP/xpDB-classic.lua")
xp.update(block(xsrc, r"QuestXP\.db = "))
for qid, lv, val in re.findall(r"QuestXP\.db\[(\d+)\] = \{(\d+), (\d+)\}", text(root / "support/Forever/QuestXP/xpDB-traces.lua")):
    xp[int(qid)] = {1: int(lv), 2: int(val)}

ZONE_IDS = block(text(root / "src/corrections/enum/zones.lua"), r"constants\.zoneIDs = ")
def resolve(k):  # zoneIDs.DUROTAR -> 14 (spawn tables are keyed by zone)
    if isinstance(k, Sym) and k.startswith("zoneIDs."): return ZONE_IDS.get(k[8:], k)
    return k
def jsonable(v):
    if isinstance(v, dict): return {str(resolve(k)): jsonable(x) for k, x in v.items()}
    return resolve(v)
json.dump({"keys": KEYS, "xp": jsonable(xp), **{k: jsonable(v) for k, v in DATA.items()}}, open(out, "w"))
print({k: len(v) for k, v in DATA.items()}, "xp", len(xp))
