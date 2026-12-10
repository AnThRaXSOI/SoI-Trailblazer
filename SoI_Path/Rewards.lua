local _, ns = ...
-- Quest reward choice: the biggest upgrade over what you wear, for your class; if nothing is an upgrade, the one
-- that sells for the most. Used by auto turn-in (QuestAuto.lua). Items your class can't use are never picked.
-- shortcut: rough leveling stat weights per class and only the stats GetItemStats reports (no "Equip:" spell power);
-- good enough to tell an upgrade from vendor trash, not a theorycraft tool.

local W = { -- per point: Strength, Agility, Stamina, Intellect, Spirit, Armor, weapon DPS
    WARRIOR = { STR = 2, AGI = 1, STA = 1, INT = 0, SPI = 0.2, ARM = 0.02, DPS = 4 },
    PALADIN = { STR = 2, AGI = 0.8, STA = 1, INT = 0.8, SPI = 0.3, ARM = 0.02, DPS = 4 },
    HUNTER = { STR = 0.3, AGI = 2, STA = 1, INT = 0.6, SPI = 0.3, ARM = 0.01, DPS = 1.5, RANGED_DPS = 5 },
    ROGUE = { STR = 1, AGI = 2, STA = 1, INT = 0, SPI = 0.2, ARM = 0.01, DPS = 4 },
    PRIEST = { STR = 0, AGI = 0, STA = 1, INT = 1.5, SPI = 1, ARM = 0.005, DPS = 0.3 },
    SHAMAN = { STR = 1, AGI = 1, STA = 1, INT = 1, SPI = 0.5, ARM = 0.015, DPS = 3 },
    MAGE = { STR = 0, AGI = 0, STA = 1, INT = 1.5, SPI = 0.6, ARM = 0.005, DPS = 0.3 },
    WARLOCK = { STR = 0, AGI = 0, STA = 1.2, INT = 1.5, SPI = 0.6, ARM = 0.005, DPS = 0.3 },
    DRUID = { STR = 1, AGI = 1, STA = 1, INT = 1, SPI = 0.8, ARM = 0.01, DPS = 1.5 },
}
local STAT = { ITEM_MOD_STRENGTH_SHORT = "STR", ITEM_MOD_AGILITY_SHORT = "AGI", ITEM_MOD_STAMINA_SHORT = "STA",
    ITEM_MOD_INTELLECT_SHORT = "INT", ITEM_MOD_SPIRIT_SHORT = "SPI", RESISTANCE0_NAME = "ARM",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS" }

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

local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
function ns.ItemScore(link, class, equipLoc)
    if not link then return 0 end
    local w, score = W[class] or W.WARRIOR, 0
    for k, v in pairs(getStats(link) or {}) do
        local key = STAT[k]
        if key == "DPS" and w.RANGED_DPS and (equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT") then
            score = score + v * w.RANGED_DPS
        elseif key then score = score + v * (w[key] or 0) end
    end
    return score
end

-- What the reward would replace: for two-slot items the weaker one; a two-hander replaces main and off hand.
local function equippedScore(class, equipLoc)
    local slots = SLOTS[equipLoc]
    if not slots then return nil end
    local function at(slot)
        local link = GetInventoryItemLink("player", slot)
        local loc = link and select(4, GetItemInfoInstant(link))
        return ns.ItemScore(link, class, loc)
    end
    if equipLoc == "INVTYPE_2HWEAPON" then return at(16) + at(17) end
    local worst
    for _, slot in ipairs(slots) do local s = at(slot); if not worst or s < worst then worst = s end end
    return worst
end

-- Returns the choice index and why ("upgrade" / "sells best"), or nil when an item isn't loaded yet (let the
-- player choose rather than guess).
function ns.BestReward(n)
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    local best, bestGain, priciest, bestPrice = nil, 0, nil, -1
    for i = 1, n do
        local link = GetQuestItemLink("choice", i)
        if not link or not GetItemInfo(link) then return nil end
        local price = select(11, GetItemInfo(link)) or 0
        if price > bestPrice then priciest, bestPrice = i, price end
        local _, _, _, equipLoc, _, classID, subclassID = GetItemInfoInstant(link)
        if SLOTS[equipLoc] and ns.CanUse(class, classID, subclassID, level) then
            local gain = ns.ItemScore(link, class, equipLoc) - (equippedScore(class, equipLoc) or 0)
            if gain > bestGain then best, bestGain = i, gain end
        end
    end
    if best then return best, "upgrade" end
    return priciest, "sells best"
end
