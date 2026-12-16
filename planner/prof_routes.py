"""Our own routes over Polestar's profession guides: where a cheaper or surer recipe levels a skill range on WoW: Forever.
Checked against the Forever client's recipe colours (planner/forever_client.json), Wowhead's and other Forever leveling
guides, and Zygor's Forever guides (facts only). polestar_prof.py calls apply() on each guide's steps before it works
out the skill gates (need) and the recipe sources, so new steps get those like Polestar's own.
Colours: orange until `yellow`, green from about halfway to `grey`, nothing at `grey`."""
import re

H = None  # polestar_prof's helpers, set by apply(): REC, iname, rank_at, vendor_at, recipe_source, SKILL


def rec(spell): return H.REC[str(spell)]


def craft(spell, to=None, note=None, count=None, text=None):
    r = rec(spell)
    s = {"1": "craft", "text": text or H.iname(r[4]) or "", "to": to, "skill": H.SKILL[r[0]], "spell": spell, "made": r[4] or None,
         "mats": [[i, n, H.iname(i)] for i, n in r[7]], "yellow": r[2], "grey": r[3], "note": note}
    if count: s["count"] = count
    return s


def learn(spell, text=None):
    """Learning a recipe: from its recipe item (where that comes from) or the trainers who teach its skill range."""
    r = rec(spell)
    sk, name = H.SKILL[r[0]], text or H.iname(r[4])
    if r[6]:
        how, vend = H.recipe_source(r[6])
        return {"1": "learn", "text": name, "spell": spell, "makes": r[4] or None, "item": r[6], "skill": sk, "at": vend,
                "how": f"{H.iname(r[6])}: {how}"}
    cap = 75 if r[1] < 75 else 150 if r[1] < 150 else 225 if r[1] < 225 else 300  # trainers of the rank it's learned in
    return {"1": "learn", "text": name, "spell": spell, "makes": r[4] or None, "skill": sk, "at": H.rank_at(sk, cap),
            "how": f"Taught by your {sk} trainer"}


def mats(spell, crafts, skip=()):
    """The materials for `crafts` crafts: a buy step where vendors sell it, else a collect step (gather or AH)."""
    r, out = rec(spell), []
    product = H.iname(r[4]) or "crafts"
    for i, n in r[7]:
        if i in skip: continue
        vend = H.vendor_at(i)
        s = {"1": "buy" if vend else "collect", "item": i, "count": n * crafts, "text": H.iname(i), "note": f"For {crafts} {product}."}
        if vend: s["at"] = vend
        else: s["ah"] = True
        out.append(s)
    return out


def idx(out, kind, text=None, spell=None, start=0):
    return [i for i in range(start, len(out)) if out[i]["1"] == kind and (text is None or out[i].get("text") == text)
            and (spell is None or out[i].get("spell") == spell)]


def remove_craft(out, spell):
    """Drop a recipe: its crafts, its learn and recipe-item steps, and the material steps that were only for it (their
    note names it, or no remaining craft uses the item). Returns the index where its first step was (to insert there)."""
    gone = [i for i, s in enumerate(out) if s["1"] == "craft" and s.get("spell") == spell]
    if not gone: return None
    name, teach = out[gone[0]]["text"], rec(spell)[6] if str(spell) in H.REC else 0
    mats_ = {m[0] for i in gone for m in out[i]["mats"]}
    keep = [s for i, s in enumerate(out) if i not in gone]
    used = {m[0] for s in keep if s["1"] == "craft" for m in s["mats"]}
    def drop(s):
        if s["1"] == "learn" and s.get("spell") == spell: return True
        if s["1"] in ("buy", "use") and teach and s.get("item") == teach: return True
        if s["1"] in ("buy", "collect"):
            if re.search(r"\b" + re.escape(name) + r"\b", s.get("note") or ""): return True
            return s.get("item") in mats_ and s.get("item") not in used
        return False
    first = min([i for i, s in enumerate(out) if i in gone or drop(s)])
    out[:] = [s for i, s in enumerate(out) if i not in gone and not drop(s)]
    return first


def insert(out, at, steps):
    out[at:at] = [s for s in steps if s]


def set_to(out, spell, to, nth=0, note=None):
    hits = [s for s in out if s["1"] == "craft" and s.get("spell") == spell]
    if len(hits) > nth:
        hits[nth]["to"] = to
        if note: hits[nth]["note"] = note
    return hits[nth] if len(hits) > nth else None


def retarget(out, spell, crafts):
    """Material steps named for a recipe ("For 15 X."): counts for `crafts` crafts."""
    r = rec(spell)
    name, per = H.iname(r[4]) or "", {i: n for i, n in r[7]}
    for s in out:
        if s["1"] in ("buy", "collect") and s.get("item") in per and re.search(r"For \d+ " + re.escape(name), s.get("note") or ""):
            s["count"] = per[s["item"]] * crafts
            s["note"] = re.sub(r"For \d+ ", f"For {crafts} ", s["note"], count=1)


# ---- the changes, per profession (a pair guide gets its craft half's changes) -------------------------------------------

def enchanting(out):
    # 130-150: Bracer - Lesser Stamina (trainer, 1 Soul Dust; orange 135-155) over Boots - Minor Stamina (an AH formula, 4 Strange Dust)
    at = remove_craft(out, 7863)
    if at is not None:
        set_to(out, 7771, 135, nth=-1)  # the last Cloak - Minor Protection on to 135, where the bracer is taught
        name = "Enchant Bracer - Lesser Stamina"  # an enchant makes no item: its name is the spell's
        insert(out, at, [learn(13501, name), *[dict(m, note=f"For 18 {name}.") for m in mats(13501, 18)],
                         craft(13501, 150, "Orange from 135 to 155 on Forever: about 18 crafts.", text=name)])
    # 270-300: Shield - Greater Stamina all the way (orange to 285, yellow to 300+). Wizard Oil (Illusion Dust) gained
    # nothing at 275-295, and the Runed Arcanite Rod's single point cost more than the rest of the guide.
    remove_craft(out, 25128)
    remove_craft(out, 20051)
    shields = idx(out, "craft", spell=20017)
    if shields:
        first = out[shields[0]]
        first["to"], first["note"] = 300, ("Orange to 285, then yellow to 300: about 40 crafts. A Runed Arcanite Rod "
                                           "(Formula: Runed Arcanite Rod) is only needed for some enchants, not for skill.")
        out[:] = [s for i, s in enumerate(out) if i not in shields[1:]]
        retarget(out, 20017, 40)


def alchemy(out):
    # 130-195: Lesser Mana Potion to 160 (yellow from 145), then Mana Potion. Fire Oil and Elixir of Fire Power needed
    # fished Firefin Snapper and Kingsblood for the same points.
    remove_craft(out, 7845)
    remove_craft(out, 7837)
    lmp = set_to(out, 3173, 150, note="Orange to 145, then yellow: on to 160 after Expert training.")
    if lmp:
        retarget(out, 3173, 45)
        i = out.index(lmp)
        expert = next((j for j in range(i + 1, len(out)) if out[j]["1"] == "train" and out[j].get("cap") == 225
                       and out[j].get("skill") == "Alchemy"), None)
        if expert is not None:  # Journeyman caps at 150: the last ten points come after Expert (both factions' steps)
            while expert + 1 < len(out) and out[expert + 1]["1"] == "train" and out[expert + 1].get("cap") == 225: expert += 1
            insert(out, expert + 1, [craft(3173, 160, "Yellow to 160, where Mana Potion takes over.")])


def blacksmithing(out, variant):
    if variant == "blacksmithing":  # the pair guide mines its Coarse Stone later; this order is for the craft-only guide
        # 25-75: Rough Grinding Stones only while orange (to 45); Coarse Grinding Stones from 45, while orange/yellow,
        # all 60 the bracers and gauntlets use later; then Runed Copper Gauntlets (orange to 75)
        set_to(out, 3320, 45, note="Orange to 45. Keep 12 for the Runed Copper Gauntlets.")
        rg = idx(out, "craft", spell=3320)
        moved = [s for s in out if (s["1"] == "collect" and s.get("item") == 2836 and "Coarse Grinding" in (s.get("note") or ""))
                 or (s["1"] in ("learn", "craft") and s.get("spell") == 3326)]
        if rg and len(moved) >= 2:
            out[:] = [s for s in out if all(s is not m for m in moved)]
            for m in moved:
                if m["1"] == "craft":
                    m["note"], m["count"] = "Orange to 50, yellow to 70: make all 60 now, the bracers and gauntlets use them later.", 60
            at = idx(out, "craft", spell=3320)[0] + 1
            insert(out, at, moved + [learn(3323), *mats(3323, 6, skip=(3470,)),
                                     craft(3323, 75, "Orange to 75: about 6 crafts, 2 Rough Grinding Stones each.")])
    # 125-140: Bronze Warhammer (no Silver Bar or grinding stones; orange to 155)
    at = remove_craft(out, 3333)
    if at is not None:
        insert(out, at, [learn(9985), *mats(9985, 17), craft(9985, 140, "Orange to 155. If your trainer doesn't teach it yet, "
                                                                     "Silvered Bronze Gauntlets (a Silver Bar each) do the same.")])
    # 195-210: Heavy Mithril Gauntlet (6 Mithril Bar) over Mithril Plate Pants (12)
    at = remove_craft(out, 9931)
    if at is not None:
        insert(out, at, [learn(9928), *mats(9928, 20), craft(9928, 210, "Orange to 200, yellow to 210: half the Mithril of the plate pants.")])


def engineering(out):
    # 200-260: Hi-Impact Mithril Slugs (orange to 210, yellow to 225), then Mithril Gyro-Shot (orange 225-245, yellow to
    # 260); both make 200 ammo to sell. Replaces Mithril Casings, Hi-Explosive Bombs and most of the Dense Blasting Powder.
    at = None
    for sp in (12619, 12599, 12591):  # bomb, casing, trigger
        a = remove_craft(out, sp)
        if a is not None: at = a if at is None else min(at, a)
    if at is None: return
    artisan = [i for i, s in enumerate(out) if s["1"] == "train" and s.get("cap") == 300 and s.get("skill") == "Engineering"]
    if artisan: at = max(at, artisan[-1] + 1)  # past 225 needs Artisan: after its training (a material step came earlier)
    insert(out, at, [{"1": "collect", "item": 7912, "count": 220, "text": "Solid Stone", "ah": True, "note": "For 110 Solid Blasting Powder."},
                     craft(12585, None, "Make 110: the slugs take 1 each, the Gyro-Shot 2.", count=110),
                     learn(12596), *mats(12596, 30, skip=(10505,)), craft(12596, 225, "Orange to 210, yellow to 225: 200 slugs a craft, to sell."),
                     learn(12621), *mats(12621, 40, skip=(10505,)), craft(12621, 260, "Orange to 245, yellow to 260: 200 shots a craft, to sell.")])
    dense = set_to(out, 19788, None, note="Only the 14 the Thorium Shells need.")
    if dense: dense["count"] = 14; retarget(out, 19788, 14)
    # Schematic: Thorium Widget: Sovik sells it in Orgrimmar (Zygor's Forever guide); our data lists only the Alliance vendor
    for s in out:
        if s["1"] == "buy" and s.get("item") == 16042 and s.get("fac") == "H":
            s["at"] = H.npc_at([3413])


def tailoring(out):
    # 205-240: Bolts of Runecloth to 210 (orange), then Runecloth Belt (orange to 225, yellow to 240); no Red Mageweave Bags
    at = remove_craft(out, 12079)
    bolts = idx(out, "craft", spell=18401)
    if at is not None and bolts:
        out[bolts[0]]["to"], out[bolts[0]]["note"] = 210, "Orange to 210: the bolts are for the belts next."
    # 290-300: the guide stopped at 290 without the Shoulders or Turban pattern
    cuffs = [i for i in idx(out, "craft", spell=1257487) if out[i].get("to") == 290]
    if cuffs:
        insert(out, cuffs[-1] + 1, [{"1": "skill", "text": "Craft to 300", "to": 300, "skill": "Tailoring",
                                     "note": "Runecloth Shoulders or Wizardweave Turban if you have the pattern (yellow to 290+); "
                                             "else Mooncloth Robe (Pattern: Mooncloth Robe, Dire Maul; orange to 290)."}])


def leatherworking(out):
    # 175-185: more Guardian Gloves (orange to 185) instead of Barbaric Harness (14 Heavy Leather and an Iron Buckle each)
    if remove_craft(out, 6661) is not None:
        set_to(out, 7156, 185, note="Orange to 185.")
        retarget(out, 7156, 20)


def cooking(out):
    # 275-300: Baked Salmon (orange from 275 to 315 on Forever) after Tender Wolf Steak; Monster Omelet had the wolf
    # steak's colours, so switching to it gained nothing
    gone = remove_craft(out, 15933)
    wolf = set_to(out, 22480, 275, note="Orange to 265, yellow to 275.")
    for s in out:  # spices bought for both: now the steaks and the salmon (1 each)
        if s["1"] == "buy" and s.get("item") == 3713 and "Monster Omelet" in (s.get("note") or ""):
            n = int((re.search(r"For (\d+) Tender Wolf", s["note"]) or [0, 55])[1])
            s["count"], s["note"] = n + 25, f"For {n} Tender Wolf Steaks and 25 Baked Salmon."
    if gone is not None and wolf:
        insert(out, out.index(wolf) + 1, [learn(18247), *mats(18247, 25, skip=(3713,)),
                         craft(18247, 300, "Orange from 275 to 315 on Forever. Raw Whitescale Salmon: fish it in Feralas, "
                                           "Winterspring or the Plaguelands, or buy it.")])


GREY_HERBS = {115: ("Silverleaf",), 230: ("Wild Steelbloom", "Kingsblood"), 260: ("Liferoot",)}


def gathering(out):
    for s in out:
        if s["1"] != "skill": continue
        m = s.get("skill") == "Herbalism" and s.get("to") in GREY_HERBS and re.match(r"Gather (.+?)( and mine .+)? until (\d+)$", s["text"])
        if m:  # herbs already grey (no points) for that range leave the list
            herbs = [h for h in re.split(r", | and ", m.group(1)) if h not in GREY_HERBS[s["to"]]]
            listed = ", ".join(herbs[:-1]) + " and " + herbs[-1] if len(herbs) > 1 else herbs[0]
            s["text"] = f"Gather {listed}{m.group(2) or ''} until {m.group(3)}"
        if s.get("skill") == "Mining":
            if s.get("to") == 125: s["note"] = ((s.get("note") or "") + " Smelt any Silver Ore you mine: points until 125.").strip()
            if s.get("to") in (175, 200): s["note"] = ((s.get("note") or "") + " Smelt Gold Ore: points from 160 to 185.").strip()
            if s.get("to") == 200 and s.get("map") == 1416:  # Alterac is light on Mithril
                s["text"] = s["text"].replace(" until 200", " in the Badlands or The Hinterlands until 200")
                s["map"], s["x"], s["y"] = 1418, 35.4, 62.55
    # pair guides: a skill step per skill with the same text, labelled with its skill
    for a, b in zip(out, out[1:]):
        if a["1"] == b["1"] == "skill" and a["text"] == b["text"] and a.get("skill") != b.get("skill"):
            a["text"], b["text"] = f"{a['text']} ({a['skill']})", f"{b['text']} ({b['skill']})"


def apply(variant, out, helpers):
    global H
    H = helpers
    parts = variant.split("-")
    if "enchanting" in parts: enchanting(out)
    if "alchemy" in parts: alchemy(out)
    if "blacksmithing" in parts: blacksmithing(out, variant)
    if "engineering" in parts: engineering(out)
    if "tailoring" in parts: tailoring(out)
    if "leatherworking" in parts: leatherworking(out)
    if "cooking" in parts: cooking(out)
    gathering(out)
    return out
