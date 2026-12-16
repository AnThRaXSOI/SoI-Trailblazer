"""Profession guides: hand-written paths, checked against the Forever data and written to Data/Professions.lua.
Usage: python3 -I professions.py forever.json <questiedb_dir> <addon_dir>
Every item and recipe name must exist in the data or the build fails. Vendors for books/recipes come from the
data (per faction), not from memory. Forever's recipe data matches Classic; stop points follow Zygor's Forever guides where they use the same recipe."""
import json, sys, re, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from lualit import block

D = json.load(open(sys.argv[1])); qdb = pathlib.Path(sys.argv[2]); out = pathlib.Path(sys.argv[3]) / "Data" / "Professions.lua"
I, N, IK, NK = D["item"], D["npc"], D["keys"]["item"], D["keys"]["npc"]
UIMAP = {int(a): int(b) for a, b in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", (qdb / "support/Forever/Zones/areaIdToUiMapId.lua").read_text())}
ZONE_IDS = block((qdb / "src/corrections/enum/zones.lua").read_text(), r"constants\.zoneIDs = ")
ZONE_NAME = {v: k.replace("_", " ").title() for k, v in ZONE_IDS.items()}
ITEM = {}
for k, v in I.items(): ITEM.setdefault(v.get("1"), int(k))

def rows(t): return [t[k] for k in sorted(t, key=int)] if isinstance(t, dict) else []
def item(name):
    assert name in ITEM, f"item not in Forever data: {name}"
    return ITEM[name]

def place(npc_id):
    n = N.get(str(npc_id)) or {}
    for zone, pts in (n.get(str(NK["spawns"])) or {}).items():
        p = rows(pts)
        if p and isinstance(p[0], dict) and str(zone).isdigit():
            z = int(zone); return [n.get("1"), ZONE_NAME.get(z, ""), UIMAP.get(z, 0), round(p[0]["1"], 1), round(p[0]["2"], 1)]

def by_faction(npc_ids):
    """Every placed NPC per faction: {H: [place, ...], A: [...]}. The addon picks the nearest one in game."""
    out_ = {}
    for i in npc_ids:
        n = N.get(str(int(i))) or {}
        fac = n.get(str(NK["friendlyToFaction"])) or "AH"
        p = place(int(i))
        if not p: continue
        for side in ("H", "A"):
            if side in fac and p not in out_.setdefault(side, []): out_[side].append(p)
    return {k: v for k, v in out_.items() if v}

def vendors(item_name): return by_faction(rows((I[str(item(item_name))]).get(str(IK["vendors"]))))

# Recipe item -> the spell it teaches, from Polestar's Codex (GPL-3.0; facts), so the addon can ask IsPlayerSpell whether
# you know it. Its records read "<item>\t<flags>;;<spell>;..." inside a Lua string with escaped tabs and newlines.
CODEX = pathlib.Path(__file__).resolve().parent.parent.parent / "Polestar" / "Polestar_Codex"
TEACHES = {}
for f in sorted(CODEX.glob("Recipes*.lua")):
    for it, sp in re.findall(r"\\n(\d+)\\t[^;\\]*;;(\d+);", f.read_text(encoding="utf-8")): TEACHES[int(it)] = int(sp)
assert TEACHES, f"no recipe spells found in {CODEX}"

def npcs(name): return by_faction([k for k, n in N.items() if n.get("1") == name])

# Fishing spots: where the data has fish schools (the pools you cast into), a few spread over each zone, for both
# factions; the addon points at the nearest. shortcut: only the zones the data has schools for; add more with them.
O, OK = D["object"], D["keys"]["object"]
SCHOOLS = ("School of", "Sagefish School", "Oily Blackmouth School", "Firefin Snapper School", "Floating Wreckage",
           "Floating Debris", "Shipwreck Debris")
def schools(areas, k=6):
    pts = []
    for o in O.values():
        name = o.get("1") or ""
        if not any(name.startswith(s) or name == s for s in SCHOOLS): continue
        for zone, sp in (o.get(str(OK["spawns"])) or {}).items():
            if str(zone).isdigit() and int(zone) in areas:
                pts += [[name, ZONE_NAME.get(int(zone), ""), UIMAP.get(int(zone), 0), round(q["1"], 1), round(q["2"], 1)]
                        for q in rows(sp) if isinstance(q, dict)]
    pts.sort(key=lambda q: (q[2], q[3], q[4]))
    pick = [pts[round(i * (len(pts) - 1) / max(1, k - 1))] for i in range(min(k, len(pts)))] if pts else []
    assert pick, f"no fish schools in {areas}"
    return {"H": pick, "A": pick}

# Where each fish the Cooking with Fishing guide cooks is caught: (text, places). Places: "trainer" (water by the capital
# fishing trainers), school zone ids, or {side: [place, ...]}; lists are merged. Facts: the first four from Zygor's Forever
# cooking guide (Thunder Bluff / Orgrimmar / Stormwind water, Stonetalon and Ashenvale lakes, the Stranglethorn coast);
# the 45+ fish from where Classic has them (coast: Tanaris, Feralas; inland: Feralas, Winterspring, Eastern Plaguelands).
def spot(name, zone, ui, x, y): return [name, zone, ui, x, y]
STV_COAST = spot("Fishing water (coast)", "Stranglethorn Vale", 1434, 26.2, 73.6)
TANARIS_COAST = spot("Fishing water (coast)", "Tanaris", 1446, 67.5, 23.0)
FERALAS_LAKE = spot("Fishing water (lake)", "Feralas", 1444, 75.6, 44.5)
FISH = {
    "Raw Brilliant Smallfish": ("Fish any water in a capital city or starting zone.", ["trainer"]),
    "Raw Longjaw Mud Snapper": ("Fish the water in Orgrimmar, Thunder Bluff or Stormwind's canals, or lakes in level 10-20 zones.", ["trainer"]),
    "Raw Bristle Whisker Catfish": ("Fish inland water: the lake in Stonetalon Mountains, Ashenvale's river, or your capital's water.",
                                    ["trainer", {"H": [spot("Fishing water (lake)", "Stonetalon Mountains", 1442, 46.3, 61.3)],
                                                 "A": [spot("Fishing water (river)", "Ashenvale", 1440, 48.9, 68.2)]}]),
    "Raw Rockscale Cod": ("Fish the coast of Stranglethorn Vale (needs Fishing 130).", [{"H": [STV_COAST], "A": [STV_COAST]}]),
    "Raw Spotted Yellowtail": ("Fish the coast of Tanaris (by Steamwheedle Port) or Feralas.", [{"H": [TANARIS_COAST], "A": [TANARIS_COAST]}]),
    "Winter Squid": ("Fish the coast of Tanaris (by Steamwheedle Port) or Feralas. Only caught in winter. Soothing Spices: cooking supply vendors.",
                     [{"H": [TANARIS_COAST], "A": [TANARIS_COAST]}]),
    "Raw Whitescale Salmon": ("Fish inland water: the lake by Camp Mojache in Feralas, Winterspring or the Eastern Plaguelands. "
                              "Soothing Spices: cooking supply vendors.", [{"H": [FERALAS_LAKE], "A": [FERALAS_LAKE]}]),
}
def fish_places(spec):
    out_ = {}
    for p in spec:
        part = trainers("Fishing") if p == "trainer" else schools(p) if isinstance(p, list) else p
        for side, pts in part.items(): out_.setdefault(side, []).extend(x for x in pts if x not in out_.get(side, []))
    return out_ or None

LURES = "Fish getting away? A lure helps: Shiny Bauble (+25), Nightcrawlers (+50), Bright Baubles (+75), from fishing supply vendors."

# Capital-city trainers teach every rank and recipe these guides use; village trainers may not, so they're left out.
CAPITALS = {1519, 1537, 1657, 1637, 1497, 1638}  # Stormwind, Ironforge, Darnassus, Orgrimmar, Undercity, Thunder Bluff
def trainers(skill):
    ids = [k for k, n in N.items() if n.get(str(NK["subName"])) == f"{skill} Trainer"
           and any(z.isdigit() and int(z) in CAPITALS for z in (n.get(str(NK["spawns"])) or {}))]
    t = by_faction(ids)
    assert len(t.get("H", [])) >= 3 and len(t.get("A", [])) >= 3, f"{skill}: expected a trainer in each capital, got {t}"
    return t

# Artisan First Aid recipes are taught by the Triage doctors, not trainers (Zygor's Forever guide, checked 2026-12-09).
DOCTORS = ("npc", "Doctor Gregory Victor", "Doctor Gustaf VanHowzen")
# Crafts per skill point, from Zygor's Forever profession guides' craft counts (First Aid ~1.6, Cooking ~1.2).
PER_POINT = {"First Aid": 1.6, "Cooking": 1.2}

# Step shapes: ("train", rank name, cap) | ("craft", recipe, to, [(mat, n)], learn) | ("fish", to, where) |
# ("buy", item, note) | ("note", text, to)   learn = "trainer" or a "Recipe: ..." item name
GUIDES = [
    ("First Aid", "First Aid 1-300", None, [
        ("train", "Apprentice First Aid", 75),
        ("craft", "Linen Bandage", 40, [("Linen Cloth", 1)], "trainer"),
        ("craft", "Heavy Linen Bandage", 75, [("Linen Cloth", 2)], "trainer"),  # Apprentice caps at 75
        ("train", "Journeyman First Aid", 150),
        ("craft", "Heavy Linen Bandage", 80, [("Linen Cloth", 2)], "trainer"),
        ("craft", "Wool Bandage", 115, [("Wool Cloth", 1)], "trainer"),
        ("craft", "Heavy Wool Bandage", 150, [("Wool Cloth", 2)], "trainer"),
        ("buy", "Expert First Aid - Under Wraps", "Needs First Aid 125. Raises the cap to 225.", 225),
        ("craft", "Silk Bandage", 180, [("Silk Cloth", 1)], "trainer"),
        ("craft", "Heavy Silk Bandage", 210, [("Silk Cloth", 2)], "Manual: Heavy Silk Bandage"),
        ("craft", "Mageweave Bandage", 225, [("Mageweave Cloth", 1)], "Manual: Mageweave Bandage"),  # Expert caps at 225
        ("note", "Artisan: do the quest Triage (Doctor Gregory Victor, Hammerfall / Theramore). Needs First Aid 225 and level 35.", 300),
        ("craft", "Mageweave Bandage", 240, [("Mageweave Cloth", 1)], "Manual: Mageweave Bandage"),
        ("craft", "Heavy Mageweave Bandage", 260, [("Mageweave Cloth", 2)], DOCTORS),
        ("craft", "Runecloth Bandage", 290, [("Runecloth", 1)], DOCTORS),
        ("craft", "Heavy Runecloth Bandage", 300, [("Runecloth", 2)], DOCTORS),
    ]),
    ("Fishing", "Fishing 1-300", None, [
        ("train", "Apprentice Fishing", 75),
        ("buy", "Fishing Pole", "Fishing supplies vendor next to the trainer.", None),
        ("fish", 75, "The water by your capital's fishing trainer, or any starting-zone lake", "trainer", None),
        ("train", "Journeyman Fishing", 150),
        ("fish", 150, "The Barrens: the fish schools around the Wailing Caverns oasis and the coast by Ratchet", [17], LURES),
        ("buy", "Expert Fishing - The Bass and You", "Needs Fishing 125. Raises the cap to 225. Sold in Booty Bay.", 225),
        ("fish", 205, "Sagefish and Tastyfish schools: Ashenvale's rivers, Hillsbrad Foothills or inland Stranglethorn", [331, 267, 33], LURES),
        ("fish", 225, "Dustwallow Marsh: the wreckage off the coast, by Nat Pagle's island", [15], LURES),
        ("note", "Artisan: quest Nat Pagle, Angler Extreme (Nat Pagle, Dustwallow Marsh). Needs Fishing 225 and level 35. Catch one of each, "
                 "standing in its spot: Feralas Ahi (Verdantis River, Feralas), Misty Reed Mahi Mahi (Misty Reed Strand, Swamp of Sorrows), "
                 "Sar'theris Striker (Sar'theris Strand, Desolace), Savage Coast Blue Sailfin (Savage Coast, Stranglethorn).", 300, "Nat Pagle"),
        ("fish", 300, "By Nat Pagle, or the coasts of Tanaris, Feralas and Azshara (better fish, slower)", "Nat Pagle", LURES),
    ]),
    ("Cooking", "Cooking 1-300", None, [
        ("train", "Apprentice Cooking", 75),
        ("craft", "Herb Baked Egg", 50, [("Small Egg", 1), ("Mild Spices", 1)], "trainer"),
        ("train", "Journeyman Cooking", 150),
        ("craft", "Smoked Bear Meat", 80, [("Bear Meat", 1)], "Recipe: Smoked Bear Meat"),
        ("craft", "Boiled Clams", 110, [("Clam Meat", 1), ("Refreshing Spring Water", 1)], "trainer"),
        ("craft", "Big Bear Steak", 130, [("Big Bear Meat", 1), ("Hot Spices", 1)], "Recipe: Big Bear Steak"),
        ("buy", "Expert Cookbook", "Needs Cooking 125. Raises the cap to 225.", 225),
        ("craft", "Curiously Tasty Omelet", 175, [("Raptor Egg", 1), ("Hot Spices", 1)], "Recipe: Curiously Tasty Omelet"),
        ("craft", "Roast Raptor", 225, [("Raptor Flesh", 1), ("Hot Spices", 1)], "Recipe: Roast Raptor"),
        ("note", "Artisan: quest Clamlette Surprise (Dirge Quikcleave, Gadgetzan). Needs Cooking 225 and level 35.", 300),
        ("craft", "Monster Omelet", 275, [("Giant Egg", 1), ("Soothing Spices", 2)], "Recipe: Monster Omelet"),
        ("craft", "Poached Sunscale Salmon", 300, [("Raw Sunscale Salmon", 1)], "Recipe: Poached Sunscale Salmon"),
    ]),
    ("Cooking", "Cooking 1-300 with Fishing", "fishing", [
        ("train", "Apprentice Cooking", 75),
        ("note", "Level Fishing alongside: open the Fishing guide too. Every fish below comes from your own catches.", None),
        ("craft", "Brilliant Smallfish", 50, [("Raw Brilliant Smallfish", 1)], "Recipe: Brilliant Smallfish"),
        ("craft", "Longjaw Mud Snapper", 75, [("Raw Longjaw Mud Snapper", 1)], "Recipe: Longjaw Mud Snapper"),  # Apprentice caps at 75
        ("train", "Journeyman Cooking", 150),
        ("craft", "Longjaw Mud Snapper", 100, [("Raw Longjaw Mud Snapper", 1)], "Recipe: Longjaw Mud Snapper"),
        ("buy", "Expert Cookbook", "Needs Cooking 125. Raises the cap to 225.", 225),
        ("craft", "Bristle Whisker Catfish", 175, [("Raw Bristle Whisker Catfish", 1)], "Recipe: Bristle Whisker Catfish"),
        ("craft", "Rockscale Cod", 225, [("Raw Rockscale Cod", 1)], "Recipe: Rockscale Cod"),
        ("note", "Artisan: quest Clamlette Surprise (Dirge Quikcleave, Gadgetzan). Needs Cooking 225 and level 35.", 300),
        # Forever colours (the client): Yellowtail orange to 265, yellow to 285; Baked Salmon orange from 275 to 315.
        # Grilled Squid (winter-only fish, yellow from 280) is left out.
        ("craft", "Spotted Yellowtail", 275, [("Raw Spotted Yellowtail", 1)], "Recipe: Spotted Yellowtail"),
        ("craft", "Baked Salmon", 300, [("Raw Whitescale Salmon", 1), ("Soothing Spices", 1)], "Recipe: Baked Salmon"),
    ]),
]

def lua(v):
    if v is None: return "nil"
    if isinstance(v, str): return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, (list, tuple)): return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, dict): return "{" + ",".join(f"{k}={lua(x)}" for k, x in v.items()) + "}"
    return str(v)

lines = ["local _, ns = ...", "-- Generated by planner/professions.py. Names checked against QuestieDB (GPLv3) Forever data.",
         "-- at = {H = {place, ...}, A = {...}}: every trainer/vendor; the addon uses the nearest. Places are {npc, zone, uiMap, x, y}. Stop points follow Zygor's Forever guides where they share a recipe."]
for skill, name, variant, steps in GUIDES:
    at_trainer = trainers(skill)
    out_steps = []
    for st in steps:
        kind = st[0]
        if kind == "train": out_steps.append({"1": "train", "text": st[1], "cap": st[2], "at": at_trainer})
        elif kind == "craft":
            _, recipe, to, mats, learn = st
            s = {"1": "craft", "text": recipe, "to": to, "mats": [[item(m), n, m] for m, n in mats]}
            if learn == "trainer": s["learn"] = "trainer"; s["at"] = at_trainer
            elif isinstance(learn, tuple):  # ("npc", name, ...): taught by these NPCs
                s["learn"] = "npc"; s["at"] = by_faction([k for k, n in N.items() if n.get("1") in learn[1:]])
            else:
                s["learn"] = learn; s["learnItem"] = item(learn); s["at"] = vendors(learn)
                assert s["learnItem"] in TEACHES, f"no spell for {learn}"
                s["spell"] = TEACHES[s["learnItem"]]
            if variant == "fishing" and mats[0][0] in FISH:  # where to catch the fish (the addon points there once the recipe is known)
                s["fish"], places = FISH[mats[0][0]][0], fish_places(FISH[mats[0][0]][1])
                if places: s["fishAt"] = places
            out_steps.append(s)
        elif kind == "fish":
            spot = st[3] if len(st) > 3 else None
            at = at_trainer if spot == "trainer" else npcs(spot) if isinstance(spot, str) else schools(spot) if spot else None
            out_steps.append({"1": "fish", "to": st[1], "text": st[2], "at": at, "note": st[4] if len(st) > 4 else None})
        elif kind == "buy": out_steps.append({"1": "buy", "item": item(st[1]), "text": st[1], "note": st[2], "cap": st[3], "at": vendors(st[1])})
        else: out_steps.append({"1": "note", "text": st[1], "cap": st[2], "at": npcs(st[3]) if len(st) > 3 else None})
    # a note with no cap of its own belongs to the craft after it: behind you once you're past that craft's skill
    for i, s in enumerate(out_steps):
        if s["1"] == "note" and not s.get("cap"):
            c = next((d for d in out_steps[i + 1:] if d["1"] == "craft" and d.get("to")), None)
            if c: s["need"] = c["to"]
    body = ",\n        ".join("{" + ",".join(f'"{s["1"]}"' if k == "1" else f"{k}={lua(v)}" for k, v in s.items() if v is not None) + "}" for s in out_steps)
    lines.append(f'ns.RegisterGuide({{ kind = "profession", skill = {lua(skill)}, name = {lua(name)}, variant = {lua(variant)}, perPoint = {lua(PER_POINT.get(skill))}, steps = {{\n        {body},\n}} }})')
    missing = [s.get("text") for s in out_steps if s["1"] in ("buy",) and not s["at"]] + \
              [s["learn"] for s in out_steps if s["1"] == "craft" and (s.get("learnItem") or s["learn"] == "npc") and not s["at"]]
    one_side = [s.get("learn") or s.get("text") for s in out_steps if isinstance(s.get("at"), dict) and len(s["at"]) == 1]
    assert not missing and not one_side, f"{name}: no vendor {missing} / one faction only {one_side}"
    print(f"{name}: {len(out_steps)} steps, every book/recipe buyable by both factions")
out.write_text("\n".join(lines) + "\n")
