local _, ns = ...
-- SoI - Trailblazer: engine. Guides, step state, modes, quest chains.
ns.guides = {}

-- Leveling routes arrive as compact text and are unpacked only when your character needs them.
local KIND = { a = "accept", c = "complete", t = "turnin" }
function ns.UnpackRoute(g)
    if g.steps then return g end
    if g.lod and not g.src then -- Polestar's profession guides: their addon loads the first time one is needed
        local loadAddOn = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        local ok, why = loadAddOn("SoI_Path_Professions")
        if not g.src then
            print(("SoI: the profession guides need the SoI_Path_Professions addon (%s)."):format(tostring(why or ok)))
            g.steps = {}
            return g
        end
    end
    if g.src then -- a profession guide from SoI_Path_Professions: its steps are a Lua chunk, built on first use
        g.steps = assert((loadstring or load)(g.src))(g.AT); g.src, g.AT = nil, nil
        return g
    end
    local steps = {}
    for line in g.data:gmatch("[^\n]+") do
        local k = line:sub(1, 1)
        if KIND[k] then
            local id, map, x, y, lvl, t, new = line:match("^%a (%d+) (%d+) (-?[%d%.]+) (-?[%d%.]+) (%d+) (%d+)( ?n?)")
            steps[#steps + 1] = { KIND[k], tonumber(id), map = tonumber(map), x = tonumber(x), y = tonumber(y),
                lvl = tonumber(lvl), t = tonumber(t), new = new == " n" or nil,
                inside = line:match(" i=(.+)$"), -- the step happens inside this dungeon; the place is its entrance
                how = line:match(" h=(.+)$") } -- how to finish a quest whose objectives aren't on any map (made or bought)
        elseif k == "l" then
            local n, lvl, t, note = line:match("^l (%d+) (%d+) (%d+) (.*)")
            steps[#steps + 1] = { "level", tonumber(n), lvl = tonumber(lvl), t = tonumber(t), note = note }
        elseif k == "o" then
            local lvl, t, note = line:match("^o (%d+) (%d+) (.*)")
            steps[#steps + 1] = { "note", text = note, lvl = tonumber(lvl), t = tonumber(t) }
        elseif k == "g" or k == "b" then -- go to (flight path, fly, hearth) / set hearthstone
            local map, x, y, lvl, t, text = line:match("^%a (%d+) (-?[%d%.]+) (-?[%d%.]+) (%d+) (%d+) (.*)")
            steps[#steps + 1] = { k == "g" and "goto" or "bind", map = tonumber(map), x = tonumber(x), y = tonumber(y),
                lvl = tonumber(lvl), t = tonumber(t), text = text }
        elseif k == "p" and steps[#steps] then -- objective spawns for the step above; parsed only when shown (ns.Objectives)
            local s = steps[#steps]
            s.spots = s.spots or {}
            s.spots[#s.spots + 1] = line
        end
    end
    g.steps, g.data = steps, nil
    return g
end

-- Every race's routes are in the .toc, but only yours is kept; the rest (~1.2 MB of text) is never referenced
-- and gets garbage-collected. If the race isn't known yet at load, everything is kept.
-- Starter guides, like Zygor's "Tauren Starter (1-13)": every race of your faction gets its start zone as a guide of its
-- own (the first guide of that race's completionist route), so any character can level in another race's start zone.
-- Orc and Troll share Durotar, Dwarf and Gnome share Dun Morogh. Kept: ~150 steps each; the rest of the route is not.
local STARTER = { undead = "Undead", orc = "Orc & Troll", tauren = "Tauren", skyborne_h = "Skyborne",
    human = "Human", dwarf = "Dwarf & Gnome", nightelf = "Night Elf", skyborne_a = "Skyborne" }
local HORDE_ROUTE = { undead = true, orc = true, troll = true, tauren = true, skyborne_h = true }
-- A start zone from another race's route: only the route's first 600 lines are read (the longest start zone,
-- Skyborne's, is ~230 steps), and its first guide is kept as text like any guide, made into steps when it's followed.
-- Unpacking four whole routes (~4000 steps each) at every login to keep one zone of each was most of the load time.
local function registerStarter(g)
    local lines = {}
    for line in g.data:gmatch("[^\n]+") do lines[#lines + 1] = line; if #lines >= 600 then break end end
    local part = ns.UnpackRoute({ data = table.concat(lines, "\n") })
    local first = ns.Sections(part)[1]
    local keep, n = {}, 0
    for _, line in ipairs(lines) do -- every line but a "p" line (spots of the step above) is one step
        if line:sub(1, 1) ~= "p" then n = n + 1 end
        if n > first.to then break end
        if n >= first.from then keep[#keep + 1] = line end
    end
    ns.RegisterGuide({ kind = "starter", race = g.race, data = table.concat(keep, "\n"), map = first.map,
        name = ("%s Starter (%d-%d)"):format(STARTER[g.race], part.steps[first.from].lvl or 1, part.steps[first.to].lvl or 1) })
end

function ns.RegisterRoute(g)
    if g.mode == "completionist" and STARTER[g.race] and (HORDE_ROUTE[g.race] and "H" or "A") == ns.Faction() then
        registerStarter(g)
    end
    local _, _, race = ns.Me()
    if race ~= "" and g.race ~= race then return end
    g.kind = "leveling"
    g.to = tonumber(g.name:match("%-(%d+)$"))
    ns.RegisterGuide(g)
end

-- Quest-list guides (Data/Guides_<faction>.lua: events, reputations, dungeon quests) share names across categories
-- ("Darkmoon Faire" is an event and a reputation), so their category and faction join the id. Their steps stay as
-- text until you follow one or a page lists them (ns.UnpackRoute).
function ns.RegisterGuide(g)
    if g.kind == "list" then g.variant = g.category .. (g.faction and (":" .. g.faction) or "") end
    g.id = table.concat({ g.kind, g.name, g.mode or "", g.race or "", g.class or "", g.variant or "" }, ":")
    table.insert(ns.guides, g)
end

-- SoI_Path_Professions (load on demand) reaches the addon through the SoIPath global and hands each guide's steps to
-- its entry in Data/ProfessionIndex.lua.
SoIPath = ns
function ns.ProfessionSource(t)
    for _, g in ipairs(ns.guides) do
        if g.lod and g.variant == t.variant and not g.steps then g.src, g.AT = t.src, t.AT end
    end
end

local Q = C_QuestLog
local RACE_BIT = { Human = 1, Orc = 2, Dwarf = 4, NightElf = 8, Scourge = 16, Tauren = 32, Gnome = 64, Troll = 128, Goblin = 256 }
local ROUTE_RACE = { Human = "human", Orc = "orc", Dwarf = "dwarf", NightElf = "nightelf", Scourge = "undead", Tauren = "tauren",
    Gnome = "gnome", Troll = "troll" }
local SKY_A, SKY_H = 2 ^ 32, 2 ^ 33 -- Forever's Skyborne race bits, one per faction
local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local SYM = { HUMAN = 1, ORC = 2, DWARF = 4, NIGHT_ELF = 8, UNDEAD = 16, TAUREN = 32, GNOME = 64, TROLL = 128,
    GOBLIN = 256, SKYBORNE_ALLIANCE = SKY_A, SKYBORNE_HORDE = SKY_H,
    ALL_ALLIANCE = 77 + SKY_A, ALL_HORDE = 178 + SKY_H, NONE = 0, WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16,
    SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }

-- Masks come as numbers or as "raceIDs.ALL_HORDE-raceIDs.UNDEAD" strings from the data. 0 = anyone.
function ns.Mask(m)
    if type(m) == "number" then return m end -- doubles hold Skyborne's bits 32/33 exactly
    local total = 0
    for sign, name in tostring(m or ""):gmatch("([%+%-]?)%s*%a+IDs%.([%u_]+)") do
        total = total + (sign == "-" and -1 or 1) * (SYM[name] or 0)
    end
    return total
end

local function has(mask, bit) return mask == 0 or bit == 0 or (math.floor(mask / bit) % 2) == 1 end

-- raceBit, classBit, route race key ("undead", "skyborne_h", ...), class file in lower case
function ns.Me()
    local _, race = UnitRace("player")
    local _, class = UnitClass("player")
    race = race or ""
    local bit, key = RACE_BIT[race], ROUTE_RACE[race]
    if not bit and race:find("Skyborne") then
        local horde = UnitFactionGroup("player") == "Horde"
        bit, key = horde and SKY_H or SKY_A, horde and "skyborne_h" or "skyborne_a"
    end
    return bit or 0, CLASS_BIT[class] or 0, key or race:lower(), (class or ""):lower()
end

function ns.Eligible(id, raceBit, classBit)
    local q = ns.Q[id]
    if not q then return false end
    return has(ns.Mask(q[4]), raceBit) and has(ns.Mask(q[5]), classBit)
end

function ns.QuestName(id)
    return (ns.Q[id] and ns.Q[id][1]) or (Q.GetTitleForQuestID and Q.GetTitleForQuestID(id)) or ("Quest " .. id)
end

-- Objectives all done (ready to hand in). Classic clients may lack C_QuestLog.IsComplete; a missing function here
-- would throw on every complete step and stop the guide.
function ns.QuestComplete(id)
    if Q.IsComplete then return Q.IsComplete(id) and true or false end
    if IsQuestComplete then return IsQuestComplete(id) and true or false end
    local obj = ns.QuestProgress(id)
    for _, o in ipairs(obj) do if not o.done then return false end end
    return #obj > 0
end

-- Quests that need `id` done first (all of preAll, or the only entry of preAny), built once on first use.
local needs
-- Hand-ins this session: the completed flag can lag QUEST_TURNED_IN, and the follow-up's pickup must not look
-- unreachable in that gap.
local turnedIn = {}
local function had(id) return turnedIn[id] or Q.IsQuestFlaggedCompleted(id) or Q.IsOnQuest(id) end

-- Done as far as the guide is concerned: the game says so, or it can't be done any more because you have or did
-- its alternative / the quest a breadcrumb leads to (closedBy), or a follow-up that requires it is in your log or done.
function ns.QuestDone(id)
    if turnedIn[id] or Q.IsQuestFlaggedCompleted(id) then return true end
    if Q.IsOnQuest(id) then return false end
    local q = ns.Q[id]
    for _, other in ipairs(q and q[10] or {}) do if had(other) then return true end end
    if not needs then
        needs = {}
        local function add(p, nid) needs[p] = needs[p] or {}; table.insert(needs[p], nid) end
        for nid, nq in pairs(ns.Q) do
            for _, p in ipairs(nq[7]) do add(p, nid) end
            if #nq[6] == 1 then add(nq[6][1], nid) end -- "one of" with a single entry is required too
        end
    end
    for _, nid in ipairs(needs[id] or {}) do if had(nid) then return true end end
    return false
end

-- 0 = not started, 1 = in log, 2 = done
function ns.MyState(id)
    if ns.QuestDone(id) then return 2 end
    if Q.IsOnQuest(id) then return 1 end
    return 0
end

--[[ Where someone stands on the chain leading to quest `id`.
  state(id) -> 0/1/2 for that person. Returns status, nextID, stepsLeft:
  "done", "active" (has `id`), "pickup" (can take nextID now), "level" (nextID needs more level), "ineligible". ]]
function ns.ChainStatus(id, state, raceBit, classBit, level, depth)
    depth = (depth or 0) + 1
    if depth > 40 then return "ineligible" end -- guards against a loop in the data
    local q = ns.Q[id]
    if not q or not ns.Eligible(id, raceBit, classBit) then return "ineligible" end
    local s = state(id)
    if s == 2 then return "done", id, 0 end
    if s == 1 then return "active", id, 1 end
    for _, p in ipairs(q[7]) do -- every prerequisite in preAll
        local st, nxt, n = ns.ChainStatus(p, state, raceBit, classBit, level, depth)
        if st ~= "done" then
            if st == "ineligible" then return "ineligible" end
            return st, nxt, n + 1
        end
    end
    if #q[6] > 0 then -- at least one of preAny
        local best
        for _, p in ipairs(q[6]) do
            local st, nxt, n = ns.ChainStatus(p, state, raceBit, classBit, level, depth)
            if st == "done" then best = nil; break end
            if st ~= "ineligible" and (not best or n < best[3]) then best = { st, nxt, n } end
        end
        if best then return best[1], best[2], best[3] + 1 end
    end
    if (level or 99) < (q[3] or 0) then return "level", id, 1 end
    return "pickup", id, 1
end

-- Steps -----------------------------------------------------------------------
-- A complete step's objectives: { { name = "Mottled Boar", pts = { {x, y}, ... } }, ... } on the step's map.
function ns.Objectives(s)
    if not s.spots then return nil end
    if not s.obj then
        s.obj = {}
        for _, line in ipairs(s.spots) do
            local o = { pts = {} }
            for x, y in line:gmatch("(%d+%.?%d*),(%d+%.?%d*)") do o.pts[#o.pts + 1] = { tonumber(x), tonumber(y) } end
            o.name = line:match("[%d%.]+,[%d%.]+ (%D.*)$") or ""
            s.obj[#s.obj + 1] = o
        end
    end
    return s.obj
end

-- The quest log's objective lines for a quest you have: { { text = "Mottled Boar slain: 3/10", done = false }, ... }
function ns.QuestProgress(id)
    local out = {}
    if Q.GetQuestObjectives then
        for _, o in ipairs(Q.GetQuestObjectives(id) or {}) do out[#out + 1] = { text = o.text or "", done = o.finished } end
    elseif GetQuestLogIndexByID and GetNumQuestLeaderBoards then
        local idx = GetQuestLogIndexByID(id)
        for i = 1, (idx and idx > 0) and GetNumQuestLeaderBoards(idx) or 0 do
            local text, _, done = GetQuestLogLeaderBoard(i, idx)
            out[#out + 1] = { text = text or "", done = done }
        end
    end
    return out
end

-- Which of a step's objectives the quest log shows as finished (matched by name): { [objective] = true }
function ns.ObjectivesDone(s)
    local done = {}
    for _, p in ipairs(Q.IsOnQuest(s[2]) and ns.QuestProgress(s[2]) or {}) do
        for _, o in ipairs(ns.Objectives(s) or {}) do
            if p.done and o.name ~= "" and p.text:find(o.name, 1, true) then done[o] = true end
        end
    end
    return done
end

-- Where to go for a complete step (ns.Tick asks once a second). Like Zygor's hunting areas: on the way, the arrow
-- holds one spot (the nearest spawn of an objective you haven't finished, matched by name against the quest log) until
-- you get there; once you're within AREA of any open spot you're in the hunting area and the arrow stops steering
-- (the map and minimap dots show the spawns). It only points again when you're LEAVE away from every open spot.
-- The gap between AREA and LEAVE stops it flipping at the edge. Falls back to the step's own spot.
-- Returns map, x, y, objective name, inArea.
-- Radii in yards, the same in every zone (map percent made Feralas' area ~400 yards wide: you were "in the area" of the
-- Woodpaw camp from Camp Mojache's inn); map percent only where the client can't say how big the map is.
local AREA, LEAVE = 150, 225 -- yards
local AREA_PCT, LEAVE_PCT = 6, 9
local mapYards = {} -- uiMap -> { yards per map % across, down } or false
local function yardsPerPct(map)
    if mapYards[map] == nil then
        mapYards[map] = false
        if C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local c1, a = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
            local c2, b = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(1, 1))
            if c1 and c1 == c2 and a and b and a.x ~= b.x and a.y ~= b.y then -- world y runs across a map, world x down it
                mapYards[map] = { math.abs(b.y - a.y) / 100, math.abs(b.x - a.x) / 100 }
            end
        end
    end
    return mapYards[map] or nil
end
ns.MapYards = yardsPerPct
function ns.ObjectiveTarget(s)
    local groups = ns.Objectives(s)
    if not groups then return s.map, s.x, s.y end
    local finished = ns.ObjectivesDone(s)
    local pos = C_Map.GetPlayerMapPosition(s.map, "player")
    local px, py
    if pos then px, py = pos:GetXY(); px, py = px * 100, py * 100 end
    local ypp = yardsPerPct(s.map)
    local area, leave = ypp and AREA or AREA_PCT, ypp and LEAVE or LEAVE_PCT
    local function d2(pt) -- squared distance, in yards when the map's size is known
        if not px then return 0 end
        local dx, dy = pt[1] - px, pt[2] - py
        if ypp then dx, dy = dx * ypp[1], dy * ypp[2] end
        return dx * dx + dy * dy
    end
    local best, bestD, bestO
    for _, o in ipairs(groups) do
        if not finished[o] then
            for _, pt in ipairs(o.pts) do
                if not bestD or d2(pt) < bestD then best, bestD, bestO = pt, d2(pt), o end
            end
        end
    end
    if not best then s.cur, s.inArea = nil, nil; return s.map, s.x, s.y end
    if px then s.inArea = bestD < (s.inArea and leave or area) ^ 2 end
    -- keep the spot you're heading for (or hunting around) until its objective is done; a new one after you leave
    local keep = s.cur and not finished[s.curGroup] and (s.inArea or s.wasInArea == s.inArea)
    if not keep then s.cur, s.curGroup = best, bestO end
    s.wasInArea = s.inArea
    return s.map, s.cur[1], s.cur[2], s.curGroup.name, s.inArea
end

local function distance(s)
    local pos = C_Map.GetPlayerMapPosition(s.map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    return math.sqrt((x - s.x / 100) ^ 2 + (y - s.y / 100) ^ 2)
end

-- Profession skill: rank and cap by skill line name. Forever uses C_SkillInfo; Classic the globals.
function ns.Skill(name)
    if C_SkillInfo and C_SkillInfo.GetNumSkillLines then
        for i = 1, C_SkillInfo.GetNumSkillLines() do
            local l = C_SkillInfo.GetSkillLineInfo(i)
            if l and l.name == name then return l.rank or l.skillRank or 0, l.maxRank or l.skillMaxRank or l.rank or 0 end
        end
    elseif GetNumSkillLines then
        for i = 1, GetNumSkillLines() do
            local n, header, _, rank, _, _, max = GetSkillLineInfo(i)
            if n == name and not header then return rank or 0, max or rank or 0 end
        end
    end
    return 0, 0
end

function ns.ItemCount(id)
    return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
end

-- The bank can only be read while it's open, so each visit saves what it holds (SoIPathCharDB.bank, item id -> count);
-- ns.BankCount answers from that between visits. 0 before the first visit.
local function bankBags()
    local first = (NUM_BAG_SLOTS or 4) + 1
    local t = { BANK_CONTAINER or -1 }
    for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do t[#t + 1] = b end
    return t
end
local function saveBank()
    if not (SoIPathCharDB and C_Container) then return end
    local bank = {}
    for _, b in ipairs(bankBags()) do
        for slot = 1, C_Container.GetContainerNumSlots(b) or 0 do
            local info = C_Container.GetContainerItemInfo(b, slot)
            if info and info.itemID then bank[info.itemID] = (bank[info.itemID] or 0) + (info.stackCount or 1) end
        end
    end
    SoIPathCharDB.bank = bank
end

function ns.BankCount(id)
    local bank = SoIPathCharDB and SoIPathCharDB.bank
    return bank and bank[id] or 0
end

function ns.Faction() return UnitFactionGroup("player") == "Alliance" and "A" or "H" end

-- Your position in world coordinates (x, y, continent), through the same map conversion as every target
-- (GetWorldPosFromMapPos) so the two always agree; nil in instances or before the map is known. UnitPosition's axis
-- order caused two arrow bugs, so it is no longer used.
-- Asked by the arrow, the minimap pin, the path line and the dots several times a second; each answer costs the client
-- two new vectors, so one answer serves every caller for 30 ms.
local whereAt, wx, wy, wc = -1, nil, nil, nil
function ns.PlayerWorld()
    local now = GetTime()
    if now - whereAt < 0.03 then return wx, wy, wc end
    whereAt, wx, wy, wc = now, nil, nil, nil
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not (pos and C_Map.GetWorldPosFromMapPos) then return nil end
    local cont, w = C_Map.GetWorldPosFromMapPos(map, pos)
    if cont and w then wx, wy, wc = w.x, w.y, cont; return wx, wy, wc end
end
function ns.PlayerWorldFresh() whereAt = -1 end -- tests and teleports: ask the client again now

-- Where a profession step happens for your faction: {npc, zone, uiMap, x, y}
-- Where a step's NPC is in world coordinates {continent, x, y}, worked out once per place; false if the map can't be placed.
local function worldOf(p)
    if p.w == nil and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local cont, pos = C_Map.GetWorldPosFromMapPos(p[3], CreateVector2D(p[4] / 100, p[5] / 100))
        p.w = cont and pos and { cont, pos.x, pos.y } or false
    end
    return p.w
end

-- Crafts still to make on a craft step ("about N crafts"): skill points left times the guide's crafts per point.
function ns.CraftCount(g, s)
    local rank = ns.Skill(s.skill or g.skill)
    return math.max(0, math.ceil(((s.to or rank) - rank) * (g.perPoint or 1.25)))
end

-- A craft step whose materials you catch (Cooking with Fishing): "recipe" until you know it (or can't tell yet), then
-- "fish" while you're short of fish for the crafts left, then "cook".
function ns.CraftPhase(s, g)
    if not s.fish then return nil end
    if not (ns.KnowsRecipe and ns.KnowsRecipe(s) == true) then return "recipe" end
    local crafts = ns.CraftCount(g or ns.current, s)
    for _, m in ipairs(s.mats or {}) do if ns.ItemCount(m[1]) < crafts * m[2] then return "fish" end end
    return "cook"
end

-- The nearest of a step's trainers/vendors for your faction: same continent first, then straight-line distance.
-- A fish-to-cook step points at the fishing water while you need fish, and nowhere once you have them.
function ns.StepPlace(s, recipe)
    local phase = not recipe and s[1] == "craft" and ns.CraftPhase(s)
    if phase == "cook" then return nil end
    if phase == "fish" then s = { at = s.fishAt } end
    if s[1] == "spec" and ns.ProfSpec then -- picked: that specialisation's trainer
        local chosen, fac = ns.ProfSpec(ns.SpecIds(s)), ns.Faction()
        for _, o in ipairs(s.opts or {}) do
            if o[1] == chosen and o[9]:find(fac, 1, true) then return { o[3], o[4], o[5], o[6], o[7] } end
        end
    end
    local list = s.at and s.at[ns.Faction()]
    if not list or #list < 2 then return list and list[1] end
    local px, py, cont = ns.PlayerWorld()
    local best, bestD = list[1], math.huge
    for _, p in ipairs(list) do
        local w = px and worldOf(p)
        local d = w and w[1] == cont and (w[2] - px) ^ 2 + (w[3] - py) ^ 2
        if d and d < bestD then best, bestD = p, d end
    end
    return best
end

function ns.IsDone(s, g)
    local t, id = s[1], s[2]
    g = g or ns.current
    if g and g.kind == "profession" then
        -- Polestar's conditions: the other faction's step, another specialisation's steps, or a spell you already know
        -- (that specialisation learned) count as done, so the guide passes them and the step list leaves them out
        if s.fac and s.fac ~= ns.Faction() then return true end
        if s.unless and IsPlayerSpell then
            for _, sp in ipairs(s.unless) do if IsPlayerSpell(sp) then return true end end
        end
        if s.spec and ns.ProfSpec and ns.ProfSpec(s.specs) ~= s.spec then return true end
        if t == "spec" then return ns.ProfSpec ~= nil and ns.ProfSpec(ns.SpecIds(s)) ~= nil end
        -- a pair guide (Herbalism + Alchemy) names each step's own skill
        local rank, max = ns.Skill(s.skill or g.skill)
        -- a step missing its number waits for Done rather than erroring (an error here stopped switching guides)
        if t == "train" then return s.cap ~= nil and (max >= s.cap or rank >= s.cap) end
        -- no skill target: done past the skill its product is still needed to (grinding stones for later recipes), else
        -- once made (Camping kits)
        if t == "craft" and not s.to then return (s.need ~= nil and rank >= s.need) or (s.made ~= nil and ns.ItemCount(s.made) >= (s.count or 1)) end
        if t == "craft" or t == "fish" or t == "skill" then return s.to ~= nil and rank >= s.to end
        if s.need and rank >= s.need then return true end -- materials and recipes for a craft you've already passed
        if t == "buy" then
            return ns.ItemCount(s.item) >= (s.count or 1) or (s.cap and max >= s.cap) or (C_Item and C_Item.IsEquippedItem or IsEquippedItem or function() end)(s.item) or false
        end
        if t == "collect" then return ns.ItemCount(s.item) >= (s.count or 1) end
        if t == "learn" then return ns.KnowsRecipe and ns.KnowsRecipe(s) == true or false end
        if t == "use" then -- a recipe item: done once it was in your bags and now isn't (learned)
            if ns.ItemCount(s.item) > 0 then s.had = true end
            return s.had == true and ns.ItemCount(s.item) == 0
        end
        if t == "note" then return s.cap ~= nil and max >= s.cap end
        if t ~= "level" and t ~= "goto" and t ~= "accept" and t ~= "complete" and t ~= "turnin" then return false end
    end
    if t == "classtrain" then return ((ns.Char() or {}).trainedAt or 0) >= s.lvl end
    if t == "accept" then return Q.IsOnQuest(id) or ns.QuestDone(id)
    elseif t == "complete" then return ns.QuestDone(id) or (Q.IsOnQuest(id) and ns.QuestComplete(id))
    elseif t == "turnin" then return ns.QuestDone(id)
    elseif t == "level" then return UnitLevel("player") >= id
    elseif t == "goto" then local d = distance(s); return d ~= nil and d < 0.015
    elseif t == "bind" then -- done once your bind location changes while this step is up
        local now = GetBindLocation and GetBindLocation()
        if s.boundWas == nil then s.boundWas = now or false end
        return now ~= nil and now ~= s.boundWas
    end
    return false
end

ns.VERB = { classtrain = "Train", accept = "Accept", complete = "In progress:", turnin = "Turn in", level = "Reach level", ["goto"] = "Go to", note = "",
    train = "Train", craft = "Craft", fish = "Fish", buy = "Buy", collect = "Get", learn = "Learn", use = "Use", skill = "", spec = "" }
ns.VERB_COLOR = { classtrain = "9ab4ff", accept = "ffd166", complete = "ff9e5e", turnin = "5ee38a", level = "9ab4ff", ["goto"] = "9ab4ff", note = "ffffff",
    train = "9ab4ff", craft = "ff9e5e", fish = "c9a8ff", buy = "ffd166", collect = "ffd166", learn = "9ab4ff", use = "9ab4ff", skill = "c9a8ff", spec = "c9a8ff" }

-- A step inside a dungeon says so after its title (Accept X (inside Blackrock Depths)); see ns.StepTitle.
local function insideTag(s) return s.inside and (" |cff9e94b8(inside %s)|r"):format(s.inside) or "" end

local function baseTitle(s)
    local c = ns.VERB_COLOR[s[1]] or "ffffff"
    if s[1] == "craft" then return ("|cff%sCraft|r %s%s"):format(c, s.text, s.to and (" |cff9e94b8until %d|r"):format(s.to) or "") end
    if s[1] == "skill" then return ("%s |cff9e94b8until %d|r"):format(s.text, s.to) end
    if s[1] == "collect" then
        return ("|cff%sGet|r %d %s%s"):format(c, s.count or 1, s.text, s.ah and " |cff9e94b8(gather, or the Auction House)|r" or "")
    end
    if s[1] == "learn" or s[1] == "use" then return ("|cff%s%s|r %s"):format(c, ns.VERB[s[1]], s.text) end
    if s[1] == "buy" and s.count then return ("|cff%sBuy|r %d %s"):format(c, s.count, s.text) end
    if s[1] == "fish" then return ("|cff%sFish|r until skill %d"):format(c, s.to) end
    if s[1] == "classtrain" then return ("|cff%sTrain|r your level %d spells"):format(c, s.lvl) end
    if s[1] == "train" or s[1] == "buy" then return ("|cff%s%s|r %s"):format(c, ns.VERB[s[1]], s.text) end
    if s.text then return s.text end
    local name = s[1] == "level" and tostring(s[2]) or (s[2] and ns.QuestName(s[2])) or ""
    return ("|cff%s%s|r %s"):format(ns.VERB_COLOR[s[1]] or "ffffff", ns.VERB[s[1]] or s[1], name)
end

function ns.StepTitle(s) return baseTitle(s) .. insideTag(s) end

-- Who takes the quest back (Quests.lua field 12), or nil.
function ns.TurnInNpc(id) return ns.Q[id] and ns.Q[id][12] end

-- The NPC to talk to for a pickup or hand-in step, or nil (objectives, item-started quests).
function ns.StepNpc(s)
    if s[1] == "turnin" then return ns.TurnInNpc(s[2]) end
    local p = s[1] == "accept" and ns.Q[s[2]] and ns.Q[s[2]][8]
    return p and p[1] ~= "item" and p[1] or nil
end

function ns.StepWhere(s)
    if s[1] == "level" then return s.note or "" end
    if s.inside then
        local zone = s.map and C_Map.GetMapInfo(s.map)
        return ("Inside %s · entrance: %s %.1f, %.1f"):format(s.inside, zone and zone.name or "", s.x, s.y)
    end
    if s[1] == "fish" or s[1] == "note" then -- the nearest spot (a fish school, Nat Pagle), when the step has one
        local p = s.at and ns.StepPlace(s)
        local spot = p and ("%s, %s · %.1f, %.1f"):format(p[1], p[2], p[4], p[5])
        if s[1] == "note" then return spot or "" end
        return spot and (s.text .. "\n" .. spot) or s.text
    end
    if (s[1] == "learn" or s[1] == "use") and not s.at then return s.how or "" end
    local phase = s[1] == "craft" and ns.CraftPhase(s)
    if phase == "cook" then return "You have the fish: cook them at any campfire or cooking fire." end
    if phase == "fish" then
        local p = ns.StepPlace(s)
        local name = p and (p[1]:find("^Fishing water") and p[1] or ("the water by " .. p[1]))
        return s.fish .. (p and ("\nNearest: %s, %s · %.1f, %.1f"):format(name, p[2], p[4], p[5]) or "")
    end
    if s.at then
        local p = ns.StepPlace(s)
        local learn = s[1] == "craft" and (s.learn == "trainer" and "Learn from your trainer: " or s.learn == "npc" and "Learn from: " or "Recipe from: ") or ""
        return p and ("%s%s, %s · %.1f, %.1f"):format(learn, p[1], p[2], p[4], p[5]) or ""
    end
    local p = s[2] and ns.Q[s[2]] and ns.Q[s[2]][8]
    local zone = s.map and C_Map.GetMapInfo(s.map)
    zone = zone and zone.name or ""
    if s[1] == "accept" and p and p[1] ~= "item" then return ("%s, %s · %.1f, %.1f"):format(p[1], zone, s.x, s.y) end
    local npc = s[1] == "turnin" and ns.TurnInNpc(s[2])
    if npc and s.x then return ("%s, %s · %.1f, %.1f"):format(npc, zone, s.x, s.y) end
    return s.x and ("%s · %.1f, %.1f"):format(zone, s.x, s.y) or ""
end

-- Step groups, like RestedXP/Zygor steps: consecutive pickups/hand-ins at one NPC (within 1% of the map), or
-- consecutive objective steps in one area (within 8%), shown as one step with a goal line each. At most 6 goals.
-- Progress stays per step; groups are only how the window shows them. Returns groups ({from, to}) and step -> group.
local GROUPED = { accept = "npc", turnin = "npc", complete = "obj" }
function ns.Groups(g)
    if g.groups then return g.groups, g.groupOf end
    local groups, of, cur = {}, {}, nil
    for i, s in ipairs(g.steps) do
        local p = cur and g.steps[cur.to]
        local kind = GROUPED[s[1]]
        local near = kind and p and kind == GROUPED[p[1]] and s.map == p.map and s.x and p.x and cur.to - cur.from < 5
            and (s.x - p.x) ^ 2 + (s.y - p.y) ^ 2 < (kind == "obj" and 64 or 1)
        if near then cur.to = i else cur = { from = i, to = i }; groups[#groups + 1] = cur end
        of[i] = #groups
    end
    g.groups, g.groupOf = groups, of
    return groups, of
end

-- Route sections = guides, cut by zone like Zygor's ("Durotar (1-10)"): a guide is one stay in a zone. Fly, hearth and
-- bind steps belong to the zone they take you to (the next quest step's). A stay shorter than GUIDE_MIN quest steps
-- joins a neighbour: between two stays in one zone it joins that zone (A b A -> A), else the guide before it. Where the
-- route tours several zones in a row (late flights) a guide still holds more than one zone, and its name lists them.
-- { { from, to, map = main zone, maps = { zones with a quarter or more of its quest steps, most first } }, ... }
local GUIDE_MIN = 8
local QUEST_STEP = { accept = true, complete = true, turnin = true }
function ns.Sections(g)
    if g.sections then return g.sections end
    local steps, zone, nxt = g.steps, {}, nil
    for i = #steps, 1, -1 do
        local st = steps[i]
        if QUEST_STEP[st[1]] and st.map then nxt = st.map end
        zone[i] = QUEST_STEP[st[1]] and st.map or nxt
    end
    for i = 1, #steps do zone[i] = zone[i] or zone[i - 1] or 0 end
    local out = {}
    for i = 1, #steps do
        local last = out[#out]
        if last and last.z == zone[i] then last.to = i else out[#out + 1] = { z = zone[i], from = i, to = i } end
    end
    local function quests(sec)
        local n = 0
        for i = sec.from, sec.to do if QUEST_STEP[steps[i][1]] then n = n + 1 end end
        return n
    end
    local k = 1
    while k <= #out do
        if #out > 1 and quests(out[k]) < GUIDE_MIN then
            if k > 1 and k < #out and out[k - 1].z == out[k + 1].z then
                out[k - 1].to = out[k + 1].to; table.remove(out, k + 1); table.remove(out, k)
            elseif k > 1 then out[k - 1].to = out[k].to; table.remove(out, k)
            else out[2].from = 1; table.remove(out, 1) end
            k = math.max(1, k - 1)
        else k = k + 1 end
    end
    for _, sec in ipairs(out) do
        local count, maps, total = {}, {}, 0
        for i = sec.from, sec.to do
            local m = QUEST_STEP[steps[i][1]] and steps[i].map
            if m then
                if not count[m] then maps[#maps + 1] = m end
                count[m], total = (count[m] or 0) + 1, total + 1
            end
        end
        table.sort(maps, function(a, b) return count[a] > count[b] end)
        for n = #maps, 2, -1 do if count[maps[n]] < total / 4 then table.remove(maps, n) end end
        sec.maps, sec.map, sec.z = maps, maps[1], nil
    end
    g.sections = out
    return out
end

function ns.SectionAt(g, i)
    for n, sec in ipairs(ns.Sections(g)) do if i <= sec.to then return sec, n end end
end

-- How far you are in a part of the route: quests handed in of its quests, and steps behind you of its steps.
function ns.SectionProgress(g, sec)
    local done, total, at = 0, 0, ns.GuideStep(g)
    for j = sec.from, sec.to do
        local s = g.steps[j]
        if s[1] == "turnin" then
            total = total + 1
            if ns.QuestDone(s[2]) then done = done + 1 end
        end
    end
    local steps = sec.to - sec.from + 1
    return done, total, math.max(0, math.min(steps, at - sec.from)), steps
end

-- "Durotar", or the zones a touring guide holds: "Un'Goro Crater, Silithus & Felwood" (at most 3).
function ns.SectionName(sec)
    local names = {}
    for n = 1, math.min(3, sec and sec.maps and #sec.maps or 0) do
        local info = C_Map.GetMapInfo(sec.maps[n])
        names[#names + 1] = info and info.name
    end
    if #names == 0 then return "Grinding" end
    local lastName = table.remove(names)
    return #names > 0 and (table.concat(names, ", ") .. " & " .. lastName) or lastName
end

-- Current guide ---------------------------------------------------------------
-- The window follows one guide at a time (your leveling route or a profession). Each guide keeps its own progress.
local char
ns.callbacks = {}
function ns.OnChange(fn) table.insert(ns.callbacks, fn) end
local function changed() for _, fn in ipairs(ns.callbacks) do fn() end end

-- Progress is a step number, so it is only valid for the exact route it was saved on: a regenerated route (addon
-- update) moves every step. sig catches that and starts over from your level; done steps skip themselves.
local function progress(g)
    local sig = g.kind == "leveling" and (#g.steps .. ":" .. (g.estimate or 0)) or nil
    if not char.progress[g.id] or char.progress[g.id].sig ~= sig then
        local start = 1
        if g.kind == "leveling" then -- joining mid-level: start where the route expects your level
            local lvl = UnitLevel("player")
            while g.steps[start] and (g.steps[start].lvl or 1) < lvl do start = start + 1 end
        end
        char.progress[g.id] = { step = start, skipped = {}, sig = sig }
    end
    return char.progress[g.id]
end

function ns.Char() return char end
function ns.ResetProgress(g) char.progress[g.id] = nil end

function ns.Guide() return ns.current end

-- Guides end, like Zygor's and RestedXP's: the leveling route is followed one section (guide) at a time. Reaching the
-- end of the section you're in stops the guide (no step, no arrow) until you pick where to go next (ns.NextGuides),
-- instead of running on into the next 2,500 steps. p.sec = the section you're following.
function ns.GuideEnded(g)
    if not (g and g.kind == "leveling") then return false end
    local p = progress(g)
    if not g.steps[p.step] then return false end -- the whole route is done: its own card
    local _, n = ns.SectionAt(g, p.step)
    if not p.sec then p.sec = n end -- older saves and a fresh start: the section you're in
    return n > p.sec, p.sec
end

-- Where to go after a guide: { { text, detail, fn }, ... }. Route guides you still have quests in that fit your level
-- (the next one first, then the closest in level), then zones with open quests for your level, at most MAX_NEXT.
local MAX_NEXT = 5
function ns.NextGuides(g)
    local out, lvl = {}, UnitLevel("player")
    local _, cur = ns.GuideEnded(g)
    local cands = {}
    for n, sec in ipairs(ns.Sections(g)) do
        local a, b, open = g.steps[sec.from].lvl or 1, g.steps[sec.to].lvl or 1, 0
        for j = sec.from, sec.to do
            local st = g.steps[j]
            if st[1] == "turnin" and not ns.QuestDone(st[2]) then open = open + 1 end
        end
        if n ~= cur and open > 0 and a <= lvl + 1 and b >= lvl - 2 then
            cands[#cands + 1] = { n = n, sec = sec, a = a, b = b, open = open, next = n == (cur or 0) + 1 }
        end
    end
    table.sort(cands, function(x, y)
        if x.next ~= y.next then return x.next end
        if math.abs(x.a - lvl) ~= math.abs(y.a - lvl) then return math.abs(x.a - lvl) < math.abs(y.a - lvl) end
        return x.n < y.n
    end)
    for k = 1, math.min(3, #cands) do
        local c = cands[k]
        out[#out + 1] = { ("%s (%d-%d)"):format(ns.SectionName(c.sec), c.a, c.b),
            (c.next and "next on your route · " or "") .. ("%d quest%s"):format(c.open, c.open == 1 and "" or "s"),
            function() ns.JumpTo(g, c.sec.from) end }
    end
    for _, z in ipairs(ns.OpenZones and ns.OpenZones() or {}) do
        if #out >= MAX_NEXT then break end
        if z.hi >= lvl - 2 and z.lo <= lvl + 1 then
            out[#out + 1] = { z.name .. " (zone)", ("%d open quests, %d-%d"):format(z.quests, z.lo, z.hi),
                function() local zg = ns.ZoneGuide(z.map); ns.ResetProgress(zg); ns.Follow(zg) end }
        end
    end
    return out
end

function ns.Step()
    if not ns.current or ns.GuideEnded(ns.current) then return nil end
    return ns.current.steps[progress(ns.current).step]
end
function ns.StepIndex() return (char and ns.current) and progress(ns.current).step or 1 end
function ns.GuideStep(g) return char and progress(g).step or 1 end -- before login (another addon resizing the window): 1

-- Your race's route for a mode, as steps. ns.LevelingEntry gives it without making steps (pages that only count or
-- compare it: the other mode's route is ~4400 steps, ~1.4 MB, if made just to be counted).
function ns.LevelingEntry(mode)
    local _, _, race, class = ns.Me()
    for _, g in ipairs(ns.guides) do
        if g.kind == "leveling" and g.mode == (mode or ns.Mode()) and g.race == race and (not g.class or g.class == class) then
            return g
        end
    end
end
function ns.LevelingGuide(mode)
    local g = ns.LevelingEntry(mode)
    return g and ns.UnpackRoute(g)
end

-- A guide's step count, made or still text (every line but a "p" line is a step).
function ns.StepCount(g)
    if g.steps then return #g.steps end
    local _, n = ("\n" .. (g.data or "")):gsub("\n[^p\n]", "")
    return n
end

function ns.RouteEnd(g) return g.to or g.steps[#g.steps].lvl or 60 end

-- The route to follow right now: yours for this mode, unless you've outleveled it.
function ns.RouteFor(mode)
    local g = ns.LevelingGuide(mode)
    -- completionist keeps going at 60 while it has quests left (it does them all, not only those to 60)
    if g and (UnitLevel("player") < ns.RouteEnd(g) or (g.mode == "completionist" and ns.GuideStep(g) <= #(g.steps or {}))) then return g end
end

-- What to do when no route fits: dungeons whose quests sit near your level, and class quests open now.
function ns.Recommend(lvl)
    local raceBit, classBit = ns.Me()
    local out = { dungeons = {}, class = 0 }
    for _, d in ipairs(ns.Dungeons or {}) do
        local levels = {}
        for _, id in ipairs(d.quests) do
            if ns.Eligible(id, raceBit, classBit) and ns.MyState(id) ~= 2 then levels[#levels + 1] = ns.Q[id][2] end
        end
        if #levels >= 2 then -- a single leftover quest isn't worth recommending a dungeon run for
            table.sort(levels)
            local mid = levels[math.ceil(#levels / 2)]
            if math.abs(mid - lvl) <= 4 then out.dungeons[#out.dungeons + 1] = { d = d, level = mid } end
        end
    end
    table.sort(out.dungeons, function(a, b) return math.abs(a.level - lvl) < math.abs(b.level - lvl) end)
    while #out.dungeons > 3 do table.remove(out.dungeons) end
    local _, _, _, class = ns.Me()
    for _, id in ipairs(ns.ClassQuests and ns.ClassQuests[class:upper()] or {}) do
        local st = ns.ChainStatus(id, ns.MyState, raceBit, classBit, lvl)
        if (st == "pickup" or st == "active") and (ns.Q[id][2] or 0) <= lvl + 2 then out.class = out.class + 1 end
    end
    return out
end

local lastWaypoint -- the arrow's last target, so it's only set again when it changes
-- A guide's name for menus and the window title. Forever's new factions have no name in our data: the game's.
function ns.GuideTitle(g)
    if g.faction and g.name == "Reputation" then
        local name = GetFactionInfoByID and GetFactionInfoByID(g.faction)
        if not name and C_Reputation and C_Reputation.GetFactionDataByID then
            local d = C_Reputation.GetFactionDataByID(g.faction)
            name = d and d.name
        end
        if type(name) == "string" and name ~= "" then g.name = name else return ("Faction %d"):format(g.faction) end
    end
    return g.name
end

-- A guide you just picked whose every step is done or not doable yet: tell the player why, on screen and in chat.
function ns.NothingToDo(g)
    local why
    for _, s in ipairs(g.steps) do why = why or ns.Unreachable(s) end
    local msg = ("SoI: nothing in %s you can do right now%s. Back to your route."):format(ns.GuideTitle(g),
        g.kind == "list" and g.category == "Events" and " (is the event on?)" or why and (" (" .. why .. ")") or "")
    print(msg)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.82, 0.4) end
    ns.lastNothing = msg
end

-- Quests of a quest-list guide you haven't handed in yet (unpacks it).
-- Hand-ins not done yet; a guide still in text is counted there (the Reputations page listed 31 guides and made
-- every one's steps, ~0.8 MB, just to count them).
function ns.QuestsLeft(g)
    if not g.steps and g.data then
        local left = 0
        for id in ("\n" .. g.data):gmatch("\nt (%d+) ") do if not ns.QuestDone(tonumber(id)) then left = left + 1 end end
        return left
    end
    ns.UnpackRoute(g)
    local left = 0
    for _, s in ipairs(g.steps) do if s[1] == "turnin" and not ns.QuestDone(s[2]) then left = left + 1 end end
    return left
end

function ns.Follow(g)
    if g and (g.data or g.src or g.lod) then ns.UnpackRoute(g) end
    if g then g.fresh = true end -- just picked: if it has nothing doable, say so instead of quietly going back
    -- a guide you finished before starts over when picked again (done steps still skip themselves)
    if g and g.kind ~= "leveling" and g.steps and char.progress[g.id] and char.progress[g.id].step > #g.steps then
        char.progress[g.id] = nil
    end
    lastWaypoint = nil
    ns.current = g
    char.view = g and g.id
    ns.Refresh(true)
end

-- Move a guide to step i (picking a zone on the Leveling page) and follow it; done steps still auto-advance.
function ns.JumpTo(g, i)
    local p = progress(g)
    if g.kind == "leveling" then
        local sec, n = ns.SectionAt(g, i)
        -- a guide opens with the trips that led into it from where the route was ("Go to the flight master" in
        -- Hillsbrad for Riverglades): start at its first quest step; the travel line finds the way from where you are
        while i < sec.to and (g.steps[i][1] == "goto" or g.steps[i][1] == "bind") do i = i + 1 end
        p.sec = n
    end
    p.step, p.hold = i, nil -- a jump replaces any Back hold (it stopped auto-advance past the jump)
    ns.Follow(g)
end

function ns.SetMode(mode)
    char.mode = mode
    if not ns.current or ns.current.kind == "leveling" then ns.Follow(ns.RouteFor(mode)) else changed() end
end

function ns.Mode() return char and char.mode or "speed" end

-- Point the arrow at map/x/y (percent) and drop a world-map pin where the client allows one.
-- loud = say so in chat when there is nothing to point at (a click, not a step change).
-- inArea = you're in an objective's hunting area: the arrow stays put instead of pointing at single spawns.
function ns.SetWaypoint(map, x, y, text, loud, inArea)
    local ok = map and map > 0 and x and ns.SetArrow and ns.SetArrow(map, x, y, text, inArea)
    if map and map > 0 and x and C_Map.SetUserWaypoint and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map) then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        ok = true
    elseif C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
    if not ok then
        if ns.ClearArrow then ns.ClearArrow() end
        if loud then print("SoI: no map location for " .. (text or "this") .. ".") end
    end
    return ok
end

-- Arrow label, like the mockup: "who · where" (trainer, vendor, quest giver) or "what · where" for route steps.
local DOING = { accept = "Quest giver", complete = "Objective", turnin = "Turn in" }
local function arrowLabel(s, p, map)
    if p then return p[1] .. " · " .. p[2] end
    if s[1] == "goto" or s[1] == "bind" then return s.text end -- "Fly to Devrak (The Barrens)" says it all
    local zone = map and (C_Map.GetMapInfo(map) or {}).name
    return (ns.StepNpc(s) or DOING[s[1]] or "Step") .. (zone and (" · " .. zone) or "")
end

-- Only when the target changes: re-setting it on every event reset the map pin, and a waypoint picked in the hub
-- stays until the step moves on.
local function setWaypoint(s)
    local map, x, y = s and s.map, s and s.x, s and s.y
    local p = s and s.at and ns.StepPlace(s)
    if p then map, x, y = p[3], p[4], p[5] end
    local label = s and arrowLabel(s, p, map)
    local inArea
    if s and s[1] == "complete" and s.spots then
        local name
        map, x, y, name, inArea = ns.ObjectiveTarget(s)
        if name and name ~= "" then label = name .. " · " .. ((C_Map.GetMapInfo(map) or {}).name or "") end
    end
    -- far away: point at the next leg of the trip instead (flight master, flight, boat); route go-to steps are legs already
    ns.travel = s and s[1] ~= "goto" and s[1] ~= "bind" and ns.TravelLeg and ns.TravelLeg(map, x, y) or nil
    if ns.travel then map, x, y, label, inArea = ns.travel.map, ns.travel.x, ns.travel.y, ns.travel.text, nil end
    -- a ghost: your corpse or the Spirit Healer, whatever the step (Death.lua)
    if ns.deathTarget then map, x, y, label, inArea = ns.deathTarget[1], ns.deathTarget[2], ns.deathTarget[3], ns.deathTarget[4], nil; ns.travel = nil end
    local key = table.concat({ tostring(map), tostring(x), tostring(y), tostring(label), tostring(inArea) }, ":")
    if key == lastWaypoint then return end
    lastWaypoint = key
    ns.SetWaypoint(map, x, y, label, nil, inArea)
end

-- Point the arrow back at the current step's place (a profession step: whoever teaches or sells its recipe), through
-- the same flights and boats as always; undoes a waypoint picked by hand.
function ns.PointToStep()
    lastWaypoint = nil
    setWaypoint(ns.Step())
    changed()
end

-- A quest step you can't do from here, so the guide shouldn't wait on it: you'd hand in or finish a quest you don't
-- have (joining mid-route skipped its pickup, or you abandoned it), or pick up one whose prerequisite you never did.
-- Returns why, or nil.
function ns.Unreachable(s)
    local t, id = s[1], s[2]
    if t ~= "accept" and t ~= "complete" and t ~= "turnin" then return nil end
    if Q.IsOnQuest(id) or ns.QuestDone(id) then return nil end
    if t ~= "accept" then return "not in your quest log" end
    local raceBit, classBit = ns.Me()
    local st, nxt = ns.ChainStatus(id, ns.MyState, raceBit, classBit, UnitLevel("player"))
    if nxt and nxt ~= id then return "needs " .. ns.QuestName(nxt) .. " first" end
    if st == "ineligible" then return "not available to you" end
end

-- A fly / hearth / flight path / bind / grind note step is behind you once the next quest step after it is done:
-- you got there some other way, so it shouldn't hold the guide back (they only complete on the spot).
-- A trip (fly / hearth / flight path / bind) is also behind you when the quest it was for is out of reach (a chain you
-- skipped) and the next quest you can do is somewhere else: no hearthing back to Grom'gol for a quest you can't have.
local FAR = 500 -- yards
local function apart(a, b)
    if not (a.map and b.map) then return false end
    if C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ca, pa = C_Map.GetWorldPosFromMapPos(a.map, CreateVector2D(a.x / 100, a.y / 100))
        local cb, pb = C_Map.GetWorldPosFromMapPos(b.map, CreateVector2D(b.x / 100, b.y / 100))
        if ca and pa and cb and pb then return ca ~= cb or math.sqrt((pa.x - pb.x) ^ 2 + (pa.y - pb.y) ^ 2) > FAR end
    end
    return false -- can't place them: keep the step
end
function ns.Passed(g, i)
    local s = g.steps[i]
    if s[1] ~= "goto" and s[1] ~= "bind" and s[1] ~= "note" then return false end
    local meant -- the first quest step after it: what the trip was planned for
    for j = i + 1, math.min(#g.steps, i + 8) do
        local n = g.steps[j]
        if n[2] and n[1] ~= "level" then
            meant = meant or n
            if not ns.Unreachable(n) then return ns.IsDone(n, g) or (s[1] ~= "note" and n ~= meant and apart(meant, n)) end
        end
    end
    return false
end

-- Nothing left to do on step i: done, passed, or not doable (see above).
function ns.Behind(g, i)
    local s = g.steps[i]
    return ns.IsDone(s, g) or ns.Passed(g, i) or ns.Unreachable(s) ~= nil
end

-- Auto-advance past satisfied steps (and steps skipped by hand).
function ns.Refresh(auto)
    local g = ns.current
    if g and auto then
        local p = progress(g)
        -- after Back, stay on the steps you went back to (hold) until you move forward past them yourself
        if not (p.hold and p.step < p.hold) then
            p.hold = nil
            while g.steps[p.step] and (p.skipped[p.step] or ns.Behind(g, p.step)) do p.step = p.step + 1 end
        end
        if (g.kind == "zone" or g.kind == "detour" or g.kind == "starter" or g.kind == "list") and not g.steps[p.step] then
            if g.fresh then ns.NothingToDo(g) end
            g.fresh = nil
            return ns.Follow(ns.RouteFor()) -- back to the route
        end
        local fresh = g.fresh
        g.fresh = nil
        if ns.GuideEnded(g) then -- end of this guide: you pick the next
            if fresh and g.kind == "leveling" then -- you just picked it and nothing in it is open: say so, not "done"
                local sec = ns.Sections(g)[progress(g).sec]
                g.emptyJump = sec
                local msg = ("SoI: nothing in %s you can do right now (done, or it needs quests from elsewhere first)."):format(ns.SectionName(sec))
                print(msg)
                if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.82, 0.4) end
                ns.lastNothing = msg
            end
            setWaypoint(nil); changed(); return
        end
        g.emptyJump = nil
        if ns.ZoneGate and ns.ZoneGate(g) then lastWaypoint = nil; changed(); return end -- asking before leaving this zone
    end
    setWaypoint(ns.Step())
    changed()
end

function ns.Move(delta)
    if not ns.current then return end
    local p = progress(ns.current)
    if delta < 0 then p.hold = math.max(p.hold or 0, p.step) end
    p.step = math.max(1, math.min(#ns.current.steps + 1, p.step + delta))
    lastWaypoint = nil
    ns.Refresh(false)
end

function ns.Skip()
    if not ns.current then return end
    local p = progress(ns.current)
    p.skipped[p.step] = true
    p.step = p.step + 1
    ns.Refresh(true)
end

-- Events ----------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE",
    "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED", "CHAT_MSG_SKILL", "TRAINER_SHOW",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED" }) do f:RegisterEvent(e) end
local bankOpen = false
-- Quest log, XP and bag events come in bursts (every kill and loot); one refresh per burst is enough.
local queued
local function refreshSoon()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function() queued = false; ns.Refresh(true) end)
end
f:SetScript("OnEvent", function(_, event, arg)
    if event == "QUEST_TURNED_IN" and arg then turnedIn[arg] = true end
    -- the bank's counts for the material lines: saved while it's open, items moved in or out included
    if event == "BANKFRAME_OPENED" then bankOpen = true elseif event == "BANKFRAME_CLOSED" then bankOpen = false end
    if bankOpen and (event:find("BANK", 1, true) or event == "BAG_UPDATE_DELAYED") then saveBank() end
    -- shortcut: a hunter's pet trainer also counts as a visit; tell them apart if it misleads anyone
    if event == "TRAINER_SHOW" and char and not (IsTradeskillTrainer and IsTradeskillTrainer()) then char.trainedAt = UnitLevel("player") end
    if event == "PLAYER_LOGIN" then
        SoIPathDB = SoIPathDB or {}
        SoIPathCharDB = SoIPathCharDB or {}
        char = SoIPathCharDB
        char.progress = char.progress or {}
        char.zoneAnswered = char.zoneAnswered or {}
        for _, g in ipairs(ns.guides) do if g.id == char.view then ns.current = ns.UnpackRoute(g) end end -- text routes and lazy guides get their steps
        local zone = not ns.current and char.view and tonumber(char.view:match("^zone:(%d+)$"))
        if zone and ns.ZoneGuide then -- a picked zone isn't a registered guide: rebuild it from what's left there
            ns.current = ns.ZoneGuide(zone)
            ns.ResetProgress(ns.current)
        elseif char.view == "log" and ns.LogGuide then -- same for "my quest log"
            ns.current = ns.LogGuide()
            ns.ResetProgress(ns.current)
        end
        if ns.current and ns.current.kind == "leveling" and not ns.RouteFor(ns.current.mode) then ns.current = nil end -- outleveled
        ns.current = ns.current or ns.RouteFor(char.mode or "speed")
        -- show where you were without moving on: the quest log can still be filling at login, and its quests looked
        -- missing, so their steps were skipped for good. The QUEST_LOG_UPDATE that follows login moves on (refreshSoon).
        ns.Refresh(false)
        C_Timer.After(3, function() ns.Refresh(true) end) -- and in case no quest event comes, a look once it's surely loaded
    elseif char then
        refreshSoon()
    end
end)

-- Once a second: go-to steps complete on arrival, objective steps re-pick their spot as you move, and the travel leg
-- follows you (setWaypoint only touches the arrow when the target changes; the window redraws when the leg does).
local lastRank
function ns.Tick()
    local s = ns.Step()
    if not s then return end
    -- a go-to step completes on arrival: refresh (and redraw) then, not every second on the way
    if s[1] == "goto" and ns.current and ns.Behind(ns.current, progress(ns.current).step) then return ns.Refresh(true) end
    -- profession guides: redraw when your skill moves (a skill-up from any recipe changes the crafts and mats still needed);
    -- the skill events can arrive before the game's skill data updates, so they alone left the counts stale
    local g = ns.current
    if g and g.kind == "profession" then
        -- rank and cap: training a new rank (Journeyman) only raises the cap
        local rank, max = ns.Skill(s.skill or g.skill)
        local key = rank .. "/" .. max
        if key ~= lastRank then lastRank = key; return ns.Refresh(true) end
    end
    local was = ns.travel and ns.travel.text
    setWaypoint(s)
    if (ns.travel and ns.travel.text) ~= was then changed() end
end
C_Timer.NewTicker(1, ns.Tick)

-- Forever's new zones have no published bounds. Read each map's corners from the client once and save them,
-- in the planner's target_bounds layout (left/right = world Y, top/bottom = world X), keyed by area id.
local NEW_MAPS = { [16591] = 2548, [616] = 2482, [16593] = 2521, [16651] = 2652, [16606] = 2524 } -- area id -> uiMap
function ns.MapSizes()
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then print("SoI: this client can't report map sizes."); return end
    SoIPathDB.mapSizes = SoIPathDB.mapSizes or {}
    for area, uiMap in pairs(NEW_MAPS) do
        local cont, a = C_Map.GetWorldPosFromMapPos(uiMap, CreateVector2D(0, 0))
        local _, b = C_Map.GetWorldPosFromMapPos(uiMap, CreateVector2D(1, 1))
        local name = (C_Map.GetMapInfo(uiMap) or {}).name or uiMap
        if cont and a and b then
            SoIPathDB.mapSizes[area] = { ui = uiMap, map = cont, left = a.y, right = b.y, top = a.x, bottom = b.x }
            print(("SoI: %s  %d x %d yards (continent %d)"):format(name, math.abs(b.y - a.y), math.abs(b.x - a.x), cont))
        else print(("SoI: %s  no size from the client"):format(name)) end
    end
    print("SoI: saved. /reload to write it to disk.")
end

-- /soi check: what the game reports for the current step and the next quest steps, to tell a guide bug from a
-- quest the game doesn't count as done.
function ns.Check()
    local g = ns.current
    if not g then print("SoI: no guide followed."); return end
    local i, shown = ns.StepIndex(), 0
    print(("SoI: step %d of %d (%s)"):format(i, #g.steps, g.name))
    for j = i, #g.steps do
        local s = g.steps[j]
        if s[2] and s[1] ~= "level" then
            local id = s[2]
            local game = Q.IsQuestFlaggedCompleted(id) and "turned in" or Q.IsOnQuest(id) and "in your log" or "not started"
            local why = ns.Unreachable(s)
            print(("  %d. %s %s [%d]: game says %s%s"):format(j, ns.VERB[s[1]] or s[1], ns.QuestName(id), id, game,
                ns.IsDone(s, g) and " -> step done" or why and (" -> skipped: " .. why) or ""))
            shown = shown + 1
            if shown >= 8 then break end
        end
    end
end

-- /soi where: your position read three ways plus the arrow's target, to check the arrow against the game.
function ns.Where()
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    local name = map and (C_Map.GetMapInfo(map) or {}).name or "?"
    print(("SoI: map %s (%s) at %s"):format(tostring(map), name, pos and ("%.2f, %.2f"):format(pos.x * 100, pos.y * 100) or "unknown"))
    local a, b, _, inst = UnitPosition("player")
    print(("  UnitPosition: %s, %s (instance %s)"):format(tostring(a), tostring(b), tostring(inst)))
    local x, y, cont = ns.PlayerWorld()
    print(("  from the map: x %s, y %s (continent %s)"):format(tostring(x), tostring(y), tostring(cont)))
    local t, label = ns.ArrowTarget()
    if t then
        print(("  arrow: %s at x %.1f, y %.1f (continent %s), %s yd"):format(label or "", t.wx, t.wy, tostring(t.cont),
            x and cont == t.cont and ("%.0f"):format(math.sqrt((t.wx - x) ^ 2 + (t.wy - y) ^ 2)) or "?"))
    else print("  arrow: no target") end
end

SLASH_SOIPATH1, SLASH_SOIPATH2 = "/soi", "/path"
SlashCmdList.SOIPATH = function(msg)
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    if cmd == "next" then ns.Move(1)
    elseif cmd == "prev" then ns.Move(-1)
    elseif cmd == "skip" then ns.Skip()
    elseif cmd == "mode" then ns.SetMode(arg == "completionist" and "completionist" or "speed")
    elseif cmd == "options" or cmd == "hub" or cmd == "" then ns.ToggleHub() -- "hub": the window's old name
    elseif cmd == "guide" then ns.ToggleGuide()
    elseif cmd == "mapsize" then ns.MapSizes()
    elseif cmd == "check" then ns.Check()
    elseif cmd == "verify" then ns.Verify()
    elseif cmd == "where" then ns.Where()
    elseif cmd == "size" then ns.SetUIScale(arg); print(("SoI: size %d%%"):format(math.floor(ns.UIScale() * 100 + 0.5)))
    elseif cmd == "talents" and ns.TalentList then if arg ~= "" then ns.TalentChoose(arg) end; ns.TalentList()
    elseif cmd == "way" then ns.WayCommand(arg)
    else print("/soi [options|guide|next|prev|skip|way x y [name]|way clear|size 90-200|talents [spec|auto]|mode speed|completionist]") end -- check, verify, where, mapsize: diagnostics, not needed in play
end

-- /soi way 45.2 33.1 Name: a waypoint on the map you're on (like TomTom); /soi way clear; /soi way (the list).
-- Ctrl+right-click on the world map puts one there.
function ns.WayCommand(arg)
    arg = arg or ""
    if arg == "clear" then ns.ClearWaypoints(); print("SoI: waypoints cleared."); return end
    local x, y, name = arg:gsub(",", " "):match("^%s*([%d%.]+)%s+([%d%.]+)%s*(.-)%s*$")
    x, y = tonumber(x), tonumber(y)
    if x and y then
        local map = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        if map and x >= 0 and x <= 100 and y >= 0 and y <= 100 and ns.AddWaypoint(map, x, y, name ~= "" and name or nil) then
            print(("SoI: waypoint %d added."):format(#ns.Waypoints()))
        else print("SoI: can't place a waypoint here (x and y are 0-100 on the map you're on).") end
        return
    end
    local list = ns.Waypoints()
    if #list == 0 then print("SoI: no waypoints. /soi way 45.2 33.1 Name, or Ctrl+right-click the world map.") end
    for i, w in ipairs(list) do print(("  %d. %s"):format(i, w.name)) end
end
