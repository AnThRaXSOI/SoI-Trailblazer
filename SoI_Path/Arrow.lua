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

-- The colours come back in one table per function, refilled each call (asked 20 times a second: a new table each
-- time was garbage); use it before the next call.
local function mix(a, b, t, out) out[1], out[2], out[3] = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t; return out end
local GREEN, GOLD, RED = { 0.37, 0.89, 0.54 }, { 1, 0.82, 0.36 }, { 1, 0.42, 0.42 }
local facingOut, distOut = {}, {}
-- How well you face the target (rotation in radians, any range) -> colour: green ahead, gold at 90°, red behind.
function ns.ArrowColor(rot)
    local a = math.abs(((rot + math.pi) % (2 * math.pi)) - math.pi) / math.pi -- 0 ahead .. 1 behind
    if a < 0.5 then return mix(GREEN, GOLD, a * 2, facingOut) end
    return mix(GOLD, RED, (a - 0.5) * 2, facingOut)
end
-- Distance colour: red when far, gold half way, green close; "far" is the distance when the target was set (100-500).
function ns.DistanceColor(yards, start)
    local near = 1 - yards / math.min(500, math.max(100, start or yards))
    near = math.max(0, math.min(1, near))
    return near < 0.5 and mix(RED, GOLD, near * 2, distOut) or mix(GOLD, GREEN, (near - 0.5) * 2, distOut)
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
local textWait, lastYd, lastSecs = 1, nil, nil -- the distance line: rebuilt only when its numbers change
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
        dist:SetText("|cff5ee38aIn the area|r"); lastYd = nil
    elseif not rot then -- another continent (or no position): say where it is
        arrow:SetDesaturated(true); arrow:SetVertexColor(0.6, 0.6, 0.6); arrow:SetRotation(0)
        dist:SetText(target and target.zone and ("|cffffd166%s|r"):format(target.zone) or "other continent"); lastYd = nil
    elseif yards < ARRIVED then
        arrow:SetDesaturated(true); arrow:SetVertexColor(unpack(C.green)); arrow:SetRotation(0); dist:SetText("|cff5ee38aYou're here|r"); lastYd = nil
    else
        start = start or yards
        local c = ns.ArrowColor(rot)
        arrow:SetDesaturated(true); arrow:SetVertexColor(c[1], c[2], c[3]); arrow:SetRotation(rot)
        -- the text only when what it says changes, at most 5 times a second (the arrow itself turns 20 times)
        local yd, secs = math.floor(yards + 0.5), closing and closing > 0.5 and math.floor(yards / closing) or -1
        textWait = textWait + dt
        if textWait >= 0.2 and (yd ~= lastYd or secs ~= lastSecs) then
            textWait, lastYd, lastSecs = 0, yd, secs
            local eta = ns.ArrowETA(yards, closing)
            dist:SetText(("%s%d yd|r%s"):format(hex(ns.DistanceColor(yards, start)), yd, eta and ("  |cffffd166%s|r"):format(eta) or ""))
        end
    end
end)

-- Arrow styles (tools/make_arrow.py), saved for all your characters.
ns.ARROW_STYLES = { { "arrow", "Chevron" }, { "arrow_needle", "Needle" }, { "arrow_classic", "Arrow" }, { "arrow_dart", "Dart" } }
function ns.ArrowStyle() return SoIPathDB and SoIPathDB.arrowStyle or "arrow" end
function ns.SetArrowStyle(key)
    SoIPathDB = SoIPathDB or {}
    SoIPathDB.arrowStyle = key ~= "arrow" and key or nil
    arrow:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\" .. ns.ArrowStyle())
end

-- Two targets: the guide's (set by Core every time the step changes) and your own waypoints, which come first, in the
-- order you made them; reaching one (or /soi way clear) goes on to the next, then back to the guide.
local guide -- { map, x, y, text, inArea }
local function place(map, x, y)
    if not (map and x and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local cont, pos = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x / 100, y / 100))
    if not (cont and pos) then return nil end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return { cont = cont, wx = pos.x, wy = pos.y, zone = info and info.name }
end
function ns.Waypoints()
    local c = ns.Char()
    if not c then return {} end
    c.waypoints = c.waypoints or {}
    return c.waypoints
end
local custom -- the waypoint being shown, so a new step doesn't reset its "far" and pace
local function show()
    local w = ns.Waypoints()[1]
    local t, text, inArea = nil, nil, nil
    if w then
        t = place(w.map, w.x, w.y)
        local n = #ns.Waypoints()
        text = ("|cffc9a8ffWaypoint|r %s%s"):format(w.name or "", n > 1 and (" |cff9e94b8(1 of %d)|r"):format(n) or "")
    end
    if not t and guide then t = place(guide.map, guide.x, guide.y); text, inArea = guide.text, guide.inArea; w = nil end
    if not t then target = nil; f:Hide(); return false end
    if w ~= custom or not target or t.wx ~= target.wx or t.wy ~= target.wy then start, lastYards, closing = nil, nil, nil end
    custom, target, hunting = w, t, inArea
    label:SetText(text or ""); goal:SetText(goalText()); f:Show()
    if ns.UpdateWaypointPins then ns.UpdateWaypointPins() end
    return true
end
-- The goal over the arrow: your waypoint's name while one is up, else the step's.
local stepGoal = goalText
goalText = function() return custom and ("|cffc9a8ff%s|r"):format(custom.name or "Your waypoint") or stepGoal() end

-- map = uiMap id, x/y in percent. Returns true when the arrow could place the point.
function ns.SetArrow(map, x, y, text, inArea)
    guide = place(map, x, y) and { map = map, x = x, y = y, text = text, inArea = inArea } or nil
    return show() and guide ~= nil
end
function ns.ClearArrow() guide = nil; show() end
function ns.ArrowTarget() return target, label:GetText() end
function ns.GuideTarget() return guide end

function ns.AddWaypoint(map, x, y, name)
    if not place(map, x, y) then return false end
    local list = ns.Waypoints()
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    list[#list + 1] = { map = map, x = x, y = y, name = name or ("%s %.1f, %.1f"):format(info and info.name or "", x, y) }
    show()
    return true
end
function ns.RemoveWaypoint(i)
    table.remove(ns.Waypoints(), i or 1)
    show()
end
function ns.ClearWaypoints()
    local c = ns.Char()
    if c then c.waypoints = {} end
    show()
end

-- Reached your waypoint: on to the next one (or back to the guide).
local reach = CreateFrame("Frame")
reach.wait = 0
reach:SetScript("OnUpdate", function(self, e)
    self.wait = self.wait + e
    if self.wait < 0.5 then return end
    self.wait = 0
    if not custom then return end
    local px, py, pcont = ns.PlayerWorld()
    local _, yards = ns.ArrowSolve(px, py, pcont, 0, target)
    if yards and yards < ARRIVED * 1.5 then
        print(("SoI: reached %s."):format(custom.name or "your waypoint"))
        ns.RemoveWaypoint(1)
    end
end)
ns.ArrowReachCheck = function() reach:GetScript("OnUpdate")(reach, 1) end

-- Right-click the arrow: skip your current waypoint.
f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" and custom then ns.RemoveWaypoint(1) end
end)

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function() ns.SetArrowStyle(ns.ArrowStyle()); show() end)

-- A second arrow for another open guide (Shift+click its tab): your route while you follow a profession, say.
-- Straight to that guide's next step (no travel planning), smaller, with the guide's name and step under it.
local f2 = ns.Scaled(CreateFrame("Frame", "SoIPathArrow2", UIParent))
f2:SetSize(200, 120); f2:SetPoint("TOP", f, "BOTTOM", 0, -6); f2:Hide()
ns.Movable(f2); f2:SetUserPlaced(true)
local arrow2 = f2:CreateTexture(nil, "ARTWORK"); arrow2:SetSize(70, 70); arrow2:SetPoint("TOP", 0, 0)
local dist2 = shadow(ns.Text(f2, 13, C.txt, "OUTLINE")); dist2:SetPoint("TOP", arrow2, "BOTTOM", 0, 10); dist2:SetJustifyH("CENTER")
local label2 = shadow(ns.Text(f2, 10, C.dim)); label2:SetPoint("TOP", dist2, "BOTTOM", 0, -2); label2:SetWidth(240)
label2:SetJustifyH("CENTER"); label2:SetSpacing(2)
function ns.SetSecondArrow(g)
    local c = ns.Char()
    if c then c.arrow2 = g and g.id or nil end
end
-- That guide's next step not done yet, and where it is: map, x, y, step.
function ns.NextStepPlace(g)
    if not (g and g.steps) then return nil end
    local i = ns.GuideStep(g)
    for j = i, math.min(#g.steps, i + 60) do
        local s = g.steps[j]
        if not ns.IsDone(s, g) then
            local m, x, y = s.map, s.x, s.y
            if not m and s.at and ns.StepPlace then local p = ns.StepPlace(s); if p then m, x, y = p[3], p[4], p[5] end end
            if m then return m, x, y, s end
        end
    end
end
local t2 = 0
f2:SetScript("OnUpdate", function(_, e)
    t2 = t2 + e
    if t2 < 0.1 then return end
    t2 = 0
    ns.UpdateSecondArrow(true)
end)
local tick2 = CreateFrame("Frame") -- shows it again when it's hidden (its own OnUpdate stops then)
local w2 = 0
tick2:SetScript("OnUpdate", function(_, e) w2 = w2 + e; if w2 >= 1 then w2 = 0; if not f2:IsShown() then ns.UpdateSecondArrow() end end end)
-- The second arrow turns 10 times a second, but its target (a look at up to 60 steps), texture and label are worked out
-- once a second (cached = true, from its OnUpdate) or when asked directly.
local two = { at = -1e9 }
function ns.UpdateSecondArrow(cached)
    local now = GetTime()
    if not cached or now - two.at >= 1 then
        two.at = now
        local c = ns.Char()
        local g
        if c and c.arrow2 then for _, o in ipairs(ns.OpenGuides and ns.OpenGuides() or {}) do if o.id == c.arrow2 then g = o end end end
        two.t, two.s = nil, nil
        if g and g ~= ns.Guide() then
            local m, x, y, s = ns.NextStepPlace(g)
            two.t = m and place(m, x, y)
            if two.t then
                two.s = s
                arrow2:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\" .. ns.ArrowStyle())
                label2:SetText(("|cffffd166%s|r\n%s"):format(g.kind == "leveling" and "Leveling route" or ns.GuideTitle(g), ns.StepTitle(s)))
            end
        end
    end
    local t, s = two.t, two.s
    if not t then f2:Hide(); return nil end
    local px, py, pcont = ns.PlayerWorld()
    local rot, yards = ns.ArrowSolve(px, py, pcont, GetPlayerFacing(), t)
    arrow2:SetDesaturated(true)
    if rot then
        local col = ns.ArrowColor(rot)
        arrow2:SetVertexColor(col[1], col[2], col[3]); arrow2:SetRotation(rot); dist2:SetText(("%d yd"):format(math.floor(yards + 0.5)))
    else
        arrow2:SetVertexColor(0.6, 0.6, 0.6); arrow2:SetRotation(0); dist2:SetText(t.zone or "")
    end
    f2:Show()
    return s
end
