"""Quest-list guides for the guide menu's Events, Reputations and Dungeons (called by plan.py --guides).

Which quests a guide holds comes from Zygor's guides of the same name: only the quest ids they accept and turn in
(facts). Nothing else is taken: names, order, steps and wording are ours. Positions, objectives and levels come from
QuestieDB (GPLv3) through plan.py's own quest builder. Steps are ordered by walking: always the nearest step that can
be done next (pickup before objective before hand-in; a prerequisite's hand-in before its follow-up's pickup).
Written in the route text format (Core.lua ns.UnpackRoute), one guide per event, reputation and dungeon."""
import re, pathlib

GUIDE = re.compile(r'RegisterGuide\("([^"]+)",\s*\{.*?\},\s*\[\[(.*?)\]\]\)', re.S)
QUEST = re.compile(r'\b(?:accept|turnin)\s[^\n#|]*##(\d+)')


def lua_str(s): return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def zygor_lists(zdir, faction):
    """{(category, our name): [quest ids, first seen first]} from Zygor's guides for this faction."""
    side = "Horde" if faction == "H" else "Alliance"
    out = {}
    for folder, cat in (("Events", "Events"), ("Reputations", "Reputations"), ("Dungeons", "Dungeons")):
        for f in sorted((pathlib.Path(zdir) / folder).glob(f"*{side}CLASSIC.lua")) + sorted((pathlib.Path(zdir) / folder).glob("*CommonCLASSIC.lua")):
            for path, body in GUIDE.findall(f.read_text(encoding="utf-8", errors="replace")):
                parts = path.split("\\\\")
                if cat == "Events":
                    name = parts[1] + (f" ({parts[2]})" if parts[1] == "Darkmoon Faire" and len(parts) > 3 else "")
                elif cat == "Reputations":
                    if parts[1] != "Reputations": continue
                    name = parts[-1]
                else:
                    if parts[1] == "Dungeon Quests": name = re.sub(r" Quests$", "", parts[-1])
                    elif parts[1] == "Raid Attunements": name = parts[-1]
                    else: continue
                ids = out.setdefault((cat, name), [])
                for qid in QUEST.findall(body):
                    if int(qid) not in ids: ids.append(int(qid))
    return {k: v for k, v in out.items() if v}


# Reputations by faction id (Classic's ids; QuestieDB's reputationReward). A guide may join several (Steamwheedle's four
# towns, the two centaur clans). City factions get rep from hundreds of ordinary leveling quests, so their guides keep
# only Zygor's turn-ins (cloth); every other faction gets all quests that reward it. Forever's new factions have no
# name offline: the addon asks the game (GetFactionInfoByID) when it lists them.
REP = {"Argent Dawn": [529], "Bloodsail Buccaneers": [87], "Brood of Nozdormu": [910], "Cenarion Circle": [609],
       "Gelkis & Magram Centaur Clans": [92, 93], "Hydraxian Waterlords": [749], "Ravenholdt": [349],
       "Steamwheedle Cartel": [21, 577, 369, 470], "Thorium Brotherhood": [59], "Timbermaw Hold": [576],
       "Wintersaber Trainers": [589], "Zandalar Tribe": [270], "Nightclaw Druids": [2758],
       "Theramore Expeditionary Force": [2799], "Darkspear Raiders": [2798], "Frostwolf Clan": [729],
       "Stormpike Guard": [730], "Warsong Outriders": [889], "Silverwing Sentinels": [890], "The Defilers": [510],
       "The League of Arathor": [509], "Darkmoon Faire": [909], "Shen'dralar": [809]}
CITY = {76, 81, 68, 530, 72, 47, 69, 54, 911, 930, 67, 469, 169}  # 67 / 469 / 169: Horde, Alliance, Steamwheedle umbrellas
MIN_REP_QUESTS = 8
CITY_ID = {"Orgrimmar": 76, "Thunder Bluff": 81, "Undercity": 68, "Darkspear Trolls": 530, "Stormwind": 72, "Stormwind City": 72,
           "Ironforge": 47, "Darnassus": 69, "Gnomeregan Exiles": 54}
ONE_SIDE = {"Wintersaber Trainers": "A", "Stormpike Guard": "A", "Silverwing Sentinels": "A", "The League of Arathor": "A",
            "Theramore Expeditionary Force": "A", "Frostwolf Clan": "H", "Warsong Outriders": "H", "The Defilers": "H",
            "Darkspear Raiders": "H"}


def rep_lists(P, lists):
    """Add every quest rewarding each faction (not cities) to its reputation guide; new factions get their own."""
    QK, side = P["QK"], P["HORDE"] if P["FAC"] == "H" else P["ALLIANCE"]
    by = {}
    for k, q in P["Q"].items():
        if not isinstance(q, dict): continue
        r = P["race_mask"](q.get(str(QK["requiredRaces"])))
        if (r and not (r & side)) or P["class_mask"](q.get(str(QK["requiredClasses"]))): continue
        for v in P["rows"](q.get(str(QK["reputationReward"]))):
            if isinstance(v, dict) and isinstance(v.get("1"), int) and (v.get("2") or 0) > 0 and v["1"] not in CITY:
                by.setdefault(v["1"], []).append(int(k))
    named = {f: name for name, fs in REP.items() for f in fs}
    for fid, qids in sorted(by.items()):
        name = named.get(fid, f"#faction:{fid}")  # the addon names it in game
        if fid not in named and len(qids) < MIN_REP_QUESTS: continue
        ids = lists.setdefault(("Reputations", name), [])
        for qid in sorted(qids):
            if qid not in ids: ids.append(qid)
    return lists


def order(P, qs, start):
    """Walking order over the quests' steps from `start` (a world point). Returns [(kind, quest, place)]."""
    dist_ = lambda a, b: P["walk_yards"](a, b) if a[0] == b[0] else 1e7  # another continent: last
    ids = {q["id"] for q in qs}
    todo = []
    for q in qs:
        todo.append(("accept", q, q["start"]))
        if q["target"]: todo.append(("complete", q, q["target"]))
        todo.append(("turnin", q, q["finish"]))
    done, out, here = set(), [], start
    def ready(k, q):
        if k == "accept":
            pre = [p for p in q["group"] if p in ids]
            any_ = [p for p in q["single"] if p in ids]
            return all(("turnin", p) in done for p in pre) and (not any_ or any(("turnin", p) in done for p in any_))
        if k == "complete": return ("accept", q["id"]) in done
        return ("complete" if q["target"] else "accept", q["id"]) in done
    while todo:
        ok = [s for s in todo if ready(s[0], s[1])] or todo  # a loop in the data: take what's nearest anyway
        nxt = min(ok, key=lambda s: dist_(here, P["world"](s[2])))
        todo.remove(nxt); done.add((nxt[0], nxt[1]["id"])); out.append(nxt); here = P["world"](nxt[2])
    return out


# Dungeons: every inside area id -> (its name, the entrance as (zone, x, y)), from QuestieDB's Forever dungeon table.
# A quest given, taken back or done inside a dungeon has no outdoor spawn: its step goes at the entrance, labelled.
DUNGEON = {}
def load_dungeons(qdb):
    src = (pathlib.Path(qdb) / "support/Forever/Zones/dungeons.lua").read_text(encoding="utf-8")
    for area, name, alts, _parent, zone, x, y in re.findall(
            r'\[(\d+)\] = \{"([^"]+)",(nil|\{[^}]*\}),(\d+),\{\{(\d+),\s*([\d.]+),\s*([\d.]+)\}', src):
        for a in [area] + re.findall(r"\d+", alts):
            DUNGEON[int(a)] = (name, (int(zone), float(x), float(y)))


def inside(P, kinds_ids):
    """The dungeon these NPCs / objects stand in, as (name, entrance), when none of them stands outside."""
    for kind, eid in kinds_ids:
        db, key = (P["N"], P["NK"]["spawns"]) if kind == "npc" else (P["O"], P["OK"]["spawns"])
        for zone in ((db.get(str(eid)) or {}).get(str(key)) or {}):
            if str(zone).isdigit() and int(zone) in DUNGEON: return DUNGEON[int(zone)]
    return None


# Quests whose objectives QuestieDB doesn't list (made or bought items): where to do them and how, as a "complete" step
# (h= on its line). Facts from Zygor's Forever event guides; the words are ours.
GINGERBREAD = ("Learn Apprentice Cooking if you haven't. Buy Recipe: Gingerbread Cookie and 5 Holiday Spices here, get 5 "
               "Small Eggs, and cook 5 Gingerbread Cookies at a fire. Then buy an Ice Cold Milk from the inn's barkeep.")
HOW = {
    6962: ("Penney Copperpinch", GINGERBREAD),   # Treats for Great-father Winter (Orgrimmar)
    7025: ("Wulmort Jinglepocket", GINGERBREAD),  # Treats for Greatfather Winter (Ironforge)
}


def how(P, b):
    """Give a HOW quest its complete step: at the named NPC, with the text."""
    if not b or b["id"] not in HOW or b.get("target"): return b
    name, text = HOW[b["id"]]
    pts = sum((P["spawns"]("npc", int(k)) for k, n in P["N"].items() if isinstance(n, dict) and n.get("1") == name), [])
    assert pts, f"HOW {b['id']}: no NPC {name}"
    b["target"], b["how"] = P["center"](pts), text
    return b


def quest(P, qid):
    """plan.py's quest build; failing that (a dungeon quest) its outdoor spots, else the dungeon's entrance with the
    dungeon's name in `<step>_in` (the step happens inside)."""
    q = P["Q"].get(str(qid))
    if not isinstance(q, dict): return None
    b = P["build"](qid, q)
    if b: return how(P, b)
    QK, ids, center, spawns = P["QK"], P["ids"], P["center"], P["spawns"]
    st, fi = q.get(str(QK["startedBy"])) or {}, q.get(str(QK["finishedBy"])) or {}
    who = lambda t: [("npc", n) for n in ids(t.get("1"))] + [("object", o) for o in ids(t.get("2"))]
    def at(t):
        p = center(sum((spawns(k, e) for k, e in who(t)), []))
        if p: return p, None
        d = inside(P, who(t))
        return (d[1], d[0]) if d else (None, None)
    (start, start_in), (finish, finish_in) = at(st), at(fi)
    if not start: start, start_in = finish, finish_in  # started from an item: the pickup is where you hand it in
    if not (start and finish): return None
    obj = q.get(str(QK["objectives"])) or {}
    target, target_in = None, None
    if any(obj.get(k) for k in ("1", "2", "3", "5")):  # objectives with no outdoor spot: inside the dungeon
        d = start_in or finish_in or next((DUNGEON[z][0] for z in [q.get(str(QK["zoneOrSort"]))] if z in DUNGEON), None)
        if d:  # the giver's or taker's own wing entrance when they're inside, else the dungeon's first
            ent = start if start_in else finish if finish_in else next(v[1] for v in DUNGEON.values() if v[0] == d)
            target, target_in = ent, d
    return how(P, dict(id=qid, name=q.get("1", "?"), start=start, finish=finish, target=target, spots=[],
                start_in=start_in, finish_in=finish_in, complete_in=target_in,
                qlvl=q.get(str(QK["questLevel"])) or 1, single=ids(q.get(str(QK["preQuestSingle"]))),
                group=ids(q.get(str(QK["preQuestGroup"]))), new=qid >= P["CLASSIC_MAX_ID"]))


def write(P, zdir, out):
    fac = P["FAC"]
    load_dungeons(P["qdb"])
    lists = rep_lists(P, zygor_lists(zdir, fac))
    lua = ["local _, ns = ...",
           "-- Written by planner/plan.py --guides. Which quests each guide holds: the quest ids in Zygor's guide of the same",
           "-- name (facts only; order, steps and text are ours). Positions and objectives: QuestieDB (GPLv3). Do not hand-edit.",
           f'if ns.Faction() ~= "{fac}" then return end']
    count = {}
    for (cat, name), qids in sorted(lists.items()):
        if ONE_SIDE.get(name, fac) != fac: continue
        qs = []
        for qid in qids:
            q = quest(P, qid)
            if not q: continue
            r = P["race_mask"](P["Q"][str(qid)].get(str(P["QK"]["requiredRaces"])))
            if r and not (r & (P["HORDE"] if fac == "H" else P["ALLIANCE"])): continue
            qs.append(q)
        if len(qs) < 1: continue
        lines = []
        for k, q, at in order(P, qs, P["world"](qs[0]["start"])):
            lvl = max(1, int(q["qlvl"]) if isinstance(q["qlvl"], (int, float)) and q["qlvl"] > 0 else 1)
            room = q.get({"accept": "start_in", "complete": "complete_in", "turnin": "finish_in"}[k])
            lines.append(f'{k[0]} {q["id"]} {P["uimap"](at[0])} {round(at[1], 1)} {round(at[2], 1)} {lvl} 0' + (" n" if q["new"] else "")
                         + (f" i={room}" if room else "")  # i=<dungeon>: the step happens inside it (the place is its entrance)
                         + (f" h={q['how']}" if k == "complete" and q.get("how") else ""))  # h=<text>: how to finish it
            assert not (room and k == "complete" and q.get("how")), f"{q['id']}: i= and h= on one line"
            if k == "complete":
                for oname, sp in q["spots"]:
                    lines.append("p " + " ".join(f"{x},{y}" for x, y in sp) + (" " + oname if oname else ""))
        levels = [max(1, q["qlvl"]) for q in qs if isinstance(q["qlvl"], (int, float))]
        fid = re.match(r"#faction:(\d+)$", name)
        known = (REP.get(name) or [CITY_ID.get(name)])[0] if cat == "Reputations" else None
        label = (f'name = "Reputation", faction = {fid.group(1)}' if fid else f"name = {lua_str(name)}"
                 + (f", faction = {known}" if known else ""))
        lua.append(f'ns.RegisterGuide({{ kind = "list", category = "{cat}", {label}, lo = {min(levels)}, '
                   f'hi = {max(levels)}, quests = {len(qs)}, data = [[\n' + "\n".join(lines) + "\n]] })")
        count[cat] = count.get(cat, 0) + 1
    pathlib.Path(out).write_text("\n".join(lua) + "\n", encoding="utf-8", newline="\n")
    print(f"{fac} guides: {count}")
    return count
