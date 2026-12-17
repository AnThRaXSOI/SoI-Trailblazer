local _, ns = ...
-- Quest reward choice for auto turn-in (QuestAuto.lua): the biggest upgrade over what you wear, scored with leveling
-- stat weights for your class and talent spec, and/or the item that sells for the most (Settings). Items your class
-- can't use are never picked.
--
-- Stat weights, the item stat keys and the rating conversions are Polestar's (Polestar/Gear/Weights.lua and Gear.lua,
-- GPL-3.0, github.com/fitzforge/polestar): one point of the spec's main stat is ~1.0, percent stats (crit, hit, haste,
-- ...) are per 1%, weapon DPS per 1 DPS. Ratings are divided by Forever's points per 1% (crit 14, hit 10, ...).
-- shortcut: Polestar's reference weights, not its per-level-band formulas (Gear.WeightsFor) or its item database for
-- equip bonuses the client doesn't report; port those if picks look wrong at low level.

local W = {
    WARRIOR = {
        arms = { str = 1, agi = 0.6, sta = 0.5, spi = 0.1, armor = 0.02, ap = 0.5, crit = 10, hit = 9, dps = 7, rdps = 0.5,
            hp5 = 1, health = 0.05, defense = 0.2, dodge = 3, parry = 3, block = 0.3, blockValue = 0.05, haste = 6, expertise = 8.1, armorPen = 3 },
        fury = { str = 1, agi = 0.65, sta = 0.5, spi = 0.1, armor = 0.02, ap = 0.5, crit = 11, hit = 11, dps = 6.5, rdps = 0.5,
            hp5 = 1, health = 0.05, defense = 0.2, dodge = 3, parry = 3, haste = 6.6, expertise = 9.9, armorPen = 3.3 },
        protection = { sta = 1, str = 0.6, agi = 0.7, armor = 0.06, defense = 1.2, dodge = 12, parry = 12, block = 8, blockValue = 0.5,
            hit = 6, crit = 4, ap = 0.25, dps = 2.5, rdps = 0.3, hp5 = 1.5, health = 0.1, spi = 0.05, haste = 2, expertise = 5.4, armorPen = 1 },
    },
    PALADIN = {
        holy = { int = 1, heal = 0.65, sp = 0.15, spHoly = 0.1, mp5 = 2.2, spi = 0.5, sta = 0.45, spellCrit = 7, str = 0.15,
            armor = 0.005, dps = 0.5, health = 0.05, mana = 0.06, haste = 4.2 },
        protection = { sta = 1, armor = 0.05, defense = 1, dodge = 10, parry = 10, block = 6, blockValue = 0.4, str = 0.5, agi = 0.5,
            int = 0.4, sp = 0.5, spHoly = 0.5, spellHit = 4, hit = 4, mp5 = 1, dps = 2, health = 0.1, haste = 2, expertise = 3.6, armorPen = 1 },
        retribution = { str = 1, agi = 0.55, sta = 0.5, int = 0.35, spi = 0.15, armor = 0.02, ap = 0.5, crit = 9, hit = 9,
            sp = 0.3, spHoly = 0.3, mp5 = 1, dps = 7, hp5 = 0.5, health = 0.05, mana = 0.02, haste = 5.4, expertise = 8.1, armorPen = 2.7 },
    },
    HUNTER = {
        beastmastery = { agi = 1, rap = 0.45, ap = 0.5, crit = 10, hit = 10, rdps = 6.5, sta = 0.55, int = 0.35, spi = 0.2,
            str = 0.1, armor = 0.02, mp5 = 1.2, dps = 0.5, mana = 0.02, health = 0.05, haste = 7, expertise = 0.5, armorPen = 3 },
        marksmanship = { agi = 1, rap = 0.45, ap = 0.5, crit = 11, hit = 11, rdps = 7, sta = 0.5, int = 0.4, spi = 0.2,
            str = 0.1, armor = 0.02, mp5 = 1.2, dps = 0.5, mana = 0.02, health = 0.05, haste = 7.7, expertise = 0.5, armorPen = 3.3 },
        survival = { agi = 1.1, rap = 0.45, ap = 0.55, crit = 11, hit = 10, rdps = 6.5, sta = 0.55, int = 0.35, spi = 0.2,
            str = 0.15, armor = 0.02, mp5 = 1, dps = 1, mana = 0.02, health = 0.05, haste = 7.7, expertise = 1, armorPen = 3.3 },
    },
    ROGUE = {
        assassination = { agi = 1, str = 0.55, ap = 0.55, crit = 11, hit = 11, dps = 5.5, sta = 0.45, armor = 0.02, dodge = 2,
            rdps = 0.4, hp5 = 0.5, health = 0.05, spi = 0.05, haste = 6.6, expertise = 9.9, armorPen = 3.3 },
        combat = { agi = 1, str = 0.55, ap = 0.55, crit = 10, hit = 12, dps = 6, sta = 0.45, armor = 0.02, dodge = 2,
            rdps = 0.4, hp5 = 0.5, health = 0.05, spi = 0.05, haste = 6, expertise = 10.8, armorPen = 3 },
        subtlety = { agi = 1, str = 0.5, ap = 0.5, crit = 10, hit = 10, dps = 5.5, sta = 0.5, armor = 0.02, dodge = 2,
            rdps = 0.4, hp5 = 0.5, health = 0.05, spi = 0.05, haste = 6, expertise = 9, armorPen = 3 },
    },
    PRIEST = {
        discipline = { int = 1, spi = 0.8, heal = 0.55, sp = 0.45, mp5 = 2, sta = 0.5, spellCrit = 6, spellHit = 3, rdps = 2.5,
            armor = 0.005, mana = 0.06, health = 0.05, haste = 3.6 },
        holy = { int = 1, spi = 0.85, heal = 0.7, sp = 0.3, mp5 = 2.2, sta = 0.45, spellCrit = 6, rdps = 2, armor = 0.005,
            mana = 0.06, health = 0.05, haste = 3.6 },
        shadow = { int = 0.85, spi = 0.9, sta = 0.65, sp = 1, spShadow = 1, spellHit = 9, spellCrit = 3, mp5 = 1.8, rdps = 3,
            heal = 0.05, armor = 0.005, mana = 0.05, health = 0.06, haste = 4 },
    },
    SHAMAN = {
        elemental = { int = 1, sp = 0.9, spNature = 0.9, spFire = 0.3, spFrost = 0.2, spellCrit = 8, spellHit = 8, mp5 = 2,
            spi = 0.35, sta = 0.5, str = 0.2, agi = 0.15, armor = 0.01, dps = 1.5, mana = 0.06, health = 0.05, haste = 6.4 },
        enhancement = { str = 1, agi = 0.7, ap = 0.5, crit = 9, hit = 9, dps = 7, sta = 0.5, int = 0.35, spi = 0.15, armor = 0.02,
            mp5 = 1, sp = 0.15, spNature = 0.15, block = 0.3, health = 0.05, mana = 0.02, haste = 5.4, expertise = 8.1, armorPen = 2.7 },
        restoration = { int = 1, heal = 0.7, mp5 = 2.4, spi = 0.35, sta = 0.45, spellCrit = 6, sp = 0.1, armor = 0.005, dps = 0.5,
            mana = 0.06, health = 0.05, haste = 3.6 },
    },
    MAGE = {
        arcane = { int = 1, sp = 1.1, spArcane = 1.1, spFire = 0.4, spFrost = 0.4, spellCrit = 7, spellHit = 9, spi = 0.55,
            sta = 0.55, mp5 = 1.8, rdps = 1.5, armor = 0.005, mana = 0.07, health = 0.05, haste = 5.6 },
        fire = { int = 0.9, sp = 1.1, spFire = 1.1, spFrost = 0.2, spArcane = 0.2, spellCrit = 9, spellHit = 9, spi = 0.5,
            sta = 0.55, mp5 = 1.6, rdps = 1.5, armor = 0.005, mana = 0.06, health = 0.05, haste = 7.2 },
        frost = { int = 0.9, sp = 1.1, spFrost = 1.1, spFire = 0.2, spArcane = 0.2, spellCrit = 6, spellHit = 9, spi = 0.6,
            sta = 0.6, mp5 = 1.8, rdps = 1.5, armor = 0.005, mana = 0.06, health = 0.06, haste = 4.8 },
    },
    WARLOCK = {
        affliction = { sta = 0.8, int = 0.75, spi = 0.6, sp = 1, spShadow = 1, spFire = 0.2, spellHit = 9, spellCrit = 3,
            mp5 = 1, rdps = 2, armor = 0.005, health = 0.08, mana = 0.05, haste = 4 },
        demonology = { sta = 1, int = 0.75, spi = 0.55, sp = 0.85, spShadow = 0.85, spFire = 0.2, spellHit = 8, spellCrit = 3,
            mp5 = 1, rdps = 2, armor = 0.005, health = 0.1, mana = 0.05, haste = 4 },
        destruction = { sta = 0.7, int = 0.85, spi = 0.4, sp = 1, spShadow = 0.8, spFire = 0.6, spellHit = 9, spellCrit = 7,
            mp5 = 1, rdps = 2, armor = 0.005, health = 0.07, mana = 0.05, haste = 5.6 },
    },
    DRUID = {
        balance = { int = 1, sp = 0.9, spNature = 0.9, spArcane = 0.7, spellCrit = 6, spellHit = 8, spi = 0.5, sta = 0.5, mp5 = 2,
            heal = 0.1, armor = 0.005, mana = 0.06, health = 0.05, haste = 4.8 },
        -- dps: Polestar gives Feral 14x its attack power weight (Forever's forms hit with the weapon's DPS)
        feral = { str = 1, agi = 1, ap = 0.5, crit = 9, hit = 9, sta = 0.65, armor = 0.04, defense = 0.4, dodge = 6, int = 0.2,
            spi = 0.15, hp5 = 0.5, health = 0.07, haste = 5.4, expertise = 8.1, armorPen = 2.7, dps = 7 },
        restoration = { int = 1, heal = 0.7, spi = 0.65, mp5 = 2.2, sta = 0.45, spellCrit = 4, sp = 0.1, armor = 0.005,
            mana = 0.06, health = 0.05, haste = 2.4 },
    },
}
local DEFAULT = { WARRIOR = "arms", PALADIN = "retribution", HUNTER = "beastmastery", ROGUE = "combat", PRIEST = "shadow",
    SHAMAN = "enhancement", MAGE = "frost", WARLOCK = "affliction", DRUID = "feral" }

-- GetItemStats keys -> weight keys; ratings -> { keys, rating points per 1% }
local STAT = { ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", RESISTANCE0_NAME = "armor",
    ITEM_MOD_HEALTH_SHORT = "health", ITEM_MOD_MANA_SHORT = "mana", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    ITEM_MOD_HEALTH_REGEN_SHORT = "hp5", ITEM_MOD_HEALTH_REGENERATION_SHORT = "hp5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense", ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue" }
for school, key in pairs({ ARCANE = "spArcane", FIRE = "spFire", FROST = "spFrost", HOLY = "spHoly", NATURE = "spNature", SHADOW = "spShadow" }) do
    for _, suffix in ipairs({ "_SPELL_DAMAGE_DONE_SHORT", "_DAMAGE_SHORT", "_DAMAGE_DONE_SHORT" }) do STAT["ITEM_MOD_" .. school .. suffix] = key end
end
local RATING = {
    ITEM_MOD_CRIT_RATING_SHORT = { { "crit", "spellCrit" }, 14 }, ITEM_MOD_CRIT_MELEE_RATING_SHORT = { { "crit" }, 14 },
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = { { "crit" }, 14 }, ITEM_MOD_CRIT_SPELL_RATING_SHORT = { { "spellCrit" }, 14 },
    ITEM_MOD_HIT_RATING_SHORT = { { "hit", "spellHit" }, 10 }, ITEM_MOD_HIT_MELEE_RATING_SHORT = { { "hit" }, 10 },
    ITEM_MOD_HIT_RANGED_RATING_SHORT = { { "hit" }, 10 }, ITEM_MOD_HIT_SPELL_RATING_SHORT = { { "spellHit" }, 10 },
    ITEM_MOD_HASTE_RATING_SHORT = { { "haste" }, 10 }, ITEM_MOD_EXPERTISE_RATING_SHORT = { { "expertise" }, 10 },
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = { { "armorPen" }, 10 }, ITEM_MOD_DODGE_RATING_SHORT = { { "dodge" }, 12 },
    ITEM_MOD_PARRY_RATING_SHORT = { { "parry" }, 15 }, ITEM_MOD_BLOCK_RATING_SHORT = { { "block" }, 5 },
}

-- Armor (class 4) and weapon (class 2) subclasses each class can use. Mail at 40 for hunters and shamans, plate at
-- 40 for warriors and paladins, as in Classic.
local ARMOR = { WARRIOR = { 1, 2, 3, 6, plate = 4 }, PALADIN = { 1, 2, 3, 6, plate = 4 }, HUNTER = { 1, 2, mail = 3 },
    SHAMAN = { 1, 2, 6, mail = 3 }, ROGUE = { 1, 2 }, DRUID = { 1, 2 }, PRIEST = { 1 }, MAGE = { 1 }, WARLOCK = { 1 } }
local WEAPON = { -- 0/1 axe, 2 bow, 3 gun, 4/5 mace, 6 polearm, 7/8 sword, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }, ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
    SHAMAN = { 0, 1, 4, 5, 10, 13, 15 }, DRUID = { 4, 5, 10, 13, 15 }, PRIEST = { 4, 10, 15, 19 },
    MAGE = { 7, 10, 15, 19 }, WARLOCK = { 7, 10, 15, 19 } }

local SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 } }
local RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

local function has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end

function ns.CanUse(class, classID, subclassID, level)
    if classID == 4 then
        local a = ARMOR[class] or {}
        return subclassID == 0 or has(a, subclassID) or (level >= 40 and (a.mail == subclassID or a.plate == subclassID))
    elseif classID == 2 then
        return has(WEAPON[class], subclassID)
    end
    return false
end

-- Your spec's weight key and its name: the spec you play (the game's, as the options title bar shows it), else the
-- talent build the guide follows (chosen, or your class's usual leveling spec). "Beast Mastery" -> beastmastery,
-- "Feral Combat" -> feral.
function ns.RewardSpec(class)
    local b = ns.TalentBuild and ns.TalentBuild()
    for _, name in ipairs({ ns.LiveSpec and ns.LiveSpec() or false, b and b.spec or false }) do
        local key = name and name:lower():gsub("[^a-z]", ""):gsub("^feralcombat$", "feral")
        if key and W[class] and W[class][key] then return key, name end
    end
    return DEFAULT[class] or "arms"
end

local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
function ns.ItemScore(link, class, equipLoc, spec)
    if not link then return 0 end
    local w = (W[class] or W.WARRIOR)[spec or ns.RewardSpec(class)] or W.WARRIOR.arms
    local stats, schools = getStats(link) or {}, {}
    local score = 0
    for k, v in pairs(stats) do
        local key, rating = STAT[k], RATING[k]
        if key == "dps" then
            if RANGED[equipLoc] then score = score + v * (w.rdps or 0)
            else score = score + v * (w.dps or 0) * (equipLoc == "INVTYPE_WEAPONOFFHAND" and 0.5 or 1) end -- off-hand penalty
        elseif key and key:find("^sp%u") then schools[key] = math.max(schools[key] or 0, v) -- one school bonus, several spellings
        elseif key then score = score + v * (w[key] or 0)
        elseif rating then
            for _, to in ipairs(rating[1]) do score = score + v / rating[2] * (w[to] or 0) end
        elseif k == "ITEM_MOD_SPELL_POWER_SHORT" then score = score + v * ((w.sp or 0) + (w.heal or 0)) end -- damage and healing
    end
    for key, v in pairs(schools) do score = score + v * (w[key] or 0) end
    return score
end

-- What the reward would replace: for two-slot items the weaker one; a two-hander replaces main and off hand.
-- C_Item's first: Forever's client has no global GetItemInfo, and its GetItemInfoInstant errors
local function itemInfoInstant(link) return ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(link) end
local function itemInfo(link) return ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(link) end

local function equippedScore(class, equipLoc, spec)
    local slots = SLOTS[equipLoc]
    if not slots then return nil end
    local function at(slot)
        local link = GetInventoryItemLink("player", slot)
        local loc = link and select(4, itemInfoInstant(link))
        return ns.ItemScore(link, class, loc, spec)
    end
    if equipLoc == "INVTYPE_2HWEAPON" then return at(16) + at(17) end
    local worst
    for _, slot in ipairs(slots) do local s = at(slot); if not worst or s < worst then worst = s end end
    return worst
end

-- Which choice to take: the biggest upgrade (when upgrades are on), else the one that sells best (when vendor value
-- is on). Returns the index and why ("upgrade" / "sells best"); nil when neither applies or an item isn't loaded yet
-- (let the player choose rather than guess).
function ns.BestReward(n, upgrades, vendor)
    if upgrades == nil then upgrades = true end
    if vendor == nil then vendor = true end
    local _, class = UnitClass("player")
    local level, spec = UnitLevel("player"), ns.RewardSpec(class)
    local best, bestGain, priciest, bestPrice = nil, 0, nil, -1
    for i = 1, n do
        local link = GetQuestItemLink("choice", i)
        if not link or not itemInfo(link) then return nil end
        local price = select(11, itemInfo(link)) or 0
        if price > bestPrice then priciest, bestPrice = i, price end
        local _, _, _, equipLoc, _, classID, subclassID = itemInfoInstant(link)
        if SLOTS[equipLoc] and ns.CanUse(class, classID, subclassID, level) then
            local gain = ns.ItemScore(link, class, equipLoc, spec) - (equippedScore(class, equipLoc, spec) or 0)
            if gain > bestGain then best, bestGain = i, gain end
        end
    end
    if upgrades and best then return best, "upgrade" end
    if vendor then return priciest, "sells best" end
    return nil
end
