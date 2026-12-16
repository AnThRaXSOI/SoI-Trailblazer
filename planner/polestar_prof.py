"""Profession guides from Polestar (GPL-3.0): every craft and gathering skill 1-300, the gathering + craft pairs,
Lockpicking and Camping, converted to our profession steps and written to SoI_Path/Data/ProfessionGuides.lua.
First Aid, Cooking and Fishing keep our own guides (planner/professions.py), checked against Zygor's Forever guides.
Source: Polestar_Guides/Guides.lua (compiled from Polestar's .guide files; steps are Lua chunks, run here with lupa).
Only the facts are used (recipes, skill targets, reagents, trainers and vendors, farm spots); the step text is ours.
Positions in the old map frame (f = "e") are moved to Forever's with QuestieDB's conversion.json (4 redrawn maps).
Where an unknown recipe comes from (vendor, drop, chest, quest) is read from our QuestieDB data (forever.json).
Usage: python -I planner/polestar_prof.py <Polestar_Guides/Guides.lua> <Polestar/Nav/TravelData.lua> <questiedb_dir> <addon_dir> <forever.json>"""
import json, re, sys, pathlib
from lupa import LuaRuntime
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import prof_routes

guides_lua, travel_lua, qdb, addon, dbfile = (pathlib.Path(a) for a in sys.argv[1:6])
D = json.load(open(dbfile))
IK, NK, OK = D["keys"]["item"], D["keys"]["npc"], D["keys"]["object"]
AREA_UI = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/areaIdToUiMapId.lua").read_text())}
L = LuaRuntime(unpack_returned_tuples=True)
got = []
L.globals().Polestar = L.eval("function(reg) return setmetatable({ RegisterGuide = reg }, "
                              "{ __index = function() return function() end end }) end")(lambda g: got.append(g))
L.execute(guides_lua.read_text(encoding="utf-8"))
SKIP = {"forever/professions/first-aid", "forever/professions/cooking", "forever/professions/fishing",
        "forever/professions/fishing-cooking"}  # ours (professions.py)
guides = [g for g in got if g.category == "Professions" and str(g.id).startswith("forever/professions/") and g.id not in SKIP]

SKILL = {171: "Alchemy", 164: "Blacksmithing", 185: "Cooking", 333: "Enchanting", 202: "Engineering", 129: "First Aid",
         356: "Fishing", 182: "Herbalism", 165: "Leatherworking", 633: "Lockpicking", 186: "Mining", 393: "Skinning",
         197: "Tailoring"}
ZEPHRAS = 2521
RANK = {75: "Apprentice", 150: "Journeyman", 225: "Expert", 300: "Artisan"}
conv = json.load(open(qdb / "data/Forever/conversion.json"))["geometry"]["transforms"]
REDRAWN = {t["ui_map_id"]: t["coefficients"] for t in conv if t["changed"]}
ZONE = {}  # uiMap -> name, from Polestar's zone table and each guide's names
T = L.execute("local src = ...; local got; local ns = { Nav = setmetatable({ RegisterCrossings = function(t) got = t end }, "
              "{ __index = function() return function() end end }) }; assert(load(src))('Polestar', ns); return got",
              travel_lua.read_text(encoding="utf-8"))
for ui, z in T.zones.items(): ZONE[int(ui)] = z.name


def lst(t): return [t[i] for i in range(1, len(t) + 1)] if t else []


def place_xy(m, x, y, f):
    if f == "e" and m in REDRAWN:
        c = REDRAWN[m]
        x, y = x * c["scale_x"] + c["offset_x"], y * c["scale_y"] + c["offset_y"]
    return round(x, 2), round(y, 2)


PLACES, PLACE_ID = [], {}
def place(c):
    x, y = place_xy(c.map, c.x, c.y, c.f)
    key = (c.npcName or "", ZONE.get(c.map, ""), int(c.map), x, y)
    if key not in PLACE_ID: PLACE_ID[key] = len(PLACES) + 1; PLACES.append(key)
    return PLACE_ID[key]


def at(cands):
    out = {"H": [], "A": []}
    for c in lst(cands):
        if c is None or c.map is None: continue
        n = place(c)
        for side in ("H", "A"):
            if side in (c.faction or "AH") and n not in out[side]: out[side].append(n)
    return out if out["H"] or out["A"] else None


def text(s, names):
    """Polestar's {kind:id} references to names (from the guide's own names table)."""
    def sub(m):
        k = m.group(1) + ":" + m.group(2)
        if m.group(1) == "skill": return SKILL.get(int(m.group(2)), "")
        if m.group(1) == "zone" and int(m.group(2)) in ZONE: return ZONE[int(m.group(2))]
        return names.get(k) or ""
    return re.sub(r"\{(\w+):(\d+)\}", sub, s or "").strip()


def ids_of(t): return [int(v) for k, v in sorted((t or {}).items(), key=lambda kv: int(kv[0])) if isinstance(v, (int, float))]


def first_spawn(db, key, eid):
    """(name, uiMap, x, y) of an NPC / object's first placed spawn, or None."""
    e = db.get(str(eid)) or {}
    for zone, pts in (e.get(str(key)) or {}).items():
        if not str(zone).isdigit() or int(zone) not in AREA_UI: continue
        for p in (pts or {}).values():
            if isinstance(p, dict) and p.get("1", -1) >= 0:
                return e.get("1"), AREA_UI[int(zone)], p["1"], p["2"]
    return None


def recipe_source(item):
    """How to get a recipe item: (text, vendor places for AT or None). Vendors win; a drop from many mobs is a world
    drop (the Auction House is the sure way); a few named mobs or chests are named with their zone."""
    it = D["item"].get(str(item)) or {}
    vend = [first_spawn(D["npc"], NK["spawns"], n) for n in ids_of(it.get(str(IK["vendors"])))]
    vend = [v for v in vend if v]
    if vend:
        cands = [L.table_from({"npcName": v[0], "map": v[1], "x": v[2], "y": v[3], "faction": (D["npc"][str(n)].get(str(NK["friendlyToFaction"])) or "AH")})
                 for n, v in zip(ids_of(it.get(str(IK["vendors"]))), [first_spawn(D["npc"], NK["spawns"], n) for n in ids_of(it.get(str(IK["vendors"])))]) if v]
        return "Sold by a vendor", at(L.table_from(cands))
    drops = ids_of(it.get(str(IK["npcDrops"])))
    if len(drops) > 10: return "A world drop from many mobs: buy it on the Auction House", None
    named = [first_spawn(D["npc"], NK["spawns"], n) for n in drops]
    named = [f"{v[0]} ({ZONE.get(v[1], '')})" for v in named if v][:3]
    if named: return "Drops from " + ", ".join(named), None
    chests = [first_spawn(D["object"], OK["spawns"], o) for o in ids_of(it.get(str(IK["objectDrops"])))]
    chests = [v for v in chests if v]
    if chests: return f"Found in {chests[0][0] or 'chests'} ({ZONE.get(chests[0][1], '')}); or the Auction House", None
    q = ids_of(it.get(str(IK["questRewards"])))
    if q: return f"A quest reward: {(D['quest'].get(str(q[0])) or {}).get('1', 'a quest')}", None
    return "Look on the Auction House", None


# Facts from the Forever client (planner/forever_client.py): recipe skill levels and reagents, and each rank's trainers.
FC = json.load(open(pathlib.Path(__file__).resolve().parent / "forever_client.json"))
REC = FC["recipes"]  # spell -> [skill line, learn, yellow, grey, product, count, recipe item, [[reagent, n], ...]]
SKILL_ID = {v: k for k, v in SKILL.items()}
def iname(i): return (D["item"].get(str(i)) or {}).get("1")


def npc_at(ids):
    """AT places for NPC ids, each with its faction, from our QuestieDB data."""
    cands = []
    for n in ids:
        v = first_spawn(D["npc"], NK["spawns"], n)
        if v: cands.append(L.table_from({"npcName": v[0], "map": v[1], "x": v[2], "y": v[3],
                                         "faction": (D["npc"].get(str(n)) or {}).get(str(NK["friendlyToFaction"])) or "AH"}))
    return at(L.table_from(cands)) if cands else None


def rank_at(skill, cap):
    """The trainers who teach a profession rank (cap 75/150/225/300), from the client's trainer data."""
    ids = FC["rankTrainers"].get(str(SKILL_ID.get(skill)), {}).get({75: "1", 150: "2", 225: "3", 300: "4"}.get(cap, ""), [])
    return npc_at(ids)


def vendor_at(item):
    """Where to buy an item: its vendors (AT), or None."""
    _, a = recipe_source(item)
    return a


def side(only):
    """Polestar's only = { factions = { "Horde" } }: "H" / "A" for one faction, else None."""
    f = [str(x) for x in lst(only.factions)] if only and only.factions else []
    return {"Horde": "H", "Alliance": "A"}.get(f[0]) if len(f) == 1 else None


def convert(g):
    names = {k: v for k, v in g.names.items()} if g.names else {}
    steps = L.execute(g.stepsSrc)
    out = []
    for st in lst(steps):
        start = len(out)
        goals = lst(st.goals)
        title = text(st.title, names)
        either = [x for x in goals if x.either]
        if any(x.t == "spec" for x in either):  # the specialisation choice: each option's trainer, place and what it's for
            opts, cands = [], []
            for x in either:
                if x.t != "spec": continue
                xx, yy = place_xy(x.map, x.x, x.y, x.f)
                opts.append([x.spell, x.spellName, x.npcName, ZONE.get(int(x.map), ""), int(x.map), xx, yy, text(x.note, names), side(x.only) or "AH"])
                cands.append(L.table_from({"npcName": x.npcName, "map": x.map, "x": x.x, "y": x.y, "f": x.f, "faction": side(x.only) or "AH"}))
            out.append({"1": "spec", "text": "Choose a specialization", "opts": opts, "at": at(L.table_from(cands))})
            goals = [x for x in goals if not x.either]
        elif either and not any(x.t in ("collect", "auction") for x in either):  # a choice: one note listing the options
            opts = [text(x.text or x.spellName or x.itemName or "", names) for x in either]
            out.append({"1": "note", "text": f"{title}: " + " / ".join(o for o in opts if o) if any(opts) else title})
            goals = [x for x in goals if not x.either]
        for x in goals:
            t, sk = x.t, SKILL.get(x.skillLine or 0)
            if t == "train" and not x.rankMax:  # a class trainer's spell (a Rogue's Pick Lock), not a profession rank
                out.append({"1": "note", "text": text(x.text, names) or title or "Train at your class trainer", "at": at(x.candidates)})
            elif t == "train":
                # Polestar names the faction on the goal (one goal per side) and picks trainers in game: we list them
                s = {"1": "train", "text": f"{RANK.get(x.rankMax, '')} {x.skill}".strip(), "cap": x.rankMax, "skill": x.skill,
                     "at": at(x.candidates) or rank_at(x.skill, x.rankMax)}
                if side(x.only): s["fac"] = side(x.only)
                out.append(s)
            elif t == "craft":
                # the product's name from the client (Polestar named Elixir of Superior Defense "Greater")
                made = REC.get(str(x.spell), [0] * 5)[4]
                out.append({"1": "craft", "text": iname(made) or x.itemName or x.spellName, "recipe": x.spellName if x.spellName != x.itemName else None,
                            "to": x.untilSkill, "skill": sk, "spell": x.spell, "made": x.item,
                            "mats": [[r.item, r.count, r.itemName] for r in lst(x.reagents)], "yellow": x.yellow, "grey": x.grey})
            elif t == "learn":
                s = {"1": "learn", "text": x.spellName or x.itemName, "spell": x.spell, "makes": x.makes, "item": x.item, "skill": sk}
                a = at(x.candidates)
                if not a and x.npc and x.map:
                    a = at(L.table_from([L.table_from({"npcName": x.npcName, "map": x.map, "x": x.x, "y": x.y, "f": x.f, "faction": "AH"})]))
                how = None
                if x.item:  # learned from a recipe item: where that item comes from
                    how, vend = recipe_source(x.item)
                    a = a or vend
                    how = f"{x.itemName or 'Recipe'}: {how}"
                elif a: how = f"Taught by your {sk or ''} trainer".replace("  ", " ")
                s["at"], s["how"] = a, how
                out.append(s)
            elif t == "buy":
                out.append({"1": "buy", "item": x.item, "text": x.itemName, "count": x.count, "at": at(x.candidates) or vendor_at(x.item)})
            elif t in ("collect", "auction"):
                if t == "auction" and any(y.t == "collect" and y.item == x.item for y in goals): continue  # folded into the collect
                s = {"1": "collect", "item": x.item, "count": x.count, "text": x.itemName,
                     "ah": True if t == "auction" or any(y.t == "auction" and y.item == x.item for y in goals) else None}
                # no spot on Zephras Isle (2521): it's the Skyborne start island, far from everyone else's herbs
                if x.map and int(x.map) != ZEPHRAS: s["map"] = int(x.map); s["x"], s["y"] = place_xy(x.map, x.x, x.y, x.f)
                out.append(s)
            elif t == "use":
                out.append({"1": "use", "item": x.item, "text": x.itemName})
            elif t == "level":
                out.append({"1": "level", "2": x.level})
            elif t == "goto" and x.map:
                xx, yy = place_xy(x.map, x.x, x.y, x.f)
                out.append({"1": "goto", "map": int(x.map), "x": xx, "y": yy, "text": "Go to " + (text(x.text, names) or title)})
            elif t == "skill":
                s = {"1": "skill", "text": title, "to": x.level, "skill": x.skill or sk}
                if x.map and int(x.map) != ZEPHRAS: s["map"] = int(x.map); s["x"], s["y"] = place_xy(x.map, x.x, x.y, x.f)
                out.append(s)
            elif t in ("accept", "turnin", "complete") and x.quest:
                s = {"1": t, "2": x.quest}
                if x.map: s["map"] = int(x.map); s["x"], s["y"] = place_xy(x.map, x.x, x.y, x.f)
                out.append(s)
            elif t in ("note", "task", "spec", "cast", "buff", "equip", "way") and not x.either:
                out.append({"1": "note", "text": text(x.text, names) or title})
        # Polestar's step conditions: one faction only; a specialisation's own steps (the one you chose); done once you
        # know a spell (its specialisation learned). And its step note ("needs 6 of these for the quest") on the first.
        fac = side(st.only)
        conds = lst(st.when)
        spec = next((c for c in conds if c.k == "spec" and c.spell), None)
        unless = [c.spell for c in conds if c.k == "knows" and c.neg and c.spell]
        for s in out[start:]:
            if fac and not s.get("fac"): s["fac"] = fac
            if spec: s["spec"], s["specs"] = spec.spell, lst(spec.specs)
            if unless: s["unless"] = unless
        if st.note and len(out) > start and not out[start].get("note"): out[start]["note"] = text(st.note, names)
    # our own routes where a cheaper or surer recipe levels a range on Forever (planner/prof_routes.py)
    prof_routes.apply(str(g.id).rsplit("/", 1)[1], out, sys.modules[__name__])
    # the same step twice in a row, or a skill / material step repeated later word for word ("For 28 Linen Belts" twice): once
    seen_once, kept = set(), []
    for s in out:
        key = step_lua(s)
        if (kept and step_lua(kept[-1]) == key) or (s["1"] in ("skill", "buy", "collect") and key in seen_once): continue
        if s["1"] in ("skill", "buy", "collect"): seen_once.add(key)
        kept.append(s)
    out[:] = kept
    # a specialisation choice is for the skill of the steps around it (pair guides: Blacksmithing in Mining + Blacksmithing)
    for i, s in enumerate(out):
        if s["1"] == "spec" and not s.get("skill"):
            s["skill"] = next((p["skill"] for p in reversed(out[:i]) if p.get("skill")), None)
    # each craft says how its recipe is learned (the learn step for it, if any)
    for i, c in enumerate(out):
        if c["1"] == "craft":
            src = next((l for l in out[:i] if l["1"] == "learn" and (l["spell"] == c.get("spell") or (l.get("makes") and l["makes"] == c.get("made")))), None)
            # a recipe item used since the previous craft (bought or found, then used): its source, when it's this
            # craft's recipe (the client says which item teaches it; Plans: Mithril Spurs isn't the grinding stone's)
            prev = max([j for j in range(i) if out[j]["1"] == "craft"], default=-1)
            used = next((u for u in out[prev + 1:i] if u["1"] == "use" and u.get("item")), None)
            teach = REC.get(str(c.get("spell")), [0] * 7)[6]
            if used and str(c.get("spell")) in REC and teach != used["item"]: used = None
            if not used and not src and teach:  # a world-drop or vendor recipe with no learn step: where it comes from
                how, _ = recipe_source(teach)
                c["how"] = f"{iname(teach) or 'Recipe'}: {how}"
            elif used:
                how, _ = recipe_source(used["item"])
                used["how"] = c["how"] = f"{used['text']}: {how}"
            else:
                c["how"] = src and src.get("how") or f"Taught by your {c.get('skill') or ''} trainer".replace("  ", " ")
    # a craft with no skill target (grinding stones made in bulk as materials for later recipes): needed until the last
    # later craft that uses what it makes, else until its own "to about N" (the step note), else made once
    for i, c in enumerate(out):
        if c["1"] == "craft" and not c.get("to") and c.get("made"):
            users = [d["to"] for d in out[i + 1:] if d["1"] == "craft" and d.get("to") and any(m[0] == c["made"] for m in d["mats"])]
            about = re.search(r"to about (\d+)", c.get("note") or "")
            c["need"] = max(users) if users else int(about.group(1)) if about else None
            # how many to make: the batch the material step before it is for ("For 60 Coarse Grinding Stones")
            if not c.get("count"):
                for p in reversed(out[:i]):
                    m = re.search(r"For (\d+) " + re.escape(c["text"]), p.get("note") or "")
                    if p["1"] in ("collect", "buy") and m: c["count"] = int(m.group(1)); break
    # when a material or recipe stops mattering: the skill its craft levels to (the guide moves on past it then)
    for i, s in enumerate(out):
        if s["1"] in ("buy", "collect", "learn", "use"):
            for c in out[i + 1:]:
                if c["1"] != "craft": continue
                if (s["1"] in ("buy", "collect") and any(m[0] == s["item"] for m in c["mats"])) or \
                   (s["1"] == "learn" and (c["spell"] == s["spell"] or (s.get("makes") and c["made"] == s["makes"]))) or \
                   (s["1"] == "use" and c is next((d for d in out[i + 1:] if d["1"] == "craft"), None)):
                    s["need"] = c["to"] or c.get("need"); break
        # a note or a go-to (no completion of its own): it belongs to the craft after it, so it's behind you with it
        # (as in Zygor's guides, where every step ends at a skill)
        elif s["1"] in ("note", "goto") and not s.get("cap"):
            c = next((d for d in out[i + 1:] if d["1"] == "craft" and (d.get("to") or d.get("need"))), None)
            if c: s["need"] = c.get("to") or c.get("need")
    return out


def lua(v):
    if v is None: return "nil"
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, str): return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, (list, tuple)): return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, float): return repr(round(v, 2))
    return str(v)


def step_lua(s):
    parts = []
    for k, v in s.items():
        # made / makes: only for working out `need`, except a craft with no skill target, which is done once made
        if v is None or (k == "makes" and s["1"] != "learn") or (k == "made" and s.get("to")): continue
        if k == "at": parts.append(f"at=AT({lua(v['H'])},{lua(v['A'])})")
        elif k in ("1", "2"): parts.append(lua(v))
        else: parts.append(f"{k}={lua(v)}")
    return "{" + ",".join(parts) + "}"


HEAD = ["-- Written by planner/polestar_prof.py from Polestar's profession guides (Polestar_Guides, GPL-3.0; built by Polestar",
        "-- from the client's tables and pfQuest). Facts only: recipes, skill targets, reagents, trainers, vendors, farm spots."]
# The guides' steps live in a load-on-demand addon (memory: ~0.9 MB nobody pays for until they open one); SoI_Path
# keeps only this index, and Core.lua ns.UnpackRoute loads SoI_Path_Professions the first time one is needed.
index = ["local _, ns = ..."] + HEAD + ["-- The index: the steps are in SoI_Path_Professions (load on demand). Do not hand-edit."]
lines = ["local ns = SoIPath -- SoI_Path's namespace (Core.lua)"] + HEAD + [
         "-- Places are {npc, zone, uiMap, x, y}; AT(horde, alliance) picks them by index. Do not hand-edit."]
body, count = [], 0
for g in guides:
    steps = convert(g)
    skills = [SKILL[int(x)] for x in re.findall(r"\{skill:(\d+)\}", g.title or "")]
    name = text(g.title, {})
    if not skills:
        skills = [next((s["skill"] for s in steps if s.get("skill")), name)]
    # steps stay as text until the guide is followed or listed (Core.lua ns.UnpackRoute): ~900 KB built, less as text
    src = "local AT = ...\nreturn {\n    " + ",\n    ".join(step_lua(s) for s in steps) + "\n}"
    assert "]==]" not in src
    variant = lua(str(g.id).rsplit("/", 1)[1])
    # its specialisations, in the index so the Professions page can offer the choice without loading the guide
    specs, seen_spec = [], set()
    for s in steps:
        group = ",".join(str(x) for x in sorted({o[0] for o in s.get("opts") or []}))  # one choice (Weaponsmith's master is another)
        for o in s.get("opts") or []:
            if o[0] not in seen_spec: seen_spec.add(o[0]); specs.append([o[0], o[1], o[7], s.get("skill"), group, s.get("spec")])
    index.append(f'ns.RegisterGuide({{ kind = "profession", skill = {lua(skills[0])}, name = {lua(name)}, '
                 f'variant = {variant}, source = "Polestar", lod = true, n = {len(steps)}'
                 + (f', specs = {lua(specs)}' if specs else '') + ' })')
    body.append(f'ns.ProfessionSource({{ variant = {variant}, AT = AT, src = [==[\n{src}\n]==] }})')
    count += 1
    print(f"{name}: {len(steps)} steps")
lines.append("local P = {")
lines += [f"  {lua(list(p))}," for p in PLACES]
lines.append("}")
# Memory: only your faction's list is built, and identical lists (a vendor list repeats on every buy step) are shared.
lines.append("local FAC, seen = ns.Faction(), {}")
lines.append("local function AT(h, a) local ids = FAC == \"A\" and a or h; local key = table.concat(ids, \",\") "
             "if not seen[key] then local l = {} for i, n in ipairs(ids) do l[i] = P[n] end seen[key] = l end "
             "return { [FAC] = seen[key] } end")
lines += body
(addon / "Data" / "ProfessionIndex.lua").write_text("\n".join(index) + "\n", encoding="utf-8", newline="\n")
(addon.parent / "SoI_Path_Professions" / "ProfessionGuides.lua").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
assert count >= 15, count
print(f"{count} profession guides, {len(PLACES)} places")
