local _, ns = ...
-- Minimap dots for the current step's objective spots that are within the minimap's range. Updates 10 times a
-- second, and only while the current step has spots.
if not Minimap then return end

-- Minimap diameter in yards per zoom level (outdoors / indoors), the values HereBeDragons-Pins uses.
local SIZE = { outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
    indoor = { [0] = 300, 240, 180, 120, 80, 50 } }

-- Pixel offset from the minimap centre (right, up) of a world point, or nil when it's off the minimap.
-- World x grows north, y grows west; facing is counter-clockwise from north; rotate = the "Rotate Minimap" option.
function ns.MinimapOffset(px, py, tx, ty, radiusYd, halfPx, facing, rotate)
    local n, w = tx - px, ty - py
    if n * n + w * w > radiusYd * radiusYd then return nil end
    local x, y = -w, n -- north up, west left
    if rotate then -- turn the map so your facing points up
        local c, s = math.cos(-facing), math.sin(-facing)
        x, y = x * c - y * s, x * s + y * c
    end
    local k = halfPx / radiusYd
    return x * k, y * k
end

local dots, shown = {}, 0
local function worldOf(map, pt) -- cached on the spot; false when the client can't place the map
    if pt.w == nil then
        local cont, pos = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(pt[1] / 100, pt[2] / 100))
        pt.w = cont and pos and { cont, pos.x, pos.y } or false
    end
    return pt.w
end

-- Draws the dots; returns how many are shown (for the test).
function ns.UpdateMinimapPins()
    local s = ns.Step()
    local groups = s and s[1] == "complete" and ns.Objectives(s)
    local px, py, cont = ns.PlayerWorld()
    local n = 0
    if groups and px and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local done = ns.ObjectivesDone(s)
        local zoom = Minimap:GetZoom()
        -- the minimap keeps separate zooms for indoors and outdoors; the current one tells which you're in
        local indoors = tonumber(GetCVar("minimapInsideZoom")) == zoom and tonumber(GetCVar("minimapZoom")) ~= zoom
        local radius = SIZE[indoors and "indoor" or "outdoor"][zoom] / 2
        local rotate = GetCVar("rotateMinimap") == "1"
        local facing = GetPlayerFacing() or 0
        for _, o in ipairs(groups) do
            if not done[o] then
                for _, pt in ipairs(o.pts) do
                    local w = worldOf(s.map, pt)
                    local x, y
                    if w and w[1] == cont then x, y = ns.MinimapOffset(px, py, w[2], w[3], radius, Minimap:GetWidth() / 2, facing, rotate) end
                    if x then
                        n = n + 1
                        dots[n] = dots[n] or ns.Dot(Minimap)
                        local t = dots[n]
                        t:SetColorTexture(0.788, 0.659, 1, 0.95); t:SetSize(8, 8)
                        t:ClearAllPoints(); t:SetPoint("CENTER", Minimap, "CENTER", x, y); t:Show()
                    end
                end
            end
        end
    end
    for i = n + 1, #dots do dots[i]:Hide() end
    shown = n
    return n
end

local f = CreateFrame("Frame")
local elapsed, dotsFor = 0, { at = -1e9 }
f:SetScript("OnUpdate", function(_, e)
    elapsed = elapsed + e
    if elapsed < 0.1 then return end
    elapsed = 0
    local s = ns.Step()
    if not ((s and s.spots) or shown > 0) then return end
    -- the same place, facing, zoom and step as the last draw, under a second ago: the dots are already right (an
    -- objective finished shows within the second)
    local px, py = ns.PlayerWorld()
    local facing, zoom, now = GetPlayerFacing and GetPlayerFacing() or 0, Minimap:GetZoom(), GetTime()
    if s == dotsFor.s and px == dotsFor.px and py == dotsFor.py and facing == dotsFor.facing and zoom == dotsFor.zoom
        and now - dotsFor.at < 1 then return end
    dotsFor.s, dotsFor.px, dotsFor.py, dotsFor.facing, dotsFor.zoom, dotsFor.at = s, px, py, facing, zoom, now
    ns.UpdateMinimapPins()
end)

-- The arrow's target on the minimap (your waypoint or the step's place): a violet diamond, held at the rim while it's
-- out of range, so the minimap shows the way too.
local pin = Minimap:CreateTexture(nil, "OVERLAY", nil, 7)
pin:SetTexture("Interface\\Buttons\\WHITE8x8"); pin:SetSize(9, 9); pin:SetRotation(math.pi / 4)
pin:SetVertexColor(0.788, 0.659, 1, 1); pin:Hide()
local was = {}
function ns.UpdateMinimapTarget()
    local t = ns.ArrowTarget and ns.ArrowTarget()
    local px, py, cont = ns.PlayerWorld()
    if not (t and px and t.cont == cont) then pin:Hide(); was.t = nil; return nil end
    local zoom, facing = Minimap:GetZoom(), GetPlayerFacing and GetPlayerFacing() or 0
    -- the same place, facing, zoom and target: the pin is already right (asked 10 times a second)
    if was.t == t and was.px == px and was.py == py and was.facing == facing and was.zoom == zoom then return was.x, was.y end
    was.t, was.px, was.py, was.facing, was.zoom = t, px, py, facing, zoom
    local indoors = tonumber(GetCVar("minimapInsideZoom")) == zoom and tonumber(GetCVar("minimapZoom")) ~= zoom
    local radius, half = SIZE[indoors and "indoor" or "outdoor"][zoom] / 2, Minimap:GetWidth() / 2
    local x, y = ns.MinimapOffset(px, py, t.wx, t.wy, 1e9, half * 1e9 / radius, facing, GetCVar("rotateMinimap") == "1")
    local r = math.sqrt(x * x + y * y)
    if r > half - 6 then x, y = x * (half - 6) / r, y * (half - 6) / r end -- at the rim
    pin:ClearAllPoints(); pin:SetPoint("CENTER", Minimap, "CENTER", x, y); pin:Show()
    was.x, was.y = x, y
    return x, y
end
local tf, te = CreateFrame("Frame"), 0
tf:SetScript("OnUpdate", function(_, e)
    te = te + e
    if te < 0.1 then return end
    te = 0
    ns.UpdateMinimapTarget()
end)
