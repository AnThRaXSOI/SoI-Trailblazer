local _, ns = ...
-- Death helper (Polestar's QoL/Death.lua, GPL-3.0, simplified): as a ghost, weigh running back to your corpse against
-- resurrecting at the nearest Spirit Healer, point the arrow at the faster one and say why once. Cost in seconds: the
-- run at ghost speed, plus resurrection sickness for the Spirit Healer (none through level 10, then ten minutes on
-- Forever). A choice only flips when the other is clearly better, so the arrow doesn't flicker. Died inside a dungeon and
-- released outside, the corpse is on no map the client knows: the advice is to run back in.

local RUN_SPEED, HYSTERESIS, SICKNESS = 7, 5, 600

function ns.DeathOn() local c = ns.Char(); return not (c and c.deathHelper == false) end

-- "corpse" or "healer", the run's seconds, the Spirit Healer's seconds (run + sickness), and the sickness.
function ns.DeathDecide(corpseYards, healerYards, speed, level, previous)
    speed = speed and speed > 0 and speed or RUN_SPEED
    local sickness = (level or 1) <= 10 and 0 or SICKNESS
    local cs = corpseYards and corpseYards / speed
    local hs = healerYards and healerYards / speed + sickness
    if not (cs or hs) then return nil end
    if not hs then return "corpse", cs, hs, sickness end
    if not cs then return "healer", cs, hs, sickness end
    local choice = cs <= hs and "corpse" or "healer"
    if previous and previous ~= choice and math.abs(cs - hs) < HYSTERESIS then choice = previous end
    return choice, cs, hs, sickness
end

local function toWorld(map, x, y)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local c, w = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x / 100, y / 100))
    if c and w then return c, w.x, w.y end
end

-- Nearest Spirit Healer on your continent: its map, live x, y (0-100) and yards away.
local placed = {}
local function nearestHealer(pc, px, py)
    local best, bestD
    for _, h in ipairs(ns.SPIRIT_HEALERS or {}) do
        local w = placed[h]
        if w == nil then
            local c, wx, wy = h[1], h[2], h[3]
            if not c then c, wx, wy = toWorld(h[4], h[5], h[6]) end
            w = c and { c, wx, wy } or false
            placed[h] = w
        end
        if w and w[1] == pc then
            local d = (w[2] - px) ^ 2 + (w[3] - py) ^ 2
            if not bestD or d < bestD then best, bestD = h, d end
        end
    end
    if not best then return nil end
    local w, x, y = placed[best], best[5], best[6]
    local pos -- it returns the map id first, then the position
    if C_Map.GetMapPosFromWorldPos then _, pos = C_Map.GetMapPosFromWorldPos(w[1], CreateVector2D(w[2], w[3]), best[4]) end
    if pos then x, y = pos.x * 100, pos.y * 100 end -- the live frame (Forever moved some zones); else the Era one
    return best[4], x, y, math.sqrt(bestD)
end

local function corpse()
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_DeathInfo.GetCorpseMapPosition(map)
    if not pos or (pos.x == 0 and pos.y == 0) then return nil end
    return map, pos.x * 100, pos.y * 100
end

local function mins(s) return s >= 90 and ("%d min"):format(math.floor(s / 60 + 0.5)) or ("%d s"):format(math.floor(s + 0.5)) end

local current, diedIn, said
local function note(text)
    if text ~= said then said = text; print("|cffa66bffSoI|r: " .. text) end
end

-- One check while you're a ghost: sets ns.deathTarget {map, x, y, label} (the arrow follows it over any step) or clears it.
function ns.DeathUpdate()
    if not (ns.DeathOn() and UnitIsGhost("player")) then return end
    local px, py, pc = ns.PlayerWorld()
    if not px then return end
    local cm, cx, cy = corpse()
    if not cm and diedIn then
        note(("Your corpse is inside %s: run back in through its entrance."):format(diedIn))
        -- the arrow back to the step once, not every second (each time redrew every window)
        if ns.deathTarget then ns.deathTarget = nil; ns.PointToStep() end
        return
    end
    local corpseYards
    if cm then
        local c, wx, wy = toWorld(cm, cx, cy)
        if c == pc then corpseYards = math.sqrt((wx - px) ^ 2 + (wy - py) ^ 2) end
    end
    local hm, hx, hy, healerYards = nearestHealer(pc, px, py)
    local speed = GetUnitSpeed and select(2, GetUnitSpeed("player"))
    local choice, cs, _, sick = ns.DeathDecide(corpseYards, healerYards, speed, UnitLevel("player"), current)
    if not choice then return end
    current = choice
    local target = choice == "corpse" and { cm, cx, cy, "Your corpse" } or { hm, hx, hy, "Spirit Healer" }
    local was = ns.deathTarget
    ns.deathTarget = target
    if choice == "corpse" then
        note(("Run back to your corpse: %d yards (%s)%s."):format(math.floor(corpseYards + 0.5), mins(cs),
            healerYards and sick > 0 and (". The Spirit Healer costs %s of resurrection sickness"):format(mins(sick)) or ""))
    elseif sick == 0 then
        note(("Resurrect at the Spirit Healer (%d yards): no resurrection sickness at your level."):format(math.floor(healerYards + 0.5)))
    else
        note(("Resurrect at the Spirit Healer (%d yards): your corpse is %s, longer than %s of sickness."):format(math.floor(healerYards + 0.5),
            corpseYards and ("%d yards away"):format(math.floor(corpseYards + 0.5)) or "on another continent", mins(sick)))
    end
    if not was or was[1] ~= target[1] or was[2] ~= target[2] or was[3] ~= target[3] then ns.PointToStep() end
end

local ticker
local function check()
    if ns.DeathOn() and UnitIsGhost("player") then
        ticker = ticker or C_Timer.NewTicker(1, ns.DeathUpdate)
        ns.DeathUpdate()
    else
        if ticker then ticker:Cancel(); ticker = nil end
        current, said = nil, nil
        if not UnitIsDeadOrGhost("player") then diedIn = nil end
        if ns.deathTarget then ns.deathTarget = nil; ns.PointToStep() end
    end
end
ns.DeathCheck = check

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_DEAD" then
        local inside, kind = IsInInstance()
        diedIn = inside and (kind == "party" or kind == "raid") and (GetInstanceInfo()) or nil
    end
    if ns.Char() then check() end
end)
