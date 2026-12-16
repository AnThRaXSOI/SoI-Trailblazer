local _, ns = ...
-- "Keep me in this zone": when the leveling route is about to leave a zone, ask first and show what's
-- left here (and which of those quests lead into more quests here). "Stay" follows a temporary
-- "Finish <zone>" route made from the completionist route's steps in this zone, then returns to the route.
local C = ns.C

local successors -- [id] = quests that need id first; built the first time the zone prompt needs it, not at load
local function successorsOf(id)
    if not successors then
        successors = {}
        for qid, q in pairs(ns.Q) do
            for _, list in ipairs({ q[6], q[7] }) do
                for _, p in ipairs(list) do
                    successors[p] = successors[p] or {}
                    table.insert(successors[p], qid)
                end
            end
        end
    end
    return successors[id]
end

local function zoneName(map)
    local info = map and C_Map.GetMapInfo(map)
    return info and info.name or "this zone"
end

local function mapBefore(g, i) -- zone of the last step before i that has one
    for j = i - 1, 1, -1 do
        if g.steps[j].map then return g.steps[j].map end
    end
end

-- A quest in this zone that `id` unlocks, if any.
function ns.LeadsTo(id, map)
    for _, n in ipairs(successorsOf(id) or {}) do
        local p = ns.Q[n] and ns.Q[n][8]
        if p and p[3] == map then return n end
    end
end

-- Quests still open in `map`, in completionist-route order, that your level allows.
-- A quest you can work on in this zone: in your log, or its chain starts here (the first quest of the chain you'd
-- pick up is given in this zone). Quests whose chain starts elsewhere, or you can't have, don't count: they made a zone
-- look open (Riverglades: 50 quests) while its guide had nothing doable and ended at once.
local function openHere(id, map)
    if C_QuestLog.IsOnQuest(id) then return true end
    local raceBit, classBit = ns.Me()
    local st, nxt = ns.ChainStatus(id, ns.MyState, raceBit, classBit, UnitLevel("player") + 2)
    if st ~= "pickup" and st ~= "level" then return false end
    local p = nxt and ns.Q[nxt] and ns.Q[nxt][8]
    return p ~= nil and (p[3] == map or p[1] == "item")
end

function ns.ZoneLeftovers(map, skip)
    local g = ns.LevelingGuide("completionist")
    local seen, out, lvl = { [skip or 0] = true }, {}, UnitLevel("player")
    for _, s in ipairs(g and g.steps or {}) do
        local id, q = s[2], s[2] and ns.Q[s[2]]
        if s.map == map and q and not seen[id] and not ns.QuestDone(id) and (q[3] or 0) <= lvl + 2 and openHere(id, map) then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    return out
end

-- Every zone with quests you can still do (one pass over the completionist route), by level:
-- { { map = 1413, name = "The Barrens", quests = 12, lo = 12, hi = 20 }, ... }
function ns.OpenZones()
    local g = ns.LevelingEntry("completionist")
    local lvl, seen, by, out = UnitLevel("player"), {}, {}, {}
    local function count(id, map)
        local q = id and ns.Q[id]
        if map and q and not seen[id] and not ns.QuestDone(id) and (q[3] or 0) <= lvl + 2 and openHere(id, map) then
            seen[id] = true
            local z = by[map]
            if not z then z = { map = map, name = zoneName(map), quests = 0, lo = q[2], hi = q[2] }; by[map] = z; out[#out + 1] = z end
            z.quests, z.lo, z.hi = z.quests + 1, math.min(z.lo, q[2]), math.max(z.hi, q[2])
        end
    end
    if g and g.steps then
        for _, s in ipairs(g.steps) do if s[1] ~= "level" then count(s[2], s.map) end end
    elseif g and g.data then -- read from the text: the completionist route isn't made into steps just to count zones
        for id, map in ("\n" .. g.data):gmatch("\n[act] (%d+) (%d+) ") do count(tonumber(id), tonumber(map)) end
    end
    table.sort(out, function(a, b) return a.lo < b.lo or (a.lo == b.lo and a.name < b.name) end)
    return out
end

-- A zone guide's steps in walking order from (px, py) (map percent): always the nearest step that can be done next.
-- A quest's pickup comes before its objective and hand-in, and a pickup waits for the hand-in of a prerequisite
-- that is also in this guide. The route's order was made for the whole 1-60 trip, so following it inside one zone
-- sent you to a far corner first while the hub you stood in had a dozen quests.
local RANK = { accept = 1, complete = 2, turnin = 3 }
function ns.OrderZoneSteps(steps, px, py)
    local left, out = {}, {}
    for i, s in ipairs(steps) do left[i] = s end
    local function ready(s)
        local q = ns.Q[s[2]]
        for _, o in ipairs(left) do
            if o ~= s and o[2] == s[2] and (RANK[o[1]] or 0) < (RANK[s[1]] or 0) then return false end
            if s[1] == "accept" and o[1] == "turnin" and q then
                for _, list in ipairs({ q[6], q[7] }) do
                    for _, p in ipairs(list) do if p == o[2] then return false end end
                end
            end
        end
        return true
    end
    while #left > 0 do
        local best, bestD
        for i, s in ipairs(left) do
            local d = (px and s.x) and (s.x - px) ^ 2 + (s.y - py) ^ 2 or i -- no position: keep the route's order
            -- the distance first: ready() reads every step left, so it only runs for one that would be nearer (it ran for
            -- all, cubic in the zone's steps: ~0.2 s for a 300-step zone)
            if (not bestD or d < bestD) and ready(s) then best, bestD = i, d end
        end
        best = best or 1 -- a loop in the data: take the route's next step rather than stall
        local s = table.remove(left, best)
        out[#out + 1] = s
        if s.x then px, py = s.x, s.y end
    end
    return out
end

function ns.ZoneGuide(map, skip)
    local want = {}
    for _, id in ipairs(ns.ZoneLeftovers(map, skip)) do want[id] = true end
    local steps, g = {}, ns.LevelingGuide("completionist")
    for _, s in ipairs(g and g.steps or {}) do
        if s.map == map and want[s[2]] then steps[#steps + 1] = s end
    end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    local px, py
    if pos then px, py = pos:GetXY(); px, py = px * 100, py * 100 end
    if not px and steps[1] then px, py = steps[1].x, steps[1].y end -- elsewhere: start where the route enters the zone
    return { kind = "zone", id = "zone:" .. map, name = "Finish " .. zoneName(map), map = map, steps = ns.OrderZoneSteps(steps, px, py) }
end

-- Free mode (Polestar's): the quests in your log as a guide, objectives and hand-ins nearest first. The zone you're
-- in comes first, then the other zones by how far away they are; inside each, the same walking order as a zone
-- guide. Only quests your route knows (it has their spots and hand-in places). Back to the route when it's done.
function ns.LogGuide()
    local g = ns.LevelingGuide("completionist")
    local seen, byMap, maps = {}, {}, {}
    for _, s in ipairs(g and g.steps or {}) do
        local key = s[2] and s[1] .. s[2]
        if (s[1] == "complete" or s[1] == "turnin") and s.map and not seen[key] and C_QuestLog.IsOnQuest(s[2]) then
            seen[key] = true
            if not byMap[s.map] then byMap[s.map] = {}; maps[#maps + 1] = s.map end
            table.insert(byMap[s.map], s)
        end
    end
    local px, py, pc = ns.PlayerWorld()
    local here = C_Map.GetBestMapForUnit("player")
    local far = {}
    for _, m in ipairs(maps) do
        local s = byMap[m][1]
        local cont, w
        if C_Map.GetWorldPosFromMapPos and CreateVector2D then cont, w = C_Map.GetWorldPosFromMapPos(m, CreateVector2D(s.x / 100, s.y / 100)) end
        far[m] = m == here and -1 or (px and w and cont == pc) and math.sqrt((w.x - px) ^ 2 + (w.y - py) ^ 2) or math.huge
    end
    table.sort(maps, function(a, b) return far[a] < far[b] end)
    local steps = {}
    for _, m in ipairs(maps) do
        local pos = C_Map.GetPlayerMapPosition(m, "player")
        local x, y
        if pos then x, y = pos:GetXY(); x, y = x * 100, y * 100 end
        for _, s in ipairs(ns.OrderZoneSteps(byMap[m], x, y)) do steps[#steps + 1] = s end
    end
    return { kind = "zone", id = "log", name = "My quest log", steps = steps }
end

-- Prompt ----------------------------------------------------------------------
local pop = ns.Panel(UIParent, "SoIPathZonePrompt", 400, 280); ns.Shadow(pop); ns.Sheen(pop, 0.04, 44)
pop:SetPoint("CENTER", 0, 120); pop:SetFrameStrata("DIALOG"); pop:Hide()
ns.Movable(pop)
local logo = ns.Logo(pop, 18); logo:SetPoint("TOPLEFT", 14, -14)
local title = ns.Text(pop, 14); title:SetPoint("LEFT", logo, "RIGHT", 8, 0); title:SetPoint("RIGHT", pop, "RIGHT", -14, 0)
local body = ns.Text(pop, 11, C.txt); body:SetPoint("TOPLEFT", 14, -44); body:SetPoint("RIGHT", -14, 0); body:SetSpacing(3)
local go, stay
local pending

local function answer(stayHere)
    if not pending then pop:Hide(); return end
    ns.Char().zoneAnswered[pending.key] = true
    pop:Hide()
    if stayHere then
        local g = ns.ZoneGuide(pending.from, pending.skip)
        ns.ResetProgress(g)
        ns.Follow(g)
    else
        ns.Refresh(true)
    end
    pending = nil
end
go = ns.Button(pop, "Go", true, function() answer(false) end, 180, 26); go:SetPoint("BOTTOMRIGHT", -14, 14)
stay = ns.Button(pop, "Stay", false, function() answer(true) end, 180, 26); stay:SetPoint("BOTTOMLEFT", 14, 14)

local nothingLeft = {} -- steps whose old zone had nothing left this session: not scanned again
function ns.ZoneGate(g)
    local char = ns.Char()
    if not char.keepInZone or g.kind ~= "leveling" then return false end
    local i = ns.GuideStep(g)
    local s = g.steps[i]
    local from = s and s.map and mapBefore(g, i)
    if not from or from == s.map then return false end
    local key = g.id .. ":" .. i
    if char.zoneAnswered[key] or nothingLeft[key] then return false end
    -- already asking about this step: the question stands (it was built again on every quest, XP and bag update)
    if pending and pending.key == key and pop:IsShown() then return true end
    local left = ns.ZoneLeftovers(from, s[2])
    if #left == 0 then nothingLeft[key] = true; return false end -- nothing to stay for: don't interrupt (or look again)
    local later = {} -- quests your route comes back to this zone for
    for j = i + 1, #g.steps do
        if g.steps[j].map == from and g.steps[j][2] then later[g.steps[j][2]] = true end
    end
    pending = { key = key, from = from, to = s.map, skip = s[2] }

    local lines = { ("Next: %s in |cffffffff%s|r."):format(ns.StepTitle(s), zoneName(s.map)) }
    local q = s[2] and ns.Q[s[2]]
    if q then
        for _, pre in ipairs(q[7]) do
            local p = ns.Q[pre] and ns.Q[pre][8]
            if p and p[3] == from then lines[#lines + 1] = ("|cffa66bffContinues the chain from %s.|r"):format(ns.QuestName(pre)) end
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = ("|cffffd166%d quest%s left in %s:|r"):format(#left, #left == 1 and "" or "s", zoneName(from))
    for n = 1, math.min(4, #left) do
        local id = left[n]
        local lead = ns.LeadsTo(id, from)
        lines[#lines + 1] = ("  Lv %d  %s%s%s%s"):format(ns.Q[id][2], ns.QuestName(id), ns.Q[id][9] and (" " .. ns.NEW) or "",
            lead and (" |cff9e94b8-> leads to %s|r"):format(ns.QuestName(lead)) or "",
            later[id] and " |cff9e94b8(route comes back for it)|r" or "")
    end
    if #left > 4 then lines[#lines + 1] = ("  |cff9e94b8and %d more|r"):format(#left - 4) end
    if next(later) then lines[#lines + 1] = ("\n|cffa66bffYour route comes back to %s later.|r"):format(zoneName(from)) end
    title:SetText(("The route leaves %s"):format(zoneName(from)))
    body:SetText(table.concat(lines, "\n"))
    go.label:SetText("Go to " .. zoneName(s.map))
    stay.label:SetText("Stay: finish " .. zoneName(from))
    pop:Show()
    return true
end
