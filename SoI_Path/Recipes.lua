local _, ns = ...
-- Which recipes you know. The game says it through IsPlayerSpell for a recipe's spell where it can, and through the
-- profession window: each time one opens (trade skills, and Enchanting's craft window) its recipe names are saved
-- per character. A profession step then says "Recipe known" or how to get the recipe (from the guide: trainer,
-- vendor, drop, quest), and a learn step is done once the recipe is known.

local function save(skill, names)
    local c = ns.Char()
    if not c then return end
    c.recipes = c.recipes or {}
    c.recipesSeen = c.recipesSeen or {}
    for _, n in ipairs(names) do c.recipes[n] = true end
    if skill then c.recipesSeen[skill] = true end
end

-- Which profession the window shows. The old call (GetTradeSkillLine) isn't on every client; the newer one, or failing
-- that the profession guide you follow when the window lists one of its recipes (else "seen" was never saved).
local function windowSkill(names)
    local s = GetTradeSkillLine and GetTradeSkillLine()
    if type(s) == "string" and s ~= "UNKNOWN" then return s end
    local info = C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    if type(info) == "table" and type(info.professionName) == "string" then return info.professionName end
    local g = ns.Guide()
    if g and g.kind == "profession" and g.steps then
        local listed = {}
        for _, n in ipairs(names) do listed[n] = true end
        for _, st in ipairs(g.steps) do
            if st[1] == "craft" and (listed[st.text or ""] or listed[st.recipe or ""]) then return st.skill or g.skill end
        end
    end
end

local function readTradeSkills()
    local names = {}
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then -- the newer API, where the client has it
        for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
            local info = C_TradeSkillUI.GetRecipeInfo(id)
            if info and info.learned and info.name then names[#names + 1] = info.name end
        end
    end
    for i = 1, (GetNumTradeSkills and GetNumTradeSkills() or 0) do
        local name, kind = GetTradeSkillInfo(i)
        if name and kind ~= "header" then names[#names + 1] = name end
    end
    save(windowSkill(names), names)
end

local function readCrafts() -- Enchanting (and Beast Training) use the craft window in Classic
    local names = {}
    for i = 1, (GetNumCrafts and GetNumCrafts() or 0) do
        local name, _, kind = GetCraftInfo(i)
        if name and kind ~= "header" then names[#names + 1] = name end
    end
    local skill = GetCraftDisplaySkillLine and GetCraftDisplaySkillLine()
    save(type(skill) == "string" and skill or windowSkill(names), names)
end

-- true / false, or nil when we can't tell (that profession's window was never opened and the spell check says no).
function ns.KnowsRecipe(s)
    if s.spell and IsPlayerSpell and IsPlayerSpell(s.spell) then return true end
    local c = ns.Char() or {}
    local known = c.recipes or {}
    if known[s.recipe or ""] or known[s.text or ""] then return true end
    if (c.recipesSeen or {})[s.skill or (ns.Guide() and ns.Guide().skill) or ""] then return false end
    return nil
end

-- Specialisations (Armorsmith / Weaponsmith, Gnomish / Goblin...): one choice per set of options (a Weaponsmith's master
-- smith is another). The one you've learned, else the one you picked on the Professions page, else nil.
local function groupKey(specs)
    local t = {}
    for i, sp in ipairs(specs or {}) do t[i] = sp end
    table.sort(t)
    return table.concat(t, ",")
end
function ns.ProfSpec(specs)
    for _, sp in ipairs(specs or {}) do
        if IsPlayerSpell and IsPlayerSpell(sp) then return sp, true end
    end
    local c = ns.Char()
    return c and c.profSpec and c.profSpec[groupKey(specs)] or nil, false
end
function ns.SetProfSpec(specs, spell)
    local c = ns.Char()
    if not c then return end
    c.profSpec = c.profSpec or {}
    c.profSpec[groupKey(specs)] = spell
    if ns.Refresh then ns.Refresh(true) end
end
-- The spell ids a spec step chooses between.
function ns.SpecIds(s)
    local ids, seen = {}, {}
    for _, o in ipairs(s.opts or {}) do if not seen[o[1]] then seen[o[1]] = true; ids[#ids + 1] = o[1] end end
    return ids
end

-- One line for a craft or learn step's card: known, or how to get it.
-- How to get it names who and where (the nearest of the step's trainers/vendors); the card's button sets the arrow there.
function ns.RecipeLine(s)
    local k = ns.KnowsRecipe(s)
    if k then return "|cff5ee38aRecipe known|r" end
    local p = s.at and ns.StepPlace(s, true)
    local at = p and ("|cffffffff%s|r, %s (%.1f, %.1f)"):format(p[1], p[2], p[4], p[5])
    local how
    if s.how then how = s.how .. (at and (": " .. at) or "")
    elseif s.learn == "trainer" then how = "Taught by your trainer" .. (at and (": " .. at) or "")
    elseif s.learn == "npc" then how = at and ("Taught by " .. at)
    elseif s.learn then how = at and ("Buy |cffffffff%s|r from %s"):format(s.learn, at) or ("Needs |cffffffff%s|r"):format(s.learn) end
    if k == false then return "|cffff6b6bRecipe not learned yet.|r" .. (how and (" " .. how .. ".") or "") end
    return how and ("Recipe: " .. how .. " |cff9e94b8(open your profession window once so the guide can check)|r") or nil
end

-- Where to get a craft or learn step's recipe ({npc, zone, uiMap, x, y}) while you don't know it; nil once known.
function ns.RecipePlace(s)
    if (s[1] ~= "craft" and s[1] ~= "learn") or not s.at or ns.KnowsRecipe(s) then return nil end
    return ns.StepPlace(s, true)
end

-- Learned with the profession window shut (a trainer, a recipe item): the game's "You have learned how to create a new
-- item: X." names it, else the saved list said "not learned" until the window opened again.
local LEARNED = {}
for _, fmt in ipairs({ ERR_LEARN_RECIPE_S or false, ERR_LEARN_SPELL_S or false }) do
    if type(fmt) == "string" then
        LEARNED[#LEARNED + 1] = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
end
local function learned(msg)
    for _, p in ipairs(LEARNED) do
        local name = type(msg) == "string" and msg:match(p)
        -- colours and links off (modern clients link the name: |Hspell:123|h[Name]|h), then the brackets
        if name then save(nil, { (name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("^%[(.*)%]$", "%1")) }); return true end
    end
end
ns.RecipeLearnedMessage = learned

local readPending = {}
local f = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE",
    "LEARNED_SPELL_IN_TAB", "NEW_RECIPE_LEARNED", "CHAT_MSG_SYSTEM" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(_, event, arg)
    if event == "CHAT_MSG_SYSTEM" and not learned(arg) then return end
    -- a spell or recipe learned (its id): saved by name. Forever's client has C_Spell.GetSpellName, not GetSpellInfo.
    if (event == "LEARNED_SPELL_IN_TAB" or event == "NEW_RECIPE_LEARNED") and type(arg) == "number" then
        local spellName = C_Spell and C_Spell.GetSpellName or GetSpellInfo
        local name = spellName and spellName(arg)
        if name then save(nil, { name }) end
    end
    -- a window's list is read once per burst (every craft fires its update events), and the guide refreshed with it
    local which = event:find("^CRAFT") and "craft" or event:find("^TRADE_SKILL") and "trade" or nil
    if which and event:find("_SHOW$") then -- opening the window: once, and it may close soon, so read it now
        if which == "craft" then readCrafts() else readTradeSkills() end
    elseif which then
        if readPending[which] then return end
        readPending[which] = true
        C_Timer.After(0.5, function()
            readPending[which] = nil
            if which == "craft" then readCrafts() else readTradeSkills() end
            if ns.Refresh and ns.Guide() and ns.Guide().kind == "profession" then ns.Refresh(true) end
        end)
        return
    end
    if ns.Refresh and ns.Guide() and ns.Guide().kind == "profession" then ns.Refresh(true) end
end)
