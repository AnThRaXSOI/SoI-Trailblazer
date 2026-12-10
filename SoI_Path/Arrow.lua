local _, ns = ...
-- Waypoint arrow: points from the player to the current target. Like Zygor's, it says more than the direction:
--   the goal (what the step wants: "Turn in X", "Kill: Mottled Boar 3/10"), above the arrow;
--   the distance, coloured from far (red) to near (green), and when you'll get there at the pace you're closing in;
--   who / where (the label), and on another continent the target's zone instead of a bare "other continent";
--   the arrow's colour says how well you're facing: green ahead, gold to the side, red behind.
-- The client has no in-world guide arrow, so this is the navigation. It only runs while it has a target.
local C = ns.C
local f = ns.Scaled(CreateFrame("Frame", "SoIPathArrow", UIParent))
f:SetSize(240, 168); f:SetPoint("TOP", 0, -120); f:Hide()
ns.Movable(f); f:SetUserPlaced(true) -- the client remembers where you drag it

local function shadow(t) t:SetShadowOffset(0, -2); t:SetShadowColor(0, 0, 0, 1); return t end
-- the goal over the arrow (up to two lines: the step, and the objective you're on)
local goal = shadow(ns.Text(f, 12, C.txt, "OUTLINE")); goal:SetPoint("TOP", 0, 0); goal:SetWidth(260)
goal:SetJustifyH("CENTER"); goal:SetSpacing(2)
-- Media/arrow.tga is the mockup's chevron (tools/make_arrow.py): 128 px with the shape in the middle 80, so 102 px
-- here draws the arrow itself at the mockup's 64 px, glow included.
local arrow = f:CreateTexture(nil, "ARTWORK")
arrow:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\arrow"); arrow:SetSize(102, 102); arrow:SetPoint("TOP", goal, "BOTTOM", 0, 6)
local dist = shadow(ns.Text(f, 15, C.txt, "OUTLINE")); dist:SetPoint("TOP", arrow, "BOTTOM", 0, 14); dist:SetJustifyH("CENTER")
local label = shadow(ns.Text(f, 11, C.dim)); label:SetPoint("TOP", dist, "BOTTOM", 0, -3); label:SetWidth(260)
label:SetJustifyH("CENTER"); label:SetWordWrap(false)

local target -- { cont, wx, wy, zone } in world coordinates
local hunting -- inside an objective's hunting area (ns.ObjectiveTarget)
local atan2 = math.atan2 or math.atan -- WoW's Lua 5.1 has atan2; the offline test runs 5.4
local ARRIVED = 8 -- yards

-- Direction and distance from the player to the target. Returns nil when the player is on another continent
-- or the client hides the position (in instances). Pure function so the test can check the math.
function ns.ArrowSolve(px, py, pcont, facing, t)
    if not (px and t and pcont == t.cont) then return nil end
    local dx, dy = t.wx - px, t.wy - py -- world x grows north, y grows west
    return atan2(dy, dx) - (facing or 0), math.sqrt(dx * dx + dy * dy)
end

local function mix(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end
local GREEN, GOLD, RED = { 0.37, 0.89, 0.54 }, { 1, 0.82, 0.36 }, { 1, 0.42, 0.42 }
-- How well you face the target (rotation in radians, any range) -> colour: green ahead, gold at 90°, red behind.
function ns.ArrowColor(rot)
    local a = math.abs(((rot + math.pi) % (2 * math.pi)) - math.pi) / math.pi -- 0 ahead .. 1 behind
    if a < 0.5 then return mix(GREEN, GOLD, a * 2) end
    return mix(GOLD, RED, (a - 0.5) * 2)
end
-- Distance colour: red when far, gold half way, green close; "far" is the distance when the target was set (100-500).
function ns.DistanceColor(yards, start)
    local near = 1 - yards / math.min(500, math.max(100, start or yards))
    near = math.max(0, math.min(1, near))
    return near < 0.5 and mix(RED, GOLD, near * 2) or mix(GOLD, GREEN, (near - 0.5) * 2)
end
-- "1:05" / "12:40", or nil for no useful estimate (standing, moving away, or over an hour).
function ns.ArrowETA(yards, closing)
    if not (closing and closing > 0.5) then return nil end
    local s = yards / closing
    if s > 3600 then return nil end
    return ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60))
end

-- The goal: what the step in the guide wants, and for an objective step the objective you're on (with progress).
-- Asked twice a second, not every frame.
local function goalText()
    local s = ns.Step and ns.Step()
    if not s then return "" end
    local line = ns.StepTitle(s)
    if s[1] == "complete" and s[2] and C_QuestLog.IsOnQuest(s[2]) then
        for _, o in ipairs(ns.QuestProgress(s[2]) or {}) do
            if not o.done then line = line .. "\n|cffffd166" .. o.text .. "|r"; break end
        end
    end
    return line
end

local function hex(c) return ("|cff%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end
local elapsed, slow, start, lastYards, closing = 0, 1, nil, nil, nil
f:SetScript("OnUpdate", function(_, e)
    elapsed, slow = elapsed + e, slow + e
    if elapsed < 0.05 then return end
    local dt = elapsed
    elapsed = 0
    local px, py, pcont = ns.PlayerWorld()
    local rot, yards = ns.ArrowSolve(px, py, pcont, GetPlayerFacing(), target)
    if slow >= 0.5 then -- goal and pace twice a second
        goal:SetText(goalText())
        if yards and lastYards then -- yards per second you're closing in, smoothed
            local rate = (lastYards - yards) / slow
            closing = closing and (closing * 0.6 + rate * 0.4) or rate
        end
        lastYards, slow = yards, 0
    end
    if hunting and rot then -- in the hunting area: hold still, the dots show where the mobs/drops are
        arrow:SetDesaturated(true); arrow:SetVertexColor(unpack(C.green)); arrow:SetRotation(0)
        dist:SetText("|cff5ee38aIn the area|r")
    elseif not rot then -- another continent (or no position): say where it is
        arrow:SetDesaturated(true); arrow:SetVertexColor(0.6, 0.6, 0.6); arrow:SetRotation(0)
        dist:SetText(target and target.zone and ("|cffffd166%s|r"):format(target.zone) or "other continent")
    elseif yards < ARRIVED then
        arrow:SetDesaturated(true); arrow:SetVertexColor(unpack(C.green)); arrow:SetRotation(0); dist:SetText("|cff5ee38aYou're here|r")
    else
        start = start or yards
        local c = ns.ArrowColor(rot)
        arrow:SetDesaturated(true); arrow:SetVertexColor(c[1], c[2], c[3]); arrow:SetRotation(rot)
        local eta = ns.ArrowETA(yards, closing)
        dist:SetText(("%s%d yd|r%s"):format(hex(ns.DistanceColor(yards, start)), math.floor(yards + 0.5), eta and ("  |cffffd166%s|r"):format(eta) or ""))
    end
end)

-- map = uiMap id, x/y in percent. Returns true when the arrow could place the point.
function ns.SetArrow(map, x, y, text, inArea)
    local cont, pos
    if map and x and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        cont, pos = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x / 100, y / 100))
    end
    if not (cont and pos) then target = nil; f:Hide(); return false end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    target, hunting = { cont = cont, wx = pos.x, wy = pos.y, zone = info and info.name }, inArea
    start, lastYards, closing = nil, nil, nil -- a new target: new "far" and pace
    label:SetText(text or ""); goal:SetText(goalText()); f:Show()
    return true
end

function ns.ClearArrow() target = nil; f:Hide() end
function ns.ArrowTarget() return target, label:GetText() end
