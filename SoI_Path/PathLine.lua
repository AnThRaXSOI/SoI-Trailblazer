local _, ns = ...
-- The path line, like Zygor's: from you through your waypoints to the arrow's target, then on to the next few steps
-- of the guide on that map, drawn on the world map and the minimap. Styles: dots, dashes, a solid line, or off
-- (Settings, saved for all your characters). shortcut: straight lines between the points (no terrain or roads).
local NEXT_STEPS = 3
ns.PATH_STYLES = { { "dots", "Dots" }, { "dashes", "Dashes" }, { "line", "Line" }, { "off", "Off" } }
function ns.PathStyle() return SoIPathDB and SoIPathDB.pathStyle or "dots" end
function ns.SetPathStyle(key)
    SoIPathDB = SoIPathDB or {}
    SoIPathDB.pathStyle = key ~= "dots" and key or nil
    if ns.UpdatePath then ns.UpdatePath() end
end

-- Where a step happens on the map: its own spot, or its nearest trainer/vendor/fishing spot.
local function stepPos(s)
    if s.map and s.x then return s.map, s.x, s.y end
    local p = s.at and ns.StepPlace and ns.StepPlace(s)
    if p then return p[3], p[4], p[5] end
end

-- The points after you, in order, as { map, x, y } (percent): your waypoints, the arrow's guide target, then the next
-- steps' places. Only those on `map` count for a map's line.
function ns.PathPoints(map)
    local out = {}
    local function add(m, x, y)
        if m == map and x then
            local last = out[#out]
            if not (last and math.abs(last[1] - x) < 0.05 and math.abs(last[2] - y) < 0.05) then out[#out + 1] = { x, y } end
        end
    end
    for _, w in ipairs(ns.Waypoints and ns.Waypoints() or {}) do add(w.map, w.x, w.y) end
    local g = ns.GuideTarget and ns.GuideTarget()
    if g then add(g.map, g.x, g.y) end
    local guide, i = ns.Guide and ns.Guide(), ns.StepIndex and ns.StepIndex()
    if guide and i and guide.steps then
        local n = 0
        -- at most 60 steps ahead: on a map with fewer than NEXT_STEPS of them it read the whole route (~4000) each draw
        for j = i + 1, math.min(#guide.steps, i + 60) do
            local m, x, y = stepPos(guide.steps[j])
            if m and m == map and not (ns.IsDone and ns.IsDone(guide.steps[j], guide)) then add(m, x, y); n = n + 1 end
            if n >= NEXT_STEPS then break end
        end
    end
    return out
end

-- Marks along a segment (pixels, y down) for a style: dots every 14 px, dashes 9 on / 7 off, or one line.
-- Returns { {x1, y1, x2, y2} } (a dot is a zero-length mark). Pure, for the test.
function ns.PathMarks(x1, y1, x2, y2, style)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 or style == "off" then return {} end
    if style == "line" then return { { x1, y1, x2, y2 } } end
    local out, step, on = {}, style == "dashes" and 16 or 14, style == "dashes" and 9 or 0
    local d = step / 2
    while d < len do
        local a, b = d / len, math.min(len, d + on) / len
        out[#out + 1] = { x1 + dx * a, y1 + dy * a, x1 + dx * b, y1 + dy * b }
        d = d + step
    end
    return out
end

-- A pool of marks on one canvas: dots are round textures, dashes and the line are line objects.
local function pool(parent, level)
    local p = { dots = {}, lines = {}, nd = 0, nl = 0 }
    function p.begin() p.nd, p.nl = 0, 0 end
    function p.mark(x1, y1, x2, y2, style, color, size)
        if style == "dots" then
            p.nd = p.nd + 1
            local t = p.dots[p.nd] or ns.Dot(parent, level)
            p.dots[p.nd] = t
            t:SetColorTexture(color[1], color[2], color[3], color[4]); t:SetSize(size, size)
            t:ClearAllPoints(); t:SetPoint("CENTER", parent, "TOPLEFT", x1, -y1); t:Show()
        elseif parent.CreateLine then
            p.nl = p.nl + 1
            local l = p.lines[p.nl] or parent:CreateLine(nil, level)
            p.lines[p.nl] = l
            l:SetColorTexture(color[1], color[2], color[3], color[4]); l:SetThickness(style == "line" and size * 0.5 or size * 0.6)
            l:SetStartPoint("TOPLEFT", parent, x1, -y1); l:SetEndPoint("TOPLEFT", parent, x2, -y2); l:Show()
        end
    end
    function p.finish()
        for i = p.nd + 1, #p.dots do p.dots[i]:Hide() end
        for i = p.nl + 1, #p.lines do p.lines[i]:Hide() end
        return p.nd + p.nl
    end
    return p
end
local COLOR = { 0.788, 0.659, 1, 0.85 }

-- World map: you (if you're on the map shown), then the points.
local canvas = WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
local mapLayer = canvas and CreateFrame("Frame", nil, canvas)
local mapPool
if mapLayer then
    mapLayer:SetAllPoints(); mapLayer:SetFrameLevel(1990) -- under the step and waypoint pins
    mapPool = pool(mapLayer, "ARTWORK")
end
-- Like the minimap's: redrawn when the map, its size, your spot on it, the style, step, target or waypoints changed, or
-- 2 s passed; and at once when the map opens or changes (hooks below).
local lastMap = { n = 0, at = -1e9 }
function ns.UpdateMapPath(force)
    if not mapPool then return 0 end
    local style = ns.PathStyle()
    local L, now = lastMap, GetTime()
    local map = WorldMapFrame:IsShown() and WorldMapFrame:GetMapID() or nil
    local me = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    local mx, my = me and me.GetXY and me:GetXY()
    local cw, step, target = canvas:GetWidth(), ns.StepIndex and ns.StepIndex(), ns.GuideTarget and ns.GuideTarget()
    local wps = ns.Waypoints and ns.Waypoints() or nil
    local nW = wps and #wps or 0
    if not force and map == L.map and mx == L.mx and my == L.my and cw == L.cw and style == L.style and step == L.step
        and target == L.target and nW == L.nW and now - L.at < 2 then
        return L.n
    end
    L.map, L.mx, L.my, L.cw, L.style, L.step, L.target, L.nW, L.at = map, mx, my, cw, style, step, target, nW, now
    mapPool.begin()
    if WorldMapFrame:IsShown() and style ~= "off" then
        local map, w, h = WorldMapFrame:GetMapID(), canvas:GetWidth(), canvas:GetHeight()
        local pts = ns.PathPoints(map)
        local me = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
        local mx, my = me and me.GetXY and me:GetXY()
        if mx then table.insert(pts, 1, { mx * 100, my * 100 }) end
        for i = 1, #pts - 1 do
            local a, b = pts[i], pts[i + 1]
            for _, m in ipairs(ns.PathMarks(a[1] / 100 * w, a[2] / 100 * h, b[1] / 100 * w, b[2] / 100 * h, style)) do
                mapPool.mark(m[1], m[2], m[3], m[4], style, COLOR, math.max(4, w / 160))
            end
        end
    end
    L.n = mapPool.finish()
    return L.n
end
if WorldMapFrame then
    WorldMapFrame:HookScript("OnShow", function() ns.UpdateMapPath(true) end)
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", function() ns.UpdateMapPath(true) end) end
end

-- Minimap: from the centre (you) towards each point, clipped at the rim.
local miniLayer = Minimap and CreateFrame("Frame", nil, Minimap)
local miniPool
if miniLayer then miniLayer:SetAllPoints(); miniPool = pool(miniLayer, "OVERLAY") end
local MINI = { outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }, indoor = { [0] = 300, 240, 180, 120, 80, 50 } }
-- Redrawn only when what it shows can have changed: you moved 3+ yards or turned (rotating minimap), the zoom, map,
-- style, step, target or waypoints changed, or 2 s passed (a later step done on its own). Standing still it was
-- rebuilt 5 times a second for nothing.
local last = { n = 0, at = -1e9 }
function ns.UpdateMinimapPath(force)
    if not miniPool then return 0 end
    local style = ns.PathStyle()
    local px, py, cont = ns.PlayerWorld()
    local map = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local zoom, facing, now = Minimap:GetZoom(), GetPlayerFacing and GetPlayerFacing() or 0, GetTime()
    local step, target = ns.StepIndex and ns.StepIndex(), ns.GuideTarget and ns.GuideTarget()
    local wps = ns.Waypoints and ns.Waypoints() or nil
    local nW = wps and #wps or 0
    if not force and px and last.px and (px - last.px) ^ 2 + (py - last.py) ^ 2 < 9 and math.abs(facing - last.facing) < 0.03
        and zoom == last.zoom and map == last.map and style == last.style and step == last.step and target == last.target
        and nW == last.nW and now - last.at < 2 then
        return last.n
    end
    last.px, last.py, last.facing, last.zoom, last.map, last.style, last.step, last.target, last.nW, last.at =
        px, py, facing, zoom, map, style, step, target, nW, now
    miniPool.begin()
    if style ~= "off" and px and map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local zoom = Minimap:GetZoom()
        local indoors = tonumber(GetCVar("minimapInsideZoom")) == zoom and tonumber(GetCVar("minimapZoom")) ~= zoom
        local radius, half = MINI[indoors and "indoor" or "outdoor"][zoom] / 2, Minimap:GetWidth() / 2
        local rotate, facing = GetCVar("rotateMinimap") == "1", GetPlayerFacing() or 0
        local prev = { half, half }
        for _, p in ipairs(ns.PathPoints(map)) do
            local c, pos = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(p[1] / 100, p[2] / 100))
            if not (c == cont and pos) then break end
            local x, y = ns.MinimapOffset(px, py, pos.x, pos.y, 1e9, half * 1e9 / radius, facing, rotate)
            local cur = { half + x, half - y }
            local stop = math.sqrt(x * x + y * y) > half - 6
            if stop then local k = (half - 6) / math.sqrt(x * x + y * y); cur = { half + x * k, half - y * k } end
            for _, m in ipairs(ns.PathMarks(prev[1], prev[2], cur[1], cur[2], style)) do
                miniPool.mark(m[1], m[2], m[3], m[4], style, COLOR, 4)
            end
            if stop then break end -- the rest is off the minimap
            prev = cur
        end
    end
    last.n = miniPool.finish()
    return last.n
end
function ns.UpdatePath() ns.UpdateMapPath(true); ns.UpdateMinimapPath(true) end

local f, e0 = CreateFrame("Frame"), 0
f:SetScript("OnUpdate", function(_, e)
    e0 = e0 + e
    if e0 < 0.2 then return end
    e0 = 0
    ns.UpdateMinimapPath()
    if WorldMapFrame and WorldMapFrame:IsShown() then ns.UpdateMapPath() end
end)
